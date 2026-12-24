extends SceneTree

const Main = preload("res://ui/main.tscn")
const Maze = preload("res://gameplay/maze.gd")
var output := "/tmp/signal-05b3-capture"
var main
var session
var view
var world: Maze

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if OS.get_cmdline_user_args().has("--low-lighting"):
		output += "-low"
	DirAccess.make_dir_recursive_absolute(output)
	main = Main.instantiate()
	root.add_child(main)
	session = main.session
	view = main._view
	if not session.host_game("Field Technician", "127.0.0.1", 31920, true):
		quit(2)
		return
	session.countdown_ms = 120
	session.start_game(2026)
	while not session.playing:
		await process_frame
	session.set_physics_process(false)
	main.set_process(false)
	world = session.world
	var a: Vector2 = world.center(session.signal_round.door_endpoints[0])
	var b: Vector2 = world.center(session.signal_round.door_endpoints[1])
	var aim := (b - a).normalized()
	var corridor := _corridor()
	_stage(corridor[0], corridor[1], b, true)
	await _shot("01-normal")
	_stage(corridor[0], Vector2.LEFT, b, true)
	await _shot("02-solid-wall")
	_stage(corridor[0], corridor[1], corridor[2], true)
	await _shot("04-visible-hunter")
	_stage(a, aim, b, true)
	await _shot("05-hidden-hunter")
	await _shot("06-shortcut-closed")
	_mutate(true)
	await _shot("07-shortcut-open")
	_mutate(false)
	await _shot("11-shortcut-reclosed")
	var corner := _corner()
	_stage(corner[0], corner[1], corner[2], true)
	await _shot("03-corner")
	_stage(corridor[0], corridor[1], corridor[2], false)
	await _shot("08-disabled")
	session.signal_round.blackout_end_ms = Time.get_ticks_msec() + 10000
	session.signal_round.blackout_active = true
	await create_timer(0.32).timeout
	await _shot("09-blackout")
	_stage(corridor[0], corridor[1], corridor[2], true)
	await _shot("12-blackout-powered")
	session.signal_round.blackout_active = false
	await create_timer(0.30).timeout
	var outer := world.center(world.index(Vector2i(1, 1)))
	_stage(outer, Vector2.UP, b, true)
	await _shot("10-boundary")
	_stage(a, aim, b, true)
	session.signal_round.blackout_active = false
	await create_timer(0.30).timeout
	var intervals: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in range(360):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(float(now - last) / 1000.0)
		last = now
	intervals.sort()
	print("FRAME_360 P50=%.3f P95=%.3f P99=%.3f MAX=%.3f" % [intervals[179], intervals[341], intervals[356], intervals.back()])
	session.leave()
	quit()

func _stage(start: Vector2, facing: Vector2, hunter: Vector2, lamp: bool) -> void:
	session.positions[1] = start
	session.hunter.position = hunter
	session.hunter_position = hunter
	session.direction = facing
	session.signal_round.lamps[1].on = lamp
	session.signal_round.lamps[1].anchor_ms = Time.get_ticks_msec()
	view.accept_snapshot(session.tick)
	print("POSE ", start, " -> ", hunter)

func _mutate(opening: bool) -> void:
	var now := Time.get_ticks_msec()
	var state = session.signal_round
	state.round_start_ms = now - (state.door_open_ms if opening else state.door_close_ms)
	if state.try_door_mutation(session.hunter, session.positions, session.tick, now).is_empty():
		printerr("mutation rejected: ", state.door_last_rejection)
	session.map_revision = state.map_revision
	session._flush_complete_deltas(now)

func _corridor() -> Array[Vector2]:
	for i in world.objectives:
		var p := world.coordinates(i)
		for d in Maze.DIRECTIONS:
			if world.floor_at(p + d) and world.floor_at(p + d * 2):
				return [world.center(i), Vector2(d), world.center(world.index(p + d * 2))]
	return []

func _corner() -> Array[Vector2]:
	for cell in range(world.tiles.size()):
		var p := world.coordinates(cell)
		if world.floor_at(p) and world.floor_at(p + Vector2i.RIGHT) and world.floor_at(p + Vector2i.ONE) and not world.floor_at(p + Vector2i.DOWN) and world.degree(cell) >= 2:
			return [world.center(cell), Vector2(1, 1).normalized(), world.center(world.index(p + Vector2i.ONE))]
	return _corridor()

func _shot(name: String) -> void:
	# The staged pose stays still while the existing HUD reads the committed state.
	main._clock.text = "08:00"
	main._objective_hud.visible = true
	main._objective_hud.text = main._objective_text()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print(name, " ", image.get_size(), " save=", image.save_png(output.path_join(name + ".png")),
		" hunter_visible=", view._lighting.is_actor_visible(session.hunter_position, session.hunter_position))
