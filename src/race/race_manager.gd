class_name RaceManager
extends Node
## Lap logic built on wide, ordered gates. Any path between gates is legal. Wrecks count too, so
## exploding across the finish line works.

signal countdown_changed(seconds_left: int)
signal race_started
signal gate_passed(racer: RacerProgress, gate_index: int)
signal lap_completed(racer: RacerProgress, time: float, is_best: bool)
signal race_finished(racer: RacerProgress, wrecked: bool)
signal out_of_bounds_changed(racer: RacerProgress, seconds_left: float)

enum State { IDLE, COUNTDOWN, RACING }

@export var countdown_seconds: int = 3

var state: State = State.IDLE
var racers: Array[RacerProgress] = []
var gates: Array[Dictionary] = []
var lap_count: int = 3

var _countdown: float = 0.0
var _limit: float = INF
var _grace: float = 3.0


func setup(track: TrackBuilder) -> void:
	lap_count = int(track.data["laps"])
	_limit = track.data["out_of_bounds"]["limit"]
	_grace = track.data["out_of_bounds"]["grace_time"]
	for row: Dictionary in track.data["gates"]:
		var forward: Vector3 = TrackBuilder.heading_vector(row["heading_deg"])
		gates.append({
			"name": row["name"], "center": Vector3(row["x"], 0, row["z"]),
			"forward": forward, "right": forward.cross(Vector3.UP), "half_width": row["half_width"]})


func add_racer(vehicle: VehicleController) -> RacerProgress:
	var racer: RacerProgress = RacerProgress.new(vehicle)
	racers.append(racer)
	return racer


func start(with_countdown: bool = true) -> void:
	for racer: RacerProgress in racers:
		racer.reset()
	if with_countdown:
		state = State.COUNTDOWN
		_countdown = countdown_seconds
		_set_controls(false)
		countdown_changed.emit(countdown_seconds)
	else:
		_go()


func _go() -> void:
	state = State.RACING
	_set_controls(true)
	race_started.emit()


func _set_controls(enabled: bool) -> void:
	for racer: RacerProgress in racers:
		racer.vehicle.controls_enabled = enabled


func _physics_process(delta: float) -> void:
	if state == State.COUNTDOWN:
		var before: int = ceili(_countdown)
		_countdown -= delta
		var after: int = ceili(_countdown)
		if _countdown <= 0.0:
			countdown_changed.emit(0)
			_go()
		elif after != before:
			countdown_changed.emit(after)
	for racer: RacerProgress in racers:
		_update_racer(racer, delta)


func _update_racer(racer: RacerProgress, delta: float) -> void:
	var position: Vector3 = racer.vehicle.global_position
	var from: Vector3 = racer.last_position
	racer.last_position = position
	_check_bounds(racer, position, delta)
	if racer.skip_segment:
		racer.skip_segment = false
		return
	if state != State.RACING or racer.finished:
		return
	racer.lap_time += delta
	racer.total_time += delta
	if crosses_gate(gates[racer.next_gate], from, position):
		_pass_gate(racer)


static func crosses_gate(gate: Dictionary, from: Vector3, to: Vector3) -> bool:
	var center: Vector3 = gate["center"]
	var forward: Vector3 = gate["forward"]
	var before: float = (from - center).dot(forward)
	var after: float = (to - center).dot(forward)
	if before >= 0.0 or after < 0.0:
		return false
	var crossing: Vector3 = from.lerp(to, before / (before - after))
	return absf((crossing - center).dot(gate["right"] as Vector3)) <= (gate["half_width"] as float)


func _pass_gate(racer: RacerProgress) -> void:
	var index: int = racer.next_gate
	racer.next_gate = (index + 1) % gates.size()
	racer.gates_passed += 1
	gate_passed.emit(racer, index)
	if index != 0:
		return
	racer.last_lap = racer.lap_time
	var is_best: bool = racer.best_lap <= 0.0 or racer.lap_time < racer.best_lap
	if is_best:
		racer.best_lap = racer.lap_time
	racer.lap_time = 0.0
	lap_completed.emit(racer, racer.last_lap, is_best)
	if racer.lap >= lap_count:
		racer.finished = true
		race_finished.emit(racer, racer.vehicle.is_wrecked())
	else:
		racer.lap += 1


## Only the extreme map edge recovers the player, after a grace period.
func _check_bounds(racer: RacerProgress, position: Vector3, delta: float) -> void:
	var outside: bool = maxf(absf(position.x), absf(position.z)) > _limit or position.y < -30.0
	if not outside:
		if racer.out_of_bounds_time > 0.0:
			racer.out_of_bounds_time = 0.0
			out_of_bounds_changed.emit(racer, 0.0)
		return
	racer.out_of_bounds_time += delta
	out_of_bounds_changed.emit(racer, maxf(_grace - racer.out_of_bounds_time, 0.0))
	if racer.out_of_bounds_time >= _grace:
		racer.out_of_bounds_time = 0.0
		out_of_bounds_changed.emit(racer, 0.0)
		racer.vehicle.respawn()
