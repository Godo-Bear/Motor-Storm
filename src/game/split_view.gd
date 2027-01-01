class_name SplitView
extends CanvasLayer
## Two views of the same world side by side. The chase cameras stay where they are; each half
## renders through a plain camera that copies one of them after it has moved.

const HUD_SCALE: float = 0.72
## A half-width view would otherwise see much less to the sides.
const EXTRA_FOV: float = 9.0
const GAP: float = 6.0
const LATE: int = 100

var _sources: Array[ChaseCamera] = []
var _copies: Array[Camera3D] = []
var _viewports: Array[SubViewport] = []
var _frames: Array[TextureRect] = []
var _hud_holders: Array[Control] = []
var _root: Control
var _quality: QualityDirector


func setup(cameras: Array[ChaseCamera], huds: Array[Hud], quality: QualityDirector) -> void:
	layer = 0
	_quality = quality
	process_priority = LATE
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(0.05, 0.04, 0.035)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)
	for i: int in cameras.size():
		# A SubViewportContainer would render in menu units, far too many pixels for a small window.
		var frame: TextureRect = TextureRect.new()
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(frame)
		var viewport: SubViewport = SubViewport.new()
		viewport.world_3d = get_viewport().find_world_3d()
		viewport.handle_input_locally = false
		viewport.audio_listener_enable_3d = false
		frame.add_child(viewport)
		frame.texture = viewport.get_texture()
		var copy: Camera3D = Camera3D.new()
		copy.near = cameras[i].near
		copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		viewport.add_child(copy)
		copy.make_current()
		_sources.append(cameras[i])
		_copies.append(copy)
		_viewports.append(viewport)
		_frames.append(frame)
		quality.views.append(viewport)
		var holder: Control = Control.new()
		holder.scale = Vector2.ONE * HUD_SCALE
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(holder)
		_hud_holders.append(holder)
		if huds[i].get_parent() != null:
			huds[i].get_parent().remove_child(huds[i])
		holder.add_child(huds[i])
		huds[i].set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	quality.view_share_changed.connect(_layout)
	set_active(false)


func _layout() -> void:
	var half: float = (_root.size.x - GAP) * 0.5
	# Pixels to draw per menu unit; the picture is stretched from there.
	var density: float = get_window().size.y / maxf(get_viewport().get_visible_rect().size.y, 1.0) * _quality.view_share()
	for i: int in _frames.size():
		var left: float = i * (half + GAP)
		_frames[i].position = Vector2(left, 0)
		_frames[i].size = Vector2(half, _root.size.y)
		_viewports[i].size = Vector2i((Vector2(half, _root.size.y) * density).round()).max(Vector2i(2, 2))
		_hud_holders[i].position = Vector2(left, 0)
		_hud_holders[i].size = Vector2(half, _root.size.y) / HUD_SCALE


## Off behind the menus, where the normal full-screen view takes over again.
func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	get_viewport().disable_3d = on
	for viewport: SubViewport in _viewports:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if on:
		_layout()


func _process(_delta: float) -> void:
	for i: int in _copies.size():
		var source: ChaseCamera = _sources[i]
		_copies[i].global_transform = source.global_transform
		_copies[i].fov = minf(source.fov + EXTRA_FOV, 110.0)
		_copies[i].h_offset = source.h_offset
		_copies[i].v_offset = source.v_offset
		_copies[i].far = source.far


func _exit_tree() -> void:
	get_viewport().disable_3d = false
