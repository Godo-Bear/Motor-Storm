class_name ShapeBatch
extends RefCounted
## Collects flat shapes and hands them to the renderer as one draw call.

var _points: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()


func triangle(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	var first: int = _points.size()
	_points.append_array([a, b, c])
	_colors.append_array([color, color, color])
	_indices.append_array([first, first + 1, first + 2])


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	var first: int = _points.size()
	_points.append_array([a, b, c, d])
	_colors.append_array([color, color, color, color])
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


func line(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var side: Vector2 = (b - a).normalized().orthogonal() * width * 0.5
	quad(a + side, b + side, b - side, a - side, color)


func disc(center: Vector2, radius: float, color: Color, sides: int = 14) -> void:
	var first: int = _points.size()
	for i: int in sides:
		_points.append(center + Vector2.from_angle(TAU * i / sides) * radius)
		_colors.append(color)
		if i >= 2:
			_indices.append_array([first, first + i - 1, first + i])


func ring(center: Vector2, radius: float, width: float, color: Color, sides: int = 20) -> void:
	for i: int in sides:
		var a: Vector2 = Vector2.from_angle(TAU * i / sides)
		var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / sides)
		quad(center + a * (radius + width * 0.5), center + b * (radius + width * 0.5), center + b * (radius - width * 0.5), center + a * (radius - width * 0.5), color)


## Draws everything collected so far on the item and starts over.
func flush(item: CanvasItem) -> void:
	if not _points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), _indices, _points, _colors)
	_points.clear()
	_colors.clear()
	_indices.clear()
