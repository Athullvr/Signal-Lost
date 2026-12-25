extends RefCounted

# Stable values carried by the existing integer "theme" wire field.
enum Id { FACILITY = 0, BUNKER = 1, WOODS = 2 }
enum RoomShape { RECTANGLE, CLEARING }
const DEFAULT := Id.FACILITY

class Profile extends RefCounted:
	var id: int
	var title: String
	var description: String
	var released: bool
	var sizes: Array[Vector2i]
	var loops: Array[int]
	var rooms: Array[int]
	var room_min: Vector2i
	var room_variants: Vector2i
	var shape: RoomShape

	func _init(key: int, name: String, summary: String, live: bool, dimensions: Array[Vector2i],
			links: Array[int], chambers: Array[int], minimum: Vector2i, variants: Vector2i,
			outline: RoomShape) -> void:
		id = key
		title = name
		description = summary
		released = live
		sizes = dimensions
		loops = links
		rooms = chambers
		room_min = minimum
		room_variants = variants
		shape = outline

	func settings(players: int) -> Dictionary:
		if players < 1 or players > 10:
			return {}
		var band := 0 if players <= 5 else (1 if players <= 7 else 2)
		return {"players": players, "theme": id, "width": sizes[band].x, "height": sizes[band].y,
			"loops": loops[band], "rooms": rooms[band], "objectives": 3 + band}

static func profile(id: int) -> Profile:
	match id:
		Id.FACILITY:
			return Profile.new(id, "The Containment Facility", "Abandoned research laboratories and service corridors.", true,
				[Vector2i(23, 17), Vector2i(27, 21), Vector2i(31, 25)], [9, 14, 20], [4, 5, 6],
				Vector2i(3, 3), Vector2i(5, 4), RoomShape.RECTANGLE)
		Id.BUNKER:
			return Profile.new(id, "The Forgotten Bunker", "Reinforced service corridors and abandoned military chambers.", false,
				[Vector2i(27, 19), Vector2i(31, 23), Vector2i(35, 27)], [10, 16, 22], [4, 5, 6],
				Vector2i(6, 4), Vector2i(4, 4), RoomShape.RECTANGLE)
		Id.WOODS:
			return Profile.new(id, "The Hollow Woods", "Winding trails, irregular clearings and abandoned research outposts.", false,
				[Vector2i(27, 21), Vector2i(31, 23), Vector2i(35, 27)], [16, 22, 29], [4, 5, 6],
				Vector2i(5, 5), Vector2i(5, 4), RoomShape.CLEARING)
	return null

static func allows(id: int, preview := false) -> bool:
	if id == DEFAULT:
		return true
	var candidate := profile(id)
	return candidate != null and (candidate.released or preview)
