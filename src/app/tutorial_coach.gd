class_name TutorialCoach
extends Control
## Driving school: one skill at a time, each ticked off by actually doing it.

signal completed

const PRAISE: PackedStringArray = ["NICE", "GOT IT", "THAT'S IT", "CLEAN", "LOVELY"]

var game: RaceGame
var touch: bool = false

var _step: int = 0
var _amount: float = 0.0
var _praise: float = 0.0
var _steps: Array[Dictionary] = []
var _headline: Label
var _detail: Label
var _bar: ProgressBar
var _count: Label
var _peak_heat: float = 0.0
var _gates: int = 0


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steps = [
		{"title": "HIT THE GAS", "keys": "Hold W or the up arrow. Reach 60 km/h.", "touch": "Hold GAS. Reach 60 km/h.", "check": _check_speed},
		{"title": "FOLLOW THE ARROW", "keys": "Steer with A and D. The orange arrow shows which way the road goes. Drive through the next gate.", "touch": "Slide your left thumb to steer. The orange arrow shows which way the road goes. Drive through the next gate.", "check": _check_gate},
		{"title": "KICK IT SIDEWAYS", "keys": "Turn in and tap SPACE, then steer into the slide. Hold a drift for a second.", "touch": "Turn in and tap DRIFT, then steer into the slide. Hold a drift for a second.", "check": _check_drift},
		{"title": "BOOST", "keys": "Hold SHIFT with the gas. Boost is endless, but the engine heats up. Fill the bar to 60%.", "touch": "Hold BOOST. It is endless, but the engine heats up. Fill the bar to 60%.", "check": _check_boost},
		{"title": "COOL IT DOWN", "keys": "At 100% the engine blows. Lift off, or drive through water to cool fast. Get below 35%.", "touch": "At 100% the engine blows. Let go of BOOST, or drive through water to cool fast. Get below 35%.", "check": _check_cool},
		{"title": "CATCH SOME AIR", "keys": "Take a jump or a crest with speed. In the air W and S tilt the car. Land it on its wheels.", "touch": "Take a jump or a crest with speed. In the air, push the stick up or down to tilt. Land it on its wheels.", "check": _check_air},
		{"title": "BRING IT HOME", "keys": "Cross the start line to finish. R puts you back on the road if you get stuck.", "touch": "Cross the start line to finish. RESET puts you back on the road if you get stuck.", "check": _check_finish},
	]
	var words: VBoxContainer = UiKit.column(2)
	_count = UiKit.text("", 22, UiKit.ORANGE)
	_headline = UiKit.title("", 54)
	_detail = UiKit.text("", 28, UiKit.INK, 620.0)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(620, 12)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override(&"background", UiKit.plate(Color(1, 1, 1, 0.14), 0.0))
	_bar.add_theme_stylebox_override(&"fill", UiKit.plate(UiKit.ORANGE, 0.0))
	for part: Control in [_count, _headline, _detail, _bar]:
		words.add_child(part)
	var plate: PanelContainer = UiKit.panel(words, Color(0.05, 0.04, 0.035, 0.72), 20.0)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	plate.position = Vector2(44, 170)
	game.race.gate_passed.connect(func(who: RacerProgress, _index: int) -> void:
		if who == game.racer:
			_gates += 1)
	game.vehicle.landed.connect(func(report: LandingReport) -> void:
		if _step < _steps.size() and _steps[_step]["check"] == _check_air and report.air_time > 0.45 and not game.vehicle.is_wrecked():
			_amount = 1.0)
	_show()


func _show() -> void:
	var step: Dictionary = _steps[_step]
	_amount = 0.0
	_peak_heat = 0.0
	_gates = 0
	_count.text = "DRIVING SCHOOL  %d/%d" % [_step + 1, _steps.size()]
	_headline.text = step["title"]
	_headline.add_theme_color_override(&"font_color", UiKit.INK)
	_detail.text = step["touch" if touch else "keys"]


func _process(delta: float) -> void:
	if game.race.state != RaceManager.State.RACING or _step >= _steps.size():
		return
	if _praise > 0.0:
		_praise -= delta
		if _praise <= 0.0:
			_step += 1
			if _step >= _steps.size():
				completed.emit()
			else:
				_show()
		return
	(_steps[_step]["check"] as Callable).call(delta)
	_bar.value = _amount
	if _amount >= 1.0:
		_praise = 1.1
		_headline.text = PRAISE[_step % PRAISE.size()]
		_headline.add_theme_color_override(&"font_color", UiKit.GREEN)


func _check_speed(_delta: float) -> void:
	_amount = clampf(game.vehicle.linear_velocity.length() * 3.6 / 60.0, 0.0, 1.0)


func _check_gate(_delta: float) -> void:
	_amount = 1.0 if _gates > 0 else 0.0


func _check_drift(delta: float) -> void:
	if game.vehicle.steering.is_drifting:
		_amount = minf(_amount + delta, 1.0)


func _check_boost(_delta: float) -> void:
	_amount = clampf(game.vehicle.heat_system.heat / 0.6, 0.0, 1.0)


func _check_cool(_delta: float) -> void:
	var heat: float = game.vehicle.heat_system.heat
	_peak_heat = maxf(_peak_heat, heat)
	_amount = clampf(1.0 - (heat - 0.35) / maxf(_peak_heat - 0.35, 0.05), 0.0, 1.0)


func _check_air(_delta: float) -> void:
	if _amount < 1.0:
		_amount = 0.5 if game.vehicle.is_airborne() else 0.0


func _check_finish(_delta: float) -> void:
	var race: RaceManager = game.race
	_amount = 1.0 if _gates > 0 and game.racer.next_gate == 1 else clampf(1.0 - race.distance_to_gate(game.racer) / 300.0, 0.0, 0.95)
