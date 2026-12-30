class_name PresentationConfig
extends Resource
## Slow-motion beats and HUD options. Never read by the vehicle simulation.

@export var explosion_time_scale: float = 0.28
@export var explosion_slowmo_time: float = 0.75
@export var crash_time_scale: float = 0.5
@export var crash_slowmo_time: float = 0.4
@export var slowmo_recover_time: float = 0.35
@export var use_mph: bool = false
@export var max_gauge_rpm: float = 8200.0

@export_group("Adaptive resolution")
## Below this frame rate the 3D view renders at a lower resolution; the HUD stays sharp.
@export var minimum_fps: float = 48.0
@export var resolution_steps: PackedFloat32Array = PackedFloat32Array([1.0, 0.85, 0.7, 0.55])
@export var resolution_check_time: float = 2.0
