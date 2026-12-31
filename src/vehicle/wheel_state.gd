class_name WheelState
extends RefCounted
## Live state of one wheel. Written by the solvers, read by visuals, VFX, audio and telemetry.

var name: StringName
var axle: AxleConfig
var axle_index: int = 0
var is_left: bool = false
## Strut top in vehicle space.
var mount: Vector3
## Opposite wheel on the same axle, or null for single-track vehicles.
var partner: WheelState

var grounded: bool = false
var contact_point: Vector3
var contact_normal: Vector3 = Vector3.UP
var collider: Object
var surface: SurfaceType
var water: WaterZone
## How worn the ground under this wheel is, 0..1.
var wear: float = 0.0
var water_depth: float = 0.0

var strut_length: float = 0.0
var compression: float = 0.0
var load: float = 0.0
var steer_angle: float = 0.0
var angular_velocity: float = 0.0
var spin_angle: float = 0.0
var slip_ratio: float = 0.0
var slip_angle: float = 0.0
## Combined slip in units of "peaks": above 1 the tire is sliding.
var slip_magnitude: float = 0.0
var slide_speed: float = 0.0
var longitudinal_force: float = 0.0
var lateral_force: float = 0.0


func reset() -> void:
	strut_length = axle.rest_length
	compression = 0.0
	load = 0.0
	angular_velocity = 0.0
	slip_ratio = 0.0
	slip_angle = 0.0
	slip_magnitude = 0.0
	slide_speed = 0.0
	grounded = false


## Wheel centre in vehicle space.
func hub_position() -> Vector3:
	return mount - Vector3.UP * strut_length
