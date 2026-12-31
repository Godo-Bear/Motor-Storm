class_name AxleConfig
extends Resource
## One axle. Two wheel names = car axle; a single name = in-line wheel (motorcycles).

@export var wheel_names: Array[StringName] = [&"Wheel_FL", &"Wheel_FR"]
## Strut top, in vehicle space. X is the half-track and is mirrored for the left wheel.
@export var mount: Vector3 = Vector3(0.95, 0.08, -1.4)

@export_group("Wheel")
@export var wheel_radius: float = 0.47
@export var wheel_width: float = 0.34
@export var wheel_inertia: float = 2.0

@export_group("Suspension")
@export var rest_length: float = 0.52
@export var spring_rate: float = 26000.0
@export var bump_damping: float = 2200.0
@export var rebound_damping: float = 3400.0
## Compression (m) at which the progressive bump stop starts to act.
@export var bump_stop_start: float = 0.32
@export var bump_stop_rate: float = 900000.0
@export var anti_roll_rate: float = 9000.0
@export var max_load: float = 60000.0
## The same on top of another vehicle, whose bodywork gives way.
@export var max_load_on_vehicles: float = 10000.0

@export_group("Roles")
@export var max_steer_deg: float = 0.0
@export_range(0.0, 1.0) var drive_share: float = 0.5
@export var brake_torque: float = 2600.0
@export var handbrake_torque: float = 0.0
## Multiplies lateral grip on this axle while the handbrake is held (drift initiation).
@export_range(0.0, 1.0) var handbrake_grip: float = 1.0
@export var grip_scale: float = 1.0
