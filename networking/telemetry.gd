extends RefCounted

var hunter_us: Array[int] = []
var hunter_sight_us: Array[int] = []
var hunter_decision_us: Array[int] = []
var hunter_path_us: Array[int] = []
var hunter_builds := 0
var hunter_replans := 0
var hunter_events := {}
var hunter_transitions := {}
var hunter_snapshot_bytes := 0
var complete_events := {}
var complete_event_bytes := {}
var complete_recovery_requests := 0
var door_attempts := 0
var door_rejections := 0
var door_validation_us: Array[int] = []
var door_ack_delays_ms: Array[int] = []

var active := false
var started_usec := 0
var elapsed := 0.0
var application := {"upload": 0, "download": 0}
var transport := {"upload": 0, "download": 0}
var packets := {"upload": 0, "download": 0}
var transport_available := false
var tick_ms: Array[float] = []
var frame_ms: Array[float] = []
var enet_samples: Array[Dictionary] = []
var input_count := 0
var snapshot_count := 0
var next_poll := 0
var errors: Array[String] = []
var disconnections: Array[int] = []

func begin(peer: ENetMultiplayerPeer) -> void:
	if peer != null:
		_read_transport(peer, false)
	started_usec = Time.get_ticks_usec()
	next_poll = started_usec + 1_000_000
	active = true

func sample_peers(peer: ENetMultiplayerPeer, remote_ids: Array[int]) -> void:
	if not active or Time.get_ticks_usec() < next_poll:
		return
	var now := Time.get_ticks_usec()
	next_poll = now + 1_000_000
	if peer == null:
		return
	_read_transport(peer, true)
	for id in remote_ids:
		var connection := peer.get_peer(id)
		if connection != null:
			_sample_peer(id, connection, now)

func _sample_peer(id: int, connection: ENetPacketPeer, now: int) -> void:
	if connection.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	enet_samples.append({
		"peer": id,
		"seconds": (now - started_usec) / 1e6,
		"rtt_ms": connection.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
		"rtt_variance_ms": connection.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME_VARIANCE),
		"reliable_loss_ratio": connection.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / ENetPacketPeer.PACKET_LOSS_SCALE 			if connection.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS_EPOCH) > 0 else null,
	})

func account(direction: String, size: int) -> void:
	if active:
		application[direction] += size

# Submission-to-applied-snapshot latency on the client's own clock. Acks are matched
# on their low 16 bits, which is all the compact format carries.
var ack_ms: Array[float] = []
var change_ack_ms: Array[float] = []
var _pending_inputs := {}
var unobserved_inputs := 0

func input_sent(sequence: int, changed: bool) -> void:
	_pending_inputs[sequence & 0xffff] = [Time.get_ticks_usec(), changed]

# An acknowledgment covers every earlier input: a late snapshot names a repeat or
# keepalive rather than the changed input, and that sample must not be dropped.
func input_acked(sequence: int, tick: int = 0) -> void:
	var now := Time.get_ticks_usec()
	for key: int in _pending_inputs.keys():
		if ((sequence - key) & 0xffff) >= 0x8000:
			continue
		var row: Array = _pending_inputs[key]
		_pending_inputs.erase(key)
		var elapsed_ms := (now - int(row[0])) / 1000.0
		if elapsed_ms > 1000.0:
			unobserved_inputs += 1 # captured or escaped players are never acknowledged
			continue
		ack_ms.append(elapsed_ms)
		if row[1]:
			change_ack_ms.append(elapsed_ms)
		input_trace.append([key, elapsed_ms, tick, row[1]])

# Input lifecycle. Host rows use only host durations and host ticks; guest rows use
# only guest durations and the tick carried by the snapshot. No clocks are compared.
var host_trace: Array = [] # [peer, seq16, receive_to_apply_ms, apply_to_send_ms, send_tick]
var input_trace: Array = [] # [seq16, submit_to_observe_ms, snapshot_tick, changed]
var _received := {}
var _applied := {}

func host_received(id: int, sequence: int) -> void:
	_received["%d:%d" % [id, sequence & 0xffff]] = Time.get_ticks_usec()

func host_applied(id: int, sequence: int) -> void:
	var key := "%d:%d" % [id, sequence & 0xffff]
	if _received.has(key):
		_applied[id] = [sequence & 0xffff, _received[key], Time.get_ticks_usec()]
		_received.erase(key)

func host_sent(tick: int) -> void:
	var now := Time.get_ticks_usec()
	for id: int in _applied:
		var row: Array = _applied[id]
		host_trace.append([id, row[0], (row[2] - row[1]) / 1000.0, (now - row[2]) / 1000.0, tick])
	_applied.clear()

func record_complete_event(kind: String, size: int) -> void:
	if active:
		complete_events[kind] = int(complete_events.get(kind, 0)) + 1
		complete_event_bytes[kind] = int(complete_event_bytes.get(kind, 0)) + size

func finish(peer: ENetMultiplayerPeer) -> Dictionary:
	if active:
		if peer != null:
			_read_transport(peer, true)
		elapsed = (Time.get_ticks_usec() - started_usec) / 1e6
		active = false
	var has_complete := not complete_events.is_empty() or door_attempts > 0 or complete_recovery_requests > 0
	return {
		"hunter": {
			"simulation_us": hunter_us, "sight_us": hunter_sight_us, "decision_us": hunter_decision_us,
			"path_us": hunter_path_us, "field_rebuilds": hunter_builds, "replans": hunter_replans,
			"events": hunter_events, "transitions": hunter_transitions, "snapshot_payload_bytes": hunter_snapshot_bytes,
		} if not hunter_us.is_empty() or hunter_snapshot_bytes > 0 else null,
		"complete": {
			"events": complete_events,
			"event_bytes": complete_event_bytes,
			"recovery_requests": complete_recovery_requests,
			"door_attempts": door_attempts,
			"door_rejections": door_rejections,
			"door_validation_us": door_validation_us,
			"door_ack_delays_ms": door_ack_delays_ms,
		} if has_complete else null,
		"duration_seconds": elapsed,
		"application_bytes": application if transport_available else null,
		"transport_bytes": transport if transport_available else null,
		"packet_counts": packets if transport_available else null,
		"wire_bytes": null,
		"server_tick_ms": tick_ms if not tick_ms.is_empty() else null,
		"client_frame_ms": frame_ms if not frame_ms.is_empty() else null,
		"enet_samples": enet_samples if transport_available else null,
		"snapshot_count": snapshot_count if transport_available else null,
		"input_count": input_count if transport_available else null,
		"ack_ms": ack_ms,
		"host_trace": host_trace,
		"input_trace": input_trace,
		"unobserved_inputs": unobserved_inputs,
		"change_ack_ms": change_ack_ms,
		"reconciliation_count": null,
		"reconciliation_magnitude_px": null,
		"errors": errors.duplicate(),
		"disconnections": disconnections.duplicate(),
	}

func _read_transport(peer: ENetMultiplayerPeer, record: bool) -> void:
	var host := peer.host
	var sent := host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	var received := host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	var sent_packets := host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)
	var received_packets := host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)
	transport_available = true
	if record:
		transport.upload += sent
		transport.download += received
		packets.upload += sent_packets
		packets.download += received_packets
