class_name VehicleController
extends RigidBody3D
## Orchestrates one vehicle: Input -> steering/powertrain/suspension -> heat -> damage -> events.
## It knows nothing about cameras, HUD, audio or particles; those listen to its signals.

signal airborne_changed(airborne: bool)
signal landed(report: LandingReport)
signal stunt_completed(flips: Vector3i, description: String)
signal boost_changed(active: bool)
signal heat_warning_changed(active: bool)
signal exploded(origin: Vector3)
signal blasted(closeness: float)
signal crashed(cause: String)
## This vehicle drove over another one.
signal flattened(other: VehicleController)
## An old car by the road gave way under this vehicle.
signal crunched(point: Vector3)
signal respawned
signal impacted(point: Vector3, normal: Vector3, strength: float)
signal damage_stage_changed(stage: int)
signal part_detached(part: Node3D, velocity: Vector3, spin_rate: Vector3)
signal water_entered(point: Vector3, speed: float)
signal gear_shifted(gear: int)

enum Phase { DRIVING, CRASHED, EXPLODED }

const SAFE_POINT_INTERVAL: float = 0.35
const SAFE_POINT_COUNT: int = 14
const SAFE_POINT_MIN_AGE: float = 1.0
## The driver may skip the rest of a wreck after this long.
const WRECK_SKIP_TIME: float = 0.7

@export var config: VehicleConfig
@export var input_provider: InputProvider
## Rivals: one ray per wheel, fewer solver steps and lighter art.
@export var is_light: bool = false
## Physics ticks per simulation step: 1 = 60 times a second, 2 = 30 times for cars far away. Forces
## hold steady between steps, and the wheels keep their own finer steps, so speeds stay the same.
@export_range(1, 2) var simulation_interval: int = 1:
	set(value):
		simulation_interval = value
		if powertrain != null:
			powertrain.substeps = _wheel_steps * value
var _wheel_steps: int = 1
## Off for cars too far away to see their wheels turn.
var shows_wheels: bool = true
## Tick offset that spreads a field of rivals over different frames.
@export var simulation_phase: int = 0

var sampler: TerrainSurfaceSampler
## Set for cars driven on another machine: they follow reports instead of simulating.
var puppet: NetPuppet
## Counts restarts and respawns.
var lives: int = 0
var controls_enabled: bool = true
var phase: Phase = Phase.DRIVING
var phase_time: float = 0.0
var tick: int = 0
var last_input: InputFrame = InputFrame.new()
var last_landing: LandingReport = LandingReport.new()

var suspension: SuspensionSolver
var powertrain: Powertrain
var steering: SteeringSystem
var air: AirControl
var stunts: StuntTracker
var heat_system: HeatBoostSystem
var damage_system: DamageSystem
## Two-wheelers only.
var balance: BalanceSystem
var assets: VehicleAssetAdapter

var current_surface: SurfaceType
var current_water: WaterZone
var water_depth: float = 0.0
var ground_normal: Vector3 = Vector3.UP
var chassis_touching: bool = false
## Last thing the chassis touched.
var contact_collider: Object

var _force_sum: Vector3 = Vector3.ZERO
var _torque_sum: Vector3 = Vector3.ZERO
var _center: Vector3 = Vector3.ZERO
var _step_delta: float = 0.0
var _touch_latch: bool = false
var _previous_velocity: Vector3 = Vector3.ZERO
var _contact_point: Vector3
var _contact_normal: Vector3 = Vector3.UP
var _instability: float = 0.0
var _protection: float = 0.0
var _safe_points: Array[Dictionary] = []
var _safe_timer: float = 0.0
var _clock: float = 0.0
var _was_boosting: bool = false
var _was_warning: bool = false
var _was_in_water: bool = false
var _pending_transform: Transform3D
var _has_pending_transform: bool = false
var _pending_speed: float = 0.0
var _spawn: Transform3D
## Heavy enough to flatten the old cars along the track; for the others those are solid.
var crushes_junk: bool = false
## What other vehicles standing on this one press down with, added to the next step.
var _carried_push: Vector3 = Vector3.ZERO
var _carried_twist: Vector3 = Vector3.ZERO
## Lighter vehicles touched since the last step, and how fast this one was closing in on them.
var _pressed: Dictionary[VehicleController, float] = {}
var _crusher: VehicleController
var _crush_age: float = INF
## Speed before the heavy one hit.
var _velocity_before_hit: Vector3 = Vector3.ZERO
var _gravity: float = 9.8


func _ready() -> void:
	var problems: PackedStringArray = config.validate()
	assert(problems.is_empty(), "\n".join(problems))
	mass = config.mass
	inertia = config.inertia
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	gravity_scale = config.gravity_scale
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 0b010
	# Flying car parts are for show: one wedged under a truck would stop it dead.
	crushes_junk = JunkYard.crushes(mass)
	collision_mask = 0b011 if crushes_junk else 0b011 | JunkCar.WHOLE
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = config.chassis_friction
	physics_material_override.bounce = config.chassis_bounce

	assets = VehicleAssetAdapter.new()
	assets.bind(self, config)
	suspension = SuspensionSolver.new(config, self, assets.wheel_pivot_overrides)
	assets.attach_links(suspension.wheels)
	powertrain = Powertrain.new(config)
	if is_light:
		suspension.use_single_ray()
		powertrain.substeps = maxi(powertrain.substeps / 2, 1)
		continuous_cd = false
	_wheel_steps = powertrain.substeps
	simulation_interval = simulation_interval
	steering = SteeringSystem.new(config)
	air = AirControl.new(config)
	stunts = StuntTracker.new(config)
	heat_system = HeatBoostSystem.new(config)
	damage_system = DamageSystem.new(config)
	if config.balance != null:
		balance = BalanceSystem.new(config.balance)
	_gravity = (ProjectSettings.get_setting("physics/3d/default_gravity") as float) * gravity_scale
	_spawn = global_transform


func _exit_tree() -> void:
	# Paired wheels reference each other; break the cycle so they can be freed.
	if suspension != null:
		suspension.release()


# --- Public API -----------------------------------------------------------------------------------

func forward_speed() -> float:
	return -linear_velocity.dot(global_transform.basis.z)


## World position of the centre of mass at the start of this step.
func simulated_center() -> Vector3:
	return _center


func velocity_at(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - _center)


## Applies a force at a world position and records it so collisions can be told apart from driving.
func push(force: Vector3, point: Vector3) -> void:
	_force_sum += force
	_torque_sum += (point - _center).cross(force)


## Applies an angular acceleration (world space) independent of the vehicle's inertia.
func spin(angular_acceleration: Vector3) -> void:
	var basis: Basis = global_transform.basis
	_torque_sum += basis * ((angular_acceleration * basis) * config.inertia)


func is_airborne() -> bool:
	return air != null and air.is_airborne


func is_wrecked() -> bool:
	return phase != Phase.DRIVING


func wheel_states() -> Array[WheelState]:
	return suspension.wheels


func place(where: Transform3D, speed: float = 0.0) -> void:
	_pending_transform = where.orthonormalized()
	_pending_speed = speed
	_has_pending_transform = true


## Full reset used by race restarts.
func restart(where: Transform3D) -> void:
	_spawn = where
	_safe_points.clear()
	last_landing = LandingReport.new()
	_restore(where, 0.0, heat_system.ambient)


func crash(cause: String, tumble: Vector3 = Vector3.ZERO) -> void:
	if is_wrecked():
		return
	_enter_wreck(Phase.CRASHED)
	angular_velocity += tumble
	_detach_parts(2)
	crashed.emit(cause)


func explode() -> void:
	if phase == Phase.EXPLODED:
		return
	_enter_wreck(Phase.EXPLODED)
	var heat_config: HeatBoostConfig = config.heat
	var travel: Vector3 = linear_velocity
	var flat: Vector3 = Vector3(travel.x, 0, travel.z)
	var forward: Vector3 = flat.normalized() if flat.length() > 3.0 else -global_transform.basis.z
	linear_velocity += forward * heat_config.explosion_forward_speed + Vector3.UP * heat_config.explosion_up_speed
	angular_velocity += global_transform.basis * heat_config.explosion_spin
	_previous_velocity = linear_velocity
	_radial_blast(heat_config)
	damage_system.add_damage(1.0)
	assets.set_scorched(true)
	_detach_parts(99)
	exploded.emit(assets.socket(&"Socket_Engine_Heat").global_position)


# --- Simulation -----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if sampler == null:
		return
	if puppet != null:
		_step_puppet(delta)
		return
	tick += 1
	_step_delta += delta
	_touch_latch = _touch_latch or chassis_touching
	if not _has_pending_transform and (tick + simulation_phase) % simulation_interval != 0:
		return
	delta = _step_delta
	_step_delta = 0.0
	chassis_touching = _touch_latch
	_touch_latch = false
	_center = to_global(center_of_mass)
	_clock += delta
	phase_time += delta
	_protection = maxf(_protection - delta, 0.0)
	_instability = maxf(_instability - delta, 0.0)
	if _has_pending_transform:
		_apply_pending_transform()
		return

	var input: InputFrame = input_provider.poll(tick, self, delta) if input_provider != null else InputFrame.new()
	if not controls_enabled:
		var held: InputFrame = InputFrame.new()
		held.throttle = input.throttle
		held.handbrake = true
		input = held
	var reset_pressed: bool = input.reset and not last_input.reset
	last_input = input
	if reset_pressed and (not is_wrecked() or phase_time > WRECK_SKIP_TIME):
		respawn()
		return

	_process_collisions(delta)
	_crush_age += delta
	_force_sum = _carried_push / delta
	_torque_sum = _carried_twist / delta
	_carried_push = Vector3.ZERO
	_carried_twist = Vector3.ZERO
	_press_down(delta)
	if is_wrecked():
		_step_wreck(delta)
	else:
		_step_driving(input, delta)
	constant_force = _force_sum
	constant_torque = _torque_sum
	_previous_velocity = linear_velocity
	_show_lean(delta)
	if shows_wheels:
		assets.update_wheels(suspension.wheels)


func _step_puppet(delta: float) -> void:
	gravity_scale = 0.0
	constant_force = Vector3.ZERO
	constant_torque = Vector3.ZERO
	_center = to_global(center_of_mass)
	phase_time += delta
	_crush_age += delta
	_press_down(delta)
	puppet.step(self, delta)


## Wheels, sound and flames of a car simulated elsewhere.
func show_running(steer_angle: float, rpm: float, heat: float, boosting: bool, delta: float) -> void:
	suspension.step(self, sampler, delta)
	_force_sum = Vector3.ZERO
	_torque_sum = Vector3.ZERO
	_update_surroundings()
	air.is_airborne = suspension.grounded_count == 0
	powertrain.rpm = rpm
	heat_system.heat = heat
	heat_system.boosting = boosting and not is_wrecked()
	var pace: float = forward_speed()
	for wheel: WheelState in suspension.wheels:
		wheel.steer_angle = steer_angle if wheel.axle_index == 0 else 0.0
		wheel.angular_velocity = pace / wheel.axle.wheel_radius
		wheel.spin_angle = wrapf(wheel.spin_angle + wheel.angular_velocity * delta, 0.0, TAU)
	_show_lean(delta)
	assets.update_wheels(suspension.wheels)


func _show_lean(delta: float) -> void:
	if balance != null:
		balance.update_lean(self, _gravity, delta)
		assets.set_lean(balance.lean, ride_height() - parked_sag())


func show_wrecked(how: Phase) -> void:
	_enter_wreck(how)
	# Its owner only reports the wreck; that something heavy was on top of it shows here too.
	if _crush_age < 1.0 and is_instance_valid(_crusher):
		_flatten()
	_detach_parts(99 if how == Phase.EXPLODED else 2)
	if how == Phase.EXPLODED:
		assets.set_scorched(true)
		_radial_blast(config.heat)
		exploded.emit(assets.socket(&"Socket_Engine_Heat").global_position)
	else:
		crashed.emit("WRECKED")


func show_restored(where: Transform3D, with_signal: bool) -> void:
	phase = Phase.DRIVING
	phase_time = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	_unflatten()
	assets.set_scorched(false)
	assets.restore_parts()
	global_transform = where
	reset_physics_interpolation()
	if with_signal:
		respawned.emit()


## Hands a puppet back to the local simulation, keeping its speed and place.
func release_puppet() -> void:
	puppet = null
	gravity_scale = config.gravity_scale
	_previous_velocity = linear_velocity
	_step_delta = 0.0


func _step_driving(input: InputFrame, delta: float) -> void:
	suspension.step(self, sampler, delta)
	_update_surroundings()
	var grounded: bool = suspension.grounded_count > 0
	var was_airborne: bool = air.is_airborne
	var touched_down: bool = air.update_state(grounded or chassis_touching, delta)
	if air.is_airborne and not was_airborne:
		stunts.reset()
		airborne_changed.emit(true)
	if touched_down:
		_handle_landing()
		if is_wrecked():
			return
	if air.is_airborne:
		stunts.step(self, delta)
		air.step(self, input)
	elif balance != null and grounded:
		balance.hold(self)

	steering.step(self, suspension.wheels, input, grounded, delta)
	var grip_scale: float = config.landing.instability_grip if _instability > 0.0 else 1.0
	powertrain.step(self, suspension.wheels, input, heat_system.torque_scale(), grip_scale, delta)
	if powertrain.shifted_this_tick:
		gear_shifted.emit(powertrain.gear)
	_apply_body_forces()
	_step_heat(input, delta)
	if is_wrecked():
		return
	if damage_system.update_rollover(global_transform.basis.y, chassis_touching or grounded, linear_velocity.length(), delta):
		crash("ROLLOVER")
		return
	_record_safe_point(delta)


func _step_wreck(_delta: float) -> void:
	suspension.step(self, sampler, _delta)
	_update_surroundings()
	for wheel: WheelState in suspension.wheels:
		wheel.angular_velocity = move_toward(wheel.angular_velocity, 0.0, 30.0 * _delta)
		wheel.spin_angle = wrapf(wheel.spin_angle + wheel.angular_velocity * _delta, 0.0, TAU)
	_apply_body_forces()
	if _was_boosting:
		_was_boosting = false
		boost_changed.emit(false)
	var delay: float = config.damage.explosion_respawn_delay if phase == Phase.EXPLODED else config.damage.crash_respawn_delay
	if phase_time >= delay:
		respawn()


func respawn_time_left() -> float:
	if not is_wrecked():
		return 0.0
	var delay: float = config.damage.explosion_respawn_delay if phase == Phase.EXPLODED else config.damage.crash_respawn_delay
	return maxf(delay - phase_time, 0.0)


func respawn() -> void:
	_restore(_find_respawn_point(), config.damage.respawn_speed, minf(heat_system.heat, config.heat.respawn_heat))


func _update_surroundings() -> void:
	ground_normal = suspension.average_normal
	current_surface = null
	var deepest: float = 0.0
	var wettest: WaterZone = null
	for wheel: WheelState in suspension.wheels:
		if not wheel.grounded:
			continue
		current_surface = wheel.surface
		if wheel.water != null and wheel.water_depth > deepest:
			deepest = wheel.water_depth
			wettest = wheel.water
	if wettest == null:
		# A floating or tumbling chassis can be wet without any wheel touching the bed.
		wettest = sampler.water_at(global_position)
		if wettest != null:
			var submerged: float = wettest.surface_height - (global_position.y - config.axles[0].wheel_radius)
			deepest = submerged
			if submerged <= 0.0:
				wettest = null
				deepest = 0.0
	current_water = wettest
	water_depth = deepest
	var in_water: bool = wettest != null
	if in_water and not _was_in_water:
		water_entered.emit(Vector3(global_position.x, wettest.surface_height, global_position.z), linear_velocity.length())
	_was_in_water = in_water


func _apply_body_forces() -> void:
	var speed: float = linear_velocity.length()
	const HALF_AIR_DENSITY: float = 0.6
	var center: Vector3 = _center
	if speed > 0.1:
		push(-linear_velocity * speed * HALF_AIR_DENSITY * config.drag_area, center)
	push(sampler.wind * mass, center)
	if suspension.grounded_count > 0 and not is_wrecked():
		push(-global_transform.basis.y * speed * speed * config.downforce, center)
	if current_water != null:
		var drag: Vector3 = linear_velocity * current_water.drag_at(water_depth) * (1.0 + speed * current_water.quadratic_drag)
		# Water slows light vehicles more than heavy ones: drag scales with size, not mass.
		push(-(drag * config.water_drag_scale).limit_length(speed * mass * 4.0), center)
	var thrust: float = heat_system.thrust(maxf(forward_speed(), 0.0))
	if thrust > 0.0 and not is_wrecked():
		var scale_factor: float = config.heat.airborne_thrust_scale if air.is_airborne else 1.0
		var direction: Vector3 = -global_transform.basis.z
		if suspension.grounded_count > 0:
			direction = (direction - ground_normal * direction.dot(ground_normal)).normalized()
		push(direction * thrust * mass * scale_factor, center)


func _step_heat(input: InputFrame, delta: float) -> void:
	var surface_heat: float = current_surface.heat_modifier if current_surface != null else 1.0
	var critical: bool = heat_system.step(input.boost and controls_enabled, powertrain.normalised_rpm(), linear_velocity.length(), surface_heat, current_water, water_depth, delta)
	if heat_system.boosting != _was_boosting:
		_was_boosting = heat_system.boosting
		boost_changed.emit(_was_boosting)
	if heat_system.in_warning != _was_warning:
		_was_warning = heat_system.in_warning
		heat_warning_changed.emit(_was_warning)
	if critical:
		explode()


func _handle_landing() -> void:
	var normal: Vector3 = suspension.average_normal if suspension.grounded_count > 0 else _contact_normal
	var up: Vector3 = global_transform.basis.y
	var report: LandingReport = LandingReport.evaluate(up, normal, _previous_velocity, air.air_time, config.landing)
	air.air_time = 0.0
	last_landing = report
	airborne_changed.emit(false)
	var landing: LandingConfig = config.landing
	if report.grade == LandingReport.Grade.CLEAN or report.grade == LandingReport.Grade.SKETCHY:
		report.flips = stunts.completed()
	match report.grade:
		LandingReport.Grade.CLEAN:
			if report.air_time >= landing.clean_min_air_time:
				var forward: Vector3 = -global_transform.basis.z
				linear_velocity += (forward - normal * forward.dot(normal)).normalized() * landing.clean_speed_bonus
				heat_system.dump(landing.clean_heat_bonus)
			if report.flips != Vector3i.ZERO:
				heat_system.dump(config.heat.stunt_heat_dump)
				stunt_completed.emit(report.flips, StuntTracker.describe(report.flips))
		LandingReport.Grade.SKETCHY:
			linear_velocity += normal * minf(report.impact_speed * landing.bounce_ratio, landing.max_bounce_speed)
			var lean: Vector3 = normal.cross(up).normalized()
			angular_velocity += lean * landing.wobble_rate
			_instability = landing.instability_time
			damage_system.add_damage(landing.sketchy_damage)
			damage_stage_changed.emit(damage_system.stage)
		LandingReport.Grade.BAD:
			var tumble_axis: Vector3 = normal.cross(up).normalized()
			if _protection <= 0.0:
				crash("BAD LANDING", tumble_axis * config.damage.crash_tumble_rate)
	landed.emit(report)


## Collision impulses are whatever velocity change our own forces and gravity do not explain.
func _process_collisions(delta: float) -> void:
	if not chassis_touching:
		damage_system.step(Vector3.ZERO, Vector3.UP, Vector3.UP, delta)
		return
	var expected: Vector3 = _previous_velocity + (_force_sum / mass + Vector3.DOWN * _gravity) * delta
	var change: Vector3 = linear_velocity - expected
	var stage_before: int = damage_system.stage
	var strength: float = damage_system.step(change, _contact_normal, global_transform.basis.y, delta)
	if strength > 0.0:
		impacted.emit(_contact_point, _contact_normal, strength)
	if is_wrecked() or _protection > 0.0:
		return
	if damage_system.stage != stage_before:
		damage_stage_changed.emit(damage_system.stage)
	if damage_system.severity > config.damage.hits_that_detach:
		_detach_parts(1)
	if damage_system.is_crash():
		crash("THROWN OFF" if assets.has_rider() else "WRECKED")


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	chassis_touching = state.get_contact_count() > 0
	if chassis_touching:
		_contact_point = state.get_contact_collider_position(0)
		_contact_normal = state.get_contact_local_normal(0)
		contact_collider = state.get_contact_collider_object(0)
		for i: int in state.get_contact_count():
			var other: VehicleController = state.get_contact_collider_object(i) as VehicleController
			if other != null and can_crush(other):
				var toward: Vector3 = (other.global_position - global_position).normalized()
				# Driving into it counts, rubbing along its side does not.
				var closing: float = (_previous_velocity - other._previous_velocity).dot(toward) * absf(toward.dot(global_transform.basis.z))
				_pressed[other] = maxf(_pressed.get(other, 0.0), closing)
				other._velocity_before_hit = other._previous_velocity


func _enter_wreck(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0
	linear_damp = config.damage.wreck_linear_damp
	angular_damp = config.damage.wreck_angular_damp


func _detach_parts(count: int) -> void:
	for part: Node3D in assets.detach_parts(count):
		var outward: Vector3 = (assets.part_center(part) - to_global(center_of_mass)).normalized()
		part_detached.emit(part, linear_velocity + outward * 4.0 + Vector3.UP * 3.0, angular_velocity + outward * 5.0)


## Another car blew up nearby. closeness is 1 at its centre and 0 at the edge of the blast.
func take_blast(shove: Vector3, closeness: float) -> void:
	# Whoever simulates a remote car decides what happens to it.
	if puppet != null:
		return
	linear_velocity += shove
	# Not a collision, so the crash detection must not count it again.
	_previous_velocity += shove
	if is_wrecked() or _protection > 0.0:
		return
	damage_system.add_damage(config.damage.blast_damage * closeness)
	damage_stage_changed.emit(damage_system.stage)
	blasted.emit(closeness)
	if damage_system.damage >= 1.0:
		crash("CAUGHT IN THE BLAST", shove.normalized().cross(Vector3.DOWN) * config.damage.crash_tumble_rate)
	elif damage_system.stage > 0 and assets.has_rider():
		crash("BLOWN OFF")
	elif damage_system.stage > 0:
		_detach_parts(1)


# --- Driving over each other ----------------------------------------------------------------------

func can_crush(other: VehicleController) -> bool:
	return mass >= other.mass * other.config.damage.crush_mass_ratio and not is_wrecked()


## A wheel of this vehicle stands on another one: weight goes down, and light ones give way.
func stand_on(other: VehicleController, impulse: Vector3, point: Vector3) -> void:
	if other.puppet == null:
		other._carried_push += impulse
		other._carried_twist += (point - other.to_global(other.center_of_mass)).cross(impulse)
	if can_crush(other):
		_pressed[other] = maxf(_pressed.get(other, 0.0), 0.0)


## An old car folded up under the wheels: it costs a little speed and blows some heat away.
func crunch(point: Vector3, junk: JunkConfig) -> void:
	if puppet == null and not is_wrecked():
		var lost: Vector3 = linear_velocity * junk.speed_loss
		linear_velocity -= lost
		# Not a collision, so the crash detection must not count it.
		_previous_velocity -= lost
		heat_system.dump(junk.heat_dump)
	crunched.emit(point)


func _press_down(delta: float) -> void:
	for other: VehicleController in _pressed:
		if is_instance_valid(other):
			var limits: DamageConfig = other.config.damage
			other.take_weight(self, 1.0 if _pressed[other] >= limits.crush_speed else limits.crush_damage_rate * config.crush_power * delta)
	_pressed.clear()


## Something heavy is rolling over this vehicle. amount is the share of a full life it costs.
func take_weight(by: VehicleController, amount: float) -> void:
	if not assets.is_flat:
		_crusher = by
	_crush_age = 0.0
	# Whoever simulates a remote car decides what happens to it.
	if puppet != null or _protection > 0.0:
		return
	if is_wrecked():
		_flatten()
		return
	damage_system.add_damage(amount)
	damage_stage_changed.emit(damage_system.stage)
	if damage_system.damage >= 1.0:
		_flatten()
		crash("FLATTENED")


func _flatten() -> void:
	if assets.is_flat:
		return
	assets.set_flat(config.damage.crushed_height)
	suspension.strength = config.damage.crushed_springs
	# From here on only the wheels meet the wreck, so it is rolled over instead of shoved along.
	add_collision_exception_with(_crusher)
	linear_velocity = _velocity_before_hit.lerp(linear_velocity, config.damage.crush_shove)
	if _crusher.puppet == null:
		_crusher.heat_system.dump(_crusher.config.heat.crush_heat_dump)
	_crusher.flattened.emit(self)


func _unflatten() -> void:
	assets.set_flat(1.0)
	suspension.strength = 1.0
	if is_instance_valid(_crusher):
		remove_collision_exception_with(_crusher)
		_crusher = null


func _radial_blast(heat_config: HeatBoostConfig) -> void:
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = heat_config.explosion_radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = 0b110
	query.exclude = [get_rid()]
	# A car consists of several shapes, and each of them is reported.
	var reached: Dictionary[RigidBody3D, bool] = {}
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 48):
		var other: RigidBody3D = hit["collider"] as RigidBody3D
		if other == null or reached.has(other):
			continue
		reached[other] = true
		var offset: Vector3 = other.global_position - global_position
		var falloff: float = 1.0 - clampf(offset.length() / heat_config.explosion_radius, 0.0, 1.0)
		var push_speed: float = minf(heat_config.explosion_impulse / other.mass, 14.0)
		var shove: Vector3 = (offset.normalized() + Vector3.UP * 0.6) * push_speed * falloff
		if other is VehicleController:
			(other as VehicleController).take_blast(shove, falloff)
		else:
			other.apply_central_impulse(shove * other.mass)


# --- Respawning -----------------------------------------------------------------------------------

func _record_safe_point(delta: float) -> void:
	_safe_timer -= delta
	if _safe_timer > 0.0:
		return
	if suspension.grounded_count < suspension.wheels.size() or global_transform.basis.y.y < 0.86:
		return
	if chassis_touching or absf(steering.body_slip) > 0.6 or water_depth > config.axles[0].wheel_radius:
		return
	if not sampler.is_in_bounds(global_position):
		return
	_safe_timer = SAFE_POINT_INTERVAL
	_safe_points.append({"time": _clock, "transform": global_transform})
	if _safe_points.size() > SAFE_POINT_COUNT:
		_safe_points.pop_front()


func _find_respawn_point() -> Transform3D:
	var wreck_time: float = _clock - (phase_time if is_wrecked() else 0.0)
	while not _safe_points.is_empty():
		var candidate: Dictionary = _safe_points.pop_back()
		if wreck_time - (candidate["time"] as float) < SAFE_POINT_MIN_AGE:
			continue
		var where: Transform3D = candidate["transform"]
		if _is_clear(where):
			return sampler.settle_on_ground(where, ride_height())
	return _spawn


func _is_clear(where: Transform3D) -> bool:
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = maxf(1.4, config.half_width + 0.3)
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = where.translated(Vector3.UP * (shape.radius - 0.1))
	query.collision_mask = 0b011 | JunkCar.WHOLE
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Height of the vehicle's origin above flat ground with the springs stretched out.
func ride_height() -> float:
	var axle: AxleConfig = config.axles[0]
	return axle.rest_length + axle.wheel_radius - axle.mount.y


## How far the springs settle under the parked vehicle.
func parked_sag() -> float:
	return config.parked_sag()


func _restore(where: Transform3D, speed: float, heat: float) -> void:
	phase = Phase.DRIVING
	phase_time = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	_instability = 0.0
	_protection = config.damage.respawn_protection
	lives += 1
	powertrain.reset()
	steering.reset()
	air.reset()
	stunts.reset()
	damage_system.reset()
	heat_system.reset(heat)
	_pressed.clear()
	_carried_push = Vector3.ZERO
	_carried_twist = Vector3.ZERO
	_unflatten()
	assets.set_scorched(false)
	assets.restore_parts()
	if _was_boosting:
		_was_boosting = false
		boost_changed.emit(false)
	if _was_warning:
		_was_warning = false
		heat_warning_changed.emit(false)
	damage_stage_changed.emit(0)
	place(where, speed)
	_apply_pending_transform()
	respawned.emit()


func _apply_pending_transform() -> void:
	_has_pending_transform = false
	global_transform = _pending_transform
	linear_velocity = -_pending_transform.basis.z * _pending_speed
	angular_velocity = Vector3.ZERO
	_previous_velocity = linear_velocity
	_force_sum = Vector3.ZERO
	_torque_sum = Vector3.ZERO
	constant_force = Vector3.ZERO
	constant_torque = Vector3.ZERO
	chassis_touching = false
	_touch_latch = false
	for wheel: WheelState in suspension.wheels:
		wheel.reset()
		wheel.angular_velocity = _pending_speed / wheel.axle.wheel_radius
	assets.update_wheels(suspension.wheels)
	reset_physics_interpolation()
