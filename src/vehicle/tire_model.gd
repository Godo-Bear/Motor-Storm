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


## Returns (longitudinal, lateral) force for the given slip state.
static func combined_force(slip_ratio: float, slip_tangent: float, load: float, tire: TireConfig, grip: float) -> Vector2:
	var normalised: Vector2 = Vector2(
		slip_ratio / tire.peak_slip_ratio,
		slip_tangent / tan(deg_to_rad(tire.peak_slip_angle_deg)))
	var magnitude: float = normalised.length()
	if magnitude < 0.00001:
		return Vector2.ZERO
	var force: float = grip_curve(magnitude, tire.slide_grip, tire.slide_falloff) * load * load_factor(load, tire) * grip
	return normalised / magnitude * force * Vector2(tire.mu_longitudinal, tire.mu_lateral)
