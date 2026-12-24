extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const Lighting = preload("res://ui/lab_lighting.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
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

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	_check(main._view._lighting == null, "headless scene has no lighting component")
	_check(not ResourceLoader.has_cached(Lighting.SHADER_PATH), "no headless shader resource")
	var light := Lighting.new()
	root.add_child(light)
	_check(light.world_material == null and light.marker_material == null, "headless helper has no materials")
	var maze: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	var descriptor := SignalRound.build_descriptor(maze)
	var round := SignalRound.new(maze, {1: "Host"}, 60, 1, descriptor, maze.digest(), 0)
	var spawn := maze.center(round.door_endpoints[0])
	var other := maze.center(round.door_endpoints[1])
	var facing := (other - spawn).normalized()
	var anchor := 10000
	round.lamps[1].on = true
	round.lamps[1].anchor_ms = anchor
	light.set_map(maze, 0, round.door_cell)
	light.update_view(spawn, facing, round, 1, true, anchor, 0.016)
	_check(light._lamp_on and not light.is_actor_visible(other, other), "closed shutter blocks powered lamp sight")
	maze.tiles[round.door_cell] = 1
	var opened_digest := maze.digest()
	light.set_map(maze, 1, round.door_cell)
	light.update_view(spawn, facing, round, 1, true, anchor, 0.016)
	_check(light.is_actor_visible(other, other), "new shutter revision exposes other end")
	_check(maze.digest() == opened_digest, "presentation leaves authoritative digest unchanged")
	_check(not light.is_actor_visible(other, other + facing * 2048), "interpolated pose cannot reveal blocked committed pose")
	light.update_view(spawn, -facing, round, 1, true, anchor, 0.016)
	_check(not light.is_actor_visible(other, other), "out-of-cone distant actor hidden")
	light.update_view(spawn, facing, round, 1, true, anchor + round.battery_max_ms, 0.016)
	_check(not light._lamp_on and not light.is_actor_visible(other, other), "depletion removes long-range visibility")
	_check(light.is_actor_visible(spawn + facing * 20.0, spawn + facing * 20.0), "local navigation radius survives depletion")
	round.blackout_active = true
	light.update_view(spawn, facing, round, 1, true, anchor, 0.11)
	_check(is_equal_approx(light._blackout, 0.5) and light._lamp_on, "blackout fades without killing powered flashlight")
	round.blackout_active = false
	light.update_view(spawn, facing, round, 1, false, anchor, 0.22)
	_check(light._blackout == 0.0 and not light._lamp_on, "restoration and inactive actor lamp")
	light.update_view(spawn, facing, round, 1, true, anchor + round.battery_max_ms - 500, 0.016)
	_check(light._band == 1 and light._lamp_on, "low battery stays powered before exhaustion")
	maze.tiles[round.door_cell] = 0
	light.set_map(maze, 2, round.door_cell)
	light.update_view(spawn, facing, round, 1, true, anchor, 0.016)
	_check(not light.is_actor_visible(other, other), "closure immediately hides actor")
	var corner := Vector2i(2, 2)
	maze.tiles[maze.index(corner)] = 1
	maze.tiles[maze.index(corner + Vector2i.ONE)] = 1
	maze.tiles[maze.index(corner + Vector2i.RIGHT)] = 0
	maze.tiles[maze.index(corner + Vector2i.DOWN)] = 0
	var a := maze.center(maze.index(corner))
	var b := maze.center(maze.index(corner + Vector2i.ONE))
	light.update_view(a, (b - a).normalized(), round, 1, true, anchor, 0.016)
	_check(not light.is_actor_visible(b, b), "supercover rejects diagonal pinch")
	print("LIGHTING UNIT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
