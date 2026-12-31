class_name TerrainSurfaceSampler
extends RefCounted
## Answers "what is under this point?" for wheels, AI and respawns. Terrain uses its surface map;
## any other collider can declare itself with the metadata key "surface_type".

const META_SURFACE: StringName = &"surface_type"

var library: SurfaceLibrary
var track: TrackBuilder
var water_zones: Array[WaterZone] = []
## Set by TrackEvolution; null on tracks that stay as they are.
var wear: TrackWear
var weather_grip: float = 1.0
## Sideways push of a storm in m/s2.
var wind: Vector3 = Vector3.ZERO
var shallow_water_id: StringName = &"shallow_water"
var deep_water_id: StringName = &"deep_water"
var default_surface_id: StringName = &"rock"


func sample_wheel(wheel: WheelState) -> void:
	var point: Vector3 = wheel.contact_point
	var zone: WaterZone = water_at(point)
	wheel.water = zone
	wheel.wear = 0.0
	wheel.water_depth = zone.surface_height - point.y if zone != null else 0.0
	if zone != null and wheel.water_depth > 0.05:
		wheel.surface = library.get_surface(deep_water_id if wheel.water_depth > zone.deep_threshold else shallow_water_id)
		return
	wheel.water = null
	wheel.water_depth = 0.0
	wheel.surface = surface_of(wheel.collider, point)
	if wear != null and wheel.surface.rut_depth > 0.0 and wheel.collider == track.terrain_body:
		wheel.wear = wear.at(point)


func surface_of(collider: Object, point: Vector3) -> SurfaceType:
	if collider != null and collider.has_meta(META_SURFACE):
		return library.get_surface(collider.get_meta(META_SURFACE))
	if collider == track.terrain_body:
		return track.surface_at(point.x, point.z)
	return library.get_surface(default_surface_id)


## Water zone whose surface is above the point, or null.
func water_at(point: Vector3) -> WaterZone:
	for zone: WaterZone in water_zones:
		if point.y < zone.surface_height and zone.contains(point.x, point.z):
			return zone
	return null


## False past the edge where the race starts its out-of-bounds timer.
func is_in_bounds(point: Vector3) -> bool:
	return maxf(absf(point.x), absf(point.z)) < (track.data["out_of_bounds"]["limit"] as float)


func height_at(x: float, z: float) -> float:
	return track.height_at(x, z)


func normal_at(point: Vector3) -> Vector3:
	return track.normal_at(point.x, point.z)


## Keeps heading, but sits the vehicle flat on the terrain at ride height.
func settle_on_ground(where: Transform3D, ride_height: float) -> Transform3D:
	var up: Vector3 = normal_at(where.origin)
	var forward: Vector3 = -where.basis.z
	forward = (forward - up * forward.dot(up)).normalized()
	var origin: Vector3 = where.origin
	origin.y = height_at(origin.x, origin.z)
	return Transform3D(Basis.looking_at(forward, up), origin + up * ride_height)
