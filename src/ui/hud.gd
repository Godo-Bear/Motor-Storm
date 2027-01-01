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

## A piece of text waiting to be drawn.
class Word:
	var font: Font
	var font_size: int
	var text: String
	var at: Vector2
	var color: Color
	var stretch: float


const REFRESH: float = 0.033
## Old cars crushed within this many seconds of each other count as one run.
const CRUNCH_WINDOW: float = 1.5

var vehicle: VehicleController
var racer: RacerProgress
var race: RaceManager
var track: TrackBuilder
## Phones: gauges move out of the way of the thumb controls.
var touch_layout: bool = false
## Half-width view in split screen.
var compact: bool = false
## The camera this HUD belongs to.
var view_camera: Camera3D
## Set in stunt sessions, which show points instead of laps and gates.
var judge: StuntJudge
var _targets: Array = []
var _shown_score: float = 0.0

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
var _minimap: Minimap
var _markers: MapMarkers
var _shapes: ShapeBatch = ShapeBatch.new()
var _words: Array[Word] = []
## Placement of the piece being drawn; phones show some of them smaller.
var _origin: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _arrow_angle: float = 0.0
var _wrong_way: float = 0.0
var _shown_place: int = 0
var _place_age: float = INF
var _redraw_wait: float = 0.0
var _crunches: int = 0
var _crunch_time: float = -INF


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


func follow(target: VehicleController, progress: RacerProgress, manager: RaceManager, on_track: TrackBuilder) -> void:
	track = on_track
	_minimap = Minimap.new()
	add_child(_minimap)
	_minimap.show_track(track, 210.0)
	_markers = MapMarkers.new()
	_markers.follow(_minimap, progress, manager)
	_place_minimap()
	resized.connect(_place_minimap)
	vehicle = target
	racer = progress
	race = manager
	vehicle.exploded.connect(func(_origin: Vector3) -> void: announce("ENGINE BLOWN", "", RED, 2.0))
	vehicle.blasted.connect(func(_closeness: float) -> void: announce("HIT BY A BLAST", "", ORANGE, 1.4))
	vehicle.crashed.connect(func(cause: String) -> void: announce(cause, "", RED, 1.8))
	vehicle.flattened.connect(func(other: VehicleController) -> void:
		for who: RacerProgress in race.racers:
			if who.vehicle == other:
				announce("FLATTENED", "%s   COOL AIR  -%d%% HEAT" % [who.display_name.to_upper(), roundi(vehicle.config.heat.crush_heat_dump * 100.0)], YELLOW, 2.0))
	vehicle.crunched.connect(func(_point: Vector3) -> void: _on_crunched())
	vehicle.landed.connect(_on_landed)
	vehicle.stunt_completed.connect(func(_flips: Vector3i, text: String) -> void:
		if judge == null:
			announce(text, "COOL AIR  -%d%% HEAT" % roundi(vehicle.config.heat.stunt_heat_dump * 100.0), YELLOW, 2.0))
	race.countdown_changed.connect(func(seconds: int) -> void:
		_countdown = seconds
		_countdown_age = 0.0)
	race.lap_completed.connect(func(who: RacerProgress, time: float, best: bool) -> void:
		if who == racer:
			announce("BEST LAP" if best else "LAP COMPLETE", format_time(time), GREEN if best else INK, 2.4))
	race.race_finished.connect(func(who: RacerProgress, wrecked: bool) -> void:
		if who == racer and judge == null:
			announce("EXPLODED ACROSS THE LINE" if wrecked else "FINISHED", _finish_detail(), YELLOW, 5.0))
	race.gate_passed.connect(func(who: RacerProgress, index: int) -> void:
		if who == racer and index != 0:
			announce("CHECKPOINT", race.gates[index]["name"], INK, 1.1))
	race.lap_refused.connect(func(who: RacerProgress, missing: int) -> void:
		if who == racer:
			announce("LAP TOO SHORT", "GO THROUGH %d MORE CHECKPOINT%s" % [missing, "" if missing == 1 else "S"], RED, 2.6))
	race.out_of_bounds_changed.connect(func(who: RacerProgress, seconds: float) -> void:
		if who == racer:
			_bounds_left = seconds)


func show_stunts(scoring: StuntJudge, targets: Array) -> void:
	judge = scoring
	_markers.shows_gate = false
	_targets = targets
	judge.trick.connect(func(text: String, points: int, multiplier: int) -> void:
		announce(text, "+%d" % points if multiplier < 2 else "+%d  x%d" % [points, multiplier], YELLOW if points >= 500 else INK, 1.6))
	judge.lost.connect(func(_points: int) -> void: announce("COMBO LOST", "", RED, 1.6))
	judge.time_up.connect(func() -> void: announce("TIME", "%d POINTS" % judge.score, YELLOW, 3.0))


func _finish_detail() -> String:
	var time: String = format_time(racer.total_time)
	return time if race.racers.size() < 2 else "%s   %s" % [ordinal(racer.place), time]


static func ordinal(place: int) -> String:
	var suffix: String = "TH"
	if place % 100 < 11 or place % 100 > 13:
		suffix = ["TH", "ST", "ND", "RD"][place % 10] if place % 10 < 4 else "TH"
	return "%d%s" % [place, suffix]


func _place_minimap() -> void:
	_minimap.position = Vector2(size.x - _minimap.size.x - 34.0, 118.0)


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


func _on_crunched() -> void:
	var now: float = race.elapsed
	_crunches = _crunches + 1 if absf(now - _crunch_time) < CRUNCH_WINDOW else 1
	_crunch_time = now
	var cooled: int = roundi(JunkYard.settings().heat_dump * 100.0 * _crunches)
	announce("CRUNCH" if _crunches == 1 else "CRUNCH  x%d" % _crunches, "COOL AIR  -%d%% HEAT" % cooled, YELLOW, 1.3)


func _on_landed(report: LandingReport) -> void:
	if judge != null:
		return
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
	# A full-screen blend is not free, so it only exists while it shows.
	_vignette.visible = strength > 0.0
	(_vignette.material as ShaderMaterial).set_shader_parameter(&"strength", strength)
	_update_guidance(real_delta)
	# 30 redraws a second are plenty for gauges and spare slower computers.
	_redraw_wait -= real_delta
	if _redraw_wait <= 0.0:
		_redraw_wait = REFRESH
		queue_redraw()


## Points along the road ahead rather than straight at the next gate, so it reads as "turn here".
func _update_guidance(delta: float) -> void:
	_place_age += delta
	if racer.place != _shown_place:
		_shown_place = racer.place
		_place_age = 0.0
	var camera: Camera3D = view_camera
	if camera == null or judge != null or race.state != RaceManager.State.RACING:
		_wrong_way = 0.0
		return
	var velocity: Vector3 = vehicle.linear_velocity
	var ahead: Vector3 = track.route.position_at(racer.along + 26.0 + velocity.length() * 0.9)
	var local: Vector3 = (ahead - vehicle.global_position) * camera.global_transform.basis
	_arrow_angle = lerp_angle(_arrow_angle, atan2(local.x, -local.z), Curves.damp(9.0, delta))
	var backwards: bool = velocity.length() > 6.0 and velocity.normalized().dot(track.route.heading_at(racer.along)) < -0.6
	_wrong_way = _wrong_way + delta if backwards else 0.0


func _pulse() -> float:
	return 0.5 + 0.5 * sin(_time * lerpf(9.0, 20.0, clampf(inverse_lerp(0.8, 1.0, _shown_heat), 0.0, 1.0)))


func _draw() -> void:
	if vehicle == null:
		return
	if judge != null:
		_draw_stunt_panel(Vector2(44, 36))
	else:
		_draw_lap_panel(Vector2(44, 36))
		_draw_gate_hint(Vector2(size.x * 0.5, 40))
	_draw_place(Vector2(size.x - 52, 100))
	if touch_layout:
		_place(Vector2(size.x * 0.5 - 178, size.y - 66), 0.72)
		_draw_heat_gauge(Vector2.ZERO)
		_place(Vector2(size.x - 300, 150), 0.6)
		_draw_speed(Vector2.ZERO)
		_place(Vector2.ZERO, 1.0)
	else:
		_draw_heat_gauge(Vector2(56, size.y - 108))
		_draw_speed(Vector2(size.x - 56, size.y - 56))
	_draw_message()
	_draw_countdown()
	_draw_alerts()
	_flush()


# --- Pieces ---------------------------------------------------------------------------------------

func _place(origin: Vector2, zoom: float) -> void:
	_origin = origin
	_zoom = zoom


## Shapes first, then every text outline, then every text: the fewer changes of texture, the fewer
## draw calls. Growing text is stretched, because each new font size would have to be rendered first.
func _flush() -> void:
	_shapes.flush(self)
	for word: Word in _words:
		draw_set_transform(word.at, 0.0, Vector2.ONE * word.stretch)
		draw_string_outline(word.font, Vector2.ZERO, word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, word.font_size, maxi(word.font_size / 9, 4), Color(0.04, 0.03, 0.025, 0.55 * word.color.a))
	for word: Word in _words:
		draw_set_transform(word.at, 0.0, Vector2.ONE * word.stretch)
		draw_string(word.font, Vector2.ZERO, word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, word.font_size, word.color)
	draw_set_transform(Vector2.ZERO)
	_words.clear()


func _text(at: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, font: Font = null, stretch: float = 1.0) -> float:
	var word: Word = Word.new()
	word.font = font if font != null else display_font
	word.font_size = roundi(font_size * _zoom)
	word.text = text
	word.color = color
	word.stretch = stretch
	var width: float = word.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, word.font_size).x / _zoom * stretch
	var x: float = at.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	word.at = _origin + Vector2(x, at.y) * _zoom
	_words.append(word)
	return width


## Parallelogram leaning with the italic display face.
func _slab(rect: Rect2, color: Color) -> void:
	if rect.size.x <= 0.5:
		return
	var lean: float = rect.size.y * SLANT
	var from: Vector2 = _origin + rect.position * _zoom
	var to: Vector2 = _origin + rect.end * _zoom
	lean *= _zoom
	_shapes.quad(Vector2(from.x + lean, from.y), Vector2(to.x + lean, from.y), to, Vector2(from.x, to.y), color)


func _draw_lap_panel(at: Vector2) -> void:
	_slab(Rect2(at, Vector2(250, 112)), PLATE)
	var lap: String = "LAP %d/%d" % [racer.lap, race.lap_count] if race.lap_count < 99 else "PRACTICE"
	_text(at + Vector2(32, 34), lap, 30, ORANGE)
	_text(at + Vector2(27, 82), format_time(racer.lap_time), 54, INK)
	var last: String = format_time(racer.last_lap) if racer.last_lap > 0.0 else "--"
	var best: String = format_time(racer.best_lap) if racer.best_lap > 0.0 else "--"
	_text(at + Vector2(14, 104), "LAST %s     BEST %s" % [last, best], 19, DIM, HORIZONTAL_ALIGNMENT_LEFT, text_font)


func _draw_stunt_panel(at: Vector2) -> void:
	_shown_score = lerpf(_shown_score, judge.score, 0.3)
	if absf(_shown_score - judge.score) < 5.0:
		_shown_score = judge.score
	_slab(Rect2(at, Vector2(330, 124)), PLATE)
	_text(at + Vector2(32, 34), "SCORE", 30, ORANGE)
	_text(at + Vector2(22, 92), str(roundi(_shown_score)), 66, INK)
	if judge.multiplier > 1:
		_text(at + Vector2(330, 90), "x%d" % judge.multiplier, 58, YELLOW, HORIZONTAL_ALIGNMENT_RIGHT)
		var left: float = clampf(judge.combo_left / float(judge.rules["combo_time"]), 0.0, 1.0)
		_slab(Rect2(at + Vector2(14, 104), Vector2(296.0 * left, 9)), YELLOW)
	var rank: int = StuntJudge.medal_for(judge.score, {"targets": _targets})
	if race.racers.size() < 2:
		var next: String = "GOLD EARNED" if rank >= 3 else "%s AT %d" % [StuntEvents.MEDALS[rank + 1], int(_targets[rank])]
		_text(at + Vector2(4, 156), next, 28, StuntEvents.MEDAL_COLORS[mini(rank + 1, 3)])
	else:
		var row: float = 158.0
		for other: RacerProgress in race.racers:
			_text(at + Vector2(4, row), "%s  %d" % [other.display_name, other.score], 26, INK if other == racer else other.color.lightened(0.35))
			row += 30.0
	# The clock sits where the arrow is in a race.
	var hurry: bool = judge.is_running and judge.time_left < 10.0
	_text(Vector2(size.x * 0.5, 100), "%d:%02d" % [ceili(judge.time_left) / 60, ceili(judge.time_left) % 60], 84, RED.lerp(INK, _pulse()) if hurry else INK, HORIZONTAL_ALIGNMENT_CENTER)
	if judge.drift_points >= 40.0:
		_text(Vector2(size.x * 0.5, size.y * 0.62), "DRIFT  %d" % (roundi(judge.drift_points / 10.0) * 10), 44, ORANGE, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_place(at: Vector2) -> void:
	if race.racers.size() < 2:
		return
	var punch: float = 1.0 + 0.3 * exp(-_place_age * 10.0)
	var total: float = _text(at, "/%d" % race.racers.size(), 40, DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(at - Vector2(total + 4.0, 0), ordinal(racer.place), 92, YELLOW if racer.place == 1 else INK, HORIZONTAL_ALIGNMENT_RIGHT, null, punch)


func _draw_gate_hint(at: Vector2) -> void:
	if race.state != RaceManager.State.RACING or racer.finished:
		return
	if _wrong_way > 1.2:
		_text(at + Vector2(0, 70), "WRONG WAY", 66, RED.lerp(INK, _pulse()), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_arrow(at + Vector2(0, 52))
	_text(at + Vector2(0, 128), "%s   %d m" % [race.gates[racer.next_gate]["name"], roundi(race.distance_to_gate(racer))], 24, INK, HORIZONTAL_ALIGNMENT_CENTER, text_font)


## Solid arrow lying on an imaginary floor, drawn with real perspective.
func _draw_arrow(at: Vector2) -> void:
	const SHAPE: Array[Vector2] = [
		Vector2(0, 1.3), Vector2(0.95, 0.15), Vector2(0.42, 0.15), Vector2(0.42, -1.0),
		Vector2(-0.42, -1.0), Vector2(-0.42, 0.15), Vector2(-0.95, 0.15)]
	const FOCAL: float = 175.0
	const EYE_HEIGHT: float = 2.0
	const EYE_DISTANCE: float = 4.2
	var top: PackedVector2Array = PackedVector2Array()
	var bottom: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in SHAPE:
		var turned: Vector2 = Vector2(corner.x * cos(_arrow_angle) + corner.y * sin(_arrow_angle), corner.y * cos(_arrow_angle) - corner.x * sin(_arrow_angle))
		var depth: float = EYE_DISTANCE + turned.y
		top.append(at + Vector2(turned.x, EYE_HEIGHT) * FOCAL / depth - Vector2(0, EYE_HEIGHT * FOCAL / EYE_DISTANCE))
		bottom.append(at + Vector2(turned.x, EYE_HEIGHT + 0.32) * FOCAL / depth - Vector2(0, EYE_HEIGHT * FOCAL / EYE_DISTANCE))
	var sharp: float = smoothstep(0.35, 0.9, absf(_arrow_angle))
	var face: Color = ORANGE.lerp(YELLOW, sharp * (0.5 + 0.5 * _pulse()))
	for i: int in SHAPE.size():
		var j: int = (i + 1) % SHAPE.size()
		if absf((top[j] - top[i]).cross(bottom[i] - top[i])) > 1.0:
			_shapes.quad(top[i], top[j], bottom[j], bottom[i], face.darkened(0.55))
	_shapes.triangle(top[0], top[1], top[6], face)
	_shapes.quad(top[2], top[3], top[4], top[5], face)
	for i: int in SHAPE.size():
		_shapes.line(top[i], top[(i + 1) % SHAPE.size()], 2.5, Color(1, 0.95, 0.85, 0.9))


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
	var chip_width: float = maxf(100.0, display_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 26.0)
	var chip_rect: Rect2 = Rect2(at + Vector2(-width + 98.0 - chip_width, -84), Vector2(chip_width, 32))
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
	_text(at, _message, 74, Color(_message_color, alpha), HORIZONTAL_ALIGNMENT_CENTER, null, punch)
	if _message_detail != "":
		_text(at + Vector2(0, 40), _message_detail, 32, Color(INK, alpha), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_countdown() -> void:
	if _countdown < 0 or _countdown_age > 1.0:
		return
	var alpha: float = 1.0 - smoothstep(0.6, 1.0, _countdown_age)
	var text: String = "GO" if _countdown == 0 else str(_countdown)
	var punch: float = 1.0 + 0.5 * exp(-_countdown_age * 14.0)
	_text(Vector2(size.x * 0.5, size.y * 0.5), text, 210, Color(ORANGE if _countdown == 0 else INK, alpha), HORIZONTAL_ALIGNMENT_CENTER, null, punch)


func _draw_alerts() -> void:
	var at: Vector2 = Vector2(size.x * 0.5, size.y * 0.72)
	if vehicle.is_wrecked() and vehicle.phase_time > 0.7:
		_text(at, "BACK IN %.1f" % vehicle.respawn_time_left(), 40, INK, HORIZONTAL_ALIGNMENT_CENTER)
		_text(at + Vector2(0, 32), "TAP RESET TO SKIP" if touch_layout else ("RESET TO SKIP" if compact else "R  RESPAWN NOW"), 24, DIM, HORIZONTAL_ALIGNMENT_CENTER, text_font)
	elif _bounds_left > 0.0:
		_text(at, "LEAVING THE FESTIVAL  %.1f" % _bounds_left, 44, RED.lerp(INK, _pulse()), HORIZONTAL_ALIGNMENT_CENTER)
