class_name ParticleProfile
extends Resource
## Look of one pooled wheel/impact emitter.

@export var id: StringName = &"dust"
@export var amount: int = 28
@export var lifetime: float = 1.1
@export var color: Color = Color(0.72, 0.45, 0.28, 0.5)
@export var fade_color: Color = Color(0.75, 0.5, 0.33, 0.0)
@export var size: Vector2 = Vector2(0.5, 1.0)
## Particle scale at birth and death, relative to size.
@export var growth: Vector2 = Vector2(0.35, 1.6)
@export var speed: Vector2 = Vector2(2.0, 5.0)
@export var spread_deg: float = 28.0
@export var gravity: float = -1.0
@export var damping: float = 1.5
@export var texture: StringName = &"puff"
@export var additive: bool = false
@export var velocity_stretch: bool = false
