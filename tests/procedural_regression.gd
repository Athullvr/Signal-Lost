extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const Protocol = preload("res://networking/protocol.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const Session = preload("res://networking/session.gd")

class LocalSession extends Session:
	var outbox: Array[Array] = []

	func _send_control(id: int, message: Array) -> void:
		outbox.append([id, bytes_to_var(var_to_bytes(message))])

const SEED_ZERO_DIGESTS := {
	4: "c5a5639d76847700fdb40efa6a41fc6b917126614840f24d30660386c6ea2a14",
	7: "b08e8f09c9cd1ebd0d221d02cbb33ea471b80acb6a2bdbc7ba1908e848804282",
	10: "18fcd6cbba9dabc94338b1c24257da989aa56e81ea76e929d85b3cc2afd1ed73",
}

var _failures := 0
var _passed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_generation()
	_test_round()
	_test_barrier()
	_test_rejection()
	_test_main_view()
	print("WORLD UNIT passed=%d failed=%d" % [_passed, _failures])
	quit(0 if _failures == 0 else 1)

func _test_generation() -> void:
	for players in [4, 7, 10]:
		var settings := Maze.defaults(players)
		var layout_hashes := {}
		var total_us := 0
		var max_us := 0
		var max_retry := 0
		var floor_min := 10000
		var floor_max := 0
		var loop_min := 10000
		var loop_max := 0
		var route_max := 0
		var fewest_dead_ends := 10000
		for seed in range(100):
			var before := Time.get_ticks_usec()
			var maze: Maze = Maze.generate(seed, Maze.VERSION, settings)
			var elapsed := Time.get_ticks_usec() - before
			total_us += elapsed
			max_us = maxi(max_us, elapsed)
			_check(maze != null, "generation %d players seed %d" % [players, seed])
			if maze == null:
				continue
			var repeated: Maze = Maze.generate(seed, Maze.VERSION, settings)
			_check(repeated != null and maze.digest() == repeated.digest() and maze.tiles == repeated.tiles,
				"determinism %d players seed %d" % [players, seed])
			layout_hashes[maze.tiles.hex_encode()] = true
			var required := maze.objectives.duplicate()
			required.append(maze.exit_cell)
			required.append_array(maze.hunters)
			required.append_array(maze.hiding)
			_check(maze.valid_layout() and maze.routes_connected(maze.spawns, required), "validated spawns and routes")
			var overlay := maze.tiles.duplicate()
			overlay[maze.exit_cell] = 0
			_check(not maze.routes_connected(maze.spawns, required, overlay), "blocked required route rejected")
			var floors := 0
			var edges := 0
			var dead_ends := 0
			var collision_agrees := true
			for cell in range(maze.tiles.size()):
				var open := maze.tiles[cell] == 1
				collision_agrees = collision_agrees and (maze.valid_position(maze.center(cell)) == open)
				if open:
					floors += 1
					var degree := maze.degree(cell)
					edges += degree
					dead_ends += int(degree == 1)
					for step in Maze.DIRECTIONS:
						var boundary := maze.center(cell) + Vector2(step) * (Maze.CELL_SIZE * 0.5 - 1.0)
						var neighbor := maze.coordinates(cell) + step
						collision_agrees = collision_agrees and (maze.valid_position(boundary) == maze.floor_at(neighbor))
			_check(collision_agrees, "logical floors, corridor seams and wall clearance agree")
			@warning_ignore("integer_division")
			var loops := edges / 2 - floors + 1
			_check(loops >= settings.loops, "connected topology retains configured independent cycles")
			fewest_dead_ends = mini(fewest_dead_ends, dead_ends)
			max_retry = maxi(max_retry, maze.attempt)
			floor_min = mini(floor_min, floors)
			floor_max = maxi(floor_max, floors)
			loop_min = mini(loop_min, loops)
			loop_max = maxi(loop_max, loops)
			for spawn in maze.spawns:
				var distances := maze.distances(spawn)
				for target in required:
					route_max = maxi(route_max, distances[target])
			if seed == 0:
				print("WORLD fixture players=%d seed=0 digest=%s" % [players, maze.digest()])
				_check(maze.digest() == SEED_ZERO_DIGESTS[players], "frozen v2 generator vector")
				_check(maze.digest() == _reference_digest(maze), "canonical little-endian reference encoding")
		_check(layout_hashes.size() == 100, "100 distinct tile layouts for %d players" % players)
		print("WORLD stats players=%d seeds=100 mean_ms=%.3f max_ms=%.3f max_retry=%d floors=%d..%d cycles=%d..%d longest_required_tiles=%d fewest_dead_ends=%d" %
			[players, total_us / 100000.0, max_us / 1000.0, max_retry, floor_min, floor_max, loop_min, loop_max, route_max, fewest_dead_ends])
	_check(Maze.generate(-1, Maze.VERSION, Maze.defaults(4)) == null, "seed bounds")
	_check(Maze.generate(0, Maze.VERSION - 1, Maze.defaults(4)) == null, "unsupported generator version")
	_check(Maze.generate(0, Maze.VERSION, {}) == null, "missing config fields")
	var bad := Maze.defaults(4)
	bad.width = 300000
	_check(Maze.generate(0, Maze.VERSION, bad) == null, "untrusted dimensions bounded")
	_check(Maze.generate(Maze.MAX_SEED, Maze.VERSION, Maze.defaults(1)) != null, "unsigned edge seed and solo roster")

func _reference_digest(maze: Maze) -> String:
	var words := PackedInt32Array([Maze.VERSION, maze.seed, maze.attempt, Maze.CELL_SIZE, maze.config.theme,
		maze.width, maze.height, maze.config.players, maze.config.loops, maze.config.rooms, maze.config.objectives])
	var bytes := "SLMAP".to_ascii_buffer()
	bytes.append_array(words.to_byte_array())
	bytes.append_array(maze.tiles)
	for list in [maze.spawns, maze.objectives, maze.hunters, maze.hiding, PackedInt32Array([maze.exit_cell])]:
		bytes.append_array(PackedInt32Array([list.size()]).to_byte_array())
		bytes.append_array(list.to_byte_array())
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(bytes)
	return hash_context.finish().hex_encode()

func _host() -> LocalSession:
	var server := LocalSession.new()
	server.hosting = true
	server.admitted = true
	server.development = true
	server.local_id = 1
	server.roster = {1: "Host", 2: "Crew"}
	server.snapshot_hz = 0
	server.active_ms = 1250
	server.countdown_ms = 350
	return server

func _client(server: LocalSession, id := 2) -> LocalSession:
	var client := LocalSession.new()
	client.local_id = id
	client.admitted = true
	client.roster = server.roster.duplicate()
	return client

func _deliver(from: LocalSession, to: LocalSession) -> void:
	for entry in from.outbox:
		if entry[0] == to.local_id:
			to._handle_control_message(from.local_id, entry[1])
	from.outbox.clear()

func _test_round() -> void:
	var server := _host()
	var client := _client(server)
	_check(server.start_game(2026) and not server.playing and not server.can_start(), "start locks roster and waits for map")
	var old_world: Array = server.outbox[0][1].duplicate(true)
	_deliver(server, client)
	_check(client.world != null and client.world.digest() == server.world.digest() and client.positions == server.positions,
		"client reconstructs digest and authoritative spawns")
	server._accept_map_ack(3, ["map_ready", 1, server.world.digest(), ""], Time.get_ticks_msec())
	_check(server.round_state.phase == RoundState.Phase.WORLD_INITIALIZATION, "unassigned sender cannot satisfy barrier")
	_deliver(client, server)
	_deliver(server, client)
	_check(server.round_state.phase == RoundState.Phase.COUNTDOWN and client.round_state.phase == RoundState.Phase.COUNTDOWN,
		"verified peer opens synchronized countdown")
	var deadline := server.round_state.deadline_ms
	server._advance_round(deadline - 1)
	_check(not server.playing, "movement disabled until countdown expires")
	server._advance_round(deadline)
	_deliver(server, client)
	_check(server.playing and client.playing and server.round_state.remaining_ms(deadline) == server.active_ms,
		"host activates round for configured duration")

	var point: Vector2 = server.positions[2]
	var slot: int = server.world.spawns[1]
	var into_wall := Vector2.ZERO
	for step in Maze.DIRECTIONS:
		if not server.world.floor_at(server.world.coordinates(slot) + step):
			into_wall = Vector2(step)
			break
	# Use a floor against a wall if the chosen spawn is an intersection.
	if into_wall == Vector2.ZERO:
		for cell in range(server.world.tiles.size()):
			if server.world.tiles[cell] == 1 and server.world.degree(cell) == 1:
				for step in Maze.DIRECTIONS:
					if not server.world.floor_at(server.world.coordinates(cell) + step):
						into_wall = Vector2(step)
						break
				point = server.world.center(cell)
				break
	server.positions[2] = point
	var input := Protocol.input_packet(1, into_wall, true)
	_check(not server._accept_intent(2, Protocol.stamp_round(input, 0)), "previous-round input rejected")
	_check(not server._accept_intent(2, Protocol.stamp_round(Protocol.input_packet(1, Vector2(2, 0), true), 1)),
		"invalid procedural movement input rejected")
	_check(server._accept_intent(2, Protocol.stamp_round(input, 1)), "current-round remote input accepted")
	for frame in range(14):
		server._server_tick()
	var stopped: Vector2 = server.positions[2]
	_check(into_wall != Vector2.ZERO and stopped.distance_to(point) > 0
		and stopped.distance_to(point) <= Maze.CELL_SIZE / 2.0 - 9.0
		and server.acks[2] == 1 and server.world.valid_position(stopped), "authoritative sprint stops at generated wall")
	var snapshot := Protocol.snapshot_packet(client._revision, 50, 1, server.positions, server.acks)
	_check(client._decode_snapshot(Protocol.stamp_round(snapshot, 0)).is_empty(), "old-round snapshot rejected")
	_check(not client._decode_snapshot(Protocol.stamp_round(snapshot, 1)).is_empty(), "current generated-geometry snapshot accepted")

	server._advance_round(server.round_state.deadline_ms - 1)
	_check(server.playing, "active round lasts until deadline")
	server._advance_round(server.round_state.deadline_ms)
	_deliver(server, client)
	_check(not server.playing and not client.playing and client.round_state.outcome == RoundState.Outcome.TIME_EXPIRED
		and client.positions == server.positions, "host expiry resolves both peers at the final authoritative poses")
	_check(not server._accept_intent(2, Protocol.stamp_round(input, 1)), "terminal round rejects input")
	_check(server.return_to_lobby(), "host returns after expiry")
	_deliver(server, client)
	_check(server.world == null and client.world == null and client.positions.is_empty() and server.acks.is_empty()
		and server.tick == 0 and client.tick == 0 and server.can_start(), "round data clears and roster can start again")
	_check(server.start_game(2027), "second round starts")
	_deliver(server, client)
	client._handle_control_message(1, old_world)
	client._accept_phase(["phase", 1, RoundState.Phase.COUNTDOWN, 350, RoundState.Outcome.NONE, "old"])
	server._accept_map_ack(2, ["map_ready", 1, server.world.digest(), ""], Time.get_ticks_msec())
	_check(client.round_state.id == 2 and client.world.seed == 2027
		and client.round_state.phase == RoundState.Phase.WORLD_INITIALIZATION
		and server.round_state.phase == RoundState.Phase.WORLD_INITIALIZATION, "stale init, phase and acknowledgement rejected")
	_deliver(client, server)
	_check(server.round_state.phase == RoundState.Phase.COUNTDOWN, "second round accepts its own acknowledgement")
	server.free()
	client.free()

func _test_barrier() -> void:
	var server := _host()
	for id in range(3, 8):
		server.roster[id] = "Crew %d" % id
	_check(server.start_game(2026) and server.outbox.size() == 6, "seven-player initialization fanout")
	var digest := server.world.digest()
	for id in range(2, 7):
		server._accept_map_ack(id, ["map_ready", 1, digest, ""], Time.get_ticks_msec())
	server._accept_map_ack(2, ["map_ready", 1, digest, ""], Time.get_ticks_msec())
	_check(server.round_state.phase == RoundState.Phase.WORLD_INITIALIZATION,
		"duplicate acknowledgement does not satisfy another peer's slot")
	server._accept_map_ack(7, ["map_ready", 1, digest, ""], Time.get_ticks_msec())
	_check(server.round_state.phase == RoundState.Phase.COUNTDOWN, "six distinct remote peers satisfy barrier")
	server._peer_disconnected(7)
	_check(server.can_start() and server.world == null, "countdown disconnect resets the verified world")
	server.free()

func _test_rejection() -> void:
	for field in [2, 4, 5, 6]:
		var server := _host()
		var client := _client(server)
		server.start_game(111)
		var message: Array = server.outbox[0][1]
		match field:
			2: message[field] = Maze.VERSION + 1
			4: message[field].width = -2
			5: message[field] = "incorrect digest"
			6: message[field][2] = message[field][1]
		_deliver(server, client)
		_check(client.world == null and not client.playing, "client refuses invalid world field %d" % field)
		_deliver(client, server)
		_deliver(server, client)
		_check(server.can_start() and client.round_state.phase == RoundState.Phase.LOBBY and not client.playing,
			"verification failure aborts both peers without dropping the roster")
		server.free()
		client.free()
	var server := _host()
	server.start_game(111)
	server._advance_round(server.round_state.deadline_ms)
	_check(server.can_start() and "timed out" in server.status, "missing acknowledgement times out to lobby")
	server.start_game(112)
	server._peer_disconnected(2)
	_check(server.can_start() and server.roster.size() == 1 and "disconnected" in server.status,
		"initializing disconnect returns remaining roster to lobby")
	_check(server.start_game(113) and server.round_state.phase == RoundState.Phase.COUNTDOWN,
		"development solo round satisfies the empty remote barrier")
	server.free()

func _test_main_view() -> void:
	var main := preload("res://ui/main.tscn").instantiate()
	root.add_child(main)
	var session: Session = main.get_node("Session")
	session.hosting = true
	session.development = true
	session.local_id = 1
	session.roster = {1: "Host"}
	_check(InputMap.action_get_events("move_right").size() == 2 and InputMap.has_action("sprint"),
		"production input mappings loaded")
	_check(session.start_game(2026), "normal scene displays solo procedural countdown")
	main._process(0)
	_check(main._view.visible and main._view._camera.enabled and main._interface.hud.clock.text.begins_with("Starting in "),
		"countdown enables camera and HUD")
	# Expire the countdown on the same clock that the real HUD reads.
	session.round_state.deadline_ms = Time.get_ticks_msec()
	session._advance_round(Time.get_ticks_msec())
	main._process(0)
	_check(main._interface.hud.clock.text == "08:00" and main._view._camera.position == session.positions[1],
		"active round HUD starts at eight minutes and follows the local spawn")
	session._advance_round(session.round_state.deadline_ms)
	_check(main._interface.return_button.visible and not main._interface.hud.clock.is_visible_in_tree(), "expiry shows the host return action")
	main._interface.return_button.pressed.emit()
	_check(not main._view.visible and not main._view._camera.enabled and main._interface.start_button.visible,
		"lobby reset hides world and restores the start controls")
	main.free()

func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failures += 1
		printerr("FAIL ", label)
