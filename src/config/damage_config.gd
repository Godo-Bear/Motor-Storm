class_name DamageConfig
extends Resource

## Collision severity is the velocity change (m/s) the hit caused, so mass differences matter automatically.
@export var scrape_speed: float = 0.5
@export var damage_speed: float = 3.5
@export var crash_speed: float = 12.5
@export var damage_per_speed: float = 0.035
## Hits on the underside (bottoming out) count at this fraction.
@export_range(0.0, 1.0) var underside_scale: float = 0.3
@export var severity_window: float = 0.05
## Normalised damage at which each cosmetic stage begins.
@export var stage_thresholds: PackedFloat32Array = PackedFloat32Array([0.15, 0.4, 0.7])
## Damage from standing right in another car's explosion; less further away. 1 wrecks a fresh car.
## Being driven over: vehicles this many times heavier can do it, how fast the damage adds up while
## they are on top, and the approach speed (m/s) that flattens at once.
@export var crush_mass_ratio: float = 2.0
@export var crush_damage_rate: float = 1.6
@export var crush_speed: float = 5.0
## Height left of a flattened car, and the share of its springs that still works.
@export var crushed_height: float = 0.36
@export var crushed_springs: float = 0.3
## Share of the bump that still pushes a flattened car along.
@export var crush_shove: float = 0.15
@export var blast_damage: float = 1.6
@export var hits_that_detach: float = 7.0
@export var crash_tumble_rate: float = 3.2
@export var wreck_linear_damp: float = 0.25
@export var wreck_angular_damp: float = 0.5
@export var crash_respawn_delay: float = 2.4
@export var explosion_respawn_delay: float = 2.6
@export var rollover_time: float = 1.3
@export var rollover_up_dot: float = 0.35
@export var respawn_speed: float = 9.0
@export var respawn_protection: float = 1.2
