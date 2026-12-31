class_name QualityProfile
extends Resource
## One graphics level. The rules of the race never depend on it; it only decides how finely cars far
## from every camera are calculated.

@export var id: StringName = &"high"
@export var label: String = "HIGH"
## The 3D view renders at most this many lines; menus and HUD stay at full resolution.
@export var max_lines: int = 1440
@export var msaa: Viewport.MSAA = Viewport.MSAA_2X
@export var shadows: bool = true
@export var shadow_size: int = 2048
@export var shadow_distance: float = 150.0
## Dunes and cliffs throw shadows too, not only cars and scenery.
@export var terrain_shadows: bool = true
@export var glow: bool = true
## Full ground shading; off drops the finest noise layers and bump mapping.
@export var fine_ground: bool = true
@export_range(0.0, 1.0) var scatter_density: float = 1.0
@export_range(0.0, 1.0) var particle_ratio: float = 1.0
@export var far_plane: float = 1400.0
## Rivals beyond this distance from every camera are calculated 30 instead of 60 times a second.
@export var full_rate_distance: float = 150.0
