class_name SpeedProfile
extends RefCounted
## Fastest sensible speed at every point of the road, computed once and shared by all rivals.

const TOP_SPEED: float = 44.0
## Crests and ramps are taken no slower than this; a jump is still a jump.
const CREST_SPEED: float = 25.0
const CREST_ACCELERATION: float = 20.0

var speeds: PackedFloat32Array = PackedFloat32Array()
## Signed bend, positive = right, about -1..1.
var bends: PackedFloat32Array = PackedFloat32Array()


func _init(track: TrackBuilder, lateral_acceleration: float, braking: float, slowest: float) -> void:
	var route: TrackRoute = track.route
	var count: int = route.points.size()
	var heights: PackedFloat32Array = PackedFloat32Array()
	for point: Vector3 in route.points:
		heights.append(track.height_at(point.x, point.z))
	speeds.resize(count)
	bends.resize(count)
	for i: int in count:
		var along: float = i * TrackRoute.SPACING
		speeds[i] = clampf(sqrt(lateral_acceleration * route.radius_at(along)), slowest, TOP_SPEED)
		var before: Vector2 = route.tangents[route.index_at(along - 12.0)]
		var after: Vector2 = route.tangents[route.index_at(along + 12.0)]
		bends[i] = clampf(before.angle_to(after) * 1.6, -1.0, 1.0)
		const SPAN: int = 4
		var drop: float = (heights[i] * 2.0 - heights[posmod(i - SPAN, count)] - heights[(i + SPAN) % count]) / pow(SPAN * TrackRoute.SPACING, 2.0)
		if drop > 0.0:
			speeds[i] = minf(speeds[i], maxf(sqrt(CREST_ACCELERATION / drop), CREST_SPEED))
	# Two backward passes carry braking zones across the start line.
	for i: int in range(count * 2 - 1, -1, -1):
		var next: float = speeds[(i + 1) % count]
		speeds[i % count] = minf(speeds[i % count], sqrt(next * next + 2.0 * braking * TrackRoute.SPACING))
