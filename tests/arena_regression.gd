extends SceneTree

const Arena = preload("res://gameplay/arena.gd")
const Protocol = preload("res://networking/protocol.gd")
const Session = preload("res://networking/session.gd")
const Telemetry = preload("res://networking/telemetry.gd")

var failures := 0
var passed := 0

func _initialize() -> void:
	_test_capacity()
	_test_collision()
	_test_intents()
	_test_snapshots()
	_test_telemetry()
	print("ARENA UNIT passed=%d failed=%d" % [passed, failures])
	quit(0 if failures == 0 else 1)

func _test_capacity() -> void:
	var session := Session.new()
	session.hosting = true
	session.roster = {1: "Host"}
	_check(not session.can_start(), "normal lobby cannot start with only the host")
	_check("already in use" in session._admission_error(["hello", Protocol.VERSION, "hOsT"]), "duplicate display names rejected")
	_check(session._admission_error(["hello", Protocol.VERSION, "Crew"]).is_empty(), "valid lobby admission")
	_check("Protocol mismatch" in session._admission_error(["hello", 0, "Crew"]), "protocol mismatch rejected")
	session.development = true
	_check(session.can_start(), "development accepts host-only lobby")
	session.development = false
	session.roster[2] = "Crew"
	_check(session.can_start(), "host and one guest can start")
	session.roster[3] = "Third"
	_check(session.can_start(), "host and two guests can start")
	for id in range(2, 11):
		session.roster[id] = str(id)
	_check(session.can_start(), "ten-player lobby can start")
	_check("full" in session._admission_error(["hello", Protocol.VERSION, "Overflow"]), "admission enforces capacity")
	session.roster[11] = "Overflow"
	_check(not session.can_start(), "capacity upper bound")
	session.roster.erase(11)
	session._pending[99] = 123
	_check(not session.can_start(), "wait for pending handshake")
	_check(not Session.valid_name("bad\nname") and Session.valid_name("Crew"), "valid display names")
	session.free()

func _test_collision() -> void:
	var spawns := {}
	for slot in range(10):
		var position := Arena.spawn(slot)
		if Arena.valid_position(position):
			spawns[position] = true
	_check(spawns.size() == 10, "ten distinct walkable spawns")
	var start := Vector2(270, 110)
	var position := start
	for _frame in range(100):
		position = Arena.move(position, Vector2.RIGHT, true, 1.0 / 60)
	_check(position.x > start.x and position.x < 281, "wall blocks sprint")
	for _frame in range(120):
		position = Arena.move(position, Vector2.UP, true, 1.0 / 60)
	_check(is_equal_approx(position.y, Arena.RADIUS), "arena boundary")
	_check(Arena.move(start, Vector2.ONE, false, 1.0 / 60).distance_to(start) <= Arena.WALK / 60 + 0.0001,
		"diagonal movement remains speed limited")

func _test_intents() -> void:
	var session := Session.new()
	session.hosting = true
	session.playing = true
	session.positions = {1: Arena.spawn(0), 8: Arena.spawn(1)}
	var valid := Protocol.input_packet(1, Vector2.RIGHT, true)
	_check(not session._accept_intent(9, valid), "unknown sender rejected")
	_check(not session._accept_intent(8, Protocol.input_packet(1, Vector2(2, 0), false)),
		"overspeed vector rejected")
	_check(not session._accept_intent(8, Protocol.input_packet(1, Vector2(NAN, 0), false)),
		"non-finite vector rejected")
	_check(session._accept_intent(8, valid), "valid remote input accepted")
	_check(not session._accept_intent(8, valid), "stale sequence rejected")
	var peer_start: Vector2 = session.positions[8]
	var host_start: Vector2 = session.positions[1]
	session.direction = Vector2.DOWN
	session._server_tick()
	_check(session.positions[8].x > peer_start.x and session.positions[1].y > host_start.y and session.acks[8] == 1,
		"one authoritative tick moves both actors and acknowledges the remote sequence")
	session.snapshot_hz = 0
	for _frame in range(20):
		session._server_tick()
	var stopped: Vector2 = session.positions[8]
	session._server_tick()
	_check(session.positions[8] == stopped, "silent remote input expires")
	session.free()

func _test_snapshots() -> void:
	var data := Protocol.snapshot_packet(7, 90, 30, {1: Vector2(10, 50)}, {1: 42})
	var roster := {1: "Host"}
	var read := Protocol.read_snapshot(data, 7, 29, 89, roster)
	_check(not read.is_empty() and read.acks[1] == 42, "full snapshot carries processed input")
	_check(Protocol.read_snapshot(data, 7, 30, 0, roster).is_empty(), "stale snapshot sequence rejected")
	_check(Protocol.read_snapshot(data, 7, 29, 91, roster).is_empty(), "stale authority tick rejected")
	_check(Protocol.read_snapshot(data, 8, 29, 89, roster).is_empty(), "cross-channel roster revision gated")
	_check(Protocol.read_snapshot(data, 7, 29, 89, {2: "Wrong actor"}).is_empty(), "snapshot actor must be on roster")

func _test_telemetry() -> void:
	var stats := Telemetry.new()
	stats.account("upload", 500)
	stats.begin(null)
	stats.account("upload", 12)
	stats.account("download", 4)
	var result := stats.finish(null)
	_check(stats.application == {"upload": 12, "download": 4}, "application accounting only in measured window")
	_check(result.transport_bytes == null and result.wire_bytes == null and result.client_frame_ms == null,
		"unavailable metrics are null")

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
