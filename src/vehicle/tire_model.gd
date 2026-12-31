class_name TireModel
extends RefCounted
## Pure combined-slip tire maths, kept static so it can be unit tested.


## Normalised force vs. normalised slip: rises to 1 at slip 1, then falls off to slide_grip.
static func grip_curve(slip: float, slide_grip: float, falloff: float) -> float:
	if slip < 1.0:
		return slip * (2.0 - slip)
	return lerpf(1.0, slide_grip, smoothstep(0.0, 1.0, (slip - 1.0) / falloff))


## Peak friction coefficient multiplier for the given load. More load = more force, but less than linearly.
static func load_factor(load: float, tire: TireConfig) -> float:
	if load <= 0.0:
		return 0.0
	return pow(load / tire.reference_load, -tire.load_sensitivity)


## Largest force this tire can carry right now, before friction coefficients.
static func capacity(load: float, tire: TireConfig, grip: float) -> float:
	return load * load_factor(load, tire) * grip


## Returns (longitudinal, lateral) force. Slip is in units of peaks: 1 = most grip.
static func combined_force(normalised: Vector2, limit: float, tire: TireConfig) -> Vector2:
	var magnitude: float = normalised.length()
	if magnitude < 0.00001:
		return Vector2.ZERO
	var force: float = grip_curve(magnitude, tire.slide_grip, tire.slide_falloff) * limit
	return Vector2(normalised.x * tire.mu_longitudinal, normalised.y * tire.mu_lateral) * (force / magnitude)
