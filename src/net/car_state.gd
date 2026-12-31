class_name CarState
extends RefCounted
## One car at one moment, packed into a few bytes for the network. Reads defensively: whatever
## arrives was written by somebody else's machine.

const SIZE: int = 52
const SPEED_LIMIT: float = 120.0
const SPIN_LIMIT: float = 40.0
const WORLD_LIMIT: float = 4000.0
const RPM_LIMIT: float = 12000.0

var id: int = 0
## Sender's clock in milliseconds and its share of the delay to the server.
var sent_at: int = 0
var half_trip: float = 0.0
var position: Vector3
var rotation: Quaternion = Quaternion.IDENTITY
var velocity: Vector3
var spin: Vector3
var steer_angle: float = 0.0
var rpm: float = 0.0
var heat: float = 0.0
var phase: VehicleController.Phase = VehicleController.Phase.DRIVING
var boosting: bool = false
var airborne: bool = false
var gates_passed: int = 0
var score: int = 0
## Goes up on every respawn, so a teleport is never mistaken for driving.
var life: int = 0


static func capture(car_id: int, racer: RacerProgress, delay: float) -> CarState:
	var car: VehicleController = racer.vehicle
	var state: CarState = CarState.new()
	state.id = car_id
	state.sent_at = Time.get_ticks_msec()
	state.half_trip = delay
	state.position = car.global_position
	state.rotation = car.global_transform.basis.orthonormalized().get_rotation_quaternion()
	state.velocity = car.linear_velocity
	state.spin = car.angular_velocity
	state.steer_angle = car.wheel_states()[0].steer_angle
	state.rpm = car.powertrain.rpm
	state.heat = car.heat_system.heat
	state.phase = car.phase
	state.boosting = car.heat_system.boosting
	state.airborne = car.is_airborne()
	state.gates_passed = racer.gates_passed
	state.score = racer.score
	state.life = car.lives
	return state


func write(out: StreamPeerBuffer) -> void:
	out.put_u8(id)
	out.put_u8(int(phase) | (4 if boosting else 0) | (8 if airborne else 0))
	out.put_u8(life & 0xff)
	out.put_u8(clampi(roundi(half_trip * 250.0), 0, 255))
	out.put_u32(sent_at & 0xffffffff)
	for axis: int in 3:
		out.put_float(position[axis])
	for part: float in [rotation.x, rotation.y, rotation.z, rotation.w]:
		out.put_16(_pack(part, 1.0))
	for axis: int in 3:
		out.put_16(_pack(velocity[axis], SPEED_LIMIT))
	for axis: int in 3:
		out.put_16(_pack(spin[axis], SPIN_LIMIT))
	out.put_16(_pack(steer_angle, PI))
	out.put_u16(clampi(roundi(rpm / RPM_LIMIT * 65535.0), 0, 65535))
	out.put_u16(clampi(roundi(heat * 65535.0), 0, 65535))
	out.put_u16(clampi(gates_passed, 0, 65535))
	out.put_u32(clampi(score, 0, 0x7fffffff))


## Returns null when the numbers make no sense.
static func read(from: StreamPeerBuffer) -> CarState:
	var state: CarState = CarState.new()
	state.id = from.get_u8()
	var flags: int = from.get_u8()
	state.phase = mini(flags & 3, 2) as VehicleController.Phase
	state.boosting = flags & 4 != 0
	state.airborne = flags & 8 != 0
	state.life = from.get_u8()
	state.half_trip = from.get_u8() / 250.0
	state.sent_at = from.get_u32()
	state.position = Vector3(from.get_float(), from.get_float(), from.get_float())
	var turn: Quaternion = Quaternion(_unpack(from, 1.0), _unpack(from, 1.0), _unpack(from, 1.0), _unpack(from, 1.0))
	state.velocity = Vector3(_unpack(from, SPEED_LIMIT), _unpack(from, SPEED_LIMIT), _unpack(from, SPEED_LIMIT))
	state.spin = Vector3(_unpack(from, SPIN_LIMIT), _unpack(from, SPIN_LIMIT), _unpack(from, SPIN_LIMIT))
	state.steer_angle = _unpack(from, PI)
	state.rpm = from.get_u16() / 65535.0 * RPM_LIMIT
	state.heat = from.get_u16() / 65535.0
	state.gates_passed = from.get_u16()
	state.score = from.get_u32()
	if not state.position.is_finite() or state.position.length() > WORLD_LIMIT or turn.length() < 0.5:
		return null
	state.rotation = turn.normalized()
	return state


static func _pack(value: float, limit: float) -> int:
	return roundi(clampf(value / limit, -1.0, 1.0) * 32767.0)


static func _unpack(from: StreamPeerBuffer, limit: float) -> float:
	return from.get_16() / 32767.0 * limit


static func pack(states: Array[CarState]) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	for state: CarState in states:
		state.write(out)
	return out.data_array


static func unpack(bytes: PackedByteArray) -> Array[CarState]:
	var states: Array[CarState] = []
	if bytes.size() % SIZE != 0:
		return states
	var from: StreamPeerBuffer = StreamPeerBuffer.new()
	from.data_array = bytes
	for i: int in bytes.size() / SIZE:
		from.seek(i * SIZE)
		var state: CarState = read(from)
		if state != null:
			states.append(state)
	return states
