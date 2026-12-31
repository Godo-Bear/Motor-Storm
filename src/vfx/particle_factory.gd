class_name ParticleFactory
extends RefCounted
## Turns ParticleProfile data into ready GPU emitters. Materials are shared per profile.

## Local soil colour, applied to profiles that kick up the ground itself.
const SOIL_PROFILES: Array[StringName] = [&"dust", &"sand", &"gravel", &"landing_dust"]

var dust_color: Color = Color(0.8, 0.56, 0.38)

var _textures: Dictionary[StringName, Texture2D] = {}
var _draw_materials: Dictionary[StringName, StandardMaterial3D] = {}


func create(profile: ParticleProfile, one_shot: bool = false) -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.amount = maxi(roundi(profile.amount * QualityDirector.particle_ratio), 4)
	particles.lifetime = profile.lifetime
	particles.one_shot = one_shot
	particles.explosiveness = 0.92 if one_shot else 0.0
	particles.emitting = false
	particles.local_coords = false
	particles.randomness = 0.4
	particles.fixed_fps = 0
	particles.interpolate = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	particles.process_material = _process_material(profile)
	if profile.velocity_stretch:
		particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var quad: QuadMesh = QuadMesh.new()
	quad.size = profile.size
	quad.material = _draw_material(profile)
	particles.draw_pass_1 = quad
	return particles


func _process_material(profile: ParticleProfile) -> ParticleProcessMaterial:
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.direction = Vector3(0, 0.55, 1.0)
	material.spread = profile.spread_deg
	material.initial_velocity_min = profile.speed.x
	material.initial_velocity_max = profile.speed.y
	material.gravity = Vector3(0, profile.gravity, 0)
	material.damping_min = profile.damping
	material.damping_max = profile.damping * 1.5
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	material.emission_sphere_radius = 0.16
	if not profile.velocity_stretch:
		material.angle_min = -180.0
		material.angle_max = 180.0
		material.angular_velocity_min = -50.0
		material.angular_velocity_max = 50.0
	material.scale_min = 0.65
	material.scale_max = 1.3
	var growth: Curve = Curve.new()
	growth.max_value = maxf(profile.growth.x, profile.growth.y)
	growth.add_point(Vector2(0, profile.growth.x))
	growth.add_point(Vector2(1, profile.growth.y))
	var growth_texture: CurveTexture = CurveTexture.new()
	growth_texture.curve = growth
	material.scale_curve = growth_texture
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, _soil(profile, profile.color))
	gradient.set_color(1, _soil(profile, profile.fade_color))
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = gradient
	material.color_ramp = ramp
	return material


func _soil(profile: ParticleProfile, color: Color) -> Color:
	if not SOIL_PROFILES.has(profile.id):
		return color
	var shade: float = 0.55 if profile.id == &"gravel" else 1.0
	return Color(dust_color * shade, color.a)


func _draw_material(profile: ParticleProfile) -> StandardMaterial3D:
	if _draw_materials.has(profile.id):
		return _draw_materials[profile.id]
	if not _textures.has(profile.texture):
		_textures[profile.texture] = Materials.puff_texture(profile.texture == &"puff")
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if profile.additive else BaseMaterial3D.BLEND_MODE_MIX
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _textures[profile.texture]
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not profile.velocity_stretch:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.billboard_keep_scale = true
	material.disable_receive_shadows = true
	_draw_materials[profile.id] = material
	return material
