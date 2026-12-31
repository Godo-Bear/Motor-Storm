extends SceneTree
## Races the whole field on one track without a player and reports times, wrecks and rescues:
##   godot --headless --fixed-fps 60 --script tools/race_check.gd -- amazon_mudline [laps] [metres]
## Rivals further than that many metres from the player are calculated half as often; 0 = all of them.


func _initialize() -> void:
	_run()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var setup: RaceSetup = RaceSetup.new()
	setup.track_file = "res://data/tracks/%s.json" % arguments[0]
	setup.laps = int(arguments[1]) if arguments.size() > 1 else 1
	setup.rivals = RaceSetup.load_pack(setup.track_file)
	var game: RaceGame = (load("res://scenes/race.tscn") as PackedScene).instantiate()
	game.setup = setup
	var before: int = Time.get_ticks_msec()
	root.add_child(game)
	await process_frame
	print("%s: built in %d ms, lap %d m" % [arguments[0], Time.get_ticks_msec() - before, game.track.route.length])
	if arguments.size() > 2:
		QualityDirector.full_rate_distance = float(arguments[2])
	game.vehicle.input_provider = game.autopilot()
	var wrecks: Dictionary[StringName, PackedStringArray] = {}
	for racer: RacerProgress in game.race.racers:
		wrecks[racer.id] = PackedStringArray()
		var note: Callable = func(cause: String) -> void:
			wrecks[racer.id].append("%s:%s@%d,%d" % [cause.left(5), (racer.vehicle.contact_collider as Node).name if cause != "reset" and racer.vehicle.contact_collider != null else "", racer.vehicle.global_position.x, racer.vehicle.global_position.z])
		racer.vehicle.crashed.connect(note)
		racer.vehicle.exploded.connect(func(_origin: Vector3) -> void: note.call("BOOM"))
		racer.vehicle.respawned.connect(func() -> void: note.call("reset"))
	game.race.start(false)
	var ticks: int = 0
	var started: int = Time.get_ticks_usec()
	while ticks < Engine.physics_ticks_per_second * 110 * setup.laps and not game.race.racers.all(func(r: RacerProgress) -> bool: return r.finished):
		await physics_frame
		ticks += 1
	print("  %.0f us per tick" % (float(Time.get_ticks_usec() - started) / ticks))
	for row: Dictionary in game.race.classification():
		print("  %d %-14s %s %6.1f s  best %5.1f  %s" % [row["place"], row["name"], "ok " if row["finished"] else "DNF", row["time"], row["best_lap"], " ".join(wrecks[row["id"]])])
	quit()
