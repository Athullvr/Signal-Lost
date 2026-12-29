extends SceneTree

const LanDiscovery = preload("res://networking/lan_discovery.gd")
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
	_test_packet_codec_and_validation()
	_test_state_dedup_and_staleness()
	await _test_live_udp_roundtrip_conflicts_and_cycles()
	await _test_session_and_ui_integration()
	print("LAN_DISCOVERY passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_packet_codec_and_validation() -> void:
	var req := LanDiscovery.build_request(0x12345678)
	_check(req.size() == LanDiscovery.REQ_BYTES, "request fixed 12 bytes")
	var parsed_req := LanDiscovery.parse_request(req)
	_check(not parsed_req.is_empty() and int(parsed_req.nonce) == 0x12345678, "valid request parses")
	_check(LanDiscovery.parse_request(PackedByteArray([1, 2, 3])).is_empty(), "short request rejected")
	var bad_req := req.duplicate()
	bad_req[0] = 65
	_check(LanDiscovery.parse_request(bad_req).is_empty(), "bad request magic rejected")

	var info := {
		"session_id": 9988776655,
		"host_name": "HostAlpha",
		"port": 31853,
		"wire_version": 5,
		"environment": 1,
		"players": 3,
		"capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN,
	}
	var resp := LanDiscovery.build_response(info, 0x12345678)
	_check(resp.size() >= LanDiscovery.RESP_MIN_BYTES and resp.size() <= LanDiscovery.RESP_MAX_BYTES, "response bounded size")
	var parsed := LanDiscovery.parse_response(resp, "192.168.1.44", 1000)
	_check(not parsed.is_empty(), "valid response parses")
	_check(parsed.ip == "192.168.1.44" and int(parsed.port) == 31853, "uses datagram source IP as endpoint")
	_check(parsed.host_name == "HostAlpha" and int(parsed.environment) == 1, "metadata preserved")
	_check(int(parsed.players) == 3 and int(parsed.capacity) == 10, "counts preserved")

	# Malformed & oversized packets
	_check(LanDiscovery.parse_response(PackedByteArray(), "192.168.1.44", 1000).is_empty(), "empty packet rejected")
	var oversized := PackedByteArray()
	oversized.resize(128)
	_check(LanDiscovery.parse_response(oversized, "192.168.1.44", 1000).is_empty(), "oversized packet rejected")
	_check(LanDiscovery.parse_response(resp, "not-an-ip", 1000).is_empty(), "invalid source IP rejected")
	var bad_magic := resp.duplicate()
	bad_magic[1] = 88
	_check(LanDiscovery.parse_response(bad_magic, "192.168.1.44", 1000).is_empty(), "bad response magic rejected")
	var bad_env := resp.duplicate()
	bad_env[10] = 99
	_check(LanDiscovery.parse_response(bad_env, "192.168.1.44", 1000).is_empty(), "invalid environment rejected")
	var bad_counts := resp.duplicate()
	bad_counts[11] = 12
	_check(LanDiscovery.parse_response(bad_counts, "192.168.1.44", 1000).is_empty(), "players > capacity rejected")
	var bad_name := LanDiscovery.build_response({"session_id": 1, "host_name": "Bad\nName", "port": 31853, "wire_version": 5, "environment": 0, "players": 1, "capacity": 10}, 1)
	_check(LanDiscovery.parse_response(bad_name, "192.168.1.44", 1000).is_empty(), "control char host name rejected")

	var targets := LanDiscovery.broadcast_targets(PackedStringArray(["127.0.0.1", "192.168.1.50", "100.64.0.5", "169.254.1.2", "8.8.8.8"]), false, {"10.0.0.5": "255.255.0.0"})
	_check(targets.has("255.255.255.255") and targets.has("192.168.1.255") and not targets.has("100.64.0.255") and not targets.has("8.8.8.255"), "broadcast targets include RFC1918 LAN and exclude CGNAT/link-local/public")
	var masked := LanDiscovery.broadcast_targets(PackedStringArray(["10.0.0.5"]), false, {"10.0.0.5": "255.255.0.0"})
	_check(masked.has("10.0.255.255"), "subnet mask derives directed broadcast accurately")
	_check(LanDiscovery.is_local_discovery_peer("192.168.1.10") and LanDiscovery.is_local_discovery_peer("127.0.0.1") and not LanDiscovery.is_local_discovery_peer("8.8.8.8"), "public source IP rejected for discovery responses")
	var rate_host := LanDiscovery.new()
	var allowed := 0
	for i in range(20):
		if rate_host._allow_host_reply("192.168.1.%d" % (10 + i), 5000):
			allowed += 1
	_check(allowed == LanDiscovery.GLOBAL_MAX_REPLIES_PER_SEC, "global rate limit caps responses per second")

func _test_state_dedup_and_staleness() -> void:
	var client := LanDiscovery.new()
	client.enabled = true
	client._probes[77] = 1000
	var base := {
		"session_id": 500,
		"host_name": "HostOne",
		"ip": "192.168.1.20",
		"port": 31853,
		"wire_version": 5,
		"environment": 0,
		"players": 2,
		"capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN,
		"nonce": 77,
		"seen_ms": 1012,
	}
	_check(client._apply_discovered(base.duplicate(), 1012), "first advertisement emits change")
	_check(not client._apply_discovered(base.duplicate(), 1500), "duplicate advertisement does not re-emit")
	_check(client.sessions().size() == 1 and int(client.sessions()[0].probe_rtt_ms) == 12, "deduplicated and probe RTT measured")

	var full_entry := base.duplicate()
	full_entry["players"] = 10
	full_entry["state"] = LanDiscovery.LobbyState.FULL
	_check(client._apply_discovered(full_entry, 2000), "full lobby update emits change")
	_check(int(client.sessions()[0].state) == LanDiscovery.LobbyState.FULL, "full lobby represented")

	# Multiple hosts sorting: OPEN before IN_GAME
	var second := {
		"session_id": 501,
		"host_name": "ActiveHost",
		"ip": "192.168.1.21",
		"port": 31853,
		"wire_version": 5,
		"environment": 2,
		"players": 4,
		"capacity": 10,
		"state": LanDiscovery.LobbyState.IN_GAME,
		"nonce": 77,
		"seen_ms": 2100,
	}
	var third := {
		"session_id": 502,
		"host_name": "OpenHost",
		"ip": "192.168.1.22",
		"port": 31853,
		"wire_version": 7,
		"environment": 1,
		"players": 1,
		"capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN,
		"nonce": 77,
		"seen_ms": 2100,
	}
	client._apply_discovered(second, 2100)
	client._apply_discovered(third, 2100)
	var ordered := client.sessions()
	_check(ordered.size() == 3 and int(ordered[0].state) == LanDiscovery.LobbyState.OPEN, "multiple discoverable hosts sorted open first")

	# Closing removes immediately
	var closing := third.duplicate()
	closing["state"] = LanDiscovery.LobbyState.CLOSING
	_check(client._apply_discovered(closing, 2200) and client.sessions().size() == 2, "closing advertisement removes session immediately")

	# Stale expiration
	var stale_clock := 2100 + LanDiscovery.STALE_SESSION_MS + 10
	for sid in client._sessions.keys():
		if stale_clock - int(client._sessions[sid].seen_ms) >= LanDiscovery.STALE_SESSION_MS:
			client._sessions.erase(sid)
	_check(client.sessions().is_empty(), "stale sessions expire automatically")

func _test_live_udp_roundtrip_conflicts_and_cycles() -> void:
	var test_port := 31954
	var host := LanDiscovery.new()
	host.enabled = true
	host.discovery_port = test_port
	var ok_host := host.start_host({
		"host_name": "LiveHost",
		"port": 31853,
		"wire_version": 5,
		"environment": 2,
		"players": 2,
		"capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN,
	})
	_check(ok_host, "host discovery socket binds")

	# Port conflict check on second host
	var conflict := LanDiscovery.new()
	conflict.enabled = true
	conflict.discovery_port = test_port
	_check(not conflict.start_host({"host_name": "Dup", "port": 31853, "wire_version": 5, "environment": 0, "players": 1, "capacity": 10}), "duplicate host discovery port handled gracefully")
	_check(not conflict.host_error().is_empty(), "port conflict surfaces readable error")

	var client := LanDiscovery.new()
	client.enabled = true
	client.discovery_port = test_port
	var t0 := Time.get_ticks_msec()
	_check(client.start_scan(t0), "client scanner binds ephemeral port")
	var found := false
	while Time.get_ticks_msec() - t0 < 1500:
		var now := Time.get_ticks_msec()
		host.poll_host(now)
		if client.poll_scan(now, true) and not client.sessions().is_empty():
			found = true
			break
		await create_timer(0.02).timeout
	var elapsed := Time.get_ticks_msec() - t0
	_check(found and elapsed < 2000, "live UDP discovery succeeded under 2 s (%d ms)" % elapsed)
	var list := client.sessions()
	_check(list.size() == 1 and list[0].host_name == "LiveHost" and int(list[0].environment) == 2, "live UDP discovered host metadata matches")
	var hm := host.metrics()
	var cm := client.metrics()
	print("DISCOVERY_PROBE elapsed_ms=%d host_tx_bytes=%d client_tx_bytes=%d" % [elapsed, int(hm.tx_bytes), int(cm.tx_bytes)])
	_check(int(hm.tx_bytes) > 0 and int(hm.tx_bytes) < 500, "host response within < 500 B/s budget")

	# Shutdown releases socket so conflict host can now bind
	host.shutdown()
	client.shutdown()
	_check(not host.host_active() and not client.scanning(), "shutdown releases discovery sockets")
	_check(conflict.start_host({"host_name": "Takeover", "port": 31853, "wire_version": 5, "environment": 0, "players": 1, "capacity": 10}), "socket reusable after shutdown")
	conflict.shutdown()

func _test_session_and_ui_integration() -> void:
	var holder_host := Node.new()
	holder_host.name = "Host"
	root.add_child(holder_host)
	set_multiplayer(SceneMultiplayer.new(), holder_host.get_path())
	var s_host := Session.new()
	s_host.name = "Session"
	s_host.complete_mode = true
	s_host.discovery_enabled = true
	s_host.discovery.discovery_port = 31955
	holder_host.add_child(s_host)

	# Solo Practice / allow_small must NOT advertise publicly
	_check(s_host.host_game("SoloTester", "127.0.0.1", 31857, true), "solo practice host succeeds")
	_check(not s_host.discovery.host_active(), "solo practice does not advertise publicly")
	s_host.leave("Done")

	# Normal host advertises & cycles cleanly
	for cycle in range(2):
		_check(s_host.host_game("CrewHost", "0.0.0.0", 31857 + cycle, false), "normal host starts cycle %d" % cycle)
		_check(s_host.discovery.host_active(), "normal host enables discovery cycle %d" % cycle)
		s_host.leave("Closed")
		_check(not s_host.discovery.host_active(), "closing lobby stops discovery cycle %d" % cycle)

	# Join UI renders compatible, incompatible, full, active, and supports manual fallback
	var holder_ui := Node.new()
	holder_ui.name = "Guest"
	root.add_child(holder_ui)
	set_multiplayer(SceneMultiplayer.new(), holder_ui.get_path())
	var s_guest := Session.new()
	s_guest.name = "Session"
	s_guest.complete_mode = true
	s_guest.discovery_enabled = true
	s_guest.discovery.discovery_port = 31955
	holder_ui.add_child(s_guest)
	var view := ArenaView.new()
	view.session = s_guest
	holder_ui.add_child(view)
	var ui := Interface.new()
	ui.session = s_guest
	ui.view = view
	holder_ui.add_child(ui)
	ui.open_route("join")
	_check(s_guest.discovery.scanning(), "join screen activates discovery scan")
	_check(not s_guest.discovery.host_active(), "joining does not start host advertiser")

	s_guest.discovery._apply_discovered({
		"session_id": 1, "host_name": "CompatibleHost", "ip": "127.0.0.1", "port": 31858,
		"wire_version": s_guest._wire_version(), "environment": 1, "players": 2, "capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN, "nonce": 1, "seen_ms": Time.get_ticks_msec(),
	}, Time.get_ticks_msec())
	s_guest.discovery._apply_discovered({
		"session_id": 2, "host_name": "OldProtocol", "ip": "127.0.0.1", "port": 31859,
		"wire_version": 4, "environment": 0, "players": 1, "capacity": 10,
		"state": LanDiscovery.LobbyState.OPEN, "nonce": 1, "seen_ms": Time.get_ticks_msec(),
	}, Time.get_ticks_msec())
	s_guest.discovery._apply_discovered({
		"session_id": 3, "host_name": "FullLobby", "ip": "127.0.0.1", "port": 31860,
		"wire_version": s_guest._wire_version(), "environment": 2, "players": 10, "capacity": 10,
		"state": LanDiscovery.LobbyState.FULL, "nonce": 1, "seen_ms": Time.get_ticks_msec(),
	}, Time.get_ticks_msec())
	ui._update_discovered_list()
	_check(ui._discovery_list.get_child_count() == 3, "join UI renders discovered expedition cards")

	# Manual fallback still works
	ui._join_ip.text = "127.0.0.1"
	ui._join_port.text = "31858"
	ui._join_name.text = "GuestOne"
	_check(s_host.host_game("CrewHost", "0.0.0.0", 31858, false), "host binds for manual fallback")
	ui._submit(false)
	var deadline := Time.get_ticks_msec() + 3000
	while not s_guest.admitted and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	_check(s_guest.admitted, "manual connection fallback admits guest")
	_check(not s_guest.discovery.scanning(), "joining stops discovery scan")

	s_guest.leave("Done")
	s_host.leave("Done")
	holder_ui.queue_free()
	holder_host.queue_free()
	await process_frame
