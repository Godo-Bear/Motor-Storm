class_name App
extends Node
## The whole game around the races: home screen, world tour, tutorial, pause and results. Bigger
## menus live in src/app/pages.
## Exactly one RaceGame exists at a time; behind the menus it shows the player's parked car.

const RACE_SCENE: String = "res://scenes/race.tscn"
const HOME_TRACK: String = "res://data/tracks/milestone1.json"
const TRACKS: Array[Dictionary] = [
	{"id": "milestone1", "place": "UTAH", "note": "Red rock canyon with a river and a rock-gap shortcut."},
	{"id": "amazon_mudline", "place": "BRAZIL", "note": "Slick clay and two river crossings."},
	{"id": "erg_chebbi", "place": "MOROCCO", "note": "Big dunes, big heat, one oasis."},
	{"id": "lofoten_climb", "place": "NORWAY", "note": "Up a mountain and back down in a hurry."},
	{"id": "niseko_whiteout", "place": "JAPAN", "note": "Snow, birches and a frozen lake."},
	{"id": "kalgoorlie_superpit", "place": "AUSTRALIA", "note": "Down into a mine and back out."},
	{"id": "rustback_after_dark", "place": "UTAH", "note": "The canyon again, at sundown."},
]
const PAINTS: Array[Color] = [
	Color(0.0, 0.56, 0.70), Color(0.90, 0.16, 0.08), Color(1.0, 0.48, 0.05), Color(1.0, 0.78, 0.08), Color(0.42, 0.72, 0.14),
	Color(0.10, 0.28, 0.80), Color(0.48, 0.18, 0.74), Color(0.92, 0.22, 0.52), Color(0.88, 0.88, 0.86), Color(0.10, 0.10, 0.12)]
## Harder rivals bring better cars and pay better.
const SKILLS: Array[Dictionary] = [
	{"name": "ROOKIE", "skill": 0.90, "level": 0, "pay": 0.6}, {"name": "PRO", "skill": 0.98, "level": 1, "pay": 1.0}, {"name": "LEGEND", "skill": 1.06, "level": 3, "pay": 1.5}]

var game: RaceGame
var account: Account
var touch: bool = false
var online: OnlineHub

var _layer: CanvasLayer
var _screen: Control
var _touch_controls: TouchControls
var _coach: TutorialCoach
var _voice: AudioStreamPlayer
var _cash: AudioStreamPlayer
var _garage: GaragePage
var _stunts: StuntPage
var _split: SplitPage
var _show_car: VehicleController
var _loading: bool = false
var _in_race: bool = false
var _back: Callable = Callable()
var _quick_track: int = 0
var _quick_skill: int = 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlayerInput.register_actions()
	GameSettings.ensure_loaded()
	touch = GameSettings.is_touch_device()
	if touch:
		# Half the physics work: phones need it and nobody can feel the difference on a thumb stick.
		Engine.physics_ticks_per_second = 60
	_layer = CanvasLayer.new()
	_layer.layer = 10
	add_child(_layer)
	_voice = AudioStreamPlayer.new()
	_voice.stream = load("res://assets/audio/shift_pop.wav")
	_voice.volume_db = -14.0
	add_child(_voice)
	_cash = AudioStreamPlayer.new()
	_cash.stream = load("res://assets/audio/cash.wav")
	_cash.volume_db = -8.0
	add_child(_cash)
	_garage = GaragePage.new(self)
	_stunts = StuntPage.new(self)
	_split = SplitPage.new(self)
	online = OnlineHub.new()
	online.app = self
	add_child(online)
	account = Account.new()
	add_child(account)
	account.changed.connect(_on_account_changed)
	var setup: RaceSetup = RaceSetup.new()
	setup.track_file = HOME_TRACK
	await load_game(setup)
	show_home()
	online.check_invite()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _in_race and not _loading and _screen == null and not online.is_racing():
		show_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not touch:
		touch = true
		_apply_touch()
	if _loading:
		return
	if event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		if _in_race and _screen == null:
			show_pause()
		elif _back.is_valid():
			_back.call()
	elif event.is_action_pressed(&"ui_cancel") and _back.is_valid():
		get_viewport().set_input_as_handled()
		_back.call()


# --- Screens --------------------------------------------------------------------------------------

func open_page(screen: Control, back: Callable = Callable()) -> void:
	close_page()
	_screen = screen
	_back = back
	_layer.add_child(screen)


func close_page() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null
	_back = Callable()


func click(action: Callable) -> Callable:
	return func() -> void:
		_voice.play()
		action.call()


## Standard layout: title and content down the left, 3D view on the right.
func left_page(heading: String, width: float = 640.0) -> VBoxContainer:
	var column: VBoxContainer = UiKit.column(14)
	column.custom_minimum_size.x = width
	column.position = Vector2(90, 52)
	if heading != "":
		column.add_child(UiKit.title(heading, 88))
	return column


## Scrolls when a short phone screen cannot fit everything.
func scroller(content: Control, height: float, width: float) -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


func show_home() -> void:
	_in_race = false
	get_tree().paused = false
	ensure_showcase()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade())
	var column: VBoxContainer = left_page("")
	var logo: VBoxContainer = UiKit.column(-34)
	logo.add_child(UiKit.title("PROJECT", 124))
	logo.add_child(UiKit.title("OVERIDE", 160, UiKit.ORANGE))
	column.add_child(logo)
	var tour_note: String = "START IN UTAH, FINISH IN UTAH, SEE THE WORLD BETWEEN"
	if WorldTour.is_done():
		tour_note = "TOUR %d COMPLETE" % int(Progress.tour["number"])
	elif int(Progress.tour["stop"]) > 0:
		var stop: Dictionary = WorldTour.stops()[WorldTour.current_stop()]
		tour_note = "NEXT: %s, %s" % [stop["place"], stop["country"]]
	var first: Button = UiKit.button("WORLD TOUR", click(show_tour), 56, true)
	column.add_child(first)
	column.add_child(UiKit.text(tour_note, 24, UiKit.YELLOW))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 30)
	grid.add_theme_constant_override(&"v_separation", 14)
	var entries: Array[Array] = [["QUICK RACE", show_quick], ["PLAY ONLINE", online.open], ["STUNTS", _stunts.open], ["SPLIT SCREEN", _split.open],
		["GARAGE", _garage.open.bind(false)], ["DRIVING SCHOOL", start_tutorial]]
	# Two people cannot share a phone's touch controls.
	if touch and Input.get_connected_joypads().is_empty():
		entries.remove_at(3)
	for entry: Array in entries:
		var pick: Button = UiKit.button(entry[0], click(entry[1]), 40)
		pick.custom_minimum_size.x = 330
		grid.add_child(pick)
	column.add_child(grid)
	var second: HBoxContainer = UiKit.row(30)
	second.add_child(UiKit.button("SETTINGS", click(show_settings), 30))
	second.add_child(_account_button())
	column.add_child(second)
	page.add_child(wallet())
	page.add_child(column)
	if not Progress.tutorial_done:
		column.add_child(UiKit.text("New here? Driving School takes about two minutes.", 26, UiKit.INK))
	open_page(page)
	first.grab_focus()


func _account_button() -> Button:
	if account.is_signed_in():
		return UiKit.button(account.username.to_upper(), click(show_account), 30)
	return UiKit.button("LOG IN", click(func() -> void:
		if account.available:
			account.open_dialog()
		else:
			show_account()), 30)


func show_account() -> void:
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade())
	var column: VBoxContainer = left_page("ACCOUNT")
	if account.is_signed_in():
		column.add_child(UiKit.title(account.username, 60, UiKit.YELLOW))
		var states: Dictionary[String, String] = {
			"saving": "Saving to your account...", "saved": "Progress saved to your account.", "offline": "Offline. Saved on this device; it will sync when you are back online."}
		column.add_child(UiKit.text(states.get(account.sync_state, "Progress is saved to your account."), 30, UiKit.INK, 700.0))
		column.add_child(UiKit.button("LOG OUT", click(account.sign_out), 38))
	else:
		column.add_child(UiKit.text("Accounts are not switched on for this copy of the game, so progress is saved on this device only.", 30, UiKit.INK, 700.0))
	var back: Button = UiKit.button("BACK", click(show_home), 38)
	column.add_child(back)
	page.add_child(column)
	open_page(page, show_home)
	back.grab_focus()


func _on_account_changed() -> void:
	if _loading or _in_race or _screen == null:
		return
	refresh_show_car()
	show_home()


func show_settings() -> void:
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade())
	var column: VBoxContainer = left_page("SETTINGS")
	column.add_child(UiKit.text("GRAPHICS", 26, UiKit.ORANGE))
	var row: HBoxContainer = UiKit.row(26)
	var group: ButtonGroup = ButtonGroup.new()
	for level: String in ["auto", "low", "medium", "high"]:
		row.add_child(UiKit.choice(level.to_upper(), group, GameSettings.quality == level, click(func() -> void:
			GameSettings.quality = level
			GameSettings.auto_level = -1
			GameSettings.save()
			game.quality.apply(QualityDirector.starting_level(game.quality.profiles.size())))))
	column.add_child(row)
	column.add_child(UiKit.text("Auto lowers the detail by itself until the game runs smoothly.", 24))
	column.add_child(UiKit.text("SOUND", 26, UiKit.ORANGE))
	var sound: HBoxContainer = UiKit.row(26)
	var sound_group: ButtonGroup = ButtonGroup.new()
	for on: bool in [true, false]:
		sound.add_child(UiKit.choice("ON" if on else "OFF", sound_group, AudioServer.is_bus_mute(0) != on, click(func() -> void: AudioServer.set_bus_mute(0, not on))))
	column.add_child(sound)
	column.add_child(UiKit.text("CONTROLS", 26, UiKit.ORANGE))
	column.add_child(UiKit.text("W A S D or arrows drive. SPACE drifts. SHIFT boosts. R resets. ESC pauses. In the air, S pulls the nose up, A and D spin, Q and E roll. Gamepads and touch screens work too.", 26, UiKit.INK, 760.0))
	var buttons: HBoxContainer = UiKit.row(30)
	var back: Button = UiKit.button("BACK", click(show_home), 38)
	buttons.add_child(back)
	buttons.add_child(UiKit.button("FULL SCREEN", click(_toggle_fullscreen), 38))
	column.add_child(buttons)
	page.add_child(column)
	open_page(page, show_home)
	back.grab_focus()


func _toggle_fullscreen() -> void:
	var is_full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_full else DisplayServer.WINDOW_MODE_FULLSCREEN)


func show_quick() -> void:
	ensure_showcase()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var info: VBoxContainer = UiKit.column(10)
	var plan: TrackCard = TrackCard.new()
	plan.custom_minimum_size = Vector2(430, 330)
	var name_label: Label = UiKit.title("", 50)
	var note: Label = UiKit.text("", 26, UiKit.INK, 430.0)
	var record: Label = UiKit.text("", 26, UiKit.YELLOW)
	for part: Control in [plan, name_label, note, record]:
		info.add_child(part)
	var show_track: Callable = func(index: int) -> void:
		_quick_track = index
		var id: String = TRACKS[index]["id"]
		plan.show_track(id)
		name_label.text = str(TrackBuilder.load_track("res://data/tracks/%s.json" % id)["name"]).to_upper()
		note.text = TRACKS[index]["note"]
		var best: float = Progress.best_lap(id)
		record.text = "YOUR BEST LAP  %s" % Hud.format_time(best) if best > 0.0 else "NO LAP SET YET"
	var column: VBoxContainer = left_page("QUICK RACE")
	var list: VBoxContainer = UiKit.column(8)
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in TRACKS.size():
		var data: Dictionary = TrackBuilder.load_track("res://data/tracks/%s.json" % TRACKS[i]["id"])
		list.add_child(UiKit.choice(str(data["name"]).to_upper(), group, i == _quick_track, click(show_track.bind(i)), 30))
	var padded: MarginContainer = MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right"]:
		padded.add_theme_constant_override(side, 16)
	padded.add_child(list)
	column.add_child(scroller(padded, 430.0, 620.0))
	column.add_child(UiKit.text("RIVALS", 24, UiKit.ORANGE))
	var skills: HBoxContainer = UiKit.row(24)
	var skill_group: ButtonGroup = ButtonGroup.new()
	for i: int in SKILLS.size():
		skills.add_child(UiKit.choice(SKILLS[i]["name"], skill_group, i == _quick_skill, click(func() -> void: _quick_skill = i), 30))
	column.add_child(skills)
	column.add_child(UiKit.text("Tougher rivals drive upgraded cars and pay more.", 22))
	var buttons: HBoxContainer = UiKit.row(30)
	var go: Button = UiKit.button("RACE", click(start_quick), 48, true)
	buttons.add_child(go)
	buttons.add_child(UiKit.button("BACK", click(show_home), 38))
	column.add_child(buttons)
	page.add_child(column)
	var card: PanelContainer = UiKit.panel(info)
	page.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	card.offset_left = -560
	card.offset_right = -80
	card.offset_top = -280
	card.offset_bottom = 280
	show_track.call(_quick_track)
	open_page(page, show_home)
	go.grab_focus()


# --- World tour -----------------------------------------------------------------------------------

func show_tour() -> void:
	_in_race = false
	get_tree().paused = false
	_set_world_visible(false)
	var page: Control = UiKit.page()
	var map: WorldMap = WorldMap.new()
	map.covered = 600.0
	page.add_child(map)
	page.add_child(UiKit.shade(0.7, true))
	var side: VBoxContainer = UiKit.column(12)
	side.custom_minimum_size.x = 480
	var heading: VBoxContainer = UiKit.column(-10)
	heading.position = Vector2(70, 40)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(UiKit.title("WORLD TOUR", 80))
	heading.add_child(UiKit.text("TOUR %d    EVENT %d OF %d" % [int(Progress.tour["number"]), WorldTour.current_stop() + 1, WorldTour.stops().size()], 28, UiKit.YELLOW))
	page.add_child(heading)
	var card: PanelContainer = UiKit.panel(side)
	page.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	card.offset_left = -590
	card.offset_right = -56
	card.offset_top = -400
	card.offset_bottom = 400
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	open_page(page, show_home)
	_fill_tour_card(side, map)


func _fill_tour_card(side: VBoxContainer, map: WorldMap) -> void:
	for old: Node in side.get_children():
		side.remove_child(old)
		old.queue_free()
	var stop: Dictionary = WorldTour.stops()[WorldTour.current_stop()]
	var main: Button
	if WorldTour.is_done():
		var leader: Dictionary = WorldTour.standings()[0]
		side.add_child(UiKit.title("TOUR CHAMPION" if leader["is_player"] else "TOUR COMPLETE", 60, UiKit.YELLOW))
		side.add_child(UiKit.text("You won the World Tour. The next one has quicker rivals." if leader["is_player"] else "%s takes the title. Go again and take it back." % leader["name"], 28, UiKit.INK, 480.0))
		main = UiKit.button("START TOUR %d" % (int(Progress.tour["number"]) + 1), click(func() -> void:
			WorldTour.start_next()
			show_tour()), 46, true)
	else:
		side.add_child(UiKit.text("%s, %s" % [stop["place"], stop["country"]], 26, UiKit.ORANGE))
		side.add_child(UiKit.title(stop["title"], 52))
		var plan: TrackCard = TrackCard.new()
		plan.custom_minimum_size = Vector2(480, 170)
		plan.show_track(stop["track"])
		side.add_child(plan)
		side.add_child(UiKit.text(stop["blurb"], 26, UiKit.INK, 480.0))
		side.add_child(UiKit.text("Finish in the top %d to move on." % WorldTour.qualify_place(), 24, UiKit.YELLOW))
		if WorldTour.needs_flight():
			main = UiKit.button("FLY TO %s" % stop["place"], Callable(), 46, true)
			main.pressed.connect(func() -> void:
				_voice.play()
				main.disabled = true
				main.text = "IN THE AIR..."
				map.fly())
			map.landed.connect(func() -> void:
				WorldTour.arrive()
				map.refresh()
				_fill_tour_card(side, map), CONNECT_ONE_SHOT)
		else:
			main = UiKit.button("START RACE", click(func() -> void: start_race(WorldTour.make_setup())), 46, true)
	side.add_child(main)
	side.add_child(_standings_table())
	side.add_child(UiKit.button("HOME", click(show_home), 30))
	main.grab_focus()


func _standings_table() -> Control:
	var table: GridContainer = GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override(&"h_separation", 18)
	table.add_theme_constant_override(&"v_separation", -2)
	var rows: Array[Dictionary] = WorldTour.standings()
	for i: int in rows.size():
		var color: Color = UiKit.YELLOW if rows[i]["is_player"] else UiKit.INK
		table.add_child(UiKit.text(str(i + 1), 25, UiKit.DIM))
		var who: Label = UiKit.text(rows[i]["name"], 25, color)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		table.add_child(who)
		table.add_child(UiKit.text("%d PTS" % rows[i]["points"], 25, color))
	return table


func _set_world_visible(shown: bool) -> void:
	if game == null:
		return
	# The map covers everything, so the 3D scene behind it is switched off completely.
	game.visible = shown
	game.process_mode = Node.PROCESS_MODE_PAUSABLE if shown else Node.PROCESS_MODE_DISABLED
	get_viewport().disable_3d = not shown


# --- Races ----------------------------------------------------------------------------------------

func start_quick() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.track_file = "res://data/tracks/%s.json" % TRACKS[_quick_track]["id"]
	setup.rivals = RaceSetup.load_pack()
	setup.skill = SKILLS[_quick_skill]["skill"]
	setup.rival_level = SKILLS[_quick_skill]["level"]
	setup.pay_scale = SKILLS[_quick_skill]["pay"]
	setup.title = "QUICK RACE"
	start_race(setup)


func start_tutorial() -> void:
	var setup: RaceSetup = RaceSetup.new()
	setup.mode = RaceSetup.Mode.TUTORIAL
	setup.track_file = HOME_TRACK
	setup.laps = 99
	setup.title = "DRIVING SCHOOL"
	start_race(setup)


func start_race(setup: RaceSetup) -> void:
	if _loading:
		return
	await load_game(setup)
	begin()


## head_start: seconds since the server started an online race.
func begin(head_start: float = 0.0) -> void:
	close_page()
	get_tree().paused = false
	_in_race = true
	_clear_overlays()
	_touch_controls = TouchControls.new()
	_touch_controls.pause_pressed.connect(show_pause)
	_layer.add_child(_touch_controls)
	game.begin_race(head_start)
	_apply_touch()
	if game.setup.mode == RaceSetup.Mode.TUTORIAL:
		_coach = TutorialCoach.new()
		_coach.game = game
		_coach.touch = touch
		_coach.process_mode = Node.PROCESS_MODE_PAUSABLE
		_layer.add_child(_coach)
		_coach.completed.connect(_on_tutorial_completed)


func _clear_overlays() -> void:
	for overlay: Node in [_touch_controls, _coach]:
		if overlay != null:
			overlay.queue_free()
	_touch_controls = null
	_coach = null


func _apply_touch() -> void:
	if game != null:
		game.hud.touch_layout = touch and not game.setup.is_split()
	if _touch_controls != null:
		_touch_controls.visible = touch and _in_race and _screen == null and not game.setup.is_split()


## Replaces the current race with a new one behind a loading screen.
func load_game(setup: RaceSetup) -> void:
	_loading = true
	_in_race = false
	get_tree().paused = false
	get_viewport().disable_3d = false
	_clear_overlays()
	var page: Control = UiKit.page()
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.08, 0.062, 0.05)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(back)
	var column: VBoxContainer = left_page("", 900.0)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	column.offset_left = 110
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	var data: Dictionary = TrackBuilder.load_track(setup.track_file)
	column.add_child(UiKit.title(str(data["name"]).to_upper() if setup.title != "" else "PROJECT OVERIDE", 110))
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(620, 16)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override(&"background", UiKit.plate(Color(1, 1, 1, 0.12), 0.0))
	bar.add_theme_stylebox_override(&"fill", UiKit.plate(UiKit.ORANGE, 0.0))
	column.add_child(bar)
	var status: Label = UiKit.text("", 28, UiKit.INK)
	column.add_child(status)
	page.add_child(column)
	open_page(page)
	await get_tree().process_frame
	await get_tree().process_frame
	if game != null:
		game.queue_free()
		_show_car = null
		await game.tree_exited
	if not setup.is_split():
		var me: RaceSetup.Driver = setup.drivers[0]
		me.body = Progress.body
		me.paint = Progress.paint
		if setup.mode != RaceSetup.Mode.ONLINE and setup.mode != RaceSetup.Mode.TUTORIAL:
			me.levels = Progress.upgrades
	game = (load(RACE_SCENE) as PackedScene).instantiate() as RaceGame
	game.setup = setup
	game.embedded = true
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.loading_progress.connect(func(words: String, fraction: float) -> void:
		status.text = words
		bar.value = fraction)
	game.finished.connect(_on_race_finished)
	add_child(game)
	while not game.is_ready:
		await get_tree().process_frame
	_loading = false


func is_loading() -> bool:
	return _loading


## Holds the loading screen until everybody in the room is ready.
func show_waiting(words: String) -> void:
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.7))
	var column: VBoxContainer = left_page("", 900.0)
	column.add_child(UiKit.title(track_title(game.setup.track_file.get_file().get_basename()), 90))
	column.add_child(UiKit.text(words, 32, UiKit.YELLOW))
	page.add_child(column)
	open_page(page, online.leave)


func _on_race_finished(classification: Array[Dictionary]) -> void:
	var setup: RaceSetup = game.setup
	if setup.mode == RaceSetup.Mode.STUNT:
		_leave_track()
		_stunts.show_result(game.seats[0].judge, setup.stunt)
		return
	var is_record: bool = false
	# In split screen it may be somebody else's lap.
	if game.racer.best_lap > 0.0 and not setup.is_split():
		is_record = Progress.offer_lap(setup.track_file.get_file().get_basename(), game.racer.best_lap)
	var qualified: bool = false
	if setup.mode == RaceSetup.Mode.CAREER:
		qualified = WorldTour.record(classification)
	var best: RacerProgress = game.racer
	for seat: Seat in game.seats:
		if seat.racer.place < best.place:
			best = seat.racer
	var payout: Array[Dictionary] = Economy.race_payout(best.place, best.finished, setup.mode == RaceSetup.Mode.CAREER, setup.pay_scale, game.seats[0].stunts_landed, is_record)
	Economy.pay(Economy.total(payout))
	Progress.save()
	_leave_track()
	if setup.mode == RaceSetup.Mode.ONLINE:
		online.show_result(payout)
	else:
		show_results(classification, qualified, payout)


func _leave_track() -> void:
	_in_race = false
	_apply_touch()
	game.show_huds(false)


func _on_tutorial_completed() -> void:
	Progress.tutorial_done = true
	Progress.save()
	_in_race = false
	_apply_touch()
	_clear_overlays()
	game.vehicle.input_provider = game.autopilot()
	game.show_huds(false)
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade())
	var column: VBoxContainer = left_page("LICENCE EARNED")
	column.add_child(UiKit.text("You can drive, drift, boost, cool and jump. That is the whole job.", 32, UiKit.INK, 700.0))
	var go: Button = UiKit.button("WORLD TOUR", click(show_tour), 50, true)
	column.add_child(go)
	column.add_child(UiKit.button("HOME", click(show_home), 38))
	page.add_child(column)
	open_page(page, show_home)
	go.grab_focus()


func show_pause() -> void:
	if not _in_race or _loading:
		return
	var is_online: bool = online.is_racing()
	# Other people keep racing, so an online car just rolls to a stop.
	get_tree().paused = not is_online
	if is_online:
		game.vehicle.input_provider = null
	game.show_huds(false)
	if _coach != null:
		_coach.visible = false
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.9))
	var column: VBoxContainer = left_page("MENU" if is_online else "PAUSED")
	var resume: Callable = func() -> void:
		close_page()
		get_tree().paused = false
		game.show_huds(true)
		if is_online and not game.racer.finished:
			game.vehicle.input_provider = game.seats[0].input
		if _coach != null:
			_coach.visible = true
		_apply_touch()
	var first: Button = UiKit.button("RESUME", click(resume), 50, true)
	column.add_child(first)
	if not is_online:
		column.add_child(UiKit.button("RESTART", click(begin), 42))
	column.add_child(UiKit.button("FULL SCREEN", click(_toggle_fullscreen), 34))
	var exits: Dictionary[RaceSetup.Mode, Callable] = {
		RaceSetup.Mode.CAREER: show_tour, RaceSetup.Mode.STUNT: _stunts.open, RaceSetup.Mode.SPLIT: _split.open, RaceSetup.Mode.ONLINE: online.leave}
	var away: Callable = func() -> void:
		_in_race = false
		get_tree().paused = false
		(exits.get(game.setup.mode, show_home) as Callable).call()
	column.add_child(UiKit.button("LEAVE THE RACE" if is_online else "QUIT TO MENU", click(away), 42))
	page.add_child(column)
	open_page(page, resume)
	_apply_touch()
	first.grab_focus()


func show_results(classification: Array[Dictionary], qualified: bool, payout: Array[Dictionary] = []) -> void:
	_leave_track()
	var is_career: bool = game.setup.mode == RaceSetup.Mode.CAREER
	var is_split: bool = game.setup.is_split()
	var place: int = game.racer.place
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = left_page("", 860.0)
	if is_split:
		var winner: RacerProgress = game.seats[0].racer if game.seats[0].racer.place < game.seats[1].racer.place else game.seats[1].racer
		column.add_child(UiKit.title("%s WINS" % winner.display_name, 110, UiKit.YELLOW))
	else:
		column.add_child(UiKit.title("%s PLACE" % Hud.ordinal(place), 110, UiKit.YELLOW if place == 1 else UiKit.INK))
	column.add_child(results_table(classification, qualified))
	column.add_child(payout_line(payout))
	var buttons: HBoxContainer = UiKit.row(30)
	var first: Button
	if is_career:
		if qualified:
			column.add_child(UiKit.text("Tour complete." if WorldTour.is_done() else "Through to the next event.", 32, UiKit.GREEN))
			first = UiKit.button("CONTINUE", click(show_tour), 48, true)
			buttons.add_child(first)
		else:
			column.add_child(UiKit.text("You need a top %d to fly on. Have another go." % WorldTour.qualify_place(), 32, UiKit.INK))
			first = UiKit.button("RACE AGAIN", click(begin), 48, true)
			buttons.add_child(first)
			buttons.add_child(UiKit.button("WORLD TOUR", click(show_tour), 38))
	else:
		first = UiKit.button("RACE AGAIN", click(begin), 48, true)
		buttons.add_child(first)
		buttons.add_child(UiKit.button("CHANGE" if is_split else "OTHER TRACK", click(_split.open if is_split else show_quick), 38))
		buttons.add_child(UiKit.button("HOME", click(show_home), 38))
	column.add_child(buttons)
	page.add_child(column)
	page.add_child(wallet())
	open_page(page, show_tour if is_career else show_home)
	first.grab_focus()


func results_table(classification: Array[Dictionary], qualified: bool) -> Control:
	var is_career: bool = game.setup.mode == RaceSetup.Mode.CAREER
	var by_score: bool = game.setup.is_stunt()
	var table: GridContainer = GridContainer.new()
	table.columns = 5 if is_career else 4
	table.add_theme_constant_override(&"h_separation", 34)
	table.add_theme_constant_override(&"v_separation", 2)
	for row: Dictionary in classification:
		var color: Color = UiKit.YELLOW if row["is_player"] else UiKit.INK
		table.add_child(UiKit.text(str(row["place"]), 34, UiKit.DIM))
		var who: Label = UiKit.text(row["name"], 34, color)
		who.custom_minimum_size.x = 260
		table.add_child(who)
		var result: String = "%d PTS" % row["score"] if by_score else Hud.format_time(row["time"])
		if online.is_waiting() and not row["finished"]:
			result = "STILL RACING"
		table.add_child(UiKit.text(result, 34, color))
		table.add_child(UiKit.text("LAP %s" % Hud.format_time(row["best_lap"]) if row["best_lap"] > 0.0 else "", 28))
		if is_career:
			table.add_child(UiKit.text("+%d" % WorldTour.points_for(row["place"]) if qualified else "", 34, UiKit.ORANGE))
	return table


## "+1,500 CR" and what it was for.
func payout_line(payout: Array[Dictionary]) -> Control:
	var line: HBoxContainer = UiKit.row(24)
	var total: int = Economy.total(payout)
	if total <= 0:
		return line
	play_cash()
	line.add_child(UiKit.title("+%s" % Economy.format(total), 46, UiKit.YELLOW))
	var parts: PackedStringArray = PackedStringArray()
	for row: Dictionary in payout:
		parts.append("%s %d" % [row["label"], row["amount"]])
	var detail: Label = UiKit.text("   ".join(parts), 24)
	detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(detail)
	return line


## Money in the top right corner.
func wallet() -> Control:
	var label: Label = UiKit.title(Economy.format(Progress.credits), 44, UiKit.YELLOW)
	var box: PanelContainer = UiKit.panel(label, UiKit.PLATE, 14.0)
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -56
	box.offset_top = 40
	return box


func play_cash() -> void:
	_cash.play()


static func track_title(id: String) -> String:
	return str(TrackBuilder.load_track("res://data/tracks/%s.json" % id)["name"]).to_upper()


# --- Showcase -------------------------------------------------------------------------------------

## Puts the world back on screen with the player's car parked in front of the camera.
func ensure_showcase() -> void:
	_set_world_visible(true)
	_clear_overlays()
	if game.camera.showcase and _show_car != null:
		if _show_car.config.body != Progress.body or not _show_car.config.paint_color.is_equal_approx(Progress.paint):
			refresh_show_car()
		return
	game.place_grid()
	game.showcase()
	refresh_show_car()


func refresh_show_car() -> void:
	if game == null:
		return
	if _show_car != null:
		_show_car.queue_free()
	_show_car = game.make_show_car(Progress.body, Progress.paint)
