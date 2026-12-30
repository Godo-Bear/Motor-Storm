extends SceneTree
## Checks a custom vehicle model against docs/ASSET_PIPELINE.md:
##   godot --headless --script tools/check_model.gd -- res://assets/vehicles/my_buggy.glb


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		print("Usage: godot --headless --script tools/check_model.gd -- res://path/to/model.glb")
		quit(2)
		return
	var scene: PackedScene = load(arguments[0]) as PackedScene
	if scene == null:
		print("Could not load %s (run godot --headless --import first)" % arguments[0])
		quit(2)
		return
	var model: Node = scene.instantiate()
	var problems: PackedStringArray = VehicleAssetAdapter.validate_model(model)
	for problem: String in problems:
		print("- ", problem)
	print("Ready to use." if problems.is_empty() else "%d note(s). Anything missing uses fallback art or config values." % problems.size())
	model.free()
	quit(0 if problems.is_empty() else 1)
