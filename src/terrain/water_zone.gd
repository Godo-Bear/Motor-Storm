class_name WaterZone
extends RefCounted
## One body of water: a flat surface over an XZ polygon. Depth comes from the terrain underneath.

var id: StringName
var surface_height: float = 0.0
var polygon: PackedVector2Array
var bounds: Rect2
## Normalised engine heat removed per second at full contact depth.
var cooling_rate: float = 0.5
## Newtons per m/s at the reference depth.
var drag_coefficient: float = 150.0
var quadratic_drag: float = 0.03
var reference_depth: float = 0.5
var deep_threshold: float = 1.0


static func from_dict(data: Dictionary) -> WaterZone:
	var zone: WaterZone = WaterZone.new()
	zone.id = StringName(data["id"] as String)
	zone.surface_height = data["surface_height"]
	zone.cooling_rate = data["cooling_rate"]
	zone.drag_coefficient = data["drag_coefficient"]
	zone.quadratic_drag = data["quadratic_drag"]
	zone.reference_depth = data["reference_depth"]
	zone.deep_threshold = data["deep_threshold"]
	for point: Array in data["polygon"]:
		zone.polygon.append(Vector2(point[0], point[1]))
	zone.bounds = Rect2(zone.polygon[0], Vector2.ZERO)
	for point: Vector2 in zone.polygon:
		zone.bounds = zone.bounds.expand(point)
	return zone


func contains(x: float, z: float) -> bool:
	var point: Vector2 = Vector2(x, z)
	return bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, polygon)


func contact_factor(depth: float) -> float:
	return clampf(depth / reference_depth, 0.0, 1.0)


func cooling_at(depth: float) -> float:
	return cooling_rate * contact_factor(depth)


func drag_at(depth: float) -> float:
	return drag_coefficient * clampf(depth / reference_depth, 0.0, 2.5)
