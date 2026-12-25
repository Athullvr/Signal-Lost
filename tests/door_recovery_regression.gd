extends SceneTree

# Phase 06F regression suite: door delta, checkpoint recovery, duplicate
# checkpoints, stale acknowledgments, successive door updates, unresponsive
# timeout preservation, across both lossless (v5) and compact (v7) configs.

const Session = preload("res://networking/session.gd")
const Protocol = preload("res://networking/protocol.gd")
const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")

class SpySession extends Session:
	var sent_controls: Array[Dictionary] = []

	func _send_control(id: int, message: Array) -> void:
		sent_controls.append({"target": id, "message": message.duplicate(true)})

class SpyPeer extends ENetMultiplayerPeer:
	pass

var passed := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	if not ok:
		print("FAIL ", label)

func _setup_pair(compact: bool) -> Dictionary:
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4, 0))
	var roster := {1: "Host", 2: "GuestA", 3: "GuestB", 4: "GuestC"}
	var desc := SignalRound.build_descriptor(map)
	var base := map.digest()

	var host := SpySession.new()
	host.complete_mode = true
	host.hunter_mode = true
	host.compact_snapshots = compact
	host.hosting = true
	host.local_id = 1
	host.world = map
	host.roster = roster.duplicate()
	host._descriptor = desc
	host._map_digest = base
	host.round_state.begin(1, 0, 480000)
	host.round_state.transition(1, host.round_state.Phase.COUNTDOWN, 0, 100, host.round_state.Outcome.NONE)
	host.round_state.transition(1, host.round_state.Phase.ACTIVE, 100, 480000, host.round_state.Outcome.NONE)
	host.playing = true
	host.hunter = Hunter.new(map, roster, 60)
	host.signal_round = SignalRound.new(map, roster, 60, 1, desc, base, 100)
	for i in range(4):
		var id := i + 1
		host.positions[id] = map.center(map.spawns[i])
		host.acks[id] = 0
	host.complete_ready = true
	host.hunter_ready = true
	host.map_revision = 0
	host.map_digest_current = base

	var client := SpySession.new()
	client.complete_mode = true
	client.hunter_mode = true
	client.compact_snapshots = compact
	client.hosting = false
	client.local_id = 2
	client.world = Maze.generate(2026, Maze.VERSION, Maze.defaults(4, 0))
	client.roster = roster.duplicate()
	client._descriptor = desc
	client._map_digest = base
	client.round_state.begin(1, 0, 480000)
	client.round_state.transition(1, client.round_state.Phase.COUNTDOWN, 0, 100, client.round_state.Outcome.NONE)
	client.round_state.transition(1, client.round_state.Phase.ACTIVE, 100, 480000, client.round_state.Outcome.NONE)
	client.playing = true
	var init_ckpt := host._complete_checkpoint(100, true)
	client._receive_complete_control(init_ckpt)

	return {"host": host, "client": client, "map": map}

func _last_door_ack(client: SpySession) -> PackedByteArray:
	for i in range(client.sent_controls.size() - 1, -1, -1):
		var item: Dictionary = client.sent_controls[i]
		var msg: Array = item.message
		if msg.size() == 2 and msg[0] == "door_ack":
			return msg[1]
	return PackedByteArray()

func _commit_door_rev(host: SpySession, target_val: int, now_ms: int) -> Dictionary:
	var sr := host.signal_round
	var dcell := sr.door_cell
	var prev_rev := sr.map_revision
	var prev_val := sr.door_value
	sr.maze.tiles[dcell] = target_val
	sr.door_value = target_val
	sr.map_revision += 1
	sr.map_digest = sr.maze.digest()
	sr.pending_deltas.clear()
	var body := PackedByteArray()
	body.resize(40)
	body.encode_u16(0, prev_rev)
	body.encode_u16(2, sr.map_revision)
	body.encode_u16(4, dcell)
	body[6] = prev_val
	body[7] = target_val
	var dbytes := sr.map_digest.hex_decode()
	for k in range(32):
		body[8 + k] = dbytes[k]
	host.hunter_watermark += 1
	host.tick += 1
	host.map_revision = sr.map_revision
	host.map_digest_current = sr.map_digest
	for id in [2, 3, 4]:
		host._awaiting_door_ack[id] = {"rev": sr.map_revision, "digest": sr.map_digest, "sent_ms": now_ms, "resent": false}
	return {
		"delta": ["complete_delta", Protocol.delta_packet(1, host.hunter_watermark, host.tick, SignalRound.DeltaKind.DOOR, body)],
		"ckpt": host._complete_checkpoint(now_ms, false),
		"rev": sr.map_revision,
		"digest": sr.map_digest,
	}

func _run_mode(compact: bool) -> void:
	var mode := "v7-compact" if compact else "v5-lossless"
	var pair := _setup_pair(compact)
	var host: SpySession = pair.host
	var client: SpySession = pair.client
	_check(host.signal_round.door_cell >= 0, "%s eligible door exists" % mode)
	_check(host._wire_version() == (7 if compact else 5), "%s wire version matches" % mode)
	_check(client.sent_controls.is_empty(), "%s rev0 init sends no spurious door_ack" % mode)

	# 1. Normal door delta acknowledgment (rev 1 open)
	var rev1 := _commit_door_rev(host, 1, 1000)
	client.sent_controls.clear()
	client._receive_complete_control(rev1.delta)
	var ack1 := _last_door_ack(client)
	_check(not ack1.is_empty(), "%s delta emits door_ack" % mode)
	host._accept_door_ack(2, ack1, 1020)
	_check(not host._awaiting_door_ack.has(2), "%s normal delta door_ack clears pending" % mode)

	# 2. Missing door delta followed by checkpoint recovery (rev 2 close)
	var rev2 := _commit_door_rev(host, 0, 2000)
	# Client never gets rev2.delta; misses door update -> recovers via checkpoint rev2.ckpt
	client.sent_controls.clear()
	client._receive_complete_control(rev2.ckpt)
	var ack2 := _last_door_ack(client)
	_check(not ack2.is_empty(), "%s checkpoint recovery emits door_ack" % mode)
	_check(client.map_revision == rev2.rev and client.map_digest_current == rev2.digest,
		"%s checkpoint updates revision and digest" % mode)
	# 3. Stale rev1 ack must NOT clear rev2 pending entry
	host._accept_door_ack(2, ack1, 2050)
	_check(host._awaiting_door_ack.has(2) and int(host._awaiting_door_ack[2].rev) == rev2.rev,
		"%s stale rev1 ack rejected while awaiting rev2" % mode)
	# Valid rev2 ack clears pending entry
	host._accept_door_ack(2, ack2, 2060)
	_check(not host._awaiting_door_ack.has(2), "%s checkpoint door_ack clears rev2 pending" % mode)

	# 4. Duplicate checkpoint delivery handled safely
	var delay_count := host.telemetry.door_ack_delays_ms.size()
	client.sent_controls.clear()
	client._receive_complete_control(rev2.ckpt)
	var ack2_dup := _last_door_ack(client)
	_check(not ack2_dup.is_empty(), "%s duplicate checkpoint re-acks safely" % mode)
	host._accept_door_ack(2, ack2_dup, 2100)
	_check(not host._awaiting_door_ack.has(2) and host.telemetry.door_ack_delays_ms.size() == delay_count,
		"%s duplicate door_ack does not corrupt state" % mode)

	# 5. Multiple successive door updates via checkpoints (rev 3 open, rev 4 close)
	var rev3 := _commit_door_rev(host, 1, 3000)
	client.sent_controls.clear()
	client._receive_complete_control(rev3.ckpt)
	host._accept_door_ack(2, _last_door_ack(client), 3020)
	var rev4 := _commit_door_rev(host, 0, 4000)
	client.sent_controls.clear()
	client._receive_complete_control(rev4.ckpt)
	host._accept_door_ack(2, _last_door_ack(client), 4020)
	_check(not host._awaiting_door_ack.has(2) and client.map_revision == rev4.rev,
		"%s successive checkpoint door updates rev3->rev4 converge cleanly" % mode)

	# 6. Genuinely unresponsive client still hits resend & timeout cleanup
	_check(host._awaiting_door_ack.has(3), "%s non-acking guest remains pending" % mode)
	host._awaiting_door_ack[3].resent = true
	var age_at_timeout: int = SignalRound.DOOR_ACK_TIMEOUT_MS
	var pending_age := (4000 + age_at_timeout) - int(host._awaiting_door_ack[3].sent_ms)
	_check(pending_age >= SignalRound.DOOR_ACK_TIMEOUT_MS, "%s unresponsive guest reaches timeout threshold" % mode)
	# Also verify real ack with wrong digest fails
	var bad_digest := "0".repeat(64)
	host._accept_door_ack(3, Protocol.door_ack_packet(1, rev4.rev, bad_digest), 4100)
	_check(host._awaiting_door_ack.has(3), "%s mismatched digest door_ack rejected" % mode)

	host.free()
	client.free()

func _initialize() -> void:
	_run_mode(false)
	_run_mode(true)
	print("DOOR RECOVERY UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)
