extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Nav = preload("res://gameplay/hunter_navigation.gd")
const Session = preload("res://networking/session.gd")
const Protocol = preload("res://networking/protocol.gd")
const Round = preload("res://gameplay/round_state.gd")

var passed := 0
var failed := 0

class LocalSession extends Session:
	var messages: Array[Array] = []
	func _send_control(_id: int, message: Array) -> void:
		messages.append(bytes_to_var(var_to_bytes(message)))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_navigation()
	_perception()
	_lifecycle()
	_wire()
	_generated()
	print("HUNTER UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL ", label)

func _map() -> Maze:
	var map := Maze.new()
	map.width = 17
	map.height = 7
	map.tiles.resize(119)
	for x in range(1, 16):
		for y in range(1, 6):
			if x != 6 or y == 5:
				map.tiles[map.index(Vector2i(x, y))] = 1
	map.hunters = PackedInt32Array([map.index(Vector2i(3, 2))])
	map.hiding = PackedInt32Array([map.index(Vector2i(12, 4)), map.index(Vector2i(14, 4))])
	map.exit_cell = map.index(Vector2i(15, 5))
	return map

func _at(map: Maze, x: int, y: int) -> Vector2:
	return map.center(map.index(Vector2i(x, y)))

func _navigation() -> void:
	var map := _map()
	var n := Nav.new(map)
	var start := _at(map, 5, 2)
	var goal := _at(map, 7, 2)
	n.refresh(start)
	n.refresh(start + Vector2.ONE)
	_check(n.builds == 1 and n.field[n.cell(goal)] == 8, "cached field follows detour")
	_check(not n.visible(start, goal) and n.visible(start, _at(map, 5, 5)), "walls occlude sight")
	_check(not n.visible(_at(map, 5, 5), _at(map, 6, 4)), "corner touch is blocked")
	_check(n.route(n.cell(goal)) and not n.route(0), "unreachable destination clears route")
	n.route(n.cell(goal))
	var point := start
	for i in range(250):
		point = n.move(point, 172.0, 1.0 / 60, goal)
	_check(point.distance_to(goal) < 0.1 and map.valid_position(point), "navigation reaches goal via corridor")
	n.invalidate()
	_check(n.goal == -1 and n.field.is_empty(), "revision discards pending route")
	n.refresh(start)
	_check(n.builds == 2, "next decision rebuilds invalidated field")
	var roster := {1: "Host"}
	var a := Hunter.new(map, roster, 60)
	var b := Hunter.new(map, roster, 60)
	for tick in range(1, 240):
		a.step({}, {}, tick, tick * 17)
		b.step({}, {}, tick, tick * 17)
	_check(a.position == b.position and a.position != start and a.position != map.center(map.hunters[0]), "deterministic moving patrol")

func _perception() -> void:
	var map := _map()
	var h := Hunter.new(map, {1: "Host", 2: "Crew"}, 60)
	h.grace_ticks = 0
	h.position = _at(map, 5, 2)
	var players := {1: _at(map, 7, 2), 2: _at(map, 9, 2)}
	h.sprint_step(1, players[1], 0.0, 1)
	_check(h._noise.is_empty(), "blocked sprint makes no sound")
	h.sprint_step(1, players[1], 12.0, 1)
	h.step(players, {}, 12, 200)
	_check(h.mode == Hunter.Mode.PATROL and h.target == 0, "wall blocks sight and long detour blocks sprint noise")
	h.position = _at(map, 5, 4)
	players[1] = _at(map, 7, 4)
	h.machinery_noise(0, players[1], 15)
	h.machinery_noise(0, players[1], 16)
	_check(h._noise.size() == 2 and h._noise_id == 2, "future station interface rate limits cues")
	h.step(players, {}, 24, 400)
	_check(h.mode == Hunter.Mode.INVESTIGATE, "audible detour cue triggers investigation")
	h.position = _at(map, 7, 5)
	h.step(players, {}, 36, 600)
	_check(h.mode == Hunter.Mode.PURSUE and h.target == 1, "LOS overrides sound")
	players[2] = _at(map, 7, 5) + Vector2(24, 0)
	h.step(players, {}, 48, 800)
	_check(h.target == 1, "no rapid retarget")
	h.position = _at(map, 7, 5)
	players[1] = _at(map, 11, 5)
	h.step(players, {}, 168, 2800)
	_check(h.target == 2, "meaningfully closer target wins after cooldown")
	var seen := h._last_seen
	h.position = _at(map, 5, 3)
	players[1] = _at(map, 8, 1)
	players[2] = _at(map, 7, 2)
	h.step(players, {}, 216, 3600)
	_check(h.mode == Hunter.Mode.SEARCH and h._last_seen == seen, "lost target searches the remembered point")
	h.step(players, {}, 540, 9000)
	_check(h.mode == Hunter.Mode.PATROL, "search times out")

func _lifecycle() -> void:
	var map := _map()
	var h := Hunter.new(map, {1: "Host", 2: "Crew", 3: "Third"}, 60)
	h.grace_ticks = 0
	var players := {1: h.position + Vector2(16, 0), 2: _at(map, 15, 1), 3: _at(map, 1, 5)}
	h.step(players, {}, 12, 200)
	_check(h.rows[1][0] == Hunter.Status.CAPTURED and h.mode == Hunter.Mode.RECOVERY, "sight and contact capture")
	_check(map.valid_position(players[1]) and h._sanctuary.has(h.nav.cell(players[1])), "valid protected holding site")
	players[2] = players[1] + Vector2(20, 0)
	h.step(players, {2: true}, 13, 220)
	_check(h.holds.has(2), "nearby hold begins")
	h.step(players, {}, 14, 240)
	_check(not h.holds.has(2), "release interrupts hold")
	h.step(players, {2: true}, 15, 250)
	h.step(players, {2: true}, 16, 3250)
	_check(h.active(1) and h.rows[1][3] == 5250 and not h._eligible(1, players), "rescue and immunity")
	h._capture(1, players)
	h._capture(2, players)
	_check(h.rows[1][0] == Hunter.Status.CAPTURED and h.rows[2][0] == Hunter.Status.CAPTURED and players[1] != players[2], "independent captive positions")
	h.target = 3
	h.depart(3, 4000)
	_check(h.target == 0 and h.rows[3][0] == Hunter.Status.UNAVAILABLE and h.outcome() == Round.Outcome.NONE, "disconnect leaves rescue windows")
	h.step(players, {}, 300, 48250)
	_check(h.outcome() == Round.Outcome.DEFEAT, "all unavailable or expired ends in defeat")
	var tie := Hunter.new(map, {1: "Host", 2: "Crew"}, 60)
	var near := {1: _at(map, 3, 2), 2: _at(map, 15, 1)}
	tie.window_ms = 3000
	tie._capture(1, near)
	near[2] = near[1] + Vector2(18, 0)
	tie.step(near, {2: true}, 1, 0)
	tie.step(near, {2: true}, 2, 3000)
	_check(tie.rows[1][0] == Hunter.Status.ELIMINATED and tie.holds.is_empty(), "expiry wins a rescue completion tie")
	var timeout := Hunter.new(map, {1: "Host"}, 60)
	timeout.expire_round(500)
	_check(timeout.rows[1][0] == Hunter.Status.ELIMINATED, "round expiration resolves remaining crew")

func _wire() -> void:
	var server := LocalSession.new()
	server.hunter_mode = true
	server.hosting = true
	server.development = true
	server.roster = {1: "Host"}
	_check(server.start_game(9) and server.hunter_ready, "host barrier installs hunter")
	server._advance_round(server.round_state.deadline_ms)
	_check(server.playing and server.hunter != null, "hunter begins in active round")
	server._advance_round(server.round_state.deadline_ms)
	_check(server.round_state.outcome == Round.Outcome.TIME_EXPIRED and server.hunter_rows[1][0] == Hunter.Status.ELIMINATED, "session expiry preserves terminal rows")
	server.return_to_lobby()
	_check(server.hunter == null and server.hunter_rows.is_empty() and not server.hunter_ready and server.hunter_watermark == 0, "return clears hunter state")
	server.free()

	var client := LocalSession.new()
	client.hunter_mode = true
	client.world = _map()
	client.roster = {1: "Host"}
	client.round_state.begin(2, 0, 1000)
	client.playing = true
	var pose := _at(client.world, 3, 2)
	var holding := _at(client.world, 12, 4)
	client._receive_hunter_control(["hunter_state", 2, 0, 0, pose, {1: [0, -1, 0, 0, ""]}, {}, {1: pose}])
	var future := Protocol.append_hunter(Protocol.snapshot_packet(0, 8, 2, {1: holding}, {}), pose, 1)
	client._apply_snapshot(Protocol.stamp_round(future, 2))
	_check(client.positions[1] == pose and not client._future_pose.is_empty(), "snapshot waits for durable capture")
	var captured := ["hunter_event", 2, 1, 7, "capture", {1: [1, client.world.index(Vector2i(12, 4)), 45000, 0, ""]}, {}, {1: holding}]
	client._receive_hunter_control(captured)
	_check(client.positions[1] == holding and client.tick == 8 and client.hunter_watermark == 1, "event unlocks buffered pose")
	var older := Protocol.append_hunter(Protocol.snapshot_packet(0, 9, 3, {1: pose}, {}), pose, 0)
	client._apply_snapshot(Protocol.stamp_round(older, 2))
	client._receive_hunter_control(["hunter_event", 1, 2, 9, "rescue", {1: [0, -1, 0, 2000, ""]}, {}, {1: pose}])
	client._receive_hunter_control(captured)
	_check(client.positions[1] == holding and client.tick == 8 and client.hunter_watermark == 1, "old pose, duplicate event and old round rejected")
	client._receive_hunter_control(["hunter_event", 2, 3, 10, "rescue", {}, {}, {}])
	_check(client._gap_since >= 0 and client.hunter_watermark == 1, "gap awaits reliable checkpoint")
	client._receive_hunter_control(["hunter_state", 2, 3, 10, pose, {1: [0, -1, 0, 2000, ""]}, {}, {1: holding}])
	_check(client._gap_since < 0 and client.hunter_rows[1][0] == 0, "checkpoint replaces state")
	var held := Protocol.input_packet(1, Vector2.ZERO, false, true)
	_check(held.size() == Protocol.INPUT_BYTES and Protocol.read_input(held, 0).is_empty()
		and Protocol.read_input(held, 0, true).interact and Protocol.read_input(held, 1, true).is_empty(), "interact flag version and sequence")
	client.free()

func _generated() -> void:
	for count in [4, 7, 10]:
		var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(count))
		var players := {}
		for slot in range(count):
			players[slot + 1] = map.center(map.spawns[slot])
		var host := LocalSession.new()
		host.hunter = Hunter.new(map, players, 60)
		var h := host.hunter
		_check(h.position == map.center(map.hunters[0]) and map.valid_position(h.position), "generated hunter starts valid")
		host.positions = players
		_check(var_to_bytes(host._hunter_checkpoint(0)).size() < 4096, "full checkpoint fits reliable channel")
		host.free()
		var valid := true
		var samples: Array[int] = []
		var path: Array[int] = []
		var sight: Array[int] = []
		h.profile = true
		for tick in range(1, 1201):
			var start := Time.get_ticks_usec()
			h.step(players, {}, tick, tick * 1000 / 60)
			samples.append(Time.get_ticks_usec() - start)
			path.append(h.path_us)
			sight.append(h.sight_us)
			valid = valid and map.valid_position(h.position)
		_check(valid and h.nav.builds <= 102, "20s fixed-step collision and distance-field budget")
		samples.sort()
		path.sort()
		sight.sort()
		print("HUNTER OFFLINE players=%d ticks=%d simulation_p95_us=%d simulation_p99_us=%d path_max_us=%d sight_max_us=%d builds=%d replans=%d" %
			[count, samples.size(), samples[1139], samples[1187], path.back(), sight.back(), h.nav.builds, h.replans])
