extends Node2D

# Local cosmetic effects derived from replicated state. World-space drawing uses
# the lighting marker material, so the same walls, beam and near circle that hide
# actors also hide every effect.

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Sectors = preload("res://ui/lab_sectors.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const WoodsSectors = preload("res://ui/woods_sectors.gd")

const DUST_COUNT := 160
const DUST_BOX := 448.0
const PUFFS := 7
const EMITTER_RANGE := 300.0
const MAX_PULSES := 12
const LEAVES := 26
const SPARK_COLOR := Color(1.0, 0.82, 0.48)

var _layout: Sectors
var _map: Maze
var _state: SignalRound
var _viewer := Vector2.ZERO
var _time := 0.0
var _low := false
var _dust := PackedVector2Array()
var _puff: GradientTexture2D
var _pulses: Array[Dictionary] = [] # {point, color, age, life, radius}
var _statuses := {}
var _completed := 0
var _exit_open := false
var _door := -1
var _baseline := false
var _shutter_age := 1.0
var _local_captured := false
var _overlay: TextureRect
var _flash_color := Color.BLACK
var _flash_life := 0.0
var _flash_age := 0.0

func _ready() -> void:
	var random := Maze.SeedRandom.new(0xd057)
	for i in range(DUST_COUNT):
		_dust.append(Vector2(random.below(int(DUST_BOX)), random.below(int(DUST_BOX))))
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	_puff = _radial(gradient, 32)
	var edge := Gradient.new()
	edge.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	edge.colors = PackedColorArray([Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.3), Color.WHITE])
	var layer := CanvasLayer.new()
	layer.layer = 5 # below the interface
	add_child(layer)
	_overlay = TextureRect.new()
	_overlay.texture = _radial(edge, 128)
	_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	layer.add_child(_overlay)

func _radial(gradient: Gradient, size: int) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = size
	texture.height = size
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture

func set_low_quality(enabled: bool) -> void:
	_low = enabled

func reset() -> void:
	_map = null
	_state = null
	_layout = null
	_pulses.clear()
	_statuses.clear()
	_baseline = false
	_local_captured = false
	_shutter_age = 1.0
	_flash_life = 0.0
	if _overlay != null:
		_overlay.visible = false
	queue_redraw()

# Adopt the current state silently (checkpoint recovery must not replay history).
func rebaseline() -> void:
	_baseline = false

func flash(color: Color, life: float) -> void:
	_flash_color = color
	_flash_life = life
	_flash_age = 0.0

func update_effects(map: Maze, state: SignalRound, layout: Sectors, rows: Dictionary,
		positions: Dictionary, local_id: int, delta: float) -> void:
	if map == null:
		if _map != null:
			reset()
		return
	if map != _map:
		reset()
		_map = map
		flash(Color.BLACK, 1.4) # round initialization fade
	_state = state
	_layout = layout
	_time += delta
	_viewer = positions.get(local_id, _viewer)
	_detect_changes(rows, positions, local_id)
	_baseline = true
	_shutter_age = minf(1.0, _shutter_age + delta / 0.6)
	for i in range(_pulses.size() - 1, -1, -1):
		_pulses[i].age += delta
		if _pulses[i].age >= _pulses[i].life:
			_pulses.remove_at(i)
	_update_overlay(delta)
	queue_redraw()

func _detect_changes(rows: Dictionary, positions: Dictionary, local_id: int) -> void:
	for id: int in rows:
		var status: int = rows[id][0]
		var before: int = _statuses.get(id, status)
		_statuses[id] = status
		if id == local_id:
			_local_captured = status == Hunter.Status.CAPTURED
		if not _baseline or before == status or not positions.has(id):
			continue
		var local := id == local_id
		if status == Hunter.Status.CAPTURED:
			_pulse(positions[id], Color("#d8584c"), 0.9, 34.0)
			if local:
				flash(Color(0.32, 0.015, 0.01), 1.3)
		elif before == Hunter.Status.CAPTURED and status == Hunter.Status.ACTIVE:
			_pulse(positions[id], Color("#a9e6c4"), 1.1, 38.0)
			if local:
				flash(Color(0.30, 0.55, 0.42), 0.9)
		elif status == Hunter.Status.ESCAPED:
			_pulse(positions[id], Color("#c4f0d8"), 1.2, 46.0)
			if local:
				flash(Color(0.55, 0.78, 0.68), 1.8)
	if _state == null:
		return
	var fresh := _state.completed_mask & ~_completed
	_completed = _state.completed_mask
	if _baseline and fresh != 0:
		for station: Dictionary in _state.stations:
			if fresh & (1 << int(station.id)):
				for pad: int in station.pads:
					_pulse(_map.center(pad), Color("#8BC8A8"), 1.4, 56.0)
	if _baseline and _state.exit_unlocked and not _exit_open:
		_pulse(_map.center(_map.exit_cell), Color("#8BC8A8"), 1.8, 72.0)
	_exit_open = _state.exit_unlocked
	if _baseline and _state.door_cell >= 0 and _state.door_value != _door:
		_shutter_age = 0.0
		for cell: int in _state.door_endpoints:
			_pulse(_map.center(cell), Color("#9aa4a2"), 0.8, 30.0)
	_door = _state.door_value

func _pulse(point: Vector2, color: Color, life: float, radius: float) -> void:
	if _pulses.size() >= MAX_PULSES:
		_pulses.pop_front()
	_pulses.append({"point": point, "color": color, "age": 0.0, "life": life, "radius": radius})

func _update_overlay(delta: float) -> void:
	var color := Color.BLACK
	var alpha := 0.0
	if _flash_life > 0.0:
		_flash_age += delta
		if _flash_age >= _flash_life:
			_flash_life = 0.0
		else:
			color = _flash_color
			alpha = 1.0 - smoothstep(0.0, 1.0, _flash_age / _flash_life)
			if color != Color.BLACK:
				alpha *= 0.22 if _low else 0.36
	if alpha <= 0.0 and _local_captured:
		color = Color(0.2, 0.01, 0.01)
		alpha = 0.45
	_overlay.visible = alpha > 0.005
	_overlay.self_modulate = Color(color, alpha)

func _near(point: Vector2) -> bool:
	return point.distance_squared_to(_viewer) < EMITTER_RANGE * EMITTER_RANGE

func _draw() -> void:
	if _map == null:
		return
	if _layout != null:
		if not _low:
			_draw_dust()
			for i in range(_layout.mist.size()):
				if _near(_layout.mist[i]):
					_draw_mist(_layout.mist[i], i)
			if _layout is WoodsSectors:
				_draw_leaves()
			for i in range(_layout.vents.size()):
				if _near(_layout.vents[i]):
					_draw_steam(_layout.vents[i], i)
			for i in range(_layout.sparks.size()):
				if _near(_layout.sparks[i]):
					_draw_sparks(_layout.sparks[i], 3.2 + float(i % 4) * 0.9, float(i) * 1.37, 12)
		for light: Dictionary in _layout.indicators:
			if _near(light.point):
				var level := 0.75
				if not _low:
					# Slow breathing with an occasional soft sag; never a hard strobe.
					level = 0.65 + 0.35 * sin(_time * 2.1 + light.phase * TAU)
					level *= 1.0 - 0.45 * pow(maxf(0.0, sin(_time * 0.7 + light.phase * 9.0)), 12.0)
				draw_texture_rect(_puff, Rect2(light.point - Vector2(7, 7), Vector2(14, 14)), false, Color(light.color, level * 0.5))
				draw_rect(Rect2(light.point - Vector2(1.5, 1.5), Vector2(3, 3)), Color(light.color, level))
	_draw_stations()
	_draw_shutter()
	for pulse: Dictionary in _pulses:
		var t: float = pulse.age / pulse.life
		draw_arc(pulse.point, lerpf(8.0, pulse.radius, sqrt(t)), 0.0, TAU, 32,
			Color(pulse.color, (1.0 - t) * 0.85), 2.0)
		draw_texture_rect(_puff, Rect2(pulse.point - Vector2.ONE * 24, Vector2.ONE * 48), false,
			Color(pulse.color, (1.0 - t) * 0.3))

func _draw_dust() -> void:
	var origin := _viewer - Vector2.ONE * DUST_BOX * 0.5
	for i in range(_dust.size()):
		var drift := Vector2(3.5 + float(i % 5), -1.5 - float(i % 3)) * _time
		drift.y += sin(_time * 0.6 + float(i)) * 6.0
		var point := origin + (_dust[i] + drift - origin).posmod(DUST_BOX)
		var size := 1.5 + float(i % 3) * 0.6
		draw_rect(Rect2(point, Vector2(size, size)), Color(0.93, 0.94, 0.86, 0.48 + float(i % 4) * 0.1))

# Low, slow banks hugging the ground; visible only where light reaches.
func _draw_mist(source: Vector2, salt: int) -> void:
	for i in range(3):
		var drift := Vector2(sin(_time * 0.17 + salt + i * 2.1) * 26.0, cos(_time * 0.11 + i * 1.7 + salt) * 10.0)
		var size := Vector2(78.0 + i * 14.0, 40.0 + i * 8.0)
		draw_texture_rect(_puff, Rect2(source + drift - size * 0.5, size), false, Color(0.72, 0.80, 0.76, 0.26))

func _draw_leaves() -> void:
	var origin := _viewer - Vector2.ONE * DUST_BOX * 0.5
	for i in range(LEAVES):
		var drift := Vector2(11.0 + float(i % 5) * 3.0, 6.0 + float(i % 3) * 2.0) * _time
		drift.x += sin(_time * 1.3 + float(i) * 2.0) * 9.0
		var point := origin + (_dust[i * 5] + drift - origin).posmod(DUST_BOX)
		var axis := Vector2.from_angle(_time * (0.8 + float(i % 4) * 0.3) + float(i)) * 3.0
		draw_line(point - axis, point + axis, Color(0.62, 0.47, 0.24, 0.9), 2.4)

func _draw_steam(source: Vector2, salt: int) -> void:
	for i in range(PUFFS):
		var t := fposmod(_time * 0.28 + float(i) / PUFFS + float(salt) * 0.31, 1.0)
		var point := source + Vector2(sin(t * 5.0 + i) * 6.0, t * 22.0 - 4.0)
		var size := 18.0 + t * 34.0
		draw_texture_rect(_puff, Rect2(point - Vector2.ONE * size * 0.5, Vector2.ONE * size), false,
			Color(0.88, 0.97, 0.95, sin(t * PI) * 0.72))

func _draw_sparks(source: Vector2, period: float, offset: float, count: int) -> void:
	var clock := _time + offset
	var age := fposmod(clock, period)
	if age > 0.45:
		return
	var burst := int(floor(clock / period))
	var fade := 1.0 - age / 0.45
	draw_texture_rect(_puff, Rect2(source - Vector2.ONE * 13, Vector2.ONE * 26), false, Color(SPARK_COLOR, fade * 0.4))
	for i in range(count):
		var seed_value := float((burst * 31 + i * 17) % 101) / 101.0
		var velocity := Vector2.from_angle(seed_value * TAU) * (40.0 + float((i * 13 + burst) % 55))
		var gravity := Vector2(0, 90.0)
		var head := source + velocity * age + gravity * age * age
		var tail := head - (velocity + gravity * 2.0 * age) * 0.07
		draw_line(tail, head, Color(SPARK_COLOR, fade), 2.0)

func _draw_stations() -> void:
	if _state == null:
		return
	for station: Dictionary in _state.stations:
		var sid: int = int(station.id)
		if _state.station_state[sid] != SignalRound.StationState.WORKING:
			continue
		for pad: int in station.pads:
			var point := _map.center(pad)
			if not _near(point):
				continue
			if bool(station.is_relay):
				var t := fposmod(_time * 0.8, 1.0)
				draw_arc(point, 16.0 + t * 18.0, 0.0, TAU, 28, Color(0.9, 0.7, 0.38, (1.0 - t) * 0.6), 1.5)
			else:
				_draw_sparks(point + Vector2(13, -4), 0.8, float(sid) * 0.29, 3 if _low else 8)

# Retracting plates when the shortcut opens; closing is already the wall tile.
func _draw_shutter() -> void:
	if _state == null or _shutter_age >= 1.0 or _state.door_value != 1 or _state.door_cell < 0:
		return
	var origin := Vector2(_map.coordinates(_state.door_cell)) * Maze.CELL_SIZE
	var width := Maze.CELL_SIZE * 0.5 * (1.0 - smoothstep(0.0, 1.0, _shutter_age))
	for x: float in [origin.x, origin.x + Maze.CELL_SIZE - width]:
		draw_rect(Rect2(x, origin.y, width, Maze.CELL_SIZE), Color(0.32, 0.36, 0.37))
		draw_rect(Rect2(x, origin.y, width, Maze.CELL_SIZE), Color(0.08, 0.1, 0.11), false, 1.5)
