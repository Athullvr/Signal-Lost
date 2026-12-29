extends Control

const Industrial = preload("res://ui/screens/industrial_theme.gd")
const Environments = preload("res://gameplay/environment_registry.gd")
const Session = preload("res://networking/session.gd")
const Hud = preload("res://ui/screens/round_hud.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const EnvironmentSelect = preload("res://ui/screens/environment_select.gd")
const TouchControls = preload("res://ui/screens/touch_controls.gd")
const PlayerInput = preload("res://ui/player_input.gd")
const LanDiscovery = preload("res://networking/lan_discovery.gd")
const Endpoint = preload("res://networking/endpoint.gd")
const ConnectionDiagnostics = preload("res://networking/connection_diagnostics.gd")
const BACKDROP := "res://assets/ui/lab-backdrop.png"
const PREFS := "user://display.cfg"

var session: Session
var view: Node
var audio: Node
var input_controller: PlayerInput
var development := false
var mobile_override := false
var hud: Hud
var touch_controls: TouchControls
var start_button: Button
var return_button: Button
var screen := ""
var modal := ""
var route := "menu"
var port := 31853
var endpoint := ""
var _host_loopback := false
var _screens := {}
var _page_margins := {}
var _page_scrolls := {}
var _page_bodies := {}
var _page_widths := {}
var _mobile_buttons: Array[Button] = []
var _mobile_inputs: Array[LineEdit] = []
var _focus := {}
var _backdrop: Control
var _name_field: LineEdit
var _join_name: LineEdit
var _host_ip: LineEdit
var _join_ip: LineEdit
var _host_port: LineEdit
var _join_port: LineEdit
var _host_submit: Button
var _join_submit: Button
var _host_status: Label
var _join_status: Label
var _join_progress: Label
var _join_diag_panel: VBoxContainer
var _join_retry_btn: Button
var _join_cancel_btn: Button
var _join_details_btn: Button
var _join_details_label: Label
var _join_diag_copy_hint: Label
var _host_diag_panel: VBoxContainer
var _host_details_btn: Button
var _host_details_label: Label
var _host_diag_summary: Label
var _lobby_details_btn: Button
var _lobby_details_label: Label
var _discovery_status: Label
var _discovery_list: VBoxContainer
var _join_refresh: Button
var _discovery_started_ms := 0
var _lan_address: LineEdit
var _lan_code: LineEdit
var _copy_code_btn: Button
var _tailscale_row: HBoxContainer
var _tailscale_address: Label
var _tailscale_code_btn: Button
var _tailscale_code_value := ""
var _copy_hint: Label
var _join_port_edited := false
var _protocol_badge: Label
var _lobby_status: Label
var _modal_return := ""
var _lobby_environment: Label
var environment_select: EnvironmentSelect
var _lobby_columns: GridContainer
var _roster: VBoxContainer
var _roster_scroll: ScrollContainer
var _crew_count: Label
var _start_hint: Label
var _init_status: Label
var _result_heading: Label
var _result_reason: Label
var _result_stats: Label
var _result_rows: VBoxContainer
var _result_wait: Label
var _controls_manual: Label
var _settings_controls: Label
var _window_mode_label: Label
var _window_mode_option: OptionButton
var _background_toggle: CheckButton
var _wire_dev_row: Control
var _wire_dev_toggle: CheckButton
var _telemetry_status: Label
var _last_insets := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0, "keyboard": 0.0}
var _last_kb_px := -1
var _last_safe_rect := Rect2i()
var _protocol_taps := 0
var _protocol_tap_ms := 0
var _prefs := ConfigFile.new()
var background_hosting := true
signal host_pacing_changed
signal lan_telemetry_changed(enabled: bool)

func is_mobile_ui() -> bool:
	return mobile_override or OS.has_feature("mobile")

func set_mobile_mode(enabled: bool) -> void:
	mobile_override = enabled
	_apply_responsive_layout(true)

static func compute_safe_insets(viewport_size: Vector2, safe_rect: Rect2i, window_size: Vector2i, cutouts: Array = [], kb_height_px := 0) -> Dictionary:
	var out := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0, "keyboard": 0.0}
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or window_size.x <= 0 or window_size.y <= 0:
		return out
	var sx := viewport_size.x / float(window_size.x)
	var sy := viewport_size.y / float(window_size.y)
	if safe_rect.size.x > 0 and safe_rect.size.y > 0:
		out.left = maxf(0.0, float(safe_rect.position.x) * sx)
		out.top = maxf(0.0, float(safe_rect.position.y) * sy)
		out.right = maxf(0.0, float(window_size.x - safe_rect.end.x) * sx)
		out.bottom = maxf(0.0, float(window_size.y - safe_rect.end.y) * sy)
	for entry in cutouts:
		if not entry is Rect2i:
			continue
		var r: Rect2i = entry
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		if r.position.x <= 4 and r.end.x < window_size.x / 2:
			out.left = maxf(out.left, float(r.end.x) * sx)
		elif r.end.x >= window_size.x - 4 and r.position.x > window_size.x / 2:
			out.right = maxf(out.right, float(window_size.x - r.position.x) * sx)
		if r.position.y <= 4 and r.end.y < window_size.y / 2:
			out.top = maxf(out.top, float(r.end.y) * sy)
		elif r.end.y >= window_size.y - 4 and r.position.y > window_size.y / 2:
			out.bottom = maxf(out.bottom, float(window_size.y - r.position.y) * sy)
	out.keyboard = maxf(0.0, float(kb_height_px) * sy)
	return out

func _ready() -> void:
	theme = Industrial.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_backdrop()
	_build_menu()
	_build_connection(true)
	_build_connection(false)
	_build_lobby()
	_build_initialization()
	_build_results()
	_build_pause()
	_build_how_to_play()
	_build_settings()
	hud = Hud.new()
	hud.session = session
	add_child(hud)
	hud.resume_menu.pressed.connect(_toggle_pause)
	touch_controls = TouchControls.new()
	touch_controls.input_controller = input_controller
	touch_controls.visible = false
	add_child(touch_controls)
	resized.connect(func(): _apply_responsive_layout(true))
	session.changed.connect(refresh)
	session.discovery_changed.connect(_update_discovered_list)
	session.session_ended.connect(func(_reason: String):
		modal = ""
		if touch_controls != null:
			touch_controls.reset()
		refresh())
	_apply_responsive_layout(true)
	refresh()

func _process(_delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var kb_px := DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var safe_rect := DisplayServer.get_display_safe_area() if DisplayServer.has_method("get_display_safe_area") else Rect2i()
	if kb_px != _last_kb_px or safe_rect != _last_safe_rect:
		_apply_responsive_layout(false)

func _apply_responsive_layout(force := false) -> void:
	var mobile := is_mobile_ui()
	var insets := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0, "keyboard": 0.0}
	if DisplayServer.get_name() != "headless":
		var win_size := DisplayServer.window_get_size()
		var safe_rect := DisplayServer.get_display_safe_area() if DisplayServer.has_method("get_display_safe_area") else Rect2i()
		var cutouts := DisplayServer.get_display_cutouts() if DisplayServer.has_method("get_display_cutouts") else []
		var kb_px := DisplayServer.virtual_keyboard_get_height() if (mobile and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)) else 0
		_last_kb_px = kb_px
		_last_safe_rect = safe_rect
		insets = compute_safe_insets(size, safe_rect, win_size, cutouts, kb_px)
	elif not force and insets == _last_insets:
		return
	_last_insets = insets
	var l := float(insets.left)
	var t := float(insets.top)
	var r := float(insets.right)
	var b := float(insets.bottom)
	var kb := float(insets.keyboard)
	for key in _page_margins:
		var margin: MarginContainer = _page_margins[key]
		if mobile:
			var pad_x := 22
			var pad_top := 20 if key == "menu" else 16
			var kb_extra := kb if key in ["host", "join", "lobby", "settings"] else 0.0
			margin.add_theme_constant_override("margin_left", pad_x + roundi(l))
			margin.add_theme_constant_override("margin_right", pad_x + roundi(r))
			margin.add_theme_constant_override("margin_top", pad_top + roundi(t))
			margin.add_theme_constant_override("margin_bottom", 16 + roundi(maxf(b, kb_extra)))
		else:
			margin.add_theme_constant_override("margin_left", 42 + roundi(l))
			margin.add_theme_constant_override("margin_right", 42 + roundi(r))
			margin.add_theme_constant_override("margin_top", (54 if key == "menu" else 28) + roundi(t))
			margin.add_theme_constant_override("margin_bottom", 28 + roundi(b))
		if _page_bodies.has(key) and _page_widths.has(key):
			var avail := maxf(260.0, size.x - l - r - (44.0 if mobile else 84.0))
			var body: VBoxContainer = _page_bodies[key]
			body.custom_minimum_size.x = minf(float(_page_widths[key]), avail)
	for btn in _mobile_buttons:
		btn.custom_minimum_size.y = 48 if mobile else 42
	for inp in _mobile_inputs:
		inp.custom_minimum_size.y = 44 if mobile else 38
	if _lobby_columns != null:
		var col_breakpoint := 720.0 if mobile else 820.0
		_lobby_columns.columns = 2 if (size.x - l - r) >= col_breakpoint else 1
	if _window_mode_label != null:
		_window_mode_label.visible = not mobile
	if _window_mode_option != null:
		_window_mode_option.visible = not mobile
	if _background_toggle != null:
		_background_toggle.visible = not mobile
	if _wire_dev_row != null:
		_wire_dev_row.visible = development
		if _wire_dev_toggle != null:
			_wire_dev_toggle.set_pressed_no_signal(session.compact_snapshots)
	_refresh_control_copy()
	if hud != null:
		hud.apply_layout(mobile, insets)
	if touch_controls != null:
		touch_controls.set_safe_insets(insets, hud.menu_rect() if hud != null else Rect2())
	if mobile and kb > 0.0 and _page_scrolls.has(screen):
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null:
			(_page_scrolls[screen] as ScrollContainer).ensure_control_visible.call_deferred(focused)

func _refresh_control_copy() -> void:
	var mobile := is_mobile_ui()
	if _controls_manual != null:
		_controls_manual.text = (
			"• Move: Drag lower-left thumbstick   ·   Sprint: Hold SPRINT   ·   Interact: Hold ACT (repair/relay/rescue/extract).\n• Flashlight: Tap LAMP (120 s battery; warning at 15 s)   ·   Menu: Tap Menu (top right). Two 10 s facility blackouts dim lights.\n• Hunter & Rescue: Patrols, investigates noise, and pursues on sight. Captured crew have 45 s for a held 3 s ACT rescue.\n• Dynamic Shortcut: Safety-checked shutter opens at 75 s and closes at 210 s without blocking players, objectives, or exit."
			if mobile else
			"• Move: WASD / Arrows   ·   Sprint: Hold Shift (emits noise heard by the Hunter outside sanctuary).\n• Flashlight: Press F (120 s battery; warning at 15 s). Two 10 s facility blackouts dim lights and shift ambience.\n• Hunter & Rescue: Patrols, investigates noise, and pursues on sight. Captured crew have 45 s for a held 3 s E rescue.\n• Dynamic Shortcut: Safety-checked shutter opens at 75 s and closes at 210 s without blocking players, objectives, or exit."
		)
	if _settings_controls != null:
		_settings_controls.text = (
			"Left stick   Move\nSPRINT (hold)   Sprint\nACT (hold)   Repair, rescue, extract\nLAMP (tap)   Flashlight\nMenu (top right)   Expedition menu"
			if mobile else
			"WASD / arrows   Move\nShift   Sprint\nE   Repair, rescue, extract\nF   Flashlight\nEsc   Expedition menu"
		)

func _build_backdrop() -> void:
	_backdrop = Control.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := ColorRect.new()
	base.color = Industrial.INK
	_backdrop.add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if DisplayServer.get_name() == "headless":
		return
	var image := TextureRect.new()
	image.texture = load(BACKDROP)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.modulate = Color(0.91, 0.93, 0.94)
	_backdrop.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image.set_anchor(SIDE_LEFT, 0.30)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.33, 0.59, 1.0])
	gradient.colors = PackedColorArray([Industrial.INK, Industrial.INK, Color("#090c0d66"), Color("#090c0d00")])
	var mask := GradientTexture2D.new()
	mask.gradient = gradient
	mask.width = 512
	mask.height = 2
	var fade := TextureRect.new()
	fade.texture = mask
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _page(key: String, width: int, centered := false) -> VBoxContainer:
	var full := MarginContainer.new()
	add_child(full)
	full.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		full.add_theme_constant_override("margin_" + side, 42 if side in ["left", "right"] else (54 if key == "menu" and side == "top" else 28))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	full.add_child(scroll)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = width
	body.add_theme_constant_override("separation", 12)
	if centered:
		var align := CenterContainer.new()
		scroll.add_child(align)
		align.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		align.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Industrial.panel(Color("#101517f8"), Industrial.EDGE, 3))
		align.add_child(panel)
		panel.add_child(body)
	else:
		scroll.add_child(body)
		body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_screens[key] = full
	_page_margins[key] = full
	_page_scrolls[key] = scroll
	_page_bodies[key] = body
	_page_widths[key] = width
	return body

func _text(parent: Control, text: String, size := 16, color := Industrial.IVORY, strong := false) -> Label:
	var label := Industrial.label(text, size, color, strong)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, run: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		run.call())
	parent.add_child(button)
	_mobile_buttons.append(button)
	return button

func _line(parent: Control, title: String, text := "") -> LineEdit:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	parent.add_child(box)
	_text(box, title, 14, Industrial.MUTED)
	var input := LineEdit.new()
	input.text = text
	input.custom_minimum_size.y = 38
	box.add_child(input)
	_mobile_inputs.append(input)
	return input

func _rule(parent: Control) -> void:
	var bar := ColorRect.new()
	bar.custom_minimum_size.y = 2
	bar.color = Industrial.EDGE
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)

func _build_menu() -> void:
	var body := _page("menu", 336)
	_text(body, "LAN CO-OP SURVIVAL HORROR", 13, Industrial.AMBER, true)
	_text(body, "SIGNAL\nLOST", 68, Industrial.IVORY, true).add_theme_constant_override("line_spacing", -13)
	_text(body, "Restore the signal. Get your crew out.", 16, Industrial.MUTED)
	_rule(body)
	_focus.menu = _button(body, "Host Game", func(): open_route("host"))
	_button(body, "Join Game", func(): open_route("join"))
	_button(body, "Solo Practice", _start_solo_practice)
	_button(body, "How to Play", _open_how_to_play)
	_button(body, "Settings", func(): _open_settings())
	_button(body, "Exit Game", func(): get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST))

func _start_solo_practice() -> void:
	if session.peer != null:
		return
	var player_name := _name_field.text.strip_edges()
	if player_name.is_empty():
		player_name = "Solo"
	_host_loopback = true
	endpoint = "127.0.0.1"
	session.host_game(player_name, "127.0.0.1", port, true)

func _build_connection(host: bool) -> void:
	var key := "host" if host else "join"
	var body := _page(key, 360 if host else 440)
	_text(body, "LOCAL NETWORK", 13, Industrial.AMBER, true)
	_text(body, "Host Session" if host else "Join Session", 43, Industrial.IVORY, true)
	_text(body, "Create a lobby on this network." if host else "Join a nearby expedition or enter the host IP manually.", 15, Industrial.MUTED)
	_rule(body)
	if not host:
		var disc_hdr := HBoxContainer.new()
		disc_hdr.add_theme_constant_override("separation", 10)
		var disc_title := _text(disc_hdr, "NEARBY EXPEDITIONS", 13, Industrial.AMBER, true)
		disc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var refresh_btn := Button.new()
		refresh_btn.text = "Refresh"
		refresh_btn.custom_minimum_size = Vector2(92, 32)
		refresh_btn.pressed.connect(func():
			_discovery_started_ms = Time.get_ticks_msec()
			session.refresh_discovery()
			_update_discovered_list())
		disc_hdr.add_child(refresh_btn)
		_join_refresh = refresh_btn
		body.add_child(disc_hdr)
		_discovery_status = _text(body, "Searching local network…", 13, Industrial.MUTED)
		_discovery_list = VBoxContainer.new()
		_discovery_list.add_theme_constant_override("separation", 8)
		body.add_child(_discovery_list)
		_rule(body)
		_text(body, "MANUAL CONNECTION", 13, Industrial.AMBER, true)
	var name_field := _line(body, "Player name", "Player")
	name_field.max_length = 24
	var ip := _line(body, "Listen address" if host else "Host IP, IP:port, or Connection Code", "0.0.0.0" if host else "")
	ip.placeholder_text = "192.168.1.24 or 100.x.y.z" if host else "192.168.1.24:31853 or SL1-..."
	if host:
		_text(body, "0.0.0.0 listens on LAN Wi-Fi and Tailscale interfaces.", 13, Industrial.MUTED)
	else:
		_text(body, "Paste an IP:port, SL1- code, or enter IP and UDP port below.", 13, Industrial.MUTED)
	var port_field := _line(body, "UDP port", str(port))
	port_field.max_length = 5
	port_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	var notice := _text(body, "", 15, Industrial.AMBER)
	var progress: Label = null
	if not host:
		progress = _text(body, "", 13, Industrial.GREEN)
		progress.visible = false
		_join_progress = progress
	var submit := _button(body, "Create Lobby" if host else "Connect", func(): _submit(host))
	if not host:
		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		_join_retry_btn = Button.new()
		_join_retry_btn.text = "Retry"
		_join_retry_btn.custom_minimum_size = Vector2(96, 36)
		_join_retry_btn.visible = false
		_join_retry_btn.pressed.connect(func(): _submit(false))
		act_row.add_child(_join_retry_btn)
		_join_cancel_btn = Button.new()
		_join_cancel_btn.text = "Cancel"
		_join_cancel_btn.custom_minimum_size = Vector2(96, 36)
		_join_cancel_btn.visible = false
		_join_cancel_btn.pressed.connect(func():
			if session.peer != null and not session.admitted:
				session.leave("Connection canceled."))
		act_row.add_child(_join_cancel_btn)
		body.add_child(act_row)
		_join_diag_panel = _build_diag_panel(body, false)
	else:
		_host_diag_panel = _build_diag_panel(body, true)
	_button(body, "Back / Cancel", _back)
	_focus[key] = name_field
	port_field.text_submitted.connect(func(_value): _submit(host))
	if host:
		_name_field = name_field
		_host_ip = ip
		_host_port = port_field
		_host_status = notice
		_host_submit = submit
	else:
		_join_name = name_field
		_join_ip = ip
		_join_port = port_field
		_join_status = notice
		_join_submit = submit
		ip.text_changed.connect(_on_join_endpoint_changed)
		port_field.text_changed.connect(func(_v: String): _join_port_edited = true)

func open_route(next: String) -> void:
	if next == "join":
		_join_name.text = _name_field.text
		_join_port_edited = false
	elif route == "join" and next == "host":
		_name_field.text = _join_name.text
	route = next
	refresh()

func _on_join_endpoint_changed(raw: String) -> void:
	if _join_port_edited or _join_port == null:
		return
	var clean := raw.strip_edges()
	if clean.to_upper().begins_with("SL") or clean.contains(":"):
		var parsed := Endpoint.parse(clean, port, -1)
		if parsed.ok:
			_join_port.text = str(int(parsed.port))

func _submit(host: bool) -> void:
	if is_mobile_ui() and DisplayServer.get_name() != "headless" and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	if session.peer != null:
		return
	var field := _host_port if host else _join_port
	var port_text := field.text.strip_edges()
	port = port_text.to_int() if port_text.is_valid_int() else 0
	if host:
		var bind := _host_ip.text.strip_edges()
		_host_loopback = bind.begins_with("127.") or bind == "::1"
		endpoint = bind if _host_loopback else _lan_ip(bind)
		session.host_game(_name_field.text, bind, port, development)
	else:
		if port < 1 or port > 65535:
			session.join_game(_join_name.text, _join_ip.text.strip_edges(), port)
			return
		var parsed := Endpoint.parse(_join_ip.text, port, port if _join_port_edited else -1)
		if parsed.ok:
			endpoint = str(parsed.ip)
			port = int(parsed.port)
			_join_port.text = str(port)
			_join_port_edited = false
			session.join_game(_join_name.text, endpoint, port)
		else:
			session.join_endpoint(_join_name.text, _join_ip.text, port, port if _join_port_edited else -1)

static func is_tailscale_ip(ip: String) -> bool:
	var parts := ip.split(".")
	if parts.size() != 4 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return false
	return parts[0].to_int() == 100 and parts[1].to_int() >= 64 and parts[1].to_int() <= 127

static func _is_rfc1918(ip: String) -> bool:
	var parts := ip.split(".")
	if parts.size() != 4 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return false
	var a := parts[0].to_int()
	var b := parts[1].to_int()
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31)

static func _lan_ip(bind: String = "") -> String:
	if bind.is_valid_ip_address() and bind not in ["0.0.0.0", "::"] and not bind.begins_with("127.") and bind != "::1":
		return bind
	if bind.begins_with("127.") or bind == "::1":
		return ""
	for ip in IP.get_local_addresses():
		if _is_rfc1918(ip):
			return ip
	for ip in IP.get_local_addresses():
		if ip.contains(".") and not ip.begins_with("127.") and not ip.begins_with("169.254.") and ip != "0.0.0.0" and not is_tailscale_ip(ip):
			return ip
	return _tailscale_ip()

static func _tailscale_ip() -> String:
	for ip in IP.get_local_addresses():
		if is_tailscale_ip(ip):
			return ip
	return ""

func _build_lobby() -> void:
	var page := _page("lobby", 380)
	# Two columns when the window is wide enough, otherwise cards sit underneath.
	_lobby_columns = GridContainer.new()
	_lobby_columns.add_theme_constant_override("h_separation", 26)
	_lobby_columns.add_theme_constant_override("v_separation", 14)
	page.add_child(_lobby_columns)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 380
	body.add_theme_constant_override("separation", 10)
	_lobby_columns.add_child(body)
	environment_select = EnvironmentSelect.new()
	environment_select.picked.connect(func(id: int):
		if audio != null:
			audio.play_ui("ui_click")
		session.select_environment(id)
		refresh())
	_lobby_columns.add_child(environment_select)
	var fit := func():
		var mobile := is_mobile_ui()
		var col_breakpoint := 720.0 if mobile else 820.0
		_lobby_columns.columns = 2 if (size.x - float(_last_insets.left) - float(_last_insets.right)) >= col_breakpoint else 1
	resized.connect(fit)
	fit.call()
	_lobby_environment = _text(body, "", 13, Industrial.AMBER, true)
	_text(body, "Session Lobby", 40, Industrial.IVORY, true)
	_text(body, "Recover signal fragments. Rescue captured crew and reach extraction.", 16, Industrial.MUTED)
	_crew_count = _text(body, "", 17, Industrial.GREEN, true)
	_rule(body)
	_roster = VBoxContainer.new()
	_roster.add_theme_constant_override("separation", 2)
	_roster_scroll = ScrollContainer.new()
	_roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var roster_backing := PanelContainer.new()
	roster_backing.add_theme_stylebox_override("panel", Industrial.panel(Color("#0c1113fa"), Industrial.EDGE))
	body.add_child(roster_backing)
	roster_backing.add_child(_roster_scroll)
	_roster_scroll.add_child(_roster)
	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 8)
	_lan_address = _line(addr_row, "Session address  ·  share with crew")
	_lan_address.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_address.editable = false
	var copy_btn := Button.new()
	copy_btn.text = "Copy Address"
	copy_btn.custom_minimum_size = Vector2(118, 38)
	copy_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	copy_btn.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		DisplayServer.clipboard_set(_lan_address.text)
		_copy_hint.text = "Copied %s to clipboard." % _lan_address.text)
	addr_row.add_child(copy_btn)
	body.add_child(addr_row)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	_lan_code = _line(code_row, "Connection code (offline)")
	_lan_code.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_code.editable = false
	_copy_code_btn = Button.new()
	_copy_code_btn.text = "Copy Code"
	_copy_code_btn.custom_minimum_size = Vector2(118, 38)
	_copy_code_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	_copy_code_btn.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		if not _lan_code.text.is_empty():
			DisplayServer.clipboard_set(_lan_code.text)
			_copy_hint.text = "Copied %s to clipboard." % _lan_code.text)
	code_row.add_child(_copy_code_btn)
	body.add_child(code_row)
	_tailscale_row = HBoxContainer.new()
	_tailscale_row.add_theme_constant_override("separation", 8)
	_tailscale_address = _text(_tailscale_row, "", 13, Industrial.GREEN)
	_tailscale_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tailscale_code_btn = Button.new()
	_tailscale_code_btn.text = "Copy Virtual Code"
	_tailscale_code_btn.custom_minimum_size = Vector2(138, 32)
	_tailscale_code_btn.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		if not _tailscale_code_value.is_empty():
			DisplayServer.clipboard_set(_tailscale_code_value)
			_copy_hint.text = "Copied virtual LAN code %s." % _tailscale_code_value)
	_tailscale_row.add_child(_tailscale_code_btn)
	_tailscale_row.visible = false
	body.add_child(_tailscale_row)
	_copy_hint = _text(body, "", 13, Industrial.AMBER)
	_protocol_badge = _text(body, "", 13, Industrial.MUTED)
	_protocol_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	_protocol_badge.gui_input.connect(_on_protocol_badge_input)
	_lobby_status = _text(body, "", 14, Industrial.MUTED)
	_host_diag_summary = _text(body, "", 12, Industrial.MUTED)
	_host_diag_summary.visible = false
	var lobby_diag_row := HBoxContainer.new()
	lobby_diag_row.add_theme_constant_override("separation", 8)
	var lobby_copy_diag := Button.new()
	lobby_copy_diag.text = "Copy Diagnostics"
	lobby_copy_diag.custom_minimum_size = Vector2(146, 32)
	lobby_copy_diag.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		DisplayServer.clipboard_set(session.export_diagnostics(false))
		_copy_hint.text = "Copied redacted diagnostics to clipboard.")
	lobby_diag_row.add_child(lobby_copy_diag)
	_lobby_details_btn = Button.new()
	_lobby_details_btn.text = "Troubleshooting Details"
	_lobby_details_btn.custom_minimum_size = Vector2(180, 32)
	_lobby_details_btn.pressed.connect(func():
		_lobby_details_label.visible = not _lobby_details_label.visible)
	lobby_diag_row.add_child(_lobby_details_btn)
	body.add_child(lobby_diag_row)
	_lobby_details_label = _text(body, "", 12, Industrial.MUTED)
	_lobby_details_label.visible = false
	_start_hint = _text(body, "", 14, Industrial.AMBER)
	start_button = _button(body, "Start Expedition", func(): session.start_game())
	_button(body, "How to Play", _open_how_to_play)
	_button(body, "Leave Session", func(): session.leave())
	_focus.lobby = _lan_address

func _build_initialization() -> void:
	var body := _page("initialization", 380, true)
	_text(body, "Establishing Signal", 35, Industrial.IVORY, true)
	_init_status = _text(body, "", 16, Industrial.MUTED)
	_focus.initialization = _button(body, "Leave Session", func(): session.leave())

func _build_results() -> void:
	var body := _page("results", 480, true)
	_text(body, "EXPEDITION REPORT", 13, Industrial.AMBER, true)
	_result_heading = _text(body, "", 45, Industrial.IVORY, true)
	_result_reason = _text(body, "", 16, Industrial.MUTED)
	_rule(body)
	_result_stats = _text(body, "", 16)
	_result_rows = VBoxContainer.new()
	body.add_child(_result_rows)
	_result_wait = _text(body, "", 15, Industrial.MUTED)
	return_button = _button(body, "Return to Lobby", func(): session.return_to_lobby())
	_focus.results = _button(body, "Leave Session", func(): session.leave())

func _build_pause() -> void:
	var body := _page("pause", 330, true)
	_text(body, "Expedition Menu", 34, Industrial.IVORY, true)
	_text(body, "The round continues while this menu is open.", 15, Industrial.MUTED)
	_focus.pause = _button(body, "Resume", _toggle_pause)
	_button(body, "How to Play", _open_how_to_play)
	_button(body, "Settings", _open_settings)
	_button(body, "Leave Session", func(): session.leave())

func _build_how_to_play() -> void:
	var body := _page("howtoplay", 640, true)
	body.add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	_text(title_box, "SURVIVAL MANUAL", 12, Industrial.AMBER, true)
	_text(title_box, "How to Play", 34, Industrial.IVORY, true)
	var top_back := Button.new()
	top_back.text = "Back"
	top_back.custom_minimum_size = Vector2(90, 38)
	top_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_back.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		_back())
	header.add_child(top_back)
	_focus.howtoplay = top_back
	_rule(body)
	_text(body, "Objective & Rounds (8:00 Limit)", 16, Industrial.AMBER, true)
	_text(body, "Restore required signal fragments (3 for 2–5 players, 4 for 6–7, 5 for 8–10) across terminals and relays, then reach the extraction bulkhead.\n• Terminals (6 s): Hold E to repair.   ·   Cooperative Relay: 18 s solo on one pad, or 6 s with two crew on both pads.\n• Outcomes: All Escaped (Victory), Partial Escape, No Survivors (Defeat), or Time Expired.", 14)
	_text(body, "Controls, Flashlight & Threats", 16, Industrial.AMBER, true)
	_controls_manual = _text(body, "• Move: WASD / Arrows   ·   Sprint: Hold Shift (emits noise heard by the Hunter outside sanctuary).\n• Flashlight: Press F (120 s battery; warning at 15 s). Two 10 s facility blackouts dim lights and shift ambience.\n• Hunter & Rescue: Patrols, investigates noise, and pursues on sight. Captured crew have 45 s for a held 3 s E rescue.\n• Dynamic Shortcut: Safety-checked shutter opens at 75 s and closes at 210 s without blocking players, objectives, or exit.", 14)
	_text(body, "Hosting & Joining (LAN Wi-Fi / Tailscale)", 16, Industrial.AMBER, true)
	_text(body, "• Host Game: Keep listen address 0.0.0.0 and UDP port 31853, create lobby, and share your LAN (192.168.x / 10.x) or virtual LAN / Tailscale (100.x) address.\n• Join Game: Enter the host IP and port 31853. All peers must match flags (default v5, --compact-snapshots v7, or --reference v4).\n• Use Solo Practice on the title screen to inspect controls and objectives solo.", 14)

func _build_settings() -> void:
	var body := _page("settings", 390, true)
	_text(body, "Settings", 42, Industrial.IVORY, true)
	_prefs.load(PREFS)
	_text(body, "Lighting quality", 15, Industrial.MUTED)
	var graphics := OptionButton.new()
	graphics.custom_minimum_size.y = 42
	graphics.add_item("Balanced")
	graphics.add_item("Low")
	body.add_child(graphics)
	var low := OS.get_cmdline_user_args().has("--low-lighting") or bool(_prefs.get_value("display", "low", false))
	graphics.select(int(low))
	_set_quality(low)
	graphics.item_selected.connect(func(i: int):
		_set_quality(i == 1)
		_save_preference("low", i == 1))
	_window_mode_label = _text(body, "Window mode", 15, Industrial.MUTED)
	var mode := OptionButton.new()
	_window_mode_option = mode
	mode.custom_minimum_size.y = 42
	mode.add_item("Windowed")
	mode.add_item("Fullscreen")
	body.add_child(mode)
	var graphical := DisplayServer.get_name() != "headless"
	mode.disabled = not graphical
	if graphical:
		mode.select(int(get_window().mode == Window.MODE_FULLSCREEN))
		mode.item_selected.connect(func(i: int): get_window().mode = Window.MODE_FULLSCREEN if i == 1 else Window.MODE_WINDOWED)
	var interpolate := CheckButton.new()
	interpolate.text = "Interpolate remote movement"
	interpolate.button_pressed = bool(_prefs.get_value("display", "interpolate", true))
	view.interpolate_remote = interpolate.button_pressed
	interpolate.toggled.connect(func(enabled: bool):
		view.interpolate_remote = enabled
		_save_preference("interpolate", enabled))
	body.add_child(interpolate)
	var background := CheckButton.new()
	_background_toggle = background
	background.text = "Stable background play (VSync off)"
	background.tooltip_text = "Applies while hosting, or to a guest whose window is unfocused. Off can freeze a hidden window."
	background_hosting = bool(_prefs.get_value("display", "background_hosting", true))
	background.button_pressed = background_hosting
	background.toggled.connect(func(enabled: bool):
		background_hosting = enabled
		_save_preference("background_hosting", enabled)
		host_pacing_changed.emit())
	body.add_child(background)
	_rule(body)
	var master_val := float(_prefs.get_value("audio", "master", 0.85))
	var sfx_val := float(_prefs.get_value("audio", "sfx", 0.85))
	var ambient_val := float(_prefs.get_value("audio", "ambient", 0.70))
	var mute_val := bool(_prefs.get_value("audio", "mute", false))
	var audio_state := {"master": master_val, "sfx": sfx_val, "ambient": ambient_val, "mute": mute_val}
	var push_audio := func():
		if audio != null:
			audio.apply_settings(audio_state.master, audio_state.sfx, audio_state.ambient, audio_state.mute)
	push_audio.call()
	_add_audio_slider(body, "Master volume", master_val, func(v: float):
		audio_state.master = v
		_save_audio_pref("master", v)
		push_audio.call())
	_add_audio_slider(body, "Effects volume", sfx_val, func(v: float):
		audio_state.sfx = v
		_save_audio_pref("sfx", v)
		push_audio.call())
	_add_audio_slider(body, "Ambience volume", ambient_val, func(v: float):
		audio_state.ambient = v
		_save_audio_pref("ambient", v)
		push_audio.call())
	var mute_toggle := CheckButton.new()
	mute_toggle.text = "Mute all audio"
	mute_toggle.button_pressed = mute_val
	mute_toggle.toggled.connect(func(on: bool):
		audio_state.mute = on
		_save_audio_pref("mute", on)
		push_audio.call())
	body.add_child(mute_toggle)
	_rule(body)
	var tel_toggle := CheckButton.new()
	tel_toggle.text = "Record local LAN telemetry"
	tel_toggle.button_pressed = bool(_prefs.get_value("telemetry", "record", false))
	tel_toggle.toggled.connect(func(on: bool):
		if DisplayServer.get_name() != "headless":
			_prefs.set_value("telemetry", "record", on)
			_prefs.save(PREFS)
		lan_telemetry_changed.emit(on))
	body.add_child(tel_toggle)
	var copy_tel := _button(body, "Copy Latest Telemetry JSON", _copy_latest_telemetry)
	copy_tel.tooltip_text = "Copies newest user://lan-telemetry JSON report to clipboard."
	_telemetry_status = _text(body, "", 13, Industrial.MUTED)
	_telemetry_status.visible = false
	var wire_box := VBoxContainer.new()
	wire_box.add_theme_constant_override("separation", 4)
	_wire_dev_row = wire_box
	_wire_dev_toggle = CheckButton.new()
	_wire_dev_toggle.text = "Compact snapshots (Protocol v7 · dev test)"
	_wire_dev_toggle.button_pressed = session.compact_snapshots
	_wire_dev_toggle.toggled.connect(func(on: bool):
		if session.round_state.phase == Session.RoundState.Phase.LOBBY or session.peer == null:
			session.compact_snapshots = on
			refresh())
	wire_box.add_child(_wire_dev_toggle)
	wire_box.visible = development
	body.add_child(wire_box)
	_rule(body)
	_settings_controls = _text(body, "WASD / arrows   Move\nShift   Sprint\nE   Repair, rescue, extract\nF   Flashlight\nEsc   Expedition menu", 16)
	_focus.settings = graphics
	_button(body, "Back", _back)

func _add_audio_slider(parent: Control, title: String, initial: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Industrial.label(title, 15, Industrial.MUTED)
	label.custom_minimum_size.x = 132
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = clampf(initial, 0.0, 1.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	row.add_child(slider)

func _save_audio_pref(key: String, value: Variant) -> void:
	if DisplayServer.get_name() != "headless":
		_prefs.set_value("audio", key, value)
		_prefs.save(PREFS)

func _set_quality(low: bool) -> void:
	view.set_low_lighting(low)

func _save_preference(key: String, value: Variant) -> void:
	if DisplayServer.get_name() != "headless":
		_prefs.set_value("display", key, value)
		_prefs.save(PREFS)

func _open_settings() -> void:
	_modal_return = "pause" if session.playing else ""
	modal = "settings"
	refresh()

func _open_how_to_play() -> void:
	_modal_return = "pause" if session.playing else ""
	modal = "howtoplay"
	refresh()

func _toggle_pause() -> void:
	modal = "pause" if modal.is_empty() else ""
	refresh()

func _back() -> void:
	if is_mobile_ui() and DisplayServer.get_name() != "headless" and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	if modal in ["settings", "howtoplay"]:
		modal = _modal_return if session.playing else ""
		_modal_return = ""
	elif modal == "pause":
		modal = ""
	elif screen in ["host", "join"]:
		route = "menu"
		if session.peer != null and not session.admitted:
			session.leave("Connection canceled.")
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	if session.playing and modal.is_empty():
		_toggle_pause()
	elif not modal.is_empty() or screen in ["host", "join"]:
		_back()
	else:
		return
	get_viewport().set_input_as_handled()

func refresh() -> void:
	var phase := session.round_state.phase
	var next := route
	match phase:
		Session.RoundState.Phase.WORLD_INITIALIZATION: next = "initialization"
		Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE: next = "hud"
		Session.RoundState.Phase.ROUND_ENDED: next = "results"
		_:
			if session.admitted or session.hosting:
				next = "lobby"
			elif screen in ["lobby", "hud", "results", "initialization"]:
				modal = ""
	if next == "results" or next == "initialization" or (modal == "pause" and next != "hud"):
		modal = ""
	var shown := modal if not modal.is_empty() else next
	_backdrop.visible = next in ["menu", "host", "join", "lobby", "initialization"]
	hud.visible = shown == "hud"
	for key in _screens:
		_screens[key].visible = key == shown
	var has_status := session.status != "Choose Host or Join."
	_host_status.text = session.status if route == "host" and has_status else ""
	_join_status.text = session.status if route == "join" and has_status else ""
	_host_status.visible = not _host_status.text.is_empty()
	_join_status.visible = not _join_status.text.is_empty()
	_update_connect_diagnostics()
	_host_submit.disabled = session.peer != null
	_join_submit.disabled = session.peer != null
	start_button.visible = session.hosting
	start_button.disabled = not session.can_start()
	_start_hint.visible = session.hosting and start_button.disabled
	var minimum := session.minimum_players()
	_start_hint.text = "Need %d more to start." % maxi(0, minimum - session.roster.size()) if session.roster.size() < minimum else "Waiting for connections to finish."
	_init_status.text = session.status
	if next == "lobby":
		_update_lobby(minimum)
	if next == "results":
		_update_results()
	if shown == "join" and session.peer == null:
		if not session.discovery.scanning():
			_discovery_started_ms = Time.get_ticks_msec()
		session.set_discovery_scanning(true)
		_update_discovered_list()
	else:
		session.set_discovery_scanning(false)
	if screen != shown:
		screen = shown
		if shown == "results" and session.hosting:
			return_button.grab_focus.call_deferred()
		elif _focus.has(shown):
			(_focus[shown] as Control).grab_focus.call_deferred()
		elif get_viewport().gui_get_focus_owner() != null:
			get_viewport().gui_get_focus_owner().release_focus()
	if hud.visible:
		hud.update_readout(Time.get_ticks_msec())
	if touch_controls != null:
		var now_ms := Time.get_ticks_msec()
		var active_play := hud.visible and modal.is_empty() and is_mobile_ui() and hud.local_player_active()
		var lamp_state := hud.current_lamp_state(now_ms)
		touch_controls.set_active_context(active_play, hud.prompt.text if hud.visible else "", bool(lamp_state.on), bool(lamp_state.low))

func _on_protocol_badge_input(event: InputEvent) -> void:
	if not is_mobile_ui() or not (session.hosting or session.admitted) or session.round_state.phase != Session.RoundState.Phase.LOBBY:
		return
	var tapped: bool = (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if not tapped:
		return
	var now := Time.get_ticks_msec()
	if now - _protocol_tap_ms > 2500:
		_protocol_taps = 0
	_protocol_tap_ms = now
	_protocol_taps += 1
	if _protocol_taps >= 5:
		_protocol_taps = 0
		session.compact_snapshots = not session.compact_snapshots
		refresh()

func _copy_latest_telemetry() -> void:
	var tel_dir := ProjectSettings.globalize_path("user://lan-telemetry")
	var dir := DirAccess.open(tel_dir)
	if dir == null:
		_telemetry_status.text = "No telemetry saved yet (%s)." % tel_dir
		_telemetry_status.visible = true
		return
	var latest := ""
	var latest_mtime := -1
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if fname.ends_with(".json"):
			var full := tel_dir.path_join(fname)
			var mtime := FileAccess.get_modified_time(full)
			if mtime >= latest_mtime:
				latest_mtime = mtime
				latest = full
		fname = dir.get_next()
	dir.list_dir_end()
	if latest.is_empty():
		_telemetry_status.text = "No telemetry JSON found in %s." % tel_dir
		_telemetry_status.visible = true
		return
	var contents := FileAccess.get_file_as_string(latest)
	DisplayServer.clipboard_set(contents)
	_telemetry_status.text = "Copied %s (%d B)." % [latest.get_file(), contents.length()]
	_telemetry_status.visible = true

func _update_lobby(minimum: int) -> void:
	_lobby_environment.text = Environments.profile(session.environment_id()).title.to_upper()
	environment_select.show_state(session.environment_id(), session.hosting, session.allow_environment_previews)
	_crew_count.text = "%02d / 10 CREW   ·   %d–10 players%s" % [session.roster.size(), minimum, "  (development)" if session.development else ""]
	_lobby_status.text = session.status if session.hosting else "Connected to host · the host chooses the environment"
	if not session.hosting and not Environments.allows(session.environment_id(), session.allow_environment_previews):
		_lobby_status.text = "The host chose a preview this build has not enabled. Restart with --development."
	var address := endpoint
	if session.hosting and address.is_empty():
		address = _lan_ip()
	var socket := "[%s]:%d" % [address, port] if address.contains(":") else "%s:%d" % [address, port]
	_lan_address.text = socket if not address.is_empty() else "No LAN address detected"
	var code := Endpoint.encode_code(address, port) if not address.is_empty() else ""
	_lan_code.text = code
	_copy_code_btn.disabled = code.is_empty()
	var ts_ip := _tailscale_ip() if session.hosting and not _host_loopback else ""
	_tailscale_row.visible = not ts_ip.is_empty() and ts_ip != address
	_tailscale_address.text = "Virtual LAN / CGNAT: %s:%d" % [ts_ip, port] if _tailscale_row.visible else ""
	_tailscale_code_value = Endpoint.encode_code(ts_ip, port) if _tailscale_row.visible else ""
	_tailscale_code_btn.visible = not _tailscale_code_value.is_empty()
	_protocol_badge.text = session.protocol_label()
	if session.hosting and _host_loopback:
		_lobby_status.text = "Solo Practice / loopback only · this device" if session.development else "Loopback only · this device"
	if _host_diag_summary != null:
		if session.hosting:
			var hd := session.host_diagnostics()
			var disc_str := "LAN Discovery UDP %d active" % session.discovery.discovery_port if bool(hd.discovery_active) else (
				"LAN Discovery inactive (%s)" % str(hd.discovery_error) if not str(hd.discovery_error).is_empty() else "LAN Discovery disabled"
			)
			var methods := "Loopback only" if _host_loopback else "LAN Discovery, Connection Code, Direct IP%s" % (", Virtual LAN" if _tailscale_row.visible else "")
			_host_diag_summary.text = "Bind %s:%d · %s · Status: %s\nMethods: %s" % [
				str(hd.bind_address), int(hd.port), disc_str, str(hd.lobby_state), methods
			]
			_host_diag_summary.visible = true
			if _lobby_details_label != null:
				_lobby_details_label.text = "\n".join(ConnectionDiagnostics.platform_guidance(OS.get_name(), _tailscale_row.visible))
		else:
			_host_diag_summary.visible = false
			if _lobby_details_label != null:
				_lobby_details_label.visible = false
	_clear_rows(_roster)
	_roster_scroll.custom_minimum_size.y = clampi(session.roster.size() * 25, 50, 150)
	var ids := session.roster.keys()
	ids.sort()
	for id in ids:
		_row(_roster, str(session.roster[id]), "HOST" if id == 1 else "CONNECTED", Industrial.GREEN)

func _update_results() -> void:
	var summary := session.complete_summary
	var outcome := session.round_state.outcome
	var titles := {
		Session.RoundState.Outcome.VICTORY: ["Victory", Industrial.GREEN],
		Session.RoundState.Outcome.PARTIAL_ESCAPE: ["Partial Escape", Industrial.AMBER],
		Session.RoundState.Outcome.DEFEAT: ["Defeat", Industrial.DANGER],
		Session.RoundState.Outcome.TIME_EXPIRED: ["Time Expired", Industrial.DANGER],
	}
	var card: Array = titles.get(outcome, ["Round Complete", Industrial.IVORY])
	_result_heading.text = card[0]
	_result_heading.add_theme_color_override("font_color", card[1])
	_result_reason.text = str(summary.get("reason", session.status))
	_result_stats.text = ""
	_clear_rows(_result_rows)
	if not summary.is_empty():
		var elapsed := int(summary.get("elapsed_ms", 0)) / 1000
		_result_stats.text = "Signal %d/%d   ·   Escaped %d/%d   ·   %02d:%02d" % [
			summary.fragments, summary.required, summary.escaped, summary.total, elapsed / 60, elapsed % 60]
		var names := session.signal_round.locked_names if session.signal_round != null else session.roster
		var rows: Dictionary = summary.get("rows", {})
		var ids := rows.keys()
		ids.sort()
		for id in ids:
			var detail: Array = rows[id]
			var escaped: bool = detail[0] == Session.Hunter.Status.ESCAPED
			var reason := str(SignalRound.REASON_TEXT.get(detail[1], ""))
			if reason.is_empty():
				reason = "Extracted" if escaped else "Did not escape"
			_row(_result_rows, str(names.get(id, "Crew member")), reason, Industrial.GREEN if escaped else Industrial.MUTED)
	return_button.visible = session.hosting
	_result_wait.visible = not session.hosting
	_result_wait.text = "Waiting for the host to return to the lobby."

func _clear_rows(box: VBoxContainer) -> void:
	for node in box.get_children():
		box.remove_child(node)
		node.queue_free()

func _row(box: VBoxContainer, title: String, right: String, color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var name_label := Industrial.label(title, 16)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.tooltip_text = title
	row.add_child(name_label)
	var state := Industrial.label(right, 14, color)
	row.add_child(state)

func _update_discovered_list() -> void:
	if _discovery_list == null or _discovery_status == null:
		return
	_clear_rows(_discovery_list)
	var items := session.discovered_sessions()
	if items.is_empty():
		var elapsed := Time.get_ticks_msec() - _discovery_started_ms
		_discovery_status.text = "Searching local network…" if elapsed < 2000 else "No expeditions found nearby. Tap Refresh or use Manual Connection."
		return
	_discovery_status.text = "%d nearby expedition(s) found." % items.size()
	var local_wire := session._wire_version()
	for entry in items:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Industrial.panel(Industrial.SURFACE, Industrial.EDGE))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		var profile := Environments.profile(int(entry.get("environment", 0)))
		var env_name := profile.title if profile != null else "Facility"
		var title := Industrial.label("%s  ·  %s" % [str(entry.get("host_name", "Host")), env_name], 15, Industrial.IVORY, true)
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(title)
		var wire := int(entry.get("wire_version", 0))
		var st := int(entry.get("state", LanDiscovery.LobbyState.OPEN))
		var compatible := wire == local_wire
		var joinable := compatible and st == LanDiscovery.LobbyState.OPEN
		var state_text := "Open"
		var state_color := Industrial.GREEN
		if not compatible:
			state_text = "Incompatible (v%d)" % wire
			state_color = Industrial.DANGER
		elif st == LanDiscovery.LobbyState.FULL:
			state_text = "Full"
			state_color = Industrial.AMBER
		elif st == LanDiscovery.LobbyState.IN_GAME:
			state_text = "In Round"
			state_color = Industrial.AMBER
		var rtt_suffix := " · %d ms" % int(entry.probe_rtt_ms) if entry.has("probe_rtt_ms") else ""
		var meta := Industrial.label("%d/%d players · %s%s" % [int(entry.get("players", 1)), int(entry.get("capacity", 10)), state_text, rtt_suffix], 13, state_color)
		info.add_child(meta)
		row.add_child(info)
		var join_btn := Button.new()
		join_btn.text = "Join" if joinable else state_text
		join_btn.disabled = not joinable or session.peer != null
		join_btn.custom_minimum_size = Vector2(88, 36 if not is_mobile_ui() else 44)
		var captured_entry := entry.duplicate()
		join_btn.pressed.connect(func(): _join_discovered(captured_entry))
		row.add_child(join_btn)
		card.add_child(row)
		_discovery_list.add_child(card)

func _join_discovered(entry: Dictionary) -> void:
	if session.peer != null:
		return
	var ip := str(entry.get("ip", "")).strip_edges()
	var game_port := int(entry.get("port", 0))
	if not ip.is_valid_ip_address() or game_port < 1 or game_port > 65535:
		return
	if _join_ip != null:
		_join_ip.text = ip
	if _join_port != null:
		_join_port.text = str(game_port)
	var player_name := _join_name.text.strip_edges() if _join_name != null else ""
	if player_name.is_empty():
		player_name = "Player"
		if _join_name != null:
			_join_name.text = player_name
	endpoint = ip
	port = game_port
	session.join_game(player_name, ip, game_port)

func _build_diag_panel(parent: Control, host: bool) -> VBoxContainer:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 6)
	panel.visible = false
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	var copy_diag := Button.new()
	copy_diag.text = "Copy Diagnostics"
	copy_diag.custom_minimum_size = Vector2(146, 34)
	var details_btn := Button.new()
	details_btn.text = "Troubleshooting Details"
	details_btn.custom_minimum_size = Vector2(180, 34)
	var details_lbl := _text(panel, "", 12, Industrial.MUTED)
	details_lbl.visible = false
	var copy_hint := _text(panel, "", 12, Industrial.GREEN)
	copy_hint.visible = false
	copy_diag.pressed.connect(func():
		if audio != null:
			audio.play_ui("ui_click")
		DisplayServer.clipboard_set(session.export_diagnostics(false))
		copy_hint.text = "Copied redacted diagnostics to clipboard."
		copy_hint.visible = true)
	details_btn.pressed.connect(func():
		details_lbl.visible = not details_lbl.visible)
	btn_row.add_child(copy_diag)
	btn_row.add_child(details_btn)
	panel.add_child(btn_row)
	parent.add_child(panel)
	if host:
		_host_details_btn = details_btn
		_host_details_label = details_lbl
	else:
		_join_details_btn = details_btn
		_join_details_label = details_lbl
		_join_diag_copy_hint = copy_hint
	return panel

func _update_connect_diagnostics() -> void:
	var diag := session.last_diagnostic
	var has_diag := not diag.is_empty() and int(diag.get("category", 0)) != ConnectionDiagnostics.Category.NONE
	if _join_progress != null:
		var connecting := route == "join" and session.peer != null and not session.admitted
		_join_progress.visible = connecting
		if connecting:
			_join_progress.text = ConnectionDiagnostics.stage_label(session.connection_stage)
	if _join_cancel_btn != null:
		_join_cancel_btn.visible = route == "join" and session.peer != null and not session.admitted
	if _join_retry_btn != null:
		var failed_join := route == "join" and session.peer == null and has_diag and int(diag.get("stage", 0)) == ConnectionDiagnostics.Stage.FAILED
		_join_retry_btn.visible = failed_join
	if _join_diag_panel != null:
		var show_join_diag := route == "join" and session.peer == null and has_diag
		_join_diag_panel.visible = show_join_diag
		if show_join_diag and _join_details_label != null:
			_join_details_label.text = _format_diag_details(diag)
	if _host_diag_panel != null:
		var show_host_diag := route == "host" and session.peer == null and has_diag
		_host_diag_panel.visible = show_host_diag
		if show_host_diag and _host_details_label != null:
			_host_details_label.text = _format_diag_details(diag)

static func _format_diag_details(diag: Dictionary) -> String:
	var lines := PackedStringArray([
		"Stage: %s | Category: %s | Confirmed: %s" % [
			str(diag.get("stage_label", "")),
			str(diag.get("category_name", "")),
			"yes" if bool(diag.get("confirmed", false)) else "uncertain",
		]
	])
	for c in diag.get("causes", []):
		lines.append("• Cause: %s" % str(c))
	for a in diag.get("actions", []):
		lines.append("• Action: %s" % str(a))
	for g in diag.get("guidance", []):
		lines.append("• %s" % str(g))
	return "\n".join(lines)
