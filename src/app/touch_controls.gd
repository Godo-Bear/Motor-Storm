class_name TouchControls
extends Control
## Thumb controls for phones: a floating stick on the left, pedals on the right. They press the
## same input actions as the keyboard, so the car cannot tell the difference.

signal pause_pressed

const STICK_REACH: float = 105.0
const DEAD_ZONE: float = 0.08

class Pad:
	extends RefCounted
	var id: StringName
	var label: String
	var center: Vector2
	var radius: float
	var actions: Array[StringName]
	var color: Color
	var touches: int = 0

var _pads: Array[Pad] = []
## Finger index -> Pad, or null for the steering thumb.
var _fingers: Dictionary[int, Pad] = {}
var _stick_finger: int = -1
var _stick_origin: Vector2
var _stick: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_pad(&"gas", "GAS", 118.0, [&"throttle"], UiKit.GREEN)
	_add_pad(&"brake", "BRAKE", 84.0, [&"brake"], UiKit.RED)
	# Boost and drift also hold the throttle, so one thumb is enough.
	_add_pad(&"boost", "BOOST", 88.0, [&"boost", &"throttle"], UiKit.YELLOW)
	_add_pad(&"drift", "DRIFT", 74.0, [&"handbrake"], Color(0.62, 0.82, 1.0))
	_add_pad(&"reset", "RESET", 44.0, [&"reset_vehicle"], UiKit.INK)
	_add_pad(&"pause", "II", 44.0, [], UiKit.INK)
	resized.connect(_layout)
	visibility_changed.connect(_release_all)
	_layout()


func _add_pad(id: StringName, label: String, radius: float, actions: Array[StringName], color: Color) -> void:
	var pad: Pad = Pad.new()
	pad.id = id
	pad.label = label
	pad.radius = radius
	pad.actions = actions
	pad.color = color
	_pads.append(pad)


func _layout() -> void:
	var corner: Vector2 = size
	var places: Dictionary[StringName, Vector2] = {
		&"gas": corner - Vector2(170, 165), &"brake": corner - Vector2(385, 115), &"boost": corner - Vector2(155, 385),
		&"drift": corner - Vector2(355, 300), &"reset": Vector2(400, 92), &"pause": Vector2(510, 92)}
	for pad: Pad in _pads:
		pad.center = places[pad.id]
	_stick_origin = _rest()
	queue_redraw()


func _rest() -> Vector2:
	return Vector2(230, size.y - 210)


func pad_center(id: StringName) -> Vector2:
	for pad: Pad in _pads:
		if pad.id == id:
			return pad.center
	return Vector2.ZERO


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_press(touch.index, touch.position)
		else:
			_release(touch.index)
		return
	var drag: InputEventScreenDrag = event as InputEventScreenDrag
	if drag != null:
		_drag(drag.index, drag.position)


func _pad_at(at: Vector2) -> Pad:
	var best: Pad = null
	var best_gap: float = 26.0
	for pad: Pad in _pads:
		var gap: float = at.distance_to(pad.center) - pad.radius
		if gap < best_gap:
			best_gap = gap
			best = pad
	return best


func _press(finger: int, at: Vector2) -> void:
	var pad: Pad = _pad_at(at)
	if pad != null:
		_hold(finger, pad)
		if pad.id == &"pause":
			_release_all()
			pause_pressed.emit()
	elif at.x < size.x * 0.5 and _stick_finger < 0:
		_stick_finger = finger
		_stick_origin = at.clamp(Vector2(STICK_REACH, STICK_REACH), size - Vector2(STICK_REACH, STICK_REACH) * 0.8)
		_steer_to(at)
	queue_redraw()


func _drag(finger: int, at: Vector2) -> void:
	if finger == _stick_finger:
		_steer_to(at)
	elif _fingers.has(finger):
		# Rolling the thumb from gas onto boost works without lifting it.
		var pad: Pad = _pad_at(at)
		if pad != null and pad != _fingers[finger] and pad.id != &"pause" and pad.id != &"reset":
			_let_go(finger)
			_hold(finger, pad)
	queue_redraw()


func _release(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		_stick_origin = _rest()
		_stick = Vector2.ZERO
		_send_steer()
	else:
		_let_go(finger)
	queue_redraw()


func _hold(finger: int, pad: Pad) -> void:
	_fingers[finger] = pad
	pad.touches += 1
	_send_pads()


func _let_go(finger: int) -> void:
	if not _fingers.has(finger):
		return
	_fingers[finger].touches = maxi(_fingers[finger].touches - 1, 0)
	_fingers.erase(finger)
	_send_pads()


func _release_all() -> void:
	if is_visible_in_tree() and _fingers.is_empty() and _stick_finger < 0:
		return
	_fingers.clear()
	_stick_finger = -1
	_stick = Vector2.ZERO
	_stick_origin = _rest()
	for pad: Pad in _pads:
		pad.touches = 0
	_send_pads()
	_send_steer()
	queue_redraw()


func _exit_tree() -> void:
	_fingers.clear()
	for pad: Pad in _pads:
		pad.touches = 0
	_stick = Vector2.ZERO
	_send_pads()
	_send_steer()


func _send_pads() -> void:
	var wanted: Dictionary[StringName, bool] = {}
	for pad: Pad in _pads:
		for action: StringName in pad.actions:
			wanted[action] = wanted.get(action, false) or pad.touches > 0
	for action: StringName in wanted:
		if wanted[action]:
			Input.action_press(action)
		elif Input.is_action_pressed(action):
			Input.action_release(action)


func _steer_to(at: Vector2) -> void:
	_stick = ((at - _stick_origin) / STICK_REACH).limit_length(1.0)
	_send_steer()


func _send_steer() -> void:
	var amount: float = 0.0 if absf(_stick.x) < DEAD_ZONE else _stick.x
	for side: Array in [[&"steer_left", -amount], [&"steer_right", amount]]:
		if (side[1] as float) > 0.0:
			Input.action_press(side[0], side[1])
		elif Input.is_action_pressed(side[0]):
			Input.action_release(side[0])
	# Pulling the stick back lifts the nose while airborne.
	PlayerInput.touch_pitch = 0.0 if absf(_stick.y) < 0.35 else _stick.y


func _draw() -> void:
	var base: float = 0.42 if _stick_finger >= 0 else 0.24
	draw_circle(_stick_origin, STICK_REACH + 22.0, Color(0.05, 0.04, 0.035, base))
	draw_arc(_stick_origin, STICK_REACH + 22.0, 0.0, TAU, 48, Color(UiKit.INK, base + 0.15), 3.0, true)
	draw_circle(_stick_origin + _stick * STICK_REACH, 52.0, Color(UiKit.ORANGE, 0.9 if _stick_finger >= 0 else 0.5))
	for side: float in [-1.0, 1.0]:
		var tip: Vector2 = _stick_origin + Vector2(side * (STICK_REACH + 6.0), 0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 18, -13), tip + Vector2(-side * 18, 13)]), Color(UiKit.INK, 0.6))
	for pad: Pad in _pads:
		var held: bool = pad.touches > 0
		draw_circle(pad.center, pad.radius, Color(pad.color, 0.75) if held else Color(0.05, 0.04, 0.035, 0.42))
		draw_arc(pad.center, pad.radius, 0.0, TAU, 40, Color(pad.color, 0.95 if held else 0.7), 4.0, true)
		var font_size: int = int(clampf(pad.radius * 0.42, 22.0, 44.0))
		var width: float = UiKit.display_font().get_string_size(pad.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(UiKit.display_font(), pad.center + Vector2(-width * 0.5, font_size * 0.35), pad.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiKit.DARK if held else UiKit.INK)
