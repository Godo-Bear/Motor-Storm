class_name QualityProfile
extends Resource
## One graphics level. Changes looks only; the simulation always runs at the same rate.

@export var id: StringName = &"high"
@export var label: String = "HIGH"
## The 3D view renders at most this many lines; menus and HUD stay at full resolution.
@export var max_lines: int = 1440
@export var msaa: Viewport.MSAA = Viewport.MSAA_2X
@export var shadows: bool = true
@export var shadow_size: int = 2048
@export var shadow_distance: float = 150.0
@export var glow: bool = true
## Full ground shading; off drops the finest noise layers and bump mapping.
@export var fine_ground: bool = true
@export_range(0.0, 1.0) var scatter_density: float = 1.0
@export_range(0.0, 1.0) var particle_ratio: float = 1.0
@export var far_plane: float = 1400.0
