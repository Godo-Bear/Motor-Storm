class_name Upgrades
extends RefCounted
## Upgrade shop rules on top of data/career/upgrades.json, and the only place that turns levels into
## vehicle numbers. Rivals go through the same function as the player.

const DATA_FILE: String = "res://data/career/upgrades.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))
	return _data


static func all() -> Array:
	return data()["upgrades"]


static func max_level() -> int:
	return (data()["costs"] as Array).size()


## Price of the next level, or -1 when maxed out or unknown.
static func price(id: String) -> int:
	if not all().any(func(row: Dictionary) -> bool: return row["id"] == id):
		return -1
	var level: int = Progress.upgrade_level(id)
	return -1 if level >= max_level() else int(data()["costs"][level])


static func can_buy(id: String) -> bool:
	var cost: int = price(id)
	return cost >= 0 and Progress.credits >= cost


static func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	Progress.credits -= price(id)
	Progress.upgrades[id] = Progress.upgrade_level(id) + 1
	Progress.save()
	return true


## The same level in everything, for rivals.
static func uniform(level: int) -> Dictionary:
	var levels: Dictionary = {}
	for row: Dictionary in all():
		levels[row["id"]] = clampi(level, 0, max_level())
	return levels


## Drops unknown ids and clamps levels; used for saves and for cars announced by other players.
static func clean(value: Variant) -> Dictionary:
	var levels: Dictionary = {}
	if value is Dictionary:
		for row: Dictionary in all():
			var level: Variant = (value as Dictionary).get(row["id"])
			if level is float or level is int:
				levels[row["id"]] = clampi(int(level), 0, max_level())
	return levels


## Returns an independent config with the levels applied. The original is never touched.
static func tuned(base: VehicleConfig, levels: Dictionary) -> VehicleConfig:
	var config: VehicleConfig = base.duplicate() as VehicleConfig
	var own: Dictionary[String, bool] = {}
	for row: Dictionary in all():
		var level: int = int(levels.get(row["id"], 0))
		if level <= 0:
			continue
		for effect: Dictionary in row["effects"]:
			var path: PackedStringArray = (effect["path"] as String).split(".")
			if not own.has(path[0]):
				own[path[0]] = true
				_own_copy(config, path[0])
			var targets: Array[Resource] = []
			if path[0] == "axles":
				targets.assign(config.axles)
			else:
				targets.append(config.get(path[0]) as Resource)
			for target: Resource in targets:
				target.set(path[1], _changed(target.get(path[1]), effect, level))
	return config


static func _own_copy(config: VehicleConfig, system: String) -> void:
	if system != "axles":
		config.set(system, (config.get(system) as Resource).duplicate())
		return
	var axles: Array[AxleConfig] = []
	for axle: AxleConfig in config.axles:
		axles.append(axle.duplicate() as AxleConfig)
	config.axles = axles


static func _changed(value: Variant, effect: Dictionary, level: int) -> Variant:
	var factor: float = 1.0 + float(effect.get("scale", 0.0)) * level
	var offset: float = float(effect.get("add", 0.0)) * level
	if value is PackedVector2Array:
		var curve: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in value:
			curve.append(Vector2(point.x, point.y * factor + offset))
		return curve
	return float(value) * factor + offset
