class_name DebrisPool
extends Node3D
## Recycled rigid bodies for detached panels and explosion shrapnel.

var _bodies: Array[RigidBody3D] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _lifetime: float = 5.0


func fill(size: int, lifetime: float) -> void:
	_lifetime = lifetime
	for i: int in size:
		var body: RigidBody3D = RigidBody3D.new()
		body.mass = 14.0
		body.gravity_scale = 1.35
		body.collision_layer = 0b100
		body.collision_mask = 0b001
		body.angular_damp = 0.6
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = BoxShape3D.new()
		body.add_child(collision)
		body.add_child(Node3D.new())
		add_child(body)
		_bodies.append(body)
		_ages.append(INF)
		_park(i)


## Spawns a physical copy of every mesh under `source`.
func spawn_from(source: Node3D, velocity: Vector3, spin_rate: Vector3, material: Material) -> void:
	var meshes: Array[Node] = source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		meshes.append(source)
	var bounds: AABB = AABB()
	var first: bool = true
	for node: Node in meshes:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		var local: AABB = source.global_transform.affine_inverse() * mesh_node.global_transform * mesh_node.get_aabb()
		bounds = local if first else bounds.merge(local)
		first = false
	if first:
		return
	var center: Vector3 = bounds.get_center()
	var body: RigidBody3D = _take(source.global_transform.translated_local(center), bounds.size.max(Vector3.ONE * 0.08), velocity, spin_rate)
	var holder: Node3D = body.get_child(1)
	for node: Node in meshes:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		var copy: MeshInstance3D = MeshInstance3D.new()
		copy.mesh = mesh_node.mesh
		copy.material_override = material
		if material == null and mesh_node.get_surface_override_material_count() > 0:
			copy.set_surface_override_material(0, mesh_node.get_surface_override_material(0))
		copy.transform = (source.global_transform.affine_inverse() * mesh_node.global_transform).translated(-center)
		holder.add_child(copy)


func spawn_mesh(mesh: Mesh, where: Transform3D, size: Vector3, velocity: Vector3, spin_rate: Vector3) -> void:
	var body: RigidBody3D = _take(where, size, velocity, spin_rate)
	var copy: MeshInstance3D = MeshInstance3D.new()
	copy.mesh = mesh
	body.get_child(1).add_child(copy)


func _take(where: Transform3D, size: Vector3, velocity: Vector3, spin_rate: Vector3) -> RigidBody3D:
	var index: int = _next
	_next = (_next + 1) % _bodies.size()
	var body: RigidBody3D = _bodies[index]
	for child: Node in body.get_child(1).get_children():
		child.queue_free()
	((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = size
	body.process_mode = Node.PROCESS_MODE_INHERIT
	body.freeze = false
	body.global_transform = where.orthonormalized()
	body.linear_velocity = velocity
	body.angular_velocity = spin_rate
	body.visible = true
	body.reset_physics_interpolation()
	_ages[index] = 0.0
	return body


func _physics_process(delta: float) -> void:
	for i: int in _bodies.size():
		if _ages[i] == INF:
			continue
		_ages[i] += delta
		if _ages[i] > _lifetime:
			_park(i)


func _park(index: int) -> void:
	var body: RigidBody3D = _bodies[index]
	_ages[index] = INF
	body.visible = false
	body.freeze = true
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.position = Vector3(0, -80.0 - index, 0)
