class_name StuntEvents
extends RefCounted
## The list of stunt events and their scoring rules.

const DATA_FILE: String = "res://data/career/stunts.json"
const MEDALS: Array[String] = ["NO MEDAL", "BRONZE", "SILVER", "GOLD"]
const MEDAL_COLORS: Array[Color] = [Color(0.97, 0.94, 0.87, 0.4), Color(0.86, 0.53, 0.30), Color(0.80, 0.84, 0.88), Color(1.0, 0.80, 0.22)]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))
	return _data


static func all() -> Array:
	return data()["events"]


static func scoring() -> Dictionary:
	return data()["scoring"]


## Each event opens with a bronze or better in the one before it.
static func is_open(index: int) -> bool:
	return index == 0 or Progress.stunt_medal(all()[index - 1]["id"]) > 0


static func make_setup(index: int) -> RaceSetup:
	var event: Dictionary = all()[index]
	var setup: RaceSetup = RaceSetup.new()
	setup.mode = RaceSetup.Mode.STUNT
	setup.track_file = "res://data/tracks/%s.json" % event["track"]
	setup.laps = 99
	setup.stunt = event
	setup.title = event["title"]
	return setup
