class_name Hud
extends Control
## Race HUD. Reads vehicle and race state once per frame and draws it; owns no game logic.

const INK: Color = Color(0.97, 0.94, 0.87)
const DIM: Color = Color(0.97, 0.94, 0.87, 0.62)
const PLATE: Color = Color(0.05, 0.04, 0.035, 0.66)
const ORANGE: Color = Color(1.0, 0.44, 0.08)
const YELLOW: Color = Color(1.0, 0.8, 0.22)
const RED: Color = Color(1.0, 0.15, 0.06)
const GREEN: Color = Color(0.55, 0.9, 0.4)
const SLANT: float = 0.22

@export var config: PresentationConfig
@export var display_font: Font
@export var text_font: Font

var vehicle: VehicleController
var racer: RacerProgress
var race: RaceManager

var _message: String = ""
var _message_detail: String = ""
var _message_color: Color = INK
var _message_age: float = INF
var _message_hold: float = 1.6
var _countdown: int = -1
var _countdown_age: float = INF
var _bounds_left: float = 0.0
var _time: float = 0.0
var _shown_heat: float = 0.0
var _shown_rpm: float = 0.0
var _vignette: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.show_behind_parent = true
	var material_vignette: ShaderMaterial = ShaderMaterial.new()
	material_vignette.shader = load("res://assets/shaders/heat_vignette.gdshader")
	_vignette.material = material_vignette
	add_child(_vignette)


func follow(target: VehicleController, progress: RacerProgress, manager: RaceManager) -> void:
	vehicle = target
	racer = progress
	race = manager
	vehicle.exploded.connect(func(_origin: Vector3) -> void: announce("ENGINE BLOWN", "", RED, 2.0))
	vehicle.crashed.connect(func(cause: String) -> void: announce(cause, "", RED, 1.8))
	vehicle.landed.connect(_on_landed)
	vehicle.stunt_completed.connect(func(_flips: Vector3i, text: String) -> void:
		announce(text, "COOL AIR  -%d%% HEAT" % roundi(vehicle.config.heat.stunt_heat_dump * 100.0), YELLOW, 2.0))
	race.countdown_changed.connect(func(seconds: int) -> void:
		_countdown = seconds
		_countdown_age = 0.0)
	race.lap_completed.connect(func(who: RacerProgress, time: float, best: bool) -> void:
		if who == racer:
			announce("BEST LAP" if best else "LAP COMPLETE", format_time(time), GREEN if best else INK, 2.4))
	race.race_finished.connect(func(who: RacerProgress, wrecked: bool) -> void:
		if who == racer:
			announce("EXPLODED ACROSS THE LINE" if wrecked else "FINISHED", format_time(who.total_time), YELLOW, 5.0))
	race.gate_passed.connect(func(who: RacerProgress, index: int) -> void:
		if who == racer and index != 0:
			announce("CHECKPOINT", race.gates[index]["name"], INK, 1.1))
	race.out_of_bounds_changed.connect(func(who: RacerProgress, seconds: float) -> void:
		if who == racer:
			_bounds_left = seconds)


func announce(text: String, detail: String, color: Color, hold: float) -> void:
	_message = text
	_message_detail = detail
	_message_color = color
	_message_hold = hold
	_message_age = 0.0


func clear_messages() -> void:
	_message_age = INF
	_bounds_left = 0.0


static func format_time(seconds: float) -> String:
	var whole: int = int(seconds)
	return "%d:%02d.%02d" % [whole / 60, whole % 60, int(fmod(seconds, 1.0) * 100.0)]


func _on_landed(report: LandingReport) -> void:
	if report.grade == LandingReport.Grade.CLEAN and report.air_time >= vehicle.config.landing.clean_min_air_time and report.flips == Vector3i.ZERO:
		announce("CLEAN LANDING", "%.1f s AIR" % report.air_time, GREEN, 1.2)
	elif report.grade == LandingReport.Grade.SKETCHY:
		announce("SKETCHY", "%d° OFF" % roundi(report.angle_deg), ORANGE, 1.2)


func _process(delta: float) -> void:
	if vehicle == null:
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	_time += real_delta
	_message_age += real_delta
	_countdown_age += real_delta
	_shown_heat = lerpf(_shown_heat, vehicle.heat_system.heat, Curves.damp(16.0, real_delta))
	_shown_rpm = lerpf(_shown_rpm, vehicle.powertrain.rpm, Curves.damp(20.0, real_delta))
	var warning: float = vehicle.config.heat.warning_threshold
	var strength: float = 0.0
	if vehicle.heat_system.in_warning and not vehicle.is_wrecked():
		var hot: float = inverse_lerp(warning, 1.0, vehicle.heat_system.heat)
		strength = (0.3 + 0.45 * hot) * (0.6 + 0.4 * _pulse())
	(_vignette.material as ShaderMaterial).set_shader_parameter(&"strength", strength)
	queue_redraw()


func _pulse() -> float:
	return 0.5 + 0.5 * sin(_time * lerpf(9.0, 20.0, clampf(inverse_lerp(0.8, 1.0, _shown_heat), 0.0, 1.0)))


func _draw() -> void:
	if vehicle == null:
		return
	_draw_lap_panel(Vector2(44, 36))
	_draw_gate_hint(Vector2(size.x * 0.5, 40))
	_draw_heat_gauge(Vector2(56, size.y - 108))
	_draw_speed(Vector2(size.x - 56, size.y - 56))
	_draw_message()
	_draw_countdown()
	_draw_alerts()


# --- Pieces ---------------------------------------------------------------------------------------

func _text(at: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, font: Font = null) -> float:
	var used: Font = font if font != null else display_font
	var width: float = used.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x: float = at.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	draw_string_outline(used, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(font_size / 9, 4), Color(0.04, 0.03, 0.025, 0.55 * color.a))
	draw_string(used, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return width


## Parallelogram leaning with the italic display face.
func _slab(rect: Rect2, color: Color) -> void:
	if rect.size.x <= 0.5:
		return
	var lean: float = rect.size.y * SLANT
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(lean, 0), rect.position + Vector2(rect.size.x + lean, 0),
		rect.end, rect.position + Vector2(0, rect.size.y)]), color)


func _draw_lap_panel(at: Vector2) -> void:
	_slab(Rect2(at, Vector2(250, 112)), PLATE)
	var lap: String = "LAP %d/%d" % [racer.lap, race.lap_count]
	_text(at + Vector2(32, 34), lap, 30, ORANGE)
	_text(at + Vector2(27, 82), format_time(racer.lap_time), 54, INK)
	var last: String = format_time(racer.last_lap) if racer.last_lap > 0.0 else "--"
	var best: String = format_time(racer.best_lap) if racer.best_lap > 0.0 else "--"
	_text(at + Vector2(14, 104), "LAST %s     BEST %s" % [last, best], 19, DIM, HORIZONTAL_ALIGNMENT_LEFT, text_font)


func _draw_gate_hint(at: Vector2) -> void:
	if race.state != RaceManager.State.RACING or racer.finished:
		return
	var gate: Dictionary = race.gates[racer.next_gate]
	var to_gate: Vector3 = (gate["center"] as Vector3) - vehicle.global_position
	to_gate.y = 0.0
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var local: Vector3 = to_gate * camera.global_transform.basis
	var angle: float = atan2(local.x, -local.z)
	var tip: Vector2 = at + Vector2(0, 16)
	var forward: Vector2 = Vector2.UP.rotated(angle)
	var side: Vector2 = forward.orthogonal()
	draw_colored_polygon(PackedVector2Array([
		tip + forward * 22.0, tip + side * 15.0 - forward * 15.0, tip - forward * 6.0, tip - side * 15.0 - forward * 15.0]), ORANGE)
	_text(at + Vector2(0, 66), "%s   %d m" % [gate["name"], roundi(to_gate.length())], 24, INK, HORIZONTAL_ALIGNMENT_CENTER, text_font)


func _draw_heat_gauge(at: Vector2) -> void:
	const LENGTH: float = 470.0
	const HEIGHT: float = 46.0
	var warning: float = vehicle.config.heat.warning_threshold
	var hot: bool = vehicle.heat_system.in_warning
	var pulse: float = _pulse() if hot else 0.0
	var frame: Rect2 = Rect2(at - Vector2(6, 6), Vector2(LENGTH + 12, HEIGHT + 12))
	_slab(frame, RED.lerp(Color(1, 0.85, 0.6), pulse) if hot else PLATE)
	_slab(Rect2(at, Vector2(LENGTH, HEIGHT)), Color(0.09, 0.07, 0.06, 0.95))
	_slab(Rect2(at + Vector2(LENGTH * warning, 0), Vector2(LENGTH * (1.0 - warning), HEIGHT)), Color(0.42, 0.05, 0.02, 0.9))
	const SEGMENTS: int = 20
	for i: int in SEGMENTS:
		var start: float = float(i) / SEGMENTS
		var fill: float = clampf((_shown_heat - start) * SEGMENTS, 0.0, 1.0)
		if fill <= 0.0:
			break
		var color: Color = YELLOW.lerp(ORANGE, clampf(start / 0.6, 0.0, 1.0)).lerp(RED, smoothstep(0.55, 0.85, start))
		if vehicle.heat_system.boosting:
			color = color.lightened(0.25)
		_slab(Rect2(at + Vector2(LENGTH * start + 2.0, 4), Vector2((LENGTH / SEGMENTS - 4.0) * fill, HEIGHT - 8)), color)
	var label: String = "HEAT"
	var label_color: Color = INK
	if vehicle.current_water != null and _shown_heat > vehicle.heat_system.ambient + 0.02:
		label = "COOLING"
		label_color = Color(0.5, 0.85, 1.0)
	elif hot:
		label = "OVERHEATING"
		label_color = RED.lerp(INK, pulse)
	elif vehicle.heat_system.boosting:
		label = "BOOST"
		label_color = YELLOW
	_text(at + Vector2(14, -14), label, 38, label_color)
	_text(at + Vector2(LENGTH + 10, -14), "%d%%" % roundi(_shown_heat * 100.0), 38, label_color, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_speed(at: Vector2) -> void:
	var speed: float = vehicle.linear_velocity.length() * (2.23694 if config.use_mph else 3.6)
	var width: float = 330.0
	var bar: Rect2 = Rect2(at + Vector2(-width - 8, -24), Vector2(width, 20))
	_slab(bar.grow(5), PLATE)
	var redline: float = vehicle.config.powertrain.redline_rpm
	const SEGMENTS: int = 26
	for i: int in SEGMENTS:
		var start: float = float(i) / SEGMENTS
		var lit: bool = _shown_rpm / config.max_gauge_rpm > start
		var is_red: bool = start * config.max_gauge_rpm > redline * 0.9
		var color: Color = RED if is_red else INK
		_slab(Rect2(bar.position + Vector2(width * start, 0), Vector2(width / SEGMENTS - 3.0, bar.size.y)), color if lit else Color(color, 0.14))
	_text(at + Vector2(-76, -44), "%d" % roundi(speed), 118, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(at + Vector2(-66, -48), "MPH" if config.use_mph else "KM/H", 26, DIM)
	var gear: int = vehicle.powertrain.gear
	_text(at + Vector2(-66, -80), "R" if gear == 0 else str(gear), 58, ORANGE)

	var label: String = "AIR"
	var chip: Color = Color(0.62, 0.82, 1.0)
	if not vehicle.is_airborne() and vehicle.current_surface != null:
		label = vehicle.current_surface.hud_label
		chip = vehicle.current_surface.hud_color
	var chip_rect: Rect2 = Rect2(at + Vector2(-width - 2, -84), Vector2(100, 32))
	_slab(chip_rect.grow(5), PLATE)
	_slab(chip_rect, chip)
	_text(chip_rect.get_center() + Vector2(3, 10), label, 27, Color(0.07, 0.05, 0.04), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_message() -> void:
	var left: float = _message_hold + 0.35 - _message_age
	if left <= 0.0:
		return
	var alpha: float = clampf(left / 0.35, 0.0, 1.0)
	var punch: float = 1.0 + 0.35 * exp(-_message_age * 16.0)
	var at: Vector2 = Vector2(size.x * 0.5, size.y * 0.29)
	_text(at, _message, int(74 * punch), Color(_message_color, alpha), HORIZONTAL_ALIGNMENT_CENTER)
	if _message_detail != "":
		_text(at + Vector2(0, 40), _message_detail, 32, Color(INK, alpha), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_countdown() -> void:
	if _countdown < 0 or _countdown_age > 1.0:
		return
	var alpha: float = 1.0 - smoothstep(0.6, 1.0, _countdown_age)
	var text: String = "GO" if _countdown == 0 else str(_countdown)
	var font_size: int = int(210 * (1.0 + 0.5 * exp(-_countdown_age * 14.0)))
	_text(Vector2(size.x * 0.5, size.y * 0.5), text, font_size, Color(ORANGE if _countdown == 0 else INK, alpha), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_alerts() -> void:
	var at: Vector2 = Vector2(size.x * 0.5, size.y * 0.72)
	if vehicle.is_wrecked() and vehicle.phase_time > 0.7:
		_text(at, "BACK IN %.1f" % vehicle.respawn_time_left(), 40, INK, HORIZONTAL_ALIGNMENT_CENTER)
		_text(at + Vector2(0, 32), "R  RESPAWN NOW", 24, DIM, HORIZONTAL_ALIGNMENT_CENTER, text_font)
	elif _bounds_left > 0.0:
		_text(at, "LEAVING THE FESTIVAL  %.1f" % _bounds_left, 44, RED.lerp(INK, _pulse()), HORIZONTAL_ALIGNMENT_CENTER)
	elif racer.finished:
		_text(at, "ENTER  RACE AGAIN", 34, INK, HORIZONTAL_ALIGNMENT_CENTER)
