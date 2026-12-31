class_name OnlineHub
extends Node
## Online play from the menus: open or join a room, pick the race, load it together, show results.

const LETTERS: String = "BCDFGHJKLMNPQRSTVWXZ"
const CODE_LENGTH: int = 4

var app: App
var client: NetClient
## The last description the server sent.
var room: Dictionary = {}
var my_slot: int = -1

var _net: NetRace
var _name: String = ""
var _code: String = ""
var _in_lobby: bool = false
var _racing: bool = false
var _is_over: bool = false
var _go_at: int = -1
var _table: Control
var _wait_label: Label
var _wait_until: int = 0
var _status: Label


func _ready() -> void:
	client = NetClient.new()
	add_child(client)
	client.opened.connect(_say_hello)
	client.message.connect(_on_message)
	client.closed.connect(_on_closed)


## Opened from an invite link: straight into the room.
func check_invite() -> bool:
	if not OS.has_feature("web"):
		return false
	var page: JavaScriptObject = JavaScriptBridge.get_interface("overideOnline")
	var code: String = str(page.invite()) if page != null else ""
	if code.length() != CODE_LENGTH:
		return false
	connect_to(code)
	return true


func is_racing() -> bool:
	return _racing


## Whether results can still change because others are out on the track.
func is_waiting() -> bool:
	return _racing and not _is_over and client.is_open()


# --- Pages ----------------------------------------------------------------------------------------

func open() -> void:
	app.ensure_showcase()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = app.left_page("PLAY ONLINE", 760.0)
	column.add_child(UiKit.text("Up to six drivers. Bots fill the empty seats.", 30, UiKit.INK, 740.0))
	var first: Button = UiKit.button("MAKE A ROOM", app.click(connect_to.bind("new")), 52, true)
	column.add_child(first)
	column.add_child(UiKit.text("You get a code to send to your friends.", 24))
	column.add_child(UiKit.button("JOIN WITH A CODE", app.click(show_join), 46))
	column.add_child(UiKit.button("QUICK MATCH", app.click(connect_to.bind("quick")), 46))
	column.add_child(UiKit.text("Race whoever is around. Names are made up and there is no chat.", 24))
	column.add_child(UiKit.button("BACK", app.click(app.show_home), 38))
	page.add_child(column)
	app.open_page(page, app.show_home)
	first.grab_focus()


## Letter pad: works with thumbs, a gamepad or by just typing.
func show_join() -> void:
	_code = ""
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = app.left_page("ROOM CODE", 760.0)
	var shown: Label = UiKit.title("_ _ _ _", 110, UiKit.YELLOW)
	column.add_child(shown)
	var press: Callable = func(letter: String) -> void:
		_code = _code.left(-1) if letter == "" else (_code + letter).left(CODE_LENGTH)
		var cells: PackedStringArray = PackedStringArray()
		for i: int in CODE_LENGTH:
			cells.append(_code[i] if i < _code.length() else "_")
		shown.text = " ".join(cells)
		if _code.length() == CODE_LENGTH:
			connect_to(_code)
	var pad: LetterPad = LetterPad.new()
	pad.pressed.connect(press)
	pad.app = app
	column.add_child(pad)
	column.add_child(UiKit.button("BACK", app.click(open), 38))
	page.add_child(column)
	app.open_page(page, open)
	pad.focus_first()


func connect_to(code: String) -> void:
	_leave_race()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = app.left_page("PLAY ONLINE", 760.0)
	column.add_child(UiKit.text("Connecting...", 34, UiKit.INK))
	var back: Button = UiKit.button("CANCEL", app.click(leave), 38)
	column.add_child(back)
	page.add_child(column)
	app.open_page(page, leave)
	back.grab_focus()
	room = {}
	_in_lobby = true
	client.open("/api/room/" + code)


func leave() -> void:
	_in_lobby = false
	client.close()
	_leave_race()
	open()


func _show_problem(reason: String) -> void:
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = app.left_page("PLAY ONLINE", 760.0)
	column.add_child(UiKit.text(reason, 34, UiKit.INK, 740.0))
	var back: Button = UiKit.button("OK", app.click(open), 46, true)
	column.add_child(back)
	page.add_child(column)
	app.open_page(page, open)
	back.grab_focus()


func is_host() -> bool:
	return int(room.get("host", -1)) == my_slot


func show_lobby() -> void:
	_in_lobby = true
	_leave_race()
	app.ensure_showcase()
	var settings: Dictionary = room["settings"]
	var is_open: bool = room["open"]
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.95))
	page.add_child(UiKit.shade(0.6))
	var column: VBoxContainer = app.left_page("", 1400.0)
	var heading: HBoxContainer = UiKit.row(40)
	heading.add_child(UiKit.title("QUICK MATCH" if is_open else "ROOM %s" % room["code"], 88, UiKit.INK if is_open else UiKit.YELLOW))
	if not is_open:
		var invite: Button = UiKit.button("COPY INVITE LINK", Callable(), 30)
		invite.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		invite.pressed.connect(app.click(func() -> void: invite.text = _share()))
		invite.visible = OS.has_feature("web")
		heading.add_child(invite)
	column.add_child(heading)
	var body: HBoxContainer = UiKit.row(60)
	var players: VBoxContainer = UiKit.column(4)
	players.custom_minimum_size.x = 460
	players.add_child(UiKit.text("DRIVERS", 26, UiKit.ORANGE))
	for player: Dictionary in room["players"]:
		players.add_child(_player_line(player))
	body.add_child(players)
	var choices: VBoxContainer = UiKit.column(10)
	if is_host() and not is_open and room["phase"] == "lobby":
		_fill_choices(choices, settings)
	else:
		_fill_summary(choices, settings)
	body.add_child(UiKit.panel(choices))
	column.add_child(body)
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 14
	players.add_child(gap)
	_wait_label = UiKit.text("", 30, UiKit.YELLOW, 460.0)
	players.add_child(_wait_label)
	_wait_until = Time.get_ticks_msec() + int(room.get("wait", 0)) if float(room.get("wait", 0)) > 0.0 else 0
	var buttons: HBoxContainer = UiKit.row(30)
	var first: Button = null
	if room["phase"] != "lobby":
		_wait_label.text = "A race is running. You are in the next one."
	elif is_host():
		first = UiKit.button("START" if not is_open or (room["players"] as Array).size() > 1 else "RACE THE BOTS", app.click(func() -> void: client.send({"t": "start"})), 48, true)
		buttons.add_child(first)
	else:
		_wait_label.text = "Waiting for %s to start." % _name_of(int(room["host"]))
	var away: Button = UiKit.button("LEAVE", app.click(leave), 38)
	buttons.add_child(away)
	players.add_child(buttons)
	page.add_child(column)
	app.open_page(page, leave)
	(first if first != null else away).grab_focus()


func _player_line(player: Dictionary) -> Control:
	var line: HBoxContainer = UiKit.row(14)
	var chip: ColorRect = ColorRect.new()
	chip.color = Color.from_string(str(player["paint"]), UiKit.ORANGE)
	chip.custom_minimum_size = Vector2(12, 34)
	line.add_child(chip)
	line.add_child(UiKit.text(str(player["name"]), 34, UiKit.YELLOW if int(player["slot"]) == my_slot else UiKit.INK))
	if int(player["slot"]) == int(room["host"]):
		line.add_child(UiKit.text("HOST", 22, UiKit.ORANGE))
	if player["racing"]:
		line.add_child(UiKit.text("RACING", 22, UiKit.DIM))
	return line


func _name_of(slot: int) -> String:
	for player: Dictionary in room["players"]:
		if int(player["slot"]) == slot:
			return player["name"]
	return "the host"


func _fill_choices(column: VBoxContainer, settings: Dictionary) -> void:
	var is_stunt: bool = settings["kind"] == "stunt"
	var send: Callable = func(changes: Dictionary) -> void:
		client.send({"t": "settings"}.merged(settings).merged(changes, true))
	column.add_child(_options("EVENT", [["RACE", "race"], ["STUNT BATTLE", "stunt"]], settings["kind"], func(kind: String) -> void: send.call({"kind": kind})))
	column.add_child(UiKit.text("TRACK", 26, UiKit.ORANGE))
	var tracks: GridContainer = GridContainer.new()
	tracks.columns = 2
	tracks.add_theme_constant_override(&"h_separation", 20)
	tracks.add_theme_constant_override(&"v_separation", 6)
	var group: ButtonGroup = ButtonGroup.new()
	for id: String in _track_ids(is_stunt):
		var pick: Button = UiKit.choice(App.track_title(id), group, settings["track"] == id, app.click(func() -> void: send.call({"track": id})), 26)
		pick.custom_minimum_size.x = 330
		tracks.add_child(pick)
	column.add_child(tracks)
	if not is_stunt:
		var row: HBoxContainer = UiKit.row(50)
		row.add_child(_options("LAPS", [["1", 1], ["2", 2], ["3", 3], ["5", 5]], int(settings["laps"]), func(laps: int) -> void: send.call({"laps": laps})))
		row.add_child(_options("BOTS", [["ON", true], ["OFF", false]], settings["bots"], func(on: bool) -> void: send.call({"bots": on})))
		column.add_child(row)
	column.add_child(_options("CARS", [["ALL EQUAL", false], ["WITH UPGRADES", true]], settings["tuned"], func(on: bool) -> void: send.call({"tuned": on})))


static func _track_ids(is_stunt: bool) -> Array[String]:
	var ids: Array[String] = []
	for row: Dictionary in (StuntEvents.all() if is_stunt else App.TRACKS):
		ids.append(row["track"] if is_stunt else row["id"])
	return ids


func _options(heading: String, rows: Array, chosen: Variant, action: Callable) -> Control:
	var box: VBoxContainer = UiKit.column(4)
	box.add_child(UiKit.text(heading, 26, UiKit.ORANGE))
	var row: HBoxContainer = UiKit.row(16)
	var group: ButtonGroup = ButtonGroup.new()
	for option: Array in rows:
		row.add_child(UiKit.choice(option[0], group, option[1] == chosen, app.click(action.bind(option[1])), 28))
	box.add_child(row)
	return box


func _fill_summary(column: VBoxContainer, settings: Dictionary) -> void:
	column.add_child(UiKit.text("NEXT UP", 26, UiKit.ORANGE))
	column.add_child(UiKit.title(App.track_title(settings["track"]), 56))
	var card: TrackCard = TrackCard.new()
	card.custom_minimum_size = Vector2(420, 260)
	card.show_track(settings["track"])
	column.add_child(card)
	var details: PackedStringArray = PackedStringArray()
	if settings["kind"] == "stunt":
		details.append("STUNT BATTLE")
	else:
		details.append("%d LAP%s" % [int(settings["laps"]), "" if int(settings["laps"]) == 1 else "S"])
		details.append("WITH BOTS" if settings["bots"] else "NO BOTS")
	details.append("UPGRADES ON" if settings["tuned"] else "EQUAL CARS")
	column.add_child(UiKit.text("    ".join(details), 28, UiKit.INK))


func _share() -> String:
	var page: JavaScriptObject = JavaScriptBridge.get_interface("overideOnline")
	var outcome: String = str(page.share(str(room["code"]))) if page != null else "unavailable"
	return {"copied": "LINK COPIED", "shared": "SEND IT TO A FRIEND"}.get(outcome, "SHARE THE CODE %s" % room["code"])


func _process(_delta: float) -> void:
	if _in_lobby and is_instance_valid(_wait_label) and _wait_until > 0:
		_wait_label.text = "Starting in %d" % maxi(ceili((_wait_until - Time.get_ticks_msec()) / 1000.0), 0)


# --- Messages -------------------------------------------------------------------------------------

func _say_hello() -> void:
	client.send({"t": "hello", "name": app.account.username, "body": str(Progress.body), "paint": Progress.paint.to_html(false), "levels": Progress.upgrades})


func _on_message(data: Dictionary) -> void:
	match str(data.get("t")):
		"welcome":
			my_slot = int(data["you"])
			_name = str(data["name"])
		"room":
			var is_first: bool = room.is_empty()
			room = data
			if _in_lobby and (is_first or not app.is_loading()):
				show_lobby()
		"load":
			_load_race(data)
		"go":
			_go_at = Time.get_ticks_msec() - int(client.half_trip * 1000.0)
			_try_start()
		"over":
			_is_over = true
			_refresh_table()
			if _racing and not app.game.racer.finished:
				app.game.stop_race()


func _on_closed(reason: String) -> void:
	if _racing:
		if app.game != null and app.game.is_ready:
			app.game.hud.announce("CONNECTION LOST", "FINISH THE RACE ALONE", UiKit.RED, 3.0)
			if _go_at < 0:
				_go_at = Time.get_ticks_msec()
				_try_start()
		_refresh_table()
	elif _in_lobby:
		_in_lobby = false
		_show_problem(reason)


func _load_race(data: Dictionary) -> void:
	_leave_race()
	_in_lobby = false
	_racing = true
	_is_over = false
	_go_at = -1
	var settings: Dictionary = data["settings"]
	_net = NetRace.new()
	_net.client = client
	_net.my_slot = my_slot
	_net.host_slot = int(data["host"])
	_net.entries = read_grid(data["grid"])
	add_child(_net)
	_net.roster_changed.connect(_refresh_table)
	await app.load_game(make_setup(settings, _net, _name))
	if not _racing or app.game.setup.net != _net:
		return
	app.show_waiting("WAITING FOR THE OTHERS...")
	client.send({"t": "ready"})
	_try_start()


## Trusts nothing in the list beyond its shape.
static func read_grid(rows: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var bodies: Array[StringName] = CustomModel.all_bodies()
	for row: Dictionary in rows:
		var body: StringName = StringName(str(row.get("body", "buggy")))
		entries.append({
			"id": int(row["id"]), "bot": row.get("bot") == true, "name": str(row.get("name", "")).left(16),
			# Somebody may drive a custom model this copy of the game does not have yet.
			"body": body if bodies.has(body) else &"buggy",
			"paint": Color.from_string(str(row.get("paint", "")), UiKit.ORANGE), "levels": Upgrades.clean(row.get("levels"))})
	return entries


static func make_setup(settings: Dictionary, net: NetRace, called: String) -> RaceSetup:
	var setup: RaceSetup = RaceSetup.new()
	if settings["kind"] == "stunt":
		for i: int in StuntEvents.all().size():
			if StuntEvents.all()[i]["track"] == settings["track"]:
				setup = StuntEvents.make_setup(i)
	else:
		setup.track_file = "res://data/tracks/%s.json" % settings["track"]
		setup.laps = int(settings["laps"])
		setup.skill = 0.97
	setup.mode = RaceSetup.Mode.ONLINE
	setup.title = "ONLINE"
	setup.net = net
	setup.rival_level = 2 if settings["tuned"] else 0
	setup.drivers[0].name = called
	setup.drivers[0].levels = Progress.upgrades if settings["tuned"] else {}
	return setup


func _try_start() -> void:
	if _go_at < 0 or not _racing or app.is_loading() or app.game.setup.net != _net:
		return
	app.begin(clampf((Time.get_ticks_msec() - _go_at) / 1000.0, 0.0, 2.9))


func _leave_race() -> void:
	_racing = false
	_table = null
	if _net != null:
		_net.queue_free()
		_net = null


# --- Results --------------------------------------------------------------------------------------

func show_result(payout: Array[Dictionary]) -> void:
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = app.left_page("", 900.0)
	column.add_child(UiKit.title("%s PLACE" % Hud.ordinal(app.game.racer.place) if app.game.racer.finished else "TIME UP", 110, UiKit.YELLOW if app.game.racer.place == 1 else UiKit.INK))
	_table = MarginContainer.new()
	column.add_child(_table)
	_refresh_table()
	column.add_child(app.payout_line(payout))
	var buttons: HBoxContainer = UiKit.row(30)
	var first: Button
	if client.is_open():
		first = UiKit.button("BACK TO THE ROOM", app.click(show_lobby), 48, true)
		buttons.add_child(first)
	var away: Button = UiKit.button("LEAVE", app.click(leave), 38)
	buttons.add_child(away)
	column.add_child(buttons)
	page.add_child(column)
	page.add_child(app.wallet())
	app.open_page(page, show_lobby if client.is_open() else leave)
	(first if first != null else away).grab_focus()


## Others keep finishing while the table is on screen.
func _refresh_table() -> void:
	if not is_instance_valid(_table) or app.game == null:
		return
	for old: Node in _table.get_children():
		old.queue_free()
	_table.add_child(app.results_table(app.game.race.classification(), true))


class LetterPad:
	extends GridContainer
	signal pressed(letter: String)
	var app: App


	func _ready() -> void:
		columns = 7
		add_theme_constant_override(&"h_separation", 14)
		add_theme_constant_override(&"v_separation", 10)
		for letter: String in LETTERS:
			_add_key(letter, letter)
		_add_key("<", "")


	func _add_key(label: String, letter: String) -> void:
		var key: Button = UiKit.button(label, app.click(func() -> void: pressed.emit(letter)), 44)
		key.custom_minimum_size = Vector2(88, 68)
		key.alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(key)


	func focus_first() -> void:
		(get_child(0) as Button).grab_focus()


	func _unhandled_key_input(event: InputEvent) -> void:
		var key: InputEventKey = event as InputEventKey
		if key == null or not key.pressed or key.echo:
			return
		var letter: String = char(key.unicode).to_upper() if key.unicode > 0 else ""
		if key.keycode == KEY_BACKSPACE:
			pressed.emit("")
		elif letter != "" and LETTERS.contains(letter):
			pressed.emit(letter)
		else:
			return
		get_viewport().set_input_as_handled()
