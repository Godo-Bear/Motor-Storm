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
var _axles: Array[AxleConstants] = []
var _peak_slip_angle: float
var _peak_slip_tangent: float
var _has_overrides: bool = false
# The car's motion during this step, the same for all wheels.
var _nose: Vector3
var _roof: Vector3
var _velocity: Vector3
var _spin: Vector3
var _center: Vector3
var _weather_grip: float = 1.0


## What one wheel of an axle carries and drives, worked out once.
class AxleConstants:
	var drive_share: float
	var share_mass: float
	var spin_mass: float


func _init(config: VehicleConfig) -> void:
	_config = config
	_engine = config.powertrain
	substeps = _engine.solver_substeps
	rpm = _engine.idle_rpm
	_peak_slip_angle = deg_to_rad(config.tires.peak_slip_angle_deg)
	_peak_slip_tangent = tan(_peak_slip_angle)
	_has_overrides = not config.tires.surface_grip_overrides.is_empty()
	for axle: AxleConfig in config.axles:
		var constants: AxleConstants = AxleConstants.new()
		constants.drive_share = axle.drive_share / axle.wheel_names.size()
		constants.share_mass = config.mass / config.axles.size() / axle.wheel_names.size()
		constants.spin_mass = 1.0 / (axle.wheel_radius * axle.wheel_radius / axle.wheel_inertia + 1.0 / constants.share_mass)
		_axles.append(constants)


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

	var basis: Basis = body.global_transform.basis
	_nose = -basis.z
	_roof = basis.y
	_velocity = body.linear_velocity
	_spin = body.angular_velocity
	_center = body.simulated_center()
	_weather_grip = body.sampler.weather_grip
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


## The busiest code in the game: 24 wheels, every step. What all wheels share is worked out once in
## step(), what never changes once in _init(), and the tire curve (TireModel.combined_force) is
## written out in the loop.
func _step_wheel(body: VehicleController, wheel: WheelState, input: InputFrame, torque: float, engine_brake: float, grip_scale: float, delta: float) -> void:
	var axle: AxleConfig = wheel.axle
	var constants: AxleConstants = _axles[wheel.axle_index]
	var radius: float = axle.wheel_radius
	var inertia: float = axle.wheel_inertia
	var drive_torque: float = torque * constants.drive_share
	if constants.drive_share > 0.0 and wheel.partner != null:
		drive_torque += (wheel.partner.angular_velocity - wheel.angular_velocity) * _engine.differential_lock
	var brake_torque: float = axle.brake_torque * brake_applied + engine_brake * constants.drive_share
	var lateral_scale: float = 1.0
	if input.handbrake:
		brake_torque += axle.handbrake_torque
		lateral_scale = axle.handbrake_grip

	var omega: float = wheel.angular_velocity
	var step_time: float = delta / substeps
	var brake_step: float = brake_torque / inertia * step_time
	if not wheel.grounded:
		for i: int in substeps:
			omega = move_toward(omega + drive_torque / inertia * step_time, 0.0, brake_step)
		wheel.angular_velocity = omega
		wheel.spin_angle = wrapf(wheel.spin_angle + omega * delta, 0.0, TAU)
		wheel.longitudinal_force = 0.0
		wheel.lateral_force = 0.0
		wheel.slip_ratio = 0.0
		wheel.slip_angle = 0.0
		wheel.slip_magnitude = 0.0
		wheel.slide_speed = 0.0
		return

	var tire: TireConfig = _config.tires
	var surface: SurfaceType = wheel.surface
	var contact: Vector3 = wheel.contact_point
	var up: Vector3 = wheel.contact_normal
	var heading: Vector3 = _nose if wheel.steer_angle == 0.0 else _nose.rotated(_roof, -wheel.steer_angle)
	var forward: Vector3 = (heading - up * heading.dot(up)).normalized()
	var right: Vector3 = forward.cross(up)
	var velocity: Vector3 = _velocity + _spin.cross(contact - _center)
	var speed_long: float = velocity.dot(forward)
	var speed_lat: float = velocity.dot(right)
	var reference: float = maxf(absf(speed_long), tire.low_speed_reference)
	var grip: float = surface.grip * axle.grip_scale * grip_scale * (1.0 + surface.rut_grip * wheel.wear) * _weather_grip
	if _has_overrides:
		grip *= tire.surface_grip_overrides.get(surface.id, 1.0)

	# Traction assist eases torque off instead of letting the tire fall down the far side of its curve.
	var spin_slip: float = (omega * radius - speed_long) * signf(drive_torque) / reference
	var slip_target: float = _engine.traction_slip_target
	if spin_slip > slip_target:
		drive_torque *= 1.0 - _engine.traction_assist * clampf((spin_slip - slip_target) / slip_target, 0.0, 1.0)

	var share_mass: float = constants.share_mass
	var lateral_slip: float = -speed_lat / reference / _peak_slip_tangent
	var limit: float = TireModel.capacity(wheel.load, tire, grip)
	var long_slip_scale: float = 1.0 / (reference * tire.peak_slip_ratio)
	# Friction can stop relative motion within a step but never reverse it.
	var lat_limit: float = absf(speed_lat) * share_mass / delta
	var long_factor: float = constants.spin_mass / step_time
	var long_base: float = absf(drive_torque) / radius
	var limit_long: float = limit * tire.mu_longitudinal
	var limit_lat: float = limit * tire.mu_lateral * lateral_scale
	var slide_grip: float = tire.slide_grip
	var slide_falloff: float = tire.slide_falloff
	var total_long: float = 0.0
	var total_lat: float = 0.0
	for i: int in substeps:
		var slip_speed: float = omega * radius - speed_long
		var slip_long: float = slip_speed * long_slip_scale
		var slip: float = sqrt(slip_long * slip_long + lateral_slip * lateral_slip)
		var force_long: float = 0.0
		if slip >= 0.00001:
			var share: float = 2.0 - slip if slip < 1.0 else lerpf(1.0, slide_grip, smoothstep(0.0, 1.0, (slip - 1.0) / slide_falloff)) / slip
			var most: float = absf(slip_speed) * long_factor + long_base
			force_long = clampf(slip_long * limit_long * share, -most, most)
			total_long += force_long
			total_lat += clampf(lateral_slip * limit_lat * share, -lat_limit, lat_limit)
		omega = move_toward(omega + (drive_torque - force_long * radius) / inertia * step_time, 0.0, brake_step)
	total_long /= substeps
	total_lat /= substeps
	wheel.angular_velocity = omega
	wheel.spin_angle = wrapf(wheel.spin_angle + omega * delta, 0.0, TAU)
	wheel.longitudinal_force = total_long
	wheel.lateral_force = total_lat
	var slide_long: float = omega * radius - speed_long
	wheel.slip_ratio = slide_long / reference
	wheel.slip_angle = atan2(speed_lat, reference)
	wheel.slip_magnitude = Vector2(wheel.slip_ratio / tire.peak_slip_ratio, wheel.slip_angle / _peak_slip_angle).length()
	wheel.slide_speed = sqrt(slide_long * slide_long + speed_lat * speed_lat)

	var pace: float = absf(speed_long)
	var resistance: float = wheel.load * ((surface.rolling_resistance + surface.rut_drag * wheel.wear) * tire.soft_ground_drag + tire.rolling_resistance)
	resistance += surface.viscous_drag * tire.soft_ground_drag * pace * wheel.load / tire.reference_load
	resistance = minf(resistance, pace * share_mass / delta)
	var pull_point: Vector3 = contact + _roof * tire.pitch_center_height
	if wheel.partner == null:
		# A leaning bike carries its weight beside the tire tracks; the pull must not turn it in.
		pull_point += right * (_center - pull_point).dot(right)
	body.push(forward * (total_long - resistance * signf(speed_long)), pull_point)
	body.push(right * total_lat, contact + _roof * tire.roll_center_height)
