class_name ScriptedInput
extends InputProvider
## Drives from a callback. Used by tests and replays: func(tick, vehicle, frame) -> void.

var script_callback: Callable


func poll(tick: int, vehicle: VehicleController, _delta: float) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.tick = tick
	if script_callback.is_valid():
		script_callback.call(tick, vehicle, frame)
	return frame
