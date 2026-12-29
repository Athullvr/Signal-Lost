# SIGNAL LOST — Android Installation & Cross-Platform LAN Multiplayer Guide

Play **SIGNAL LOST** on Android phones (`arm64-v8a`) alongside Linux and Windows players over local Wi-Fi (or optional Tailscale) using the exact same authoritative ENet UDP protocol (`v5` default, `v7` experimental candidate).

> **Validation Scope:** Desktop gameplay, Linux standalone builds, and Godot regression suites are tested; **physical Android runtime, emulator execution, and physical multi-phone Wi-Fi field validation remain pending** until tested on actual hardware.

---

## 1. Installing the Android APK (`Signal-Lost-v0.9.1-Android-arm64-debug.apk`)

- **Built APK (`arm64-v8a`, `minSdk 24`, `targetSdk 36`, `versionCode 91`):** `build/dist/Signal-Lost-v0.9.1-Android-arm64-debug.apk` (`30,043,223 B`, v2/v3 debug-signed; checksums in `build/dist/SHA256SUMS-v0.9.1.txt`; rebuildable safely via `bash tools/build_android_apk.sh`).
- **SHA-256:** `4e8669555107594b62fda6afb7db025805b846f584e9332e79dd21e964ddb141`
- No root access, Godot install, Python, or Node.js is needed on your phone.

### Option A: USB Installation via ADB (Recommended)
1. Enable **Developer Options → USB Debugging** on the Android device.
2. Connect the phone over USB and accept the debugging prompt.
3. Install from the development host:
   ```sh
   ~/Android/Sdk/platform-tools/adb install -r build/dist/Signal-Lost-v0.9.1-Android-arm64-debug.apk
   ```

### Option B: Direct APK Sideloading
1. Copy `build/dist/Signal-Lost-v0.9.1-Android-arm64-debug.apk` to the phone (USB storage or local transfer).
2. Tap the `.apk` file in your Android file manager and allow **Install unknown apps** for that file manager when prompted.

---

## 2. Recommended Physical Wi-Fi Acceptance Topology (No Tailscale / No Internet)

Because the current local hardware setup has **one Linux laptop** and **multiple Android phones**, use the laptop as the authoritative host:

- **Host (Authoritative):** Linux laptop running `signal-lost.x86_64` (or `godot --path .`).
- **Guests:** 2–5 independent Android phones running `SIGNAL LOST` (`arm64-v8a`).
- **Network:** Single local Wi-Fi router / AP or mobile hotspot (no Tailscale needed, and WAN/internet cable can be disconnected cleanly after Wi-Fi association).
- **Important Reporting Rule:** Distinguish total **physical devices** (e.g. `1 laptop + 4 phones = 5 devices`) from **total game instances**; never claim 7-player scalability from fewer than 7 real participants/devices.

---

## 3. Hosting on Linux & Joining from Android

1. **Discover the Linux host Wi-Fi IP:**
   ```sh
   ip -brief addr
   ```
   Locate your Wi-Fi adapter (e.g. `wlp0s20f3` → `192.168.x.x`).
2. **Start the Linux Host:**
   - Standard 2–10 player session (recommended 4–7): extract `Signal-Lost-v0.9.1-Linux-x86_64.zip` (or run the AppImage) and launch `./signal-lost.x86_64 -- --lan-telemetry`.
   - Testing solo in a multiplayer lobby (`1` player minimum): run `./signal-lost.x86_64 -- --development --lan-telemetry`.
   - Choose **Host Game** → leave listen address `0.0.0.0` and UDP port `31853` → **Create Lobby**.
3. **Join from Each Android Phone:**
   - Launch **SIGNAL LOST** (landscape orientation).
   - Tap **Join Game**: same-subnet lobbies appear automatically under **Nearby Expeditions** (allow `UDP 31854` on the host alongside `UDP 31853`). Tap **Join**, or paste the host's `IP:port` or `SL1-` connection code under **Manual Connection** if L2 broadcasts are filtered. If a connection fails, tap **Troubleshooting Details** or **Copy Diagnostics** for redacted stage/category details.
   - *(Optional long-distance play)* Install Tailscale on Android and enter the host's Tailscale `100.x.y.z:31853` or virtual LAN `SL1-` code under **Manual Connection** (`REMOTE_MULTIPLAYER_TAILSCALE.md`).

### Protocol Compatibility (`v5` Default vs `v7` Matched Candidate)
- **Production default (`v5`, Lossless):** Active automatically on both desktop and Android.
- **Development-only `v7` (`Compact`):** Only use for matched cross-platform comparison tests (`-- --compact-snapshots` on Linux host/desktop guests; on Android lobby/testing, tap the **`Protocol v5 (Lossless default)`** label **5 times** within 2.5 seconds before starting the round to switch to `v7`). Reset back before normal play.

---

## 4. Android Controls & Performance Tips

- **Move:** Drag the lower-left virtual thumbstick.
- **Sprint:** Hold **SPRINT** (lower right). Emits noise heard by the Hunter outside the sanctuary.
- **Interact:** Hold **ACT** (REPAIR / RELAY / RESCUE / EXTRACT) in the lower right. Can be held while sprinting/moving simultaneously.
- **Flashlight:** Tap **LAMP** above ACT (`120 s` active battery; low warning at `15 s`).
- **Pause / Settings / How to Play:** Tap **Menu** (top right). Opening a menu, backgrounding Android, or being captured resets held touch controls immediately and sends a stop packet (`flush_stop_intent`) so your character does not keep running on the host.
- **Battery / FPS:** If an older phone drops below 60 FPS, open **Menu → Settings → Lighting quality** and switch **Balanced → Low**.

---

## 5. Collecting Telemetry Without Root

Normal rounds emit zero extra telemetry traffic. To record per-round network, RTT, ack-latency, and frame timing JSON locally:

1. On each Android phone before joining, open **Settings → Record local LAN telemetry** (ON).
2. Complete a full round to the outcome screen (or return to lobby). The game saves JSON under app-private storage (`user://lan-telemetry/lan-guest-<id>-r<round>-w<wire>-<ts>.json`).
3. **Retrieve without root:**
   - **No-PC method:** Open **Settings → Copy Latest Telemetry JSON** to copy the newest JSON file to the phone clipboard and paste/send it to the host.
   - **ADB method (debug APK):** Pull directly from app-private storage via `run-as`:
     ```sh
     ~/Android/Sdk/platform-tools/adb exec-out run-as org.signallost.game \
       sh -c 'tar -cf - files/lan-telemetry' | tar -xf - -C /tmp/android-telemetry/
     ```
4. Summarize collected host + Android JSONs on the laptop:
   ```sh
   python3 tools/phase07_lan_summary.py /path/to/lan-*.json
   ```

---

## 6. Troubleshooting Router Client Isolation & Firewalls

If Android hangs at `Connecting...` and shows **`Join timed out — no reply from host`**:
- **AP / Client Isolation:** Public, university, and guest Wi-Fi routers often block device-to-device packets (`AP Isolation` / `Client Isolation`). Switch to a private home router or enable a phone's personal Wi-Fi hotspot (`Host laptop joins phone hotspot`, other phones join hotspot — requires zero internet!).
- **Linux Host Firewall:** Verify UDP port `31853` is allowed on your Wi-Fi interface (e.g. `sudo ufw allow in on wlp0s20f3 to any port 31853 proto udp`).
- **Offline WAN Test:** Once Wi-Fi connects, unplug/disable the router's upstream internet modem while leaving the Wi-Fi SSID active and confirm lobby join, movement, relay/terminals, shortcut sync, capture/rescue, and extraction still complete cleanly.

---

## 7. Physical Wi-Fi Acceptance Checklist (Linux Host + 2–4 Android Phones)

*(Keep physical Wi-Fi results strictly separate from any Tailscale WAN tests.)*

| # | Verification Item | Pass / Notes |
| --- | --- | --- |
| 1 | **Application launch:** Cold boot into landscape mode, audio plays, zero notch/cutout clipping | |
| 2 | **Virtual keyboard & join:** Enter Player Name + Host IP + Port `31853`; keyboard does not permanently block Connect | |
| 3 | **Touch controls:** Virtual thumbstick smooth & responsive; center playfield uncluttered | |
| 4 | **Simultaneous Move + Sprint:** Drag left stick while holding **SPRINT**; Hunter investigates sprint footsteps | |
| 5 | **Hold-to-interact:** Hold **ACT** (`REPAIR` 6 s / `RELAY` 18 s solo or 6 s co-op) while strafing/sprinting cleanly | |
| 6 | **Flashlight:** Tap **LAMP** toggles beam (`120 s` charge), low-battery cue (`15 s`), and blackouts read clearly | |
| 7 | **Capture & rescue:** Hunter pursuit -> capture (`45 s` window resets held touch inputs) -> `3 s` **ACT** rescue by teammate | |
| 8 | **Extraction & outcomes:** Unlocked exit -> `1 s` **ACT** extract -> round ends cleanly (`Victory` / `Partial Escape` / `Defeat`) | |
| 9 | **Suspension & disconnect:** Home-button / screen-lock resets character movement cleanly on host (`flush_stop_intent`); Return to Lobby works | |
| 10 | **Telemetry retrieval:** Enable **Record local LAN telemetry** in Settings; retrieve JSONs via Copy or unrooted `adb run-as` + `phase07_lan_summary.py` | |
| 11 | **Offline LAN operation:** Disconnect router upstream WAN/internet; complete full join → round → extraction → lobby restart offline | |
