class_name ClassArt
extends RefCounted
## Built-in art for the vehicles that do not share the cars' running gear: motorcycle, ATV,
## mudplugger, monster truck and big rig, with the riders that sit on them in the open.

const CHASSIS: StringName = &"ChassisMesh"
const RIDER: StringName = &"Part_Rider"
const TRIM: Color = Color(0.055, 0.058, 0.065, 0.8)
const CARBON: Color = Color(0.12, 0.125, 0.135, 0.8)
const RUBBER: Color = Color(0.05, 0.048, 0.046, 0.8)
const PLATE: Color = Color(0.9, 0.9, 0.86, 0.8)
const SUIT: Color = Color(0.20, 0.21, 0.24, 0.8)
const CHROME: Color = Color(0.78, 0.79, 0.80, 0.4)
const STEEL: Color = Color(0.55, 0.56, 0.58, 0.4)
const DARK_STEEL: Color = Color(0.24, 0.25, 0.27, 0.4)
const HEADLAMP: Color = Color(1.0, 0.95, 0.82, 0.2)
const TAILLAMP: Color = Color(1.0, 0.08, 0.05, 0.2)
const AMBER: Color = Color(1.0, 0.5, 0.06, 0.2)
const LIVERY: Color = Color(0, 0, 0, 1.0)
const ACCENT: Color = Color(0, 0, 0, 0.9)
const PLAIN: Color = Color(0, 0, 0, 0.6)
const GLASS: Color = Color(0, 0, 0, 0.5)


static func draws(body: StringName) -> bool:
	return body in [&"bike", &"atv", &"mudplugger", &"monster", &"bigrig"]


static func build(body: StringName, forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	match body:
		&"bike": _build_bike(forges)
		&"atv": _build_atv(forges, config)
		&"mudplugger": _build_mudplugger(forges, config)
		&"monster": _build_monster(forges)
		&"bigrig": _build_bigrig(forges, config)


static func shape_of(body: StringName) -> BodyShape:
	var s: BodyShape = BodyShape.new()
	match body:
		&"bike":
			# Tank and seat in one sweep.
			s.nose = -0.46
			s.tail = 0.98
			s.belt = [Vector2(-0.46, 0.40), Vector2(-0.30, 0.46), Vector2(0.0, 0.42), Vector2(0.55, 0.45), Vector2(0.98, 0.56)]
			s.deck = [Vector2(-0.46, 0.44), Vector2(-0.30, 0.54), Vector2(-0.02, 0.47), Vector2(0.45, 0.47), Vector2(0.98, 0.59)]
			s.half_width = [Vector2(-0.46, 0.08), Vector2(-0.30, 0.145), Vector2(0.02, 0.10), Vector2(0.55, 0.105), Vector2(0.98, 0.07)]
			s.sill = 0.26
			s.axles = []
			s.shoulder = 0.04
			s.livery = 2
		&"atv":
			s.nose = -0.92
			s.tail = 0.88
			s.belt = [Vector2(-0.92, 0.18), Vector2(-0.60, 0.33), Vector2(-0.22, 0.44), Vector2(0.10, 0.37), Vector2(0.88, 0.44)]
			s.deck = [Vector2(-0.92, 0.22), Vector2(-0.60, 0.42), Vector2(-0.22, 0.54), Vector2(0.10, 0.43), Vector2(0.55, 0.45), Vector2(0.88, 0.52)]
			s.half_width = [Vector2(-0.92, 0.13), Vector2(-0.55, 0.22), Vector2(-0.22, 0.19), Vector2(0.10, 0.16), Vector2(0.88, 0.18)]
			s.sill = 0.04
			s.axles = []
			s.shoulder = 0.05
			s.livery = 2
		&"mudplugger":
			s.nose = -1.86
			s.tail = 1.80
			s.belt = [Vector2(-1.86, 0.52), Vector2(-1.70, 0.62), Vector2(-0.55, 0.68), Vector2(1.80, 0.68)]
			s.deck = [Vector2(-1.86, 0.57), Vector2(-1.70, 0.70), Vector2(-0.60, 0.77), Vector2(-0.46, 0.76), Vector2(-0.36, 0.26), Vector2(1.52, 0.26), Vector2(1.62, 0.68), Vector2(1.80, 0.68)]
			s.half_width = [Vector2(-1.86, 0.64), Vector2(-1.70, 0.70), Vector2(-0.55, 0.74), Vector2(1.80, 0.76)]
			s.sill = -0.04
			s.arch_center_y = -0.30
			s.arch_radius = 0.80
			s.axles = [-1.42, 1.42]
			s.flare = 0.05
			s.shoulder = 0.04
			s.roundel = Vector3(0.0, 0.33, 0.20)
			s.livery = 1
		&"monster":
			s.nose = -2.42
			s.tail = 2.36
			s.belt = [Vector2(-2.42, 0.84), Vector2(-2.18, 0.98), Vector2(-0.75, 1.06), Vector2(2.36, 1.08)]
			s.deck = [Vector2(-2.42, 0.88), Vector2(-2.18, 1.06), Vector2(-0.75, 1.16), Vector2(0.74, 1.12), Vector2(0.86, 0.84), Vector2(2.36, 0.84)]
			s.half_width = [Vector2(-2.42, 0.82), Vector2(-2.2, 0.92), Vector2(-1.5, 0.96), Vector2(1.8, 0.96), Vector2(2.36, 0.92)]
			s.sill = 0.42
			s.arch_center_y = -0.34
			s.arch_radius = 1.0
			s.axles = [-1.75, 1.75]
			s.flare = 0.14
			s.roof = [Vector2(-0.88, 1.08), Vector2(-0.32, 1.66), Vector2(0.06, 1.73), Vector2(0.54, 1.69), Vector2(0.84, 1.08)]
			s.cabin_half = 0.89
			s.roof_half = 0.70
			s.windshield = Vector2(-0.84, -0.34)
			s.rear_glass = Vector2(0.58, 0.82)
			s.pillars = [0.50]
			s.door = Vector4(-0.70, 0.60, 0.46, 1.0)
			s.roundel = Vector3(-0.05, 0.74, 0.22)
			s.livery = 2
		&"bigrig":
			s.nose = -2.98
			s.tail = 0.80
			s.belt = [Vector2(-2.98, 0.70), Vector2(-2.75, 0.86), Vector2(-1.25, 0.98), Vector2(-1.0, 1.06), Vector2(0.80, 1.08)]
			s.deck = [Vector2(-2.98, 0.78), Vector2(-2.75, 1.00), Vector2(-1.25, 1.18), Vector2(0.80, 1.16)]
			s.half_width = [Vector2(-2.98, 0.60), Vector2(-2.70, 0.68), Vector2(-1.35, 0.78), Vector2(-0.95, 0.99), Vector2(0.80, 1.0)]
			s.sill = -0.02
			s.arch_center_y = -0.26
			s.arch_radius = 0.72
			s.axles = [-2.15]
			s.flare = 0.46
			s.flare_reach = 0.17
			s.shoulder = 0.09
			s.roof = [Vector2(-1.10, 1.12), Vector2(-0.80, 1.80), Vector2(-0.45, 1.99), Vector2(0.30, 2.06), Vector2(0.70, 2.04), Vector2(0.80, 1.92)]
			s.cabin_half = 0.98
			s.roof_half = 0.88
			s.windshield = Vector2(-1.06, -0.74)
			# Posts this close together are a solid wall: the sleeper behind the doors.
			s.pillars = [-0.02, 0.05, 0.12, 0.19, 0.26, 0.33, 0.40, 0.47, 0.54, 0.61, 0.68, 0.75]
			s.door = Vector4(-0.88, -0.06, 0.05, 1.04)
			s.roundel = Vector3(0.40, 0.62, 0.27)
			s.livery = 1
	return s


## Suspension arms and springs stretched between the chassis and a wheel: [radius, anchor, offset
## from the hub]. An empty list leaves the cars' standard arms.
static func links(body: StringName, wheel: WheelState) -> Array[Array]:
	var z: float = wheel.mount.z
	var side: float = signf(wheel.mount.x)
	var made: Array[Array] = []
	match body:
		&"bike":
			for x: float in [-0.095, 0.095]:
				if z < 0.0:
					made.append([0.030, Vector3(x, 0.60, -0.47), Vector3(x, 0.0, -0.02)])
					made.append([0.022, Vector3(x, 0.48, -0.52), Vector3(x, 0.26, -0.10)])
				else:
					made.append([0.032, Vector3(x, -0.10, 0.12), Vector3(x, 0.0, 0.0)])
			if z > 0.0:
				made.append([0.035, Vector3(0, 0.30, 0.22), Vector3(0, 0.02, -0.34)])
		&"atv":
			for reach: float in [-0.13, 0.13]:
				made.append([0.020, Vector3(side * 0.13, -0.08, z + reach), Vector3(-side * 0.08, -0.03, 0)])
			made.append([0.036, Vector3(side * 0.17, 0.30, z * 0.92), Vector3(-side * 0.14, 0.0, 0)])
		&"monster":
			made.append([0.105, Vector3(0, -0.62, z), Vector3(-side * 0.1, 0, 0)])
			made.append([0.045, Vector3(side * 0.40, -0.02, z * 0.22), Vector3(-side * 0.40, -0.08, 0)])
			made.append([0.045, Vector3(side * 0.34, 0.20, z * 0.30), Vector3(-side * 0.46, 0.14, 0)])
			for reach: float in [-0.16, 0.16]:
				made.append([0.062, Vector3(side * 0.62, 0.66, z + reach), Vector3(-side * 0.42, 0.06, reach)])
		&"mudplugger":
			made.append([0.075, Vector3(0, -0.40, z), Vector3(-side * 0.1, 0, 0)])
			made.append([0.040, Vector3(side * 0.46, -0.06, z * 0.35), Vector3(-side * 0.30, -0.05, 0)])
			made.append([0.060, Vector3(side * 0.50, 0.46, z * 0.97), Vector3(-side * 0.26, 0.03, 0)])
		&"bigrig":
			made.append([0.085, Vector3(0, -0.32, z), Vector3(-side * 0.1, 0, 0)])
			made.append([0.040, Vector3(side * 0.42, -0.02, z - 0.62), Vector3(-side * 0.42, 0.0, 0)])
			made.append([0.055, Vector3(side * 0.44, 0.20, z + 0.12), Vector3(-side * 0.44, 0.02, 0)])
	return made


static func _start(forges: Dictionary[StringName, CarForge], key: StringName) -> CarForge:
	var forge: CarForge = CarForge.new()
	forges[key] = forge
	return forge


static func _line(points: Array[Vector3]) -> PackedVector3Array:
	return PackedVector3Array(points)


## Curved mudguard over a wheel, running from one angle to another (0 = top, positive = rearwards).
static func _mudguard(f: CarForge, center: Vector3, radius: float, half: float, from: float, to: float, color: Color) -> void:
	const STEPS: int = 9
	var profile: PackedVector2Array = PackedVector2Array([Vector2(-half, -0.02), Vector2(-half * 0.7, 0.02), Vector2(half * 0.7, 0.02), Vector2(half, -0.03)])
	for k: int in STEPS:
		var a: float = lerpf(from, to, float(k) / STEPS)
		var b: float = lerpf(from, to, float(k + 1) / STEPS)
		var da: Vector3 = Vector3(0, cos(a), sin(a))
		var db: Vector3 = Vector3(0, cos(b), sin(b))
		for i: int in profile.size() - 1:
			var p: Vector2 = profile[i]
			var q: Vector2 = profile[i + 1]
			var corners: Array[Vector3] = [center + Vector3(p.x, 0, 0) + da * (radius + p.y), center + Vector3(q.x, 0, 0) + da * (radius + q.y),
				center + Vector3(q.x, 0, 0) + db * (radius + q.y), center + Vector3(p.x, 0, 0) + db * (radius + p.y)]
			f.quad(corners[0], corners[1], corners[2], corners[3], color, center)
			var sink: Vector3 = (da + db) * -0.006
			f.quad(corners[0] + sink, corners[1] + sink, corners[2] + sink, corners[3] + sink, TRIM, center + (da + db) * radius)


## Somebody riding in the open: hips on the seat, hands on the bars, boots on the pegs.
static func _build_rider(f: CarForge, seat: Vector3, bars: Vector3, pegs: Vector3) -> void:
	var chest: Vector3 = seat + Vector3(0, 0.42, -0.24)
	f.pipe(_line([seat + Vector3(0, 0.06, 0.02), seat + Vector3(0, 0.22, -0.05), chest]), 0.135, SUIT, 10, 0.165)
	f.block(chest + Vector3(0, -0.02, 0.02), Vector3(0.36, 0.26, 0.24), PLAIN, Basis(Vector3.RIGHT, -0.5), 0.09)
	f.block(chest + Vector3(0, 0.0, 0.145), Vector3(0.24, 0.24, 0.05), ACCENT, Basis(Vector3.RIGHT, -0.5), 0.02)
	f.mirrored = true
	var shoulder: Vector3 = chest + Vector3(0.18, 0.07, 0.0)
	var elbow: Vector3 = shoulder.lerp(bars, 0.5) + Vector3(0.14, 0.02, 0.06)
	f.pipe(_line([shoulder, elbow, bars]), 0.062, PLAIN, 8, 0.045)
	f.ball(shoulder, Vector3(0.085, 0.08, 0.085), func(_d: Vector3) -> Color: return ACCENT, 6, 8)
	f.block(bars, Vector3(0.10, 0.07, 0.09), TRIM, Basis.IDENTITY, 0.025)
	var hip: Vector3 = seat + Vector3(0.09, 0.06, 0.0)
	var knee: Vector3 = Vector3(pegs.x + 0.03, lerpf(seat.y, pegs.y, 0.32), pegs.z - 0.30)
	f.pipe(_line([hip, knee]), 0.088, SUIT, 8, 0.068)
	f.pipe(_line([knee, pegs + Vector3(0, 0.10, 0.02)]), 0.066, SUIT, 8, 0.055)
	f.ball(knee, Vector3(0.075, 0.08, 0.08), func(_d: Vector3) -> Color: return PLAIN, 6, 8)
	f.pipe(_line([pegs + Vector3(0, 0.24, -0.06), pegs + Vector3(0, 0.05, 0.02)]), 0.066, TRIM, 8, 0.062)
	f.block(pegs + Vector3(0, 0.02, -0.07), Vector3(0.10, 0.08, 0.27), TRIM, Basis.IDENTITY, 0.03)
	f.mirrored = false
	var head: Vector3 = chest + Vector3(0, 0.245, -0.08)
	f.pipe(_line([chest + Vector3(0, 0.06, 0.0), head]), 0.065, SUIT, 8)
	f.ball(head, Vector3(0.148, 0.160, 0.178), func(direction: Vector3) -> Color:
		if direction.z < -0.4 and absf(direction.y - 0.05) < 0.30:
			return GLASS
		return ACCENT if absf(direction.x) < 0.24 else PLAIN)
	f.block(head + Vector3(0, -0.095, -0.13), Vector3(0.15, 0.08, 0.13), PLAIN, Basis.IDENTITY, 0.035)
	f.block(head + Vector3(0, 0.105, -0.205), Vector3(0.20, 0.018, 0.17), ACCENT, Basis(Vector3.RIGHT, -0.10), 0.008)


# --- Motorcycle --------------------------------------------------------------------------------------

static func _build_bike(forges: Dictionary[StringName, CarForge]) -> void:
	var f: CarForge = _start(forges, CHASSIS)
	FallbackVehicleMesh.build_shell(f, shape_of(&"bike"))
	# Seat cover, frame, engine, radiators.
	f.block(Vector3(0, 0.485, 0.44), Vector3(0.19, 0.06, 0.78), TRIM, Basis(Vector3.RIGHT, -0.06), 0.03)
	f.block(Vector3(0, -0.10, -0.02), Vector3(0.25, 0.20, 0.36), DARK_STEEL, Basis.IDENTITY, 0.05)
	f.block(Vector3(0, 0.10, -0.10), Vector3(0.17, 0.26, 0.20), STEEL, Basis(Vector3.RIGHT, 0.22), 0.03)
	for i: int in 4:
		f.block(Vector3(0, 0.03 + i * 0.05, -0.115 - i * 0.010), Vector3(0.21, 0.014, 0.23), DARK_STEEL, Basis(Vector3.RIGHT, 0.22), 0.004)
	f.block(Vector3(0, -0.22, -0.08), Vector3(0.20, 0.03, 0.42), STEEL, Basis(Vector3.RIGHT, 0.06), 0.01)
	f.pipe(_line([Vector3(0, 0.50, -0.42), Vector3(0, 0.12, -0.36), Vector3(0, -0.20, -0.20), Vector3(0, -0.21, 0.10)]), 0.030, ACCENT)
	f.mirrored = true
	f.pipe(_line([Vector3(0.04, 0.50, -0.42), Vector3(0.12, 0.28, -0.12), Vector3(0.11, 0.06, 0.16), Vector3(0.10, -0.18, 0.14)]), 0.026, ACCENT)
	f.pipe(_line([Vector3(0.06, 0.30, 0.10), Vector3(0.07, 0.42, 0.62)]), 0.018, STEEL, 6)
	f.pipe(_line([Vector3(0.10, -0.02, 0.16), Vector3(0.07, 0.38, 0.66)]), 0.018, STEEL, 6)
	f.lathe(Vector3(0.14, -0.09, 0.02), Basis.IDENTITY, PackedVector2Array([Vector2(-0.03, 0.10), Vector2(0.02, 0.105), Vector2(0.04, 0.08), Vector2(0.045, 0.0)]), PackedColorArray([STEEL]), 12)
	f.block(Vector3(0.16, -0.18, 0.12), Vector3(0.12, 0.025, 0.06), STEEL, Basis.IDENTITY, 0.008)
	# Shrouds and side plates.
	f.block(Vector3(0.165, 0.30, -0.27), Vector3(0.025, 0.26, 0.36), LIVERY, Basis(Vector3.UP, 0.18) * Basis(Vector3.RIGHT, 0.42), 0.012)
	f.block(Vector3(0.155, 0.22, -0.30), Vector3(0.05, 0.22, 0.05), DARK_STEEL, Basis.IDENTITY, 0.01)
	f.block(Vector3(0.115, 0.34, 0.50), Vector3(0.02, 0.20, 0.34), PLATE, Basis(Vector3.RIGHT, -0.12), 0.008)
	# Bars, grips, triple clamp.
	f.pipe(_line([Vector3(0.0, 0.66, -0.43), Vector3(0.10, 0.67, -0.43), Vector3(0.19, 0.76, -0.40), Vector3(0.40, 0.78, -0.33)]), 0.014, STEEL, 6)
	f.pipe(_line([Vector3(0.29, 0.77, -0.365), Vector3(0.40, 0.78, -0.33)]), 0.021, TRIM, 6)
	f.pipe(_line([Vector3(0.28, 0.775, -0.40), Vector3(0.40, 0.76, -0.42)]), 0.007, STEEL, 4)
	f.mirrored = false
	f.block(Vector3(0, 0.62, -0.46), Vector3(0.26, 0.04, 0.10), DARK_STEEL, Basis(Vector3.RIGHT, 0.3), 0.012)
	f.block(Vector3(0, 0.48, -0.51), Vector3(0.26, 0.04, 0.10), DARK_STEEL, Basis(Vector3.RIGHT, 0.3), 0.012)
	# Exhaust sweeps out of the cylinder and up beside the seat.
	f.pipe(_line([Vector3(0.05, 0.12, -0.22), Vector3(0.13, 0.02, -0.30), Vector3(0.17, -0.10, -0.12), Vector3(0.16, 0.08, 0.24), Vector3(0.14, 0.24, 0.48)]), 0.028, STEEL, 8)
	f.pipe(_line([Vector3(0.14, 0.24, 0.46), Vector3(0.13, 0.33, 0.84)]), 0.062, CARBON, 10, 0.056)
	f.lathe(Vector3(0.13, 0.335, 0.85), Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), PackedVector2Array([Vector2(-0.02, 0.02), Vector2(0.012, 0.03), Vector2(0.0, 0.056)]), PackedColorArray([TRIM, STEEL]), 10)
	f.pipe(_line([Vector3(-0.115, -0.10, 0.10), Vector3(-0.115, -0.14, 0.66)]), 0.012, STEEL, 5)

	_build_rider(_start(forges, RIDER), Vector3(0, 0.50, 0.28), Vector3(0.35, 0.79, -0.35), Vector3(0.18, -0.15, 0.12))
	var front: CarForge = _start(forges, &"Part_Bumper_F")
	# High front mudguard, number board and lamp.
	for i: int in 3:
		front.block(Vector3(0, 0.40 + [0.0, 0.03, 0.0][i], -0.56 - i * 0.22), Vector3([0.15, 0.17, 0.13][i], 0.022, 0.26), [LIVERY, LIVERY, ACCENT][i], Basis(Vector3.RIGHT, [0.10, -0.06, -0.24][i]), 0.008)
	front.block(Vector3(0, 0.66, -0.56), Vector3(0.24, 0.24, 0.03), PLATE, Basis(Vector3.RIGHT, 0.30), 0.012)
	front.lamp(Vector3(0, 0.56, -0.60), Vector3(0, 0.0, -1), 0.05, HEADLAMP, TRIM)
	var tail: CarForge = _start(forges, &"Part_Spoiler")
	tail.block(Vector3(0, 0.56, 1.04), Vector3(0.15, 0.022, 0.34), LIVERY, Basis(Vector3.RIGHT, -0.24), 0.008)
	tail.block(Vector3(0, 0.55, 1.14), Vector3(0.08, 0.03, 0.03), TAILLAMP, Basis.IDENTITY, 0.008)


# --- ATV ---------------------------------------------------------------------------------------------

static func _build_atv(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var f: CarForge = _start(forges, CHASSIS)
	FallbackVehicleMesh.build_shell(f, shape_of(&"atv"))
	f.block(Vector3(0, 0.46, 0.44), Vector3(0.28, 0.08, 0.72), TRIM, Basis(Vector3.RIGHT, -0.07), 0.035)
	f.block(Vector3(0, -0.02, 0.0), Vector3(0.30, 0.24, 0.52), DARK_STEEL, Basis.IDENTITY, 0.05)
	f.block(Vector3(0, -0.15, 0), Vector3(0.40, 0.03, 1.30), STEEL, Basis.IDENTITY, 0.01)
	f.mirrored = true
	f.pipe(_line([Vector3(0.15, -0.14, -0.80), Vector3(0.18, -0.13, 0.0), Vector3(0.15, -0.12, 0.74), Vector3(0.13, 0.30, 0.86)]), 0.022, STEEL, 6)
	f.pipe(_line([Vector3(0.15, -0.14, -0.80), Vector3(0.13, 0.20, -0.84), Vector3(0.12, 0.36, -0.40)]), 0.022, STEEL, 6)
	f.block(Vector3(0.31, -0.10, 0.02), Vector3(0.22, 0.03, 0.46), TRIM, Basis.IDENTITY, 0.01)
	f.pipe(_line([Vector3(0.40, -0.10, -0.26), Vector3(0.43, -0.09, 0.0), Vector3(0.40, -0.10, 0.28)]), 0.020, STEEL, 6)
	f.block(Vector3(0.12, 0.36, -0.86), Vector3(0.13, 0.08, 0.07), TRIM, Basis(Vector3.UP, -0.35), 0.02)
	f.lamp(Vector3(0.13, 0.36, -0.90), Vector3(0.2, 0.05, -1), 0.05, HEADLAMP, TRIM)
	f.block(Vector3(0.12, 0.42, 0.90), Vector3(0.10, 0.05, 0.03), TAILLAMP, Basis.IDENTITY, 0.01)
	f.pipe(_line([Vector3(0.0, 0.70, -0.36), Vector3(0.10, 0.72, -0.36), Vector3(0.22, 0.79, -0.32), Vector3(0.40, 0.78, -0.24)]), 0.015, STEEL, 6)
	f.pipe(_line([Vector3(0.30, 0.79, -0.285), Vector3(0.40, 0.78, -0.24)]), 0.022, TRIM, 6)
	f.mirrored = false
	f.pipe(_line([Vector3(0, 0.44, -0.44), Vector3(0, 0.72, -0.36)]), 0.030, TRIM, 6)
	f.block(Vector3(0, 0.70, -0.40), Vector3(0.20, 0.09, 0.07), PLAIN, Basis(Vector3.RIGHT, 0.4), 0.02)
	f.pipe(_line([Vector3(0.10, 0.05, 0.28), Vector3(0.18, 0.14, 0.50), Vector3(0.16, 0.25, 0.92)]), 0.050, STEEL, 9, 0.060)

	_build_rider(_start(forges, RIDER), Vector3(0, 0.49, 0.30), Vector3(0.35, 0.80, -0.26), Vector3(0.31, -0.08, 0.04))
	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.pipe(_line([Vector3(-0.20, -0.06, -0.84), Vector3(-0.17, 0.0, -1.02), Vector3(0.17, 0.0, -1.02), Vector3(0.20, -0.06, -0.84)]), 0.024, STEEL, 6)
	bumper.pipe(_line([Vector3(-0.12, 0.0, -1.02), Vector3(-0.10, 0.22, -0.99), Vector3(0.10, 0.22, -0.99), Vector3(0.12, 0.0, -1.02)]), 0.020, STEEL, 6)
	for axle: AxleConfig in config.axles:
		for side: float in [-1.0, 1.0]:
			var guard: CarForge = _start(forges, StringName("Part_Fender_%s%s" % ["F" if axle.mount.z < 0.0 else "R", "L" if side < 0.0 else "R"]))
			var center: Vector3 = Vector3(side * (axle.mount.x - 0.05), axle.mount.y - axle.rest_length * 0.42, axle.mount.z)
			_mudguard(guard, center, axle.wheel_radius + 0.10, axle.wheel_width * 0.62, -1.0, 1.0, LIVERY)
			guard.block(Vector3(side * 0.28, 0.33, center.z), Vector3(0.22, 0.04, 0.22), LIVERY, Basis.IDENTITY, 0.015)


# --- Mudplugger --------------------------------------------------------------------------------------

static func _build_mudplugger(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var f: CarForge = _start(forges, CHASSIS)
	FallbackVehicleMesh.build_shell(f, shape_of(&"mudplugger"))
	f.block(Vector3(0, 0.06, 0), Vector3(0.98, 0.26, 3.4), TRIM, Basis.IDENTITY, 0.04)
	f.block(Vector3(0, -0.14, 0), Vector3(0.62, 0.12, 3.5), DARK_STEEL, Basis.IDENTITY, 0.03)
	# Grille with round lamps, bonnet catches, flat screen frame.
	f.block(Vector3(0, 0.36, -1.87), Vector3(0.80, 0.34, 0.05), TRIM, Basis.IDENTITY, 0.02)
	for i: int in 7:
		f.block(Vector3(-0.27 + i * 0.09, 0.36, -1.90), Vector3(0.035, 0.28, 0.03), PLAIN, Basis.IDENTITY, 0.008)
	f.block(Vector3(0, 0.80, -1.10), Vector3(0.44, 0.10, 0.62), PLAIN, Basis(Vector3.RIGHT, 0.055), 0.04)
	f.block(Vector3(0, 0.815, -1.42), Vector3(0.36, 0.055, 0.02), TRIM, Basis.IDENTITY, 0.005)
	f.block(Vector3(0, 0.72, -0.44), Vector3(1.34, 0.14, 0.20), TRIM, Basis.IDENTITY, 0.04)
	f.block(Vector3(0, 1.00, -0.44), Vector3(1.22, 0.42, 0.014), GLASS, Basis(Vector3.RIGHT, 0.16), 0.004)
	f.mirrored = true
	f.lamp(Vector3(0.50, 0.40, -1.90), Vector3(0, 0, -1), 0.105, HEADLAMP, CHROME)
	f.block(Vector3(0.66, 0.42, -1.86), Vector3(0.07, 0.09, 0.05), AMBER, Basis.IDENTITY, 0.015)
	f.block(Vector3(0.68, 0.50, 1.81), Vector3(0.09, 0.22, 0.04), TAILLAMP, Basis.IDENTITY, 0.015)
	f.block(Vector3(0.70, 0.775, -1.30), Vector3(0.02, 0.05, 0.10), STEEL, Basis.IDENTITY, 0.005)
	f.pipe(_line([Vector3(0.63, 0.74, -0.46), Vector3(0.62, 1.22, -0.38)]), 0.026, TRIM)
	f.pipe(_line([Vector3(0.80, -0.06, -0.60), Vector3(0.94, -0.10, -0.44), Vector3(0.94, -0.10, 0.44), Vector3(0.80, -0.06, 0.60)]), 0.050, DARK_STEEL)
	# Seats.
	f.block(Vector3(0.33, 0.62, 0.56), Vector3(0.42, 0.62, 0.13), CARBON, Basis(Vector3.RIGHT, -0.16), 0.05)
	f.block(Vector3(0.33, 0.37, 0.28), Vector3(0.42, 0.13, 0.50), CARBON, Basis.IDENTITY, 0.045)
	# Cage from the screen to the tail.
	f.pipe(_line([Vector3(0.68, 0.66, -0.40), Vector3(0.62, 1.40, -0.22), Vector3(0.61, 1.46, 0.10), Vector3(0.61, 1.46, 0.72), Vector3(0.64, 0.70, 1.62)]), 0.040, ACCENT)
	f.pipe(_line([Vector3(0.70, 0.66, 0.78), Vector3(0.61, 1.45, 0.72)]), 0.040, ACCENT)
	f.pipe(_line([Vector3(0.0, 1.45, 0.72), Vector3(0.61, 1.45, 0.72)]), 0.040, ACCENT)
	f.pipe(_line([Vector3(0.0, 1.41, -0.20), Vector3(0.62, 1.41, -0.20)]), 0.040, ACCENT)
	f.pipe(_line([Vector3(0.0, 1.45, 0.72), Vector3(0.62, 0.72, 1.56)]), 0.028, ACCENT)
	# Breathing pipes climb the screen pillars, out of the mud.
	f.pipe(_line([Vector3(0.70, 0.56, -0.86), Vector3(0.80, 0.62, -0.70), Vector3(0.76, 0.80, -0.52), Vector3(0.72, 1.52, -0.34)]), 0.045, TRIM)
	f.lathe(Vector3(0.72, 1.53, -0.34), Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), PackedVector2Array([Vector2(-0.03, 0.05), Vector2(0.0, 0.085), Vector2(0.06, 0.085), Vector2(0.075, 0.0)]), PackedColorArray([STEEL, TRIM]), 10)
	f.mirrored = false
	f.block(Vector3(-0.33, 0.82, -0.26), Vector3(0.30, 0.03, 0.30), TRIM, Basis(Vector3.RIGHT, 1.0), 0.012)
	# Spare on the back.
	var turn: Basis = Basis(Vector3.UP, -PI * 0.5)
	f.lathe(Vector3(0, 0.62, 2.0), turn, PackedVector2Array([Vector2(-0.17, 0.30), Vector2(-0.20, 0.44), Vector2(-0.13, 0.58), Vector2(0.13, 0.58), Vector2(0.20, 0.44), Vector2(0.17, 0.30)]), PackedColorArray([RUBBER]), 20)
	f.lathe(Vector3(0, 0.62, 2.0), turn, PackedVector2Array([Vector2(0.14, 0.0), Vector2(0.10, 0.18), Vector2(0.18, 0.31)]), PackedColorArray([STEEL, ACCENT]), 20)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.block(Vector3(0, 0.05, -2.02), Vector3(1.42, 0.20, 0.20), DARK_STEEL, Basis.IDENTITY, 0.05)
	bumper.lathe(Vector3(-0.17, 0.21, -2.03), Basis.IDENTITY, PackedVector2Array([Vector2(0.0, 0.05), Vector2(0.0, 0.085), Vector2(0.34, 0.085), Vector2(0.34, 0.05)]), PackedColorArray([STEEL]), 12)
	bumper.pipe(_line([Vector3(-0.52, 0.10, -2.12), Vector3(-0.44, 0.60, -2.02), Vector3(0.44, 0.60, -2.02), Vector3(0.52, 0.10, -2.12)]), 0.038, STEEL)
	bumper.mirrored = true
	bumper.block(Vector3(0.40, 0.02, -2.15), Vector3(0.08, 0.10, 0.08), Color(0.75, 0.10, 0.06, 0.8), Basis.IDENTITY, 0.02)
	bumper.lamp(Vector3(0.25, 0.68, -2.04), Vector3(0, 0.02, -1), 0.095, HEADLAMP, TRIM)
	bumper.mirrored = false
	var bar: CarForge = _start(forges, &"Part_Roof")
	bar.block(Vector3(0, 1.49, 0.26), Vector3(1.16, 0.03, 0.92), LIVERY, Basis.IDENTITY, 0.012)
	bar.block(Vector3(0, 1.52, -0.22), Vector3(1.14, 0.10, 0.10), TRIM, Basis.IDENTITY, 0.03)
	for i: int in 6:
		bar.lamp(Vector3(-0.475 + i * 0.19, 1.53, -0.29), Vector3(0, 0, -1), 0.075, AMBER if i == 0 or i == 5 else HEADLAMP, STEEL)
	for axle: AxleConfig in config.axles:
		for side: float in [-1.0, 1.0]:
			var guard: CarForge = _start(forges, StringName("Part_Fender_%s%s" % ["F" if axle.mount.z < 0.0 else "R", "L" if side < 0.0 else "R"]))
			_mudguard(guard, Vector3(side * 0.98, axle.mount.y - axle.rest_length * 0.52, axle.mount.z), axle.wheel_radius + 0.17, 0.26, -1.05, 1.05, TRIM)


# --- Monster truck -----------------------------------------------------------------------------------

static func _build_monster(forges: Dictionary[StringName, CarForge]) -> void:
	var f: CarForge = _start(forges, CHASSIS)
	FallbackVehicleMesh.build_shell(f, shape_of(&"monster"))
	f.block(Vector3(0, 0.66, 0), Vector3(1.30, 0.34, 4.3), TRIM, Basis.IDENTITY, 0.05)
	# Tube frame the body sits on.
	f.mirrored = true
	f.pipe(_line([Vector3(0.44, 0.40, -2.10), Vector3(0.46, 0.02, -1.25), Vector3(0.46, -0.04, 0.0), Vector3(0.46, 0.02, 1.25), Vector3(0.44, 0.40, 2.10)]), 0.062, ACCENT)
	f.pipe(_line([Vector3(0.46, -0.04, -0.55), Vector3(0.56, 0.44, -1.05), Vector3(0.62, 0.70, -1.60)]), 0.045, ACCENT)
	f.pipe(_line([Vector3(0.46, -0.04, 0.55), Vector3(0.56, 0.44, 1.05), Vector3(0.62, 0.70, 1.60)]), 0.045, ACCENT)
	f.pipe(_line([Vector3(0.46, -0.04, -0.55), Vector3(0.62, 0.44, 0.0), Vector3(0.46, -0.04, 0.55)]), 0.040, ACCENT)
	# Zoomie exhausts out of the bonnet's flanks.
	for i: int in 4:
		f.pipe(_line([Vector3(0.30, 1.12, -1.62 + i * 0.16), Vector3(0.52, 1.24, -1.58 + i * 0.16), Vector3(0.62, 1.42, -1.46 + i * 0.16)]), 0.032, CHROME, 7)
	f.block(Vector3(0.66, 0.90, -2.40), Vector3(0.34, 0.16, 0.10), TRIM, Basis(Vector3.UP, -0.15), 0.03)
	f.lamp(Vector3(0.58, 0.90, -2.46), Vector3(0.1, 0, -1), 0.070, HEADLAMP, CHROME)
	f.lamp(Vector3(0.75, 0.90, -2.43), Vector3(0.2, 0, -1), 0.070, HEADLAMP, CHROME)
	f.block(Vector3(0.84, 0.92, 2.35), Vector3(0.10, 0.26, 0.05), TAILLAMP, Basis.IDENTITY, 0.02)
	f.block(Vector3(1.02, 1.22, -0.52), Vector3(0.18, 0.16, 0.10), PLAIN, Basis(Vector3.UP, 0.15), 0.035)
	f.block(Vector3(0.92, 1.14, -0.52), Vector3(0.12, 0.03, 0.05), TRIM)
	# Cage in the bed.
	f.pipe(_line([Vector3(0.66, 0.84, 0.98), Vector3(0.64, 1.64, 0.94), Vector3(0.70, 1.10, 2.16)]), 0.045, STEEL)
	f.pipe(_line([Vector3(0.66, 0.86, 1.62), Vector3(0.64, 1.60, 0.98)]), 0.034, STEEL)
	f.pipe(_line([Vector3(0.0, 1.64, 0.94), Vector3(0.64, 1.64, 0.94)]), 0.045, STEEL)
	f.pipe(_line([Vector3(0.0, 1.10, 2.16), Vector3(0.70, 1.10, 2.16)]), 0.036, STEEL)
	f.mirrored = false
	f.lathe(Vector3(-0.30, -0.02, 0), Basis.IDENTITY, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.02, 0.20), Vector2(0.58, 0.20), Vector2(0.60, 0.0)]), PackedColorArray([DARK_STEEL]), 14)
	f.pipe(_line([Vector3(0, -0.10, 0), Vector3(0, -0.52, -1.62)]), 0.055, STEEL)
	f.pipe(_line([Vector3(0, -0.10, 0), Vector3(0, -0.52, 1.62)]), 0.055, STEEL)
	# Blower and scoop standing out of the bonnet.
	f.block(Vector3(0, 1.18, -1.36), Vector3(0.56, 0.18, 0.74), DARK_STEEL, Basis.IDENTITY, 0.04)
	f.block(Vector3(0, 1.32, -1.34), Vector3(0.40, 0.18, 0.56), CHROME, Basis.IDENTITY, 0.05)
	for i: int in 5:
		f.block(Vector3(0, 1.32, -1.56 + i * 0.11), Vector3(0.43, 0.15, 0.025), STEEL, Basis.IDENTITY, 0.008)
	f.block(Vector3(0, 1.50, -1.36), Vector3(0.46, 0.17, 0.42), PLAIN, Basis(Vector3.RIGHT, -0.10), 0.05)
	f.block(Vector3(0, 1.51, -1.58), Vector3(0.38, 0.11, 0.03), TRIM, Basis(Vector3.RIGHT, -0.10), 0.008)
	f.lathe(Vector3(-0.05, 1.22, -1.76), Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), PackedVector2Array([Vector2(-0.03, 0.0), Vector2(-0.03, 0.11), Vector2(0.03, 0.11), Vector2(0.03, 0.0)]), PackedColorArray([STEEL]), 12)
	f.block(Vector3(0, 0.90, -2.45), Vector3(0.78, 0.20, 0.05), TRIM)
	for i: int in 6:
		f.block(Vector3(-0.30 + i * 0.12, 0.90, -2.48), Vector3(0.03, 0.18, 0.03), CHROME, Basis.IDENTITY, 0.008)
	f.block(Vector3(0, 0.92, 2.38), Vector3(1.2, 0.20, 0.02), ACCENT, Basis.IDENTITY, 0.006)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.pipe(_line([Vector3(-0.92, 0.62, -2.30), Vector3(-0.74, 0.60, -2.62), Vector3(0.74, 0.60, -2.62), Vector3(0.92, 0.62, -2.30)]), 0.070, CHROME)
	bumper.pipe(_line([Vector3(-0.46, 0.60, -2.62), Vector3(-0.38, 0.32, -2.46), Vector3(0.38, 0.32, -2.46), Vector3(0.46, 0.60, -2.62)]), 0.050, CHROME)
	bumper.block(Vector3(0, 0.42, -2.42), Vector3(1.0, 0.03, 0.40), STEEL, Basis(Vector3.RIGHT, 0.6), 0.008)
	var bar: CarForge = _start(forges, &"Part_Roof")
	bar.pipe(_line([Vector3(-0.60, 1.60, 0.0), Vector3(-0.56, 1.88, -0.02), Vector3(0.56, 1.88, -0.02), Vector3(0.60, 1.60, 0.0)]), 0.032, CHROME)
	for i: int in 5:
		bar.lamp(Vector3(-0.44 + i * 0.22, 1.90, -0.09), Vector3(0, 0, -1), 0.098, HEADLAMP, CHROME)
	var tail: CarForge = _start(forges, &"Part_Bumper_R")
	tail.pipe(_line([Vector3(-0.90, 0.62, 2.24), Vector3(-0.72, 0.60, 2.50), Vector3(0.72, 0.60, 2.50), Vector3(0.90, 0.62, 2.24)]), 0.060, CHROME)
	# Two tall flags on whips.
	var flags: CarForge = _start(forges, &"Part_Spoiler")
	for side: float in [-1.0, 1.0]:
		flags.pipe(_line([Vector3(side * 0.86, 1.05, 2.20), Vector3(side * 0.88, 2.10, 2.30), Vector3(side * 0.88, 2.62, 2.42)]), 0.012, TRIM, 5)
		flags.triangle(Vector3(side * 0.88, 2.60, 2.42), Vector3(side * 0.88, 2.24, 2.34), Vector3(side * 0.90, 2.40, 2.96), ACCENT, Vector3(side * 2.0, 2.4, 2.5))
		flags.triangle(Vector3(side * 0.88, 2.60, 2.42), Vector3(side * 0.88, 2.24, 2.34), Vector3(side * 0.90, 2.40, 2.96), ACCENT, Vector3(0, 2.4, 2.5))


# --- Big rig -----------------------------------------------------------------------------------------

static func _build_bigrig(forges: Dictionary[StringName, CarForge], config: VehicleConfig) -> void:
	var f: CarForge = _start(forges, CHASSIS)
	FallbackVehicleMesh.build_shell(f, shape_of(&"bigrig"))
	f.block(Vector3(0, 0.40, -1.05), Vector3(1.10, 0.80, 3.60), TRIM, Basis.IDENTITY, 0.05)
	f.mirrored = true
	f.block(Vector3(0.42, 0.08, 0.10), Vector3(0.14, 0.24, 5.5), DARK_STEEL, Basis.IDENTITY, 0.03)
	# Bonnet lamps in pods, side vents, visor ends, mirrors on brackets.
	f.block(Vector3(0.86, 0.56, -2.72), Vector3(0.36, 0.20, 0.24), LIVERY, Basis(Vector3.UP, -0.12), 0.07)
	f.lamp(Vector3(0.79, 0.56, -2.85), Vector3(0.08, 0, -1), 0.078, HEADLAMP, CHROME)
	f.lamp(Vector3(0.95, 0.56, -2.83), Vector3(0.14, 0, -1), 0.078, HEADLAMP, CHROME)
	f.block(Vector3(0.79, 0.80, -1.60), Vector3(0.03, 0.16, 0.44), TRIM, Basis(Vector3.UP, 0.05), 0.01)
	f.pipe(_line([Vector3(0.96, 1.72, -0.70), Vector3(1.24, 1.70, -0.82), Vector3(1.24, 1.20, -0.82), Vector3(0.98, 1.16, -0.72)]), 0.016, CHROME, 6)
	f.block(Vector3(1.24, 1.45, -0.82), Vector3(0.20, 0.44, 0.07), PLAIN, Basis(Vector3.UP, 0.12), 0.03)
	# Chrome tanks with steps, then the stacks.
	f.pipe(_line([Vector3(0.80, -0.10, -1.10), Vector3(0.80, -0.10, 0.22)]), 0.26, CHROME, 16)
	for z: float in [-0.92, -0.44, 0.04]:
		f.lathe(Vector3(0.80, -0.10, z), Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), PackedVector2Array([Vector2(-0.03, 0.262), Vector2(-0.02, 0.272), Vector2(0.02, 0.272), Vector2(0.03, 0.262)]), PackedColorArray([DARK_STEEL]), 16)
	f.block(Vector3(0.98, 0.14, -0.50), Vector3(0.20, 0.035, 0.62), DARK_STEEL, Basis.IDENTITY, 0.01)
	f.pipe(_line([Vector3(0.70, 0.10, 0.92), Vector3(0.98, 0.16, 0.92), Vector3(0.98, 0.60, 0.92)]), 0.065, CHROME, 10)
	f.pipe(_line([Vector3(0.98, 0.56, 0.92), Vector3(0.98, 1.50, 0.92)]), 0.105, CHROME, 14)
	f.pipe(_line([Vector3(0.98, 1.46, 0.92), Vector3(0.98, 2.20, 0.92), Vector3(0.98, 2.36, 0.98)]), 0.070, CHROME, 12)
	f.block(Vector3(0.56, 0.20, 2.84), Vector3(0.40, 0.12, 0.05), TAILLAMP, Basis.IDENTITY, 0.015)
	f.block(Vector3(1.02, -0.36, 2.94), Vector3(0.48, 0.52, 0.02), TRIM, Basis.IDENTITY, 0.008)
	# Rack behind the cab.
	f.pipe(_line([Vector3(0.62, 0.20, 1.02), Vector3(0.62, 1.66, 1.00)]), 0.040, STEEL)
	f.pipe(_line([Vector3(0.62, 1.60, 1.00), Vector3(0.52, 0.24, 2.30)]), 0.038, STEEL)
	f.mirrored = false
	for y: float in [0.62, 1.12, 1.64]:
		f.pipe(_line([Vector3(-0.62, y, 1.01), Vector3(0.62, y, 1.01)]), 0.034, STEEL)
	# Coupling plate, deck plate, tail beam.
	f.lathe(Vector3(0, 0.27, 1.72), Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), PackedVector2Array([Vector2(-0.05, 0.0), Vector2(-0.05, 0.44), Vector2(0.0, 0.46), Vector2(0.03, 0.42), Vector2(0.03, 0.0)]), PackedColorArray([DARK_STEEL]), 18)
	f.block(Vector3(0, 0.215, 1.28), Vector3(0.92, 0.03, 0.60), STEEL, Basis.IDENTITY, 0.008)
	f.block(Vector3(0, 0.14, 2.80), Vector3(1.50, 0.22, 0.08), DARK_STEEL, Basis.IDENTITY, 0.03)
	# Tall grille.
	f.block(Vector3(0, 0.48, -2.99), Vector3(0.98, 0.72, 0.08), CHROME, Basis.IDENTITY, 0.04)
	f.block(Vector3(0, 0.48, -3.02), Vector3(0.86, 0.62, 0.05), TRIM, Basis.IDENTITY, 0.02)
	for i: int in 9:
		f.block(Vector3(-0.36 + i * 0.09, 0.48, -3.05), Vector3(0.028, 0.60, 0.02), CHROME, Basis.IDENTITY, 0.006)
	f.block(Vector3(0, 1.10, -2.55), Vector3(0.06, 0.10, 0.34), CHROME, Basis(Vector3.RIGHT, 0.12), 0.025)

	var bumper: CarForge = _start(forges, &"Part_Bumper_F")
	bumper.block(Vector3(0, -0.10, -3.06), Vector3(2.16, 0.32, 0.20), CHROME, Basis.IDENTITY, 0.07)
	bumper.block(Vector3(0, -0.30, -3.00), Vector3(1.7, 0.05, 0.30), DARK_STEEL, Basis(Vector3.RIGHT, 0.4), 0.012)
	bumper.pipe(_line([Vector3(-0.66, -0.04, -3.18), Vector3(-0.58, 0.92, -3.12), Vector3(0.58, 0.92, -3.12), Vector3(0.66, -0.04, -3.18)]), 0.046, CHROME)
	bumper.pipe(_line([Vector3(-0.62, 0.44, -3.16), Vector3(0.62, 0.44, -3.16)]), 0.036, CHROME)
	bumper.mirrored = true
	bumper.lamp(Vector3(0.88, -0.10, -3.18), Vector3(0.05, 0, -1), 0.085, AMBER, TRIM)
	bumper.lamp(Vector3(0.30, 0.24, -3.20), Vector3(0, 0, -1), 0.105, HEADLAMP, TRIM)
	bumper.mirrored = false
	var bar: CarForge = _start(forges, &"Part_Roof")
	bar.block(Vector3(0, 1.84, -0.94), Vector3(1.66, 0.05, 0.34), PLAIN, Basis(Vector3.RIGHT, 0.28), 0.02)
	bar.block(Vector3(0, 2.18, 0.30), Vector3(1.50, 0.26, 0.72), LIVERY, Basis(Vector3.RIGHT, 0.20), 0.08)
	bar.block(Vector3(0, 2.14, -0.36), Vector3(1.50, 0.10, 0.12), TRIM, Basis.IDENTITY, 0.03)
	for i: int in 6:
		bar.lamp(Vector3(-0.60 + i * 0.24, 2.17, -0.44), Vector3(0, 0, -1), 0.095, AMBER if i == 0 or i == 5 else HEADLAMP, CHROME)
	bar.mirrored = true
	bar.lathe(Vector3(0.40, 2.12, -0.62), Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), PackedVector2Array([Vector2(-0.22, 0.075), Vector2(-0.18, 0.045), Vector2(0.30, 0.025), Vector2(0.32, 0.0)]), PackedColorArray([CHROME]), 12)
	bar.mirrored = false
	for axle: AxleConfig in config.axles:
		if axle.mount.z < 0.0:
			continue
		for side: float in [-1.0, 1.0]:
			var guard: CarForge = _start(forges, StringName("Part_Fender_%s%s" % ["M" if axle.mount.z < 2.0 else "R", "L" if side < 0.0 else "R"]))
			_mudguard(guard, Vector3(side * axle.mount.x, axle.mount.y - axle.rest_length * 0.55, axle.mount.z), axle.wheel_radius + 0.13, 0.30, -0.72, 0.72, PLAIN)


# --- Wheels ------------------------------------------------------------------------------------------

## Knobbly tire on a wire wheel, the same from both sides.
static func build_bike_wheel(axle: AxleConfig, simple: bool) -> ArrayMesh:
	var r: float = axle.wheel_radius
	var w: float = axle.wheel_width * 0.5
	var f: CarForge = CarForge.new()
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([Vector2(-w * 0.55, r * 0.74), Vector2(-w * 0.95, r * 0.82), Vector2(-w * 0.80, r * 0.91), Vector2(-w * 0.3, r * 0.955),
		Vector2(w * 0.3, r * 0.955), Vector2(w * 0.80, r * 0.91), Vector2(w * 0.95, r * 0.82), Vector2(w * 0.55, r * 0.74)]), PackedColorArray([RUBBER]), 26)
	const LUGS: int = 26
	for i: int in LUGS:
		var turn: Basis = Basis(Vector3.RIGHT, TAU * i / LUGS)
		if i % 2 == 0:
			f.block(turn * Vector3(0, r * 0.965, 0), Vector3(w * 0.85, r * 0.07, r * 0.09), RUBBER, turn, 0.0)
		else:
			for side: float in [-1.0, 1.0]:
				f.block(turn * Vector3(side * w * 0.66, r * 0.93, 0), Vector3(w * 0.5, r * 0.09, r * 0.09), RUBBER, turn * Basis(Vector3.BACK, -side * 0.6), 0.0)
	f.lathe(Vector3.ZERO, Basis.IDENTITY, PackedVector2Array([Vector2(-w * 0.6, r * 0.76), Vector2(-w * 0.5, r * 0.69), Vector2(w * 0.5, r * 0.69), Vector2(w * 0.6, r * 0.76)]), PackedColorArray([ACCENT]), 26)
	f.pipe(PackedVector3Array([Vector3(-w * 1.05, 0, 0), Vector3(w * 1.05, 0, 0)]), r * 0.12, STEEL, 10)
	f.lathe(Vector3.RIGHT * w * 0.9, Basis.IDENTITY, PackedVector2Array([Vector2(-0.004, r * 0.22), Vector2(-0.004, r * 0.36), Vector2(0.004, r * 0.36), Vector2(0.004, r * 0.22)]), PackedColorArray([STEEL]), 16)
	var spokes: int = 10 if simple else 18
	for i: int in spokes:
		var angle: float = TAU * i / spokes
		var side: float = -1.0 if i % 2 == 0 else 1.0
		f.pipe(PackedVector3Array([Vector3(side * w * 0.8, cos(angle) * r * 0.10, sin(angle) * r * 0.10), Vector3(side * w * 0.2, cos(angle + 0.35) * r * 0.70, sin(angle + 0.35) * r * 0.70)]), 0.0045 if not simple else 0.007, STEEL, 3)
	return f.finish()
