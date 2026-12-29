# SIGNAL LOST — Phase 11E: Offline LAN Connectivity Acceptance

**Date:** 2026-12-30  
**Branch:** `development/stable-v1` @ `2194eb5` (branched from `master` @ `48b2d08`)  
**Internal Milestone:** `v0.9.2-dev` *(internal development milestone only — NOT a public release)*  
**Status:** Localhost & Linux Automated Acceptance Complete; Physical Multi-Device Wi-Fi, Native Windows, and Physical Android Hardware Validation Pending

---

## 1. Release Isolation & `master` Diff Audit

- **Branch & Tags:** Active branch is `development/stable-v1` (`origin/development/stable-v1` @ `2194eb5`). Published `v0.9.1` (`f3a39044f080b589aa2a7ee4f9123e5c27ee42ff`, `7` assets) and `v0.9.0` (`09c2a53b2b2faa17809b69329ab0b36d39652ccd`, `4` assets) tags/assets remain intact. `README.md` continues advertising `v0.9.1` with zero modifications.
- **Audit of `2613ed6b8c41a590a36266a25f1f28b15d9ffc01..48b2d081aadc094b6b12317622df45413729bb13`:**
  - `4` commits (`b516958`, `9b09d3a`, `8d63508`, `48b2d08`) were merged onto `master` prior to branch isolation.
  - **Runtime code affected:** Added `networking/lan_discovery.gd`, `networking/endpoint.gd`, `networking/connection_diagnostics.gd`, and updates to `networking/session.gd`, `ui/main.gd`, `ui/screens/session_interface.gd`, plus 3 regression suites.
  - **Interview documentation:** Added Phase 10/11 reports and 3 summary rows in `docs/ARCHITECTURE.md`; historical Phase 04–08 reports, `TECHNICAL_REPORT.md`, `BENCHMARK_RESULTS.md`, and `v0.9.1` tag (`f3a3904`) remain untouched.
  - **Release references:** `README.md` and `v0.9.1` / `v0.9.0` release links/assets were unaffected.

---

## 2. Offline-First Architecture Verification

Repo-wide inspection (`networking/`, `ui/`, `gameplay/`) confirmed **zero** `HTTPRequest`, `UPNP`, `http://`, `https://`, `resolve_hostname`, or `OS.execute` calls in runtime code:
- Hosting and joining require zero internet access, DNS, external auth, or cloud services.
- `LanDiscovery` (`UDP 31854`) uses local UDP probes/replies only, disabled in headless benchmarks and Solo Practice.
- `SL1-` connection codes and `ConnectionDiagnostics` operate 100% locally.
- Tailscale remains optional; integrated internet hosting, UPnP, rendezvous, NAT traversal, and relay infrastructure are **deferred beyond `v1.0.0`** unless explicitly authorized.

---

## 3. Connectivity Acceptance & Discovery Performance (Localhost Automated)

- **Discovery (`tests/lan_discovery_regression.gd`, `51/51`):** Single-client loopback probe completed in `0 ms` (`12 B` request, `34 B` reply; `+28 B` IPv4+UDP header = `40 B` / `62 B` at IP layer; `0 B/s` idle; `4000 ms` stale expiry; `GLOBAL_MAX_REPLIES_PER_SEC = 12`, `350 ms` per-IP cooldown).
- **Multi-Client Probe (`3` simultaneous clients on `127.0.0.1`):** Completed in `1512 ms` (`host_tx_B=70`, `host_rx_B=72`, `host_tx_pkts=2`, `obj_delta=2`, `mem_delta_B=7444 B`), demonstrating that shared-IP localhost clients are intentionally staggered by the `350 ms` per-IP anti-amplification cooldown (distinct LAN IPs are served independently without cooldown contention).
- **Endpoints & Codes (`tests/endpoint_connection_regression.gd`, `40/40`):** Verified IPv4, `IPv4:port`, Tailscale, `[IPv6]:port`, `SL1-` codes (round-trip, corrupted CRC-16, unsupported versions, conflicts), and live ENet admission via both `127.0.0.1:31862` and `SL1-` (`31863`).
- **Live IPv6 `Session` Acceptance:** `sh.host_game("HostV6", "::1", 31871, false)` + `sg.join_endpoint("GuestV6", "[::1]:31871")` admitted cleanly (`admitted=true`).
- **Diagnostics & Redaction (`tests/connection_diagnostics_regression.gd`, `36/36`):** Verified port/discovery conflicts, unreachable timeout (`confirmed=false`), explicit protocol mismatch rejection (`confirmed=true`), cancellation (`USER_CANCELLED`), retries, host shutdown (`UNEXPECTED_DISCONNECT`), and redaction of IPv4/IPv6/`SL1-`/tokens/paths.

---

## 4. Matched Multiplayer Performance Acceptance (`v5`, Localhost)

All runs used `--world complete --environment 0 --seed 2026 --enet-compression --input-suppression --defer-extraction`:

| Workload | Duration (s) | Mean Client ENet (B/s) | Peak Client ENet (B/s) | Mean Client App (B/s) | Host ENet (B/s) | Host Tick P95 (ms) | Pos Err (px) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **7p Trial 1** | `30.00` | `2,877.0` | `2,912.4` | `3,176.5` | `17,265.3` | `0.405` | `0.0` |
| **7p Trial 2** | `30.00` | `2,805.8` | `2,848.2` | `3,176.5` | `16,837.2` | `0.365` | `0.0` |
| **7p Trial 3** | `30.00` | `2,884.1` | `2,920.8` | `3,176.6` | `17,308.1` | `0.386` | `0.0` |
| **7p 3-Trial Mean** | **`30.00`** | **`2,855.6`** | **`2,893.8`** | **`3,176.5`** | **`17,136.8`** | **`0.385`** | **`0.0`** |
| *Phase 11C Ref* | *30.01* | *2,873.0* | *2,911.1* | *3,176.1* | *17,241.6* | *0.404* | *0.0* |
| **4p Sanity** | `10.00` | `2,453.6` | `2,493.1` | `2,477.3` | `7,366.1` | `0.408` | `0.0` |
| **10p Sanity** | `10.00` | `4,127.3` | `4,248.1` | `4,481.6` | `37,150.3` | `0.592` | `0.0` |

Zero regressions observed; all checks passed with `errors=[]` and `0.0 px` convergence error.

---

## 5. Desktop & Android Layout Evidence & Regression Pass

- **Graphical Captures:** Desktop Host Lobby ([phase-11b-host-lobby.png](../../screenshots/phase-11b-host-lobby.png)), Desktop Join ([phase-11b-join-screen.png](../../screenshots/phase-11b-join-screen.png)), Failure Diagnostics ([phase-11c-join-failure.png](../../screenshots/phase-11c-join-failure.png), [phase-11c-host-bind-failure.png](../../screenshots/phase-11c-host-bind-failure.png)), and simulated Mobile Join layout ([phase-11e-mobile-join.png](../../screenshots/phase-11e-mobile-join.png)).
- **Full Regression Suite:** All `21` Godot regression suites and `12/12` Python unit tests passed (`0` failures); Markdown relative links `BROKEN_LINKS: 0`.

---

## 6. Remaining Physical Validation & Readiness for Phase 12

- **Physical Acceptance Pending:** Android-host + Linux-guest, Linux-host + Android-guest, Windows–Linux interoperability, offline Wi-Fi (no internet) multi-device discovery/fallback, 7-player physical Wi-Fi, and optional Tailscale field runs remain pending per [LAN_TEST_GUIDE.md](../../LAN_TEST_GUIDE.md).
- **Phase 12 Readiness:** **Ready.** Phase 11 offline LAN connectivity, `SL1-` codes, and diagnostics are accepted on localhost/Linux without impacting `v5` bandwidth or `v0.9.1` release integrity.
