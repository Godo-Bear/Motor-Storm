class_name AirControl
extends RefCounted
## Airborne detection plus rate-based pitch / yaw / roll control.

var is_airborne: bool = false
var air_time: float = 0.0

var _config: AirControlConfig


func _init(config: VehicleConfig) -> void:
	_config = config.air


func reset() -> void:
	is_airborne = false
	air_time = 0.0


## Returns true on the tick the vehicle touches down after being airborne.
func update_state(touching: bool, delta: float) -> bool:
	if touching:
		var landed: bool = is_airborne
		is_airborne = false
		if not landed:
			air_time = 0.0
		return landed
	air_time += delta
	is_airborne = air_time > _config.airborne_delay
	return false


func step(body: VehicleController, input: InputFrame) -> void:
	var basis: Basis = body.global_transform.basis
	var rate: Vector3 = body.angular_velocity * basis
	var command: Vector3 = Vector3(input.air_pitch, -input.air_yaw, -input.air_roll)
	var max_rate: Vector3 = Vector3(_config.max_pitch_rate, _config.max_yaw_rate, _config.max_roll_rate)
	var max_accel: Vector3 = Vector3(_config.max_pitch_accel, _config.max_yaw_accel, _config.max_roll_accel)
	var hands_off: bool = command.length() < 0.05
	var tilt: float = basis.y.angle_to(Vector3.UP)
	# Letting go mid-flip coasts on around, and the car catches itself as it comes back upright.
	var is_catching: bool = hands_off and tilt < deg_to_rad(_config.auto_level_max_angle_deg)
	var damping: float = _config.auto_level_damping if is_catching else _config.angular_damping
	var accel: Vector3 = Vector3.ZERO
	for axis: int in 3:
		if absf(command[axis]) > 0.01:
			var wanted: float = (command[axis] * max_rate[axis] - rate[axis]) * _config.response
			accel[axis] = clampf(wanted, -max_accel[axis], max_accel[axis])
		else:
			accel[axis] = -rate[axis] * damping
	if is_catching and tilt > 0.01:
		accel += (basis.y.cross(Vector3.UP).normalized() * tilt * _config.auto_level_strength) * basis
	body.spin(basis * accel)
