class_name ChaseCamera
extends Camera3D
## Listens to a vehicle; never influences it.

@export var config: CameraConfig

var vehicle: VehicleController
var sampler: TerrainSurfaceSampler
## Slow showcase orbit used behind the title screen.
var showcase: bool = false
## Size of the vehicle on show.
var showcase_scale: float = 1.0

var _heading: Vector3 = Vector3.FORWARD
var _focus: Vector3
var _shake: float = 0.0
var _time: float = 0.0
var _air_blend: float = 0.0
var _orbit: float = 0.0
var _snap: bool = true
var _noise: FastNoiseLite = FastNoiseLite.new()
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func follow(target: VehicleController, surface_sampler: TerrainSurfaceSampler) -> void:
	vehicle = target
	sampler = surface_sampler
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_noise.frequency = 1.0
	_ray.collision_mask = 0b001
	vehicle.respawned.connect(func() -> void: _snap = true)
	vehicle.impacted.connect(func(_point: Vector3, _normal: Vector3, strength: float) -> void:
		add_shake(strength / config.impact_shake_reference))
	vehicle.landed.connect(func(report: LandingReport) -> void:
		if report.grade != LandingReport.Grade.UNGRADED:
			add_shake(report.impact_speed / config.impact_shake_reference * 0.6))
	vehicle.exploded.connect(func(_origin: Vector3) -> void:
		add_shake(1.0)
		_begin_orbit())
	vehicle.crashed.connect(func(_cause: String) -> void: _begin_orbit())


func add_shake(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 1.0)


func _begin_orbit() -> void:
	var offset: Vector3 = global_position - vehicle.global_position
	_orbit = atan2(offset.x, offset.z)


func _process(delta: float) -> void:
	if vehicle == null:
		return
	# Shake and orbit run in real time even during slow motion.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	_time += real_delta
	_shake = maxf(_shake - config.shake_decay * _shake * real_delta - 0.05 * real_delta, 0.0)
	var target: Transform3D = vehicle.get_global_transform_interpolated()
	if showcase:
		_update_orbit(target, real_delta, 7.6 * showcase_scale, 2.3 * showcase_scale, 0.22, 46.0)
	elif vehicle.is_wrecked():
		_update_orbit(target, real_delta, config.crash_distance * vehicle.config.camera_scale, config.crash_height * vehicle.config.camera_scale, config.crash_orbit_rate, config.crash_fov)
	else:
		_update_chase(target, delta)
	_apply_shake()
	if showcase:
		# Leaves room for the title panel on the left.
		h_offset -= 1.7
	_snap = false


func _update_chase(target: Transform3D, delta: float) -> void:
	var velocity: Vector3 = vehicle.linear_velocity
	var speed: float = velocity.length()
	var speed_ratio: float = clampf(speed / config.reference_speed, 0.0, 1.2)
	var nose: Vector3 = -target.basis.z
	nose.y = 0.0
	var airborne: bool = vehicle.is_airborne()
	_air_blend = lerpf(_air_blend, 1.0 if airborne else 0.0, 1.0 if _snap else Curves.damp(3.0, delta))

	var wanted: Vector3 = nose.normalized() if nose.length() > 0.2 else _heading
	var travel: Vector3 = Vector3(velocity.x, 0, velocity.z)
	if travel.length() > 4.0 and vehicle.forward_speed() > 0.0 or airborne and travel.length() > 4.0:
		# In the air the nose may be anywhere, so follow the flight path only.
		wanted = wanted.slerp(travel.normalized(), lerpf(config.velocity_heading_blend, 1.0, _air_blend)) if wanted.dot(travel) > -0.9 * travel.length() else travel.normalized()
	if _snap:
		_heading = wanted
	elif _heading.dot(wanted) > -0.99:
		_heading = _heading.slerp(wanted, Curves.damp(config.heading_rate, delta)).normalized()
	else:
		_heading = _heading.rotated(Vector3.UP, 0.05)

	var anchor: Vector3 = vehicle.assets.socket(&"Socket_Camera_Chase").position
	# On its side or roof the anchor would dive underground, so only its height is used.
	var focus: Vector3 = target.origin + Vector3.UP * anchor.y * 0.5
	_focus = focus if _snap else _focus.lerp(focus, Curves.damp(config.position_rate * 2.0, delta))
	var reach: float = config.distance + config.speed_distance_gain * speed_ratio + config.air_distance_gain * _air_blend
	reach *= vehicle.config.camera_scale
	var lift: float = (config.height + config.air_height_gain * _air_blend) * vehicle.config.camera_scale
	var eye: Vector3 = _clear_position(focus, focus - _heading * reach + Vector3.UP * lift)
	global_position = eye if _snap else global_position.lerp(eye, Curves.damp(config.position_rate, delta))
	_lift_above_ground()
	var aim: Vector3 = _focus + _heading * config.look_ahead + Vector3.UP * (config.look_height - config.air_look_drop * _air_blend)
	look_at(aim)

	var wanted_fov: float = config.base_fov + config.speed_fov * speed_ratio
	if vehicle.heat_system.boosting:
		wanted_fov += config.boost_fov
		add_shake(config.boost_shake * delta * 3.0)
	fov = wanted_fov if _snap else lerpf(fov, wanted_fov, Curves.damp(config.fov_rate, delta))


func _update_orbit(target: Transform3D, delta: float, reach: float, lift: float, rate: float, wanted_fov: float) -> void:
	_orbit += rate * delta
	var center: Vector3 = target.origin + Vector3.UP * 0.4
	var eye: Vector3 = center + Vector3(sin(_orbit) * reach, lift, cos(_orbit) * reach)
	eye = _clear_position(center, eye)
	global_position = eye if _snap else global_position.lerp(eye, Curves.damp(5.0, delta))
	_lift_above_ground()
	_focus = center if _snap else _focus.lerp(center, Curves.damp(12.0, delta))
	look_at(_focus)
	fov = lerpf(fov, wanted_fov, Curves.damp(3.0, delta))
	var flat: Vector3 = Vector3(-sin(_orbit), 0, -cos(_orbit))
	_heading = flat


## Pulls the camera in front of terrain and rocks between it and the vehicle.
func _clear_position(from: Vector3, to: Vector3) -> Vector3:
	_ray.from = from + Vector3.UP * 0.6
	_ray.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return to
	var distance: float = (hit["position"] as Vector3).distance_to(_ray.from)
	return _ray.from + (to - _ray.from).normalized() * maxf(distance - 0.5, 1.6)


func _lift_above_ground() -> void:
	var floor_height: float = sampler.height_at(global_position.x, global_position.z) + config.min_ground_clearance
	var water: WaterZone = sampler.water_at(Vector3(global_position.x, floor_height - config.min_ground_clearance, global_position.z))
	if water != null:
		floor_height = maxf(floor_height, water.surface_height + config.min_ground_clearance)
	global_position.y = maxf(global_position.y, floor_height)


func _apply_shake() -> void:
	var power: float = _shake * _shake
	var t: float = _time * config.shake_frequency * 0.12
	h_offset = _noise.get_noise_2d(t, 0.0) * config.shake_max_offset * power * 2.0
	v_offset = _noise.get_noise_2d(t, 50.0) * config.shake_max_offset * power * 2.0
	rotate_object_local(Vector3.BACK, _noise.get_noise_2d(t, 100.0) * deg_to_rad(config.shake_max_roll_deg) * power * 2.0)
