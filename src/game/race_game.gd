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
## How long the first of two players waits for the other to finish.
const SPLIT_PATIENCE: float = 60.0
const CAR_DIRT: float = 0.34
## Seconds between looks at which rivals are close enough for full detail.
const DETAIL_INTERVAL: float = 0.2
const WHEELS_VISIBLE: float = 70.0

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

## People at this device. The first one uses the nodes placed in the scene.
var seats: Array[Seat] = []
var vehicle: VehicleController:
	get: return seats[0].vehicle
var racer: RacerProgress:
	get: return seats[0].racer
## Every other car, whoever drives it.
var rivals: Array[VehicleController] = []
var evolution: TrackEvolution
var junk: JunkYard
var is_ready: bool = false

var _speeds: SpeedProfile
var _results_timer: float = -1.0
var _show_car: VehicleController
var _split: SplitView
## Grid slot order.
var _grid: Array[VehicleController] = []
var _online: Dictionary[int, RacerProgress] = {}
## Sounds, effects and name tags that go when a car leaves.
var _extras: Dictionary[VehicleController, Array] = {}
var _detail_wait: float = 0.0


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
	race.by_score = setup.is_stunt()
	if setup.laps > 0:
		race.lap_count = setup.laps
	junk = JunkYard.new()
	add_child(junk)
	junk.setup(track, race, not headless)
	_speeds = SpeedProfile.new(track, LATERAL_ACCELERATION, BRAKING, SLOWEST_CORNER)
	if setup.net != null:
		_fill_online_grid()
	else:
		_fill_grid()
	place_grid()
	evolution = TrackEvolution.new()
	add_child(evolution)
	evolution.setup(track, race, scenery, null if headless else biome_presenter, null if headless else vfx)
	if seats.size() == 1 and setup.net == null:
		slow_motion.follow(vehicle)
	if not setup.is_stunt():
		race.gate_passed.connect(func(who: RacerProgress, _index: int) -> void:
			if who == racer:
				scenery.highlight_gate(racer.next_gate))
		race.race_started.connect(func() -> void: scenery.highlight_gate(racer.next_gate))
	race.race_finished.connect(_on_race_finished)
	for seat: Seat in seats:
		_add_judge(seat)
	if setup.net != null:
		setup.net.attach(self, _online)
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

## Rivals up front and the people at the back: overtaking is the fun part.
func _fill_grid() -> void:
	for i: int in setup.drivers.size():
		_add_seat(setup.drivers[i], i)
	for i: int in setup.rivals.size():
		_add_rival(setup.rivals[i], i, setup.rival_level)
	_grid = rivals.duplicate()
	if not rivals.is_empty():
		_grid.insert(mini(rivals.size(), 4), vehicle)
	else:
		_grid.append(vehicle)
	for i: int in range(1, seats.size()):
		_grid.append(seats[i].vehicle)


## The server decided who starts where; the same list builds the same grid for everyone.
func _fill_online_grid() -> void:
	var bots: Array[RivalConfig] = RaceSetup.load_pack(setup.track_file)
	for entry: Dictionary in setup.net.entries:
		var id: int = entry["id"]
		if id == setup.net.my_slot:
			_add_seat(setup.drivers[0], 0)
			_online[id] = racer
			_grid.append(vehicle)
			continue
		var who: RivalConfig = bots[(id - NetRace.FIRST_BOT) % bots.size()] if entry["bot"] else RivalConfig.new()
		if not entry["bot"]:
			who.id = StringName("p%d" % id)
			who.display_name = entry["name"]
			who.body = entry["body"]
			who.paint_color = entry["paint"]
			who.number = id + 1
		_online[id] = _add_rival(who, _grid.size(), setup.rival_level, {} if entry["bot"] else entry["levels"], setup.net.is_mine(id))
		_grid.append(_online[id].vehicle)
		if not entry["bot"] and not headless:
			_add_name_tag(_online[id].vehicle, entry["name"], entry["paint"])


func _add_seat(driver: RaceSetup.Driver, index: int) -> void:
	var seat: Seat = Seat.new()
	seat.driver = driver
	var car: VehicleController = vehicle_scene.instantiate() as VehicleController
	car.name = "PlayerVehicle" if index == 0 else "PlayerVehicle%d" % (index + 1)
	var stock: VehicleConfig = VehicleClasses.config(driver.body)
	car.config = _dressed(Upgrades.tuned(stock, driver.levels), driver.body, driver.paint, stock.accent_color, stock.race_number + index)
	add_child(car)
	_prepare(car)
	seat.vehicle = car
	car.stunt_completed.connect(func(_flips: Vector3i, _text: String) -> void: seat.stunts_landed += 1)
	seat.racer = race.add_racer(car)
	seat.racer.color = driver.paint
	seat.racer.display_name = driver.name
	if index > 0:
		seat.racer.id = StringName("player%d" % (index + 1))
	seat.input = player_input if index == 0 else PlayerInput.new()
	seat.camera = camera
	seat.hud = hud
	seat.audio = vehicle_audio
	seat.vfx = vfx
	if index > 0:
		seat.input.config = player_input.config
		add_child(seat.input)
		if not headless:
			_furnish(seat)
	seat.input.scheme = driver.controls
	seat.autopilot = _make_driver(RivalConfig.new(), seat.racer, 1 + index * 20)
	seats.append(seat)


## Camera, gauges, sound and effects for a second player.
func _furnish(seat: Seat) -> void:
	seat.camera = ChaseCamera.new()
	seat.camera.config = camera.config
	seat.camera.near = camera.near
	seat.camera.far = camera.far
	add_child(seat.camera)
	seat.hud = Hud.new()
	seat.hud.config = hud.config
	seat.hud.display_font = hud.display_font
	seat.hud.text_font = hud.text_font
	seat.audio = VehicleAudio.new()
	seat.audio.library = vehicle_audio.library
	add_child(seat.audio)
	seat.vfx = VehicleVfx.new()
	seat.vfx.library = vfx.library
	add_child(seat.vfx)


func _add_judge(seat: Seat) -> void:
	if not setup.is_stunt():
		return
	var judge: StuntJudge = StuntJudge.new()
	add_child(judge)
	judge.follow(seat.vehicle, StuntEvents.scoring())
	judge.trick.connect(func(_text: String, _points: int, _multiplier: int) -> void: seat.racer.score = judge.score)
	judge.time_up.connect(func() -> void:
		seat.racer.score = judge.score
		race.finish(seat.racer))
	race.race_started.connect(func() -> void: judge.begin(float(setup.stunt["seconds"])))
	seat.judge = judge


func _add_rival(who: RivalConfig, index: int, level: int, levels: Dictionary = {}, is_local: bool = true) -> RacerProgress:
	var car: VehicleController = vehicle_scene.instantiate() as VehicleController
	car.name = "Rival_%s" % who.id
	var stock: VehicleConfig = VehicleClasses.config(who.body)
	car.config = _dressed(Upgrades.tuned(stock, levels if not levels.is_empty() else Upgrades.uniform(level)), who.body, who.paint_color, who.accent_color, who.number)
	car.is_light = true
	car.simulation_phase = index
	add_child(car)
	_prepare(car)
	rivals.append(car)
	var progress: RacerProgress = race.add_racer(car)
	progress.id = who.id
	progress.display_name = who.display_name
	progress.color = who.paint_color
	progress.is_player = false
	if is_local:
		_put_driver_in(car, who, progress, index, stock.tires)
	return progress


func _put_driver_in(car: VehicleController, who: RivalConfig, progress: RacerProgress, index: int, stock: TireConfig) -> void:
	var driver: RivalInput = _make_driver(who, progress, index + 2)
	# Better tires let the same nerve carry more speed through a corner.
	driver.skill = setup.skill * car.config.ai_pace * sqrt(car.config.tires.mu_lateral / stock.mu_lateral)
	car.input_provider = driver


## A player left an online race.
func remove_car(progress: RacerProgress) -> void:
	var car: VehicleController = progress.vehicle
	race.remove_racer(progress)
	rivals.erase(car)
	_grid.erase(car)
	for extra: Node in _extras.get(car, []):
		extra.queue_free()
	_extras.erase(car)
	car.queue_free()


## The host left and this machine is the new host: its bots drive on from where they are.
func take_over(progress: RacerProgress) -> void:
	progress.vehicle.release_puppet()
	for who: RivalConfig in RaceSetup.load_pack(setup.track_file):
		if who.id == progress.id:
			_put_driver_in(progress.vehicle, who, progress, progress.order, progress.vehicle.config.tires)


func _add_name_tag(car: VehicleController, called: String, color: Color) -> void:
	var tag: Label3D = Label3D.new()
	tag.text = called
	tag.font = hud.display_font
	tag.font_size = 64
	tag.outline_size = 18
	tag.modulate = color.lightened(0.45)
	tag.outline_modulate = Color(0.05, 0.04, 0.035, 0.8)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0009
	tag.no_depth_test = true
	tag.position = Vector3.UP * (car.config.socket_camera.y + 1.0)
	car.add_child(tag)


func _make_driver(who: RivalConfig, progress: RacerProgress, seed_offset: int) -> RivalInput:
	var driver: RivalInput = RivalInput.new()
	driver.config = who
	add_child(driver)
	driver.junk = junk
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
	return vehicle.ride_height()


func spawn_transform() -> Transform3D:
	return track.spawn_transform(ride_height())


func place_grid() -> void:
	if _grid.size() == 1:
		vehicle.restart(spawn_transform())
		return
	for i: int in _grid.size():
		_grid[i].restart(track.grid_transform(i, _grid[i].ride_height()))


# --- Presentation ---------------------------------------------------------------------------------

func _connect_presentation() -> void:
	var used: Array[SurfaceType] = track.used_surfaces()
	var views: Array[Camera3D] = []
	for seat: Seat in seats:
		seat.camera.follow(seat.vehicle, track.sampler)
		seat.vfx.follow(seat.vehicle, used, track.biome.dust_color)
		seat.audio.follow(seat.vehicle, used)
		views.append(seat.camera)
		if track.biome.headlights:
			seat.vehicle.add_child(_make_headlight())
	if seats.size() > 1:
		_split = SplitView.new()
		add_child(_split)
		var cameras: Array[ChaseCamera] = []
		var huds: Array[Hud] = []
		for seat: Seat in seats:
			cameras.append(seat.camera)
			huds.append(seat.hud)
			biome_presenter.add_view(seat.camera)
		_split.setup(cameras, huds, quality)
		quality.apply(mini(quality.level + 1, quality.profiles.size() - 1))
	for seat: Seat in seats:
		seat.hud.view_camera = seat.camera
		seat.hud.compact = seats.size() > 1
		seat.hud.follow(seat.vehicle, seat.racer, race, track)
		if seat.judge != null:
			seat.hud.show_stunts(seat.judge, setup.stunt["targets"])
			seat.judge.trick.connect(func(_text: String, _points: int, _multiplier: int) -> void: seat.audio.play(&"cash", 0.5))
	for car: VehicleController in _grid:
		car.assets.set_soil(track.biome.dust_color, CAR_DIRT)
	debug_overlay.vehicle = vehicle
	for car: VehicleController in rivals:
		var effects: VehicleVfx = VehicleVfx.new()
		effects.library = vfx.library
		effects.shared = vfx
		for seat: Seat in seats:
			effects.viewers.append(seat.vehicle)
		add_child(effects)
		effects.follow(car, used, track.biome.dust_color)
		var engine: RivalAudio = RivalAudio.new()
		engine.listeners = views
		add_child(engine)
		engine.follow(car, vehicle_audio.library)
		_extras[car] = [effects, engine]
	evolution.announced.connect(func(heading: String, detail: String) -> void:
		for seat: Seat in seats:
			seat.hud.announce(heading, detail, Hud.YELLOW, 2.6))
	race.countdown_changed.connect(func(seconds: int) -> void:
		vehicle_audio.play(&"count_go" if seconds == 0 else &"count_low", 0.8))
	race.gate_passed.connect(func(who: RacerProgress, _index: int) -> void:
		for seat: Seat in seats:
			if who == seat.racer:
				seat.audio.play(&"gate", 0.6))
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
	show_huds(false)
	if _split != null:
		_split.set_active(false)
	race.state = RaceManager.State.IDLE
	for each: RacerProgress in race.racers:
		each.vehicle.controls_enabled = false


func autopilot() -> RivalInput:
	return seats[0].autopilot


func show_huds(shown: bool) -> void:
	for seat: Seat in seats:
		seat.hud.visible = shown


## A parked copy of the player's car in the chosen body and paint, standing where the real one is.
func make_show_car(body: StringName, paint: Color) -> VehicleController:
	var car: VehicleController = vehicle_scene.instantiate() as VehicleController
	car.config = _dressed(VehicleClasses.config(body), body, paint, vehicle.config.accent_color, vehicle.config.race_number)
	car.freeze = true
	car.collision_layer = 0
	car.collision_mask = 0
	add_child(car)
	car.set_physics_process(false)
	car.global_transform = track.sampler.settle_on_ground(vehicle.global_transform, car.ride_height() - car.parked_sag())
	for wheel: WheelState in car.wheel_states():
		wheel.strut_length = wheel.axle.rest_length - car.parked_sag()
	car.assets.update_wheels(car.wheel_states())
	if not headless:
		car.assets.set_soil(track.biome.dust_color, CAR_DIRT * 0.4)
	car.reset_physics_interpolation()
	_show_car = car
	camera.showcase_scale = maxf(car.config.camera_scale, 0.9)
	vehicle.visible = false
	return car


## head_start: how long ago the server gave the start signal.
func begin_race(head_start: float = 0.0) -> void:
	if is_instance_valid(_show_car):
		_show_car.queue_free()
	vehicle.visible = true
	_results_timer = -1.0
	camera.showcase = false
	if _split != null:
		_split.set_active(true)
	show_huds(true)
	for seat: Seat in seats:
		seat.hud.clear_messages()
		seat.stunts_landed = 0
		seat.vehicle.input_provider = seat.input
	evolution.reset()
	junk.reset()
	place_grid()
	race.start(true, head_start)


func _on_race_finished(who: RacerProgress, _wrecked: bool) -> void:
	var still_out: int = 0
	var is_seat: bool = false
	for seat: Seat in seats:
		if seat.racer == who:
			is_seat = true
			if not headless:
				seat.vehicle.input_provider = seat.autopilot
		if not seat.racer.finished:
			still_out += 1
	if is_seat:
		_results_timer = RESULTS_DELAY if still_out == 0 else SPLIT_PATIENCE


## Ends the race for everybody here, finished or not.
func stop_race() -> void:
	_results_timer = -1.0
	finished.emit(race.classification())


## Rivals nobody can see up close are calculated less often. Same forces, same limits.
func _update_detail(delta: float) -> void:
	_detail_wait -= delta
	if _detail_wait > 0.0:
		return
	_detail_wait = DETAIL_INTERVAL
	for car: VehicleController in rivals:
		var nearest: float = INF
		for seat: Seat in seats:
			nearest = minf(nearest, car.global_position.distance_to(seat.vehicle.global_position))
		car.simulation_interval = 2 if nearest > QualityDirector.full_rate_distance else 1
		car.shows_wheels = nearest < WHEELS_VISIBLE


func _process(delta: float) -> void:
	_update_detail(delta)
	if _results_timer < 0.0:
		return
	_results_timer -= delta / maxf(Engine.time_scale, 0.01)
	if _results_timer <= 0.0:
		stop_race()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		debug_overlay.visible = not debug_overlay.visible
	elif event.is_action_pressed(&"toggle_mute"):
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	elif not embedded and is_ready and racer.finished and event.is_action_pressed(&"start_race"):
		begin_race()
