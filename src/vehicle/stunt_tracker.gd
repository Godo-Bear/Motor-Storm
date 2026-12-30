class_name StuntTracker
extends RefCounted
## Accumulates rotation while airborne and names what was completed on a clean landing.

var rotation: Vector3 = Vector3.ZERO

var _tolerance: float


func _init(config: VehicleConfig) -> void:
	_tolerance = deg_to_rad(config.air.stunt_tolerance_deg)


func reset() -> void:
	rotation = Vector3.ZERO


func step(body: VehicleController, delta: float) -> void:
	rotation += (body.angular_velocity * body.global_transform.basis) * delta


## Completed full rotations: x = pitch (+ back / - front), y = yaw spins, z = rolls.
func completed() -> Vector3i:
	var result: Vector3i = Vector3i.ZERO
	for axis: int in 3:
		result[axis] = int(signf(rotation[axis])) * floori((absf(rotation[axis]) + _tolerance) / TAU)
	return result


static func describe(flips: Vector3i) -> String:
	var names: PackedStringArray = PackedStringArray()
	if flips.x != 0:
		names.append(_multiple(flips.x) + ("BACKFLIP" if flips.x > 0 else "FRONTFLIP"))
	if flips.z != 0:
		names.append(_multiple(flips.z) + "BARREL ROLL")
	if flips.y != 0:
		names.append(_multiple(flips.y) + "360 SPIN")
	return " + ".join(names)


static func _multiple(count: int) -> String:
	match absi(count):
		1:
			return ""
		2:
			return "DOUBLE "
		3:
			return "TRIPLE "
		_:
			return "%dX " % absi(count)
