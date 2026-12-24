extends Node2D

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")

# Themes reserve stable IDs. A palette enables this renderer for a theme.
const THEMES := {
	0: {"name": "Abandoned research laboratory", "palette": {
		"wall": Color("#26343a"), "floor": Color("#101c20"), "seam": Color("#19292d"),
		"exit": Color("#6fa28c"), "exit_locked": Color("#6e787a"),
		"terminal": Color("#5ca9e6"), "relay": Color("#e6a95c"), "complete": Color("#5ce696"),
		"door_closed": Color("#9c5a4f"), "door_open": Color("#62c9a2"),
	}},
	1: {"name": "Underground bunker"},
	2: {"name": "Dark forest"},
}

var _map: Maze
var _revision := -1
var _signal_round: SignalRound

func show_map(map: Maze, revision := 0, signal_round: SignalRound = null) -> void:
	if _map != map or _revision != revision or _signal_round != signal_round:
		_map = map
		_revision = revision
		_signal_round = signal_round
		queue_redraw()

func _draw() -> void:
	if _map == null:
		return
	var palette: Dictionary = THEMES[_map.config.theme].palette
	var font := ThemeDB.fallback_font
	var unit := Vector2.ONE * Maze.CELL_SIZE
	draw_rect(Rect2(Vector2.ZERO, Vector2(_map.width, _map.height) * unit), palette.wall)
	for cell in range(_map.tiles.size()):
		if _map.tiles[cell] == 1:
			var tile := Rect2(Vector2(_map.coordinates(cell)) * unit, unit)
			draw_rect(tile, palette.floor)
			draw_rect(tile, palette.seam, false, 1.0)
	if _signal_round != null:
		if _signal_round.door_cell >= 0:
			var dpos := Vector2(_map.coordinates(_signal_round.door_cell)) * unit
			var drect := Rect2(dpos + Vector2(3, 3), unit - Vector2(6, 6))
			var is_open := _signal_round.door_value == 1
			var dcol: Color = palette.door_open if is_open else palette.door_closed
			draw_rect(drect, dcol, false, 2.0)
			draw_string(font, dpos + Vector2(0, 28), "OPEN" if is_open else "DOOR",
				HORIZONTAL_ALIGNMENT_CENTER, Maze.CELL_SIZE, 10, dcol)
		for st: Dictionary in _signal_round.stations:
			var sid: int = int(st.id)
			var done := (_signal_round.completed_mask & (1 << sid)) != 0
			var is_relay := bool(st.is_relay)
			var working: bool = _signal_round.station_state[sid] == SignalRound.StationState.WORKING
			var col: Color = palette.complete if done else (palette.relay if is_relay else palette.terminal)
			var pads: PackedInt32Array = st.pads
			for p_idx in range(pads.size()):
				var c := _map.center(pads[p_idx])
				var box := Rect2(c - Vector2(14, 14), Vector2(28, 28))
				var filled := working and not done
				draw_rect(box, col, filled, -1.0 if filled else 2.0)
				var label := "OK" if done else (("R%d" % (p_idx + 1)) if is_relay else ("T%d" % (sid + 1)))
				draw_string(font, box.position + Vector2(-2, 19), label,
					HORIZONTAL_ALIGNMENT_CENTER, 32, 11, Color("#0a1416") if (working and not done) else col)
	var unlocked := _signal_round == null or _signal_round.exit_unlocked
	var exit_col: Color = palette.exit if unlocked else palette.exit_locked
	var exit_marker := Rect2(_map.center(_map.exit_cell) - Vector2(15, 15), Vector2(30, 30))
	draw_rect(exit_marker, exit_col, false, 2.0)
	draw_string(font, exit_marker.position + Vector2(-2, 20), "EXIT" if unlocked else "LOCK",
		HORIZONTAL_ALIGNMENT_CENTER, 34, 11, exit_col)
