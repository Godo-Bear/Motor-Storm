class_name RaceSetup
extends RefCounted
## What to race: filled in by the menus, read once by RaceGame.

enum Mode { QUICK, CAREER, TUTORIAL }

var mode: Mode = Mode.QUICK
var track_file: String = "res://data/tracks/milestone1.json"
## 0 keeps the track's own lap count.
var laps: int = 0
var rivals: Array[RivalConfig] = []
var skill: float = 1.0
var player_body: StringName = &"buggy"
var player_paint: Color = Color(0.0, 0.56, 0.70)
var title: String = ""


## The rival pack is the same everywhere, so grudges carry over between events.
static func load_pack() -> Array[RivalConfig]:
	var pack: Array[RivalConfig] = []
	for id: String in ["rosa_vega", "kit_sparrow", "dutch", "mako", "ash_lindqvist"]:
		pack.append(load("res://data/rivals/%s.tres" % id) as RivalConfig)
	return pack
