class_name JunkCar
extends StaticBody3D
## One old car. Heavy vehicles pass straight into it and flatten it; light ones hit it. Once flat it
## only meets wheels, so everybody can drive over what is left.

## Physics layers: a whole wreck is solid for light vehicles only, a flat one for every wheel.
const WHOLE: int = 0b01000
const FLAT: int = 0b10000

var is_flat: bool = false
var flatness: float = 0.0
## Which model it uses and its place among the copies of that model.
var model: int = 0
var index: int = 0
var paint: Color = Color.WHITE
var row: JunkYard.Row

var _shape: CollisionShape3D = CollisionShape3D.new()
var _whole_points: ConvexPolygonShape3D
var _flat_points: ConvexPolygonShape3D
var _config: JunkConfig
var _to_local: Transform3D


func prepare(config: JunkConfig, whole: ConvexPolygonShape3D, flat: ConvexPolygonShape3D, where: Transform3D) -> void:
	_config = config
	_whole_points = whole
	_flat_points = flat
	transform = where
	_to_local = where.affine_inverse()
	collision_mask = 0
	set_meta(TerrainSurfaceSampler.META_SURFACE, &"scrap")
	add_child(_shape)
	restore()


func restore() -> void:
	is_flat = false
	flatness = 0.0
	_shape.shape = _whole_points
	collision_layer = WHOLE


func flatten() -> void:
	is_flat = true
	_shape.shape = _flat_points
	collision_layer = FLAT


## True when a wheel or axle reaches this spot with this radius.
func is_under(point: Vector3, radius: float) -> bool:
	var local: Vector3 = _to_local * point
	return absf(local.x) < _config.size.x * 0.5 + radius and absf(local.z) < _config.size.z * 0.5 + radius and local.y < _config.size.y + radius and local.y > -radius
