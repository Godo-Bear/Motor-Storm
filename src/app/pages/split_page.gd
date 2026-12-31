class_name SplitPage
extends RefCounted
## Sets up a game for two people on this device.

var _app: App
var _is_stunt: bool = false
var _with_rivals: bool = true
var _bodies: Array[StringName] = [&"buggy", &"rally"]
var _paints: Array[Color] = [App.PAINTS[0], App.PAINTS[1]]
var _controls: Array[StringName] = []
var _track: int = 0


func _init(app: App) -> void:
	_app = app


func open() -> void:
	_app.ensure_showcase()
	if _controls.is_empty():
		_bodies[0] = Progress.body
		_paints[0] = Progress.paint
		if _paints[1].is_equal_approx(_paints[0]):
			_paints[1] = App.PAINTS[3]
		_controls = default_controls(Input.get_connected_joypads())
	for i: int in 2:
		# A gamepad may have been unplugged since.
		if not PlayerInput.schemes().has(_controls[i]):
			_controls = default_controls(Input.get_connected_joypads())
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.95))
	page.add_child(UiKit.shade(0.6))
	var column: VBoxContainer = _app.left_page("SPLIT SCREEN", 1400.0)
	var modes: HBoxContainer = UiKit.row(24)
	var mode_group: ButtonGroup = ButtonGroup.new()
	for stunt: bool in [false, true]:
		modes.add_child(UiKit.choice("STUNT BATTLE" if stunt else "RACE", mode_group, _is_stunt == stunt, _app.click(func() -> void:
			_is_stunt = stunt
			_track = 0
			open()), 32))
	if not _is_stunt:
		var rival_group: ButtonGroup = ButtonGroup.new()
		for on: bool in [true, false]:
			modes.add_child(UiKit.choice("WITH RIVALS" if on else "JUST US TWO", rival_group, _with_rivals == on, _app.click(func() -> void: _with_rivals = on), 32))
	column.add_child(modes)
	var tracks: GridContainer = GridContainer.new()
	tracks.columns = 4
	tracks.add_theme_constant_override(&"h_separation", 20)
	tracks.add_theme_constant_override(&"v_separation", 10)
	var track_group: ButtonGroup = ButtonGroup.new()
	for i: int in _ids().size():
		tracks.add_child(UiKit.choice(App.track_title(_ids()[i]), track_group, i == _track, _app.click(func() -> void: _track = i), 26))
	column.add_child(tracks)
	var pair: HBoxContainer = UiKit.row(40)
	for i: int in 2:
		pair.add_child(UiKit.panel(_player_card(i)))
	column.add_child(pair)
	var buttons: HBoxContainer = UiKit.row(30)
	var go: Button = UiKit.button("START", _app.click(func() -> void: _app.start_race(make_setup())), 48, true)
	buttons.add_child(go)
	buttons.add_child(UiKit.button("BACK", _app.click(_app.show_home), 38))
	column.add_child(buttons)
	page.add_child(column)
	_app.open_page(page, _app.show_home)
	go.grab_focus()


## Gamepads go to player two first, so one pad and the keyboard is enough.
static func default_controls(pads: Array[int]) -> Array[StringName]:
	if pads.size() >= 2:
		return [StringName("pad%d" % pads[0]), StringName("pad%d" % pads[1])]
	if pads.size() == 1:
		return [&"wasd", StringName("pad%d" % pads[0])]
	return [&"wasd", &"arrows"]


func _ids() -> Array[String]:
	var ids: Array[String] = []
	for row: Dictionary in (StuntEvents.all() if _is_stunt else App.TRACKS):
		ids.append(row["track"] if _is_stunt else row["id"])
	return ids


func _player_card(index: int) -> Control:
	var card: VBoxContainer = UiKit.column(10)
	card.custom_minimum_size.x = 600
	card.add_child(UiKit.title("PLAYER %d" % (index + 1), 44, UiKit.YELLOW))
	var help: Label = UiKit.text(PlayerInput.scheme_help(_controls[index]), 24)
	card.add_child(_cycler(PlayerInput.scheme_name(_controls[index]), func() -> String:
		var options: Array[StringName] = PlayerInput.schemes()
		var next: StringName = options[(options.find(_controls[index]) + 1) % options.size()]
		if next == _controls[1 - index]:
			next = options[(options.find(next) + 1) % options.size()]
		_controls[index] = next
		help.text = PlayerInput.scheme_help(next)
		return PlayerInput.scheme_name(next)))
	card.add_child(help)
	var about: Label = UiKit.text(GaragePage.body_note(_bodies[index]), 22, UiKit.DIM, 600.0)
	card.add_child(_cycler(GaragePage.body_title(_bodies[index]), func() -> String:
		var bodies: Array[StringName] = CustomModel.all_bodies()
		_bodies[index] = bodies[(bodies.find(_bodies[index]) + 1) % bodies.size()]
		about.text = GaragePage.body_note(_bodies[index])
		return GaragePage.body_title(_bodies[index])))
	card.add_child(about)
	var paints: HBoxContainer = UiKit.row(14)
	var group: ButtonGroup = ButtonGroup.new()
	for color: Color in App.PAINTS.slice(0, 7):
		var pick: Button = UiKit.swatch(color, group, _paints[index].is_equal_approx(color), _app.click(func() -> void: _paints[index] = color))
		pick.custom_minimum_size = Vector2(62, 46)
		paints.add_child(pick)
	card.add_child(paints)
	return card


## A button that steps to the next option each time.
func _cycler(label: String, step: Callable) -> Button:
	var made: Button = UiKit.button(label, Callable(), 32)
	made.pressed.connect(_app.click(func() -> void: made.text = step.call()))
	return made


func make_setup() -> RaceSetup:
	var setup: RaceSetup = RaceSetup.new()
	if _is_stunt:
		setup = StuntEvents.make_setup(_track)
	else:
		setup.track_file = "res://data/tracks/%s.json" % _ids()[_track]
		if _with_rivals:
			setup.rivals = RaceSetup.load_pack(setup.track_file).slice(0, 4)
			setup.skill = 0.95
	setup.mode = RaceSetup.Mode.SPLIT
	setup.title = "SPLIT SCREEN"
	setup.drivers.clear()
	for i: int in 2:
		# Both drive player one's garage, so the race is even.
		setup.drivers.append(RaceSetup.Driver.make("PLAYER %d" % (i + 1), _bodies[i], _paints[i], Progress.upgrades, _controls[i]))
	return setup
