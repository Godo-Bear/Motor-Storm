class_name FallbackVehicleMesh
extends RefCounted
## Built-in car art: four sculpted bodies on the same running gear (the rest is in ClassArt), used for any node a custom model
## does not provide. Meshes are built once per body and shared; paint lives in the material.

const BODIES: Array[StringName] = [&"bike", &"atv", &"baja", &"buggy", &"rally", &"truck", &"mudplugger", &"monster", &"bigrig"]
## Bodies whose driver can be seen from outside.
const OPEN_BODIES: Array[StringName] = [&"buggy", &"mudplugger"]
const CHASSIS: StringName = &"ChassisMesh"

const TRIM: Color = Color(0.055, 0.058, 0.065, 0.8)
const CARBON: Color = Color(0.12, 0.125, 0.135, 0.8)
const RUBBER: Color = Color(0.05, 0.048, 0.046, 0.8)
const STEEL: Color = Color(0.55, 0.56, 0.58, 0.4)
const DARK_STEEL: Color = Color(0.24, 0.25, 0.27, 0.4)
const HEADLAMP: Color = Color(1.0, 0.95, 0.82, 0.2)
const TAILLAMP: Color = Color(1.0, 0.08, 0.05, 0.2)
const AMBER: Color = Color(1.0, 0.5, 0.06, 0.2)
const LIVERY: Color = Color(0, 0, 0, 1.0)
const ACCENT: Color = Color(0, 0, 0, 0.9)
const PLAIN: Color = Color(0, 0, 0, 0.6)
const GLASS: Color = Color(0, 0, 0, 0.5)

static var _bodies: Dictionary[StringName, Dictionary] = {}
static var _wheels: Dictionary[Vector3, ArrayMesh] = {}
static var _shader: Shader


## The car's single material. Wheels need their own copy because they spin under the dust.
static func build_material(config: VehicleConfig, for_wheel: bool) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://assets/shaders/car.gdshader")
	var shape: BodyShape = shape_of(config.body)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter(&"paint", config.paint_color)
	material.set_shader_parameter(&"accent", config.accent_color)
	material.set_shader_parameter(&"is_wheel", for_wheel)
	material.set_shader_parameter(&"art_scale", 1.0 if for_wheel else config.art_scale)
	material.set_shader_parameter(&"livery", shape.livery)
	material.set_shader_parameter(&"door", shape.door)
	material.set_shader_parameter(&"roundel", shape.roundel)
	return material


## Returns {"ChassisMesh": Mesh, "Part_*": Mesh...}; parts are the pieces that tear off in crashes.
## With `whole`, everything is one mesh: cheaper for cars seen from a distance.
static func build_chassis(config: VehicleConfig, whole: bool = false) -> Dictionary[StringName, Mesh]:
	var body: StringName = config.body if BODIES.has(config.body) else &"buggy"
	var key: StringName = StringName("%s%s" % [body, "_whole" if whole else ""])
	if not _bodies.has(key):
		var forges: Dictionary[StringName, CarForge] = {}
		match body:
			&"rally": _build_rally(forges, config)
			&"truck": _build_truck(forges, config)
			&"baja": _build_baja(forges, config)
			&"buggy": _build_buggy(forges, config)
			_: ClassArt.build(body, forges, config)
		if whole:
			for part: StringName in forges.keys():
				# Rider, nose and wing still fly off; the rest is welded on.
				if not part in [CHASSIS, &"Part_Rider", &"Part_Bumper_F", &"Part_Spoiler"]:
					forges[CHASSIS].absorb(forges[part])
					forges.erase(part)
		var built: Dictionary[StringName, Mesh] = {}
		for part: StringName in forges:
			built[part] = forges[part].finish()
		_bodies[key] = built
	var result: Dictionary[StringName, Mesh] = {}
	result.assign(_bodies[key])
	return result


## Race numbers for both flanks, or null when the body has no number disc.
static func build_number(config: VehicleConfig) -> ArrayMesh:
	var shape: BodyShape = shape_of(config.body)
	if shape.roundel.z <= 0.0:
		return null
	var forge: CarForge = CarForge.new()
	var z: float = shape.roundel.x
	var y: float = shape.roundel.y
	for side: float in [-1.0, 1.0]:
		var x: float = shape.flank_x(z, y) + 0.008
		var lean: float = shape.flank_x(z, y + 0.1) - shape.flank_x(z, y - 0.1)
		var outward: Vector3 = Vector3(side, -lean * 5.0, 0).normalized()
		var reading: Vector3 = Vector3(0, 0, -side)
		forge.lettering(str(config.race_number), Vector3(x * side, y, z), Basis(reading, outward.cross(reading), outward), shape.roundel.z * 1.25, CarForge.tone(CarForge.Finish.TRIM, Color(0.03, 0.03, 0.035)))
	return null if forge.is_empty() else forge.finish()


static func shape_of(body: StringName) -> BodyShape:
	if ClassArt.draws(body):
		return ClassArt.shape_of(body)
	var s: BodyShape = BodyShape.new()
	match body:
		&"rally":
			s.belt = [Vector2(-2.05, 0.20), Vector2(-1.75, 0.34), Vector2(-0.7, 0.44), Vector2(0.9, 0.49), Vector2(1.98, 0.44)]
			s.deck = [Vector2(-2.05, 0.24), Vector2(-1.75, 0.38), Vector2(-0.7, 0.50), Vector2(0.9, 0.52), Vector2(1.98, 0.48)]
			s.half_width = [Vector2(-2.05, 0.66), Vector2(-1.85, 0.79), Vector2(-1.3, 0.87), Vector2(0.0, 0.86), Vector2(1.4, 0.88), Vector2(1.98, 0.78)]
			s.flare = 0.15
			s.roof = [Vector2(-0.86, 0.46), Vector2(-0.10, 0.96), Vector2(0.35, 1.02), Vector2(1.05, 0.97), Vector2(1.82, 0.46)]
			s.cabin_half = 0.80
			s.roof_half = 0.60
			s.windshield = Vector2(-0.82, -0.12)
			s.rear_glass = Vector2(1.10, 1.76)
			s.pillars = [0.32, 1.0]
			s.door = Vector4(-0.68, 0.38, -0.18, 0.41)
			s.roundel = Vector3(-0.16, 0.13, 0.21)
			s.livery = 0
		&"truck":
			s.nose = -2.08
			s.tail = 2.02
			s.belt = [Vector2(-2.08, 0.34), Vector2(-1.85, 0.46), Vector2(-0.6, 0.52), Vector2(2.02, 0.53)]
			s.deck = [Vector2(-2.08, 0.38), Vector2(-1.85, 0.52), Vector2(-0.6, 0.60), Vector2(0.62, 0.58), Vector2(0.74, 0.30), Vector2(2.02, 0.30)]
			s.half_width = [Vector2(-2.08, 0.74), Vector2(-1.9, 0.83), Vector2(-1.3, 0.88), Vector2(1.6, 0.88), Vector2(2.02, 0.85)]
			s.sill = -0.16
			s.arch_radius = 0.66
			s.flare = 0.16
			s.roof = [Vector2(-0.72, 0.55), Vector2(-0.22, 1.08), Vector2(0.1, 1.13), Vector2(0.46, 1.10), Vector2(0.72, 0.55)]
			s.cabin_half = 0.81
			s.roof_half = 0.66
			s.windshield = Vector2(-0.69, -0.24)
			s.rear_glass = Vector2(0.49, 0.70)
			s.pillars = [0.44]
			s.door = Vector4(-0.58, 0.56, -0.12, 0.48)
			s.roundel = Vector3(-0.02, 0.18, 0.21)
			s.livery = 1
		&"baja":
			s.nose = -1.95
			s.tail = 1.55
			s.belt = [Vector2(-1.95, 0.10), Vector2(-1.75, 0.22), Vector2(-0.8, 0.44), Vector2(0.4, 0.49), Vector2(1.2, 0.47), Vector2(1.55, 0.42)]
			s.deck = [Vector2(-1.95, 0.13), Vector2(-1.75, 0.26), Vector2(-0.8, 0.52), Vector2(0.6, 0.55), Vector2(1.2, 0.52), Vector2(1.55, 0.47)]
			s.half_width = [Vector2(-1.95, 0.60), Vector2(-1.7, 0.70), Vector2(-1.1, 0.76), Vector2(0.0, 0.77), Vector2(0.9, 0.78), Vector2(1.55, 0.70)]
			s.shoulder = 0.05
			s.arch_radius = 0.63
			s.flare = 0.23
			s.flare_reach = 0.13
			s.roof = [Vector2(-0.74, 0.50), Vector2(-0.10, 0.96), Vector2(0.18, 1.02), Vector2(0.50, 0.98), Vector2(1.30, 0.52)]
			s.cabin_half = 0.70
			s.roof_half = 0.52
			s.windshield = Vector2(-0.71, -0.13)
			s.rear_glass = Vector2(0.56, 1.22)
			s.pillars = [0.30]
			s.door = Vector4(-0.56, 0.42, -0.18, 0.40)
			s.roundel = Vector3(-0.06, 0.11, 0.19)
			s.livery = 2
		_:
			s.nose = -2.02
			s.tail = 1.66
			s.belt = [Vector2(-2.02, -0.02), Vector2(-1.6, 0.10), Vector2(-0.8, 0.26), Vector2(-0.3, 0.40), Vector2(0.15, 0.22), Vector2(0.7, 0.36), Vector2(1.66, 0.30)]
			s.deck = [Vector2(-2.02, 0.04), Vector2(-1.6, 0.22), Vector2(-0.8, 0.44), Vector2(-0.32, 0.54), Vector2(-0.22, 0.20), Vector2(0.62, 0.20), Vector2(0.72, 0.52), Vector2(1.66, 0.36)]
			s.half_width = [Vector2(-2.02, 0.24), Vector2(-1.6, 0.36), Vector2(-0.85, 0.50), Vector2(-0.35, 0.72), Vector2(0.1, 0.83), Vector2(0.7, 0.80), Vector2(1.0, 0.62), Vector2(1.66, 0.42)]
			s.axles = []
			s.shoulder = 0.08
			s.roundel = Vector3(0.16, 0.0, 0.16)
			s.livery = 0
	return s


static func build_shell(forge: CarForge, s: BodyShape) -> void:
	forge.mirrored = true
	var rings: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	for z: float in s.stations():
		var ring: PackedVector3Array = s.section(z)
		rings.append(ring)
		var tones: PackedColorArray = PackedColorArray()
		tones.resize(ring.size())
		tones.fill(LIVERY)
		colors.append(tones)
	forge.skin(rings, colors, 0.0)
	forge.cap(rings[0], LIVERY, Vector3(0, 0, s.nose + 1.0))
	forge.cap(rings[rings.size() - 1], LIVERY, Vector3(0, 0, s.tail - 1.0))
	if not s.roof.is_empty():
		rings = []
		colors = []
		for z: float in s.cabin_stations():
			rings.append(s.cabin_section(z))
			colors.append(s.cabin_colors(z))
		forge.skin(rings, colors, 0.2)
	forge.mirrored = false


# --- Rally: hot hatch with a big wing and lamp pod --------------------------------------------------

static func _build_rally(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var s: BodyShape = shape_of(&"rally")
	var f: CarForge = _start(forges, CHASSIS)
	build_shell(f, s)
	_build_underbody(f, 0.62, -1.85, 1.8, 0.30)
	f.mirrored = true
	# Slim lamps wrapping round the corners, grille, bonnet vents, skirts, mirrors and mudflaps.
	f.block(Vector3(0.50, 0.17, -2.03), Vector3(0.30, 0.10, 0.10), TRIM, Basis(Vector3.UP, -0.22))
	f.lamp(Vector3(0.58, 0.17, -2.06), Vector3(0.18, 0.05, -1), 0.045, HEADLAMP, STEEL)
	f.lamp(Vector3(0.45, 0.17, -2.08), Vector3(0.1, 0.05, -1), 0.045, HEADLAMP, STEEL)
	f.block(Vector3(0.27, 0.42, -1.25), Vector3(0.20, 0.025, 0.34), TRIM, Basis(Vector3.RIGHT, 0.09), 0.01)
	f.block(Vector3(0.90, -0.22, -0.02), Vector3(0.10, 0.09, 1.40), TRIM, Basis.IDENTITY, 0.03)
	f.block(Vector3(0.92, 0.56, -0.52), Vector3(0.17, 0.11, 0.10), ACCENT, Basis(Vector3.UP, 0.15), 0.035)
	f.block(Vector3(0.81, 0.52, -0.52), Vector3(0.12, 0.03, 0.05), TRIM)
	f.block(Vector3(0.93, -0.25, 2.02), Vector3(0.28, 0.36, 0.02), ACCENT, Basis.IDENTITY, 0.008)
	f.block(Vector3(0.93, -0.25, -0.74), Vector3(0.26, 0.30, 0.02), ACCENT, Basis.IDENTITY, 0.008)
	f.block(Vector3(0.64, 0.33, 1.97), Vector3(0.24, 0.10, 0.06), TAILLAMP, Basis(Vector3.UP, 0.25), 0.02)
	f.mirrored = false
	f.block(Vector3(0, 0.07, -2.05), Vector3(0.86, 0.10, 0.05), TRIM)
	f.block(Vector3(0, 0.12, 1.99), Vector3(0.52, 0.13, 0.02), Color(0.9, 0.9, 0.86, 0.8), Basis.IDENTITY, 0.005)
	f.block(Vector3(0, 1.06, 0.12), Vector3(0.40, 0.09, 0.42), PLAIN, Basis(Vector3.RIGHT, 0.10), 0.035)
	f.block(Vector3(0, 1.065, -0.095), Vector3(0.32, 0.055, 0.02), TRIM, Basis(Vector3.RIGHT, 0.10), 0.005)
	f.pipe(PackedVector3Array([Vector3(-0.35, 0.99, 0.9), Vector3(-0.36, 1.45, 1.12)]), 0.007, TRIM, 5)
	_build_exhausts(f, config, 1.7)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.block(Vector3(0, -0.13, -2.06), Vector3(1.36, 0.24, 0.22), LIVERY, Basis.IDENTITY, 0.06)
	bumper.block(Vector3(0, -0.12, -2.16), Vector3(0.72, 0.13, 0.05), TRIM)
	bumper.block(Vector3(0, -0.27, -2.12), Vector3(1.50, 0.035, 0.34), ACCENT, Basis.IDENTITY, 0.012)
	bumper.mirrored = true
	bumper.lamp(Vector3(0.52, -0.12, -2.17), Vector3(0.05, 0.02, -1), 0.065, AMBER, TRIM)
	bumper.mirrored = false

	var pod: CarForge = _start(forges, &"Part_Roof")
	pod.block(Vector3(0, 0.34, -1.96), Vector3(1.0, 0.22, 0.14), PLAIN, Basis(Vector3.RIGHT, 0.12), 0.05)
	for i: int in 4:
		pod.lamp(Vector3(-0.36 + i * 0.24, 0.355, -2.05), Vector3(0, 0.05, -1), 0.098, HEADLAMP, STEEL)

	_build_wing(_start(forges, &"Part_Spoiler"), Vector3(0, 1.12, 1.62), 1.56, 0.36, Vector3(0.50, 0.86, 1.28))
	var rear: CarForge = _start(forges, &"Part_Bumper_R")
	rear.block(Vector3(0, -0.10, 1.96), Vector3(1.48, 0.24, 0.20), LIVERY, Basis.IDENTITY, 0.06)
	for i: int in 5:
		rear.block(Vector3(-0.36 + i * 0.18, -0.25, 1.95), Vector3(0.02, 0.12, 0.26), TRIM, Basis.IDENTITY, 0.004)


# --- Truck: long-travel race pickup with an open bed ------------------------------------------------

static func _build_truck(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var s: BodyShape = shape_of(&"truck")
	var f: CarForge = _start(forges, CHASSIS)
	build_shell(f, s)
	_build_underbody(f, 0.62, -1.9, 1.9, 0.22)
	f.mirrored = true
	f.block(Vector3(0.60, 0.27, -2.06), Vector3(0.30, 0.15, 0.09), TRIM, Basis(Vector3.UP, -0.15), 0.025)
	f.lamp(Vector3(0.60, 0.27, -2.11), Vector3(0.1, 0, -1), 0.062, HEADLAMP, STEEL)
	f.block(Vector3(0.75, 0.27, -2.03), Vector3(0.06, 0.12, 0.07), AMBER, Basis(Vector3.UP, -0.5), 0.015)
	f.block(Vector3(0.93, 0.66, -0.42), Vector3(0.18, 0.15, 0.10), PLAIN, Basis(Vector3.UP, 0.15), 0.035)
	f.block(Vector3(0.83, 0.60, -0.42), Vector3(0.12, 0.03, 0.05), TRIM)
	f.block(Vector3(0.36, 0.585, -1.25), Vector3(0.18, 0.03, 0.42), TRIM, Basis(Vector3.RIGHT, 0.055), 0.01)
	f.block(Vector3(0.76, 0.32, 2.01), Vector3(0.11, 0.26, 0.05), TAILLAMP, Basis.IDENTITY, 0.02)
	# Bed cage and jacks.
	f.pipe(PackedVector3Array([Vector3(0.62, 0.30, 0.86), Vector3(0.60, 0.98, 0.84), Vector3(0.62, 0.56, 1.72), Vector3(0.64, 0.30, 1.92)]), 0.035, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.61, 0.34, 1.42), Vector3(0.60, 0.94, 0.90)]), 0.028, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.0, 0.98, 0.84), Vector3(0.60, 0.98, 0.84)]), 0.035, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.0, 0.56, 1.72), Vector3(0.62, 0.56, 1.72)]), 0.03, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.93, -0.18, -0.62), Vector3(1.0, -0.15, -0.5), Vector3(1.0, -0.15, 0.5), Vector3(0.93, -0.18, 0.62)]), 0.04, DARK_STEEL)
	f.mirrored = false
	f.block(Vector3(0, 0.26, -2.09), Vector3(0.82, 0.19, 0.05), TRIM)
	for i: int in 3:
		f.block(Vector3(0, 0.205 + i * 0.055, -2.12), Vector3(0.78, 0.016, 0.02), STEEL, Basis.IDENTITY, 0.004)
	f.block(Vector3(0, 0.35, 2.03), Vector3(0.9, 0.16, 0.02), ACCENT, Basis.IDENTITY, 0.006)
	# Two spares lashed in the bed.
	for i: int in 2:
		var spare: Vector3 = Vector3(-0.30 + i * 0.60, 0.42 + i * 0.04, 1.28)
		var tilt: Basis = Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.BACK, PI * 0.5)
		f.lathe(spare, tilt, PackedVector2Array([Vector2(-0.13, 0.20), Vector2(-0.15, 0.30), Vector2(-0.10, 0.40), Vector2(0.10, 0.40), Vector2(0.15, 0.30), Vector2(0.13, 0.20)]), PackedColorArray([RUBBER]), 18)
		f.lathe(spare, tilt, PackedVector2Array([Vector2(0.12, 0.0), Vector2(0.10, 0.10), Vector2(0.13, 0.21)]), PackedColorArray([ACCENT, STEEL]), 18)
	_build_exhausts(f, config, 1.75)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.block(Vector3(0, -0.06, -2.12), Vector3(1.50, 0.20, 0.16), DARK_STEEL, Basis.IDENTITY, 0.05)
	bumper.block(Vector3(0, -0.24, -2.02), Vector3(0.95, 0.03, 0.42), STEEL, Basis(Vector3.RIGHT, 0.55), 0.008)
	bumper.pipe(PackedVector3Array([Vector3(-0.44, 0.0, -2.20), Vector3(-0.38, 0.40, -2.18), Vector3(0.38, 0.40, -2.18), Vector3(0.44, 0.0, -2.20)]), 0.032, STEEL)
	bumper.mirrored = true
	bumper.lamp(Vector3(0.24, 0.10, -2.21), Vector3(0, 0.05, -1), 0.075, HEADLAMP, TRIM)
	bumper.block(Vector3(0.52, -0.05, -2.21), Vector3(0.07, 0.12, 0.05), AMBER)
	bumper.mirrored = false

	var bar: CarForge = _start(forges, &"Part_Roof")
	bar.block(Vector3(0, 1.20, -0.02), Vector3(1.12, 0.10, 0.12), TRIM, Basis.IDENTITY, 0.03)
	for i: int in 5:
		bar.lamp(Vector3(-0.44 + i * 0.22, 1.21, -0.10), Vector3(0, 0, -1), 0.078, HEADLAMP, STEEL)

	var tail: CarForge = _start(forges, &"Part_Bumper_R")
	tail.pipe(PackedVector3Array([Vector3(-0.72, -0.05, 1.92), Vector3(-0.62, -0.05, 2.12), Vector3(0.62, -0.05, 2.12), Vector3(0.72, -0.05, 1.92)]), 0.045, DARK_STEEL)
	tail.mirrored = true
	tail.block(Vector3(0.93, -0.22, 2.06), Vector3(0.30, 0.42, 0.02), TRIM, Basis.IDENTITY, 0.008)


# --- Baja: rounded coupe on tall arches with the engine hanging out ----------------------------------

static func _build_baja(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var s: BodyShape = shape_of(&"baja")
	var f: CarForge = _start(forges, CHASSIS)
	build_shell(f, s)
	_build_underbody(f, 0.55, -1.7, 1.5, 0.24)
	f.mirrored = true
	f.block(Vector3(0.40, 0.09, -1.95), Vector3(0.34, 0.10, 0.06), TRIM, Basis(Vector3.UP, -0.12), 0.02)
	for i: int in 3:
		f.block(Vector3(0.30 + i * 0.10, 0.09, -1.985 + i * 0.012), Vector3(0.075, 0.05, 0.03), HEADLAMP, Basis(Vector3.UP, -0.12), 0.01)
	f.block(Vector3(0.22, 0.42, -1.14), Vector3(0.20, 0.03, 0.30), TRIM, Basis(Vector3.RIGHT, 0.26), 0.01)
	f.block(Vector3(0.80, 0.60, -0.40), Vector3(0.13, 0.11, 0.08), TRIM, Basis(Vector3.UP, 0.2), 0.035)
	f.pipe(PackedVector3Array([Vector3(0.66, 0.50, -0.42), Vector3(0.80, 0.58, -0.40)]), 0.014, STEEL, 6)
	f.pipe(PackedVector3Array([Vector3(0.80, -0.20, -0.68), Vector3(0.93, -0.16, -0.5), Vector3(0.93, -0.16, 0.5), Vector3(0.80, -0.20, 0.68)]), 0.04, STEEL)
	f.lamp(Vector3(0.50, 0.26, 1.60), Vector3(0.2, 0.1, 1), 0.065, TAILLAMP, STEEL)
	# Rear cage around the engine.
	f.pipe(PackedVector3Array([Vector3(0.48, 0.42, 1.15), Vector3(0.52, 0.52, 1.75), Vector3(0.50, 0.10, 2.02), Vector3(0.42, -0.18, 1.6)]), 0.034, STEEL)
	f.mirrored = false
	f.pipe(PackedVector3Array([Vector3(-0.52, 0.52, 1.75), Vector3(0.52, 0.52, 1.75)]), 0.03, STEEL)
	f.pipe(PackedVector3Array([Vector3(-0.50, 0.10, 2.02), Vector3(0.50, 0.10, 2.02)]), 0.034, STEEL)
	_build_engine(f, Vector3(0, 0.16, 1.70))
	# Roof rails with a tied-down spare.
	f.lathe(Vector3(0, 1.12, 0.24), Basis(Vector3.BACK, PI * 0.5) , PackedVector2Array([Vector2(-0.06, 0.18), Vector2(-0.10, 0.28), Vector2(-0.07, 0.36), Vector2(0.07, 0.36), Vector2(0.10, 0.28), Vector2(0.06, 0.18)]), PackedColorArray([RUBBER]), 18)
	f.lathe(Vector3(0, 1.12, 0.24), Basis(Vector3.BACK, PI * 0.5), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.03, 0.09), Vector2(0.06, 0.19)]), PackedColorArray([ACCENT]), 18)
	_build_exhausts(f, config, 1.75)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.pipe(PackedVector3Array([Vector3(-0.66, -0.10, -1.72), Vector3(-0.50, -0.06, -2.12), Vector3(0.50, -0.06, -2.12), Vector3(0.66, -0.10, -1.72)]), 0.042, STEEL)
	bumper.pipe(PackedVector3Array([Vector3(-0.26, -0.06, -2.11), Vector3(-0.22, 0.24, -2.04), Vector3(0.22, 0.24, -2.04), Vector3(0.26, -0.06, -2.11)]), 0.032, STEEL)
	bumper.block(Vector3(0, -0.22, -1.96), Vector3(0.74, 0.025, 0.42), DARK_STEEL, Basis(Vector3.RIGHT, 0.5), 0.006)
	bumper.mirrored = true
	bumper.lamp(Vector3(0.115, 0.10, -2.12), Vector3(0, 0.03, -1), 0.088, HEADLAMP, TRIM)
	bumper.mirrored = false

	var bar: CarForge = _start(forges, &"Part_Roof")
	bar.pipe(PackedVector3Array([Vector3(-0.46, 0.86, -0.10), Vector3(-0.42, 1.04, -0.08), Vector3(0.42, 1.04, -0.08), Vector3(0.46, 0.86, -0.10)]), 0.022, STEEL)
	for i: int in 4:
		bar.lamp(Vector3(-0.30 + i * 0.20, 1.08, -0.13), Vector3(0, 0, -1), 0.075, AMBER if i % 3 == 0 else HEADLAMP, TRIM)


# --- Buggy: the open two-seater ----------------------------------------------------------------------

static func _build_buggy(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var s: BodyShape = shape_of(&"buggy")
	var f: CarForge = _start(forges, CHASSIS)
	build_shell(f, s)
	_build_underbody(f, 0.46, -1.4, 1.7, -0.02)
	f.mirrored = true
	f.block(Vector3(0.80, 0.24, 0.42), Vector3(0.12, 0.17, 0.44), TRIM, Basis(Vector3.UP, 0.06), 0.03)
	f.block(Vector3(0.24, 0.32, 0.50), Vector3(0.36, 0.56, 0.11), CARBON, Basis(Vector3.RIGHT, -0.22), 0.05)
	f.block(Vector3(0.24, 0.12, 0.24), Vector3(0.36, 0.11, 0.46), CARBON, Basis.IDENTITY, 0.045)
	f.block(Vector3(0.12, 0.56, 1.02), Vector3(0.20, 0.15, 0.44), TRIM, Basis(Vector3.RIGHT, -0.08), 0.05)
	f.block(Vector3(0.40, 0.14, 1.74), Vector3(0.20, 0.07, 0.05), TAILLAMP, Basis.IDENTITY, 0.02)
	f.lamp(Vector3(0.26, 0.25, -1.60), Vector3(0.14, 0.24, -1), 0.07, HEADLAMP, STEEL)
	const R: float = 0.036
	f.pipe(PackedVector3Array([Vector3(0.68, 0.36, -0.48), Vector3(0.53, 0.93, -0.03), Vector3(0.50, 1.02, 0.10), Vector3(0.50, 1.04, 0.62), Vector3(0.49, 0.97, 0.78), Vector3(0.42, 0.40, 1.62)]), R, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.70, -0.02, 0.74), Vector3(0.51, 1.02, 0.70)]), R, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.80, 0.26, -0.24), Vector3(0.86, 0.38, 0.05), Vector3(0.66, 0.44, 0.72)]), R * 0.85, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.0, 1.02, 0.08), Vector3(0.50, 1.02, 0.08)]), R, STEEL)
	f.pipe(PackedVector3Array([Vector3(0.0, 1.03, 0.70), Vector3(0.50, 1.03, 0.70)]), R, STEEL)
	f.mirrored = false
	f.pipe(PackedVector3Array([Vector3(-0.49, 1.0, 0.70), Vector3(0.62, 0.34, 0.74)]), R * 0.8, STEEL)
	f.block(Vector3(0, 0.50, -0.34), Vector3(1.10, 0.13, 0.16), TRIM, Basis(Vector3.RIGHT, 0.2), 0.04)
	f.block(Vector3(0, 0.62, -0.36), Vector3(0.90, 0.16, 0.012), GLASS, Basis(Vector3.RIGHT, 0.65), 0.004)
	_build_engine(f, Vector3(0, 0.34, 1.52))
	f.pipe(PackedVector3Array([Vector3(-0.62, -0.1, 1.62), Vector3(-0.54, 0.05, 2.0), Vector3(0.54, 0.05, 2.0), Vector3(0.62, -0.1, 1.62)]), 0.036, STEEL)
	_build_exhausts(f, config, 1.4)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.pipe(PackedVector3Array([Vector3(-0.62, -0.02, -1.80), Vector3(-0.46, 0.0, -2.20), Vector3(0.46, 0.0, -2.20), Vector3(0.62, -0.02, -1.80)]), 0.042, STEEL)
	bumper.pipe(PackedVector3Array([Vector3(-0.32, 0.0, -2.19), Vector3(-0.28, 0.25, -2.08), Vector3(0.28, 0.25, -2.08), Vector3(0.32, 0.0, -2.19)]), 0.032, STEEL)
	bumper.block(Vector3(0, -0.16, -2.00), Vector3(0.74, 0.025, 0.42), DARK_STEEL, Basis(Vector3.RIGHT, 0.5), 0.006)
	bumper.mirrored = true
	bumper.lamp(Vector3(0.155, 0.12, -2.17), Vector3(0, 0.04, -1), 0.088, HEADLAMP, TRIM)

	var roof: CarForge = _start(forges, &"Part_Roof")
	roof.block(Vector3(0, 1.075, 0.38), Vector3(1.06, 0.035, 0.72), LIVERY, Basis(Vector3.RIGHT, -0.03), 0.015)
	roof.block(Vector3(0, 1.10, -0.02), Vector3(1.02, 0.09, 0.09), TRIM, Basis.IDENTITY, 0.025)
	for i: int in 4:
		roof.lamp(Vector3(-0.36 + i * 0.24, 1.12, -0.09), Vector3(0, 0, -1), 0.082, HEADLAMP, STEEL)

	_build_wing(_start(forges, &"Part_Spoiler"), Vector3(0, 1.02, 1.80), 1.50, 0.40, Vector3(0.36, 0.40, 1.55))
	for axle_index: int in config.axles.size():
		var axle: AxleConfig = config.axles[axle_index]
		for side: float in [-1.0, 1.0]:
			var fender: CarForge = _start(forges, StringName("Part_Fender_%s%s" % ["F" if axle.mount.z < 0.0 else "R", "L" if side < 0.0 else "R"]))
			_build_fender(fender, axle, side)


# --- Shared pieces -----------------------------------------------------------------------------------

static func _start(forges: Dictionary[StringName, CarForge], key: StringName) -> CarForge:
	var forge: CarForge = CarForge.new()
	forges[key] = forge
	return forge


## Dark tub that closes the wheel wells and floor.
static func _build_underbody(f: CarForge, half: float, from: float, to: float, top: float) -> void:
	const BOTTOM: float = -0.27
	f.block(Vector3(0, (top + BOTTOM) * 0.5, (from + to) * 0.5), Vector3(half * 2.0, top - BOTTOM, to - from), TRIM, Basis.IDENTITY, 0.05)
	f.block(Vector3(0, BOTTOM + 0.02, 0), Vector3(1.5, 0.06, 1.46), TRIM, Basis.IDENTITY, 0.02)


static func _build_exhausts(f: CarForge, config: VehicleConfig, from_z: float) -> void:
	f.mirrored = true
	var tip: Vector3 = config.socket_exhaust / config.art_scale
	f.pipe(PackedVector3Array([Vector3(tip.x, tip.y - 0.10, from_z), tip + Vector3(0, -0.05, -0.16), tip]), 0.055, STEEL, 10, 0.066)
	f.lathe(tip, Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), PackedVector2Array([Vector2(-0.10, 0.03), Vector2(0.012, 0.055), Vector2(0.012, 0.078), Vector2(-0.04, 0.078)]), PackedColorArray([TRIM, STEEL]), 12)
	f.mirrored = false


static func _build_engine(f: CarForge, center: Vector3) -> void:
	f.block(center, Vector3(0.42, 0.30, 0.48), DARK_STEEL, Basis.IDENTITY, 0.04)
	f.mirrored = true
	for i: int in 4:
		f.block(center + Vector3(0.25, 0.02 , -0.17 + i * 0.115), Vector3(0.18, 0.20, 0.035), STEEL, Basis(Vector3.BACK, 0.3), 0.01)
	for i: int in 3:
		var z: float = center.z - 0.13 + i * 0.13
		f.pipe(PackedVector3Array([Vector3(0.24, center.y + 0.05, z), Vector3(0.40, center.y - 0.02, z), Vector3(0.38, center.y - 0.18, z + 0.10)]), 0.028, STEEL, 6)
	f.lathe(center + Vector3(0.09, 0.24, 0), Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), PackedVector2Array([Vector2(-0.10, 0.03), Vector2(-0.02, 0.07), Vector2(0.06, 0.075), Vector2(0.075, 0.0)]), PackedColorArray([STEEL, ACCENT, STEEL]), 10)
	f.mirrored = false


static func _build_wing(f: CarForge, center: Vector3, span: float, chord: float, foot: Vector3) -> void:
	# Cambered blade between two end plates.
	var upper: PackedVector3Array = PackedVector3Array()
	var lower: PackedVector3Array = PackedVector3Array()
	const STEPS: int = 6
	for i: int in STEPS + 1:
		var t: float = float(i) / STEPS
		var z: float = center.z + (t - 0.5) * chord
		var y: float = center.y + pow(t, 1.7) * chord * 0.30
		var thick: float = 0.045 * sin(PI * pow(clampf(t, 0.02, 1.0), 0.6))
		upper.append(Vector3(0, y + thick * 0.7, z))
		lower.append(Vector3(0, y - thick * 0.3, z))
	var half: Vector3 = Vector3(span * 0.5, 0, 0)
	for i: int in STEPS:
		var inside: Vector3 = (upper[i] + upper[i + 1] + lower[i] + lower[i + 1]) * 0.25
		f.quad(upper[i] - half, upper[i] + half, upper[i + 1] + half, upper[i + 1] - half, PLAIN, inside)
		f.quad(lower[i] - half, lower[i] + half, lower[i + 1] + half, lower[i + 1] - half, TRIM, inside)
	f.mirrored = true
	f.block(center + half + Vector3(0, 0.02, 0.01), Vector3(0.025, 0.25, chord * 1.2), ACCENT, Basis.IDENTITY, 0.008)
	f.pipe(PackedVector3Array([foot, Vector3(foot.x + 0.03, center.y, center.z - 0.04)]), 0.024, STEEL, 6)
	f.pipe(PackedVector3Array([foot + Vector3(0, 0, 0.14), Vector3(foot.x + 0.03, center.y + 0.03, center.z + 0.08)]), 0.018, STEEL, 6)
	f.mirrored = false


static func _build_fender(f: CarForge, axle: AxleConfig, side: float) -> void:
	var center: Vector3 = Vector3(side * axle.mount.x, axle.mount.y - axle.rest_length * 0.62, axle.mount.z)
	var radius: float = axle.wheel_radius + 0.17
	# Cross-section: domed top with a rolled outer lip.
	var profile: PackedVector2Array = PackedVector2Array([Vector2(-0.17, -0.015), Vector2(-0.10, 0.035), Vector2(0.06, 0.045), Vector2(0.17, 0.015), Vector2(0.20, -0.045)])
	const STEPS: int = 12
	for k: int in STEPS:
		var arcs: Array[Vector3] = []
		for step: int in 2:
			var angle: float = lerpf(-1.05, 1.15, float(k + step) / STEPS)
			arcs.append(Vector3(0, cos(angle), sin(angle)))
		for i: int in profile.size() - 1:
			var p: Vector2 = profile[i]
			var q: Vector2 = profile[i + 1]
			var a: Vector3 = center + Vector3(p.x * side, 0, 0) + arcs[0] * (radius + p.y)
			var b: Vector3 = center + Vector3(q.x * side, 0, 0) + arcs[0] * (radius + q.y)
			var c: Vector3 = center + Vector3(q.x * side, 0, 0) + arcs[1] * (radius + q.y)
			var d: Vector3 = center + Vector3(p.x * side, 0, 0) + arcs[1] * (radius + p.y)
			f.quad(a, b, c, d, PLAIN, center)
			var sink: Vector3 = (arcs[0] + arcs[1]) * -0.008
			f.quad(a + sink, b + sink, c + sink, d + sink, TRIM, (a + c) + (a + c) * 0.5 - center * 2.0)
	f.pipe(PackedVector3Array([center + Vector3(-side * 0.12, radius + 0.01, 0), Vector3(side * 0.56, 0.16, center.z * 0.84)]), 0.022, STEEL, 6)


## Wheel spinning around local X, outer face toward +X. `simple` drops the tread bevels and bolts.
static func build_wheel(axle: AxleConfig, simple: bool = false) -> ArrayMesh:
	var key: Vector3 = Vector3(axle.wheel_radius, axle.wheel_width, 1.0 if simple else 0.0)
	if _wheels.has(key):
		return _wheels[key]
	if axle.wheel_names.size() == 1:
		_wheels[key] = ClassArt.build_bike_wheel(axle, simple)
		return _wheels[key]
	var r: float = axle.wheel_radius
	var w: float = axle.wheel_width * 0.5
	var f: CarForge = CarForge.new()
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([
		Vector2(-w * 0.72, r * 0.58), Vector2(-w * 0.96, r * 0.70), Vector2(-w, r * 0.82), Vector2(-w * 0.86, r * 0.92), Vector2(-w * 0.55, r * 0.955),
		Vector2(w * 0.55, r * 0.955), Vector2(w * 0.86, r * 0.92), Vector2(w, r * 0.82), Vector2(w * 0.96, r * 0.70), Vector2(w * 0.72, r * 0.58)]), PackedColorArray([RUBBER]), 26)
	var bevel: float = 0.0 if simple else 0.012
	const LUGS: int = 20
	for i: int in LUGS:
		for side: float in [-1.0, 1.0]:
			var turn: Basis = Basis(Vector3.RIGHT, TAU * (i + (0.5 if side > 0.0 else 0.0)) / LUGS)
			f.block(turn * Vector3(side * w * 0.42, r * 0.965, 0), Vector3(w * 0.80, r * 0.075, r * 0.15), RUBBER, turn * Basis(Vector3.UP, side * 0.42), bevel)
			if not simple:
				f.block(turn * Vector3(side * w * 0.93, r * 0.87, 0), Vector3(w * 0.16, r * 0.15, r * 0.13), RUBBER, turn, bevel)
	# Dished rim, beadlock ring with bolts, split spokes, hub.
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([
		Vector2(-w * 0.66, 0.0), Vector2(-w * 0.66, r * 0.59)]), PackedColorArray([DARK_STEEL]), 20)
	for i: int in 20:
		var a: Vector3 = Vector3(0, cos(TAU * i / 20.0), sin(TAU * i / 20.0))
		var b: Vector3 = Vector3(0, cos(TAU * (i + 1) / 20.0), sin(TAU * (i + 1) / 20.0))
		var out: Vector3 = (a + b) * r
		# Barrel seen from outside, then the back of the dish.
		f.quad(a * r * 0.52 + Vector3.RIGHT * w * 0.7, b * r * 0.52 + Vector3.RIGHT * w * 0.7, b * r * 0.44 + Vector3.RIGHT * w * 0.1, a * r * 0.44 + Vector3.RIGHT * w * 0.1, DARK_STEEL, out)
		f.triangle(Vector3.RIGHT * w * 0.05, a * r * 0.45 + Vector3.RIGHT * w * 0.1, b * r * 0.45 + Vector3.RIGHT * w * 0.1, TRIM, Vector3.LEFT)
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([Vector2(w * 0.62, r * 0.61), Vector2(w * 0.86, r * 0.60), Vector2(w * 0.88, r * 0.53), Vector2(w * 0.68, r * 0.51)]), PackedColorArray([ACCENT]), 26)
	for i: int in 0 if simple else 12:
		var turn: Basis = Basis(Vector3.RIGHT, TAU * i / 12.0)
		f.block(turn * Vector3(w * 0.89, r * 0.565, 0), Vector3(0.012, 0.018, 0.018), STEEL, turn, 0.003)
	for i: int in 5:
		for split: float in [-0.13, 0.13]:
			var turn: Basis = Basis(Vector3.RIGHT, TAU * i / 5.0 + split)
			f.block(turn * Vector3(w * 0.50, r * 0.31, 0), Vector3(w * 0.22, r * 0.46, r * 0.075), PLAIN, turn * Basis(Vector3.BACK, -0.22), bevel)
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([Vector2(w * 0.30, r * 0.20), Vector2(w * 0.62, r * 0.17), Vector2(w * 0.74, r * 0.09), Vector2(w * 0.76, 0.0)]), PackedColorArray([STEEL]), 14)
	_wheels[key] = f.finish()
	return _wheels[key]


## Only open cars show their driver. Origin = Socket_Driver.
static func build_driver(config: VehicleConfig) -> ArrayMesh:
	if BODIES.has(config.body) and not OPEN_BODIES.has(config.body):
		return null
	if not _bodies.has(&"driver"):
		var f: CarForge = CarForge.new()
		var suit: Color = CarForge.tone(CarForge.Finish.TRIM, Color(0.20, 0.21, 0.24))
		f.block(Vector3(0, 0.12, 0.10), Vector3(0.40, 0.44, 0.22), suit, Basis(Vector3.RIGHT, -0.2), 0.08)
		f.mirrored = true
		f.block(Vector3(0.10, 0.14, -0.02), Vector3(0.045, 0.40, 0.02), ACCENT, Basis(Vector3.RIGHT, -0.2), 0.006)
		f.pipe(PackedVector3Array([Vector3(0.21, 0.27, 0.10), Vector3(0.27, 0.08, -0.12), Vector3(0.13, 0.19, -0.40)]), 0.055, suit, 8, 0.042)
		f.mirrored = false
		var visor: Callable = func(direction: Vector3) -> Color:
			if direction.z < -0.35 and absf(direction.y - 0.05) < 0.34:
				return GLASS
			return ACCENT if absf(direction.x) < 0.22 else PLAIN
		f.ball(Vector3(0, 0.50, 0.04), Vector3(0.155, 0.17, 0.18), visor)
		f.block(Vector3(0, 0.38, -0.08), Vector3(0.17, 0.08, 0.14), PLAIN, Basis.IDENTITY, 0.035)
		_bodies[&"driver"] = {&"driver": f.finish()}
	return _bodies[&"driver"][&"driver"]


## Unit-length strut (along -Z) the adapter stretches between chassis and hub each tick.
static func build_link() -> ArrayMesh:
	if not _bodies.has(&"link"):
		var f: CarForge = CarForge.new()
		f.pipe(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD]), 1.0, STEEL, 6)
		_bodies[&"link"] = {&"link": f.finish()}
	return _bodies[&"link"][&"link"]
