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

func _ready() -> void:
	_laboratory = LaboratoryView.new()
	_laboratory.z_index = -1
	add_child(_laboratory)
	_camera = Camera2D.new()
	_camera.enabled = false
	add_child(_camera)

func accept_snapshot(tick: int) -> void:
	var show_world := session.world != null and (
		session.round_state.phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE,
			Session.RoundState.Phase.ROUND_ENDED])
	_laboratory.show_map(session.world if show_world else null)
	_laboratory.visible = show_world
	_camera.enabled = show_world
	visible = show_world or session.playing
	if not visible:
		_to.clear()
		_from.clear()
		_last_tick = -1
		return
	var previous := {}
	for id in session.positions:
		if _to.has(id):
			previous[id] = _position(id)
	if _last_tick >= 0 and tick > _last_tick:
		_blend_seconds = clampf(float(tick - _last_tick) / session.simulation_hz, 0.01, 0.2)
	_last_tick = tick
	_since = 0.0
	_from = previous
	_to = session.positions.duplicate()
	_follow_player()

func _follow_player() -> void:
	if _camera.enabled and _to.has(session.local_id):
		_camera.position = _position(session.local_id)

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
	_draw_players()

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
		draw_circle(point, Arena.RADIUS, Color("#f3ce81") if id == session.local_id else Color("#79c9d1"))
		draw_string(font, point + Vector2(12, -9), str(session.roster.get(id, "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
