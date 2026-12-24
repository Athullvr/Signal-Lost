# SIGNAL LOST architecture

## Authority and module boundaries

A native Godot listen server runs the authoritative simulation and a local player view. Remote clients send movement and interaction intent. The server binds each command to its connection identity, validates speed, collision, state, reach, and relevant cooldowns, and decides all gameplay outcomes. The host player's commands enter the same simulation through a local adapter.

| Module | Ownership |
| --- | --- |
| Session | LAN host and join, peer identity, lobby, protocol compatibility, round start barrier, disconnect handling |
| Round simulation | Fixed ticks, actors and collision, hunter and pathfinding, tasks, noise, capture and rescue, clock and outcome |
| Map | Versioned base generation, canonical layout digest, revisioned mutable cells, reachability validation |
| Replication | Message encoding, input sequencing, snapshots, event delivery, state recovery |
| Presentation | Lobby, HUD, results, camera, lighting, animation, audio, prediction and interpolation views |
| Benchmark harness | Scripted input, timestamps and counters, reproducible scenarios, result export |

Keep these boundaries in a small set of scenes and scripts. Presentation reads simulation and replication state. The networking layer has no dependency on rendering or audio.

## Network contract

Begin with discrete intent and full compact snapshots. Use one replaceable packet type per ordered channel to avoid competition between streams. Confirm channel provisioning and actual delivery semantics during the Phase 02 smoke test.

| Logical channel | Delivery | Contents |
| --- | --- | --- |
| Client input | Unreliable ordered | Round ID, input sequence, movement direction, sprint and held-interaction bits |
| Snapshots | Unreliable ordered | Round ID, host tick, latest processed input sequence for recipient, map and gameplay revisions, batched actor transforms and transient state |
| Session and gameplay | Reliable ordered | Lobby and start barrier, seed and configuration, critical gameplay intents, captures, rescues, fragments, map revisions, blackouts, extraction and phase changes |
| Recovery | Reliable ordered | Rate-limited full durable state, current map overlay, and the event, map, and host-tick watermarks for that state |

Stamp critical client commands with per-peer IDs and current round ID. Apply authoritative events once using a round-scoped monotonic event sequence. Use stable entity and task IDs. Reject stale rounds, invalid senders, unsupported versions, out-of-range values, and malformed or oversized payloads. Rate-limit commands and recovery requests. Keep frequently replaced packets small and measure actual packet size and packet rate.

No ordering is assumed across channels. Refuse or briefly buffer snapshots that depend on unapplied durable revisions. A recovery state atomically replaces durable state through its watermark. Discard older messages and apply any buffered newer events in sequence. Trigger recovery for persistent revision gaps or digest mismatches. Send low-frequency authoritative recovery checkpoints on a configurable schedule, observing bandwidth and applying bounded recovery timeouts. On incompatible generator or protocol versions, show the reason and return to lobby. On host loss, end the session. Host migration and mid-round joins are outside the initial scope.

## Simulation and synchronization

Start with a configurable 60 Hz simulation tick, 30 Hz input sends, 20 Hz snapshots, and a 60 FPS render target. Latch the newest valid held input, and neutralize it after a bounded silence interval. Resolve host movement, collisions, and rule outcomes on tick boundaries. Send critical events when committed. Replicate a host-tick deadline and derive the displayed countdown locally. Use batched snapshots to carry frequently changing state.

Phase 03 freezes a baseline with full snapshots and server-driven movement presentation. Subsequently predict local movement only, reconcile to the authoritative pose at the acknowledged input sequence, and replay pending input using the matching collision revision. Keep other actors on an interpolation timeline with a bounded buffer. Reset smoothing for captures and other discontinuities. Tune smoothing, lead, and correction thresholds with measured latency and correction sizes. Use local effects triggered by state or gameplay events. Gameplay still resolves on the host independently of presentation.

Use a versioned binary schema with fixed-width fields and specified byte order. Start with a straightforward full actor representation. Evaluate coordinate quantization, bit packing, delta snapshots with a known baseline and periodic full refresh, and spatial interest filters individually. With at most ten players and one hunter, broad replication is the baseline. Local visibility limits presentation, so broad replication can disclose positions to modified clients. This is an accepted prototype trade-off for cooperative LAN play, subject to review.

## Deterministic map contract

Generator v1 proposal uses an integer tile grid and seeded randomized depth-first carving from a fixed root. Visit candidate neighbors in a fixed north/east/south/west order and draw from an explicitly specified integer PRNG. Add loops from a sorted list of blocked edges, then place spawn, objective, holding, and exit cells from ordered eligible candidates using fixed tie breaks. Theme changes visuals and declared grid parameters only. Freeze PRNG arithmetic, seed width, coordinate origin, candidate sort order, and canonical tile and placement encoding with test vectors before v1 is accepted in Phase 02. Avoid relying on engine RNG internals, floating-point geometry, or container iteration order for generation. Test repeatability across processes and supported builds.

Send seed, config, generator version, and canonical digest at start. The host checks the initial map before the readiness barrier. At runtime the host tests each proposed modification against an occupancy and reachability check, then sends the mutation and new revision. Recovery transmits the mutable overlay and relevant actor/task state relative to the original map.

## Trade-offs and alternatives

| Option | Assessment |
| --- | --- |
| P2P simulation | Avoids one permanent host but complicates rule authority, state agreement, and recovery. |
| Dedicated server | Isolates simulation timing from host rendering but adds a separate process to start and maintain for each LAN session. |
| TCP | Provides reliable ordered delivery. Older messages can delay later time-sensitive state on the same stream. |
| Raw UDP | Offers direct packet control but adds work for reliability, ordering, and peer management. |
| ENet over UDP | Fits mixed delivery and the selected engine stack. Validate Godot RPC overhead, channel mapping, and packet behavior on target builds. |

The listen server is easy to start on LAN. Host rendering and simulation compete for resources, host-local latency differs from remote latency, and host loss ends a round. Validate the host frame and tick budget with rendering on, measure remote latency separately, and test packet sizes, snapshot rates, prediction correction behavior, recovery cadence, and dynamic pathfinding cost before freezing tuned values.
