class_name SanLutoLobbyCodes
extends RefCounted

# Alphabet non ambigu de 32 caractères (chiffres & majuscules sans 0/O/1/I)
const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
const LOCAL_CODE_LENGTH := 5
const INTERNET_CODE_LEN := 16

static func generate_local_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0) ^ randi()
	var out := ""
	for _i in range(LOCAL_CODE_LENGTH):
		var idx := rng.randi_range(0, ALPHABET.length() - 1)
		out += ALPHABET.substr(idx, 1)
	return out

static func clean_code(raw: String) -> String:
	var up := raw.strip_edges().to_upper()
	var cleaned := ""
	for i in range(up.length()):
		var ch := up.substr(i, 1)
		if ch == "-" or ch == " " or ch == "_":
			continue
		cleaned += ch
	if cleaned.length() == INTERNET_CODE_LEN + 2 and cleaned.begins_with("SL"):
		cleaned = cleaned.substr(2)
	return cleaned

static func is_valid_local_code(raw: String) -> bool:
	var c := clean_code(raw)
	if c.length() != LOCAL_CODE_LENGTH:
		return false
	for i in range(c.length()):
		if ALPHABET.find(c.substr(i, 1)) == -1:
			return false
	return true

static func format_internet_code(raw_16: String) -> String:
	var c := clean_code(raw_16)
	if c.length() != INTERNET_CODE_LEN:
		return c
	return "%s-%s-%s-%s" % [c.substr(0, 4), c.substr(4, 4), c.substr(8, 4), c.substr(12, 4)]

static func encode_internet_code(ipv4: String, port: int, local_code: String) -> String:
	var octets := _parse_ipv4(ipv4)
	if octets.size() != 4:
		octets = PackedByteArray([127, 0, 0, 1])

	var clamped_port := clampi(port, 1, 65535)
	var clean_secret := clean_code(local_code)
	if not is_valid_local_code(clean_secret):
		clean_secret = generate_local_code()

	var bits: PackedByteArray = PackedByteArray()
	bits.resize(80)
	bits.fill(0)

	# Bits 0..31 : IPv4 (4 octets)
	var cursor := 0
	for byte_idx in range(4):
		var b := int(octets[byte_idx])
		for bit in range(7, -1, -1):
			bits[cursor] = (b >> bit) & 1
			cursor += 1

	# Bits 32..47 : Port (16 bits big-endian)
	for bit in range(15, -1, -1):
		bits[cursor] = (clamped_port >> bit) & 1
		cursor += 1

	# Bits 48..72 : Code local 5 caractères (5 x 5 bits = 25 bits)
	for i in range(LOCAL_CODE_LENGTH):
		var val := ALPHABET.find(clean_secret.substr(i, 1))
		for bit in range(4, -1, -1):
			bits[cursor] = (val >> bit) & 1
			cursor += 1

	# Bits 73..79 : CRC-7 anti-faute de frappe
	var crc := _compute_crc7(bits, 73)
	for bit in range(6, -1, -1):
		bits[cursor] = (crc >> bit) & 1
		cursor += 1

	var raw_16 := ""
	for g in range(INTERNET_CODE_LEN):
		var sym_val := 0
		var base := g * 5
		for k in range(5):
			sym_val = (sym_val << 1) | int(bits[base + k])
		raw_16 += ALPHABET.substr(sym_val, 1)

	return format_internet_code(raw_16)

static func decode_internet_code(raw: String) -> Dictionary:
	var stripped := raw.strip_edges()
	# Format explicite optionnel ip:port#CODE
	if stripped.find(":") != -1 and stripped.find("#") != -1:
		var hash_parts := stripped.split("#", false, 1)
		var host_port := hash_parts[0].split(":", false, 1)
		var secret_part := clean_code(hash_parts[1])
		if host_port.size() == 2 and is_valid_local_code(secret_part):
			var p_int := host_port[1].to_int()
			if _parse_ipv4(host_port[0]).size() == 4 and p_int > 0 and p_int <= 65535:
				return {"ok": true, "ip": host_port[0], "port": p_int, "secret": secret_part}

	var c := clean_code(stripped)
	if c.length() != INTERNET_CODE_LEN:
		return {"ok": false, "error": "Code invalide : utilisez le Code Local (5 car.) ou le Code Internet (16 car.)."}

	var bits: PackedByteArray = PackedByteArray()
	bits.resize(80)
	bits.fill(0)

	for g in range(INTERNET_CODE_LEN):
		var val := ALPHABET.find(c.substr(g, 1))
		if val == -1:
			return {"ok": false, "error": "Caractère non reconnu dans le code Internet."}
		var base := g * 5
		for k in range(5):
			bits[base + k] = (val >> (4 - k)) & 1

	var expected_crc := _compute_crc7(bits, 73)
	var actual_crc := 0
	for k in range(7):
		actual_crc = (actual_crc << 1) | int(bits[73 + k])
	if actual_crc != expected_crc:
		return {"ok": false, "error": "Code Internet erroné (vérifiez chaque caractère)."}

	var cursor := 0
	var ip_bytes: Array[int] = []
	for _byte_i in range(4):
		var v := 0
		for _b in range(8):
			v = (v << 1) | int(bits[cursor])
			cursor += 1
		ip_bytes.append(v)

	var port_val := 0
	for _b in range(16):
		port_val = (port_val << 1) | int(bits[cursor])
		cursor += 1

	var secret_out := ""
	for _i in range(LOCAL_CODE_LENGTH):
		var sym := 0
		for _b in range(5):
			sym = (sym << 1) | int(bits[cursor])
			cursor += 1
		secret_out += ALPHABET.substr(sym, 1)

	if port_val <= 0 or port_val > 65535:
		return {"ok": false, "error": "Port réseau invalide dans le code Internet."}

	var ip_str := "%d.%d.%d.%d" % [ip_bytes[0], ip_bytes[1], ip_bytes[2], ip_bytes[3]]
	return {"ok": true, "ip": ip_str, "port": port_val, "secret": secret_out}

static func detect_best_lan_ipv4() -> String:
	var fallback := "127.0.0.1"
	var addrs := IP.get_local_addresses()
	var candidates: Array[String] = []
	for raw_addr in addrs:
		var a := str(raw_addr).strip_edges()
		if a.find(":") != -1:
			continue
		if a.begins_with("127.") or a.begins_with("169.254.") or a == "0.0.0.0":
			continue
		if _parse_ipv4(a).size() == 4:
			candidates.append(a)

	for prefix in ["192.168.", "10.", "172."]:
		for c in candidates:
			if c.begins_with(prefix):
				return c
	if not candidates.is_empty():
		return candidates[0]
	return fallback

static func _parse_ipv4(ipv4: String) -> PackedByteArray:
	var parts := ipv4.strip_edges().split(".", false)
	if parts.size() != 4:
		return PackedByteArray()
	var out := PackedByteArray()
	for p in parts:
		if not p.is_valid_int():
			return PackedByteArray()
		var n := p.to_int()
		if n < 0 or n > 255:
			return PackedByteArray()
		out.append(n)
	return out

static func _compute_crc7(bits: PackedByteArray, length: int) -> int:
	var reg := 0x5A
	for i in range(length):
		var msb := (reg >> 6) & 1
		var bit := int(bits[i]) & 1
		reg = ((reg << 1) & 0x7F)
		if (msb ^ bit) != 0:
			reg ^= 0x09
	return reg & 0x7F
