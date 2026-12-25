extends SceneTree

const Environments = preload("res://gameplay/environment_registry.gd")
const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Presentation = preload("res://ui/environment_presentation.gd")
const Sectors = preload("res://ui/lab_sectors.gd")
const BunkerSectors = preload("res://ui/bunker_sectors.gd")
const LabAudio = preload("res://ui/lab_audio.gd")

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
	_test_placement()
	_test_audio()
	print("BUNKER passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _pixels(path: String, rect: Rect2i) -> PackedByteArray:
	return (load(path) as Texture2D).get_image().get_region(rect).get_data()

func _test_assets() -> void:
	var view := Presentation.profile(Environments.Id.BUNKER)
	var sizes := {view.atlas: Vector2(1024, 1024), view.region_atlas: Vector2(288, 288),
		view.landmarks: Vector2(288, 144)}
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
	_check(view.steps.has(view.primary_surface) and view.steps.has(view.alternate_surface), "surfaces have steps")
	_check(view.effects == &"bunker" and view.practical != Vector3.ZERO, "bunker effects and practicals")
	_check(_pixels(view.atlas, Rect2i(2 * 56 + 4, 3 * 56 + 4, 48, 48))
		!= _pixels(view.atlas, Rect2i(3 * 56 + 4, 3 * 56 + 4, 48, 48)), "shutter states differ")
	# Every terminal, relay and blast-door state is its own drawing.
	for row: Array in [[0, 4], [1, 5], [2, 2]]:
		var seen := {}
		for col: int in range(row[1]):
			seen[_pixels(view.landmarks, Rect2i(col * 48, row[0] * 48, 48, 48))] = true
		_check(seen.size() == row[1], "distinct landmark states row %d" % row[0])
	var facility := Presentation.profile(Environments.Id.FACILITY)
	_check(facility.atlas != view.atlas and facility.door_clip == "door_servo"
		and facility.complete_clip == "fragment_complete" and facility.practical == Vector3.ZERO,
		"Facility defaults unchanged")
	_check(not Environments.profile(Environments.Id.BUNKER).released
		and not Environments.allows(Environments.Id.BUNKER), "bunker still gated")

func _test_placement() -> void:
	var identities := {}
	var shutters := 0
	for players in [4, 7, 10]:
		for seed in range(20):
			var label := "players=%d seed=%d" % [players, seed]
			var map: Maze = Maze.generate(seed, Maze.VERSION, Maze.defaults(players, Environments.Id.BUNKER))
			var state := SignalRound.new(map, {1: "a", 2: "b"}, 60, 1, SignalRound.build_descriptor(map), map.digest(), 0)
			var tiles := map.tiles.duplicate()
			var digest := map.digest()
			var first: Sectors = BunkerSectors.build_bunker(map, state)
			_check(map.tiles == tiles and map.digest() == digest, "placement never writes the map " + label)
			var again: Sectors = BunkerSectors.build_bunker(map, state)
			_check(first.props == again.props and first.rooms == again.rooms
				and first.indicators == again.indicators, "rebuild after restart identical " + label)
			if state.door_cell >= 0:
				shutters += 1
				state.door_value = 1
				map.tiles[state.door_cell] = 1
				var opened: Sectors = BunkerSectors.build_bunker(map, state)
				_check(first.props == opened.props, "shutter does not move dressing " + label)
				map.tiles = tiles
			var reserved := {map.exit_cell: true, state.door_cell: true}
			for cell in map.objectives + map.spawns + state.door_endpoints:
				reserved[cell] = true
			for station: Dictionary in state.stations:
				for cell: int in station.pads:
					reserved[cell] = true
			var clear := true
			for prop: Dictionary in first.props:
				clear = clear and map.tiles[prop.cell] == 1 and not reserved.has(prop.cell)
			_check(clear, "dressing stays on unreserved floor " + label)
			for room: Dictionary in first.rooms:
				identities[room.sector] = true
				_check(str(room.label).begins_with(first.codes[room.sector] + "-"), "bunker identity " + label)
	_check(identities.size() == 5, "all five sector identities occur")
	_check(shutters > 0, "shutter layouts were exercised")
	_check(Sectors.build(null).names[0] == "RESEARCH", "Facility identities unchanged")

# Headless never builds voices, so construct them by hand to test bank switching.
func _test_audio() -> void:
	var audio := LabAudio.new()
	root.add_child(audio)
	_check(not audio.has_audio() and audio._spatial_pool.is_empty(), "headless allocates no voices")
	audio._load_streams()
	audio._build_players()
	audio._select_bank(Environments.Id.FACILITY)
	var voices := audio.get_child_count()
	for round_index in range(3):
		audio._select_bank(Environments.Id.BUNKER)
		_check(audio._streams.has("step_bunker_plate_0") and not audio._streams.has("step_concrete_0"),
			"only bunker footsteps loaded")
		_check("bunker_vent" in audio._ambience_hum.stream.resource_path
			and "bunker_transformer" in audio._machinery_pool[0].stream.resource_path, "bunker loops selected")
		audio._select_bank(Environments.Id.FACILITY)
		_check(audio._streams.has("step_concrete_0") and not audio._streams.has("step_bunker_plate_0"),
			"Facility bank restored")
	_check(audio.get_child_count() == voices, "bank switches add no voices")
	audio.free()
