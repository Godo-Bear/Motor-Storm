extends SceneTree
## Menus, world tour, saves, uploaded models and every track. Runs beside run_tests.gd:
##   godot --headless --fixed-fps 120 --script tests/app_tests.gd [-- name_filter ...]

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	Progress.use_account("test_%d" % OS.get_process_id())
	var filters: PackedStringArray = OS.get_cmdline_user_args()
	for method: Dictionary in get_method_list():
		var title: String = method["name"]
		if not title.begins_with("test_") or (not filters.is_empty() and not Array(filters).any(func(f: String) -> bool: return title.contains(f))):
			continue
		var before: int = failures
		Progress.reset()
		await call(title)
		print("%s %s" % ["PASS" if failures == before else "FAIL", title])
	DirAccess.remove_absolute(Progress.path())
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("  FAILED: %s" % message)


func result(player_place: int) -> Array[Dictionary]:
	var ids: Array[String] = ["rosa_vega", "kit_sparrow", "dutch", "mako", "ash_lindqvist"]
	ids.insert(player_place - 1, "player")
	var rows: Array[Dictionary] = []
	for i: int in ids.size():
		rows.append({"id": ids[i], "name": ids[i], "color": Color.RED, "is_player": ids[i] == "player", "place": i + 1, "time": 60.0 + i, "best_lap": 30.0, "finished": true})
	return rows


# --- World tour -----------------------------------------------------------------------------------

func test_missing_the_podium_keeps_the_event_open() -> void:
	check(not WorldTour.record(result(4)), "fourth does not qualify")
	check(WorldTour.current_stop() == 0 and (Progress.tour["points"] as Dictionary).is_empty(), "nothing is counted")
	check(WorldTour.record(result(3)), "third qualifies")
	check(WorldTour.needs_flight() and WorldTour.location() == 0, "the next event is a flight away")
	WorldTour.arrive()
	check(not WorldTour.needs_flight() and WorldTour.location() == 1, "landed at the second stop")


func test_a_whole_tour_can_be_won() -> void:
	for i: int in WorldTour.stops().size():
		check(not WorldTour.is_done(), "tour open at stop %d" % i)
		if WorldTour.needs_flight():
			WorldTour.arrive()
		WorldTour.record(result(1))
	check(WorldTour.is_done() and Progress.tours_won == 1, "tour won")
	check(WorldTour.standings()[0]["is_player"] and WorldTour.standings()[0]["points"] == 15 * WorldTour.stops().size(), "full points")
	check(not WorldTour.record(result(1)), "a finished tour takes no more results")
	var skill: float = WorldTour.make_setup().skill
	WorldTour.start_next()
	Progress.tour["stop"] = WorldTour.stops().size() - 1
	check(WorldTour.make_setup().skill > skill, "the next tour is harder")


func test_tour_data_points_at_real_tracks() -> void:
	for stop: Dictionary in WorldTour.stops():
		check(FileAccess.file_exists("res://data/tracks/%s.json" % stop["track"]), "track for %s" % stop["id"])
	for i: int in WorldTour.stops().size() - 1:
		check(absf(float(WorldTour.stops()[i + 1]["lon"]) - float(WorldTour.stops()[i]["lon"])) < 180.0, "leg %d takes the short way round" % i)
	for entry: Dictionary in App.TRACKS:
		check(FileAccess.file_exists("res://data/tracks/%s.json" % entry["id"]), "menu track %s" % entry["id"])


# --- Saves ----------------------------------------------------------------------------------------

func test_progress_survives_saving_and_garbage() -> void:
	WorldTour.record(result(2))
	Progress.body = &"truck"
	Progress.offer_lap("milestone1", 31.5)
	var text: String = Progress.serialise()
	Progress.reset()
	check(Progress.apply(text) and Progress.body == &"truck" and Progress.best_lap("milestone1") == 31.5 and int(Progress.tour["stop"]) == 1, "round trip")
	for junk: String in ["", "[]", "nonsense", "{\"tour\":5,\"records\":[],\"body\":7,\"paint\":[],\"tours_won\":\"x\"}", "{\"tour\":{\"stop\":\"a\",\"points\":3,\"places\":{}}}"]:
		Progress.apply(junk)
		WorldTour.standings()
		check(FallbackVehicleMesh.BODIES.has(Progress.body) and Progress.tour.has("stop"), "junk is harmless: %s" % junk)


func test_merging_saves_keeps_whichever_got_further() -> void:
	Progress.offer_lap("milestone1", 40.0)
	Progress.offer_lap("erg_chebbi", 60.0)
	var cloud: String = Progress.serialise()
	Progress.reset()
	WorldTour.record(result(1))
	Progress.offer_lap("milestone1", 35.0)
	Progress.merge(cloud)
	check(int(Progress.tour["stop"]) == 1, "further tour wins")
	check(Progress.best_lap("milestone1") == 35.0 and Progress.best_lap("erg_chebbi") == 60.0, "best laps from both")


func test_accounts_do_not_share_progress() -> void:
	var guest: String = Progress._account
	WorldTour.record(result(1))
	var account: Account = Account.new()
	account.receive({"available": true, "username": guest + "_b", "progress": ""})
	check(account.is_signed_in() and int(Progress.tour["stop"]) == 0, "a new player starts fresh")
	DirAccess.remove_absolute(Progress.path())
	Progress.use_account(guest)
	check(int(Progress.tour["stop"]) == 1, "the first player's tour is untouched")
	Progress.on_saved = Callable()
	account.free()


# --- Uploaded models ------------------------------------------------------------------------------

func _box(parent: Node3D, node_name: String, at: Vector3, size: Vector3) -> void:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.name = node_name
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = size
	mesh.position = at
	parent.add_child(mesh)


## Modelled in centimetres, nose toward +Z or -Z, with everyday node names.
func _messy_car(nose: float, with_wheels: bool) -> Node3D:
	var model: Node3D = Node3D.new()
	_box(model, "Body", Vector3(30, 90, 0), Vector3(180, 80, 420))
	if with_wheels:
		for end: float in [-1.0, 1.0]:
			for side: float in [-1.0, 1.0]:
				_box(model, "wheel %s %s" % ["front" if end == nose else "back", "a" if side < 0.0 else "b"], Vector3(30 + side * 90, 35, end * 130), Vector3(25, 70, 70))
	return model


func test_messy_models_are_sorted_out() -> void:
	var config: VehicleConfig = load("res://data/vehicles/rally_buggy.tres")
	for nose: float in [-1.0, 1.0]:
		var model: Node3D = _messy_car(nose, true)
		var fitted: Node3D = CustomModel.arrange(model, config)
		var body: AABB = (fitted.get_node("ChassisMesh").get_child(0) as MeshInstance3D).get_aabb()
		check(body.size.z > 4.0 and body.size.z < 5.0 and absf(body.get_center().x) < 0.05, "scaled and centred: %s" % body)
		for corner: String in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
			var wheel: AABB = (fitted.get_node(corner).get_child(0) as MeshInstance3D).get_aabb()
			check(wheel.get_center().length() < 0.01 and absf(wheel.size.y - 0.94) < 0.01, "%s centred and sized: %s" % [corner, wheel])
		fitted.free()
		model.free()
	var one_piece: Node3D = _messy_car(1.0, false)
	var whole: Node3D = CustomModel.arrange(one_piece, config)
	check(whole.get_node("Wheel_FL").get_child_count() == 0, "a one-piece model gets no second set of wheels")
	check(absf((whole.get_node("ChassisMesh").get_child(0) as MeshInstance3D).get_aabb().position.y - CustomModel.GROUND_HEIGHT) < 0.02, "it stands on the ground")
	whole.free()
	one_piece.free()


func test_every_body_builds() -> void:
	var base: VehicleConfig = load("res://data/vehicles/rally_buggy.tres")
	for body: StringName in CustomModel.all_bodies():
		var car: VehicleController = VehicleController.new()
		car.config = base.duplicate()
		car.config.body = body
		root.add_child(car)
		check(car.wheel_states().size() == 4 and car.assets.wheel_node(&"Wheel_FL") != null, "%s" % body)
		car.free()


# --- Touch ----------------------------------------------------------------------------------------

func test_touch_controls_press_the_same_actions() -> void:
	PlayerInput.register_actions()
	var pads: TouchControls = TouchControls.new()
	root.add_child(pads)
	pads.size = Vector2(1600, 900)
	pads._layout()
	pads._press(0, pads.pad_center(&"boost"))
	check(Input.is_action_pressed(&"boost") and Input.is_action_pressed(&"throttle"), "boost also holds the gas")
	pads._press(1, Vector2(300, 600))
	pads._drag(1, Vector2(300 + TouchControls.STICK_REACH, 600))
	check(Input.get_action_strength(&"steer_right") > 0.95, "stick steers")
	pads._drag(0, pads.pad_center(&"gas"))
	check(not Input.is_action_pressed(&"boost") and Input.is_action_pressed(&"throttle"), "thumb rolls from boost to gas")
	pads._release(1)
	pads._release(0)
	check(not Input.is_action_pressed(&"throttle") and Input.get_action_strength(&"steer_right") == 0.0, "letting go lets go")
	pads._press(0, pads.pad_center(&"gas"))
	pads.free()
	check(not Input.is_action_pressed(&"throttle"), "leaving the race never sticks the gas")


# --- Tracks ---------------------------------------------------------------------------------------

func test_every_track_builds_with_a_drivable_road() -> void:
	for entry: Dictionary in App.TRACKS:
		var setup: RaceSetup = RaceSetup.new()
		setup.track_file = "res://data/tracks/%s.json" % entry["id"]
		var game: RaceGame = (load("res://scenes/race.tscn") as PackedScene).instantiate()
		game.setup = setup
		root.add_child(game)
		while not game.is_ready:
			await process_frame
		var steepest: float = 0.0
		var route: TrackRoute = game.track.route
		for i: int in route.points.size():
			var next: Vector3 = route.points[(i + 6) % route.points.size()]
			var here: Vector3 = route.points[i]
			steepest = maxf(steepest, absf(game.track.height_at(next.x, next.z) - game.track.height_at(here.x, here.z)) / Vector2(next.x - here.x, next.z - here.z).length())
		check(steepest < 0.75, "%s: steepest %.2f" % [entry["id"], steepest])
		check(game.race.gates.size() >= 4 and route.length > 800.0, "%s: gates and length" % entry["id"])
		for gate: Dictionary in game.race.gates:
			var center: Vector3 = gate["center"]
			var on_road: Vector3 = route.position_at(route.closest_distance(center))
			check(Vector2(on_road.x - center.x, on_road.z - center.z).length() < (gate["half_width"] as float), "%s: %s spans the road" % [entry["id"], gate["name"]])
		game.free()
		await process_frame
