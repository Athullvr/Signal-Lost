extends RefCounted

const Maze = preload("res://gameplay/maze.gd")
var maze: Maze
var field := PackedInt32Array()
var origin := -1
var goal := -1
var builds := 0
var path := PackedInt32Array()
var _next := 0

func _init(map: Maze) -> void:
	maze = map

func cell(point: Vector2) -> int:
	return maze.index(Vector2i((point / Maze.CELL_SIZE).floor()))

func invalidate() -> void:
	origin = -1
	field.clear()
	clear_route()

func clear_route() -> void:
	goal = -1
	path.clear()
	_next = 0

func refresh(point: Vector2) -> void:
	var current := cell(point)
	if current != origin:
		origin = current
		field = maze.distances(origin)
		builds += 1

func route(destination: int) -> bool:
	if destination < 0 or destination >= field.size() or field[destination] < 0:
		clear_route()
		return false
	if goal == destination:
		return true
	clear_route()
	goal = destination
	var cursor := destination
	while field[cursor] > 0:
		path.append(cursor)
		for step in Maze.DIRECTIONS:
			var next := maze.coordinates(cursor) + step
			if maze.floor_at(next) and field[maze.index(next)] == field[cursor] - 1:
				cursor = maze.index(next)
				break
	path.append(origin)
	path.reverse()
	return true

func move(point: Vector2, speed: float, delta: float, endpoint: Vector2, waypoint_radius := 0.1) -> Vector2:
	if goal < 0:
		return point
	while _next < path.size() and point.distance_squared_to(maze.center(path[_next])) < waypoint_radius * waypoint_radius:
		_next += 1
	var waypoint := maze.center(path[_next]) if _next < path.size() else endpoint
	var offset := waypoint - point
	return maze.move_at_speed(point, offset.normalized(), minf(speed, offset.length() / delta), delta)

# Grid DDA with a supercover check at corner crossings.
func visible(from: Vector2, to: Vector2) -> bool:
	var start := from / Maze.CELL_SIZE
	var end := to / Maze.CELL_SIZE
	var ray := end - start
	var at := Vector2i(start.floor())
	var target := Vector2i(end.floor())
	var step := Vector2i(signf(ray.x), signf(ray.y))
	var stride := Vector2(absf(1.0 / ray.x) if step.x else INF, absf(1.0 / ray.y) if step.y else INF)
	var crossing := Vector2(
		(float(at.x + int(step.x > 0)) - start.x) / ray.x if step.x else INF,
		(float(at.y + int(step.y > 0)) - start.y) / ray.y if step.y else INF)
	while at != target:
		if at.x == target.x:
			crossing.x = INF
		if at.y == target.y:
			crossing.y = INF
		if absf(crossing.x - crossing.y) < 0.00001:
			if not maze.floor_at(at + Vector2i(step.x, 0)) or not maze.floor_at(at + Vector2i(0, step.y)):
				return false
			at += step
			crossing += stride
		elif crossing.x < crossing.y:
			at.x += step.x
			crossing.x += stride.x
		else:
			at.y += step.y
			crossing.y += stride.y
		if not maze.floor_at(at):
			return false
	return maze.floor_at(at)
