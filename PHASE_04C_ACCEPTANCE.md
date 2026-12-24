# Phase 04C localhost acceptance audit

**Status:** **Phase 04C localhost acceptance PASSED** across five headless runs and one seven-player X11 rendered-host run (45/45 processes exited cleanly, zero errors, zero position divergence). Physical Wi-Fi validation, independent manual graphical multiplayer playtesting, and sustained optimization benchmarking remain pending for later phases.

## Provenance

- **Base commit (`HEAD`):** `a158e2c6c9e4e79e927bc3a379b348905a307730`
- **Engine:** Godot `4.7.2.stable.arch_linux.ed1daf0bf`
- **OS / hardware:** `Linux-7.2.15-4-omarchy-x86_64-with-glibc2.44`, `13th Gen Intel(R) Core(TM) i5-13450HX`, `16,061,644 KiB` visible RAM
- **Working tree (`dirty_worktree: true`):** Contains only the Phase 04C.1 / 04C.2 harness and warning fixes (`tests/arena_workload.gd`, `tests/complete_regression.gd`, `tests/test_arena_bench.py`, `tools/arena_bench.py`, `ui/laboratory_view.gd`, `PROGRESS.md`). No ENet throttling, send frequencies, or `networking/`/`gameplay/` production rules were modified.
- **Workload config:** `--world complete --warmup 5 --duration 30 --seed 2026` (`60/30/20 Hz`, `countdown_ms=600`, `active_ms=63000`, `terminal_seconds=2`, `relay_seconds=6`, `exit_hold_ms=400`, `door_open_ms=1500`, `door_close_ms=6000`, `blackout_duration_ms=1200`, `hunter_rescue_ms=900`).
- **Artifacts root:** `benchmarks/results/2026-12-24/a158e2c6c9e4e79e927bc3a379b348905a307730/`

## Per-run verification

| Run ID | Peers | Host display | Duration | Outcome | Frags / rev | Checks | Exits | Convergence (max error) | Errors / stderr |
| --- | ---: | --- | ---: | --- | --- | --- | ---: | --- | --- |
| `complete-4-87bdf021d23841778f5014903d1505a4` | 4 | headless | `29.998 s` | `PARTIAL_ESCAPE` | `3 / 2` | 7/7 passed | 4/4 | 20 ticks (`0.0 px`) | none |
| `complete-7-aa793ae5928745a8ae0dc1bda84ee64f` | 7 | headless | `29.999 s` | `PARTIAL_ESCAPE` | `4 / 2` | 7/7 passed | 7/7 | 20 ticks (`0.0 px`) | none |
| `complete-7-100ebe3101d64935b1995dc39382fa5a` | 7 | headless | `29.999 s` | `PARTIAL_ESCAPE` | `4 / 2` | 7/7 passed | 7/7 | 20 ticks (`0.0 px`) | none |
| `complete-10-095904a1b3a840929258fcb59b6e484e` | 10 | headless | `30.016 s` | `PARTIAL_ESCAPE` | `5 / 2` | 7/7 passed | 10/10 | 20 ticks (`0.0 px`) | none |
| `complete-10-d31aeaf35a6f457e9caabf4746f5244b` | 10 | headless | `29.999 s` | `PARTIAL_ESCAPE` | `5 / 2` | 7/7 passed | 10/10 | 20 ticks (`0.0 px`) | none |
| `complete-7-1a4608f689e0449da9db028aa1bbdd29` | 7 | **X11** | `29.998 s` | `PARTIAL_ESCAPE` | `4 / 2` | 7/7 passed | 7/7 | 20 ticks (`0.0 px`) | Mesa/NVIDIA DRI3 only (0 Godot warnings) |

Every run verified `roster`, `movement_and_convergence`, `instrumentation`, `map_agreement`, `round_lifecycle`, `client_disconnect`, and `host_disconnect`, with `20` matching hunter checkpoints, distinct round-1 and round-2 map digests, `exit_unlocked: true`, and `recovery_requests: 0`.

## Aggregated metrics by player count (headless vs rendered separated)

| Topology / peers | Runs | Client ENet B/s (min–max) | Client app B/s down / up | Host ENet total B/s | Snapshot Hz | Localhost RTT P95 (ms) | Host tick P95 / P99 / max (ms) | Host frame P95 / max (ms) |
| --- | ---: | ---: | ---: | ---: | --- | --- | --- | --- |
| Headless · 4p | 1 | `3,306.4–3,307.5` | `1,975.7 / 602.4` | `9,920.2` | `19.67` | `19–23` | `0.296 / 0.572 / 1.172` | n/a |
| Headless · 7p | 2 | `4,290.0–4,291.2` | `2,954.9 / 602.4` | `25,743.8–25,743.9` | `19.63` | `23–28` | `0.312–0.340 / 0.787–0.798 / 2.221–2.367` | n/a |
| Headless · 10p | 2 | `5,280.7–5,286.1` | `3,941.7–3,944.2 / 602.1–602.4` | `47,543.0–47,569.5` | `19.43–19.46` | `19–29` | `0.360–0.391 / 0.954–1.016 / 3.048–3.326` | n/a |
| **X11 host · 7p** | 1 | `4,276.3–4,290.6` | `2,955.2 / 602.5` | `25,723.2` | `19.53–19.55` | `23–26` | `0.351 / 0.971 / 2.511` | `17.080 / 20.657` |

Layers are kept separate: `app B/s` is serialized application payload, `ENet B/s` is `ENetConnection` transport counters, and wire-level IP bytes remain unavailable without packet capture.

## Reliable `complete` event traffic & shortcut mutation (30 s measurement window)

| Peers | `delta_3` (exit hold) | `delta_4` (lamp) | `delta_5` (blackout) | `delta_6` (door close) | Door attempts / rej | Validation µs | Ack delay ms | Recovery req |
| --- | --- | --- | --- | --- | --- | --- | --- | ---: |
| 4p headless | 5× (`300 B`) | 8× (`512 B`) | 2× (`112 B`) | 1× (`96 B`) | `2 / 0` | `623, 652` | `17` | `0` |
| 7p headless (×2) | 5× (`300 B`) | 12× (`768 B`) | 2× (`112 B`) | 1× (`96 B`) | `2 / 0` | `898–956` | `16–33` | `0` |
| 10p headless (×2) | 8× (`480 B`) | 18× (`1,152 B`) | 2× (`112 B`) | 1× (`96 B`) | `2 / 0` | `1,202–2,204` | `17–33` | `0` |
| **7p X11 host** | 5× (`300 B`) | 12× (`768 B`) | 2× (`112 B`) | 1× (`96 B`) | `2 / 0` | `1,021, 1,052` | `4–33` | `0` |

## Gameplay coverage gaps & open limitations

- **Warm-up vs window placement:** With `warmup=5` and shortened `terminal_seconds=2` / `relay_seconds=6`, station work (`delta_1`), completions (`delta_2`), and the door opening (`rev 1`, `delta_6`) occurred during the 5 s warm-up, so `complete_measurement` only tallied the in-window events (`delta_3`–`delta_6`). Final `fragments` (`3/4/5`), `exit_unlocked: true`, and `map_revision: 2` confirm completion and both door mutations.
- **Combined capture + rescue in `complete-bench`:** The scripted `complete-bench` scenario triggers captures (producing `PARTIAL_ESCAPE`) but does **not** script a teammate rescue inside `complete-bench`. Capture + interrupted/completed rescue remains verified separately in `hunter-bench` and `tests/complete_regression.gd`.
- **Unresolved performance & topology limits:**
  - The X11 7-player host frame P95 (`17.080 ms`) is slightly above the provisional `16.67 ms` target (though max was `20.657 ms` with no multi-second stalls).
  - Historical intermittent ENet sender throttling on rendered hosts was not reproduced here and remains unmitigated by design.
  - Physical Wi-Fi RTT/throughput (especially a real seven-player Wi-Fi round), wire-level packet capture, and independent manual graphical multiplayer playtesting remain unverified.
  - All runs used a dirty worktree containing the Phase 04C.1/04C.2 fixes on top of `a158e2c6c9e4e79e927bc3a379b348905a307730`.
