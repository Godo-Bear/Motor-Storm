class_name VehicleAssetAdapter
extends RefCounted
## Maps art onto the simulation using the naming contract in docs/ASSET_PIPELINE.md. Custom models
## and primitive fallbacks can be mixed: whatever a model lacks is filled in.

const NODE_CHASSIS: StringName = &"ChassisMesh"
const NODE_HULL: StringName = &"CollisionHull"
const FACE_LEFT: Basis = Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))
const PART_PREFIX: String = "Part_"
const WHEEL_PREFIX: String = "Wheel_"
const SOCKETS: Array[StringName] = [&"Socket_Exhaust_L", &"Socket_Exhaust_R", &"Socket_Engine_Heat", &"Socket_Camera_Chase", &"Socket_Driver"]
const REQUIRED_MODEL_NODES: Array[StringName] = [&"ChassisMesh", &"Wheel_FL", &"Wheel_FR", &"Wheel_RL", &"Wheel_RR"]

## Wheel positions read from a custom model, keyed by wheel name.
var wheel_pivot_overrides: Dictionary[StringName, Vector3] = {}
## Names of nodes that came from fallback art, for logs and tests.
var fallbacks_used: PackedStringArray = PackedStringArray()

var _root: VehicleController
var _config: VehicleConfig
var _sockets: Dictionary[StringName, Node3D] = {}
var _wheels: Dictionary[StringName, Node3D] = {}
var _parts: Array[Node3D] = []
var _detached: int = 0
var _links: Array[Dictionary] = []
var _link_mesh: MultiMesh
## Built-in wheels, one draw call per axle.
var _wheel_sets: Array[MultiMeshInstance3D] = []
var _chassis: MeshInstance3D
## Built-in bodywork with every part welded on, drawn until something breaks off, and without them.
var _whole_mesh: ArrayMesh
var _bare_mesh: Mesh
var _body_material: ShaderMaterial
var _wheel_material: ShaderMaterial
var _scorched: StandardMaterial3D
var _model_yaw: Basis = Basis.IDENTITY


## Checks a candidate model scene. Returns problems; empty = drops straight in.
static func validate_model(model: Node) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	for required: StringName in REQUIRED_MODEL_NODES:
		if model.find_child(required, true, false) == null:
			problems.append("missing node '%s' (fallback art will be used)" % required)
	for socket_name: StringName in SOCKETS:
		if model.find_child(socket_name, true, false) == null:
			problems.append("missing socket '%s' (config position will be used)" % socket_name)
	var front: Node3D = model.find_child("Wheel_FL", true, false) as Node3D
	var rear: Node3D = model.find_child("Wheel_RL", true, false) as Node3D
	if front != null and rear != null:
		var front_position: Vector3 = _relative_transform(front, model).origin
		if front_position.z > _relative_transform(rear, model).origin.z:
			problems.append("model faces +Z: rotate it 180 degrees or set model_yaw_offset_deg = 180")
		elif front_position.x > 0.0:
			problems.append("Wheel_FL is on the right-hand side: left/right names are swapped")
	return problems


func bind(root: VehicleController, config: VehicleConfig) -> void:
	_root = root
	_config = config
	_scorched = Materials.paint(Color(0.035, 0.03, 0.028), 0.1, 0.95)
	_model_yaw = Basis(Vector3.UP, deg_to_rad(config.model_yaw_offset_deg))
	var model: Node3D = CustomModel.open(config)
	if config.model_scene != null and model != null:
		for problem: String in validate_model(model):
			push_warning("%s: %s" % [config.id, problem])
	_bind_chassis(model)
	_bind_wheels(model)
	_bind_sockets(model)
	_bind_hull(model)
	if model != null:
		model.free()


func socket(socket_name: StringName) -> Node3D:
	return _sockets[socket_name]


func wheel_node(wheel_name: StringName) -> Node3D:
	return _wheels[wheel_name]


func parts() -> Array[Node3D]:
	return _parts


func update_wheels(states: Array[WheelState]) -> void:
	for state: WheelState in states:
		var hub: Vector3 = state.hub_position()
		var turned: Basis = Basis(Vector3.UP, -state.steer_angle) * Basis(Vector3.RIGHT, -state.spin_angle)
		if _wheel_sets.is_empty():
			_wheels[state.name].transform = Transform3D(turned, hub)
		else:
			# The mesh's outer face points +X, so left wheels turn around.
			_wheel_sets[state.axle_index].multimesh.set_instance_transform(0 if state.is_left or state.partner == null else 1, Transform3D(turned * FACE_LEFT if state.is_left else turned, hub))
	for i: int in _links.size():
		var link: Dictionary = _links[i]
		var state: WheelState = link["state"]
		var from: Vector3 = link["anchor"]
		var to: Vector3 = state.hub_position() + (link["offset"] as Vector3)
		var direction: Vector3 = to - from
		var radius: float = link["radius"]
		_link_mesh.set_instance_transform(i, Transform3D(Basis.looking_at(direction) * Basis.from_scale(Vector3(radius, radius, direction.length())), from))


## Called once the solver has created wheel states: draws suspension arms for fallback art.
func attach_links(states: Array[WheelState]) -> void:
	if not fallbacks_used.has(String(NODE_CHASSIS)):
		return
	for state: WheelState in states:
		var side: float = signf(state.mount.x)
		var inner: float = side * 0.34
		for reach: float in [-0.28, 0.28]:
			_add_link(0.032, state, Vector3(inner, -0.18, state.mount.z + reach), Vector3(-side * 0.12, -0.07, 0))
		_add_link(0.06, state, Vector3(side * 0.42, 0.42, state.mount.z * 0.96), Vector3(-side * 0.2, 0.0, 0))
	# One draw call for every arm and spring.
	_link_mesh = MultiMesh.new()
	_link_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_link_mesh.mesh = FallbackVehicleMesh.build_link()
	_link_mesh.instance_count = _links.size()
	_link_mesh.custom_aabb = AABB(Vector3(-1.2, -1.2, -2.2), Vector3(2.4, 2.4, 4.4))
	_add_multimesh(_link_mesh, _body_material)


func detach_parts(count: int) -> Array[Node3D]:
	var removed: Array[Node3D] = []
	if _whole_mesh != null and _detached == 0 and count > 0:
		_chassis.mesh = _bare_mesh
		_show_parts(true)
	while removed.size() < count and _detached < _parts.size():
		var part: Node3D = _parts[_detached]
		_detached += 1
		part.visible = false
		removed.append(part)
	return removed


## Part nodes sit at the vehicle origin, so their real position comes from their geometry.
func part_center(part: Node3D) -> Vector3:
	for node: Node in part.get_children():
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node != null:
			return mesh_node.global_transform * mesh_node.get_aabb().get_center()
	return part.global_position


func restore_parts() -> void:
	_detached = 0
	if _whole_mesh != null:
		_chassis.mesh = _whole_mesh
	_show_parts(_whole_mesh == null)


func _show_parts(shown: bool) -> void:
	for part: Node3D in _parts:
		part.visible = shown


func set_scorched(active: bool) -> void:
	for node: Node in _root.find_children("*", "MeshInstance3D", true, false):
		if node.is_in_group(&"vehicle_art"):
			(node as MeshInstance3D).material_override = _scorched if active else null
	for wheels: MultiMeshInstance3D in _wheel_sets:
		wheels.material_override = _scorched if active else _wheel_material


# --- Binding --------------------------------------------------------------------------------------

func _bind_chassis(model: Node3D) -> void:
	var chassis: MeshInstance3D = _ensure(NODE_CHASSIS, MeshInstance3D.new()) as MeshInstance3D
	chassis.add_to_group(&"vehicle_art")
	var source: Node3D = model.find_child(NODE_CHASSIS, true, false) as Node3D if model != null else null
	if source != null:
		_adopt(source, chassis, _relative_transform(source, model))
		for node: Node in model.find_children(PART_PREFIX + "*", "Node3D", true, false):
			var holder: Node3D = _add_part(StringName(node.name))
			_adopt(node as Node3D, holder, _relative_transform(node as Node3D, model))
		return
	if chassis.mesh != null:
		return
	fallbacks_used.append(String(NODE_CHASSIS))
	_body_material = FallbackVehicleMesh.build_material(_config, false)
	var is_rival: bool = _root.is_light
	var meshes: Dictionary[StringName, Mesh] = FallbackVehicleMesh.build_chassis(_config, is_rival)
	_bare_mesh = _weld([meshes[NODE_CHASSIS], FallbackVehicleMesh.build_number(_config)], FallbackVehicleMesh.build_driver(_config))
	meshes.erase(NODE_CHASSIS)
	var pieces: Array[Mesh] = [_bare_mesh]
	for key: StringName in meshes:
		_add_mesh(_add_part(key), meshes[key], _body_material)
		pieces.append(meshes[key])
	_whole_mesh = _weld(pieces, null)
	_chassis = chassis
	chassis.mesh = _whole_mesh
	chassis.set_surface_override_material(0, _body_material)
	_show_parts(false)


## One mesh is one draw call, two with its shadow; a car in pieces would be a dozen.
func _weld(pieces: Array[Mesh], driver: Mesh) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	for piece: Mesh in pieces:
		if piece != null:
			tool.append_from(piece, 0, Transform3D.IDENTITY)
	if driver != null:
		tool.append_from(driver, 0, Transform3D(Basis.IDENTITY, _config.socket_driver))
	return tool.commit()


func _add_part(part_name: StringName) -> Node3D:
	var holder: Node3D = _ensure(part_name, Node3D.new())
	_parts.append(holder)
	return holder


## The pivots stay for effects that look for them.
func _bind_wheel_sets() -> void:
	_wheel_material = FallbackVehicleMesh.build_material(_config, true)
	for axle: AxleConfig in _config.axles:
		var multi: MultiMesh = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = FallbackVehicleMesh.build_wheel(axle, _root.is_light)
		multi.instance_count = axle.wheel_names.size()
		multi.custom_aabb = AABB(Vector3(-1.4, -1.4, -2.4), Vector3(2.8, 2.8, 4.8))
		var wheels: MultiMeshInstance3D = _add_multimesh(multi, _wheel_material)
		if not _root.is_light:
			wheels.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_wheel_sets.append(wheels)
		for wheel_name: StringName in axle.wheel_names:
			_wheels[wheel_name] = _ensure(wheel_name, Node3D.new())
			fallbacks_used.append(String(wheel_name))


func _add_multimesh(multi: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(node)
	return node


func _bind_wheels(model: Node3D) -> void:
	if model == null:
		_bind_wheel_sets()
		return
	for axle: AxleConfig in _config.axles:
		var fallback: ArrayMesh = null
		for i: int in axle.wheel_names.size():
			var wheel_name: StringName = axle.wheel_names[i]
			var pivot: Node3D = _ensure(wheel_name, Node3D.new())
			_wheels[wheel_name] = pivot
			var source: Node3D = model.find_child(wheel_name, true, false) as Node3D if model != null else null
			if source != null:
				var placement: Transform3D = _relative_transform(source, model)
				if _config.use_model_wheel_pivots:
					wheel_pivot_overrides[wheel_name] = _model_yaw * placement.origin
				_adopt(source, pivot, Transform3D(placement.basis, Vector3.ZERO))
				continue
			if pivot.get_child_count() > 0:
				continue
			if fallback == null:
				fallback = FallbackVehicleMesh.build_wheel(axle, _root.is_light)
				if _wheel_material == null:
					_wheel_material = FallbackVehicleMesh.build_material(_config, true)
			fallbacks_used.append(String(wheel_name))
			var mesh: MeshInstance3D = _add_mesh(pivot, fallback, _wheel_material)
			# The mesh's outer face points +X, so left wheels turn around.
			if i == 0 and axle.wheel_names.size() == 2:
				mesh.rotation.y = PI


func _bind_sockets(model: Node3D) -> void:
	var defaults: Dictionary[StringName, Vector3] = {
		&"Socket_Exhaust_L": _config.socket_exhaust * Vector3(-1, 1, 1),
		&"Socket_Exhaust_R": _config.socket_exhaust,
		&"Socket_Engine_Heat": _config.socket_engine_heat,
		&"Socket_Camera_Chase": _config.socket_camera,
		&"Socket_Driver": _config.socket_driver,
	}
	for socket_name: StringName in SOCKETS:
		var node: Node3D = _ensure(socket_name, Marker3D.new())
		_sockets[socket_name] = node
		var source: Node3D = model.find_child(socket_name, true, false) as Node3D if model != null else null
		if source != null:
			var placement: Transform3D = _relative_transform(source, model)
			node.position = _model_yaw * placement.origin
		else:
			node.position = defaults[socket_name]


func _bind_hull(model: Node3D) -> void:
	var hull: CollisionShape3D = _ensure(NODE_HULL, CollisionShape3D.new()) as CollisionShape3D
	var source: MeshInstance3D = model.find_child(NODE_HULL, true, false) as MeshInstance3D if model != null else null
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	if source != null:
		var placement: Transform3D = _relative_transform(source, model)
		var points: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in source.mesh.get_faces():
			points.append(_model_yaw * (placement * point))
		shape.points = points
	else:
		shape.points = _config.hull_points
	hull.shape = shape
	# Wheel guards keep rocks out of the wheels and let a rolling car bounce off its tires.
	for axle: AxleConfig in _config.axles:
		for i: int in axle.wheel_names.size():
			var sphere: SphereShape3D = SphereShape3D.new()
			sphere.radius = _config.wheel_guard_radius
			var guard: CollisionShape3D = CollisionShape3D.new()
			guard.name = "WheelGuard_%s" % axle.wheel_names[i]
			guard.shape = sphere
			var side: float = -1.0 if i == 0 and axle.wheel_names.size() == 2 else 1.0
			guard.position = Vector3(axle.mount.x * side, _config.wheel_guard_height, axle.mount.z)
			_root.add_child(guard)


# --- Helpers --------------------------------------------------------------------------------------

func _ensure(node_name: StringName, created: Node3D) -> Node3D:
	var existing: Node3D = _root.get_node_or_null(NodePath(node_name)) as Node3D
	if existing != null:
		created.free()
		return existing
	created.name = node_name
	_root.add_child(created)
	return created


## Dust colour on the built-in bodywork follows the ground being raced on.
func set_soil(color: Color, amount: float) -> void:
	for material: ShaderMaterial in [_body_material, _wheel_material]:
		if material != null:
			material.set_shader_parameter(&"soil", color)
			material.set_shader_parameter(&"dirt", amount)


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material = null) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	if material != null:
		instance.set_surface_override_material(0, material)
	instance.add_to_group(&"vehicle_art")
	parent.add_child(instance)
	return instance


## Copies every mesh under a model node into the target, skipping nested contract nodes.
func _adopt(source: Node3D, target: Node3D, placement: Transform3D) -> void:
	var stack: Array[Dictionary] = [{"node": source, "xform": Transform3D(_model_yaw) * placement}]
	while not stack.is_empty():
		var entry: Dictionary = stack.pop_back()
		var node: Node3D = entry["node"]
		var xform: Transform3D = entry["xform"]
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node != null and mesh_node.mesh != null:
			var copy: MeshInstance3D = _add_mesh(target, mesh_node.mesh)
			copy.transform = xform
			for i: int in mesh_node.get_surface_override_material_count():
				copy.set_surface_override_material(i, mesh_node.get_surface_override_material(i))
		for child: Node in node.get_children():
			if child is Node3D and not _is_contract_name(child.name):
				stack.append({"node": child, "xform": xform * (child as Node3D).transform})


static func _is_contract_name(node_name: String) -> bool:
	return node_name.begins_with(PART_PREFIX) or node_name.begins_with(WHEEL_PREFIX) or node_name.begins_with("Socket_") or node_name == String(NODE_HULL) or node_name == String(NODE_CHASSIS)


static func _relative_transform(node: Node3D, ancestor: Node) -> Transform3D:
	var result: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent != null and node != ancestor and parent != ancestor:
		if parent is Node3D:
			result = (parent as Node3D).transform * result
		parent = parent.get_parent()
	return result


func _add_link(radius: float, state: WheelState, anchor: Vector3, offset: Vector3) -> void:
	_links.append({"radius": radius, "state": state, "anchor": anchor, "offset": offset})
