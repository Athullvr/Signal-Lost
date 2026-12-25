extends SceneTree

const Protocol = preload("res://networking/protocol.gd")
const Maze = preload("res://gameplay/maze.gd")
const Environments = preload("res://gameplay/environment_registry.gd")

var passed := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	if not ok:
		print("FAIL ", label)

func _initialize() -> void:
	var roster := {1: "h", 900000001: "a", 7: "b", 2000000000: "c"}
	var positions := {2000000000: Vector2(100.51, 72.02), 1: Vector2(72, 72), 7: Vector2(1679.99, 1295.99), 900000001: Vector2(300.333, 400.777)}
	var acks := {1: 70000, 7: 12, 900000001: 0, 2000000000: 65535}
	var anywhere := func(_p): return true
	var data := Protocol.compact_snapshot(3, 5, 1200, 70001, Vector2(480.25, 96.5), positions, acks, anywhere)
	_check(data.size() == Protocol.COMPACT_HEADER + 4 * Protocol.COMPACT_ACTOR, "size")
	var full := Protocol.expand_snapshot(data, 3, roster, 69999)
	var payload := Protocol.read_round(full, 3)
	var watermark := payload.decode_u32(payload.size() - 4)
	_check(watermark == 70001, "watermark restored past 16 bits")
	var body := payload.slice(0, payload.size() - Protocol.HUNTER_BYTES)
	var state := Protocol.read_snapshot(body, 5, 0, 1199, roster, anywhere)
	_check(not state.is_empty() and state.tick == 1200, "regular decoder accepts")
	if not state.is_empty():
		for id in positions:
			_check(state.positions[id].distance_to(positions[id]) <= 0.023, "position %d" % id)
			_check(state.acks[id] == (acks[id] & 0xffff), "ack %d" % id)
	_check(Protocol.expand_snapshot(data, 4, roster, 0).is_empty(), "other round rejected")
	_check(Protocol.expand_snapshot(data.slice(1), 3, roster, 0).is_empty(), "truncated rejected")
	_check(Protocol.expand_snapshot(data, 3, {1: "h"}, 0).is_empty(), "roster size mismatch rejected")
	# Missing snapshots require no delta baseline. Apply the later full pose
	# first and then replay the older datagram through the real decoder.
	var resumed := Protocol.compact_snapshot(3, 5, 1212, 70001, Vector2(480.25, 96.5), positions, acks, anywhere)
	var resumed_full := Protocol.read_round(Protocol.expand_snapshot(resumed, 3, roster, 70001), 3)
	var resumed_body := resumed_full.slice(0, resumed_full.size() - Protocol.HUNTER_BYTES)
	var resumed_state := Protocol.read_snapshot(resumed_body, 5, 1197, 1197, roster, anywhere)
	_check(resumed_state.get("tick", 0) == 1212, "full snapshot resumes after missing updates")
	_check(Protocol.read_snapshot(body, 5, 1212, 1212, roster, anywhere).is_empty(), "delayed older pose rejected")
	_check(Protocol.read_snapshot(resumed_body, 5, 1212, 1212, roster, anywhere).is_empty(), "duplicate pose rejected")
	# Actors pressed against walls must stay valid after quantization.
	for environment in 3:
		_wall_contact(environment)
	print("COMPACT UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _wall_contact(environment: int) -> void:
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(7, environment))
	var random := RandomNumberGenerator.new()
	random.seed = environment
	var point := map.center(map.exit_cell)
	var worst := 0.0
	var invalid := 0
	for step in range(6000):
		if step % 120 == 0:
			var cell := Vector2i(random.randi_range(0, map.width - 1), random.randi_range(0, map.height - 1))
			if map.floor_at(cell):
				point = map.center(map.index(cell))
		var direction := Vector2.from_angle((step / 40) * 1.7)
		point = map.move(point, direction, step % 3 == 0, 1.0 / 60.0)
		var data := Protocol.compact_snapshot(1, 1, step + 1, 0, point, {1: point}, {}, map.valid_position)
		var full := Protocol.expand_snapshot(data, 1, {1: "h"}, 0)
		var body := Protocol.read_round(full, 1)
		var decoded := Vector2(body.decode_float(20), body.decode_float(24))
		invalid += int(not map.valid_position(decoded))
		worst = maxf(worst, decoded.distance_to(point))
	_check(invalid == 0, "environment %d wall contact stays valid (%d invalid)" % [environment, invalid])
	_check(worst <= 0.045, "environment %d error %.4f px" % [environment, worst])
