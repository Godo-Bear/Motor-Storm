class_name MeshForge
extends RefCounted
## Small flat-shaded mesh toolkit used by every primitive fallback (vehicle, props, boulders).

var _tool: SurfaceTool = SurfaceTool.new()
var _mesh: ArrayMesh = ArrayMesh.new()
var _open: bool = false


## Starts a new material surface.
func begin(material: Material) -> void:
	_commit()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_material(material)
	_open = true


func finish() -> ArrayMesh:
	_commit()
	return _mesh


func _commit() -> void:
	if not _open:
		return
	_mesh = _tool.commit(_mesh)
	_tool.clear()
	_open = false


func triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	for point: Vector3 in [a, b, c]:
		_tool.set_normal(normal)
		_tool.add_vertex(point)


## Foliage face: UV.y carries height along the leaf for colour and wind sway.
func leaf_triangle(a: Vector3, b: Vector3, c: Vector3, root: float, tip: float) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		normal = -normal
	for corner: int in 3:
		_tool.set_normal(normal)
		_tool.set_uv(Vector2(0.0, tip if corner == 2 else root))
		_tool.add_vertex([a, b, c][corner])


func leaf_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: float, far: float) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		normal = -normal
	for corner: Array in [[a, near], [b, near], [c, far], [a, near], [c, far], [d, far]]:
		_tool.set_normal(normal)
		_tool.set_uv(Vector2(0.0, corner[1]))
		_tool.add_vertex(corner[0])


## Lumpy canopy ball with soft, outward-facing normals.
func leaf_blob(center: Vector3, radius: float, seed_value: int, squash: Vector3) -> void:
	const RINGS: int = 5
	const SIDES: int = 9
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.1
	var place: Callable = func(ring: int, side: int) -> Vector3:
		var pitch: float = PI * ring / RINGS - PI * 0.5
		var yaw: float = TAU * (side + 0.5 * (ring % 2)) / SIDES
		var d: Vector3 = Vector3(cos(pitch) * cos(yaw), sin(pitch), cos(pitch) * sin(yaw))
		return d * (1.0 + noise.get_noise_3dv(d * 1.7) * 0.6)
	for ring: int in RINGS:
		for side: int in SIDES:
			var a: Vector3 = place.call(ring, side)
			var b: Vector3 = place.call(ring, side + 1)
			var c: Vector3 = place.call(ring + 1, side + 1)
			var d: Vector3 = place.call(ring + 1, side)
			for point: Vector3 in [a, d, c, a, c, b]:
				_tool.set_normal(point.normalized())
				_tool.set_uv(Vector2(0.0, clampf(point.y * 0.5 + 0.5, 0.0, 1.0)))
				_tool.add_vertex(center + point * squash * radius)


## Flat outline (clockwise seen from +Z) given thickness along Z.
func prism(outline: PackedVector3Array, thickness: float) -> void:
	var front: PackedVector3Array = PackedVector3Array()
	var back: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in outline:
		front.append(point + Vector3.FORWARD * thickness * 0.5)
		back.append(point + Vector3.BACK * thickness * 0.5)
	loft([front, back])


## Corners in clockwise order seen from outside.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	triangle(a, b, c)
	triangle(a, c, d)


func box(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var h: Vector3 = size * 0.5
	loft([
		_box_ring(center, basis, h, -h.z),
		_box_ring(center, basis, h, h.z),
	])


func _box_ring(center: Vector3, basis: Basis, h: Vector3, z: float) -> PackedVector3Array:
	return PackedVector3Array([
		center + basis * Vector3(-h.x, h.y, z), center + basis * Vector3(h.x, h.y, z),
		center + basis * Vector3(h.x, -h.y, z), center + basis * Vector3(-h.x, -h.y, z)])


## Skins rings of equal point count, first ring at the front (-Z), points clockwise seen from behind.
func loft(rings: Array[PackedVector3Array], capped: bool = true) -> void:
	for r: int in rings.size() - 1:
		var front: PackedVector3Array = rings[r]
		var back: PackedVector3Array = rings[r + 1]
		var n: int = front.size()
		for i: int in n:
			var j: int = (i + 1) % n
			quad(front[i], front[j], back[j], back[i])
	if capped:
		_cap(rings[0], true)
		_cap(rings[rings.size() - 1], false)


func _cap(ring: PackedVector3Array, front: bool) -> void:
	for i: int in range(1, ring.size() - 1):
		if front:
			triangle(ring[0], ring[i + 1], ring[i])
		else:
			triangle(ring[0], ring[i], ring[i + 1])


## Chamfered cross-section for body panels at depth z.
static func section(z: float, half_bottom: float, half_top: float, y_bottom: float, y_top: float, chamfer: float = 0.07) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-half_top + chamfer, y_top, z), Vector3(half_top - chamfer, y_top, z),
		Vector3(half_top, y_top - chamfer, z), Vector3(half_bottom, y_bottom + chamfer, z),
		Vector3(half_bottom - chamfer, y_bottom, z), Vector3(-half_bottom + chamfer, y_bottom, z),
		Vector3(-half_bottom, y_bottom + chamfer, z), Vector3(-half_top, y_top - chamfer, z)])


func tube(from: Vector3, to: Vector3, radius: float, sides: int = 7, end_radius: float = -1.0) -> void:
	var axis: Vector3 = (to - from).normalized()
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(helper).normalized()
	var v: Vector3 = axis.cross(u)
	var tip: float = radius if end_radius < 0.0 else end_radius
	var a: PackedVector3Array = PackedVector3Array()
	var b: PackedVector3Array = PackedVector3Array()
	for i: int in sides:
		var angle: float = TAU * i / sides
		var offset: Vector3 = u * cos(angle) + v * sin(angle)
		a.append(from + offset * radius)
		b.append(to + offset * tip)
	loft([a, b])


func path_tube(points: PackedVector3Array, radius: float, sides: int = 7) -> void:
	for i: int in points.size() - 1:
		tube(points[i], points[i + 1], radius, sides)


## Revolves (x, radius) profile pairs around the X axis, profile running from -X to +X.
func lathe(profile: PackedVector2Array, sides: int) -> void:
	for i: int in sides:
		var a0: float = TAU * i / sides
		var a1: float = TAU * (i + 1) / sides
		for k: int in profile.size() - 1:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			var p0: Vector3 = Vector3(p.x, cos(a0) * p.y, sin(a0) * p.y)
			var p1: Vector3 = Vector3(p.x, cos(a1) * p.y, sin(a1) * p.y)
			var q0: Vector3 = Vector3(q.x, cos(a0) * q.y, sin(a0) * q.y)
			var q1: Vector3 = Vector3(q.x, cos(a1) * q.y, sin(a1) * q.y)
			if p.y > 0.0001:
				triangle(p0, q0, p1)
			if q.y > 0.0001:
				triangle(p1, q0, q1)


## Noise-displaced icosphere for boulders. Returns its points for a convex collider.
func boulder(radius: float, seed_value: int, squash: Vector3) -> PackedVector3Array:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.75
	var phi: float = (1.0 + sqrt(5.0)) * 0.5
	var corners: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1)]
	var faces: PackedInt32Array = PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var points: PackedVector3Array = PackedVector3Array()
	var place: Callable = func(direction: Vector3) -> Vector3:
		var d: Vector3 = direction.normalized()
		var bulge: float = 1.0 + noise.get_noise_3dv(d * 1.6) * 0.55
		# Quantising the bulge gives chipped, planar-looking faces.
		return d * squash * radius * (snappedf(bulge, 0.09))
	for f: int in range(0, faces.size(), 3):
		var a: Vector3 = corners[faces[f]].normalized()
		var b: Vector3 = corners[faces[f + 1]].normalized()
		var c: Vector3 = corners[faces[f + 2]].normalized()
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()
		for tri: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			var p: Vector3 = place.call(tri[0])
			var q: Vector3 = place.call(tri[1])
			var r: Vector3 = place.call(tri[2])
			triangle(p, r, q)
			points.append(p)
			points.append(q)
			points.append(r)
	return points
