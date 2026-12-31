class_name GameSettings
extends RefCounted
## Player preferences that belong to this device, not to the account.

const PATH: String = "user://settings.json"

static var quality: String = "auto"
## Level the automatic mode settled on last time, so the next visit starts smooth.
static var auto_level: int = -1
static var touch_steering: String = "stick"
static var _loaded: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		var values: Dictionary = parsed
		quality = str(values.get("quality", quality))
		auto_level = int(values.get("auto_graphics", auto_level))
		touch_steering = str(values.get("touch_steering", touch_steering))


static func save() -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"quality": quality, "auto_graphics": auto_level, "touch_steering": touch_steering}))


static func is_touch_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
