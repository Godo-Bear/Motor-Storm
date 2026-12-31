class_name RivalConfig
extends Resource
## One member of the rival pack: looks, pace and habits. There is no rubber-banding; these numbers
## are the whole difficulty.

enum Personality { AGGRESSIVE_BRAWLER, SHORTCUT_HUNTER, SMOOTH_STRATEGIST }

@export var id: StringName = &"rival"
@export var display_name: String = "Rival"
@export var personality: Personality = Personality.SMOOTH_STRATEGIST
@export var tagline: String = ""

@export_group("Car")
@export var body: StringName = &"buggy"
@export var paint_color: Color = Color.RED
@export var accent_color: Color = Color.WHITE
@export var number: int = 1

@export_group("Driving")
## Multiplies cornering speed.
@export var pace: float = 1.0
## Preferred side of the road, -1 left to 1 right.
@export_range(-1.0, 1.0) var lane: float = 0.0
@export_range(0.0, 1.0) var shortcut_appetite: float = 0.2
@export_range(0.0, 1.0) var water_appetite: float = 0.2
## Boost bursts stop at this heat and start again below boost_floor.
@export var boost_ceiling: float = 0.72
@export var boost_floor: float = 0.35
## Leans on cars beside it instead of making room.
@export_range(0.0, 1.0) var aggression: float = 0.0
