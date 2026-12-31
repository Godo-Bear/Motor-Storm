class_name BiomeConfig
extends Resource
## Everything that makes one part of the world look, sound and drive differently.

enum Horizon { MESAS, PEAKS, HILLS, DUNES }
enum Weather { CLEAR, SNOW, RAIN, BLOWING_DUST }

@export var id: StringName = &"red_rock"
@export var display_name: String = "Red-Rock Desert"
@export var loading_text: String = "BUILDING THE CANYON..."

@export_group("Heat")
## Engine temperature floor and heating multiplier: the climate is a gameplay rule.
@export var ambient_heat: float = 0.08
@export var ambient_heat_scale: float = 1.0

@export_group("Surfaces")
@export var road_surface: StringName = &"packed_dirt"
@export var shoulder_surface: StringName = &"gravel"
@export var ground_surface: StringName = &"sand"
@export var brush_surface: StringName = &"foliage"
@export var cliff_surface: StringName = &"rock"
@export var brush_frequency: float = 0.022
## Lower = more brush.
@export var brush_threshold: float = 0.24
@export var cliff_slope: float = 0.65

@export_group("Ground colours")
@export var ground_a: Color = Color(0.72, 0.46, 0.29)
@export var ground_b: Color = Color(0.58, 0.32, 0.19)
@export var brush_tint: Color = Color(0.47, 0.42, 0.21)
@export var road_a: Color = Color(0.70, 0.47, 0.31)
@export var road_b: Color = Color(0.50, 0.30, 0.19)
@export var mud_a: Color = Color(0.20, 0.115, 0.07)
@export var mud_b: Color = Color(0.095, 0.055, 0.035)
@export var plain_color: Color = Color(0.58, 0.31, 0.18)

@export_group("Rock")
@export var rock_a: Color = Color(0.62, 0.25, 0.13)
@export var rock_b: Color = Color(0.36, 0.13, 0.08)
@export var rock_c: Color = Color(0.80, 0.52, 0.34)
## 1 = layered sandstone, 0 = plain massive rock.
@export_range(0.0, 1.0) var strata: float = 1.0
## Moss, sand or snow lying on top of rocks.
@export var cover_color: Color = Color(0.8, 0.52, 0.34)
@export_range(0.0, 1.0) var cover: float = 0.0

@export_group("Water")
@export var water_shallow: Color = Color(0.30, 0.36, 0.28)
@export var water_deep: Color = Color(0.06, 0.20, 0.20)

@export_group("Sky and light")
@export var sky_zenith: Color = Color(0.13, 0.30, 0.55)
@export var sky_middle: Color = Color(0.45, 0.62, 0.74)
@export var sky_horizon: Color = Color(0.93, 0.74, 0.54)
@export var sky_ground: Color = Color(0.45, 0.26, 0.16)
@export var sun_glow: Color = Color(1.0, 0.62, 0.32)
@export var cloud_color: Color = Color(1.0, 0.92, 0.84)
@export_range(0.0, 1.0) var cloud_cover: float = 0.35
@export_range(0.0, 1.0) var stars: float = 0.0
@export var sun_angles: Vector2 = Vector2(-34, -52)
@export var sun_color: Color = Color(1, 0.86, 0.68)
@export var sun_energy: float = 1.7
@export var ambient_energy: float = 0.85
@export var fog_color: Color = Color(0.9, 0.68, 0.5)
@export var fog_energy: float = 0.9
@export var fog_density: float = 0.0011
@export var exposure: float = 1.0
@export var headlights: bool = false
@export var weather: Weather = Weather.CLEAR

@export_group("Dressing")
@export var horizon: Horizon = Horizon.MESAS
## Horizon snow line in metres. Above 1000 = none.
@export var snow_line: float = 9999.0
@export var dust_color: Color = Color(0.8, 0.56, 0.38)
@export var scatter: Array[ScatterRule] = []


static func load_biome(biome_id: String) -> BiomeConfig:
	return load("res://data/biomes/%s.tres" % biome_id) as BiomeConfig
