class_name PropLibrary
extends RefCounted
## Meshes for scenery, by id. A model at assets/props/<id>.glb (or .gltf, .tscn) replaces the
## built-in one everywhere it is used; its origin must sit on the ground.

const MODEL_PATH: String = "res://assets/props/%s.%s"
const MODEL_EXTENSIONS: PackedStringArray = ["glb", "gltf", "tscn"]

var _biome: BiomeConfig
var _rock: ShaderMaterial
var _meshes: Dictionary[StringName, Mesh] = {}


func _init(biome: BiomeConfig, rock_material: ShaderMaterial) -> void:
	_biome = biome
	_rock = rock_material


static func model_path(id: StringName) -> String:
	for extension: String in MODEL_EXTENSIONS:
		var path: String = MODEL_PATH % [id, extension]
		if ResourceLoader.exists(path):
			return path
	return ""


func get_mesh(id: StringName) -> Mesh:
	if not _meshes.has(id):
		var path: String = model_path(id)
		_meshes[id] = merge_scene(load(path) as PackedScene) if path != "" else _build(id)
	return _meshes[id]


## Flattens a model scene into one mesh so it can be instanced thousands of times.
static func merge_scene(scene: PackedScene) -> ArrayMesh:
	var root: Node = scene.instantiate()
	var merged: ArrayMesh = ArrayMesh.new()
	var stack: Array[Dictionary] = [{"node": root, "xform": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var entry: Dictionary = stack.pop_back()
		var node: Node = entry["node"]
		var xform: Transform3D = entry["xform"]
		if node is Node3D:
			xform = xform * (node as Node3D).transform
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance != null and instance.mesh != null:
			for surface: int in instance.mesh.get_surface_count():
				var tool: SurfaceTool = SurfaceTool.new()
				tool.append_from(instance.mesh, surface, xform)
				tool.set_material(instance.get_active_material(surface))
				merged = tool.commit(merged)
		for child: Node in node.get_children():
			stack.append({"node": child, "xform": xform})
	root.free()
	return merged


func _build(id: StringName) -> Mesh:
	var forge: MeshForge = MeshForge.new()
	match id:
		&"pebble":
			forge.begin(_rock)
			forge.boulder(1.0, 5, Vector3(1.0, 0.6, 0.85))
		&"shrub":
			forge.begin(_leaf(Color(0.30, 0.26, 0.12), Color(0.56, 0.50, 0.25), 0.05))
			_tuft(forge, 34, 0.85, Vector2(0.65, 1.05), 0.055)
		&"grass":
			forge.begin(_leaf(_biome.brush_tint.darkened(0.45), _biome.brush_tint.lightened(0.15), 0.12))
			_tuft(forge, 16, 0.5, Vector2(0.5, 1.0), 0.05)
		&"fern":
			forge.begin(_leaf(Color(0.05, 0.13, 0.04), Color(0.20, 0.40, 0.10), 0.1))
			for i: int in 9:
				_frond(forge, Vector3.UP * 0.1, i * 2.39996, 0.75 + 0.35 * fmod(i * 0.618, 1.0), 1.5, 0.3, 4)
		&"pine":
			_pine(forge, 0.0)
		&"snow_pine":
			_pine(forge, 0.95)
		&"jungle_tree":
			_jungle_tree(forge)
		&"palm":
			_palm(forge)
		&"dead_tree":
			_dead_tree(forge)
		&"container":
			_container(forge)
		&"tire_stack":
			_tire_stack(forge)
		&"barrel":
			forge.begin(Materials.paint(Color(0.85, 0.42, 0.06), 0.3, 0.55))
			forge.tube(Vector3.ZERO, Vector3.UP * 0.9, 0.3, 12)
			forge.begin(Materials.paint(Color(0.9, 0.9, 0.86), 0.1, 0.6))
			forge.tube(Vector3.UP * 0.34, Vector3.UP * 0.56, 0.31, 12)
		&"haul_truck":
			_haul_truck(forge)
		&"conveyor":
			_conveyor(forge)
		&"cabin":
			_cabin(forge)
		&"tent":
			_tent(forge)
		_:
			push_error("Unknown prop '%s'" % id)
	return forge.finish()


# --- Plants ---------------------------------------------------------------------------------------

func _leaf(shade: Color, light: Color, sway: float, cover: float = 0.0) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://assets/shaders/foliage.gdshader")
	material.set_shader_parameter(&"shade", shade)
	material.set_shader_parameter(&"light", light)
	material.set_shader_parameter(&"sway", sway)
	material.set_shader_parameter(&"cover", cover)
	return material


func _bark(color: Color) -> StandardMaterial3D:
	return Materials.paint(color, 0.0, 0.95)


func _tuft(forge: MeshForge, blades: int, spread: float, reach: Vector2, width: float) -> void:
	for blade: int in blades:
		var yaw: float = blade * 2.39996
		var lean: float = 0.25 + spread * fmod(blade * 0.618, 1.0)
		var direction: Vector3 = Vector3(cos(yaw) * sin(lean), cos(lean), sin(yaw) * sin(lean))
		var side: Vector3 = direction.cross(Vector3.UP).normalized() * width
		var tip: Vector3 = direction * lerpf(reach.x, reach.y, fmod(blade * 0.37, 1.0))
		forge.leaf_triangle(-side, side, tip, 0.0, 1.0)


## Arched leaf made of quads narrowing to a point.
func _frond(forge: MeshForge, base: Vector3, yaw: float, lift: float, reach: float, width: float, steps: int) -> void:
	var out: Vector3 = Vector3(cos(yaw), 0, sin(yaw))
	var side: Vector3 = out.cross(Vector3.UP)
	var previous: Vector3 = base
	var previous_half: float = width * 0.25
	for k: int in range(1, steps + 1):
		var t: float = float(k) / steps
		var point: Vector3 = base + out * reach * t + Vector3.UP * (lift * t - lift * 1.5 * t * t) * reach * 0.6
		var half: float = width * 0.5 * sin(minf(t * 1.1 + 0.25, 1.0) * PI) if k < steps else 0.01
		var droop: Vector3 = Vector3.DOWN * half * 0.5
		var a: float = float(k - 1) / steps
		forge.leaf_quad(previous, previous + side * previous_half + Vector3.DOWN * previous_half * 0.5, point + side * half + droop, point, 0.4 + a * 0.6, 0.4 + t * 0.6)
		forge.leaf_quad(previous - side * previous_half + Vector3.DOWN * previous_half * 0.5, previous, point, point - side * half + droop, 0.4 + a * 0.6, 0.4 + t * 0.6)
		previous = point
		previous_half = half


func _pine(forge: MeshForge, cover: float) -> void:
	forge.begin(_bark(Color(0.21, 0.14, 0.10)))
	forge.tube(Vector3(0, -0.6, 0), Vector3(0, 5.4, 0), 0.2, 6, 0.05)
	forge.begin(_leaf(Color(0.035, 0.085, 0.05), Color(0.13, 0.25, 0.11), 0.04, cover))
	const TIERS: int = 6
	const SIDES: int = 9
	for tier: int in TIERS:
		var t: float = float(tier) / (TIERS - 1)
		var bottom: float = lerpf(0.9, 5.2, t)
		var top: Vector3 = Vector3(0, bottom + lerpf(1.7, 1.25, t), 0)
		var radius: float = lerpf(1.55, 0.42, pow(t, 0.85))
		var ring: PackedVector3Array = PackedVector3Array()
		for k: int in SIDES * 2:
			var angle: float = TAU * k / (SIDES * 2) + tier * 0.7
			# Alternating long and short points read as branches.
			var branch: float = radius * (1.0 + 0.12 * sin(k * 2.3 + tier)) if k % 2 == 0 else radius * 0.62
			ring.append(Vector3(cos(angle) * branch, bottom + (0.0 if k % 2 == 0 else 0.22), sin(angle) * branch))
		for k: int in ring.size():
			forge.leaf_triangle(ring[(k + 1) % ring.size()], ring[k], top, 0.15 + 0.35 * t, 0.65 + 0.35 * t)
			forge.leaf_triangle(ring[k], ring[(k + 1) % ring.size()], Vector3(0, bottom + 0.35, 0), 0.0, 0.0)


func _jungle_tree(forge: MeshForge) -> void:
	forge.begin(_bark(Color(0.29, 0.22, 0.16)))
	var bend: Vector3 = Vector3(0.5, 0, 0.25)
	forge.tube(Vector3(0, -0.8, 0), Vector3(0.1, 3.4, 0), 0.42, 7, 0.26)
	forge.tube(Vector3(0.1, 3.4, 0), Vector3(0, 7.2, 0) + bend, 0.26, 7, 0.17)
	for k: int in 4:
		var yaw: float = k * PI * 0.5 + 0.4
		var out: Vector3 = Vector3(cos(yaw), 0, sin(yaw))
		forge.tube(out * 1.05 + Vector3.DOWN * 0.5, Vector3.UP * 1.5 + out * 0.15, 0.13, 5, 0.06)
		forge.tube(Vector3(0, 5.0 + k * 0.5, 0) + bend * 0.6, Vector3(0, 7.0 + k * 0.4, 0) + bend + out * 2.1, 0.11, 5, 0.05)
	forge.begin(_leaf(Color(0.03, 0.10, 0.03), Color(0.17, 0.35, 0.08), 0.06))
	for blob: Array in [[Vector3(0.5, 8.4, 0.2), 2.2, 3], [Vector3(2.2, 7.3, 0.9), 1.7, 5], [Vector3(-1.4, 7.6, 1.3), 1.6, 8], [Vector3(0.3, 7.2, -1.9), 1.75, 12]]:
		forge.leaf_blob(blob[0], blob[1], blob[2], Vector3(1.0, 0.55, 1.0))
	for k: int in 8:
		_frond(forge, Vector3(0, 7.6, 0) + bend, k * 0.9, 0.5, 2.9, 0.9, 3)


func _palm(forge: MeshForge) -> void:
	forge.begin(_bark(Color(0.42, 0.31, 0.20)))
	var points: PackedVector3Array = PackedVector3Array()
	for k: int in 7:
		var t: float = k / 6.0
		points.append(Vector3(1.1 * t * t, t * 6.4 - 0.4, 0.2 * t))
	for k: int in 6:
		forge.tube(points[k], points[k + 1], lerpf(0.24, 0.14, k / 6.0), 7, lerpf(0.2, 0.12, k / 6.0))
	forge.begin(_leaf(Color(0.10, 0.17, 0.05), Color(0.37, 0.45, 0.14), 0.12))
	for k: int in 15:
		_frond(forge, points[6], k * 2.39996, 0.35 + 0.75 * fmod(k * 0.618, 1.0), 2.7 + 0.5 * fmod(k * 0.37, 1.0), 0.75, 5)


func _dead_tree(forge: MeshForge) -> void:
	forge.begin(_bark(Color(0.50, 0.41, 0.33)))
	forge.tube(Vector3(0, -0.5, 0), Vector3(0.25, 2.2, 0.1), 0.17, 6, 0.1)
	for branch: Array in [[Vector3(0.12, 1.1, 0.05), Vector3(1.2, 2.3, 0.5)], [Vector3(0.25, 2.2, 0.1), Vector3(-0.7, 3.6, 0.3)], [Vector3(0.25, 2.2, 0.1), Vector3(0.8, 3.9, -0.5)], [Vector3(0.18, 1.6, 0.08), Vector3(-0.5, 2.5, -0.9)]]:
		forge.tube(branch[0], branch[1], 0.08, 5, 0.02)


# --- Built things ---------------------------------------------------------------------------------

func _container(forge: MeshForge) -> void:
	forge.begin(Materials.paint(Color(0.55, 0.17, 0.09), 0.35, 0.6))
	forge.box(Vector3(0, 1.3, 0), Vector3(2.4, 2.5, 6.0))
	for side: float in [-1.0, 1.0]:
		for k: int in 15:
			forge.box(Vector3(side * 1.22, 1.3, -2.8 + k * 0.4), Vector3(0.08, 2.2, 0.2))
	forge.begin(Materials.paint(Color(0.30, 0.10, 0.06), 0.4, 0.6))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			forge.box(Vector3(x * 1.18, 1.3, z * 2.96), Vector3(0.16, 2.64, 0.16))
	for z: float in [-1.0, 1.0]:
		forge.box(Vector3(0, 0.08, z * 2.98), Vector3(2.44, 0.18, 0.14))
		forge.box(Vector3(0, 2.54, z * 2.98), Vector3(2.44, 0.18, 0.14))


func _tire_stack(forge: MeshForge) -> void:
	forge.begin(Materials.paint(Color(0.05, 0.05, 0.055), 0.0, 0.9))
	for spot: Vector2 in [Vector2(-0.75, 0), Vector2(0.75, 0), Vector2(0, 0.95)]:
		for k: int in 4:
			var y: float = 0.02 + k * 0.3
			forge.tube(Vector3(spot.x, y, spot.y), Vector3(spot.x, y + 0.13, spot.y), 0.5, 12, 0.58)
			forge.tube(Vector3(spot.x, y + 0.13, spot.y), Vector3(spot.x, y + 0.27, spot.y), 0.58, 12, 0.5)


func _haul_truck(forge: MeshForge) -> void:
	var yellow: StandardMaterial3D = Materials.paint(Color(0.93, 0.60, 0.06), 0.2, 0.5)
	forge.begin(yellow)
	# Dump body, canopy lip, bonnet and cab.
	forge.loft([
		MeshForge.section(-5.6, 2.9, 3.0, 5.4, 5.8), MeshForge.section(-2.2, 2.9, 3.0, 5.0, 5.8),
		MeshForge.section(-1.9, 2.7, 3.2, 2.6, 6.0), MeshForge.section(4.9, 2.7, 3.2, 3.6, 6.2)])
	forge.box(Vector3(0, 2.7, -4.2), Vector3(4.6, 2.0, 2.4))
	forge.box(Vector3(-1.3, 4.4, -3.6), Vector3(1.9, 1.7, 1.8))
	forge.begin(Materials.paint(Color(0.10, 0.10, 0.11), 0.4, 0.6))
	forge.box(Vector3(0, 1.9, 0.4), Vector3(2.4, 0.9, 9.6))
	forge.box(Vector3(0, 2.6, -5.42), Vector3(3.2, 1.4, 0.1))
	forge.box(Vector3(-1.3, 4.6, -4.52), Vector3(1.6, 0.9, 0.1))
	for z: float in [-3.4, 2.9]:
		for x: float in [-2.6, 2.6]:
			forge.tube(Vector3(x - 0.75, 1.55, z), Vector3(x + 0.75, 1.55, z), 1.55, 16)
	forge.begin(yellow)
	for z: float in [-3.4, 2.9]:
		forge.tube(Vector3(-3.42, 1.55, z), Vector3(3.42, 1.55, z), 0.7, 12)


func _conveyor(forge: MeshForge) -> void:
	forge.begin(Materials.paint(Color(0.42, 0.40, 0.38), 0.6, 0.55))
	for x: float in [-1.0, 1.0]:
		forge.tube(Vector3(x, 0.6, 12), Vector3(x, 11, -12), 0.14, 6)
		forge.tube(Vector3(x, 2.0, 12), Vector3(x, 12.4, -12), 0.10, 6)
		for k: int in 9:
			var t: float = k / 8.0
			var foot: Vector3 = Vector3(x, lerpf(0.6, 11, t), lerpf(12, -12, t))
			forge.tube(foot, foot + Vector3(0, 1.4, 0 if k == 8 else -3.0), 0.07, 5)
		for leg: float in [-10.5, -2.0]:
			forge.tube(Vector3(x * 2.0, -1, leg), Vector3(x, 11 * (12 - leg) / 24.0, leg), 0.16, 6)
	forge.begin(Materials.paint(Color(0.13, 0.12, 0.12), 0.0, 0.9))
	forge.box(Vector3(0, 6.2, 0), Vector3(1.7, 0.16, 26.2), Basis(Vector3.RIGHT, atan2(10.4, 24.0)))
	forge.begin(Materials.paint(Color(0.93, 0.60, 0.06), 0.2, 0.5))
	forge.box(Vector3(0, 12.0, -12.6), Vector3(2.8, 2.4, 2.4))


func _cabin(forge: MeshForge) -> void:
	forge.begin(Materials.paint(Color(0.50, 0.10, 0.07), 0.0, 0.85))
	forge.box(Vector3(0, 1.4, 0), Vector3(5.0, 3.2, 6.4))
	forge.begin(Materials.paint(Color(0.92, 0.90, 0.85), 0.0, 0.8))
	for x: float in [-2.5, 2.5]:
		for z: float in [-3.2, 3.2]:
			forge.box(Vector3(x, 1.4, z), Vector3(0.22, 3.22, 0.22))
	for z: float in [-1.6, 1.6]:
		forge.box(Vector3(2.52, 1.7, z), Vector3(0.06, 1.2, 1.0))
		forge.box(Vector3(-2.52, 1.7, z), Vector3(0.06, 1.2, 1.0))
	forge.begin(Materials.glow(Color(1.0, 0.74, 0.36), 1.6))
	for z: float in [-1.6, 1.6]:
		forge.box(Vector3(2.55, 1.7, z), Vector3(0.05, 0.95, 0.75))
		forge.box(Vector3(-2.55, 1.7, z), Vector3(0.05, 0.95, 0.75))
	var roof: Color = Color(0.93, 0.95, 0.98) if _biome.weather == BiomeConfig.Weather.SNOW else Color(0.15, 0.15, 0.16)
	forge.begin(Materials.paint(roof, 0.0, 0.8))
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(side * 1.45, 3.95, 0), Vector3(3.6, 0.22, 7.2), Basis(Vector3.BACK, -side * 0.66))
	forge.begin(Materials.paint(Color(0.45, 0.10, 0.07), 0.0, 0.85))
	for z: float in [-3.1, 3.1]:
		forge.prism(PackedVector3Array([Vector3(-2.4, 3.0, z), Vector3(0, 4.85, z), Vector3(2.4, 3.0, z)]), 0.1)


func _tent(forge: MeshForge) -> void:
	var cream: StandardMaterial3D = Materials.paint(Color(0.92, 0.86, 0.74), 0.0, 0.95)
	cream.cull_mode = BaseMaterial3D.CULL_DISABLED
	forge.begin(cream)
	var peak: Vector3 = Vector3(0, 3.6, 0)
	const SIDES: int = 8
	for k: int in SIDES:
		var a: float = TAU * k / SIDES
		var b: float = TAU * (k + 1) / SIDES
		var ea: Vector3 = Vector3(cos(a) * 2.6, 1.7, sin(a) * 2.6)
		var eb: Vector3 = Vector3(cos(b) * 2.6, 1.7, sin(b) * 2.6)
		forge.triangle(peak, ea, eb)
		if k != 0:
			forge.quad(ea, ea * Vector3(1.05, 0, 1.05), eb * Vector3(1.05, 0, 1.05), eb)
	forge.begin(Materials.paint(Color(0.70, 0.16, 0.10), 0.0, 0.9))
	for k: int in SIDES:
		var a: float = TAU * k / SIDES
		var b: float = TAU * (k + 1) / SIDES
		forge.tube(Vector3(cos(a) * 2.63, 1.68, sin(a) * 2.63), Vector3(cos(b) * 2.63, 1.68, sin(b) * 2.63), 0.07, 4)
	forge.tube(peak, peak + Vector3.UP * 0.7, 0.04, 5)
