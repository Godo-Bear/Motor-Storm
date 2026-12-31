class_name RaceSetup
extends RefCounted
## What to race: filled in by the menus, read once by RaceGame.

enum Mode { QUICK, CAREER, TUTORIAL, STUNT, SPLIT, ONLINE }

var mode: Mode = Mode.QUICK
var track_file: String = "res://data/tracks/milestone1.json"
## 0 keeps the track's own lap count.
var laps: int = 0
var rivals: Array[RivalConfig] = []
var skill: float = 1.0
## Upgrade level of every rival's car. Rivals never get anything the player cannot buy.
var rival_level: int = 0
## Share of the prize money this difficulty pays.
var pay_scale: float = 1.0
## Local drivers, first one on the main screen. Two of them means split screen.
var drivers: Array[Driver] = [Driver.new()]
## A row of data/career/stunts.json turns the event into a stunt session.
var stunt: Dictionary = {}
## Set for online races.
var net: NetRace
var title: String = ""


class Driver:
	extends RefCounted
	var name: String = "YOU"
	var body: StringName = &"buggy"
	var paint: Color = Color(0.0, 0.56, 0.70)
	var levels: Dictionary = {}
	## See PlayerInput.scheme.
	var controls: StringName = &""


	static func make(called: String, drives: StringName, color: Color, upgrades: Dictionary, scheme: StringName = &"") -> Driver:
		var made: Driver = Driver.new()
		made.name = called
		made.body = drives
		made.paint = color
		made.levels = upgrades
		made.controls = scheme
		return made


func is_split() -> bool:
	return drivers.size() > 1


func is_stunt() -> bool:
	return not stunt.is_empty()


## The rival pack is the same everywhere, so grudges carry over between events. What each of them
## drives depends on the track, and is the same on every machine in an online race.
static func load_pack(track_path: String) -> Array[RivalConfig]:
	var lineups: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rivals/lineups.json"))
	var rides: Array = lineups["tracks"].get(track_path.get_file().get_basename(), [])
	var pack: Array[RivalConfig] = []
	for id: String in lineups["drivers"]:
		var who: RivalConfig = (load("res://data/rivals/%s.tres" % id) as RivalConfig).duplicate() as RivalConfig
		if pack.size() < rides.size():
			who.body = StringName(rides[pack.size()] as String)
		pack.append(who)
	return pack
