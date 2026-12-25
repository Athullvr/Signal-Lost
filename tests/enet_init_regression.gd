extends SceneTree

# Production host and join paths over loopback. Fails when the host advertises the
# accidental 5 B/s inbound budget: ENet then caps the guest's send throttle.

const Session = preload("res://networking/session.gd")
const RoundState = preload("res://gameplay/round_state.gd")

const CHANNELS := 5 # two SceneMultiplayer system channels plus the game's three

var passed := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _wait(condition: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > until:
			return false
		await physics_frame
	return true

func _run() -> void:
	Engine.max_fps = 60
	var peers: Array[Session] = []
	for index in range(2):
		var holder := Node.new()
		holder.name = "peer%d" % index
		root.add_child(holder)
		set_multiplayer(SceneMultiplayer.new(), holder.get_path())
		var stub := Node.new()
		stub.name = "Main"
		holder.add_child(stub)
		var session := Session.new()
		session.name = "Session"
		session.complete_mode = true
		session.hunter_mode = true
		stub.add_child(session)
		peers.append(session)
	var host := peers[0]
	var guest := peers[1]
	guest.input_suppression = false # fixed send rate: this test measures delivery
	host.countdown_ms = 600
	_check(host.host_game("Host", "127.0.0.1", 31977, true), "host")
	_check(guest.join_game("Guest", "127.0.0.1", 31977), "join")
	_check(await _wait(func(): return guest.admitted and host.can_start(), 6), "admitted over reliable channel")
	_check(host.start_game(2026), "start")
	_check(await _wait(func(): return host.playing and guest.playing, 8), "reliable world and phase events delivered")
	var up: ENetPacketPeer = guest.peer.get_peer(1)
	var down: ENetPacketPeer = host.peer.get_peer(guest.local_id)
	_check(up.get_channels() == CHANNELS and down.get_channels() == CHANNELS,
		"negotiated channels %d/%d" % [up.get_channels(), down.get_channels()])
	_check(host.peer.host.get_max_channels() == CHANNELS, "host channel limit %d" % host.peer.host.get_max_channels())
	host.telemetry.begin(host.peer)
	guest.telemetry.begin(guest.peer)
	var first_tick := guest.tick
	var lowest := ENetPacketPeer.PACKET_THROTTLE_SCALE
	var until := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < until:
		await physics_frame
		lowest = mini(lowest, int(up.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE_LIMIT)))
	var sent := guest.telemetry.input_count
	var accepted := host.telemetry.input_count
	_check(lowest == ENetPacketPeer.PACKET_THROTTLE_SCALE, "guest throttle limit stays open (lowest %d/32)" % lowest)
	_check(sent >= 90 and accepted >= sent - 4, "inputs delivered: submitted %d accepted %d" % [sent, accepted])
	_check(guest.telemetry.snapshot_count >= 70 and guest.tick > first_tick + 180, "snapshots applied %d" % guest.telemetry.snapshot_count)
	guest.leave()
	host.leave()
	await create_timer(0.2).timeout
	print("ENET INIT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)
