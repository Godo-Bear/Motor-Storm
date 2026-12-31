class_name UiKit
extends RefCounted
## One look for every menu: slanted plates, italic display type, big targets for thumbs, and focus
## that works with mouse, keys, gamepad and touch.

const INK: Color = Color(0.97, 0.94, 0.87)
const DIM: Color = Color(0.97, 0.94, 0.87, 0.66)
const PLATE: Color = Color(0.05, 0.04, 0.035, 0.80)
const ORANGE: Color = Color(1.0, 0.44, 0.08)
const YELLOW: Color = Color(1.0, 0.80, 0.22)
const RED: Color = Color(1.0, 0.20, 0.10)
const GREEN: Color = Color(0.55, 0.9, 0.4)
const DARK: Color = Color(0.07, 0.05, 0.04)
const LEAN: float = 0.2

static var _theme: Theme
static var _display: Font
static var _body: Font


static func display_font() -> Font:
	if _display == null:
		_display = load("res://assets/fonts/BarlowCondensed-BoldItalic.woff2")
	return _display


static func body_font() -> Font:
	if _body == null:
		_body = load("res://assets/fonts/BarlowCondensed-SemiBold.woff2")
	return _body


static func plate(color: Color, padding: float = 18.0, lean: float = LEAN) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.skew = Vector2(lean, 0)
	box.content_margin_left = padding * 1.5
	box.content_margin_right = padding * 1.5
	box.content_margin_top = padding * 0.45
	box.content_margin_bottom = padding * 0.45
	return box


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = body_font()
	_theme.default_font_size = 28
	_theme.set_color(&"font_color", &"Label", INK)
	_theme.set_font(&"font", &"Button", display_font())
	_theme.set_font_size(&"font_size", &"Button", 40)
	_theme.set_stylebox(&"normal", &"Button", plate(PLATE))
	var focus: StyleBoxFlat = plate(Color.TRANSPARENT)
	focus.draw_center = false
	focus.border_color = YELLOW
	focus.set_border_width_all(4)
	_theme.set_stylebox(&"focus", &"Button", focus)
	_theme.set_stylebox(&"hover", &"Button", plate(ORANGE.darkened(0.25)))
	_theme.set_stylebox(&"pressed", &"Button", plate(ORANGE))
	_theme.set_stylebox(&"hover_pressed", &"Button", plate(ORANGE))
	_theme.set_stylebox(&"disabled", &"Button", plate(Color(0.05, 0.04, 0.035, 0.5)))
	_theme.set_color(&"font_color", &"Button", INK)
	_theme.set_color(&"font_hover_color", &"Button", Color.WHITE)
	_theme.set_color(&"font_focus_color", &"Button", INK)
	_theme.set_color(&"font_pressed_color", &"Button", DARK)
	_theme.set_color(&"font_hover_pressed_color", &"Button", DARK)
	_theme.set_color(&"font_disabled_color", &"Button", Color(INK, 0.35))
	return _theme


static func button(text: String, action: Callable, font_size: int = 40, primary: bool = false) -> Button:
	var made: Button = Button.new()
	made.text = text
	made.add_theme_font_size_override(&"font_size", font_size)
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if primary:
		made.add_theme_stylebox_override(&"normal", plate(ORANGE))
		made.add_theme_stylebox_override(&"hover", plate(YELLOW))
		for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
			made.add_theme_color_override(state, DARK)
	if action.is_valid():
		made.pressed.connect(action)
	made.mouse_entered.connect(func() -> void:
		if not made.disabled:
			made.grab_focus())
	return made


## A button that stays lit while chosen. Give a row of them the same ButtonGroup.
static func choice(text: String, group: ButtonGroup, chosen: bool, action: Callable, font_size: int = 32) -> Button:
	var made: Button = button(text, action, font_size)
	made.toggle_mode = true
	made.button_group = group
	made.set_pressed_no_signal(chosen)
	return made


static func title(text: String, font_size: int = 84, color: Color = INK) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_override(&"font", display_font())
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"line_spacing", -int(font_size * 0.22))
	return label


static func text(words: String, font_size: int = 28, color: Color = DIM, width: float = 0.0) -> Label:
	var label: Label = Label.new()
	label.text = words
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	if width > 0.0:
		label.custom_minimum_size.x = width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func column(separation: int = 12) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", separation)
	return box


static func row(separation: int = 14) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override(&"separation", separation)
	return box


static func panel(content: Control, color: Color = PLATE, padding: float = 24.0) -> PanelContainer:
	var made: PanelContainer = PanelContainer.new()
	var box: StyleBoxFlat = plate(color, padding, 0.0)
	box.set_content_margin_all(padding)
	made.add_theme_stylebox_override(&"panel", box)
	made.add_child(content)
	return made


## Full-screen page with margins. The caller fills the returned page.
static func page() -> Control:
	var made: Control = Control.new()
	made.theme = theme()
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Dark gradient that keeps text readable over the 3D view.
static func shade(strength: float = 0.85, right: bool = false) -> TextureRect:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.05, 0.035, 0.03, strength))
	gradient.set_color(1, Color(0.05, 0.035, 0.03, 0.0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(1, 0) if right else Vector2(0, 0)
	texture.fill_to = Vector2(0.35, 0) if right else Vector2(0.65, 0.12)
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func swatch(color: Color, group: ButtonGroup, chosen: bool, action: Callable) -> Button:
	var made: Button = choice("", group, chosen, action)
	made.custom_minimum_size = Vector2(76, 60)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var box: StyleBoxFlat = plate(color)
		if state == &"pressed" or state == &"hover_pressed":
			box.border_color = INK
			box.set_border_width_all(6)
		made.add_theme_stylebox_override(state, box)
	return made
