extends RefCounted

const Navigation = preload("res://gameplay/hunter_navigation.gd")
const Maze = preload("res://gameplay/maze.gd")
const Round = preload("res://gameplay/round_state.gd")
enum Mode { PATROL, INVESTIGATE, PURSUE, SEARCH, CAPTURE, RECOVERY }
enum Status { ACTIVE, CAPTURED, ELIMINATED, UNAVAILABLE, ESCAPED }

var nav: Navigation
var position: Vector2
var mode := Mode.PATROL
var target := 0
var rows := {}
var holds := {}
var events: Array[Dictionary] = []
var transitions := {}
var profile := false
var sight_us := 0
var decision_us := 0
var path_us := 0
var replans := 0

var grace_ticks: int
var rescue_ms := 3000
var window_ms := 45000
var immunity_ms := 2000
var _hz: int
var _tick := 0
var _now := 0
var _mode_tick := 0
var _switch_tick := 0
var _seen_tick := 0
var _last_seen := Vector2.ZERO
var _sight := {}
var _goal := -1
var _failed_goal := -1
var _failed_until := 0
var _stalled := 0
var _search_visits := 0
var _sound_score := 0
var _noise := {}
var _noise_id := 0
var _stride := {}
var _last_noise := {}
var _sanctuary := {}
var _search_cells := {}
var _starts: PackedInt32Array
var _visited := {}
var _recent: Array[int] = []
var _rng: RandomNumberGenerator
var _patrol_speed: float
var _pursuit_speed: float
var _range: float
var _hearing: int
var _search_seconds: int

func _init(map: Maze, roster: Dictionary, hz: int) -> void:
	nav = Navigation.new(map)
	_starts = map.spawns
	position = map.center(map.hunters[0])
	_hz = hz
	grace_ticks = hz * 12
	var band := 0 if roster.size() <= 5 else (1 if roster.size() <= 7 else 2)
	_patrol_speed = [88.0, 96.0, 100.0][band]
	_pursuit_speed = [153.0, 163.0, 172.0][band]
	_range = [5, 6, 6][band] * Maze.CELL_SIZE
	_hearing = band
	_search_seconds = 4 + band
	_rng = RandomNumberGenerator.new()
	_rng.seed = map.seed ^ 0x5f3759df
	for id in roster:
		rows[id] = [Status.ACTIVE, -1, 0, 0, ""]

func active(id: int) -> bool:
	return rows.has(id) and rows[id][0] == Status.ACTIVE

func invalidate_navigation() -> void:
	nav.invalidate()
	_goal = -1
	_update_sanctuary()

func sprint_step(id: int, point: Vector2, distance: float, tick: int) -> void:
	if not active(id) or distance <= 0.0 or _sanctuary.has(nav.cell(point)):
		return
	_stride[id] = float(_stride.get(id, 0.0)) + distance
	if _stride[id] >= 12.0 and tick - int(_last_noise.get(id, -_hz)) >= ceili(_hz * 0.6):
		_stride[id] = 0.0
		_last_noise[id] = tick
		_emit_noise(id, nav.cell(point), 6, tick)

# Call only after a host-validated station action.
func machinery_noise(station: int, point: Vector2, tick: int) -> void:
	var source := -1 - station
	if station >= 0 and nav.maze.valid_position(point) and tick - int(_last_noise.get(source, -_hz)) >= _hz:
		_last_noise[source] = tick
		_emit_noise(source, nav.cell(point), 10, tick)

func _emit_noise(source: int, cell: int, strength: int, tick: int) -> void:
	_noise_id += 1
	_noise.erase(source)
	_noise[source] = [cell, strength, tick, _noise_id]
	if _noise.size() > 24:
		_noise.erase(_noise.keys()[0])

func _eligible(id: int, players: Dictionary) -> bool:
	return active(id) and players.has(id) and rows[id][3] <= _now and not _sanctuary.has(nav.cell(players[id]))

func _observe(players: Dictionary) -> void:
	_sight.clear()
	for id in players:
		var point: Vector2 = players[id]
		if _eligible(id, players) and position.distance_squared_to(point) <= _range * _range and nav.visible(position, point):
			_sight[id] = point
	if _sight.has(target):
		_last_seen = _sight[target]
		_seen_tick = _tick

func _set_mode(next: Mode) -> void:
	if mode == next:
		return
	mode = next
	transitions[next] = int(transitions.get(next, 0)) + 1
	_mode_tick = _tick
	_goal = -1
	nav.clear_route()
	if next == Mode.SEARCH:
		_search_visits = 0
		var anchor := nav.maze.coordinates(nav.cell(_last_seen))
		_search_cells = {anchor: true}
		var frontier: Array[Vector2i] = [anchor]
		for depth in range(3):
			var following: Array[Vector2i] = []
			for point in frontier:
				for step in Maze.DIRECTIONS:
					var neighbor := point + step
					if nav.maze.floor_at(neighbor) and not _search_cells.has(neighbor):
						_search_cells[neighbor] = true
						following.append(neighbor)
			frontier = following

func _choose_target() -> void:
	var best := 0
	var distance := INF
	for id: int in _sight:
		var score := position.distance_to(_sight[id])
		if score < distance or (score == distance and id < best):
			distance = score
			best = id
	if best == 0:
		return
	if best != target and _sight.has(target):
		if _tick - _switch_tick < 2 * _hz or distance + 2 * Maze.CELL_SIZE > position.distance_to(_sight[target]):
			best = target
	if target != best:
		_switch_tick = _tick
	target = best
	_last_seen = _sight[best]
	_seen_tick = _tick
	_set_mode(Mode.PURSUE)

func _hear() -> void:
	var best: Array = []
	var source := 0
	var score := 0
	for id in _noise.keys():
		var cue: Array = _noise[id]
		var age := _tick - int(cue[2])
		if age >= 2 * _hz:
			_noise.erase(id)
			continue
		var steps := nav.field[cue[0]]
		if steps < 0 or _sanctuary.has(cue[0]):
			continue
		var rank := int(cue[1]) + _hearing - steps - floori(2.0 * age / _hz)
		if rank > score or (rank == score and rank > 0 and (cue[2] > best[2] or (cue[2] == best[2] and cue[3] < best[3]))):
			best = cue
			score = rank
			source = id
	if best.is_empty() or (mode == Mode.INVESTIGATE and (_tick - _mode_tick < _hz or score < _sound_score + 2)):
		return
	_set_mode(Mode.INVESTIGATE)
	_mode_tick = _tick
	_goal = best[0]
	_last_seen = nav.maze.center(_goal)
	_sound_score = score
	_noise.erase(source)

func _waypoint(searching: bool) -> int:
	var candidates: Array[int] = []
	for i in range(nav.field.size()):
		if nav.field[i] < (1 if searching else 4) or _sanctuary.has(i) or (i == _failed_goal and _tick < _failed_until):
			continue
		var p := nav.maze.coordinates(i)
		if searching and not _search_cells.has(p):
			continue
		if _tick < grace_ticks and _starts.has(i):
			continue
		candidates.append(i)
	if candidates.is_empty():
		return -1
	var fresh := candidates.filter(func(i: int) -> bool: return not _recent.has(i))
	if not fresh.is_empty():
		candidates.assign(fresh)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var left := int(_visited.get(a, -1))
		var right := int(_visited.get(b, -1))
		return a < b if left == right else left < right)
	var chosen := candidates[_rng.randi_range(0, mini(2, candidates.size() - 1))]
	_visited[chosen] = _tick
	_recent.append(chosen)
	if _recent.size() > 2:
		_recent.pop_front()
	return chosen

func _decide() -> void:
	var started := Time.get_ticks_usec() if profile else 0
	nav.refresh(position)
	path_us += Time.get_ticks_usec() - started if profile else 0
	var elapsed := _tick - _mode_tick
	if mode == Mode.RECOVERY and elapsed >= 5 * _hz:
		_set_mode(Mode.PATROL)
	if _tick >= grace_ticks and mode != Mode.RECOVERY:
		_choose_target()
		if mode == Mode.PURSUE:
			if target == 0 or (not _sight.has(target) and (
					_tick - _seen_tick >= ceili(_hz * 0.75) or position.distance_to(_last_seen) < 1.0)):
				target = 0
				_set_mode(Mode.SEARCH)
			else:
				_goal = nav.cell(_last_seen)
		if mode == Mode.INVESTIGATE and (_tick - _mode_tick >= 5 * _hz or position.distance_to(_last_seen) < 1.0):
			_set_mode(Mode.SEARCH)
		if mode == Mode.SEARCH and (_tick - _mode_tick >= _search_seconds * _hz or _search_visits >= 2 and _goal < 0):
			_set_mode(Mode.PATROL)
		if mode != Mode.PURSUE:
			_hear()
	if _goal >= 0 and mode not in [Mode.PURSUE, Mode.INVESTIGATE] and position.distance_to(nav.maze.center(_goal)) < 0.5:
		_goal = -1
	if _goal < 0 and mode in [Mode.PATROL, Mode.SEARCH, Mode.RECOVERY]:
		_goal = _waypoint(mode == Mode.SEARCH)
		if mode == Mode.SEARCH:
			_search_visits += 1
	if _goal != nav.goal:
		started = Time.get_ticks_usec() if profile else 0
		replans += int(_goal >= 0)
		if not nav.route(_goal):
			_goal = -1
			if mode in [Mode.PURSUE, Mode.INVESTIGATE]:
				target = 0
				_set_mode(Mode.SEARCH)
		path_us += Time.get_ticks_usec() - started if profile else 0

func step(players: Dictionary, held: Dictionary, tick: int, now_ms: int) -> void:
	_tick = tick
	_now = now_ms
	sight_us = 0
	path_us = 0
	decision_us = 0
	if target and not _eligible(target, players):
		target = 0
	if tick % maxi(1, roundi(_hz / 10.0)) == 0:
		var started := Time.get_ticks_usec() if profile else 0
		if tick >= grace_ticks and mode != Mode.RECOVERY:
			_observe(players)
		sight_us = Time.get_ticks_usec() - started if profile else 0
	if tick % maxi(1, roundi(_hz / 5.0)) == 0:
		var started := Time.get_ticks_usec() if profile else 0
		_decide()
		decision_us = maxi(0, Time.get_ticks_usec() - started - path_us) if profile else 0
	if nav.goal >= 0:
		var endpoint := _last_seen if mode == Mode.PURSUE and nav.cell(_last_seen) == nav.goal else nav.maze.center(nav.goal)
		var next := nav.move(position, _pursuit_speed if mode == Mode.PURSUE else _patrol_speed, 1.0 / _hz, endpoint)
		if mode == Mode.PURSUE and _sanctuary.has(nav.cell(next)):
			target = 0
			_set_mode(Mode.SEARCH)
		else:
			_stalled = _stalled + 1 if next == position and position.distance_to(endpoint) > 1.0 else 0
			position = next
			if _stalled >= ceili(_hz * 0.5):
				_failed_goal = _goal
				_failed_until = tick + _hz * 3
				_goal = -1
				nav.clear_route()
				if mode in [Mode.PURSUE, Mode.INVESTIGATE]:
					target = 0
					_set_mode(Mode.SEARCH)
	if mode == Mode.PURSUE and target and _eligible(target, players):
		var point: Vector2 = players[target]
		if position.distance_squared_to(point) <= 18.0 * 18.0 and nav.visible(position, point):
			_capture(target, players)
	_resolve_rescues(players, held)

func _holding_site(players: Dictionary) -> int:
	var map := nav.maze
	# Capture is infrequent; refresh from the exact capture cell.
	nav.refresh(position)
	var occupied := {}
	for point: Vector2 in players.values():
		occupied[nav.cell(point)] = true
	var reachable := {}
	for id in players:
		if active(id) and id != target:
			reachable[nav.cell(players[id])] = true
	var best := -1
	var best_rank := 100000
	for i in range(nav.field.size()):
		if nav.field[i] < 1 or occupied.has(i) or map.degree(i) == 0 or map.objectives.has(i) or i == map.exit_cell:
			continue
		var rank := (0 if map.hiding.has(i) else 1) + (2 if nav.field[i] < 5 else 0)
		if rank < best_rank:
			best = i
			best_rank = rank
	if best >= 0:
		for origin: int in reachable:
			if nav.field[origin] < 0:
				return -1
	return best

func _capture(id: int, players: Dictionary) -> void:
	var cell := _holding_site(players)
	if cell < 0:
		target = 0
		_set_mode(Mode.SEARCH)
		return
	_set_mode(Mode.CAPTURE)
	rows[id] = [Status.CAPTURED, cell, _now + window_ms, 0, ""]
	players[id] = nav.maze.center(cell)
	_cancel_for(id)
	_update_sanctuary()
	_record("capture", [id], {id: players[id]})
	target = 0
	_sight.clear()
	_noise.clear()
	_set_mode(Mode.RECOVERY)

func _update_sanctuary() -> void:
	_sanctuary.clear()
	for row: Array in rows.values():
		if row[0] == Status.CAPTURED:
			var distances := nav.maze.distances(row[1])
			for i in range(distances.size()):
				if distances[i] >= 0 and distances[i] <= 4:
					_sanctuary[i] = true

func rescue_candidate(id: int, players: Dictionary) -> int:
	if not players.has(id) or not rows.has(id) or rows[id][0] != Status.ACTIVE:
		return 0
	var best := 0
	var range_px := 40.0
	for captive: int in rows:
		if rows[captive][0] != Status.CAPTURED or not players.has(captive):
			continue
		var distance: float = players[id].distance_to(players[captive])
		if distance <= range_px and (distance < range_px or not best or captive < best) and nav.visible(players[id], players[captive]):
			best = captive
			range_px = distance
	return best

func _resolve_rescues(players: Dictionary, held: Dictionary) -> void:
	var ids := rows.keys()
	ids.sort()
	var expired: Array = []
	for id in ids:
		if rows[id][0] == Status.CAPTURED and rows[id][2] <= _now:
			rows[id] = [Status.ELIMINATED, -1, 0, 0, "Rescue window expired."]
			_cancel_for(id)
			expired.append(id)
	if not expired.is_empty():
		_update_sanctuary()
		_record("expire", expired)
	var occupied := {}
	for id in holds.keys():
		var captive: int = holds[id][0]
		if not held.has(id) or not active(id) or rows[captive][0] != Status.CAPTURED or not players.has(captive) \
				or not players.has(id) or players[id].distance_to(players[captive]) > 40.0 or not nav.visible(players[id], players[captive]):
			holds.erase(id)
			_record("hold_cancel")
		elif holds[id][1] <= _now:
			holds.erase(id)
			rows[captive] = [Status.ACTIVE, -1, 0, _now + immunity_ms, ""]
			_update_sanctuary()
			_record("rescue", [captive], {captive: players[captive]})
		else:
			occupied[captive] = true
	for id in ids:
		if not held.has(id) or holds.has(id):
			continue
		var captive := rescue_candidate(id, players)
		if captive and not occupied.has(captive):
			holds[id] = [captive, _now + rescue_ms]
			occupied[captive] = true
			_record("hold_begin")

func _cancel_for(id: int) -> void:
	for rescuer in holds.keys():
		if rescuer == id or holds[rescuer][0] == id:
			holds.erase(rescuer)

func depart(id: int, now_ms: int) -> void:
	_now = now_ms
	if rows.has(id) and rows[id][0] in [Status.ACTIVE, Status.CAPTURED]:
		rows[id] = [Status.UNAVAILABLE, -1, 0, 0, "Disconnected."]
		_cancel_for(id)
		_stride.erase(id)
		_noise.erase(id)
		_sight.erase(id)
		if target == id:
			target = 0
			_set_mode(Mode.SEARCH)
		_update_sanctuary()
		_record("departure", [id])

func expire_round(now_ms: int) -> void:
	_now = now_ms
	holds.clear()
	for id in rows:
		if rows[id][0] in [Status.ACTIVE, Status.CAPTURED]:
			rows[id] = [Status.ELIMINATED, -1, 0, 0, "Time expired."]

func outcome() -> Round.Outcome:
	var escaped := 0
	for row: Array in rows.values():
		if row[0] in [Status.ACTIVE, Status.CAPTURED]:
			return Round.Outcome.NONE
		escaped += int(row[0] == Status.ESCAPED)
	if escaped == rows.size():
		return Round.Outcome.VICTORY
	return Round.Outcome.PARTIAL_ESCAPE if escaped else Round.Outcome.DEFEAT

func presentation_rows(at_ms: int, ids: Array) -> Dictionary:
	var view := {}
	for id in ids:
		var row: Array = rows[id].duplicate()
		row[2] = maxi(0, row[2] - at_ms)
		row[3] = maxi(0, row[3] - at_ms)
		view[id] = row
	return view

func presentation_holds(at_ms: int) -> Dictionary:
	var view := {}
	for id in holds:
		view[id] = [holds[id][0], maxi(0, holds[id][1] - at_ms)]
	return view

func _record(kind: String, ids: Array = [], snaps: Dictionary = {}) -> void:
	events.append({"kind": kind, "rows": presentation_rows(_now, ids),
		"holds": presentation_holds(_now), "snaps": snaps})
