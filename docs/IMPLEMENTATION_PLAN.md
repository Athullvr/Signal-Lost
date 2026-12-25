# SIGNAL LOST implementation plan

Phases 04A and 04B share the original six-hour core gameplay budget. The phase budgets total 24 hours from the assessment start. They are working allocations, with later time recoverable by reducing optional polish and optimization. Each phase depends on the prior gate. Document a failed foundational gate and its resolution or blocker before starting dependent work.

| Phase and budget | Deliverables | Acceptance and tests |
| --- | --- | --- |
| **01. Context engineering · 1 h** | Workspace inventory, six context documents, decisions and handoff | Verify the six files cover the assignment, agree on scope and gates, and distinguish decisions, hypotheses, and evidence. |
| **02. Environment validation and testing harness · 2 h** | Pin Godot version, validate desktop and headless execution, scaffold scripted peer runner and result manifest, inventory LAN devices and tools, freeze generator v1 contract and fixtures | Run one headless and one graphical process. Confirm two-process ENet connectivity, including a real LAN smoke test if a second device is available. Validate channel provisioning, counter availability, runner exit codes and timeouts, and deterministic generator fixture outputs. Record network access and impairment limits. |
| **03. LAN networking foundation and baseline measurements · 3 h** | Host/join by IP, identity and lobby flow, authoritative movement slice, versioned messages and recovery, frozen baseline | Exercise 4, 7, and 10 peers under scripted movement. Verify start bounds, host participation, duplicate-safe events, input validation, disconnect handling, state recovery, and raw timings and bandwidth outputs. Label each topology. |
| **04A. Procedural world and round lifecycle** | Seeded laboratory, graph validation, verified world start, separated spawns, countdown, timeout, lobby reset and a procedural harness | Validate 100 seeds each at 4, 7 and 10 players, simulate protocol failures, and exercise the independent-peer matrix with map agreement, movement, expiry and restart. |
| **04B. Remaining core gameplay** | Hunter and noise, visibility and battery, tasks and fragments, captures and rescues, blackout, mutation, extraction and outcomes | Complete multiplayer rounds. Cover all end conditions, operator loss, rescue expiry, solo fallback, two-player interaction and reachability after accepted and rejected mutations. |
| **05. Atmospheric visual and audio engineering · 3 h** | Distinct themes, lighting and shadows, hunter and player animation, local effects and positional sound, readable lobby/HUD/results | Play a rendered round. Verify sight cues, blackout usability, objective readability, spatial cues, results, and frame cost on the development machine. Confirm presentation adds no network messages. |
| **06. Networking optimization · 3 h** | Full-game baseline, predicted movement and reconciliation, remote interpolation, measured comparison of candidate optimizations | Run matched workload pairs. Test convergence with collision changes, loss, and capture transitions. Retain optional optimizations only with measured benefit and passing correctness tests. Document target misses and regressions. |
| **07. Multiplayer evaluation and regression testing · 3 h** | Player-count matrix, seven-player Wi-Fi round, impairment scenarios where supported, raw results and summary | Complete and compare the defined matrix and force all terminal outcomes. Verify synchronized final state and test recovery after impairment. Record device, peer roles, topology, and gaps. |
| **08. Packaging, technical documentation and demonstration · 3 h** | Native desktop build, host/join instructions, engineering report, reproducible benchmark commands and demo checklist | Launch the exported build from a clean directory and join a real LAN peer. Complete a smoke round. Check that every reported metric links to raw data and the demo can be followed without internet gameplay services. |

## Priority and deadline fallback

1. Protect LAN authority, stable rounds, the complete cooperative loop, map connectivity, observability, and seven-player validation. Build a playable end-to-end slice during Phase 04 before tuning individual systems.
2. Use one shared ruleset across the three themes with distinct palettes, silhouettes, lighting, and ambient sound. Use simple looping animation, a small effects budget, one robust mutation type, and reusable task interactions if time is tight.
3. Use direct IP entry, compact full snapshots, and a small set of benchmark scenarios first. Cut optional LAN discovery and unproven delta or interest-management variants before cutting required mechanics, recovery, or measurement.
4. Keep an exportable build in hand by confirming the desktop launch path early. Use fixed seeds for regressions and preserve remaining time for assembly, Wi-Fi validation, and packaging.

## Risks and dependencies

- **LAN logistics.** Confirm a second device, Wi-Fi peer reachability, and the seven-player test setup early. Validate process capacity on localhost while securing real Wi-Fi time. Document blocked runs and verified topology.
- **Map mutations and recovery.** Use bounded candidate changes and a reachability check. Commit one authoritative revision and test reordering, recovery, and collision updates together.
- **Host contention.** Profile a rendered host independently of headless runs. Keep the hunter's path requests bounded and simplify particles and shadows if they dominate frame budget.
- **Schedule pressure.** Timebox speculative changes and preserve the working baseline. If a required mechanic, foundational gate, or benchmark target misses, record the miss and its impact on assessment readiness.

## Phase 05E environment expansion

| Stage | Deliverable | Acceptance boundary |
|---|---|---|
| 05E.1 | Shared profile registry, deterministic preview layouts, v4 world initialization and local presentation contracts | Frozen Facility digests, valid preview layouts for 4–10, acknowledgment and recovery tests, one rendered Facility localhost smoke |
| 05E.2 | Forgotten Bunker art, regions, material steps and audio | Distinct reinforced environment with complete shared objective and shortcut presentation. Preview remains gated. |
| 05E.3 | Hollow Woods terrain, outposts, vegetation, effects and audio | Organic but legible boundaries, shared LOS and traversal, clear extraction. Preview remains gated. |
| 05E.4 | Host selection, release gates and cross-environment evaluation | Only validated environments appear in the picker. Run distinct environment workloads and preserve Facility controls. |

[Detailed handoff](reports/phase-05/PHASE_05E_ARCHITECTURE.md)
