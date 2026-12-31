class_name Powertrain
extends RefCounted
## Engine, gearbox, driveline and wheel-spin integration, including longitudinal/lateral tire force.

const RPM_PER_RAD: float = 60.0 / TAU

## 0 = reverse, 1..n = forward gears.
var gear: int = 1
var rpm: float = 0.0
var is_reversing: bool = false
var throttle_load: float = 0.0
var brake_applied: float = 0.0
var shifted_this_tick: bool = false

var _config: VehicleConfig
var _engine: PowertrainConfig
## Wheel-spin integration steps per simulation step.
var substeps: int = 1
var _shift_timer: float = 0.0
var _cooldown: float = 0.0


func _init(config: VehicleConfig) -> void:
	_config = config
	_engine = config.powertrain
	substeps = _engine.solver_substeps
	rpm = _engine.idle_rpm


func reset() -> void:
	gear = 1
	rpm = _engine.idle_rpm
	is_reversing = false
	_shift_timer = 0.0
	_cooldown = 0.0


func step(body: VehicleController, wheels: Array[WheelState], input: InputFrame, torque_scale: float, grip_scale: float, delta: float) -> void:
	var forward_speed: float = body.forward_speed()
	var drive: float = _select_direction(input, forward_speed)
	throttle_load = absf(drive)
	_update_gear(forward_speed, wheels, delta)

	var ratio: float = _total_ratio()
	var driven_speed: float = 0.0
	for wheel: WheelState in wheels:
		driven_speed += wheel.angular_velocity * wheel.axle.drive_share / wheel.axle.wheel_names.size()
	var wheel_rpm: float = absf(driven_speed) * ratio * RPM_PER_RAD
	var engine_rpm: float = clampf(maxf(wheel_rpm, lerpf(_engine.idle_rpm, _engine.launch_rpm, throttle_load)), _engine.idle_rpm, _engine.redline_rpm * 1.05)
	rpm = lerpf(rpm, engine_rpm, Curves.damp(_engine.rpm_response, delta))

	var torque: float = 0.0
	if _shift_timer <= 0.0 and throttle_load > 0.0:
		torque = Curves.sample(_engine.torque_curve, engine_rpm) * throttle_load * torque_scale
		if wheel_rpm > _engine.redline_rpm:
			torque = 0.0
	torque *= ratio * _engine.efficiency * signf(drive)
	if is_reversing and forward_speed < -_engine.max_reverse_speed:
		torque = 0.0
	var engine_brake: float = 0.0
	if throttle_load <= 0.0:
		engine_brake = _engine.engine_brake_torque * ratio * clampf(wheel_rpm / _engine.redline_rpm, 0.0, 1.0)

	for wheel: WheelState in wheels:
		_step_wheel(body, wheel, input, torque, engine_brake, grip_scale, delta)


func normalised_rpm() -> float:
	return clampf((rpm - _engine.idle_rpm) / (_engine.redline_rpm - _engine.idle_rpm), 0.0, 1.0)


## Turns pedals into a signed drive request, using brake as reverse once nearly stopped.
func _select_direction(input: InputFrame, forward_speed: float) -> float:
	if not is_reversing and input.brake > 0.1 and input.throttle < 0.1 and forward_speed < _engine.reverse_engage_speed:
		is_reversing = true
	elif is_reversing and (input.throttle > 0.1 or input.brake < 0.1) and forward_speed > -_engine.reverse_engage_speed:
		is_reversing = false
	if is_reversing:
		brake_applied = input.throttle
		return -input.brake
	brake_applied = input.brake
	return input.throttle


func _total_ratio() -> float:
	var gear_ratio: float = _engine.reverse_ratio if gear == 0 else _engine.gear_ratios[gear - 1]
	return gear_ratio * _engine.final_drive


## Shifts on road speed, not wheel speed, so wheelspin and jumps never cause gear hunting.
func _update_gear(forward_speed: float, wheels: Array[WheelState], delta: float) -> void:
	shifted_this_tick = false
	_shift_timer = maxf(_shift_timer - delta, 0.0)
	_cooldown = maxf(_cooldown - delta, 0.0)
	if is_reversing:
		gear = 0
		return
	if gear == 0:
		gear = 1
	if _cooldown > 0.0:
		return
	var road_rpm: float = absf(forward_speed) / wheels[wheels.size() - 1].axle.wheel_radius * _total_ratio() * RPM_PER_RAD
	var next: int = gear
	if road_rpm > _engine.shift_up_rpm and gear < _engine.gear_ratios.size():
		next = gear + 1
	elif road_rpm < _engine.shift_down_rpm and gear > 1:
		next = gear - 1
	if next != gear:
		shifted_this_tick = next > gear
		_shift_timer = _engine.shift_time if next > gear else 0.0
		_cooldown = _engine.shift_cooldown
		gear = next


func _step_wheel(body: VehicleController, wheel: WheelState, input: InputFrame, torque: float, engine_brake: float, grip_scale: float, delta: float) -> void:
	var axle: AxleConfig = wheel.axle
	var tire: TireConfig = _config.tires
	var radius: float = axle.wheel_radius
	var share: float = axle.drive_share / axle.wheel_names.size()
	var drive_torque: float = torque * share
	if wheel.partner != null and axle.drive_share > 0.0:
		drive_torque += (wheel.partner.angular_velocity - wheel.angular_velocity) * _engine.differential_lock
	var brake_torque: float = axle.brake_torque * brake_applied + engine_brake * share
	if input.handbrake:
		brake_torque += axle.handbrake_torque

	var up: Vector3 = wheel.contact_normal
	var heading: Vector3 = -body.global_transform.basis.z.rotated(body.global_transform.basis.y, -wheel.steer_angle)
	var forward: Vector3 = (heading - up * heading.dot(up)).normalized()
	var right: Vector3 = forward.cross(up)
	var velocity: Vector3 = body.velocity_at(wheel.contact_point) if wheel.grounded else Vector3.ZERO
	var speed_long: float = velocity.dot(forward)
	var speed_lat: float = velocity.dot(right)
	var reference: float = maxf(absf(speed_long), tire.low_speed_reference)
	var grip: float = 0.0
	if wheel.grounded:
		grip = wheel.surface.grip * tire.surface_grip_overrides.get(wheel.surface.id, 1.0) * axle.grip_scale * grip_scale
		grip *= (1.0 + wheel.surface.rut_grip * wheel.wear) * body.sampler.weather_grip
	var lateral_scale: float = axle.handbrake_grip if input.handbrake else 1.0

	# Traction assist eases torque off instead of letting the tire fall down the far side of its curve.
	var spin_slip: float = (wheel.angular_velocity * radius - speed_long) * signf(drive_torque) / reference
	if wheel.grounded and spin_slip > _engine.traction_slip_target:
		drive_torque *= 1.0 - _engine.traction_assist * clampf((spin_slip - _engine.traction_slip_target) / _engine.traction_slip_target, 0.0, 1.0)

	var step_time: float = delta / substeps
	var share_mass: float = _config.mass / _config.axles.size() / axle.wheel_names.size()
	var spin_mass: float = 1.0 / (radius * radius / axle.wheel_inertia + 1.0 / share_mass)
	var omega: float = wheel.angular_velocity
	var total: Vector2 = Vector2.ZERO
	var lateral_slip: float = -speed_lat / reference / tan(deg_to_rad(tire.peak_slip_angle_deg))
	var limit: float = TireModel.capacity(wheel.load, tire, grip) if wheel.grounded else 0.0
	var long_slip_scale: float = 1.0 / (reference * tire.peak_slip_ratio)
	var lat_limit: float = absf(speed_lat) * share_mass / delta
	for i: int in substeps:
		var force: Vector2 = Vector2.ZERO
		if wheel.grounded:
			var slip_speed: float = omega * radius - speed_long
			force = TireModel.combined_force(Vector2(slip_speed * long_slip_scale, lateral_slip), limit, tire)
			# Friction can stop relative motion within a step but never reverse it.
			var long_limit: float = absf(slip_speed) * spin_mass / step_time + absf(drive_torque) / radius
			force.x = clampf(force.x, -long_limit, long_limit)
			force.y = clampf(force.y * lateral_scale, -lat_limit, lat_limit)
		omega += (drive_torque - force.x * radius) / axle.wheel_inertia * step_time
		omega = move_toward(omega, 0.0, brake_torque / axle.wheel_inertia * step_time)
		total += force
	total /= substeps
	wheel.angular_velocity = omega
	wheel.spin_angle = wrapf(wheel.spin_angle + omega * delta, 0.0, TAU)
	wheel.longitudinal_force = total.x
	wheel.lateral_force = total.y
	if not wheel.grounded:
		wheel.slip_ratio = 0.0
		wheel.slip_angle = 0.0
		wheel.slip_magnitude = 0.0
		wheel.slide_speed = 0.0
		return
	wheel.slip_ratio = (omega * radius - speed_long) / reference
	wheel.slip_angle = atan2(speed_lat, reference)
	wheel.slip_magnitude = Vector2(wheel.slip_ratio / tire.peak_slip_ratio, wheel.slip_angle / deg_to_rad(tire.peak_slip_angle_deg)).length()
	wheel.slide_speed = Vector2(omega * radius - speed_long, speed_lat).length()

	var resistance: float = wheel.load * (wheel.surface.rolling_resistance + wheel.surface.rut_drag * wheel.wear + tire.rolling_resistance)
	resistance += wheel.surface.viscous_drag * absf(speed_long) * wheel.load / tire.reference_load
	resistance = minf(resistance, absf(speed_long) * share_mass / delta)
	var body_up: Vector3 = body.global_transform.basis.y
	body.push(forward * (total.x - resistance * signf(speed_long)), wheel.contact_point + body_up * tire.pitch_center_height)
	body.push(right * total.y, wheel.contact_point + body_up * tire.roll_center_height)
