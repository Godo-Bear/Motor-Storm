class_name BalanceConfig
extends Resource
## Keeps a two-wheeler upright and leans it into corners. Cars have none.

@export var max_lean_deg: float = 42.0
## How quickly the bike drops into a lean.
@export var lean_rate: float = 7.0
## Below this speed (m/s) the rider keeps the bike straight up.
@export var lean_speed: float = 3.0
## Spring and damper that keep it on its wheels.
@export var hold_strength: float = 130.0
@export var hold_damping: float = 21.0
## Nose-up and nose-down angles against the ground at which the rider steps in.
@export var max_wheelie_deg: float = 20.0
@export var max_stoppie_deg: float = 10.0
@export var pitch_strength: float = 60.0
@export var pitch_damping: float = 6.0
