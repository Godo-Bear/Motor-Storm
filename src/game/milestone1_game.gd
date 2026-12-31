class_name Milestone1Game
extends Node3D
## Composition root for the vertical slice: builds the track, wires the vehicle to its listeners and
## runs the title -> countdown -> race flow. All gameplay lives in the systems it connects.

@export var track: TrackBuilder
@export var scenery: TrackScenery
@export var vehicle: VehicleController
@export var player_input: PlayerInput
@export var demo_input: RouteFollowInput
@export var race: RaceManager
@export var camera: ChaseCamera
@export var vfx: VehicleVfx
@export var vehicle_audio: VehicleAudio
@export var slow_motion: SlowMotion
@export var hud: Hud
@export var debug_overlay: DebugOverlay
@export var title: TitleScreen
@export var sky_material: ShaderMaterial

## Tests skip rendering-only work.
var headless: bool = DisplayServer.get_name() == "headless"
var racer: RacerProgress
var is_ready: bool = false


func _ready() -> void:
	Engine.time_scale = 1.0
	PlayerInput.register_actions()
	if OS.has_feature("web"):
		_lighten_graphics()
	hud.visible = false
	title.visible = not headless
	if not headless:
		_make_noise_texture()
		# Let the loading text reach the screen before the heavy build starts.
		await get_tree().process_frame
		await get_tree().process_frame
	track.build(not headless)
	scenery.build(track, not headless)
	demo_input.track = track

	vehicle.sampler = track.sampler
	vehicle.heat_system.ambient = track.data["ambient_heat"]
	vehicle.heat_system.ambient_heat_scale = track.data["ambient_heat_scale"]
	vehicle.restart(spawn_transform())
	race.setup(track)
	racer = race.add_racer(vehicle)
	slow_motion.follow(vehicle)
	race.gate_passed.connect(func(_who: RacerProgress, _index: int) -> void: scenery.highlight_gate(racer.next_gate))
	race.race_started.connect(func() -> void: scenery.highlight_gate(racer.next_gate))
	if headless:
		is_ready = true
		return

	camera.follow(vehicle, track.sampler)
	vfx.follow(vehicle)
	vehicle_audio.follow(vehicle, track.surfaces)
	hud.follow(vehicle, racer, race)
	debug_overlay.vehicle = vehicle
	race.countdown_changed.connect(func(seconds: int) -> void:
		vehicle_audio.play(&"count_go" if seconds == 0 else &"count_low", 0.8))
	race.gate_passed.connect(func(_who: RacerProgress, _index: int) -> void: vehicle_audio.play(&"gate", 0.6))
	title.start_requested.connect(begin_race)
	camera.showcase = true
	vehicle.controls_enabled = false
	# One second of warm-up below the horizon compiles particle shaders before the race.
	vfx.prewarm(vehicle.global_position + Vector3(0, -6, 0))
	is_ready = true
	title.ready_to_start = true


## Browsers often run on integrated graphics: drop the costliest effects there.
func _lighten_graphics() -> void:
	var sun: DirectionalLight3D = $Sun
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 65.0
	($WorldEnvironment as WorldEnvironment).environment.glow_enabled = false


func spawn_transform() -> Transform3D:
	var axle: AxleConfig = vehicle.config.axles[0]
	return track.spawn_transform(axle.rest_length + axle.wheel_radius - axle.mount.y)


func begin_race() -> void:
	camera.showcase = false
	hud.visible = true
	hud.clear_messages()
	vehicle.input_provider = player_input
	vehicle.restart(spawn_transform())
	race.start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		debug_overlay.visible = not debug_overlay.visible
	elif event.is_action_pressed(&"toggle_mute"):
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	elif is_ready and not title.visible and racer.finished and event.is_action_pressed(&"start_race"):
		begin_race()


func _make_noise_texture() -> void:
	const SIZE: int = 256
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(SIZE, SIZE)
	image.generate_mipmaps()
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	for material: ShaderMaterial in [track.terrain_material, scenery.rock_material, scenery.water_material, sky_material]:
		material.set_shader_parameter(&"noise_tex", texture)
