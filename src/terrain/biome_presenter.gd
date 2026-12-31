class_name BiomePresenter
extends Node3D
## Applies a BiomeConfig to sky, light, fog, materials and weather. Looks only; heat and grip rules
## are read from the same resource by the race and the terrain.

@export var world: WorldEnvironment
@export var sun: DirectionalLight3D
@export var sky_material: ShaderMaterial
@export var track: TrackBuilder
@export var scenery: TrackScenery
@export var presentation: PresentationConfig

var _weather: GPUParticles3D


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
	_build_weather(biome)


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


func _build_weather(biome: BiomeConfig) -> void:
	if biome.weather == BiomeConfig.Weather.CLEAR:
		return
	var is_rain: bool = biome.weather == BiomeConfig.Weather.RAIN
	var is_snow: bool = biome.weather == BiomeConfig.Weather.SNOW
	_weather = GPUParticles3D.new()
	_weather.amount = presentation.weather_particles
	_weather.lifetime = 1.0 if is_rain else 2.6
	_weather.preprocess = _weather.lifetime
	_weather.local_coords = false
	_weather.interpolate = false
	_weather.fixed_fps = 0
	_weather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weather.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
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
	_weather.process_material = motion
	var flake: QuadMesh = QuadMesh.new()
	flake.size = Vector2(0.018, 0.75) if is_rain else (Vector2(0.075, 0.075) if is_snow else Vector2(0.05, 0.05))
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = Materials.puff_texture(false)
	material.albedo_color = Color(0.75, 0.82, 0.88, 0.28) if is_rain else (Color(0.97, 0.98, 1.0, 0.9) if is_snow else Color(biome.dust_color, 0.7))
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if is_rain else BaseMaterial3D.BILLBOARD_PARTICLES
	flake.material = material
	_weather.draw_pass_1 = flake
	add_child(_weather)


func _process(_delta: float) -> void:
	if _weather == null:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_weather.global_position = camera.global_position - camera.global_transform.basis.z * 14.0 + Vector3.UP * 5.0
