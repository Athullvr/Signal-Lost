extends RefCounted
class_name LanDiscovery

## Zero-infrastructure UDP LAN discovery for Signal Lost lobbies.
## Uses client-initiated broadcast probes on UDP 31854 with rate-limited
## unicast host replies so multiple local clients never contend for a fixed
## client port and stateful firewalls permit replies automatically.

const Environments = preload("res://gameplay/environment_registry.gd")

const DISCOVERY_PORT := 31854
const PROTOCOL_VERSION := 1
const REQ_MAGIC := "SLDR"
const RESP_MAGIC := "SLDA"
const REQ_BYTES := 12
const RESP_MIN_BYTES := 27
const RESP_MAX_BYTES := 96
const MAX_NAME_BYTES := 48
const PROBE_INTERVAL_MS := 1200
const STALE_SESSION_MS := 4000
const HOST_REPLY_COOLDOWN_MS := 350
const GLOBAL_MAX_REPLIES_PER_SEC := 12
const MAX_RATE_ENTRIES := 32

enum LobbyState {
	OPEN = 0,
	FULL = 1,
	IN_GAME = 2,
	CLOSING = 3,
}

var discovery_port := DISCOVERY_PORT
var enabled := false

var _host_udp: PacketPeerUDP
var _client_udp: PacketPeerUDP
var _host_session_id := 0
var _host_info := {}
var _host_error := ""
var _reply_times := {}
var _global_window_ms := 0
var _global_replies := 0

var _sessions := {} # session_id (int) -> Dictionary
var _probes := {} # nonce (int) -> sent_ms (int)
var _next_probe_ms := 0
var _last_poll_bytes_tx := 0
var _last_poll_bytes_rx := 0
var _total_bytes_tx := 0
var _total_bytes_rx := 0
var _total_packets_tx := 0
var _total_packets_rx := 0

static func build_request(nonce: int) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(REQ_BYTES)
	var magic := REQ_MAGIC.to_ascii_buffer()
	for i in range(4):
		buf[i] = magic[i]
	buf[4] = PROTOCOL_VERSION
	buf[5] = 0
	buf[6] = 0
	buf[7] = 0
	buf.encode_u32(8, nonce & 0xffffffff)
	return buf

static func parse_request(data: PackedByteArray) -> Dictionary:
	if data.size() != REQ_BYTES:
		return {}
	if data.slice(0, 4).get_string_from_ascii() != REQ_MAGIC:
		return {}
	if data[4] != PROTOCOL_VERSION:
		return {}
	return {"version": int(data[4]), "nonce": data.decode_u32(8)}

static func build_response(info: Dictionary, nonce: int) -> PackedByteArray:
	var host_name := str(info.get("host_name", "")).strip_edges()
	var name_bytes := host_name.to_utf8_buffer()
	if name_bytes.is_empty():
		name_bytes = "Host".to_utf8_buffer()
	if name_bytes.size() > MAX_NAME_BYTES:
		name_bytes = name_bytes.slice(0, MAX_NAME_BYTES)
	var buf := PackedByteArray()
	buf.resize(26 + name_bytes.size())
	var magic := RESP_MAGIC.to_ascii_buffer()
	for i in range(4):
		buf[i] = magic[i]
	buf[4] = PROTOCOL_VERSION
	buf[5] = clampi(int(info.get("state", LobbyState.OPEN)), 0, LobbyState.CLOSING)
	buf.encode_u16(6, clampi(int(info.get("port", 31853)), 1, 65535))
	buf.encode_u16(8, clampi(int(info.get("wire_version", 5)), 1, 65535))
	buf[10] = clampi(int(info.get("environment", 0)), 0, 255)
	buf[11] = clampi(int(info.get("players", 1)), 0, 255)
	buf[12] = clampi(int(info.get("capacity", 10)), 1, 255)
	buf[13] = name_bytes.size()
	buf.encode_u32(14, nonce & 0xffffffff)
	buf.encode_u64(18, int(info.get("session_id", 1)))
	for i in range(name_bytes.size()):
		buf[26 + i] = name_bytes[i]
	return buf

static func parse_response(data: PackedByteArray, source_ip: String, now_ms: int) -> Dictionary:
	if data.size() < RESP_MIN_BYTES or data.size() > RESP_MAX_BYTES:
		return {}
	if not source_ip.is_valid_ip_address():
		return {}
	if data.slice(0, 4).get_string_from_ascii() != RESP_MAGIC:
		return {}
	if data[4] != PROTOCOL_VERSION:
		return {}
	var state := int(data[5])
	if state > LobbyState.CLOSING:
		return {}
	var game_port := data.decode_u16(6)
	var wire := data.decode_u16(8)
	var env_id := int(data[10])
	var players := int(data[11])
	var capacity := int(data[12])
	var name_len := int(data[13])
	if game_port < 1 or wire < 1 or capacity < 1 or players > capacity:
		return {}
	if Environments.profile(env_id) == null:
		return {}
	if name_len < 1 or name_len > MAX_NAME_BYTES or 26 + name_len != data.size():
		return {}
	var host_name := data.slice(26, 26 + name_len).get_string_from_utf8().strip_edges()
	if host_name.is_empty() or host_name.length() > 24:
		return {}
	for i in range(host_name.length()):
		var ch := host_name.unicode_at(i)
		if ch < 32 or ch == 127:
			return {}
	return {
		"session_id": data.decode_u64(18),
		"host_name": host_name,
		"ip": source_ip,
		"port": game_port,
		"wire_version": wire,
		"environment": env_id,
		"players": players,
		"capacity": capacity,
		"state": state,
		"nonce": data.decode_u32(14),
		"seen_ms": now_ms,
	}

static func is_rfc1918(ip: String) -> bool:
	var parts := ip.split(".")
	if parts.size() != 4 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return false
	var a := parts[0].to_int()
	var b := parts[1].to_int()
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31)

static func is_local_discovery_peer(ip: String) -> bool:
	var clean := ip.strip_edges()
	if not clean.is_valid_ip_address():
		return false
	if clean.contains(":"):
		var lower := clean.to_lower()
		return lower == "::1" or lower.begins_with("fe80:") or lower.begins_with("fc") or lower.begins_with("fd")
	return clean.begins_with("127.") or clean.begins_with("169.254.") or is_rfc1918(clean)

static func broadcast_targets(local_addresses: PackedStringArray, include_loopback := false, subnet_masks := {}) -> PackedStringArray:
	var targets := PackedStringArray(["255.255.255.255"])
	for raw in local_addresses:
		var ip := raw.strip_edges()
		var parts := ip.split(".")
		if parts.size() != 4 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_int() or not parts[3].is_valid_int():
			continue
		if not is_rfc1918(ip):
			# Godot's IP API does not expose netmasks; skip public/CGNAT ranges and only apply /24 fallback to RFC1918 LANs.
			continue
		var directed := ""
		if subnet_masks.has(ip):
			var mask_parts := str(subnet_masks[ip]).split(".")
			if mask_parts.size() == 4 and mask_parts[0].is_valid_int() and mask_parts[1].is_valid_int() and mask_parts[2].is_valid_int() and mask_parts[3].is_valid_int():
				var octets := PackedStringArray()
				for i in range(4):
					var host_b := parts[i].to_int() & 0xFF
					var mask_b := mask_parts[i].to_int() & 0xFF
					octets.append(str((host_b & mask_b) | ((~mask_b) & 0xFF)))
				directed = ".".join(octets)
		if directed.is_empty():
			directed = "%d.%d.%d.255" % [parts[0].to_int(), parts[1].to_int(), parts[2].to_int()]
		if not targets.has(directed):
			targets.append(directed)
	if include_loopback and not targets.has("127.0.0.1"):
		targets.append("127.0.0.1")
	return targets

func start_host(info: Dictionary) -> bool:
	stop_host()
	_host_error = ""
	if not enabled:
		return false
	var udp := PacketPeerUDP.new()
	var err := udp.bind(discovery_port, "*")
	if err != OK:
		_host_error = "LAN discovery port %d busy (%s); direct IP join still works." % [discovery_port, error_string(err)]
		return false
	_host_udp = udp
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_host_session_id = (rng.randi() << 32) | rng.randi()
	if _host_session_id == 0:
		_host_session_id = 1
	_host_info = info.duplicate()
	_host_info["session_id"] = _host_session_id
	_reply_times.clear()
	return true

func update_host(info: Dictionary) -> void:
	if _host_udp == null:
		return
	for k in info:
		_host_info[k] = info[k]
	_host_info["session_id"] = _host_session_id

func stop_host() -> void:
	if _host_udp != null:
		_host_udp.close()
		_host_udp = null
	_host_info.clear()
	_reply_times.clear()
	_global_window_ms = 0
	_global_replies = 0

func host_active() -> bool:
	return _host_udp != null

func host_error() -> String:
	return _host_error

func poll_host(now_ms: int) -> void:
	if _host_udp == null:
		return
	var processed := 0
	while _host_udp.get_available_packet_count() > 0 and processed < 32:
		processed += 1
		var pkt := _host_udp.get_packet()
		var src_ip := _host_udp.get_packet_ip()
		var src_port := _host_udp.get_packet_port()
		_total_packets_rx += 1
		_total_bytes_rx += pkt.size()
		var req := parse_request(pkt)
		if req.is_empty() or src_port < 1 or not is_local_discovery_peer(src_ip):
			continue
		if not _allow_host_reply(src_ip, now_ms):
			continue
		var reply := build_response(_host_info, int(req.nonce))
		_host_udp.set_dest_address(src_ip, src_port)
		if _host_udp.put_packet(reply) == OK:
			_total_packets_tx += 1
			_total_bytes_tx += reply.size()

func _allow_host_reply(src_ip: String, now_ms: int) -> bool:
	if now_ms - _global_window_ms >= 1000:
		_global_window_ms = now_ms
		_global_replies = 0
	if _global_replies >= GLOBAL_MAX_REPLIES_PER_SEC:
		return false
	if _reply_times.has(src_ip) and now_ms - int(_reply_times[src_ip]) < HOST_REPLY_COOLDOWN_MS:
		return false
	for k in _reply_times.keys():
		if now_ms - int(_reply_times[k]) >= HOST_REPLY_COOLDOWN_MS * 4:
			_reply_times.erase(k)
	if _reply_times.size() >= MAX_RATE_ENTRIES:
		var oldest_ip := ""
		var oldest_ms := now_ms
		for k in _reply_times:
			if int(_reply_times[k]) <= oldest_ms:
				oldest_ms = int(_reply_times[k])
				oldest_ip = str(k)
		if not oldest_ip.is_empty():
			_reply_times.erase(oldest_ip)
	_reply_times[src_ip] = now_ms
	_global_replies += 1
	return true

func start_scan(now_ms := 0) -> bool:
	stop_scan()
	if not enabled:
		return false
	var udp := PacketPeerUDP.new()
	var err := udp.bind(0, "*")
	if err != OK:
		return false
	udp.set_broadcast_enabled(true)
	_client_udp = udp
	_sessions.clear()
	_probes.clear()
	_next_probe_ms = now_ms
	return true

func stop_scan() -> void:
	if _client_udp != null:
		_client_udp.close()
		_client_udp = null
	_sessions.clear()
	_probes.clear()
	_next_probe_ms = 0

func scanning() -> bool:
	return _client_udp != null

func refresh_scan(now_ms: int) -> void:
	_next_probe_ms = now_ms

func poll_scan(now_ms: int, include_loopback := true) -> bool:
	var changed := false
	if _client_udp == null:
		return false
	if now_ms >= _next_probe_ms:
		_send_probe(now_ms, include_loopback)
		_next_probe_ms = now_ms + PROBE_INTERVAL_MS
	var processed := 0
	while _client_udp.get_available_packet_count() > 0 and processed < 64:
		processed += 1
		var pkt := _client_udp.get_packet()
		var src_ip := _client_udp.get_packet_ip()
		_total_packets_rx += 1
		_total_bytes_rx += pkt.size()
		var parsed := parse_response(pkt, src_ip, now_ms)
		if parsed.is_empty():
			continue
		if _apply_discovered(parsed, now_ms):
			changed = true
	for sid in _sessions.keys():
		if now_ms - int(_sessions[sid].seen_ms) >= STALE_SESSION_MS:
			_sessions.erase(sid)
			changed = true
	for nonce in _probes.keys():
		if now_ms - int(_probes[nonce]) >= STALE_SESSION_MS:
			_probes.erase(nonce)
	return changed

func _send_probe(now_ms: int, include_loopback: bool) -> void:
	var nonce := (now_ms ^ randi()) & 0xffffffff
	if nonce == 0:
		nonce = 1
	_probes[nonce] = now_ms
	var pkt := build_request(nonce)
	for target in broadcast_targets(IP.get_local_addresses(), include_loopback):
		_client_udp.set_dest_address(target, discovery_port)
		if _client_udp.put_packet(pkt) == OK:
			_total_packets_tx += 1
			_total_bytes_tx += pkt.size()

func _apply_discovered(entry: Dictionary, now_ms: int) -> bool:
	var sid := int(entry.session_id)
	if int(entry.state) == LobbyState.CLOSING:
		return _sessions.erase(sid)
	var prev: Dictionary = _sessions.get(sid, {})
	var nonce := int(entry.nonce)
	if _probes.has(nonce) and (not prev.has("probe_rtt_ms") or nonce != int(prev.get("nonce", 0))):
		entry["probe_rtt_ms"] = maxi(0, now_ms - int(_probes[nonce]))
	elif prev.has("probe_rtt_ms"):
		entry["probe_rtt_ms"] = prev["probe_rtt_ms"]
	_sessions[sid] = entry
	if prev.is_empty():
		return true
	return (
		str(prev.get("host_name", "")) != str(entry.host_name)
		or str(prev.get("ip", "")) != str(entry.ip)
		or int(prev.get("port", 0)) != int(entry.port)
		or int(prev.get("wire_version", 0)) != int(entry.wire_version)
		or int(prev.get("environment", -1)) != int(entry.environment)
		or int(prev.get("players", -1)) != int(entry.players)
		or int(prev.get("capacity", -1)) != int(entry.capacity)
		or int(prev.get("state", -1)) != int(entry.state)
	)

func sessions() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for sid in _sessions:
		list.append(_sessions[sid].duplicate())
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.state) != int(b.state):
			return int(a.state) < int(b.state)
		return str(a.host_name).nocasecmp_to(str(b.host_name)) < 0
	)
	return list

func metrics() -> Dictionary:
	return {
		"tx_bytes": _total_bytes_tx,
		"rx_bytes": _total_bytes_rx,
		"tx_packets": _total_packets_tx,
		"rx_packets": _total_packets_rx,
	}

func shutdown() -> void:
	stop_host()
	stop_scan()
