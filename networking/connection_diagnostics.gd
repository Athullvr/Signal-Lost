extends RefCounted
class_name ConnectionDiagnostics

## Structured connection lifecycle, failure taxonomy, platform troubleshooting,
## and privacy-redacted local diagnostic export. Never modifies firewall/router
## settings and never transmits data externally.

enum Stage {
	IDLE = 0,
	VALIDATING_ENDPOINT = 1,
	CONNECTING_TRANSPORT = 2,
	NEGOTIATING_COMPATIBILITY = 3,
	WAITING_ADMISSION = 4,
	CONNECTED = 5,
	FAILED = 6,
	CANCELLED = 7,
}

enum Category {
	NONE = 0,
	INVALID_ENDPOINT = 1,
	UNSUPPORTED_ADDRESS_FAMILY = 2,
	CONFLICTING_PORT = 3,
	HOST_BIND_FAILED = 4,
	DISCOVERY_BIND_FAILED = 5,
	TRANSPORT_INIT_FAILED = 6,
	CONNECTION_TIMEOUT = 7,
	PROTOCOL_INCOMPATIBLE = 8,
	LOBBY_FULL = 9,
	ACTIVE_ROUND = 10,
	HOST_REJECTION = 11,
	UNEXPECTED_DISCONNECT = 12,
	INTERFACE_CHANGED = 13,
	USER_CANCELLED = 14,
}

const STAGE_LABELS := {
	Stage.IDLE: "Ready",
	Stage.VALIDATING_ENDPOINT: "Validating endpoint…",
	Stage.CONNECTING_TRANSPORT: "Connecting to host…",
	Stage.NEGOTIATING_COMPATIBILITY: "Negotiating compatibility…",
	Stage.WAITING_ADMISSION: "Waiting for lobby admission…",
	Stage.CONNECTED: "Connected",
	Stage.FAILED: "Connection failed",
	Stage.CANCELLED: "Connection cancelled",
}

const CATEGORY_NAMES := {
	Category.NONE: "NONE",
	Category.INVALID_ENDPOINT: "INVALID_ENDPOINT",
	Category.UNSUPPORTED_ADDRESS_FAMILY: "UNSUPPORTED_ADDRESS_FAMILY",
	Category.CONFLICTING_PORT: "CONFLICTING_PORT",
	Category.HOST_BIND_FAILED: "HOST_BIND_FAILED",
	Category.DISCOVERY_BIND_FAILED: "DISCOVERY_BIND_FAILED",
	Category.TRANSPORT_INIT_FAILED: "TRANSPORT_INIT_FAILED",
	Category.CONNECTION_TIMEOUT: "CONNECTION_TIMEOUT",
	Category.PROTOCOL_INCOMPATIBLE: "PROTOCOL_INCOMPATIBLE",
	Category.LOBBY_FULL: "LOBBY_FULL",
	Category.ACTIVE_ROUND: "ACTIVE_ROUND",
	Category.HOST_REJECTION: "HOST_REJECTION",
	Category.UNEXPECTED_DISCONNECT: "UNEXPECTED_DISCONNECT",
	Category.INTERFACE_CHANGED: "INTERFACE_CHANGED",
	Category.USER_CANCELLED: "USER_CANCELLED",
}

static func stage_label(stage: int) -> String:
	return str(STAGE_LABELS.get(stage, "Ready"))

static func category_name(cat: int) -> String:
	return str(CATEGORY_NAMES.get(cat, "UNKNOWN"))

static func classify_parser_error(err: String) -> int:
	var lower := err.to_lower()
	if "conflicting" in lower:
		return Category.CONFLICTING_PORT
	if "unsupported" in lower and "family" in lower:
		return Category.UNSUPPORTED_ADDRESS_FAMILY
	return Category.INVALID_ENDPOINT

static func classify_rejection(reason: String) -> int:
	var lower := reason.to_lower()
	if "protocol" in lower or "mismatch" in lower:
		return Category.PROTOCOL_INCOMPATIBLE
	if "full" in lower:
		return Category.LOBBY_FULL
	if "round" in lower or "progress" in lower:
		return Category.ACTIVE_ROUND
	return Category.HOST_REJECTION

static func build(
	stage: int,
	category: int,
	message: String,
	confirmed: bool,
	duration_ms := 0,
	technical := "",
	platform_name := "",
	is_tailscale := false
) -> Dictionary:
	var plat := platform_name if not platform_name.is_empty() else OS.get_name()
	var causes: Array[String] = []
	var actions: Array[String] = []
	match category:
		Category.INVALID_ENDPOINT:
			causes.append("The address, port, or SL1- connection code has a syntax or checksum error.")
			actions.append("Paste the exact SL1- connection code or IP:port shown in the host lobby.")
		Category.UNSUPPORTED_ADDRESS_FAMILY:
			causes.append("The endpoint uses an unsupported address family.")
			actions.append("Use an IPv4 address, bracketed [IPv6]:port, or SL1- connection code.")
		Category.CONFLICTING_PORT:
			causes.append("The port in the endpoint string or SL1- code differs from the UDP port field.")
			actions.append("Clear or match the UDP port field to the port encoded in the endpoint.")
		Category.HOST_BIND_FAILED:
			causes.append("The selected UDP port is already in use or the bind address is invalid on this device.")
			actions.append("Use 0.0.0.0 as listen address or select a different free UDP port (e.g. 31854+).")
		Category.DISCOVERY_BIND_FAILED:
			causes.append("Another local instance or service is already bound to LAN discovery UDP 31854.")
			actions.append("Gameplay hosting on UDP 31853 still works; guests can join via Connection Code or IP.")
		Category.TRANSPORT_INIT_FAILED:
			causes.append("Could not initialize local ENet UDP socket or reach the target before handshake.")
			actions.append("Verify the host lobby is open, confirm the IP/port, and retry.")
		Category.CONNECTION_TIMEOUT:
			causes.append("Unconfirmed cause — no reply arrived from the host before the 6 s timeout.")
			causes.append("Possible causes: host closed lobby, wrong IP/port, lobby full/in round, host firewall blocking UDP 31853, or AP client isolation.")
			actions.append("Confirm the host is in the lobby, try LAN discovery or SL1- code, and check host firewall/network profile.")
		Category.PROTOCOL_INCOMPATIBLE:
			causes.append("Confirmed by host: game or wire protocol version (v5 vs v7 vs v4) does not match.")
			actions.append("Ensure host and guest run the same Signal Lost release and identical protocol settings.")
		Category.LOBBY_FULL:
			causes.append("Confirmed by host: the lobby already has 10 players.")
			actions.append("Wait for a slot to open or host another expedition.")
		Category.ACTIVE_ROUND:
			causes.append("Confirmed by host: an expedition is already in progress.")
			actions.append("Wait for the host to return to the lobby before joining.")
		Category.HOST_REJECTION:
			causes.append("Confirmed by host: %s" % message)
			actions.append("Adjust player name or session settings and retry.")
		Category.UNEXPECTED_DISCONNECT:
			causes.append("The host closed the session or the UDP connection dropped.")
			actions.append("Confirm the host is still running and reconnect from the Join screen.")
		Category.INTERFACE_CHANGED:
			causes.append("Local network interfaces changed (e.g. Wi-Fi switch or VPN toggle).")
			actions.append("Verify the updated LAN/Virtual IP or Connection Code before inviting peers.")
		Category.USER_CANCELLED:
			causes.append("Connection attempt was cancelled by the user.")
			actions.append("Select a nearby expedition or press Connect when ready.")
	var guidance := platform_guidance(plat, is_tailscale)
	return {
		"stage": stage,
		"stage_label": stage_label(stage),
		"category": category,
		"category_name": category_name(category),
		"message": message,
		"confirmed": confirmed,
		"duration_ms": maxi(0, duration_ms),
		"causes": causes,
		"actions": actions,
		"guidance": guidance,
		"technical": redact_text(technical),
	}

static func platform_guidance(platform_name: String, is_tailscale := false) -> Array[String]:
	var tips: Array[String] = []
	match platform_name:
		"Linux":
			tips.append("Linux UFW: allow inbound UDP 31853 (gameplay) and UDP 31854 (LAN discovery), e.g. 'sudo ufw allow 31853/udp && sudo ufw allow 31854/udp'.")
			tips.append("Confirm the host address matches your active Wi-Fi/LAN interface rather than loopback or container bridges.")
		"Windows":
			tips.append("Windows Defender Firewall: allow Signal Lost on your active network profile (Private for trusted home Wi-Fi; avoid Public profile blocks).")
			tips.append("Keep signal-lost.exe and signal-lost.pck together and verify UDP 31853/31854 are permitted.")
		"Android":
			tips.append("Android: ensure Wi-Fi stays connected to the same SSID; disable unrelated VPNs during local LAN play.")
			tips.append("Avoid backgrounding the app during connection/rounds, and paste SL1- codes directly if typing is awkward.")
		_:
			tips.append("Ensure host and guest share a reachable network and allow UDP 31853 (gameplay) and UDP 31854 (LAN discovery).")
	if is_tailscale:
		tips.append("Tailscale: verify both devices are signed in, host device is shared/authorized in the tailnet, and guests use the 100.64.0.0/10 Virtual Code.")
	return tips

static func redact_text(raw: String) -> String:
	var text := raw.strip_edges()
	if text.is_empty():
		return ""
	var out := text
	# Redact POSIX /home/<user> and Windows C:\Users\<user> paths.
	var re_posix := RegEx.new()
	re_posix.compile("/home/[^/\\s]+")
	out = re_posix.sub(out, "/home/<user>", true)
	var re_win := RegEx.new()
	re_win.compile("[A-Za-z]:\\\\Users\\\\[^\\\\\\s]+")
	out = re_win.sub(out, "C:\\\\Users\\\\<user>", true)
	# Redact SL1- connection codes (which encode IP + port).
	var re_sl := RegEx.new()
	re_sl.compile("(?i)\\bSL\\d+-[A-Z0-9-]+\\b")
	out = re_sl.sub(out, "<code-redacted>", true)
	# Redact credentials/tokens (Bearer, tskey-, password=, token=).
	var re_tok := RegEx.new()
	re_tok.compile("(?i)(Bearer\\s+[A-Za-z0-9._-]+|tskey-[A-Za-z0-9-]+|(?:password|token|secret|auth|key)\\s*[:=]\\s*\\S+)")
	out = re_tok.sub(out, "<secret-redacted>", true)
	# Redact bracketed IPv6[:port] and unbracketed IPv6 literals.
	var re_v6b := RegEx.new()
	re_v6b.compile("\\[[0-9A-Fa-f:]+\\](?::\\d{1,5})?")
	out = re_v6b.sub(out, "<ip-redacted>", true)
	var re_v6 := RegEx.new()
	re_v6.compile("(?<![A-Za-z0-9:])(?:[0-9A-Fa-f]{0,4}:){2,7}[0-9A-Fa-f]{0,4}(?::\\d{1,5})?(?![A-Za-z0-9:])")
	out = re_v6.sub(out, "<ip-redacted>", true)
	# Redact IPv4[:port] literals unless explicitly requested via include_endpoint.
	var re_ip := RegEx.new()
	re_ip.compile("\\b(?:\\d{1,3}\\.){3}\\d{1,3}(?::\\d{1,5})?\\b")
	out = re_ip.sub(out, "<ip-redacted>", true)
	return out

static func format_report(
	diag: Dictionary,
	game_version: String,
	wire_version: int,
	host_info := {},
	include_endpoint := false,
	optional_endpoint := ""
) -> String:
	var lines := PackedStringArray([
		"SIGNAL LOST Connection Diagnostics",
		"Game Version: %s | Wire Protocol: v%d | Platform: %s" % [game_version, wire_version, OS.get_name()],
		"Stage: %s | Category: %s | Confirmed: %s | Duration: %d ms" % [
			str(diag.get("stage_label", "Ready")),
			str(diag.get("category_name", "NONE")),
			"yes" if bool(diag.get("confirmed", false)) else "no (uncertain)",
			int(diag.get("duration_ms", 0)),
		],
		"Summary: %s" % redact_text(str(diag.get("message", ""))),
	])
	if not host_info.is_empty():
		lines.append("Host Socket: port=%s bound=%s discovery=%s" % [
			str(host_info.get("port", 31853)),
			"ok" if bool(host_info.get("bind_ok", false)) else "failed",
			"active" if bool(host_info.get("discovery_active", false)) else "inactive",
		])
	var tech := redact_text(str(diag.get("technical", "")))
	if not tech.is_empty():
		lines.append("Technical: %s" % tech)
	if include_endpoint and not optional_endpoint.is_empty():
		lines.append("Optional Endpoint: %s" % optional_endpoint)
	else:
		lines.append("Optional Endpoint: omitted by default")
	var report := "\n".join(lines)
	if report.length() > 2000:
		report = report.substr(0, 1997) + "..."
	return report
