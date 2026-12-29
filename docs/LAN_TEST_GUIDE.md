# SIGNAL LOST — Phase 07 Physical LAN Wi-Fi Test Guide

**Engine build:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` (all peers must use the exact same build and wire flags)
**Default UDP ports:** `31853` (ENet gameplay) and `31854` (automatic LAN discovery; allow both in host firewall if using UFW/Windows Defender)
**Host setup:** Identify your own Wi-Fi interface before running these commands. The example address `192.0.2.10` is reserved for documentation. Replace it with the host’s actual LAN IPv4.
**Production default:** Protocol **v5 (`lossless`)** — ENet range coding + unchanged-intent suppression
**Release candidate:** Protocol **v7 (`compact`)** — `--compact-snapshots` (opt-in until physical LAN Wi-Fi acceptance passes)
**Offline reference:** Protocol **v4 (`reference`)** — `--reference` (uncompressed 30 Hz baseline)

> **Build note:** Desktop standalone archives (`build/dist/Signal-Lost-v0.8.2-Linux-x86_64.zip`, `Signal-Lost-v0.8.2-Windows-x86_64.zip`) and Android debug APK (`build/android/signal-lost-v0.8.2-debug.apk`, `arm64-v8a`) use matching Protocol v5 defaults on UDP port `31853`. Linux peers running from source can also use `tools/package_lan_bundle.sh`. Always verify `grep -n McpBridge project.godot` prints nothing before testing. For Android-specific setup and rootless telemetry retrieval, see [ANDROID_MULTIPLAYER_GUIDE.md](ANDROID_MULTIPLAYER_GUIDE.md).

---

## 1. Preparing Peers

On the primary machine, create the portable bundle:
```sh
bash tools/package_lan_bundle.sh /tmp/signal-lost-lan-bundle.tar.gz
```
Copy `/tmp/signal-lost-lan-bundle.tar.gz` over USB or LAN to each Linux friend's machine (with Godot `4.7.2.stable` installed) and extract:
```sh
mkdir -p ~/signal-lost && tar -xzf signal-lost-lan-bundle.tar.gz -C ~/signal-lost
```
Never run multiple instances on one laptop and claim them as independent wireless devices—record exact hardware/instance counts per topology below.

### Discovering the Host LAN IP
On Linux:
```sh
ip -brief addr
```
Note the IPv4 address on your active Wi-Fi interface (replace `192.0.2.10` in the examples below). In-game, hosting on `0.0.0.0` binds all local interfaces and displays the detected LAN `IP:31853` in the lobby.

---

## 2. Exact Launch Commands (Verified CLI Flags)

All participating devices in a session **must pass matching wire flags**:

### Production Default — Lossless v5
- **Host / Guest (normal play, any map, 2–10 players; 4–7 recommended):**
  ```sh
  godot --path ~/signal-lost -- --lan-telemetry
  ```
- **Single-player lobby debugging (`--development` lowers lobby minimum to 1):**
  ```sh
  godot --path ~/signal-lost -- --development --lan-telemetry
  ```

### Release Candidate — Compact v7
- **Host & Every Guest:**
  ```sh
  godot --path ~/signal-lost -- --compact-snapshots --lan-telemetry
  ```
  (Add `--development` only if testing a 1-player lobby.)

### Uncompressed Reference — v4 (Baseline Comparison)
- **Host & Every Guest:**
  ```sh
  godot --path ~/signal-lost -- --reference --lan-telemetry
  ```

### Pre-Selecting Environments via CLI
- **Host preselecting Bunker:**
  ```sh
  godot --path ~/signal-lost -- --compact-snapshots --preview-bunker --lan-telemetry
  ```
- **Host preselecting Woods:**
  ```sh
  godot --path ~/signal-lost -- --compact-snapshots --preview-woods --lan-telemetry
  ```
- **Optional low-lighting preset on weak GPUs:** append `--low-lighting` after `--`.

> Optional flag `--lan-telemetry-dir <dir>` overrides where telemetry JSON files are saved (default: `benchmarks/results/phase-07/manual`).

---

## 3. Direct-IP Connection & Offline LAN Check (No Internet)

1. Temporarily disconnect the LAN router/hotspot from upstream WAN/internet (do **not** alter router security/QoS settings without owner approval), keeping local Wi-Fi up.
2. **Host:** Click **Host Session** → keep `0.0.0.0` and port `31853` → click **Create Lobby**.
3. **Each Guest:** Click **Join Session** → enter Host IP (e.g. `192.0.2.10`) and port `31853` → click **Connect**.
4. Verify all 8 offline gates work with zero internet access:
   - Host creation
   - Direct-IP guest admission
   - Lobby roster & environment selection sync
   - Seeded round initialization (`Establishing Signal` → `Countdown`)
   - Player movement & hunter interaction
   - Reliable event sync (terminals, cooperative relay, shortcut door, blackout, capture/rescue)
   - Round completion (`VICTORY` / `PARTIAL_ESCAPE` / `DEFEAT` / `TIME_EXPIRED`)
   - Clean **Return to Lobby** and restart

---

## 4. Packet Capture & Telemetry Measurement (`tshark`)

`tshark` is verified installed on the host (`/usr/bin/tshark`). On the **host** during each controlled round, capture **only UDP port `31853`** on your active Wi-Fi interface:

```sh
WIFI_IFACE=replace-with-your-interface
mkdir -p benchmarks/results/phase-07/manual
sudo tshark -i "$WIFI_IFACE" -f "udp port 31853" -w benchmarks/results/phase-07/manual/capture-v5.pcapng
```
Press `Ctrl+C` when the round ends, then repeat for `capture-v7.pcapng` and `capture-v4.pcapng`. Ensure captures are stored locally and not published if private IPs appear.

Analyze both the per-peer telemetry JSONs and the IP capture afterward:
```sh
python3 tools/phase07_lan_summary.py \
  benchmarks/results/phase-07/manual/lan-*.json \
  --pcap benchmarks/results/phase-07/manual/capture-v7.pcapng \
  --host-ip 192.0.2.10 \
  --port 31853
```

### Strict Layer Separation
- **Application payload (`app B/s`):** Game payload serialized by `Protocol` before ENet framing.
- **ENet transport (`enet B/s`, uplink/downlink, RTT, packet count):** Measured by Godot `ENetConnection` / `ENetPacketPeer`.
- **Captured IP traffic (`IP CAPTURE`, Ethernet + IPv4 + UDP + payload):** Measured by `tshark` on port `31853`.
- **Wi-Fi airtime / MAC overhead:** **Not measured** by ordinary IP-level captures (802.11 MAC headers, ACKs, RTS/CTS, and retransmissions require monitor-mode radiotap capture). Never claim Wi-Fi airtime from `tshark` IP captures.

---

## 5. Controlled Comparison & Topology Matrix

Run matched trials keeping environment (`Facility`), player count (prioritize **7 players**), physical room placement, power mode (plugged in), and round workload identical across **v4**, **v5**, and **v7**. Record all fields honestly per topology:

- **Topology A:** 2 physical devices (1 host + 1 guest; 2 instances).
- **Topology B:** 1 Linux laptop host + 2–4 Android phones as independent wireless guests on the same Wi-Fi router or phone hotspot (no Tailscale, no internet; report exact laptop + phone counts separately and never conflate extra desktop windows with physical wireless devices).
- **Topology C:** 7 independent physical devices on Wi-Fi (primary interview target; only claim 7-player physical scalability when 7 real participants/devices run together).
- **Topology D:** 10 players across physical devices (scalability check).

For every run record: date, Git revision, physical device count, total instance count, host hardware/OS/GPU, guest hardware/OS list, Wi-Fi band (2.4 / 5 / 6 GHz), AP/router model (if known), wired vs wireless host/guests, internet online vs offline, disconnects, recoveries, and every failed trial.

---

## 6. Blind Human Gameplay & Environment Checklist

Run **blind** A/B comparisons between **v5** and **v7** without telling friends which protocol is active. Collect observations for:

| Check | v5 Notes | v7 Notes |
| --- | --- | --- |
| Movement responsiveness | | |
| Remote-player smoothness | | |
| Sprinting & stamina/noise cadence | | |
| Wall collision & cornering (note any 1/32 px snapping near walls) | | |
| Hunter pursuit & capture/rescue | | |
| Objective repair & cooperative relay (`6 s` vs `18 s`) | | |
| Dynamic shortcut synchronization (open/close visual + digest) | | |
| Flashlight toggle & blackout transition | | |
| Individual extraction & outcome screen parity | | |
| Audio attenuation/muffling & visual readability | | |
| Alt-tab / unfocused window pacing | | |
| Session restart & Return to Lobby cleanup | | |

### Physical Discovery Checklist (Android–Linux & Windows–Linux)
1. Ensure host firewall allows inbound `UDP 31853` and `UDP 31854` (e.g., `sudo ufw allow 31853/udp && sudo ufw allow 31854/udp` on Linux).
2. Connect Linux host + Android/Windows guests to the same local Wi-Fi SSID (client isolation disabled).
3. Start a normal multiplayer lobby on the host (`Host Game` -> `Create Lobby`; not Solo Practice). The lobby displays **Copy Address** (`IP:31853`), **Copy Code** (`SL1-...`), and **Copy Virtual Code** if a virtual LAN (`100.64.0.0/10`) interface is active.
4. Open `Join Game` on the Android or Windows guest and confirm the host appears under **Nearby Expeditions** within `<= 2 s` with accurate host name, map, and player count.
5. Test joining both via one-click **Nearby Expeditions** and by pasting the `SL1-` connection code or `IP:port` under **Manual Connection**. Note: manual IP / `SL1-` codes help if an AP filters L2 broadcasts while allowing unicast; full AP client isolation blocks all peer-to-peer Wi-Fi traffic.
6. If any join or host step fails, open **Troubleshooting Details** or click **Copy Diagnostics** (which redacts IPs and user paths by default) and attach the output with your `lan-*.json` telemetry.

### Multi-Platform Offline Wi-Fi Matrix (Phase 11E Physical Acceptance)
- **Topologies to validate:** (a) Android host + Linux guest, (b) Linux host + Android guest, (c) Windows + Linux interoperability, (d) multi-device same-SSID Wi-Fi **with internet/WAN disconnected**, (e) 7-player physical Wi-Fi session, (f) blocked-broadcast fallback via `SL1-` code / direct IP, and (g) optional Tailscale WAN check.
- **Pass criteria:** Host appears under **Nearby Expeditions** within `<= 2 s` (when broadcasts are permitted), connects via 1-click Join and `SL1-` code, completes round + lobby return with `0` unexpected disconnects, and writes `user://lan-telemetry/lan-*.json` cleanly.

### Environment Acceptance (Physical LAN Playtest)
Play a complete round to extraction and restart on each publicly selectable map:
- [ ] **Facility** — full extraction & restart verified over LAN Wi-Fi
- [ ] **Bunker** — full extraction & restart verified over LAN Wi-Fi
- [ ] **Woods** — full extraction & restart verified over LAN Wi-Fi

---

## 7. Acceptance Decision Rule (After Real Tests)

- Promote **compact v7** to default **only if** physical 7-player Wi-Fi tests show zero unrecovered failures, comparable latency/responsiveness, and no blind gameplay degradation compared to **v5**—and retain **v5 (`--lossless` / fallback)** cleanly.
- If physical tests fail or remain incomplete, retain **v5** as default and record the exact physical evidence in `PHASE_07_LAN_ACCEPTANCE.md`.
