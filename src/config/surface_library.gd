class_name SurfaceLibrary
extends Resource

@export var surfaces: Array[SurfaceType] = []

var _by_id: Dictionary[StringName, int] = {}


func index_of(id: StringName) -> int:
	if _by_id.size() != surfaces.size():
		_by_id.clear()
		for i: int in surfaces.size():
			_by_id[surfaces[i].id] = i
	return _by_id.get(id, -1)


func get_surface(id: StringName) -> SurfaceType:
	var index: int = index_of(id)
	assert(index >= 0, "Unknown surface '%s'" % id)
	return surfaces[index]
