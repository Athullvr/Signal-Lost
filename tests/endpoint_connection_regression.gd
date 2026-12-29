extends SceneTree

const Endpoint = preload("res://networking/endpoint.gd")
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
	_test_endpoint_parser()
	_test_connection_codes()
	await _test_live_host_join_and_ui()
	print("ENDPOINT_CONNECTION passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_endpoint_parser() -> void:
	# Valid IPv4 & Tailscale & whitespace
	var p1 := Endpoint.parse("  192.168.1.24  ")
	_check(p1.ok and p1.ip == "192.168.1.24" and int(p1.port) == 31853, "IPv4 default port + trim")
	var p2 := Endpoint.parse("100.64.12.9:31854")
	_check(p2.ok and p2.ip == "100.64.12.9" and int(p2.port) == 31854, "Tailscale IPv4:port")
	var p3 := Endpoint.parse("10.0.0.5:1")
	_check(p3.ok and int(p3.port) == 1, "port lower bound 1")
	var p4 := Endpoint.parse("10.0.0.5:65535")
	_check(p4.ok and int(p4.port) == 65535, "port upper bound 65535")

	# Valid IPv6
	var v6a := Endpoint.parse("::1", 31853, 31855)
	_check(v6a.ok and v6a.ip == "::1" and int(v6a.port) == 31855, "bare IPv6 with separate port")
	var v6b := Endpoint.parse("[2001:db8::1]:40000")
	_check(v6b.ok and v6b.ip == "2001:db8::1" and int(v6b.port) == 40000, "bracketed IPv6:port")
	var v6c := Endpoint.parse("[fe80::1]")
	_check(v6c.ok and v6c.ip == "fe80::1" and int(v6c.port) == 31853, "bracketed IPv6 default port")

	# Invalid / ambiguous / boundary / control / oversized
	_check(not Endpoint.parse("").ok, "empty rejected")
	_check(not Endpoint.parse("0.0.0.0").ok, "0.0.0.0 rejected")
	_check(not Endpoint.parse("::").ok, ":: rejected")
	_check(not Endpoint.parse("192.168.1").ok, "incomplete IPv4 rejected")
	_check(not Endpoint.parse("example.com:31853").ok, "hostname rejected")
	_check(not Endpoint.parse("192.168.1.5:0").ok, "port 0 rejected")
	_check(not Endpoint.parse("192.168.1.5:65536").ok, "port 65536 rejected")
	_check(not Endpoint.parse("192.168.1.5:abc").ok, "non-numeric port rejected")
	_check(not Endpoint.parse("192.168.1.5:31854", 31853, 31855).ok, "conflicting IPv4 explicit vs separate port rejected")
	_check(not Endpoint.parse("[::1]:31854", 31853, 31855).ok, "conflicting IPv6 explicit vs separate port rejected")
	_check(not Endpoint.parse("[::1:31853").ok, "unclosed IPv6 bracket rejected")
	_check(not Endpoint.parse("[::1]junk").ok, "trailing IPv6 junk rejected")
	_check(not Endpoint.parse("2001:db8::1:g").ok, "ambiguous/malformed unbracketed IPv6 rejected")
	_check(not Endpoint.parse("192.168.1.5\n").ok, "control character rejected")
	_check(not Endpoint.parse("1".repeat(129)).ok, "oversized input rejected")

func _test_connection_codes() -> void:
	var c4 := Endpoint.encode_code("192.168.1.24", 31853)
	_check(c4.begins_with("SL1-") and not c4.contains("0") and not c4.contains("1".substr(0, 0)), "SL1 IPv4 code format")
	var d4 := Endpoint.parse(c4)
	_check(d4.ok and d4.ip == "192.168.1.24" and int(d4.port) == 31853 and d4.source == "code", "IPv4 connection code round-trip")
	var d4_lower := Endpoint.parse("  " + c4.to_lower().replace("-", " ") + "  ")
	_check(d4_lower.ok and d4_lower.ip == "192.168.1.24" and int(d4_lower.port) == 31853, "case/separator tolerant decode")

	var cts := Endpoint.encode_code("100.64.10.20", 31855)
	var dts := Endpoint.parse(cts)
	_check(dts.ok and dts.ip == "100.64.10.20" and int(dts.port) == 31855, "Tailscale connection code round-trip")

	var c6 := Endpoint.encode_code("2001:db8::42", 41234)
	var d6 := Endpoint.parse(c6)
	_check(d6.ok and d6.ip == "2001:db8::42" and int(d6.port) == 41234, "IPv6 connection code round-trip")

	# Corruption, version, conflict, oversized
	var flipped := c4.substr(0, c4.length() - 1) + ("A" if not c4.ends_with("A") else "B")
	_check(not Endpoint.parse(flipped).ok, "corrupted checksum rejected")
	_check(not Endpoint.parse("SL2-" + c4.substr(4)).ok, "unsupported code version rejected")
	_check(not Endpoint.parse("SL1-INVALID").ok, "malformed code rejected")
	_check(not Endpoint.parse(c4, 31853, 31899).ok, "conflicting code vs separate port rejected")
	_check(not Endpoint.parse("SL1-" + "A".repeat(130)).ok, "oversized code rejected")
	_check(Endpoint.encode_code("bad", 31853).is_empty(), "invalid IP returns empty code")

func _test_live_host_join_and_ui() -> void:
	var h_node := Node.new()
	h_node.name = "Host"
	root.add_child(h_node)
	set_multiplayer(SceneMultiplayer.new(), h_node.get_path())
	var s_host := Session.new()
	s_host.name = "Session"
	s_host.complete_mode = true
	h_node.add_child(s_host)
	var h_view := ArenaView.new()
	h_view.session = s_host
	h_node.add_child(h_view)
	var h_ui := Interface.new()
	h_ui.session = s_host
	h_ui.view = h_view
	h_node.add_child(h_ui)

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

	# 1) Host on 0.0.0.0:31862 -> verify lobby code + join via IP:port
	h_ui.port = 31862
	_check(s_host.host_game("HostAlpha", "0.0.0.0", 31862, false), "host starts for IP:port join")
	h_ui.endpoint = h_ui._lan_ip("0.0.0.0")
	h_ui.refresh()
	_check(not h_ui._lan_code.text.is_empty() and h_ui._lan_code.text.begins_with("SL1-"), "lobby displays SL1 connection code")
	var decoded_lobby := Endpoint.parse(h_ui._lan_code.text)
	_check(decoded_lobby.ok and int(decoded_lobby.port) == 31862, "lobby SL1 code decodes cleanly")

	g_ui.open_route("join")
	g_ui._join_name.text = "GuestDirect"
	g_ui._join_ip.text = "127.0.0.1:31862"
	g_ui._on_join_endpoint_changed(g_ui._join_ip.text)
	g_ui._submit(false)
	var dl := Time.get_ticks_msec() + 3000
	while not s_guest.admitted and Time.get_ticks_msec() < dl:
		await create_timer(0.02).timeout
	_check(s_guest.admitted, "guest admitted via IP:port string")
	s_guest.leave("Cycle1")
	s_host.leave("Cycle1")

	# 2) Host on 0.0.0.0:31863 -> join via generated SL1- connection code
	_check(s_host.host_game("HostBeta", "0.0.0.0", 31863, false), "host starts for connection code join")
	var code := Endpoint.encode_code("127.0.0.1", 31863)
	g_ui.open_route("join")
	g_ui._join_name.text = "GuestCode"
	g_ui._join_ip.text = code
	g_ui._on_join_endpoint_changed(code)
	_check(g_ui._join_port.text == "31863", "pasting SL1 code auto-syncs port field")
	g_ui._submit(false)
	dl = Time.get_ticks_msec() + 3000
	while not s_guest.admitted and Time.get_ticks_msec() < dl:
		await create_timer(0.02).timeout
	_check(s_guest.admitted, "guest admitted via SL1 connection code")

	s_guest.leave("Done")
	s_host.leave("Done")
	g_node.queue_free()
	h_node.queue_free()
	await process_frame
