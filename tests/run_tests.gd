extends SceneTree
## Milestone 1 regression suite. Runs the real scene headless, faster than real time:
##   godot --headless --fixed-fps 120 --script tests/run_tests.gd [-- name_filter ...]

const TICK: float = 1.0 / 120.0

var game: RaceGame
var car: VehicleController
var driver: ScriptedInput
var failures: int = 0
var checks: int = 0
var current: String = ""


func _initialize() -> void:
	_run()


func _run() -> void:
	game = (load("res://scenes/milestone1_test_track.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	car = game.vehicle
	driver = ScriptedInput.new()
	game.add_child(driver)
	car.input_provider = driver
	var filters: PackedStringArray = OS.get_cmdline_user_args()
	for method: Dictionary in get_method_list():
		var title: String = method["name"]
		if not title.begins_with("test_"):
			continue
		if not filters.is_empty() and not Array(filters).any(func(f: String) -> bool: return title.contains(f)):
			continue
		current = title
		var before: int = failures
		await call(title)
		print("%s %s" % ["PASS" if failures == before else "FAIL", title])
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("  FAILED: %s" % message)


## Waits in units of 1/120 s, whatever rate the physics runs at.
func ticks(count: int) -> void:
	for i: int in maxi(count * Engine.physics_ticks_per_second / 120, 1):
		await physics_frame


func drive(callback: Callable) -> void:
	driver.script_callback = callback


func hold(throttle: float, extra: Callable = Callable()) -> void:
	drive(func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void:
		frame.throttle = throttle
		if extra.is_valid():
			extra.call(frame))


func place(x: float, z: float, heading: float, speed: float = 0.0) -> void:
	hold(0.0)
	car.input_provider = driver
	car.controls_enabled = true
	Engine.time_scale = 1.0
	var where: Transform3D = Transform3D(Basis.looking_at(TrackBuilder.heading_vector(heading)), Vector3(x, 0, z))
	car.restart(game.track.sampler.settle_on_ground(where, 0.76))
	car.place(game.track.sampler.settle_on_ground(where, 0.76), speed)
	await ticks(2)
	# Tests start mid-action, so skip the grace period a respawned player gets.
	car._protection = 0.0


## Drops the car from a height with a given attitude and forward speed.
func drop(height: float, attitude: Basis, speed: float) -> void:
	await place(-130, 20, 0, 0.0)
	var origin: Vector3 = Vector3(-130, game.track.height_at(-130, 20) + height, 20)
	car.place(Transform3D(attitude, origin), 0.0)
	await ticks(1)
	car.linear_velocity = Vector3(0, 0, -speed)


# --- Pure logic -----------------------------------------------------------------------------------

func test_data_files_are_valid() -> void:
	check(car.config.validate().is_empty(), ", ".join(car.config.validate()))
	var ids: Array[StringName] = []
	var vfx: VfxLibrary = load("res://data/vfx/vfx_library.tres")
	for surface: SurfaceType in game.track.surfaces.surfaces:
		check(not ids.has(surface.id), "duplicate surface %s" % surface.id)
		ids.append(surface.id)
		check(vfx.get_profile(surface.particle_id).id == surface.particle_id, "particle %s" % surface.particle_id)
		check(ResourceLoader.exists(VehicleAudio.AUDIO_PATH % surface.audio_loop_id), "audio %s" % surface.audio_loop_id)
	for required: StringName in [&"packed_dirt", &"gravel", &"sand", &"mud", &"rock", &"concrete", &"foliage", &"shallow_water", &"deep_water", &"grass", &"packed_snow", &"snow", &"ice"]:
		check(ids.has(required), "missing surface %s" % required)


func test_input_frame_survives_serialisation() -> void:
	var frame: InputFrame = InputFrame.new()
	frame.tick = 123456
	frame.throttle = 1.0
	frame.steer = -0.5
	frame.air_roll = 1.0
	frame.boost = true
	var copy: InputFrame = InputFrame.from_bytes(frame.to_bytes())
	check(frame.to_bytes().size() == InputFrame.PACKED_SIZE, "packed size")
	check(copy.tick == 123456 and copy.boost and not copy.handbrake, "flags and tick")
	check(absf(copy.steer + 0.5) < 0.01 and copy.throttle == 1.0 and copy.air_roll == 1.0, "axes")


func test_stick_deadzone_and_curve() -> void:
	var settings: InputConfig = load("res://data/game/input.tres")
	check(PlayerInput.shape_stick(0.1, settings) == 0.0, "drift inside the deadzone is ignored")
	check(PlayerInput.shape_stick(1.0, settings) == 1.0, "full deflection reaches 1")
	check(PlayerInput.shape_stick(-0.5, settings) < 0.0 and PlayerInput.shape_stick(-0.5, settings) > -0.5, "mid travel is softened")


func test_landing_grades() -> void:
	var landing: LandingConfig = car.config.landing
	var fall: Vector3 = Vector3(0, -8, -20)
	var tilt: Callable = func(degrees: float) -> LandingReport.Grade:
		return LandingReport.evaluate(Vector3.UP.rotated(Vector3.BACK, deg_to_rad(degrees)), Vector3.UP, fall, 1.0, landing).grade
	check(tilt.call(10.0) == LandingReport.Grade.CLEAN, "10 degrees is clean")
	check(tilt.call(30.0) == LandingReport.Grade.SKETCHY, "30 degrees is sketchy")
	check(tilt.call(50.0) == LandingReport.Grade.BAD, "50 degrees is bad")
	check(tilt.call(180.0) == LandingReport.Grade.BAD, "inverted is bad")
	check(LandingReport.evaluate(Vector3.UP, Vector3.UP, Vector3(0, -20, 0), 1.0, landing).grade == LandingReport.Grade.SKETCHY, "hard impact downgrades")
	check(LandingReport.evaluate(Vector3.UP, Vector3.UP, fall, 0.1, landing).grade == LandingReport.Grade.UNGRADED, "small hops are ignored")


func test_heat_curve() -> void:
	var heat: HeatBoostSystem = HeatBoostSystem.new(car.config)
	heat.step(true, 0.2, 30.0, 1.0, null, 0.0, TICK)
	var low_rpm: float = heat.heat_rate
	heat.step(true, 1.0, 30.0, 1.0, null, 0.0, TICK)
	check(heat.heat_rate > low_rpm, "heats faster at high RPM")
	var cold: float = heat.heat_rate
	heat.heat = 0.9
	heat.step(true, 1.0, 30.0, 1.0, null, 0.0, TICK)
	check(heat.heat_rate > cold * 1.3, "heats faster when already hot")
	check(heat.in_warning, "warning above 80%")
	var seconds: float = 0.0
	heat.heat = 0.0
	while not heat.step(true, 0.8, 40.0, 1.0, null, 0.0, TICK) and seconds < 20.0:
		seconds += TICK
	check(seconds > 4.5 and seconds < 10.0, "cold to explosion takes %.1f s" % seconds)
	heat.heat = 0.9
	for i: int in 240:
		heat.step(false, 0.5, 30.0, 1.0, null, 0.0, TICK)
	check(heat.heat > 0.65 and heat.heat < 0.88, "off-boost cooling is slow (%.2f)" % heat.heat)
	var dry: float = heat.heat
	for i: int in 90:
		heat.step(false, 0.5, 30.0, 1.0, game.track.water_zones[0], 0.6, TICK)
	check(dry - heat.heat > 0.35, "water dumps heat quickly (%.2f)" % (dry - heat.heat))


# --- Driving --------------------------------------------------------------------------------------

func test_settles_at_rest() -> void:
	await place(-130, 58, 0)
	await ticks(300)
	check(car.linear_velocity.length() < 0.05, "creeps at %.3f m/s" % car.linear_velocity.length())
	check(car.suspension.grounded_count == 4, "all wheels touch")
	var total: float = 0.0
	for wheel: WheelState in car.wheel_states():
		total += wheel.load
	var weight: float = car.mass * 9.8 * car.gravity_scale
	check(absf(total / weight - 1.0) < 0.05, "wheel loads carry the weight (%.2f)" % (total / weight))


func test_accelerates_brakes_and_reverses() -> void:
	await place(-130, 60, 0)
	hold(1.0)
	await ticks(30)
	var states: Array[WheelState] = car.wheel_states()
	check(states[2].load + states[3].load > states[0].load + states[1].load, "launch squats onto the rear axle")
	await ticks(330)
	check(car.linear_velocity.length() * 3.6 > 80.0, "3 s launch reaches %.0f km/h" % (car.linear_velocity.length() * 3.6))
	hold(0.0, func(frame: InputFrame) -> void: frame.brake = 1.0)
	await ticks(40)
	check(states[0].load + states[1].load > states[2].load + states[3].load, "braking dives onto the front axle")
	await ticks(440)
	check(car.forward_speed() < -3.0 and car.powertrain.gear == 0, "holding brake selects reverse")


func test_boost_adds_speed_and_heat() -> void:
	var speeds: PackedFloat32Array = PackedFloat32Array()
	for boost: bool in [false, true]:
		await place(-130, 90, 0, 10.0)
		hold(1.0, func(frame: InputFrame) -> void: frame.boost = boost)
		await ticks(240)
		speeds.append(car.linear_velocity.length())
	check(speeds[1] > speeds[0] * 1.3, "boost %.1f vs %.1f m/s" % [speeds[1], speeds[0]])
	check(car.heat_system.heat > 0.2, "boost heats the engine")


func test_handbrake_starts_a_recoverable_drift() -> void:
	await place(-130, 60, 0, 22.0)
	hold(0.6, func(frame: InputFrame) -> void:
		frame.steer = 1.0
		frame.handbrake = true)
	await ticks(80)
	check(absf(car.steering.body_slip) > 0.35, "slip %.2f rad" % car.steering.body_slip)
	check(car.steering.is_drifting, "drift is detected")
	hold(0.9, func(frame: InputFrame) -> void: frame.steer = -0.3)
	await ticks(260)
	check(absf(car.steering.body_slip) < 0.3 and not car.is_wrecked(), "recovers to %.2f rad" % car.steering.body_slip)


func test_mud_is_slower_than_dirt() -> void:
	await place(133, 24, 180, 26.0)
	hold(1.0)
	await ticks(150)
	check(car.current_surface.id == &"mud", "on %s" % car.current_surface.id)
	var in_mud: float = car.linear_velocity.length()
	await place(-130, 40, 0, 26.0)
	hold(1.0)
	await ticks(150)
	check(car.current_surface.id == &"packed_dirt", "on %s" % car.current_surface.id)
	check(in_mud < car.linear_velocity.length() * 0.75, "mud %.1f vs dirt %.1f m/s" % [in_mud, car.linear_velocity.length()])


func test_river_cools_and_slows() -> void:
	await place(136, -62, 180, 26.0)
	car.heat_system.heat = 0.9
	hold(0.5)
	var splashed: Array[float] = []
	car.water_entered.connect(func(_p: Vector3, speed: float) -> void: splashed.append(speed), CONNECT_ONE_SHOT)
	await ticks(210)
	check(splashed.size() == 1, "water entry is announced")
	check(car.heat_system.heat < 0.6, "one crossing cools to %.2f" % car.heat_system.heat)
	check(car.linear_velocity.length() < 25.0, "hydrodynamic drag slows to %.1f" % car.linear_velocity.length())


# --- Air, landing and crashes ---------------------------------------------------------------------

func test_jump_lands_clean_on_the_flat() -> void:
	await place(-40, -143, 90, 28.0)
	hold(0.7)
	var peak: float = 0.0
	for i: int in 420:
		await ticks(1)
		peak = maxf(peak, car.air.air_time)
		if peak > 0.5 and not car.is_airborne():
			break
	check(peak > 1.2, "air time %.2f s" % peak)
	check(car.last_landing.grade == LandingReport.Grade.CLEAN, "graded %s at %.1f degrees" % [LandingReport.Grade.keys()[car.last_landing.grade], car.last_landing.angle_deg])


func test_side_slope_punishes_the_same_jump() -> void:
	await place(-40, -133, 90, 28.0)
	hold(0.7)
	for i: int in 420:
		await ticks(1)
		if car.last_landing.air_time > 0.8 or car.is_wrecked():
			break
	check(car.last_landing.grade >= LandingReport.Grade.SKETCHY, "graded %s at %.1f degrees" % [LandingReport.Grade.keys()[car.last_landing.grade], car.last_landing.angle_deg])


func test_backflip_dumps_heat() -> void:
	await place(-40, -145, 90, 30.0)
	car.heat_system.heat = 0.7
	var stunts: Array[String] = []
	car.stunt_completed.connect(func(_flips: Vector3i, text: String) -> void: stunts.append(text), CONNECT_ONE_SHOT)
	drive(func(_tick: int, vehicle: VehicleController, frame: InputFrame) -> void:
		frame.throttle = 0.7
		var rate: float = (vehicle.angular_velocity * vehicle.global_transform.basis).x
		frame.air_pitch = clampf((TAU - vehicle.stunts.rotation.x - rate * 0.25) * 2.0, -1.0, 1.0))
	for i: int in 500:
		await ticks(1)
		if car.last_landing.air_time > 0.8:
			break
	check(stunts == ["BACKFLIP"], "stunts: %s, landing %.1f degrees" % [stunts, car.last_landing.angle_deg])
	check(car.heat_system.heat < 0.45, "flip dumps heat to %.2f" % car.heat_system.heat)


func test_all_three_air_axes_respond() -> void:
	for axis: int in 3:
		await drop(14.0, Basis.IDENTITY, 10.0)
		drive(func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void:
			frame.air_pitch = 1.0 if axis == 0 else 0.0
			frame.air_yaw = -1.0 if axis == 1 else 0.0
			frame.air_roll = -1.0 if axis == 2 else 0.0)
		await ticks(70)
		var rate: Vector3 = car.angular_velocity * car.global_transform.basis
		check(rate[axis] > 1.5, "axis %d rate %.2f" % [axis, rate[axis]])


func test_inverted_landing_crashes_then_respawns() -> void:
	await drop(5.0, Basis(Vector3.BACK, PI), 15.0)
	await ticks(200)
	check(car.phase == VehicleController.Phase.CRASHED, "phase %d" % car.phase)
	await ticks(400)
	check(car.phase == VehicleController.Phase.DRIVING, "respawned")
	check(car.global_transform.basis.y.y > 0.8, "upright after respawn")


func test_hitting_rock_wall_wrecks() -> void:
	var wall: Vector3 = Vector3(40, 0, 28)
	var from: Vector3 = wall + Vector3(1, 0, -1).normalized() * 34.0
	await place(from.x, from.z, 225, 34.0)
	hold(1.0)
	var worst: float = 0.0
	for i: int in 240:
		await ticks(1)
		worst = maxf(worst, car.damage_system.severity)
		if car.is_wrecked():
			break
	check(car.is_wrecked(), "worst hit %.1f m/s" % worst)


func test_reset_key_works() -> void:
	await place(-130, 60, 0, 15.0)
	hold(0.5)
	await ticks(400)
	var z: float = car.global_position.z
	drive(func(_tick: int, _vehicle: VehicleController, frame: InputFrame) -> void: frame.reset = true)
	await ticks(3)
	check(car.global_position.z > z + 5.0, "goes back to a safe point behind")


# --- Overheat -------------------------------------------------------------------------------------

func test_overheat_explodes_forward_then_respawns() -> void:
	await place(-130, 80, 0, 25.0)
	car.heat_system.heat = 0.93
	hold(1.0, func(frame: InputFrame) -> void: frame.boost = true)
	var blasts: Array[float] = []
	car.exploded.connect(func(_origin: Vector3) -> void: blasts.append(car.linear_velocity.length()), CONNECT_ONE_SHOT)
	var before: float = 0.0
	while blasts.is_empty():
		before = car.linear_velocity.length()
		await ticks(1)
	check(blasts[0] > before + 5.0, "blast adds momentum: %.1f -> %.1f" % [before, blasts[0]])
	check(Engine.time_scale < 0.5, "slow-motion beat plays")
	await ticks(60)
	check(car.global_position.y > 2.0, "wreck is thrown upward")
	hold(0.0)
	await ticks(900)
	check(car.phase == VehicleController.Phase.DRIVING, "respawned")
	check(Engine.time_scale == 1.0, "time scale restored")
	check(car.heat_system.heat <= car.config.heat.respawn_heat, "engine comes back cooler")


func test_exploding_across_the_line_finishes_the_race() -> void:
	await place(-130, 62, 0, 30.0)
	game.race.start(false)
	game.racer.lap = game.race.lap_count
	game.racer.next_gate = 0
	game.racer.gates_driven.assign(range(1, game.race.gates.size()))
	var results: Array[bool] = []
	game.race.race_finished.connect(func(_racer: RacerProgress, wrecked: bool) -> void: results.append(wrecked), CONNECT_ONE_SHOT)
	hold(1.0)
	await ticks(20)
	car.explode()
	await ticks(400)
	check(results == [true], "wreck crossing counts: %s" % [results])


# --- Racing ---------------------------------------------------------------------------------------

func test_full_lap_on_the_main_route() -> void:
	await place(-130, 58, 0)
	game.race.start(false)
	game.demo_input.waypoints = PackedVector3Array()
	car.input_provider = game.demo_input
	var wrecks: Array[String] = []
	var on_crash: Callable = func(cause: String) -> void: wrecks.append(cause)
	car.crashed.connect(on_crash)
	for i: int in 120 * 70:
		await ticks(1)
		if game.racer.lap == 2:
			break
	car.crashed.disconnect(on_crash)
	check(game.racer.lap == 2, "stuck before gate %d at %s" % [game.racer.next_gate, car.global_position])
	check(wrecks.is_empty(), "wrecks: %s" % [wrecks])
	check(game.racer.last_lap > 25.0 and game.racer.last_lap < 60.0, "lap time %.1f" % game.racer.last_lap)


func test_rock_gap_is_a_legal_faster_line() -> void:
	game.evolution.open_all()
	var times: PackedFloat32Array = PackedFloat32Array()
	for use_gap: bool in [false, true]:
		await place(136, -9, 190, 24.0)
		game.race.start(false)
		game.racer.next_gate = 3
		game.demo_input.waypoints = PackedVector3Array([Vector3(122, 0, 10), Vector3(99, 0, 35), Vector3(72, 0, 60.5), Vector3(42, 0, 92), Vector3(4, 0, 130)]) if use_gap else PackedVector3Array()
		game.demo_input.waypoint_index = 0
		car.input_provider = game.demo_input
		var seconds: float = 0.0
		while game.racer.next_gate == 3 and seconds < 40.0:
			await ticks(1)
			seconds += TICK
		times.append(seconds)
	game.demo_input.waypoints = PackedVector3Array()
	check(times[1] < 40.0, "gap line reaches the next gate")
	check(times[1] < times[0], "gap %.1f s vs road %.1f s" % [times[1], times[0]])


func test_map_edge_recovers_the_car() -> void:
	await place(-150, 20, 270, 0.0)
	game.race.start(false)
	car.place(Transform3D(Basis.IDENTITY, Vector3(-198, game.track.height_at(-198, 20) + 2.0, 20)))
	await ticks(460)
	check(absf(car.global_position.x) < 192.0, "still outside at %s" % car.global_position)


func test_simulation_is_deterministic() -> void:
	var results: Array[Vector3] = []
	for attempt: int in 2:
		# Ruts from the first run would change the second.
		game.evolution.reset()
		await place(-134, -40, 5, 24.0)
		var base: int = car.tick
		drive(func(tick: int, _vehicle: VehicleController, frame: InputFrame) -> void:
			frame.throttle = 1.0
			frame.steer = 0.5 * sin((tick - base) * 0.05)
			frame.handbrake = (tick - base) % 200 > 170)
		await ticks(500)
		results.append(car.global_position)
	check(results[0].distance_to(results[1]) < 0.001, "drift %.6f m" % results[0].distance_to(results[1]))


## Two simulated minutes of mashing every control: nothing may get stuck, fall through or go NaN.
func test_random_driving_never_breaks_the_car() -> void:
	await place(-130, 58, 0)
	game.race.start(false)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	var held: InputFrame = InputFrame.new()
	var backing_out: Array[bool] = [false]
	var asking_for_reset: Array[bool] = [false]
	var wedged: int = 0
	drive(func(tick: int, _vehicle: VehicleController, frame: InputFrame) -> void:
		if backing_out[0]:
			frame.brake = 1.0
			frame.steer = 0.0
			frame.reset = asking_for_reset[0]
			return
		if tick % 45 == 0:
			held.throttle = 1.0 if rng.randf() < 0.85 else 0.0
			held.brake = 1.0 if rng.randf() < 0.1 else 0.0
			held.steer = rng.randf_range(-1.0, 1.0)
			held.handbrake = rng.randf() < 0.15
			held.boost = rng.randf() < 0.5
			held.air_pitch = rng.randf_range(-1.0, 1.0)
			held.air_roll = rng.randf_range(-1.0, 1.0)
		frame.throttle = held.throttle
		frame.brake = held.brake
		frame.steer = held.steer
		frame.handbrake = held.handbrake
		frame.boost = held.boost
		frame.air_pitch = held.air_pitch
		frame.air_roll = held.air_roll)
	var stuck: int = 0
	var lowest: float = INF
	for i: int in 120 * 120:
		await ticks(1)
		var spot: Vector3 = car.global_position
		if not spot.is_finite() or not car.linear_velocity.is_finite():
			check(false, "state went non-finite at tick %d" % i)
			return
		# The ground ends where the cliffs do; the race fetches cars back from there.
		if maxf(absf(spot.x), absf(spot.z)) < game.track.extent() - 2.0:
			lowest = minf(lowest, spot.y - game.track.height_at(spot.x, spot.z))
		stuck = stuck + 1 if car.linear_velocity.length() < 0.5 and held.throttle > 0.0 else 0
		if stuck > 60 * 3 and not backing_out[0]:
			# Nose against a cliff: whoever drives would reverse now, and press reset if that fails.
			backing_out[0] = true
			for k: int in 60 * 3:
				await ticks(2)
				if car.global_position.distance_to(spot) > 2.0 or car.is_wrecked():
					break
			if car.global_position.distance_to(spot) < 1.0 and not car.is_wrecked():
				wedged += 1
				asking_for_reset[0] = true
				await ticks(20)
				asking_for_reset[0] = false
				check(car.global_position.distance_to(spot) > 1.0, "reset does not free the car at %s" % spot)
			backing_out[0] = false
			stuck = 0
	check(lowest > -0.6, "went %.2f m below ground" % lowest)
	check(wedged <= 2, "had to be reset %d times" % wedged)


# --- Assets ---------------------------------------------------------------------------------------

func test_fallback_vehicle_has_the_full_contract() -> void:
	for node_name: StringName in [&"ChassisMesh", &"CollisionHull", &"Wheel_FL", &"Wheel_FR", &"Wheel_RL", &"Wheel_RR"] + VehicleAssetAdapter.SOCKETS:
		check(car.has_node(NodePath(node_name)), "missing %s" % node_name)
	check((car.get_node("ChassisMesh") as MeshInstance3D).mesh != null, "fallback chassis mesh")
	check(car.assets.parts().size() >= 5, "detachable parts")


func test_custom_model_drops_in() -> void:
	var model: Node3D = Node3D.new()
	var names: Dictionary[String, Vector3] = {
		"ChassisMesh": Vector3.ZERO, "CollisionHull": Vector3.ZERO, "Part_Hood": Vector3(0, 0.3, -1),
		"Wheel_FL": Vector3(-0.8, -0.3, -1.2), "Wheel_FR": Vector3(0.8, -0.3, -1.2),
		"Wheel_RL": Vector3(-0.8, -0.3, 1.2), "Wheel_RR": Vector3(0.8, -0.3, 1.2)}
	for node_name: String in names:
		var mesh: MeshInstance3D = MeshInstance3D.new()
		mesh.name = node_name
		mesh.mesh = BoxMesh.new()
		mesh.position = names[node_name]
		model.add_child(mesh)
		mesh.owner = model
	var problems: PackedStringArray = VehicleAssetAdapter.validate_model(model)
	check(problems.size() == VehicleAssetAdapter.SOCKETS.size(), "only sockets are reported: %s" % [problems])
	var scene: PackedScene = PackedScene.new()
	scene.pack(model)
	var config: VehicleConfig = car.config.duplicate() as VehicleConfig
	config.model_scene = scene
	config.use_model_wheel_pivots = true
	var custom: VehicleController = VehicleController.new()
	custom.config = config
	root.add_child(custom)
	check(custom.assets.fallbacks_used.is_empty(), "fallbacks used: %s" % [custom.assets.fallbacks_used])
	check(is_equal_approx(custom.wheel_states()[1].mount.x, 0.8), "wheel pivots come from the model")
	check(custom.assets.parts().size() == 1, "Part_ nodes become detachable")
	check(custom.assets.socket(&"Socket_Engine_Heat").position == config.socket_engine_heat, "sockets fall back to config")
	custom.free()
	model.rotate_y(PI)
	model.free()
