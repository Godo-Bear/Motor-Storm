class_name PowertrainConfig
extends Resource

## x = RPM, y = crank torque (Nm).
@export var torque_curve: PackedVector2Array = PackedVector2Array([Vector2(900, 330), Vector2(3200, 520), Vector2(5600, 560), Vector2(7600, 430), Vector2(8200, 0)])
@export var idle_rpm: float = 950.0
@export var redline_rpm: float = 7800.0
@export var launch_rpm: float = 3600.0
@export var gear_ratios: PackedFloat32Array = PackedFloat32Array([3.1, 2.1, 1.55, 1.2, 0.97])
@export var reverse_ratio: float = 3.0
@export var final_drive: float = 4.1
@export_range(0.0, 1.0) var efficiency: float = 0.88
@export var shift_up_rpm: float = 7100.0
@export var shift_down_rpm: float = 3700.0
@export var shift_time: float = 0.14
@export var shift_cooldown: float = 0.45
@export var engine_brake_torque: float = 70.0
## Nm per rad/s of wheel speed difference across an axle (limited-slip differential).
@export var differential_lock: float = 90.0
## 0..1 — how strongly engine torque is cut once driven wheels exceed the slip target.
@export_range(0.0, 1.0) var traction_assist: float = 0.5
@export var traction_slip_target: float = 0.35
@export var solver_substeps: int = 4
@export var rpm_response: float = 14.0
## Speed (m/s) under which holding brake selects reverse.
@export var reverse_engage_speed: float = 1.2
@export var max_reverse_speed: float = 13.0
