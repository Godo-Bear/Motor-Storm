class_name GaragePage
extends RefCounted
## Looks on one tab, upgrades on the other. The parked car behind it shows every change at once.

const STATS: Array[String] = ["SPEED", "TURNING", "MUD", "STRENGTH"]

var _app: App


func _init(app: App) -> void:
	_app = app


static func body_title(body: StringName) -> String:
	return VehicleClasses.row(body)["name"] if VehicleClasses.has(body) else CustomModel.title(body)


static func body_note(body: StringName) -> String:
	var row: Dictionary = VehicleClasses.row(body)
	return row["note"] if VehicleClasses.has(body) else "Drives like the %s." % (row["name"] as String).to_lower()


func open(upgrades_first: bool = false) -> void:
	_app.ensure_showcase()
	var page: Control = UiKit.page()
	page.add_child(UiKit.shade(0.92))
	var column: VBoxContainer = _app.left_page("GARAGE", 760.0)
	var leave: Callable = func() -> void:
		Progress.save()
		_app.show_home()
	var tabs: HBoxContainer = UiKit.row(24)
	var group: ButtonGroup = ButtonGroup.new()
	tabs.add_child(UiKit.choice("LOOKS", group, not upgrades_first, _app.click(open.bind(false)), 34))
	tabs.add_child(UiKit.choice("UPGRADES", group, upgrades_first, _app.click(open.bind(true)), 34))
	column.add_child(tabs)
	if upgrades_first:
		_fill_upgrades(column)
	else:
		_fill_looks(column)
	var done: Button = UiKit.button("DONE", _app.click(leave), 42, true)
	column.add_child(done)
	page.add_child(column)
	page.add_child(_app.wallet())
	_app.open_page(page, leave)
	done.grab_focus()


func _fill_looks(column: VBoxContainer) -> void:
	column.add_child(UiKit.text("VEHICLE", 26, UiKit.ORANGE))
	var bodies: GridContainer = GridContainer.new()
	bodies.columns = 3
	bodies.add_theme_constant_override(&"h_separation", 18)
	bodies.add_theme_constant_override(&"v_separation", 10)
	var body_group: ButtonGroup = ButtonGroup.new()
	var card: ClassCard = ClassCard.new()
	for body: StringName in CustomModel.all_bodies():
		var pick: Button = UiKit.choice(body_title(body), body_group, Progress.body == body, _app.click(func() -> void:
			Progress.body = body
			card.show_body(body)
			_app.refresh_show_car()), 28)
		pick.custom_minimum_size.x = 236
		bodies.add_child(pick)
	column.add_child(bodies if bodies.get_child_count() <= 9 else _app.scroller(bodies, 200.0, 760.0))
	card.show_body(Progress.body)
	column.add_child(card)
	column.add_child(UiKit.text("PAINT", 26, UiKit.ORANGE))
	var paints: GridContainer = GridContainer.new()
	paints.columns = 10
	paints.add_theme_constant_override(&"h_separation", 14)
	paints.add_theme_constant_override(&"v_separation", 14)
	var paint_group: ButtonGroup = ButtonGroup.new()
	for color: Color in App.PAINTS:
		var swatch: Button = UiKit.swatch(color, paint_group, Progress.paint.is_equal_approx(color), _app.click(func() -> void:
			Progress.paint = color
			_app.refresh_show_car()))
		swatch.custom_minimum_size = Vector2(62, 54)
		paints.add_child(swatch)
	column.add_child(paints)


func _fill_upgrades(column: VBoxContainer) -> void:
	var list: VBoxContainer = UiKit.column(8)
	for row: Dictionary in Upgrades.all():
		list.add_child(_upgrade_row(row))
	column.add_child(list)
	column.add_child(UiKit.text("Races, medals and clean stunts pay credits.", 26, UiKit.INK))


func _upgrade_row(row: Dictionary) -> Control:
	var id: String = row["id"]
	var line: HBoxContainer = UiKit.row(22)
	var words: VBoxContainer = UiKit.column(-6)
	words.custom_minimum_size.x = 430
	words.add_child(UiKit.title(row["name"], 38))
	words.add_child(UiKit.text(row["note"], 22))
	line.add_child(words)
	var pips: Pips = Pips.new()
	pips.count = Upgrades.max_level()
	pips.lit = Progress.upgrade_level(id)
	line.add_child(pips)
	var cost: int = Upgrades.price(id)
	var buy: Button = UiKit.button("MAX" if cost < 0 else Economy.format(cost), Callable(), 30)
	buy.custom_minimum_size.x = 170
	buy.disabled = not Upgrades.can_buy(id)
	buy.pressed.connect(func() -> void:
		if Upgrades.buy(id):
			_app.play_cash()
			open(true))
	line.add_child(buy)
	return line


## What the chosen vehicle is good at.
class ClassCard:
	extends VBoxContainer
	var _note: Label
	var _pips: Array[Pips] = []


	func _init() -> void:
		add_theme_constant_override(&"separation", 6)
		_note = UiKit.text("", 26, UiKit.INK, 740.0)
		_note.custom_minimum_size.y = 66
		add_child(_note)
		var grid: GridContainer = GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override(&"h_separation", 20)
		for stat: String in STATS:
			var called: Label = UiKit.text(stat, 24)
			called.custom_minimum_size.x = 130
			grid.add_child(called)
			var pips: Pips = Pips.new()
			_pips.append(pips)
			grid.add_child(pips)
		add_child(grid)


	func show_body(body: StringName) -> void:
		_note.text = GaragePage.body_note(body)
		for i: int in STATS.size():
			_pips[i].lit = int(VehicleClasses.row(body)["stats"][STATS[i]])
			_pips[i].queue_redraw()


## Level lamps, slanted like the rest of the interface.
class Pips:
	extends Control
	var count: int = 5
	var lit: int = 0


	func _init() -> void:
		custom_minimum_size = Vector2(150, 40)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE


	func _draw() -> void:
		var step: float = size.x / count
		for i: int in count:
			var left: float = i * step
			draw_colored_polygon(PackedVector2Array([Vector2(left + 8, 6), Vector2(left + step - 2, 6), Vector2(left + step - 9, 34), Vector2(left + 1, 34)]),
				UiKit.YELLOW if i < lit else Color(UiKit.INK, 0.18))
