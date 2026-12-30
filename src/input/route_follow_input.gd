class_name RouteFollowInput
extends InputProvider
## Simple line follower. It exists to prove the track can be lapped through the same InputFrame a
## player uses, and drives the title-screen demo. The real racing AI is a later milestone.

@export var look_ahead_base: float = 9.0
@export var look_ahead_per_speed: float = 0.55
@export var cruise_speed: float = 30.0
@export var min_corner_speed: float = 13.0
@export var lateral_acceleration: float = 10.5
@export var braking_acceleration: float = 7.0
@export var waypoint_radius: float = 10.0
@export var use_boost: bool = true
@export var boost_heat_limit: float = 0.55

var track: TrackBuilder
## When set, the driver steers through these points instead of the main road.
var waypoints: PackedVector3Array = PackedVector3Array()
var waypoint_index: int = 0
var _boosting: bool = false


func poll(tick: int, vehicle: VehicleController, _delta: float) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.tick = tick
	var position: Vector3 = vehicle.global_position
	var speed: float = vehicle.linear_velocity.length()
	var reach: float = look_ahead_base + speed * look_ahead_per_speed
	var target: Vector3
	var target_speed: float = cruise_speed
	if waypoint_index < waypoints.size():
		target = waypoints[waypoint_index]
		var is_behind: bool = (target - position).dot(vehicle.linear_velocity) < 0.0
		if is_behind or Vector2(target.x - position.x, target.z - position.z).length() < waypoint_radius:
			waypoint_index += 1
	else:
		var along: float = track.route.closest_distance(position)
		target = track.route.position_at(along + reach)
		target_speed = _corner_speed(along, speed)
	var local: Vector3 = vehicle.global_transform.affine_inverse() * target
	var angle: float = atan2(local.x, -local.z)
	if waypoint_index < waypoints.size():
		target_speed = lerpf(cruise_speed, min_corner_speed, clampf(absf(angle) - 0.25, 0.0, 1.0))
	frame.steer = clampf(angle * 2.4, -1.0, 1.0)
	var error: float = target_speed - speed
	frame.throttle = clampf(error * 0.6, 0.0, 1.0)
	frame.brake = clampf(-error * 0.25 - 0.1, 0.0, 1.0)
	if vehicle.is_airborne():
		frame.throttle = 0.4
		frame.brake = 0.0
	var heat: float = vehicle.heat_system.heat
	_boosting = use_boost and error > 5.0 and absf(angle) < 0.12 and heat < (boost_heat_limit if _boosting else boost_heat_limit * 0.5)
	frame.boost = _boosting
	return frame


func _corner_speed(along: float, speed: float) -> float:
	var allowed: float = cruise_speed
	var horizon: float = 12.0 + speed * speed / (2.0 * braking_acceleration)
	var offset: float = 0.0
	while offset < horizon:
		var radius: float = track.route.radius_at(along + offset)
		var corner: float = maxf(min_corner_speed, sqrt(lateral_acceleration * radius))
		allowed = minf(allowed, sqrt(corner * corner + 2.0 * braking_acceleration * offset))
		offset += 6.0
	return allowed
