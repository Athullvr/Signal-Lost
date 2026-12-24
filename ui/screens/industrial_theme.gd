extends RefCounted

const INK := Color("#090C0D")
const SURFACE := Color("#151A1C")
const EDGE := Color("#3D474A")
const IVORY := Color("#E1E5DD")
const MUTED := Color("#A8B3AD")
const AMBER := Color("#D4A45A")
const DANGER := Color("#F17C79")
const GREEN := Color("#9CC7AC")

static func panel(fill: Color, border: Color, left := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_left = left
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", IVORY)
	for type in ["Button", "OptionButton"]:
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			theme.set_color(state, type, IVORY)
		theme.set_color("font_disabled_color", type, Color("#8E9993"))
		theme.set_stylebox("normal", type, panel(SURFACE, EDGE, 2))
		theme.set_stylebox("hover", type, panel(Color("#283034"), AMBER, 3))
		theme.set_stylebox("pressed", type, panel(Color("#332B20"), AMBER, 4))
		theme.set_stylebox("disabled", type, panel(Color("#111617"), Color("#343E40"), 2))
		var focus := panel(Color.TRANSPARENT, AMBER)
		focus.draw_center = false
		focus.set_border_width_all(2)
		theme.set_stylebox("focus", type, focus)
	theme.set_stylebox("normal", "LineEdit", panel(INK, EDGE))
	theme.set_stylebox("focus", "LineEdit", panel(INK, AMBER, 2))
	theme.set_stylebox("read_only", "LineEdit", panel(SURFACE, EDGE))
	theme.set_color("font_color", "LineEdit", IVORY)
	theme.set_color("font_uneditable_color", "LineEdit", IVORY)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_color("caret_color", "LineEdit", AMBER)
	theme.set_color("selection_color", "LineEdit", Color("#634926"))
	theme.set_stylebox("panel", "PopupMenu", panel(SURFACE, EDGE))
	theme.set_stylebox("hover", "PopupMenu", panel(Color("#332B20"), AMBER))
	theme.set_color("font_color", "PopupMenu", IVORY)
	theme.set_stylebox("background", "ProgressBar", panel(INK, EDGE))
	theme.set_stylebox("fill", "ProgressBar", panel(AMBER, AMBER))
	return theme

static func label(text: String, size := 17, color := IVORY, strong := false) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	if strong:
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = 0.65
		node.add_theme_font_override("font", font)
	return node
