class_name StuntPage
extends RefCounted
## Picks a stunt event and shows the medal afterwards.

var _app: App
var _index: int = 0


func _init(app: App) -> void:
	_app = app


func open() -> void:
	_app.ensure_showcase()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = _app.left_page("STUNTS", 760.0)
	column.add_child(UiKit.text("Score as much as you can before the clock runs out. Different tricks in a row raise the multiplier; a wreck resets it.", 28, UiKit.INK, 740.0))
	var group: ButtonGroup = ButtonGroup.new()
	var note: Label = UiKit.text("", 26, UiKit.INK, 740.0)
	var goals: HBoxContainer = UiKit.row(34)
	var pick: Callable = func(index: int) -> void:
		_index = index
		var event: Dictionary = StuntEvents.all()[index]
		note.text = event["note"]
		for old: Node in goals.get_children():
			old.queue_free()
		for medal: int in [1, 2, 3]:
			goals.add_child(UiKit.text("%s %d" % [StuntEvents.MEDALS[medal], int(event["targets"][medal - 1])], 26, StuntEvents.MEDAL_COLORS[medal]))
	for i: int in StuntEvents.all().size():
		var event: Dictionary = StuntEvents.all()[i]
		var line: HBoxContainer = UiKit.row(26)
		var choose: Button = UiKit.choice(event["title"], group, false, _app.click(pick.bind(i)), 42)
		choose.custom_minimum_size.x = 360
		choose.disabled = not StuntEvents.is_open(i)
		line.add_child(choose)
		var medal: int = Progress.stunt_medal(event["id"])
		var status: String = "%s   BEST %d" % [StuntEvents.MEDALS[medal], Progress.stunt_score(event["id"])]
		if not StuntEvents.is_open(i):
			status = "EARN BRONZE IN %s" % StuntEvents.all()[i - 1]["title"]
		elif Progress.stunt_score(event["id"]) == 0:
			status = "NOT TRIED YET"
		line.add_child(UiKit.text(status, 26, StuntEvents.MEDAL_COLORS[medal] if medal > 0 else UiKit.DIM))
		column.add_child(line)
		if i == _index:
			choose.set_pressed_no_signal(true)
	column.add_child(note)
	column.add_child(goals)
	var buttons: HBoxContainer = UiKit.row(30)
	var go: Button = UiKit.button("START", _app.click(func() -> void: _app.start_race(StuntEvents.make_setup(_index))), 48, true)
	buttons.add_child(go)
	buttons.add_child(UiKit.button("BACK", _app.click(_app.show_home), 38))
	column.add_child(buttons)
	page.add_child(column)
	page.add_child(_app.wallet())
	pick.call(_index)
	_app.open_page(page, _app.show_home)
	go.grab_focus()


## Books the result and shows it.
func show_result(judge: StuntJudge, event: Dictionary) -> void:
	var id: String = event["id"]
	var medal: int = StuntJudge.medal_for(judge.score, event)
	var prize: int = Economy.medal_payout(medal, Progress.stunt_medal(id))
	var is_record: bool = Progress.offer_stunt(id, medal, judge.score)
	Economy.pay(prize)
	Progress.save()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = _app.left_page("", 860.0)
	column.add_child(UiKit.title(StuntEvents.MEDALS[medal], 120, StuntEvents.MEDAL_COLORS[medal] if medal > 0 else UiKit.INK))
	column.add_child(UiKit.title("%d POINTS" % judge.score, 70))
	if is_record:
		column.add_child(UiKit.text("NEW HIGH SCORE", 32, UiKit.GREEN))
	if judge.best_points > 0:
		column.add_child(UiKit.text("Best trick: %s, %d points" % [judge.best_trick, judge.best_points], 30, UiKit.INK))
	if medal < 3:
		column.add_child(UiKit.text("%s at %d points." % [StuntEvents.MEDALS[medal + 1].capitalize(), int(event["targets"][medal])], 30, UiKit.INK))
	if prize > 0:
		column.add_child(UiKit.title("+%s" % Economy.format(prize), 48, UiKit.YELLOW))
	var buttons: HBoxContainer = UiKit.row(30)
	var first: Button = UiKit.button("AGAIN", _app.click(_app.begin), 48, true)
	buttons.add_child(first)
	buttons.add_child(UiKit.button("STUNTS", _app.click(open), 38))
	buttons.add_child(UiKit.button("HOME", _app.click(_app.show_home), 38))
	column.add_child(buttons)
	page.add_child(column)
	page.add_child(_app.wallet())
	_app.open_page(page, open)
	first.grab_focus()
