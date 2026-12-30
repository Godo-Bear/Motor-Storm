class_name InputProvider
extends Node
## Base class: anything that can drive a vehicle. Override poll().


func poll(tick: int, _vehicle: VehicleController, _delta: float) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.tick = tick
	return frame
