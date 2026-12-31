class_name NetPuppet
extends RefCounted
## Drives a car from reports of its real owner. The car stays a solid body, so contact works both
## ways; it is steered toward where the owner should be by now rather than where they last were.

const FOLLOW_RATE: float = 7.0
## How quickly a bump wears off and the car goes back to following its owner.
const GRIP_RATE: float = 18.0
const LONGEST_GUESS: float = 0.35
const SNAP_DISTANCE: float = 9.0
const CLOCK_DRIFT: float = 0.02
## Without news for this long the owner is treated as gone quiet.
const SILENCE: float = 1.5

var is_fresh: bool = false
var silent_for: float = 0.0

var _state: CarState
var _clock_gap: float = INF
var _life: int = -1


func receive(state: CarState, now_ms: int, my_half_trip: float) -> void:
	if _state != null and state.sent_at < _state.sent_at:
		return
	# The quickest report seen so far tells how the two clocks relate.
	var gap: float = float(now_ms - state.sent_at) - (state.half_trip + my_half_trip) * 1000.0
	_clock_gap = minf(_clock_gap + CLOCK_DRIFT * 60.0, gap)
	_state = state
	silent_for = 0.0
	is_fresh = true


func step(car: VehicleController, delta: float) -> void:
	silent_for += delta
	if _state == null:
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		return
	var age: float = clampf((Time.get_ticks_msec() - _state.sent_at - _clock_gap) / 1000.0, 0.0, LONGEST_GUESS)
	var is_quiet: bool = silent_for > SILENCE
	var velocity: Vector3 = Vector3.ZERO if is_quiet else _state.velocity
	var target: Vector3 = _state.position + _state.velocity * age
	if _state.airborne:
		var gravity: float = (ProjectSettings.get_setting("physics/3d/default_gravity") as float) * car.config.gravity_scale
		velocity.y -= gravity * age
		target.y -= 0.5 * gravity * age * age
	var turn: Quaternion = _state.rotation
	if _state.spin.length() > 0.01:
		turn = Quaternion(_state.spin.normalized(), _state.spin.length() * age) * turn
	var gap: Vector3 = target - car.global_position
	if _state.life != _life or gap.length() > SNAP_DISTANCE:
		var is_first: bool = _life < 0
		_life = _state.life
		car.show_restored(Transform3D(Basis(turn), target), not is_first)
		car.linear_velocity = velocity
	elif _state.phase != car.phase:
		if _state.phase == VehicleController.Phase.DRIVING:
			car.show_restored(Transform3D(Basis(turn), target), true)
		else:
			car.show_wrecked(_state.phase)
	var blend: float = Curves.damp(GRIP_RATE, delta)
	car.linear_velocity = car.linear_velocity.lerp(velocity + gap * FOLLOW_RATE, blend)
	var error: Quaternion = turn * car.global_transform.basis.orthonormalized().get_rotation_quaternion().inverse()
	if error.w < 0.0:
		error = -error
	var wanted_spin: Vector3 = (Vector3.ZERO if is_quiet else _state.spin) + error.get_axis() * error.get_angle() * FOLLOW_RATE if error.get_angle() > 0.001 else _state.spin
	car.angular_velocity = car.angular_velocity.lerp(wanted_spin, blend)
	car.show_running(_state.steer_angle, _state.rpm, _state.heat, _state.boosting, delta)
