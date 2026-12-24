extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Sectors = preload("res://ui/lab_sectors.gd")
const Effects = preload("res://ui/lab_effects.gd")
const Main = preload("res://ui/main.tscn")

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	if value:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL ", label)

func _signature(layout: Sectors) -> String:
	return str([layout.rooms, layout.props, layout.vents, layout.sparks, layout.indicators])

func _round(map: Maze) -> SignalRound:
	return SignalRound.new(map, {1: "Host", 2: "Crew"}, 60, 1, SignalRound.build_descriptor(map), map.digest(), 0)

func _run() -> void:
	var seen := {}
	for seed in [1, 7, 42, 99, 2026]:
		for players in [4, 7, 10]:
			var map: Maze = Maze.generate(seed, Maze.VERSION, Maze.defaults(players))
			var state := _round(map)
			var digest := map.digest()
			var tiles := map.tiles.duplicate()
			var layout: Sectors = Sectors.build(map, state)
			var first := _signature(layout)
			var tag := "seed %d/%dp " % [seed, players]
			_check(first == _signature(Sectors.build(map, state)), tag + "deterministic")
			_check(map.digest() == digest and map.tiles == tiles, tag + "map and collision unchanged")
			map.tiles[state.door_cell] = 1
			_check(first == _signature(Sectors.build(map, state)), tag + "independent of door state")
			map.tiles[state.door_cell] = 0
			var reserved := {map.exit_cell: true, state.door_cell: true}
			for cell in map.spawns + map.objectives + state.door_endpoints:
				reserved[cell] = true
			for station: Dictionary in state.stations:
				for cell: int in station.pads:
					reserved[cell] = true
			var clear := true
			for prop: Dictionary in layout.props:
				clear = clear and map.tiles[prop.cell] == 1 and not reserved.has(prop.cell)
			_check(clear, tag + "props on unreserved floor")
			for room: Dictionary in layout.rooms:
				seen[room.sector] = true
	_check(seen.size() == 5, "all five identities occur")

	var main := Main.instantiate()
	root.add_child(main)
	_check(main._view._effects == null and main._view._lighting == null, "headless scene creates no effects")
	_check(main._view._laboratory.sectors == null, "headless scene builds no cosmetic layout")

	var map: Maze = Maze.generate(7, Maze.VERSION, Maze.defaults(7))
	var state := _round(map)
	var layout: Sectors = Sectors.build(map, state)
	var effects := Effects.new()
	root.add_child(effects)
	var at := map.center(map.spawns[0])
	var positions := {1: at, 2: at}
	var active := {1: [Hunter.Status.ACTIVE], 2: [Hunter.Status.ACTIVE]}
	var captured := {1: [Hunter.Status.CAPTURED], 2: [Hunter.Status.ACTIVE]}
	effects.update_effects(map, state, layout, active, positions, 1, 0.1)
	_check(effects._pulses.is_empty(), "round start replays nothing")
	effects.update_effects(map, state, layout, captured, positions, 1, 0.1)
	_check(effects._pulses.size() == 1 and effects._overlay.visible, "capture feedback")
	effects.update_effects(map, state, layout, captured, positions, 1, 0.1)
	_check(effects._pulses.size() == 1, "repeated state adds no duplicate pulse")
	effects.update_effects(map, state, layout, captured, positions, 1, 5.0)
	_check(effects._pulses.is_empty(), "pulses expire")
	effects.rebaseline()
	state.completed_mask = 1
	state.exit_unlocked = true
	effects.update_effects(map, state, layout, active, positions, 1, 0.1)
	_check(effects._pulses.is_empty(), "checkpoint adopts state silently")
	for i in range(Effects.MAX_PULSES + 8):
		effects._pulse(at, Color.WHITE, 1.0, 10.0)
	_check(effects._pulses.size() == Effects.MAX_PULSES, "pulse count bounded")
	effects.reset()
	_check(effects._pulses.is_empty() and effects._map == null and not effects._overlay.visible, "reset cleans up")
	effects.update_effects(Maze.generate(8, Maze.VERSION, Maze.defaults(7)), state, layout, captured, positions, 1, 0.1)
	_check(effects._pulses.is_empty(), "next round replays nothing")
	effects.set_low_quality(true)
	_check(effects._low, "low graphics flag applied")
	_check(effects._dust.size() == Effects.DUST_COUNT, "dust pool fixed")
	effects.free()
	main.free()
	print("ENVIRONMENT UNIT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
