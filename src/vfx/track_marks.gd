class_name TrackMarks
extends MultiMeshInstance3D
## Ring buffer of flat quads that leaves tire ruts behind on soft ground.

var _next: int = 0
var _spacing: float = 0.45
var _last: Dictionary[StringName, Vector3] = {}


func fill(size: int, spacing: float) -> void:
	_spacing = spacing
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2.ONE
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.13, 0.07, 0.045, 1.0)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	material.albedo_texture = _tread_texture()
	quad.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = size
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i: int in size:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func stamp(wheel: WheelState) -> void:
	if not wheel.grounded or not wheel.surface.leaves_tracks:
		_last.erase(wheel.name)
		return
	if not _last.has(wheel.name):
		_last[wheel.name] = wheel.contact_point
		return
	var from: Vector3 = _last[wheel.name]
	var step: Vector3 = wheel.contact_point - from
	var length: float = step.length()
	if length < _spacing:
		return
	_last[wheel.name] = wheel.contact_point
	if length > _spacing * 8.0:
		return
	var up: Vector3 = wheel.contact_normal
	var basis: Basis = Basis.looking_at(step, up)
	basis.x *= wheel.axle.wheel_width * 1.05
	basis.z *= length * 1.12
	multimesh.set_instance_transform(_next, Transform3D(basis, (from + wheel.contact_point) * 0.5 + up * 0.03))
	var strength: float = clampf(0.28 + wheel.slip_magnitude * 0.3 + wheel.surface.sink_depth * 3.0, 0.0, 0.85)
	multimesh.set_instance_color(_next, Color(1, 1, 1, strength))
	_next = (_next + 1) % multimesh.instance_count


static func _tread_texture() -> ImageTexture:
	const SIZE: int = 32
	var image: Image = Image.create_empty(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var across: float = absf((x + 0.5) / SIZE * 2.0 - 1.0)
			var lug: float = 0.65 + 0.35 * signf(sin((y / float(SIZE) + across * 0.25) * TAU * 3.0))
			image.set_pixel(x, y, Color(1, 1, 1, (1.0 - smoothstep(0.7, 1.0, across)) * lug))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
