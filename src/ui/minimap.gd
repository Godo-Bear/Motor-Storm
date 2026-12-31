class_name Minimap
extends Control
## Track outline. Drawn once; the HUD only adds the moving dots.

const PLATE: Color = Color(0.05, 0.04, 0.035, 0.55)
const ROAD: Color = Color(0.97, 0.94, 0.87, 0.92)

var _line: PackedVector2Array = PackedVector2Array()
var _start: PackedVector2Array = PackedVector2Array()
var _center: Vector2
var _factor: float = 1.0


func show_track(track: TrackBuilder, side: float) -> void:
	size = Vector2.ONE * side
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var area: Rect2 = Rect2(track.route.points[0].x, track.route.points[0].z, 0, 0)
	for point: Vector3 in track.route.points:
		area = area.expand(Vector2(point.x, point.z))
	_center = area.get_center()
	_factor = (side - 34.0) / maxf(area.size.x, area.size.y)
	_line.clear()
	for i: int in range(0, track.route.points.size(), 4):
		_line.append(to_map(track.route.points[i]))
	_line.append(_line[0])
	var gate: Dictionary = track.data["gates"][0]
	var middle: Vector3 = Vector3(gate["x"], 0, gate["z"])
	var across: Vector3 = TrackBuilder.heading_vector(gate["heading_deg"]).cross(Vector3.UP) * 16.0
	_start = PackedVector2Array([to_map(middle - across), to_map(middle + across)])
	queue_redraw()


func to_map(point: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(point.x, point.z) - _center) * _factor


func _draw() -> void:
	if _line.is_empty():
		return
	draw_circle(size * 0.5, size.x * 0.52, PLATE)
	draw_polyline(_line, Color(0.05, 0.04, 0.035, 0.8), 9.0, true)
	draw_polyline(_line, ROAD, 4.5, true)
	draw_line(_start[0], _start[1], Color(1.0, 0.44, 0.08), 4.0)
