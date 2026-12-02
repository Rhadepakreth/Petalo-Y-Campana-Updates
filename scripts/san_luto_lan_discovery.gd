class_name SanLutoLanDiscovery
extends Node

const DISCOVERY_PORTS: Array[int] = [47777, 47778, 47779, 47780]
const LOCAL_REGISTRY_PATH := "user://san_luto_local_salons.json"
const BEACON_INTERVAL_SEC := 0.75
const REGISTRY_REFRESH_SEC := 0.60
const SALON_TTL_MS := 3200

signal public_salons_updated(salons: Array[Dictionary])

var _udp := PacketPeerUDP.new()
var _udp_bound_port: int = -1
var _advertising: bool = false
var _host_uid: String = ""
var _beacon_payload: Dictionary = {}
var _beacon_local_code: String = ""
var _beacon_timer: float = 0.0
var _browse_timer: float = 0.0

var _discovered_public_salons: Dictionary = {} # { host_uid: Dictionary }
var _code_lookup_active: bool = false
var _code_lookup_target: String = ""
var _code_lookup_callback: Callable = Callable()
var _code_lookup_deadline_ms: int = 0
var _code_lookup_retry_timer: float = 0.0

func _ready() -> void:
	_host_uid = "%d_%d" % [OS.get_process_id(), get_instance_id()]
	_ensure_udp_bound()

func _exit_tree() -> void:
	stop_advertising()
	if _udp.is_bound():
		_udp.close()

func _ensure_udp_bound() -> void:
	if _udp.is_bound():
		return
	for p in DISCOVERY_PORTS:
		if _udp.bind(p, "*") == OK:
			_udp_bound_port = p
			_udp.set_broadcast_enabled(true)
			return

func start_advertising(info: Dictionary, local_code: String) -> void:
	_ensure_udp_bound()
	_advertising = true
	_beacon_local_code = SanLutoLobbyCodes.clean_code(local_code)
	_beacon_payload = info.duplicate(true)
	_beacon_payload["id"] = _host_uid
	_beacon_timer = 0.0
	_emit_host_beacon()

func update_advertising(info: Dictionary) -> void:
	if not _advertising:
		return
	_beacon_payload = info.duplicate(true)
	_beacon_payload["id"] = _host_uid
	_emit_host_beacon()

func stop_advertising() -> void:
	if _advertising:
		_advertising = false
		_send_udp_to_discovery_ports({"t": "PUBLIC_CLOSED", "id": _host_uid})
	_remove_self_from_local_registry()

func refresh_now() -> void:
	_read_local_registry_salons()
	if _udp.is_bound():
		_send_udp_to_discovery_ports({"t": "PING_SALONS"})
	_emit_public_salons_list()

func get_public_salons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now_ms := Time.get_ticks_msec()
	for uid in _discovered_public_salons.keys():
		var entry: Dictionary = _discovered_public_salons[uid]
		if now_ms - int(entry.get("last_seen_ms", 0)) > SALON_TTL_MS:
			continue
		if not bool(entry.get("is_public", false)):
			continue
		if not bool(entry.get("joinable", false)):
			continue
		var cur_p := int(entry.get("players", 1))
		var max_p := int(entry.get("max", 7))
		if cur_p >= max_p:
			continue
		out.append(entry.duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(b.get("players", 0)) < int(a.get("players", 0))
	)
	return out

func resolve_local_code(code_5: String, callback: Callable, timeout_sec: float = 1.6) -> void:
	var cleaned := SanLutoLobbyCodes.clean_code(code_5)
	if not SanLutoLobbyCodes.is_valid_local_code(cleaned):
		callback.call({"ok": false, "error": "Le Code Local doit comporter exactement 5 caractères."})
		return

	# 1. Vérification instantanée dans le registre multi-instances sur la même machine
	var local_match := _find_in_local_registry_by_code(cleaned)
	if not local_match.is_empty():
		if not bool(local_match.get("joinable", false)):
			var reason := str(local_match.get("reason", "Ce salon n'est plus rejoignable."))
			callback.call({"ok": false, "error": reason})
			return
		callback.call({
			"ok": true,
			"ip": str(local_match.get("ip", "127.0.0.1")),
			"port": int(local_match.get("port", 7777)),
			"secret": cleaned
		})
		return

	# 2. Requête UDP broadcast sur le réseau local
	_ensure_udp_bound()
	_code_lookup_active = true
	_code_lookup_target = cleaned
	_code_lookup_callback = callback
	_code_lookup_deadline_ms = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	_code_lookup_retry_timer = 0.0
	_send_udp_to_discovery_ports({"t": "WHO_HAS", "code": cleaned})

func cancel_code_lookup() -> void:
	_code_lookup_active = false
	_code_lookup_callback = Callable()

func _process(delta: float) -> void:
	_poll_incoming_udp()

	if _advertising:
		_beacon_timer += delta
		if _beacon_timer >= BEACON_INTERVAL_SEC:
			_beacon_timer = 0.0
			_emit_host_beacon()

	_browse_timer += delta
	if _browse_timer >= REGISTRY_REFRESH_SEC:
		_browse_timer = 0.0
		_read_local_registry_salons()
		_prune_expired_public_salons()
		_emit_public_salons_list()

	if _code_lookup_active:
		var now_ms := Time.get_ticks_msec()
		if now_ms >= _code_lookup_deadline_ms:
			var cb := _code_lookup_callback
			_code_lookup_active = false
			_code_lookup_callback = Callable()
			if cb.is_valid():
				cb.call({"ok": false, "error": "Aucun salon trouvé sur le réseau local pour le code %s." % _code_lookup_target})
		else:
			_code_lookup_retry_timer += delta
			if _code_lookup_retry_timer >= 0.35:
				_code_lookup_retry_timer = 0.0
				_send_udp_to_discovery_ports({"t": "WHO_HAS", "code": _code_lookup_target})

func _poll_incoming_udp() -> void:
	if not _udp.is_bound():
		return
	var guard := 0
	while _udp.get_available_packet_count() > 0 and guard < 32:
		guard += 1
		var pkt_bytes := _udp.get_packet()
		var sender_ip := _udp.get_packet_ip()
		var sender_port := _udp.get_packet_port()
		var parsed: Variant = JSON.parse_string(pkt_bytes.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var msg := parsed as Dictionary
		var mtype := str(msg.get("t", ""))
		match mtype:
			"PING_SALONS":
				if _advertising and bool(_beacon_payload.get("is_public", false)) and bool(_beacon_payload.get("joinable", false)):
					_send_udp_unicast(sender_ip, sender_port, _build_public_beacon_packet())
			"PUBLIC_BEACON":
				var uid := str(msg.get("id", ""))
				if uid.is_empty() or uid == _host_uid:
					continue
				if bool(msg.get("joinable", false)):
					var resolved_ip := sender_ip if not sender_ip.is_empty() and sender_ip != "0.0.0.0" else str(msg.get("ip", "127.0.0.1"))
					var entry := msg.duplicate(true)
					entry["ip"] = resolved_ip
					entry["is_public"] = true
					entry["last_seen_ms"] = Time.get_ticks_msec()
					_discovered_public_salons[uid] = entry
				else:
					_discovered_public_salons.erase(uid)
			"PUBLIC_CLOSED":
				var closed_id := str(msg.get("id", ""))
				_discovered_public_salons.erase(closed_id)
			"WHO_HAS":
				var wanted := SanLutoLobbyCodes.clean_code(str(msg.get("code", "")))
				if _advertising and not wanted.is_empty() and wanted == _beacon_local_code:
					var reply := {
						"t": "CODE_REPLY",
						"code": _beacon_local_code,
						"ip": str(_beacon_payload.get("ip", "127.0.0.1")),
						"port": int(_beacon_payload.get("port", 7777)),
						"joinable": bool(_beacon_payload.get("joinable", false)),
						"reason": str(_beacon_payload.get("reason", "Ce salon n'est plus rejoignable."))
					}
					_send_udp_unicast(sender_ip, sender_port, reply)
			"CODE_REPLY":
				if _code_lookup_active and SanLutoLobbyCodes.clean_code(str(msg.get("code", ""))) == _code_lookup_target:
					var cb := _code_lookup_callback
					_code_lookup_active = false
					_code_lookup_callback = Callable()
					var resolved_ip := sender_ip if not sender_ip.is_empty() and sender_ip != "0.0.0.0" else str(msg.get("ip", "127.0.0.1"))
					if cb.is_valid():
						if bool(msg.get("joinable", false)):
							cb.call({
								"ok": true,
								"ip": resolved_ip,
								"port": int(msg.get("port", 7777)),
								"secret": _code_lookup_target
							})
						else:
							cb.call({
								"ok": false,
								"error": str(msg.get("reason", "Ce salon n'est plus rejoignable."))
							})

func _emit_host_beacon() -> void:
	_write_self_to_local_registry()
	if not _udp.is_bound():
		return
	if bool(_beacon_payload.get("is_public", false)) and bool(_beacon_payload.get("joinable", false)):
		_send_udp_to_discovery_ports(_build_public_beacon_packet())
	else:
		_send_udp_to_discovery_ports({"t": "PUBLIC_CLOSED", "id": _host_uid})

func _build_public_beacon_packet() -> Dictionary:
	return {
		"t": "PUBLIC_BEACON",
		"id": _host_uid,
		"host": str(_beacon_payload.get("host", "Hôte")),
		"players": int(_beacon_payload.get("players", 1)),
		"max": int(_beacon_payload.get("max", 7)),
		"mode": int(_beacon_payload.get("mode", 0)),
		"ip": str(_beacon_payload.get("ip", "127.0.0.1")),
		"port": int(_beacon_payload.get("port", 7777)),
		"joinable": bool(_beacon_payload.get("joinable", false))
	}

func _send_udp_to_discovery_ports(payload: Dictionary) -> void:
	if not _udp.is_bound():
		return
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	for target_ip in ["255.255.255.255", "127.0.0.1"]:
		for p in DISCOVERY_PORTS:
			_udp.set_dest_address(target_ip, p)
			_udp.put_packet(bytes)

func _send_udp_unicast(ip: String, port: int, payload: Dictionary) -> void:
	if not _udp.is_bound() or ip.is_empty() or port <= 0:
		return
	_udp.set_dest_address(ip, port)
	_udp.put_packet(JSON.stringify(payload).to_utf8_buffer())

func _load_registry_dict() -> Dictionary:
	if not FileAccess.file_exists(LOCAL_REGISTRY_PATH):
		return {}
	var f := FileAccess.open(LOCAL_REGISTRY_PATH, FileAccess.READ)
	if not f:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}

func _save_registry_dict(data: Dictionary) -> void:
	var f := FileAccess.open(LOCAL_REGISTRY_PATH, FileAccess.WRITE)
	if not f:
		return
	f.store_string(JSON.stringify(data))
	f.close()

func _write_self_to_local_registry() -> void:
	var reg := _load_registry_dict()
	var now_sys_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_purge_registry_stale(reg, now_sys_ms)

	var rec := _beacon_payload.duplicate(true)
	rec["id"] = _host_uid
	rec["updated_sys_ms"] = now_sys_ms
	rec["code_sha256"] = _beacon_local_code.sha256_text()
	reg[_host_uid] = rec
	_save_registry_dict(reg)

func _remove_self_from_local_registry() -> void:
	if not FileAccess.file_exists(LOCAL_REGISTRY_PATH):
		return
	var reg := _load_registry_dict()
	if reg.has(_host_uid):
		reg.erase(_host_uid)
		_save_registry_dict(reg)

func _purge_registry_stale(reg: Dictionary, now_sys_ms: int) -> void:
	var to_del: Array[String] = []
	for k in reg.keys():
		var val: Variant = reg[k]
		if not (val is Dictionary):
			to_del.append(str(k))
			continue
		var d := val as Dictionary
		if now_sys_ms - int(d.get("updated_sys_ms", 0)) > SALON_TTL_MS:
			to_del.append(str(k))
	for k in to_del:
		reg.erase(k)

func _read_local_registry_salons() -> void:
	var reg := _load_registry_dict()
	var now_sys_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var now_ticks := Time.get_ticks_msec()
	for uid in reg.keys():
		if str(uid) == _host_uid:
			continue
		var val: Variant = reg[uid]
		if not (val is Dictionary):
			continue
		var d := val as Dictionary
		if now_sys_ms - int(d.get("updated_sys_ms", 0)) > SALON_TTL_MS:
			continue
		if bool(d.get("is_public", false)) and bool(d.get("joinable", false)):
			var entry := d.duplicate(true)
			entry["last_seen_ms"] = now_ticks
			_discovered_public_salons[str(uid)] = entry
		else:
			_discovered_public_salons.erase(str(uid))

func _find_in_local_registry_by_code(code_5: String) -> Dictionary:
	var reg := _load_registry_dict()
	var now_sys_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var target_hash := code_5.sha256_text()
	for uid in reg.keys():
		var val: Variant = reg[uid]
		if not (val is Dictionary):
			continue
		var d := val as Dictionary
		if now_sys_ms - int(d.get("updated_sys_ms", 0)) > SALON_TTL_MS:
			continue
		if str(d.get("code_sha256", "")) == target_hash:
			return d
	return {}

func _prune_expired_public_salons() -> void:
	var now_ms := Time.get_ticks_msec()
	var expired: Array[String] = []
	for uid in _discovered_public_salons.keys():
		var entry: Dictionary = _discovered_public_salons[uid]
		if now_ms - int(entry.get("last_seen_ms", 0)) > SALON_TTL_MS:
			expired.append(str(uid))
	for uid in expired:
		_discovered_public_salons.erase(uid)

func _emit_public_salons_list() -> void:
	public_salons_updated.emit(get_public_salons())
