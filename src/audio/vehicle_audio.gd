class_name VehicleAudio
extends Node
## Layered engine, boost, surface and impact audio for the followed vehicle.

const AUDIO_PATH: String = "res://assets/audio/%s.wav"

## Seconds between volume and pitch changes; each one is a call into the browser.
const REFRESH: float = 0.033
## Volume steps in decibels nobody hears.
const AUDIBLE_STEP: float = 0.3

@export var library: AudioLibrary

var vehicle: VehicleController

var _engine: Array[AudioStreamPlayer] = []
var _boost: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _alarm: AudioStreamPlayer
var _surfaces: Dictionary[StringName, AudioStreamPlayer] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _levels: Dictionary[AudioStreamPlayer, float] = {}
var _effects: Dictionary[StringName, AudioStream] = {}
var _impact_cooldown: float = 0.0
var _since_update: float = 0.0


func follow(target: VehicleController, surfaces: Array[SurfaceType]) -> void:
	vehicle = target
	for id: StringName in library.engine_loops:
		_engine.append(_add_loop(id))
	_boost = _add_loop(&"boost_roar")
	_skid = _add_loop(&"skid")
	_hiss = _add_loop(&"heat_hiss")
	_alarm = _add_loop(&"heat_alarm")
	for surface: SurfaceType in surfaces:
		if not _surfaces.has(surface.audio_loop_id):
			_surfaces[surface.audio_loop_id] = _add_loop(surface.audio_loop_id)
	for i: int in library.effect_voices:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)

	vehicle.exploded.connect(func(_origin: Vector3) -> void: play(&"explosion", 1.0))
	vehicle.crashed.connect(func(_cause: String) -> void: play(&"crunch", 1.0))
	vehicle.flattened.connect(func(_other: VehicleController) -> void: play(&"crunch", 1.0))
	vehicle.crunched.connect(func(point: Vector3) -> void: play(&"crunch", 0.75, 1.12 + 0.14 * sin(point.x * 3.0)))
	vehicle.water_entered.connect(func(_point: Vector3, speed: float) -> void: play(&"splash", clampf(speed / 22.0, 0.2, 1.0)))
	vehicle.gear_shifted.connect(func(_gear: int) -> void: play(&"shift_pop", 0.35))
	vehicle.stunt_completed.connect(func(_flips: Vector3i, _name: String) -> void: play(&"stunt", 0.7))
	vehicle.landed.connect(func(report: LandingReport) -> void: play(&"landing", clampf(report.impact_speed / 13.0, 0.1, 1.0)))
	vehicle.impacted.connect(_on_impacted)


func play(id: StringName, volume: float, pitch: float = 1.0) -> void:
	if not _effects.has(id):
		_effects[id] = load(AUDIO_PATH % id)
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _effects[id]
	voice.volume_db = linear_to_db(clampf(volume * library.effect_volume, 0.0001, 1.0))
	voice.pitch_scale = pitch
	voice.play()


func _add_loop(id: StringName) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	var stream: AudioStreamWAV = (load(AUDIO_PATH % id) as AudioStreamWAV).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	player.stream = stream
	player.volume_db = -80.0
	add_child(player)
	_levels[player] = 0.0
	return player


## Loops only play while audible, which keeps the browser mixer light.
func _set_level(player: AudioStreamPlayer, wanted: float, delta: float, rate: float = 12.0) -> void:
	var level: float = lerpf(_levels[player], wanted, Curves.damp(rate, delta))
	_levels[player] = level
	if level < 0.004 and wanted <= 0.0:
		if player.playing:
			player.stop()
		return
	if not player.playing:
		player.play()
	var volume: float = linear_to_db(maxf(level, 0.0001))
	if absf(volume - player.volume_db) > AUDIBLE_STEP:
		player.volume_db = volume


func _process(delta: float) -> void:
	if vehicle == null:
		return
	_impact_cooldown -= delta
	_since_update += delta
	if _since_update < REFRESH:
		return
	delta = _since_update
	_since_update = 0.0
	var alive: bool = not vehicle.is_wrecked()
	var slow: float = lerpf(0.6, 1.0, Engine.time_scale)
	_update_engine(alive, slow, delta)
	var heat: HeatBoostSystem = vehicle.heat_system
	_set_level(_boost, library.boost_volume if heat.boosting and alive else 0.0, delta)
	_boost.pitch_scale = (0.85 + heat.heat * 0.45) * slow

	var active_loop: StringName = &""
	var roll: float = 0.0
	var skid: float = 0.0
	if alive and vehicle.current_surface != null:
		active_loop = vehicle.current_surface.audio_loop_id
		roll = clampf(vehicle.linear_velocity.length() / 32.0, 0.0, 1.0)
		for wheel: WheelState in vehicle.wheel_states():
			skid = maxf(skid, clampf((wheel.slide_speed - 2.5) / 11.0, 0.0, 1.0))
	for id: StringName in _surfaces:
		_set_level(_surfaces[id], roll * library.surface_volume if id == active_loop else 0.0, delta)
		_surfaces[id].pitch_scale = (0.75 + roll * 0.5) * slow
	_set_level(_skid, skid * library.skid_volume, delta)
	_skid.pitch_scale = (0.8 + skid * 0.35) * slow

	var hot: float = clampf(inverse_lerp(library.hiss_threshold, 1.0, heat.heat), 0.0, 1.0) if alive else 0.0
	_set_level(_hiss, hot * library.hiss_volume, delta)
	_set_level(_alarm, library.alarm_volume * (0.55 + hot * 0.45) if alive and heat.in_warning else 0.0, delta, 30.0)
	_alarm.pitch_scale = 0.9 + hot * 0.35


func _update_engine(alive: bool, slow: float, delta: float) -> void:
	var rpm: float = vehicle.powertrain.rpm
	var load_level: float = lerpf(library.engine_idle_load_volume, 1.0, vehicle.powertrain.throttle_load)
	var points: PackedFloat32Array = library.engine_loop_rpm
	for i: int in _engine.size():
		var weight: float = 1.0
		if i > 0:
			weight = minf(weight, clampf(inverse_lerp(points[i - 1], points[i], rpm), 0.0, 1.0))
		if i < _engine.size() - 1:
			weight = minf(weight, 1.0 - clampf(inverse_lerp(points[i], points[i + 1], rpm), 0.0, 1.0))
		# Equal-power crossfade.
		_set_level(_engine[i], sqrt(maxf(weight, 0.0)) * load_level * library.engine_volume if alive else 0.0, delta, 18.0)
		_engine[i].pitch_scale = clampf(rpm / points[i] * vehicle.config.engine_pitch * slow, 0.25, 3.0)


func _on_impacted(_point: Vector3, _normal: Vector3, strength: float) -> void:
	if _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.12
	if strength > 4.0:
		play(&"crunch", clampf(strength / 14.0, 0.3, 1.0), 1.15)
	else:
		play(&"scrape", clampf(strength / 5.0, 0.12, 0.6))
