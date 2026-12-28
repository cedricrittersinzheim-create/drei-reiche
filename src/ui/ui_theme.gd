class_name UiTheme
extends RefCounted
## Einheitliches Aussehen der Oberfläche: dunkles Holz, Pergament, Ocker.

const WOOD: Color = Color("3a2a1d")
const WOOD_DARK: Color = Color("281c13")
const PAPER: Color = Color("f1e4c6")
const PAPER_DIM: Color = Color("c9b48c")
const OCHRE: Color = Color("e0a83c")
const RED: Color = Color("e2674a")
const GREEN: Color = Color("a5cf62")


static func create() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", PAPER)
	theme.set_stylebox("panel", "PanelContainer", _box(WOOD, Color("7a5a36"), 2, 8, 12))
	theme.set_stylebox("normal", "Button", _box(Color("54402b"), Color("84653f"), 1, 6, 9))
	theme.set_stylebox("hover", "Button", _box(Color("6d5335"), OCHRE, 1, 6, 9))
	theme.set_stylebox("pressed", "Button", _box(Color("c08a2d"), Color("f4cf7c"), 1, 6, 9))
	theme.set_stylebox("hover_pressed", "Button", _box(Color("cf983a"), Color("f4cf7c"), 1, 6, 9))
	theme.set_stylebox("disabled", "Button", _box(Color("3f3022"), Color("4d3b28"), 1, 6, 9))
	theme.set_stylebox("focus", "Button", _box(Color.TRANSPARENT, PAPER, 2, 6, 9))
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", WOOD_DARK)
	theme.set_color("font_hover_pressed_color", "Button", WOOD_DARK)
	theme.set_color("font_disabled_color", "Button", Color("8a7757"))
	theme.set_stylebox("normal", "LineEdit", _box(WOOD_DARK, Color("84653f"), 1, 6, 8))
	theme.set_color("font_color", "LineEdit", PAPER)
	theme.set_stylebox("panel", "TooltipPanel", _box(WOOD_DARK, OCHRE, 1, 6, 8))
	theme.set_color("font_color", "TooltipLabel", PAPER)
	theme.set_stylebox("panel", "PopupMenu", _box(WOOD, OCHRE, 1, 6, 6))
	theme.set_color("font_color", "PopupMenu", PAPER)
	return theme


static func _box(fill: Color, border: Color, border_width: int, radius: int, margin: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin * 0.6
	box.content_margin_bottom = margin * 0.6
	return box


static func label(text: String, size: int = 16, color: Color = PAPER) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result


static func button(text: String, action: Callable) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_NONE
	result.pressed.connect(action)
	return result
