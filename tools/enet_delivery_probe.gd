extends SceneTree

# Controlled A/B of the host's ENet initialization with six guests over loopback.
# Each guest sends 20 B unreliable-ordered inputs at 30 Hz on channel 1; the host
# broadcasts 144 B snapshots at 20 Hz on channel 2 and a reliable event at 2 Hz on
# channel 3. Sequences are counted at the receiver.
#   godot --headless --path . --script tools/enet_delivery_probe.gd

const GUESTS := 6
const SECONDS := 10.0

func _initialize() -> void:
	_run.call_deferred()

func _send(peer: ENetMultiplayerPeer, target: int, channel: int, mode: int, size: int, sequence: int) -> bool:
	var data := PackedByteArray()
	data.resize(size)
	data.encode_u32(0, sequence)
	data.encode_u8(4, channel)
	peer.set_target_peer(target)
	peer.transfer_channel = channel
	peer.transfer_mode = mode
	return peer.put_packet(data) == OK

func _drain(peer: ENetMultiplayerPeer, seen: Dictionary) -> void:
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var channel := peer.get_packet_channel()
		var data := peer.get_packet()
		var key := "%d:%d" % [from, data.decode_u8(4)]
		var row: Array = seen.get_or_add(key, [0, 0, 0]) # received, accepted, latest
		row[0] += 1
		if channel == data.decode_u8(4) and data.decode_u32(0) > row[2]:
			row[1] += 1
			row[2] = data.decode_u32(0)

func _total(seen: Dictionary, channel: int, column: int) -> int:
	var sum := 0
	for key: String in seen:
		if key.ends_with(":%d" % channel):
			sum += seen[key][column]
	return sum

func _run() -> void:
	Engine.max_fps = 60
	var port := 31940
	for trial in range(3):
		for variant in ["defective", "corrected"]:
			port += 1
			var server := ENetMultiplayerPeer.new()
			server.set_bind_ip("127.0.0.1")
			if variant == "defective":
				server.create_server(port, 9, 3)
			else:
				server.create_server(port, 9)
				server.host.channel_limit(5)
			var guests: Array[ENetMultiplayerPeer] = []
			for index in range(GUESTS):
				var guest := ENetMultiplayerPeer.new()
				guest.create_client("127.0.0.1", port, 3)
				guests.append(guest)
			var deadline := Time.get_ticks_msec() + 3000
			while guests.any(func(g): return g.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED) and Time.get_ticks_msec() < deadline:
				server.poll()
				for guest in guests:
					guest.poll()
				await process_frame
			var settle := Time.get_ticks_msec() + 300 # let the host see every CONNECT
			while Time.get_ticks_msec() < settle:
				server.poll()
				for guest in guests:
					guest.poll()
				await process_frame
			var channels := guests.map(func(g): return g.get_peer(1).get_channels())
			var at_host := {}
			var at_guest: Array[Dictionary] = []
			var sent := {1: 0, 2: 0, 3: 0}
			for index in range(GUESTS):
				at_guest.append({})
			var lowest := 32
			var frame := 0
			var start := Time.get_ticks_usec()
			# 60 fps frames: input every 2nd, snapshot every 3rd, event every 30th.
			while frame < int(SECONDS * 60):
				_drain(server, at_host)
				for index in range(GUESTS):
					_drain(guests[index], at_guest[index])
					lowest = mini(lowest, int(guests[index].get_peer(1).get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE_LIMIT)))
				if frame % 2 == 0:
					for guest in guests:
						sent[1] += int(_send(guest, 1, 1, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, 20, frame / 2 + 1))
				if frame % 3 == 0:
					_send(server, 0, 2, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, 144, frame / 3 + 1)
					sent[2] += GUESTS
				if frame % 30 == 0:
					_send(server, 0, 3, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 60, frame / 30 + 1)
					sent[3] += GUESTS
				frame += 1
				await process_frame
			var drain_until := Time.get_ticks_msec() + 1500
			while Time.get_ticks_msec() < drain_until:
				_drain(server, at_host)
				for index in range(GUESTS):
					_drain(guests[index], at_guest[index])
				await process_frame
			var row := {"variant": variant, "trial": trial + 1, "seconds": (Time.get_ticks_usec() - start) / 1e6,
				"negotiated_channels": channels, "host_max_channels": server.host.get_max_channels(),
				"lowest_throttle_limit": lowest, "input_submitted": sent[1],
				"input_received": _total(at_host, 1, 0), "input_accepted": _total(at_host, 1, 1)}
			for channel in [2, 3]:
				var name := "snapshot" if channel == 2 else "reliable"
				row[name + "_submitted"] = sent[channel]
				row[name + "_received"] = 0
				row[name + "_accepted"] = 0
				for seen in at_guest:
					row[name + "_received"] += _total(seen, channel, 0)
					row[name + "_accepted"] += _total(seen, channel, 1)
			print("PROBE ", JSON.stringify(row))
			for guest in guests:
				guest.close()
			server.close()
			await create_timer(0.3).timeout
	quit()
