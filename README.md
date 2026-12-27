![Signal Lost — a light cuts through the dark interior of the Containment Facility](assets/ui/lab-backdrop.png)

# SIGNAL LOST

*Darkness separates you. Survival brings you together.*

**v0.9.1 Playtest Update · Windows / Linux / Android**

Signal Lost is a top-down cooperative survival horror game for **2–10 players**, with **4–7 recommended** and Solo Practice for learning the controls, objectives, and all three environments. Explore a shifting maze, recover enough signal fragments to unlock extraction, and decide how far to go back for someone the Hunter caught. All three maps—**The Containment Facility**, **The Forgotten Bunker**, and **The Hollow Woods**—are independently selectable in normal multiplayer and Solo Practice. Native device and physical Wi-Fi acceptance remain in progress.

## Game vision

Survival depends on cooperation, awareness, and trust. Every expedition puts the crew in unfamiliar territory with limited light and a threat that reacts to their movements. Exploration, resource management, and shared objectives pull the team forward. Rescuing a crewmate can send it back into danger.

The long-term goal is atmospheric horror that friends can play across platforms, including over a local network without a dedicated server or internet connection. Future updates will use versioned releases and playtest feedback to guide new environments and gameplay improvements. [Read the game vision](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/GAME_VISION.md).

- **Atmospheric horror** through darkness, environmental storytelling, spatial audio, and uncertainty.
- **Cooperative survival** through shared objectives, capture, and rescue.
- **Replayability** through procedural layouts and dynamic encounters.
- **Accessible multiplayer** through offline LAN, cross-platform controls, and direct connections.
- **Efficient engineering** through lower network usage with gameplay quality as a fixed constraint.

## Gameplay showcase

| Containment Facility · desktop | Cooperative relay · staged development capture |
| :---: | :---: |
| ![Containment Facility expedition](docs/screenshots/phase-08c2-desktop/env_facility_1280x720.png) | ![Two staged crew members operating a relay](docs/screenshots/phase-05b4-screenshots/05-coop-relay.png) |
| **Forgotten Bunker · desktop** | **Hollow Woods · desktop** |
| ![Forgotten Bunker gameplay](docs/screenshots/phase-08c2-desktop/env_bunker_1280x720.png) | ![Hollow Woods gameplay](docs/screenshots/phase-08c2-desktop/env_woods_1280x720.png) |

[See the full gallery, including the Hunter, lobby, and Android-layout touch controls](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/screenshots/README.md).

## Core gameplay

1. **Explore.** Learn the procedural layout, check your route back, and spend flashlight battery where you need it. Blackouts reduce visibility, and a dynamic shortcut can change the route during the round.
2. **Restore the signal.** Repair terminals or activate the cooperative relay to collect fragments. Two players working both relay pads finish faster. Collect the required fragments before the eight-minute timer expires.
3. **Keep the crew alive.** Sprinting and machinery can draw the Hunter, who pursues on sight. Captured players have a limited rescue window. Reach them and hold the interaction control to bring them back.
4. **Extract.** Once the exit unlocks, reach it and hold the interaction control. Get everyone out for Victory. The other outcomes are Partial Escape, Defeat, and Time Expired.

## Environments

| Environment | Availability |
| --- | --- |
| **Containment Facility** | Selectable in normal multiplayer and Solo Practice. Research rooms and machinery corridors frame the route to an extraction bulkhead. |
| **Forgotten Bunker** | Selectable in normal multiplayer and Solo Practice. Fortified corridors, barracks, and heavy blast doors. |
| **Hollow Woods** | Selectable in normal multiplayer and Solo Practice. Winding woodland paths, isolated buildings, and an evacuation gate. |

## Platform support and installation

Download the [v0.9.1 Playtest Update](https://github.com/Athullvr/Signal-Lost/releases/tag/v0.9.1). Verify packages with the [SHA-256 manifest](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/SHA256SUMS-v0.9.1.txt) or the [desktop installer manifest](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/SHA256SUMS-v0.9.1-native-installers.txt). [Desktop installation and uninstall instructions](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/DESKTOP_INSTALLATION.md).

| Platform | File | Install and launch |
| --- | --- | --- |
| Windows x86-64 Installer | [`Signal-Lost-v0.9.1-Windows-x86_64-Setup.exe`](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/Signal-Lost-v0.9.1-Windows-x86_64-Setup.exe) | Run the per-user installer to add **SIGNAL LOST** to the Start Menu (with an optional Desktop shortcut) and Programs & Features uninstall entry. |
| Windows x86-64 Portable | [`Signal-Lost-v0.9.1-Windows-x86_64.zip`](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/Signal-Lost-v0.9.1-Windows-x86_64.zip) | Extract the whole ZIP. Keep `signal-lost.exe` and `signal-lost.pck` together and launch the EXE. |
| Linux x86-64 AppImage | [`Signal-Lost-v0.9.1-Linux-x86_64.AppImage`](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/Signal-Lost-v0.9.1-Linux-x86_64.AppImage) | `chmod +x` and run `--appimage-extract-and-run --install-desktop` to add launcher integration, or run it directly. |
| Linux x86-64 Portable | [`Signal-Lost-v0.9.1-Linux-x86_64.zip`](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/Signal-Lost-v0.9.1-Linux-x86_64.zip) | Extract the ZIP, then run `./signal-lost.x86_64` from the extracted directory. |
| Android ARM64 | [`Signal-Lost-v0.9.1-Android-arm64-debug.apk`](https://github.com/Athullvr/Signal-Lost/releases/download/v0.9.1/Signal-Lost-v0.9.1-Android-arm64-debug.apk) | Sideload the debug-signed APK using `adb install -r <apk>` or allow installation from the trusted app opening the APK. [Android setup and testing guide](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/ANDROID_MULTIPLAYER_GUIDE.md). |

For source setup, see the [developer guide](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/DEVELOPMENT.md).

## How to play

Choose **Solo Practice** to practice in any of the three maps. For a crew expedition, choose **Host Game**, create a lobby on UDP port `31853`, pick an environment, and share the host’s LAN address and port privately. Guests choose **Join Game** and enter those details.

| Action | Desktop | Android |
| --- | --- | --- |
| Move | WASD or arrow keys | Left thumbstick |
| Sprint | Hold Shift | Hold **SPRINT** |
| Repair, activate, rescue, extract | Hold E | Hold **ACT** |
| Flashlight | F | Tap **LAMP** |
| Expedition menu | Esc | Tap **Menu** |

[Read the full gameplay guide](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/GAMEPLAY_GUIDE.md).

## Multiplayer connectivity

The game supports offline direct-IP play on a shared physical Wi-Fi LAN. One player runs an authoritative listen server and plays alongside the crew. Guests connect to that host over ENet UDP. Everyone must use matching wire protocol and generator versions. Use the default settings and the same preview version for ordinary sessions.

Tailscale is an optional, externally managed connection for remote groups. Ordinary LAN play has no Tailscale, internet, or cloud service dependency. [Physical LAN guide](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/LAN_TEST_GUIDE.md) · [Optional remote setup](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/REMOTE_MULTIPLAYER_TAILSCALE.md).

## Engineering architecture

```mermaid
flowchart LR
    HostInput["Host player input"] --> Host["Authoritative listen server"]
    Guests["Windows, Linux, Android guests"] -->|ENet UDP input intent| Host
    Host -->|Unreliable ordered movement snapshots| Guests
    Host -->|Reliable events, seed and checkpoints| Guests
    Host --> World["Movement, Hunter, objectives and extraction"]
    Guests --> Local["Deterministic map and local presentation"]
```

All peers generate the base map from the same seed, configuration, and generator version. Desktop and touch feed shared input. Production v5 suppresses unchanged input between keepalives and uses ENet range coding. Experimental v7 adds compact fixed-point snapshot serialization. Reliable gameplay events and checkpoint recovery keep durable state synchronized separately from replaceable poses. Matched pre- and post-Android comparisons protect desktop rendering. [System architecture](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/ARCHITECTURE.md) · [Networking](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/NETWORKING.md).

## Performance benchmarks

Phase 06F matched **seven-player localhost laboratory** workload, including a participating host. Figures are **combined uplink and downlink ENet bytes per second per remote client**.

| Configuration | ENet B/s per remote client | Role |
| --- | ---: | --- |
| Reference v4 | 4,249.2 | Baseline |
| Lossless v5 | 2,898.9 | Production default |
| Compact v7 | 1,549.5 | Experimental candidate, 63.5% below v4 |

The post-Android desktop v5 laboratory run measured **2,892.3 ENet B/s per remote client** and **0.0 px** convergence error at seven players. Matched desktop menus were pixel-identical after the viewport fix. The three environment comparisons showed small frame differences from particles. Physical Wi-Fi traffic and airtime remain unmeasured. [Results and limitations](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/BENCHMARK_RESULTS.md) · [Methodology](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/BENCHMARK_SPEC.md) · [Visual parity report](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/reports/phase-08/PHASE_08C2_CLOSURE_REPORT.md).

## Version history and roadmap

- **v0.8.2 Desktop Preview** introduced standalone Linux and Windows packages.
- **v0.9.0 Cross-Platform Preview** adds the Android ARM64 build and shared desktop and touch input.
- **v0.9.1 Playtest Update** opens Containment Facility, Forgotten Bunker, and Hollow Woods in normal multiplayer and Solo Practice, lowers standard lobbies to 2–10 players, and adds desktop installers alongside portable archives.
- **v1.0.0 planned** as the first stable release after physical Wi-Fi and human multiplayer validation.

[Changelog](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/CHANGELOG.md) · [Roadmap](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/ROADMAP.md).

## Developers and contributors

Developer and playtester credits will be listed separately as names and roles are verified and approved. [Contributor and credit guidance](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/CONTRIBUTING.md).

## Validation status and documentation

| Area | Current evidence |
| --- | --- |
| Linux | Two exported instances started a normal two-player expedition. Omarchy launcher verified. |
| Windows | Export verified. Native runtime pending |
| Android | APK export and debug signature verified. Physical runtime pending |
| Desktop presentation | Visual parity verified under matched conditions |
| Multiplayer laboratory | Localhost validation complete, including seven simultaneous peers |
| Human multiplayer and remote Tailscale | Pending |
| Physical offline Wi-Fi | Pending, including the seven-player acceptance run |

[Documentation index](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/README.md) · [Technical report](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/TECHNICAL_REPORT.md) · [Historical reports](https://github.com/Athullvr/Signal-Lost/blob/v0.9.1/docs/reports/README.md).
