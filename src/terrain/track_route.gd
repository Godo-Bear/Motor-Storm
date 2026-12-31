class_name TrackRoute
extends RefCounted
## Closed centreline sampled at even spacing. It shapes the terrain and gives navigation hints; it
## never constrains where vehicles may drive.

const SPACING: float = 2.0

var points: PackedVector3Array = PackedVector3Array()
var widths: PackedFloat32Array = PackedFloat32Array()
var banks: PackedFloat32Array = PackedFloat32Array()
var tangents: PackedVector2Array = PackedVector2Array()
var length: float = 0.0


## Control rows are [x, z, height, half_width, bank_deg]. Positive bank raises the left edge.
func _init(control: Array) -> void:
	var count: int = control.size()
	var dense: PackedVector3Array = PackedVector3Array()
	var dense_attributes: PackedVector2Array = PackedVector2Array()
	const SUBDIVISIONS: int = 40
	for i: int in count:
		var a: Array = control[(i - 1 + count) % count]
		var b: Array = control[i]
		var c: Array = control[(i + 1) % count]
		var d: Array = control[(i + 2) % count]
		for k: int in SUBDIVISIONS:
			var t: float = float(k) / SUBDIVISIONS
			dense.append(Vector3(
				cubic_interpolate(b[0], c[0], a[0], d[0], t),
				cubic_interpolate(b[2], c[2], a[2], d[2], t),
				cubic_interpolate(b[1], c[1], a[1], d[1], t)))
			var ease_t: float = smoothstep(0.0, 1.0, t)
			dense_attributes.append(Vector2(lerpf(b[3], c[3], ease_t), lerpf(b[4], c[4], ease_t)))
	var travelled: float = 0.0
	var next_at: float = 0.0
	for i: int in dense.size():
		var j: int = (i + 1) % dense.size()
		var segment: float = Vector2(dense[j].x - dense[i].x, dense[j].z - dense[i].z).length()
		while next_at < travelled + segment:
			var t: float = (next_at - travelled) / segment
			points.append(dense[i].lerp(dense[j], t))
			widths.append(lerpf(dense_attributes[i].x, dense_attributes[j].x, t))
			banks.append(lerpf(dense_attributes[i].y, dense_attributes[j].y, t))
			next_at += SPACING
		travelled += segment
	length = points.size() * SPACING
	for i: int in points.size():
		var before: Vector3 = points[(i - 1 + points.size()) % points.size()]
		var after: Vector3 = points[(i + 1) % points.size()]
		tangents.append(Vector2(after.x - before.x, after.z - before.z).normalized())


func index_at(along: float) -> int:
	return posmod(roundi(along / SPACING), points.size())


func position_at(along: float) -> Vector3:
	return points[index_at(along)]


func heading_at(along: float) -> Vector3:
	var tangent: Vector2 = tangents[index_at(along)]
	return Vector3(tangent.x, 0, tangent.y)


func radius_at(along: float) -> float:
	var before: Vector2 = tangents[index_at(along - 8.0)]
	var after: Vector2 = tangents[index_at(along + 8.0)]
	return 16.0 / maxf(absf(before.angle_to(after)), 0.001)


func closest_distance(position: Vector3) -> float:
	var best: float = INF
	var best_index: int = 0
	for i: int in points.size():
		var dx: float = points[i].x - position.x
		var dz: float = points[i].z - position.z
		var distance: float = dx * dx + dz * dz
		if distance < best:
			best = distance
			best_index = i
	return best_index * SPACING


## Cheap version of closest_distance for something that was at last_along a moment ago.
func follow(position: Vector3, last_along: float) -> float:
	const REACH: int = 22
	const LOST: float = 45.0
	var center: int = index_at(last_along)
	var count: int = points.size()
	var best: float = INF
	var best_index: int = center
	for offset: int in range(-REACH, REACH + 1):
		var i: int = posmod(center + offset, count)
		var dx: float = points[i].x - position.x
		var dz: float = points[i].z - position.z
		var distance: float = dx * dx + dz * dz
		if distance < best:
			best = distance
			best_index = i
	return best_index * SPACING if best < LOST * LOST else closest_distance(position)


## Metres right of the centreline.
func lateral_at(position: Vector3, along: float) -> float:
	var i: int = index_at(along)
	return (position.x - points[i].x) * -tangents[i].y + (position.z - points[i].z) * tangents[i].x


## Distance still to drive from one point of the lap to another.
func distance_ahead(from: float, to: float) -> float:
	return fposmod(to - from, length)
