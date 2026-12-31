extends SceneTree
## Prints handling numbers for tuning:
##   godot --headless --fixed-fps 60 --script tools/handling_report.gd

var game: RaceGame
var car: VehicleController
var driver: ScriptedInput


func _initialize() -> void:
	_run()


## Waits in units of 1/120 s, whatever rate the physics runs at.
func ticks(n: int) -> void:
	for i: int in maxi(n * Engine.physics_ticks_per_second / 120, 1):
		await physics_frame


func flat(x: float, z: float, heading: float, speed: float = 0.0) -> void:
	var where: Transform3D = Transform3D(Basis.looking_at(TrackBuilder.heading_vector(heading)), Vector3(x, 0, z))
	car.restart(game.track.sampler.settle_on_ground(where, 0.75))
	car.place(game.track.sampler.settle_on_ground(where, 0.75), speed)
	await ticks(2)


func drive(callback: Callable) -> void:
	driver.script_callback = callback


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	game = (load("res://scenes/milestone1_test_track.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	print("build ms ", Time.get_ticks_msec() - t0)
	car = game.vehicle
	driver = ScriptedInput.new()
	game.add_child(driver)
	car.input_provider = driver
	car.controls_enabled = true
	print("route length ", game.track.route.length)

	drive(func(_t: int, _v: VehicleController, _f: InputFrame) -> void: pass)
	await ticks(240)
	print("REST y-ground=%.3f v=%.4f comp=%s load=%s" % [car.global_position.y - game.track.height_at(car.global_position.x, car.global_position.z), car.linear_velocity.length(), car.wheel_states().map(func(w: WheelState) -> float: return snappedf(w.compression, 0.001)), car.wheel_states().map(func(w: WheelState) -> int: return int(w.load))])

	for boost: bool in [false, true]:
		await flat(-130, 100, 0)
		await ticks(60)
		drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void:
			f.throttle = 1.0
			f.boost = boost)
		var line: String = "ACCEL boost=%s: " % boost
		var time: float = 0.0
		for mark: int in 9:
			await ticks(60)
			time += 0.5
			line += "%.1fs %d km/h g%d pitch%.1f | " % [time, car.linear_velocity.length() * 3.6, car.powertrain.gear, rad_to_deg(asin(-car.global_transform.basis.z.y))]
		print(line, " heat ", car.heat_system.heat, " z ", car.global_position.z)

	await flat(-130, 40, 0, 28.0)
	var start: Vector3 = car.global_position
	drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.brake = 1.0)
	var n: int = 0
	var dive: float = 0.0
	while car.forward_speed() > 0.5 and n < 600:
		await ticks(1)
		dive = minf(dive, rad_to_deg(asin(-car.global_transform.basis.z.y)))
		n += 1
	print("BRAKE 100-0: %.1f m %.2f s dive %.1f" % [start.distance_to(car.global_position), n / float(Engine.physics_ticks_per_second), dive])
	await ticks(240)
	print("REVERSE speed %.1f gear %d" % [car.forward_speed(), car.powertrain.gear])

	for speed: float in [12.0, 20.0, 28.0, 36.0]:
		await flat(-60, 60, 0, speed)
		await flat(-130, 60, 0, speed)
		drive(func(_t: int, v: VehicleController, f: InputFrame) -> void:
			f.steer = 1.0
			f.throttle = 0.35)
		await ticks(90)
		var yaw: float = car.angular_velocity.y
		var v: float = car.linear_velocity.length()
		print("CORNER v0=%.0f v=%.1f yaw=%.2f radius=%.1f latg=%.2f slip=%.1f roll=%.1f" % [speed, v, yaw, v / absf(yaw), v * absf(yaw) / 9.81, rad_to_deg(car.steering.body_slip), rad_to_deg(asin(car.global_transform.basis.x.y))])

	await flat(-130, 60, 0, 22.0)
	drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void:
		f.steer = 1.0
		f.throttle = 0.6
		f.handbrake = true)
	await ticks(60)
	print("HANDBRAKE 0.5s slip %.1f yaw %.2f speed %.1f" % [rad_to_deg(car.steering.body_slip), car.angular_velocity.y, car.linear_velocity.length()])
	drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void:
		f.steer = -0.3
		f.throttle = 1.0)
	for k: int in 6:
		await ticks(30)
		print("   exit +%.2f slip %.1f yaw %.2f v %.1f phase %d" % [(k + 1) * 0.25, rad_to_deg(car.steering.body_slip), car.angular_velocity.y, car.linear_velocity.length(), car.phase])

	for speed: float in [22.0, 28.0, 36.0, 44.0]:
		await flat(-40, -143, 90, speed)
		drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.throttle = 0.7)
		var takeoff: Vector3
		var peak: float = -INF
		var landed_at: float = 0.0
		for k: int in 720:
			await ticks(1)
			if car.is_airborne():
				if takeoff == Vector3.ZERO:
					takeoff = car.global_position
				peak = maxf(peak, car.global_position.y)
			elif takeoff != Vector3.ZERO and car.global_position.x > 5.0:
				landed_at = car.global_position.x
				break
		print("JUMP v0=%.0f takeoff x=%.1f land x=%.1f peak=%.1f air=%.2f grade=%s angle=%.1f impact=%.1f phase=%d" % [speed, takeoff.x, landed_at, peak, car.last_landing.air_time, LandingReport.Grade.keys()[car.last_landing.grade], car.last_landing.angle_deg, car.last_landing.impact_speed, car.phase])

	await flat(136, -80, 180, 24.0)
	car.heat_system.heat = 0.9
	drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void: f.throttle = 1.0)
	for k: int in 8:
		await ticks(30)
		print("RIVER z=%.1f v=%.1f heat=%.2f surf=%s depth=%.2f" % [car.global_position.z, car.linear_velocity.length(), car.heat_system.heat, car.current_surface.id if car.current_surface != null else &"air", car.water_depth])
	await flat(133, 5, 180, 26.0)
	for k: int in 8:
		await ticks(30)
		print("MUD z=%.1f v=%.1f surf=%s" % [car.global_position.z, car.linear_velocity.length(), car.current_surface.id if car.current_surface != null else &"air"])

	await flat(-130, 100, 0, 5.0)
	drive(func(_t: int, _v: VehicleController, f: InputFrame) -> void:
		f.throttle = 1.0
		f.boost = true)
	n = 0
	while car.phase == VehicleController.Phase.DRIVING and n < 2400:
		await ticks(1)
		n += 1
	print("OVERHEAT after %.2f s v=%.1f pos=%s phase %d" % [n / float(Engine.physics_ticks_per_second), car.linear_velocity.length(), car.global_position, car.phase])
	quit()
