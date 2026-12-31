class_name TrackCard
extends Control
## Little plan of a track, drawn straight from its JSON.

var _points: PackedVector2Array = PackedVector2Array()
var _color: Color = UiKit.INK


func show_track(track_id: String) -> void:
	var data: Dictionary = TrackBuilder.load_track("res://data/tracks/%s.json" % track_id)
	var biome: BiomeConfig = BiomeConfig.load_biome(data["biome"])
	_color = biome.dust_color.lerp(UiKit.INK, 0.35)
	var raw: PackedVector2Array = PackedVector2Array()
	for row: Array in data["route"]:
		raw.append(Vector2(row[0], row[1]))
	_points.clear()
	for i: int in raw.size():
		var before: Vector2 = raw[posmod(i - 1, raw.size())]
		var after: Vector2 = raw[(i + 1) % raw.size()]
		var beyond: Vector2 = raw[(i + 2) % raw.size()]
		for k: int in 8:
			_points.append(raw[i].cubic_interpolate(after, before, beyond, k / 8.0))
	_points.append(_points[0])
	queue_redraw()


func _draw() -> void:
	if _points.is_empty():
		return
	var area: Rect2 = Rect2(_points[0], Vector2.ZERO)
	for point: Vector2 in _points:
		area = area.expand(point)
	var factor: float = minf(size.x / area.size.x, size.y / area.size.y) * 0.9
	draw_set_transform(size * 0.5 - area.get_center() * factor, 0.0, Vector2.ONE * factor)
	draw_polyline(_points, Color(0, 0, 0, 0.5), 15.0 / factor, true)
	draw_polyline(_points, _color, 8.0 / factor, true)
	draw_circle(_points[0], 8.0 / factor, UiKit.ORANGE)
