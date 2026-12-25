extends Node2D

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const FRAME := 48

var _sheet: Texture2D
var _has_art := false
var _map: Maze
var _sr: SignalRound
var _marker_material: ShaderMaterial

func set_sheet(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sheet = load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null
	_has_art = _sheet != null
	if _marker_material != null:
		material = _marker_material
	queue_redraw()

func apply_material(mat: ShaderMaterial) -> void:
	_marker_material = mat
	if _has_art:
		material = mat

func has_art() -> bool:
	return _has_art

func update_state(map: Maze, sr: SignalRound) -> void:
	_map = map
	_sr = sr
	queue_redraw()

func _frame_rect(col: int, row: int) -> Rect2:
	return Rect2(col * FRAME, row * FRAME, FRAME, FRAME)

func _draw() -> void:
	if not _has_art or _map == null:
		return
	var font := ThemeDB.fallback_font
	var unit := Vector2.ONE * FRAME
	if _sr != null:
		for st: Dictionary in _sr.stations:
			var sid: int = int(st.id)
			var done := (_sr.completed_mask & (1 << sid)) != 0
			var is_relay := bool(st.is_relay)
			var state: int = _sr.station_state[sid]
			var rate: int = _sr.station_rate[sid]
			var col := 0
			if is_relay:
				if done:
					col = 4
				elif state == SignalRound.StationState.WORKING:
					col = 2 if rate >= 3 else 1
				elif state == SignalRound.StationState.PAUSED:
					col = 3
			else:
				if done:
					col = 3
				elif state == SignalRound.StationState.WORKING:
					col = 1
				elif state == SignalRound.StationState.PAUSED:
					col = 2
			var row := 1 if is_relay else 0
			var pads: PackedInt32Array = st.pads
			for p_idx in range(pads.size()):
				var center := _map.center(pads[p_idx])
				var dst := Rect2(center - unit * 0.5, unit)
				draw_texture_rect_region(_sheet, dst, _frame_rect(col, row))
				# Restrained progress bar beneath working/paused station
				if not done and _sr.station_work[sid] > 0:
					var frac := clampf(float(_sr.station_work[sid]) / maxf(1.0, float(_sr.station_target[sid])), 0.0, 1.0)
					var bar := Rect2(center + Vector2(-16, 20), Vector2(32, 3))
					draw_rect(bar, Color(0.08, 0.1, 0.11, 0.9), true)
					draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color("#D8A45D"), true)
				if is_relay and not done:
					draw_string(font, center + Vector2(-12, -19), "A" if p_idx == 0 else "B",
						HORIZONTAL_ALIGNMENT_CENTER, 24, 10, Color("#D8A45D"))
	# Exit bulkhead
	var unlocked := _sr == null or _sr.exit_unlocked
	var exit_center := _map.center(_map.exit_cell)
	draw_texture_rect_region(_sheet, Rect2(exit_center - unit * 0.5, unit), _frame_rect(1 if unlocked else 0, 2))
