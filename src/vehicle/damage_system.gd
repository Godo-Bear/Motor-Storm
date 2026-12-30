class_name DamageSystem
extends RefCounted
## Turns unexplained velocity changes (collisions) into damage, detached parts and crashes.

var damage: float = 0.0
var stage: int = 0
## Velocity change caused by contacts within the current window.
var severity: float = 0.0
var rollover_timer: float = 0.0

var _config: DamageConfig
var _applied: float = 0.0


func _init(config: VehicleConfig) -> void:
	_config = config.damage


func reset() -> void:
	damage = 0.0
	stage = 0
	severity = 0.0
	rollover_timer = 0.0
	_applied = 0.0


## contact_change is the collision-only velocity change this tick. Returns the hit strength to
## report (0 = nothing worth reporting).
func step(contact_change: Vector3, contact_normal: Vector3, up: Vector3, delta: float) -> float:
	var strength: float = contact_change.length()
	var underside: float = clampf(contact_normal.dot(up), 0.0, 1.0)
	strength *= lerpf(1.0, _config.underside_scale, underside)
	severity = severity * exp(-delta / _config.severity_window) + strength
	if severity > _config.damage_speed:
		var wanted: float = (severity - _config.damage_speed) * _config.damage_per_speed
		if wanted > _applied:
			add_damage(wanted - _applied)
			_applied = wanted
	elif severity < _config.scrape_speed:
		_applied = 0.0
	return strength if strength > _config.scrape_speed else 0.0


func add_damage(amount: float) -> void:
	damage = clampf(damage + amount, 0.0, 1.0)
	stage = 0
	for threshold: float in _config.stage_thresholds:
		if damage >= threshold:
			stage += 1


func is_crash() -> bool:
	return severity >= _config.crash_speed or damage >= 1.0


func update_rollover(up: Vector3, touching: bool, speed: float, delta: float) -> bool:
	if touching and up.y < _config.rollover_up_dot and speed < 6.0:
		rollover_timer += delta
	else:
		rollover_timer = 0.0
	return rollover_timer > _config.rollover_time
