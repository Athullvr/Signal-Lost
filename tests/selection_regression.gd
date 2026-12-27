extends SceneTree

const Environments = preload("res://gameplay/environment_registry.gd")
const Session = preload("res://networking/session.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const Main = preload("res://ui/main.tscn")

class LocalSession extends Session:
	var messages: Array[Array] = []
	func _send_control(id: int, message: Array) -> void:
		messages.append([id, bytes_to_var(var_to_bytes(message))])

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_passed += int(ok)
	_failed += int(not ok)
	if not ok:
		printerr("FAIL ", label)

func _fixture(hosting: bool, previews: bool) -> LocalSession:
	var node := LocalSession.new()
	node.complete_mode = true
	node.hunter_mode = true
	node.allow_environment_previews = previews
	node.hosting = hosting
	node.admitted = true
	node.local_id = 1 if hosting else 2
	node.roster = {1: "Host", 2: "Crew", 3: "Crew 3", 4: "Crew 4"}
	return node

func _run() -> void:
	var host := _fixture(true, true)
	var guest := _fixture(false, true)
	_check(host.environment_id() == Environments.DEFAULT, "Facility is the default")
	_check(host.select_environment(Environments.DEFAULT) and host.messages.is_empty(), "unchanged default sends nothing")
	_check(not guest.select_environment(Environments.Id.WOODS), "client cannot select")
	for id: int in [Environments.Id.BUNKER, Environments.Id.WOODS, Environments.Id.FACILITY]:
		host.messages.clear()
		_check(host.select_environment(id) and host.messages.size() == 3, "selection reaches three guests")
		var message: Array = host.messages[0][1]
		_check(message == ["environment", id], "payload is the identifier only")
		guest._handle_control_message(1, message)
		_check(guest.environment_id() == id, "client lobby agrees %d" % id)
		print("LOBBY environment=%d bytes=%d" % [id, var_to_bytes(message).size()])
	for bad: Array in [["environment", 7], ["environment", -1], ["environment", "2"], ["environment"], ["environment", 1, 2]]:
		guest._handle_control_message(1, bad)
		_check(guest.environment_id() == Environments.DEFAULT, "rejects " + str(bad))
	_check(not host.select_environment(9), "host rejects unknown id")
	# A guest request is never honoured by the host.
	host.messages.clear()
	host._handle_control_message(2, ["environment", Environments.Id.WOODS])
	_check(host.environment_id() == Environments.DEFAULT and host.messages.is_empty(), "host ignores guest selection")

	# Admission: Facility lobbies send nothing extra.
	for id: int in [Environments.DEFAULT, Environments.Id.WOODS]:
		host.select_environment(id)
		host.roster.erase(4)
		host._pending[4] = 1
		host.messages.clear()
		host._admit(4, ["hello", host._wire_version(), "Late %d" % id])
		var notices := host.messages.filter(func(m): return m[1][0] == "environment")
		_check(notices.size() == int(id != Environments.DEFAULT), "late joiner notice for %d" % id)

	# Locked during a round, preserved on return.
	_check(host.start_game(2026), "start")
	_check(not host.select_environment(Environments.Id.BUNKER), "locked during initialization")
	var world_message: Array = host.messages.filter(func(m): return m[1][0] == "world")[0][1]
	guest.roster = host.roster.duplicate()
	guest._accept_world(world_message)
	_check(guest.world != null and guest.world.digest() == host.world.digest(), "seed and digest agree")
	guest._handle_control_message(1, ["environment", Environments.Id.BUNKER])
	_check(guest.environment_id() == Environments.Id.WOODS, "guest ignores changes mid-round")
	host._return_round("test", Time.get_ticks_msec())
	guest._clear_round()
	_check(host.environment_id() == Environments.Id.WOODS and guest._selected_environment == Environments.Id.WOODS,
		"selection preserved in lobby")
	host.free()
	guest.free()

	# Normal production & Solo Practice availability across all three maps.
	var production := _fixture(true, false)
	var normal_guest := _fixture(false, false)
	for id: int in [Environments.Id.FACILITY, Environments.Id.BUNKER, Environments.Id.WOODS]:
		_check(Environments.profile(id).released and Environments.allows(id), "released %d" % id)
		production.messages.clear()
		_check(production.select_environment(id), "available in normal mode %d" % id)
		if id != Environments.DEFAULT:
			normal_guest._handle_control_message(1, production.messages[0][1])
		else:
			normal_guest._selected_environment = Environments.DEFAULT
		_check(normal_guest.environment_id() == id, "normal client receives %d" % id)
	# Solo Practice (1 player, development=false) can also pick any environment.
	production.development = true
	production.roster = {1: "Solo"}
	for id: int in [Environments.Id.FACILITY, Environments.Id.BUNKER, Environments.Id.WOODS]:
		_check(production.select_environment(id), "Solo Practice can pick %d" % id)
	normal_guest.free()
	production.free()

	var main := Main.instantiate()
	root.add_child(main)
	var panel = main._interface.environment_select
	_check(panel.cards.size() == 3, "three map cards present")
	panel.show_state(Environments.DEFAULT, true, false)
	_check(not panel.cards[0].disabled and not panel.cards[1].disabled and not panel.cards[2].disabled, "all three cards selectable in normal play")
	for id: int in panel.states:
		var text: String = panel.states[id].text.to_lower()
		_check("preview" not in text and "awaiting" not in text and "unavailable" not in text, "no preview/unavailable label on card %d" % id)
		_check("2–10 players · 4–7 recommended" in text, "small-session range on card %d" % id)
	panel.show_state(Environments.Id.WOODS, false, false)
	_check(panel.cards[2].button_pressed and panel.cards[0].disabled and panel.cards[1].disabled and panel.cards[2].disabled, "guest cards are read-only")
	panel.show_state(Environments.Id.BUNKER, true, false)
	_check(panel.cards[1].button_pressed and not panel.cards[2].disabled, "host can pick Bunker or Woods cleanly")
	_check(not main._audio.has_audio() and main._view._laboratory._atlas == null, "headless stays isolated")
	main.free()
	print("SELECTION passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
