class_name SteeringSystem
extends RefCounted
## Speed-sensitive steering, counter-steer assist and drift stabilisation.

var steer: float = 0.0
## Angle between nose and direction of travel. + = sliding toward the right.
var body_slip: float = 0.0
var is_drifting: bool = false

var _config: SteeringConfig


func _init(config: VehicleConfig) -> void:
	_config = config.steering


func reset() -> void:
	steer = 0.0
	body_slip = 0.0
	is_drifting = false


func step(body: VehicleController, wheels: Array[WheelState], input: InputFrame, grounded: bool, delta: float) -> void:
	var local_velocity: Vector3 = body.linear_velocity * body.global_transform.basis
	var speed: float = body.linear_velocity.length()
	var moving_forward: bool = -local_velocity.z > _config.counter_steer_min_speed
	body_slip = atan2(local_velocity.x, -local_velocity.z) if moving_forward else 0.0
	is_drifting = grounded and absf(body_slip) > deg_to_rad(_config.drift_slip_angle_deg)

	var rate: float = _config.steer_rate if absf(input.steer) > absf(steer) else _config.return_rate
	steer = move_toward(steer, input.steer, rate * delta)
	var authority: float = Curves.sample(_config.speed_curve, speed * 3.6)
	for wheel: WheelState in wheels:
		var lock: float = deg_to_rad(wheel.axle.max_steer_deg)
		if is_zero_approx(lock):
			continue
		var angle: float = steer * lock * authority + body_slip * _config.counter_steer_assist * signf(lock)
		wheel.steer_angle = clampf(angle, -absf(lock), absf(lock))

	if not grounded:
		return
	var up: Vector3 = body.global_transform.basis.y
	var yaw_rate: float = body.angular_velocity.dot(up)
	var yaw_accel: float = -yaw_rate * _config.yaw_damping
	if is_drifting:
		yaw_accel -= input.steer * _config.drift_yaw_assist
		var excess: float = absf(body_slip) - deg_to_rad(_config.max_drift_angle_deg)
		if excess > 0.0:
			yaw_accel -= signf(body_slip) * excess * _config.drift_limit_strength
	body.spin(up * yaw_accel)
