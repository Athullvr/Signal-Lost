# SIGNAL LOST — Gameplay & Evaluation Guide

## Controls

### Desktop (Primary)
- **Move:** `WASD` or Arrow keys
- **Sprint:** Hold `Shift` *(increases movement speed; generates footsteps noise outside spawn sanctuary once stride exceeds `12 px` per `0.6 s` cooldown)*
- **Repair / Relay / Rescue / Extract:** Hold `E`
- **Flashlight:** Press `F` *(toggles cone light; `120 s` total battery while active; `0.5 s` toggle cooldown; low-battery warning below `15 s`)*
- **Menu / Pause / How to Play:** Press `Esc`

### Android Touchscreen (`arm64-v8a` Landscape)
- **Move:** Drag the lower-left virtual thumbstick *(identical speed & diagonal limits via shared `PlayerInput`)*
- **Sprint:** Hold **SPRINT** (lower right; supports simultaneous multitouch with Move and ACT)
- **Repair / Relay / Rescue / Extract:** Hold **ACT** (lower right)
- **Flashlight:** Tap **LAMP** (above ACT)
- **Expedition Menu:** Tap **Menu** (top right)
- Opening any menu, losing OS focus, or being captured resets active touch inputs and sends a stop intent cleanly.

Current builds allow **2–10 total players**, including the host. **4–7 are recommended.** Two- and three-player crews use the three-fragment rules and Hunter difficulty of the smallest existing band. A relay supports one operator, and a captured player needs an active teammate to rescue them.

## How a Round Works (8:00 Limit)

1. **Collect Required Signal Fragments:**
   - **4–5 players:** `3` fragments · **6–7 players:** `4` fragments · **8–10 players:** `5` fragments.
   - **Signal Terminals (`6 s`):** Hold `E` near any available terminal.
   - **Cooperative Relay:** Can be completed solo on one pad in **`18 s`**, or cooperatively in **`6 s`** when two active crew hold both relay pads simultaneously.
2. **Survive the Hunter:**
   - The Hunter alternates among Patrol, Investigate (sprint/machinery noise), Pursue (line of sight), Search, Capture, and Recovery.
   - Captured crew are incapacitated for **`45 s`**; any active teammate can rescue them with a **`3 s`** `E` hold (`2 s` immunity afterward).
3. **Environmental Shifts:**
   - **Blackouts:** Two `10 s` power outages occur per round, dimming lights and shifting laboratory ambience.
   - **Dynamic Shortcut:** A single safety-validated wall shutter opens at `75 s` and closes at `210 s` only when doing so cannot trap active crew, captives, remaining objectives, or the exit.
4. **Extract:**
   - Once required fragments reach the target, the extraction bulkhead unlocks (`exit_unlocked`). Reach the exit and hold `E` for `1 s` to extract.
   - Remaining active teammates retain full control until all survivors extract (`Victory` / `Partial Escape`), no rescuable crew remain (`Defeat`), or the 8-minute clock expires (`Time Expired`).

## Solo Practice & Multiplayer Flow
- **Solo Practice:** Select **Solo Practice** on the title screen to launch a 1-player local session and select any of the three maps without editing lobby limits.
- **Host Game:** Choose **Host Game** → leave `0.0.0.0` (binds LAN Wi-Fi and optional virtual LAN interfaces like Tailscale) and UDP port `31853` → **Create Lobby** (automatically discoverable on LAN via `UDP 31854`, or click **Copy** beside the displayed address).
- **Join Game:** Choose **Join Game** → select a discovered lobby under **Nearby Expeditions**, or enter the host's IPv4 address (`192.168.x.x` / `10.x.x.x` on LAN, or `100.x.y.z` on Tailscale) and UDP port `31853` under **Manual Connection** → **Connect**.
- **Preselection & Single-Player Lobby Flag:** Pass `--preview-bunker` or `--preview-woods` to preselect a map cleanly; `--development` lowers the multiplayer lobby minimum from `2` to `1`.
