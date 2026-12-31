class_name MapMarkers
extends Control
## Everything that moves on the minimap: every other driver, the next gate and this player's own
## arrow. A child of the map, so it always lies on top of the road.

const REFRESH: float = 0.05
const RIM: Color = Color(0.05, 0.04, 0.035)
const GATE: Color = Color(1.0, 0.44, 0.08)
const DOT: float = 8.5
const RIM_WIDTH: float = 2.5

var racer: RacerProgress
var race: RaceManager
var shows_gate: bool = true

var _map: Minimap
var _shapes: ShapeBatch = ShapeBatch.new()
var _wait: float = 0.0
var _time: float = 0.0


func follow(map: Minimap, own: RacerProgress, manager: RaceManager) -> void:
	_map = map
	racer = own
	race = manager
	size = map.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.add_child(self)


func _process(delta: float) -> void:
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	_time += real_delta
	_wait -= real_delta
	if _wait <= 0.0 and is_visible_in_tree():
		_wait = REFRESH
		queue_redraw()


## Where a driver is drawn. Someone far off the course stays visible at the edge of the map.
func spot(who: RacerProgress) -> Vector2:
	var middle: Vector2 = size * 0.5
	return middle + (_map.to_map(who.vehicle.global_position) - middle).limit_length(size.x * 0.5)


func _draw() -> void:
	if race.state == RaceManager.State.RACING and not racer.finished and shows_gate:
		_shapes.ring(_map.to_map(race.gates[racer.next_gate]["center"]), 10.0 + 2.0 * sin(_time * 9.0), 2.5, GATE)
	for other: RacerProgress in race.racers:
		if other != racer:
			_shapes.disc(spot(other), DOT + RIM_WIDTH, RIM)
			_shapes.disc(spot(other), DOT, other.color.lightened(0.15))
	var me: Vector2 = spot(racer)
	var nose: Vector3 = -racer.vehicle.global_transform.basis.z
	var forward: Vector2 = Vector2(nose.x, nose.z).normalized()
	var side: Vector2 = forward.orthogonal()
	_shapes.triangle(me + forward * 17.0, me + side * 12.0 - forward * 11.0, me - side * 12.0 - forward * 11.0, RIM)
	_shapes.triangle(me + forward * 12.0, me + side * 8.0 - forward * 8.0, me - side * 8.0 - forward * 8.0, Color.WHITE)
	_shapes.flush(self)
