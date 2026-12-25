extends SceneTree

const Environments = preload("res://gameplay/environment_registry.gd")
const Maze = preload("res://gameplay/maze.gd")
const Arena = preload("res://gameplay/arena.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const HunterNavigation = preload("res://gameplay/hunter_navigation.gd")
const Presentation = preload("res://ui/environment_presentation.gd")
const WoodsSectors = preload("res://ui/woods_sectors.gd")
const Canopy = preload("res://ui/woods_canopy.gd")
const LabAudio = preload("res://ui/lab_audio.gd")
const LabEffects = preload("res://ui/lab_effects.gd")

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_passed += int(ok)
	_failed += int(not ok)
	if not ok:
		printerr("FAIL ", label)

func _run() -> void:
	_test_assets()
	_test_maps()
	_test_audio()
	var effects := LabEffects.new()
	effects.set_low_quality(true)
	_check(effects._low, "low quality disables mist, leaves and dust")
	effects.free()
	print("WOODS passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_assets() -> void:
	var view := Presentation.profile(Environments.Id.WOODS)
	var sizes := {view.atlas: Vector2(1024, 1024), view.region_atlas: Vector2(288, 288),
		view.landmarks: Vector2(288, 144), view.canopy_atlas: Vector2(256, 128)}
	for path: String in sizes:
		_check(ResourceLoader.exists(path, "Texture2D") and (load(path) as Texture2D).get_size() == sizes[path],
			"sheet contract " + path)
	var clips: Array[String] = [view.ambient_loop, view.blackout_loop, view.interaction_loop,
		"res://assets/audio/sfx/%s.wav" % view.door_clip, "res://assets/audio/sfx/%s.wav" % view.complete_clip]
	for surface in view.steps:
		for i in range(view.steps[surface]):
			clips.append("res://assets/audio/sfx/step_%s_%d.wav" % [surface, i])
	for path in clips:
		_check(ResourceLoader.exists(path, "AudioStream") and load(path) is AudioStreamWAV, "clip " + path)
	_check(view.steps.has(WoodsSectors.SOIL) and view.steps.has(WoodsSectors.GRAVEL)
		and view.steps.has(WoodsSectors.TIMBER), "every surface has footsteps")
	var sheet := (load(view.landmarks) as Texture2D).get_image()
	for row: Array in [[0, 4], [1, 5], [2, 2]]:
		var seen := {}
		for col: int in range(row[1]):
			seen[sheet.get_region(Rect2i(col * 48, row[0] * 48, 48, 48)).get_data()] = true
		_check(seen.size() == row[1], "distinct landmark states row %d" % row[0])
	for id: int in [Environments.Id.FACILITY, Environments.Id.BUNKER]:
		var other := Presentation.profile(id)
		_check(other.canopy_atlas.is_empty() and other.wall_fade == Vector2(2, 8), "other lighting unchanged %d" % id)
	_check(not Environments.profile(Environments.Id.WOODS).released
		and not Environments.allows(Environments.Id.WOODS), "forest still gated")

# Radius of each canopy frame's solid pixels (shadows excluded), in frame pixels.
func _solid_radii() -> Array[float]:
	var image := (load(Presentation.profile(Environments.Id.WOODS).canopy_atlas) as Texture2D).get_image()
	var radii: Array[float] = []
	for frame in range(8):
		var reach := 0.0
		for y in range(64):
			for x in range(64):
				if image.get_pixel(frame % 4 * 64 + x, frame / 4 * 64 + y).a > 0.8:
					reach = maxf(reach, Vector2(x + 0.5 - 32, y + 0.5 - 32).length())
		radii.append(reach)
	return radii

func _test_maps() -> void:
	var radii := _solid_radii()
	var surfaces := {}
	var identities := {}
	var worst := 0.0
	var shutters := 0
	for players in [4, 7, 10]:
		for seed in range(12):
			var label := "players=%d seed=%d" % [players, seed]
			var settings := Maze.defaults(players, Environments.Id.WOODS)
			var map: Maze = Maze.generate(seed, Maze.VERSION, settings)
			var state := SignalRound.new(map, {1: "a", 2: "b"}, 60, 1, SignalRound.build_descriptor(map), map.digest(), 0)
			var tiles := map.tiles.duplicate()
			var digest := map.digest()
			var layout: WoodsSectors = WoodsSectors.build_woods(map, state)
			var canopy := Canopy.plan(map, state.door_cell)
			_check(map.tiles == tiles and map.digest() == digest, "dressing never writes the map " + label)
			_check(Maze.generate(seed, Maze.VERSION, settings).digest() == digest, "canonical digest " + label)
			var again: WoodsSectors = WoodsSectors.build_woods(map, state)
			_check(layout.props == again.props and layout.timber == again.timber
				and canopy == Canopy.plan(map, state.door_cell), "rebuild identical " + label)
			# Footsteps rebuild without round state; both must name the same ground.
			var audio_layout: WoodsSectors = WoodsSectors.build_woods(map)
			var same := true
			for cell in range(map.tiles.size()):
				if map.tiles[cell] == 1:
					surfaces[layout.surface(map, cell)] = true
					same = same and layout.surface(map, cell) == audio_layout.surface(map, cell)
			_check(same, "footstep material matches floor art " + label)
			for room: Dictionary in layout.rooms:
				identities[room.sector] = true
				_check(room.label_cell < 0, "no floor stencils " + label)
			if state.door_cell >= 0:
				shutters += 1
				map.tiles[state.door_cell] = 1
				_check(canopy == Canopy.plan(map, state.door_cell), "open shortcut keeps foliage " + label)
				map.tiles = tiles
			for item: Dictionary in canopy:
				var reach: float = radii[item.frame] * float(item.size) / 64.0
				var at := Vector2i((item.point / Maze.CELL_SIZE).floor())
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var p := at + Vector2i(dx, dy)
						if not map.floor_at(p):
							continue
						var low := Vector2(p) * Maze.CELL_SIZE
						var near: Vector2 = item.point.clamp(low, low + Vector2.ONE * Maze.CELL_SIZE)
						worst = maxf(worst, reach - item.point.distance_to(near))
			var navigation := HunterNavigation.new(map)
			var field := map.distances(map.spawns[0])
			var targets := map.objectives.duplicate()
			targets.append(map.exit_cell)
			for station: Dictionary in state.stations:
				targets.append_array(station.pads)
			for target in targets:
				_check(field[target] >= 0 and map.valid_position(map.center(target)), "reachable " + label)
			_check(navigation.visible(map.center(map.spawns[0]), map.center(map.spawns[0])), "hunter sight " + label)
	print("WOODS max foliage overlap px=%.1f actor radius=%d" % [worst, Arena.RADIUS])
	_check(worst <= Arena.RADIUS, "solid foliage stays within an actor radius of the path edge")
	_check(surfaces.size() == 3, "soil, gravel and timber occur")
	_check(identities.size() == 5, "all five regions occur")
	_check(shutters > 0, "shortcut layouts exercised")

func _test_audio() -> void:
	var audio := LabAudio.new()
	root.add_child(audio)
	_check(not audio.has_audio() and audio._spatial_pool.is_empty(), "headless allocates no voices")
	audio._load_streams()
	audio._build_players()
	audio._select_bank(Environments.Id.WOODS)
	var voices := audio.get_child_count()
	var map: Maze = Maze.generate(3, Maze.VERSION, Maze.defaults(7, Environments.Id.WOODS))
	for round_index in range(3):
		audio._select_bank(Environments.Id.WOODS)
		var clip := audio._footstep_clip(map, map.center(map.spawns[0]))
		_check(clip.begins_with("step_woods_") and audio._streams.has(clip), "forest footstep " + clip)
		_check("woods_wind" in audio._ambience_hum.stream.resource_path
			and "woods_generator" in audio._machinery_pool[0].stream.resource_path, "forest loops")
		audio._select_bank(Environments.Id.BUNKER)
		_check(not audio._streams.has("step_woods_soil_0"), "forest bank released")
	_check(audio.get_child_count() == voices, "bank switches add no voices")
	audio.free()
