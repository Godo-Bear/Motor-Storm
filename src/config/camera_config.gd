class_name CameraConfig
extends Resource

@export_group("Chase")
@export var distance: float = 6.4
@export var height: float = 1.75
@export var look_height: float = 0.75
@export var look_ahead: float = 4.0
@export var position_rate: float = 14.0
@export var heading_rate: float = 5.0
## 0 = follow the nose, 1 = follow the direction of travel. Higher shows more of the car in a drift.
@export_range(0.0, 1.0) var velocity_heading_blend: float = 0.55
@export var speed_distance_gain: float = 1.5
@export var min_ground_clearance: float = 0.7

@export_group("FOV")
@export var base_fov: float = 66.0
@export var speed_fov: float = 16.0
@export var boost_fov: float = 11.0
@export var fov_rate: float = 4.5
@export var reference_speed: float = 50.0

@export_group("Airborne")
@export var air_distance_gain: float = 1.8
@export var air_height_gain: float = 1.1
## Aim point drop so the landing zone stays in frame.
@export var air_look_drop: float = 1.6

@export_group("Crash")
@export var crash_distance: float = 9.5
@export var crash_height: float = 3.6
@export var crash_orbit_rate: float = 0.65
@export var crash_fov: float = 58.0

@export_group("Shake")
@export var shake_decay: float = 2.6
@export var shake_max_offset: float = 0.32
@export var shake_max_roll_deg: float = 3.0
@export var shake_frequency: float = 21.0
@export var impact_shake_reference: float = 14.0
@export var boost_shake: float = 0.1
