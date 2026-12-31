class_name StuntJudge
extends Node
## Scores one car: air time, flips, rolls, spins and drifts. Landing one trick after another raises
## the multiplier; a wreck throws it away. Numbers come from data/career/stunts.json.

signal trick(text: String, points: int, multiplier: int)
signal lost(points: int)
signal time_up

var vehicle: VehicleController
var rules: Dictionary
var score: int = 0
var multiplier: int = 1
var time_left: float = 0.0
var combo_left: float = 0.0
var drift_points: float = 0.0
var is_running: bool = false
var best_trick: String = ""
var best_points: int = 0

var _last_name: String = ""
var _overtime: float = 0.0


static func rate(flips: Vector3i, air_time: float, scoring: Dictionary) -> int:
	var points: float = air_time * float(scoring["air_per_second"])
	var axes: int = 0
	for axis: int in 3:
		var count: int = absi(flips[axis])
		if count == 0:
			continue
		axes += 1
		# The second flip in one jump is worth more than the first.
		points += float(scoring[["flip", "spin", "roll"][axis]]) * count * (1.0 + float(scoring["repeat_bonus"]) * (count - 1))
	return roundi(points * (1.0 + float(scoring["mixed_bonus"]) * maxi(axes - 1, 0)) / 10.0) * 10


static func medal_for(points: int, event: Dictionary) -> int:
	var medal: int = 0
	for target: Variant in event["targets"]:
		if points >= int(target):
			medal += 1
	return medal


func follow(target: VehicleController, scoring: Dictionary) -> void:
	vehicle = target
	rules = scoring
	vehicle.landed.connect(_on_landed)
	vehicle.crashed.connect(func(_cause: String) -> void: _lose())
	vehicle.exploded.connect(func(_origin: Vector3) -> void: _lose())


func begin(seconds: float) -> void:
	score = 0
	multiplier = 1
	combo_left = 0.0
	drift_points = 0.0
	time_left = seconds
	best_trick = ""
	best_points = 0
	_last_name = ""
	_overtime = 0.0
	is_running = true


func _physics_process(delta: float) -> void:
	if not is_running:
		return
	time_left -= delta
	_score_drift(delta)
	if combo_left > 0.0 and not vehicle.is_airborne() and drift_points <= 0.0:
		combo_left -= delta
		if combo_left <= 0.0:
			multiplier = 1
	if time_left > 0.0:
		return
	time_left = 0.0
	# Whatever is in the air when the horn goes still counts.
	if vehicle.is_airborne() and _overtime < float(rules["overtime"]):
		_overtime += delta
		return
	if drift_points > 0.0:
		_end_drift()
	is_running = false
	time_up.emit()


func _score_drift(delta: float) -> void:
	var speed: float = vehicle.linear_velocity.length()
	if vehicle.steering.is_drifting and not vehicle.is_wrecked() and speed > float(rules["drift_min_speed"]):
		drift_points += float(rules["drift_per_second"]) * delta * clampf(speed / 18.0, 0.6, 1.6)
	elif drift_points > 0.0 and not vehicle.is_airborne():
		_end_drift()


func _end_drift() -> void:
	var points: int = roundi(drift_points / 10.0) * 10
	drift_points = 0.0
	if points >= int(rules["drift_minimum"]):
		_bank("DRIFT", points)


func _on_landed(report: LandingReport) -> void:
	if not is_running or report.grade == LandingReport.Grade.BAD or report.air_time < float(rules["minimum_air"]):
		return
	var points: int = rate(report.flips, report.air_time, rules)
	var title: String = StuntTracker.describe(report.flips) if report.flips != Vector3i.ZERO else "BIG AIR"
	if report.grade == LandingReport.Grade.SKETCHY:
		points = roundi(points * float(rules["sketchy_scale"]) / 10.0) * 10
	_bank(title, points)


func _bank(title: String, points: int) -> void:
	# Doing the same thing over and over is worth less each time.
	if title == _last_name:
		points = roundi(points * float(rules["same_again_scale"]) / 10.0) * 10
	_last_name = title
	var gained: int = points * multiplier
	score += gained
	if gained > best_points:
		best_points = gained
		best_trick = title
	trick.emit(title, points, multiplier)
	if points >= int(rules["combo_minimum"]):
		multiplier = mini(multiplier + 1, int(rules["max_multiplier"]))
	combo_left = float(rules["combo_time"])


func _lose() -> void:
	if not is_running:
		return
	var pending: int = roundi(drift_points)
	drift_points = 0.0
	combo_left = 0.0
	if multiplier > 1 or pending > 0:
		lost.emit(pending)
	multiplier = 1
	_last_name = ""
