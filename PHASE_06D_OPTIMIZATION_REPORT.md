# Phase 06D · Compact snapshot latency investigation (2026-12-25)

**Result: compact snapshots showed no latency difference from the default, but they stay off.** The latency metric used in Phase 06C was flawed. With it corrected, the old uncompressed wire, the 06C default and compact all have the same response distribution. Compact still lacks an end-to-end loss and recovery test. Localhost only.

Time-box: 20–30 minutes planned, about 35 used.

## 1. Selected production configuration (unchanged)

Range-coded ENet plus input suppression, protocol 5: **2,876 B/s ENet per client** at seven players (06D, six trials, 2,826–2,900), against 4,249 B/s for the old wire. Compact snapshots remain behind `compact_snapshots`.

## 2. The measurement flaw

06C counted an input only when a snapshot acknowledged **exactly** that sequence. Suppression and normal input cadence send a newer input within 33 ms, so a late snapshot acknowledges the newer one and the slow sample was silently discarded. The fix (`networking/telemetry.gd`): an acknowledgment covers every earlier pending input; inputs unacknowledged for over 1 s are counted as `unobserved_inputs` (0 in these runs).

| 7 players, change-ack | 06C metric P95 | Corrected P50 | Corrected P95 per trial | Share of changes > 60 ms, per trial |
|---|---|---|---|---|
| Reference wire | 34 (one trial 50) | 33.4 | 83.3, 83.3, 83.2 | 7.5, 7.5, 6.2% |
| Default | 34 | 33.4 | 83.2, 83.3, 83.4 | 12.3, 7.5, 7.5% |
| Compact | 34, sometimes 67 | 33.4–33.5 | 83.2, 83.1, 83.2 | 6.2, 6.8, 6.2% |

P99 is 83.4–83.8 ms in all nine trials; maxima are 83.5–116.7 ms. Three trials per configuration; samples within a trial are not independent, so per-trial values are given instead of an interval.

**The 06C statement that the default had no measured latency cost rested on the flawed metric. Re-measured, it holds.**

## 3. Compact investigation

- **Matched trials, old metric** (six pairs, alternating order, `ab.json`): compact P95 33.6–49.6 ms, default 33.6–33.8. No 67 ms trial; no guest with a cluster of slow samples in compact.
- **Matched trials, corrected metric** (three pairs, `ab-cumulative.json`): table above.
- **Trace:** for each input, host receive→apply (16.6 ms median) and apply→send (0.2 ms; about 2 ms for slow samples) are the same in both formats. Guest total minus host residence ("transit", both legs plus poll waits) is 16.6 ms for fast samples and 65 ms for slow ones.
- **Detector and quantization:** matching uses sequence numbers only, so positions and quantization cannot change it. Guest timing ends when the snapshot is applied; the local player is drawn from it on the next frame, so visible response adds up to one frame plus display delay. Not measured.

**Confirmed:** the old metric dropped slow samples; corrected, compact is not slower.
**Unconfirmed:** why 06C saw guests clustered at 67 ms in 3 of 8 compact trials. It did not recur in 9 compact trials. Process frame phase is a hypothesis only.

## 4. A common tail of about 83 ms

6–12% of direction changes, in every configuration, arrive one snapshot interval late. The guest does not apply the first snapshot that carried the acknowledgment. Snapshot delivery is 99.4%, too high for loss alone to explain it. Hypothesis, untested: a reliable event sent on the same tick defers or supersedes that pose. This predates compression and compact snapshots and is the best responsiveness target.

## 5. Format and precision

| Players | Regular snapshot | Compact |
|---|---|---|
| 4 / 7 / 10 | 96 / 144 / 192 B | 38 / 56 / 74 B |

Mean downstream datagram at 7 players, after compression and including framing and events: about 105 B default, 50 B compact.

Positions: u16 at 1/32 px, range 0–2,047.97 px (largest map 1,872 × 1,488). Normal rounding error at most 0.022 px; wall-contact fallback at most 0.044; observed 0.015–0.019. Tick u32, roster revision u16, round u16, acknowledgment u16, event watermark u16 resolved against the known value. Every packet carries absolute state, so capture, rescue and teleport need no baseline; reliable events still drive interpolation resets. The host simulates in floats; encoding only reads them.

## 6. Bandwidth and cost (6 trials each, old-metric pairs)

| Per client | Default | Compact |
|---|---|---|
| ENet down / up B/s | 2,538 / 338 | 1,218 / 332 |
| ENet total | 2,876 | 1,549 |
| IP estimate (+28 B per datagram) | 4,017 | 2,685 |
| Datagrams/s down / up | 24.2 / 16.5 | 24.2 / 16.3 |
| Host ENet up / down | 15,228 / 2,032 | 7,307 / 1,993 |
| Host tick P95 / P99 ms | 0.40 / 0.82 | 0.47 / 0.88 |
| Host / guest CPU, one core | 2.4 / 1.2% | 2.5 / 1.3% |
| Host RSS | 144 MiB | 144 MiB |

Input delivery 100%, snapshot delivery 99.4%, 60.0 ticks/s, 7/7 checks, map revision 2, no recovery requests, all trials. Position error 0 and 0.015 px. Headless, so no render frame timing.

## 7. Prediction

Not prototyped. Median response is 33 ms to snapshot application on localhost, and Wi-Fi adds round-trip time. The local player is drawn at 20 Hz with no prediction, so prediction is a reasonable candidate for feel. It should follow the fix or explanation of section 4, not hide it, and needs replay plus reset handling for capture and rescue.

## 8. Other candidates

| Candidate | Decision |
|---|---|
| Compact by default | Deferred: no end-to-end loss or forced-recovery run with it; 06C outliers unexplained. About 1,330 B/s available |
| Unchanged-snapshot suppression | Not pursued: the hunter and moving players change most snapshots (not measured) |
| Extra flags or field removal | Not pursued; included in the compact format already |
| Packet aggregation | One message per direction per interval; little to combine |
| Lower snapshot rate | Not tested; no local prediction |

## 9. Guests and compatibility

- A new test stalls a sprinting guest: its intent expires on the host within 0.45 s, nothing moves until it returns, and its current intent is what arrives. This simulates missing input, not a sleeping display, which was not reproduced deliberately.
- The join timeout now also asks whether both run the same game version. An older uncompressed build still cannot read the host's compressed rejection, so no explicit mismatch message reaches it. Validation is unchanged.

## 10. Regression

wire_efficiency 23, enet_init 10, environment 73, audio 53, interface 22, actors_landmarks 14, lighting 15, complete 1,555, hunter 46, arena 28, procedural 1,855, multi_environment 1,454, bunker 687, woods 844, selection 34, compact_snapshot 20, Python 11: no failures. Windowed three-environment driver (capture, rescue, objectives, shortcut, extraction, map switching): `failed=0`, default wire. 4, 10, Bunker and Woods figures for both formats are in the 06C report and were not repeated. Bunker and Woods stay locked. `McpBridge` absent.

One run of six trials failed because an edit of mine broke compilation; kept as `ab-cumulative-failed-compile.json`.

## 11. Still required

1. Compact: three-environment driver and a forced loss/recovery run with it on.
2. Find the cause of the 83 ms tail.
3. Physical Wi-Fi with seven devices and a packet capture, default versus compact.
4. Manual movement check.

## Reproduction

```sh
EXPERIMENT_DIR=benchmarks/results/phase-06d python3 tools/phase06c_experiments.py ab-cumulative 7 0 3 lossless combined
python3 tools/analyze_input_trace.py benchmarks/results/phase-06d/ab-cumulative.json
```

`ab.json` (6 pairs, exact-match metric), `ab-cumulative.json` and `reference-cumulative.json` (corrected) are in `benchmarks/results/phase-06d/` (gitignored). `combined` means compact plus the two default settings.

## Repository state

Base `3134f9a`, one commit ahead of the remote, plus uncommitted changes. No commit or push by this session; `master` untouched; push guards absent.
