class_name TrackScenery
extends Node3D
## Everything on top of the terrain: water, boulders, scatter, flags, gate structures, far mesas.

@export var rock_material: ShaderMaterial
@export var water_material: ShaderMaterial
@export var flag_material: ShaderMaterial
@export var beam_material: ShaderMaterial

var _track: TrackBuilder
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _beams: Array[MeshInstance3D] = []


func build(track: TrackBuilder, with_visuals: bool = true) -> void:
	_track = track
	_rng.seed = int(track.data["seed"])
	_build_boulders(with_visuals)
	_build_gates(with_visuals)
	if not with_visuals:
		return
	for zone: WaterZone in track.water_zones:
		_build_water(zone)
	_build_scatter()
	_build_flags()
	_build_horizon()


## Lights the beam over the next gate so the open terrain still reads as a race.
func highlight_gate(index: int) -> void:
	for i: int in _beams.size():
		(_beams[i].material_override as ShaderMaterial).set_shader_parameter(&"strength", 0.55 if i == index else 0.0)
		_beams[i].visible = i == index


func _build_boulders(with_visuals: bool) -> void:
	const VARIANTS: int = 4
	var meshes: Array[ArrayMesh] = []
	var shapes: Array[PackedVector3Array] = []
	for v: int in VARIANTS:
		var forge: MeshForge = MeshForge.new()
		forge.begin(rock_material)
		shapes.append(forge.boulder(1.0, 11 + v * 7, Vector3(1.0, 0.78 + 0.12 * v, 0.9)))
		meshes.append(forge.finish())
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Boulders"
	body.collision_layer = 0b001
	body.collision_mask = 0
	body.set_meta(TerrainSurfaceSampler.META_SURFACE, &"rock")
	add_child(body)
	var index: int = 0
	for row: Array in _track.data["boulders"]:
		var radius: float = row[2]
		var variant: int = index % VARIANTS
		var ground: float = _track.height_at(row[0], row[1])
		var where: Transform3D = Transform3D(Basis(Vector3.UP, index * 2.4), Vector3(row[0], ground + radius * 0.3, row[1]))
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		var points: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in shapes[variant]:
			points.append(point * radius)
		shape.points = points
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.transform = where
		body.add_child(collision)
		if with_visuals:
			var instance: MeshInstance3D = MeshInstance3D.new()
			instance.mesh = meshes[variant]
			instance.transform = where.scaled_local(Vector3.ONE * radius)
			add_child(instance)
		index += 1


func _build_water(zone: WaterZone) -> void:
	const CELL: float = 1.6
	var columns: int = ceili(zone.bounds.size.x / CELL)
	var rows: int = ceili(zone.bounds.size.y / CELL)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in rows + 1:
		for ix: int in columns + 1:
			var x: float = zone.bounds.position.x + ix * CELL
			var z: float = zone.bounds.position.y + iz * CELL
			var depth: float = zone.surface_height - _track.height_at(x, z)
			if not Geometry2D.is_point_in_polygon(Vector2(x, z), zone.polygon):
				depth = minf(depth, 0.0)
			tool.set_normal(Vector3.UP)
			# Depth travels in UV2 because vertex colours are only 8-bit.
			tool.set_uv2(Vector2(depth, 0))
			tool.add_vertex(Vector3(x, zone.surface_height, z))
	for iz: int in rows:
		for ix: int in columns:
			var x: float = zone.bounds.position.x + (ix + 0.5) * CELL
			var z: float = zone.bounds.position.y + (iz + 0.5) * CELL
			if _track.height_at(x, z) > zone.surface_height + 0.8:
				continue
			var a: int = iz * (columns + 1) + ix
			for corner: int in [a, a + 1, a + columns + 1, a + 1, a + columns + 2, a + columns + 1]:
				tool.add_index(corner)
	var water: MeshInstance3D = MeshInstance3D.new()
	water.mesh = tool.commit()
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _build_scatter() -> void:
	var settings: Dictionary = _track.data["scatter"]
	var clearance: float = settings["road_clearance"]
	var pebble: MeshForge = MeshForge.new()
	pebble.begin(rock_material)
	pebble.boulder(1.0, 5, Vector3(1.0, 0.6, 0.85))
	_scatter(pebble.finish(), int(settings["pebbles"]), 0.0, Vector2(0.08, 0.42), false)

	var shrub: MeshForge = MeshForge.new()
	var leaf: StandardMaterial3D = Materials.paint(Color(0.47, 0.43, 0.2), 0.0, 1.0)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.vertex_color_use_as_albedo = true
	shrub.begin(leaf)
	for blade: int in 34:
		var yaw: float = blade * 2.39996
		var lean: float = 0.25 + 0.85 * fmod(blade * 0.618, 1.0)
		var direction: Vector3 = Vector3(cos(yaw) * sin(lean), cos(lean), sin(yaw) * sin(lean))
		var side: Vector3 = direction.cross(Vector3.UP).normalized() * 0.055
		var reach: float = 0.65 + 0.4 * fmod(blade * 0.37, 1.0)
		shrub.triangle(-side, side, direction * reach)
	_scatter(shrub.finish(), int(settings["shrubs"]), clearance, Vector2(0.6, 1.5), true)


func _scatter(mesh: Mesh, count: int, clearance: float, size: Vector2, prefer_brush: bool) -> void:
	var transforms: Array[Transform3D] = []
	var limit: float = _track.extent() - 14.0
	var attempts: int = count * 6
	while transforms.size() < count and attempts > 0:
		attempts -= 1
		var x: float = _rng.randf_range(-limit, limit)
		var z: float = _rng.randf_range(-limit, limit)
		if clearance > 0.0 and _track.road_weight_at(x, z) > 0.02:
			continue
		if not prefer_brush and _track.road_weight_at(x, z) > 0.6 and _rng.randf() < 0.85:
			continue
		var id: StringName = _track.surface_at(x, z).id
		if id == &"mud" or (id == &"rock" and prefer_brush):
			continue
		if prefer_brush and id != &"foliage" and _rng.randf() < 0.75:
			continue
		var y: float = _track.height_at(x, z)
		if prefer_brush and y < -0.35:
			continue
		var scale_factor: float = lerpf(size.x, size.y, pow(_rng.randf(), 2.0))
		transforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_factor), Vector3(x, y, z)))
	# One multimesh per quadrant keeps frustum culling useful.
	for quadrant: int in 4:
		var members: Array[Transform3D] = transforms.filter(func(t: Transform3D) -> bool:
			return (int(t.origin.x > 0.0) + 2 * int(t.origin.z > 0.0)) == quadrant)
		if members.is_empty():
			continue
		var multi: MultiMesh = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = prefer_brush
		multi.mesh = mesh
		multi.instance_count = members.size()
		for i: int in members.size():
			multi.set_instance_transform(i, members[i])
			if prefer_brush:
				multi.set_instance_color(i, Color.from_hsv(_rng.randf_range(0.09, 0.19), 0.25, _rng.randf_range(0.65, 1.0)))
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if prefer_brush else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


func _build_flags() -> void:
	var settings: Dictionary = _track.data["flags"]
	var spacing: float = settings["spacing"]
	var offset: float = settings["offset"]
	var pole_material: Material = Materials.paint(Color(0.12, 0.12, 0.13), 0.4, 0.5)
	var forge: MeshForge = MeshForge.new()
	forge.begin(pole_material)
	forge.tube(Vector3(0, -0.5, 0), Vector3(0, 4.4, 0), 0.04, 5)
	var pole: ArrayMesh = forge.finish()
	var cloth: ArrayMesh = _flag_mesh(Vector2(0.85, 2.7), 6)
	var along: float = 0.0
	while along < _track.route.length:
		var center: Vector3 = _track.route.position_at(along)
		var heading: Vector3 = _track.route.heading_at(along)
		var right: Vector3 = heading.cross(Vector3.UP)
		var width: float = _track.route.widths[_track.route.index_at(along)] + offset
		for side: float in [-1.0, 1.0]:
			var spot: Vector3 = center + right * side * width
			spot.y = _track.height_at(spot.x, spot.z)
			if spot.y < -0.3 or _track.surface_at(spot.x, spot.z).id == &"rock":
				continue
			var flag: Node3D = Node3D.new()
			flag.transform = Transform3D(Basis.looking_at(heading), spot)
			var pole_instance: MeshInstance3D = MeshInstance3D.new()
			pole_instance.mesh = pole
			flag.add_child(pole_instance)
			var cloth_instance: MeshInstance3D = MeshInstance3D.new()
			cloth_instance.mesh = cloth
			cloth_instance.material_override = flag_material
			cloth_instance.position = Vector3(0, 1.6, 0)
			flag.add_child(cloth_instance)
			add_child(flag)
		along += spacing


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
		var tower_offset: float = 16.0 if is_arch else minf(gate["half_width"], 22.0)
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


func _build_horizon() -> void:
	var material: ShaderMaterial = rock_material.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"strata_scale", 0.16)
	const COUNT: int = 17
	for i: int in COUNT:
		var angle: float = TAU * i / COUNT + _rng.randf_range(-0.12, 0.12)
		var distance: float = _rng.randf_range(330.0, 620.0)
		var radius: float = _rng.randf_range(45.0, 110.0)
		var height: float = _rng.randf_range(55.0, 125.0) * distance / 450.0
		var forge: MeshForge = MeshForge.new()
		forge.begin(material)
		var rings: Array[PackedVector3Array] = []
		const SIDES: int = 30
		# Talus slope, cliff band, cap: drawn bottom to top as horizontal rings.
		for row: Array in [[-10.0, 1.75], [height * 0.35, 1.18], [height * 0.42, 1.0], [height * 0.95, 0.9], [height, 0.8]]:
			var ring: PackedVector3Array = PackedVector3Array()
			for k: int in SIDES:
				var a: float = TAU * k / SIDES
				var wobble: float = 1.0 + 0.16 * sin(a * 3.0 + i) + 0.1 * sin(a * 7.0 + i * 2.0)
				ring.append(Vector3(cos(a) * radius * row[1] * wobble, row[0], sin(a) * radius * row[1] * wobble * 0.75))
			rings.append(ring)
		forge.loft(rings, false)
		var top: PackedVector3Array = rings[rings.size() - 1]
		for k: int in SIDES:
			forge.triangle(Vector3(0, height, 0), top[k], top[(k + 1) % SIDES])
		var mesa: MeshInstance3D = MeshInstance3D.new()
		mesa.mesh = forge.finish()
		mesa.position = Vector3(cos(angle) * distance, 0, sin(angle) * distance)
		mesa.rotation.y = _rng.randf() * TAU
		mesa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesa)
	# Ground beyond the playable square so the horizon never shows a gap.
	var plain: PlaneMesh = PlaneMesh.new()
	plain.size = Vector2(3000, 3000)
	var plain_instance: MeshInstance3D = MeshInstance3D.new()
	plain_instance.mesh = plain
	plain_instance.material_override = Materials.paint(Color(0.58, 0.31, 0.18), 0.0, 1.0)
	plain_instance.position.y = -4.0
	add_child(plain_instance)
