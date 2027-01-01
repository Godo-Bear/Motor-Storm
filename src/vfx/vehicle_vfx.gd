class_name VehicleVfx
extends Node3D
## All effects for one vehicle, driven by its telemetry and signals. Everything is pre-allocated.

@export var library: VfxLibrary

var vehicle: VehicleController

## Set for rivals: explosions, sparks and debris come from the player's pools and one emitter
## trails the car instead of one per wheel.
var shared: VehicleVfx
## For rivals: everybody watching on this screen. Old cars they crush far from all of them stay quiet.
var viewers: Array[VehicleController] = []

var _wake: Dictionary[StringName, GPUParticles3D] = {}
var _factory: ParticleFactory = ParticleFactory.new()
var _wheel_emitters: Dictionary[StringName, Dictionary] = {}
var _flames: Array[GPUParticles3D] = []
var _flame_cores: Array[MeshInstance3D] = []
var _heat_smoke: GPUParticles3D
var _steam: GPUParticles3D
var _fire: GPUParticles3D
var _sparks: BurstPool
var _splashes: BurstPool
var _explosions: BurstPool
var _landing_dust: BurstPool
var _debris: DebrisPool
var _marks: TrackMarks
var _flash: OmniLight3D
var _boost_light: OmniLight3D
var _shrapnel: ArrayMesh
var _scorch: StandardMaterial3D = Materials.paint(Color(0.05, 0.04, 0.035), 0.2, 0.9)
var _spark_cooldown: float = 0.0
var _time: float = 0.0


func follow(target: VehicleController, surfaces: Array[SurfaceType], dust_color: Color) -> void:
	vehicle = target
	var wheel_profiles: Array[StringName] = []
	for surface: SurfaceType in surfaces:
		if not wheel_profiles.has(surface.particle_id):
			wheel_profiles.append(surface.particle_id)
	_factory.dust_color = dust_color
	if shared != null:
		_follow_lightly(wheel_profiles)
		return
	for wheel: WheelState in vehicle.wheel_states():
		var emitters: Dictionary = {}
		for id: StringName in wheel_profiles:
			var particles: GPUParticles3D = _factory.create(library.get_profile(id))
			add_child(particles)
			emitters[id] = particles
		_wheel_emitters[wheel.name] = emitters
	for socket_name: StringName in _exhausts():
		var socket: Node3D = vehicle.assets.socket(socket_name)
		var flame: GPUParticles3D = _factory.create(library.get_profile(&"flame"))
		flame.scale = Vector3.ONE * vehicle.config.flame_scale
		socket.add_child(flame)
		_flames.append(flame)
		_flame_cores.append(_make_flame_core(socket))
	_heat_smoke = _attach(&"heat_smoke")
	_steam = _attach(&"steam")
	_fire = _attach(&"fire")

	_sparks = _make_pool([&"spark"], library.spark_pool_size)
	_splashes = _make_pool([&"splash", &"splash_mist"], library.splash_pool_size)
	_explosions = _make_pool([&"explosion_fire", &"explosion_smoke", &"explosion_spark"], library.explosion_pool_size)
	_landing_dust = _make_pool([&"landing_dust"], 3)
	_debris = DebrisPool.new()
	add_child(_debris)
	_debris.fill(library.debris_pool_size, library.debris_lifetime)
	_marks = TrackMarks.new()
	add_child(_marks)
	_marks.fill(library.track_mark_pool_size, library.track_mark_spacing)
	_flash = _make_light(Color(1.0, 0.55, 0.2), 26.0)
	_boost_light = _make_light(Color(1.0, 0.5, 0.18), 7.0)

	var chunk: MeshForge = MeshForge.new()
	chunk.begin(_scorch)
	chunk.boulder(0.13, 9, Vector3(1.4, 0.5, 0.9))
	_shrapnel = chunk.finish()

	vehicle.exploded.connect(_on_exploded)
	vehicle.impacted.connect(_on_impacted)
	vehicle.crunched.connect(_on_crunched.bind(self))
	vehicle.landed.connect(_on_landed)
	vehicle.water_entered.connect(_on_water_entered)
	vehicle.part_detached.connect(func(part: Node3D, velocity: Vector3, spin_rate: Vector3) -> void:
		_debris.spawn_from(part, velocity, spin_rate, _scorch if vehicle.phase == VehicleController.Phase.EXPLODED else null))


func _follow_lightly(wheel_profiles: Array[StringName]) -> void:
	for id: StringName in wheel_profiles:
		var particles: GPUParticles3D = _factory.create(library.get_profile(id))
		add_child(particles)
		_wake[id] = particles
	for socket_name: StringName in _exhausts():
		_flame_cores.append(_make_flame_core(vehicle.assets.socket(socket_name)))
	vehicle.exploded.connect(func(origin: Vector3) -> void:
		shared._explosions.burst(origin, Vector3.UP))
	vehicle.impacted.connect(func(point: Vector3, normal: Vector3, _strength: float) -> void:
		if _spark_cooldown <= 0.0:
			_spark_cooldown = 0.12
			shared._sparks.burst(point, normal))
	vehicle.crunched.connect(_on_crunched.bind(shared))
	vehicle.water_entered.connect(func(point: Vector3, speed: float) -> void:
		if speed > 5.0:
			shared._splashes.burst(point, Vector3.UP * 1.2))
	vehicle.part_detached.connect(func(part: Node3D, velocity: Vector3, spin_rate: Vector3) -> void:
		shared._debris.spawn_from(part, velocity, spin_rate, null))


func _update_wake(wrecked: bool) -> void:
	var active: StringName = &""
	var speed: float = vehicle.linear_velocity.length()
	if not wrecked and speed > 4.0 and vehicle.current_surface != null:
		active = vehicle.current_surface.particle_id
	for id: StringName in _wake:
		_wake[id].emitting = id == active
	if active != &"":
		var basis: Basis = vehicle.global_transform.basis.orthonormalized()
		_wake[active].amount_ratio = clampf(speed / 40.0, 0.2, 1.0)
		_wake[active].global_transform = Transform3D(basis, vehicle.global_position + basis * Vector3(0, 0.15 - vehicle.ride_height(), vehicle.config.axles[-1].mount.z))


## Draws every pooled effect once out of sight so shaders compile behind the loading screen.
func prewarm(point: Vector3) -> void:
	for pool: BurstPool in [_sparks, _splashes, _explosions, _landing_dust]:
		pool.prewarm(point)
	for emitters: Dictionary in _wheel_emitters.values():
		for particles: GPUParticles3D in emitters.values():
			particles.global_position = point
			particles.restart()


## Rock blasting: the same fireball as an engine, with nobody in it.
func blast(point: Vector3) -> void:
	_explosions.burst(point, Vector3.UP)
	_landing_dust.burst(point, Vector3.UP)
	_flash.global_position = point + Vector3.UP * 2.0
	_flash.light_energy = 10.0
	_flash.visible = true


func _attach(id: StringName) -> GPUParticles3D:
	var particles: GPUParticles3D = _factory.create(library.get_profile(id))
	vehicle.assets.socket(&"Socket_Engine_Heat").add_child(particles)
	(particles.process_material as ParticleProcessMaterial).direction = Vector3(0, 1, 0.3)
	return particles


func _make_pool(ids: Array[StringName], size: int) -> BurstPool:
	var profiles: Array[ParticleProfile] = []
	for id: StringName in ids:
		profiles.append(library.get_profile(id))
	var pool: BurstPool = BurstPool.new()
	add_child(pool)
	pool.fill(_factory, profiles, size)
	return pool


func _make_light(color: Color, reach: float) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = color
	light.omni_range = reach
	light.light_energy = 0.0
	light.visible = false
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(light)
	return light


## A bike has one pipe, everything else a pair.
func _exhausts() -> Array[StringName]:
	if vehicle.config.balance != null:
		return [&"Socket_Exhaust_R"]
	return [&"Socket_Exhaust_L", &"Socket_Exhaust_R"]


func _make_flame_core(socket: Node3D) -> MeshInstance3D:
	var forge: MeshForge = MeshForge.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.62, 0.25, 0.85)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	forge.begin(material)
	forge.tube(Vector3.ZERO, Vector3.BACK * 0.35, 0.05, 8, 0.1)
	forge.tube(Vector3.BACK * 0.35, Vector3.BACK * 1.2, 0.1, 8, 0.0)
	var core: MeshInstance3D = MeshInstance3D.new()
	core.mesh = forge.finish()
	core.visible = false
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	socket.add_child(core)
	return core


func _process(delta: float) -> void:
	if vehicle == null:
		return
	_time += delta
	_spark_cooldown -= delta
	var wrecked: bool = vehicle.is_wrecked()
	var heat: HeatBoostSystem = vehicle.heat_system
	var boosting: bool = heat.boosting and not wrecked
	if shared != null:
		_update_wake(wrecked)
		_update_flame_cores(boosting, heat.heat)
		return
	for wheel: WheelState in vehicle.wheel_states():
		_update_wheel(wheel, wrecked)
	for flame: GPUParticles3D in _flames:
		flame.emitting = boosting
	_update_flame_cores(boosting, heat.heat)
	_boost_light.visible = boosting
	if boosting:
		_boost_light.global_position = vehicle.assets.socket(&"Socket_Exhaust_R").global_position + vehicle.global_transform.basis.z * 0.8
		_boost_light.light_energy = (2.0 + heat.heat * 1.5) * vehicle.config.flame_scale

	var warning: float = vehicle.config.heat.warning_threshold
	_heat_smoke.emitting = not wrecked and heat.heat > warning * 0.85
	_heat_smoke.amount_ratio = clampf(inverse_lerp(warning * 0.85, 1.0, heat.heat), 0.1, 1.0)
	_steam.emitting = not wrecked and vehicle.current_water != null and heat.heat > 0.15
	_fire.emitting = vehicle.phase == VehicleController.Phase.EXPLODED

	if _flash.visible:
		_flash.light_energy = lerpf(_flash.light_energy, 0.0, Curves.damp(5.0, delta))
		if _flash.light_energy < 0.05:
			_flash.visible = false


func _update_flame_cores(boosting: bool, heat: float) -> void:
	for core: MeshInstance3D in _flame_cores:
		core.visible = boosting
		if boosting:
			var flicker: float = 0.8 + 0.25 * sin(_time * 71.0) + 0.15 * sin(_time * 113.0)
			core.scale = Vector3(1.0 + heat * 0.5, 1.0 + heat * 0.5, flicker * (0.9 + heat)) * vehicle.config.flame_scale


func _physics_process(_delta: float) -> void:
	if vehicle == null or shared != null or vehicle.is_wrecked():
		return
	for wheel: WheelState in vehicle.wheel_states():
		_marks.stamp(wheel)


func _update_wheel(wheel: WheelState, wrecked: bool) -> void:
	var emitters: Dictionary = _wheel_emitters[wheel.name]
	var active: StringName = &""
	if wheel.grounded and not wrecked:
		active = wheel.surface.particle_id
	for id: StringName in emitters:
		var particles: GPUParticles3D = emitters[id]
		if id != active:
			particles.emitting = false
			continue
		var speed: float = vehicle.linear_velocity.length()
		var strength: float = clampf(speed / 42.0, 0.0, 0.65) + clampf(wheel.slide_speed / 11.0, 0.0, 0.8)
		particles.emitting = strength > 0.08
		if not particles.emitting:
			continue
		particles.amount_ratio = clampf(strength, 0.1, 1.0)
		var basis: Basis = vehicle.global_transform.basis.orthonormalized()
		particles.global_transform = Transform3D(basis, wheel.contact_point + wheel.contact_normal * 0.12)


func _on_exploded(origin: Vector3) -> void:
	_explosions.burst(origin, Vector3.UP)
	_flash.global_position = origin + Vector3.UP * 1.5
	_flash.light_energy = 14.0
	_flash.visible = true
	for i: int in 8:
		var angle: float = i * 2.4
		var out: Vector3 = Vector3(cos(angle), 0.8 + 0.4 * sin(i * 1.7), sin(angle))
		_debris.spawn_mesh(_shrapnel, Transform3D(Basis(Vector3.UP, angle), origin + out * 0.5), Vector3(0.3, 0.12, 0.2),
			vehicle.linear_velocity * 0.7 + out * (7.0 + i % 3 * 2.0), Vector3(i, 7.0 - i, i * 2.0))


func _on_impacted(point: Vector3, normal: Vector3, _strength: float) -> void:
	if _spark_cooldown > 0.0:
		return
	_spark_cooldown = 0.07
	_sparks.burst(point, normal + vehicle.linear_velocity.normalized() * 0.8)


func is_watched(point: Vector3) -> bool:
	const SEEN_FROM: float = 90.0
	return viewers.any(func(who: VehicleController) -> bool: return who.global_position.distance_squared_to(point) < SEEN_FROM * SEEN_FROM)


## Sparks, dust and a torn-off bit from an old car under the wheels, where a player can see it.
func _on_crunched(point: Vector3, pools: VehicleVfx) -> void:
	if pools != self and not is_watched(point):
		return
	var along: Vector3 = vehicle.linear_velocity
	pools._sparks.burst(point, Vector3.UP + along.normalized() * 0.6)
	pools._landing_dust.burst(point + Vector3.DOWN * 0.5, Vector3.UP + along.normalized() * 0.3)
	var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, point.x * 7.0)
	pools._debris.spawn_mesh(pools._shrapnel, Transform3D(Basis.IDENTITY, point + out * 0.9), Vector3(0.3, 0.12, 0.2),
		along * 0.5 + out * 4.0 + Vector3.UP * 5.0, out * 9.0)


func _on_landed(report: LandingReport) -> void:
	if report.grade == LandingReport.Grade.UNGRADED or vehicle.current_water != null:
		return
	_landing_dust.burst(vehicle.global_position - Vector3.UP * 0.5, Vector3.UP + vehicle.linear_velocity.normalized() * 0.4)


func _on_water_entered(point: Vector3, speed: float) -> void:
	if speed > 5.0:
		_splashes.burst(point, Vector3.UP * 1.2 + vehicle.linear_velocity.normalized())
