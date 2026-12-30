class_name SlowMotion
extends Node
## Presentation-only time dilation. Steps the engine clock on physics ticks so runs stay repeatable.

@export var config: PresentationConfig

var _hold: float = 0.0
var _scale: float = 1.0


func follow(vehicle: VehicleController) -> void:
	vehicle.exploded.connect(func(_origin: Vector3) -> void: play(config.explosion_time_scale, config.explosion_slowmo_time))
	vehicle.crashed.connect(func(_cause: String) -> void: play(config.crash_time_scale, config.crash_slowmo_time))
	vehicle.respawned.connect(func() -> void: play(1.0, 0.0))


func play(time_scale: float, real_seconds: float) -> void:
	_scale = time_scale
	_hold = real_seconds
	Engine.time_scale = time_scale


func _physics_process(_delta: float) -> void:
	if Engine.time_scale >= 1.0:
		return
	var real_delta: float = 1.0 / Engine.physics_ticks_per_second
	_hold -= real_delta
	if _hold <= 0.0:
		Engine.time_scale = minf(Engine.time_scale + (1.0 - _scale) * real_delta / config.slowmo_recover_time, 1.0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
