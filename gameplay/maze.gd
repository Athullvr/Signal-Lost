extends RefCounted

const Environments = preload("res://gameplay/environment_registry.gd")
const Arena = preload("res://gameplay/arena.gd")
const VERSION := 2
const CELL_SIZE := 48
const ATTEMPTS := 6
const MAX_SEED := 0xffffffff
const SPAWN_SPACING := 4
const HUNTER_SPACING := 5
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

class SeedRandom:
	var state: int

	func _init(seed: int) -> void:
		state = seed

	func below(bound: int) -> int:
		const RANGE := 0x100000000
		var ceiling := RANGE - RANGE % bound
		while true:
			state = (1664525 * state + 1013904223) & 0xffffffff
			if state < ceiling:
				return state % bound
		return 0

var config: Dictionary
var seed: int
var attempt: int
var width: int
var height: int
var tiles: PackedByteArray
var spawns := PackedInt32Array()
var objectives := PackedInt32Array()
var hunters := PackedInt32Array()
var hiding := PackedInt32Array()
var exit_cell := -1

static func defaults(players: int, environment := Environments.DEFAULT) -> Dictionary:
	var profile := Environments.profile(environment)
	return profile.settings(players) if profile != null else {}

static func valid_config(settings: Dictionary) -> bool:
	if settings.size() != 7:
		return false
	for key in ["players", "theme", "width", "height", "loops", "rooms", "objectives"]:
		if not settings.get(key) is int:
			return false
	var w: int = settings.width
	var h: int = settings.height
	if settings.theme != Environments.DEFAULT:
		# Preview profiles use canonical presets. Legacy facility configurations retain
		# their original bounded flexibility.
		var expected := defaults(settings.players, settings.theme)
		return not expected.is_empty() and settings == expected
	return (settings.players >= 1 and settings.players <= 10
		and w >= 17 and w <= 39 and w % 2 == 1 and h >= 15 and h <= 31 and h % 2 == 1
		and settings.loops >= 2 and settings.loops <= 40
		and settings.rooms >= 2 and settings.rooms <= 9
		and settings.objectives >= 1 and settings.objectives <= 8)

static func generate(map_seed: int, version: int, settings: Dictionary) -> Variant:
	if version != VERSION or map_seed < 0 or map_seed > MAX_SEED or not valid_config(settings):
		return null
	var maze := new()
	maze.seed = map_seed
	maze.config = settings.duplicate()
	maze.width = settings.width
	maze.height = settings.height
	var random := SeedRandom.new(map_seed)
	var profile := Environments.profile(settings.theme)
	for retry in range(ATTEMPTS):
		maze.attempt = retry
		maze._carve(random, profile)
		maze._place(random)
		if maze.valid_layout():
			return maze
	return null

func _carve(random: SeedRandom, profile: Environments.Profile) -> void:
	tiles.resize(width * height)
	tiles.fill(0)
	var stack: Array[Vector2i] = [Vector2i.ONE]
	tiles[index(stack[0])] = 1
	while not stack.is_empty():
		var current: Vector2i = stack.back()
		var options: Array[Vector2i] = []
		for step in DIRECTIONS:
			var next := current + step * 2
			if _interior(next) and tiles[index(next)] == 0:
				options.append(step)
		if options.is_empty():
			stack.pop_back()
			continue
		var step := options[random.below(options.size())]
		tiles[index(current + step)] = 1
		tiles[index(current + step * 2)] = 1
		stack.append(current + step * 2)

	var closed := PackedInt32Array()
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var cell := index(Vector2i(x, y))
			if (x + y) % 2 == 1 and tiles[cell] == 0:
				closed.append(cell)
	for _loop in range(mini(config.loops, closed.size())):
		var edge := random.below(closed.size())
		tiles[closed[edge]] = 1
		closed.remove_at(edge)

	# Rooms expand existing odd-cell anchors, keeping every carved room connected.
	for _room in range(config.rooms):
		var room_width := profile.room_min.x + random.below(profile.room_variants.x)
		var room_height := profile.room_min.y + random.below(profile.room_variants.y)
		var left := 1 + random.below(width - room_width - 1)
		var top := 1 + random.below(height - room_height - 1)
		for y in range(top, top + room_height):
			for x in range(left, left + room_width):
				if profile.shape == Environments.RoomShape.CLEARING:
					# Integer elliptical mask. The shared backbone already passes
					# through odd-cell anchors inside each clearing.
					var dx := 2 * (x - left) - room_width + 1
					var dy := 2 * (y - top) - room_height + 1
					var width_sq := room_width * room_width
					var height_sq := room_height * room_height
					if dx * dx * height_sq + dy * dy * width_sq > width_sq * height_sq:
						continue
				tiles[index(Vector2i(x, y))] = 1

func _place(random: SeedRandom) -> void:
	spawns.clear()
	objectives.clear()
	hunters.clear()
	hiding.clear()
	exit_cell = -1
	var floors := PackedInt32Array()
	for cell in range(tiles.size()):
		if tiles[cell] == 1:
			floors.append(cell)

	spawns.append(floors[random.below(floors.size())])
	var nearest := distances(spawns[0])
	while spawns.size() < config.players:
		var next := _farthest(nearest, spawns, SPAWN_SPACING, spawns)
		if next < 0:
			return
		spawns.append(next)
		var field := distances(next)
		for cell in floors:
			nearest[cell] = mini(nearest[cell], field[cell])

	var occupied := spawns.duplicate()
	exit_cell = _farthest(nearest, spawns, SPAWN_SPACING, occupied)
	if exit_cell < 0:
		return
	occupied.append(exit_cell)
	for _candidate in range(2):
		var next := _farthest(nearest, spawns, HUNTER_SPACING, occupied)
		if next < 0:
			return
		hunters.append(next)
		occupied.append(next)

	# Spread landmarks out using distance from the nearest existing landmark.
	var landmark_distance := distances(exit_cell)
	for _objective in range(config.objectives):
		var next := _farthest(landmark_distance, spawns, 2, occupied)
		if next < 0:
			return
		objectives.append(next)
		occupied.append(next)
		var field := distances(next)
		for cell in floors:
			landmark_distance[cell] = mini(landmark_distance[cell], field[cell])

	for cell in floors:
		if degree(cell) == 1 and not occupied.has(cell):
			hiding.append(cell)
	# Include wall corners if cross-links and rooms consume most dead ends.
	for cell in floors:
		if hiding.size() >= 4:
			break
		if degree(cell) == 2 and not occupied.has(cell):
			var point := coordinates(cell)
			if floor_at(point + Vector2i.UP) != floor_at(point + Vector2i.DOWN):
				hiding.append(cell)

func _farthest(field: PackedInt32Array, avoid: PackedInt32Array, spacing: int, occupied: PackedInt32Array) -> int:
	var best := -1
	var score := -1
	for cell in range(field.size()):
		if field[cell] > score and not occupied.has(cell) and _separated(cell, avoid, spacing):
			best = cell
			score = field[cell]
	return best

func _separated(cell: int, others: PackedInt32Array, spacing: int) -> bool:
	var point := coordinates(cell)
	for other in others:
		if point.distance_squared_to(coordinates(other)) < spacing * spacing:
			return false
	return true

func distances(start: int, overlay := PackedByteArray()) -> PackedInt32Array:
	var grid := tiles if overlay.is_empty() else overlay
	var result := PackedInt32Array()
	result.resize(tiles.size())
	result.fill(-1)
	if grid.size() != tiles.size() or start < 0 or start >= grid.size() or grid[start] != 1:
		return result
	var pending := PackedInt32Array([start])
	result[start] = 0
	var cursor := 0
	while cursor < pending.size():
		var cell := pending[cursor]
		cursor += 1
		for step in DIRECTIONS:
			var point := coordinates(cell) + step
			if point.x < 0 or point.y < 0 or point.x >= width or point.y >= height:
				continue
			var next := index(point)
			if grid[next] == 1 and result[next] < 0:
				result[next] = result[cell] + 1
				pending.append(next)
	return result

# An overlay may contain isolated optional cells. Only the supplied routes are required.
func routes_connected(origins: PackedInt32Array, required: PackedInt32Array, overlay := PackedByteArray()) -> bool:
	if origins.is_empty():
		return false
	var field := distances(origins[0], overlay)
	for group in [origins, required]:
		for cell: int in group:
			if cell < 0 or cell >= field.size() or field[cell] < 0:
				return false
	return true

func valid_layout() -> bool:
	if spawns.size() != config.players or objectives.size() != config.objectives or hunters.size() != 2 or hiding.is_empty():
		return false
	var occupied := {}
	for group in [spawns, objectives, hunters, hiding, PackedInt32Array([exit_cell])]:
		for cell: int in group:
			if occupied.has(cell) or not valid_position(center(cell)):
				return false
			occupied[cell] = true
	var previous := PackedInt32Array()
	for cell in spawns:
		if not _separated(cell, previous, SPAWN_SPACING):
			return false
		previous.append(cell)
	for cell in hunters:
		if not _separated(cell, spawns, HUNTER_SPACING):
			return false
	var field := distances(spawns[0])
	var has_dead_end := false
	for cell in range(tiles.size()):
		if (tiles[cell] == 1) != (field[cell] >= 0):
			return false
		if not has_dead_end and tiles[cell] == 1:
			has_dead_end = degree(cell) == 1
	return has_dead_end

func floor_at(point: Vector2i) -> bool:
	return _interior(point) and tiles[index(point)] == 1

func _interior(point: Vector2i) -> bool:
	return point.x > 0 and point.y > 0 and point.x < width - 1 and point.y < height - 1

func index(point: Vector2i) -> int:
	return point.y * width + point.x

func coordinates(cell: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(cell % width, cell / width)

func center(cell: int) -> Vector2:
	return (Vector2(coordinates(cell)) + Vector2(0.5, 0.5)) * CELL_SIZE

func degree(cell: int) -> int:
	var result := 0
	for step in DIRECTIONS:
		result += int(floor_at(coordinates(cell) + step))
	return result

func valid_position(position: Vector2) -> bool:
	if not position.is_finite() or not Rect2(Vector2.ZERO, Vector2(width, height) * CELL_SIZE).has_point(position):
		return false
	var above := Vector2i(((position - Vector2.ONE * Arena.RADIUS) / CELL_SIZE).floor())
	var below := Vector2i(((position + Vector2.ONE * Arena.RADIUS) / CELL_SIZE).floor())
	for y in range(above.y, below.y + 1):
		for x in range(above.x, below.x + 1):
			if not floor_at(Vector2i(x, y)):
				return false
	return true

func move(position: Vector2, direction: Vector2, sprint: bool, delta: float) -> Vector2:
	return move_at_speed(position, direction, Arena.SPRINT if sprint else Arena.WALK, delta)

func move_at_speed(position: Vector2, direction: Vector2, speed: float, delta: float) -> Vector2:
	var offset := direction.limit_length() * speed * delta
	var candidate := Vector2(position.x + offset.x, position.y)
	if valid_position(candidate):
		position = candidate
	candidate = Vector2(position.x, position.y + offset.y)
	if valid_position(candidate):
		position = candidate
	return position

func digest() -> String:
	var bytes := "SLMAP".to_ascii_buffer()
	for value: int in [VERSION, seed, attempt, CELL_SIZE, config.theme, width, height,
			config.players, config.loops, config.rooms, config.objectives]:
		_append_u32(bytes, value)
	bytes.append_array(tiles)
	for group in [spawns, objectives, hunters, hiding, PackedInt32Array([exit_cell])]:
		_append_u32(bytes, group.size())
		for cell: int in group:
			_append_u32(bytes, cell)
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()

static func _append_u32(bytes: PackedByteArray, value: int) -> void:
	# Packed arrays passed to a method are shared references in GDScript.
	for shift in [0, 8, 16, 24]:
		bytes.append((value >> shift) & 0xff)
