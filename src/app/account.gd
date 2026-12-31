class_name Account
extends Node
## Bridge to the page's sign-in dialog (web/account.js). The browser owns the password field, so
## password managers and phone keyboards work and the game never sees a password.

signal changed

var available: bool = false
var username: String = ""
## idle, saving, saved or offline.
var sync_state: String = "idle"

var _api: JavaScriptObject
var _callback: JavaScriptObject


func _ready() -> void:
	Progress.on_saved = push
	Progress.use_account("")
	if not OS.has_feature("web"):
		return
	_api = JavaScriptBridge.get_interface("overideAccount")
	if _api == null:
		return
	_callback = JavaScriptBridge.create_callback(_on_message)
	_api.listen(_callback)


func is_signed_in() -> bool:
	return username != ""


func open_dialog() -> void:
	if _api != null:
		_api.open(Progress.serialise())


func sign_out() -> void:
	if _api != null:
		_api.signOut()


func push(text: String) -> void:
	if _api != null and is_signed_in():
		_api.save(text)


func _on_message(args: Array) -> void:
	var parsed: Variant = JSON.parse_string(str(args[0]))
	if parsed is Dictionary:
		receive(parsed)


func receive(message: Dictionary) -> void:
	available = message.get("available") == true
	sync_state = str(message.get("sync", "idle"))
	var who: String = str(message.get("username", ""))
	if who != username:
		username = who
		Progress.use_account(who)
	if message.has("progress"):
		# The device may hold races driven offline, so keep whichever save got further.
		var before: String = str(message["progress"])
		Progress.merge(before)
		if is_signed_in():
			Progress.save()
	changed.emit()
