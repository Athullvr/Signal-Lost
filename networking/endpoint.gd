extends RefCounted
class_name Endpoint

## Offline endpoint parser and reversible, CRC-16 checksummed connection codes.
## Connection codes encode version, address family, IP address, and UDP port
## for accidental-typo detection; they provide no encryption, authentication,
## NAT traversal, or firewall bypass.

const CODE_PREFIX := "SL1-"
const CODE_VERSION := 1
const MAX_INPUT_LENGTH := 128
const DEFAULT_PORT := 31853
const BASE32_ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

enum Family {
	IPV4 = 1,
	IPV6 = 2,
}

static func crc16_ccitt(data: PackedByteArray) -> int:
	var crc := 0xFFFF
	for b in data:
		crc ^= (int(b) << 8)
		for _i in range(8):
			if (crc & 0x8000) != 0:
				crc = ((crc << 1) ^ 0x1021) & 0xFFFF
			else:
				crc = (crc << 1) & 0xFFFF
	return crc

static func _base32_encode(data: PackedByteArray) -> String:
	var out := ""
	var buffer := 0
	var bits := 0
	for b in data:
		buffer = (buffer << 8) | int(b)
		bits += 8
		while bits >= 5:
			bits -= 5
			out += BASE32_ALPHABET[(buffer >> bits) & 0x1F]
	if bits > 0:
		out += BASE32_ALPHABET[(buffer << (5 - bits)) & 0x1F]
	return out

static func _base32_decode(text: String) -> PackedByteArray:
	var out := PackedByteArray()
	var buffer := 0
	var bits := 0
	for i in range(text.length()):
		var idx := BASE32_ALPHABET.find(text[i])
		if idx < 0:
			return PackedByteArray()
		buffer = (buffer << 5) | idx
		bits += 5
		if bits >= 8:
			bits -= 8
			out.append((buffer >> bits) & 0xFF)
	return out

static func _ipv4_to_bytes(ip: String) -> PackedByteArray:
	var parts := ip.split(".")
	if parts.size() != 4:
		return PackedByteArray()
	var out := PackedByteArray()
	for p in parts:
		if not p.is_valid_int():
			return PackedByteArray()
		var v := p.to_int()
		if v < 0 or v > 255 or str(v) != p:
			return PackedByteArray()
		out.append(v)
	return out

static func _ipv6_to_bytes(ip: String) -> PackedByteArray:
	var clean := ip
	var pct := clean.find("%")
	if pct >= 0:
		return PackedByteArray()
	var halves := clean.split("::", false)
	if clean.count("::") > 1:
		return PackedByteArray()
	var left: Array[int] = []
	var right: Array[int] = []
	if clean.contains("::"):
		var parts := clean.split("::", true)
		if parts.size() != 2:
			return PackedByteArray()
		if not parts[0].is_empty():
			for seg in parts[0].split(":"):
				if not _parse_hextet(seg, left):
					return PackedByteArray()
		if not parts[1].is_empty():
			for seg in parts[1].split(":"):
				if not _parse_hextet(seg, right):
					return PackedByteArray()
		var zeros := 8 - left.size() - right.size()
		if zeros < 1:
			return PackedByteArray()
		for _i in range(zeros):
			left.append(0)
		left.append_array(right)
	else:
		for seg in clean.split(":"):
			if not _parse_hextet(seg, left):
				return PackedByteArray()
	if left.size() != 8:
		return PackedByteArray()
	var out := PackedByteArray()
	for word in left:
		out.append((word >> 8) & 0xFF)
		out.append(word & 0xFF)
	return out

static func _parse_hextet(seg: String, dst: Array[int]) -> bool:
	if seg.is_empty() or seg.length() > 4:
		return false
	for i in range(seg.length()):
		var c := seg.unicode_at(i)
		var is_hex := (c >= 48 and c <= 57) or (c >= 65 and c <= 70) or (c >= 97 and c <= 102)
		if not is_hex:
			return false
	dst.append(("0x" + seg).hex_to_int())
	return true

static func _bytes_to_ipv6(raw: PackedByteArray) -> String:
	if raw.size() != 16:
		return ""
	var words: Array[int] = []
	for i in range(8):
		words.append((int(raw[i * 2]) << 8) | int(raw[i * 2 + 1]))
	var best_start := -1
	var best_len := 0
	var cur_start := -1
	var cur_len := 0
	for i in range(8):
		if words[i] == 0:
			if cur_start < 0:
				cur_start = i
				cur_len = 1
			else:
				cur_len += 1
			if cur_len > best_len:
				best_start = cur_start
				best_len = cur_len
		else:
			cur_start = -1
			cur_len = 0
	if best_len < 2:
		best_start = -1
	var out := ""
	var i := 0
	while i < 8:
		if i == best_start:
			out += "::"
			i += best_len
		else:
			if not out.is_empty() and not out.ends_with(":"):
				out += ":"
			out += "%x" % words[i]
			i += 1
	return out

static func encode_code(ip: String, port: int) -> String:
	var clean := ip.strip_edges()
	if port < 1 or port > 65535 or not clean.is_valid_ip_address():
		return ""
	var payload := PackedByteArray()
	payload.append(CODE_VERSION)
	if clean.contains(":"):
		var v6 := _ipv6_to_bytes(clean)
		if v6.size() != 16:
			return ""
		payload.append(Family.IPV6)
		payload.append_array(v6)
	else:
		var v4 := _ipv4_to_bytes(clean)
		if v4.size() != 4:
			return ""
		payload.append(Family.IPV4)
		payload.append_array(v4)
	payload.append((port >> 8) & 0xFF)
	payload.append(port & 0xFF)
	var sum := crc16_ccitt(payload)
	payload.append((sum >> 8) & 0xFF)
	payload.append(sum & 0xFF)
	var b32 := _base32_encode(payload)
	var grouped := ""
	for idx in range(0, b32.length(), 4):
		if not grouped.is_empty():
			grouped += "-"
		grouped += b32.substr(idx, 4)
	return CODE_PREFIX + grouped

static func decode_code(raw: String) -> Dictionary:
	var clean := raw.strip_edges().to_upper().replace(" ", "")
	if clean.length() > MAX_INPUT_LENGTH:
		return {"ok": false, "error": "Connection code is too long."}
	if not clean.begins_with("SL"):
		return {"ok": false, "error": "Connection codes must start with SL1-."}
	var dash := clean.find("-")
	var ver_str := ""
	var body := ""
	if dash >= 3:
		ver_str = clean.substr(2, dash - 2)
		body = clean.substr(dash + 1).replace("-", "")
	elif clean.length() > 3 and clean[2].is_valid_int():
		ver_str = clean.substr(2, 1)
		body = clean.substr(3).replace("-", "")
	else:
		return {"ok": false, "error": "Malformed connection code."}
	if not ver_str.is_valid_int():
		return {"ok": false, "error": "Malformed connection code version."}
	if ver_str.to_int() != CODE_VERSION:
		return {"ok": false, "error": "Unsupported connection code version (%s)." % ver_str}
	if body.is_empty():
		return {"ok": false, "error": "Connection code is empty."}
	var raw_bytes := _base32_decode(body)
	if raw_bytes.size() != 10 and raw_bytes.size() != 22:
		return {"ok": false, "error": "Invalid connection code length or characters."}
	var data_len := raw_bytes.size() - 2
	var expected_crc := (int(raw_bytes[data_len]) << 8) | int(raw_bytes[data_len + 1])
	var actual_crc := crc16_ccitt(raw_bytes.slice(0, data_len))
	if expected_crc != actual_crc:
		return {"ok": false, "error": "Connection code checksum failed — check for typos."}
	if int(raw_bytes[0]) != CODE_VERSION:
		return {"ok": false, "error": "Unsupported connection code payload version."}
	var family := int(raw_bytes[1])
	var ip := ""
	var port_offset := 0
	if family == Family.IPV4 and raw_bytes.size() == 10:
		ip = "%d.%d.%d.%d" % [int(raw_bytes[2]), int(raw_bytes[3]), int(raw_bytes[4]), int(raw_bytes[5])]
		port_offset = 6
	elif family == Family.IPV6 and raw_bytes.size() == 22:
		ip = _bytes_to_ipv6(raw_bytes.slice(2, 18))
		port_offset = 18
	else:
		return {"ok": false, "error": "Unsupported address family in connection code."}
	var port := (int(raw_bytes[port_offset]) << 8) | int(raw_bytes[port_offset + 1])
	if port < 1 or port > 65535 or not ip.is_valid_ip_address():
		return {"ok": false, "error": "Connection code contains an invalid endpoint."}
	return {"ok": true, "ip": ip, "port": port, "family": family, "source": "code"}

static func parse(raw_input: String, default_port := DEFAULT_PORT, separate_port := -1) -> Dictionary:
	if raw_input.length() > MAX_INPUT_LENGTH:
		return {"ok": false, "error": "Endpoint input is too long (max %d characters)." % MAX_INPUT_LENGTH}
	for i in range(raw_input.length()):
		var ch := raw_input.unicode_at(i)
		if ch < 32 or ch == 127:
			return {"ok": false, "error": "Endpoint contains invalid control characters."}
	var clean := raw_input.strip_edges()
	if clean.is_empty():
		return {"ok": false, "error": "Enter a host IP, IP:port, or SL1- connection code."}

	# Connection code
	if clean.to_upper().begins_with("SL"):
		var decoded := decode_code(clean)
		if not decoded.ok:
			return decoded
		if separate_port > 0 and separate_port != int(decoded.port):
			return {"ok": false, "error": "Conflicting port: code uses UDP %d, port field has %d." % [int(decoded.port), separate_port]}
		return decoded

	# Bracketed IPv6: [addr] or [addr]:port
	if clean.begins_with("["):
		var close := clean.find("]")
		if close <= 1:
			return {"ok": false, "error": "Malformed bracketed IPv6 endpoint."}
		var addr := clean.substr(1, close - 1)
		if not addr.contains(":") or not addr.is_valid_ip_address():
			return {"ok": false, "error": "Invalid IPv6 address inside brackets."}
		var tail := clean.substr(close + 1)
		var explicit_port := -1
		if not tail.is_empty():
			if not tail.begins_with(":"):
				return {"ok": false, "error": "Unexpected characters after bracketed IPv6 address."}
			var p_str := tail.substr(1)
			if not p_str.is_valid_int():
				return {"ok": false, "error": "Invalid UDP port after IPv6 address."}
			explicit_port = p_str.to_int()
			if explicit_port < 1 or explicit_port > 65535:
				return {"ok": false, "error": "UDP port must be between 1 and 65535."}
		if explicit_port > 0 and separate_port > 0 and explicit_port != separate_port:
			return {"ok": false, "error": "Conflicting ports (%d vs %d)." % [explicit_port, separate_port]}
		var final_port := explicit_port if explicit_port > 0 else (separate_port if separate_port > 0 else default_port)
		if final_port < 1 or final_port > 65535:
			return {"ok": false, "error": "UDP port must be between 1 and 65535."}
		if addr == "::":
			return {"ok": false, "error": "Enter a specific host IPv6 address, not ::."}
		return {"ok": true, "ip": addr, "port": final_port, "family": Family.IPV6, "source": "ipv6"}

	# Unbracketed IPv6 (2+ colons)
	if clean.count(":") >= 2:
		if not clean.is_valid_ip_address():
			return {"ok": false, "error": "Invalid or ambiguous IPv6 endpoint. Wrap IPv6 in brackets for ports: [addr]:port."}
		var final_port := separate_port if separate_port > 0 else default_port
		if final_port < 1 or final_port > 65535:
			return {"ok": false, "error": "UDP port must be between 1 and 65535."}
		if clean == "::":
			return {"ok": false, "error": "Enter a specific host IPv6 address, not ::."}
		return {"ok": true, "ip": clean, "port": final_port, "family": Family.IPV6, "source": "ipv6"}

	# IPv4 or IPv4:port
	var colon := clean.find(":")
	var host_ip := clean
	var explicit_v4_port := -1
	if colon >= 0:
		host_ip = clean.substr(0, colon)
		var p_str := clean.substr(colon + 1)
		if p_str.is_empty() or not p_str.is_valid_int():
			return {"ok": false, "error": "Invalid UDP port in endpoint."}
		explicit_v4_port = p_str.to_int()
		if explicit_v4_port < 1 or explicit_v4_port > 65535:
			return {"ok": false, "error": "UDP port must be between 1 and 65535."}
	if _ipv4_to_bytes(host_ip).size() != 4:
		return {"ok": false, "error": "Enter a valid IP address (IPv4, [IPv6], or SL1- code)."}
	if host_ip == "0.0.0.0":
		return {"ok": false, "error": "Enter the host's IP address, not 0.0.0.0."}
	if explicit_v4_port > 0 and separate_port > 0 and explicit_v4_port != separate_port:
		return {"ok": false, "error": "Conflicting ports (%d vs %d)." % [explicit_v4_port, separate_port]}
	var out_port := explicit_v4_port if explicit_v4_port > 0 else (separate_port if separate_port > 0 else default_port)
	if out_port < 1 or out_port > 65535:
		return {"ok": false, "error": "UDP port must be between 1 and 65535."}
	return {"ok": true, "ip": host_ip, "port": out_port, "family": Family.IPV4, "source": "ipv4"}
