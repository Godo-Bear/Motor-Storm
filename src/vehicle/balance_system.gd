class_name BalanceSystem
extends RefCounted
## The rider of a two-wheeler. The simulated body is held upright, which keeps the tires predictable;
## the bike everyone sees leans by the angle its cornering force really calls for.

## Lean of the visible bike in radians, positive = to the left.
var lean: float = 0.0

var _config: BalanceConfig


func _init(config: BalanceConfig) -> void:
	_config = config


## Keeps the bike on its wheels while at least one of them touches the ground.
func hold(body: VehicleController) -> void:
	var basis: Basis = body.global_transform.basis
	var forward: Vector3 = -basis.z
	var ground: Vector3 = body.suspension.average_normal
	# Half way between "square to the ground" and "square to gravity" on side slopes.
	var upright: Vector3 = (ground + Vector3.UP).normalized()
	upright = (upright - forward * upright.dot(forward)).normalized()
	var error: float = basis.y.signed_angle_to(upright, forward)
	body.spin(forward * (error * _config.hold_strength - body.angular_velocity.dot(forward) * _config.hold_damping))

	var right: Vector3 = basis.x
	var pitch: float = asin(clampf(forward.dot(ground), -1.0, 1.0))
	var excess: float = maxf(pitch - deg_to_rad(_config.max_wheelie_deg), 0.0) + minf(pitch + deg_to_rad(_config.max_stoppie_deg), 0.0)
	if excess != 0.0:
		body.spin(right * (-excess * _config.pitch_strength - body.angular_velocity.dot(right) * _config.pitch_damping))


func update_lean(body: VehicleController, gravity: float, delta: float) -> void:
	var wanted: float = 0.0
	if body.suspension.grounded_count > 0 and not body.is_wrecked() and body.linear_velocity.length() > _config.lean_speed:
		var turning: float = body.angular_velocity.dot(body.global_transform.basis.y)
		var limit: float = deg_to_rad(_config.max_lean_deg)
		wanted = clampf(atan(body.forward_speed() * turning / gravity), -limit, limit)
	lean = lerpf(lean, wanted, Curves.damp(_config.lean_rate, delta))
