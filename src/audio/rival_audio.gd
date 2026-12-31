class_name RivalAudio
extends AudioStreamPlayer3D
## One positional engine loop per rival, silent when far away.

const SILENT_DISTANCE: float = 90.0

## Pitch changes per second; each one is a call into the browser.
const REFRESH: float = 0.05

var vehicle: VehicleController
## Every view on this device; the nearest one decides whether the engine is heard.
var listeners: Array[Camera3D] = []
var _base_rpm: float = 4300.0
var _wait: float = 0.0


func follow(target: VehicleController, library: AudioLibrary) -> void:
	vehicle = target
	var loop: int = library.engine_loops.size() / 2
	_base_rpm = library.engine_loop_rpm[loop]
	var source: AudioStreamWAV = (load(VehicleAudio.AUDIO_PATH % library.engine_loops[loop]) as AudioStreamWAV).duplicate() as AudioStreamWAV
	source.loop_mode = AudioStreamWAV.LOOP_FORWARD
	source.loop_end = roundi(source.get_length() * source.mix_rate)
	stream = source
	unit_size = 7.0
	max_distance = SILENT_DISTANCE
	volume_db = library.rival_volume_db


func _process(delta: float) -> void:
	_wait -= delta
	if vehicle == null or _wait > 0.0:
		return
	_wait = REFRESH
	global_position = vehicle.global_position
	var audible: bool = false
	for camera: Camera3D in listeners:
		audible = audible or camera.global_position.distance_to(global_position) < SILENT_DISTANCE
	audible = audible and not vehicle.is_wrecked()
	if audible != playing:
		if audible:
			play()
		else:
			stop()
	pitch_scale = clampf(vehicle.powertrain.rpm / _base_rpm * vehicle.config.engine_pitch, 0.3, 2.6) * lerpf(0.6, 1.0, Engine.time_scale)
