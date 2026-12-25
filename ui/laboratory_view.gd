extends Node2D

const Presentation = preload("res://ui/environment_presentation.gd")
const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const LabLandmarks = preload("res://ui/lab_landmarks.gd")
const Sectors = preload("res://ui/lab_sectors.gd")
const BunkerSectors = preload("res://ui/bunker_sectors.gd")
const WoodsSectors = preload("res://ui/woods_sectors.gd")
const WoodsCanopy = preload("res://ui/woods_canopy.gd")

const TILE := 48
const GUTTER := 4
const PITCH := 56
const COSMETIC_SALT := 0x51a70b

class OverlayLayer extends Node2D:
	var owner_view: Node2D
	var draw_markers := false
	func _draw() -> void:
		if owner_view != null:
			if draw_markers:
				owner_view._draw_markers(self)
			else:
				owner_view._draw_details(self)

var _map: Maze
var _environment := Maze.Environments.DEFAULT
var _profile := Presentation.profile(Maze.Environments.DEFAULT)
var _revision := -1
var _signal_round: SignalRound
var _atlas: Texture2D
var _sector_atlas: Texture2D
var sectors: Sectors
var _tint_mesh: ArrayMesh
var _tileset: TileSet
var _floor_layer: TileMapLayer
var _detail_layer: OverlayLayer
var _wall_layer: TileMapLayer
var _canopy: WoodsCanopy
var _marker_layer: OverlayLayer
var _landmarks: LabLandmarks
var _decals: Array[Dictionary] = []
var _props: Array[Dictionary] = []
var _ao_edges: Array[Dictionary] = []
var _pipes: Array[Dictionary] = []
var _has_art := false
var _last_door_value := -1

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_floor_layer = TileMapLayer.new()
	_floor_layer.collision_enabled = false
	_floor_layer.navigation_enabled = false
	_floor_layer.z_index = 1
	add_child(_floor_layer)
	_detail_layer = OverlayLayer.new()
	_detail_layer.owner_view = self
	_detail_layer.z_index = 2
	add_child(_detail_layer)
	_wall_layer = TileMapLayer.new()
	_wall_layer.collision_enabled = false
	_wall_layer.navigation_enabled = false
	_wall_layer.z_index = 3
	add_child(_wall_layer)
	_canopy = WoodsCanopy.new()
	_canopy.z_index = 3
	add_child(_canopy)
	_marker_layer = OverlayLayer.new()
	_marker_layer.owner_view = self
	_marker_layer.draw_markers = true
	_marker_layer.z_index = 4
	add_child(_marker_layer)
	_landmarks = LabLandmarks.new()
	_landmarks.z_index = 4
	add_child(_landmarks)
	_apply_profile()
	if _map != null and _has_art:
		_rebuild_full_layers()
		_landmarks.update_state(_map, _signal_round)
		_detail_layer.queue_redraw()
		_marker_layer.queue_redraw()
		queue_redraw()

func apply_lighting(world: ShaderMaterial, markers: ShaderMaterial) -> void:
	if _floor_layer != null:
		_floor_layer.material = world
		_detail_layer.material = world
		_wall_layer.material = world
		_canopy.material = world
		_marker_layer.material = markers
		if _landmarks != null:
			_landmarks.apply_material(markers)

func _apply_profile() -> void:
	if _floor_layer == null:
		return
	_atlas = _load_texture(_profile.atlas)
	_sector_atlas = _load_texture(_profile.region_atlas)
	_has_art = _atlas != null
	_floor_layer.clear()
	_wall_layer.clear()
	_clear_canopy()
	_decals.clear()
	_props.clear()
	_ao_edges.clear()
	_pipes.clear()
	_tint_mesh = null
	sectors = null
	_detail_layer.visible = _has_art
	_marker_layer.visible = true
	_landmarks.set_sheet(_profile.landmarks)
	if _has_art:
		_build_tileset()
		_floor_layer.tile_set = _tileset
		_wall_layer.tile_set = _tileset
	else:
		_landmarks.update_state(null, null)
		_tileset = null
		_floor_layer.tile_set = null
		_wall_layer.tile_set = null

func _clear_canopy() -> void:
	_canopy.placements.clear()
	_canopy.visible = false
	_canopy.queue_redraw()

func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return load(path) as Texture2D

func _build_tileset() -> void:
	_tileset = TileSet.new()
	_tileset.tile_size = Vector2i(TILE, TILE)
	var source := TileSetAtlasSource.new()
	source.texture = _atlas
	source.margins = Vector2i(GUTTER, GUTTER)
	source.separation = Vector2i(GUTTER * 2, GUTTER * 2)
	source.texture_region_size = Vector2i(TILE, TILE)
	for col in range(8):
		source.create_tile(Vector2i(col, 0))
		source.create_tile(Vector2i(col, 1))
		source.create_tile(Vector2i(col, 2))
	for col in range(4):
		source.create_tile(Vector2i(col, 3))
	if _profile.effects == &"woods":
		for col in range(2):
			source.create_tile(Vector2i(col, 6)) # cabin planks
	_tileset.add_source(source, 0)

func show_map(map: Maze, revision := 0, signal_round: SignalRound = null) -> void:
	var door_val := signal_round.door_value if signal_round != null else -1
	var map_changed := (_map != map)
	var new_environment: int = map.config.theme if map != null else Maze.Environments.DEFAULT
	var old_environment := _environment
	_environment = new_environment
	var rev_changed := (_revision != revision or _last_door_value != door_val)
	if not map_changed and not rev_changed and _signal_round == signal_round:
		return
	_map = map
	_revision = revision
	_signal_round = signal_round
	_last_door_value = door_val
	if old_environment != new_environment:
		_profile = Presentation.profile(new_environment)
		_apply_profile()
	if not _has_art:
		if _marker_layer != null:
			_marker_layer.queue_redraw()
		queue_redraw()
		return
	if _map == null:
		_floor_layer.clear()
		_wall_layer.clear()
		_decals.clear()
		_props.clear()
		_ao_edges.clear()
		_pipes.clear()
		sectors = null
		_clear_canopy()
		if _landmarks != null:
			_landmarks.update_state(null, null)
		_detail_layer.queue_redraw()
		_marker_layer.queue_redraw()
		queue_redraw()
		return
	if map_changed:
		_rebuild_full_layers()
	elif rev_changed and _signal_round != null and _signal_round.door_cell >= 0:
		_refresh_door_region(_signal_round.door_cell)
	if _landmarks != null:
		_landmarks.update_state(_map, _signal_round)
	_detail_layer.queue_redraw()
	_marker_layer.queue_redraw()
	queue_redraw()

func refresh_markers() -> void:
	if _has_art and _landmarks != null:
		_landmarks.update_state(_map, _signal_round)
	if _marker_layer != null:
		_marker_layer.queue_redraw()
	else:
		queue_redraw()

func _cell_hash(cell: int, salt: int) -> int:
	var h := ((_map.seed ^ salt) * 1664525 + cell * 1013904223) & 0xffffffff
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff
	return (h ^ (h >> 16)) & 0xffffffff

func _is_reserved(cell: int) -> bool:
	if cell == _map.exit_cell or _map.spawns.has(cell) or _map.objectives.has(cell):
		return true
	if _signal_round != null:
		if cell == _signal_round.door_cell or _signal_round.door_endpoints.has(cell):
			return true
		for st: Dictionary in _signal_round.stations:
			if st.pads.has(cell):
				return true
	return false

func _floor_atlas_coord(cell: int) -> Vector2i:
	if cell == _map.exit_cell:
		return Vector2i(7, 0)
	if _signal_round != null and _signal_round.door_endpoints.has(cell):
		return Vector2i(7, 0)
	var p := _map.coordinates(cell)
	var deg := _map.degree(cell)
	var h := _cell_hash(cell, COSMETIC_SALT)
	if sectors is WoodsSectors:
		var surface: StringName = (sectors as WoodsSectors).surface(_map, cell)
		if surface == WoodsSectors.TIMBER:
			return Vector2i(h % 2, 6)
		if surface == WoodsSectors.GRAVEL:
			return Vector2i(4 + h % 2, 0)
		return Vector2i(6, 0) if h % 29 == 0 else Vector2i(h % 4, 0)
	if deg >= 4:
		var roll := h % 10
		if roll < 2:
			return Vector2i(4 + (h % 2), 0)
		return Vector2i(h % 4, 0)
	if (h % 13) == 0:
		return Vector2i(6, 0)
	if (h % 7) == 0 and (p.x + p.y) % 2 == 0:
		return Vector2i(4 + (h % 2), 0)
	return Vector2i(h % 4, 0)

func _wall_mask(cell: int) -> int:
	var p := _map.coordinates(cell)
	var mask := 0
	if _map.floor_at(p + Vector2i.UP):
		mask |= 1
	if _map.floor_at(p + Vector2i.RIGHT):
		mask |= 2
	if _map.floor_at(p + Vector2i.DOWN):
		mask |= 4
	if _map.floor_at(p + Vector2i.LEFT):
		mask |= 8
	return mask

func _wall_atlas_coord(cell: int) -> Vector2i:
	if _signal_round != null and cell == _signal_round.door_cell:
		return Vector2i(3 if _signal_round.door_value == 1 else 2, 3)
	var mask := _wall_mask(cell)
	return Vector2i(mask % 8, 1 + (mask >> 3))

func _rebuild_full_layers() -> void:
	_floor_layer.clear()
	_wall_layer.clear()
	_decals.clear()
	_props.clear()
	_pipes.clear()
	sectors = null
	if _profile.effects == &"facility":
		sectors = Sectors.build(_map, _signal_round)
	elif _profile.effects == &"bunker":
		sectors = BunkerSectors.build_bunker(_map, _signal_round)
	elif _profile.effects == &"woods":
		sectors = WoodsSectors.build_woods(_map, _signal_round)
	if sectors != null:
		_rebuild_tints()
	for y in range(_map.height):
		for x in range(_map.width):
			var p := Vector2i(x, y)
			var cell := _map.index(p)
			if _map.tiles[cell] == 1:
				_floor_layer.set_cell(p, 0, _floor_atlas_coord(cell))
				_wall_layer.erase_cell(p)
				_maybe_add_detail(cell, p)
			elif _signal_round != null and cell == _signal_round.door_cell:
				_floor_layer.set_cell(p, 0, Vector2i(7, 0))
				_wall_layer.set_cell(p, 0, _wall_atlas_coord(cell))
			else:
				if _profile.effects == &"woods":
					# Soil shows through the ragged undergrowth edge.
					_floor_layer.set_cell(p, 0, Vector2i(cell % 4, 0))
				else:
					_floor_layer.erase_cell(p)
				_wall_layer.set_cell(p, 0, _wall_atlas_coord(cell))
	if _profile.effects == &"woods":
		_canopy.visible = true
		_canopy.show_forest(_map, _signal_round.door_cell if _signal_round != null else -1,
			sectors as WoodsSectors, _load_texture(_profile.canopy_atlas))
	_rebuild_ao_edges()

func _refresh_door_region(door_cell: int) -> void:
	var dp := _map.coordinates(door_cell)
	var touched: Array[Vector2i] = [dp, dp + Vector2i.UP, dp + Vector2i.RIGHT, dp + Vector2i.DOWN, dp + Vector2i.LEFT]
	for p: Vector2i in touched:
		if p.x < 0 or p.y < 0 or p.x >= _map.width or p.y >= _map.height:
			continue
		var cell := _map.index(p)
		if cell == door_cell:
			_floor_layer.set_cell(p, 0, Vector2i(7, 0))
			_wall_layer.set_cell(p, 0, _wall_atlas_coord(cell))
		elif _map.tiles[cell] == 1:
			_floor_layer.set_cell(p, 0, _floor_atlas_coord(cell))
			_wall_layer.erase_cell(p)
		else:
			_wall_layer.set_cell(p, 0, _wall_atlas_coord(cell))
	_rebuild_ao_edges()

func _rebuild_ao_edges() -> void:
	_ao_edges.clear()
	if _profile.effects == &"woods":
		return # straight shadow bands would redraw the grid
	for y in range(_map.height):
		for x in range(_map.width):
			var p := Vector2i(x, y)
			if _map.tiles[_map.index(p)] != 1:
				continue
			var pos := Vector2(p) * TILE
			if not _map.floor_at(p + Vector2i.UP):
				_ao_edges.append({"pos": pos, "col": 4})
			if not _map.floor_at(p + Vector2i.RIGHT):
				_ao_edges.append({"pos": pos, "col": 5})
			if not _map.floor_at(p + Vector2i.DOWN):
				_ao_edges.append({"pos": pos, "col": 6})
			if not _map.floor_at(p + Vector2i.LEFT):
				_ao_edges.append({"pos": pos, "col": 7})

func _maybe_add_detail(cell: int, p: Vector2i) -> void:
	if _is_reserved(cell) or (sectors != null and sectors.room_cells.has(cell)):
		return
	if sectors is WoodsSectors:
		# Litter drifts off the cell grid so paths do not read as a checkerboard.
		var drift := _cell_hash(cell, COSMETIC_SALT + 41)
		if drift % 3 != 0:
			_decals.append({"pos": Vector2(p) * TILE + Vector2(int(drift >> 4) % 17 - 8, int(drift >> 9) % 17 - 8),
				"col": int(drift >> 14) % 6})
		return
	var pos := Vector2(p) * TILE
	var h := _cell_hash(cell, COSMETIC_SALT + 97)
	var deg := _map.degree(cell)
	if deg >= 3 and not _map.floor_at(p + Vector2i.UP) and (h % 5) == 0:
		_props.append({"pos": pos, "col": h % 6})
		return
	if (h % 5) == 0:
		_decals.append({"pos": pos, "col": (h >> 4) % 6})
	elif deg == 2 and (h % 7) == 0:
		if _map.floor_at(p + Vector2i.LEFT) and _map.floor_at(p + Vector2i.RIGHT):
			_pipes.append({"pos": pos + Vector2(0, -14), "col": 0})
		elif _map.floor_at(p + Vector2i.UP) and _map.floor_at(p + Vector2i.DOWN):
			_pipes.append({"pos": pos + Vector2(-14, 0), "col": 1})

func _region_rect(col: int, row: int) -> Rect2:
	return Rect2(col * PITCH + GUTTER, row * PITCH + GUTTER, TILE, TILE)

func _draw() -> void:
	if _map == null:
		return
	var map_px := Vector2(_map.width, _map.height) * Vector2.ONE * Maze.CELL_SIZE
	draw_rect(Rect2(Vector2(-2048, -2048), map_px + Vector2(4096, 4096)), _profile.void_color)
	if not _has_art:
		var palette: Dictionary = _profile.palette()
		var unit := Vector2.ONE * Maze.CELL_SIZE
		draw_rect(Rect2(Vector2.ZERO, map_px), palette.wall)
		for cell in range(_map.tiles.size()):
			if _map.tiles[cell] == 1:
				var tile := Rect2(Vector2(_map.coordinates(cell)) * unit, unit)
				draw_rect(tile, palette.floor)
				draw_rect(tile, palette.seam, false, 1.0)
		if _marker_layer == null:
			_draw_markers(self)

func _draw_details(canvas: CanvasItem) -> void:
	if _map == null or not _has_art:
		return
	var unit := Vector2.ONE * Maze.CELL_SIZE
	if _tint_mesh != null:
		canvas.draw_mesh(_tint_mesh, null)
	for ao: Dictionary in _ao_edges:
		canvas.draw_texture_rect_region(_atlas, Rect2(ao.pos, unit), _region_rect(ao.col, 3))
	for d: Dictionary in _decals:
		canvas.draw_texture_rect_region(_atlas, Rect2(d.pos, unit), _region_rect(d.col, 4))
	for pipe: Dictionary in _pipes:
		canvas.draw_texture_rect_region(_atlas, Rect2(pipe.pos, unit), _region_rect(pipe.col, 3))
	for prop: Dictionary in _props:
		canvas.draw_texture_rect_region(_atlas, Rect2(prop.pos, unit), _region_rect(prop.col, 5))
	_draw_sectors(canvas)
	if sectors is WoodsSectors:
		# Warm spill around cabin lanterns, readable without the flashlight.
		for light: Dictionary in sectors.indicators:
			if light.color == Color("#e3b268"):
				for ring in range(4):
					canvas.draw_circle(light.point, 22.0 + ring * 14.0, Color(0.95, 0.66, 0.30, 0.09))

# Corner colors average the floor cells meeting there, so tints feather into
# neighbouring sectors and corridors instead of ending on a tile edge.
func _rebuild_tints() -> void:
	_tint_mesh = null
	var vertices := PackedVector2Array()
	var vertex_colors := PackedColorArray()
	var corners := {}
	for y in range(_map.height):
		for x in range(_map.width):
			var p := Vector2i(x, y)
			if not _map.floor_at(p):
				continue
			var quad := PackedVector2Array()
			var colors := PackedColorArray()
			var visible_alpha := 0.0
			for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var corner := p + offset
				if not corners.has(corner):
					corners[corner] = _corner_tint(corner)
				quad.append(Vector2(corner) * TILE)
				colors.append(corners[corner])
				visible_alpha += corners[corner].a
			if visible_alpha > 0.0:
				for i: int in [0, 1, 2, 0, 2, 3]:
					vertices.append(quad[i])
					vertex_colors.append(colors[i])
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = vertex_colors
	_tint_mesh = ArrayMesh.new()
	_tint_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _corner_tint(corner: Vector2i) -> Color:
	var sum := Vector3.ZERO
	var alpha := 0.0
	var floors := 0
	for offset: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var p := corner + offset
		if not _map.floor_at(p):
			continue
		floors += 1
		var cell := _map.index(p)
		if sectors.room_cells.has(cell):
			var tint: Color = sectors.tints[sectors.room_cells[cell]]
			sum += Vector3(tint.r, tint.g, tint.b) * tint.a
			alpha += tint.a
	if alpha <= 0.0:
		return Color(0, 0, 0, 0)
	return Color(sum.x / alpha, sum.y / alpha, sum.z / alpha, alpha / floors)

func _draw_sectors(canvas: CanvasItem) -> void:
	if _sector_atlas == null or sectors == null:
		return
	for prop: Dictionary in sectors.props:
		var size: Vector2 = Vector2.ONE * Maze.CELL_SIZE * float(prop.scale)
		canvas.draw_set_transform(_map.center(prop.cell), int(prop.turn) * PI * 0.5)
		canvas.draw_texture_rect_region(_sector_atlas, Rect2(-size * 0.5, size),
			Rect2(Vector2(prop.col, prop.row) * TILE, Vector2.ONE * TILE))
	canvas.draw_set_transform(Vector2.ZERO)
	var font := ThemeDB.fallback_font
	for room: Dictionary in sectors.rooms:
		if room.label_cell < 0:
			continue
		var at := Vector2(_map.coordinates(room.label_cell)) * Maze.CELL_SIZE + Vector2(6, 42)
		canvas.draw_string(font, at, room.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(sectors.tints[room.sector].lightened(0.45), 0.8))

func _draw_markers(canvas: CanvasItem) -> void:
	if _map == null:
		return
	if _landmarks != null and _landmarks.has_art():
		return
	var palette: Dictionary = _profile.palette()
	var font := ThemeDB.fallback_font
	var unit := Vector2.ONE * Maze.CELL_SIZE
	if _signal_round != null:
		if _signal_round.door_cell >= 0 and not _has_art:
			var dpos := Vector2(_map.coordinates(_signal_round.door_cell)) * unit
			var drect := Rect2(dpos + Vector2(3, 3), unit - Vector2(6, 6))
			var is_open := _signal_round.door_value == 1
			var dcol: Color = palette.door_open if is_open else palette.door_closed
			canvas.draw_rect(drect, dcol, false, 2.0)
			canvas.draw_string(font, dpos + Vector2(0, 28), "OPEN" if is_open else "DOOR",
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
				canvas.draw_rect(box, col, filled, -1.0 if filled else 2.0)
				var label := "OK" if done else (("R%d" % (p_idx + 1)) if is_relay else ("T%d" % (sid + 1)))
				canvas.draw_string(font, box.position + Vector2(-2, 19), label,
					HORIZONTAL_ALIGNMENT_CENTER, 32, 11, Color("#0a1416") if filled else col)
	var unlocked := _signal_round == null or _signal_round.exit_unlocked
	var exit_col: Color = palette.exit if unlocked else palette.exit_locked
	var exit_marker := Rect2(_map.center(_map.exit_cell) - Vector2(15, 15), Vector2(30, 30))
	canvas.draw_rect(exit_marker, exit_col, false, 2.0)
	canvas.draw_string(font, exit_marker.position + Vector2(-2, 20), "EXIT" if unlocked else "LOCK",
		HORIZONTAL_ALIGNMENT_CENTER, 34, 11, exit_col)
