extends SceneTree
## Compares the vehicle classes on the first track:
##   godot --headless --fixed-fps 60 --script tools/class_report.gd [-- bike monster ...]


func _initialize() -> void:
	_run()


func _wait(seconds: float) -> void:
	for i: int in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _put(car: VehicleController, game: RaceGame, x: float, z: float, heading: float, speed: float) -> void:
	var where: Transform3D = Transform3D(Basis.looking_at(TrackBuilder.heading_vector(heading)), Vector3(x, 0, z))
	where = game.track.sampler.settle_on_ground(where, car.ride_height() - car.parked_sag())
	car.restart(where)
	car.place(where, speed)
	await _wait(0.1)


func _run() -> void:
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	for body: StringName in VehicleClasses.ids():
		if not wanted.is_empty() and not wanted.has(String(body)):
			continue
		var game: RaceGame = (load("res://scenes/race.tscn") as PackedScene).instantiate()
		game.setup.drivers[0].body = body
		root.add_child(game)
		await process_frame
		var car: VehicleController = game.vehicle
		var driver: ScriptedInput = ScriptedInput.new()
		game.add_child(driver)
		car.input_provider = driver
		car.controls_enabled = true
		await _put(car, game, -130, 100, 0, 0.0)
		await _wait(1.5)
		var line: String = "%-11s rest %.2f m (sag %.2f)" % [body, car.global_position.y - game.track.height_at(car.global_position.x, car.global_position.z), car.parked_sag()]
		driver.script_callback = func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.throttle = 1.0
		var marks: PackedStringArray = PackedStringArray()
		for i: int in 5:
			await _wait(1.0)
			marks.append("%d" % (car.forward_speed() * 3.6))
		line += "  km/h each s %s" % "/".join(marks)
		await _put(car, game, -130, 60, 0, 24.0)
		driver.script_callback = func(_t: int, _v: VehicleController, f: InputFrame) -> void:
			f.steer = 1.0
			f.throttle = 0.35
		await _wait(0.9)
		line += "  corner %.2f g tilt %.0f slip %.0f" % [car.linear_velocity.length() * absf(car.angular_velocity.y) / 9.81, rad_to_deg(asin(clampf(car.global_transform.basis.x.y, -1, 1))), rad_to_deg(car.steering.body_slip)]
		await _put(car, game, -130, 40, 0, 28.0)
		driver.script_callback = func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.brake = 1.0
		var from: Vector3 = car.global_position
		while car.forward_speed() > 0.5 and from.distance_to(car.global_position) < 120.0:
			await physics_frame
		line += "  brake %.0f m" % from.distance_to(car.global_position)
		await _put(car, game, 133, 12, 180, 26.0)
		driver.script_callback = func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.throttle = 1.0
		await _wait(2.0)
		line += "  mud %d km/h" % (car.linear_velocity.length() * 3.6)
		await _put(car, game, -40, -143, 90, 28.0)
		driver.script_callback = func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.throttle = 0.7
		await _wait(4.0)
		line += "  jump %s %.1f s, phase %d" % [LandingReport.Grade.keys()[car.last_landing.grade], car.last_landing.air_time, car.phase]
		print(line)
		game.free()
	quit()
