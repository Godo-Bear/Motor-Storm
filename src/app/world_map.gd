class_name WorldMap
extends Control
## The world, drawn from outlines: where you are, the tour ahead as a dotted red line and the plane
## that flies along it.

signal landed

const OUTLINES: String = "res://data/career/world_outlines.json"
const OCEAN: Color = Color(0.055, 0.105, 0.135)
const GRID: Color = Color(0.5, 0.75, 0.85, 0.07)
const LAND: Color = Color(0.25, 0.225, 0.175)
const LAND_LIT: Color = Color(0.42, 0.355, 0.235)
const BORDER: Color = Color(0.09, 0.085, 0.075, 0.9)
const ROUTE: Color = Color(1.0, 0.16, 0.10)
## Map units per full turn around the globe.
const WORLD: float = 3600.0
const DOT_GAP: float = 13.0
const FLIGHT_SPEED: float = 330.0
## Kept clear for the page title, in pixels.
const HEADING: float = 150.0

var _land: Node2D
var _overlay: Node2D
var _stops: Array[Vector2] = []
var _center: Vector2 = Vector2.ZERO
var _zoom: float = 0.6
var _goal_center: Vector2 = Vector2.ZERO
var _goal_zoom: float = 0.9
var _time: float = 0.0
## Leg being shown: from stop index to the next.
var _leg: int = 0
var _progress: float = 0.0
var _flying: bool = false
var _parked: bool = true
var _path: PackedVector2Array = PackedVector2Array()
var _drag_free: bool = false
## Part of the view hidden by the event card, in pixels on the right.
var covered: float = 0.0


static func project(lon: float, lat: float) -> Vector2:
	return Vector2(lon / 360.0 * WORLD, -1.25 * log(tan(PI * 0.25 + 0.4 * deg_to_rad(lat))) / TAU * WORLD)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_land = Node2D.new()
	_land.draw.connect(_draw_land)
	add_child(_land)
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	for stop: Dictionary in WorldTour.stops():
		_stops.append(project(stop["lon"], stop["lat"]))
	refresh()
	_center = _goal_center
	_zoom = _goal_zoom * 0.7


## Points the camera and the line at the player's place on the tour.
func refresh() -> void:
	_flying = false
	_progress = 0.0
	_parked = true
	_drag_free = false
	_leg = WorldTour.location()
	_path = _curve(_leg)
	if WorldTour.needs_flight():
		_frame_leg()
	else:
		_goal_center = _stops[_leg]
		_goal_zoom = 1.15


func _frame_leg() -> void:
	var area: Rect2 = Rect2(_stops[_leg], Vector2.ZERO)
	for point: Vector2 in _path:
		area = area.expand(point)
	area = area.grow(60.0)
	_goal_center = area.get_center()
	var view: Vector2 = Vector2(maxf(size.x - covered - 80.0, 300.0), maxf(size.y - HEADING - 80.0, 300.0))
	_goal_zoom = clampf(minf(view.x / area.size.x, view.y / area.size.y), 0.35, 1.5)


func fly() -> void:
	_flying = true
	_parked = false
	_progress = 0.0


## Gentle arc between two stops.
func _curve(leg: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	if leg + 1 >= _stops.size():
		return points
	var from: Vector2 = _stops[leg]
	var to: Vector2 = _stops[leg + 1]
	var side: Vector2 = (to - from).orthogonal()
	if side.y > 0.0:
		side = -side
	var bend: Vector2 = (from + to) * 0.5 + side * 0.2
	const STEPS: int = 64
	for i: int in STEPS + 1:
		var t: float = float(i) / STEPS
		points.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
	return points


static func path_length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total


static func along(points: PackedVector2Array, distance: float) -> Vector2:
	var left: float = distance
	for i: int in points.size() - 1:
		var step: float = points[i].distance_to(points[i + 1])
		if left <= step:
			return points[i].lerp(points[i + 1], left / maxf(step, 0.001))
		left -= step
	return points[points.size() - 1]


func _gui_input(event: InputEvent) -> void:
	if _flying:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_drag_free = true
		_goal_center -= motion.relative / _zoom
		_center = _goal_center
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_WHEEL_UP:
		_goal_zoom = minf(_goal_zoom * 1.12, 2.4)
	elif press != null and press.pressed and press.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_goal_zoom = maxf(_goal_zoom / 1.12, 0.32)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if _flying:
		var length: float = path_length(_path)
		# Eases out of the runway and into the landing.
		var ease_in: float = smoothstep(0.0, 0.12, _progress) * 0.85 + 0.15
		var ease_out: float = smoothstep(1.0, 0.88, _progress) * 0.85 + 0.15
		_progress += delta * maxf(FLIGHT_SPEED, length / 5.5) / length * minf(ease_in, ease_out)
		_goal_center = along(_path, minf(_progress, 1.0) * length)
		_goal_zoom = 0.95
		if _progress >= 1.0:
			_flying = false
			_parked = true
			landed.emit()
	elif WorldTour.needs_flight() and not _drag_free:
		_frame_leg()
	_center = _center.lerp(_goal_center, Curves.damp(3.5, delta))
	_zoom = lerpf(_zoom, _goal_zoom, Curves.damp(2.6, delta))
	var middle: Vector2 = Vector2((size.x - covered) * 0.5, (size.y + HEADING) * 0.5)
	var view: Transform2D = Transform2D(0.0, Vector2.ONE * _zoom, 0.0, middle - _center * _zoom)
	_land.transform = view
	_overlay.transform = view
	_overlay.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), OCEAN)


## Drawn once; panning only moves the node. Three copies cover the Pacific crossing.
func _draw_land() -> void:
	for degree: int in range(-540, 721, 15):
		var x: float = degree / 360.0 * WORLD
		_land.draw_line(Vector2(x, project(0, 82).y), Vector2(x, project(0, -62).y), GRID, 2.0)
	for lat: int in range(-60, 81, 20):
		_land.draw_line(Vector2(-1.5 * WORLD, project(0, lat).y), Vector2(2.0 * WORLD, project(0, lat).y), GRID, 2.0)
	var hosts: Array[Vector2] = []
	for stop: Dictionary in WorldTour.stops():
		hosts.append(Vector2(fposmod(float(stop["lon"]) + 180.0, 360.0) - 180.0, stop["lat"]))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUTLINES))
	for flat: Array in data["outlines"]:
		var geo: PackedVector2Array = PackedVector2Array()
		var points: PackedVector2Array = PackedVector2Array()
		for i: int in range(0, flat.size(), 2):
			geo.append(Vector2(flat[i], flat[i + 1]) * 0.1)
			points.append(project(flat[i] * 0.1, flat[i + 1] * 0.1))
		var fill: Color = LAND
		for host: Vector2 in hosts:
			if Geometry2D.is_point_in_polygon(host, geo):
				fill = LAND_LIT
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(points)
		var outline: PackedVector2Array = points.duplicate()
		outline.append(points[0])
		for turn: int in [-1, 0, 1]:
			_land.draw_set_transform(Vector2(turn * WORLD, 0))
			if not triangles.is_empty():
				RenderingServer.canvas_item_add_triangle_array(_land.get_canvas_item(), triangles, points, PackedColorArray([fill]))
			_land.draw_polyline(outline, BORDER, 1.6)
	_land.draw_set_transform(Vector2.ZERO)


func _dots(points: PackedVector2Array, from: float, to: float, radius: float, color: Color) -> void:
	var scale_out: float = 1.0 / maxf(_zoom, 0.3)
	var gap: float = DOT_GAP * scale_out
	var distance: float = ceilf(from / gap) * gap
	while distance < to:
		_overlay.draw_circle(along(points, distance), radius * scale_out, color)
		distance += gap


func _draw_overlay() -> void:
	var unit: float = 1.0 / maxf(_zoom, 0.3)
	var here: int = _leg
	for leg: int in _stops.size() - 1:
		if leg == here:
			continue
		var points: PackedVector2Array = _curve(leg)
		var length: float = path_length(points)
		if leg < here:
			_dots(points, 0.0, length, 2.2, Color(UiKit.INK, 0.45))
		else:
			_dots(points, 0.0, length, 2.2, Color(ROUTE, 0.45))
	var next_leg: bool = WorldTour.needs_flight() and _path.size() > 1
	if next_leg:
		var length: float = path_length(_path)
		# The line draws itself, then stays; behind the plane it turns pale.
		var shown: float = length if _flying else minf(length, fmod(_time, 5.0) * length / 1.8)
		var flown: float = _progress * length
		_dots(_path, 0.0, length, 2.4, Color(ROUTE, 0.35))
		_dots(_path, flown, shown, 4.4, ROUTE)
	for i: int in range(_stops.size() - 1, -1, -1):
		# Start and finale share a city; show only the copy that matters.
		var at: Vector2 = _stops[i]
		var reached: bool = i < here or (i == here and not next_leg and not WorldTour.is_done())
		var is_target: bool = i == here + 1 and next_leg
		var color: Color = UiKit.GREEN if i < int(Progress.tour["stop"]) else (UiKit.ORANGE if is_target or reached else Color(UiKit.INK, 0.6))
		_overlay.draw_circle(at, 9.0 * unit, UiKit.DARK)
		_overlay.draw_circle(at, 6.0 * unit, color)
		if is_target:
			_overlay.draw_arc(at, (14.0 + 5.0 * sin(_time * 4.0)) * unit, 0.0, TAU, 32, UiKit.ORANGE, 2.5 * unit, true)
		if i != here and not (i == 0 and _stops.size() - 1 == here):
			_label(at + Vector2(0, 30) * unit, WorldTour.stops()[i]["place"], 22, Color(UiKit.INK, 0.95 if is_target else 0.6), unit)
	_draw_player(unit, next_leg)


func _label(at: Vector2, words: String, font_size: int, color: Color, unit: float) -> void:
	var font: Font = UiKit.display_font()
	var width: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_overlay.draw_set_transform(at, 0.0, Vector2.ONE * unit)
	_overlay.draw_string_outline(font, Vector2(-width * 0.5, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.03, 0.04, 0.05, 0.8 * color.a))
	_overlay.draw_string(font, Vector2(-width * 0.5, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	_overlay.draw_set_transform(Vector2.ZERO)


func _draw_player(unit: float, next_leg: bool) -> void:
	var at: Vector2 = _stops[_leg]
	if not _flying:
		# "You are here" pin, bobbing.
		var tip: Vector2 = at - Vector2(0, 12 + 4.0 * sin(_time * 3.0)) * unit
		_overlay.draw_arc(at, (12.0 + fmod(_time, 1.6) * 22.0) * unit, 0.0, TAU, 32, Color(UiKit.YELLOW, 1.0 - fmod(_time, 1.6) / 1.6), 3.0 * unit, true)
		_overlay.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9, -19) * unit, tip + Vector2(9, -19) * unit]), UiKit.YELLOW)
		_overlay.draw_circle(tip - Vector2(0, 26) * unit, 14.0 * unit, UiKit.YELLOW)
		_overlay.draw_circle(tip - Vector2(0, 26) * unit, 6.0 * unit, UiKit.DARK)
		_label(tip - Vector2(0, 50) * unit, "YOU ARE HERE", 26, UiKit.YELLOW, unit)
		_label(at + Vector2(0, 32) * unit, WorldTour.stops()[_leg]["place"], 26, UiKit.INK, unit)
	if not next_leg:
		return
	var length: float = path_length(_path)
	var distance: float = clampf(_progress, 0.0, 1.0) * length
	if not _flying:
		# Waiting on the runway, just off the pin.
		distance = minf(34.0 * unit, length * 0.3)
	var nose: Vector2 = along(_path, minf(distance + 2.0, length)) - along(_path, maxf(distance - 2.0, 0.0))
	var climb: float = sin(clampf(_progress, 0.0, 1.0) * PI)
	_plane(along(_path, distance), nose.angle(), unit * (1.25 + 0.55 * climb), climb)


## Plane seen from above, nose toward +X.
func _plane(at: Vector2, angle: float, size_factor: float, climb: float) -> void:
	const HALF: Array[Vector2] = [
		Vector2(30, 0), Vector2(26, 3.2), Vector2(9, 4.2), Vector2(-6, 27), Vector2(-12, 27), Vector2(-4, 4.2),
		Vector2(-20, 3.2), Vector2(-27, 11), Vector2(-31, 11), Vector2(-27, 0)]
	var shape: PackedVector2Array = PackedVector2Array(HALF)
	for i: int in range(HALF.size() - 2, 0, -1):
		shape.append(HALF[i] * Vector2(1, -1))
	_overlay.draw_set_transform(at + Vector2(10, 16) * climb * size_factor, angle, Vector2.ONE * size_factor)
	_overlay.draw_colored_polygon(shape, Color(0, 0, 0, 0.35))
	_overlay.draw_set_transform(at, angle, Vector2.ONE * size_factor)
	_overlay.draw_colored_polygon(shape, UiKit.INK)
	var outline: PackedVector2Array = shape.duplicate()
	outline.append(shape[0])
	_overlay.draw_polyline(outline, UiKit.DARK, 1.6, true)
	_overlay.draw_colored_polygon(PackedVector2Array([Vector2(-20, 3.2), Vector2(-27, 11), Vector2(-31, 11), Vector2(-27, 0), Vector2(-31, -11), Vector2(-27, -11), Vector2(-20, -3.2)]), UiKit.ORANGE)
	_overlay.draw_set_transform(Vector2.ZERO)
