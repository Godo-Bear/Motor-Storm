class_name FallbackVehicleMesh
extends RefCounted
## High-visibility primitive buggy sized from the VehicleConfig. Used for any node a custom model
## does not provide, so gameplay never waits for art.


## Returns {"ChassisMesh": Mesh, "Part_*": Mesh...}; parts are the pieces that tear off in crashes.
static func build_chassis(config: VehicleConfig) -> Dictionary[StringName, Mesh]:
	var paint: Material = Materials.paint(config.paint_color)
	var trim: Material = Materials.paint(config.trim_color, 0.1, 0.7)
	var accent: Material = Materials.paint(config.accent_color, 0.0, 0.5)
	var steel: Material = Materials.paint(Color(0.42, 0.43, 0.45), 0.85, 0.35)
	var forge: MeshForge = MeshForge.new()

	forge.begin(paint)
	# Nose, tub and engine deck.
	forge.loft([
		MeshForge.section(-2.02, 0.3, 0.26, -0.06, 0.1, 0.04),
		MeshForge.section(-1.55, 0.44, 0.4, -0.2, 0.24),
		MeshForge.section(-0.85, 0.56, 0.5, -0.26, 0.38),
		MeshForge.section(-0.42, 0.76, 0.66, -0.28, 0.44)])
	for side: float in [-1.0, 1.0]:
		var pod: Array[PackedVector3Array] = []
		for row: Array in [[-0.45, 0.10, 0.44], [0.1, 0.17, 0.34], [0.75, 0.17, 0.36], [1.05, 0.10, 0.42]]:
			var ring: PackedVector3Array = MeshForge.section(row[0], row[1], row[1] * 0.75, -0.28, row[2], 0.03)
			for i: int in ring.size():
				ring[i].x += side * 0.68
			pod.append(ring)
		forge.loft(pod)
	forge.loft([
		MeshForge.section(0.72, 0.6, 0.5, -0.28, 0.5),
		MeshForge.section(1.25, 0.5, 0.42, -0.24, 0.42),
		MeshForge.section(1.7, 0.4, 0.34, -0.14, 0.26, 0.05)])

	forge.begin(accent)
	forge.box(Vector3(0, 0.415, -0.95), Vector3(0.16, 0.03, 1.1), Basis(Vector3.RIGHT, 0.17))
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(side * 0.845, 0.05, 0.3), Vector3(0.03, 0.26, 0.42))

	forge.begin(trim)
	forge.box(Vector3(0, -0.27, 0.05), Vector3(1.25, 0.06, 2.5))
	forge.box(Vector3(0, -0.02, 0.1), Vector3(1.2, 0.05, 1.2))
	# Seat, dash and wheel.
	forge.box(Vector3(0, 0.18, 0.55), Vector3(0.5, 0.62, 0.12), Basis(Vector3.RIGHT, -0.22))
	forge.box(Vector3(0, 0.0, 0.3), Vector3(0.5, 0.12, 0.5))
	forge.box(Vector3(0, 0.36, -0.38), Vector3(1.15, 0.16, 0.18))
	# Air intake over the engine.
	forge.box(Vector3(0, 0.62, 1.05), Vector3(0.42, 0.26, 0.5))

	forge.begin(steel)
	_build_cage(forge)
	# Engine block, headers and twin exhausts.
	forge.box(Vector3(0, 0.3, 1.45), Vector3(0.5, 0.36, 0.62))
	for side: float in [-1.0, 1.0]:
		for i: int in 3:
			forge.tube(Vector3(side * 0.24, 0.36, 1.25 + i * 0.18), Vector3(side * 0.36, 0.2, 1.35 + i * 0.18), 0.035, 6)
		var tip: Vector3 = config.socket_exhaust * Vector3(side, 1, 1)
		forge.tube(Vector3(side * 0.36, 0.18, 1.3), tip - Vector3(0, 0.06, 0.32), 0.06, 8)
		forge.tube(tip - Vector3(0, 0.06, 0.32), tip, 0.075, 8, 0.095)
	# Tow bar and rear guard.
	forge.path_tube(PackedVector3Array([Vector3(-0.62, -0.1, 1.75), Vector3(-0.55, 0.05, 2.0), Vector3(0.55, 0.05, 2.0), Vector3(0.62, -0.1, 1.75)]), 0.035)

	forge.begin(Materials.glow(Color(1.0, 0.1, 0.05), 1.6))
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(side * 0.42, 0.12, 2.02), Vector3(0.2, 0.06, 0.04))

	var result: Dictionary[StringName, Mesh] = {&"ChassisMesh": forge.finish()}
	result.merge(_build_parts(config, paint, trim, accent, steel))
	return result


static func _build_cage(forge: MeshForge) -> void:
	const R: float = 0.038
	for side: float in [-1.0, 1.0]:
		forge.path_tube(PackedVector3Array([
			Vector3(side * 0.62, 0.4, -0.45), Vector3(side * 0.5, 0.98, 0.0),
			Vector3(side * 0.5, 1.02, 0.68), Vector3(side * 0.44, 0.4, 1.6)]), R)
		forge.tube(Vector3(side * 0.62, -0.1, 0.72), Vector3(side * 0.5, 1.02, 0.68), R)
		forge.tube(Vector3(side * 0.74, 0.3, -0.4), Vector3(side * 0.6, 0.4, 0.7), R * 0.8)
	for bar: Array in [[0.5, 0.98, 0.0], [0.5, 1.02, 0.68], [0.62, 0.4, -0.45]]:
		forge.tube(Vector3(-bar[0], bar[1], bar[2]), Vector3(bar[0], bar[1], bar[2]), R)
	forge.tube(Vector3(-0.5, 1.02, 0.68), Vector3(0.6, 0.35, 0.72), R * 0.8)


static func _build_parts(config: VehicleConfig, paint: Material, trim: Material, accent: Material, steel: Material) -> Dictionary[StringName, Mesh]:
	var parts: Dictionary[StringName, Mesh] = {}
	var bumper: MeshForge = MeshForge.new()
	bumper.begin(steel)
	bumper.path_tube(PackedVector3Array([Vector3(-0.62, -0.02, -1.9), Vector3(-0.46, 0.0, -2.22), Vector3(0.46, 0.0, -2.22), Vector3(0.62, -0.02, -1.9)]), 0.045)
	bumper.path_tube(PackedVector3Array([Vector3(-0.32, 0.0, -2.2), Vector3(-0.28, 0.26, -2.06), Vector3(0.28, 0.26, -2.06), Vector3(0.32, 0.0, -2.2)]), 0.035)
	bumper.begin(trim)
	bumper.box(Vector3(0, -0.14, -2.02), Vector3(0.72, 0.03, 0.4), Basis(Vector3.RIGHT, 0.5))
	bumper.begin(Materials.glow(Color(1.0, 0.95, 0.8), 3.0))
	for side: float in [-1.0, 1.0]:
		bumper.tube(Vector3(side * 0.18, 0.13, -2.2), Vector3(side * 0.18, 0.13, -2.12), 0.085, 10)
	parts[&"Part_Bumper_F"] = bumper.finish()

	var roof: MeshForge = MeshForge.new()
	roof.begin(paint)
	roof.box(Vector3(0, 1.055, 0.34), Vector3(1.02, 0.035, 0.74), Basis(Vector3.RIGHT, -0.055))
	roof.begin(trim)
	roof.box(Vector3(0, 1.08, -0.02), Vector3(0.96, 0.1, 0.1))
	roof.begin(Materials.glow(Color(1.0, 0.95, 0.8), 3.0))
	for i: int in 4:
		roof.tube(Vector3(-0.36 + i * 0.24, 1.1, -0.12), Vector3(-0.36 + i * 0.24, 1.1, -0.05), 0.082, 10)
	parts[&"Part_Roof"] = roof.finish()

	var wing: MeshForge = MeshForge.new()
	wing.begin(paint)
	wing.box(Vector3(0, 0.98, 1.78), Vector3(1.5, 0.035, 0.42), Basis(Vector3.RIGHT, -0.2))
	wing.begin(accent)
	for side: float in [-1.0, 1.0]:
		wing.box(Vector3(side * 0.76, 0.97, 1.78), Vector3(0.03, 0.24, 0.5))
	wing.begin(steel)
	for side: float in [-1.0, 1.0]:
		wing.tube(Vector3(side * 0.36, 0.38, 1.55), Vector3(side * 0.4, 0.96, 1.76), 0.025, 6)
	parts[&"Part_Spoiler"] = wing.finish()

	for axle_index: int in config.axles.size():
		var axle: AxleConfig = config.axles[axle_index]
		for side: float in [-1.0, 1.0]:
			var fender: MeshForge = MeshForge.new()
			fender.begin(paint)
			var center: Vector3 = Vector3(side * axle.mount.x, axle.mount.y - axle.rest_length * 0.62, axle.mount.z)
			var radius: float = axle.wheel_radius + 0.2
			var previous: PackedVector3Array = PackedVector3Array()
			for k: int in 6:
				var angle: float = lerpf(-1.0, 1.05, k / 5.0)
				var out: Vector3 = Vector3(0, cos(angle), sin(angle))
				var ring: PackedVector3Array = PackedVector3Array()
				for corner: Vector2 in [Vector2(-0.19, 0.03), Vector2(0.19, 0.0), Vector2(0.19, -0.03), Vector2(-0.19, 0.0)]:
					ring.append(center + Vector3(corner.x * side, 0, 0) + out * (radius + corner.y))
				if side < 0.0:
					ring.reverse()
				if not previous.is_empty():
					fender.loft([previous, ring])
				previous = ring
			fender.begin(steel)
			fender.tube(center + Vector3(-side * 0.15, radius, 0), Vector3(side * 0.6, 0.2, center.z * 0.82), 0.025, 6)
			parts[StringName("Part_Fender_%s%s" % ["F" if axle.mount.z < 0.0 else "R", "L" if side < 0.0 else "R"])] = fender.finish()
	return parts


## Wheel mesh spinning around local X, outer face toward +X.
static func build_wheel(axle: AxleConfig, config: VehicleConfig) -> ArrayMesh:
	var r: float = axle.wheel_radius
	var w: float = axle.wheel_width * 0.5
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(Color(0.045, 0.043, 0.042), 0.0, 0.92))
	forge.lathe(PackedVector2Array([
		Vector2(-w * 0.75, r * 0.56), Vector2(-w, r * 0.72), Vector2(-w * 0.92, r * 0.9), Vector2(-w * 0.7, r * 0.955),
		Vector2(w * 0.7, r * 0.955), Vector2(w * 0.92, r * 0.9), Vector2(w, r * 0.72), Vector2(w * 0.75, r * 0.56)]), 20)
	const LUGS: int = 18
	for i: int in LUGS:
		var angle: float = TAU * i / LUGS
		for side: float in [-1.0, 1.0]:
			var a: float = angle + (TAU / LUGS * 0.5 if side > 0.0 else 0.0)
			var basis: Basis = Basis(Vector3.RIGHT, a) * Basis(Vector3.UP, side * 0.35)
			forge.box(Basis(Vector3.RIGHT, a) * Vector3(side * w * 0.5, r * 0.965, 0), Vector3(w * 0.92, r * 0.09, r * 0.17), basis)
	forge.begin(Materials.paint(config.accent_color, 0.55, 0.4))
	forge.lathe(PackedVector2Array([
		Vector2(-w * 0.7, 0.0), Vector2(-w * 0.7, r * 0.57), Vector2(w * 0.72, r * 0.58), Vector2(w * 0.72, r * 0.5),
		Vector2(w * 0.25, r * 0.44), Vector2(w * 0.35, 0.0)]), 16)
	forge.begin(Materials.paint(config.paint_color, 0.3, 0.4))
	for i: int in 5:
		var basis: Basis = Basis(Vector3.RIGHT, TAU * i / 5.0)
		forge.box(basis * Vector3(w * 0.48, r * 0.28, 0), Vector3(w * 0.35, r * 0.46, r * 0.13), basis)
	forge.begin(Materials.paint(config.trim_color, 0.6, 0.4))
	forge.tube(Vector3(w * 0.3, 0, 0), Vector3(w * 0.8, 0, 0), r * 0.13, 8)
	return forge.finish()


static func build_driver(config: VehicleConfig) -> ArrayMesh:
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(config.trim_color.lightened(0.12), 0.0, 0.8))
	forge.box(Vector3(0, 0.12, 0.12), Vector3(0.42, 0.44, 0.24), Basis(Vector3.RIGHT, -0.2))
	for side: float in [-1.0, 1.0]:
		forge.tube(Vector3(side * 0.22, 0.24, 0.1), Vector3(side * 0.24, 0.08, -0.18), 0.055, 6)
		forge.tube(Vector3(side * 0.24, 0.08, -0.18), Vector3(side * 0.12, 0.18, -0.4), 0.048, 6)
	forge.begin(Materials.paint(config.accent_color, 0.0, 0.25))
	forge.boulder(0.175, 3, Vector3(0.92, 1.0, 1.08))
	var helmet: ArrayMesh = forge.finish()
	return helmet


## Unit-length strut (along -Z) the adapter stretches between chassis and hub each tick.
static func build_link(radius: float, color: Color) -> ArrayMesh:
	var forge: MeshForge = MeshForge.new()
	forge.begin(Materials.paint(color, 0.6, 0.4))
	forge.tube(Vector3.ZERO, Vector3.FORWARD, radius, 6)
	return forge.finish()
