class_name Economy
extends RefCounted
## What an event pays. Returned as lines so the results screen can show where the money came from.

const DATA_FILE: String = "res://data/career/economy.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))
	return _data


## Rows of {"label", "amount"}. pay_scale is the difficulty's share.
static func race_payout(place: int, finished: bool, is_career: bool, pay_scale: float, stunts: int, new_record: bool) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not finished:
		return rows
	var table: Array = data()["place"]
	var prize: float = float(table[clampi(place - 1, 0, table.size() - 1)]) * pay_scale * (float(data()["career_scale"]) if is_career else 1.0)
	rows.append({"label": "%s PLACE" % Hud.ordinal(place), "amount": _round(prize)})
	var paid_stunts: int = mini(stunts, int(data()["stunt_limit"]))
	if paid_stunts > 0:
		rows.append({"label": "%d STUNT%s" % [paid_stunts, "" if paid_stunts == 1 else "S"], "amount": paid_stunts * int(data()["stunt"])})
	if new_record:
		rows.append({"label": "NEW BEST LAP", "amount": int(data()["best_lap"])})
	return rows


## A medal pays in full once; repeating it pays a smaller share.
static func medal_payout(medal: int, best_before: int) -> int:
	var table: Array = data()["medal"]
	var full: int = int(table[clampi(medal, 0, 3)])
	return full if medal > best_before else _round(full * float(data()["medal_repeat_scale"]))


static func total(rows: Array[Dictionary]) -> int:
	var sum: int = 0
	for row: Dictionary in rows:
		sum += int(row["amount"])
	return sum


static func pay(amount: int) -> void:
	Progress.credits += amount
	Progress.earned += amount


static func _round(value: float) -> int:
	return roundi(value / 10.0) * 10


static func format(amount: int) -> String:
	var digits: String = str(absi(amount))
	var out: String = ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return "%s%s%s CR" % ["-" if amount < 0 else "", digits, out]
