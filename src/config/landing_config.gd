class_name LandingConfig
extends Resource

@export var clean_max_angle_deg: float = 20.0
@export var sketchy_max_angle_deg: float = 42.0
## Vertical impact speeds (m/s) that downgrade an otherwise good landing.
@export var hard_impact_speed: float = 14.5
@export var fatal_impact_speed: float = 25.0
## Hops shorter than this are never graded.
@export var min_air_time: float = 0.3

@export_group("Clean")
@export var clean_min_air_time: float = 0.6
@export var clean_speed_bonus: float = 2.2
@export var clean_heat_bonus: float = 0.05

@export_group("Sketchy")
@export var bounce_ratio: float = 0.28
@export var max_bounce_speed: float = 4.0
@export var wobble_rate: float = 1.5
@export var instability_time: float = 0.9
@export var instability_grip: float = 0.62
@export var sketchy_damage: float = 0.08
