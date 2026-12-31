class_name PresentationConfig
extends Resource
## Slow-motion beats and HUD options. Never read by the vehicle simulation.

@export var explosion_time_scale: float = 0.28
@export var explosion_slowmo_time: float = 0.75
@export var crash_time_scale: float = 0.5
@export var crash_slowmo_time: float = 0.4
@export var slowmo_recover_time: float = 0.35
@export var use_mph: bool = false
@export var max_gauge_rpm: float = 8200.0

@export_group("Automatic quality")
## Below this frame rate the automatic mode picks a lighter graphics level.
@export var minimum_fps: float = 52.0
@export var minimum_scale: float = 0.55
@export var quality_check_time: float = 1.5
@export var quality_settle_time: float = 2.5

@export_group("Weather")
@export var weather_particles: int = 420
