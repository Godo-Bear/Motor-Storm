class_name VehicleClasses
extends RefCounted
## Turns the rows of data/vehicles/classes.json into vehicles. Each starts as the reference buggy
## grown or shrunk to its own weight and wheels, which keeps the feel of springs, brakes and engine,
## and is then set apart by "scale" (multiply) and "set" (replace).

const DATA_FILE: String = "res://data/vehicles/classes.json"
const REFERENCE: String = "res://data/vehicles/rally_buggy.tres"
const DEFAULT: StringName = &"buggy"

static var _rows: Dictionary = {}
static var _order: Array[StringName] = []
static var _configs: Dictionary[StringName, VehicleConfig] = {}


static func _load() -> void:
	if not _rows.is_empty():
		return
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))["classes"]:
		_rows[StringName(row["id"])] = row
		_order.append(StringName(row["id"]))


## Built-in vehicles, lightest first.
static func ids() -> Array[StringName]:
	_load()
	return _order


static func has(id: StringName) -> bool:
	_load()
	return _rows.has(id)


## The class a body drives as; uploaded models name theirs in their .json, or drive like the buggy.
static func class_of(body: StringName) -> StringName:
	_load()
	var wanted: StringName = StringName(str(CustomModel.options(body).get("drives_like", body)))
	return wanted if _rows.has(wanted) else DEFAULT


static func row(body: StringName) -> Dictionary:
	return _rows[class_of(body)]


## A shared config: duplicate it before changing anything.
static func config(body: StringName) -> VehicleConfig:
	var id: StringName = class_of(body)
	if not _configs.has(id):
		_configs[id] = _build(_rows[id])
	return _configs[id]


static func _build(row_data: Dictionary) -> VehicleConfig:
	var base: VehicleConfig = load(REFERENCE)
	var made: VehicleConfig = base.duplicate() as VehicleConfig
	for system: String in ["tires", "powertrain", "steering", "air", "landing", "heat", "damage"]:
		made.set(system, (base.get(system) as Resource).duplicate())
	made.id = StringName(row_data["id"])
	made.body = made.id
	made.display_name = row_data["name"]
	if row_data.has("axles"):
		_fit_axles(made, base, row_data["axles"])
	else:
		_fit_axles(made, base, [{"like": 0}, {"like": 1}])
	if row_data.has("mass"):
		_fit_mass(made, base, float(row_data["mass"]))
	if row_data.has("hull"):
		var points: PackedVector3Array = PackedVector3Array()
		for corner: Array in row_data["hull"]:
			for side: float in [-1.0, 1.0]:
				points.append(Vector3(corner[0] * side, corner[1], corner[2]))
		made.hull_points = points
	if row_data.has("balance"):
		made.balance = BalanceConfig.new()
	var scales: Dictionary = row_data.get("scale", {})
	for path: String in scales:
		_apply(made, path, func(old: Variant) -> Variant: return _scaled(old, scales[path]))
	var settings: Dictionary = row_data.get("set", {})
	for path: String in settings:
		_apply(made, path, func(old: Variant) -> Variant: return _like(settings[path], old))
	return made


static func _fit_axles(made: VehicleConfig, base: VehicleConfig, rows: Array) -> void:
	var axles: Array[AxleConfig] = []
	for entry: Dictionary in rows:
		var axle: AxleConfig = base.axles[int(entry["like"])].duplicate() as AxleConfig
		var stock_radius: float = axle.wheel_radius
		for key: String in entry:
			if key != "like":
				axle.set(key, _like(entry[key], axle.get(key)))
		# Longer springs keep their stiffness; the bump stop sits the same distance above the end.
		if entry.has("rest_length") and not entry.has("bump_stop_start"):
			axle.bump_stop_start = axle.rest_length * 0.62
		var size: float = axle.wheel_radius / stock_radius
		axle.wheel_inertia *= size * size
		axle.brake_torque *= size
		axle.handbrake_torque *= size
		axles.append(axle)
	made.axles = axles


## Same accelerations as the reference car, whatever the weight and the wheel size.
static func _fit_mass(made: VehicleConfig, base: VehicleConfig, new_mass: float) -> void:
	var heavier: float = new_mass / base.mass
	var wheels: int = 0
	for axle: AxleConfig in made.axles:
		wheels += axle.wheel_names.size()
	var per_wheel: float = heavier * 4.0 / wheels
	made.mass = new_mass
	made.inertia = base.inertia * heavier
	made.drag_area *= heavier
	made.downforce *= heavier
	for axle: AxleConfig in made.axles:
		for property: StringName in [&"spring_rate", &"bump_damping", &"rebound_damping", &"bump_stop_rate", &"anti_roll_rate", &"max_load", &"max_load_on_vehicles", &"brake_torque", &"handbrake_torque", &"wheel_inertia"]:
			axle.set(property, float(axle.get(property)) * per_wheel)
	made.tires.reference_load *= per_wheel
	var size: float = made.axles[made.axles.size() - 1].wheel_radius / base.axles[1].wheel_radius
	made.powertrain.final_drive *= size
	made.powertrain.torque_curve = _scaled(made.powertrain.torque_curve, heavier)
	made.powertrain.engine_brake_torque *= heavier
	# In step with the wheel inertia, or left and right wheel would shake each other to pieces.
	made.powertrain.differential_lock *= per_wheel * size * size


## "tires.mu_lateral", "axles.spring_rate" (every axle), "axles.0.max_steer_deg" or "mass".
static func _apply(made: VehicleConfig, path: String, change: Callable) -> void:
	var steps: PackedStringArray = path.split(".")
	var property: String = steps[steps.size() - 1]
	var targets: Array[Resource] = []
	if steps.size() == 1:
		targets.append(made)
	elif steps[0] == "axles":
		if steps.size() == 3:
			targets.append(made.axles[int(steps[1])])
		else:
			targets.assign(made.axles)
	else:
		targets.append(made.get(steps[0]) as Resource)
	for target: Resource in targets:
		assert(property in target, "classes.json: no such value '%s'" % path)
		target.set(property, change.call(target.get(property)))


static func _scaled(value: Variant, factor: Variant) -> Variant:
	if value is PackedVector2Array:
		var curve: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in value:
			curve.append(Vector2(point.x, point.y * float(factor)))
		return curve
	if value is Vector3 and factor is Array:
		return (value as Vector3) * (_like(factor, value) as Vector3)
	return value * float(factor)


## Reads a JSON value as whatever type the setting already has.
static func _like(value: Variant, old: Variant) -> Variant:
	if old is Vector3:
		return Vector3(value[0], value[1], value[2])
	if old is Array[StringName]:
		var names: Array[StringName] = []
		for each: String in value:
			names.append(StringName(each))
		return names
	if old is Dictionary[StringName, float]:
		var table: Dictionary[StringName, float] = {}
		for key: String in value:
			table[StringName(key)] = float(value[key])
		return table
	if old is PackedVector2Array:
		var curve: PackedVector2Array = PackedVector2Array()
		for i: int in range(0, (value as Array).size(), 2):
			curve.append(Vector2(value[i], value[i + 1]))
		return curve
	if old is PackedFloat32Array:
		return PackedFloat32Array(value as Array)
	if old is int:
		return int(value)
	return value
