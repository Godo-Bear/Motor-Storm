class_name CarForge
extends RefCounted
## Builds one smooth, vertex-coloured mesh. Faces are oriented automatically, corners sharper than
## the crease angle stay crisp, and everything shares one material so a car costs few draw calls.

## Surface kinds understood by car.gdshader. LIVERY, ACCENT and PLAIN take their colour from the
## car's material, so one mesh serves every paint job.
enum Finish { LIVERY, ACCENT, TRIM, CABIN, PLAIN, GLASS, METAL, LAMP }

const FINISH_ALPHA: PackedFloat32Array = [1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.2]
const WELD: float = 1500.0

## Also emit a copy mirrored in X.
var mirrored: bool = false

var _corners: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()


static func tone(finish: Finish, color: Color = Color.BLACK) -> Color:
	return Color(color, FINISH_ALPHA[finish])


## Triangle facing away from `inside`.
func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
	_triangle(a, b, c, color, color, color, inside)


func _triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, inside: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.length_squared() < 0.0000000001:
		return
	if normal.dot(a + b + c - inside * 3.0) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		var swap_color: Color = cb
		cb = cc
		cc = swap_color
	_corners.append_array(PackedVector3Array([a, b, c]))
	_colors.append_array(PackedColorArray([ca, cb, cc]))
	if mirrored:
		const FLIP: Vector3 = Vector3(-1, 1, 1)
		_corners.append_array(PackedVector3Array([a * FLIP, c * FLIP, b * FLIP]))
		_colors.append_array(PackedColorArray([ca, cc, cb]))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, inside: Vector3) -> void:
	triangle(a, b, c, color, inside)
	triangle(a, c, d, color, inside)


## Skins a row of rings lying across Z. `colors` holds one colour per ring point.
func skin(rings: Array[PackedVector3Array], colors: Array[PackedColorArray], axis_y: float) -> void:
	for r: int in rings.size() - 1:
		var front: PackedVector3Array = rings[r]
		var back: PackedVector3Array = rings[r + 1]
		for i: int in front.size() - 1:
			var inside: Vector3 = Vector3(0, minf(axis_y, front[i].y), (front[i].z + back[i].z) * 0.5)
			_triangle(front[i], front[i + 1], back[i + 1], colors[r][i], colors[r][i + 1], colors[r + 1][i + 1], inside)
			_triangle(front[i], back[i + 1], back[i], colors[r][i], colors[r + 1][i + 1], colors[r + 1][i], inside)


## Closes a ring toward the car's centre plane.
func cap(ring: PackedVector3Array, color: Color, inside: Vector3) -> void:
	for i: int in ring.size() - 1:
		quad(ring[i], ring[i + 1], Vector3(0, ring[i + 1].y, ring[i + 1].z), Vector3(0, ring[i].y, ring[i].z), color, inside)


## Box with chamfered edges, so highlights catch along them.
func block(center: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY, chamfer: float = 0.02) -> void:
	var h: Vector3 = size * 0.5
	if chamfer <= 0.0:
		_plain_box(center, h, color, basis)
		return
	var c: float = minf(chamfer, minf(h.x, minf(h.y, h.z)) * 0.8)
	for axis: int in 3:
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var face: Array[Vector3] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = Vector3.ZERO
				p[axis] = h[axis] * side
				p[u] = (h[u] - c) * corner.x
				p[v] = (h[v] - c) * corner.y
				face.append(center + basis * p)
			quad(face[0], face[1], face[2], face[3], color, center)
		# Edge strips running along this axis.
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var strip: Array[Vector3] = []
				for end: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
					var p: Vector3 = Vector3.ZERO
					p[axis] = (h[axis] - c) * end.x
					p[u] = (h[u] - c * end.y) * su
					p[v] = (h[v] - c * (1.0 - end.y)) * sv
					strip.append(center + basis * p)
				quad(strip[0], strip[1], strip[2], strip[3], color, center)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				triangle(
					center + basis * Vector3(h.x * sx, (h.y - c) * sy, (h.z - c) * sz),
					center + basis * Vector3((h.x - c) * sx, h.y * sy, (h.z - c) * sz),
					center + basis * Vector3((h.x - c) * sx, (h.y - c) * sy, h.z * sz), color, center)


func _plain_box(center: Vector3, h: Vector3, color: Color, basis: Basis) -> void:
	for axis: int in 3:
		var u: Vector3 = basis[(axis + 1) % 3] * h[(axis + 1) % 3]
		var v: Vector3 = basis[(axis + 2) % 3] * h[(axis + 2) % 3]
		for side: float in [-1.0, 1.0]:
			var face: Vector3 = center + basis[axis] * h[axis] * side
			quad(face - u - v, face + u - v, face + u + v, face - u + v, color, center)


## Smooth pipe through any number of points, with mitred joints.
func pipe(points: PackedVector3Array, radius: float, color: Color, sides: int = 8, end_radius: float = -1.0) -> void:
	var count: int = points.size()
	var normal: Vector3 = Vector3.ZERO
	var previous: PackedVector3Array = PackedVector3Array()
	for i: int in count:
		var direction: Vector3 = (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		if normal == Vector3.ZERO:
			normal = direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			normal = (normal - direction * normal.dot(direction)).normalized()
		var other: Vector3 = direction.cross(normal)
		var r: float = radius if end_radius < 0.0 else lerpf(radius, end_radius, float(i) / (count - 1))
		var ring: PackedVector3Array = PackedVector3Array()
		for k: int in sides:
			var angle: float = TAU * k / sides
			ring.append(points[i] + (normal * cos(angle) + other * sin(angle)) * r)
		if i > 0:
			var inside: Vector3 = (points[i] + points[i - 1]) * 0.5
			for k: int in sides:
				var j: int = (k + 1) % sides
				quad(previous[k], previous[j], ring[j], ring[k], color, inside)
		if i == 0 or i == count - 1:
			var beyond: Vector3 = points[i] + direction * (0.1 if i == 0 else -0.1)
			for k: int in range(1, sides - 1):
				triangle(ring[0], ring[k], ring[k + 1], color, beyond)
		previous = ring


## Revolves (offset along axis, radius) pairs. Colours are per segment, last one repeats.
func lathe(origin: Vector3, basis: Basis, profile: PackedVector2Array, colors: PackedColorArray, sides: int) -> void:
	# The axis is basis.x. Faces point away from the profile's own middle line.
	var middle: Vector2 = Vector2.ZERO
	for p: Vector2 in profile:
		middle += p / profile.size()
	for i: int in sides:
		var a: float = TAU * i / sides
		var b: float = TAU * (i + 1) / sides
		var da: Vector3 = basis * Vector3(0, cos(a), sin(a))
		var db: Vector3 = basis * Vector3(0, cos(b), sin(b))
		var inside: Vector3 = origin + basis.x * middle.x + (da + db) * 0.5 * middle.y
		for k: int in profile.size() - 1:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			quad(origin + basis.x * p.x + da * p.y, origin + basis.x * p.x + db * p.y,
				origin + basis.x * q.x + db * q.y, origin + basis.x * q.x + da * q.y, colors[mini(k, colors.size() - 1)], inside)


func ball(center: Vector3, radii: Vector3, color_at: Callable, rings: int = 10, sides: int = 14) -> void:
	for r: int in rings:
		for s: int in sides:
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var pitch: float = PI * (r + step.x) / rings - PI * 0.5
				var yaw: float = TAU * (s + step.y) / sides
				corners.append(Vector3(cos(pitch) * sin(yaw), sin(pitch), -cos(pitch) * cos(yaw)))
			var middle: Vector3 = (corners[0] + corners[2]).normalized()
			quad(center + corners[0] * radii, center + corners[1] * radii, center + corners[2] * radii, center + corners[3] * radii, color_at.call(middle), center)


## Round lamp facing along `direction`.
func lamp(center: Vector3, direction: Vector3, radius: float, glow: Color, rim: Color) -> void:
	var x: Vector3 = direction.normalized()
	var y: Vector3 = x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var frame: Basis = Basis(x, y, x.cross(y))
	lathe(center, frame, PackedVector2Array([Vector2(-0.07, radius * 0.55), Vector2(-0.02, radius), Vector2(0.035, radius), Vector2(0.03, radius * 0.86), Vector2(0.015, radius * 0.84)]), PackedColorArray([rim]), 14)
	for i: int in 14:
		var a: float = TAU * i / 14
		var b: float = TAU * (i + 1) / 14
		triangle(center + x * 0.035, center + x * 0.012 + frame * Vector3(0, cos(a), sin(a)) * radius * 0.86,
			center + x * 0.012 + frame * Vector3(0, cos(b), sin(b)) * radius * 0.86, glow, center - x)


## Flat lettering lying in the plane of `basis` (X = reading direction, Y = up, Z = toward reader).
func lettering(text: String, center: Vector3, basis: Basis, height: float, color: Color) -> void:
	var letters: TextMesh = TextMesh.new()
	letters.font = load("res://assets/fonts/BarlowCondensed-BoldItalic.woff2")
	letters.font_size = 64
	letters.pixel_size = height / 46.0
	letters.depth = 0.0
	letters.curve_step = 6.0
	letters.text = text
	if letters.get_surface_count() == 0:
		return
	var arrays: Array = letters.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var middle: Vector3 = letters.get_aabb().get_center()
	var was_mirrored: bool = mirrored
	mirrored = false
	for i: int in range(0, indices.size(), 3):
		triangle(center + basis * (vertices[indices[i]] - middle), center + basis * (vertices[indices[i + 1]] - middle),
			center + basis * (vertices[indices[i + 2]] - middle), color, center - basis.z)
	mirrored = was_mirrored


## Merges a finished forge into this one.
func absorb(other: CarForge) -> void:
	_corners.append_array(other._corners)
	_colors.append_array(other._colors)


func is_empty() -> bool:
	return _corners.is_empty()


func finish(crease_deg: float = 40.0) -> ArrayMesh:
	var crease: float = cos(deg_to_rad(crease_deg))
	var count: int = _corners.size()
	var face_normals: PackedVector3Array = PackedVector3Array()
	var shared: Dictionary[Vector3i, PackedInt32Array] = {}
	var keys: Array[Vector3i] = []
	keys.resize(count)
	for i: int in range(0, count, 3):
		face_normals.append((_corners[i + 2] - _corners[i]).cross(_corners[i + 1] - _corners[i]))
		for k: int in 3:
			var key: Vector3i = Vector3i((_corners[i + k] * WELD).round())
			keys[i + k] = key
			if not shared.has(key):
				shared[key] = PackedInt32Array()
			shared[key].append(i / 3)
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var merged: Dictionary[Array, int] = {}
	for i: int in count:
		var own: Vector3 = face_normals[i / 3].normalized()
		var sum: Vector3 = Vector3.ZERO
		for face: int in shared[keys[i]]:
			if face_normals[face].normalized().dot(own) > crease:
				sum += face_normals[face]
		var normal: Vector3 = sum.normalized()
		var id: Array = [keys[i], Vector3i((normal * 40.0).round()), _colors[i]]
		if not merged.has(id):
			merged[id] = vertices.size()
			vertices.append(_corners[i])
			normals.append(normal)
			colors.append(_colors[i])
		indices.append(merged[id])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
