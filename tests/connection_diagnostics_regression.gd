extends SceneTree

const ConnectionDiagnostics = preload("res://networking/connection_diagnostics.gd")
const Session = preload("res://networking/session.gd")
const Interface = preload("res://ui/screens/session_interface.gd")
const ArenaView = preload("res://ui/arena_view.gd")

var _passed := 0
var _failed := 0

func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_taxonomy_guidance_and_redaction()
	await _test_failure_paths_retries_and_ipv6()
	print("CONNECTION_DIAGNOSTICS passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_taxonomy_guidance_and_redaction() -> void:
	# All key error categories classify cleanly
	_check(ConnectionDiagnostics.classify_parser_error("Conflicting ports (31854 vs 31855).") == ConnectionDiagnostics.Category.CONFLICTING_PORT, "conflicting port category")
	_check(ConnectionDiagnostics.classify_parser_error("Unsupported address family in connection code.") == ConnectionDiagnostics.Category.UNSUPPORTED_ADDRESS_FAMILY, "unsupported family category")
	_check(ConnectionDiagnostics.classify_parser_error("Enter a valid IP address") == ConnectionDiagnostics.Category.INVALID_ENDPOINT, "invalid endpoint category")
	_check(ConnectionDiagnostics.classify_rejection("Protocol mismatch. Run the same project build as the host.") == ConnectionDiagnostics.Category.PROTOCOL_INCOMPATIBLE, "protocol mismatch category")
	_check(ConnectionDiagnostics.classify_rejection("The lobby is full.") == ConnectionDiagnostics.Category.LOBBY_FULL, "lobby full category")
	_check(ConnectionDiagnostics.classify_rejection("A round is in progress.") == ConnectionDiagnostics.Category.ACTIVE_ROUND, "active round category")

	# Timeout must never report firewall/NAT as confirmed
	var timeout_diag := ConnectionDiagnostics.build(
		ConnectionDiagnostics.Stage.FAILED,
		ConnectionDiagnostics.Category.CONNECTION_TIMEOUT,
		"Join timed out",
		false,
		6005,
		"join_deadline_expired",
		"Linux",
		true
	)
	_check(not bool(timeout_diag.confirmed), "timeout marked unconfirmed")
	_check("Unconfirmed" in str(timeout_diag.causes[0]), "timeout cause explicitly uncertain")
	_check(timeout_diag.guidance.size() >= 3, "Linux + Tailscale guidance included")
	for tip in timeout_diag.guidance:
		_check(not ("disable" in str(tip).to_lower()), "guidance never recommends disabling firewall")

	# Redaction strips user paths and omits IP addresses by default
	var raw_diag := ConnectionDiagnostics.build(
		ConnectionDiagnostics.Stage.FAILED,
		ConnectionDiagnostics.Category.TRANSPORT_INIT_FAILED,
		"Failed connecting to 192.168.1.44 from /home/alice/project and C:\\Users\\bob\\AppData",
		false,
		200,
		"/home/alice/secret 10.0.0.5"
	)
	var report_redacted := ConnectionDiagnostics.format_report(raw_diag, "0.9.1", 5, {"port": 31853, "bind_ok": true, "discovery_active": true}, false, "192.168.1.44:31853")
	_check(not ("alice" in report_redacted) and not ("bob" in report_redacted), "user paths redacted")
	_check(not ("192.168.1.44" in report_redacted) and not ("10.0.0.5" in report_redacted), "IP addresses redacted by default")
	_check("omitted by default" in report_redacted, "optional endpoint omitted notice present")
	var report_with_ep := ConnectionDiagnostics.format_report(raw_diag, "0.9.1", 5, {}, true, "192.168.1.44:31853")
	_check("Optional Endpoint: 192.168.1.44:31853" in report_with_ep, "optional endpoint included only when requested")

	# Phase 11C follow-up: IPv6, SL1 codes, and tokens/credentials redaction
	var priv_diag := ConnectionDiagnostics.build(
		ConnectionDiagnostics.Stage.FAILED,
		ConnectionDiagnostics.Category.TRANSPORT_INIT_FAILED,
		"Failed [2001:db8::1]:31853 and fe80::1 via SL1-AEA4-BKAB-JJ6H-QRUG token=abc123 tskey-auth-xyz",
		false,
		150,
		"Bearer my_secret_jwt password=hunter2"
	)
	var priv_report := ConnectionDiagnostics.format_report(priv_diag, "0.9.1", 5)
	_check(not ("2001:db8" in priv_report) and not ("fe80::1" in priv_report), "IPv6 addresses redacted")
	_check(not ("SL1-AEA4" in priv_report), "SL1 connection codes redacted")
	_check(not ("abc123" in priv_report) and not ("tskey-auth-xyz" in priv_report) and not ("my_secret_jwt" in priv_report) and not ("hunter2" in priv_report), "credentials and tokens redacted")

func _test_failure_paths_retries_and_ipv6() -> void:
	var h1_node := Node.new()
	h1_node.name = "Host1"
	root.add_child(h1_node)
	set_multiplayer(SceneMultiplayer.new(), h1_node.get_path())
	var s_host := Session.new()
	s_host.name = "Session"
	s_host.complete_mode = true
	s_host.discovery_enabled = true
	s_host.discovery.discovery_port = 31960
	h1_node.add_child(s_host)

	var h2_node := Node.new()
	h2_node.name = "Host2"
	root.add_child(h2_node)
	set_multiplayer(SceneMultiplayer.new(), h2_node.get_path())
	var s_host2 := Session.new()
	s_host2.name = "Session"
	s_host2.complete_mode = true
	s_host2.discovery_enabled = true
	s_host2.discovery.discovery_port = 31960
	h2_node.add_child(s_host2)

	# 1) Port conflict on gameplay port (HOST_BIND_FAILED) & discovery conflict fallback (DISCOVERY_BIND_FAILED)
	_check(s_host.host_game("H1", "0.0.0.0", 31865, false), "first host binds 31865 + discovery 31960")
	_check(not s_host2.host_game("H2", "0.0.0.0", 31865, false), "second host fails on duplicate gameplay port")
	_check(int(s_host2.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.HOST_BIND_FAILED, "gameplay port conflict recorded")
	_check(s_host2.host_game("H2", "0.0.0.0", 31866, false), "second host succeeds on 31866 despite discovery conflict")
	_check(not s_host2.discovery.host_active() and int(s_host2.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.DISCOVERY_BIND_FAILED, "discovery conflict isolated without blocking gameplay")
	s_host2.leave("Done")

	# 2) Guest + UI setup
	var g_node := Node.new()
	g_node.name = "Guest"
	root.add_child(g_node)
	set_multiplayer(SceneMultiplayer.new(), g_node.get_path())
	var s_guest := Session.new()
	s_guest.name = "Session"
	s_guest.complete_mode = true
	g_node.add_child(s_guest)
	var g_view := ArenaView.new()
	g_view.session = s_guest
	g_node.add_child(g_view)
	var g_ui := Interface.new()
	g_ui.session = s_guest
	g_ui.view = g_view
	g_node.add_child(g_ui)

	# Invalid endpoint & conflicting port
	g_ui.open_route("join")
	g_ui._join_name.text = "Tester"
	g_ui._join_ip.text = "SL1-BAD"
	g_ui._submit(false)
	_check(int(s_guest.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.INVALID_ENDPOINT and g_ui._join_diag_panel.visible, "UI shows diagnostics on bad SL1 code")
	g_ui._join_ip.text = "127.0.0.1:31865"
	g_ui._join_port.text = "31899"
	g_ui._join_port_edited = true
	g_ui._submit(false)
	_check(int(s_guest.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.CONFLICTING_PORT, "conflicting port category recorded")

	# Cancel during connection -> USER_CANCELLED + clean socket
	g_ui._join_ip.text = "192.0.2.1:31865"
	g_ui._join_port_edited = false
	g_ui._submit(false)
	_check(s_guest.peer != null and g_ui._join_cancel_btn.visible, "cancel button visible while connecting")
	s_guest.leave("Connection canceled.")
	_check(s_guest.peer == null and int(s_guest.connection_stage) == ConnectionDiagnostics.Stage.CANCELLED, "cancellation closes socket and sets CANCELLED")

	# Connection timeout against unreachable TEST-NET address
	_check(s_guest.join_game("Tester", "192.0.2.1", 31865), "unreachable join starts")
	s_guest._join_deadline = Time.get_ticks_msec() + 40
	var td := Time.get_ticks_msec() + 1000
	while s_guest.peer != null and Time.get_ticks_msec() < td:
		await create_timer(0.02).timeout
	_check(s_guest.peer == null and int(s_guest.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.CONNECTION_TIMEOUT and not bool(s_guest.last_diagnostic.get("confirmed", true)), "timeout classified unconfirmed and cleans socket")

	# Explicit protocol incompatibility rejection
	s_guest.compact_snapshots = true # v7 vs host v5
	_check(s_guest.join_game("Tester", "127.0.0.1", 31865), "mismatch join starts")
	var dl := Time.get_ticks_msec() + 3000
	while s_guest.peer != null and Time.get_ticks_msec() < dl:
		await create_timer(0.02).timeout
	_check(int(s_guest.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.PROTOCOL_INCOMPATIBLE and bool(s_guest.last_diagnostic.get("confirmed", false)), "explicit protocol mismatch confirmed")

	# Retry with matching protocol -> CONNECTED -> host shutdown -> UNEXPECTED_DISCONNECT
	s_guest.compact_snapshots = false
	_check(s_guest.join_game("Tester", "127.0.0.1", 31865), "retry join starts")
	dl = Time.get_ticks_msec() + 3000
	while not s_guest.admitted and Time.get_ticks_msec() < dl:
		await create_timer(0.02).timeout
	_check(s_guest.admitted and int(s_guest.connection_stage) == ConnectionDiagnostics.Stage.CONNECTED, "retry succeeds cleanly")
	s_host.leave("Shutdown")
	dl = Time.get_ticks_msec() + 2000
	while s_guest.peer != null and Time.get_ticks_msec() < dl:
		await create_timer(0.02).timeout
	_check(int(s_guest.last_diagnostic.get("category", 0)) == ConnectionDiagnostics.Category.UNEXPECTED_DISCONNECT, "host shutdown triggers UNEXPECTED_DISCONNECT")

	# IPv6 loopback runtime probe (distinguishing parser support from ENet transport support)
	var ipv6_host := ENetMultiplayerPeer.new()
	ipv6_host.set_bind_ip("::1")
	var h_err := ipv6_host.create_server(31869, 4)
	var ipv6_runtime_ok := false
	if h_err == OK:
		var ipv6_client := ENetMultiplayerPeer.new()
		var c_err := ipv6_client.create_client("::1", 31869, 3)
		if c_err == OK:
			var t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 1000:
				ipv6_host.poll()
				ipv6_client.poll()
				if ipv6_client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
					ipv6_runtime_ok = true
					break
				await create_timer(0.02).timeout
			ipv6_client.close()
		ipv6_host.close()
	print("IPV6_RUNTIME_PROBE bind_err=%s connected=%s" % [error_string(h_err), str(ipv6_runtime_ok)])
	_check(h_err == OK, "IPv6 ::1 ENet bind supported or cleanly reported")

	s_guest.leave("Done")
	s_host.leave("Done")
	g_node.queue_free()
	h2_node.queue_free()
	h1_node.queue_free()
	await process_frame
