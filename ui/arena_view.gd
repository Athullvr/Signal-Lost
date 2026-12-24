extends Node2D

const LaboratoryView = preload("res://ui/laboratory_view.gd")
const Arena = preload("res://gameplay/arena.gd")
const Session = preload("res://networking/session.gd")

var session: Session
var interpolate_remote := true
var _camera: Camera2D
var _laboratory: LaboratoryView
var _from := {}
var _to := {}
var _since := 0.0
var _blend_seconds := 0.05
var _last_tick := -1
var _hunter_from := Vector2.ZERO
var _hunter_to := Vector2.ZERO
var _hunter_facing := Vector2.RIGHT
var _has_hunter := false
var _local_facing := Vector2.RIGHT
var _last_map_rev := -1

func _ready() -> void:
	_laboratory = LaboratoryView.new()
	_laboratory.z_index = -1
	add_child(_laboratory)
	_camera = Camera2D.new()
	_camera.enabled = false
	add_child(_camera)
	session.hunter_changed.connect(_accept_hunter_event)
	session.complete_changed.connect(_accept_complete_event)

func accept_snapshot(tick: int) -> void:
	var show_world := session.world != null and (
		session.round_state.phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE,
			Session.RoundState.Phase.ROUND_ENDED])
	_laboratory.show_map(session.world if show_world else null, session.map_revision, session.signal_round if show_world else null)
	_laboratory.visible = show_world
	_camera.enabled = show_world
	visible = show_world or session.playing
	if not visible:
		_to.clear()
		_from.clear()
		_last_tick = -1
		_last_map_rev = -1
		_has_hunter = false
		return
	if session.direction.length_squared() > 0.01:
		_local_facing = session.direction.normalized()
	var reset_interp := (session.map_revision != _last_map_rev)
	_last_map_rev = session.map_revision
	var previous := {}
	if not reset_interp:
		for id in session.positions:
			if _to.has(id):
				previous[id] = _position(id)
	if _last_tick >= 0 and tick > _last_tick:
		_blend_seconds = clampf(float(tick - _last_tick) / session.simulation_hz, 0.01, 0.2)
	_last_tick = tick
	if session.hunter_ready:
		var heading := session.hunter_position - _hunter_to
		if _has_hunter and heading.length_squared() > 0.01:
			_hunter_facing = heading.normalized()
		_hunter_from = _hunter_draw_position() if _has_hunter else session.hunter_position
		_hunter_to = session.hunter_position
		_has_hunter = true
	_since = 0.0
	_from = previous
	_to = session.positions.duplicate()
	_follow_player()

func _accept_hunter_event(kind: String, ids: Array) -> void:
	accept_snapshot(session.tick)
	for id in ids:
		_from.erase(id)
	if kind == "checkpoint":
		_hunter_from = _hunter_to

func _accept_complete_event(_kind: String) -> void:
	_laboratory.show_map(session.world, session.map_revision, session.signal_round)
	_laboratory.refresh_markers()
	if _kind == "checkpoint" or _kind == "delta_6":
		_from.clear()
		_hunter_from = _hunter_to
	queue_redraw()

func _hunter_draw_position() -> Vector2:
	if session.hosting:
		return session.hunter_position
	return _hunter_from.lerp(_hunter_to, clampf(_since / _blend_seconds, 0.0, 1.0))

func _follow_player() -> void:
	if not _camera.enabled or not _to.has(session.local_id):
		return
	var target := _position(session.local_id)
	if session.world != null:
		var vp_size := get_viewport_rect().size
		# Aim for ~17-19 x 9-11 tiles at 16:9 while keeping narrow windows legible.
		var target_zoom := clampf(vp_size.y / (10.5 * 48.0), 1.0, 1.8)
		_camera.zoom = Vector2.ONE * target_zoom
		var half_view := vp_size / (2.0 * target_zoom)
		var map_size := Vector2(session.world.width, session.world.height) * 48.0
		if map_size.x > half_view.x * 2.0:
			target.x = clampf(target.x, half_view.x, map_size.x - half_view.x)
		else:
			target.x = map_size.x * 0.5
		if map_size.y > half_view.y * 2.0:
			target.y = clampf(target.y, half_view.y, map_size.y - half_view.y)
		else:
			target.y = map_size.y * 0.5
	_camera.position = target

func _process(delta: float) -> void:
	_since += delta
	if visible:
		_follow_player()
		queue_redraw()

func _position(id: int) -> Vector2:
	if session.hosting:
		return session.positions.get(id, _to[id])
	var target: Vector2 = _to[id]
	if not interpolate_remote or id == session.local_id:
		return target
	var start: Vector2 = _from.get(id, target)
	return start.lerp(target, clampf(_since / _blend_seconds, 0.0, 1.0))

func _draw() -> void:
	if session == null or not visible:
		return
	if session.world == null:
		_draw_arena()
	_draw_lighting_overlay()
	_draw_players()
	if _has_hunter:
		var point := _hunter_draw_position()
		var side := _hunter_facing.orthogonal()
		draw_colored_polygon(PackedVector2Array([point + _hunter_facing * 16, point + side * 10,
			point - _hunter_facing * 10, point - side * 10]), Color("#df5369"))
	_draw_exit_beacon_arrow()

func _draw_lighting_overlay() -> void:
	if session.signal_round == null or not _to.has(session.local_id):
		return
	var local_pos := _position(session.local_id)
	var bo := session.signal_round.blackout_active
	if bo:
		draw_circle(local_pos, 72.0, Color(0.75, 0.85, 0.9, 0.10))
		draw_arc(local_pos, 72.0, 0, TAU, 32, Color(0.75, 0.85, 0.9, 0.25), 1.0)
	var lamp: Dictionary = session.signal_round.lamps.get(session.local_id, {})
	if bool(lamp.get("on", false)) and session.signal_round.lamp_charge_at(session.local_id, Time.get_ticks_msec()) > 0:
		var spread := 0.45
		var length := 180.0
		var a1 := _local_facing.angle() - spread
		var a2 := _local_facing.angle() + spread
		var pts := PackedVector2Array([local_pos])
		for i in range(9):
			var ang := lerpf(a1, a2, float(i) / 8.0)
			pts.append(local_pos + Vector2.from_angle(ang) * length)
		draw_colored_polygon(pts, Color(1.0, 0.95, 0.72, 0.22 if bo else 0.14))

func _draw_exit_beacon_arrow() -> void:
	if session.signal_round == null or not session.signal_round.exit_unlocked or session.world == null or not _to.has(session.local_id):
		return
	var from := _position(session.local_id)
	var to := session.world.center(session.world.exit_cell)
	if from.distance_to(to) < 60.0:
		return
	var dir := (to - from).normalized()
	var tip := from + dir * 42.0
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip + dir * 10, tip - dir * 4 + side * 6, tip - dir * 4 - side * 6]), Color("#6fa28c"))

func _draw_arena() -> void:
	draw_rect(Rect2(Vector2.ZERO, Arena.SIZE), Color("#19272d"))
	draw_rect(Rect2(Vector2.ZERO, Arena.SIZE), Color("#789399"), false, 2.0)
	for wall in Arena.WALLS:
		draw_rect(wall, Color("#52636e"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, Arena.SIZE.y + 26), "WASD / arrows · Shift to sprint", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)

func _draw_players() -> void:
	var font := ThemeDB.fallback_font
	for id in _to:
		var point := _position(id)
		var row: Array = session.hunter_rows.get(id, [])
		if not row.is_empty() and row[0] in [Session.Hunter.Status.ELIMINATED, Session.Hunter.Status.UNAVAILABLE, Session.Hunter.Status.ESCAPED]:
			continue
		var color := Color("#f3ce81") if id == session.local_id else Color("#79c9d1")
		if not row.is_empty() and row[0] == Session.Hunter.Status.CAPTURED:
			color = Color("#d3a2ff")
			var seconds := ceili(maxi(0, row[2] - Time.get_ticks_msec()) / 1000.0)
			draw_arc(point, 15, 0, TAU, 20, color, 2)
			draw_string(font, point + Vector2(14, 18), "%ds · Rescue" % seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_circle(point, Arena.RADIUS, color)
		draw_string(font, point + Vector2(12, -9), str(session.roster.get(id, "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
