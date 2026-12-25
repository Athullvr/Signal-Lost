extends RefCounted

# Cosmetic room identities. Reads the map and never writes to it: a private RNG
# keeps generation, digests and collision untouched.

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")

enum Sector { RESEARCH, CONTAINMENT, ELECTRICAL, MEDICAL, STORAGE }

const SALT := 0x5ec70a
const NAMES: Array[String] = ["RESEARCH", "CONTAINMENT", "ELECTRICAL", "MEDICAL", "STORAGE"]
const CODES: Array[String] = ["R", "C", "E", "M", "S"]
const TINTS: Array[Color] = [
	Color(0.25, 0.48, 0.68, 0.17), Color(0.26, 0.62, 0.40, 0.17), Color(0.68, 0.46, 0.18, 0.17),
	Color(0.62, 0.72, 0.70, 0.14), Color(0.52, 0.34, 0.22, 0.18),
]
# Shared-row column used as each sector's central floor marking.
const CENTERPIECE: Array[int] = [3, 0, 4, 2, 5]
const MAX_WALL_PROPS := 7
# Overlapping rooms merge; larger areas are split so identities stay local.
const MAX_ROOM_CELLS := 36
const MAX_FLOOR_DETAILS := 5

var rooms: Array[Dictionary] = [] # {sector, cells: PackedInt32Array, label_cell, center_cell}
var props: Array[Dictionary] = [] # {cell, col, row, turn, scale}
var vents: Array[Vector2] = []
var sparks: Array[Vector2] = []
var indicators: Array[Dictionary] = [] # {point, color, phase}
var mist: Array[Vector2] = [] # outdoor ground mist sources
var room_cells := {}
# Identity tables; other environments' layouts replace them.
var names: Array = NAMES
var codes: Array = CODES
var tints: Array = TINTS
var centerpiece: Array = CENTERPIECE

# The door cell is treated as wall so the layout is identical in both door states.
static func build(map: Maze, state: SignalRound = null) -> RefCounted:
	var layout := new()
	if map != null:
		layout._build(map, state)
	return layout

func _build(map: Maze, state: SignalRound) -> void:
	var random := Maze.SeedRandom.new((map.seed ^ SALT) & 0xffffffff)
	var door := state.door_cell if state != null else -1
	var reserved := {map.exit_cell: true}
	for group: PackedInt32Array in [map.spawns, map.objectives]:
		for cell in group:
			reserved[cell] = true
	if state != null:
		for cell in state.door_endpoints:
			reserved[cell] = true
		for station: Dictionary in state.stations:
			for cell: int in station.pads:
				reserved[cell] = true

	var open := {}
	for y in range(1, map.height - 3):
		for x in range(1, map.width - 3):
			var block := PackedInt32Array()
			for dy in range(3):
				for dx in range(3):
					var cell := map.index(Vector2i(x + dx, y + dy))
					if map.tiles[cell] == 1 and cell != door:
						block.append(cell)
			if block.size() == 9:
				for cell in block:
					open[cell] = true

	var order: Array[int] = [0, 1, 2, 3, 4]
	for i in range(order.size() - 1, 0, -1):
		var j := random.below(i + 1)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap

	var starts := open.keys()
	starts.sort()
	for start: int in starts:
		if room_cells.has(start):
			continue
		var area := PackedInt32Array([start])
		room_cells[start] = 0
		var cursor := 0
		while cursor < area.size():
			var point := map.coordinates(area[cursor])
			cursor += 1
			for step in Maze.DIRECTIONS:
				var next := map.index(point + step)
				if open.has(next) and not room_cells.has(next):
					room_cells[next] = 0
					area.append(next)
		for cells: PackedInt32Array in _split(map, area):
			var sector := order[rooms.size() % order.size()]
			for cell in cells:
				room_cells[cell] = sector
			_furnish(map, random, sector, cells, reserved, door)

# Nearest-anchor partition with farthest-point anchors; deterministic.
func _split(map: Maze, area: PackedInt32Array) -> Array[PackedInt32Array]:
	var anchors: Array[Vector2] = [Vector2(map.coordinates(area[0]))]
	while anchors.size() < ceili(float(area.size()) / MAX_ROOM_CELLS):
		var far := anchors[0]
		var score := -1.0
		for cell in area:
			var point := Vector2(map.coordinates(cell))
			var nearest := INF
			for anchor in anchors:
				nearest = minf(nearest, point.distance_squared_to(anchor))
			if nearest > score:
				score = nearest
				far = point
		anchors.append(far)
	var parts: Array[PackedInt32Array] = []
	parts.resize(anchors.size())
	for cell in area:
		var point := Vector2(map.coordinates(cell))
		var best := 0
		for i in range(1, anchors.size()):
			if point.distance_squared_to(anchors[i]) < point.distance_squared_to(anchors[best]):
				best = i
		parts[best].append(cell)
	return parts

func _furnish(map: Maze, random: Maze.SeedRandom, sector: int, cells: PackedInt32Array,
		reserved: Dictionary, door: int) -> void:
	var walls: Array[Dictionary] = []
	var interior := PackedInt32Array()
	var sum := Vector2.ZERO
	for cell in cells:
		var point := map.coordinates(cell)
		sum += Vector2(point)
		if reserved.has(cell):
			continue
		var turn := -1
		var beside_door := false
		# Order gives north walls priority; turn is the rotation from "wall at top".
		for pair: Array in [[Vector2i.UP, 0], [Vector2i.LEFT, 3], [Vector2i.RIGHT, 1], [Vector2i.DOWN, 2]]:
			var next := map.index(point + pair[0])
			beside_door = beside_door or next == door
			if turn < 0 and map.tiles[next] != 1:
				turn = pair[1]
		if beside_door:
			continue
		if turn >= 0:
			walls.append({"cell": cell, "turn": turn})
		else:
			interior.append(cell)

	var center := sum / float(cells.size())
	var center_cell := -1
	var best := INF
	for cell in interior:
		var distance := Vector2(map.coordinates(cell)).distance_squared_to(center)
		if distance < best:
			best = distance
			center_cell = cell
	rooms.append({"sector": sector, "cells": cells, "center_cell": center_cell,
		"label": "%s-%02d %s" % [codes[sector], rooms.size() + 1, names[sector]], "label_cell": -1})

	var placed: Array[Vector2i] = []
	var column := random.below(4)
	var wanted := mini(MAX_WALL_PROPS, maxi(2, cells.size() / 4))
	while not walls.is_empty() and placed.size() < wanted:
		var pick: Dictionary = walls.pop_at(random.below(walls.size()))
		var point := map.coordinates(pick.cell)
		var crowded := false
		for other in placed:
			crowded = crowded or point.distance_squared_to(other) < 4
		if crowded:
			continue
		placed.append(point)
		var col := column % 4
		column += 1
		props.append({"cell": pick.cell, "col": col, "row": sector, "turn": pick.turn, "scale": 1.0})
		_add_emitters(map, sector, col, pick.cell, pick.turn)

	if center_cell >= 0:
		props.append({"cell": center_cell, "col": centerpiece[sector], "row": 5, "turn": 0, "scale": 1.8})
		interior.remove_at(interior.find(center_cell))
	var details := mini(MAX_FLOOR_DETAILS, maxi(1, cells.size() / 6))
	for i in range(details):
		if interior.is_empty():
			break
		var at := random.below(interior.size())
		props.append({"cell": interior[at], "col": 4 + i % 2, "row": sector, "turn": random.below(4), "scale": 1.0})
		interior.remove_at(at)
	_place_label(map, cells)

# A sign needs three clear room cells in a row; rooms without space stay unsigned.
func _place_label(map: Maze, cells: PackedInt32Array) -> void:
	var used := {}
	for prop: Dictionary in props:
		used[prop.cell] = true
		if prop.scale > 1.0:
			for step in Maze.DIRECTIONS:
				used[map.index(map.coordinates(prop.cell) + step)] = true
	for cell in cells:
		if cells.has(cell + 1) and cells.has(cell + 2) and not used.has(cell) \
				and not used.has(cell + 1) and not used.has(cell + 2):
			rooms.back().label_cell = cell
			return

func _add_emitters(map: Maze, sector: int, col: int, cell: int, turn: int) -> void:
	var center := map.center(cell)
	var near_wall := center + Vector2(0, -12).rotated(turn * PI * 0.5)
	var phase := float(cell % 17) / 17.0
	if sector == Sector.ELECTRICAL and col == 1:
		sparks.append(near_wall)
		indicators.append({"point": near_wall + Vector2(12, 0).rotated(turn * PI * 0.5), "color": Color("#e0954a"), "phase": phase})
	elif sector == Sector.ELECTRICAL and col != 3:
		indicators.append({"point": near_wall, "color": Color("#d86a52"), "phase": phase})
	elif sector == Sector.CONTAINMENT and col == 1:
		vents.append(center + Vector2(0, -4).rotated(turn * PI * 0.5))
	elif sector == Sector.CONTAINMENT and col == 0:
		indicators.append({"point": near_wall, "color": Color("#7fd6a0"), "phase": phase})
	elif sector == Sector.MEDICAL and col == 1:
		indicators.append({"point": near_wall, "color": Color("#8fe0b0"), "phase": phase})
	elif sector == Sector.RESEARCH and col == 2:
		sparks.append(near_wall)
