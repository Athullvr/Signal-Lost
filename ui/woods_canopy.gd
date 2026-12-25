extends Node2D

# Vegetation over blocked terrain, drawn once per map. Crowns sit on blocked
# cells and overhang a path by only a few pixels, so walkability stays readable.
# Actors and landmarks draw above this layer.

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const WoodsSectors = preload("res://ui/woods_sectors.gd")
const FRAME := 64
const BORDER := 5
const FRINGE_REACH := 5.0

var _sheet: Texture2D
var _map: Maze
var _door := -1
var _layout: WoodsSectors
var placements: Array[Dictionary] = [] # {point, frame, size, turn}

func show_forest(map: Maze, door: int, layout: WoodsSectors, sheet: Texture2D) -> void:
	_map = map
	_door = door
	_layout = layout
	_sheet = sheet
	placements = plan(map, door)
	queue_redraw()

static func _hash(seed: int, x: int, y: int) -> int:
	var h := (seed * 1664525 + x * 374761393 + y * 668265263) & 0xffffffff
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff
	return h ^ (h >> 16)

# Pure and deterministic; independent of whether the shortcut is open.
static func plan(map: Maze, door: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for y in range(-BORDER, map.height + BORDER):
		for x in range(-BORDER, map.width + BORDER):
			var p := Vector2i(x, y)
			var inside := x >= 0 and y >= 0 and x < map.width and y < map.height
			if inside and (map.floor_at(p) or map.index(p) == door):
				continue
			var near_path := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					near_path = near_path or map.floor_at(p + Vector2i(dx, dy))
			var h := _hash(map.seed, x, y)
			var jitter := Vector2(h % 5 - 2, (h >> 5) % 5 - 2)
			var point := (Vector2(p) + Vector2(0.5, 0.5)) * Maze.CELL_SIZE + jitter
			if near_path:
				var frame: int = 7 if (h >> 9) % 19 == 0 else (h >> 9) % 7
				result.append({"point": point, "frame": frame, "size": 56.0 + float((h >> 21) % 7), "turn": (h >> 13) % 4})
			elif (x + y) % 2 == 0 or (h >> 17) % 3 == 0:
				# Deep forest: big overlapping crowns well away from any path.
				result.append({"point": point, "frame": (h >> 9) % 4, "size": 88.0, "turn": (h >> 13) % 4})
	_fringe(map, door, result)
	return result

# Small shrubs straddling each path edge break the straight cell boundary. They
# reach at most FRINGE_REACH px onto the floor.
static func _fringe(map: Maze, door: int, result: Array[Dictionary]) -> void:
	for cell in range(map.tiles.size()):
		if map.tiles[cell] != 1 or cell == door:
			continue
		var p := map.coordinates(cell)
		for i in range(4):
			var step: Vector2i = Maze.DIRECTIONS[i]
			var next := p + step
			if map.floor_at(next) or map.index(next) == door:
				continue
			var h := _hash(map.seed + 7, cell, i)
			for k in range(1 + h % 2):
				var size := 18.0 + float((h >> (4 + k * 6)) % 11)
				var along := float((h >> (9 + k * 7)) % 40) - 20.0
				var edge := map.center(cell) + Vector2(step) * (Maze.CELL_SIZE * 0.5 + size * 0.42 - FRINGE_REACH)
				# An occasional stone breaks up the run of identical shrubs.
				result.append({"point": edge + Vector2(step.y, step.x) * along,
					"frame": 7 if (h >> (15 + k)) % 9 == 0 else 4 + (h >> (11 + k)) % 3,
					"size": size, "turn": (h >> 14) % 2})

func _draw() -> void:
	if _map == null or _sheet == null:
		return
	for item: Dictionary in placements:
		var size: float = item.size
		# Turning a lit sprite would move its shadow, so mirror instead.
		draw_set_transform(item.point, 0.0, Vector2(-1.0 if item.turn % 2 == 1 else 1.0, 1.0))
		draw_texture_rect_region(_sheet, Rect2(Vector2.ONE * size * -0.5, Vector2.ONE * size),
			Rect2(Vector2(item.frame % 4, item.frame / 4) * FRAME, Vector2.ONE * FRAME))
	draw_set_transform(Vector2.ZERO)
	_draw_foundations()

# Low rotted sill beams with gaps mark the cabin footprint; walkable throughout.
func _draw_foundations() -> void:
	if _layout == null:
		return
	for cell: int in _layout.timber:
		var p := _map.coordinates(cell)
		var origin := Vector2(p) * Maze.CELL_SIZE
		for side: Array in [[Vector2i.UP, Vector2(0, 0), Vector2(1, 0)], [Vector2i.DOWN, Vector2(0, 44), Vector2(1, 0)],
				[Vector2i.LEFT, Vector2(0, 0), Vector2(0, 1)], [Vector2i.RIGHT, Vector2(44, 0), Vector2(0, 1)]]:
			var next: Vector2i = p + side[0]
			if _layout.timber.has(_map.index(next)) or not _map.floor_at(next):
				continue
			var h := _hash(_map.seed, cell, int(side[0].x) * 3 + int(side[0].y))
			if h % 4 == 0:
				continue # missing stretch: a doorway
			var along: Vector2 = side[2]
			var length := 26.0 + float(h % 22)
			var size := along * length + Vector2(along.y, along.x) * 4.0
			draw_rect(Rect2(origin + side[1] + Vector2.ONE * 2, size), Color(0, 0, 0, 0.4))
			draw_rect(Rect2(origin + side[1], size), Color("#3c2f22"))
			draw_rect(Rect2(origin + side[1], Vector2(4, 4)), Color("#6c543a"))
