extends Node

signal status_changed(state_text: String)
signal update_available(info: Dictionary)
signal download_progress(percent: float, detail: String)
signal update_ready_to_restart(new_version: String)
signal update_error(message: String)

const UPDATES_DIR := "user://updates"
const MANIFEST_TIMEOUT_SEC := 6.0
const DOWNLOAD_TIMEOUT_SEC := 90.0

var effective_version: String = SanLutoBuildInfo.VERSION
var effective_build_number: int = SanLutoBuildInfo.BUILD_NUMBER
var latest_remote_info: Dictionary = {}
var current_status_text: String = ""

var is_checking: bool = false
var is_downloading: bool = false
var update_ready: bool = false
var _pending_binary_script_path: String = ""
var _pending_binary_shell: String = ""
var _pending_binary_args: PackedStringArray = PackedStringArray()

var _manifest_http: HTTPRequest
var _download_http: HTTPRequest
var _silent_check: bool = true

var _chunk_urls: Array[String] = []
var _chunk_index: int = 0
var _chunk_total: int = 0
var _staging_pck_path: String = ""
var _staging_zip_path: String = ""
var _expected_sha256: String = ""
var _download_is_binary_zip: bool = false

func _init() -> void:
	_apply_installed_patch_on_boot()

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UPDATES_DIR))
	current_status_text = "À jour (v%s)" % effective_version

	_manifest_http = HTTPRequest.new()
	_manifest_http.name = "ManifestHTTPRequest"
	_manifest_http.timeout = MANIFEST_TIMEOUT_SEC
	_manifest_http.use_threads = true
	_manifest_http.request_completed.connect(_on_manifest_request_completed)
	add_child(_manifest_http)

	_download_http = HTTPRequest.new()
	_download_http.name = "DownloadHTTPRequest"
	_download_http.timeout = DOWNLOAD_TIMEOUT_SEC
	_download_http.use_threads = true
	_download_http.request_completed.connect(_on_download_request_completed)
	add_child(_download_http)

	if not SanLutoBuildInfo.is_update_check_disabled():
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if is_inside_tree():
				check_for_updates(true)
		)

func _process(_delta: float) -> void:
	if not is_downloading or not _download_http:
		return
	var body_sz := _download_http.get_body_size()
	var dl_bytes := _download_http.get_downloaded_bytes()
	if _chunk_total > 1:
		var chunk_frac := 0.0
		if body_sz > 0:
			chunk_frac = clampf(float(dl_bytes) / float(body_sz), 0.0, 1.0)
		var overall := clampf((float(_chunk_index) + chunk_frac) / float(_chunk_total) * 100.0, 0.0, 99.0)
		download_progress.emit(overall, "Téléchargement segment %d/%d..." % [_chunk_index + 1, _chunk_total])
	elif body_sz > 0:
		var pct := clampf(float(dl_bytes) / float(body_sz) * 100.0, 0.0, 99.0)
		var mb_done := float(dl_bytes) / 1048576.0
		var mb_tot := float(body_sz) / 1048576.0
		download_progress.emit(pct, "Téléchargement : %.1f / %.1f Mo" % [mb_done, mb_tot])
	elif dl_bytes > 0:
		var mb_done2 := float(dl_bytes) / 1048576.0
		download_progress.emit(15.0, "Téléchargement : %.1f Mo reçus..." % mb_done2)

func _patch_meta_path() -> String:
	return "%s/installed_patch_%s.json" % [UPDATES_DIR, SanLutoBuildInfo.get_channel()]

func _active_patch_pck_path() -> String:
	return "%s/active_patch_%s.pck" % [UPDATES_DIR, SanLutoBuildInfo.get_channel()]

func _apply_installed_patch_on_boot() -> void:
	var meta_path := _patch_meta_path()
	if not FileAccess.file_exists(meta_path):
		return
	var f := FileAccess.open(meta_path, FileAccess.READ)
	if not f:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var meta := parsed as Dictionary
	var channel := str(meta.get("channel", ""))
	if channel != SanLutoBuildInfo.get_channel():
		return
	var eng_tag := str(meta.get("engine_version", ""))
	if eng_tag != SanLutoBuildInfo.get_engine_compat_tag():
		return
	var patch_build := int(meta.get("build_number", 0))
	if patch_build <= SanLutoBuildInfo.BUILD_NUMBER:
		return
	var pck_path := _active_patch_pck_path()
	if not FileAccess.file_exists(pck_path):
		return
	var expected_sha := str(meta.get("sha256", "")).strip_edges().to_lower()
	if expected_sha.length() != 64:
		return
	var actual_sha := FileAccess.get_sha256(pck_path).strip_edges().to_lower()
	if actual_sha != expected_sha:
		push_warning("[AutoUpdater] Empreinte SHA-256 invalide pour le patch local — ignoré.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pck_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(meta_path))
		return
	if ProjectSettings.load_resource_pack(pck_path, true):
		effective_version = str(meta.get("version", SanLutoBuildInfo.VERSION))
		effective_build_number = patch_build
	else:
		push_warning("[AutoUpdater] Échec load_resource_pack(%s)." % pck_path)

func _set_status(msg: String) -> void:
	current_status_text = msg
	status_changed.emit(msg)

func check_for_updates(silent_if_current: bool = true) -> void:
	if is_checking or is_downloading:
		return
	_silent_check = silent_if_current
	is_checking = true
	_set_status("Vérification des mises à jour...")

	var base_url := SanLutoBuildInfo.get_manifest_url()
	if not SanLutoBuildInfo.is_allowed_update_url(base_url):
		is_checking = false
		_set_status("URL de mise à jour refusée")
		if not _silent_check:
			update_error.emit("Source de mise à jour non autorisée.")
		return
	var sep := "&" if ("?" in base_url) else "?"
	var url := "%s%st=%d" % [base_url, sep, int(Time.get_unix_time_from_system())]
	var err := _manifest_http.request(url, ["Accept: application/json"])
	if err != OK:
		is_checking = false
		_set_status("Mode hors-ligne · v%s" % effective_version)
		if not _silent_check:
			update_error.emit("Impossible de contacter le serveur de mises à jour (err=%d)." % err)

func _on_manifest_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	is_checking = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_set_status("Mode hors-ligne · v%s" % effective_version)
		if not _silent_check:
			update_error.emit("Serveur de mises à jour indisponible (code %d)." % response_code)
		return

	var json_str := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_str)
	if not (parsed is Dictionary):
		_set_status("À jour (v%s)" % effective_version)
		if not _silent_check:
			update_error.emit("Manifeste de mise à jour invalide.")
		return

	var manifest := parsed as Dictionary
	var channels := manifest.get("channels", {}) as Dictionary
	var channel_key := SanLutoBuildInfo.get_channel()
	if not channels.has(channel_key) or not (channels[channel_key] is Dictionary):
		_set_status("À jour (v%s)" % effective_version)
		return

	var ch := (channels[channel_key] as Dictionary).duplicate(true)
	var remote_build := int(ch.get("build_number", 0))
	var remote_ver := str(ch.get("version", effective_version))
	var req_engine := str(ch.get("engine_version", SanLutoBuildInfo.get_engine_compat_tag()))
	if not ch.has("engine_version"):
		ch["engine_version"] = req_engine

	if remote_build > effective_build_number:
		latest_remote_info = ch
		_set_status("Mise à jour v%s disponible" % remote_ver)
		update_available.emit(latest_remote_info)
	else:
		latest_remote_info = {}
		_set_status("À jour (v%s)" % effective_version)

func start_download_update() -> void:
	if is_downloading or latest_remote_info.is_empty():
		return

	var channel := SanLutoBuildInfo.get_channel()
	var plat := SanLutoBuildInfo.get_platform_key()
	var binary_update := bool(latest_remote_info.get("binary_update", false))
	var req_engine := str(latest_remote_info.get("engine_version", SanLutoBuildInfo.get_engine_compat_tag()))
	var engine_mismatch := (req_engine != SanLutoBuildInfo.get_engine_compat_tag())

	_download_is_binary_zip = false
	_chunk_urls.clear()
	_chunk_index = 0
	_chunk_total = 0

	if (binary_update or engine_mismatch) and (plat == "macos" or plat == "windows"):
		var zip_url_key := "mac_zip_url" if plat == "macos" else "win_zip_url"
		var zip_sha_key := "mac_zip_sha256" if plat == "macos" else "win_zip_sha256"
		var z_url := str(latest_remote_info.get(zip_url_key, "")).strip_edges()
		var z_sha := str(latest_remote_info.get(zip_sha_key, "")).strip_edges().to_lower()
		if not z_url.is_empty() and z_sha.length() == 64:
			if not SanLutoBuildInfo.is_allowed_update_url(z_url):
				update_error.emit("URL de téléchargement binaire refusée.")
				return
			_download_is_binary_zip = true
			_expected_sha256 = z_sha
			_staging_zip_path = "%s/staging_%s_%s.zip" % [UPDATES_DIR, channel, plat]
			_cleanup_file(_staging_zip_path)
			_chunk_urls.append(z_url)
			_chunk_total = 1
			is_downloading = true
			_download_http.download_file = _staging_zip_path
			var err_z := _download_http.request(z_url)
			if err_z != OK:
				is_downloading = false
				update_error.emit("Impossible de démarrer le téléchargement (err=%d)." % err_z)
			return

	# Mode patch .pck rapide (direct ou découpé en chunks < 45 Mo)
	_expected_sha256 = str(latest_remote_info.get("pck_sha256", "")).strip_edges().to_lower()
	if _expected_sha256.length() != 64:
		update_error.emit("Manifeste incomplet : empreinte SHA-256 absente.")
		return

	var raw_chunks: Variant = latest_remote_info.get("pck_chunks", [])
	if raw_chunks is Array and not (raw_chunks as Array).is_empty():
		for item in (raw_chunks as Array):
			var cu := str(item).strip_edges()
			if not SanLutoBuildInfo.is_allowed_update_url(cu):
				update_error.emit("URL de segment de mise à jour non autorisée.")
				return
			_chunk_urls.append(cu)
	else:
		var single_url := str(latest_remote_info.get("pck_url", "")).strip_edges()
		if not SanLutoBuildInfo.is_allowed_update_url(single_url):
			update_error.emit("URL de mise à jour invalide ou non autorisée.")
			return
		_chunk_urls.append(single_url)

	_staging_pck_path = "%s/staging_%s.pck" % [UPDATES_DIR, channel]
	_cleanup_file(_staging_pck_path)
	_chunk_total = _chunk_urls.size()
	_chunk_index = 0
	is_downloading = true
	_request_next_pck_chunk()

func _request_next_pck_chunk() -> void:
	if _chunk_index >= _chunk_total:
		_finalize_pck_download()
		return
	var target_file := _staging_pck_path if _chunk_total == 1 else "%s.part%02d" % [_staging_pck_path, _chunk_index]
	_cleanup_file(target_file)
	_download_http.download_file = target_file
	var err := _download_http.request(_chunk_urls[_chunk_index])
	if err != OK:
		is_downloading = false
		_cleanup_staging_artifacts()
		update_error.emit("Échec de requête téléchargement (err=%d)." % err)

func _on_download_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not is_downloading:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		is_downloading = false
		_cleanup_staging_artifacts()
		update_error.emit("Téléchargement interrompu (réseau %d / HTTP %d)." % [result, response_code])
		return

	if _download_is_binary_zip:
		_finalize_binary_zip_download()
		return

	_chunk_index += 1
	_request_next_pck_chunk()

func _finalize_pck_download() -> void:
	is_downloading = false
	if _chunk_total > 1:
		var out_f := FileAccess.open(_staging_pck_path, FileAccess.WRITE)
		if not out_f:
			_cleanup_staging_artifacts()
			update_error.emit("Impossible d'assembler le fichier de mise à jour.")
			return
		for i in range(_chunk_total):
			var part_path := "%s.part%02d" % [_staging_pck_path, i]
			var in_f := FileAccess.open(part_path, FileAccess.READ)
			if not in_f:
				out_f.close()
				_cleanup_staging_artifacts()
				update_error.emit("Segment de mise à jour %d manquant." % i)
				return
			out_f.store_buffer(in_f.get_buffer(in_f.get_length()))
			in_f.close()
			_cleanup_file(part_path)
		out_f.close()

	download_progress.emit(100.0, "Vérification de l'empreinte SHA-256...")
	var actual_sha := FileAccess.get_sha256(_staging_pck_path).strip_edges().to_lower()
	if actual_sha != _expected_sha256:
		_cleanup_staging_artifacts()
		update_error.emit("Échec de vérification d'intégrité SHA-256 (fichier corrompu rejeté).")
		return

	var channel := SanLutoBuildInfo.get_channel()
	var active_abs := ProjectSettings.globalize_path(_active_patch_pck_path())
	var staging_abs := ProjectSettings.globalize_path(_staging_pck_path)
	if FileAccess.file_exists(_active_patch_pck_path()):
		DirAccess.remove_absolute(active_abs)
	var rename_err := DirAccess.rename_absolute(staging_abs, active_abs)
	if rename_err != OK:
		_cleanup_staging_artifacts()
		update_error.emit("Impossible d'installer le patch téléchargé (err=%d)." % rename_err)
		return

	var new_ver := str(latest_remote_info.get("version", effective_version))
	var new_build := int(latest_remote_info.get("build_number", effective_build_number))
	var meta := {
		"channel": channel,
		"version": new_ver,
		"build_number": new_build,
		"engine_version": str(latest_remote_info.get("engine_version", SanLutoBuildInfo.get_engine_compat_tag())),
		"sha256": _expected_sha256,
		"installed_at_unix": int(Time.get_unix_time_from_system())
	}
	var mf := FileAccess.open(_patch_meta_path(), FileAccess.WRITE)
	if not mf:
		update_error.emit("Impossible d'écrire les métadonnées de mise à jour.")
		return
	mf.store_string(JSON.stringify(meta, "\t"))
	mf.close()

	# Préchargement optionnel immédiat + redémarrage propre recommandé
	update_ready = true
	_set_status("Prêt : v%s (redémarrage requis)" % new_ver)
	update_ready_to_restart.emit(new_ver)

func _finalize_binary_zip_download() -> void:
	is_downloading = false
	download_progress.emit(100.0, "Vérification de l'empreinte SHA-256...")
	var actual_sha := FileAccess.get_sha256(_staging_zip_path).strip_edges().to_lower()
	if actual_sha != _expected_sha256:
		_cleanup_file(_staging_zip_path)
		update_error.emit("Échec de vérification SHA-256 de l'archive binaire.")
		return

	var plat := SanLutoBuildInfo.get_platform_key()
	var exe_path := OS.get_executable_path()
	var zip_abs := ProjectSettings.globalize_path(_staging_zip_path)
	var pid := OS.get_process_id()
	var new_ver := str(latest_remote_info.get("version", effective_version))

	if plat == "macos":
		# .../PetaloYCampana.app/Contents/MacOS/PetaloYCampana -> .app
		var app_dir := exe_path.get_base_dir().get_base_dir().get_base_dir()
		var parent_dir := app_dir.get_base_dir()
		var script_path := ProjectSettings.globalize_path("%s/apply_mac_update.sh" % UPDATES_DIR)
		var sf := FileAccess.open(script_path, FileAccess.WRITE)
		if sf:
			sf.store_string(
				"#!/bin/sh\n"
				+ "while kill -0 %d 2>/dev/null; do sleep 0.25; done\n" % pid
				+ "rm -rf \"%s/extracted\"\n" % ProjectSettings.globalize_path(UPDATES_DIR)
				+ "mkdir -p \"%s/extracted\"\n" % ProjectSettings.globalize_path(UPDATES_DIR)
				+ "ditto -xk \"%s\" \"%s/extracted\"\n" % [zip_abs, ProjectSettings.globalize_path(UPDATES_DIR)]
				+ "NEW_APP=$(find \"%s/extracted\" -maxdepth 2 -name \"*.app\" | head -n 1)\n" % ProjectSettings.globalize_path(UPDATES_DIR)
				+ "if [ -d \"$NEW_APP\" ]; then\n"
				+ "  rm -rf \"%s\"\n" % app_dir
				+ "  mv \"$NEW_APP\" \"%s/\"\n" % parent_dir
				+ "  xattr -cr \"%s/$(basename \"$NEW_APP\")\" 2>/dev/null || true\n" % parent_dir
				+ "  open \"%s/$(basename \"$NEW_APP\")\"\n" % parent_dir
				+ "fi\n"
				+ "rm -f \"%s\"\n" % zip_abs
			)
			sf.close()
		_pending_binary_shell = "/bin/sh"
		_pending_binary_args = PackedStringArray([script_path])
	elif plat == "windows":
		var app_dir_win := exe_path.get_base_dir()
		var script_path_win := ProjectSettings.globalize_path("%s/apply_win_update.ps1" % UPDATES_DIR)
		var sf_w := FileAccess.open(script_path_win, FileAccess.WRITE)
		if sf_w:
			sf_w.store_string(
				"$pidToWait = %d\n" % pid
				+ "while (Get-Process -Id $pidToWait -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 250 }\n"
				+ "$extDir = \"%s\\extracted\"\n" % ProjectSettings.globalize_path(UPDATES_DIR)
				+ "Remove-Item -Recurse -Force $extDir -ErrorAction SilentlyContinue\n"
				+ "Expand-Archive -Path \"%s\" -DestinationPath $extDir -Force\n" % zip_abs
				+ "Copy-Item -Path \"$extDir\\*\" -Destination \"%s\" -Recurse -Force\n" % app_dir_win
				+ "Remove-Item -Force \"%s\" -ErrorAction SilentlyContinue\n" % zip_abs
				+ "Start-Process -FilePath \"%s\"\n" % exe_path
			)
			sf_w.close()
		_pending_binary_shell = "powershell.exe"
		_pending_binary_args = PackedStringArray(["-ExecutionPolicy", "Bypass", "-File", script_path_win])

	update_ready = true
	_set_status("Prêt : v%s (redémarrage requis)" % new_ver)
	update_ready_to_restart.emit(new_ver)

func restart_to_apply_update() -> void:
	if not update_ready:
		return
	if not _pending_binary_shell.is_empty():
		OS.create_process(_pending_binary_shell, _pending_binary_args)
		get_tree().quit(0)
		return
	if not OS.has_feature("editor"):
		OS.create_process(OS.get_executable_path(), PackedStringArray(["--updated"]))
	get_tree().quit(0)

func _cleanup_file(res_or_user_path: String) -> void:
	if res_or_user_path.is_empty():
		return
	if FileAccess.file_exists(res_or_user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(res_or_user_path))

func _cleanup_staging_artifacts() -> void:
	_cleanup_file(_staging_pck_path)
	_cleanup_file(_staging_zip_path)
	for i in range(maxi(_chunk_total, 8)):
		_cleanup_file("%s.part%02d" % [_staging_pck_path, i])
