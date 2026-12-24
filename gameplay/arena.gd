extends RefCounted

const SIZE := Vector2(800, 480)
const RADIUS := 9.0
const WALK := 125.0
const SPRINT := 220.0
const WALLS: Array[Rect2] = [
	Rect2(290, 70, 28, 230),
	Rect2(480, 180, 28, 230),
	Rect2(580, 100, 130, 26),
]

static func spawn(slot: int) -> Vector2:
	return Vector2(58 + (slot % 2) * 46, 65 + floori(slot / 2.0) * 78)

static func valid_position(position: Vector2) -> bool:
	if not position.is_finite() or not Rect2(Vector2.ONE * RADIUS, SIZE - Vector2.ONE * RADIUS * 2).has_point(position):
		return false
	for wall in WALLS:
		if wall.grow(RADIUS).has_point(position):
			return false
	return true

static func move(position: Vector2, direction: Vector2, sprint: bool, delta: float) -> Vector2:
	var offset := direction.limit_length() * (SPRINT if sprint else WALK) * delta
	var limit := SIZE - Vector2.ONE * (RADIUS + 0.01)
	var candidate := Vector2(clampf(position.x + offset.x, RADIUS, limit.x), position.y)
	if valid_position(candidate):
		position = candidate
	candidate = Vector2(position.x, clampf(position.y + offset.y, RADIUS, limit.y))
	if valid_position(candidate):
		position = candidate
	return position
