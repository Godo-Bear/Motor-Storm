class_name SuspensionSolver
extends RefCounted
## Per-wheel spring/damper struts. Three rays per wheel approximate the tire's curvature so sharp
## ramp edges and rocks are rolled over instead of being teleported onto.

const RAY_OFFSETS: PackedFloat32Array = [-0.6, 0.0, 0.6]
const SINGLE_RAY: PackedFloat32Array = [0.0]
const RAY_START_HEIGHT: float = 0.35
const MIN_GROUND_DOT: float = 0.25
const COLLISION_MASK: int = 0b011 | JunkCar.FLAT

var wheels: Array[WheelState] = []
var grounded_count: int = 0
var average_normal: Vector3 = Vector3.UP
## Below 1 the springs are broken and the vehicle sags onto its belly.
var strength: float = 1.0

var _config: VehicleConfig
var _offsets: PackedFloat32Array = RAY_OFFSETS
var _place: Transform3D
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(config: VehicleConfig, body: RigidBody3D, pivot_overrides: Dictionary[StringName, Vector3]) -> void:
	_config = config
	_query.collision_mask = COLLISION_MASK if JunkYard.crushes(config.mass) else COLLISION_MASK | JunkCar.WHOLE
	_query.exclude = [body.get_rid()]
	for axle_index: int in config.axles.size():
		var axle: AxleConfig = config.axles[axle_index]
		var pair: Array[WheelState] = []
		for i: int in axle.wheel_names.size():
			var wheel: WheelState = WheelState.new()
			wheel.name = axle.wheel_names[i]
			wheel.axle = axle
			wheel.axle_index = axle_index
			wheel.is_left = axle.wheel_names.size() == 2 and i == 0
			wheel.mount = axle.mount * Vector3(-1.0 if wheel.is_left else 1.0, 1.0, 1.0)
			if pivot_overrides.has(wheel.name):
				var pivot: Vector3 = pivot_overrides[wheel.name]
				wheel.mount = Vector3(pivot.x, axle.mount.y, pivot.z)
			wheel.reset()
			pair.append(wheel)
			wheels.append(wheel)
		if pair.size() == 2:
			pair[0].partner = pair[1]
			pair[1].partner = pair[0]


## Coarser ground sampling for cars nobody watches up close. Forces are unchanged.
func use_single_ray() -> void:
	_offsets = SINGLE_RAY


func release() -> void:
	for wheel: WheelState in wheels:
		wheel.partner = null


func step(body: VehicleController, sampler: TerrainSurfaceSampler, delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	_place = body.global_transform
	var basis: Basis = _place.basis
	var up: Vector3 = basis.y
	grounded_count = 0
	average_normal = Vector3.ZERO
	for wheel: WheelState in wheels:
		_cast(wheel, space, sampler, basis, delta)
		if wheel.grounded:
			grounded_count += 1
			average_normal += wheel.contact_normal
	average_normal = average_normal.normalized() if grounded_count > 0 else Vector3.UP

	for wheel: WheelState in wheels:
		if not wheel.grounded:
			wheel.load = 0.0
			continue
		var axle: AxleConfig = wheel.axle
		var point_velocity: Vector3 = body.velocity_at(wheel.contact_point)
		var closing: float = -point_velocity.dot(wheel.contact_normal)
		var damping: float = axle.bump_damping if closing > 0.0 else axle.rebound_damping
		var force: float = axle.spring_rate * wheel.compression + damping * closing
		var into_stop: float = wheel.compression - axle.bump_stop_start
		if into_stop > 0.0:
			force += axle.bump_stop_rate * into_stop * into_stop
		if wheel.partner != null:
			force += axle.anti_roll_rate * (wheel.compression - wheel.partner.compression)
		var most: float = axle.max_load_on_vehicles if wheel.collider is VehicleController or wheel.collider is JunkCar else axle.max_load
		wheel.load = strength * clampf(force, 0.0, most) * clampf(up.dot(wheel.contact_normal) * 1.5, 0.0, 1.0)
		body.push(wheel.contact_normal * wheel.load, wheel.contact_point)
		if wheel.collider is VehicleController:
			body.stand_on(wheel.collider as VehicleController, -wheel.contact_normal * wheel.load * delta, wheel.contact_point)


func _cast(wheel: WheelState, space: PhysicsDirectSpaceState3D, sampler: TerrainSurfaceSampler, basis: Basis, delta: float) -> void:
	var axle: AxleConfig = wheel.axle
	var radius: float = axle.wheel_radius
	var up: Vector3 = basis.y
	var mount: Vector3 = _place * wheel.mount
	var best_length: float = INF
	var best: Dictionary = {}
	var forward: Vector3 = Vector3.ZERO
	if _offsets.size() > 1:
		forward = -basis.z if wheel.steer_angle == 0.0 else -basis.z.rotated(up, -wheel.steer_angle)
	for offset: float in _offsets:
		var arc: float = radius * sqrt(1.0 - offset * offset)
		var origin: Vector3 = mount + forward * (offset * radius)
		_query.from = origin + up * RAY_START_HEIGHT
		_query.to = origin - up * (axle.rest_length + arc)
		var hit: Dictionary = space.intersect_ray(_query)
		if hit.is_empty():
			continue
		var hit_normal: Vector3 = hit["normal"]
		if hit_normal.dot(up) < MIN_GROUND_DOT:
			continue
		var length: float = (hit["position"] as Vector3).distance_to(_query.from) - RAY_START_HEIGHT - arc
		if length < best_length:
			best_length = length
			best = hit
	wheel.grounded = not best.is_empty()
	if not wheel.grounded:
		wheel.collider = null
		wheel.water = null
		wheel.water_depth = 0.0
		wheel.compression = 0.0
		wheel.strut_length = move_toward(wheel.strut_length, axle.rest_length, 4.0 * delta)
		return
	wheel.contact_point = best["position"]
	wheel.contact_normal = best["normal"]
	wheel.collider = best["collider"]
	sampler.sample_wheel(wheel)
	best_length += (wheel.surface.sink_depth + wheel.surface.rut_depth * wheel.wear) * minf(_config.tires.soft_ground_drag, 1.0) + _roughness(wheel)
	wheel.compression = maxf(axle.rest_length - best_length, 0.0)
	wheel.strut_length = clampf(best_length, 0.0, axle.rest_length)


## Deterministic washboard height so rough surfaces keep the suspension working.
func _roughness(wheel: WheelState) -> float:
	var surface: SurfaceType = wheel.surface
	if surface.roughness_amplitude <= 0.0:
		return 0.0
	var phase: Vector3 = wheel.contact_point * (TAU / surface.roughness_wavelength)
	return surface.roughness_amplitude * 0.5 * (sin(phase.x) + sin(phase.z * 1.31))
