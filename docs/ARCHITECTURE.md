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
| LAN discovery (`UDP 31854`) | Unreliable request / unicast reply | Independent `LanDiscovery` (`SLDR`/`SLDA`, RFC1918/local-only, global + per-IP rate limit) client probe + host lobby metadata (disabled in headless benchmarks and Solo Practice) |
| Endpoint & connection codes | Local UI / `Endpoint` helper | Offline parser for `IPv4`, `IPv4:port`, `[IPv6]:port`, Tailscale, and reversible `SL1-` Base32 + CRC-16 codes (no network traffic, NAT traversal, or auth) |
| Connection diagnostics | `ConnectionDiagnostics` + `Session` | Structured connection stages (`Validating` -> `Connected`/`Failed`/`Cancelled`), 14-category taxonomy, confirmed vs uncertain timeout separation, Linux/Windows/Android/Tailscale guidance, and privacy-redacted local clipboard export |

Stamp critical client commands with per-peer IDs and current round ID. Apply authoritative events once using a round-scoped monotonic event sequence. Use stable entity and task IDs. Reject stale rounds, invalid senders, unsupported versions, out-of-range values, and malformed or oversized payloads. Rate-limit commands and recovery requests. Keep frequently replaced packets small and measure actual packet size and packet rate.

No ordering is assumed across channels. Refuse or briefly buffer snapshots that depend on unapplied durable revisions. A recovery state atomically replaces durable state through its watermark. Discard older messages and apply any buffered newer events in sequence. Trigger recovery for persistent revision gaps or digest mismatches. Send low-frequency authoritative recovery checkpoints on a configurable schedule, observing bandwidth and applying bounded recovery timeouts. On incompatible generator or protocol versions, show the reason and return to lobby. On host loss, end the session. Host migration and mid-round joins are outside the initial scope.

## Simulation and synchronization

Start with a configurable 60 Hz simulation tick, 30 Hz input sends, 20 Hz snapshots, and a 60 FPS render target. Latch the newest valid held input, and neutralize it after a bounded silence interval. Resolve host movement, collisions, and rule outcomes on tick boundaries. Send critical events when committed. Replicate each timed phase reliably with the host-authorized duration and derive the displayed countdown locally. Use batched snapshots to carry frequently changing state.

Phase 03 freezes a baseline with full snapshots and server-driven movement presentation. Subsequently predict local movement only, reconcile to the authoritative pose at the acknowledged input sequence, and replay pending input using the matching collision revision. Keep other actors on an interpolation timeline with a bounded buffer. Reset smoothing for captures and other discontinuities. Tune smoothing, lead, and correction thresholds with measured latency and correction sizes. Use local effects triggered by state or gameplay events. Gameplay still resolves on the host independently of presentation.

Use a versioned binary schema with fixed-width fields and specified byte order. Start with a straightforward full actor representation. Evaluate coordinate quantization, bit packing, delta snapshots with a known baseline and periodic full refresh, and spatial interest filters individually. With at most ten players and one hunter, broad replication is the baseline. Local visibility limits presentation, so broad replication can disclose positions to modified clients. This is an accepted prototype trade-off for cooperative LAN play, subject to review.

## Deterministic map contract

Phase 04A uses generator v2. It carves a connected corridor backbone by randomized depth-first traversal of odd-coordinate cells. Candidate neighbors are considered north, east, south, west. It opens a configured number of randomly selected blocked edges from a row-major list without replacement, then carves bounded rectangles across connected anchors. Rooms create wider spaces and additional routes. The closed outer border, single reachable floor region, and retained dead ends create a mix of bends, intersections, escape routes and hiding candidates.

| Players | Grid | Cross-links before rooms | Room cuts | Objective candidates |
| --- | --- | --- | --- | --- |
| 1–5 | 23 × 17 | 9 | 4 | 3 |
| 6–7 | 27 × 21 | 14 | 5 | 4 |
| 8–10 | 31 × 25 | 20 | 6 | 5 |

Each tile is 48 px. Room cuts are 3–7 by 3–6 tiles and may overlap. A seeded initial spawn is followed by greedy maximin shortest-path placement with row-major ties and four tiles of minimum Euclidean separation. Exit and two hunter candidates favor sites far from initial spawns. Hunters must be at least five tiles from each spawn. Objective candidates are spread by graph distance from the exit and other objectives. Dead ends and wall corners are hiding candidates. The generator has six attempts with the same advancing PRNG stream. The host reports generation failure if all six fail.

The PRNG uses unsigned 32-bit state, initialized to the map seed. Each draw advances the state with `(1664525 * state + 1013904223) & 0xffffffff`. Bounded sampling rejects values at or above `2^32 - (2^32 mod bound)`, then takes the remainder. Generator decisions use integers and explicit ordered lists. The canonical v2 digest covers ASCII `SLMAP`, followed by little-endian u32 values for version, seed, zero-based attempt, tile size, theme, width, height, player count, cross-links, room cuts and objective count. Row-major tile bytes follow (0 wall, 1 floor). The final data contains spawn, objective, hunter, hiding and exit lists in that order, each encoded as a u32 count and u32 linear cell indices in placement order. SHA-256 is emitted as lowercase hex. The seed-zero vectors in the Godot regression pin the canonical geometry and placement across revisions.

Movement checks axis-separated sweeps at the existing bounded simulation speeds, using the entire 9 px player half-width against the logical tile grid. The grid supplies the visual floor and wall boundary as well as collision. `routes_connected(origins, required, overlay)` can check mandatory paths on a proposed tile grid. Its scope is connectivity, so a future mutation must also validate occupied positions and any feature-specific constraints.

## Phase 04A round protocol

- The normal game negotiates session protocol v2. Channel 3 reliably carries admission, roster state, world initialization, client acknowledgements and phase transitions. The world message contains a monotonic session-local round ID, generator version, seed, bounded integral generation configuration, digest, and a peer-to-cell assignment for each roster member. Clients validate the assignments against their locally regenerated candidates. Host and client use the same collision data.
- The host locks admission during initialization and waits up to eight seconds for each locked remote connection to acknowledge the current round and exact digest. Invalid data, a digest mismatch, a timeout or a departure during initialization aborts back to the lobby with a reason. A departure during countdown also aborts. Host departure clears the client session. Late joins and reconnects wait for a lobby.
- The lifecycle follows `LOBBY → WORLD_INITIALIZATION → COUNTDOWN → ACTIVE → ROUND_ENDED → RETURN_TO_LOBBY → LOBBY`. The host uses monotonic deadlines for the three-second countdown and 480-second round. On each reliable timed transition, clients anchor the display to local monotonic time and use half the ENet RTT as a bounded estimate of message travel time. Host phase transitions decide whether gameplay runs. Expiration is the implemented outcome. The host publishes a reliable final pose checkpoint when it ends the round. The host can return the roster to the lobby after results and generate a new round.
- Protocol v2 prepends a little-endian u32 round ID to the existing movement packets. Input and snapshots keep unreliable ordered channels 1 and 2. Snapshots still require the current reliable roster revision, and packet and tick ordering checks remain in place. World, phase, and acknowledgement messages are round-scoped. Session roster revisions remain monotonic across rounds. The Phase 03 workload explicitly selects v1 and retains the original arena, input/snapshot sizes and timing.
- The laboratory view uses a local palette and a following camera to render the shared grid. Bunker and forest have reserved theme IDs in the presentation catalog. Theme and renderer changes use the map data interface, while the HUD reads the local clock projection and camera follows the replicated local player.

## Trade-offs and alternatives

| Option | Assessment |
| --- | --- |
| P2P simulation | Avoids one permanent host but complicates rule authority, state agreement, and recovery. |
| Dedicated server | Isolates simulation timing from host rendering but adds a separate process to start and maintain for each LAN session. |
| TCP | Provides reliable ordered delivery. Older messages can delay later time-sensitive state on the same stream. |
| Raw UDP | Offers direct packet control but adds work for reliability, ordering, and peer management. |
| ENet over UDP | Fits mixed delivery and the selected engine stack. Validate Godot RPC overhead, channel mapping, and packet behavior on target builds. |

The listen server is easy to start on LAN. Host rendering and simulation compete for resources, host-local latency differs from remote latency, and host loss ends a round. Validate the host frame and tick budget with rendering on, measure remote latency separately, and test packet sizes, snapshot rates, prediction correction behavior, recovery cadence, and dynamic pathfinding cost before freezing tuned values.

### Phase 02 v1 fixture contract

The legacy Python fixture uses an unsigned 32-bit seed and integer-only PRNG state. Its PRNG starts at the seed and updates to `(1664525 * state + 1013904223) & 0xffffffff` per draw. Seed zero yields 1013904223 and 1196435762 as its first two outputs. For a bounded draw, reject values at or above `2^32 - (2^32 mod bound)` and return the accepted value modulo the bound. Consume draws in declared traversal order. Use origin at the upper left, x right and y down, row-major tie breaks, and the declared north/east/south/west neighbor order. Map configuration carries theme, grid dimensions, loop quota, and placement counts. Phase 04A pins production traversal and placements separately under generator v2.

The fixture serializes ASCII `SLMAP`, version u8, seed u32, theme u8 (0 lab, 1 bunker, 2 forest), width and height u16, and row-major tiles (0 wall, 1 floor). Then encode spawn, objective, holding, and extraction lists in that order, each with a u16 count followed by x/y u16 pairs sorted row-major. Multibyte values are little endian. SHA-256 covers these bytes and is emitted as lower-case hex. Peer agreement on the full configuration is checked separately. Distinct valid spawns and reachability to required cells must hold. An overlay that blocks occupied cells or required routes is rejected. The Python fixture checks this representation and synthetic grids. The fixture remains a regression for its original synthetic grids.

## Phase 03 arena baseline

The normal entry point is `ui/main.tscn`. `networking/session.gd` owns admission, the roster revision, the authoritative fixed tick and input acknowledgments. `gameplay/arena.gd` is a deterministic position-step function shared by the host's actors. `ui/arena_view.gd` draws read-only state, with independently switchable remote interpolation. `networking/telemetry.gd` collects statistics only during an explicit measurement window. The scripted workload drives the same session and actor input interface as the desktop menu.

| Channel | Phase 03 payload |
| --- | --- |
| 1, unreliable ordered | 16-byte little-endian input with u32 sequence, two float32 axes and u32 sprint bit. Host binds it to the RPC sender, checks roster, finite unit direction, sprint flag and increasing sequence, and applies a fixed speed once per step. Silent input expires after 250 ms. |
| 2, unreliable ordered | Little-endian full batch. A 16-byte header carries roster revision, server tick, snapshot sequence and actor count. Each 16-byte actor entry contains peer ID, float32 x/y and last processed input sequence. A client accepts the current roster revision and strictly increasing ticks and sequences. |
| 3, reliable ordered | Versioned lobby hello, admission rejection and authoritative full roster. The state includes lifecycle, current positions and tick for initial spawn or removal. The full roster is applied once per revision. The arena locks admissions at start. |

Protocol v1 supports one arena round per connection. Return to the lobby menu by disconnecting, then create a fresh session. Repeated full snapshots replace missed motion state. Durable recovery extensions, prediction, reconciliation, and advanced replication optimizations are deferred. Interpolation smooths remote poses without changing the authoritative position cache or benchmark inputs. Local client movement presentation uses the newest accepted authoritative pose.

## Phase 04B hunter and rescue

The normal menu negotiates protocol v3. The fixed arena workload still selects v1, and the procedural workload selects v2. All three use the original ENet channels and generator v2. The appended v3 snapshot trailer is two little-endian float32 coordinates and a u32 durable watermark. Input remains 16 bytes before the round stamp, with sprint and held rescue packed into the former sprint word. The host independently validates contact, line of sight, range, input freshness, hold duration, player eligibility and deadlines.

The host session advances `gameplay/hunter_round.gd` after validated player motion. Its six modes govern patrol, investigation, pursuit, search, atomic capture and recovery. Its separate navigation module caches a four-neighbor BFS field by origin cell, explicitly invalidates on topology notification and reconstructs routes in stable neighbor order. Movement shares the maze collision step. Sprint noise comes from actual displacement, and sight and hearing use the host grid. Client state is presentation data.

Channel 3 sends ordered change records and full checkpoints, including round ID, tick, durable watermark, affected player rows, current holds and teleport positions. Clients defer one newest snapshot behind a future watermark or roster revision, reject obsolete poses and request bounded checkpoint recovery on a persistent gap. Host ledger membership survives departures while pose membership follows the connected roster. Capture disables movement. Rescue, loss and expiry update each row through the same host simulation.

## Phase 04C complete cooperative loop

The normal menu negotiates protocol v4 (`complete_mode`, implying `hunter_mode`). Legacy workloads retain v1 (`arena`), v2 (`procedural`) and v3 (`hunter`). Generator v2 is unchanged. `gameplay/signal_round.gd` owns station descriptors (single terminals plus one two-pad relay when a qualifying second pad exists), single-action `E` resolution (rescue → unlocked exit → nearest incomplete station pad), integer work units (terminal 6 s, relay 18 s solo / 6 s co-op), shared fragment accounting, exit unlocking, 1 s extraction holds, optional single-shortcut door transactions (open 75 s, close 210 s, up to 3 attempts with 2 s retry, full occupancy/LOS/connectivity checks), flashlight battery (120 s charge, 0.5 s cooldown, forced-off rearm), and blackout intervals (10 s each, roster-band starts).

Protocol v4 adds **0 steady-state bytes** per input (20 B round-stamped, flag bit 2 = desired lamp) or snapshot (unchanged v3 trailer carrying the widened durable `hunter_watermark`). Reliable channel 3 carries binary `complete_delta` events (station rate, station completion+unlock, exit hold, lamp, blackout, door mutation+SHA-256), `complete_state` atomic checkpoints (10-player max-name initial checkpoint measured at 2,280 B, well under 4,096 B), `door_ack` confirmations (2 s resend, 5 s disconnect on unresolved ack), and `complete_recover` requests (including terminal recovery during `ROUND_ENDED`). Map initialization binds the descriptor SHA-256 to `map_ready`.

## Phase 05E.1 environment registry

The canonical map's existing `theme` integer is the environment ID. The registry separates shared generator configuration in `gameplay/environment_registry.gd` from local rendering and audio data in `ui/environment_presentation.gd`. Facility v2 retains its existing digest and remains the default. Bunker and Woods are gated previews built from the common connected floor grid. The host selects in the lobby, then the reliable world payload and existing map/descriptor acknowledgments commit the selection. Movement, navigation, objectives, the one shortcut and checkpoint recovery are shared across every profile. [Phase 05E architecture](reports/phase-05/PHASE_05E_ARCHITECTURE.md)

Phase 05E.5 added no runtime change. Selection stays a lobby-only message; full presentation adds no steady-state traffic in localhost runs. Bunker and Woods remain unreleased. [Acceptance and Phase 06 baseline](reports/phase-05/PHASE_05E_ACCEPTANCE.md)

## Phase 06C wire behaviour

Complete mode range-codes ENet datagrams and sends unchanged guest intent at 10 Hz; changes go immediately and are repeated twice. Packet layouts and 60/30/20 Hz rates are unchanged; the protocol version is 5. The host always disables VSync; a guest does so only while unfocused. [Phase 06C report](reports/phase-06/PHASE_06C_NETWORK_EFFICIENCY_REPORT.md)

## Phase 06D

No wire change. Telemetry records per-input host residence and guest response while a measurement is active. Compact snapshots remain experimental. [Report](reports/phase-06/PHASE_06D_OPTIMIZATION_REPORT.md)

## Phase 06E network freeze

Frozen production default remains **protocol v5 (`lossless`)**: ENet range-coder compression + unchanged-intent suppression (`~2,840 B/s` mean ENet per client at 7 players). Compact snapshots (v7, `~1,550 B/s`) remain opt-in pending two fixes: emitting `door_ack` after `complete_state` checkpoint recovery in `networking/session.gd` (affects both v5 and v7) and resolving `env0 positions converge > 0.045 px` in the staged compact driver. See [PHASE_06E_NETWORK_ACCEPTANCE.md](reports/phase-06/PHASE_06E_NETWORK_ACCEPTANCE.md).

## Phase 06F correctness closure

Both blockers are resolved: `complete_state` checkpoint recovery (`map_revision > 0`) now emits `door_ack` on both v5 and v7, and `tools/environment_rounds.gd` synchronization awaits post-idle `snapshot_received` while preserving exact convergence tolerances (`0.045 px` compact / `0.01 px` lossless). Production default stays **v5 (`lossless`)**, while **v7 (`compact`)** is now **eligible for Phase 07 physical LAN Wi-Fi validation**. See [PHASE_06F_CORRECTNESS_CLOSURE.md](reports/phase-06/PHASE_06F_CORRECTNESS_CLOSURE.md).
