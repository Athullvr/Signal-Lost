extends SceneTree

const Environments = preload("res://gameplay/environment_registry.gd")
const Maze = preload("res://gameplay/maze.gd")
const Protocol = preload("res://networking/protocol.gd")
const Session = preload("res://networking/session.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Presentation = preload("res://ui/environment_presentation.gd")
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

func _run() -> void:
	_check(Environments.profile(-1) == null and Environments.profile(3) == null, "unknown environment IDs")
	_check(Maze.defaults(4) == Maze.defaults(4, Environments.Id.FACILITY), "legacy default is Facility")
	_check(Maze.defaults(0).is_empty() and Maze.defaults(11).is_empty(), "roster range bounded")
	var settings := Maze.defaults(4, Environments.Id.WOODS)
	_check(Maze.generate(2026, Maze.VERSION + 1, settings) == null, "incompatible generator rejected")
	settings.width += 2
	_check(not Maze.valid_config(settings), "preview requires canonical settings")
	settings = Maze.defaults(4)
	settings.theme = 999
	_check(not Maze.valid_config(settings), "invalid theme rejected")
	_check(Environments.allows(Environments.Id.FACILITY) and Environments.allows(Environments.Id.BUNKER)
		and Environments.allows(Environments.Id.WOODS), "all three environments publicly enabled")
	_check(Maze.generate(0, Maze.VERSION, Maze.defaults(4)).digest() ==
		"c5a5639d76847700fdb40efa6a41fc6b917126614840f24d30660386c6ea2a14", "Facility frozen digest")
	var facility := Presentation.profile(Environments.Id.FACILITY)
	_check(ResourceLoader.exists(facility.atlas, "Texture2D") and ResourceLoader.exists(facility.landmarks, "Texture2D")
		and ResourceLoader.exists(facility.ambient_loop, "AudioStream"), "Facility local presentation assets registered")
	_check(ResourceLoader.exists(Presentation.profile(Environments.Id.WOODS).atlas, "Texture2D")
		and Environments.profile(Environments.Id.WOODS).released, "Woods bank present and released")
	_test_generation()
	_test_small_rosters()
	_test_wire()
	var scene := Main.instantiate()
	root.add_child(scene)
	_check(scene._view._laboratory._atlas == null and scene._view._effects == null and not scene._audio.has_audio(),
		"headless presentation allocates no atlas, effects or audio")
	scene.free()
	print("MULTI ENVIRONMENT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_generation() -> void:
	for id: int in [Environments.Id.BUNKER, Environments.Id.WOODS]:
		var doors := 0
		var single_relays := 0
		for players in range(4, 11):
			var settings := Maze.defaults(players, id)
			# Three benchmark bands have 100 pinned seeds. Intermediate counts
			# exercise the spawn constraints with ten each.
			for seed in range(100 if players in [4, 7, 10] else 10):
				var map: Maze = Maze.generate(seed, Maze.VERSION, settings)
				var label := "id=%d players=%d seed=%d" % [id, players, seed]
				_check(map != null and map.valid_layout(), "valid connected grid " + label)
				if map == null:
					continue
				var desc := SignalRound.build_descriptor(map)
				_check(SignalRound.validate_descriptor(map, desc), "valid shared objectives and shortcut " + label)
				doors += int(desc.get("door_cell", -1) >= 0)
				if not desc.is_empty():
					single_relays += int(not desc.stations.back().is_relay)
				if seed == 0 or seed == 9:
					var second: Maze = Maze.generate(seed, Maze.VERSION, settings)
					_check(second != null and map.digest() == second.digest(), "deterministic digest " + label)
			var probe: Maze = Maze.generate(2026, Maze.VERSION, settings)
			var lab: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(players))
			_check(probe != null and probe.tiles != lab.tiles and probe.digest() != lab.digest(), "layout differs from Facility")
		print("PREVIEW id=%d layouts=340 doors=%d single_pad_relays=%d" % [id, doors, single_relays])

func _test_small_rosters() -> void:
	for players: int in [2, 3]:
		for id: int in [Environments.Id.FACILITY, Environments.Id.BUNKER, Environments.Id.WOODS]:
			for seed: int in [0, 9, 42, 2026, Maze.MAX_SEED]:
				var label := "environment %d, %d players, seed %d" % [id, players, seed]
				var config := Maze.defaults(players, id)
				var map: Maze = Maze.generate(seed, Maze.VERSION, config)
				var repeat: Maze = Maze.generate(seed, Maze.VERSION, config)
				_check(map != null and repeat != null and map.valid_layout() and map.spawns.size() == players
					and map.digest() == repeat.digest(), "deterministic small session: " + label)
				if map == null:
					continue
				var descriptor := SignalRound.build_descriptor(map)
				_check(SignalRound.validate_descriptor(map, descriptor) and descriptor.required == 3
					and descriptor.stations.back().is_relay, "three fragments and cooperative relay: " + label)

func _fixture(hosting: bool, preview: bool) -> LocalSession:
	var node := LocalSession.new()
	node.complete_mode = true
	node.hunter_mode = true
	node.allow_environment_previews = preview
	node.hosting = hosting
	node.admitted = true
	node.local_id = 1 if hosting else 2
	node.roster = {1: "Host", 2: "Crew", 3: "Crew 3", 4: "Crew 4"}
	return node

func _test_wire() -> void:
	for id: int in [Environments.Id.FACILITY, Environments.Id.BUNKER, Environments.Id.WOODS]:
		var host := _fixture(true, true)
		var guest := _fixture(false, true)
		var normal := _fixture(false, false)
		_check(not guest.select_environment(id), "client cannot select")
		var picked := host.select_environment(id)
		host.messages.clear() # lobby selection notices precede world init
		_check(picked and host.start_game(2026), "host selects and starts")
		_check(not host.select_environment(Environments.Id.FACILITY), "selection frozen from world init")
		var init: Array = host.messages[0][1]
		_check(init.size() == 8 and init[4].theme == id and host._wire_version() == Protocol.COMPLETE_VERSION,
			"environment reuses v4 world config slot")
		print("INIT environment=%d players=4 serialized_bytes=%d" % [id, var_to_bytes(init).size()])
		normal._accept_world(init)
		_check(normal.world != null and normal.world.digest() == host.world.digest() and normal.environment_id() == id,
			"normal guest reconstructs host-selected environment %d" % id)
		var invalid := init.duplicate(true)
		invalid[4]["theme"] = 999
		var invalid_guest := _fixture(false, false)
		invalid_guest._accept_world(invalid)
		_check(invalid_guest.world == null and "Unsupported environment" in str(invalid_guest.messages[0][1][3]),
			"invalid environment id rejected cleanly")
		invalid_guest.free()
		guest._accept_world(init)
		_check(guest.world != null and guest.world.digest() == host.world.digest() and guest.environment_id() == id,
			"guest reconstructs host-selected digest")
		_check(host.round_state.phase == Session.RoundState.Phase.WORLD_INITIALIZATION, "ack barrier waiting")
		host._accept_map_ack(2, guest.messages[0][1], Time.get_ticks_msec())
		for peer in [3, 4]:
			host._accept_map_ack(peer, guest.messages[0][1], Time.get_ticks_msec())
		_check(host.round_state.phase == Session.RoundState.Phase.COUNTDOWN, "matching descriptor digest releases ack barrier")
		var now := Time.get_ticks_msec()
		var state := host.signal_round
		guest._receive_complete_control(host._complete_checkpoint(now, true))
		_check(guest.complete_ready and guest.descriptor_digest == host.descriptor_digest, "checkpoint agrees with selected descriptor")
		if state.door_cell >= 0:
			state.start_active(now)
			var edit := state.try_door_mutation(host.hunter, host.positions, 1, now + state.door_open_ms)
			_check(not edit.is_empty(), "same shortcut authority on selected environment")
			host.map_revision = state.map_revision
			host.map_digest_current = host.world.digest()
			guest._receive_complete_control(host._complete_checkpoint(now + state.door_open_ms, false))
			_check(guest.map_revision == host.map_revision and guest.world.digest() == host.world.digest(),
				"checkpoint recovers selected environment after door mutation")
		host.playing = true
		host.direction = Vector2.RIGHT
		host.sprint = true
		var packet: PackedByteArray = host._input_packet()
		_check(packet.size() == 20 and packet == Protocol.stamp_round(
			Protocol.input_packet(0, Vector2.RIGHT, true), host.round_state.id), "v4 input packet unchanged")
		var snapshot := Protocol.stamp_round(Protocol.append_hunter(
			Protocol.snapshot_packet(0, 1, 1, host.positions, {}), host.hunter.position, 0), host.round_state.id)
		_check(snapshot.size() == 96, "v4 snapshot payload unchanged for four actors")
		guest.free()
		normal.free()
		host.free()
