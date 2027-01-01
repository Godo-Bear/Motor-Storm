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
		check(VehicleClasses.has(Progress.body) and Progress.tour.has("stop"), "junk is harmless: %s" % junk)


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
	check(absf((whole.get_node("ChassisMesh").get_child(0) as MeshInstance3D).get_aabb().position.y - config.standing_hub_height() + config.axles[0].wheel_radius) < 0.02, "it stands on the ground")
	whole.free()
	one_piece.free()


func test_models_fit_every_class() -> void:
	for id: StringName in VehicleClasses.ids():
		var config: VehicleConfig = VehicleClasses.config(id)
		var model: Node3D = Node3D.new()
		_box(model, "Body", Vector3(0, 90, 0), Vector3(60, 80, 420))
		var base: float = config.axles[-1].mount.z - config.axles[0].mount.z
		for axle: AxleConfig in config.axles:
			var along: float = (axle.mount.z - config.axles[0].mount.z) / base * 280.0 - 140.0
			for wheel_name: StringName in axle.wheel_names:
				var side: float = 0.0 if axle.wheel_names.size() == 1 else (-90.0 if wheel_name.ends_with("L") else 90.0)
				_box(model, "wheel_%s_%s" % ["front" if along < 0.0 else "rear", wheel_name], Vector3(side, 35, along), Vector3(25, 70, 70))
		var fitted: Node3D = CustomModel.arrange(model, config)
		var chassis: AABB = (fitted.get_node("ChassisMesh").get_child(0) as MeshInstance3D).get_aabb()
		check(absf(chassis.size.z - base * 1.5) < 0.05, "%s: as long as its class: %s" % [id, chassis])
		for axle: AxleConfig in config.axles:
			for wheel_name: StringName in axle.wheel_names:
				var holder: Node = fitted.get_node(String(wheel_name))
				check(holder.get_child_count() == 1 and absf((holder.get_child(0) as MeshInstance3D).get_aabb().size.y - axle.wheel_radius * 2.0) < 0.01, "%s: %s is its own wheel" % [id, wheel_name])
		fitted.free()
		model.free()


func test_old_cars_wait_on_every_track() -> void:
	for track_name: String in ["milestone1", "amazon_mudline", "erg_chebbi", "kalgoorlie_superpit", "lofoten_climb", "niseko_whiteout", "rustback_after_dark"]:
		var data: Dictionary = TrackBuilder.load_track("res://data/tracks/%s.json" % track_name)
		var route: TrackRoute = TrackRoute.new(data["route"])
		check((data["junk"] as Array).size() >= 2, "%s has rows of old cars" % track_name)
		for row: Dictionary in data["junk"]:
			var near: Array = row["near"]
			var along: float = route.closest_distance(Vector3(near[0], 0, near[1]))
			var half: float = route.widths[route.index_at(along)]
			var inner: float = absf(float(row["side"])) - JunkYard.settings().size.z * 0.5
			check(inner + half > 10.0, "%s: light cars get past the row at %s, %.1f m" % [track_name, near, inner + half])


func test_old_cars_fold_under_heavy_vehicles_only() -> void:
	for body: StringName in [&"monster", &"bike"]:
		var setup: RaceSetup = RaceSetup.new()
		setup.drivers[0].body = body
		var game: RaceGame = await load_race(setup)
		game.race.start(false)
		var car: VehicleController = game.vehicle
		var row: JunkYard.Row = game.junk.rows[0]
		var heading: Vector3 = game.track.route.heading_at(row.from + row.length * 0.5)
		var driver: ScriptedInput = ScriptedInput.new()
		game.add_child(driver)
		driver.script_callback = func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void: frame.throttle = 0.6
		car.input_provider = driver
		var crunches: Array[int] = [0]
		car.crunched.connect(func(_point: Vector3) -> void: crunches[0] += 1)
		var crashes: Array[String] = []
		car.crashed.connect(func(cause: String) -> void: crashes.append(cause))
		var where: Transform3D = game.track.sampler.settle_on_ground(Transform3D(Basis.looking_at(heading), row.cars[0].global_position - heading * 12.0), car.ride_height() - car.parked_sag())
		car.restart(where)
		car.place(where, 18.0)
		car._protection = 0.0
		for i: int in 80:
			await physics_frame
		if body == &"monster":
			check(crunches[0] == row.cars.size() and row.standing == 0, "the monster truck flattens the whole row: %d" % crunches[0])
			check(crashes.is_empty() and car.forward_speed() > 15.0, "and hardly slows down: %.1f m/s" % car.forward_speed())
			car.place(game.spawn_transform().translated(Vector3(0, 0, 60)))
			row.quiet_for = JunkYard.settings().restock_time
			for i: int in 3:
				await physics_frame
			var is_near: bool = car.global_position.distance_to(row.middle) < JunkYard.settings().restock_distance
			check(row.standing == (0 if is_near else row.cars.size()), "fresh wrecks arrive only while nobody is near")
			game.junk.reset()
			check(row.standing == row.cars.size() and not row.cars[0].is_flat, "a new race starts with whole ones")
		else:
			check(crunches[0] == 0 and row.standing == row.cars.size(), "a bike cannot crush them")
			check(crashes == ["THROWN OFF"], "hitting one throws the rider off: %s" % [crashes])
		game.queue_free()
		await process_frame


func test_every_body_builds() -> void:
	for body: StringName in CustomModel.all_bodies():
		for light: bool in [false, true]:
			var car: VehicleController = VehicleController.new()
			car.config = VehicleClasses.config(body)
			car.is_light = light
			root.add_child(car)
			var wheels: int = 0
			for axle: AxleConfig in car.config.axles:
				for wheel_name: StringName in axle.wheel_names:
					wheels += 1
					check(car.assets.wheel_node(wheel_name) != null, "%s has %s" % [body, wheel_name])
			check(car.wheel_states().size() == wheels, "%s: %d wheels" % [body, wheels])
			check(car.assets.has_rider() == (body in [&"bike", &"atv"]), "%s: rider in the open" % body)
			var lowest: float = INF
			for axle: AxleConfig in car.config.axles:
				lowest = minf(lowest, axle.mount.y - axle.wheel_radius)
				check(car.config.wheel_guard_height - car.config.wheel_guard_radius > lowest - 0.05, "%s: nothing hangs below a squeezed wheel" % body)
			car.free()


func test_vehicle_classes_are_complete() -> void:
	var last: float = 0.0
	for id: StringName in VehicleClasses.ids():
		var row: Dictionary = VehicleClasses.row(id)
		var made: VehicleConfig = VehicleClasses.config(id)
		check(FallbackVehicleMesh.BODIES.has(id) and made.body == id, "%s has art" % id)
		check(made.mass >= last, "%s: listed by weight" % id)
		last = made.mass
		for stat: String in GaragePage.STATS:
			check(row["stats"].has(stat) and int(row["stats"][stat]) in range(1, 6), "%s: %s" % [id, stat])
	check(VehicleClasses.config(&"never_heard_of_it").mass == VehicleClasses.config(&"buggy").mass, "unknown bodies drive like the buggy")
	check(GaragePage.body_title(&"bigrig") == "BIG RIG" and GaragePage.body_note(&"bike") != "", "the garage has words for them")


func test_every_race_mixes_light_and_heavy() -> void:
	for row: Dictionary in App.TRACKS:
		var pack: Array[RivalConfig] = RaceSetup.load_pack("res://data/tracks/%s.json" % row["id"])
		var light: int = 0
		var heavy: int = 0
		var seen: Dictionary[StringName, bool] = {}
		for who: RivalConfig in pack:
			seen[who.body] = true
			var mass: float = VehicleClasses.config(who.body).mass
			light += 1 if mass < 600.0 else 0
			heavy += 1 if mass > 2400.0 else 0
		check(pack.size() == 5 and seen.size() == 5 and light >= 1 and heavy >= 1, "%s: %s" % [row["id"], seen.keys()])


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

func load_race(setup: RaceSetup) -> RaceGame:
	var game: RaceGame = (load("res://scenes/race.tscn") as PackedScene).instantiate()
	game.setup = setup
	root.add_child(game)
	while not game.is_ready:
		await process_frame
	return game


## Waits in units of 1/120 s, whatever rate the physics runs at.
func ticks(count: int) -> void:
	for i: int in maxi(count * Engine.physics_ticks_per_second / 120, 1):
		await physics_frame


## Follows a path in small steps, as if it had been driven.
func _follow(race: RaceManager, path: PackedVector3Array) -> void:
	for i: int in path.size() - 1:
		var steps: int = maxi(ceili(path[i].distance_to(path[i + 1])), 1)
		for k: int in steps:
			race.check_gates(race.racers[0], path[i].lerp(path[i + 1], float(k) / steps), path[i].lerp(path[i + 1], float(k + 1) / steps))


## Shortcuts finish the lap with a time; turning circles at the finish line does not.
func _check_laps(id: String, race: RaceManager, route: TrackRoute) -> void:
	var racer: RacerProgress = race.racers[0]
	var count: int = race.gates.size()
	var seen: Array[int] = []
	var times: Array[float] = []
	race.gate_passed.connect(func(_who: RacerProgress, index: int) -> void: seen.append(index))
	race.lap_completed.connect(func(_who: RacerProgress, time: float, _best: bool) -> void: times.append(time))
	var finish: Vector3 = race.gates[0]["center"]
	var forward: Vector3 = race.gates[0]["forward"]
	var before: Vector3 = finish - forward * 12.0
	var after: Vector3 = finish + forward * 12.0

	racer.reset()
	var whole: PackedVector3Array = [before]
	var start: int = route.index_at(route.closest_distance(finish)) + 4
	for i: int in route.points.size():
		whole.append(route.points[(start + i) % route.points.size()])
	whole.append(after)
	_follow(race, whole)
	var order: Array[int] = []
	order.assign(range(1, count))
	order.append(0)
	check(seen == order and racer.lap == 2 and racer.gates_passed == count, "%s: the road passes every gate once: %s" % [id, seen])

	racer.reset()
	racer.lap_time = 33.0
	times.clear()
	var beside: Vector3 = (race.gates[0]["right"] as Vector3) * (float(race.gates[0]["half_width"]) + 10.0)
	var circles: PackedVector3Array = []
	for i: int in 5:
		circles.append_array([before, after, after + beside, before + beside])
	_follow(race, circles)
	circles.reverse()
	_follow(race, circles)
	check(times.is_empty() and racer.lap == 1, "%s: circling the finish line gets nowhere" % id)
	racer.gates_driven.assign([count - 1])
	racer.next_gate = 0
	_follow(race, [before, after])
	check(times.is_empty() and racer.next_gate == 1, "%s: neither does one checkpoint, and the arrow goes back to a missed one" % id)

	racer.reset()
	racer.lap_time = 33.0
	var cut: PackedVector3Array = [after]
	for index: int in [1, count - 1]:
		cut.append_array([race.gates[index]["center"] - race.gates[index]["forward"], race.gates[index]["center"] + race.gates[index]["forward"]])
	cut.append_array([before, after])
	_follow(race, cut)
	check(times == ([33.0] as Array[float]) and racer.gates_passed == count, "%s: a shortcut finishes with a time: %s, %d gates" % [id, times, racer.gates_passed])


func test_every_track_builds_with_a_drivable_road() -> void:
	for entry: Dictionary in App.TRACKS:
		var setup: RaceSetup = RaceSetup.new()
		setup.track_file = "res://data/tracks/%s.json" % entry["id"]
		var game: RaceGame = await load_race(setup)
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
		_check_laps(entry["id"], game.race, route)
		game.free()
		await process_frame


# --- Money and upgrades ---------------------------------------------------------------------------

func test_upgrades_cost_money_and_end_at_the_top() -> void:
	check(not Upgrades.buy("engine") and Progress.upgrade_level("engine") == 0, "nothing without money")
	Economy.pay(100000)
	var spent: int = 0
	for level: int in Upgrades.max_level():
		spent += Upgrades.price("engine")
		check(Upgrades.buy("engine"), "level %d" % (level + 1))
	check(Upgrades.price("engine") < 0 and not Upgrades.buy("engine"), "the top level is the end")
	check(Progress.credits == 100000 - spent and Progress.earned == 100000, "%d credits left" % Progress.credits)
	check(not Upgrades.buy("wings"), "no such part")


func test_upgrades_change_a_copy_of_the_car() -> void:
	var base: VehicleConfig = load("res://data/vehicles/rally_buggy.tres")
	var before: float = base.heat.boost_acceleration
	var damping: float = base.axles[0].bump_damping
	var tuned: VehicleConfig = Upgrades.tuned(base, Upgrades.uniform(5))
	check(tuned.heat.boost_acceleration > before and tuned.tires.mu_lateral > base.tires.mu_lateral, "better numbers")
	check(tuned.axles[0].bump_damping > damping, "axles too")
	check(base.heat.boost_acceleration == before and base.axles[0].bump_damping == damping, "the original is untouched")
	var cleaned: Dictionary = Upgrades.clean({"engine": 99, "tires": -3, "wings": 2, "nitro": "x"})
	check(cleaned["engine"] == 5 and int(cleaned.get("tires", 0)) == 0 and not cleaned.has("wings") and not cleaned.has("nitro"), "junk levels are cleaned: %s" % cleaned)


func test_prizes_reward_better_results() -> void:
	var last: int = 1 << 30
	for place: int in range(1, 7):
		var prize: int = Economy.total(Economy.race_payout(place, true, false, 1.0, 0, false))
		check(prize < last and prize > 0, "place %d pays %d" % [place, prize])
		last = prize
	check(Economy.total(Economy.race_payout(1, true, true, 1.0, 0, false)) > Economy.total(Economy.race_payout(1, true, false, 1.0, 0, false)), "the tour pays more")
	check(Economy.total(Economy.race_payout(3, true, false, 1.0, 4, true)) > Economy.total(Economy.race_payout(3, true, false, 1.0, 0, false)), "stunts and records pay")
	check(Economy.medal_payout(3, 0) > Economy.medal_payout(3, 3) and Economy.medal_payout(0, 0) == 0, "a new medal pays most")
	check(Economy.format(1234567) == "1,234,567 CR", Economy.format(1234567))


func test_money_survives_saving_and_merging() -> void:
	Economy.pay(3000)
	Upgrades.buy("tires")
	Progress.offer_stunt("canyon_jam", 2, 8000)
	var cloud: String = Progress.serialise()
	var left: int = Progress.credits
	Progress.reset()
	Economy.pay(500)
	Progress.offer_stunt("canyon_jam", 1, 3000)
	Progress.merge(cloud)
	check(Progress.credits == left and Progress.upgrade_level("tires") == 1, "the save that earned more wins")
	check(Progress.stunt_medal("canyon_jam") == 2 and Progress.stunt_score("canyon_jam") == 8000, "best medal kept")
	Progress.apply("{\"credits\":-5,\"earned\":\"x\",\"upgrades\":[1],\"stunts\":{\"canyon_jam\":4}}")
	check(Progress.credits >= 0 and Progress.upgrade_level("tires") == 0 and Progress.stunt_medal("canyon_jam") == 0, "junk is harmless")


# --- Stunts ---------------------------------------------------------------------------------------

func test_stunt_events_open_in_order() -> void:
	check(StuntEvents.is_open(0) and not StuntEvents.is_open(1), "only the first is open")
	Progress.offer_stunt(StuntEvents.all()[0]["id"], 1, 3000)
	check(StuntEvents.is_open(1) and not StuntEvents.is_open(2), "a medal opens the next")
	for event: Dictionary in StuntEvents.all():
		check(FileAccess.file_exists("res://data/tracks/%s.json" % event["track"]), "park for %s" % event["id"])
		check(StuntJudge.medal_for(int(event["targets"][0]) - 1, event) == 0 and StuntJudge.medal_for(int(event["targets"][2]), event) == 3, "targets of %s" % event["id"])
	var rules: Dictionary = StuntEvents.scoring()
	check(StuntJudge.rate(Vector3i(2, 0, 0), 2.0, rules) > StuntJudge.rate(Vector3i(1, 0, 0), 2.0, rules), "two flips beat one")


func test_a_flip_scores_in_every_stunt_park() -> void:
	for i: int in StuntEvents.all().size():
		var game: RaceGame = await load_race(StuntEvents.make_setup(i))
		var car: VehicleController = game.vehicle
		var driver: ScriptedInput = ScriptedInput.new()
		game.add_child(driver)
		game.begin_race()
		await ticks(500)
		car.input_provider = driver
		driver.script_callback = func(_tick: int, vehicle: VehicleController, frame: InputFrame) -> void:
			frame.throttle = 0.7
			if vehicle.is_airborne():
				frame.air_pitch = 1.0 if vehicle.stunts.rotation.x < TAU - 2.2 else 0.0
		var ramp: Dictionary = game.track.data["stamps"].filter(func(s: Dictionary) -> bool: return s["type"] == "kicker")[0]
		var forward: Vector3 = TrackBuilder.heading_vector(ramp["heading_deg"])
		var at: Vector3 = Vector3(ramp["x"], 0, ramp["z"]) - forward * (float(ramp["length"]) * 0.5 + 12.0)
		var where: Transform3D = game.track.sampler.settle_on_ground(Transform3D(Basis.looking_at(forward), at), car.ride_height())
		car.restart(where)
		car.place(where, 32.0)
		var judge: StuntJudge = game.seats[0].judge
		await ticks(480)
		check(judge.best_trick == "BACKFLIP" and judge.score >= 400, "%s: %s for %d" % [StuntEvents.all()[i]["id"], judge.best_trick, judge.score])
		game.free()
		await process_frame


# --- Tracks that change ---------------------------------------------------------------------------

func test_wheels_dig_ruts() -> void:
	var wear: TrackWear = TrackWear.new(100.0)
	for pass_number: int in 12:
		wear.dig(1, Vector3(10.0, 0.0, 5.0))
		wear.dig(1, Vector3(20.0, 0.0, 5.0))
	check(wear.at(Vector3(10.0, 0.0, 5.0)) > 0.02 and wear.at(Vector3(-40.0, 0.0, 5.0)) == 0.0, "worn where driven: %.3f" % wear.at(Vector3(10.0, 0.0, 5.0)))
	wear.dig(1, Vector3(900.0, 0.0, 900.0))
	wear.clear()
	check(wear.at(Vector3(10.0, 0.0, 5.0)) == 0.0, "a new race starts fresh")


func test_tracks_change_as_the_race_goes_on() -> void:
	for id: String in ["milestone1", "amazon_mudline", "niseko_whiteout"]:
		var setup: RaceSetup = RaceSetup.new()
		setup.track_file = "res://data/tracks/%s.json" % id
		var game: RaceGame = await load_race(setup)
		var plan: Dictionary = game.track.data["evolution"]
		var news: Array[String] = []
		game.evolution.announced.connect(func(title: String, _detail: String) -> void: news.append(title))
		game.race.start(false)
		await ticks(5)
		var closed: int = game.track.closed_detours.size()
		check(news.is_empty() and game.evolution.storm == 0.0 and closed == (plan.get("blasts", []) as Array).size(), "%s starts calm" % id)
		game.racer.gates_passed = game.race.lap_count * game.race.gates.size() - 1
		await ticks(120 * 25)
		check(game.track.closed_detours.is_empty() and (closed == 0 or news.has("SHORTCUT OPEN")), "%s opens its shortcuts" % id)
		if plan.has("storm"):
			check(game.evolution.storm > 0.9 and game.track.sampler.weather_grip < 1.0, "%s: storm %.2f" % [id, game.evolution.storm])
		game.evolution.reset()
		check(game.evolution.storm == 0.0 and game.track.closed_detours.size() == closed, "%s resets" % id)
		game.free()
		await process_frame


func test_explosions_hurt_cars_nearby() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.rivals = RaceSetup.load_pack(setup.track_file).slice(0, 3)
	for who: RivalConfig in setup.rivals:
		who.body = &"buggy"
	var game: RaceGame = await load_race(setup)
	game.begin_race()
	await ticks(400)
	var middle: Transform3D = game.vehicle.global_transform
	var places: Array[Vector3] = [Vector3(2.8, 0, 0), Vector3(0, 0, 7.0), Vector3(0, 0, 25.0)]
	for i: int in 3:
		var car: VehicleController = game.rivals[i]
		car.input_provider = null
		car.restart(game.track.sampler.settle_on_ground(middle.translated_local(places[i]), car.ride_height()))
		car._protection = 0.0
	game.vehicle.explode()
	await ticks(4)
	check(game.rivals[0].is_wrecked(), "right beside it: wrecked, damage %.2f" % game.rivals[0].damage_system.damage)
	check(not game.rivals[1].is_wrecked() and game.rivals[1].damage_system.damage > 0.2, "a little away: hurt %.2f" % game.rivals[1].damage_system.damage)
	check(game.rivals[2].damage_system.damage == 0.0, "far away: fine")
	# Online, only the owner of a car may hurt it.
	var remote: VehicleController = game.rivals[2]
	remote.puppet = NetPuppet.new()
	remote.take_blast(Vector3.UP, 1.0)
	check(remote.damage_system.damage == 0.0 and not remote.is_wrecked(), "remote cars are left to their owner")
	game.free()
	await process_frame


# --- Two players and online -----------------------------------------------------------------------

func test_heavy_vehicles_flatten_light_ones() -> void:
	for pair: Array in [[&"monster", &"buggy", true], [&"bigrig", &"bike", true], [&"rally", &"buggy", false], [&"monster", &"bigrig", false]]:
		var setup: RaceSetup = RaceSetup.new()
		setup.drivers[0].body = pair[0]
		var who: RivalConfig = RivalConfig.new()
		who.body = pair[1]
		setup.rivals.append(who)
		var game: RaceGame = await load_race(setup)
		var car: VehicleController = game.vehicle
		var other: VehicleController = game.rivals[0]
		var foot: ScriptedInput = ScriptedInput.new()
		game.add_child(foot)
		foot.script_callback = func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void: frame.throttle = 0.6
		car.controls_enabled = true
		other.input_provider = InputProvider.new()
		var side: float = 1.0 if pair[1] == &"bike" else 0.0
		for each: Array in [[car, 60.0, 0.0, 18.0], [other, 42.0, side, 0.0]]:
			var placed: VehicleController = each[0]
			var where: Transform3D = game.track.sampler.settle_on_ground(Transform3D(Basis.IDENTITY, Vector3(-130 + float(each[2]), 0, each[1])), placed.ride_height() - placed.parked_sag())
			placed.restart(where)
			placed.place(where, each[3])
		car.input_provider = foot
		await ticks(4)
		other._protection = 0.0
		var hits: Array[int] = [0]
		car.flattened.connect(func(_who: VehicleController) -> void: hits[0] += 1)
		await ticks(220)
		var said: String = "%s over %s" % [pair[0], pair[1]]
		check(car.can_crush(other) == pair[2], "%s: weight decides" % said)
		check(other.assets.is_flat == pair[2] and hits[0] == (1 if pair[2] else 0), "%s: flat %s, counted %d" % [said, other.assets.is_flat, hits[0]])
		if pair[2]:
			check(other.is_wrecked() and not car.is_wrecked() and car.global_position.z < other.global_position.z, "%s: rolls on" % said)
			await ticks(600)
			check(not other.assets.is_flat and not other.is_wrecked(), "%s: the next life is round again" % said)
		game.queue_free()
		await process_frame


func test_bikes_stay_up_and_lean() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.drivers[0].body = &"bike"
	var game: RaceGame = await load_race(setup)
	var car: VehicleController = game.vehicle
	var foot: ScriptedInput = ScriptedInput.new()
	game.add_child(foot)
	car.input_provider = foot
	car.controls_enabled = true
	await ticks(200)
	check(car.global_transform.basis.y.y > 0.97, "stands still without falling over")
	foot.script_callback = func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void:
		frame.throttle = 0.7
		frame.steer = 0.4
	await ticks(200)
	check(not car.is_wrecked() and car.linear_velocity.length() > 8.0, "drives a bend at %.1f m/s" % car.linear_velocity.length())
	check(absf(car.balance.lean) > 0.08, "leans %.2f rad into it" % car.balance.lean)
	game.queue_free()
	await process_frame


func test_split_screen_keeps_two_players_apart() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.mode = RaceSetup.Mode.SPLIT
	setup.drivers.clear()
	setup.drivers.append(RaceSetup.Driver.make("PLAYER 1", &"buggy", Color.RED, {}, &"wasd"))
	setup.drivers.append(RaceSetup.Driver.make("PLAYER 2", &"rally", Color.BLUE, {}, &"arrows"))
	var game: RaceGame = await load_race(setup)
	check(game.seats.size() == 2 and game.seats[0].input != game.seats[1].input, "a seat each")
	game.begin_race()
	await ticks(500)
	var start: Vector3 = game.seats[0].vehicle.global_position
	var other: Vector3 = game.seats[1].vehicle.global_position
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_UP
	key.physical_keycode = KEY_UP
	key.pressed = true
	Input.parse_input_event(key)
	await ticks(240)
	check(game.seats[0].vehicle.global_position.distance_to(start) < 1.0, "player one stays put")
	check(game.seats[1].vehicle.global_position.distance_to(other) > 5.0, "player two drives")
	key.pressed = false
	Input.parse_input_event(key)
	game.free()
	await process_frame


func test_old_cars_in_split_screen() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.mode = RaceSetup.Mode.SPLIT
	setup.drivers.clear()
	setup.drivers.append(RaceSetup.Driver.make("PLAYER 1", &"buggy", Color.RED, {}, &"wasd"))
	setup.drivers.append(RaceSetup.Driver.make("PLAYER 2", &"monster", Color.BLUE, {}, &"arrows"))
	var who: RivalConfig = RivalConfig.new()
	who.body = &"bigrig"
	setup.rivals.append(who)
	var game: RaceGame = await load_race(setup)
	game.begin_race()
	await ticks(480)
	# No pictures here, so ask the rule itself who would see a rival's sparks.
	var effects: VehicleVfx = VehicleVfx.new()
	for seat: Seat in game.seats:
		effects.viewers.append(seat.vehicle)
	var row: JunkYard.Row = game.junk.rows[1]
	var heading: Vector3 = game.track.route.heading_at(row.from + row.length * 0.5)
	var right: Vector3 = heading.cross(Vector3.UP)
	# [who crushes, who watches beside the row]
	for pair: Array in [[game.seats[1].vehicle, null], [game.rivals[0], game.seats[1].vehicle], [game.rivals[0], null]]:
		for car: VehicleController in [game.seats[0].vehicle, game.seats[1].vehicle, game.rivals[0]]:
			car.input_provider = null
			car.restart(game.spawn_transform())
		if pair[1] != null:
			var beside: VehicleController = pair[1]
			beside.restart(game.track.sampler.settle_on_ground(Transform3D(Basis.looking_at(heading), row.middle - heading * 16.0 - right * signf(row.left + row.right) * 5.0), beside.ride_height()))
		var heavy: VehicleController = pair[0]
		var from: Transform3D = game.track.sampler.settle_on_ground(Transform3D(Basis.looking_at(heading), row.cars[0].global_position - heading * 12.0), heavy.ride_height() - heavy.parked_sag())
		heavy.restart(from)
		heavy.place(from, 18.0)
		await ticks(150)
		check(row.standing == 0, "%s flattens the row, %d left" % [heavy.name, row.standing])
		if heavy == game.rivals[0]:
			check(effects.is_watched(row.middle) == (pair[1] != null), "sparks show when either player is near, and only then")
		game.junk.reset()
	effects.free()
	game.free()
	await process_frame


func test_split_screen_hands_out_controls() -> void:
	check(SplitPage.default_controls([] as Array[int]) == ([&"wasd", &"arrows"] as Array[StringName]), "one keyboard")
	check(SplitPage.default_controls([3] as Array[int]) == ([&"wasd", &"pad3"] as Array[StringName]), "keyboard and pad")
	check(SplitPage.default_controls([0, 1] as Array[int]) == ([&"pad0", &"pad1"] as Array[StringName]), "two pads")


func test_car_states_survive_the_wire() -> void:
	var sent: CarState = CarState.new()
	sent.id = 11
	sent.position = Vector3(123.45, -6.7, 890.1)
	sent.rotation = Quaternion(Vector3(1, 2, 3).normalized(), 1.1)
	sent.velocity = Vector3(30.0, -4.0, 12.0)
	sent.gates_passed = 17
	sent.score = 123456
	sent.boosting = true
	var bytes: PackedByteArray = CarState.pack([sent, sent] as Array[CarState])
	var got: Array[CarState] = CarState.unpack(bytes)
	check(bytes.size() == 2 * CarState.SIZE and got.size() == 2, "%d bytes" % bytes.size())
	check(got[1].id == 11 and got[1].gates_passed == 17 and got[1].score == 123456 and got[1].boosting and not got[1].airborne, "facts")
	check(got[1].position.distance_to(sent.position) < 0.01 and got[1].velocity.distance_to(sent.velocity) < 0.05 and got[1].rotation.angle_to(sent.rotation) < 0.01, "motion")
	var noise: RandomNumberGenerator = RandomNumberGenerator.new()
	noise.seed = 5
	for i: int in 200:
		var junk: PackedByteArray = PackedByteArray()
		for b: int in noise.randi_range(0, 120):
			junk.append(noise.randi() & 255)
		for state: CarState in CarState.unpack(junk):
			check(state.position.is_finite() and state.rotation.is_finite() and state.velocity.is_finite() and state.velocity.length() < 400.0, "junk stays finite")


func test_rooms_hand_over_only_safe_values() -> void:
	var rows: Array[Dictionary] = OnlineHub.read_grid([{"id": 10, "bot": true, "name": ""}, {"id": 2, "name": "A name far too long for this", "body": "../secret", "paint": "zzz", "levels": {"engine": 50}}])
	check(rows[0]["bot"] and rows[1]["body"] == &"buggy" and (rows[1]["name"] as String).length() <= 16, "cleaned")
	check(int(rows[1]["levels"]["engine"]) <= Upgrades.max_level(), "levels within range")
	var setup: RaceSetup = OnlineHub.make_setup({"kind": "stunt", "track": "stunt_dunes", "laps": 3, "bots": true, "tuned": false}, null, "Ann")
	check(setup.is_stunt() and setup.mode == RaceSetup.Mode.ONLINE and setup.drivers[0].levels.is_empty(), "stunt battle, equal cars")


func test_a_remote_car_follows_its_reports() -> void:
	var game: RaceGame = await load_race(RaceSetup.new())
	var car: VehicleController = game.vehicle
	game.begin_race()
	await ticks(400)
	car.puppet = NetPuppet.new()
	var state: CarState = CarState.capture(0, game.racer, 0.0)
	state.position += Vector3(3.0, 0.0, 2.0)
	for i: int in 30:
		state.sent_at = Time.get_ticks_msec()
		car.puppet.receive(state, Time.get_ticks_msec(), 0.0)
		await ticks(8)
	check(car.global_position.distance_to(state.position) < 0.4, "off by %.2f m" % car.global_position.distance_to(state.position))
	state.position += Vector3(40.0, 0.0, 0.0)
	car.puppet.receive(state, Time.get_ticks_msec(), 0.0)
	await ticks(4)
	check(car.global_position.distance_to(state.position) < 1.0, "long gaps are jumped")
	game.free()
	await process_frame
