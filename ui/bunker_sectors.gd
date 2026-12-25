extends "res://ui/lab_sectors.gd"

# Forgotten Bunker dressing. Room detection, splitting, reserved cells and the
# private RNG are inherited; only identities, emitters and structure differ.
# Everything here is cosmetic and drawn flat or against walls.

enum Bunker { COMMUNICATIONS, BARRACKS, SUPPLY, POWER, SECURITY }

const AMBER := Color("#d5a354")
const FRAME_COL := 0
const THRESHOLD_COL := 1
const RIB_COL := 2
const SHARED_ROW := 5
const LAMP_SPACING := 9

static func build_bunker(map: Maze, state: SignalRound = null) -> RefCounted:
	var layout := new()
	layout.names = ["COMMS", "BARRACKS", "SUPPLY", "POWER", "CHECKPOINT"]
	layout.codes = ["CM", "BK", "SD", "PW", "SC"]
	layout.tints = [
		Color(0.36, 0.45, 0.24, 0.20), Color(0.52, 0.42, 0.26, 0.17), Color(0.60, 0.44, 0.20, 0.15),
		Color(0.62, 0.30, 0.16, 0.16), Color(0.55, 0.55, 0.45, 0.13),
	]
	layout.centerpiece = [4, 5, 3, 4, 3]
	if map != null:
		layout._build(map, state)
		layout._reinforce(map, state)
	return layout

func _add_emitters(map: Maze, sector: int, col: int, cell: int, turn: int) -> void:
	var center := map.center(cell)
	var near_wall := center + Vector2(0, -12).rotated(turn * PI * 0.5)
	var phase := float(cell % 17) / 17.0
	if sector == Bunker.POWER and col == 1:
		sparks.append(near_wall)
		indicators.append({"point": near_wall, "color": AMBER, "phase": phase})
	elif sector == Bunker.POWER and col == 3:
		vents.append(near_wall)
	elif sector == Bunker.POWER:
		indicators.append({"point": near_wall, "color": Color("#c8603e"), "phase": phase})
	elif sector == Bunker.COMMUNICATIONS and col < 3:
		indicators.append({"point": near_wall + Vector2(9, 0).rotated(turn * PI * 0.5),
			"color": Color("#9fc47a"), "phase": phase})
		if col == 1:
			sparks.append(near_wall)
	elif sector == Bunker.SECURITY and col == 1:
		indicators.append({"point": near_wall, "color": Color("#d36a55"), "phase": phase})

# Blast-door frames and thresholds at room entrances, ribs and lamps along
# corridors. All sit on the edges of walkable cells.
func _reinforce(map: Maze, state: SignalRound) -> void:
	var taken := {map.exit_cell: true}
	for group: PackedInt32Array in [map.spawns, map.objectives]:
		for cell in group:
			taken[cell] = true
	if state != null:
		taken[state.door_cell] = true
		for cell in state.door_endpoints:
			taken[cell] = true
		for station: Dictionary in state.stations:
			for cell: int in station.pads:
				taken[cell] = true
	var lamps := 0
	for cell in range(map.tiles.size()):
		if map.tiles[cell] != 1 or taken.has(cell) or room_cells.has(cell):
			continue
		var p := map.coordinates(cell)
		var across := map.floor_at(p + Vector2i.LEFT) and map.floor_at(p + Vector2i.RIGHT) \
			and not map.floor_at(p + Vector2i.UP) and not map.floor_at(p + Vector2i.DOWN)
		var along := map.floor_at(p + Vector2i.UP) and map.floor_at(p + Vector2i.DOWN) \
			and not map.floor_at(p + Vector2i.LEFT) and not map.floor_at(p + Vector2i.RIGHT)
		if not (across or along) or (state != null and cell == state.door_cell):
			continue
		# Passage runs horizontally: frame jambs belong on the top and bottom walls.
		var turn := 1 if across else 0
		var entrance := false
		for step in Maze.DIRECTIONS:
			entrance = entrance or room_cells.has(map.index(p + step))
		if entrance:
			props.append({"cell": cell, "col": FRAME_COL, "row": SHARED_ROW, "turn": turn, "scale": 1.0})
			props.append({"cell": cell, "col": THRESHOLD_COL, "row": SHARED_ROW, "turn": turn, "scale": 1.0})
			continue
		if (p.x + p.y) % 3 == 0:
			props.append({"cell": cell, "col": RIB_COL, "row": SHARED_ROW, "turn": 0 if across else 1, "scale": 1.0})
		lamps += 1
		if lamps % LAMP_SPACING == 0:
			var side := Vector2(0, -20) if across else Vector2(-20, 0)
			indicators.append({"point": map.center(cell) + side, "color": AMBER, "phase": float(cell % 23) / 23.0})
