class_name BodyShape
extends RefCounted
## Profile curves of a car body along Z (nose = negative). All lines are (z, value) points joined
## smoothly, so a new body is a handful of numbers.

var nose: float = -2.05
var tail: float = 1.98
var belt: PackedVector2Array
## Bonnet and boot height on the centreline.
var deck: PackedVector2Array
var half_width: PackedVector2Array
var sill: float = -0.24
var arch_radius: float = 0.60
var arch_center_y: float = -0.17
var axles: PackedFloat32Array = PackedFloat32Array([-1.42, 1.38])
var flare: float = 0.07
var flare_reach: float = 0.11
## Radius of the rounded shoulder between flank and bonnet.
var shoulder: float = 0.07

## Greenhouse; empty roof = no cabin.
var roof: PackedVector2Array
var cabin_half: float = 0.80
var roof_half: float = 0.62
## Z spans of the sloping screens.
var windshield: Vector2 = Vector2.ZERO
var rear_glass: Vector2 = Vector2.ZERO
## Posts between the side windows.
var pillars: PackedFloat32Array = PackedFloat32Array()
## Shader details: see car.gdshader.
var door: Vector4 = Vector4.ZERO
var roundel: Vector3 = Vector3.ZERO
var livery: int = 0


## Catmull-Rom through unevenly spaced points, clamped at both ends.
static func line(points: PackedVector2Array, z: float) -> float:
	var n: int = points.size()
	if z <= points[0].x:
		return points[0].y
	if z >= points[n - 1].x:
		return points[n - 1].y
	var i: int = 0
	while points[i + 1].x < z:
		i += 1
	var a: Vector2 = points[i]
	var b: Vector2 = points[i + 1]
	var span: float = b.x - a.x
	var slope_a: float = (b.y - points[i - 1].y) / (b.x - points[i - 1].x) if i > 0 else (b.y - a.y) / span
	var slope_b: float = (points[i + 2].y - a.y) / (points[i + 2].x - a.x) if i + 2 < n else (b.y - a.y) / span
	# A flat neighbour keeps the line from overshooting.
	if (b.y - a.y) * slope_a <= 0.0:
		slope_a = 0.0
	if (b.y - a.y) * slope_b <= 0.0:
		slope_b = 0.0
	var t: float = (z - a.x) / span
	var t2: float = t * t
	var t3: float = t2 * t
	return a.y * (2.0 * t3 - 3.0 * t2 + 1.0) + slope_a * span * (t3 - 2.0 * t2 + t) + b.y * (3.0 * t2 - 2.0 * t3) + slope_b * span * (t3 - t2)


## Lower edge of the flank: the sill, lifted over the wheels.
func lower_edge(z: float) -> float:
	var edge: float = sill
	for axle: float in axles:
		var reach: float = absf(z - axle)
		if reach < arch_radius:
			edge = maxf(edge, arch_center_y + sqrt(arch_radius * arch_radius - reach * reach))
	return minf(edge, line(belt, z) - shoulder - 0.02)


func flank_x(z: float, y: float) -> float:
	var top: float = line(belt, z)
	var tuck: float = clampf((top - y) / maxf(top - sill, 0.1), 0.0, 1.0)
	var x: float = line(half_width, z) - 0.055 * tuck * tuck
	for axle: float in axles:
		var gap: float = Vector2(z - axle, y - arch_center_y).length() - arch_radius
		x += flare * exp(-pow(maxf(gap, 0.0) / flare_reach, 2.0))
	return x


## Half cross-section from the arch lip up over the shoulder to the centreline.
const FLANK_ROWS: int = 5
const CORNER_ROWS: int = 3
const DECK_ROWS: int = 5


func section(z: float) -> PackedVector3Array:
	var ring: PackedVector3Array = PackedVector3Array()
	var low: float = lower_edge(z)
	var top: float = line(belt, z)
	var crown: float = line(deck, z)
	var lip: float = flank_x(z, low)
	ring.append(Vector3(maxf(lip - 0.10, 0.0), low + 0.015, z))
	ring.append(Vector3(maxf(lip - 0.02, 0.0), low - 0.004, z))
	for i: int in FLANK_ROWS + 1:
		var y: float = lerpf(low + 0.02, top - shoulder, float(i) / FLANK_ROWS)
		ring.append(Vector3(flank_x(z, y), y, z))
	var edge: float = flank_x(z, top - shoulder)
	for i: int in range(1, CORNER_ROWS + 1):
		var angle: float = PI * 0.5 * i / CORNER_ROWS
		ring.append(Vector3(edge - shoulder * (1.0 - cos(angle)), top - shoulder + shoulder * sin(angle), z))
	var inner: float = edge - shoulder
	for i: int in range(1, DECK_ROWS + 1):
		var u: float = float(i) / DECK_ROWS
		ring.append(Vector3(inner * (1.0 - u), top + (crown - top) * sin(u * PI * 0.5), z))
	return ring


## Half cross-section of the cabin, belt line to roof centre.
const PILLAR_ROWS: int = 5
const ROOF_ROWS: int = 5


func cabin_section(z: float) -> PackedVector3Array:
	var ring: PackedVector3Array = PackedVector3Array()
	var base: float = minf(line(belt, z), line(deck, z)) - 0.05
	var height: float = line(roof, z)
	var share: float = clampf((height - base) / 0.5, 0.0, 1.0)
	var top_half: float = lerpf(cabin_half, roof_half, share)
	var bend: float = minf(0.09, maxf(height - base, 0.0) * 0.4)
	for i: int in PILLAR_ROWS + 1:
		var t: float = float(i) / PILLAR_ROWS
		ring.append(Vector3(lerpf(cabin_half, top_half, t), lerpf(base, height - bend, t), z))
	for i: int in range(1, 3):
		var angle: float = PI * 0.25 * i
		ring.append(Vector3(top_half - bend * (1.0 - cos(angle)), height - bend + bend * sin(angle), z))
	for i: int in range(1, ROOF_ROWS + 1):
		var u: float = float(i) / ROOF_ROWS
		ring.append(Vector3((top_half - bend) * (1.0 - u), height + 0.035 * share * sin(u * PI * 0.5), z))
	return ring


## Colours carrying each point's distance to the window edges, in units of 0.6 m.
func cabin_colors(z: float) -> PackedColorArray:
	const SCALE: float = 1.0 / 0.6
	var colors: PackedColorArray = PackedColorArray()
	var ring: PackedVector3Array = cabin_section(z)
	var slope: float = (line(roof, z + 0.02) - line(roof, z - 0.02)) / 0.04
	var lean: float = 1.0 / sqrt(1.0 + slope * slope)
	var post: float = INF
	for pillar: float in pillars:
		post = minf(post, absf(z - pillar))
	var along: float = 0.0
	for screen: Vector2 in [windshield, rear_glass]:
		along = maxf(along, minf(z - screen.x, screen.y - z) / lean)
	for i: int in ring.size():
		var top_edge: float
		var other: float
		if i < PILLAR_ROWS:
			top_edge = (line(roof, z) - ring[i].y) * lean
			other = minf(ring[i].y - ring[0].y, post + 0.035)
		else:
			top_edge = (ring[PILLAR_ROWS + 1].x - ring[i].x) + 0.02
			other = along
		colors.append(Color(clampf(top_edge * SCALE, 0.0, 1.0), clampf(other * SCALE, 0.0, 1.0), 0.0, CarForge.FINISH_ALPHA[CarForge.Finish.CABIN]))
	return colors


## Where to cut the body into rings: denser where the arches curve.
func stations() -> PackedFloat32Array:
	var cuts: PackedFloat32Array = PackedFloat32Array()
	for i: int in 15:
		cuts.append(lerpf(nose, tail, i / 14.0))
	for axle: float in axles:
		for i: int in 13:
			cuts.append(clampf(axle - arch_radius * cos(PI * i / 12.0) * 0.999, nose, tail))
	return _tidy(cuts)


func cabin_stations() -> PackedFloat32Array:
	var cuts: PackedFloat32Array = PackedFloat32Array([windshield.x, windshield.y, rear_glass.x, rear_glass.y])
	cuts.append_array(pillars)
	var from: float = roof[0].x
	var to: float = roof[roof.size() - 1].x
	for i: int in 25:
		cuts.append(lerpf(from, to, i / 24.0))
	return _tidy(cuts)


static func _tidy(cuts: PackedFloat32Array) -> PackedFloat32Array:
	cuts.sort()
	var result: PackedFloat32Array = PackedFloat32Array([cuts[0]])
	for z: float in cuts:
		if z - result[result.size() - 1] > 0.022:
			result.append(z)
	return result
