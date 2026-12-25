extends "res://ui/lab_sectors.gd"

# Hollow Woods dressing. Room detection, reserved cells and the private RNG are
# inherited; this adds region identities, a roofless cabin floor and the surface
# query shared by floor art and footsteps. Nothing here touches collision.

enum Woods { WOODLAND, CABIN, STATION, ROCKY, CHECKPOINT }
const SOIL := &"woods_soil"
const GRAVEL := &"woods_gravel"
const TIMBER := &"woods_timber"

var timber := {} # floor cell -> true

static func build_woods(map: Maze, state: SignalRound = null) -> RefCounted:
	var layout := new()
	layout.names = ["WOODLAND", "CABIN", "FIELD STATION", "ROCKS", "CHECKPOINT"]
	layout.codes = ["W", "H", "F", "R", "X"]
	# No per-cell tint: tinted rooms read as rectangles outdoors.
	layout.tints = [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]
	layout.centerpiece = [0, 1, 2, 3, 4]
	if map != null:
		layout._build(map, state)
		layout._lay_timber(map)
	return layout

# The ruined cabin floor: room cells within one step of each cabin's heart.
func _lay_timber(map: Maze) -> void:
	for room: Dictionary in rooms:
		if room.sector != Woods.CABIN or room.center_cell < 0:
			continue
		var heart := map.coordinates(room.center_cell)
		for cell: int in room.cells:
			var offset := map.coordinates(cell) - heart
			if absi(offset.x) <= 1 and absi(offset.y) <= 1:
				timber[cell] = true

func surface(map: Maze, cell: int) -> StringName:
	if timber.has(cell):
		return TIMBER
	var p := map.coordinates(cell)
	# Broad deterministic gravel stretches, two cells to a patch.
	var patch := ((p.x / 2) * 374761393 + (p.y / 2) * 668265263 + map.seed) & 0xffffff
	return GRAVEL if (patch ^ (patch >> 11)) % 5 == 0 else SOIL

func _place_label(_map: Maze, _cells: PackedInt32Array) -> void:
	pass # no floor stencils in a forest

func _add_emitters(map: Maze, sector: int, col: int, cell: int, turn: int) -> void:
	var center := map.center(cell)
	var edge := center + Vector2(0, -14).rotated(turn * PI * 0.5)
	var phase := float(cell % 19) / 19.0
	if col == 0 and sector != Woods.CHECKPOINT:
		mist.append(center)
	if sector == Woods.CABIN and col == 1:
		indicators.append({"point": edge + Vector2(11, 0).rotated(turn * PI * 0.5), "color": Color("#e3b268"), "phase": phase})
	elif sector == Woods.STATION and col < 2:
		indicators.append({"point": edge, "color": Color("#8fd08a") if col == 1 else Color("#e3a04c"), "phase": phase})
	elif sector == Woods.CHECKPOINT and col == 2:
		indicators.append({"point": edge, "color": Color("#d8dccb"), "phase": phase})
