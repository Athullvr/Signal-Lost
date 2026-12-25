# Phase 06A · Network architecture and diagnostic

**Scope:** localhost investigation on Godot `4.7.2.stable.arch_linux.ed1daf0bf`. No production transport, packet-format, simulation, rendering or gameplay changes were made for this investigation. Physical Wi-Fi delivery, wire traffic and input-to-visible latency remain unmeasured.

## Executive summary

- **Confirmed engine defect.** The pinned Godot ENet server wrapper puts the requested channel count into the incoming bandwidth argument. With the production argument of 3, it advertises 5 B/s. In a standalone 3 → 0 → 3 control, 72 → 181 → 74 of 181 unreliable submissions arrived. All three connections negotiated five underlying channels. Session traces also reproduced startup sender throttle limits of 1/32 and missing input sequences before RPC entry. This accounts for a reproduced uplink failure class. The historical isolated downlink failure still lacks evidence at the sender.
- **Confirmed scheduling failure.** A seven-peer renderer run took 45.698 wall seconds to complete 30 nominal simulation seconds. Roughly one-second gaps separated groups of eight physics steps. Individual simulated ticks peaked at 8.009 ms. The round's monotonic deadline continues to elapse while gameplay ticks and network polling fall behind. Phase 06B should treat host scheduling and the erroneous bandwidth limit as separate problems.
- **Confirmed workload failure.** Bunker 10 completed extraction before the old measurement ended. The opt-in `complete-mixed-deferred-extraction-v2` workload leaves the objectives, hazards and route to the exit active and defers extraction holds until sampling and checkpoint collection finish. The corrected Bunker 10 run measured 30.014 s with 20 matched checkpoints and 0 px error. Treat it as a new workload.
- **Unresolved incident.** The first Facility full-presentation host went through the application's disconnect path at runtime and exited 1. Its triggering callback was unrecorded. The Bunker 4 RTT spike was isolated to one guest and decayed. Neither trace identifies the initiating event.

## Provenance and safeguards

The worktree was clean at `cbe69a70b4dc4cd9f38143c6a97e679a6285ebdc` on `phase-05e-environments` at entry. The controlled probes use an isolated archive of that revision with the benchmark-only extraction change and a diagnostic overlay. The engine, controls and recorded raw traces are indexed in the [reproducibility manifest](../../../benchmarks/results/phase-06a/manifest.json). No MCP session was launched and `project.godot` had no `McpBridge` autoload.

The clone initially had an invalid origin push URL and a branch push-remote guard. During the audit, external tooling committed `6ade104d49c93a4887de2ad24116a647597d9de4`, including concurrent optional compact-snapshot work and the benchmark correction, and removed both overrides. The remote-tracking reflog recorded `update by push` at 15:57:27 local time. No commit, push, branch change or history rewrite was issued by the diagnostic. Local `master` began at `4b7d0de` and was not changed by the investigation. The optional compact snapshot code is outside this audit's stock v4 measurements.

Cross-checking start and finish timestamps later showed that a separate workspace session ran its own benchmarks concurrently with the first diagnostic series. This affects absolute CPU, pacing and RTT comparisons. The controlled VSync result is supported by the repeatable eight-tick-per-stall signature confined to the hidden interval, followed by restoration, and by the matching hidden probe with VSync off. Treat the full-presentation stall duration as an incident trace. The first trace-free stock Facility series also overlapped offline regressions and external trials, so it is retained as functional evidence only. The follow-up stock series used a separate time slot after those trials.

## Actual architecture

```mermaid
flowchart LR
  Guest["Guest frame input → intent sampler, 30 Hz"]
  HostInput["Local host intent"]
  Poll["Host main-loop ENet poll"]
  Tick["60 Hz physics callbacks → authoritative simulation"]
  Snap["20 Hz full pose batch"]
  Control["Reliable roster, phase, map and gameplay"]
  GuestPoll["Guest main-loop ENet poll"]
  View["Immediate local pose and interpolated remote poses"]
  Guest -->|"ch 1, unreliable ordered"| Poll --> Tick
  HostInput --> Tick
  Tick --> Snap -->|"ch 2, unreliable ordered"| GuestPoll
  Tick --> Control -->|"ch 3, reliable"| GuestPoll --> View
  GuestPoll -->|"map-ready, door ACK, recovery, ch 3"| Poll
```

| Area | Actual implementation |
|---|---|
| Entry and topology | `ui/main.tscn` and `ui/main.gd:_ready` compose one participating Session. `networking/session.gd:_ready, host_game, join_game` disable SceneMultiplayer relay, bind one UDP listener with up to nine remote peers, and connect every guest only to peer 1. No direct guest links, host migration or in-round admission. |
| Intent | `ui/main.gd:_process` samples movement, sprint and held interact and toggles lamp from InputMap. `Session._physics_process` uses a rate accumulator against simulation Hz. Every submission increments sequence. `_receive_input` binds the sender and `_accept_intent`/ `Protocol.read_input` verify round, increasing sequence, finite normalized axes and flags. Latest accepted intent overwrites the previous intent. |
| Simulation and ack | `Session._server_tick` uses fixed `1/simulation_hz` movement, generates host intent using the same validator, and expires stored intent after 0.25 s of simulation ticks. `Maze.move` or `Arena.move` validate collision. Acks advance when eligible player movement consumes an intent. Captured/inactive actors may still submit inputs accepted by the RPC validator without advancing their ack. Hunter, rescue, tasks, lamp, door, blackout and outcome run under host authority. |
| Scheduling | Defaults are 60 simulation Hz, 30 guest inputs/s and 20 host snapshot batches/s. Signals and callbacks share the main loop. Godot runs at most eight physics steps per process iteration in the measured build. `Session._process` drives deadline transitions, admission, retransmission/recovery and telemetry using local monotonic time. Clients reconstruct local deadlines from reliable phase durations. Production and harness set a 60 FPS process cap. |
| Poll vs flush | `SceneTree::process` polls the default and custom APIs before emitting process-frame and calling node process callbacks. `ENetMultiplayerPeer::poll` services ENet with zero timeout and drains the queued events. Stock `ENetMultiplayerPeer::put_packet` immediately calls ENet flush after queuing a send. Sending, servicing ACKs, receiving/dispatching RPCs and sampling telemetry are distinct. Physics callbacks and automatic receive polling both depend on main-loop progress. [Pinned SceneTree source](https://github.com/godotengine/godot/blob/ed1daf0bf/scene/main/scene_tree.cpp#L650) · [Pinned iteration code](https://github.com/godotengine/godot/blob/ed1daf0bf/main/main.cpp#L4575) · [Pinned ENet peer send/service](https://github.com/godotengine/godot/blob/ed1daf0bf/modules/enet/enet_multiplayer_peer.cpp#L152) |
| Replication | `Session._server_tick, _snapshot, _apply_snapshot, _decode_snapshot, _retry_pose` send a full batch including the hunter pose and durable watermark. A guest rejects old round, roster, sequence, tick or watermark and invalid coordinates. A future roster/watermark may defer the newest pose, replacing a prior deferred one. Reliable state can advance the guest tick past a pose before it applies. |
| Rendering | `ui/arena_view.gd:accept_snapshot, _position, _hunter_draw_position, _process` blend remote poses toward the new target over the elapsed host-tick interval, clamped to 10–200 ms. The guest's own pose uses the authoritative target immediately. The host draws its authoritative player state. There is no input prediction or reconciliation in the stock path. Topology revisions and captures reset affected interpolation. |
| Generated world | `Session.select_environment, _start_world, _accept_world, _accept_map_ack, _try_countdown` validate lobby selection and generator/configuration, send seed, stable theme in the settings, assigned spawn cells, layout digest and packed descriptor, and rebuild the layout locally. Complete mode acknowledges the descriptor-bound digest. The host waits for admitted remote acknowledgments before initial checkpoint and countdown. Initialization timeout or rejection returns to lobby. |
| Recovery | `Session._receive_complete_control, _process, _handle_control_message, _accept_door_ack` enforce the reliable watermark and map digest/revision. A gap persists 250 ms before requesting recovery, at most once per second. Host responds with roster plus checkpoint. Door ack mismatch leaves recovery pending, with checkpoint resend after 2 s and removal after 5 s. No map textures or full map grids are streamed. |
| Termination | `Session.finish_round, return_to_lobby, _peer_disconnected, leave` publish final durable summary and phase, clear round state on return, and update roster on guest loss. Host departure clears ENet and ends guest sessions. `ui/main.gd:_notification, quit_game` handle window close separately through audio shutdown and tree quit. |

### Counter and timestamp boundaries

| Field or trace | Meaning |
|---|---|
| Client telemetry `input_count` | `rpc_id` returned OK at submission. Even an immediate flush can discard an unreliable command at ENet. |
| Host telemetry `input_count` | Sender-bound input RPC passed application validation. Host-local commands are excluded. The trace separately records RPC entry, validator result and first application. |
| Host telemetry `snapshot_count` | One successful app broadcast. App upload is payload bytes multiplied by remote roster size. |
| Client telemetry `snapshot_count` | Pose applied by `_apply_snapshot`. Includes a deferred pose replay if it is accepted within the window. Separate trace counts RPC entry and accepted sequences. |
| App bytes | `PackedByteArray.size()` at configured boundaries. Includes received control and input bodies even if rejected. Snapshot download is counted only after the playing guard. No RPC envelope or ENet headers. |
| Transport bytes/packets | ENet reset-on-read process counters, aggregated on the host. Datagram counts include control, pings, acknowledgments and retries. One datagram can carry multiple commands. Loss estimate is for reliable traffic and is unavailable before the first loss epoch. These counters cannot identify individual on-wire input loss. |
| Window | `tests/arena_workload.gd:_on_snapshot` opens and closes telemetry on observed authoritative ticks. Client boundaries can move forward when lagging or deferring a snapshot. Raw elapsed seconds come from each process's monotonic clock. Convergence is the intersection of sampled authoritative ticks, not a delivery ratio. |

## Application packet inventory

Application bytes below exclude the Godot RPC envelope, ENet command/datagram headers and UDP/IP/link overhead. Binary fields use the fixed widths in `networking/protocol.gd`. Reliable control uses the Variant envelope in `Session._send_control/_control`. Variable-size control is event driven and independent of the snapshot cadence.

| Message and fields | Application bytes | Mode, cadence, recipients |
|---|---:|---|
| `_receive_input`: sequence u32, x/y f32, flag mask u32 (sprint, interact, lamp), v2+ round u32 | Arena 16, generated 20 | Ch 1 unreliable ordered, 30 Hz per guest to host. 600 B/s each remote uplink at v4. |
| `_snapshot`: revision/tick/seq/count u32, N × {peer ID u32, position f32 × 2, applied seq u32}, v2+ round u32, v3+ hunter x/y f32 and watermark u32 | v1 `16+16N`, v2 `20+16N`, v3/v4 `32+16N` | Ch 2 unreliable ordered, 20 Hz, one logical full batch to all N−1 guests. v4: 96/144/192 B for 4/7/10. |
| `hello`, `reject`: version/name or reason. `state`: revision, playing, roster, positions, tick and three configured rates | Name/roster dependent. On ordinary 32-bit-valued fields, `hello` 40 + padded name UTF-8 bytes, `reject` 32 + padded reason, `state` 88 + per-name dict entries + 20 B per position. | Ch 3 reliable. Hello one guest→host per join, rejection one host→guest, state host→N−1 at admission, roster changes, activation and return. |
| `environment`, `world`, `map_ready`, `phase`: environment ID, world metadata/digest/assignments/descriptor, ACK digest/error, phase duration/outcome/reason | Selection 36 B. Facility world 524/608/692 B previously measured at 4/7/10. Successful map-ready about 116 B. Phase 64 B + padded reason. | Ch 3 reliable. Lobby selection on change or guest arrival. World and phase go to each guest. Each guest ACKs once per round. |
| `hunter_event`, `hunter_state`, `complete_state`: round, watermark, tick, status/holds/snaps or checkpoint state | Variable. Prior hunter hold start/cancel and rescue examples 128/96/168 B. Checkpoint includes variable roster, ledger, pose and summary data. | Ch 3 reliable. Broadcast events as they occur, checkpoints on initialization and terminal state, targeted on recovery. |
| `complete_delta`: round/seq/tick u32 and kind byte, typed body, Variant envelope | 40 + padded (13 + body). Station rate 60/64/68 B for 0/1/2 operators, station completion 60, exit hold 60, lamp 64, blackout 56, door 96. | Ch 3 reliable to N−1, once per state change. Shortcut commit contains old/new revision, tile, old/new values and 32-byte digest. |
| `door_ack`, `hunter_recover`, `complete_recover`: round, revision/digest or requested event/map watermark | Door 38 B binary, 72 with envelope. Recovery 40 B hunter / 56 B complete for ordinary 32-bit values. | Ch 3 reliable guest→host, one ACK per applied mutation, recovery limited to once/s per requester. |

The application caps received control at 256 B on the host and 4,096 B on a guest. They are per-message validation bounds. A maximal guest-sized message broadcast to nine peers would contribute 36,864 application bytes before transport overhead. That bound is not a measured checkpoint size or a sustained traffic estimate. For a representative complete Facility 7 reference, the Phase 05E headless trace measured about 3,557 application and 4,291 ENet B/s per client, and 21,344 application and 25,741 ENet B/s at the host. Physical wire totals are unavailable. [Phase 05E raw evidence index](../phase-05/PHASE_05E_ACCEPTANCE.md)

| Total players | Per guest pose down + input up | Host pose up + input down | Host-guest links |
|---:|---:|---:|---:|
| 4 | 1,920 + 600 = 2,520 B/s | 5,760 + 1,800 = 7,560 B/s | 3 |
| 7 | 2,880 + 600 = 3,480 B/s | 17,280 + 3,600 = 20,880 B/s | 6 |
| 10 | 3,840 + 600 = 4,440 B/s | 34,560 + 5,400 = 39,960 B/s | 9 |

These are full-delivery rates before reliable events and transport. Host snapshot bytes scale with both actor count and recipient count. At 7 players, omitting sorted roster IDs could save 560 B/s per guest. Replacing actor float32 x/y with two u16 coordinates could save a further 560 B/s, contingent on coordinate bounds and collision-safe rounding. Reducing full snapshots from 20 to 15 Hz would save 720 B/s per guest and increase the nominal snapshot interval from 50 to 66.7 ms. This is a poor trade until latency is characterized. Per-actor ack fields are useful for diagnostics and future reconciliation. Sending only the recipient's ack would lose the single shared payload and require comparing the CPU cost of per-peer encode/send work.

## ENet delivery investigation

`Session.host_game` calls `create_server(port, 9, 3)`. In the pinned engine, `create_server` passes 0 in the channel slot and `max_channels + SYSCH_MAX` into the inbound bandwidth slot. The client negotiates the expected five internal channels, but ENet initially advertises the accidental 5 B/s inbound budget. ENet's bandwidth limiter can drive the sender throttle limit to 1/32. Its outgoing-command path frees suppressed unreliable commands before socket send. This coexists with the RTT-driven throttle and normal reliable delivery. [Pinned wrapper](https://github.com/godotengine/godot/blob/ed1daf0bf/modules/enet/enet_multiplayer_peer.cpp#L56) · [Pinned argument signature](https://github.com/godotengine/godot/blob/ed1daf0bf/modules/enet/enet_connection.cpp#L42) · [ENet limiter](https://github.com/lsalzman/enet/blob/master/host.c#L355) · [Pinned unreliable suppression](https://github.com/godotengine/godot/blob/ed1daf0bf/thirdparty/enet/protocol.c#L1382) · [Upstream issue](https://github.com/godotengine/godot/issues/123254)

The standalone A/B/A probe held payload size, send cadence, poll cadence, loopback and client channel request fixed. The respective server channel arguments `3 / 0 / 3` yielded `72 / 181 / 74` receipts of 181 attempted submissions per run. The affected connections hit a throttle limit of 1. The `0` control retained the five negotiated channels and the default ENet throttle mechanism. It was used solely in the probe. [Raw sequences and throttle samples](../../../benchmarks/results/phase-06a/enet-channels.jsonl)

In the corrected seven-player headless round, each guest submitted 1,051 input sequences through the measurement endpoint including warmup and between 931 and 960 per guest reached the host. The host accepted all received sequences. All six guests sampled a minimum throttle limit of 1. During the main 30 s portion, guests received 600 pose RPCs each and accepted 596, consistent with reliable-state precedence and mode-dependent pose validation. Accepted input acknowledgments are a different population, since new commands supersede old commands and ineligible actors cannot consume them.

The prior rendered procedural probe independently observed 90 submissions, 26 RPCs, 26 accepted and sender throttle 5/32 then 9/32. This is consistent with the startup suppression mechanism. Neither the current experiment nor the historical data assigns the exact proportion of every older deficit to sender throttle versus transport/receiver effects. The earlier two-snapshot guest received only 14 ENet datagrams vs 72 for others and had only 456 application bytes including the rescue message. It cannot be explained by stale-game-pose rejection. Only one common checkpoint remained because that guest recorded ticks 288 and 306 while the other traces ended at 300. The sender's per-peer downlink throttle and socket-level sequence trace from that run are unavailable. [Prior investigation and raw links](../../../benchmarks/RENDERED_HOST_DIAGNOSTIC.md)

## Host scheduling and latency

The instrumented pair used seven peers, Facility seed 2026, 5 s warmup, 30 s tick-tagged measurement, 60/30/20 Hz, stock v4 packet format and no change to project VSync. The rendered host requested full presentation. `Engine.get_frames_drawn` and process/physics callback traces are separate. Automatic poll count is inferred from the process callbacks and pinned SceneTree call site. It is not a socket trace. Trace buffering and two-second exports add overhead, so these are diagnostic runs.

| Condition | Wall measurement | Host ticks / wall s¹ | Process/poll proxy Hz¹ | Draw Hz¹ | Snapshot submit Hz¹ | Tick P95 / P99 | Frame P95 / P99 / max |
|---|---:|---:|---:|---:|---:|---:|---:|
| Headless | 29.993 s | 60.01 | 59.90 | unavailable | 20.01 | 1.208 / 3.616 ms | unavailable |
| Rendered | 45.698 s | 40.48 | 37.43 | 37.43 | 13.50 | 1.333 / 3.204 ms | 18.499 / 774.954 / 1,037.529 ms |

¹ From the first active process callback through tick 2,100, including warmup. Active clock progressed 34.976 s headless and 51.855 s rendered in those spans. Host application accepted 162.25 and 165.33 remote inputs per wall second respectively across this active span. Guests remained near their own 30 Hz wall-clock submission rate even when the host processed only eight fixed steps in an approximately one-second frame. The host then accepted a burst of queued inputs in a poll. Many were overwritten before a physics tick consumed them. Tick timing is elapsed monotonic time around the server tick body, including any preemption during that body. Both runs passed functional checks and converged at 20 and 19 shared checkpoints respectively with 0 px divergence. The rendered result fails nominal wall-time comparability. No compositor event trace was recorded for this run, so the trigger of its spontaneous stalls remains unidentified.

### Controlled window test

The short matrix used seven peers, the procedural Facility workload, seed 2026, four seconds of warmup and a five-second tick-tagged measurement. Compatibility ran through X11/XWayland on Hyprland 0.56.2, Mesa 26.2.5 and Intel UHD. The display was 1920×1080 at 144 Hz. A controller sampled the actual host window workspace and focus and sampled process CPU from `/proc/<pid>/stat` approximately four times per second. For the hidden pair, the controller moved only the benchmark window to an unopened special workspace for 4.5 s after activation, then restored it. Both moves were verified by the compositor. The first two attempts used obsolete Hyprland dispatch syntax and remain in the raw records as unsuccessful window controls.

| Condition | Process/poll Hz² | Physics/tick Hz² | Host input RPC/s² | Host snapshots/s² | Host CPU, % of one core³ | Result |
|---|---:|---:|---:|---:|---:|---|
| Visible, VSync on, cap 60 | 60.00 | 59.89 | 109.22 | 20.00 | 24.68 | pass, process max gap 25.45 ms |
| Headless, cap 60 | 60.00 | 60.00 | 103.53 | 20.04 | 3.91 | pass |
| Visible, VSync on, cap 15 | 15.00 | 59.99 | 111.82 | 20.04 | 12.79 | pass, mean poll interval ≈67 ms |
| Inactive workspace, VSync on | 39.72 | 42.40 | 108.32 | 14.16 | 6.32 while hidden | failed, phase expired before all measurement/convergence samples |
| Inactive workspace, VSync off, cap 60 | 60.00 | 60.00 | 102.63 | 20.04 | 21.79 while hidden | pass, process max gap 29.03 ms |
| Same workspace, fully occluded, VSync on | 37.58 | 40.70 | 165.48 | 13.54 | 6.06 while covered | failed, four consecutive gaps near one second |
| Same workspace, fully occluded, VSync off | 60.00 | 60.00 | 94.84 | 20.04 | 21.02 while covered | pass, process max gap 32.57 ms |
| Minimize requested, VSync on | 60.00 | 60.00 | 95.40 | 20.04 | 25.35 | request did not leave a verified minimized window |

² Averages from first active process callback through the last callback at or below the target tick, including the restoration period. Frame production was the same as the process rate in graphical cases. All listed input RPCs were accepted. In the VSync-on hidden segment specifically, four consecutive 990–1,002 ms frame intervals advanced exactly eight ticks each. The process/poll rate was about 1 Hz, physics about 8 Hz, and snapshot submissions averaged about 2.7/s there. The clock still spent about four real seconds. Only 539 simulation ticks had run after 12.713 s of active wall time, before the expected convergence end at tick 600. ³ For visible/headless cases, from the first 8 active wall seconds as observed by the runner. CPU includes all threads in the host process. The input averages include early join-related throttling and are not directly comparable between the short cases. [Compositor actions and CPU samples](../../../benchmarks/results/phase-06a/window-matrix-lua.json) · [Full scheduler trace summary](../../../benchmarks/results/phase-06a/trace-summary.json)

The occlusion pair ran after the other workloads. A temporary fullscreen Wayland window covered the XWayland host on the same workspace for 4.5 s. Geometry and fullscreen mode were verified. This reproduced the four one-second intervals and eight ticks per interval with VSync enabled, without requiring a workspace switch. The VSync-off probe completed the requested window in 5.000 s. In an earlier unsuccessful workspace move, the mapped host reported no focus and maintained 60 Hz. That is an observation rather than a separate controlled focus-only condition. [Occlusion actions, geometry and CPU](../../../benchmarks/results/phase-06a/occlusion-matrix.json)

These trials establish a VSync-dependent loss of host pacing when the XWayland surface is inactive or fully covered on this machine. The host waits between Godot main-loop iterations. The fixed-step ceiling reduces simulation progress while ENet services fewer polls. A frame cap of 15 still allowed 60 physics ticks/s but slowed network polling. The exact blocking function in Mesa, XWayland or the compositor remains unidentified. A main-thread stack or swap/present trace during a controlled hidden interval could distinguish those layers. The minimize attempt did not establish a minimized condition. VSync defaults were not changed.

### Timing semantics

ENet RTT is the smoothed reliable-ACK sample using its service clock. It can include peer poll waits and sender main-loop stalls. The telemetry reads the smoothed estimate approximately once per second. It is neither a sampled UDP-only path delay nor a gameplay latency measurement. It can lag the triggering stall because of smoothing and sample cadence. The raw Bunker 4 outlier was concentrated in guest slot 3. At 12.37 s into its window, its sampled RTT increased to 116 ms with ENet variance 194 ms, then decayed through 93, 78, 65, 54, 46 and 40 ms. Other guests did not show that spike. The host accepted 2,699 of about 2,700 submissions during the longer 30.84 s tick-tagged window. A repeat had worst guest RTT P95 23 ms, P99 24 ms. No application failure or particular delay source is established for this incident. [Failed and repeated configurations](../../../benchmarks/results/phase05e5-20261225T041454Z/manifest.json)

The new trace matches a guest's local input creation/submission sequence to the first accepted snapshot with that exact applied ack, using only that guest's clock. Independently, it matches host RPC acceptance to first use on the host's clock. These two elapsed series overlap and must not be added. A missing exact ack can be a dropped, overwritten or unacknowledged input, or an ineligible actor or truncated trace. The distributions are conditional on an observed exact ack and do not represent failed commands.

| Facility 7 condition, slot 2 | P50 | P95 | P99 | Max | Samples |
|---|---:|---:|---:|---:|---:|
| Headless submission → accepted ack | 50.004 ms | 50.303 ms | 67.040 ms | 83.544 ms | 590 |
| Rendered submission → accepted ack | 49.980 ms | 65.693 ms | 1,033.465 ms | 1,034.013 ms | 561 |
| Headless host RPC → first applied | 16.265 ms | 16.598 ms | 16.819 ms | 51.453 ms | 881 |
| Rendered host RPC → first applied | 16.212 ms | 16.827 ms | 992.523 ms | 996.415 ms | 836 |

Worst guest sampled transport RTT P95 was 26 ms headless and 443 ms rendered. The latter coincided with sustained callback stalls. Capture-to-photon and input-to-visible-response are unavailable. A client can accept a pose before drawing it, and remote display interpolation adds time. Preserve the raw sequences, data and tail distributions for Phase 06B.

## Unexpected Facility host termination

The first Phase 05E Facility full-presentation attempt logged five escapes, the last at tick 831, then host stderr `ARENA failure: Disconnected.` and an exit-time presentation summary. The runner observed host code 1 while waiting for measurement/convergence, with only the `start` command file present. There was no round terminal marker or planned close. The default string comes from `Session.leave()`, and `tests/arena_workload.gd:_on_ended` sends exactly that reason to `_fail` on an unplanned leave. The normal WM-close path calls `quit_game` and exits via the tree. Transport loss on a guest uses “Host disconnected.” These facts narrow the immediate path to application session leave. UI has several callbacks that call `session.leave()` with the default reason. Nothing in the retained log identifies a specific UI action or other caller, and the same GPU driver messages occur in successful runs. The rerun passed. [Original failed manifest and sibling logs](../../../benchmarks/results/2026-12-25/630bd1e1543a369088a42738ea3274d7a55b883f/complete-7-da20057b335841e6ae7e4efbdb3c0b73/result.json)

The scratch trace records `leave` reason, tick, failure flag and GDScript call stack. It recorded planned shutdowns in successful runs. A reproduction should also record explicit Leave route/button, window-close notification, OS exit code/signal, harness markers and client disconnect reason. Avoid inferring human interaction from a generic reason. The earlier 04B rendered exit remains a separate unresolved failure.

## Benchmark comparability

The 05E complete v1 driver stages players near task pads, uses real input to repair and opens the exit, then automatically approaches and interacts. At Bunker 10 all ten escaped roughly 15 s into measurement on both attempts. The runner correctly failed the requested duration. The benchmark declared no bandwidth acceptance for those shortened trials. The prior runs remain archived.

`--world complete --defer-extraction` requests `complete-mixed-deferred-extraction-v2`. It preserves real objective holds, blackout, door, active hunter and movement toward the exit. The driver withholds exit holds until each peer finishes its sample and post-window checkpoint, then continues running the first-round driver until extraction or normal timeout. The correction is benchmark-only and opt-in for every environment and player count. It cannot guarantee a full window if gameplay legitimately defeats everyone and it can leave actors waiting in exit range late in the sample. Report the activity mix and outcome. Compare v2 only to v2, since escape events and movement/LED state of escaped players affect rates in v1. Historical workloads and production rules retain their original semantics.

Bunker 10 ran the corrected 5 s / 30 s window with 5 fragments, revision 2, partial escape, all seven checks passing and 20 common ticks at 0 px. The trace-free recheck measured 29.995 s, peak guest ENet 5,256 B/s and host ENet 47,115 B/s. The original four-player arena fixture also passed its 3-second trace-free smoke with 20 common ticks, zero position error and exit code 0 on all four processes. These are functional checks. Phase 05E and the prior rate/compression experiments remain separate historical comparisons.

The new headless Facility 7 baseline used three sequential trace-free runs after the offline tests and separate workspace benchmarks had finished. Every run passed all seven checks, reached revision 2 and partial escape, and had 20 shared checkpoints at 0 px. Each window measured 29.999–30.000 wall seconds. These 30-second samples support a local comparison baseline.

| Trial | Peak guest ENet B/s | Host ENet B/s | Host tick P95 / P99 | Worst guest ENet RTT P95 | Guest snapshot Hz |
|---|---:|---:|---:|---:|---:|
| 1 | 4,249.3 | 25,339.6 | 1.226 / 3.532 ms | 23 ms | 19.97–20.00 |
| 2 | 4,241.5 | 25,220.4 | 1.157 / 3.508 ms | 23 ms | 19.90 |
| 3 | 4,249.3 | 25,462.5 | 1.280 / 3.637 ms | 25 ms | 19.87 |

The rendered performance baseline is still open because of the long-window stall and overlap with other trials. A fresh visible full-presentation run must hold duration and window state fixed before being used as an optimization comparator. [Raw trial index](../../../benchmarks/results/phase-06a/manifest.json)

In the traced Facility 7 paired measurement, guest slot 1 submitted 29.98 inputs/s and accepted 19.88 snapshots/s headless. With the rendered host it submitted 30.00 inputs/s but accepted 13.02 snapshots/s. Host ENet upload/download changed from 19,320/6,124 to 12,692/6,108 B/s. Host datagram upload/download changed from 145.67/197.58 to 97.82/194.30 per second. The reduced downlink traffic in the rendered run accompanied a lower simulation and update rate. It is not an efficiency gain.

The separately produced `phase06-bandwidth-rates.json` records historical v1 headless means per guest of about 4.29 KB/s stock, 3.33–3.36 KB/s with existing range coding and 3.51 KB/s at 15 Hz snapshots. The compact experiment artifact records three hunter comparison failures at the original tolerance. Those artifacts did not measure wire traffic or the controlled host failure modes, and they are not paired with v2. [Rates artifact](../../../benchmarks/results/phase06-bandwidth-rates.json) · [Compact experiment failures](../../../benchmarks/results/phase06-bandwidth-compact-failed-hunter-tolerance.json)

### Reproduction

Use loopback UDP and run workloads sequentially. Leave the graphical window visible for the visible baseline. The low-level control and scheduler instrumentation live under the local evidence directory. The raw manifests label archive copies as `uncommitted` because they have no Git metadata. The reproducibility manifest binds them to the exact archived source and overlays.

```bash
evidence="$PWD/benchmarks/results/phase-06a"
trial_tree=$(mktemp -d /tmp/signal-06a-replay-XXXXXX)
git archive cbe69a70b4dc4cd9f38143c6a97e679a6285ebdc | tar -x -C "$trial_tree"
patch -d "$trial_tree" -p1 < "$evidence/deferred-extraction.patch"
godot --headless --path "$trial_tree" --editor --import
ln -s "$evidence/runs" "$trial_tree/benchmarks/results"
cd "$trial_tree"
python tools/arena_bench.py --world complete --players 7 --warmup 5 --duration 30 --seed 2026 --repeat 3 --defer-extraction --port 31924
python tools/arena_bench.py --world complete --environment 1 --players 10 --warmup 5 --duration 30 --seed 2026 --repeat 1 --defer-extraction --port 31922
python tools/arena_bench.py --world arena --players 4 --warmup 1 --duration 3 --seed 2026 --repeat 1 --port 31923

python "$evidence/signal-06a-trace.py" "$trial_tree"
python tools/arena_bench.py --world complete --players 7 --warmup 5 --duration 30 --seed 2026 --repeat 1 --defer-extraction --port 31874
python tools/arena_bench.py --world complete --players 7 --warmup 5 --duration 30 --seed 2026 --repeat 1 --defer-extraction --port 31875 --render-host --full-presentation
godot --headless --path "$trial_tree" --script "$evidence/enet_channels_probe.gd"
python "$evidence/window_matrix_lua.py" "$trial_tree" hidden-vsync hidden-no-vsync
python "$evidence/occlusion_matrix.py" "$trial_tree"
```

The Lua matrix script writes named logs. Copy the controller and use a fresh evidence directory to retain the original run records. For a packet-level follow-up, start a loopback capture filtered to the runner's UDP port, e.g. `tcpdump -i lo -s 0 -w phase06a-loopback.pcap 'udp and port 31875'`, then match ENet sequence-bearing commands to the game traces where possible. Capture was unavailable here. On Wi-Fi use the actual host interface and all participating peers, report capture direction and layer, and keep transport loss and missing application updates separate.

### Regression checks

The isolated diagnostic source passed 4,972 Godot assertions: arena 28, procedural 1,855, hunter 46, complete 1,555, multi-environment 1,454 and selection 34. All 11 Python tests passed. The earlier instrumentation-free Bunker correction attempt is retained separately: it finished the window, but the initial fixture stopped issuing intent after sampling and therefore timed out. The corrected driver continued input until escape or normal termination. No production outcomes or availability gates were changed.

## Architecture trade-offs

| Model | Scaling, consistency and fit |
|---|---|
| Full mesh | N(N−1)/2 peer links vs N−1 with the listen host. It could distribute ownership, but any-state-to-all broadcast, per-link reliability and disagreement resolution can still cost quadratic total bytes. More firewall/configuration points, no clear common authority, harder capture/door arbitration. |
| Dedicated authoritative | Same basic traffic scaling and strong authority as listen server. Keeps render pacing off the authoritative process and puts all players on remote client paths. Requires an extra service/device or separate local server process, LAN discovery and operator lifecycle. A separate process on the same host is an escalation option if display stalls cannot be contained. |
| Deterministic lockstep | Intent-only replication can reduce state traffic, but each step waits on delayed peers or needs delay buffers. The current floating-point movement, time-based gates, AI, events and recovery would need cross-platform deterministic replay. Slow or disconnected peers can stall everyone. |
| Rollback | Speculative local response and rollback could reduce perceived latency. Replaying multi-actor collisions, timeouts, AI, topology and reliable outcomes dramatically increases state-history and side-effect complexity. Local prediction with host reconciliation is smaller and preserves current authority. |
| Authoritative listen server | One endpoint, straightforward offline deployment, seeded initialization and one canonical outcome. Host gets local responsiveness and owns the load/failure domain. Fanout grows with actor count × guest count, which fits the measured scale. A failed host ends the session. Preserve this architecture while testing the host main-loop failure. |

## Ranked Phase 06B backlog

| Priority | Problem and evidence | Candidate and expected benefit | Risk and acceptance test |
|---|---|---|---|
| P0, high confidence | Accidental 5 B/s advertised budget and repeated pre-RPC input suppression | Prefer a verified engine fix or use the supported default server channel argument with the existing explicit client negotiation, subject to tests. Leave RTT-based congestion behavior intact. | Wire/engine interop, invalid-channel admission and first-exchange regressions. Repeat 3/0/3 and 4/7/10 full admission, channels 1/2/3, initial seconds, 30 s delivery, revision recovery and physical Wi-Fi. |
| P0, high confidence on failure mechanism | Main-loop stalls stop polls and cap catch-up while the wall clock continues | Compare a measured host-specific pacing alternative and supported run-in-background mode. Escalate to process separation only if required. | Uncapped CPU/GPU, tearing and altered phase pacing. Validate window-state matrix and foreground parity, deadlines and removal/recovery during stalls. Raising max physics steps can create bursts and does not restore polling. |
| P0, medium confidence on caller class | Generic unplanned session leave ended Facility | Add named lifecycle reason/source diagnostics and preserve runner process status before teardown. Reproduce safely with deliberate Leave versus WM close on test peers. | Log noise and leaking unrelated user input. Record transition and exit markers only. Require several visible full-presentation passes. |
| P1, high confidence on observed delay | Balanced localhost ack near 50 ms, much worse tail during stalls | Repeat local-clock sequence traces after the two P0 fixes. If response remains poor, prototype local-only prediction with revision-matched reconciliation, capture/escape resets and collision parity. | Jitter, prediction corrections and map desync. Compare player-visible latency independently of transport RTT, authoritative equality and correction distributions. |
| P2, conditional | Startup missing inputs and rate budget | Redundancy can cover random loss but correlated sender suppression would discard the redundant packet too. Batching inputs trades bandwidth for added age and requires defining older intent handling. Current 20-byte latest-intent path suffices after stability fixes unless healthy Wi-Fi proves otherwise. Snapshots are already batched across actors. | Duplicates, stale interaction flags and inadvertent buffer latency. Test only if sequence traces show a residual problem. |
| P2, low need | Payload far below 10 KB/s before wire overhead | Evaluate experimental compression or position quantization only against a stable wire baseline. Delta encoding would need a per-recipient base, loss recovery and periodic full refresh. Adaptive rates reduce bytes at the cost of inconsistent state age. Interest management would complicate cooperative/capture state and visibility. | CPU, collision rounding, wrap, extra recovery or transitions. Compare with stock v4, check hunter/actor precision and recovery separately, and keep full snapshots if savings are unnecessary. |

For Phase 06B, freeze the corrected workload and raw manifest format, validate the ENet channel correction independently, then measure and address host scheduling before rerunning sequence and latency instrumentation. Repeat matched 30 s controls before a full-duration seven-player physical Wi-Fi round and a 10-player scale check. Keep packet-format experiments downstream of these gates. Physical network loss, the isolated Bunker RTT trigger and the first Facility leave caller remain unresolved.
