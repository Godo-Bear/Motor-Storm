class_name Progress
extends RefCounted
## Everything worth keeping: world tour, garage and records. Stored on the device and, when signed
## in, in the player's account.

const VERSION: int = 1

## Emitted through the account so menus can refresh after a cloud load.
static var tour: Dictionary = {}
static var body: StringName = &"buggy"
static var paint: Color = Color(0.0, 0.56, 0.70)
static var records: Dictionary = {}
static var tutorial_done: bool = false
static var tours_won: int = 0
static var saved_at: float = 0.0
static var credits: int = 0
## Lifetime winnings: tells which of two saves got further.
static var earned: int = 0
static var upgrades: Dictionary = {}
## Stunt event id -> {"medal": 0..3, "score": best}.
static var stunts: Dictionary = {}
## Called after each save with the serialised progress.
static var on_saved: Callable = Callable()

static var _account: String = ""


static func _static_init() -> void:
	reset()


static func reset() -> void:
	tour = new_tour(1)
	body = &"buggy"
	paint = Color(0.0, 0.56, 0.70)
	records = {}
	tutorial_done = false
	tours_won = 0
	saved_at = 0.0
	credits = 0
	earned = 0
	upgrades = {}
	stunts = {}


static func new_tour(number: int) -> Dictionary:
	return {"number": number, "stop": 0, "location": 0, "points": {}, "places": [], "done": false}


static func path() -> String:
	return "user://progress.json" if _account == "" else "user://progress_%s.json" % _account


## Switches to another player's save on this device. Empty = guest.
static func use_account(username: String) -> void:
	_account = username.to_lower().validate_filename()
	reset()
	if FileAccess.file_exists(path()):
		apply(FileAccess.get_file_as_string(path()))


static func save() -> void:
	saved_at = Time.get_unix_time_from_system()
	var text: String = serialise()
	_write(text)
	if on_saved.is_valid():
		on_saved.call(text)


static func _write(text: String) -> void:
	var file: FileAccess = FileAccess.open(path(), FileAccess.WRITE)
	if file != null:
		file.store_string(text)


static func serialise() -> String:
	return JSON.stringify({"version": VERSION, "saved_at": saved_at, "tour": tour, "body": str(body), "paint": paint.to_html(false),
		"records": records, "tutorial_done": tutorial_done, "tours_won": tours_won,
		"credits": credits, "earned": earned, "upgrades": upgrades, "stunts": stunts})


## Replaces the current progress. Ignores anything malformed. Returns false if nothing was usable.
static func apply(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary:
		return false
	var data: Dictionary = parsed
	tour = _clean_tour(data.get("tour"))
	body = StringName(str(data.get("body", "buggy")))
	if not CustomModel.all_bodies().has(body):
		body = &"buggy"
	paint = Color.from_string(str(data.get("paint", "")), Color(0.0, 0.56, 0.70))
	records = data["records"] if data.get("records") is Dictionary else {}
	tutorial_done = data.get("tutorial_done") == true
	tours_won = maxi(int(_number(data.get("tours_won"))), 0)
	saved_at = _number(data.get("saved_at"))
	credits = maxi(int(_number(data.get("credits"))), 0)
	earned = maxi(int(_number(data.get("earned"))), credits)
	upgrades = Upgrades.clean(data.get("upgrades"))
	stunts = _clean_stunts(data.get("stunts"))
	return true


static func _clean_stunts(value: Variant) -> Dictionary:
	var clean: Dictionary = {}
	if value is Dictionary:
		for id: String in value:
			var row: Variant = value[id]
			if row is Dictionary:
				clean[id] = {"medal": clampi(int(_number(row.get("medal"))), 0, 3), "score": maxi(int(_number(row.get("score"))), 0)}
	return clean


static func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


static func stunt_medal(id: String) -> int:
	return int(stunts[id]["medal"]) if stunts.has(id) else 0


static func stunt_score(id: String) -> int:
	return int(stunts[id]["score"]) if stunts.has(id) else 0


## Keeps the best medal and score. Returns true for a new high score.
static func offer_stunt(id: String, medal: int, score: int) -> bool:
	var is_record: bool = score > stunt_score(id)
	stunts[id] = {"medal": maxi(medal, stunt_medal(id)), "score": maxi(score, stunt_score(id))}
	return is_record


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


static func _clean_tour(value: Variant) -> Dictionary:
	var clean: Dictionary = new_tour(1)
	if not value is Dictionary:
		return clean
	var source: Dictionary = value
	clean["number"] = maxi(int(_number(source.get("number"))), 1)
	clean["stop"] = maxi(int(_number(source.get("stop"))), 0)
	clean["location"] = clampi(int(_number(source.get("location"))), 0, clean["stop"])
	clean["done"] = source.get("done") == true
	if source.get("places") is Array:
		for place: Variant in source["places"]:
			(clean["places"] as Array).append(int(_number(place)))
	if source.get("points") is Dictionary:
		for id: String in source["points"]:
			(clean["points"] as Dictionary)[id] = int(_number(source["points"][id]))
	return clean


## Combines another save with this one, keeping whichever got further. Used on sign-in.
static func merge(text: String) -> void:
	var mine: Dictionary = {"tour": tour, "records": records, "tutorial_done": tutorial_done, "tours_won": tours_won, "saved_at": saved_at, "body": body, "paint": paint,
		"credits": credits, "earned": earned, "upgrades": upgrades, "stunts": stunts}
	if not apply(text):
		return
	if tour_rank(mine["tour"]) > tour_rank(tour):
		tour = mine["tour"]
	if (mine["saved_at"] as float) > saved_at:
		body = mine["body"]
		paint = mine["paint"]
		saved_at = mine["saved_at"]
	# Money and parts belong together, so they always come from the same save.
	if (mine["earned"] as int) > earned or (mine["earned"] == earned and (mine["credits"] as int) < credits):
		credits = mine["credits"]
		earned = mine["earned"]
		upgrades = mine["upgrades"]
	for id: String in mine["stunts"]:
		offer_stunt(id, int(mine["stunts"][id]["medal"]), int(mine["stunts"][id]["score"]))
	tutorial_done = tutorial_done or mine["tutorial_done"]
	tours_won = maxi(tours_won, mine["tours_won"])
	for track: String in mine["records"]:
		var time: float = _number(mine["records"][track])
		if time > 0.0 and (best_lap(track) <= 0.0 or time < best_lap(track)):
			records[track] = time


static func tour_rank(which: Dictionary) -> int:
	return int(which["number"]) * 1000 + int(which["stop"]) * 10 + (5 if which["done"] else 0) + (1 if which["location"] == which["stop"] else 0)


static func best_lap(track: String) -> float:
	return _number(records.get(track))


## Returns true for a new record.
static func offer_lap(track: String, time: float) -> bool:
	if time <= 0.0 or (best_lap(track) > 0.0 and time >= best_lap(track)):
		return false
	records[track] = snappedf(time, 0.001)
	return true
