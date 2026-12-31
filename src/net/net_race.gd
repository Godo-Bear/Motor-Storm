class_name NetRace
extends Node
## Ties one running race to the room: reports the cars driven here and moves the others.
## Every player simulates their own car; the host also drives the bots.

const SEND_INTERVAL: float = 1.0 / 15.0
## The first bot's id; ids below it are the players' room slots.
const FIRST_BOT: int = 10

signal roster_changed

var client: NetClient
var my_slot: int = 0
var host_slot: int = 0
## Grid order: {"id", "name", "body", "paint": Color, "levels", "bot"}.
var entries: Array[Dictionary] = []
var is_connected: bool = true

var _game: RaceGame
var _cars: Dictionary[int, RacerProgress] = {}
var _wait: float = 0.0
## Players who left while this machine was still loading.
var _gone: Array[int] = []


func _ready() -> void:
	client.cars.connect(_on_cars)
	client.message.connect(_on_message)
	client.closed.connect(_on_closed)


func is_mine(id: int) -> bool:
	return id == my_slot or (id >= FIRST_BOT and my_slot == host_slot)


## Called by RaceGame once every car stands on the grid.
func attach(game: RaceGame, cars: Dictionary[int, RacerProgress]) -> void:
	_game = game
	_cars = cars
	for id: int in _cars:
		_cars[id].is_remote = not is_mine(id)
		if _cars[id].is_remote:
			_cars[id].vehicle.puppet = NetPuppet.new()
	_game.race.race_finished.connect(_on_finished)
	for id: int in _gone:
		_drop(id)


func _physics_process(delta: float) -> void:
	if _game == null or not is_connected:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait += SEND_INTERVAL
	var states: Array[CarState] = []
	for id: int in _cars:
		if not _cars[id].is_remote:
			states.append(CarState.capture(id, _cars[id], client.half_trip))
	client.send_cars(states)


func _on_cars(slot: int, states: Array[CarState]) -> void:
	for state: CarState in states:
		# Nobody may move a car that is not theirs.
		if not _cars.has(state.id) or not _cars[state.id].is_remote:
			continue
		if state.id != slot and not (state.id >= FIRST_BOT and slot == host_slot):
			continue
		var racer: RacerProgress = _cars[state.id]
		racer.vehicle.puppet.receive(state, Time.get_ticks_msec(), client.half_trip)
		_game.race.report_remote(racer, state.gates_passed, state.score)


func _on_finished(racer: RacerProgress, _wrecked: bool) -> void:
	if racer.is_remote:
		return
	client.send({"t": "finish", "id": _cars.find_key(racer), "time": racer.total_time, "best": racer.best_lap, "score": racer.score})


func _on_message(data: Dictionary) -> void:
	match str(data.get("t")):
		"finish":
			var id: int = int(data.get("id", -1))
			if _cars.has(id) and _cars[id].is_remote:
				_game.race.finish_remote(_cars[id], float(data.get("time", 0.0)), float(data.get("best", 0.0)), int(data.get("score", 0)))
				roster_changed.emit()
		"left":
			_drop(int(data.get("slot", -1)))
			_set_host(int(data.get("host", host_slot)))


func _drop(id: int) -> void:
	if _game == null:
		_gone.append(id)
		return
	if not _cars.has(id) or not _cars[id].is_remote:
		return
	# Somebody who already finished keeps their result.
	if not _cars[id].finished:
		_game.remove_car(_cars[id])
		_cars.erase(id)
	roster_changed.emit()


## The bots move in with the new host, exactly where they are.
func _set_host(slot: int) -> void:
	host_slot = slot
	if my_slot != host_slot:
		return
	for id: int in _cars:
		if id >= FIRST_BOT and _cars[id].is_remote:
			_cars[id].is_remote = false
			_game.take_over(_cars[id])


func _on_closed(_reason: String) -> void:
	is_connected = false
	for id: int in _cars.keys():
		_drop(id)
