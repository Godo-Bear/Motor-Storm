class_name TitleScreen
extends Control
## Start overlay. The click or key press also unlocks browser audio.

signal start_requested

@export var display_font: Font
@export var text_font: Font

const INK: Color = Color(0.98, 0.94, 0.86)
const ORANGE: Color = Color(1.0, 0.44, 0.08)
const CONTROLS: Array[Array] = [
	["DRIVE", "W A S D / ARROWS", "TRIGGERS + LEFT STICK"],
	["BOOST", "SHIFT", "RB"],
	["HANDBRAKE", "SPACE", "A"],
	["AIR PITCH", "W / S", "LEFT STICK"],
	["AIR YAW", "A / D", "LEFT STICK"],
	["AIR ROLL", "Q / E", "RIGHT STICK"],
	["RESPAWN", "R", "Y"],
	["TELEMETRY", "T / F3", "BACK"],
	["MUTE", "M", ""],
]

var ready_to_start: bool = false
var _time: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if visible and ready_to_start and event.is_action_pressed(&"start_race"):
		_begin()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if ready_to_start and click != null and click.pressed:
		_begin()


func _begin() -> void:
	visible = false
	start_requested.emit()


func _draw() -> void:
	var shade_width: float = minf(720.0, size.x * 0.62)
	var dark: Color = Color(0.05, 0.035, 0.03, 0.88)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(shade_width, 0), Vector2(shade_width - size.y * 0.22, size.y), Vector2(0, size.y)]),
		PackedColorArray([dark, Color(dark, 0.72), Color(dark, 0.72), dark]))
	var left: float = 64.0
	draw_string(display_font, Vector2(left + 34, 176), "PROJECT", HORIZONTAL_ALIGNMENT_LEFT, -1, 84, INK)
	draw_string(display_font, Vector2(left, 304), "OVERIDE", HORIZONTAL_ALIGNMENT_LEFT, -1, 168, ORANGE)
	draw_string(text_font, Vector2(left, 358), "Boost until it nearly blows. Hit the river. Do it again.", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, INK)
	var y: float = 424.0
	for row: Array in CONTROLS:
		draw_string(display_font, Vector2(left, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ORANGE)
		draw_string(text_font, Vector2(left + 142, y), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
		draw_string(text_font, Vector2(left + 318, y), row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(INK, 0.62))
		y += 34.0
	var prompt: String = "CLICK OR PRESS ENTER TO RACE" if ready_to_start else "BUILDING THE CANYON..."
	draw_string(display_font, Vector2(left, y + 46), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(INK, 0.7 + 0.3 * sin(_time * 4.0)))
