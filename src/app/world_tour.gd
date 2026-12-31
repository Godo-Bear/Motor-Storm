class_name WorldTour
extends RefCounted
## Career rules on top of data/career/world_tour.json: finish in the qualifying places to fly on.

const DATA_FILE: String = "res://data/career/world_tour.json"
## Rivals get this much quicker on each further tour.
const SKILL_PER_TOUR: float = 0.03

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))
	return _data


static func stops() -> Array:
	return data()["stops"]


static func qualify_place() -> int:
	return int(data()["qualify_place"])


## The event to race next; the last one once the tour is over.
static func current_stop() -> int:
	return mini(int(Progress.tour["stop"]), stops().size() - 1)


static func location() -> int:
	return mini(int(Progress.tour["location"]), stops().size() - 1)


static func needs_flight() -> bool:
	return not is_done() and location() < current_stop()


static func is_done() -> bool:
	return Progress.tour["done"]


static func arrive() -> void:
	Progress.tour["location"] = current_stop()
	Progress.save()


static func start_next() -> void:
	Progress.tour = Progress.new_tour(int(Progress.tour["number"]) + 1)
	Progress.save()


static func make_setup() -> RaceSetup:
	var stop: Dictionary = stops()[current_stop()]
	var setup: RaceSetup = RaceSetup.new()
	setup.mode = RaceSetup.Mode.CAREER
	setup.track_file = "res://data/tracks/%s.json" % stop["track"]
	setup.rivals = RaceSetup.load_pack(setup.track_file)
	setup.skill = float(stop["skill"]) + SKILL_PER_TOUR * (int(Progress.tour["number"]) - 1)
	setup.rival_level = mini(int(stop["rival_level"]) + int(data()["level_per_tour"]) * (int(Progress.tour["number"]) - 1), Upgrades.max_level())
	setup.title = stop["title"]
	return setup


static func points_for(place: int) -> int:
	var table: Array = data()["points"]
	return int(table[place - 1]) if place >= 1 and place <= table.size() else 0


## Scores a finished event. Returns true when the player qualified; otherwise nothing is counted
## and the event can be raced again.
static func record(classification: Array[Dictionary]) -> bool:
	var place: int = 0
	for row: Dictionary in classification:
		if row["is_player"]:
			place = row["place"]
	if place < 1 or place > qualify_place() or is_done():
		return false
	var points: Dictionary = Progress.tour["points"]
	for row: Dictionary in classification:
		var id: String = str(row["id"])
		points[id] = int(points.get(id, 0)) + points_for(row["place"])
	(Progress.tour["places"] as Array).append(place)
	if int(Progress.tour["stop"]) >= stops().size() - 1:
		Progress.tour["done"] = true
		if standings()[0]["is_player"]:
			Progress.tours_won += 1
	else:
		Progress.tour["stop"] = int(Progress.tour["stop"]) + 1
	Progress.save()
	return true


## Championship table, leader first.
static func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var points: Dictionary = Progress.tour["points"]
	rows.append({"id": "player", "name": "YOU", "color": Progress.paint, "is_player": true, "points": int(points.get("player", 0))})
	for who: RivalConfig in RaceSetup.load_pack(""):
		rows.append({"id": str(who.id), "name": who.display_name, "color": who.paint_color, "is_player": false, "points": int(points.get(str(who.id), 0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["points"] != b["points"]:
			return a["points"] > b["points"]
		return a["is_player"] and not b["is_player"])
	return rows
