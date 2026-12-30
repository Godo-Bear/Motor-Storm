class_name BurstPool
extends Node3D
## Fixed ring of pre-allocated one-shot effects. Each slot may layer several particle profiles.

var _slots: Array[Array] = []
var _next: int = 0


func fill(factory: ParticleFactory, profiles: Array[ParticleProfile], size: int) -> void:
	for i: int in size:
		var layers: Array[GPUParticles3D] = []
		for profile: ParticleProfile in profiles:
			var particles: GPUParticles3D = factory.create(profile, true)
			add_child(particles)
			layers.append(particles)
		_slots.append(layers)


## Plays the oldest slot at a point, spraying along `direction`.
func burst(point: Vector3, direction: Vector3) -> void:
	var layers: Array = _slots[_next]
	_next = (_next + 1) % _slots.size()
	var up: Vector3 = Vector3.UP if absf(direction.normalized().y) < 0.95 else Vector3.RIGHT
	for particles: GPUParticles3D in layers:
		# Emitters spray toward local +Z.
		particles.global_transform = Transform3D(Basis.looking_at(-direction, up), point)
		particles.reset_physics_interpolation()
		particles.restart()


func prewarm(point: Vector3) -> void:
	for i: int in _slots.size():
		burst(point, Vector3.UP)
