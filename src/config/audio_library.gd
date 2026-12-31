class_name AudioLibrary
extends Resource
## Sound routing and mix. Streams are plain .wav files under assets/audio, looked up by id.

@export var engine_loops: Array[StringName] = [&"engine_idle", &"engine_mid", &"engine_high"]
## RPM each engine loop was recorded at.
@export var engine_loop_rpm: PackedFloat32Array = PackedFloat32Array([1100, 3600, 6800])
@export_range(0.0, 1.0) var engine_volume: float = 0.5
@export_range(0.0, 1.0) var engine_idle_load_volume: float = 0.5
@export_range(0.0, 1.0) var boost_volume: float = 0.7
@export_range(0.0, 1.0) var surface_volume: float = 0.5
@export_range(0.0, 1.0) var skid_volume: float = 0.4
@export_range(0.0, 1.0) var hiss_volume: float = 0.4
@export_range(0.0, 1.0) var alarm_volume: float = 0.45
@export_range(0.0, 1.0) var effect_volume: float = 0.85
@export var rival_volume_db: float = -4.0
@export var hiss_threshold: float = 0.75
@export var effect_voices: int = 8
