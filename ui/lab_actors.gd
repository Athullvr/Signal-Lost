extends Node2D

const SURVIVOR_PATH := "res://assets/lab/actors/survivor_sheet.png"
const HUNTER_PATH := "res://assets/lab/actors/hunter_sheet.png"
const SURVIVOR_SIZE := 48
const HUNTER_SIZE := 64

# Restrained expedition accents (no bright saturated neon)
const TEAM_TINTS := [
	Color(1.0, 1.0, 1.0),
	Color(0.86, 0.94, 0.96),
	Color(0.95, 0.91, 0.84),
	Color(0.85, 0.93, 0.87),
	Color(0.91, 0.89, 0.95),
]

var _surv_sheet: Texture2D
var _hunt_sheet: Texture2D
var _has_art := false
var _player_sprites := {}
var _player_anim := {} # id -> {phase: float, last_pos: Vector2, facing_row: int}
var _hunter_sprite: Sprite2D
var _hunter_phase := 0.0
var _hunter_last_pos := Vector2.ZERO
var _hunter_facing_row := 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists(SURVIVOR_PATH):
		_surv_sheet = load(SURVIVOR_PATH)
	if ResourceLoader.exists(HUNTER_PATH):
		_hunt_sheet = load(HUNTER_PATH)
	_has_art = (_surv_sheet != null and _hunt_sheet != null)
	if _has_art:
		_hunter_sprite = Sprite2D.new()
		_hunter_sprite.texture = _hunt_sheet
		_hunter_sprite.region_enabled = true
		_hunter_sprite.visible = false
		_hunter_sprite.z_index = 2
		add_child(_hunter_sprite)

func has_art() -> bool:
	return _has_art

func _facing_row(dir: Vector2, fallback: int) -> int:
	if dir.length_squared() < 0.0004:
		return fallback
	if absf(dir.x) >= absf(dir.y):
		return 1 if dir.x > 0.0 else 3
	return 0 if dir.y > 0.0 else 2

func reset_all() -> void:
	for id in _player_sprites:
		_player_sprites[id].visible = false
	_player_anim.clear()
	if _hunter_sprite != null:
		_hunter_sprite.visible = false
	_hunter_phase = 0.0

func reset_player(id: int, point: Vector2) -> void:
	if _player_anim.has(id):
		_player_anim[id].last_pos = point
		_player_anim[id].phase = 0.0

func reset_hunter(point: Vector2) -> void:
	_hunter_last_pos = point
	_hunter_phase = 0.0

func sync_player(id: int, point: Vector2, heading: Vector2, visible_flag: bool, captive: bool,
		is_local: bool, delta: float) -> void:
	if not _has_art:
		return
	var spr: Sprite2D = _player_sprites.get(id)
	if spr == null:
		spr = Sprite2D.new()
		spr.texture = _surv_sheet
		spr.region_enabled = true
		spr.z_index = 3 if is_local else 1
		spr.modulate = TEAM_TINTS[0 if is_local else (posmod(id, TEAM_TINTS.size() - 1) + 1)]
		add_child(spr)
		_player_sprites[id] = spr
	if not _player_anim.has(id):
		_player_anim[id] = {"phase": 0.0, "last_pos": point, "facing_row": _facing_row(heading, 0)}
	spr.visible = visible_flag
	if not visible_flag:
		return
	var anim: Dictionary = _player_anim[id]
	var move_vec := point - Vector2(anim.last_pos)
	var speed := move_vec.length() / maxf(delta, 0.001)
	anim.last_pos = point
	if is_local and heading.length_squared() > 0.01:
		anim.facing_row = _facing_row(heading, int(anim.facing_row))
	elif speed > 8.0:
		anim.facing_row = _facing_row(move_vec, int(anim.facing_row))
	spr.position = point
	if captive:
		spr.region_rect = Rect2(0, 4 * SURVIVOR_SIZE, SURVIVOR_SIZE, SURVIVOR_SIZE)
		return
	var col := 0
	if speed > 160.0:
		anim.phase = fmod(float(anim.phase) + delta * 12.0, 4.0)
		col = int(anim.phase)
	elif speed > 8.0:
		anim.phase = fmod(float(anim.phase) + delta * 8.0, 4.0)
		col = int(anim.phase)
	else:
		anim.phase = 0.0
	spr.region_rect = Rect2(col * SURVIVOR_SIZE, int(anim.facing_row) * SURVIVOR_SIZE, SURVIVOR_SIZE, SURVIVOR_SIZE)

func hide_unused_players(active_ids: Dictionary) -> void:
	for id in _player_sprites:
		if not active_ids.has(id):
			_player_sprites[id].visible = false

func sync_hunter(point: Vector2, heading: Vector2, visible_flag: bool, delta: float) -> void:
	if not _has_art or _hunter_sprite == null:
		return
	_hunter_sprite.visible = visible_flag
	if not visible_flag:
		return
	var move_vec := point - _hunter_last_pos
	var speed := move_vec.length() / maxf(delta, 0.001)
	_hunter_last_pos = point
	if speed > 6.0:
		_hunter_facing_row = _facing_row(move_vec, _hunter_facing_row)
	elif heading.length_squared() > 0.01:
		_hunter_facing_row = _facing_row(heading, _hunter_facing_row)
	_hunter_sprite.position = point
	var col := 0
	if speed > 130.0:
		_hunter_phase = fmod(_hunter_phase + delta * 10.0, 4.0)
		col = int(_hunter_phase)
	elif speed > 8.0:
		_hunter_phase = fmod(_hunter_phase + delta * 6.0, 4.0)
		col = int(_hunter_phase)
	else:
		_hunter_phase = 0.0
	_hunter_sprite.region_rect = Rect2(col * HUNTER_SIZE, _hunter_facing_row * HUNTER_SIZE, HUNTER_SIZE, HUNTER_SIZE)
