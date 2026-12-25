extends Node

const Presentation = preload("res://ui/environment_presentation.gd")
const Maze = preload("res://gameplay/maze.gd")
const Sight = preload("res://gameplay/hunter_navigation.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const BEAM_RANGE := 220.0
const NEAR_RANGE := 72.0
const BEAM_EDGE := 0.838671 # cos(33 degrees)
const SHADER_PATH := "res://ui/shaders/lab_beam.gdshader"

var world_material: ShaderMaterial
var marker_material: ShaderMaterial
var _maze: Maze
var _profile := Presentation.profile(Maze.Environments.DEFAULT)
var _sight: Sight
var _revision := -1
var _grid: Image
var _texture: ImageTexture
var _viewer := Vector2.ZERO
var _heading := Vector2.RIGHT
var _has_viewer := false
var _lamp_on := false
var _blackout := 0.0
var _low_quality := false
var _band := -1
var _fixture_cells: Array[int] = []
var _fixture_key := Vector2i(-1, -1)
var _fixture_a := Vector2.ZERO
var _fixture_b := Vector2.ZERO
var _tint_a := Vector3.ZERO
var _tint_b := Vector3.ZERO

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	world_material = ShaderMaterial.new()
	world_material.shader = load(SHADER_PATH)
	marker_material = world_material.duplicate()
	marker_material.set_shader_parameter("markers", true)
	set_low_quality(OS.get_cmdline_user_args().has("--low-lighting"))

func set_low_quality(enabled: bool) -> void:
	_low_quality = enabled
	if world_material != null:
		world_material.set_shader_parameter("low_quality", enabled)

func set_map(map: Maze, revision: int, door_cell: int) -> void:
	if map == _maze and revision == _revision:
		return
	_has_viewer = false
	_fixture_key = Vector2i(-1, -1)
	if map != _maze:
		_maze = map
		if map != null:
			_profile = Presentation.profile(map.config.theme)
		_sight = Sight.new(map) if map != null else null
		_grid = null
		_texture = null
		_blackout = 0.0
		_fixture_cells.clear()
		if map != null and world_material != null:
			var profile := _profile
			world_material.set_shader_parameter("ambient_color", profile.ambient)
			world_material.set_shader_parameter("blackout_color", profile.emergency)
			world_material.set_shader_parameter("beam_color", profile.beam)
			world_material.set_shader_parameter("wall_fade", profile.wall_fade)
			_grid = Image.create_empty(map.width, map.height, false, Image.FORMAT_R8)
			for i in range(map.tiles.size()):
				var cell := map.coordinates(i)
				if map.floor_at(cell):
					_grid.set_pixelv(cell, Color.RED)
					if i % 3 == 0 and i != door_cell:
						_fixture_cells.append(i)
			_texture = ImageTexture.create_from_image(_grid)
	elif _texture != null and door_cell >= 0:
		var door := map.coordinates(door_cell)
		_grid.set_pixelv(door, Color.RED if map.floor_at(door) else Color.BLACK)
		_texture.update(_grid)
	_revision = revision
	if _texture != null:
		for material: ShaderMaterial in [world_material, marker_material]:
			material.set_shader_parameter("floor_grid", _texture)
			material.set_shader_parameter("grid_size", Vector2i(map.width, map.height))

func update_view(point: Vector2, facing: Vector2, state: SignalRound, id: int,
		active: bool, now: int, delta: float, world_offset := Vector2.ZERO) -> void:
	if _maze == null:
		return
	_viewer = point
	_has_viewer = _maze.floor_at(Vector2i((point / Maze.CELL_SIZE).floor()))
	_heading = facing.normalized() if facing.length_squared() > 0.001 else _heading
	var in_blackout := state != null and state.blackout_active
	_blackout = move_toward(_blackout, float(in_blackout), maxf(0.0, delta) / 0.22)
	var charge := state.lamp_charge_at(id, now) if state != null else 0
	_lamp_on = active and charge > 0 and bool(state.lamps.get(id, {}).get("on", false))
	_band = 0 if charge == 0 else (1 if charge <= SignalRound.LOW_BATTERY_MS else 2)
	if world_material == null:
		return
	var emergency_pools := _blackout > 0.0
	if not _low_quality:
		_update_fixtures(state, emergency_pools)
	_update_material_pose(world_material, world_offset)
	_update_material_pose(marker_material, world_offset)
	world_material.set_shader_parameter("blackout", _blackout)
	var gain := 0.78 if _band == 1 else 1.0
	if _band == 1 and not _low_quality:
		# Slow, shallow sag as a failing-battery cue; presentation only.
		gain -= 0.12 * pow(maxf(0.0, sin(now * 0.0031)), 10.0)
	world_material.set_shader_parameter("charge_gain", gain)
	world_material.set_shader_parameter("fixture_a", _fixture_a)
	world_material.set_shader_parameter("fixture_b", _fixture_b)
	var fixture_gain := _blackout if emergency_pools else 1.0
	world_material.set_shader_parameter("tint_a", _tint_a * fixture_gain)
	world_material.set_shader_parameter("tint_b", _tint_b * fixture_gain)

func _update_material_pose(material: ShaderMaterial, world_offset: Vector2) -> void:
	material.set_shader_parameter("world_offset", world_offset)
	material.set_shader_parameter("viewer", _viewer)
	material.set_shader_parameter("heading", _heading)
	material.set_shader_parameter("has_viewer", _has_viewer)
	material.set_shader_parameter("lamp_on", _lamp_on)

func is_actor_visible(display_pose: Vector2, current_pose: Vector2) -> bool:
	if not _has_viewer:
		return false
	var offset := display_pose - _viewer
	var squared := offset.length_squared()
	if squared > NEAR_RANGE * NEAR_RANGE and (not _lamp_on or squared >= BEAM_RANGE * BEAM_RANGE
			or offset.normalized().dot(_heading) <= BEAM_EDGE):
		return false
	return _sight.visible(_viewer, display_pose) and (
		display_pose == current_pose or _sight.visible(_viewer, current_pose))

func _update_fixtures(state: SignalRound, emergency: bool) -> void:
	var cell := Vector2i((_viewer / Maze.CELL_SIZE).floor())
	var exit_open := state != null and state.exit_unlocked
	# Re-evaluate only when changing cell, round presentation state or station work.
	var flags := int(emergency) | (int(exit_open) << 1)
	if state != null:
		for i in range(state.station_state.size()):
			flags |= int(state.station_state[i] == SignalRound.StationState.WORKING) << (2 + i)
	var key := Vector2i(_maze.index(cell), flags)
	if key == _fixture_key:
		return
	_fixture_key = key
	_tint_a = Vector3.ZERO
	_tint_b = Vector3.ZERO
	if state == null:
		return
	if emergency:
		var nearest := INF
		var second := INF
		for index in _fixture_cells:
			var point := _maze.center(index)
			var distance := _viewer.distance_squared_to(point)
			if distance >= minf(second, 144.0 * 144.0) or not _sight.visible(_viewer, point):
				continue
			if distance < nearest:
				second = nearest
				_fixture_b = _fixture_a
				_tint_b = _tint_a
				nearest = distance
				_fixture_a = point
				_tint_a = _profile.blackout_near
			else:
				second = distance
				_fixture_b = point
				_tint_b = _profile.blackout_far
		return
	if _profile.practical != Vector3.ZERO:
		# One steady lamp on the nearest visible fixture; lights floor only.
		var closest := 144.0 * 144.0
		for index in _fixture_cells:
			var point := _maze.center(index)
			var distance := _viewer.distance_squared_to(point)
			if distance < closest and _sight.visible(_viewer, point):
				closest = distance
				_fixture_a = point
				_tint_a = _profile.practical
	if exit_open:
		_fixture_a = _maze.center(_maze.exit_cell)
		_tint_a = Vector3(0.08, 0.46, 0.24)
	var best := INF
	for station: Dictionary in state.stations:
		if state.station_state[station.id] != SignalRound.StationState.WORKING:
			continue
		for pad: int in station.pads:
			var point := _maze.center(pad)
			var distance := _viewer.distance_squared_to(point)
			if distance < best:
				best = distance
				_fixture_b = point
				_tint_b = Vector3(0.42, 0.28, 0.10)
