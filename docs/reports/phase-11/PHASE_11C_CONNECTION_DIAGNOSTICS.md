# SIGNAL LOST — Phase 11C: Connection Diagnostics & Failure Handling

**Status:** Implemented & verified on Linux (`master` working tree; physical Windows & Android UI checks pending)

---

## 1. Connection Failure Taxonomy & Lifecycle (`networking/connection_diagnostics.gd`, `networking/session.gd`)

### Lifecycle Stages (`ConnectionDiagnostics.Stage`)
`IDLE` → `VALIDATING_ENDPOINT` → `CONNECTING_TRANSPORT` → `NEGOTIATING_COMPATIBILITY` → `WAITING_ADMISSION` → `CONNECTED` / `FAILED` / `CANCELLED`.

### Failure Categories (`ConnectionDiagnostics.Category`)
- **Validation & Pre-Connect (`confirmed: true`):** `INVALID_ENDPOINT`, `UNSUPPORTED_ADDRESS_FAMILY`, `CONFLICTING_PORT`.
- **Socket & Transport (`confirmed: true` when OS bind/init fails; `uncertain` on timeout/drop):** `HOST_BIND_FAILED`, `DISCOVERY_BIND_FAILED` (non-fatal to gameplay `UDP 31853`), `TRANSPORT_INIT_FAILED`, `CONNECTION_TIMEOUT` (`confirmed: false` — never blames firewall/NAT as confirmed from timeout alone).
- **Explicit Host Rejection (`confirmed: true` via Channel 3 `["reject", reason]`):** `PROTOCOL_INCOMPATIBLE`, `LOBBY_FULL`, `ACTIVE_ROUND`, `HOST_REJECTION`. *(Note: when ENet rejects at transport capacity `9` remote peers or `refuse_new_connections = true` during an active round before `["hello"]`, clients report `TRANSPORT_INIT_FAILED` / `CONNECTION_TIMEOUT` as `uncertain` without altering wire compatibility.)*
- **Session Lifecycle:** `UNEXPECTED_DISCONNECT`, `INTERFACE_CHANGED` (2 s interface poll while hosting/connecting), `USER_CANCELLED`.

---

## 2. Host Diagnostics, Platform Guidance & Redacted Export

- **Host Socket Evidence:** `Session.host_diagnostics()` records actual `create_server` bind state (`_host_bind_ok`, `_host_bind_address`, `_host_port`), `LanDiscovery` `UDP 31854` state/error, lobby status, and supported connection methods without racy pre-bind probes.
- **Contextual Platform Guidance:** Covers **Linux** (`sudo ufw allow 31853/udp && sudo ufw allow 31854/udp`, active Wi-Fi interface), **Windows** (Defender Firewall Private vs Public profile, keeping `.exe` + `.pck` together), **Android** (same Wi-Fi SSID, VPN conflicts, backgrounding, `SL1-` paste), and **Tailscale** (tailnet authorization vs sign-in, `100.64.0.0/10` Virtual Code). Never recommends disabling firewalls.
- **Privacy-Redacted Clipboard Export (`Copy Diagnostics`):** `ConnectionDiagnostics.format_report()` redacts `/home/<user>`, `C:\Users\<user>`, usernames, and IPv4 addresses by default (`omitted by default`), outputs `<= 2000` chars locally to clipboard, and transmits nothing externally.

---

## 3. Files Changed

- [networking/connection_diagnostics.gd](../../../networking/connection_diagnostics.gd) — Failure taxonomy, stage labels, platform guidance, redaction, and bounded report formatter.
- [networking/session.gd](../../../networking/session.gd) — Lifecycle stages, diagnostic capture across bind/join/reject/timeout/disconnect/cancel/interface-change, `host_diagnostics()`, and `export_diagnostics()`.
- [ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd) — Join progress readout, Retry/Cancel actions, Copy Diagnostics, expandable Troubleshooting Details on Join, Host failure, and Host Lobby.
- [tests/connection_diagnostics_regression.gd](../../../tests/connection_diagnostics_regression.gd) — `33` automated checks covering taxonomy, redaction, port/discovery conflicts, timeouts, protocol mismatch rejection, retry recovery, cancel cleanup, host disconnect, and runtime `::1` IPv6 ENet transport probe.
- Documentation updates: `ARCHITECTURE.md`, `LAN_TEST_GUIDE.md`, `ANDROID_MULTIPLAYER_GUIDE.md`, `STABLE_RELEASE_SPEC.md`, `STABLE_RELEASE_ROADMAP.md`, `PROGRESS.md`.

---

## 4. Verification, IPv6 Runtime Probe & Matched 7-Player `v5` Benchmark

- **Diagnostics Suite (`tests/connection_diagnostics_regression.gd`):** `33/33` passed (`0` failures).
- **IPv6 Runtime Verification:** `ENetMultiplayerPeer` on Linux bound `::1:31869` (`bind_err=OK`) and completed a live ENet client handshake (`connected=true`), confirming both parser and transport IPv6 loopback support on Linux.
- **Full Regression Pass:** All `21` Godot regression suites (`0` failures) and `12/12` Python unit tests passed.
- **Graphical Evidence:** [phase-11c-join-failure.png](../../screenshots/phase-11c-join-failure.png) (`INVALID_ENDPOINT` + Troubleshooting Details) and [phase-11c-host-bind-failure.png](../../screenshots/phase-11c-host-bind-failure.png) (`HOST_BIND_FAILED` + Troubleshooting Details).
- **Matched 7-Player `v5` Benchmark (`complete`, `seed=2026`, `warmup=5 s`, `duration=30 s`, `--defer-extraction`, 3 trials):**

| Trial | Duration (s) | Mean Client ENet (B/s) | Peak Client ENet (B/s) | Mean Client App (B/s) | Host ENet (B/s) | Host Tick P95 (ms) | Pos Err (px) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Trial 1 | `30.00` | `2,902.6` | `2,937.4` | `3,177.0` | `17,420.6` | `0.482` | `0.0` |
| Trial 2 | `30.02` | `2,811.2` | `2,853.7` | `3,174.9` | `16,870.3` | `0.365` | `0.0` |
| Trial 3 | `30.00` | `2,905.1` | `2,942.1` | `3,176.5` | `17,434.0` | `0.366` | `0.0` |
| **3-Trial Mean** | **`30.01`** | **`2,873.0`** | **`2,911.1`** | **`3,176.1`** | **`17,241.6`** | **`0.404`** | **`0.0`** |

The 3-trial mean (`2,873.0 B/s` client ENet) matches the archived 30 s baselines (`2,898.9 B/s` Phase 06F; `2,840.2 B/s` Phase 06E; `2,811.5 B/s` Phase 07A.2). The Phase 11B `3,422.2 B/s` peak came from a non-comparable 10 s sanity window rather than any connectivity overhead.

---

## 5. Known Limitations & Remaining Physical Gates

- **ENet Transport-Layer Rejections:** When a lobby is full (`9` remote ENet peers) or in an active round (`refuse_new_connections = true`), ENet drops the connection before Channel 3 `["hello"]`, so the guest sees an uncertain timeout/failure unless discovered via `SLDA`.
- **Pending Physical Acceptance:** Native Windows UI/Defender profile verification, physical Android diagnostic clipboard/UI verification, and 7-player physical 802.11 Wi-Fi validation remain pending.
