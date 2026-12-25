extends RefCounted

const Maze = preload("res://gameplay/maze.gd")
const Session = preload("res://networking/session.gd")

const STICK_DEADZONE := 0.22
const STICK_SECTORS := 16

var touch_direction := Vector2.ZERO
var touch_sprint := false
var touch_interact := false
var _touch_flashlight_toggles := 0

static func quantize_stick(offset: Vector2, radius: float, deadzone := STICK_DEADZONE, sectors := STICK_SECTORS) -> Vector2:
	if radius <= 0.0 or not offset.is_finite():
		return Vector2.ZERO
	var scaled := offset / radius
	var mag := scaled.length()
	if mag < deadzone or not is_finite(mag):
		return Vector2.ZERO
	var step := TAU / float(maxi(4, sectors))
	var snapped_angle := roundf(scaled.angle() / step) * step
	var dir := Vector2(cos(snapped_angle), sin(snapped_angle))
	# Keep unit norm strictly within wire tolerance (length_squared <= 1.00001)
	# and deterministic across frames so unchanged-input suppression stays effective.
	var qx := snappedf(dir.x, 0.0001)
	var qy := snappedf(dir.y, 0.0001)
	var out := Vector2(qx, qy)
	if out.length_squared() > 1.0:
		out = out.limit_length(0.9999)
	return out

static func combine_direction(keyboard_dir: Vector2, stick_dir: Vector2) -> Vector2:
	var raw := stick_dir if stick_dir.length_squared() > 0.0001 else keyboard_dir
	if not raw.is_finite() or raw.length_squared() < 0.0001:
		return Vector2.ZERO
	return raw.limit_length(1.0)

func queue_flashlight_toggle() -> void:
	_touch_flashlight_toggles += 1

func set_touch_state(direction: Vector2, sprint: bool, interact: bool) -> void:
	touch_direction = direction.limit_length(1.0) if direction.is_finite() else Vector2.ZERO
	touch_sprint = sprint
	touch_interact = interact

func reset_touch() -> void:
	touch_direction = Vector2.ZERO
	touch_sprint = false
	touch_interact = false
	_touch_flashlight_toggles = 0

func apply_to_session(session: Session, enabled: bool, read_keyboard := true) -> void:
	if session == null:
		return
	if not enabled:
		reset_touch()
		session.direction = Vector2.ZERO
		session.sprint = false
		session.interact = false
		return
	var kb_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down") if read_keyboard else Vector2.ZERO
	var kb_sprint := read_keyboard and Input.is_action_pressed("sprint")
	var kb_interact := read_keyboard and Input.is_action_pressed("rescue")
	var kb_lamp := read_keyboard and Input.is_action_just_pressed("flashlight")
	session.direction = combine_direction(kb_dir, touch_direction)
	session.sprint = kb_sprint or touch_sprint
	session.interact = kb_interact or touch_interact
	var toggles := _touch_flashlight_toggles + int(kb_lamp)
	_touch_flashlight_toggles = 0
	if toggles % 2 == 1:
		session.flashlight = not session.flashlight
