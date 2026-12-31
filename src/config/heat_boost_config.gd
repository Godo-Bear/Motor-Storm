class_name HeatBoostConfig
extends Resource
## Heat is normalised: 0 = cold, 1 = engine explodes.

@export_group("Boost")
@export var boost_acceleration: float = 10.5
@export var boost_torque_multiplier: float = 1.3
## Thrust fades to zero between these speeds (m/s).
@export var boost_fade_start: float = 46.0
@export var boost_top_speed: float = 58.0
@export var airborne_thrust_scale: float = 0.55

@export_group("Heating")
@export var heat_rate: float = 0.082
## Extra heating at redline, and extra heating when the engine is already hot.
@export var rpm_heat_gain: float = 0.55
@export var hot_heat_gain: float = 0.9
@export var idle_heat_fraction: float = 0.0

@export_group("Cooling")
@export var cooling_rate: float = 0.075
@export var cooling_delay: float = 0.45
@export var airflow_cooling: float = 0.045
@export var airflow_reference_speed: float = 40.0
## Multiplies a water body's own cooling rate.
@export var water_cooling_scale: float = 1.0

@export_group("Thresholds")
@export_range(0.0, 1.0) var warning_threshold: float = 0.8
@export_range(0.0, 1.0) var alarm_threshold: float = 0.95
@export_range(0.0, 1.0) var respawn_heat: float = 0.25

@export_group("Explosion")
@export var explosion_forward_speed: float = 9.0
@export var explosion_up_speed: float = 9.5
@export var explosion_spin: Vector3 = Vector3(5.5, 1.4, 2.6)
@export var explosion_radius: float = 11.0
@export var explosion_impulse: float = 9000.0

@export_group("Stunts")
@export var stunt_heat_dump: float = 0.22
## The same for driving over somebody.
@export var crush_heat_dump: float = 0.15
