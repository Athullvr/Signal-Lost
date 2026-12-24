extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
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
	_descriptors_and_seeds()
	_stations_and_relay()
	_shortcut_door()
	_flashlight_and_blackout()
	_extraction_and_outcomes()
	_wire_and_recovery()
	_workload_sample_gate()
	print("COMPLETE UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL ", label)

func _make_room_map() -> Maze:
	var map := Maze.new()
	map.width = 17
	map.height = 9
	map.tiles.resize(17 * 9)
	map.tiles.fill(0)
	for y in range(1, 8):
		for x in range(1, 16):
			map.tiles[map.index(Vector2i(x, y))] = 1
	map.spawns = PackedInt32Array([map.index(Vector2i(1, 1)), map.index(Vector2i(1, 7)), map.index(Vector2i(3, 1)), map.index(Vector2i(3, 7))])
	map.hunters = PackedInt32Array([map.index(Vector2i(15, 7))])
	map.hiding = PackedInt32Array([map.index(Vector2i(15, 1))])
	map.exit_cell = map.index(Vector2i(13, 4))
	map.objectives = PackedInt32Array([map.index(Vector2i(5, 4)), map.index(Vector2i(9, 4))])
	map.config = Maze.defaults(4)
	return map

func _make_bridge_map() -> Maze:
	# Two chambers connected by ONE single-tile bridge at (8, 4).
	var map := Maze.new()
	map.width = 17
	map.height = 9
	map.tiles.resize(17 * 9)
	map.tiles.fill(0)
	for y in range(1, 8):
		for x in range(1, 8):
			map.tiles[map.index(Vector2i(x, y))] = 1
		for x in range(9, 16):
			map.tiles[map.index(Vector2i(x, y))] = 1
	map.tiles[map.index(Vector2i(8, 4))] = 1
	map.spawns = PackedInt32Array([map.index(Vector2i(2, 4))])
	map.hunters = PackedInt32Array([map.index(Vector2i(14, 7))])
	map.hiding = PackedInt32Array([map.index(Vector2i(14, 1))])
	map.exit_cell = map.index(Vector2i(13, 4))
	map.objectives = PackedInt32Array([map.index(Vector2i(5, 4))])
	map.config = Maze.defaults(4)
	return map

func _descriptors_and_seeds() -> void:
	for count in [4, 7, 10]:
		var expected_req := 3 if count == 4 else (4 if count == 7 else 5)
		for s in range(100):
			var map: Maze = Maze.generate(s, Maze.VERSION, Maze.defaults(count))
			_check(map != null, "seed %d count %d generates" % [s, count])
			var desc := SignalRound.build_descriptor(map)
			_check(SignalRound.validate_descriptor(map, desc), "descriptor valid seed=%d count=%d" % [s, count])
			_check(int(desc.required) == expected_req, "required count seed=%d count=%d" % [s, count])
			var packed := SignalRound.pack_descriptor(desc)
			var unpacked := SignalRound.unpack_descriptor(map, packed)
			_check(not unpacked.is_empty(), "descriptor roundtrip seed=%d count=%d" % [s, count])
			var d1 := SignalRound.descriptor_digest(desc, map.digest())
			var d2 := SignalRound.descriptor_digest(unpacked, map.digest())
			_check(d1 == d2 and d1.length() == 64, "descriptor digest deterministic seed=%d count=%d" % [s, count])

	# Verify seed 2026 facts recorded in PHASE_04C_DESIGN.md.
	var expected_2026 := {
		4: {"pad2": 256, "candidates": 41, "door": 135},
		7: {"pad2": 529, "candidates": 79, "door": 342},
		10: {"pad2": 736, "candidates": 128, "door": 570},
	}
	for count in [4, 7, 10]:
		var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(count))
		var desc := SignalRound.build_descriptor(map)
		var last_st: Dictionary = desc.stations.back()
		_check(last_st.is_relay and last_st.pads.size() == 2, "seed 2026 relay present count=%d" % count)
		_check(last_st.pads[1] == expected_2026[count].pad2, "seed 2026 pad2 count=%d got=%d" % [count, last_st.pads[1]])
		_check(desc.door_candidates == expected_2026[count].candidates, "seed 2026 door_candidates count=%d got=%d" % [count, desc.door_candidates])
		_check(desc.door_cell == expected_2026[count].door, "seed 2026 door_cell count=%d got=%d" % [count, desc.door_cell])

func _stations_and_relay() -> void:
	var map := _make_room_map()
	var desc := SignalRound.build_descriptor(map)
	var roster := {1: "A", 2: "B", 3: "C"}
	var h := Hunter.new(map, roster, 60)
	var sr := SignalRound.new(map, roster, 60, 1, desc, map.digest(), 0)
	var t0_pos := map.center(desc.stations[0].pads[0])
	var r0_pos := map.center(desc.stations[1].pads[0])
	var r1_pos := map.center(desc.stations[1].pads[1])
	var players := {1: t0_pos, 2: r0_pos, 3: r1_pos}

	# Terminal solo completion: 6 * 60 = 360 ticks.
	for t in range(1, 360):
		sr.resolve_interactions(h, players, {1: true}, {}, t, t * 16)
	_check(sr.station_state[0] == SignalRound.StationState.WORKING and sr.fragments == 0, "terminal almost done at 359 ticks")
	sr.resolve_interactions(h, players, {1: true}, {}, 360, 360 * 16)
	_check(sr.station_state[0] == SignalRound.StationState.COMPLETE and sr.fragments == 1 and not sr.exit_unlocked, "terminal completes once at 360 ticks")
	# Duplicate hold ignored.
	sr.resolve_interactions(h, players, {1: true}, {}, 361, 361 * 16)
	_check(sr.fragments == 1, "completed station ignores further holds")
	# Machinery noise hook fired and rate-limited.
	_check(h._noise_id >= 1, "machinery noise emitted on validated work")

	# Relay pause/resume and solo vs co-op rate (18 * 60 = 1080 units).
	sr.resolve_interactions(h, players, {2: true}, {}, 400, 400 * 16)
	_check(sr.station_work[1] == 1 and sr.station_rate[1] == 1, "relay solo advances 1 unit/tick")
	sr.resolve_interactions(h, players, {}, {}, 401, 401 * 16)
	_check(sr.station_state[1] == SignalRound.StationState.PAUSED and sr.station_work[1] == 1, "relay pauses and keeps earned work")
	# Co-op advances 3 units/tick.
	var remaining := 1080 - sr.station_work[1]
	var ticks_needed := ceili(remaining / 3.0)
	for i in range(ticks_needed):
		sr.resolve_interactions(h, players, {2: true, 3: true}, {}, 410 + i, (410 + i) * 16)
	_check(sr.station_state[1] == SignalRound.StationState.COMPLETE and sr.fragments == 2 and sr.exit_unlocked, "co-op relay completes and unlocks exit atomically")

	# Captured and disconnected players cannot contribute.
	var sr2 := SignalRound.new(map, roster, 60, 2, desc, map.digest(), 0)
	h.rows[2][0] = Hunter.Status.CAPTURED
	sr2.resolve_interactions(h, players, {2: true}, {}, 1, 16)
	_check(sr2.station_work[1] == 0, "captured player cannot operate station")
	h.depart(3, 20)
	sr2.resolve_interactions(h, players, {3: true}, {}, 2, 32)
	_check(sr2.station_work[1] == 0, "disconnected player cannot operate station")

	# Competing claimants on same pad: incumbent retains, otherwise lowest peer ID.
	var sr3 := SignalRound.new(map, roster, 60, 3, desc, map.digest(), 0)
	var h3 := Hunter.new(map, roster, 60)
	var p3 := {1: t0_pos, 2: t0_pos, 3: r0_pos}
	sr3.resolve_interactions(h3, p3, {2: true, 1: true}, {}, 1, 16)
	_check(sr3.station_operators[0][0] == 1, "lowest peer ID wins initial claim")
	sr3.resolve_interactions(h3, p3, {1: true, 2: true}, {}, 2, 32)
	_check(sr3.station_operators[0][0] == 1, "incumbent retains claim")
	sr3.resolve_interactions(h3, p3, {2: true}, {}, 3, 48)
	_check(sr3.station_operators[0][0] == 2, "release transfers claim to waiting teammate")

func _shortcut_door() -> void:
	# Use seed 2026 4-player map (known door cell 135).
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	var desc := SignalRound.build_descriptor(map)
	var roster := {1: "A", 2: "B", 3: "C", 4: "D"}
	var h := Hunter.new(map, roster, 60)
	var sr := SignalRound.new(map, roster, 60, 1, desc, map.digest(), 0)
	var players := {}
	for i in range(4):
		players[i + 1] = map.center(map.spawns[i])
	var initial_digest := map.digest()
	_check(sr.door_cell == 135 and map.tiles[135] == 0, "door starts closed")

	# Reject opening when actor occupies/grazes door cell.
	var saved_p1: Vector2 = players[1]
	players[1] = map.center(sr.door_cell) + Vector2(Maze.CELL_SIZE * 0.5 + 2.0, 0)
	var blocked := sr.try_door_mutation(h, players, 10, sr.door_open_ms)
	_check(blocked.is_empty() and sr.door_rejections == 1 and sr.map_revision == 0 and map.tiles[sr.door_cell] == 0, "door rejects grazing occupancy")
	players[1] = saved_p1

	# Succeed opening after retry window; verify BFS invalidation and digest update.
	h.nav.refresh(h.position)
	var old_builds := h.nav.builds
	var opened := sr.try_door_mutation(h, players, 20, sr.door_open_ms + SignalRound.DOOR_RETRY_MS)
	_check(not opened.is_empty() and sr.map_revision == 1 and map.tiles[sr.door_cell] == 1 and h.nav.origin == -1, "door opens and invalidates hunter nav")
	h.nav.refresh(h.position)
	_check(h.nav.builds == old_builds + 1, "hunter rebuilds BFS after door change")

	# Reject closing when active rescue LOS intersects door cell.
	var door_pos := map.center(sr.door_cell)
	var saved_p2: Vector2 = players[2]
	h.rows[1][0] = Hunter.Status.CAPTURED
	h.rows[1][1] = sr.door_endpoints[0]
	players[1] = map.center(sr.door_endpoints[0])
	players[2] = map.center(sr.door_endpoints[1])
	h.holds[2] = [1, 999999]
	var los_blocked := sr.try_door_mutation(h, players, 30, sr.door_close_ms)
	_check(los_blocked.is_empty() and sr.door_last_rejection == "rescue_los" and sr.map_revision == 1, "door rejects closing across active rescue LOS")
	h.holds.clear()
	h.rows[1][0] = Hunter.Status.ACTIVE
	players[2] = saved_p2
	players[1] = saved_p1

	# Succeed closing; verify digest returns to initial while revision advances to 2.
	var closed := sr.try_door_mutation(h, players, 40, sr.door_close_ms + SignalRound.DOOR_RETRY_MS)
	_check(not closed.is_empty() and sr.map_revision == 2 and map.tiles[sr.door_cell] == 0 and sr.map_digest == initial_digest, "door closes and recurs base digest at revision 2")

	# Bridge-cut map rejects closing sole bridge.
	var bridge := _make_bridge_map()
	var bdesc := SignalRound.build_descriptor(bridge)
	var bsr := SignalRound.new(bridge, {1: "A"}, 60, 1, bdesc, bridge.digest(), 0)
	var bh := Hunter.new(bridge, {1: "A"}, 60)
	bsr.door_cell = bridge.index(Vector2i(8, 4))
	bsr.door_endpoints = PackedInt32Array([bridge.index(Vector2i(7, 4)), bridge.index(Vector2i(9, 4))])
	var bplayers := {1: bridge.center(bridge.spawns[0])}
	var reason := bsr._validate_door_change(bh, bplayers, 0)
	_check(reason == "routes_disconnected", "bridge-cut fixture rejects disconnecting mutation")

func _flashlight_and_blackout() -> void:
	var map := _make_room_map()
	var desc := SignalRound.build_descriptor(map)
	var sr := SignalRound.new(map, {1: "A"}, 60, 1, desc, map.digest(), 0)
	sr.update_lamp(1, true, true, 1000, 1)
	_check(sr.lamps[1].on, "lamp turns on")
	# Cooldown blocks immediate toggle.
	sr.update_lamp(1, false, true, 1100, 2)
	_check(sr.lamps[1].on, "cooldown blocks rapid toggle")
	# Battery depletes after 120s.
	sr.update_lamp(1, true, true, 121000, 10)
	_check(not sr.lamps[1].on and sr.lamp_charge_at(1, 121000) == 0, "lamp depletes and forces off")
	# Force off requires observed OFF before rearming.
	var sr2 := SignalRound.new(map, {1: "A"}, 60, 2, desc, map.digest(), 0)
	sr2.update_lamp(1, true, true, 1000, 1)
	sr2.force_lamp_off(1, 2000, 2, true)
	sr2.update_lamp(1, true, true, 3000, 3)
	_check(not sr2.lamps[1].on, "needs_off prevents auto-rearm after rescue")
	sr2.update_lamp(1, false, true, 3500, 4)
	sr2.update_lamp(1, true, true, 4000, 5)
	_check(sr2.lamps[1].on, "observed OFF rearms lamp")

	# Blackout schedule boundaries & stalled-time skipping.
	var sr3 := SignalRound.new(map, {1: "A"}, 60, 3, desc, map.digest(), 0)
	sr3.update_blackout(119999, 1)
	_check(not sr3.blackout_active, "blackout inactive before start")
	sr3.update_blackout(120000, 2)
	_check(sr3.blackout_active and sr3.blackout_end_ms == 130000, "blackout starts at 120s")
	sr3.update_blackout(130000, 3)
	_check(not sr3.blackout_active, "blackout ends after 10s")
	# Fully missed second blackout skipped cleanly.
	sr3.update_blackout(350000, 4)
	_check(not sr3.blackout_active and sr3.blackout_index == 2, "fully missed blackout skipped")

func _extraction_and_outcomes() -> void:
	var map := _make_room_map()
	var desc := SignalRound.build_descriptor(map)
	var roster := {1: "A", 2: "B"}
	var h := Hunter.new(map, roster, 60)
	var sr := SignalRound.new(map, roster, 60, 1, desc, map.digest(), 0)
	sr.exit_unlocked = true
	var gate_pos := map.center(map.exit_cell)
	var players := {1: gate_pos, 2: gate_pos}
	# Both start eligible at tick start; hold 1s to extract together in sorted ID order.
	var elig := {1: true, 2: true}
	sr.resolve_interactions(h, players, {1: true, 2: true}, elig, 1, 1000)
	_check(sr.gate_holds.size() == 2, "both exit holds started")
	var escaped := sr.resolve_interactions(h, players, {1: true, 2: true}, elig, 61, 2000)
	_check(escaped == [1, 2], "simultaneous escapes sorted by peer ID")
	for id: int in escaped:
		h.rows[id] = [Hunter.Status.ESCAPED, -1, 0, 0, "Extracted."]
	_check(h.outcome() == Round.Outcome.VICTORY, "all escaped is VICTORY")

	# Early escape does not end round while teammate is captured.
	var h2 := Hunter.new(map, roster, 60)
	h2.rows[1] = [Hunter.Status.ESCAPED, -1, 0, 0, "Extracted."]
	h2.rows[2] = [Hunter.Status.CAPTURED, map.hiding[0], 50000, 0, ""]
	_check(h2.outcome() == Round.Outcome.NONE, "captured teammate keeps round alive after escape")
	h2.rows[2] = [Hunter.Status.ELIMINATED, -1, 0, 0, "Rescue window expired."]
	_check(h2.outcome() == Round.Outcome.PARTIAL_ESCAPE, "one escaped and one lost is PARTIAL_ESCAPE")

	# Terminal row survives later disconnect.
	h2.depart(1, 60000)
	_check(h2.rows[1][0] == Hunter.Status.ESCAPED, "escaped row preserved on disconnect")

func _wire_and_recovery() -> void:
	# 10-player max-length UTF-8 checkpoint stays under 4096 bytes.
	var map10: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(10))
	var roster10 := {}
	var positions10 := {}
	for i in range(10):
		roster10[i + 1] = "Operative_Number_%02d_XXXX" % (i + 1)
		positions10[i + 1] = map10.center(map10.spawns[i])
	var host := LocalSession.new()
	host.complete_mode = true
	host.hunter_mode = true
	host.hosting = true
	host.development = true
	host.roster = roster10
	host.positions = positions10
	host.world = map10
	host._descriptor = SignalRound.build_descriptor(map10)
	host._map_digest = map10.digest()
	host.hunter = Hunter.new(map10, roster10, 60)
	host.signal_round = SignalRound.new(map10, roster10, 60, 1, host._descriptor, host._map_digest, 0)
	host.round_state.begin(1, 0, 1000)
	var ckpt_bytes := var_to_bytes(host._complete_checkpoint(0, true)).size()
	_check(ckpt_bytes < 4096, "10-player initial checkpoint under 4096 bytes (got %d)" % ckpt_bytes)
	print("COMPLETE CHECKPOINT 10p bytes=%d" % ckpt_bytes)

	# v4 input flag validation (bit 2 lamp allowed only in complete_mode).
	var lamp_in := Protocol.input_packet(1, Vector2.ZERO, false, false, true)
	_check(Protocol.read_input(lamp_in, 0, true, false).is_empty(), "v3 rejects lamp flag bit 2")
	_check(Protocol.read_input(lamp_in, 0, true, true).lamp, "v4 accepts lamp flag bit 2")

	# Delta gap triggers recovery freeze and checkpoint clears it atomically.
	var client := LocalSession.new()
	client.complete_mode = true
	client.hunter_mode = true
	client.world = map10
	client.roster = roster10
	client._descriptor = host._descriptor
	client._map_digest = host._map_digest
	client.round_state.begin(1, 0, 1000)
	client.playing = true
	var init_ckpt := host._complete_checkpoint(0, true)
	client._receive_complete_control(init_ckpt)
	_check(client.complete_ready and not client.door_recovery_frozen, "client accepts initial complete_state")
	var gap_pkt := Protocol.delta_packet(1, 5, 10, SignalRound.DeltaKind.BLACKOUT, PackedByteArray([1, 0, 10]))
	client._receive_complete_control(["complete_delta", gap_pkt])
	_check(client.door_recovery_frozen and client._gap_since >= 0 and client.hunter_watermark == 0, "delta gap freezes recovery")
	host.hunter_watermark = 5
	var repair := host._complete_checkpoint(0, false)
	client._receive_complete_control(repair)
	_check(not client.door_recovery_frozen and client.hunter_watermark == 5, "checkpoint clears recovery freeze")

	# Clean reset on return to lobby.
	host.round_state.transition(1, Round.Phase.COUNTDOWN, 0, 100, Round.Outcome.NONE)
	host.round_state.transition(1, Round.Phase.ACTIVE, 100, 5000, Round.Outcome.NONE)
	host.finish_round(Round.Outcome.TIME_EXPIRED, "Time expired.", 5100)
	_check(host.round_state.outcome == Round.Outcome.TIME_EXPIRED, "timeout finishes round")
	host.return_to_lobby()
	_check(host.signal_round == null and not host.complete_ready and host.map_revision == 0 and host.hunter_watermark == 0, "return_to_lobby clears complete state")

	host.free()
	client.free()

func _workload_sample_gate() -> void:
	# Regression for Phase 04C.1: complete-bench must emit checkpoints and
	# write its sample at end_tick + simulation_hz without blocking on _rescue_tick > 0.
	const Workload = preload("res://tests/arena_workload.gd")
	var w := Workload.new()
	var s := LocalSession.new()
	s.complete_mode = true
	s.hunter_mode = true
	s.roster = {1: "Host"}
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	s.world = map
	s.positions = {1: map.center(map.spawns[0])}
	s.hunter_position = map.center(map.hunters[0])
	s.hunter_rows = {1: [Hunter.Status.ACTIVE, -1, 0, 0, ""]}
	s.acks = {1: 1}
	w.session = s
	w._config = {"players": 1, "warmup": 0, "duration": 1, "workload": "mixed"}
	w._started = true
	w._starting_positions = s.positions.duplicate()
	w._sample = {"duration_seconds": 1.0, "errors": [], "disconnections": []}
	w._output = "/tmp"
	w._slot = 99
	w._rescue_tick = 0
	var end_tick := w._end_tick()
	# Simulate a snapshot past end_tick (without triggering _write_sample yet).
	w._on_snapshot(end_tick + 1)
	_check(w._checkpoints.has(str(end_tick + 1)) and w._hunter_checkpoints.has(str(end_tick + 1)),
		"complete-bench records checkpoints without _rescue_tick > 0")
	s.free()
	w.free()

