class_name AdaptiveResolution
extends Node
## Steps 3D resolution down when the frame rate stays low, so weaker GPUs keep full-speed physics.

@export var config: PresentationConfig

var _step: int = 0
var _window: float = 0.0
var _frames: int = 0


func _process(delta: float) -> void:
	_window += delta / maxf(Engine.time_scale, 0.01)
	_frames += 1
	if _window < config.resolution_check_time:
		return
	var fps: float = _frames / _window
	_window = 0.0
	_frames = 0
	if fps < config.minimum_fps and _step < config.resolution_steps.size() - 1:
		_step += 1
		get_viewport().scaling_3d_scale = config.resolution_steps[_step]
