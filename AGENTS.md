# SIGNAL LOST agent instructions

## Purpose

Deliver a polished 2D top-down cooperative survival horror game for 4–10 players on local Wi-Fi in a 24-hour assessment. Explicitly validate seven simultaneous players. The game should demonstrate measurable network efficiency, responsive controls, and reliable synchronization.

## Primary interviewer requirements (mandatory)

These take precedence over every other engineering objective.

1. Achieve the lowest practically possible network consumption without negatively affecting gameplay.
2. Support multiplayer over local LAN Wi-Fi, with no internet access, external servers or cloud services.

- Treat bandwidth as a constrained optimization: responsiveness, authoritative correctness, synchronization and reliability are fixed constraints. Reject savings that add unacceptable latency, visible movement degradation, unreliable events or divergence.
- Prioritize 6–7 players; keep 10 supported.
- Reduce both application payload and transport overhead. Report uplink, downlink, host aggregate, packet frequency and latency separately.
- Experimental target, not a guarantee: below 2 KB/s per client at seven players (from about 4.29 KB/s ENet). Always state the measurement layer.
- Every optimization needs a controlled before-and-after experiment, and every decision must be explainable in the technical interview.
- Do not claim the challenge is satisfied without physical LAN Wi-Fi validation.

## Stack and invariants

- Use Godot 4.7.2 stable, GDScript, and native desktop builds. Develop on Omarchy (Arch Linux). Record the exact Godot build in test artifacts.
- Use an authoritative, player-hosted listen server and Godot's ENet transport over UDP. The host participates and uses the same gameplay rules and validation as clients.
- Clients send intent. The host owns movement, collisions, hunter AI, objectives, captures, rescues, maze changes, extraction, and the round clock.
- Synchronize with replaceable snapshots and reliable gameplay events. Version the protocol and map generator. Generate the base map from the same seed, configuration, and generator version on every peer.
- Preserve a route to remaining required objectives, rescue locations for current captives, and extraction for eligible players whenever the maze changes.
- Render lighting, particles, animations, and audio locally. Simulate gameplay noise from in-game actions. Keep gameplay independent of internet services, cloud hosting, or external databases.

## Working conventions

- Use typed GDScript at module boundaries. Keep scene composition, gameplay rules, network messages, and instrumentation easy to trace. Reuse Godot features and existing project code where practical.
- Implement the smallest playable feature through its normal entry point. Keep tunable rules and test settings in configuration. Record proposed stack changes and supporting evidence before adoption.
- Start each session by reading this file, [docs/PROGRESS.md](docs/PROGRESS.md), and [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md). Use [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md), [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), and [docs/BENCHMARK_SPEC.md](docs/BENCHMARK_SPEC.md) as the reference for their respective areas.
- Inspect the existing work and Git status when available. Preserve user changes, completed phases, and prior measurement records. Resume from the recorded handoff and avoid restarting finished work.
- Update the relevant specification when a decision changes. Update `docs/PROGRESS.md` at each phase handoff with evidence, blockers, open decisions, and the exact next action.

## Testing and phase gates

- Execute the authorized phase only. Verify its acceptance criteria and record any failed foundational criterion as a blocker before dependent work proceeds.
- Test deterministic generation, collision and authority checks, event replay and recovery, maze connectivity, and round resolution. Exercise a participating host and remote clients through a complete LAN round and validate the supported player counts in the benchmark matrix.
- Instrument before tuning. Freeze a reproducible baseline, compare equivalent workloads, and retain raw outputs, build identifiers, and configuration. Report localhost and Wi-Fi evidence separately.
- Label application payload, measured network traffic, transport RTT, and gameplay latency separately. State unavailable metrics and failed runs explicitly. Never fabricate values, promote targets to results, or describe an optimization as beneficial without evidence.

## Development-tool policy

- Use Godot MCP for visual inspection, runtime debugging, scene inspection, and automated interaction.
- Use screenshot-driven iteration during visual engineering.
- Never run MCP-managed gameplay sessions concurrently with official network benchmarks.
- Stop the MCP runtime and verify `McpBridge` autoload removal from `project.godot` before benchmarking or exporting.
- Preserve the existing Python benchmark harness.
- Exclude MCP artifacts (such as `.mcp/`) from production exports.
- Never disable security approval mechanisms merely for convenience.

- Store raw captures with addresses, third-party references, and local tool state in ignored paths such as `.local-evidence/` or `benchmarks/results/`. Use address-free game captures for public documentation.

## Mandatory interview preservation & release isolation

- **Frozen interview submission (`v0.9.1`):** Published `v0.9.1` (and `v0.9.0`) release tags, downloadable assets, published SHA-256 checksums, public `master`, public `README.md` `v0.9.1` download links, and existing interview architecture documentation are frozen. Never move tags, replace assets, rewrite history, or delete releases.
- **Branch isolation:** Keep ongoing `v1.0.0` development isolated on the local `development/stable-v1` branch. Do not modify public `README.md` during ongoing development or describe unreleased functionality as publicly available.
- **Permanent LAN-first architecture:** Signal Lost must remain a LAN-first, offline-capable multiplayer game requiring zero internet connection, cloud services, accounts, VPNs, or external matchmaking. Preserve the authoritative ENet listen-server architecture, deterministic local map generation, and low-bandwidth replication. Keep **Local Network** as the default hosting mode, keep internet connectivity optional/independent (failures must never block LAN gameplay), and never automatically expose gameplay ports to the internet.
- **Release authorization policy:** Completing a phase or passing acceptance tests does not authorize a release. Do not commit, push, merge into `master`, upload release assets, or publish any new release (`v0.9.2`, RCs, or `v1.0.0`) without explicit authorization from the project owner.
