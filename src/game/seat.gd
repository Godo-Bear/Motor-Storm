class_name Seat
extends RefCounted
## One person at this device: their car, race progress, controls, view and gauges.

var driver: RaceSetup.Driver
var vehicle: VehicleController
var racer: RacerProgress
var input: PlayerInput
var camera: ChaseCamera
var hud: Hud
var audio: VehicleAudio
var vfx: VehicleVfx
var autopilot: RivalInput
var judge: StuntJudge
## Clean stunts this race; they pay a little.
var stunts_landed: int = 0
