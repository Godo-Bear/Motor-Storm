class_name QualityDirector
extends Node
## Applies a QualityProfile. In automatic mode it steps down until the game runs smoothly.

signal view_share_changed

## Best to worst.
@export var profiles: Array[QualityProfile] = []
@export var config: PresentationConfig
@export var sun: DirectionalLight3D
@export var world: WorldEnvironment
@export var camera: Camera3D
@export var terrain_material: ShaderMaterial

## Shared with particle systems created later.
static var particle_ratio: float = 1.0
## Group of the ground pieces, whose shadows are a setting.
const TERRAIN_GROUP: StringName = &"terrain_mesh"
static var terrain_shadows: bool = true
static var full_rate_distance: float = INF

## Split-screen halves, which follow the same settings as the main view.
var views: Array[Viewport] = []
var level: int = 0
var _scale: float = 1.0
var _window: float = 0.0
var _frames: int = 0
var _settle: float = 0.0


static func starting_level(count: int) -> int:
	GameSettings.ensure_loaded()
	match GameSettings.quality:
		"high":
			return 0
		"medium":
			return 1
		"low":
			return count - 1
	if GameSettings.auto_level >= 0:
		return mini(GameSettings.auto_level, count - 1)
	if GameSettings.is_touch_device():
		return count - 1
	return 1 if OS.has_feature("web") else 0


func _ready() -> void:
	apply(starting_level(profiles.size()))
	get_viewport().size_changed.connect(_update_scale)


func profile() -> QualityProfile:
	return profiles[level]


func apply(new_level: int) -> void:
	level = clampi(new_level, 0, profiles.size() - 1)
	var active: QualityProfile = profiles[level]
	get_viewport().msaa_3d = active.msaa
	RenderingServer.directional_shadow_atlas_set_size(active.shadow_size, true)
	sun.shadow_enabled = active.shadows
	sun.directional_shadow_max_distance = active.shadow_distance
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level == 0 else DirectionalLight3D.SHADOW_ORTHOGONAL
	world.environment.glow_enabled = active.glow
	camera.far = active.far_plane
	terrain_material.set_shader_parameter(&"fine_ground", active.fine_ground)
	particle_ratio = active.particle_ratio
	full_rate_distance = active.full_rate_distance
	terrain_shadows = active.terrain_shadows
	get_tree().set_group(TERRAIN_GROUP, &"cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON if terrain_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_scale = 1.0
	_settle = config.quality_settle_time
	_update_scale()


func _update_scale() -> void:
	var window: Window = get_window()
	var lines: float = maxf(mini(window.size.x, window.size.y), 1.0)
	# The compatibility renderer tonemaps differently at exactly 1.0, which shifts every colour.
	var ceiling: float = 0.99 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
	get_viewport().scaling_3d_scale = minf(clampf(profiles[level].max_lines / lines, 0.3, 1.0) * _scale, ceiling)
	for view: Viewport in views:
		view.msaa_3d = profiles[level].msaa
		# These are made with view_share() of the pixels to begin with.
		view.scaling_3d_scale = ceiling
	view_share_changed.emit()


## Share of the window's resolution that split-screen halves are drawn at.
func view_share() -> float:
	return clampf(profiles[level].max_lines / maxf(get_window().size.y, 1.0), 0.3, 1.0) * _scale


func _process(delta: float) -> void:
	if GameSettings.quality != "auto":
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	if _settle > 0.0:
		# Loading hitches must not count against the graphics level.
		_settle -= real_delta
		_window = 0.0
		_frames = 0
		return
	_window += real_delta
	_frames += 1
	if _window < config.quality_check_time:
		return
	var fps: float = _frames / _window
	_window = 0.0
	_frames = 0
	if fps >= config.minimum_fps:
		return
	if level < profiles.size() - 1:
		apply(level + 1)
		GameSettings.auto_level = level
		GameSettings.save()
	elif _scale > config.minimum_scale:
		_scale = maxf(_scale - 0.15, config.minimum_scale)
		_settle = 0.5
		_update_scale()
