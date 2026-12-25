# Remote Multiplayer Guide (Tailscale Virtual LAN)

**SIGNAL LOST** uses direct-IP ENet UDP multiplayer on port **`31853`** and includes zero cloud servers, matchmaking, or VPN SDK dependencies. **Tailscale** is an optional external WireGuard-based virtual LAN that lets 4–10 friends connect from separate cities over the internet without port forwarding or sharing account credentials.

> **Important Validation Scope:** Tailscale traverses the internet (plus WireGuard encapsulation and possible DERP relaying) and **does not replace offline physical LAN Wi-Fi testing** for Phase 07. Never compare Tailscale RTT or IP packet overhead directly against localhost loopback numbers without accounting for WAN hops and WireGuard headers.

---

## 1. Installing & Starting Tailscale (Omarchy / Arch Linux Host)

Confirmed available in official Arch `extra` repository (`tailscale 1.104.2-1`):

```sh
# 1. Install official Tailscale package (requires user/sudo approval)
sudo pacman -S tailscale

# 2. Enable and start the background daemon
sudo systemctl enable --now tailscaled

# 3. Authenticate this device via browser link (never share your credentials with friends)
sudo tailscale up

# 4. Verify peer list and discover your Tailscale IPv4 (100.64.0.0/10 range)
tailscale status
tailscale ip -4
```

If an Arch firewall (`ufw`, `firewalld`, or `nftables`) is active, explicitly permit inbound UDP port `31853` on the `tailscale0` interface only (do not open it to the public WAN if you only intend Tailscale/LAN play).

---

## 2. Inviting Friends Safely (Linux & Windows)

- **Windows friends:** Install the official client from `https://tailscale.com/download/windows`.
- **Linux friends:** Install via distro package (`sudo pacman -S tailscale` on Arch, or `curl -fsSL https://tailscale.com/install.sh | sh` on Debian/Ubuntu) and run `sudo tailscale up`.
- **Private access without sharing logins:** In your Tailscale admin console, invite friends' own accounts as **shared machines** (node sharing) or **tailnet users** so nobody ever shares a password or token.

---

## 3. Verifying Peer Path (Direct vs DERP Relayed)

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

## 5. Collecting Telemetry Remotely

Launch both host and guests with `-- --lan-telemetry`:
- On **Round End** (or disconnect/return to lobby), each client and host writes a JSON report inside its writable user data folder (`user://lan-telemetry`, typically `~/.local/share/godot/app_userdata/SIGNAL LOST/lan-telemetry/` on Linux or `%APPDATA%\Godot\app_userdata\SIGNAL LOST\lan-telemetry\` on Windows).
- Send those `.json` files back to the organizer and summarize with:
  ```sh
  python3 tools/phase07_lan_summary.py /path/to/collected/lan-*.json
  ```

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
