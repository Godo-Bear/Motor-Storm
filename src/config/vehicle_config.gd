class_name VehicleConfig
extends Resource
## Everything that makes one vehicle class different from another. The simulation reads only this.

enum VehicleClass { RALLY_CAR, DUNE_BUGGY, MOTORCYCLE, ATV, MONSTER_TRUCK, OFFROAD_TRUCK }

@export var id: StringName = &"vehicle"
@export var display_name: String = "Vehicle"
@export var vehicle_class: VehicleClass = VehicleClass.RALLY_CAR

@export_group("Art")
## Optional custom model (.glb/.tscn) following docs/ASSET_PIPELINE.md. Empty = procedural fallback.
@export var model_scene: PackedScene
@export var model_yaw_offset_deg: float = 0.0
## Read wheel pivot positions from the model instead of the axle data.
@export var use_model_wheel_pivots: bool = false
## A row of data/vehicles/classes.json or an uploaded model.
@export var body: StringName = &"buggy"
## Size of the built-in bodywork.
@export var art_scale: float = 1.0
@export var race_number: int = 7
@export var paint_color: Color = Color(1.0, 0.36, 0.05)
@export var trim_color: Color = Color(0.06, 0.07, 0.08)
@export var accent_color: Color = Color(0.95, 0.95, 0.9)

@export_group("Body")
@export var mass: float = 1200.0
@export var center_of_mass: Vector3 = Vector3(0, -0.2, 0.05)
@export var inertia: Vector3 = Vector3(2000, 2300, 850)
@export var gravity_scale: float = 1.35
@export var drag_area: float = 0.95
@export var downforce: float = 0.9
@export var hull_points: PackedVector3Array = PackedVector3Array()
@export var wheel_guard_radius: float = 0.34
@export var wheel_guard_height: float = -0.04
@export var chassis_friction: float = 0.35
@export var chassis_bounce: float = 0.12
## Bow wave in water: small vehicles push less of it aside.
@export var water_drag_scale: float = 1.0
## How hard this vehicle flattens lighter ones it drives over.
@export var crush_power: float = 1.0

@export_group("Presentation")
## Size of the boost flames.
@export var flame_scale: float = 1.0
## Chase camera distance and height.
@export var camera_scale: float = 1.0
@export var engine_pitch: float = 1.0

@export_group("Rivals")
## Corner speed of a computer driver in this vehicle, on top of what its tires allow.
@export var ai_pace: float = 1.0
@export var half_width: float = 1.1
## Too big to squeeze through shortcuts.
@export var ai_uses_shortcuts: bool = true

@export_group("Sockets")
@export var socket_exhaust: Vector3 = Vector3(0.32, 0.32, 2.0)
@export var socket_engine_heat: Vector3 = Vector3(0, 0.45, 1.35)
@export var socket_camera: Vector3 = Vector3(0, 0.9, 0.3)
@export var socket_driver: Vector3 = Vector3(0, 0.2, 0.15)

@export_group("Systems")
@export var axles: Array[AxleConfig] = []
@export var tires: TireConfig
@export var powertrain: PowertrainConfig
@export var steering: SteeringConfig
@export var air: AirControlConfig
@export var landing: LandingConfig
@export var heat: HeatBoostConfig
@export var damage: DamageConfig
## Two-wheelers only.
@export var balance: BalanceConfig


## How far the springs settle under the parked vehicle.
func parked_sag() -> float:
	var stiffness: float = 0.0
	for axle: AxleConfig in axles:
		stiffness += axle.spring_rate * axle.wheel_names.size()
	return mass * (ProjectSettings.get_setting("physics/3d/default_gravity") as float) * gravity_scale / stiffness


## Height of the front hubs relative to the vehicle's origin when it stands still.
func standing_hub_height() -> float:
	return axles[0].mount.y - axles[0].rest_length + parked_sag()


## Returns human-readable problems; empty means the config is usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if axles.is_empty():
		problems.append("%s: needs at least one axle" % id)
	for system: StringName in [&"tires", &"powertrain", &"steering", &"air", &"landing", &"heat", &"damage"]:
		if get(system) == null:
			problems.append("%s: missing '%s' resource" % [id, system])
	if mass <= 0.0:
		problems.append("%s: mass must be positive" % id)
	if hull_points.size() < 4:
		problems.append("%s: hull_points needs at least 4 points" % id)
	var drive: float = 0.0
	for axle: AxleConfig in axles:
		drive += axle.drive_share
		if axle.bump_stop_start >= axle.rest_length:
			problems.append("%s: bump_stop_start must be below rest_length" % id)
	if not axles.is_empty() and absf(drive - 1.0) > 0.01:
		problems.append("%s: axle drive_share values must add up to 1 (got %.2f)" % [id, drive])
	return problems
