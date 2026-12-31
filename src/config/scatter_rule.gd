class_name ScatterRule
extends Resource
## One kind of prop sprinkled over a biome's open ground.

## Mesh id from PropLibrary, or the name of a model in assets/props/.
@export var prop: StringName = &"pebble"
@export var count: int = 500
@export var size: Vector2 = Vector2(0.6, 1.5)
## Above 1, small sizes are more common than large ones.
@export var size_bias: float = 2.0
## Metres kept free beside the road. 0 also lets a few land on the road itself.
@export var clearance: float = 3.0
## Chance to skip a spot that is not on the biome's brush surface.
@export_range(0.0, 1.0) var brush_bias: float = 0.0
## 0 spreads evenly; higher values gather props into groves with clearings between them.
@export_range(0.0, 1.0) var grove: float = 0.0
@export var avoid_surfaces: Array[StringName] = [&"mud"]
@export var max_slope: float = 0.8
@export var max_height: float = 1000.0
@export var tint_a: Color = Color.WHITE
@export var tint_b: Color = Color.WHITE
@export var casts_shadow: bool = true
## Trunk collider. 0 = the car drives through it.
@export var collider_radius: float = 0.0
@export var collider_height: float = 4.0
## Splits instances into sectors x sectors groups for culling.
@export_range(1, 6) var sectors: int = 2
