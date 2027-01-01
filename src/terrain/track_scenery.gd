class_name TrackScenery
extends Node3D
## Everything on top of the terrain: water, boulders, scatter, flags, gate structures, far mesas.

@export var rock_material: ShaderMaterial
@export var water_material: ShaderMaterial
@export var flag_material: ShaderMaterial
@export var beam_material: ShaderMaterial

## Graphics level: thins out plants and stones that have no collider.
var decoration_density: float = 1.0

var _track: TrackBuilder
var _props: PropLibrary
var _reserved: Array[PackedVector2Array] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _beams: Array[MeshInstance3D] = []
var _water: Array[MeshInstance3D] = []
var _water_rise: float = 0.0
var _boulder_meshes: Array[Mesh] = []
var _boulder_shapes: Array[PackedVector3Array] = []


func build(track: TrackBuilder, with_visuals: bool = true) -> void:
	_track = track
	_rng.seed = int(track.data["seed"])
	_props = PropLibrary.new(track.biome, rock_material)
	_reserve_lines()
	_build_boulders(with_visuals)
	_build_gates(with_visuals)
	_build_props(with_visuals)
	_build_scatter(with_visuals)
	if not with_visuals:
		return
	for zone: WaterZone in track.water_zones:
		_build_water(zone)
	_build_flags()
	_build_arrow_boards()
	_build_horizon()


func _reserve_lines() -> void:
	for detour: Dictionary in _track.data.get("detours", []):
		var line: PackedVector2Array = PackedVector2Array()
		for point: Array in detour["points"]:
			line.append(Vector2(point[0], point[1]))
		_reserved.append(line)
	if _track.data.get("clear_run_ups", false):
		for stamp: Dictionary in _track.data["stamps"]:
			if stamp["type"] == "kicker":
				_reserve_run_up(stamp)
	for row: Dictionary in _track.data.get("junk", []):
		var along: float = _track.route.closest_distance(Vector3(row["near"][0], 0, row["near"][1])) + float(row.get("shift", 0.0))
		var start: Vector3 = _track.route.position_at(along) + _track.route.heading_at(along).cross(Vector3.UP) * float(row.get("side", 0.0))
		var end: Vector3 = start + _track.route.heading_at(along) * 2.1 * float(row.get("count", 1))
		_reserved.append(PackedVector2Array([Vector2(start.x, start.z), Vector2(end.x, end.z)]))
	for gate: Dictionary in _track.data["gates"]:
		var right: Vector3 = TrackBuilder.heading_vector(gate["heading_deg"]).cross(Vector3.UP) * 18.0
		_reserved.append(PackedVector2Array([Vector2(gate["x"] - right.x, gate["z"] - right.z), Vector2(gate["x"] + right.x, gate["z"] + right.z)]))


## Stunt parks: nothing grows where cars gather speed or come down.
func _reserve_run_up(stamp: Dictionary) -> void:
	const REACH: float = 80.0
	var forward: Vector3 = TrackBuilder.heading_vector(stamp["heading_deg"])
	var side: Vector3 = forward.cross(Vector3.UP) * float(stamp["width"]) * 0.33
	var center: Vector3 = Vector3(stamp["x"], 0, stamp["z"])
	for lane: Vector3 in [center - side, center + side]:
		var from: Vector3 = lane - forward * (float(stamp["length"]) * 0.5 + REACH)
		var to: Vector3 = lane + forward * (float(stamp["length"]) * 0.5 + REACH)
		_reserved.append(PackedVector2Array([Vector2(from.x, from.z), Vector2(to.x, to.z)]))


## Lights the beam over the next gate so the open terrain still reads as a race.
func highlight_gate(index: int) -> void:
	for i: int in _beams.size():
		(_beams[i].material_override as ShaderMaterial).set_shader_parameter(&"strength", 0.55 if i == index else 0.0)
		_beams[i].visible = i == index


func _build_boulders(with_visuals: bool) -> void:
	const VARIANTS: int = 4
	var meshes: Array[Mesh] = []
	var shapes: Array[PackedVector3Array] = []
	var custom: String = PropLibrary.model_path(&"boulder")
	for v: int in VARIANTS:
		if custom != "":
			var model: Mesh = _props.get_mesh(&"boulder")
			meshes.append(model)
			shapes.append((model.create_convex_shape(true, true) as ConvexPolygonShape3D).points)
			continue
		var forge: MeshForge = MeshForge.new()
		forge.begin(rock_material)
		shapes.append(forge.boulder(1.0, 11 + v * 7, Vector3(1.0, 0.78 + 0.12 * v, 0.9)))
		meshes.append(forge.finish())
	_boulder_meshes = meshes
	_boulder_shapes = shapes
	_place_boulders(_make_body("Boulders", &"rock"), _boulder_rows(), with_visuals)


## Rocks blocking a shortcut until TrackEvolution blows them up.
func build_barrier(rows: Array, with_visuals: bool) -> StaticBody3D:
	var body: StaticBody3D = _make_body("Barrier", &"rock")
	_place_boulders(body, rows, with_visuals)
	return body


## Moves every water surface; the beds stay put, so shores creep outward.
func set_water_rise(rise: float) -> void:
	for sheet: MeshInstance3D in _water:
		sheet.position.y = rise
	water_material.set_shader_parameter(&"rise", rise)


func _place_boulders(body: StaticBody3D, rows: Array, with_visuals: bool) -> void:
	const VARIANTS: int = 4
	var placed: Array[Array] = [[], [], [], []]
	var index: int = 0
	for row: Array in rows:
		var radius: float = row[2]
		var variant: int = index % VARIANTS
		var ground: float = _track.height_at(row[0], row[1])
		var where: Transform3D = Transform3D(Basis(Vector3.UP, index * 2.4), Vector3(row[0], ground + radius * 0.3, row[1]))
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		var points: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in _boulder_shapes[variant]:
			points.append(point * radius)
		shape.points = points
		_add_collider(body, shape, where)
		placed[variant].append(where.scaled_local(Vector3.ONE * radius))
		index += 1
	if with_visuals:
		for v: int in VARIANTS:
			var transforms: Array[Transform3D] = []
			transforms.assign(placed[v])
			if not transforms.is_empty():
				_add_multimesh(_boulder_meshes[v], transforms, PackedColorArray(), true, body)


## Hand-placed rows plus "boulder_field": a count of random ones kept clear of the road.
func _boulder_rows() -> Array:
	var rows: Array = (_track.data.get("boulders", []) as Array).duplicate()
	var field: Dictionary = _track.data.get("boulder_field", {})
	if field.is_empty():
		return rows
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(_track.data["seed"]) + 77
	var limit: float = _track.extent() - 30.0
	var wanted: int = rows.size() + int(field["count"])
	for attempt: int in int(field["count"]) * 12:
		if rows.size() >= wanted:
			break
		var x: float = rng.randf_range(-limit, limit)
		var z: float = rng.randf_range(-limit, limit)
		var radius: float = rng.randf_range(field["size"][0], field["size"][1])
		if _track.road_clearance_at(x, z) < (field["clearance"] as float) + radius or _is_reserved(x, z, radius + 4.0):
			continue
		if _track.sampler.water_at(Vector3(x, _track.height_at(x, z), z)) != null or _track.surface_at(x, z).id == &"ice":
			continue
		rows.append([x, z, radius])
	return rows


## Shortcuts, cooling lines and gates stay free of random obstacles.
func _is_reserved(x: float, z: float, margin: float) -> bool:
	var spot: Vector2 = Vector2(x, z)
	for line: PackedVector2Array in _reserved:
		for i: int in line.size() - 1:
			if spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, line[i], line[i + 1])) < margin:
				return true
	return false


func _make_body(body_name: String, surface: StringName) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 0b001
	body.collision_mask = 0
	body.set_meta(TerrainSurfaceSampler.META_SURFACE, surface)
	add_child(body)
	return body


func _add_collider(body: StaticBody3D, shape: Shape3D, where: Transform3D) -> void:
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	collision.transform = where
	body.add_child(collision)


func _add_multimesh(mesh: Mesh, transforms: Array[Transform3D], tints: PackedColorArray, shadow: bool, parent: Node3D = self) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = not tints.is_empty()
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i: int in transforms.size():
		multi.set_instance_transform(i, transforms[i])
		if multi.use_colors:
			multi.set_instance_color(i, tints[i])
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


## Buildings and machines listed under "props" in the track file: [id, position, heading, scale].
func _build_props(with_visuals: bool) -> void:
	var body: StaticBody3D = _make_body("Structures", &"concrete")
	var groups: Dictionary[StringName, Array] = {}
	for row: Dictionary in _track.data.get("props", []):
		var id: StringName = StringName(row["id"] as String)
		var mesh: Mesh = _props.get_mesh(id)
		var size: float = row.get("scale", 1.0)
		var origin: Vector3 = Vector3(row["x"], _track.height_at(row["x"], row["z"]) + (row.get("lift", 0.0) as float), row["z"])
		var where: Transform3D = Transform3D(Basis.looking_at(TrackBuilder.heading_vector(row.get("heading_deg", 0.0))).scaled(Vector3.ONE * size), origin)
		var box: AABB = mesh.get_aabb()
		if row.get("solid", true):
			var shape: BoxShape3D = BoxShape3D.new()
			shape.size = box.size * size
			_add_collider(body, shape, Transform3D(where.basis.orthonormalized(), where * box.get_center()))
		if not groups.has(id):
			groups[id] = []
		groups[id].append(where)
	if not with_visuals:
		return
	for id: StringName in groups:
		var transforms: Array[Transform3D] = []
		transforms.assign(groups[id])
		_add_multimesh(_props.get_mesh(id), transforms, PackedColorArray(), true)


func _build_water(zone: WaterZone) -> void:
	const CELL: float = 1.6
	# Ground the water may reach later in the race needs a surface from the start.
	var margin: float = _track.data.get("evolution", {}).get("flood", 0.0)
	var columns: int = ceili(zone.bounds.size.x / CELL)
	var rows: int = ceili(zone.bounds.size.y / CELL)
	var side: int = columns + 1
	var depths: PackedFloat32Array = PackedFloat32Array()
	for iz: int in rows + 1:
		for ix: int in side:
			var x: float = zone.bounds.position.x + ix * CELL
			var z: float = zone.bounds.position.y + iz * CELL
			var depth: float = zone.surface_height - _track.height_at(x, z)
			depths.append(depth if Geometry2D.is_point_in_polygon(Vector2(x, z), zone.polygon) else minf(depth, -margin))
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Only cells with some water get geometry; vertices are shared between them.
	var vertex_ids: Dictionary[int, int] = {}
	for iz: int in rows:
		for ix: int in columns:
			var a: int = iz * side + ix
			if maxf(maxf(depths[a], depths[a + 1]), maxf(depths[a + side], depths[a + side + 1])) <= -margin:
				continue
			for corner: int in [a, a + 1, a + side, a + 1, a + side + 1, a + side]:
				if not vertex_ids.has(corner):
					vertex_ids[corner] = vertex_ids.size()
					tool.set_normal(Vector3.UP)
					# Depth travels in UV2 because vertex colours are only 8-bit.
					tool.set_uv2(Vector2(depths[corner], 0))
					tool.add_vertex(Vector3(zone.bounds.position.x + (corner % side) * CELL, zone.surface_height, zone.bounds.position.y + (corner / side) * CELL))
				tool.add_index(vertex_ids[corner])
	if vertex_ids.is_empty():
		return
	var water: MeshInstance3D = MeshInstance3D.new()
	water.mesh = tool.commit()
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_water.append(water)


func _build_scatter(with_visuals: bool) -> void:
	var trunks: StaticBody3D = _make_body("Trunks", &"rock")
	for rule: ScatterRule in _track.biome.scatter:
		if with_visuals or rule.collider_radius > 0.0:
			_scatter(rule, trunks, with_visuals)


func _scatter(rule: ScatterRule, trunks: StaticBody3D, with_visuals: bool) -> void:
	var transforms: Array[Transform3D] = []
	var tints: PackedColorArray = PackedColorArray()
	var limit: float = _track.extent() - 14.0
	var density: float = _track.data.get("scatter_density", 1.0)
	var count: int = roundi(rule.count * density * (decoration_density if rule.collider_radius <= 0.0 else 1.0))
	var attempts: int = count * 6
	var groves: FastNoiseLite = FastNoiseLite.new()
	groves.seed = int(_track.data["seed"]) + 31
	groves.frequency = 0.014
	while transforms.size() < count and attempts > 0:
		attempts -= 1
		var x: float = _rng.randf_range(-limit, limit)
		var z: float = _rng.randf_range(-limit, limit)
		var clearance: float = _track.road_clearance_at(x, z)
		if rule.clearance > 0.0 and clearance < rule.clearance:
			continue
		if rule.clearance <= 0.0 and clearance < 0.0 and _rng.randf() < 0.85:
			continue
		if rule.grove > 0.0 and groves.get_noise_2d(x, z) < rule.grove * 0.9 - 0.45:
			continue
		var id: StringName = _track.surface_at(x, z).id
		if rule.avoid_surfaces.has(id):
			continue
		if id != _track.biome.brush_surface and _rng.randf() < rule.brush_bias:
			continue
		var spot: Vector3 = Vector3(x, _track.height_at(x, z), z)
		if spot.y > rule.max_height or _track.sampler.water_at(spot) != null or _track.normal_at(x, z).y < cos(atan(rule.max_slope)):
			continue
		if rule.collider_radius > 0.0 and _is_reserved(x, z, 7.0):
			continue
		var scale_factor: float = lerpf(rule.size.x, rule.size.y, pow(_rng.randf(), rule.size_bias))
		transforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_factor), spot))
		tints.append(rule.tint_a.lerp(rule.tint_b, _rng.randf()))
		if rule.collider_radius > 0.0:
			var trunk: CylinderShape3D = CylinderShape3D.new()
			trunk.radius = rule.collider_radius * scale_factor
			trunk.height = rule.collider_height * scale_factor
			_add_collider(trunks, trunk, Transform3D(Basis.IDENTITY, spot + Vector3.UP * trunk.height * 0.4))
	if not with_visuals:
		return
	# Grouping by sector keeps frustum culling useful.
	var groups: Dictionary[int, PackedInt32Array] = {}
	var span: float = _track.extent() * 2.0 / rule.sectors
	for i: int in transforms.size():
		var spot: Vector3 = transforms[i].origin
		var key: int = int((spot.x + _track.extent()) / span) + rule.sectors * int((spot.z + _track.extent()) / span)
		if not groups.has(key):
			groups[key] = PackedInt32Array()
		groups[key].append(i)
	for members: PackedInt32Array in groups.values():
		var subset: Array[Transform3D] = []
		var subset_tints: PackedColorArray = PackedColorArray()
		for i: int in members:
			subset.append(transforms[i])
			subset_tints.append(tints[i])
		_add_multimesh(_props.get_mesh(rule.prop), subset, subset_tints, rule.casts_shadow)


func _build_flags() -> void:
	var settings: Dictionary = _track.data["flags"]
	var spacing: float = settings["spacing"]
	var offset: float = settings["offset"]
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(Color(0.12, 0.12, 0.13), 0.4, 0.5))
	forge.tube(Vector3(0, -0.5, 0), Vector3(0, 4.4, 0), 0.04, 5)
	var spots: Array[Transform3D] = []
	var along: float = 0.0
	while along < _track.route.length:
		for side: float in [-1.0, 1.0]:
			var spot: Transform3D = _roadside(along, side, offset)
			if _track.sampler.water_at(spot.origin) == null and _track.surface_at(spot.origin.x, spot.origin.z).id != _track.biome.cliff_surface:
				spots.append(spot)
		along += spacing
	_add_multimesh(forge.finish(), spots, PackedColorArray(), true)
	var cloths: Array[Transform3D] = []
	for spot: Transform3D in spots:
		cloths.append(spot.translated_local(Vector3(0, 1.6, 0)))
	var cloth: ArrayMesh = _flag_mesh(Vector2(0.85, 2.7), 6)
	cloth.surface_set_material(0, flag_material)
	_add_multimesh(cloth, cloths, PackedColorArray(), true)


## Ground spot beside the road, facing along it.
func _roadside(along: float, side: float, offset: float) -> Transform3D:
	var heading: Vector3 = _track.route.heading_at(along)
	var width: float = _track.route.widths[_track.route.index_at(along)] + offset
	var spot: Vector3 = _track.route.position_at(along) + heading.cross(Vector3.UP) * side * width
	spot.y = _track.height_at(spot.x, spot.z)
	return Transform3D(Basis.looking_at(heading), spot)


## Arrow boards on the outside of every bend, pointing the way the road goes.
func _build_arrow_boards() -> void:
	const STEP: float = 16.0
	const BEND: float = 0.30
	var spots: Dictionary[float, Array] = {-1.0: [], 1.0: []}
	var along: float = 0.0
	while along < _track.route.length:
		var before: Vector3 = _track.route.heading_at(along - 14.0)
		var after: Vector3 = _track.route.heading_at(along + 14.0)
		# Positive = the road bends right, so boards stand on the left.
		var turn: float = -before.signed_angle_to(after, Vector3.UP)
		if absf(turn) > BEND:
			var side: float = -signf(turn)
			var spot: Transform3D = _roadside(along, side, 5.0)
			if _track.sampler.water_at(spot.origin) == null and not _is_reserved(spot.origin.x, spot.origin.z, 5.0):
				# The face is turned back toward arriving drivers.
				var approach: Vector3 = _track.route.position_at(along - 34.0) - spot.origin
				approach.y = 0.0
				spots[-side].append(Transform3D(Basis.looking_at(-approach.normalized()), spot.origin))
		along += STEP
	for direction: float in spots:
		if spots[direction].is_empty():
			continue
		var transforms: Array[Transform3D] = []
		transforms.assign(spots[direction])
		_add_multimesh(_arrow_board_mesh(direction), transforms, PackedColorArray(), true)


func _arrow_board_mesh(direction: float) -> ArrayMesh:
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(Color(0.10, 0.10, 0.11), 0.3, 0.6))
	for x: float in [-1.15, 1.15]:
		forge.tube(Vector3(x, -0.8, -0.06), Vector3(x, 2.3, -0.06), 0.06, 5)
	forge.begin(Materials.glow(Color(1.0, 0.40, 0.05), 0.35))
	forge.box(Vector3(0, 1.65, 0), Vector3(3.3, 1.35, 0.08))
	forge.begin(Materials.glow(Color(1.0, 0.97, 0.90), 0.6))
	for k: int in 2:
		var x: float = (-0.75 + k * 1.15) * direction
		var tip: Vector3 = Vector3(x + 0.8 * direction, 1.65, 0.07)
		for half: float in [-1.0, 1.0]:
			var a: Vector3 = Vector3(x, 1.65 + 0.52 * half, 0.07)
			var b: Vector3 = a + Vector3(0.42 * direction, 0, 0)
			var c: Vector3 = tip + Vector3(-0.42 * direction, 0, 0)
			if direction * half > 0.0:
				forge.quad(a, b, tip, c)
			else:
				forge.quad(c, tip, b, a)
	return forge.finish()


func _flag_mesh(size: Vector2, columns: int) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in columns:
		var u0: float = float(i) / columns
		var u1: float = float(i + 1) / columns
		for uv: Vector2 in [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 0), Vector2(u1, 1), Vector2(u0, 1)]:
			tool.set_uv(uv)
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(Vector3(uv.x * size.x, uv.y * size.y, 0))
	return tool.commit()


## Gates are landmarks, not walls: two towers far apart, with a banner on the start line.
func _build_gates(with_visuals: bool) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "GateTowers"
	body.collision_layer = 0b001
	body.collision_mask = 0
	body.set_meta(TerrainSurfaceSampler.META_SURFACE, &"concrete")
	add_child(body)
	for gate: Dictionary in _track.data["gates"]:
		var heading: Vector3 = TrackBuilder.heading_vector(gate["heading_deg"])
		var is_arch: bool = gate["style"] == "arch"
		var tower_offset: float = 16.0 if is_arch else _clear_tower_offset(gate)
		var height: float = 9.0 if is_arch else 11.0
		var center: Vector3 = Vector3(gate["x"], 0, gate["z"])
		var frame: Basis = Basis.looking_at(heading)
		var tops: PackedVector3Array = PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			var foot: Vector3 = center + frame.x * side * tower_offset
			foot.y = _track.height_at(foot.x, foot.z)
			tops.append(foot + Vector3.UP * height)
			var shape: BoxShape3D = BoxShape3D.new()
			shape.size = Vector3(1.5, height, 1.5)
			var collision: CollisionShape3D = CollisionShape3D.new()
			collision.shape = shape
			collision.transform = Transform3D(frame, foot + Vector3.UP * height * 0.5)
			body.add_child(collision)
			if with_visuals:
				_add_tower(Transform3D(frame, foot), height, side)
		if with_visuals:
			if is_arch:
				_add_banner(frame, tops)
			_add_beam(center, tower_offset, frame)


## Pylons step outward or inward until neither stands on a shortcut or cooling line.
func _clear_tower_offset(gate: Dictionary) -> float:
	var right: Vector3 = TrackBuilder.heading_vector(gate["heading_deg"]).cross(Vector3.UP)
	for offset: float in [22.0, 26.0, 18.0, 30.0, 34.0]:
		var is_clear: bool = true
		for detour: Dictionary in _track.data.get("detours", []):
			var points: Array = detour["points"]
			for i: int in points.size() - 1:
				var a: Vector2 = Vector2(points[i][0], points[i][1])
				var b: Vector2 = Vector2(points[i + 1][0], points[i + 1][1])
				for side: float in [-1.0, 1.0]:
					var foot: Vector2 = Vector2(gate["x"] + right.x * offset * side, gate["z"] + right.z * offset * side)
					if foot.distance_to(Geometry2D.get_closest_point_to_segment(foot, a, b)) < 7.0:
						is_clear = false
		if is_clear and offset <= gate["half_width"]:
			return offset
	return minf(gate["half_width"], 22.0)


func _add_tower(where: Transform3D, height: float, side: float) -> void:
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(Color(0.16, 0.165, 0.175), 0.7, 0.45))
	const HALF: float = 0.62
	for x: float in [-HALF, HALF]:
		for z: float in [-HALF, HALF]:
			forge.tube(Vector3(x, -1.5, z), Vector3(x, height, z), 0.06, 6)
	var level: float = 0.0
	var flip: float = 1.0
	while level < height - 0.5:
		for face: int in 4:
			var turn: Basis = Basis(Vector3.UP, face * PI * 0.5)
			forge.tube(turn * Vector3(-HALF * flip, level, HALF), turn * Vector3(HALF * flip, level + 1.5, HALF), 0.032, 5)
			forge.tube(turn * Vector3(-HALF, level, HALF), turn * Vector3(HALF, level, HALF), 0.032, 5)
		level += 1.5
		flip = -flip
	forge.begin(Materials.paint(Color(1.0, 0.36, 0.05), 0.0, 0.6))
	forge.box(Vector3(0, height * 0.58, -HALF - 0.08), Vector3(1.5, height * 0.62, 0.06))
	forge.box(Vector3(0, height * 0.58, HALF + 0.08), Vector3(1.5, height * 0.62, 0.06))
	forge.begin(Materials.paint(Color(0.95, 0.92, 0.85), 0.0, 0.6))
	for k: int in 3:
		var lean: Basis = Basis(Vector3.BACK, 0.6 * side)
		forge.box(Vector3(0, height * (0.4 + 0.17 * k), -HALF - 0.12), Vector3(1.25, 0.32, 0.05), lean)
		forge.box(Vector3(0, height * (0.4 + 0.17 * k), HALF + 0.12), Vector3(1.25, 0.32, 0.05), lean)
	forge.begin(Materials.glow(Color(1.0, 0.45, 0.12), 5.0))
	forge.box(Vector3(0, height + 0.2, 0), Vector3(0.9, 0.35, 0.9))
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = forge.finish()
	instance.transform = where
	add_child(instance)


func _add_banner(frame: Basis, tops: PackedVector3Array) -> void:
	var center: Vector3 = (tops[0] + tops[1]) * 0.5
	var span: float = tops[0].distance_to(tops[1])
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(Color(0.07, 0.07, 0.08), 0.1, 0.7))
	forge.box(Vector3(0, -1.0, 0), Vector3(span, 2.2, 0.5))
	forge.begin(Materials.paint(Color(1.0, 0.36, 0.05), 0.0, 0.5))
	forge.box(Vector3(0, 0.2, 0), Vector3(span, 0.22, 0.6))
	forge.box(Vector3(0, -2.2, 0), Vector3(span, 0.22, 0.6))
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = forge.finish()
	instance.transform = Transform3D(frame, center)
	add_child(instance)
	for facing: float in [0.0, PI]:
		var label: Label3D = Label3D.new()
		label.text = "PROJECT OVERIDE"
		label.font = load("res://assets/fonts/BarlowCondensed-BoldItalic.woff2")
		label.font_size = 256
		label.pixel_size = 0.0085
		label.modulate = Color(0.98, 0.94, 0.86)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		var turn: Basis = frame * Basis(Vector3.UP, facing)
		label.transform = Transform3D(turn, center + Vector3(0, -1.0, 0) + turn.z * 0.28)
		add_child(label)


func _add_beam(center: Vector3, tower_offset: float, frame: Basis) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.9
	mesh.bottom_radius = 0.9
	mesh.height = 60.0
	mesh.cap_top = false
	mesh.cap_bottom = false
	var holder: MeshInstance3D = MeshInstance3D.new()
	holder.name = "GateBeam%d" % _beams.size()
	var forge: ArrayMesh = ArrayMesh.new()
	for side: float in [-1.0, 1.0]:
		var tool: SurfaceTool = SurfaceTool.new()
		var foot: Vector3 = center + frame.x * side * tower_offset
		foot.y = _track.height_at(foot.x, foot.z) + 38.0
		tool.append_from(mesh, 0, Transform3D(Basis.IDENTITY, foot))
		forge = tool.commit(forge)
	holder.mesh = forge
	holder.material_override = beam_material.duplicate() as ShaderMaterial
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.visible = false
	add_child(holder)
	_beams.append(holder)


## Far silhouettes. Rows are [height share, radius share], drawn bottom to top as rings.
func _build_horizon() -> void:
	const PROFILES: Dictionary[BiomeConfig.Horizon, Array] = {
		BiomeConfig.Horizon.MESAS: [[0.0, 1.75], [0.35, 1.18], [0.42, 1.0], [0.95, 0.9], [1.0, 0.8]],
		BiomeConfig.Horizon.PEAKS: [[0.0, 2.3], [0.25, 1.55], [0.5, 0.95], [0.78, 0.42], [1.0, 0.03]],
		BiomeConfig.Horizon.HILLS: [[0.0, 2.6], [0.4, 2.0], [0.72, 1.3], [0.93, 0.6], [1.0, 0.1]],
		BiomeConfig.Horizon.DUNES: [[0.0, 3.0], [0.4, 2.0], [0.8, 0.9], [1.0, 0.05]],
	}
	const HEIGHTS: Dictionary[BiomeConfig.Horizon, Vector2] = {
		BiomeConfig.Horizon.MESAS: Vector2(55, 125), BiomeConfig.Horizon.PEAKS: Vector2(110, 230),
		BiomeConfig.Horizon.HILLS: Vector2(45, 95), BiomeConfig.Horizon.DUNES: Vector2(35, 70),
	}
	var style: BiomeConfig.Horizon = _track.biome.horizon
	var material: ShaderMaterial = rock_material.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"strata_scale", 0.16)
	material.set_shader_parameter(&"snow_line", _track.biome.snow_line)
	const COUNT: int = 17
	const SIDES: int = 30
	var reach: float = _track.extent() / 204.8
	var forge: MeshForge = MeshForge.new()
	forge.begin(material)
	for i: int in COUNT:
		var angle: float = TAU * i / COUNT + _rng.randf_range(-0.12, 0.12)
		var distance: float = _rng.randf_range(330.0, 620.0) * reach
		var radius: float = _rng.randf_range(45.0, 110.0)
		var height: float = _rng.randf_range(HEIGHTS[style].x, HEIGHTS[style].y) * distance / 450.0
		var frame: Transform3D = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(cos(angle) * distance, 0, sin(angle) * distance))
		var jagged: float = 1.6 if style == BiomeConfig.Horizon.PEAKS else 1.0
		var rings: Array[PackedVector3Array] = []
		for row: Array in PROFILES[style]:
			var ring: PackedVector3Array = PackedVector3Array()
			for k: int in SIDES:
				var a: float = TAU * k / SIDES
				var wobble: float = 1.0 + (0.16 * sin(a * 3.0 + i) + 0.1 * sin(a * 7.0 + i * 2.0)) * jagged
				ring.append(frame * Vector3(cos(a) * radius * row[1] * wobble, row[0] * height if row[0] > 0.0 else -10.0, sin(a) * radius * row[1] * wobble * 0.75))
			rings.append(ring)
		forge.loft(rings, false)
		var top: PackedVector3Array = rings[rings.size() - 1]
		for k: int in SIDES:
			forge.triangle(frame * Vector3(0, height, 0), top[k], top[(k + 1) % SIDES])
	var skyline: MeshInstance3D = MeshInstance3D.new()
	skyline.name = "Horizon"
	skyline.mesh = forge.finish()
	skyline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skyline)
	# Ground beyond the playable square so the horizon never shows a gap.
	var plain: PlaneMesh = PlaneMesh.new()
	plain.size = Vector2(3000, 3000)
	var plain_instance: MeshInstance3D = MeshInstance3D.new()
	plain_instance.mesh = plain
	plain_instance.material_override = Materials.paint(_track.biome.plain_color, 0.0, 1.0)
	plain_instance.position.y = -4.0
	add_child(plain_instance)
