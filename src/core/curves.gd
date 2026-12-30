class_name Curves
extends RefCounted
## Piecewise-linear curves stored as PackedVector2Array so they stay hand-editable in .tres files.


static func sample(points: PackedVector2Array, x: float) -> float:
	var n: int = points.size()
	if n == 0:
		return 0.0
	if x <= points[0].x:
		return points[0].y
	for i: int in range(1, n):
		if x <= points[i].x:
			var a: Vector2 = points[i - 1]
			var b: Vector2 = points[i]
			return lerpf(a.y, b.y, (x - a.x) / maxf(b.x - a.x, 0.000001))
	return points[n - 1].y


## Frame-rate independent exponential smoothing factor.
static func damp(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
