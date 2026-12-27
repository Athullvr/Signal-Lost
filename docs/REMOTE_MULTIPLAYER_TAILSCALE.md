# Remote Multiplayer Guide (Tailscale Virtual LAN)

**SIGNAL LOST** uses direct-IP ENet UDP multiplayer on port **`31853`** and includes zero cloud servers, matchmaking, or VPN SDK dependencies. **Tailscale** is an optional external WireGuard-based virtual LAN that lets 4–10 friends connect from separate cities over the internet without port forwarding or sharing account credentials.

> **Important Validation Scope:** Tailscale traverses the internet (plus WireGuard encapsulation and possible DERP relaying) and **does not replace offline physical LAN Wi-Fi testing** for Phase 07. Never compare Tailscale RTT or IP packet overhead directly against localhost loopback numbers without accounting for WAN hops and WireGuard headers.

---

## 1. Participant Setup (Linux, Windows & Android)

### Step A: Extract or Install the Correct Release (`v0.9.1`)
- **Linux (`x86_64`):** Install `Signal-Lost-v0.9.1-Linux-x86_64.AppImage` (`--install-desktop`) or extract `Signal-Lost-v0.9.1-Linux-x86_64.zip` and verify `./signal-lost.x86_64` runs.
- **Windows (`x86_64`):** Run `Signal-Lost-v0.9.1-Windows-x86_64-Setup.exe` or extract `Signal-Lost-v0.9.1-Windows-x86_64.zip` into a folder (keep `signal-lost.exe` and `signal-lost.pck` together) and run `signal-lost.exe`. *(Windows Defender SmartScreen may prompt once on unsigned previews.)*
- **Android (`arm64-v8a`, optional):** Sideload `Signal-Lost-v0.9.1-Android-arm64-debug.apk` (see [ANDROID_MULTIPLAYER_GUIDE.md](ANDROID_MULTIPLAYER_GUIDE.md)).

### Step B: Install Tailscale & Join the Authorized Private Network
- **Windows friends:** Install the official client from `https://tailscale.com/download/windows` and sign in with your own Tailscale account.
- **Linux friends (Arch / Omarchy):**
  ```sh
  sudo pacman -S tailscale
  sudo systemctl enable --now tailscaled
  sudo tailscale up
  ```
  *(Debian/Ubuntu/Fedora: use `curl -fsSL https://tailscale.com/install.sh | sh`.)*
- **Authorized private network access (zero shared credentials):** The host invites friends' own Tailscale accounts via **shared machines** (node sharing) or **tailnet user invite** in the Tailscale admin console. Never share passwords, auth keys, or private IPs publicly.
- If a host firewall (`ufw`, `firewalld`, `nftables`, or Windows Defender Firewall) is active, allow inbound **UDP port `31853`** on the Tailscale interface/app (`tailscale0`).

---

## 2. Verifying Peer Connectivity (Direct vs DERP Relayed)

Before launching the game, each guest verifies UDP connectivity and connection path to the host's Tailscale IPv4 (`<HOST_TS_IP>`, e.g., `100.x.y.z`):

```sh
tailscale ping <HOST_TS_IP>
```
Look carefully at the output:
- **`pong from ... via <public_ip>:<port>`** → **Direct peer-to-peer UDP** (lowest latency & jitter).
- **`pong from ... via DERP(<region>)`** → **DERP relayed** (symmetric NAT / restrictive firewall forced a relay hop; expect higher RTT and jitter).

Always record **Direct vs DERP** in remote test logs!

---

## 4. Hosting & Joining SIGNAL LOST Over Tailscale

Because `Host Game` binds `0.0.0.0` (UDP `31853`), no networking code changes are needed to listen on `tailscale0`.

1. **Host:** Launch **SIGNAL LOST** → **Host Game** → keep listen address `0.0.0.0` and UDP port `31853` → **Create Lobby**. The lobby automatically detects and displays your **Tailscale IPv4 (`100.x.y.z:31853`)** separately from your local LAN IP.
2. **Guests:** Launch **SIGNAL LOST** (with identical wire flags) → **Join Game** → enter the host's `100.x.y.z` IP and UDP port `31853` → **Connect**.
3. **Wire parity:** Every peer must match protocol flags:
   - Production default (v5): *(no flag)*
   - Compact candidate (v7): `-- --compact-snapshots`
   - Reference (v4): `-- --reference`

---

## 5. Collecting Telemetry & Reporting Gameplay Issues

Launch host and desktop guests with `-- --lan-telemetry` (or toggle **Settings → Record local LAN telemetry** inside the UI):
- On **Round End** (or disconnect/return to lobby), each peer writes a JSON report inside `user://lan-telemetry` (`~/.local/share/godot/app_userdata/SIGNAL LOST/lan-telemetry/` on Linux, `%APPDATA%\Godot\app_userdata\SIGNAL LOST\lan-telemetry\` on Windows).
- Send those `.json` files to the organizer (without editing them) and summarize with:
  ```sh
  python3 tools/phase07_lan_summary.py /path/to/collected/lan-*.json
  ```
- **When reporting an issue:** Include your OS/device, release version (`v0.9.1`), protocol mode (`v5` vs `v7`), Tailscale path (`direct` vs `DERP` from `tailscale ping`), exact error message or symptom, and attach your `lan-*.json` telemetry file.

---

## 6. Remote Tailscale Testing Checklist

For each session, record **Direct vs DERP**, friend OS/hardware, regions/distance, wire version (`v5` vs `v7`), and verify:
- [ ] Direct-IP join using Tailscale `100.x.y.z:31853`
- [ ] Protocol mismatch rejection when intentional mismatch tested (vs timeout when blocked)
- [ ] Independent movement & collision across all crew
- [ ] Reliable events (terminals, cooperative relay `6 s` / `18 s`, dynamic shortcut revision & digest, blackout)
- [ ] Hunter pursuit, capture, `3 s` rescue, extraction (`VICTORY` / `PARTIAL_ESCAPE`)
- [ ] Return to lobby, environment switching (with `--development` previews), and clean second round restart
- [ ] Per-peer `--lan-telemetry` collection and RTT/latency review
