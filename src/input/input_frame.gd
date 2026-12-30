class_name InputFrame
extends RefCounted
## One tick of driver intent. This is the only thing that steers a vehicle, so players, AI, replays
## and network peers are interchangeable.

const PACKED_SIZE: int = 12

var tick: int = 0
var throttle: float = 0.0
var brake: float = 0.0
## +1 = right.
var steer: float = 0.0
var handbrake: bool = false
var boost: bool = false
## +1 = nose up (backflip).
var air_pitch: float = 0.0
## +1 = roll right.
var air_roll: float = 0.0
## +1 = nose right.
var air_yaw: float = 0.0
var reset: bool = false


func to_bytes() -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(PACKED_SIZE)
	bytes.encode_u32(0, tick)
	bytes.encode_u8(4, roundi(clampf(throttle, 0.0, 1.0) * 255.0))
	bytes.encode_u8(5, roundi(clampf(brake, 0.0, 1.0) * 255.0))
	bytes.encode_s8(6, roundi(clampf(steer, -1.0, 1.0) * 127.0))
	bytes.encode_s8(7, roundi(clampf(air_pitch, -1.0, 1.0) * 127.0))
	bytes.encode_s8(8, roundi(clampf(air_roll, -1.0, 1.0) * 127.0))
	bytes.encode_s8(9, roundi(clampf(air_yaw, -1.0, 1.0) * 127.0))
	bytes.encode_u8(10, int(handbrake) | (int(boost) << 1) | (int(reset) << 2))
	return bytes


static func from_bytes(bytes: PackedByteArray) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.tick = bytes.decode_u32(0)
	frame.throttle = bytes.decode_u8(4) / 255.0
	frame.brake = bytes.decode_u8(5) / 255.0
	frame.steer = bytes.decode_s8(6) / 127.0
	frame.air_pitch = bytes.decode_s8(7) / 127.0
	frame.air_roll = bytes.decode_s8(8) / 127.0
	frame.air_yaw = bytes.decode_s8(9) / 127.0
	var flags: int = bytes.decode_u8(10)
	frame.handbrake = flags & 1 != 0
	frame.boost = flags & 2 != 0
	frame.reset = flags & 4 != 0
	return frame
