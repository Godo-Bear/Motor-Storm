class_name AirControlConfig
extends Resource

## Zero grounded wheels for longer than this = airborne (hysteresis over bumps).
@export var airborne_delay: float = 0.12
@export var max_pitch_rate: float = 5.4
@export var max_yaw_rate: float = 3.0
@export var max_roll_rate: float = 5.6
@export var response: float = 7.0
@export var max_pitch_accel: float = 17.0
@export var max_yaw_accel: float = 9.0
@export var max_roll_accel: float = 18.0
@export var angular_damping: float = 1.5
## Gentle self-righting toward level when no air input is held. It never matches slopes for you.
## Spin damping while catching itself; angular_damping applies further from upright.
@export var auto_level_damping: float = 5.0
@export var auto_level_strength: float = 2.2
@export var auto_level_max_angle_deg: float = 50.0
## Rotation short of a full 360 that still counts as a completed flip on landing.
@export var stunt_tolerance_deg: float = 50.0
