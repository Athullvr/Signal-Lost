# Phase 05E final multi-environment acceptance (2026-12-25)

## Executive summary

**Status: automated acceptance passes with the limitations below. Release acceptance is not complete.** Bunker and Woods stay gated. Manual play, visual and listening review, and a physical LAN round are outstanding. Phase 06 has not started.

- All Godot suites and 11 Python tests pass.
- A staged four-peer driver passed in Facility → Bunker → Woods → Facility in one connected session (`failed=0`).
- Benchmarks: 10 of 12 matrix configurations passed first time. Facility 7 rendered passed on rerun. **Bunker 10 failed twice** and has no full-window measurement.
- Traffic is essentially unchanged from the Phase 04C and Phase 05 Facility baselines.

Revision: suites ran at `763f39a`. External automation then committed `630bd1e`, which adds only the two new acceptance tools. No `gameplay/`, `networking/` or `ui/` file differs between them. Godot `4.7.2.stable.arch_linux.ed1daf0bf`, Intel i5-13450HX, Intel UHD (ADL-S GT0.5), `gl_compatibility`, XWayland. Topology: **localhost only**.

## Environment inventory

| ID | Environment | Released | Generator note |
|---|---|---|---|
| 0 | The Containment Facility | yes | default, unchanged |
| 1 | The Forgotten Bunker | no | needs `--development` |
| 2 | The Hollow Woods | no | needs `--development` |

## Regression results

| Suite | Checks | Suite | Checks |
|---|---|---|---|
| environment | 73 | hunter | 46 |
| audio | 53 | arena | 28 |
| interface | 22 | procedural | 1855 |
| actors_landmarks | 14 | multi_environment | 1454 |
| lighting | 15 | bunker | 687 |
| complete | 1555 | woods | 844 |
| selection | 34 | Python unittest | 11 |

All had 0 failures, errors and warnings. Headless boot and graphical boots (default, `--low-lighting`, `--development`) exited 0 cleanly. `McpBridge` is absent from `project.godot`.

## Gameplay coverage

Driver: `tools/environment_rounds.gd`. Four real ENet peers in one process (two full-presentation, two session-only), seed 2026. **This is staged, not manual play:** the host teleports players onto pads, beside the hunter and onto the exit; timings are shortened.

| Mechanic | Facility | Bunker | Woods | Method |
|---|---|---|---|---|
| Init, seed and digest agreement, distinct spawns | pass | pass | pass | production |
| Independent movement, wall collision, convergence | pass | pass | pass | client intent |
| Shortcut change and digest agreement | pass | pass | pass | production, short timer |
| Two terminals and cooperative relay, fragment sync | pass | pass | pass | teleport + client interact |
| Hunter detection and capture | pass | pass | pass | victim placed beside hunter |
| Held rescue | pass | pass | pass | rescuer teleported |
| Extraction, all four escaped, outcome agreement | pass | pass | pass | teleport + interact |
| Return to lobby, clean restart, selection kept | pass | pass | pass | production |

Not exercised: long-range hunter navigation and pursuit around walls (only a one-cell approach here; the benchmark runs hunter pursuit but does not assert route quality), players walking to objectives, blackout observation, defeat by total capture, and any manually played full round.

The driver's first attempt failed (22 checks) because the game's own input polling overwrote the driven intent for the two full-presentation peers. That was a test-tool bug; the raw log is kept.

## Bandwidth comparison

30 s window, 5 s warmup, seed 2026, 60/30/20 Hz, headless. B/s, up plus down. "App" is application payload, "ENet" is transport including ENet overhead. **Neither is wire traffic** (no UDP/IP/link headers).

| Environment | Players | Outcome | Client app | Client ENet | Host app | Host ENet |
|---|---|---|---|---|---|---|
| Facility | 4 | partial escape | 2,577–2,578 | 3,306–3,308 | 7,734 | 9,921 |
| Facility | 7 | partial escape | 3,557 | 4,290–4,291 | 21,344 | 25,741 |
| Facility | 10 | partial escape | 4,544–4,547 | 5,281–5,286 | 40,916 | 47,562 |
| Bunker | 4 | time expired | 2,470–2,473 | 3,172–3,177 | 7,418 | 9,526 |
| Bunker | 4 (repeat) | time expired | 2,542 | 3,264–3,266 | 7,627 | 9,795 |
| Bunker | 7 | partial escape | 3,569 | 4,303–4,304 | 21,412 | 25,818 |
| Bunker | 10 | **failed** | — | — | — | — |
| Woods | 4 | partial escape | 2,574 | 3,302–3,303 | 7,722 | 9,906 |
| Woods | 7 | partial escape | 3,569 | 4,302–4,304 | 21,414 | 25,818 |
| Woods | 10 | partial escape | 4,551–4,564 | 5,293–5,306 | 41,074 | 47,733 |

- **Environments:** at 7 and 10 players they are within 0.5% of each other. At 4 players Bunker is 1–4% lower. Its event mix and outcome differ; this was not a controlled test of the cause.
- **Against earlier baselines (Facility):** Phase 04C host ENet 9,920 / 25,744 / 47,543–47,570 and Phase 05 9,922 / 25,731 / 47,577. Current values are within 0.1%. Client ENet also matches.
- **Scaling:** host ENet grows 9.9 → 25.7 → 47.6 KB/s. Both the connection count and each client's stream grow with players.

**Bunker 10:** both attempts ended with `complete round ended before full measurement window completed`. All 10 players extracted (`VICTORY`) about 15 s into the window, so extraction works but the staged workload is too fast for this layout. Over that partial 15.2 s window: host app ≈43.8 KB/s, host ENet ≈50.7 KB/s, one sampled client ENet ≈5.7 KB/s. **These are not comparable with the 30 s rows.** The workload was not altered.

## Host simulation performance

Headless runs. Tick times in ms; rates observed at clients; RTT is ENet transport RTT, worst client, not gameplay latency.

| Env / players | Tick p50 / p95 / p99 / max | Snapshot Hz | Input Hz | RTT p50 / p95 / p99 ms |
|---|---|---|---|---|
| Facility 4 | .152 / .292 / .578 / 1.443 | 19.8 | 30.0 | 23 / 23 / 23 |
| Facility 7 | .124 / .359 / .828 / 2.079 | 19.7 | 30.0 | 23 / 26 / 28 |
| Facility 10 | .197 / .404 / 1.073 / 3.230 | 19.5 | 30.0 | 23 / 25 / 27 |
| Bunker 4 | .174 / .404 / .884 / 2.208 | 19.3 | 29.2 | 24 / **93 / 116** |
| Bunker 4 (repeat) | .193 / .334 / .747 / 2.173 | — | — | 23 / 23 / 24 |
| Bunker 7 | .150 / .328 / .901 / 2.981 | 19.9 | 30.0 | 23 / 25 / 27 |
| Woods 4 | .133 / .310 / .878 / 2.014 | 19.8 | 30.0 | 23 / 23 / 24 |
| Woods 7 | .176 / .373 / .899 / 2.812 | 19.5 | 30.0 | 23 / 29 / 31 |
| Woods 10 | .169 / .389 / 1.275 / 3.547 | 19.5–19.6 | 30.0 | 23 / 26 / 28 |

- The Bunker 4 RTT outlier did not reproduce. Cause unknown.
- CPU and memory (sampled at 1 Hz from `/proc`): headless host 2.0–2.7% of one core and 140–143 MiB peak RSS; headless clients about 0.7–1.3% and 139–144 MiB.
- Every passing matrix run: 0.0 px position divergence on 20 matched ticks, map revision 2 agreed, 0 checkpoint recovery requests, 0 log errors or warnings. The only disconnects in passing runs are the planned ones.

## Full-presentation rendering performance (7 players)

Host renders with HUD, lighting, effects and audio; the `PRESENTATION` line confirms `low_quality=false effects=true muted=false`, HUD and voice frames, viewport 880×675, 60 FPS cap. Windows were visible and **no VSync workaround was used**.

| Environment | Frame p50 / p95 / p99 / max ms | Tick p95 | Host ENet | Client ENet | Peak voices |
|---|---|---|---|---|---|
| Facility (rerun) | 16.669 / 17.018 / 17.352 / 19.715 | .327 | 25,688 | 4,276–4,291 | 4 |
| Bunker | 16.667 / 17.030 / 17.418 / 19.905 | .322 | 25,773 | 4,289–4,306 | 5 |
| Woods | 16.666 / 17.122 / 17.664 / 19.815 | .438 | 25,765 | 4,289–4,302 | 7 |

Presentation adds no steady-state traffic (within 0.3% of headless). The rendered host process used 212–223 MiB and about 10–11% of one core. The sampler also recorded a second, unidentified entry with the same arguments in each rendered run (about 90 MiB, near 100% of a core over its sampled life); it is excluded and unexplained.

**First Facility rendered attempt failed:** the host left the session mid-round (`ARENA failure: Disconnected.`) after 5 of 7 players extracted. The workload does not produce that message; a Leave Session button does, so input on the visible window is a plausible but **unconfirmed** cause. The rerun passed.

## Initialization overhead

Not re-measured in this phase; figures are from 05E.1 and 05E.4.

- World init is 524 / 608 / 692 bytes of application payload at 4 / 7 / 10 players for Facility. 524 bytes was measured at 4 players for all three environments.
- Environment selection is a lobby-only reliable message of 36 bytes per guest, sent on change and to a joiner only when the choice is not Facility. It adds nothing to the round stream.

## Map switching and interface validation

- Facility → Bunker → Woods → Facility without restarting: agreement, presentation atlas, canopy, audio bank and cleanup all passed. Lobby had no playing ambience, machinery or spatial voices.
- Resource monitors after each round: nodes 621 and orphans 0 (first round 621); objects 3,166 → 3,183; resources 66 → 73 → 71; video memory 51.9 → 52.2 MB. One cycle shows no runaway growth but cannot rule out a slow leak.
- Long names truncate with an ellipsis. Arrow keys reach all three cards, accept selects, guests cannot select, and the selected card is marked.
- **Sizes:** the window manager tiled the window, so requested resizes were not honoured exactly. Native captured viewports were 930×713 (windowed), 1408×1080 (fullscreen on 1920×1080), 930×523 and 833×1042. At the narrow size the layout stacks and scrolls. No offscreen sizes were used.
- Screenshots are in the gitignored results directory because the lobby shows the LAN address.

## Production activation status

**Not applied.** To release after manual acceptance:

1. `gameplay/environment_registry.gd`, `profile()`: change `false` to `true` for `Id.BUNKER` and `Id.WOODS`.
2. Update the closed-gate assertions: `tests/bunker_regression.gd:62`, `tests/multi_environment_regression.gd:40` and `:47`, `tests/selection_regression.gd:89` (and the card text it checks), `tests/woods_regression.gd:63`.
3. Rerun all suites and one lobby smoke without `--development`.

## Known limitations

- **High priority: hidden rendered host.** With default VSync a hidden window can fall to about 1 FPS and stall the round. Workaround: keep it visible or use `--disable-vsync`. Not fixed.
- Bunker 10-player staged workload ends before the window.
- One unexplained RTT outlier and one unconfirmed rendered-host disconnect.
- One repeat per configuration; no confidence intervals.
- **Git push guards are not effective.** External tooling removed them and pushed `2366619`, `2ffa228` and `763f39a` to `origin/phase-05e-environments`. They are currently present and `630bd1e` is local only. `master` is `4b7d0de`.
- `visual_refernce/` holds third-party game screenshots and is tracked in Git. There is no `export_presets.cfg`; a default export preset would include them unless excluded.
- Earlier 05E.4 screenshots showing a private LAN address were pushed.

## Outstanding physical LAN testing

No two-device or Wi-Fi run exists. Still needed: host plus remote clients over Wi-Fi for each environment, seven simultaneous players, loss and RTT under real conditions, and wire-level capture.

## Outstanding human visual and audio acceptance

No listening test has been done. Still needed: manual full rounds in Bunker and Woods, readability in darkness (the Bunker capture with flashlight off is very dim), Woods canopy occlusion, audio mix and distinctness, and lobby thumbnails.

## Phase 06 starting baseline

Baseline = the tables above plus `benchmarks/results/phase05e5-20261225T041454Z/manifest.json` (local, gitignored: commands, revisions, working-tree state, timestamps, raw result paths). Reruns are under `benchmarks/results/2026-12-25/630bd1e…/`: `complete-7-e1dfa5…` (Facility rendered), `complete-10-3d4f73…` (Bunker 10), `complete-4-e99c32…` (Bunker 4).

Investigate first, in this order:

1. Hidden-host throttling, since it affects every client.
2. Host fan-out: how much of each snapshot is unchanged between ticks, and what drives per-client growth from 3.3 to 5.3 KB/s.
3. Physical Wi-Fi measurement before choosing an optimization.
4. Snapshot-rate dips below 20 Hz and RTT outliers, with repeated trials.
5. A Bunker 10-player workload that lasts the full window.

## Checkpoint

Not committed: Git automation is uncontrolled. After disabling auto commit and push, review and commit:

```sh
git status
git add PHASE_05E_ACCEPTANCE.md PROGRESS.md ARCHITECTURE.md BENCHMARK_SPEC.md tools/environment_rounds.gd
git commit -m "docs: phase 05e multi-environment acceptance checkpoint"
git tag phase-05e-baseline
```
