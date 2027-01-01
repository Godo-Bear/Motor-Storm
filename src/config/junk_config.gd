class_name JunkConfig
extends Resource
## Old cars parked along the tracks for heavy vehicles to crush.

## Vehicles from this weight up flatten them; for lighter ones they are solid until somebody has.
@export var crush_mass: float = 1900.0
## Footprint and height of a wreck before it is crushed.
@export var size: Vector3 = Vector3(1.72, 1.40, 4.1)
## Height of the bonnet, and how far the roof is set in from the ends and sides.
@export var bonnet_height: float = 0.82
@export var roof_inset: Vector2 = Vector2(0.3, 1.1)
## What is left of one, and the length of the slope that leads onto it.
@export var flat_height: float = 0.40
@export var flat_slope: float = 0.55
@export var flatten_time: float = 0.14
## Distance between wrecks parked side by side.
@export var gap: float = 2.05
## Reward and price of crushing one: heat removed, and the share of speed it costs.
@export_range(0.0, 1.0) var heat_dump: float = 0.04
@export_range(0.0, 1.0) var speed_loss: float = 0.02
## Rivals start to aim for a row, or to keep clear of it, this far ahead (metres).
@export var notice_distance: float = 75.0
@export var keep_clear: float = 1.1
## Share of the rows a heavy rival goes for; it leaves the others to you.
@export_range(0.0, 1.0) var rival_appetite: float = 0.4
## A row gets fresh wrecks when nobody is this close (metres) and it was last driven over this long ago.
@export var restock_distance: float = 130.0
@export var restock_time: float = 10.0
@export var paints: PackedColorArray = PackedColorArray()
