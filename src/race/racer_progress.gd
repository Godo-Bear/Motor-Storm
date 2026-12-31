class_name RacerProgress
extends RefCounted
## Race state of one vehicle.

var vehicle: VehicleController
var id: StringName = &"player"
var display_name: String = "YOU"
var color: Color = Color.WHITE
var is_player: bool = true

var next_gate: int = 1
var lap: int = 1
var lap_time: float = 0.0
var total_time: float = 0.0
var last_lap: float = 0.0
var best_lap: float = 0.0
var finished: bool = false
## Driven on another machine: its owner reports gates and times, nothing is counted here.
var is_remote: bool = false
## Grid order; settles ties so equal cars do not swap places back and forth.
var order: int = 0
## Stunt points.
var score: int = 0
## Counts gates a shortcut missed as well.
var gates_passed: int = 0
## Checkpoints really driven through this lap.
var gates_driven: Array[int] = []
## 1 = leading. Kept fresh by RaceManager.
var place: int = 1
## Distance along the route, for ranking and direction hints.
var along: float = 0.0
var out_of_bounds_time: float = 0.0
var last_position: Vector3
var skip_segment: bool = true


func _init(for_vehicle: VehicleController) -> void:
	vehicle = for_vehicle
	last_position = vehicle.global_position
	# A respawn teleports the vehicle; that jump must not count as driving through a gate.
	vehicle.respawned.connect(func() -> void: skip_segment = true)


func reset() -> void:
	next_gate = 1
	lap = 1
	lap_time = 0.0
	total_time = 0.0
	last_lap = 0.0
	best_lap = 0.0
	finished = false
	score = 0
	gates_passed = 0
	gates_driven.clear()
	out_of_bounds_time = 0.0
	skip_segment = true
