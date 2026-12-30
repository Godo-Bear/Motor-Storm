class_name SteeringConfig
extends Resource

## x = speed (km/h), y = fraction of max steering lock available.
@export var speed_curve: PackedVector2Array = PackedVector2Array([Vector2(0, 1.0), Vector2(40, 0.8), Vector2(90, 0.5), Vector2(160, 0.32), Vector2(220, 0.26)])
@export var steer_rate: float = 5.0
@export var return_rate: float = 8.0
## Fraction of the body slip angle the front wheels automatically steer into.
@export_range(0.0, 1.0) var counter_steer_assist: float = 0.4
@export var counter_steer_min_speed: float = 6.0
## Yaw stabilisation, expressed as angular acceleration per rad/s.
@export var yaw_damping: float = 1.1
## Extra yaw acceleration from steering while drifting, so slides stay steerable.
@export var drift_yaw_assist: float = 2.4
@export var drift_slip_angle_deg: float = 12.0
@export var max_drift_angle_deg: float = 62.0
@export var drift_limit_strength: float = 6.0
