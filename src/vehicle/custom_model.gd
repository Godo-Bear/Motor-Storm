class_name CustomModel
extends RefCounted
## Finds car models dropped into assets/vehicles and turns whatever is inside into the node layout
## the game expects. A file named after a built-in body replaces it; any other name adds a new car
## to the garage. An optional <name>.json next to it can set turn_deg, size, lift and title.

const FOLDER: String = "res://assets/vehicles/"
const EXTENSIONS: PackedStringArray = ["glb", "gltf", "fbx", "tscn"]
const WHEEL_WORDS: PackedStringArray = ["wheel", "tire", "tyre"]
## Length of a vehicle compared with the distance between its first and last axle.
const LENGTH_PER_WHEELBASE: float = 1.52

static var _found: Dictionary[StringName, String] = {}
static var _searched: bool = false


static func files() -> Dictionary[StringName, String]:
	if not _searched:
		_searched = true
		for entry: String in ResourceLoader.list_directory(FOLDER):
			if EXTENSIONS.has(entry.get_extension().to_lower()):
				_found[StringName(entry.get_basename().to_snake_case())] = FOLDER + entry
	return _found


## Built-in bodies first, then uploaded ones.
static func all_bodies() -> Array[StringName]:
	var bodies: Array[StringName] = VehicleClasses.ids().duplicate()
	for body: StringName in files():
		if not bodies.has(body):
			bodies.append(body)
	return bodies


static func options(body: StringName) -> Dictionary:
	if not files().has(body):
		return {}
	var path: String = files()[body].get_basename() + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func title(body: StringName) -> String:
	return str(options(body).get("title", String(body).replace("_", " "))).to_upper()


## Returns a scene in the layout of docs/ASSET_PIPELINE.md, or null when there is no such model.
static func open(config: VehicleConfig) -> Node3D:
	var scene: PackedScene = config.model_scene
	if scene == null and files().has(config.body):
		scene = load(files()[config.body]) as PackedScene
	if scene == null:
		return null
	var model: Node3D = scene.instantiate() as Node3D
	if model == null:
		push_warning("%s: the model's root must be a 3D node" % config.body)
		return null
	if model.find_child("ChassisMesh", true, false) != null:
		return model
	var tidy: Node3D = arrange(model, config, options(config.body))
	model.free()
	return tidy


static func _is_wheel_name(node_name: String) -> bool:
	var lower: String = node_name.to_lower()
	if lower.contains("steering") or lower.contains("arch") or lower.contains("spare"):
		return false
	for word: String in WHEEL_WORDS:
		if lower.contains(word):
			return true
	return false


## +1 = front, -1 = rear, 0 = the name does not say.
static func _end_of(node_name: String) -> int:
	var lower: String = node_name.to_snake_case()
	for word: String in lower.split("_"):
		if word in ["front", "f", "fl", "fr", "lf", "rf"]:
			return 1
		if word in ["rear", "back", "rl", "rr", "bl", "br", "lr", "lb", "rb"]:
			return -1
	return 1 if lower.contains("front") else (-1 if lower.contains("rear") or lower.contains("back") else 0)


static func _collect(node: Node, xform: Transform3D, wheel: Node, pieces: Array[Dictionary]) -> void:
	var here: Transform3D = xform
	if node is Node3D:
		if not (node as Node3D).visible or String(node.name) == "CollisionHull":
			return
		here = xform * (node as Node3D).transform
	var owner_wheel: Node = wheel
	if wheel == null and _is_wheel_name(node.name):
		owner_wheel = node
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		pieces.append({"node": mesh_node, "xform": here, "wheel": owner_wheel, "box": here * mesh_node.mesh.get_aabb()})
	for child: Node in node.get_children():
		_collect(child, here, owner_wheel, pieces)


static func _bounds(pieces: Array[Dictionary]) -> AABB:
	var box: AABB = AABB()
	for i: int in pieces.size():
		box = pieces[i]["box"] if i == 0 else box.merge(pieces[i]["box"])
	return box


## Works out which way the model faces, how big it is and which pieces are wheels.
static func arrange(model: Node3D, config: VehicleConfig, extra: Dictionary = {}) -> Node3D:
	var pieces: Array[Dictionary] = []
	_collect(model, Transform3D.IDENTITY, null, pieces)
	if pieces.is_empty():
		push_warning("%s: the model has no meshes" % config.body)
		return null
	var whole: AABB = _bounds(pieces)
	var groups: Dictionary[Node, Array] = {}
	for piece: Dictionary in pieces:
		if piece["wheel"] != null:
			if not groups.has(piece["wheel"]):
				groups[piece["wheel"]] = []
			groups[piece["wheel"]].append(piece)

	# Lengthways axis, then which end is the nose. glTF models face +Z unless the names disagree.
	var is_sideways: bool = whole.size.x > whole.size.z * 1.15
	var forward: Vector3 = Vector3.RIGHT if is_sideways else Vector3.BACK
	var vote: float = 0.0
	for wheel: Node in groups:
		var place: Vector3 = _bounds(_typed(groups[wheel])).get_center() - whole.get_center()
		vote += _end_of(wheel.name) * place.dot(forward)
	if vote < 0.0:
		forward = -forward
	forward = forward.rotated(Vector3.UP, deg_to_rad(float(extra.get("turn_deg", 0.0))))
	var turn: Basis = Basis.looking_at(forward).inverse()

	# A wheel for each end and side, or none at all: a half-matched set would look broken.
	var front_axle: AxleConfig = config.axles[0]
	var rear_axle: AxleConfig = config.axles[-1]
	var spots: Dictionary[Node, Vector3] = {}
	var nose: float = INF
	var tail: float = -INF
	for wheel: Node in groups:
		var box: AABB = _bounds(_typed(groups[wheel]))
		if box.size[box.size.max_axis_index()] > whole.size[whole.size.max_axis_index()] * 0.45:
			spots.clear()
			break
		spots[wheel] = turn * (box.get_center() - whole.get_center())
		nose = minf(nose, spots[wheel].z)
		tail = maxf(tail, spots[wheel].z)
	var corners: Dictionary[StringName, Array] = {}
	for wheel: Node in spots:
		var along: float = lerpf(front_axle.mount.z, rear_axle.mount.z, inverse_lerp(nose, tail, spots[wheel].z) if tail > nose else 0.0)
		var nearest: AxleConfig = front_axle
		for axle: AxleConfig in config.axles:
			if absf(axle.mount.z - along) < absf(nearest.mount.z - along):
				nearest = axle
		var corner: StringName = nearest.wheel_names[0 if spots[wheel].x < 0.0 else -1]
		if not corners.has(corner):
			corners[corner] = []
		corners[corner].append_array(groups[wheel])
	for corner: StringName in front_axle.wheel_names + rear_axle.wheel_names:
		if not corners.has(corner):
			corners.clear()
			break

	var factor: float
	var shift: Vector3
	var middle: Vector3 = turn * whole.get_center()
	var hub_height: float = config.standing_hub_height()
	var upright: Transform3D = Transform3D(turn, Vector3.ZERO)
	if corners.is_empty():
		factor = LENGTH_PER_WHEELBASE * (rear_axle.mount.z - front_axle.mount.z) / maxf((upright * whole).size.z, 0.001)
		shift = Vector3(-middle.x * factor, hub_height - front_axle.wheel_radius - (upright * whole).position.y * factor, -middle.z * factor)
	else:
		var front: Vector3 = _middle_of(corners, front_axle, turn)
		var rear: Vector3 = _middle_of(corners, rear_axle, turn)
		var center: Vector3 = (front + rear) * 0.5
		factor = (rear_axle.mount.z - front_axle.mount.z) / maxf(absf(front.z - rear.z), 0.001)
		shift = Vector3(-center.x * factor, hub_height - center.y * factor, (front_axle.mount.z + rear_axle.mount.z) * 0.5 - center.z * factor)
	factor *= float(extra.get("size", 1.0))
	shift.y += float(extra.get("lift", 0.0))
	var fit: Transform3D = Transform3D(turn.scaled(Vector3.ONE * factor), shift)

	var result: Node3D = Node3D.new()
	var in_wheel: Dictionary[Node, bool] = {}
	for axle: AxleConfig in config.axles:
		for corner: StringName in axle.wheel_names:
			var holder: Node3D = Node3D.new()
			holder.name = corner
			result.add_child(holder)
			if not corners.has(corner):
				# Part of the body, or a wheel this model does not have: an empty holder keeps built-in ones away.
				continue
			var box: AABB = fit * _bounds(_typed(corners[corner]))
			var grow: float = axle.wheel_radius * 2.0 / maxf(maxf(box.size.y, box.size.z), 0.01)
			var center_wheel: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * grow), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -box.get_center()) * fit
			for piece: Dictionary in corners[corner]:
				in_wheel[piece["node"]] = true
			holder.add_child(_merge(_typed(corners[corner]), center_wheel, config))
	var chassis_pieces: Array[Dictionary] = pieces.filter(func(piece: Dictionary) -> bool: return not in_wheel.has(piece["node"]))
	var chassis: Node3D = Node3D.new()
	chassis.name = "ChassisMesh"
	result.add_child(chassis)
	chassis.add_child(_merge(chassis_pieces, fit, config))
	return result


static func _middle_of(corners: Dictionary[StringName, Array], axle: AxleConfig, turn: Basis) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for corner: StringName in axle.wheel_names:
		sum += turn * _bounds(_typed(corners[corner])).get_center()
	return sum / axle.wheel_names.size()


static func _typed(values: Array) -> Array[Dictionary]:
	var typed: Array[Dictionary] = []
	typed.assign(values)
	return typed


## Bakes many small meshes into one surface per material, so a detailed model stays cheap to draw.
static func _merge(pieces: Array[Dictionary], fit: Transform3D, config: VehicleConfig) -> MeshInstance3D:
	var tools: Dictionary[Material, SurfaceTool] = {}
	for piece: Dictionary in pieces:
		var node: MeshInstance3D = piece["node"]
		for surface: int in node.mesh.get_surface_count():
			var material: Material = node.get_active_material(surface)
			if not tools.has(material):
				tools[material] = SurfaceTool.new()
				tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[material].append_from(node.mesh, surface, fit * (piece["xform"] as Transform3D))
	var merged: ArrayMesh = ArrayMesh.new()
	for material: Material in tools:
		tools[material].commit(merged)
		merged.surface_set_material(merged.get_surface_count() - 1, _painted(material, config))
	var made: MeshInstance3D = MeshInstance3D.new()
	made.mesh = merged
	return made


## Materials named "...paint..." take the colour chosen in the garage.
static func _painted(material: Material, config: VehicleConfig) -> Material:
	var standard: BaseMaterial3D = material as BaseMaterial3D
	if standard == null or not standard.resource_name.to_lower().contains("paint"):
		return material
	var copy: BaseMaterial3D = standard.duplicate() as BaseMaterial3D
	copy.albedo_color = config.paint_color
	return copy
