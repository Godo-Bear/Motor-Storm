class_name TrackBuilder
extends Node3D
## Builds a drivable open terrain from a track JSON: heightfield, surface map, collision and mesh.
## Placements may say "near": [x, z] instead of x/z/heading: they snap to the road there and face
## along it, with "side" metres to the right and "shift" metres further on. The road is only a flattened, better-gripping strip; everything around it is legal ground.

@export_file("*.json") var track_file: String = "res://data/tracks/milestone1.json"
@export var surfaces: SurfaceLibrary
@export var terrain_material: ShaderMaterial

var data: Dictionary
var biome: BiomeConfig
var route: TrackRoute
var sampler: TerrainSurfaceSampler
var terrain_body: StaticBody3D
var water_zones: Array[WaterZone] = []
## Shortcuts that are blocked right now, by index in the track's "detours".
var closed_detours: Dictionary[int, bool] = {}

var _cells: int
var _stride: int
var _cell: float
var _half: float
var _heights: PackedFloat32Array
var _surface: PackedByteArray
var _road: PackedFloat32Array
var _lateral: PackedFloat32Array
var _along: PackedFloat32Array
var _rock: PackedFloat32Array
var _mud: PackedFloat32Array
var _ice: PackedFloat32Array
## Metres from the road edge; large where no road is near.
var _clearance: PackedFloat32Array


static func load_track(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Track file is not valid JSON: %s" % path)
	var track_data: Dictionary = parsed
	# A variant names the track it is based on and lists only what differs.
	if track_data.has("extends"):
		var base: Dictionary = load_track(path.get_base_dir().path_join(track_data["extends"]))
		base.merge(track_data, true)
		return base
	return track_data


static func heading_vector(heading_deg: float) -> Vector3:
	var angle: float = deg_to_rad(heading_deg)
	return Vector3(sin(angle), 0, -cos(angle))


func build(with_visuals: bool = true) -> void:
	data = load_track(track_file)
	biome = BiomeConfig.load_biome(data.get("biome", "red_rock"))
	_cells = int(data["cells"])
	_stride = _cells + 1
	_cell = data["cell_size"]
	_half = _cells * _cell * 0.5
	route = TrackRoute.new(data["route"])
	_place_on_route(data["gates"])
	_place_on_route(data["stamps"])
	_place_on_route(data.get("props", []))
	_place_on_route([data["spawn"]])
	for zone: Dictionary in data["water"]:
		water_zones.append(WaterZone.from_dict(zone))

	_build_heights()
	_build_collision()
	sampler = TerrainSurfaceSampler.new()
	sampler.library = surfaces
	sampler.track = self
	sampler.water_zones = water_zones
	if with_visuals:
		_build_mesh()


# --- Queries --------------------------------------------------------------------------------------

func height_at(x: float, z: float) -> float:
	var gx: float = clampf((x + _half) / _cell, 0.0, _cells - 0.001)
	var gz: float = clampf((z + _half) / _cell, 0.0, _cells - 0.001)
	var ix: int = int(gx)
	var iz: int = int(gz)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var i: int = iz * _stride + ix
	return lerpf(
		lerpf(_heights[i], _heights[i + 1], fx),
		lerpf(_heights[i + _stride], _heights[i + _stride + 1], fx), fz)


func normal_at(x: float, z: float) -> Vector3:
	var e: float = _cell * 0.5
	return Vector3(
		height_at(x - e, z) - height_at(x + e, z), 2.0 * e,
		height_at(x, z - e) - height_at(x, z + e)).normalized()


func surface_at(x: float, z: float) -> SurfaceType:
	return surfaces.surfaces[_surface[_nearest(x, z)]]


func road_weight_at(x: float, z: float) -> float:
	return _road[_nearest(x, z)]


## Metres from the nearest road edge, negative on the road.
func road_clearance_at(x: float, z: float) -> float:
	return _clearance[_nearest(x, z)]


func extent() -> float:
	return _half


## Particle and sound ids are only prepared for surfaces that exist on this track.
func used_surfaces() -> Array[SurfaceType]:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(surfaces.surfaces.size())
	for index: int in _surface:
		seen[index] = 1
	seen[surfaces.index_of(&"rock")] = 1
	seen[surfaces.index_of(&"concrete")] = 1
	if not water_zones.is_empty():
		seen[surfaces.index_of(&"shallow_water")] = 1
		seen[surfaces.index_of(&"deep_water")] = 1
	var used: Array[SurfaceType] = []
	for i: int in seen.size():
		if seen[i] == 1:
			used.append(surfaces.surfaces[i])
	return used


func spawn_transform(ride_height: float) -> Transform3D:
	var spawn: Dictionary = data["spawn"]
	var where: Transform3D = Transform3D(
		Basis.looking_at(heading_vector(spawn["heading_deg"])), Vector3(spawn["x"], 0, spawn["z"]))
	return sampler.settle_on_ground(where, ride_height)


## Start slots, three abreast behind the spawn line. Slot 0 is the front left.
func grid_transform(slot: int, ride_height: float) -> Transform3D:
	var spawn: Dictionary = data["spawn"]
	var along: float = route.closest_distance(Vector3(spawn["x"], 0, spawn["z"])) - (slot / 3) * 9.0
	var heading: Vector3 = route.heading_at(along)
	var origin: Vector3 = route.position_at(along) + heading.cross(Vector3.UP) * ((slot % 3) - 1) * 5.0
	return sampler.settle_on_ground(Transform3D(Basis.looking_at(heading), origin), ride_height)


func _place_on_route(rows: Array) -> void:
	for row: Dictionary in rows:
		if not row.has("near"):
			continue
		var near: Array = row["near"]
		var along: float = route.closest_distance(Vector3(near[0], 0, near[1])) + (row.get("shift", 0.0) as float)
		var heading: Vector3 = route.heading_at(along)
		var spot: Vector3 = route.position_at(along) + heading.cross(Vector3.UP) * (row.get("side", 0.0) as float)
		row["x"] = spot.x
		row["z"] = spot.z
		row["heading_deg"] = rad_to_deg(atan2(heading.x, -heading.z)) + (row.get("turn_deg", 0.0) as float)


func _nearest(x: float, z: float) -> int:
	var ix: int = clampi(roundi((x + _half) / _cell), 0, _cells)
	var iz: int = clampi(roundi((z + _half) / _cell), 0, _cells)
	return iz * _stride + ix


# --- Heightfield ----------------------------------------------------------------------------------

func _build_heights() -> void:
	var total: int = _stride * _stride
	_heights.resize(total)
	_surface.resize(total)
	_road.resize(total)
	_lateral.resize(total)
	_along.resize(total)
	_rock.resize(total)
	_mud.resize(total)
	_ice.resize(total)
	_clearance.resize(total)

	var nearest: PackedFloat32Array = _rasterise_route()
	_shape_ground(nearest)
	for stamp: Dictionary in data["stamps"]:
		_apply_stamp(stamp)
	_classify_surfaces()


## Writes signed lateral offset and distance along the route for every cell near it.
func _rasterise_route() -> PackedFloat32Array:
	var reach: float = data["natural"]["calm_distance"] + 12.0
	var nearest: PackedFloat32Array = PackedFloat32Array()
	nearest.resize(_stride * _stride)
	nearest.fill(reach * reach)
	var span: int = ceili(reach / _cell)
	var stride_samples: int = 2
	for sample: int in range(0, route.points.size(), stride_samples):
		var point: Vector3 = route.points[sample]
		var tangent: Vector2 = route.tangents[sample]
		var cx: int = roundi((point.x + _half) / _cell)
		var cz: int = roundi((point.z + _half) / _cell)
		# Only cells roughly abeam of this sample can have it as their nearest one.
		for iz: int in range(maxi(cz - span, 0), mini(cz + span, _cells) + 1):
			var dz: float = iz * _cell - _half - point.z
			for ix: int in range(maxi(cx - span, 0), mini(cx + span, _cells) + 1):
				var dx: float = ix * _cell - _half - point.x
				var distance: float = dx * dx + dz * dz
				var i: int = iz * _stride + ix
				if distance < nearest[i]:
					nearest[i] = distance
					# Tangent rotated +90 degrees points to the driver's right.
					_lateral[i] = dx * -tangent.y + dz * tangent.x
					_along[i] = sample * TrackRoute.SPACING + dx * tangent.x + dz * tangent.y
	return nearest


func _shape_ground(nearest: PackedFloat32Array) -> void:
	var natural: Dictionary = data["natural"]
	var boundary: Dictionary = data["boundary"]
	var dunes: FastNoiseLite = _noise(0, natural["dune_frequency"], 3)
	var detail: FastNoiseLite = _noise(1, natural["detail_frequency"], 2)
	var bumps: FastNoiseLite = _noise(2, data["road_bumps"]["frequency"], 2)
	var dune_height: float = natural["dune_height"]
	var detail_height: float = natural["detail_height"]
	var calm: float = natural["calm_distance"]
	var bump_height: float = data["road_bumps"]["height"]
	var shoulder: float = data["road_shoulder"]
	var rim_start: float = boundary["start"]
	var rim_wobble: float = boundary["wobble"]
	var rim_rise: float = boundary["rise"]
	var rim_span: float = boundary["span"]
	var reach: float = calm + 12.0
	var count: int = route.points.size()
	var follow: float = natural.get("follow_road", 0.0)
	var region: PackedFloat32Array = _regional_heights() if follow > 0.0 else PackedFloat32Array()
	var terrace: float = natural.get("terrace_step", 0.0)
	var floor_height: float = natural.get("floor", -0.15)
	for iz: int in _stride:
		var z: float = iz * _cell - _half
		for ix: int in _stride:
			var x: float = ix * _cell - _half
			var i: int = iz * _stride + ix
			var distance: float = sqrt(nearest[i])
			var sample: int = posmod(roundi(_along[i] / TrackRoute.SPACING), count)
			var half_width: float = route.widths[sample]
			var wild: float = smoothstep(half_width, calm, distance)
			_clearance[i] = distance - half_width
			var height: float = (dunes.get_noise_2d(x, z) * 0.5 + 0.5) * dune_height * wild
			height += detail.get_noise_2d(x, z) * detail_height * (0.3 + 0.7 * wild)
			if follow > 0.0:
				height += region[i] * follow
			if terrace > 0.0:
				# Flat benches joined by steep faces, like an open-cut mine.
				var level: float = height / terrace
				var bench: float = (floorf(level) + smoothstep(0.62, 0.95, level - floorf(level))) * terrace
				_rock[i] = maxf(_rock[i], smoothstep(0.6, 0.7, level - floorf(level)) * wild)
				height = lerpf(height, bench, wild)

			var edge: float = maxf(absf(x), absf(z)) + detail.get_noise_2d(z, x) * rim_wobble
			var rim: float = clampf((edge - rim_start) / rim_span, 0.0, 1.0)
			height += rim * rim * (3.0 - 2.0 * rim) * rim_rise * (0.8 + 0.35 * dunes.get_noise_2d(x * 2.0, z * 2.0))
			_rock[i] = maxf(_rock[i], smoothstep(0.12, 0.35, rim))

			height = maxf(height, floor_height)
			if distance < reach - 1.0:
				var point: Vector3 = route.points[sample]
				var lateral: float = _lateral[i]
				# Bank rises toward the outside (left) edge from a flat inside line.
				var climb: float = clampf(half_width - lateral, 0.0, half_width * 2.0 + 2.0)
				var road_height: float = point.y + climb * tan(deg_to_rad(route.banks[sample]))
				road_height += bumps.get_noise_2d(x, z) * bump_height
				var weight: float = 1.0 - smoothstep(half_width + 1.0, half_width + shoulder, distance)
				height = lerpf(height, road_height, weight)
				_road[i] = 1.0 - smoothstep(half_width - 1.5, half_width + 2.5, distance)
			_heights[i] = height


## Land that climbs with the road: inverse-distance blend of road heights on a coarse grid.
func _regional_heights() -> PackedFloat32Array:
	const STEP: int = 8
	const SAMPLE: int = 6
	var side: int = _cells / STEP + 1
	var coarse: PackedFloat32Array = PackedFloat32Array()
	coarse.resize(side * side)
	for iz: int in side:
		var z: float = iz * STEP * _cell - _half
		for ix: int in side:
			var x: float = ix * STEP * _cell - _half
			var total: float = 0.0
			var weights: float = 0.0
			for k: int in range(0, route.points.size(), SAMPLE):
				var point: Vector3 = route.points[k]
				var dx: float = point.x - x
				var dz: float = point.z - z
				var weight: float = 1.0 / pow(dx * dx + dz * dz + 60.0, 1.6)
				total += point.y * weight
				weights += weight
			coarse[iz * side + ix] = total / weights
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(_stride * _stride)
	for iz: int in _stride:
		var gz: float = minf(float(iz) / STEP, side - 1.001)
		var cz: int = int(gz)
		var fz: float = smoothstep(0.0, 1.0, gz - cz)
		for ix: int in _stride:
			var gx: float = minf(float(ix) / STEP, side - 1.001)
			var cx: int = int(gx)
			var fx: float = smoothstep(0.0, 1.0, gx - cx)
			var a: int = cz * side + cx
			result[iz * _stride + ix] = lerpf(
				lerpf(coarse[a], coarse[a + 1], fx), lerpf(coarse[a + side], coarse[a + side + 1], fx), fz)
	return result


func _noise(offset: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = int(data["seed"]) + offset
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return noise


# --- Stamps ---------------------------------------------------------------------------------------

func _apply_stamp(stamp: Dictionary) -> void:
	var surface_index: int = surfaces.index_of(StringName(stamp["surface"] as String))
	assert(surface_index >= 0, "Stamp uses unknown surface '%s'" % stamp["surface"])
	match stamp["type"] as String:
		"mesa":
			_stamp_mesa(stamp)
		"ridge":
			_stamp_ridge(stamp)
		"channel":
			_stamp_channel(stamp, surface_index)
		"basin":
			_stamp_basin(stamp, surface_index)
		"patch":
			_stamp_patch(stamp, surface_index)
		"plate":
			_stamp_plate(stamp, surface_index)
		"whoops":
			_stamp_whoops(stamp, surface_index)
		"kicker", "side_slope":
			_stamp_ramp(stamp, surface_index)
		_:
			push_error("Unknown stamp type '%s'" % stamp["type"])


func _for_cells(center: Vector2, reach: Vector2, action: Callable) -> void:
	var x0: int = maxi(floori((center.x - reach.x + _half) / _cell), 0)
	var x1: int = mini(ceili((center.x + reach.x + _half) / _cell), _cells)
	var z0: int = maxi(floori((center.y - reach.y + _half) / _cell), 0)
	var z1: int = mini(ceili((center.y + reach.y + _half) / _cell), _cells)
	for iz: int in range(z0, z1 + 1):
		for ix: int in range(x0, x1 + 1):
			action.call(iz * _stride + ix, Vector2(ix * _cell - _half, iz * _cell - _half))


func _stamp_mesa(stamp: Dictionary) -> void:
	var center: Vector2 = Vector2(stamp["x"], stamp["z"])
	var radius: float = stamp["radius"]
	var falloff: float = stamp["falloff"]
	var height: float = stamp["height"]
	var wobble: FastNoiseLite = _noise(5, 0.035, 3)
	_for_cells(center, Vector2.ONE * (radius + falloff * 2.0), func(i: int, p: Vector2) -> void:
		var distance: float = p.distance_to(center) + wobble.get_noise_2dv(p) * falloff
		var weight: float = 1.0 - smoothstep(radius - falloff, radius + falloff * 0.35, distance)
		# Two terraces read as layered sandstone rather than a smooth cone.
		var terrace: float = weight * 0.45 + smoothstep(0.55, 0.8, weight) * 0.55
		_heights[i] += terrace * height * (1.0 + wobble.get_noise_2dv(p * 2.3) * 0.12)
		_rock[i] = maxf(_rock[i], smoothstep(0.05, 0.3, weight)))


func _stamp_ridge(stamp: Dictionary) -> void:
	var line: PackedVector2Array = _polyline(stamp["points"])
	var half_width: float = stamp["half_width"]
	var falloff: float = stamp["falloff"]
	var height: float = stamp["height"]
	var wobble: FastNoiseLite = _noise(6, 0.09, 2)
	var bounds: Rect2 = _bounds(line).grow(half_width + falloff)
	_for_cells(bounds.get_center(), bounds.size * 0.5, func(i: int, p: Vector2) -> void:
		var distance: float = _distance_to_line(p, line) + wobble.get_noise_2dv(p) * 1.1
		var weight: float = 1.0 - smoothstep(half_width * 0.45, half_width, distance)
		_heights[i] += weight * height * (0.95 + wobble.get_noise_2dv(p * 0.45) * 0.45)
		_rock[i] = maxf(_rock[i], smoothstep(0.02, 0.2, weight)))


func _stamp_channel(stamp: Dictionary, surface_index: int) -> void:
	var line: PackedVector2Array = _polyline(stamp["points"])
	var half_width: float = stamp["half_width"]
	var bank_width: float = stamp["bank_width"]
	var bed: float = (stamp.get("level", 0.0) as float) - (stamp["depth"] as float)
	var bounds: Rect2 = _bounds(line).grow(half_width + bank_width)
	_for_cells(bounds.get_center(), bounds.size * 0.5, func(i: int, p: Vector2) -> void:
		var distance: float = _distance_to_line(p, line)
		if distance > half_width + bank_width:
			return
		var weight: float = 1.0 - smoothstep(half_width * 0.55, half_width + bank_width, distance)
		_heights[i] = lerpf(_heights[i], bed, weight)
		if weight > 0.35:
			_surface[i] = surface_index + 1)


func _stamp_basin(stamp: Dictionary, surface_index: int) -> void:
	var center: Vector2 = Vector2(stamp["x"], stamp["z"])
	var radius: float = stamp["radius"]
	var falloff: float = stamp["falloff"]
	var bed: float = (stamp.get("level", 0.0) as float) - (stamp["depth"] as float)
	_for_cells(center, Vector2.ONE * (radius + falloff), func(i: int, p: Vector2) -> void:
		var weight: float = 1.0 - smoothstep(radius * 0.3, radius + falloff, p.distance_to(center))
		_heights[i] = lerpf(_heights[i], minf(bed, _heights[i]), weight)
		_rock[i] *= 1.0 - weight
		if weight > 0.35:
			_surface[i] = surface_index + 1)


func _stamp_patch(stamp: Dictionary, surface_index: int) -> void:
	var center: Vector2 = Vector2(stamp["x"], stamp["z"])
	var radii: Vector2 = Vector2(stamp["radius_x"], stamp["radius_z"])
	var depth: float = stamp["depth"]
	var ruts: float = stamp["ruts"]
	var wobble: FastNoiseLite = _noise(7, 0.12, 2)
	_for_cells(center, radii * 1.3, func(i: int, p: Vector2) -> void:
		var reach: float = ((p - center) / radii).length() + wobble.get_noise_2dv(p) * 0.3
		var weight: float = 1.0 - smoothstep(0.75, 1.1, reach)
		_heights[i] += -depth * weight + wobble.get_noise_2dv(p * 3.0) * ruts * weight
		_mud[i] = maxf(_mud[i], weight)
		if weight > 0.4:
			_surface[i] = surface_index + 1)


## Dead-level oval: frozen lakes, pit floors, salt pans.
func _stamp_plate(stamp: Dictionary, surface_index: int) -> void:
	var center: Vector2 = Vector2(stamp["x"], stamp["z"])
	var radii: Vector2 = Vector2(stamp["radius_x"], stamp["radius_z"])
	var level: float = stamp["level"]
	var is_ice: bool = stamp["surface"] == "ice"
	var wobble: FastNoiseLite = _noise(8, 0.03, 2)
	_for_cells(center, radii * 1.7, func(i: int, p: Vector2) -> void:
		var reach: float = ((p - center) / radii).length() + wobble.get_noise_2dv(p) * 0.22
		var weight: float = 1.0 - smoothstep(0.95, 1.45, reach)
		_heights[i] = lerpf(_heights[i], level, weight)
		_rock[i] *= 1.0 - weight
		if reach < 1.0:
			_surface[i] = surface_index + 1
			_ice[i] = 1.0 if is_ice else 0.0)


## Rolling bumps that follow the road between two points of the lap.
func _stamp_whoops(stamp: Dictionary, surface_index: int) -> void:
	var from: Array = stamp["from"]
	var to: Array = stamp["to"]
	var start: float = route.closest_distance(Vector3(from[0], 0, from[1]))
	var end: float = route.closest_distance(Vector3(to[0], 0, to[1]))
	assert(start < end, "Whoops cannot span the start of the route")
	var wavelength: float = stamp["wavelength"]
	var height: float = stamp["height"]
	for i: int in _heights.size():
		var along: float = _along[i]
		if along < start or along > end or _clearance[i] > 3.0:
			continue
		var fade: float = smoothstep(start, start + wavelength, along) * (1.0 - smoothstep(end - wavelength, end, along))
		fade *= 1.0 - smoothstep(-1.0, 3.0, _clearance[i])
		_heights[i] += pow(sin((along - start) * PI / wavelength), 2.0) * height * fade
		if fade > 0.5:
			_surface[i] = surface_index + 1


## Oriented box. "kicker" rises along its heading and ends in a sheer lip; "side_slope" tilts across it.
func _stamp_ramp(stamp: Dictionary, surface_index: int) -> void:
	var center: Vector2 = Vector2(stamp["x"], stamp["z"])
	var heading: Vector3 = heading_vector(stamp["heading_deg"])
	var forward: Vector2 = Vector2(heading.x, heading.z)
	var right: Vector2 = Vector2(-forward.y, forward.x)
	var length: float = stamp["length"]
	var width: float = stamp["width"]
	var height: float = stamp["height"]
	var is_kicker: bool = stamp["type"] == "kicker"
	var exponent: float = stamp.get("exponent", 1.0)
	var edge: float = stamp.get("edge", _cell)
	_for_cells(center, Vector2.ONE * (length + width), func(i: int, p: Vector2) -> void:
		var along: float = (p - center).dot(forward) / length + 0.5
		var across: float = (p - center).dot(right) / width + 0.5
		var side_distance: float = maxf(absf(across - 0.5) - 0.5, 0.0) * width
		var end_distance: float = maxf(absf(along - 0.5) - 0.5, 0.0) * length
		var rise: float
		if is_kicker:
			if along < 0.0 or along > 1.0001:
				return
			rise = pow(clampf(along, 0.0, 1.0), exponent) * (1.0 - clampf(side_distance / _cell, 0.0, 1.0))
		else:
			if across < 0.0:
				return
			rise = clampf(across, 0.0, 1.0) * (1.0 - smoothstep(0.0, edge, end_distance)) * (1.0 - smoothstep(0.0, edge, side_distance))
		if rise <= 0.0:
			return
		_heights[i] += rise * height
		if rise > 0.02:
			_surface[i] = surface_index + 1
			if not is_kicker:
				_rock[i] = maxf(_rock[i], smoothstep(0.05, 0.25, rise) * 0.85))


func _polyline(rows: Array) -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	for row: Array in rows:
		line.append(Vector2(row[0], row[1]))
	return line


func _bounds(line: PackedVector2Array) -> Rect2:
	var rect: Rect2 = Rect2(line[0], Vector2.ZERO)
	for point: Vector2 in line:
		rect = rect.expand(point)
	return rect


func _distance_to_line(p: Vector2, line: PackedVector2Array) -> float:
	var best: float = INF
	for i: int in line.size() - 1:
		best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return sqrt(best)


## Stamps leave (index + 1) in the surface map; everything else is derived from road and slope.
func _classify_surfaces() -> void:
	var road: int = surfaces.index_of(biome.road_surface)
	var shoulder: int = surfaces.index_of(biome.shoulder_surface)
	var ground: int = surfaces.index_of(biome.ground_surface)
	var cliff: int = surfaces.index_of(biome.cliff_surface)
	var overgrown: int = surfaces.index_of(biome.brush_surface)
	assert(mini(mini(road, shoulder), mini(ground, mini(cliff, overgrown))) >= 0, "Biome '%s' names an unknown surface" % biome.id)
	var brush: FastNoiseLite = _noise(3, biome.brush_frequency, 2)
	for iz: int in _stride:
		for ix: int in _stride:
			var i: int = iz * _stride + ix
			if _surface[i] > 0:
				_surface[i] -= 1
				continue
			var right: float = _heights[i + 1] if ix < _cells else _heights[i]
			var below: float = _heights[i + _stride] if iz < _cells else _heights[i]
			var slope: float = Vector2(right - _heights[i], below - _heights[i]).length() / _cell
			if _road[i] > 0.5:
				_surface[i] = road
			elif slope > biome.cliff_slope or _rock[i] > 0.6:
				_surface[i] = cliff
			elif _road[i] > 0.02:
				_surface[i] = shoulder
			elif brush.get_noise_2d(ix * _cell, iz * _cell) > biome.brush_threshold:
				_surface[i] = overgrown
			else:
				_surface[i] = ground


# --- Collision and mesh ---------------------------------------------------------------------------

func _build_collision() -> void:
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = _stride
	shape.map_depth = _stride
	var scaled: PackedFloat32Array = PackedFloat32Array(_heights)
	for i: int in scaled.size():
		scaled[i] /= _cell
	shape.map_data = scaled
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	# Height maps have 1 m cells, so the cell size comes from a uniform scale.
	collision.scale = Vector3.ONE * _cell
	terrain_body = StaticBody3D.new()
	terrain_body.name = "Terrain"
	terrain_body.collision_layer = 0b001
	terrain_body.collision_mask = 0
	terrain_body.physics_material_override = PhysicsMaterial.new()
	terrain_body.physics_material_override.friction = 0.7
	terrain_body.add_child(collision)
	add_child(terrain_body)


func _build_mesh() -> void:
	const CHUNK: int = 32
	var overgrown: int = surfaces.index_of(biome.brush_surface)
	var wet_line: PackedFloat32Array = _wet_lines()
	for chunk_z: int in range(0, _cells, CHUNK):
		for chunk_x: int in range(0, _cells, CHUNK):
			var side: int = CHUNK + 1
			var vertices: PackedVector3Array = PackedVector3Array()
			var normals: PackedVector3Array = PackedVector3Array()
			var colors: PackedColorArray = PackedColorArray()
			var uvs: PackedVector2Array = PackedVector2Array()
			var uv2s: PackedVector2Array = PackedVector2Array()
			var indices: PackedInt32Array = PackedInt32Array()
			vertices.resize(side * side)
			normals.resize(side * side)
			colors.resize(side * side)
			uvs.resize(side * side)
			uv2s.resize(side * side)
			indices.resize(CHUNK * CHUNK * 6)
			var v: int = 0
			for iz: int in range(chunk_z, chunk_z + side):
				for ix: int in range(chunk_x, chunk_x + side):
					var i: int = iz * _stride + ix
					var h: float = _heights[i]
					var left: float = _heights[i - 1] if ix > 0 else h
					var right: float = _heights[i + 1] if ix < _cells else h
					var up: float = _heights[i - _stride] if iz > 0 else h
					var down: float = _heights[i + _stride] if iz < _cells else h
					vertices[v] = Vector3(ix * _cell - _half, h, iz * _cell - _half)
					normals[v] = Vector3(left - right, 2.0 * _cell, up - down).normalized()
					var wet: float = 1.0 - smoothstep(wet_line[i] - 0.1, wet_line[i] + 0.35, h) if _mud[i] < 0.1 else 0.0
					colors[v] = Color(_road[i], _mud[i], wet, _rock[i])
					uvs[v] = Vector2(_lateral[i], _along[i])
					uv2s[v] = Vector2(1.0 if _surface[i] == overgrown else 0.0, _ice[i])
					v += 1
			var n: int = 0
			for iz: int in CHUNK:
				for ix: int in CHUNK:
					var a: int = iz * side + ix
					# Same diagonal as the physics height map.
					indices[n] = a
					indices[n + 1] = a + 1
					indices[n + 2] = a + side
					indices[n + 3] = a + 1
					indices[n + 4] = a + side + 1
					indices[n + 5] = a + side
					n += 6
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh: ArrayMesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var instance: MeshInstance3D = MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = terrain_material
			instance.add_to_group(QualityDirector.TERRAIN_GROUP)
			if not QualityDirector.terrain_shadows:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain_body.add_child(instance)


## Height below which ground beside water looks damp, per cell.
func _wet_lines() -> PackedFloat32Array:
	var lines: PackedFloat32Array = PackedFloat32Array()
	lines.resize(_stride * _stride)
	lines.fill(-1000.0)
	for zone: WaterZone in water_zones:
		var area: Rect2 = zone.bounds.grow(8.0)
		_for_cells(area.get_center(), area.size * 0.5, func(i: int, _p: Vector2) -> void:
			lines[i] = zone.surface_height + 0.3)
	return lines
