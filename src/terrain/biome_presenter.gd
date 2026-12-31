class_name BiomePresenter
extends Node3D
## Applies a BiomeConfig to sky, light, fog, materials and weather, and blends in a storm on top.
## Looks and sounds only; heat and grip rules live in the race and the terrain.

@export var world: WorldEnvironment
@export var sun: DirectionalLight3D
@export var sky_material: ShaderMaterial
@export var track: TrackBuilder
@export var scenery: TrackScenery
@export var presentation: PresentationConfig

const STORM_FOG: Dictionary[StringName, float] = {&"rain": 0.0042, &"snow": 0.0125, &"dust": 0.0105}
const STORM_SUN: Dictionary[StringName, float] = {&"rain": 0.42, &"snow": 0.6, &"dust": 0.6}
const STORM_LOOP: Dictionary[StringName, StringName] = {&"rain": &"storm_rain", &"snow": &"storm_wind", &"dust": &"storm_wind"}
const FLASH_TIME: float = 0.35

## Views that need falling weather around them. Empty = the main camera.
var cameras: Array[Camera3D] = []

var _biome: BiomeConfig
## One emitter per view.
var _weather: Array[GPUParticles3D] = []
var _storm_weather: Array[GPUParticles3D] = []
var _storm_kind: StringName = &""
var _storm: float = -1.0
var _storm_sky: Color
var _flash: float = 0.0
var _next_flash: float = 5.0
var _loop: AudioStreamPlayer
var _thunder: AudioStreamPlayer


func apply(biome: BiomeConfig) -> void:
	_make_noise_texture()
	_set_all(track.terrain_material, {
		&"sand_a": biome.ground_a, &"sand_b": biome.ground_b, &"brush_tint": biome.brush_tint,
		&"road_a": biome.road_a, &"road_b": biome.road_b, &"mud_a": biome.mud_a, &"mud_b": biome.mud_b,
		&"rock_a": biome.rock_a, &"rock_b": biome.rock_b, &"rock_c": biome.rock_c,
		&"strata": biome.strata, &"cover": biome.cover, &"cover_color": biome.cover_color})
	_set_all(scenery.rock_material, {
		&"rock_a": biome.rock_a, &"rock_b": biome.rock_b, &"rock_c": biome.rock_c,
		&"strata": biome.strata, &"cover": biome.cover, &"cover_color": biome.cover_color})
	_set_all(scenery.water_material, {&"shallow": biome.water_shallow, &"deep": biome.water_deep})
	_set_all(sky_material, {
		&"zenith": biome.sky_zenith, &"middle": biome.sky_middle, &"horizon": biome.sky_horizon,
		&"ground": biome.sky_ground, &"sun_glow": biome.sun_glow, &"cloud_color": biome.cloud_color,
		&"cloud_cover": biome.cloud_cover, &"stars": biome.stars})
	sun.rotation_degrees = Vector3(biome.sun_angles.x, biome.sun_angles.y, 0)
	sun.light_color = biome.sun_color
	sun.light_energy = biome.sun_energy
	var environment: Environment = world.environment
	environment.ambient_light_energy = biome.ambient_energy
	environment.fog_light_color = biome.fog_color
	environment.fog_light_energy = biome.fog_energy
	environment.fog_density = biome.fog_density
	environment.tonemap_exposure = biome.exposure
	_biome = biome
	_set_all(track.terrain_material, {&"wetness": 0.0, &"snowfall": 0.0})
	const KINDS: Dictionary[BiomeConfig.Weather, StringName] = {
		BiomeConfig.Weather.RAIN: &"rain", BiomeConfig.Weather.SNOW: &"snow", BiomeConfig.Weather.BLOWING_DUST: &"dust"}
	if KINDS.has(biome.weather):
		_weather.append(_make_weather(KINDS[biome.weather], presentation.weather_particles))


static func _set_all(material: ShaderMaterial, values: Dictionary[StringName, Variant]) -> void:
	for key: StringName in values:
		material.set_shader_parameter(key, values[key])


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


func _make_weather(kind: StringName, amount: int) -> GPUParticles3D:
	var is_rain: bool = kind == &"rain"
	var is_snow: bool = kind == &"snow"
	var made: GPUParticles3D = GPUParticles3D.new()
	made.amount = amount
	made.lifetime = 1.0 if is_rain else 2.6
	made.preprocess = made.lifetime
	made.local_coords = false
	made.interpolate = false
	made.fixed_fps = 0
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	var motion: ParticleProcessMaterial = ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(20, 9, 20)
	motion.gravity = Vector3.ZERO
	motion.direction = Vector3(0.25, -1.0, 0.1) if is_rain or is_snow else Vector3(1.0, 0.03, 0.3)
	motion.spread = 3.0 if is_rain else 14.0
	motion.initial_velocity_min = 22.0 if is_rain else (3.0 if is_snow else 9.0)
	motion.initial_velocity_max = 27.0 if is_rain else (5.0 if is_snow else 15.0)
	motion.scale_min = 0.6
	motion.scale_max = 1.3
	made.process_material = motion
	var flake: QuadMesh = QuadMesh.new()
	flake.size = Vector2(0.018, 0.75) if is_rain else (Vector2(0.075, 0.075) if is_snow else Vector2(0.05, 0.05))
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = Materials.puff_texture(false)
	material.albedo_color = Color(0.75, 0.82, 0.88, 0.28) if is_rain else (Color(0.97, 0.98, 1.0, 0.9) if is_snow else Color(_biome.dust_color, 0.7))
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if is_rain else BaseMaterial3D.BILLBOARD_PARTICLES
	flake.material = material
	made.draw_pass_1 = flake
	add_child(made)
	return made


# --- Storm ----------------------------------------------------------------------------------------

## Builds everything a storm needs while the loading screen is still up.
func prepare_storm(kind: String) -> void:
	_storm_kind = StringName(kind)
	var grey: Color = _biome.fog_color.lerp(Color(0.52, 0.55, 0.60), 0.7)
	_storm_sky = {&"rain": grey.darkened(0.35), &"snow": Color(0.80, 0.84, 0.90), &"dust": _biome.dust_color.lerp(_biome.fog_color, 0.3)}[_storm_kind]
	if _biome.stars > 0.0 or _biome.headlights:
		_storm_sky = _storm_sky.darkened(0.45)
	_storm_weather.append(_make_weather(_storm_kind, presentation.weather_particles * 2))
	_loop = AudioStreamPlayer.new()
	var stream: AudioStreamWAV = (load("res://assets/audio/%s.wav" % STORM_LOOP[_storm_kind]) as AudioStreamWAV).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	_loop.stream = stream
	add_child(_loop)
	_thunder = AudioStreamPlayer.new()
	_thunder.stream = load("res://assets/audio/thunder.wav")
	_thunder.volume_db = -5.0
	add_child(_thunder)


## A second view gets its own falling weather.
func add_view(camera: Camera3D) -> void:
	cameras.append(camera)
	if cameras.size() < 2:
		return
	for emitters: Array[GPUParticles3D] in [_weather, _storm_weather]:
		if not emitters.is_empty() and emitters.size() < cameras.size():
			var twin: GPUParticles3D = emitters[0].duplicate() as GPUParticles3D
			add_child(twin)
			emitters.append(twin)


func clear_views() -> void:
	cameras.clear()


func set_storm(strength: float) -> void:
	# Sky changes are not free, so tiny steps wait until they add up.
	if _storm_kind == &"" or (absf(strength - _storm) < 0.004 and strength != 0.0) or strength == _storm:
		return
	_storm = strength
	var heavy: float = smoothstep(0.0, 1.0, strength)
	var environment: Environment = world.environment
	environment.fog_density = lerpf(_biome.fog_density, maxf(STORM_FOG[_storm_kind], _biome.fog_density * 1.5), heavy)
	environment.fog_light_color = _biome.fog_color.lerp(_storm_sky, heavy)
	environment.ambient_light_energy = _biome.ambient_energy * lerpf(1.0, 0.86, heavy)
	sun.light_energy = _biome.sun_energy * lerpf(1.0, STORM_SUN[_storm_kind], heavy)
	_set_all(sky_material, {
		&"zenith": _biome.sky_zenith.lerp(_storm_sky.darkened(0.25), heavy), &"middle": _biome.sky_middle.lerp(_storm_sky.darkened(0.08), heavy),
		&"horizon": _biome.sky_horizon.lerp(_storm_sky, heavy), &"cloud_color": _biome.cloud_color.lerp(_storm_sky.lightened(0.12), heavy),
		&"cloud_cover": lerpf(_biome.cloud_cover, 0.95, heavy), &"sun_glow": _biome.sun_glow.lerp(_storm_sky, heavy)})
	if _storm_kind == &"rain":
		track.terrain_material.set_shader_parameter(&"wetness", heavy)
	elif _storm_kind == &"snow":
		track.terrain_material.set_shader_parameter(&"snowfall", heavy)


func _process(delta: float) -> void:
	var main: Camera3D = get_viewport().get_camera_3d()
	for emitters: Array[GPUParticles3D] in [_weather, _storm_weather]:
		for i: int in emitters.size():
			var camera: Camera3D = cameras[i] if i < cameras.size() else main
			if camera != null:
				emitters[i].global_position = camera.global_position - camera.global_transform.basis.z * 14.0 + Vector3.UP * 5.0
	if _storm_kind == &"":
		return
	for emitter: GPUParticles3D in _storm_weather:
		emitter.visible = _storm > 0.02
		emitter.emitting = emitter.visible
		emitter.amount_ratio = clampf(_storm, 0.05, 1.0)
	if _storm > 0.02:
		if not _loop.playing:
			_loop.play()
		_loop.volume_db = linear_to_db(maxf(_storm * 0.4, 0.001))
	elif _loop.playing:
		_loop.stop()
	_update_lightning(delta)


func _update_lightning(delta: float) -> void:
	if _storm_kind != &"rain":
		return
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		var level: float = _flash / FLASH_TIME
		var base: float = _biome.sun_energy * lerpf(1.0, STORM_SUN[_storm_kind], smoothstep(0.0, 1.0, _storm))
		sun.light_energy = base + 2.4 * level * (0.5 + 0.5 * sin(_flash * 70.0))
	if _storm < 0.5:
		return
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = randf_range(6.0, 15.0)
		_flash = FLASH_TIME
		_thunder.pitch_scale = randf_range(0.8, 1.15)
		_thunder.play()
