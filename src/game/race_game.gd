class_name RaceGame
extends Node3D
## Composition root for one race on any track: builds the world, puts the field on the grid and wires
## each vehicle to its driver and listeners. All gameplay lives in the systems it connects.

signal loading_progress(text: String, fraction: float)
signal loaded
signal finished(classification: Array[Dictionary])

const LATERAL_ACCELERATION: float = 9.6
const BRAKING: float = 6.5
const SLOWEST_CORNER: float = 12.0
const RESULTS_DELAY: float = 2.6
const CAR_DIRT: float = 0.34
## How far the springs settle under a parked car.
const PARKED_SAG: float = 0.17

@export var track: TrackBuilder
@export var scenery: TrackScenery
@export var vehicle_scene: PackedScene
@export var player_input: PlayerInput
@export var demo_input: RouteFollowInput
@export var race: RaceManager
@export var camera: ChaseCamera
@export var vfx: VehicleVfx
@export var vehicle_audio: VehicleAudio
@export var slow_motion: SlowMotion
@export var hud: Hud
@export var debug_overlay: DebugOverlay
@export var biome_presenter: BiomePresenter
@export var quality: QualityDirector

## Set before adding the scene to the tree. Left alone, the scene runs its default track solo.
var setup: RaceSetup = RaceSetup.new()
## True when menus own the flow. A scene opened on its own starts racing as soon as it has loaded.
var embedded: bool = false
## Tests skip rendering-only work.
var headless: bool = DisplayServer.get_name() == "headless"

var vehicle: VehicleController
var racer: RacerProgress
var rivals: Array[VehicleController] = []
var is_ready: bool = false

var _autopilot: RivalInput
var _speeds: SpeedProfile
var _results_timer: float = -1.0
var _show_car: VehicleController


func _ready() -> void:
	Engine.time_scale = 1.0
	PlayerInput.register_actions()
	hud.visible = false
	track.track_file = setup.track_file
	await _step(BiomeConfig.load_biome(TrackBuilder.load_track(setup.track_file).get("biome", "red_rock")).loading_text, 0.05)
	track.build(not headless)
	if not headless:
		biome_presenter.apply(track.biome)
	await _step("PLANTING THE SCENERY...", 0.55)
	scenery.decoration_density = quality.profile().scatter_density
	scenery.build(track, not headless)
	await _step("ROLLING OUT THE CARS...", 0.8)
	demo_input.track = track
	race.setup(track)
	if setup.laps > 0:
		race.lap_count = setup.laps
	_add_player()
	_speeds = SpeedProfile.new(track, LATERAL_ACCELERATION, BRAKING, SLOWEST_CORNER)
	_autopilot = _make_driver(RivalConfig.new(), racer, 1)
	for i: int in setup.rivals.size():
		_add_rival(setup.rivals[i], i)
	place_grid()
	slow_motion.follow(vehicle)
	race.gate_passed.connect(func(who: RacerProgress, _index: int) -> void:
		if who == racer:
			scenery.highlight_gate(racer.next_gate))
	race.race_started.connect(func() -> void: scenery.highlight_gate(racer.next_gate))
	race.race_finished.connect(_on_race_finished)
	if headless:
		is_ready = true
		return
	_connect_presentation()
	await _step("WARMING UP THE ENGINES...", 0.95)
	# One second of warm-up below the horizon compiles particle shaders before the race.
	vfx.prewarm(vehicle.global_position + Vector3(0, -6, 0))
	is_ready = true
	loaded.emit()
	if not embedded:
		begin_race()


## Lets the loading screen repaint between the heavy steps.
func _step(text: String, fraction: float) -> void:
	loading_progress.emit(text, fraction)
	if not headless:
		await get_tree().process_frame
		await get_tree().process_frame


# --- Field ----------------------------------------------------------------------------------------

func _add_player() -> void:
	vehicle = vehicle_scene.instantiate() as VehicleController
	vehicle.name = "PlayerVehicle"
	vehicle.config = _dressed(vehicle.config, setup.player_body, setup.player_paint, vehicle.config.accent_color, vehicle.config.race_number)
	add_child(vehicle)
	_prepare(vehicle)
	racer = race.add_racer(vehicle)
	racer.color = setup.player_paint


func _add_rival(who: RivalConfig, index: int) -> void:
	var car: VehicleController = vehicle_scene.instantiate() as VehicleController
	car.name = "Rival_%s" % who.id
	car.config = _dressed(car.config, who.body, who.paint_color, who.accent_color, who.number)
	car.is_light = true
	# Rivals always run at 60 Hz, whatever the player runs at.
	car.simulation_interval = 2 if Engine.physics_ticks_per_second > 60 else 1
	car.simulation_phase = index
	add_child(car)
	_prepare(car)
	rivals.append(car)
	var progress: RacerProgress = race.add_racer(car)
	progress.id = who.id
	progress.display_name = who.display_name
	progress.color = who.paint_color
	progress.is_player = false
	var driver: RivalInput = _make_driver(who, progress, index + 2)
	driver.skill = setup.skill
	car.input_provider = driver


func _make_driver(who: RivalConfig, progress: RacerProgress, seed_offset: int) -> RivalInput:
	var driver: RivalInput = RivalInput.new()
	driver.config = who
	add_child(driver)
	driver.prepare(track, _speeds, race, progress, int(track.data["seed"]) * 31 + seed_offset)
	return driver


static func _dressed(base: VehicleConfig, body: StringName, paint: Color, accent: Color, number: int) -> VehicleConfig:
	var config: VehicleConfig = base.duplicate() as VehicleConfig
	config.body = body
	config.paint_color = paint
	config.accent_color = accent
	config.race_number = number
	return config


func _prepare(car: VehicleController) -> void:
	car.sampler = track.sampler
	car.heat_system.ambient = track.biome.ambient_heat
	car.heat_system.ambient_heat_scale = track.biome.ambient_heat_scale


func ride_height() -> float:
	var axle: AxleConfig = vehicle.config.axles[0]
	return axle.rest_length + axle.wheel_radius - axle.mount.y


func spawn_transform() -> Transform3D:
	return track.spawn_transform(ride_height())


## The player starts at the back, in the middle: overtaking is the fun part.
func place_grid() -> void:
	if rivals.is_empty():
		vehicle.restart(spawn_transform())
		return
	var player_slot: int = mini(rivals.size(), 4)
	vehicle.restart(track.grid_transform(player_slot, ride_height()))
	for i: int in rivals.size():
		rivals[i].restart(track.grid_transform(i if i < player_slot else i + 1, ride_height()))


# --- Presentation ---------------------------------------------------------------------------------

func _connect_presentation() -> void:
	var used: Array[SurfaceType] = track.used_surfaces()
	camera.follow(vehicle, track.sampler)
	vfx.follow(vehicle, used, track.biome.dust_color)
	for car: VehicleController in [vehicle] + rivals:
		car.assets.set_soil(track.biome.dust_color, CAR_DIRT)
	vehicle_audio.follow(vehicle, used)
	hud.follow(vehicle, racer, race, track)
	debug_overlay.vehicle = vehicle
	for car: VehicleController in rivals:
		var effects: VehicleVfx = VehicleVfx.new()
		effects.library = vfx.library
		effects.shared = vfx
		add_child(effects)
		effects.follow(car, used, track.biome.dust_color)
		var engine: RivalAudio = RivalAudio.new()
		add_child(engine)
		engine.follow(car, vehicle_audio.library)
	if track.biome.headlights:
		vehicle.add_child(_make_headlight())
	race.countdown_changed.connect(func(seconds: int) -> void:
		vehicle_audio.play(&"count_go" if seconds == 0 else &"count_low", 0.8))
	race.gate_passed.connect(func(who: RacerProgress, _index: int) -> void:
		if who == racer:
			vehicle_audio.play(&"gate", 0.6))
	showcase()


func _make_headlight() -> SpotLight3D:
	var lamp: SpotLight3D = SpotLight3D.new()
	lamp.name = "Headlights"
	lamp.position = Vector3(0, 0.25, -2.0)
	lamp.rotation_degrees.x = -4.0
	lamp.light_color = Color(1.0, 0.94, 0.80)
	lamp.light_energy = 9.0
	lamp.spot_range = 75.0
	lamp.spot_angle = 34.0
	lamp.spot_attenuation = 0.7
	return lamp


# --- Flow -----------------------------------------------------------------------------------------

## Slow orbit around the parked car, used behind menus.
func showcase() -> void:
	camera.showcase = true
	hud.visible = false
	race.state = RaceManager.State.IDLE
	for each: RacerProgress in race.racers:
		each.vehicle.controls_enabled = false


func autopilot() -> RivalInput:
	return _autopilot


## A parked copy of the player's car in the chosen body and paint, standing where the real one is.
func make_show_car(body: StringName, paint: Color) -> VehicleController:
	var car: VehicleController = vehicle_scene.instantiate() as VehicleController
	car.config = _dressed(car.config, body, paint, vehicle.config.accent_color, vehicle.config.race_number)
	car.freeze = true
	car.collision_layer = 0
	car.collision_mask = 0
	add_child(car)
	car.set_physics_process(false)
	car.global_transform = track.sampler.settle_on_ground(vehicle.global_transform, ride_height() - PARKED_SAG)
	for wheel: WheelState in car.wheel_states():
		wheel.strut_length = wheel.axle.rest_length - PARKED_SAG
	car.assets.update_wheels(car.wheel_states())
	if not headless:
		car.assets.set_soil(track.biome.dust_color, CAR_DIRT * 0.4)
	car.reset_physics_interpolation()
	_show_car = car
	vehicle.visible = false
	return car


func begin_race() -> void:
	if is_instance_valid(_show_car):
		_show_car.queue_free()
	vehicle.visible = true
	_results_timer = -1.0
	camera.showcase = false
	hud.visible = true
	hud.clear_messages()
	vehicle.input_provider = player_input
	place_grid()
	race.start()


func _on_race_finished(who: RacerProgress, _wrecked: bool) -> void:
	if who != racer:
		return
	_results_timer = RESULTS_DELAY
	if not headless:
		vehicle.input_provider = _autopilot


func _process(delta: float) -> void:
	if _results_timer < 0.0:
		return
	_results_timer -= delta / maxf(Engine.time_scale, 0.01)
	if _results_timer <= 0.0:
		_results_timer = -1.0
		finished.emit(race.classification())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		debug_overlay.visible = not debug_overlay.visible
	elif event.is_action_pressed(&"toggle_mute"):
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	elif not embedded and is_ready and racer.finished and event.is_action_pressed(&"start_race"):
		begin_race()
