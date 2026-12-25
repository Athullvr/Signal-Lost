extends Control

const Industrial = preload("res://ui/screens/industrial_theme.gd")
const Session = preload("res://networking/session.gd")
const Sight = preload("res://gameplay/hunter_navigation.gd")

var session: Session
var mobile_mode := false
var clock: Label
var fragments: Label
var battery: Label
var alert: Label
var prompt: Label
var progress: ProgressBar
var _alert_panel: PanelContainer
var _prompt_panel: PanelContainer
var _battery_panel: PanelContainer
var _fragment_panel: PanelContainer
var _top_panel: PanelContainer
var _menu_panel: PanelContainer
var _insets := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var resume_menu: Button
var _nav: Sight
var _station_samples := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fragment_panel = _dock(0.0, 0.0, 22, 18)
	fragments = Industrial.label("", 16, Industrial.IVORY, true)
	_fragment_panel.add_child(fragments)
	_top_panel = _dock(0.5, 0.0, 0, 18)
	var top_stack := VBoxContainer.new()
	_top_panel.add_child(top_stack)
	clock = Industrial.label("", 27, Industrial.IVORY, true)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_stack.add_child(clock)
	_alert_panel = _dock(1.0, 0.0, -22, 18)
	alert = Industrial.label("", 15, Industrial.AMBER, true)
	alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alert_panel.add_child(alert)
	_battery_panel = _dock(0.0, 1.0, 22, -18)
	battery = Industrial.label("", 15)
	_battery_panel.add_child(battery)
	_prompt_panel = _dock(0.5, 1.0, 0, -68)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	_prompt_panel.add_child(stack)
	prompt = Industrial.label("", 17, Industrial.IVORY, true)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.x = 275
	stack.add_child(prompt)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 6
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(progress)
	_menu_panel = _dock(1.0, 1.0, -22, -18)
	resume_menu = Button.new()
	resume_menu.text = "Esc   Menu"
	_menu_panel.add_child(resume_menu)
	session.complete_changed.connect(_capture_station_samples)
	apply_layout(mobile_mode, _insets)

func _place_dock(node: PanelContainer, x: float, y: float, dx: int, dy: int) -> void:
	node.set_anchor(SIDE_LEFT, x)
	node.set_anchor(SIDE_RIGHT, x)
	node.set_anchor(SIDE_TOP, y)
	node.set_anchor(SIDE_BOTTOM, y)
	node.set_offset(SIDE_LEFT, dx)
	node.set_offset(SIDE_RIGHT, dx)
	node.set_offset(SIDE_TOP, dy)
	node.set_offset(SIDE_BOTTOM, dy)
	node.grow_horizontal = Control.GROW_DIRECTION_BOTH if x == 0.5 else (
		Control.GROW_DIRECTION_BEGIN if x == 1.0 else Control.GROW_DIRECTION_END)
	node.grow_vertical = Control.GROW_DIRECTION_BEGIN if y == 1.0 else Control.GROW_DIRECTION_END

func apply_layout(is_mobile: bool, insets: Dictionary = {}) -> void:
	mobile_mode = is_mobile
	_insets = {
		"left": float(insets.get("left", 0.0)),
		"top": float(insets.get("top", 0.0)),
		"right": float(insets.get("right", 0.0)),
		"bottom": float(insets.get("bottom", 0.0)),
	}
	var l := roundi(_insets.left)
	var t := roundi(_insets.top)
	var r := roundi(_insets.right)
	var b := roundi(_insets.bottom)
	if is_mobile:
		_place_dock(_fragment_panel, 0.0, 0.0, 16 + l, 14 + t)
		_place_dock(_top_panel, 0.5, 0.0, 0, 14 + t)
		# Keep bottom-left and bottom-right corners clear for touch controls.
		_place_dock(_battery_panel, 0.0, 0.0, 16 + l, 56 + t)
		_place_dock(_menu_panel, 1.0, 0.0, -16 - r, 14 + t)
		_place_dock(_alert_panel, 1.0, 0.0, -16 - r, 68 + t)
		_place_dock(_prompt_panel, 0.5, 1.0, 0, -24 - b)
		resume_menu.text = "Menu"
		resume_menu.custom_minimum_size = Vector2(88, 42)
	else:
		_place_dock(_fragment_panel, 0.0, 0.0, 22 + l, 18 + t)
		_place_dock(_top_panel, 0.5, 0.0, 0, 18 + t)
		_place_dock(_alert_panel, 1.0, 0.0, -22 - r, 18 + t)
		_place_dock(_battery_panel, 0.0, 1.0, 22 + l, -18 - b)
		_place_dock(_prompt_panel, 0.5, 1.0, 0, -68 - b)
		_place_dock(_menu_panel, 1.0, 1.0, -22 - r, -18 - b)
		resume_menu.text = "Esc   Menu"
		resume_menu.custom_minimum_size = Vector2.ZERO

func menu_rect() -> Rect2:
	return _menu_panel.get_rect() if _menu_panel != null and _menu_panel.visible else Rect2()

func local_player_active() -> bool:
	if not session.playing:
		return false
	var row: Array = session.hunter_rows.get(session.local_id, [])
	return row.is_empty() or row[0] == Session.Hunter.Status.ACTIVE

func current_lamp_state(now: int) -> Dictionary:
	var sr := session.signal_round
	if sr == null:
		return {"on": false, "low": false}
	var charge := sr.lamp_charge_at(session.local_id, now)
	return {
		"on": charge > 0 and bool(sr.lamps.get(session.local_id, {}).get("on", false)),
		"low": charge <= sr.LOW_BATTERY_MS,
	}

func _capture_station_samples(kind: String) -> void:
	var sr := session.signal_round
	if sr == null:
		_station_samples.clear()
		return
	if kind != "checkpoint" and kind != "delta_%d" % sr.DeltaKind.STATION_RATE \
			and kind != "delta_%d" % sr.DeltaKind.STATION_COMPLETE:
		return
	if kind == "checkpoint":
		_station_samples.clear()
	var now := Time.get_ticks_msec()
	for i in range(sr.station_work.size()):
		var old: Array = _station_samples.get(i, [])
		var work := sr.station_work[i]
		var rate := sr.station_rate[i]
		if old.is_empty() or old[0] != sr.round_id or old[1] != work or old[2] != rate:
			_station_samples[i] = [sr.round_id, work, rate, now]

func _dock(x: float, y: float, dx: int, dy: int) -> PanelContainer:
	var node := PanelContainer.new()
	node.set_anchor(SIDE_LEFT, x)
	node.set_anchor(SIDE_RIGHT, x)
	node.set_anchor(SIDE_TOP, y)
	node.set_anchor(SIDE_BOTTOM, y)
	node.set_offset(SIDE_LEFT, dx)
	node.set_offset(SIDE_RIGHT, dx)
	node.set_offset(SIDE_TOP, dy)
	node.set_offset(SIDE_BOTTOM, dy)
	node.grow_horizontal = Control.GROW_DIRECTION_BOTH if x == 0.5 else (
		Control.GROW_DIRECTION_BEGIN if x == 1.0 else Control.GROW_DIRECTION_END)
	node.grow_vertical = Control.GROW_DIRECTION_BEGIN if y == 1.0 else Control.GROW_DIRECTION_END
	node.add_theme_stylebox_override("panel", Industrial.panel(Color("#0c1113ee"), Industrial.EDGE, 2))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func update_readout(now: int) -> void:
	var phase := session.round_state.phase
	var countdown := phase == Session.RoundState.Phase.COUNTDOWN
	var sr := session.signal_round
	var active := phase == Session.RoundState.Phase.ACTIVE
	var remaining := ceili(session.round_state.remaining_ms(now) / 1000.0)
	clock.text = "Starting in %d" % remaining if countdown else "%02d:%02d" % [remaining / 60, remaining % 60]
	_fragment_panel.visible = active and sr != null
	_battery_panel.visible = _fragment_panel.visible
	_prompt_panel.hide()
	_alert_panel.hide()
	resume_menu.get_parent().visible = active
	if not _fragment_panel.visible:
		return
	fragments.text = "SIGNAL   %02d / %02d" % [sr.fragments, sr.required_fragments]
	var charge := sr.lamp_charge_at(session.local_id, now)
	var on := charge > 0 and bool(sr.lamps.get(session.local_id, {}).get("on", false))
	var low := charge <= sr.LOW_BATTERY_MS
	var lamp_prefix := "LAMP" if mobile_mode else "F   FLASHLIGHT"
	battery.text = "%s  ·  %s" % [
		lamp_prefix,
		"DEPLETED" if charge == 0 else "%s  %d%%%s" % [
			"ON" if on else "OFF", roundi(charge * 100.0 / maxi(1, sr.battery_max_ms)), "  LOW" if low else ""]]
	battery.add_theme_color_override("font_color", Industrial.AMBER if low else Industrial.IVORY)
	if session.door_recovery_frozen:
		_show_alert("Synchronizing layout", Industrial.AMBER)
	elif sr.blackout_active:
		_show_alert("BLACKOUT   %ds" % ceili(maxi(0, sr.blackout_end_ms - now) / 1000.0), Industrial.DANGER)
	elif sr.exit_unlocked:
		_show_alert("EXIT UNLOCKED", Industrial.GREEN)
	elif _teammate_captured():
		_show_alert("CREW MEMBER CAPTURED", Industrial.DANGER)
	if not session.door_recovery_frozen:
		_update_interaction(now)

func _show_alert(text: String, color: Color) -> void:
	alert.text = text
	alert.add_theme_color_override("font_color", color)
	_alert_panel.show()

func _teammate_captured() -> bool:
	for id in session.hunter_rows:
		if id != session.local_id and session.hunter_rows[id][0] == Session.Hunter.Status.CAPTURED:
			return true
	return false

func _show_prompt(text: String, percent := -1.0) -> void:
	prompt.text = text
	_prompt_panel.show()
	progress.visible = percent >= 0.0
	if progress.visible:
		progress.value = percent

func _update_interaction(now: int) -> void:
	var id := session.local_id
	var row: Array = session.hunter_rows.get(id, [])
	if row.is_empty() or session.world == null or not session.positions.has(id):
		return
	var status: int = row[0]
	if status == Session.Hunter.Status.CAPTURED:
		_show_prompt("Captured · rescue window %ds" % ceili(maxi(0, row[2] - now) / 1000.0))
		return
	if status != Session.Hunter.Status.ACTIVE:
		_show_prompt("Extracted · observing" if status == Session.Hunter.Status.ESCAPED else "Eliminated · observing")
		return
	var sr := session.signal_round
	if _nav == null or _nav.maze != session.world:
		_nav = Sight.new(session.world)
	if session.hunter_holds.has(id):
		var left := maxi(0, int(session.hunter_holds[id][1]) - now)
		_show_prompt("Rescuing teammate · hold" if mobile_mode else "Rescuing teammate · hold E", clampf(100.0 - left / 30.0, 0.0, 100.0))
		return
	var point: Vector2 = session.positions[id]
	for other in session.hunter_rows:
		if session.hunter_rows[other][0] != Session.Hunter.Status.CAPTURED or not session.positions.has(other):
			continue
		var target: Vector2 = session.positions[other]
		if point.distance_squared_to(target) <= 1600.0 and _nav.visible(point, target):
			_show_prompt("Hold ACT to rescue" if mobile_mode else "Hold E to rescue")
			return
	if sr.gate_holds.has(id):
		var remaining := maxi(0, int(sr.gate_holds[id].end_ms) - now)
		_show_prompt("Extracting · hold" if mobile_mode else "Extracting · hold E", clampf(100.0 * (1.0 - float(remaining) / maxi(1, sr.exit_hold_ms)), 0.0, 100.0))
		return
	if sr.exit_in_range(id, session.positions, _nav):
		_show_prompt("Hold ACT to extract" if mobile_mode else "Hold E to extract")
		return
	var candidate := sr.pad_candidate(id, session.positions, _nav)
	if candidate.is_empty():
		if row[3] > now:
			_show_prompt("Rescued · temporary protection")
		return
	var index: int = candidate.station
	var relay: bool = sr.stations[index].is_relay
	var rate := sr.station_rate[index]
	var working: bool = sr.station_operators[index][candidate.pad] == id
	var work := float(sr.station_work[index])
	if not session.hosting and rate > 0:
		var sample: Array = _station_samples.get(index, [])
		if not sample.is_empty() and sample[0] == sr.round_id:
			work += rate * session.simulation_hz * maxi(0, now - int(sample[3])) / 1000.0
	var percent := clampf(100.0 * work / maxi(1, sr.station_target[index]), 0.0, 99.0)
	if relay:
		var operators := 2 if sr.station_active_mask[index] == 3 else (1 if sr.station_active_mask[index] != 0 else 0)
		var action := ("Hold ACT to operate relay" if mobile_mode else "Hold E to operate relay") if not working else ("Operating relay · hold" if mobile_mode else "Operating relay · hold E")
		_show_prompt("%s\n%d/2 operators · %s" % [action, operators, "CO-OP" if operators == 2 else "SOLO"], percent)
	else:
		_show_prompt(("Repairing terminal · hold" if mobile_mode else "Repairing terminal · hold E") if working else ("Hold ACT to repair terminal" if mobile_mode else "Hold E to repair terminal"), percent)
