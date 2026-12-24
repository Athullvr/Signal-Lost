extends Node

var peer := ENetMultiplayerPeer.new()
var expected_clients := 1
var seen := {}
var completed := {}
var disconnected := 0
var got_ordered := false
var got_pong := false
var finishing := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("SMOKE script_ok display=%s renderer=%s" % [
			DisplayServer.get_name(), RenderingServer.get_current_rendering_method()])
		get_tree().quit()
		return
	if args.size() != 5 or args[0] not in ["host", "client"]:
		finish(2, "usage: host|client address port expected_clients timeout_seconds")
		return
	var port := args[2].to_int()
	expected_clients = args[3].to_int()
	var timeout := args[4].to_float()
	if port < 1 or port > 65535 or expected_clients < 1 or expected_clients > 9 or timeout <= 0:
		finish(2, "invalid port, client count or timeout")
		return
	if args[0] == "host":
		peer.set_bind_ip(args[1])
		var error := peer.create_server(port, expected_clients, 2)
		if error != OK:
			finish(3, "server_create_failed error=%s port=%s" % [error, port])
			return
		multiplayer.peer_disconnected.connect(on_peer_disconnected)
		multiplayer.multiplayer_peer = peer
		print("SMOKE ready port=%s peer=1" % port)
	else:
		var error := peer.create_client(args[1], port, 2)
		if error != OK:
			finish(4, "client_create_failed error=%s" % error)
			return
		multiplayer.connected_to_server.connect(on_connected)
		multiplayer.connection_failed.connect(func(): finish(5, "connection_failed"))
		multiplayer.server_disconnected.connect(func():
			if got_ordered and got_pong:
				finish(0, "client_disconnected")
			else:
				finish(7, "unexpected_server_disconnect"))
		multiplayer.multiplayer_peer = peer
	get_tree().create_timer(timeout).timeout.connect(func(): finish(6, "deadline_exceeded"))

func on_connected() -> void:
	print("SMOKE connected peer=%s" % multiplayer.get_unique_id())
	ping.rpc_id(1, multiplayer.get_unique_id())
	ordered_ping.rpc_id(1, 42)

@rpc("any_peer", "call_remote", "reliable", 1)
func ping(claimed_id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or sender <= 1 or sender != claimed_id or seen.has(sender):
		finish(7, "invalid_peer_identity")
		return
	seen[sender] = true
	pong.rpc_id(sender, sender)

@rpc("authority", "call_remote", "reliable", 1)
func pong(peer_id: int) -> void:
	if peer_id != multiplayer.get_unique_id():
		finish(7, "invalid_pong")
		return
	got_pong = true
	maybe_complete()

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func ordered_ping(value: int) -> void:
	if multiplayer.is_server() and value == 42:
		ordered_pong.rpc_id(multiplayer.get_remote_sender_id(), value)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func ordered_pong(value: int) -> void:
	got_ordered = value == 42
	maybe_complete()

func maybe_complete() -> void:
	if got_ordered and got_pong:
		print("SMOKE reliable_and_ordered_ok")
		complete.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable", 1)
func complete() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not seen.has(sender):
		finish(7, "invalid_completion")
		return
	completed[sender] = true
	peer.get_peer(sender).peer_disconnect_later()

func on_peer_disconnected(peer_id: int) -> void:
	if not completed.has(peer_id):
		finish(7, "unexpected_peer_disconnect")
		return
	disconnected += 1
	print("SMOKE peer_disconnected peer=%s" % peer_id)
	if disconnected == expected_clients:
		finish.call_deferred(0, "host_shutdown")

func finish(code: int, reason: String) -> void:
	if finishing:
		return
	finishing = true
	print("SMOKE result code=%s reason=%s" % [code, reason])
	if code != 0:
		printerr("Smoke failed: ", reason)
	peer.close()
	get_tree().quit(code)
