class_name TireConfig
extends Resource

@export var compound_name: String = "All-Terrain"
@export var mu_longitudinal: float = 1.35
@export var mu_lateral: float = 1.3
## Slip ratio / slip angle at which the tire makes peak force.
@export var peak_slip_ratio: float = 0.16
@export var peak_slip_angle_deg: float = 9.0
## Fraction of peak grip left once the tire is fully sliding, and how many "peaks" it takes to get there.
@export_range(0.1, 1.0) var slide_grip: float = 0.74
@export var slide_falloff: float = 4.0
@export var reference_load: float = 4000.0
## Grip lost per doubling of load. This is what makes weight transfer matter.
@export var load_sensitivity: float = 0.12
## Below this speed (m/s) slip is measured against this floor so forces fade out at rest.
@export var low_speed_reference: float = 3.0
## How much soft ground (mud, sand, snow) and ruts hold the vehicle back.
@export var soft_ground_drag: float = 1.0
@export var rolling_resistance: float = 0.012
## Height above the contact patch where side force acts. Higher = less body roll, fewer rollovers.
@export var roll_center_height: float = 0.24
## Same idea for drive and brake force. Lower = more squat on launch and dive under braking.
@export var pitch_center_height: float = 0.05
## Per-surface multipliers on top of the surface matrix, e.g. {&"mud": 1.4} for mud tires.
@export var surface_grip_overrides: Dictionary[StringName, float] = {}
