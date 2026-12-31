class_name PlayerInput
extends InputProvider
## Keyboard + gamepad. Bindings are registered in code so they cannot drift from the docs.

const ACTIONS: Dictionary[StringName, Dictionary] = {
	&"throttle": {"keys": [KEY_W, KEY_UP], "axis": JOY_AXIS_TRIGGER_RIGHT, "sign": 1.0},
	&"brake": {"keys": [KEY_S, KEY_DOWN], "axis": JOY_AXIS_TRIGGER_LEFT, "sign": 1.0},
	&"steer_left": {"keys": [KEY_A, KEY_LEFT], "buttons": [JOY_BUTTON_DPAD_LEFT]},
	&"steer_right": {"keys": [KEY_D, KEY_RIGHT], "buttons": [JOY_BUTTON_DPAD_RIGHT]},
	&"roll_left": {"keys": [KEY_Q]},
	&"roll_right": {"keys": [KEY_E]},
	&"handbrake": {"keys": [KEY_SPACE], "buttons": [JOY_BUTTON_A, JOY_BUTTON_X]},
	&"boost": {"keys": [KEY_SHIFT], "buttons": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]},
	&"reset_vehicle": {"keys": [KEY_R], "buttons": [JOY_BUTTON_Y]},
	&"start_race": {"keys": [KEY_ENTER, KEY_KP_ENTER], "buttons": [JOY_BUTTON_START]},
	&"pause": {"keys": [KEY_ESCAPE, KEY_P], "buttons": [JOY_BUTTON_START]},
	&"toggle_debug": {"keys": [KEY_F3, KEY_T], "buttons": [JOY_BUTTON_BACK]},
	&"toggle_mute": {"keys": [KEY_M]},
}

@export var config: InputConfig
@export var device: int = 0

## Set by the touch stick; only used in the air.
static var touch_pitch: float = 0.0

var _steer: float = 0.0
## Pitch keys double as throttle/brake, so keys already held at takeoff are ignored until re-pressed.
var _pitch_latched: bool = false
var _was_airborne: bool = false


static func register_actions() -> void:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action):
			continue
		var binding: Dictionary = ACTIONS[action]
		InputMap.add_action(action, 0.05)
		for key: Key in binding.get("keys", []):
			var key_event: InputEventKey = InputEventKey.new()
			key_event.physical_keycode = key
			InputMap.action_add_event(action, key_event)
		for button: JoyButton in binding.get("buttons", []):
			var button_event: InputEventJoypadButton = InputEventJoypadButton.new()
			button_event.button_index = button
			button_event.device = -1
			InputMap.action_add_event(action, button_event)
		if binding.has("axis"):
			var axis_event: InputEventJoypadMotion = InputEventJoypadMotion.new()
			axis_event.axis = binding["axis"]
			axis_event.axis_value = binding["sign"]
			axis_event.device = -1
			InputMap.action_add_event(action, axis_event)


static func shape_stick(value: float, settings: InputConfig) -> float:
	var magnitude: float = inverse_lerp(settings.stick_inner_deadzone, settings.stick_outer_deadzone, absf(value))
	return signf(value) * pow(clampf(magnitude, 0.0, 1.0), settings.stick_exponent)


func _ready() -> void:
	register_actions()


func poll(tick: int, vehicle: VehicleController, delta: float) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.tick = tick
	frame.throttle = _pressure(&"throttle")
	frame.brake = _pressure(&"brake")
	frame.handbrake = Input.is_action_pressed(&"handbrake")
	frame.boost = Input.is_action_pressed(&"boost")
	frame.reset = Input.is_action_pressed(&"reset_vehicle")

	var stick_x: float = shape_stick(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), config)
	var stick_y: float = shape_stick(Input.get_joy_axis(device, JOY_AXIS_LEFT_Y), config)
	var stick_roll: float = shape_stick(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), config)
	var digital: float = Input.get_axis(&"steer_left", &"steer_right")
	var ramp_time: float = config.keyboard_steer_attack if absf(digital) > 0.0 else config.keyboard_steer_release
	_steer = move_toward(_steer, digital, delta / ramp_time)
	frame.steer = clampf(_steer + stick_x, -1.0, 1.0)

	var key_pitch: float = _key_pitch()
	if vehicle.is_airborne() and not _was_airborne:
		_pitch_latched = not is_zero_approx(key_pitch)
	_was_airborne = vehicle.is_airborne()
	if is_zero_approx(key_pitch):
		_pitch_latched = false
	frame.air_pitch = clampf((0.0 if _pitch_latched else key_pitch) + stick_y + touch_pitch, -1.0, 1.0)
	frame.air_yaw = frame.steer
	frame.air_roll = clampf(Input.get_axis(&"roll_left", &"roll_right") + stick_roll, -1.0, 1.0)
	return frame


func _pressure(action: StringName) -> float:
	var raw: float = Input.get_action_strength(action)
	return clampf(inverse_lerp(config.trigger_deadzone, 1.0, raw), 0.0, 1.0)


## Keyboard only: triggers must not pitch the car.
func _key_pitch() -> float:
	var up: bool = Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var down: bool = Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	return float(up) - float(down)
