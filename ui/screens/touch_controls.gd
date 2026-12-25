extends Control

const Industrial = preload("res://ui/screens/industrial_theme.gd")
const PlayerInput = preload("res://ui/player_input.gd")

var input_controller: PlayerInput
var interact_label := "HOLD"
var lamp_on := false
var low_battery := false

var _insets := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var _exclude_rect := Rect2()

var _stick_home := Vector2(120.0, 540.0)
var _stick_origin := Vector2(120.0, 540.0)
var _stick_radius := 58.0
var _stick_zone := Rect2(0.0, 220.0, 340.0, 455.0)
var _stick_vec := Vector2.ZERO

var _interact_center := Vector2(760.0, 550.0)
var _interact_radius := 46.0
var _interact_hit_radius := 58.0

var _sprint_center := Vector2(644.0, 560.0)
var _sprint_radius := 36.0
var _sprint_hit_radius := 46.0

var _lamp_center := Vector2(768.0, 438.0)
var _lamp_radius := 32.0
var _lamp_hit_radius := 42.0

var _stick_finger := -1
var _sprint_finger := -1
var _interact_finger := -1
var _lamp_finger := -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_update_geometry)
	_update_geometry()

func set_safe_insets(insets: Dictionary, menu_rect := Rect2()) -> void:
	_insets = {
		"left": float(insets.get("left", 0.0)),
		"top": float(insets.get("top", 0.0)),
		"right": float(insets.get("right", 0.0)),
		"bottom": float(insets.get("bottom", 0.0)),
	}
	_exclude_rect = menu_rect
	_update_geometry()

func _update_geometry() -> void:
	var vp := size if size.x > 0.0 and size.y > 0.0 else Vector2(880.0, 675.0)
	var left_pad := maxf(24.0, float(_insets.get("left", 0.0)) + 16.0)
	var right_pad := maxf(24.0, float(_insets.get("right", 0.0)) + 16.0)
	var bottom_pad := maxf(22.0, float(_insets.get("bottom", 0.0)) + 16.0)
	_stick_home = Vector2(left_pad + 84.0, vp.y - bottom_pad - 84.0)
	if _stick_finger == -1:
		_stick_origin = _stick_home
	_stick_zone = Rect2(0.0, maxf(130.0, vp.y * 0.34), clampf(vp.x * 0.42, 240.0, 420.0), vp.y)
	_interact_center = Vector2(vp.x - right_pad - 68.0, vp.y - bottom_pad - 68.0)
	_sprint_center = Vector2(_interact_center.x - 116.0, _interact_center.y + 10.0)
	_lamp_center = Vector2(_interact_center.x + 8.0, _interact_center.y - 112.0)
	queue_redraw()

func set_active_context(active: bool, prompt_hint := "", is_lamp_on := false, is_low_battery := false) -> void:
	var changed_visual := (lamp_on != is_lamp_on or low_battery != is_low_battery)
	lamp_on = is_lamp_on
	low_battery = is_low_battery
	var next_label := _short_action_label(prompt_hint)
	if next_label != interact_label:
		interact_label = next_label
		changed_visual = true
	if visible != active:
		visible = active
		changed_visual = true
	if not active:
		reset()
	elif changed_visual:
		queue_redraw()

static func _short_action_label(prompt_hint: String) -> String:
	var lower := prompt_hint.to_lower()
	if lower.contains("rescue"):
		return "RESCUE"
	if lower.contains("extract"):
		return "EXTRACT"
	if lower.contains("relay"):
		return "RELAY"
	if lower.contains("repair"):
		return "REPAIR"
	return "ACT"

func reset() -> void:
	var had_any := _stick_finger != -1 or _sprint_finger != -1 or _interact_finger != -1 or _lamp_finger != -1 or _stick_vec != Vector2.ZERO
	_stick_finger = -1
	_sprint_finger = -1
	_interact_finger = -1
	_lamp_finger = -1
	_stick_vec = Vector2.ZERO
	_stick_origin = _stick_home
	if input_controller != null:
		input_controller.reset_touch()
	if had_any:
		queue_redraw()

func active_touch_count() -> int:
	return int(_stick_finger != -1) + int(_sprint_finger != -1) + int(_interact_finger != -1) + int(_lamp_finger != -1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not visible:
			reset()
	elif what == NOTIFICATION_EXIT_TREE:
		reset()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if process_touch_event(event) and is_inside_tree():
			get_viewport().set_input_as_handled()

func process_touch_event(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var canceled := bool(touch.get("canceled")) if "canceled" in touch else false
		if not touch.pressed or canceled:
			return _release_finger(touch.index)
		if _exclude_rect.size.x > 0.0 and _exclude_rect.grow(8.0).has_point(touch.position):
			return false
		var handled := _claim_finger(touch.index, touch.position)
		if handled:
			_sync_controller()
			queue_redraw()
		return handled
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		return _handle_drag(drag.index, drag.position)
	return false

func _claim_finger(index: int, pos: Vector2) -> bool:
	if index < 0:
		return false
	# Ensure a single finger cannot double-own multiple controls.
	_release_finger(index)
	if _interact_finger == -1 and pos.distance_to(_interact_center) <= _interact_hit_radius:
		_interact_finger = index
		return true
	if _sprint_finger == -1 and pos.distance_to(_sprint_center) <= _sprint_hit_radius:
		_sprint_finger = index
		return true
	if _lamp_finger == -1 and pos.distance_to(_lamp_center) <= _lamp_hit_radius:
		_lamp_finger = index
		if input_controller != null:
			input_controller.queue_flashlight_toggle()
		return true
	if _stick_finger == -1 and _stick_zone.has_point(pos):
		_stick_finger = index
		var delta := pos - _stick_home
		_stick_origin = _stick_home + delta.limit_length(36.0)
		_stick_vec = PlayerInput.quantize_stick(pos - _stick_origin, _stick_radius)
		return true
	return false

func _handle_drag(index: int, pos: Vector2) -> bool:
	if index == _stick_finger:
		_stick_vec = PlayerInput.quantize_stick(pos - _stick_origin, _stick_radius)
		_sync_controller()
		queue_redraw()
		return true
	if index == _interact_finger:
		if pos.distance_to(_interact_center) > _interact_hit_radius * 1.25:
			_interact_finger = -1
			_sync_controller()
			queue_redraw()
		return true
	if index == _sprint_finger:
		if pos.distance_to(_sprint_center) > _sprint_hit_radius * 1.25:
			_sprint_finger = -1
			_sync_controller()
			queue_redraw()
		return true
	if index == _lamp_finger:
		if pos.distance_to(_lamp_center) > _lamp_hit_radius * 1.25:
			_lamp_finger = -1
			queue_redraw()
		return true
	return false

func _release_finger(index: int) -> bool:
	var released := false
	if index == _stick_finger:
		_stick_finger = -1
		_stick_vec = Vector2.ZERO
		_stick_origin = _stick_home
		released = true
	if index == _sprint_finger:
		_sprint_finger = -1
		released = true
	if index == _interact_finger:
		_interact_finger = -1
		released = true
	if index == _lamp_finger:
		_lamp_finger = -1
		released = true
	if released:
		_sync_controller()
		queue_redraw()
	return released

func _sync_controller() -> void:
	if input_controller != null:
		input_controller.set_touch_state(_stick_vec, _sprint_finger != -1, _interact_finger != -1)

func _draw() -> void:
	if not visible:
		return
	var fill := Color("#0c1113b8")
	var edge := Color("#435054cc")
	var active_fill := Color("#2f2618dd")
	# Virtual movement joystick
	draw_circle(_stick_origin, _stick_radius, fill)
	draw_arc(_stick_origin, _stick_radius, 0.0, TAU, 36, Industrial.AMBER if _stick_finger != -1 else edge, 2.0)
	for step: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var mark: Vector2 = _stick_origin + step * (_stick_radius - 10.0)
		draw_line(mark - step * 4.0, mark + step * 2.0, Color("#a8b3ad66"), 1.5)
	var knob_pos := _stick_origin + _stick_vec * (_stick_radius * 0.56)
	draw_circle(knob_pos, 22.0, Industrial.AMBER if _stick_finger != -1 else Color("#a8b3adbb"))
	draw_arc(knob_pos, 22.0, 0.0, TAU, 24, Industrial.INK, 1.5)
	# Action pads
	_draw_button(_interact_center, _interact_radius, interact_label, "HOLD", _interact_finger != -1,
		Industrial.AMBER if interact_label != "ACT" else Industrial.IVORY, fill, active_fill, edge)
	_draw_button(_sprint_center, _sprint_radius, "SPRINT", "HOLD", _sprint_finger != -1,
		Industrial.AMBER if _sprint_finger != -1 else Industrial.IVORY, fill, active_fill, edge)
	var lamp_accent := Industrial.DANGER if low_battery else (Industrial.AMBER if lamp_on else Industrial.MUTED)
	_draw_button(_lamp_center, _lamp_radius, "LAMP", "ON" if lamp_on else "OFF", _lamp_finger != -1 or lamp_on,
		lamp_accent, fill, active_fill, edge)

func _draw_button(center: Vector2, radius: float, title: String, sub: String, active: bool,
		accent: Color, fill: Color, active_fill: Color, edge: Color) -> void:
	draw_circle(center, radius, active_fill if active else fill)
	draw_arc(center, radius, 0.0, TAU, 32, accent if active else edge, 2.5 if active else 2.0)
	var font := ThemeDB.fallback_font
	var title_size := 13 if radius >= 40.0 else 11
	var t_sz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size)
	draw_string(font, center + Vector2(-t_sz.x * 0.5, 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, accent if active else Industrial.IVORY)
	var s_sz := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	draw_string(font, center + Vector2(-s_sz.x * 0.5, 15.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent if active else Industrial.MUTED)
