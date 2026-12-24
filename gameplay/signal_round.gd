extends RefCounted

const Arena = preload("res://gameplay/arena.gd")
const Maze = preload("res://gameplay/maze.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Round = preload("res://gameplay/round_state.gd")

const RULE_VERSION := 1
const INTERACT_RANGE := 40.0
const RELAY_MIN_SEPARATION_SQ := 80.0 * 80.0
const TERMINAL_SECONDS := 6
const RELAY_SECONDS := 18
const EXIT_HOLD_MS := 1000
const BATTERY_MAX_MS := 120000
const LOW_BATTERY_MS := 15000
const LAMP_COOLDOWN_MS := 500
const BLACKOUT_DURATION_MS := 10000
const DOOR_OPEN_MS := 75000
const DOOR_CLOSE_MS := 210000
const DOOR_RETRY_MS := 2000
const DOOR_MAX_ATTEMPTS := 3
const DOOR_ACK_RESEND_MS := 2000
const DOOR_ACK_TIMEOUT_MS := 5000

enum StationState { READY, WORKING, PAUSED, COMPLETE }
enum DeltaKind { STATION_RATE = 1, STATION_COMPLETE = 2, EXIT_HOLD = 3, LAMP = 4, BLACKOUT = 5, DOOR = 6 }
enum ReasonCode {
	NONE = 0,
	EXTRACTED = 1,
	TIME_EXPIRED = 2,
	RESCUE_EXPIRED = 3,
	DISCONNECTED = 4,
	ALL_ESCAPED = 5,
	PARTIAL_ESCAPE = 6,
	NO_SURVIVORS = 7,
}

const REASON_TEXT := {
	ReasonCode.NONE: "",
	ReasonCode.EXTRACTED: "Extracted.",
	ReasonCode.TIME_EXPIRED: "Time expired.",
	ReasonCode.RESCUE_EXPIRED: "Rescue window expired.",
	ReasonCode.DISCONNECTED: "Disconnected.",
	ReasonCode.ALL_ESCAPED: "All crew escaped.",
	ReasonCode.PARTIAL_ESCAPE: "Partial escape.",
	ReasonCode.NO_SURVIVORS: "No survivors.",
}

var maze: Maze
var hz := 60
var round_id := 0
var required_fragments := 0
var locked_names := {}

# Station descriptors: array of {id, is_relay, pads: PackedInt32Array}
var stations: Array[Dictionary] = []
var station_state: Array[int] = []
var station_work: Array[int] = []
var station_target: Array[int] = []
var station_rate: Array[int] = []
var station_active_mask: Array[int] = []
# station_operators[station_id][pad_index] = peer_id (0 if empty)
var station_operators: Array[Array] = []
var completed_mask := 0
var fragments := 0
var exit_unlocked := false

# Gate hold: peer_id -> {start_ms, end_ms}
var gate_holds := {}

# Door state
var door_cell := -1
var door_base_value := 0
var door_value := 0
var door_endpoints := PackedInt32Array()
var door_candidates := 0
var map_revision := 0
var base_digest := ""
var map_digest := ""
var door_open_ms := DOOR_OPEN_MS
var door_close_ms := DOOR_CLOSE_MS
var door_open_attempts := 0
var door_close_attempts := 0
var door_next_attempt_ms := -1
var door_opened := false
var door_closed := false
var door_toggle_count := 0
var door_attempts := 0
var door_rejections := 0
var door_last_rejection := ""
var door_validation_us: Array[int] = []
var door_event_sequence := 0

# Flashlight state: peer_id -> {on: bool, charge_ms: int, anchor_ms: int, last_toggle_ms: int, needs_off: bool}
var lamps := {}

# Blackout schedule
var blackout_starts_ms: Array[int] = []
var blackout_duration_ms := BLACKOUT_DURATION_MS
var blackout_active := false
var blackout_end_ms := 0
var blackout_index := 0

# Timing configuration (mutable by test/benchmark fixtures before activation)
var terminal_seconds := TERMINAL_SECONDS
var relay_seconds := RELAY_SECONDS
var exit_hold_ms := EXIT_HOLD_MS
var battery_max_ms := BATTERY_MAX_MS
var round_start_ms := 0

# Queued deltas for Session to flush on the shared v4 durable sequence
var pending_deltas: Array[Dictionary] = []
var last_station_noise := {}

static func band_for_roster(count: int) -> int:
	return 0 if count <= 5 else (1 if count <= 7 else 2)

static func blackout_schedule_for_band(band: int) -> Array[int]:
	if band == 0:
		return [120000, 300000]
	if band == 1:
		return [110000, 270000]
	return [100000, 240000]

static func build_descriptor(map: Maze) -> Dictionary:
	var station_list: Array[Dictionary] = []
	var used_cells := {}
	for cell in map.spawns:
		used_cells[cell] = true
	for cell in map.hunters:
		used_cells[cell] = true
	for cell in map.hiding:
		used_cells[cell] = true
	used_cells[map.exit_cell] = true
	for cell in map.objectives:
		used_cells[cell] = true

	var obj_count := map.objectives.size()
	for idx in range(obj_count):
		var primary: int = map.objectives[idx]
		var pads := PackedInt32Array([primary])
		var is_relay := (idx == obj_count - 1)
		if is_relay:
			var second := _select_relay_pad(map, primary, used_cells)
			if second >= 0:
				pads.append(second)
				used_cells[second] = true
			else:
				is_relay = false
		station_list.append({"id": idx, "is_relay": is_relay, "pads": pads})

	var candidates := _door_candidates(map, used_cells)
	var selected_door := -1
	var endpoints := PackedInt32Array()
	if not candidates.is_empty():
		selected_door = candidates[map.seed % candidates.size()]
		endpoints = _door_endpoints(map, selected_door)

	return {
		"rule_version": RULE_VERSION,
		"required": obj_count,
		"stations": station_list,
		"door_cell": selected_door,
		"door_endpoints": endpoints,
		"door_candidates": candidates.size(),
	}

static func _select_relay_pad(map: Maze, primary: int, used_cells: Dictionary) -> int:
	var field := map.distances(primary)
	var primary_pos := map.center(primary)
	var best := -1
	var best_dist := 999
	for cell in range(map.tiles.size()):
		if map.tiles[cell] != 1 or used_cells.has(cell):
			continue
		var d: int = field[cell]
		if d < 2 or d > 4:
			continue
		if primary_pos.distance_squared_to(map.center(cell)) <= RELAY_MIN_SEPARATION_SQ:
			continue
		if d < best_dist or (d == best_dist and (best < 0 or cell < best)):
			best = cell
			best_dist = d
	return best

static func _door_candidates(map: Maze, used_cells: Dictionary) -> PackedInt32Array:
	var result := PackedInt32Array()
	for y in range(1, map.height - 1):
		for x in range(1, map.width - 1):
			var cell := map.index(Vector2i(x, y))
			if map.tiles[cell] != 0 or used_cells.has(cell):
				continue
			var n := map.floor_at(Vector2i(x, y - 1))
			var s := map.floor_at(Vector2i(x, y + 1))
			var e := map.floor_at(Vector2i(x + 1, y))
			var w := map.floor_at(Vector2i(x - 1, y))
			var vertical := n and s and not e and not w
			var horizontal := e and w and not n and not s
			if not vertical and not horizontal:
				continue
			var a := map.index(Vector2i(x, y - 1) if vertical else Vector2i(x - 1, y))
			var b := map.index(Vector2i(x, y + 1) if vertical else Vector2i(x + 1, y))
			# Both endpoints must already be connected without opening the door.
			var field := map.distances(a)
			if field[b] >= 0:
				result.append(cell)
	return result

static func _door_endpoints(map: Maze, cell: int) -> PackedInt32Array:
	if cell < 0:
		return PackedInt32Array()
	var p := map.coordinates(cell)
	if map.floor_at(p + Vector2i.UP) and map.floor_at(p + Vector2i.DOWN):
		return PackedInt32Array([map.index(p + Vector2i.UP), map.index(p + Vector2i.DOWN)])
	if map.floor_at(p + Vector2i.LEFT) and map.floor_at(p + Vector2i.RIGHT):
		return PackedInt32Array([map.index(p + Vector2i.LEFT), map.index(p + Vector2i.RIGHT)])
	return PackedInt32Array()

static func validate_descriptor(map: Maze, descriptor: Dictionary) -> bool:
	if not descriptor.has("rule_version") or descriptor.rule_version != RULE_VERSION:
		return false
	if not descriptor.has("required") or not descriptor.required is int:
		return false
	var list: Variant = descriptor.get("stations")
	if not list is Array or list.size() != map.objectives.size() or descriptor.required != map.objectives.size():
		return false
	var seen_pads := {}
	var required_cells := PackedInt32Array([map.exit_cell])
	for idx in range(list.size()):
		var entry: Variant = list[idx]
		if not entry is Dictionary or entry.get("id") != idx:
			return false
		var pads: Variant = entry.get("pads")
		if not pads is PackedInt32Array or pads.is_empty() or pads.size() > 2:
			return false
		if pads[0] != map.objectives[idx]:
			return false
		var is_relay := bool(entry.get("is_relay", false))
		if is_relay != (pads.size() == 2):
			return false
		for pad: int in pads:
			if pad < 0 or pad >= map.tiles.size() or map.tiles[pad] != 1 or seen_pads.has(pad):
				return false
			seen_pads[pad] = true
			required_cells.append(pad)
		if is_relay:
			var sep_sq := map.center(pads[0]).distance_squared_to(map.center(pads[1]))
			if sep_sq <= RELAY_MIN_SEPARATION_SQ:
				return false
	var door: Variant = descriptor.get("door_cell")
	if not door is int:
		return false
	if door != -1:
		if door < 0 or door >= map.tiles.size() or map.tiles[door] != 0 or seen_pads.has(door):
			return false
		var endpoints := _door_endpoints(map, door)
		if endpoints.size() != 2:
			return false
		required_cells.append(endpoints[0])
		required_cells.append(endpoints[1])
	return map.routes_connected(map.spawns, required_cells)

static func descriptor_bytes(descriptor: Dictionary) -> PackedByteArray:
	var out := "SLDESC".to_ascii_buffer()
	_append_u32(out, int(descriptor.rule_version))
	_append_u32(out, int(descriptor.required))
	var list: Array = descriptor.stations
	_append_u32(out, list.size())
	for entry: Dictionary in list:
		_append_u32(out, int(entry.id))
		out.append(1 if entry.is_relay else 0)
		var pads: PackedInt32Array = entry.pads
		out.append(pads.size())
		for pad: int in pads:
			_append_u32(out, pad)
	_append_u32(out, int(descriptor.door_cell) if int(descriptor.door_cell) >= 0 else 0xffffffff)
	return out

static func descriptor_digest(descriptor: Dictionary, base_hex: String) -> String:
	var bytes := descriptor_bytes(descriptor)
	bytes.append_array(base_hex.hex_decode())
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

static func pack_descriptor(descriptor: Dictionary) -> Array:
	var stations_wire := []
	for entry: Dictionary in descriptor.stations:
		stations_wire.append([int(entry.id), 1 if entry.is_relay else 0, entry.pads])
	return [int(descriptor.rule_version), int(descriptor.required), stations_wire, int(descriptor.door_cell)]

static func unpack_descriptor(map: Maze, packed: Variant) -> Dictionary:
	if not packed is Array or packed.size() != 4:
		return {}
	if not packed[0] is int or not packed[1] is int or not packed[2] is Array or not packed[3] is int:
		return {}
	var station_list: Array[Dictionary] = []
	for item: Variant in packed[2]:
		if not item is Array or item.size() != 3 or not item[0] is int or not item[1] is int or not item[2] is PackedInt32Array:
			return {}
		station_list.append({"id": item[0], "is_relay": item[1] == 1, "pads": item[2]})
	var door_cell_val: int = packed[3]
	var desc := {
		"rule_version": packed[0],
		"required": packed[1],
		"stations": station_list,
		"door_cell": door_cell_val,
		"door_endpoints": _door_endpoints(map, door_cell_val),
	}
	if not validate_descriptor(map, desc):
		return {}
	return desc

func _init(map: Maze, roster: Dictionary, sim_hz: int, p_round_id: int, descriptor: Dictionary, p_base_digest: String, now_ms: int) -> void:
	maze = map
	hz = sim_hz
	round_id = p_round_id
	locked_names = roster.duplicate()
	base_digest = p_base_digest
	map_digest = p_base_digest
	required_fragments = int(descriptor.required)
	stations.assign(descriptor.stations)
	door_cell = int(descriptor.door_cell)
	door_base_value = map.tiles[door_cell] if door_cell >= 0 else 0
	door_value = door_base_value
	door_endpoints = descriptor.door_endpoints.duplicate()
	door_candidates = int(descriptor.get("door_candidates", 0))
	var band := band_for_roster(roster.size())
	blackout_starts_ms = blackout_schedule_for_band(band)
	round_start_ms = now_ms
	_init_station_arrays()
	for id in roster:
		lamps[id] = {"on": false, "charge_ms": battery_max_ms, "anchor_ms": now_ms, "last_toggle_ms": -LAMP_COOLDOWN_MS, "needs_off": false}

func _init_station_arrays() -> void:
	station_state.clear()
	station_work.clear()
	station_target.clear()
	station_rate.clear()
	station_active_mask.clear()
	station_operators.clear()
	for entry: Dictionary in stations:
		var is_relay := bool(entry.is_relay)
		var target := (relay_seconds if is_relay else terminal_seconds) * hz
		station_state.append(StationState.READY)
		station_work.append(0)
		station_target.append(target)
		station_rate.append(0)
		station_active_mask.append(0)
		var ops := []
		for _i in range(entry.pads.size()):
			ops.append(0)
		station_operators.append(ops)

func configure_timings(p_terminal_s: int, p_relay_s: int, p_exit_ms: int, p_door_open_ms: int, p_door_close_ms: int, p_blackouts: Array[int], p_blackout_dur_ms: int, p_battery_ms: int = BATTERY_MAX_MS) -> void:
	terminal_seconds = p_terminal_s
	relay_seconds = p_relay_s
	exit_hold_ms = p_exit_ms
	door_open_ms = p_door_open_ms
	door_close_ms = p_door_close_ms
	blackout_starts_ms = p_blackouts.duplicate()
	blackout_duration_ms = p_blackout_dur_ms
	battery_max_ms = p_battery_ms
	_init_station_arrays()
	for id in lamps:
		lamps[id].charge_ms = battery_max_ms

func start_active(now_ms: int) -> void:
	round_start_ms = now_ms
	for id in lamps:
		lamps[id].anchor_ms = now_ms

# ---- Flashlight & Blackout ----

func settle_lamp(id: int, now_ms: int) -> int:
	if not lamps.has(id):
		return 0
	var lamp: Dictionary = lamps[id]
	if lamp.on:
		var elapsed := maxi(0, now_ms - int(lamp.anchor_ms))
		lamp.charge_ms = maxi(0, int(lamp.charge_ms) - elapsed)
	lamp.anchor_ms = now_ms
	return int(lamp.charge_ms)

func lamp_charge_at(id: int, now_ms: int) -> int:
	if not lamps.has(id):
		return 0
	var lamp: Dictionary = lamps[id]
	if not lamp.on:
		return int(lamp.charge_ms)
	return maxi(0, int(lamp.charge_ms) - maxi(0, now_ms - int(lamp.anchor_ms)))

func update_lamp(id: int, desired_on: bool, is_active: bool, now_ms: int, tick: int) -> void:
	if not lamps.has(id):
		return
	var lamp: Dictionary = lamps[id]
	var remaining := settle_lamp(id, now_ms)
	if not is_active:
		if lamp.on:
			lamp.on = false
			lamp.needs_off = true
			_queue_delta(DeltaKind.LAMP, tick, _encode_lamp(id, false, remaining))
		return
	if not desired_on:
		lamp.needs_off = false
	if lamp.on and remaining <= 0:
		lamp.on = false
		lamp.needs_off = true
		_queue_delta(DeltaKind.LAMP, tick, _encode_lamp(id, false, 0))
		return
	if desired_on == lamp.on:
		return
	if desired_on and (lamp.needs_off or remaining <= 0):
		return
	if now_ms - int(lamp.last_toggle_ms) < LAMP_COOLDOWN_MS:
		return
	lamp.last_toggle_ms = now_ms
	lamp.on = desired_on
	_queue_delta(DeltaKind.LAMP, tick, _encode_lamp(id, lamp.on, remaining))

func force_lamp_off(id: int, now_ms: int, tick: int, require_off_rearm := true) -> void:
	if not lamps.has(id):
		return
	var lamp: Dictionary = lamps[id]
	var remaining := settle_lamp(id, now_ms)
	if require_off_rearm:
		lamp.needs_off = true
	if lamp.on:
		lamp.on = false
		_queue_delta(DeltaKind.LAMP, tick, _encode_lamp(id, false, remaining))

func update_blackout(now_ms: int, tick: int) -> void:
	var elapsed := now_ms - round_start_ms
	if blackout_active:
		if now_ms >= blackout_end_ms:
			blackout_active = false
			blackout_end_ms = 0
			_queue_delta(DeltaKind.BLACKOUT, tick, _encode_blackout(false, 0))
		return
	while blackout_index < blackout_starts_ms.size():
		var start_offset := blackout_starts_ms[blackout_index]
		var end_offset := start_offset + blackout_duration_ms
		if elapsed >= end_offset:
			blackout_index += 1
			continue
		if elapsed >= start_offset:
			blackout_active = true
			blackout_end_ms = round_start_ms + end_offset
			blackout_index += 1
			var rem := clampi(blackout_end_ms - now_ms, 0, 65535)
			_queue_delta(DeltaKind.BLACKOUT, tick, _encode_blackout(true, rem))
		break

# ---- Single-action E target selection & station/exit resolution ----

func pad_candidate(id: int, players: Dictionary, nav: RefCounted) -> Dictionary:
	if not players.has(id):
		return {}
	var pos: Vector2 = players[id]
	var best_station := -1
	var best_pad := -1
	var best_dist := INTERACT_RANGE + 0.001
	for st_idx in range(stations.size()):
		if (completed_mask & (1 << st_idx)) != 0:
			continue
		var pads: PackedInt32Array = stations[st_idx].pads
		for p_idx in range(pads.size()):
			var center := maze.center(pads[p_idx])
			var d := pos.distance_to(center)
			if d <= INTERACT_RANGE and nav.visible(pos, center):
				if d < best_dist - 0.0001 or (absf(d - best_dist) <= 0.0001 and (st_idx < best_station or (st_idx == best_station and p_idx < best_pad))):
					best_dist = d
					best_station = st_idx
					best_pad = p_idx
	if best_station < 0:
		return {}
	return {"station": best_station, "pad": best_pad}

func exit_in_range(id: int, players: Dictionary, nav: RefCounted) -> bool:
	if not exit_unlocked or not players.has(id):
		return false
	var pos: Vector2 = players[id]
	var center := maze.center(maze.exit_cell)
	return pos.distance_to(center) <= INTERACT_RANGE and nav.visible(pos, center)

func cancel_player_claims(id: int, now_ms: int, tick: int) -> void:
	if gate_holds.has(id):
		gate_holds.erase(id)
		_queue_delta(DeltaKind.EXIT_HOLD, tick, _encode_exit_hold(id, false, 0))
	for st_idx in range(station_operators.size()):
		var ops: Array = station_operators[st_idx]
		for p_idx in range(ops.size()):
			if ops[p_idx] == id:
				ops[p_idx] = 0
	force_lamp_off(id, now_ms, tick, true)

func resolve_interactions(hunter: Hunter, players: Dictionary, held_for_tasks: Dictionary,
		exit_eligible_at_start: Dictionary, tick: int, now_ms: int) -> Array[int]:
	# Determine intended target for each player holding E (exit takes priority over stations).
	var sorted_ids := held_for_tasks.keys()
	sorted_ids.sort()
	var exit_want := {}
	var pad_wants := {} # "station:pad" -> Array[peer_id]
	for id: int in sorted_ids:
		if not hunter.active(id) or not players.has(id):
			continue
		if exit_in_range(id, players, hunter.nav) and exit_eligible_at_start.has(id):
			exit_want[id] = true
			continue
		var cand := pad_candidate(id, players, hunter.nav)
		if not cand.is_empty():
			var key := "%d:%d" % [cand.station, cand.pad]
			if not pad_wants.has(key):
				pad_wants[key] = []
			pad_wants[key].append(id)

	# Resolve stations in station-ID order.
	var claimed_players := {}
	for st_idx in range(stations.size()):
		if (completed_mask & (1 << st_idx)) != 0:
			continue
		var pads: PackedInt32Array = stations[st_idx].pads
		var prev_mask := station_active_mask[st_idx]
		var prev_rate := station_rate[st_idx]
		var prev_ops := station_operators[st_idx].duplicate()
		var new_ops := []
		var new_mask := 0
		for p_idx in range(pads.size()):
			var key := "%d:%d" % [st_idx, p_idx]
			var applicants: Array = pad_wants.get(key, [])
			var incumbent: int = prev_ops[p_idx]
			var chosen := 0
			if incumbent != 0 and not claimed_players.has(incumbent) and applicants.has(incumbent):
				chosen = incumbent
			else:
				for applicant: int in applicants:
					if not claimed_players.has(applicant):
						chosen = applicant
						break
			if chosen != 0:
				claimed_players[chosen] = true
				new_mask |= (1 << p_idx)
			new_ops.append(chosen)
		station_operators[st_idx] = new_ops
		station_active_mask[st_idx] = new_mask
		var occupied_count := 0
		for p_idx in range(pads.size()):
			if new_ops[p_idx] != 0:
				occupied_count += 1
		var new_rate := 0
		if occupied_count >= 2:
			new_rate = 3
		elif occupied_count == 1:
			new_rate = 1
		station_rate[st_idx] = new_rate

		var ops_changed := (new_ops != prev_ops)
		if new_rate > 0:
			if station_state[st_idx] in [StationState.READY, StationState.PAUSED]:
				station_state[st_idx] = StationState.WORKING
				_queue_delta(DeltaKind.STATION_RATE, tick, _encode_station_rate(st_idx))
			elif ops_changed or new_rate != prev_rate:
				_queue_delta(DeltaKind.STATION_RATE, tick, _encode_station_rate(st_idx))
			station_work[st_idx] = mini(station_target[st_idx], station_work[st_idx] + new_rate)
			# Machinery noise from lowest occupied pad index.
			for p_idx in range(pads.size()):
				if new_ops[p_idx] != 0:
					hunter.machinery_noise(st_idx, maze.center(pads[p_idx]), tick)
					break
			if station_work[st_idx] >= station_target[st_idx]:
				station_state[st_idx] = StationState.COMPLETE
				station_rate[st_idx] = 0
				station_active_mask[st_idx] = 0
				for p_idx in range(pads.size()):
					station_operators[st_idx][p_idx] = 0
				completed_mask |= (1 << st_idx)
				fragments = _count_bits(completed_mask)
				if fragments >= required_fragments:
					exit_unlocked = true
				_queue_delta(DeltaKind.STATION_COMPLETE, tick, _encode_station_complete(st_idx))
		else:
			if station_state[st_idx] == StationState.WORKING:
				station_state[st_idx] = StationState.PAUSED
				_queue_delta(DeltaKind.STATION_RATE, tick, _encode_station_rate(st_idx))

	# Resolve exit holds.
	var escaped: Array[int] = []
	for id: int in gate_holds.keys():
		if not exit_want.has(id) or not hunter.active(id) or not exit_in_range(id, players, hunter.nav):
			gate_holds.erase(id)
			_queue_delta(DeltaKind.EXIT_HOLD, tick, _encode_exit_hold(id, false, 0))
		elif now_ms >= int(gate_holds[id].end_ms):
			gate_holds.erase(id)
			escaped.append(id)
	escaped.sort()
	for id: int in sorted_ids:
		if exit_want.has(id) and not gate_holds.has(id) and not escaped.has(id):
			gate_holds[id] = {"start_ms": now_ms, "end_ms": now_ms + exit_hold_ms}
			_queue_delta(DeltaKind.EXIT_HOLD, tick, _encode_exit_hold(id, true, clampi(exit_hold_ms, 0, 65535)))
	return escaped

static func _count_bits(mask: int) -> int:
	var count := 0
	var v := mask
	while v != 0:
		count += v & 1
		v >>= 1
	return count

# ---- Constrained Shortcut Door Transaction ----

func try_door_mutation(hunter: Hunter, players: Dictionary, tick: int, now_ms: int) -> Dictionary:
	if door_cell < 0:
		return {}
	var elapsed := now_ms - round_start_ms
	var target_value := -1
	var is_open_phase := false
	if not door_opened and elapsed >= door_open_ms:
		if door_open_attempts >= DOOR_MAX_ATTEMPTS:
			return {}
		if door_next_attempt_ms >= 0 and now_ms < door_next_attempt_ms:
			return {}
		target_value = 1
		is_open_phase = true
	elif door_opened and not door_closed and elapsed >= door_close_ms:
		if door_close_attempts >= DOOR_MAX_ATTEMPTS:
			return {}
		if door_next_attempt_ms >= 0 and now_ms < door_next_attempt_ms:
			return {}
		target_value = 0
		is_open_phase = false
	else:
		return {}

	var started := Time.get_ticks_usec()
	door_attempts += 1
	if is_open_phase:
		door_open_attempts += 1
	else:
		door_close_attempts += 1

	var reject := _validate_door_change(hunter, players, target_value)
	var duration_us := Time.get_ticks_usec() - started
	door_validation_us.append(duration_us)
	if not reject.is_empty():
		door_rejections += 1
		door_last_rejection = reject
		door_next_attempt_ms = now_ms + DOOR_RETRY_MS
		return {}

	var prev_rev := map_revision
	var prev_val := door_value
	maze.tiles[door_cell] = target_value
	door_value = target_value
	map_revision += 1
	map_digest = maze.digest()
	if is_open_phase:
		door_opened = true
	else:
		door_closed = true
	door_next_attempt_ms = -1
	door_toggle_count += 1
	door_last_rejection = ""
	hunter.invalidate_navigation()
	var body := _encode_door(prev_rev, map_revision, door_cell, prev_val, target_value, map_digest)
	_queue_delta(DeltaKind.DOOR, tick, body)
	return {"prev_rev": prev_rev, "new_rev": map_revision, "cell": door_cell, "prev_val": prev_val, "new_val": target_value, "digest": map_digest}

func _validate_door_change(hunter: Hunter, players: Dictionary, target_value: int) -> String:
	var cell_coords := maze.coordinates(door_cell)
	# Protect every connected pose footprint (including stationary terminal rows) and hunter.
	var actor_positions: Array[Vector2] = [hunter.position]
	for pos: Vector2 in players.values():
		actor_positions.append(pos)
	for pos: Vector2 in actor_positions:
		var above := Vector2i(((pos - Vector2.ONE * Arena.RADIUS) / Maze.CELL_SIZE).floor())
		var below := Vector2i(((pos + Vector2.ONE * Arena.RADIUS) / Maze.CELL_SIZE).floor())
		if cell_coords.x >= above.x and cell_coords.x <= below.x and cell_coords.y >= above.y and cell_coords.y <= below.y:
			return "occupied_tile"
	# Protect captive holding cells, operator pads, and exit.
	for row: Array in hunter.rows.values():
		if row[0] == Hunter.Status.CAPTURED and row[1] == door_cell:
			return "captive_cell"
	if door_cell == maze.exit_cell:
		return "exit_cell"
	for st: Dictionary in stations:
		if st.pads.has(door_cell):
			return "station_pad"
	# On closure, reject if door cell intersects bounding rect of active rescue or claimed interaction LOS.
	if target_value == 0:
		for rescuer: int in hunter.holds:
			var captive: int = hunter.holds[rescuer][0]
			if players.has(rescuer) and players.has(captive):
				if _segment_box_hits_cell(players[rescuer], players[captive], cell_coords):
					return "rescue_los"
		for st_idx in range(stations.size()):
			var ops: Array = station_operators[st_idx]
			for p_idx in range(ops.size()):
				var op_id: int = ops[p_idx]
				if op_id != 0 and players.has(op_id):
					if _segment_box_hits_cell(players[op_id], maze.center(stations[st_idx].pads[p_idx]), cell_coords):
						return "station_los"
		for gate_id: int in gate_holds:
			if players.has(gate_id):
				if _segment_box_hits_cell(players[gate_id], maze.center(maze.exit_cell), cell_coords):
					return "exit_los"

	# Build trial overlay with the single toggled byte and verify full floor connectivity.
	var trial := maze.tiles.duplicate()
	trial[door_cell] = target_value
	var origins := PackedInt32Array([hunter.nav.cell(hunter.position)])
	for id: int in players:
		if hunter.active(id):
			origins.append(hunter.nav.cell(players[id]))
	var required := PackedInt32Array([maze.exit_cell])
	for row: Array in hunter.rows.values():
		if row[0] == Hunter.Status.CAPTURED:
			required.append(row[1])
	for st_idx in range(stations.size()):
		if (completed_mask & (1 << st_idx)) == 0:
			for pad: int in stations[st_idx].pads:
				required.append(pad)
	for ep: int in door_endpoints:
		required.append(ep)
	if not maze.routes_connected(origins, required, trial):
		return "routes_disconnected"
	var field := maze.distances(origins[0], trial)
	for idx in range(trial.size()):
		if trial[idx] == 1 and field[idx] < 0:
			return "floor_unreachable"
	return ""

static func _segment_box_hits_cell(a: Vector2, b: Vector2, cell_coords: Vector2i) -> bool:
	var min_x := floori(minf(a.x, b.x) / Maze.CELL_SIZE)
	var max_x := floori(maxf(a.x, b.x) / Maze.CELL_SIZE)
	var min_y := floori(minf(a.y, b.y) / Maze.CELL_SIZE)
	var max_y := floori(maxf(a.y, b.y) / Maze.CELL_SIZE)
	return cell_coords.x >= min_x and cell_coords.x <= max_x and cell_coords.y >= min_y and cell_coords.y <= max_y

# ---- Summary & Checkpoints ----

func build_summary(hunter: Hunter, outcome: int, trigger_reason: String, now_ms: int) -> Dictionary:
	var escaped := 0
	var rows_summary := {}
	var ids := hunter.rows.keys()
	ids.sort()
	for id: int in ids:
		var st: int = hunter.rows[id][0]
		if st == Hunter.Status.ESCAPED:
			escaped += 1
		rows_summary[id] = [st, _reason_code(hunter.rows[id][4])]
	return {
		"outcome": outcome,
		"reason": trigger_reason,
		"elapsed_ms": maxi(0, now_ms - round_start_ms),
		"fragments": fragments,
		"required": required_fragments,
		"escaped": escaped,
		"total": ids.size(),
		"rows": rows_summary,
	}

static func _reason_code(text: String) -> int:
	if text == "Extracted.":
		return ReasonCode.EXTRACTED
	if text == "Time expired.":
		return ReasonCode.TIME_EXPIRED
	if text == "Rescue window expired.":
		return ReasonCode.RESCUE_EXPIRED
	if text == "Disconnected.":
		return ReasonCode.DISCONNECTED
	return ReasonCode.NONE

func checkpoint_payload(hunter: Hunter, now_ms: int, include_names: bool, summary: Dictionary = {}) -> Dictionary:
	var st_compact := []
	for idx in range(stations.size()):
		st_compact.append([station_state[idx], station_work[idx], station_active_mask[idx], station_rate[idx], station_operators[idx].duplicate()])
	var gate_compact := {}
	for id: int in gate_holds:
		gate_compact[id] = maxi(0, int(gate_holds[id].end_ms) - now_ms)
	var lamp_compact := {}
	for id: int in lamps:
		lamp_compact[id] = [1 if lamps[id].on else 0, lamp_charge_at(id, now_ms)]
	var payload := {
		"b": base_digest,
		"mr": map_revision,
		"dv": door_value,
		"md": map_digest,
		"cm": completed_mask,
		"fr": fragments,
		"eu": 1 if exit_unlocked else 0,
		"st": st_compact,
		"gh": gate_compact,
		"lp": lamp_compact,
		"bo": [1 if blackout_active else 0, maxi(0, blackout_end_ms - now_ms) if blackout_active else 0],
		"el": maxi(0, now_ms - round_start_ms),
	}
	if include_names:
		payload["nm"] = locked_names.duplicate()
	if not summary.is_empty():
		payload["sm"] = summary
	return payload

func apply_checkpoint(payload: Dictionary, now_ms: int) -> bool:
	if str(payload.get("b", "")) != base_digest:
		return false
	var new_rev := int(payload.get("mr", -1))
	var new_dv := int(payload.get("dv", -1))
	var new_md := str(payload.get("md", ""))
	if new_rev < 0 or (door_cell >= 0 and not new_dv in [0, 1]):
		return false
	var trial := maze.tiles.duplicate()
	if door_cell >= 0:
		trial[door_cell] = new_dv
	var old_tiles := maze.tiles
	maze.tiles = trial
	var check_digest := maze.digest()
	if check_digest != new_md:
		maze.tiles = old_tiles
		return false
	map_revision = new_rev
	door_value = new_dv
	map_digest = new_md
	completed_mask = int(payload.get("cm", 0))
	fragments = int(payload.get("fr", 0))
	exit_unlocked = int(payload.get("eu", 0)) == 1
	var st_compact: Array = payload.get("st", [])
	if st_compact.size() == stations.size():
		for idx in range(stations.size()):
			var entry: Array = st_compact[idx]
			station_state[idx] = int(entry[0])
			station_work[idx] = int(entry[1])
			station_active_mask[idx] = int(entry[2])
			station_rate[idx] = int(entry[3])
			station_operators[idx] = entry[4].duplicate()
	gate_holds.clear()
	var gh: Dictionary = payload.get("gh", {})
	for id: int in gh:
		gate_holds[id] = {"start_ms": now_ms, "end_ms": now_ms + int(gh[id])}
	var lp: Dictionary = payload.get("lp", {})
	for id: int in lp:
		var larr: Array = lp[id]
		lamps[id] = {"on": int(larr[0]) == 1, "charge_ms": int(larr[1]), "anchor_ms": now_ms, "last_toggle_ms": -LAMP_COOLDOWN_MS, "needs_off": false}
	var bo: Array = payload.get("bo", [0, 0])
	blackout_active = int(bo[0]) == 1
	blackout_end_ms = now_ms + int(bo[1]) if blackout_active else 0
	round_start_ms = now_ms - int(payload.get("el", 0))
	if payload.has("nm"):
		locked_names = payload["nm"].duplicate()
	return true

# ---- Binary Delta Encoding/Decoding ----

func _queue_delta(kind: int, tick: int, body: PackedByteArray) -> void:
	pending_deltas.append({"kind": kind, "tick": tick, "body": body})

func _encode_station_rate(st_idx: int) -> PackedByteArray:
	var ops: Array = station_operators[st_idx]
	var occupied: Array[int] = []
	for op: int in ops:
		if op != 0:
			occupied.append(op)
	var b := PackedByteArray()
	b.resize(5 + 4 * occupied.size())
	b[0] = st_idx
	b.encode_u16(1, clampi(station_work[st_idx], 0, 65535))
	b[3] = station_active_mask[st_idx]
	b[4] = station_rate[st_idx]
	for i in range(occupied.size()):
		b.encode_u32(5 + i * 4, occupied[i])
	return b

func _encode_station_complete(st_idx: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b[0] = st_idx
	b[1] = completed_mask
	b[2] = fragments
	b[3] = 1 if exit_unlocked else 0
	return b

func _encode_exit_hold(peer_id: int, begin: bool, remaining_ms: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(7)
	b.encode_u32(0, peer_id)
	b[4] = 1 if begin else 0
	b.encode_u16(5, clampi(remaining_ms, 0, 65535))
	return b

func _encode_lamp(peer_id: int, on: bool, remaining_ms: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(9)
	b.encode_u32(0, peer_id)
	b[4] = 1 if on else 0
	b.encode_u32(5, maxi(0, remaining_ms))
	return b

func _encode_blackout(on: bool, remaining_ms: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(3)
	b[0] = 1 if on else 0
	b.encode_u16(1, clampi(remaining_ms, 0, 65535))
	return b

func _encode_door(prev_rev: int, new_rev: int, cell: int, prev_val: int, new_val: int, digest_hex: String) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(8 + 32)
	b.encode_u16(0, prev_rev)
	b.encode_u16(2, new_rev)
	b.encode_u16(4, cell)
	b[6] = prev_val
	b[7] = new_val
	var raw := digest_hex.hex_decode()
	for i in range(32):
		b[8 + i] = raw[i]
	return b

func apply_delta_body(kind: int, body: PackedByteArray, now_ms: int) -> String:
	match kind:
		DeltaKind.STATION_RATE:
			if body.size() < 5:
				return "bad_station_rate"
			var st_idx: int = body[0]
			if st_idx >= stations.size():
				return "bad_station_id"
			var work := body.decode_u16(1)
			var mask: int = body[3]
			var rate: int = body[4]
			var expected_ops := _count_bits(mask)
			if body.size() != 5 + 4 * expected_ops:
				return "bad_station_ops"
			station_work[st_idx] = work
			station_active_mask[st_idx] = mask
			station_rate[st_idx] = rate
			station_state[st_idx] = StationState.WORKING if rate > 0 else StationState.PAUSED
			var cursor := 0
			for p_idx in range(stations[st_idx].pads.size()):
				if (mask & (1 << p_idx)) != 0:
					station_operators[st_idx][p_idx] = body.decode_u32(5 + cursor * 4)
					cursor += 1
				else:
					station_operators[st_idx][p_idx] = 0
			return ""
		DeltaKind.STATION_COMPLETE:
			if body.size() != 4:
				return "bad_station_complete"
			var st_idx: int = body[0]
			if st_idx >= stations.size():
				return "bad_station_id"
			station_state[st_idx] = StationState.COMPLETE
			station_work[st_idx] = station_target[st_idx]
			station_rate[st_idx] = 0
			station_active_mask[st_idx] = 0
			for p_idx in range(station_operators[st_idx].size()):
				station_operators[st_idx][p_idx] = 0
			completed_mask = body[1]
			fragments = body[2]
			exit_unlocked = body[3] == 1
			return ""
		DeltaKind.EXIT_HOLD:
			if body.size() != 7:
				return "bad_exit_hold"
			var peer_id := body.decode_u32(0)
			if body[4] == 1:
				gate_holds[peer_id] = {"start_ms": now_ms, "end_ms": now_ms + body.decode_u16(5)}
			else:
				gate_holds.erase(peer_id)
			return ""
		DeltaKind.LAMP:
			if body.size() != 9:
				return "bad_lamp"
			var peer_id := body.decode_u32(0)
			var on := body[4] == 1
			var rem := body.decode_u32(5)
			lamps[peer_id] = {"on": on, "charge_ms": rem, "anchor_ms": now_ms, "last_toggle_ms": -LAMP_COOLDOWN_MS, "needs_off": false}
			return ""
		DeltaKind.BLACKOUT:
			if body.size() != 3:
				return "bad_blackout"
			blackout_active = body[0] == 1
			blackout_end_ms = now_ms + body.decode_u16(1) if blackout_active else 0
			return ""
		DeltaKind.DOOR:
			if body.size() != 40:
				return "bad_door"
			var prev_rev := body.decode_u16(0)
			var new_rev := body.decode_u16(2)
			var cell := body.decode_u16(4)
			var prev_val: int = body[6]
			var new_val: int = body[7]
			if cell != door_cell or prev_rev != map_revision or new_rev != map_revision + 1 or prev_val != door_value or not new_val in [0, 1]:
				return "door_mismatch"
			var raw_digest := body.slice(8, 40)
			var digest_hex := raw_digest.hex_encode()
			var trial := maze.tiles.duplicate()
			trial[cell] = new_val
			var old_tiles := maze.tiles
			maze.tiles = trial
			if maze.digest() != digest_hex:
				maze.tiles = old_tiles
				return "door_digest_mismatch"
			map_revision = new_rev
			door_value = new_val
			map_digest = digest_hex
			door_toggle_count += 1
			return ""
	return "unknown_delta"

static func _append_u32(bytes: PackedByteArray, value: int) -> void:
	for shift in [0, 8, 16, 24]:
		bytes.append((value >> shift) & 0xff)
