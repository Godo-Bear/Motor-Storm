class_name SurfaceType
extends Resource
## One row of the surface material matrix.

@export var id: StringName = &"dirt"
@export var hud_label: String = "DIRT"
@export var hud_color: Color = Color.WHITE
@export var grip: float = 1.0
## Drag as a fraction of wheel load.
@export var rolling_resistance: float = 0.02
## Speed-proportional drag, N per m/s per wheel at reference load.
@export var viscous_drag: float = 0.0
## How far (m) tires sink into the surface.
@export var sink_depth: float = 0.0
## Multiplies engine heating while driving on it.
@export var heat_modifier: float = 1.0
@export var roughness_amplitude: float = 0.0
@export var roughness_wavelength: float = 1.6
## Ruts at full wear: depth in metres, grip change and extra drag. 0 depth = the surface never wears.
@export var rut_depth: float = 0.0
@export var rut_grip: float = 0.0
@export var rut_drag: float = 0.0
@export var particle_id: StringName = &"dust"
@export var audio_loop_id: StringName = &"surface_dirt"
@export var leaves_tracks: bool = true
