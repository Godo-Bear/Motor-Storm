class_name JunkYard
extends Node3D
## Rows of old cars along the track, from "junk" in the track's file. Each row snaps to the road at
## "near", "side" metres to the right of its middle and "shift" metres further on. Cars stand side by
## side across the road unless "turn_deg" says otherwise. Flattened ones are swapped for fresh ones
## when nobody is near.

const CONFIG_PATH: String = "res://data/game/junk_cars.tres"
## Nothing further from a wreck than this can touch it.
const REACH: float = 7.0

class Row:
	extends RefCounted
	var cars: Array[JunkCar] = []
	## Stretch of the route the row covers, and its edges in metres right of the centreline.
	var from: float
	var length: float
	var left: float
	var right: float
	var standing: int = 0
	var middle: Vector3
	var quiet_for: float = 0.0

var config: JunkConfig = settings()
var rows: Array[Row] = []

var _race: RaceManager
var _cars: Array[JunkCar] = []
var _models: Array[MultiMesh] = []
var _sinking: Array[JunkCar] = []


static func settings() -> JunkConfig:
	return load(CONFIG_PATH) as JunkConfig


static func crushes(mass: float) -> bool:
	return mass >= settings().crush_mass


func setup(track: TrackBuilder, race: RaceManager, with_visuals: bool) -> void:
	_race = race
	var whole: ConvexPolygonShape3D = _whole_shape()
	var flat: ConvexPolygonShape3D = _flat_shape()
	for data: Dictionary in track.data.get("junk", []):
		rows.append(_park_row(track, data, whole, flat))
	if with_visuals and not _cars.is_empty():
		_draw()


func reset() -> void:
	_sinking.clear()
	for row: Row in rows:
		row.standing = row.cars.size()
	for car: JunkCar in _cars:
		car.restore()
		_show(car)


func _park_row(track: TrackBuilder, data: Dictionary, whole: ConvexPolygonShape3D, flat: ConvexPolygonShape3D) -> Row:
	var row: Row = Row.new()
	var count: int = int(data.get("count", 1))
	var gap: float = data.get("gap", config.gap)
	var turn: float = deg_to_rad(data.get("turn_deg", 90.0))
	var side: float = data.get("side", 0.0)
	var reach: float = (absf(sin(turn)) * config.size.z + absf(cos(turn)) * config.size.x) * 0.5
	var near: Array = data["near"]
	row.from = track.route.closest_distance(Vector3(near[0], 0, near[1])) + float(data.get("shift", 0.0))
	row.length = gap * (count - 1)
	row.left = side - reach
	row.right = side + reach
	row.standing = count
	var start: Vector3 = track.route.position_at(row.from)
	var heading: Vector3 = track.route.heading_at(row.from + row.length * 0.5)
	for i: int in count:
		var id: int = _cars.size()
		# Nobody parks a wreck perfectly straight.
		var sway: float = sin(id * 12.9898) * 0.09
		var spot: Vector3 = start + heading * gap * i + heading.cross(Vector3.UP) * (side + sway * 3.0)
		var car: JunkCar = JunkCar.new()
		car.name = "Junk%d" % id
		car.model = id % JunkArt.MODELS
		car.paint = config.paints[(id + id / config.paints.size()) % config.paints.size()]
		car.row = row
		var facing: float = turn + sway + (PI if id % 3 == 1 else 0.0)
		car.prepare(config, whole, flat, _rest_on_ground(track, spot, heading.rotated(Vector3.UP, facing)))
		add_child(car)
		_cars.append(car)
		row.cars.append(car)
	row.middle = start + heading * row.length * 0.5
	return row


func _rest_on_ground(track: TrackBuilder, spot: Vector3, forward: Vector3) -> Transform3D:
	var right: Vector3 = forward.cross(Vector3.UP)
	var along: Vector3 = forward * config.size.z * 0.4
	var across: Vector3 = right * config.size.x * 0.4
	var nose: float = track.height_at(spot.x + along.x, spot.z + along.z)
	var tail: float = track.height_at(spot.x - along.x, spot.z - along.z)
	var starboard: float = track.height_at(spot.x + across.x, spot.z + across.z)
	var port: float = track.height_at(spot.x - across.x, spot.z - across.z)
	var z: Vector3 = -(along * 2.0 + Vector3.UP * (nose - tail)).normalized()
	var x: Vector3 = (across * 2.0 + Vector3.UP * (starboard - port)).normalized()
	var y: Vector3 = z.cross(x).normalized()
	return Transform3D(Basis(y.cross(z).normalized(), y, z), Vector3(spot.x, (nose + tail + starboard + port) * 0.25, spot.z))


func _whole_shape() -> ConvexPolygonShape3D:
	var half: Vector3 = config.size * 0.5
	var points: PackedVector3Array = PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.append(Vector3(half.x * corner.x, -0.2, half.z * corner.y))
		points.append(Vector3(half.x * corner.x, config.bonnet_height, half.z * corner.y))
		points.append(Vector3((half.x - config.roof_inset.x) * corner.x, config.size.y, (half.z - config.roof_inset.y) * corner.y))
	return _convex(points)


func _flat_shape() -> ConvexPolygonShape3D:
	var half: Vector3 = config.size * 0.5
	var points: PackedVector3Array = PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.append(Vector3(half.x * corner.x, -0.2, half.z * corner.y))
		points.append(Vector3(half.x * corner.x, 0.0, half.z * corner.y))
		points.append(Vector3((half.x - config.flat_slope) * corner.x, config.flat_height, (half.z - config.flat_slope) * corner.y))
	return _convex(points)


static func _convex(points: PackedVector3Array) -> ConvexPolygonShape3D:
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	return shape


# --- Crushing -------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _race == null or _cars.is_empty():
		return
	_restock(delta)
	for racer: RacerProgress in _race.racers:
		var vehicle: VehicleController = racer.vehicle
		if not vehicle.crushes_junk:
			continue
		var at: Vector3 = vehicle.global_position
		for row: Row in rows:
			var close: float = row.length * 0.5 + REACH + config.size.z
			if row.standing == 0 or row.middle.distance_squared_to(at) > close * close:
				continue
			for car: JunkCar in row.cars:
				if not car.is_flat and car.position.distance_squared_to(at) < REACH * REACH and _touches(vehicle, car):
					_crush(vehicle, car)


func _restock(delta: float) -> void:
	for row: Row in rows:
		if row.standing == row.cars.size():
			continue
		row.quiet_for += delta
		if row.quiet_for < config.restock_time or _is_anyone_near(row.middle):
			continue
		row.standing = row.cars.size()
		for car: JunkCar in row.cars:
			car.restore()
			_show(car)


func _is_anyone_near(spot: Vector3) -> bool:
	for racer: RacerProgress in _race.racers:
		if racer.vehicle.global_position.distance_squared_to(spot) < config.restock_distance * config.restock_distance:
			return true
	return false


func _touches(vehicle: VehicleController, car: JunkCar) -> bool:
	for wheel: WheelState in vehicle.wheel_states():
		var hub: Vector3 = vehicle.to_global(wheel.mount + Vector3.DOWN * wheel.strut_length)
		if car.is_under(hub, wheel.axle.wheel_radius):
			return true
		# The space between two wheels is not wide enough for a car either.
		if wheel.is_left and car.is_under(hub + vehicle.global_transform.basis.x * absf(wheel.mount.x), wheel.axle.wheel_radius * 0.5):
			return true
	return false


func _crush(vehicle: VehicleController, car: JunkCar) -> void:
	car.flatten()
	car.row.standing -= 1
	car.row.quiet_for = 0.0
	_sinking.append(car)
	vehicle.crunch(car.global_position + Vector3.UP * config.bonnet_height, config)


# --- Looks ----------------------------------------------------------------------------------------

func _draw() -> void:
	var material: ShaderMaterial = JunkArt.material(config)
	for model: int in JunkArt.MODELS:
		var copies: Array[JunkCar] = _cars.filter(func(car: JunkCar) -> bool: return car.model == model)
		var multi: MultiMesh = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		# Without these the web renderer drops the colours painted on the mesh as well.
		multi.use_colors = true
		multi.mesh = JunkArt.build(model)
		multi.instance_count = copies.size()
		_models.append(multi)
		for i: int in copies.size():
			copies[i].index = i
			multi.set_instance_transform(i, copies[i].transform)
			multi.set_instance_color(i, Color.WHITE)
			_show(copies[i])
		var drawn: MultiMeshInstance3D = MultiMeshInstance3D.new()
		drawn.multimesh = multi
		drawn.material_override = material
		add_child(drawn)


func _show(car: JunkCar) -> void:
	if not _models.is_empty():
		_models[car.model].set_instance_custom_data(car.index, Color(car.paint, car.flatness))


func _process(delta: float) -> void:
	for i: int in range(_sinking.size() - 1, -1, -1):
		var car: JunkCar = _sinking[i]
		car.flatness = minf(car.flatness + delta / config.flatten_time, 1.0)
		_show(car)
		if car.flatness >= 1.0:
			_sinking.remove_at(i)
