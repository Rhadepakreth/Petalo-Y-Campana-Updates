class_name SanLutoBuildInfo
extends RefCounted

const VERSION := "1.0.1"
const BUILD_NUMBER := 2
const GIT_REPO_URL := "https://github.com/Rhadepakreth/Petalo-Y-Campana-Updates"
const DEFAULT_MANIFEST_URL := "https://raw.githubusercontent.com/Rhadepakreth/Petalo-Y-Campana-Updates/main/updates/manifest.json"

static func _all_cli_args() -> PackedStringArray:
	var out := PackedStringArray()
	out.append_array(OS.get_cmdline_args())
	out.append_array(OS.get_cmdline_user_args())
	return out

static func is_beta_edition() -> bool:
	if OS.has_feature("beta_client"):
		return true
	for arg in _all_cli_args():
		if arg == "--beta-client":
			return true
	return false

static func get_channel() -> String:
	return "beta" if is_beta_edition() else "full"

static func get_edition_label() -> String:
	return "ÉDITION BÊTA" if is_beta_edition() else "ÉDITION COMPLÈTE"

static func get_platform_key() -> String:
	var os_name := OS.get_name().to_lower()
	if os_name == "macos":
		return "macos"
	if os_name == "windows":
		return "windows"
	return os_name

static func is_update_check_disabled() -> bool:
	for arg in _all_cli_args():
		if arg == "--no-update-check":
			return true
	return false

static func is_allowed_update_url(url: String) -> bool:
	var trimmed := url.strip_edges()
	if trimmed.is_empty():
		return false
	if trimmed.begins_with("http://127.0.0.1:") or trimmed.begins_with("http://127.0.0.1/"):
		return true
	if trimmed.begins_with("http://localhost:") or trimmed.begins_with("http://localhost/"):
		return true
	if trimmed.begins_with("https://raw.githubusercontent.com/"):
		return true
	if trimmed.begins_with("https://github.com/"):
		return true
	if trimmed.begins_with("https://objects.githubusercontent.com/"):
		return true
	if trimmed.begins_with("https://release-assets.githubusercontent.com/"):
		return true
	return false

static func get_manifest_url() -> String:
	for arg in _all_cli_args():
		if arg.begins_with("--manifest-url="):
			var candidate := arg.substr("--manifest-url=".length()).strip_edges()
			if is_allowed_update_url(candidate):
				return candidate
	return DEFAULT_MANIFEST_URL

static func get_engine_compat_tag() -> String:
	var vi := Engine.get_version_info()
	return "%d.%d.%d" % [int(vi.get("major", 4)), int(vi.get("minor", 7)), int(vi.get("patch", 0))]
