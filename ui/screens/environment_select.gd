extends VBoxContainer

# Three environment cards. The host picks; guests see the host's choice.
# Availability comes from the registry release flag or the development opt-in.

signal picked(id: int)

const Industrial = preload("res://ui/screens/industrial_theme.gd")
const Environments = preload("res://gameplay/environment_registry.gd")
const PREVIEW := "res://assets/ui/env_%s.png"
const CARDS := [
	[Environments.Id.FACILITY, "facility", "Cold laboratories where the signal was lost."],
	[Environments.Id.BUNKER, "bunker", "Sealed concrete halls under failing amber light."],
	[Environments.Id.WOODS, "woods", "Dark trails, a ruined cabin and something listening."],
]

var cards := {} # id -> Button
var states := {} # id -> Label

func _init() -> void:
	add_theme_constant_override("separation", 10)
	add_child(Industrial.label("ENVIRONMENT", 13, Industrial.AMBER, true))
	for entry: Array in CARDS:
		_build(entry[0], entry[1], entry[2])

func _build(id: int, key: String, summary: String) -> void:
	var card := Button.new()
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(340, 122)
	card.focus_mode = Control.FOCUS_ALL
	card.pressed.connect(func(): picked.emit(id))
	add_child(card)
	cards[id] = card
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(120, 80)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if DisplayServer.get_name() != "headless":
		image.texture = load(PREVIEW % key)
	row.add_child(image)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	row.add_child(text)
	var title := Industrial.label(Environments.profile(id).title, 14, Industrial.IVORY, true)
	var blurb := Industrial.label(summary, 12, Industrial.MUTED)
	var state := Industrial.label("", 12, Industrial.AMBER, true)
	for label: Label in [title, blurb, state]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(label)
	states[id] = state
	for node: Control in [row, image, text, title, blurb, state]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_state(selected: int, host: bool, previews: bool) -> void:
	for id: int in cards:
		var card: Button = cards[id]
		var released := Environments.profile(id).released
		var available := Environments.allows(id, previews)
		var chosen := id == selected
		card.set_pressed_no_signal(chosen)
		card.disabled = not host or not available
		# A guest's cards are inert but the host's choice must stay legible.
		card.modulate = Color.WHITE if chosen or (host and available) else Color(1, 1, 1, 0.55)
		card.add_theme_stylebox_override("disabled", Industrial.panel(
			Color("#332B20") if chosen else Color("#111617"), Industrial.AMBER if chosen else Industrial.EDGE, 4 if chosen else 2))
		var note := "2–10 players · 4–7 recommended"
		if not released:
			note += "  ·  unavailable" if not available else ""
		if chosen:
			note = "● SELECTED  ·  " + note
		states[id].text = note
