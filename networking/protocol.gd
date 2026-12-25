extends RefCounted

const Arena = preload("res://gameplay/arena.gd")
const VERSION := 2
const HUNTER_VERSION := 3
const COMPLETE_VERSION := 5 # range-coded ENet datagrams
const REFERENCE_COMPLETE_VERSION := 4 # uncompressed, kept for before/after benchmarks
const COMPACT_VERSION_OFFSET := 2 # added by the experimental compact snapshot format
const HUNTER_BYTES := 12
const ARENA_VERSION := 1
const CAPACITY := 10
const INPUT_BYTES := 16
const SNAPSHOT_HEADER := 16
const ACTOR_BYTES := 16

static func input_packet(sequence: int, direction: Vector2, sprint: bool, interact := false, lamp := false) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(INPUT_BYTES)
	data.encode_u32(0, sequence)
	data.encode_float(4, direction.x)
	data.encode_float(8, direction.y)
	data.encode_u32(12, int(sprint) | (int(interact) << 1) | (int(lamp) << 2))
	return data

static func read_input(data: PackedByteArray, previous: int, hunter_mode := false, complete_mode := false) -> Dictionary:
	if data.size() != INPUT_BYTES:
		return {}
	var sequence := data.decode_u32(0)
	var direction := Vector2(data.decode_float(4), data.decode_float(8))
	var sprint := data.decode_u32(12)
	var allowed := 7 if complete_mode else (3 if hunter_mode else 1)
	if sequence <= previous or not direction.is_finite() or direction.length_squared() > 1.00001 or sprint > allowed:
		return {}
	return {"sequence": sequence, "direction": direction, "sprint": bool(sprint & 1), "interact": bool(sprint & 2), "lamp": bool(sprint & 4)}

static func snapshot_packet(revision: int, tick: int, sequence: int, positions: Dictionary, acks: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(SNAPSHOT_HEADER + ACTOR_BYTES * positions.size())
	data.encode_u32(0, revision)
	data.encode_u32(4, tick)
	data.encode_u32(8, sequence)
	data.encode_u32(12, positions.size())
	var offset := SNAPSHOT_HEADER
	for id in positions:
		var position: Vector2 = positions[id]
		data.encode_u32(offset, id)
		data.encode_float(offset + 4, position.x)
		data.encode_float(offset + 8, position.y)
		data.encode_u32(offset + 12, acks.get(id, 0))
		offset += ACTOR_BYTES
	return data

static func read_snapshot(data: PackedByteArray, revision: int, previous: int, previous_tick: int, roster: Dictionary, valid_position: Callable = Arena.valid_position) -> Dictionary:
	if data.size() < SNAPSHOT_HEADER or data.decode_u32(0) != revision:
		return {}
	var tick := data.decode_u32(4)
	var sequence := data.decode_u32(8)
	var count := data.decode_u32(12)
	if sequence <= previous or tick <= previous_tick or count > CAPACITY or count != roster.size():
		return {}
	if data.size() != SNAPSHOT_HEADER + ACTOR_BYTES * count:
		return {}
	var positions := {}
	var acks := {}
	for i in range(count):
		var offset := SNAPSHOT_HEADER + i * ACTOR_BYTES
		var id := data.decode_u32(offset)
		var position := Vector2(data.decode_float(offset + 4), data.decode_float(offset + 8))
		if not roster.has(id) or positions.has(id) or not valid_position.call(position):
			return {}
		positions[id] = position
		acks[id] = data.decode_u32(offset + 12)
	return {"tick": tick, "sequence": sequence, "positions": positions, "acks": acks}

# The arena workload keeps its original v1 packet sizes.
static func stamp_round(data: PackedByteArray, round_id: int) -> PackedByteArray:
	var prefix := PackedByteArray()
	prefix.resize(4)
	prefix.encode_u32(0, round_id)
	prefix.append_array(data)
	return prefix

static func read_round(data: PackedByteArray, round_id: int) -> PackedByteArray:
	if data.size() < 4 or data.decode_u32(0) != round_id:
		return PackedByteArray()
	return data.slice(4)

static func append_hunter(data: PackedByteArray, point: Vector2, watermark: int) -> PackedByteArray:
	var offset := data.size()
	data.resize(offset + HUNTER_BYTES)
	data.encode_float(offset, point.x)
	data.encode_float(offset + 4, point.y)
	data.encode_u32(offset + 8, watermark)
	return data

static func delta_packet(round_id: int, sequence: int, tick: int, kind: int, body: PackedByteArray) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(13)
	data.encode_u32(0, round_id)
	data.encode_u32(4, sequence)
	data.encode_u32(8, tick)
	data[12] = kind
	data.append_array(body)
	return data

static func read_delta(data: PackedByteArray) -> Dictionary:
	if data.size() < 13:
		return {}
	return {
		"round_id": data.decode_u32(0),
		"sequence": data.decode_u32(4),
		"tick": data.decode_u32(8),
		"kind": data[12],
		"body": data.slice(13),
	}

static func door_ack_packet(round_id: int, map_revision: int, digest_hex: String) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(6 + 32)
	data.encode_u32(0, round_id)
	data.encode_u16(4, map_revision)
	var raw := digest_hex.hex_decode()
	if raw.size() != 32:
		return PackedByteArray()
	for i in range(32):
		data[6 + i] = raw[i]
	return data

static func read_door_ack(data: PackedByteArray) -> Dictionary:
	if data.size() != 38:
		return {}
	return {
		"round_id": data.decode_u32(0),
		"map_revision": data.decode_u16(4),
		"digest": data.slice(6, 38).hex_encode(),
	}

# Compact snapshot (experimental, complete mode). Actors are ordered by sorted
# roster ID, so IDs are not sent; the receiver rebuilds the regular packet and
# runs it through the normal validation and recovery path.
#   round u16, roster revision u16, tick u32, event watermark u16,
#   hunter x/y u16, then x/y u16 and input ack u16 per actor.
const COMPACT_HEADER := 14
const COMPACT_ACTOR := 6
const COMPACT_SCALE := 32.0 # 1/32 px; u16 covers 2047 px

static func _write_point(data: PackedByteArray, offset: int, point: Vector2, valid_position: Callable) -> void:
	var scaled := point * COMPACT_SCALE
	var best := scaled.round()
	# Rounding may push an actor touching a wall into it; keep a valid neighbor.
	if not valid_position.call(best / COMPACT_SCALE):
		for candidate: Vector2 in [scaled.floor(), scaled.ceil(), Vector2(floorf(scaled.x), ceilf(scaled.y)), Vector2(ceilf(scaled.x), floorf(scaled.y))]:
			if valid_position.call(candidate / COMPACT_SCALE):
				best = candidate
				break
	data.encode_u16(offset, int(best.x))
	data.encode_u16(offset + 2, int(best.y))

static func _read_point(data: PackedByteArray, offset: int) -> Vector2:
	return Vector2(data.decode_u16(offset), data.decode_u16(offset + 2)) / COMPACT_SCALE

static func compact_snapshot(round_id: int, revision: int, tick: int, watermark: int, hunter: Vector2,
		positions: Dictionary, acks: Dictionary, valid_position: Callable) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(COMPACT_HEADER + COMPACT_ACTOR * positions.size())
	data.encode_u16(0, round_id & 0xffff)
	data.encode_u16(2, revision & 0xffff)
	data.encode_u32(4, tick)
	data.encode_u16(8, watermark & 0xffff)
	_write_point(data, 10, hunter, valid_position)
	var ids := positions.keys()
	ids.sort()
	var offset := COMPACT_HEADER
	for id in ids:
		_write_point(data, offset, positions[id], valid_position)
		data.encode_u16(offset + 4, int(acks.get(id, 0)) & 0xffff)
		offset += COMPACT_ACTOR
	return data

# Returns the regular round-stamped hunter snapshot, or empty when malformed.
static func expand_snapshot(data: PackedByteArray, round_id: int, roster: Dictionary, known_watermark: int) -> PackedByteArray:
	if data.size() != COMPACT_HEADER + COMPACT_ACTOR * roster.size() or data.decode_u16(0) != (round_id & 0xffff):
		return PackedByteArray()
	var tick := data.decode_u32(4)
	# Watermarks only travel as 16 bits; take the value nearest the known one.
	var step := (data.decode_u16(8) - known_watermark) & 0xffff
	var watermark := maxi(0, known_watermark + (step if step < 0x8000 else step - 0x10000))
	var ids := roster.keys()
	ids.sort()
	var positions := {}
	var acks := {}
	var offset := COMPACT_HEADER
	for id in ids:
		positions[id] = _read_point(data, offset)
		acks[id] = data.decode_u16(offset + 4)
		offset += COMPACT_ACTOR
	var full := snapshot_packet(data.decode_u16(2), tick, tick, positions, acks)
	return stamp_round(append_hunter(full, _read_point(data, 10), watermark), round_id)
