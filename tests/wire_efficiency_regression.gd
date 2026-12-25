extends SceneTree

const Protocol = preload("res://networking/protocol.gd")
const Session = preload("res://networking/session.gd")
const Telemetry = preload("res://networking/telemetry.gd")

var passed := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	if not ok:
		print("FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _session(tag: String) -> Session:
	var holder := Node.new()
	holder.name = tag
	root.add_child(holder)
	set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	var stub := Node.new()
	stub.name = "Main"
	holder.add_child(stub)
	var session := Session.new()
	session.name = "Session"
	session.complete_mode = true
	session.hunter_mode = true
	stub.add_child(session)
	return session

func _due(session: Session, changes: Array) -> String:
	var out := ""
	for changed: bool in changes:
		out += "1" if session._input_due(changed) else "0"
	return out

# A guest that stops sending must not keep walking or sprinting on the host, and on
# return must send its current intent rather than the one held before the stall.
func _stalled_guest(host: Session) -> void:
	var guest := _session("stall")
	host.countdown_ms = 600
	_check(host.host_game("Host", "127.0.0.1", 31981, true) and guest.join_game("Stall", "127.0.0.1", 31981), "stall pair")
	await _until(func(): return guest.admitted and host.can_start())
	_check(host.start_game(2026), "stall round starts")
	await _until(func(): return host.playing and guest.playing)
	host.hunter.grace_ticks = 1 << 30
	var id := guest.local_id
	var from: Vector2 = host.positions[id]
	for step in host.world.DIRECTIONS:
		if host.world.valid_position(from + Vector2(step) * 100.0):
			guest.direction = Vector2(step)
			break
	guest.sprint = true
	await create_timer(0.3).timeout
	_check(host.positions[id].distance_to(from) > 10.0, "guest moves")
	guest.set_physics_process(false) # no input leaves a stalled window
	await create_timer(0.45).timeout
	var stopped: Vector2 = host.positions[id]
	await create_timer(0.3).timeout
	_check(host.positions[id] == stopped, "stale intent expires, no stuck sprint")
	guest.direction = Vector2.ZERO
	guest.sprint = false
	guest.set_physics_process(true)
	await create_timer(0.4).timeout
	_check(host.positions[id] == stopped, "returning guest replays nothing")
	_check(not host._intents[id].sprint and host._intents[id].direction == Vector2.ZERO, "current intent after return")
	guest.leave()
	host.leave()
	await create_timer(0.2).timeout

func _until(condition: Callable) -> void:
	var until := Time.get_ticks_msec() + 8000
	while not condition.call() and Time.get_ticks_msec() < until:
		await physics_frame

func _run() -> void:
	var host := _session("host")
	_check(host.enet_compression and host.input_suppression and not host.compact_snapshots, "production defaults")
	_check(host._wire_version() == Protocol.COMPLETE_VERSION, "production version")
	const MainScript = preload("res://ui/main.gd")
	var cli_v4 := _session("cli_v4")
	cli_v4.complete_mode = true
	MainScript.apply_cli_flags(cli_v4, PackedStringArray(["--reference"]))
	_check(cli_v4._wire_version() == Protocol.REFERENCE_COMPLETE_VERSION, "CLI --reference selects v4")
	cli_v4.free()
	var cli_v7 := _session("cli_v7")
	cli_v7.complete_mode = true
	MainScript.apply_cli_flags(cli_v7, PackedStringArray(["--compact-snapshots", "--development"]))
	_check(cli_v7._wire_version() == Protocol.COMPLETE_VERSION + Protocol.COMPACT_VERSION_OFFSET, "CLI --compact-snapshots selects v7")
	cli_v7.free()

	# A change goes out at once and twice more; then 10 Hz keepalives at 30 Hz input.
	_check(_due(host, [true, false, false, false, false, false, false, false, false]) == "111001001", "suppression schedule")
	_check(_due(host, [false, true, false, false, false]) == "01110", "change interrupts a quiet period")
	# The longest quiet gap leaves the host's 0.25 s expiry room for one lost keepalive.
	_check(2.0 / Session.KEEPALIVE_HZ < 0.25, "keepalive inside intent expiry")
	host.input_suppression = false
	_check(_due(host, [false, false, false, false]) == "1111", "reference sends every slot")
	host.input_suppression = true

	# Mismatched wire formats are refused with a reason.
	_check("Protocol mismatch" in host._admission_error(["hello", Protocol.REFERENCE_COMPLETE_VERSION, "Old"]), "old version rejected")
	_check(host._admission_error(["hello", Protocol.COMPLETE_VERSION, "New"]).is_empty(), "current version admitted")

	# Acknowledgment matching across the 16-bit wrap.
	var telemetry := Telemetry.new()
	telemetry.input_sent(65535, true)
	telemetry.input_sent(65536, false)
	telemetry.input_acked(65535)
	telemetry.input_acked(0)
	_check(telemetry.ack_ms.size() == 2 and telemetry.change_ack_ms.size() == 1, "ack wrap")

	# Compact format: coordinate range, event watermark wrap, lost and stale packets.
	var anywhere := func(_p): return true
	var roster := {1: "h"}
	var far := Vector2(39 * 48, 31 * 48) # largest map the generator accepts
	var data := Protocol.compact_snapshot(70000, 1, 10, 65537, far, {1: far}, {}, anywhere)
	var full := Protocol.expand_snapshot(data, 70000, roster, 65530)
	var payload := Protocol.read_round(full, 70000)
	_check(not payload.is_empty() and Vector2(payload.decode_float(20), payload.decode_float(24)) == far, "largest map and round wrap")
	_check(payload.decode_u32(payload.size() - 4) == 65537, "watermark wrap")
	var later := Protocol.compact_snapshot(1, 1, 500, 0, far, {1: far}, {}, anywhere)
	var after_loss := Protocol.read_round(Protocol.expand_snapshot(later, 1, roster, 0), 1)
	var body := after_loss.slice(0, after_loss.size() - Protocol.HUNTER_BYTES)
	_check(not Protocol.read_snapshot(body, 1, 10, 10, roster, anywhere).is_empty(), "full state applies after lost packets")
	_check(Protocol.read_snapshot(body, 1, 500, 500, roster, anywhere).is_empty(), "stale packet rejected")
	_check(Protocol.expand_snapshot(data + PackedByteArray([0]), 70000, roster, 0).is_empty(), "oversize rejected")

	await _stalled_guest(host)

	# A real uncompressed guest cannot join the production host.
	var old := _session("old")
	old.enet_compression = false
	_check(host.host_game("Host", "127.0.0.1", 31979, false), "host")
	_check(old.join_game("Old", "127.0.0.1", 31979), "old guest dials")
	var until := Time.get_ticks_msec() + 9000
	while old.peer != null and Time.get_ticks_msec() < until:
		await physics_frame
	print("old guest status: ", old.status)
	_check(old.peer == null and not old.admitted and host.roster.size() == 1, "old guest never admitted")
	host.leave()
	await create_timer(0.2).timeout
	print("WIRE UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)
