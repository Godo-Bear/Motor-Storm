class_name JunkArt
extends RefCounted
## Three abandoned everyday cars: saloon, pickup and hatchback. junk.gdshader rusts and crumples them.

const MODELS: int = 3
## Height of the design origin above the ground.
const LIFT: float = 0.52
const WHEEL_RADIUS: float = 0.31

static var _meshes: Array[Mesh] = []


static func build(model: int) -> Mesh:
	if _meshes.is_empty():
		for i: int in MODELS:
			_meshes.append(_make(i))
	return _meshes[model]


static func material(config: JunkConfig) -> ShaderMaterial:
	var made: ShaderMaterial = ShaderMaterial.new()
	made.shader = load("res://assets/shaders/junk.gdshader")
	made.set_shader_parameter(&"flat_height", config.flat_height)
	return made


static func _make(model: int) -> Mesh:
	var s: BodyShape = _shape(model)
	var f: CarForge = CarForge.new()
	FallbackVehicleMesh.build_shell(f, s)
	var trim: Color = CarForge.tone(CarForge.Finish.TRIM, Color(0.10, 0.09, 0.08))
	var steel: Color = CarForge.tone(CarForge.Finish.METAL, Color(0.42, 0.38, 0.34))
	var lens: Color = CarForge.tone(CarForge.Finish.METAL, Color(0.75, 0.74, 0.66))
	var red: Color = CarForge.tone(CarForge.Finish.TRIM, Color(0.42, 0.05, 0.04))
	var width: float = BodyShape.line(s.half_width, 0.0)
	f.block(Vector3(0, -0.20, (s.nose + s.tail) * 0.5), Vector3(width * 1.7, 0.14, s.tail - s.nose - 0.3), trim)
	f.block(Vector3(0, -0.06, s.nose - 0.03), Vector3(width * 1.9, 0.13, 0.12), steel, Basis(Vector3.BACK, 0.05), 0.03)
	f.block(Vector3(0, -0.02, s.tail + 0.02), Vector3(width * 1.9, 0.13, 0.12), steel, Basis(Vector3.BACK, -0.03), 0.03)
	f.block(Vector3(0, 0.14, s.nose - 0.01), Vector3(0.72, 0.15, 0.05), trim)
	f.mirrored = true
	f.lamp(Vector3(width - 0.20, 0.15, s.nose - 0.01), Vector3(0, 0, -1), 0.085, lens, steel)
	f.block(Vector3(width - 0.16, 0.20, s.tail + 0.005), Vector3(0.20, 0.13, 0.05), red)
	f.mirrored = false
	# One wheel is missing and the rest have gone soft.
	for axle: int in s.axles.size():
		for side: float in [-1.0, 1.0]:
			if axle == 1 and side < 0.0 and model != 1:
				continue
			_wheel(f, Vector3(side * (width - 0.10), WHEEL_RADIUS - LIFT - 0.03, s.axles[axle]), trim, steel)
	return f.finish()


static func _wheel(f: CarForge, hub: Vector3, rubber: Color, steel: Color) -> void:
	var r: float = WHEEL_RADIUS
	f.lathe(hub, Basis.IDENTITY, PackedVector2Array([Vector2(-0.09, r * 0.6), Vector2(-0.10, r * 0.94), Vector2(0.0, r), Vector2(0.10, r * 0.94), Vector2(0.09, r * 0.6)]), PackedColorArray([rubber]), 12)
	for face: float in [-1.0, 1.0]:
		f.lathe(hub, Basis.IDENTITY, PackedVector2Array([Vector2(0.05 * face, 0.0), Vector2(0.07 * face, r * 0.62)]), PackedColorArray([steel]), 12)


static func _shape(model: int) -> BodyShape:
	var s: BodyShape = BodyShape.new()
	s.nose = -2.02
	s.tail = 2.0
	s.axles = PackedFloat32Array([-1.28, 1.22])
	s.arch_radius = 0.40
	s.arch_center_y = -0.22
	s.flare = 0.02
	s.sill = -0.22
	s.half_width = [Vector2(-2.02, 0.74), Vector2(-1.8, 0.80), Vector2(0.0, 0.83), Vector2(1.8, 0.81), Vector2(2.0, 0.76)]
	s.belt = [Vector2(-2.02, 0.24), Vector2(-1.8, 0.29), Vector2(-0.8, 0.34), Vector2(1.2, 0.36), Vector2(2.0, 0.32)]
	s.deck = [Vector2(-2.02, 0.27), Vector2(-1.8, 0.33), Vector2(-0.8, 0.39), Vector2(1.2, 0.41), Vector2(2.0, 0.36)]
	s.cabin_half = 0.77
	s.roof_half = 0.60
	match model:
		0:
			s.roof = [Vector2(-0.85, 0.36), Vector2(-0.25, 0.80), Vector2(0.2, 0.86), Vector2(0.75, 0.81), Vector2(1.30, 0.38)]
			s.windshield = Vector2(-0.81, -0.28)
			s.rear_glass = Vector2(0.80, 1.25)
			s.pillars = [0.24]
		1:
			s.deck = [Vector2(-2.02, 0.30), Vector2(-1.8, 0.38), Vector2(-0.8, 0.44), Vector2(0.52, 0.43), Vector2(0.62, 0.06), Vector2(2.0, 0.06)]
			s.belt = [Vector2(-2.02, 0.26), Vector2(-1.8, 0.33), Vector2(-0.8, 0.38), Vector2(2.0, 0.38)]
			s.roof = [Vector2(-0.80, 0.40), Vector2(-0.32, 0.88), Vector2(0.0, 0.93), Vector2(0.38, 0.90), Vector2(0.60, 0.40)]
			s.windshield = Vector2(-0.77, -0.34)
			s.rear_glass = Vector2(0.41, 0.58)
			s.pillars = [0.34]
		2:
			s.tail = 1.72
			s.roof = [Vector2(-1.0, 0.36), Vector2(-0.45, 0.84), Vector2(0.1, 0.92), Vector2(1.2, 0.88), Vector2(1.70, 0.38)]
			s.windshield = Vector2(-0.96, -0.48)
			s.rear_glass = Vector2(1.25, 1.65)
			s.pillars = [0.15, 0.95]
	return s
