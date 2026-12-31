class_name TrackWear
extends RefCounted
## Ruts. Every wheel that crosses a cell digs it a little deeper, and the depth feeds back into
## suspension, grip and drag, so the racing line on the last lap is not the one on the first.

const CELL: float = 0.8
const DIG: int = 20
const SPILL: int = 6
const FULL: float = 255.0

var is_dirty: bool = false

var _side: int
var _half: float
var _cells: PackedByteArray = PackedByteArray()
## Last cell each wheel dug, so a parked car does not drill a hole.
var _last: Dictionary[int, int] = {}


func _init(half_extent: float) -> void:
	_half = half_extent
	_side = ceili(half_extent * 2.0 / CELL)
	clear()


func clear() -> void:
	_cells = PackedByteArray()
	_cells.resize(_side * _side)
	_last.clear()
	is_dirty = true


func dig(wheel_id: int, point: Vector3) -> void:
	var ix: int = int((point.x + _half) / CELL)
	var iz: int = int((point.z + _half) / CELL)
	if ix < 1 or iz < 1 or ix >= _side - 1 or iz >= _side - 1:
		return
	var i: int = iz * _side + ix
	if _last.get(wheel_id, -1) == i:
		return
	_last[wheel_id] = i
	_cells[i] = mini(_cells[i] + DIG, 255)
	for near: int in [i - 1, i + 1, i - _side, i + _side]:
		_cells[near] = mini(_cells[near] + SPILL, 255)
	is_dirty = true


## 0 = untouched, 1 = as deep as this surface goes.
func at(point: Vector3) -> float:
	var gx: float = (point.x + _half) / CELL - 0.5
	var gz: float = (point.z + _half) / CELL - 0.5
	var ix: int = int(gx)
	var iz: int = int(gz)
	if ix < 0 or iz < 0 or ix >= _side - 1 or iz >= _side - 1:
		return 0.0
	var i: int = iz * _side + ix
	var fx: float = gx - ix
	return lerpf(lerpf(_cells[i], _cells[i + 1], fx), lerpf(_cells[i + _side], _cells[i + _side + 1], fx), gz - iz) / FULL


func image() -> Image:
	is_dirty = false
	return Image.create_from_data(_side, _side, false, Image.FORMAT_R8, _cells)


func span() -> float:
	return _side * CELL
