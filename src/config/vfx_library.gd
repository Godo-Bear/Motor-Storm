class_name VfxLibrary
extends Resource

@export var profiles: Array[ParticleProfile] = []
@export var debris_pool_size: int = 18
@export var debris_lifetime: float = 5.0
@export var spark_pool_size: int = 5
@export var explosion_pool_size: int = 2
@export var splash_pool_size: int = 3
@export var track_mark_pool_size: int = 900
@export var track_mark_spacing: float = 0.45


func get_profile(id: StringName) -> ParticleProfile:
	for profile: ParticleProfile in profiles:
		if profile.id == id:
			return profile
	push_error("Unknown particle profile '%s'" % id)
	return profiles[0]
