class_name RivalInput
extends InputProvider
## Rival brain. It only produces an InputFrame, so rivals obey the same physics and heat as the player.

const DECISION_INTERVAL: int = 4
const STEER_GAIN: float = 2.3
const PANIC_HEAT: float = 0.85
const THIRSTY_HEAT: float = 0.65
const STUCK_TIME: float = 1.6
const REVERSE_TIME: float = 1.3
## Without this much progress in this time the rival asks for a reset, e.g. when lost in the woods.
const LOST_TIME: float = 9.0
const LOST_DISTANCE: float = 12.0
## Off the main road the rival drives between these speeds, slower the sharper the turn.
const DETOUR_FAST: float = 25.0
const DETOUR_SLOW: float = 11.0
const DETOUR_TIME: float = 22.0
const DETOUR_BRAKING: float = 5.0
const MISSED_GATE: float = 60.0
## Wrecking this often around one spot sends the car back to its last gate to try again.
const TRAP_WRECKS: int = 3
const TRAP_RADIUS: float = 45.0
const TRAP_RUN_UP: float = 14.0
## A row of old cars counts as passed this far behind its last one.
const JUNK_BEHIND: float = 4.0
## Seconds between looks for the next row.
const JUNK_LOOK: float = 0.15

@export var config: RivalConfig

var track: TrackBuilder
var profile: SpeedProfile
var race: RaceManager
var junk: JunkYard
var racer: RacerProgress
## Event difficulty: multiplies pace.
var skill: float = 1.0

var _frame: InputFrame = InputFrame.new()
var _since_decision: int = DECISION_INTERVAL
var _along: float = -1.0
var _lane: float = 0.0
var _bursting: bool = false
var _stuck: float = 0.0
var _reversing: float = 0.0
var _rescues: int = 0
var _mark: float = 0.0
var _mark_age: float = 0.0
var _junk_row: JunkYard.Row
var _junk_wait: float = 0.0
var _wants_junk: bool = false
var _detours: Array[Dictionary] = []
var _waypoints: PackedVector2Array = PackedVector2Array()
var _waypoint: int = 0
var _detour_age: float = 0.0
var _detour_failures: int = 0
var _trap: Vector3
var _trap_wrecks: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func prepare(for_track: TrackBuilder, speeds: SpeedProfile, manager: RaceManager, progress: RacerProgress, seed_value: int) -> void:
	track = for_track
	profile = speeds
	race = manager
	racer = progress
	_rng.seed = seed_value
	for row: Dictionary in track.data.get("detours", []):
		var points: PackedVector2Array = PackedVector2Array()
		for point: Array in row["points"]:
			points.append(Vector2(point[0], point[1]))
		var entry: float = track.route.closest_distance(Vector3(points[0].x, 0, points[0].y))
		_detours.append({"kind": row["kind"], "entry": entry, "points": points, "considered": false, "index": _detours.size()})
	racer.vehicle.respawned.connect(_forget)


func _forget() -> void:
	_along = -1.0
	_resume_detour()
	_stuck = 0.0
	_reversing = 0.0
	_bursting = false
	if race.state != RaceManager.State.RACING or racer.vehicle.input_provider != self:
		return
	var here: Vector3 = racer.vehicle.global_position
	_trap_wrecks = _trap_wrecks + 1 if here.distance_to(_trap) < TRAP_RADIUS else 1
	if _trap_wrecks == 1:
		_trap = here
	elif _trap_wrecks > TRAP_WRECKS:
		_trap_wrecks = 0
		_waypoints = PackedVector2Array()
		var along: float = race.last_gate_along(racer) + TRAP_RUN_UP
		var road: Transform3D = Transform3D(Basis.looking_at(track.route.heading_at(along)), track.route.position_at(along))
		racer.vehicle.place(track.sampler.settle_on_ground(road, racer.vehicle.ride_height()))


## A wreck halfway through a shortcut leaves the car near it: rejoin the line, but give up after
## the second failure.
func _resume_detour() -> void:
	_detour_failures += 1
	if _waypoint >= _waypoints.size() or _detour_failures > 1:
		_waypoints = PackedVector2Array()
		return
	var here: Vector2 = Vector2(racer.vehicle.global_position.x, racer.vehicle.global_position.z)
	var best: float = INF
	for i: int in _waypoints.size() - 1:
		var gap: float = here.distance_to(Geometry2D.get_closest_point_to_segment(here, _waypoints[i], _waypoints[i + 1]))
		if gap < best:
			best = gap
			_waypoint = i + 1 if gap < 5.0 else i


func _start_detour(points: PackedVector2Array) -> void:
	_waypoints = points
	_waypoint = 0
	_detour_age = 0.0
	_detour_failures = 0


## Speed that still allows braking for the turn at the next waypoint.
func _detour_speed(position: Vector3) -> float:
	var here: Vector2 = Vector2(position.x, position.z)
	var point: Vector2 = _waypoints[_waypoint]
	if _waypoint + 1 >= _waypoints.size():
		return DETOUR_FAST
	var turn: float = absf((point - here).angle_to(_waypoints[_waypoint + 1] - point))
	var corner: float = lerpf(DETOUR_FAST, DETOUR_SLOW, clampf(turn, 0.0, 1.0))
	return minf(DETOUR_FAST, sqrt(corner * corner + 2.0 * DETOUR_BRAKING * maxf(here.distance_to(point) - 11.0, 0.0)))


## Same rule as for the player: a missed gate must be driven through before anything else counts.
func _go_back_for_gate() -> void:
	if race.distance_past_missed_gate(racer) < MISSED_GATE:
		return
	var gate: Dictionary = race.gates[racer.next_gate]
	var center: Vector3 = gate["center"]
	var forward: Vector3 = gate["forward"]
	_start_detour(PackedVector2Array([
		Vector2(center.x - forward.x * 22.0, center.z - forward.z * 22.0), Vector2(center.x + forward.x * 14.0, center.z + forward.z * 14.0)]))


func poll(tick: int, vehicle: VehicleController, delta: float) -> InputFrame:
	_since_decision += vehicle.simulation_interval
	if _since_decision >= DECISION_INTERVAL:
		_decide(vehicle, delta * _since_decision / vehicle.simulation_interval)
		_since_decision = 0
	_frame.tick = tick
	return _frame


func _decide(vehicle: VehicleController, delta: float) -> void:
	var position: Vector3 = vehicle.global_position
	var speed: float = vehicle.linear_velocity.length()
	_along = track.route.follow(position, _along) if _along >= 0.0 else track.route.closest_distance(position)
	_frame.reset = false
	_frame.handbrake = false
	if _recover(vehicle, speed, delta):
		return

	# Slick ground costs corner speed and braking alike, so rivals drive to the weather.
	var caution: float = track.sampler.weather_grip
	var pace: float = config.pace * skill * caution
	var target: Vector3
	var target_speed: float
	if _waypoint >= _waypoints.size():
		_go_back_for_gate()
	if _waypoint < _waypoints.size():
		_detour_age += delta
		if _detour_age > DETOUR_TIME:
			_waypoint = _waypoints.size() - 1
		var point: Vector2 = _waypoints[_waypoint]
		target = Vector3(point.x, position.y, point.y)
		var offset: Vector3 = target - position
		if offset.length() < 11.0 or offset.dot(vehicle.linear_velocity) < 0.0 and offset.length() < 24.0:
			_waypoint += 1
		target_speed = _detour_speed(position) if _waypoint < _waypoints.size() else DETOUR_FAST
	else:
		_consider_detours(vehicle)
		_choose_lane(vehicle, delta)
		var reach: float = 8.0 + speed * 0.5
		target = track.route.position_at(_along + reach) + track.route.heading_at(_along + reach).cross(Vector3.UP) * _lane
		target_speed = profile.speeds[track.route.index_at(_along + speed * 0.12)] * pace

	var local: Vector3 = vehicle.global_transform.affine_inverse() * target
	var angle: float = atan2(local.x, -local.z)
	if _waypoint < _waypoints.size():
		target_speed = minf(target_speed, lerpf(DETOUR_FAST, DETOUR_SLOW, clampf(absf(angle) * 1.6 - 0.2, 0.0, 1.0)))
		target_speed *= caution
	_frame.steer = clampf(angle * STEER_GAIN, -1.0, 1.0)
	var error: float = target_speed - speed
	_frame.throttle = clampf(0.35 + error * 0.5, 0.0, 1.0)
	_frame.brake = clampf(-error * 0.22 - 0.25, 0.0, 1.0)
	if vehicle.is_airborne():
		_frame.throttle = 0.5
		_frame.brake = 0.0
		_frame.steer = 0.0
	_frame.air_yaw = 0.0
	_frame.boost = _wants_boost(vehicle, error, angle)


func _wants_boost(vehicle: VehicleController, error: float, angle: float) -> bool:
	var heat: float = vehicle.heat_system.heat
	var is_last_stretch: bool = racer.lap >= race.lap_count and racer.next_gate == 0
	var ceiling: float = 0.96 if is_last_stretch else minf(config.boost_ceiling, PANIC_HEAT)
	if _bursting:
		_bursting = heat < ceiling and error > 2.0 and absf(angle) < 0.3
	else:
		_bursting = (heat < config.boost_floor or is_last_stretch and heat < 0.8) and error > 7.0 and absf(angle) < 0.12
	return _bursting and not vehicle.is_airborne() and _wants_speed_for(60.0, vehicle)


## True when nothing within reach asks for less speed than the car already carries.
func _wants_speed_for(distance: float, vehicle: VehicleController) -> bool:
	var speed: float = vehicle.linear_velocity.length()
	for step: int in range(0, int(distance), 12):
		if profile.speeds[track.route.index_at(_along + step)] < speed - 2.0:
			return false
	return true


func _choose_lane(vehicle: VehicleController, delta: float) -> void:
	var index: int = track.route.index_at(_along + 14.0)
	var half: float = track.route.widths[index] - 1.5 - vehicle.config.half_width
	# Lean toward the inside of the bend.
	var wanted: float = (config.lane * 0.55 + profile.bends[index] * 0.45) * half
	var mine: float = track.route.lateral_at(vehicle.global_position, _along)
	var forward: Vector3 = -vehicle.global_transform.basis.z
	_junk_wait -= delta
	if _junk_wait <= 0.0:
		_junk_wait = JUNK_LOOK
		var ahead: JunkYard.Row = _junk_ahead()
		if ahead != _junk_row:
			_junk_row = ahead
			_wants_junk = ahead != null and vehicle.crushes_junk and _rng.randf() < junk.config.rival_appetite
	var row: JunkYard.Row = _junk_row
	if _wants_junk:
		wanted = (row.left + row.right) * 0.5
	for other: RacerProgress in race.racers:
		if other == racer:
			continue
		var offset: Vector3 = other.vehicle.global_position - vehicle.global_position
		var ahead: float = offset.dot(forward)
		if ahead < -3.0 or ahead > 18.0 or offset.length() > 20.0:
			continue
		var theirs: float = mine + offset.dot(forward.cross(Vector3.UP))
		if ahead < 5.0 and config.aggression > 0.5 and other.is_player:
			wanted = theirs
			continue
		var room: float = other.vehicle.config.half_width + vehicle.config.half_width
		if absf(theirs - mine) < room + 0.6:
			# Pass on whichever side has more road.
			wanted = theirs + (room + 1.2 if theirs < 0.0 else -room - 1.2)
	wanted = clampf(wanted, -half, half)
	if row != null and not _wants_junk:
		var berth: float = vehicle.config.half_width + junk.config.keep_clear
		if wanted > row.left - berth and wanted < row.right + berth:
			# Go round on the side with more road.
			wanted = row.left - berth if row.left + half > half - row.right else row.right + berth
	_lane = move_toward(_lane, wanted, 5.0 * delta)


## The next row of old cars with something left standing, if it is close.
func _junk_ahead() -> JunkYard.Row:
	if junk == null:
		return null
	for row: JunkYard.Row in junk.rows:
		if row.standing > 0 and track.route.distance_ahead(_along, row.from + row.length + JUNK_BEHIND) < junk.config.notice_distance + row.length + JUNK_BEHIND:
			return row
	return null


func _consider_detours(vehicle: VehicleController) -> void:
	if not vehicle.config.ai_uses_shortcuts:
		return
	for detour: Dictionary in _detours:
		var gap: float = track.route.distance_ahead(_along, detour["entry"])
		if gap > 26.0:
			detour["considered"] = false
			continue
		if detour["considered"]:
			continue
		detour["considered"] = true
		if track.closed_detours.has(detour["index"]):
			continue
		var is_water: bool = detour["kind"] == "water"
		var hot: bool = is_water and vehicle.heat_system.heat > THIRSTY_HEAT
		if hot or _rng.randf() < (config.water_appetite if is_water else config.shortcut_appetite):
			_start_detour(detour["points"])


## Backs out of trouble, then asks for the same reset the player has.
func _recover(vehicle: VehicleController, speed: float, delta: float) -> bool:
	if not vehicle.controls_enabled or vehicle.is_wrecked():
		_stuck = 0.0
		_mark_age = 0.0
		_mark = _along
		_frame.throttle = 0.6
		_frame.brake = 0.0
		_frame.boost = false
		return true
	if _reversing > 0.0:
		_reversing -= delta
		_frame.throttle = 0.0
		_frame.brake = 1.0
		_frame.boost = false
		_frame.steer = -_frame.steer if _reversing + delta >= REVERSE_TIME else _frame.steer
		return true
	_mark_age += delta
	var gained: float = track.route.distance_ahead(_mark, _along)
	if gained > LOST_DISTANCE and gained < track.route.length * 0.5:
		_mark = _along
		_mark_age = 0.0
	elif _mark_age > LOST_TIME:
		_mark = _along
		_mark_age = 0.0
		_frame.reset = true
		return true
	_stuck = _stuck + delta if speed < 2.0 else maxf(_stuck - delta * 2.0, 0.0)
	if _stuck < STUCK_TIME:
		if speed > 12.0:
			_rescues = 0
		return false
	_stuck = 0.0
	_rescues += 1
	if _rescues > 1:
		_rescues = 0
		_frame.reset = true
		return true
	_reversing = REVERSE_TIME
	return true
