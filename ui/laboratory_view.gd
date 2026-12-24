extends Node2D

const Maze = preload("res://gameplay/maze.gd")

# Themes reserve stable IDs. A palette enables this renderer for a theme.
const THEMES := {
	0: {"name": "Abandoned research laboratory", "palette": {
		"wall": Color("#26343a"), "floor": Color("#101c20"), "seam": Color("#19292d"),
		"exit": Color("#6fa28c"),
	}},
	1: {"name": "Underground bunker"},
	2: {"name": "Dark forest"},
}

var _map: Maze

func show_map(map: Maze) -> void:
	if _map != map:
		_map = map
		queue_redraw()

func _draw() -> void:
	if _map == null:
		return
	var palette: Dictionary = THEMES[_map.config.theme].palette
	var unit := Vector2.ONE * Maze.CELL_SIZE
	draw_rect(Rect2(Vector2.ZERO, Vector2(_map.width, _map.height) * unit), palette.wall)
	for cell in range(_map.tiles.size()):
		if _map.tiles[cell] == 1:
			var tile := Rect2(Vector2(_map.coordinates(cell)) * unit, unit)
			draw_rect(tile, palette.floor)
			draw_rect(tile, palette.seam, false, 1.0)
	var exit_marker := Rect2(_map.center(_map.exit_cell) - Vector2(15, 15), Vector2(30, 30))
	draw_rect(exit_marker, palette.exit, false, 2.0)
	draw_string(ThemeDB.fallback_font, exit_marker.position + Vector2(-2, 20), "EXIT",
		HORIZONTAL_ALIGNMENT_CENTER, 34, 12, palette.exit)
