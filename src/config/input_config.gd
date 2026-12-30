class_name InputConfig
extends Resource

@export_range(0.0, 0.9) var stick_inner_deadzone: float = 0.14
@export_range(0.5, 1.0) var stick_outer_deadzone: float = 0.95
@export var stick_exponent: float = 1.6
@export var trigger_deadzone: float = 0.05
## Seconds for a keyboard steering key to ramp to full deflection.
@export var keyboard_steer_attack: float = 0.12
@export var keyboard_steer_release: float = 0.08
