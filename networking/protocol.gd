extends RefCounted

const Arena = preload("res://gameplay/arena.gd")
const VERSION := 2
const HUNTER_VERSION := 3
const COMPLETE_VERSION := 4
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
