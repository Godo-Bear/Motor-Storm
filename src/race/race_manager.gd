class_name RaceManager
extends Node
## Lap logic built on wide, ordered gates. Any path is legal: reaching a later gate, or the finish
## line, also counts the gates a shortcut missed. The line only counts for someone who really drove
## through enough gates since the last time, so circling around it gets nowhere. Wrecks count too, so
## exploding across the finish line works.

signal countdown_changed(seconds_left: int)
signal race_started
signal gate_passed(racer: RacerProgress, gate_index: int)
## Crossed the finish line after cutting too much of the lap; the lap goes on.
signal lap_refused(racer: RacerProgress, gates_missing: int)
signal lap_completed(racer: RacerProgress, time: float, is_best: bool)
signal race_finished(racer: RacerProgress, wrecked: bool)
signal out_of_bounds_changed(racer: RacerProgress, seconds_left: float)

const RANK_INTERVAL: int = 12
## Share of the checkpoints a lap must really go through.
const GATES_NEEDED: float = 0.5

enum State { IDLE, COUNTDOWN, RACING }

@export var countdown_seconds: int = 3

var state: State = State.IDLE
var racers: Array[RacerProgress] = []
var gates: Array[Dictionary] = []
var lap_count: int = 3
## Stunt sessions rank by points and have no gates to drive through.
var by_score: bool = false
## Race clock, for things that move with time.
var elapsed: float = 0.0

var _countdown: float = 0.0
var _limit: float = INF
var _grace: float = 3.0
var _route: TrackRoute
var _gate_along: PackedFloat32Array = PackedFloat32Array()
var _rank_timer: int = 0


func setup(track: TrackBuilder) -> void:
	lap_count = int(track.data["laps"])
	_limit = track.data["out_of_bounds"]["limit"]
	_grace = track.data["out_of_bounds"]["grace_time"]
	for row: Dictionary in track.data["gates"]:
		var forward: Vector3 = TrackBuilder.heading_vector(row["heading_deg"])
		gates.append({
			"name": row["name"], "center": Vector3(row["x"], 0, row["z"]),
			"forward": forward, "right": forward.cross(Vector3.UP), "half_width": row["half_width"],
			"both_ways": not gates.is_empty()})
		_gate_along.append(track.route.closest_distance(Vector3(row["x"], 0, row["z"])))
	_route = track.route


func add_racer(vehicle: VehicleController) -> RacerProgress:
	var racer: RacerProgress = RacerProgress.new(vehicle)
	racer.order = racers.size()
	racers.append(racer)
	return racer


## head_start shortens the countdown by the time the start signal spent travelling.
func start(with_countdown: bool = true, head_start: float = 0.0) -> void:
	for racer: RacerProgress in racers:
		racer.reset()
		racer.along = _route.closest_distance(racer.vehicle.global_position)
	elapsed = 0.0
	_rank()
	if with_countdown:
		state = State.COUNTDOWN
		_countdown = countdown_seconds - head_start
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
	elif state == State.RACING:
		elapsed += delta
	for racer: RacerProgress in racers:
		_update_racer(racer, delta)
	_rank_timer += 1
	if _rank_timer >= RANK_INTERVAL:
		_rank_timer = 0
		_rank()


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
	if by_score or racer.is_remote:
		return
	check_gates(racer, from, position)


## Counts whatever gate lies between two points of a drive. Checkpoints may come in any order; the
## furthest one reached decides the position in the race.
func check_gates(racer: RacerProgress, from: Vector3, to: Vector3) -> void:
	for index: int in gates.size():
		if racer.gates_driven.has(index) or not crosses_gate(gates[index], from, to):
			continue
		if index == 0:
			_reach_finish(racer)
			return
		racer.gates_driven.append(index)
		# Behind the furthest one: it helps the lap count, but nobody gains a place by it.
		if racer.next_gate > 0 and index >= racer.next_gate:
			_pass_gate(racer, index)
		return


func _reach_finish(racer: RacerProgress) -> void:
	var missing: int = gates_needed() - racer.gates_driven.size()
	if missing <= 0:
		_pass_gate(racer, 0)
	elif not racer.gates_driven.is_empty():
		# Back to the first checkpoint that was left out.
		racer.next_gate = 1
		while racer.gates_driven.has(racer.next_gate):
			racer.next_gate += 1
		racer.gates_passed = (racer.lap - 1) * gates.size() + racer.next_gate - 1
		lap_refused.emit(racer, missing)


## Checkpoints a lap needs, not counting the finish line.
func gates_needed() -> int:
	return ceili((gates.size() - 1) * GATES_NEEDED)


## Checkpoints work from both sides, since a shortcut may come at them backwards. The finish does not.
static func crosses_gate(gate: Dictionary, from: Vector3, to: Vector3) -> bool:
	var center: Vector3 = gate["center"]
	var forward: Vector3 = gate["forward"]
	var before: float = (from - center).dot(forward)
	var after: float = (to - center).dot(forward)
	if gate["both_ways"] and before > 0.0 and after <= 0.0:
		pass
	elif before >= 0.0 or after < 0.0:
		return false
	var crossing: Vector3 = from.lerp(to, before / (before - after))
	return absf((crossing - center).dot(gate["right"] as Vector3)) <= (gate["half_width"] as float)


func _pass_gate(racer: RacerProgress, index: int) -> void:
	racer.next_gate = (index + 1) % gates.size()
	# Gates that a shortcut missed count too, so everybody has the same number after a lap.
	racer.gates_passed = (racer.lap - 1) * gates.size() + (index if index > 0 else gates.size())
	gate_passed.emit(racer, index)
	if index != 0:
		return
	racer.gates_driven.clear()
	racer.last_lap = racer.lap_time
	var is_best: bool = racer.best_lap <= 0.0 or racer.lap_time < racer.best_lap
	if is_best:
		racer.best_lap = racer.lap_time
	racer.lap_time = 0.0
	lap_completed.emit(racer, racer.last_lap, is_best)
	if racer.lap >= lap_count:
		finish(racer)
	else:
		racer.lap += 1


func finish(racer: RacerProgress) -> void:
	if racer.finished:
		return
	racer.finished = true
	_rank()
	race_finished.emit(racer, racer.vehicle.is_wrecked())


## Progress reported by the machine that drives this car.
func report_remote(racer: RacerProgress, gates_passed: int, points: int) -> void:
	racer.score = points
	if racer.finished or by_score or gates_passed <= racer.gates_passed:
		return
	racer.gates_passed = gates_passed
	racer.next_gate = (1 + gates_passed) % gates.size()
	var lap: int = mini(1 + gates_passed / gates.size(), lap_count)
	if lap > racer.lap:
		racer.lap = lap
		racer.lap_time = 0.0


func finish_remote(racer: RacerProgress, time: float, best_lap: float, points: int) -> void:
	racer.total_time = time
	racer.best_lap = best_lap
	racer.score = points
	finish(racer)


func remove_racer(racer: RacerProgress) -> void:
	racers.erase(racer)
	_rank()


## Finished cars are ordered by time; the rest by gates passed, then distance to the next.
func _rank() -> void:
	for racer: RacerProgress in racers:
		racer.along = _route.follow(racer.vehicle.global_position, racer.along)
	var order: Array[RacerProgress] = racers.duplicate()
	order.sort_custom(func(a: RacerProgress, b: RacerProgress) -> bool:
		if by_score:
			return a.score > b.score if a.score != b.score else a.order < b.order
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			return a.total_time < b.total_time if a.total_time != b.total_time else a.order < b.order
		if a.gates_passed != b.gates_passed:
			return a.gates_passed > b.gates_passed
		return distance_to_gate(a) < distance_to_gate(b))
	for i: int in order.size():
		order[i].place = i + 1


## 0 at the start, 1 when the first car has finished.
func leader_progress() -> float:
	var best: float = 0.0
	for racer: RacerProgress in racers:
		var gate_gap: float = _route.distance_ahead(_gate_along[posmod(racer.next_gate - 1, gates.size())], _gate_along[racer.next_gate])
		var part: float = clampf(1.0 - distance_to_gate(racer) / maxf(gate_gap, 1.0), 0.0, 0.99)
		best = maxf(best, 1.0 if racer.finished else (racer.gates_passed + part) / (lap_count * gates.size()))
	return best


func last_gate_along(racer: RacerProgress) -> float:
	return _gate_along[posmod(racer.next_gate - 1, gates.size())]


func distance_to_gate(racer: RacerProgress) -> float:
	var ahead: float = _route.distance_ahead(racer.along, _gate_along[racer.next_gate])
	# Level with the gate but not through it yet reads as nearly a whole lap; treat it as arriving.
	return 0.0 if ahead > _route.length * 0.92 else ahead


## How far the racer has driven past a gate without going through it; 0 while on course.
func distance_past_missed_gate(racer: RacerProgress) -> float:
	var previous: float = _gate_along[posmod(racer.next_gate - 1, gates.size())]
	var segment: float = _route.distance_ahead(previous, _gate_along[racer.next_gate])
	return maxf(_route.distance_ahead(racer.along, _gate_along[racer.next_gate]) - segment, 0.0) if racer.gates_passed > 0 else 0.0


## Finishing order with times. Cars still racing get the time they are on course for.
func classification() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var total: float = lap_count * _route.length
	for racer: RacerProgress in racers:
		var time: float = racer.total_time
		if not racer.finished and not by_score:
			var gates_left: int = lap_count * gates.size() - racer.gates_passed
			var left: float = clampf((gates_left - 1) * _route.length / gates.size() + distance_to_gate(racer), 1.0, total)
			time += left / maxf((total - left) / maxf(time, 1.0), 12.0)
		rows.append({"id": racer.id, "name": racer.display_name, "color": racer.color, "is_player": racer.is_player,
			"place": racer.place, "time": time, "best_lap": racer.best_lap, "finished": racer.finished, "score": racer.score})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["place"] < b["place"])
	if by_score:
		return rows
	# An estimate may never undercut someone who placed ahead.
	for i: int in range(1, rows.size()):
		rows[i]["time"] = maxf(rows[i]["time"], (rows[i - 1]["time"] as float) + 0.2)
	return rows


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
