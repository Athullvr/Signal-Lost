extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const LaboratoryView = preload("res://ui/laboratory_view.gd")

const OUT_DIR := "docs/screenshots/phase-05b2-screenshots"

var _lab: LaboratoryView
var _cam: Camera2D
var _map: Maze
var _sr: SignalRound
var _step := 0
var _wait := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#080B0D"))
	_lab = LaboratoryView.new()
	root.add_child(_lab)
	_cam = Camera2D.new()
	_cam.enabled = true
	_cam.zoom = Vector2.ONE * 1.35
	root.add_child(_cam)
	_setup_seed(2026, 4)

func _setup_seed(seed_val: int, players: int) -> void:
	_map = Maze.generate(seed_val, Maze.VERSION, Maze.defaults(players))
	var desc := SignalRound.build_descriptor(_map)
	var roster := {}
	for i in range(players):
		roster[i + 1] = "P%d" % (i + 1)
	_sr = SignalRound.new(_map, roster, 60, 1, desc, _map.digest(), 0)
	_lab.show_map(_map, _sr.map_revision, _sr)

func _process(_delta: float) -> bool:
	_wait += 1
	if _wait < 4:
		return false
	_wait = 0
	match _step:
		0:
			# Representative room + corridor (centered on first terminal/room area)
			_cam.position = _map.center(_map.objectives[0])
			_cam.force_update_scroll()
		1:
			_save("01-room-seed2026.png")
			# Focus on shortcut door (closed rev 0)
			_cam.position = _map.center(_sr.door_cell)
			_cam.force_update_scroll()
		2:
			_save("02-door-closed-seed2026.png")
			# Open door (rev 1)
			_map.tiles[_sr.door_cell] = 1
			_sr.door_value = 1
			_sr.map_revision = 1
			_lab.show_map(_map, _sr.map_revision, _sr)
		3:
			_save("03-door-open-seed2026.png")
			# Close door (rev 2)
			_map.tiles[_sr.door_cell] = 0
			_sr.door_value = 0
			_sr.map_revision = 2
			_lab.show_map(_map, _sr.map_revision, _sr)
			# Corridor & exterior boundary edge
			_cam.position = Vector2(2.0, 2.0) * Maze.CELL_SIZE
			_cam.force_update_scroll()
		4:
			_save("04-edge-boundary-seed2026.png")
			# Second pinned seed 42
			_setup_seed(42, 7)
			_cam.position = _map.center(_map.objectives[0])
			_cam.force_update_scroll()
		5:
			_save("05-room-seed42-7p.png")
			print("CAPTURE_05B2 DONE")
			quit(0)
			return true
	_step += 1
	return false

func _save(filename: String) -> void:
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		printerr("Empty image for ", filename)
		return
	var path := OUT_DIR.path_join(filename)
	img.save_png(path)
	print("SAVED ", path, " size=", img.get_width(), "x", img.get_height())
