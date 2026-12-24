extends SceneTree

const LabActors = preload("res://ui/lab_actors.gd")
const LabLandmarks = preload("res://ui/lab_landmarks.gd")
const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")

var passed := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Headless rendering isolation: neither module loads sheets or creates sprites in headless mode.
	var actors := LabActors.new()
	var landmarks := LabLandmarks.new()
	root.add_child(actors)
	root.add_child(landmarks)
	_check(not actors.has_art(), "LabActors skips sprite sheets in headless mode")
	_check(not landmarks.has_art(), "LabLandmarks skips sprite sheets in headless mode")

	# Facing row mapping matches Down/Right/Up/Left (0/1/2/3).
	_check(actors._facing_row(Vector2(0, 1), 0) == 0, "facing Down maps to row 0")
	_check(actors._facing_row(Vector2(1, 0), 0) == 1, "facing Right maps to row 1")
	_check(actors._facing_row(Vector2(0, -1), 0) == 2, "facing Up maps to row 2")
	_check(actors._facing_row(Vector2(-1, 0), 0) == 3, "facing Left maps to row 3")
	_check(actors._facing_row(Vector2.ZERO, 2) == 2, "zero facing preserves fallback row")

	# Reset helpers clear animation state cleanly without errors.
	actors._player_anim[1] = {"phase": 2.5, "last_pos": Vector2(10, 10), "facing_row": 1}
	actors.reset_player(1, Vector2(48, 48))
	_check(actors._player_anim[1].phase == 0.0 and actors._player_anim[1].last_pos == Vector2(48, 48), "reset_player clears stride phase")
	actors._hunter_phase = 1.8
	actors.reset_hunter(Vector2(96, 96))
	_check(actors._hunter_phase == 0.0 and actors._hunter_last_pos == Vector2(96, 96), "reset_hunter clears stride phase")
	actors.reset_all()
	_check(actors._player_anim.is_empty(), "reset_all clears player animation state")

	# Landmarks update_state safe on headless without crashing; digest invariant.
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	var before := map.digest()
	var desc := SignalRound.build_descriptor(map)
	var sr := SignalRound.new(map, {1: "A", 2: "B", 3: "C", 4: "D"}, 60, 1, desc, before, 0)
	landmarks.update_state(map, sr)
	_check(map.digest() == before, "landmark presentation does not mutate map digest")

	# Verify sheet files exist on disk.
	_check(FileAccess.file_exists("res://assets/lab/actors/survivor_sheet.png"), "survivor sheet exists")
	_check(FileAccess.file_exists("res://assets/lab/actors/hunter_sheet.png"), "hunter sheet exists")
	_check(FileAccess.file_exists("res://assets/lab/landmarks/landmarks_sheet.png"), "landmarks sheet exists")

	actors.free()
	landmarks.free()
	print("ACTORS_LANDMARKS UNIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)
