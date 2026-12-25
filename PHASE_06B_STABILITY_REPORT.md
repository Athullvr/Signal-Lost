# Phase 06B · ENet initialization and host scheduling (2026-12-25)

**Status: both defects are fixed on localhost.** Physical Wi-Fi, guest-side window throttling and input-to-visible latency remain unverified. Godot `4.7.2.stable.arch_linux.ed1daf0bf`, Hyprland/XWayland, Intel UHD.

## 1. Fixes

| Fix | Change |
|---|---|
| ENet inbound budget | `networking/session.gd`: `create_server(port, CAPACITY - 1)` without a channel argument, then `host.channel_limit(5)`. The client still requests three game channels. |
| Host pacing | `ui/main.gd`: VSync off only while hosting; the existing 60 FPS cap paces the process. Restored on leave. Guests keep the project default. Setting "Stable hosting in background (VSync off)", on by default. |

No packet format, protocol version, map digest, gameplay rule or channel assignment changed. 60 Hz simulation, 30 Hz input and 20 Hz snapshots are unchanged. The experimental compression and compact-snapshot switches remain off.

## 2. Source reference

[`enet_multiplayer_peer.cpp#L56`](https://github.com/godotengine/godot/blob/ed1daf0bf/modules/enet/enet_multiplayer_peer.cpp#L56) at the pinned commit:

```cpp
Error ENetMultiplayerPeer::create_server(int p_port, int p_max_clients, int p_max_channels, int p_in_bandwidth, int p_out_bandwidth)
...
host->create_host_bound(bind_ip, p_port, p_max_clients, 0, p_max_channels > 0 ? p_max_channels + SYSCH_MAX : 0, p_out_bandwidth);
```

`create_host_bound(address, port, max_peers, max_channels, in_bandwidth, out_bandwidth)` therefore receives:

| ENet host parameter | Before (argument 3) | After |
|---|---|---|
| channel count | 0 (maximum, 255) | 0, then `channel_limit(5)` |
| inbound bandwidth | **5 B/s** | 0 (unlimited) |
| outbound bandwidth | 0 | 0 |

`p_in_bandwidth` of `create_server` is ignored. The argument never limited channels, so leaving it unset loses nothing. `create_client` maps correctly (`channel_count + 2`). Bandwidth 0 disables the static budget only; ENet's RTT-based throttle and reliable retransmission behave as before.

## 3. Delivery, before and after

`tests/enet_init_regression.gd` uses the production host and join paths.

| Check | Before fix | After fix |
|---|---|---|
| Host channel limit | 255 (fail) | 5 |
| Negotiated channels | 5 / 5 | 5 / 5 |
| Lowest guest throttle limit, of 32 | 1 (fail) | 32 |
| Inputs accepted of 120 in 4 s | 96 (fail) | 120 |

`tools/enet_delivery_probe.gd`: six guests, 10 s, three trials each, 30 Hz inputs, 20 Hz 144 B snapshots, 2 Hz reliable events.

| Configuration | Inputs accepted of 1,800 | Snapshots of 1,200 | Reliable of 120 |
|---|---|---|---|
| Defective | 1,014 / 1,156 / 1,151 (56–64%) | 1,200 | 120 |
| Corrected | 1,800 / 1,800 / 1,800 | 1,200 | 120 |

In the benchmark workload the loss was smaller and variable: the Phase 06A Facility 7 stock runs accepted 91.5–99.4% of inputs, and a short arena 4 run 22%. All nine post-fix baseline runs accepted 100%.

## 4. Rendered-host scheduling

Seven players, full presentation, complete v2, 30 s. `tools/host_window_matrix.py` changes only the host window during the measurement. "Before" forces VSync on with `SIGNAL_HOST_VSYNC=on`; the ENet fix is present in both.

| Window state | VSync | Ticks/s | Wall time of 30 s | Snapshot Hz | Frame P99 / max ms | RTT P95 ms | Inputs |
|---|---|---|---|---|---|---|---|
| Visible | off | 60.0 | 30.0 | 19.9 | 19.95 / 30.9 | 27 | 100% |
| Inactive workspace | **on** | **35.5** | **50.8** | **11.7** | **998 / 1012** | **483** | 99.2% |
| Inactive workspace | off | 60.0 | 30.0 | 19.9 | 20.1 / 35.9 | 23 | 100% |
| Covered by fullscreen window | **on** | run failed: three guests exited | — | — | — | — | — |
| Covered by fullscreen window | off | 60.0 | 30.0 | 19.9 | 17.5 / 23.0 | 23 | 100% |
| Unfocused, beside a terminal | off | 60.0 | 30.0 | 19.9 | 17.6 / 23.0 | 25 | 100% |

- The first unfocused trial had no second window and did not test focus; the row is the rerun.
- Minimize was not tested: Hyprland did not produce a verified minimized window in Phase 06A.
- Tick P95 was about 1.37 ms in the visible and inactive-off trials and 0.43 ms in the covered and unfocused ones. Unexplained; all well inside the 16.7 ms budget.
- `pacing_check.gd` (in the results folder) confirmed in a real window: menu on, hosting off, setting off restores, leaving restores.

**Trade-offs.** With VSync off a host may tear where the compositor does not composite. The frame cap stays at 60, so no uncapped rendering. CPU and power were not remeasured. Windows and macOS are untested.

## 5. Post-fix baseline

Complete v2, Facility, seed 2026, 5 s warmup, 30 s window, headless, three trials per count, trace-free. Bandwidth is the mean per remote client in B/s; RTT and tick times are the worst trial. Spread between trials is under 1 B/s for application payload and under 1 B/s for ENet. All runs passed 7/7 checks, 0 px divergence on 20 matched ticks, map revision 2, no errors.

| | 4 players | **7 players** | 10 players |
|---|---|---|---|
| Client app down / up | 1,950 / 602 | **2,918 / 602** | 3,885 / 602 |
| Client ENet down / up | 2,249 / 1,029 | **3,219 / 1,030** | 4,189 / 1,031 |
| Client datagrams/s down / up | 24.0 / 33.1 | **24.2 / 33.2** | 24.5 / 33.1 |
| Host ENet up / down | 6,746 / 3,085 | **19,316 / 6,178** | 37,699 / 9,279 |
| Input submit Hz / accepted | 30.0 / 100% | **30.0 / 100%** | 30.0 / 100% |
| Snapshot Hz, lowest client | 19.9 | **19.9** | 19.9 |
| RTT P50 / P95 / P99 ms, worst | 23 / 24 / 24 | **23 / 30 / 32** | 23 / 30 / 32 |
| Host ticks/s | 60.0 | **60.0** | 60.0 |
| Tick P95 / P99 ms | 0.35 / 0.61 | **0.38 / 0.77** | 0.59 / 1.04 |

Render frame figures are in section 4 (headless hosts draw nothing).

**Against Phase 06A (same v2 workload, Facility 7):** client ENet down 3,217–3,221 and now 3,219; client up 947–1,025 and now 1,030. Uplink rose slightly because inputs that ENet used to discard are now sent. The fix saves no bandwidth and none is claimed. The Phase 06A Bunker 10 run is a different environment and is not compared with Facility 10. IP and Wi-Fi bytes are not measured; at about 57 datagrams/s, UDP/IPv4 headers add an estimated 1.6 KB/s per client.

## 6. Regression and compatibility

| Suite | Checks | Suite | Checks |
|---|---|---|---|
| enet_init (new) | 10 | procedural | 1855 |
| environment | 73 | multi_environment | 1454 |
| audio | 53 | bunker | 687 |
| interface | 22 | woods | 844 |
| actors_landmarks | 14 | selection | 34 |
| lighting | 15 | compact_snapshot | 20 |
| complete | 1555 | Python unittest | 11 |
| hunter | 46 | | |
| arena | 28 | | |

All passed with no errors or warnings. Headless and graphical boot were clean; `McpBridge` is absent. `tools/environment_rounds.gd` passed (`failed=0`): Facility, Bunker, Woods and Facility again in one session, with capture, rescue, objectives, extraction, return to lobby and clean restart. That driver is staged, not manual play. Bunker and Woods remain locked.

## 7. Remaining uncertainties

- No physical Wi-Fi, wire capture or seven-device round. The primary requirement is not yet demonstrated.
- A hidden **guest** window keeps VSync and may poll about once a second. Not tested; alt-tabbing guests could drop inputs or be disconnected.
- Minimize, other compositors, Windows and macOS are untested.
- The unexplained Facility host leave and Bunker RTT spike from Phase 05E did not recur and remain unexplained.
- Input-to-visible latency was not remeasured.
- The bandwidth experiments in [PHASE_06_BANDWIDTH_EXPERIMENTS.md](PHASE_06_BANDWIDTH_EXPERIMENTS.md) ran with the defect and partly under contention. Treat their figures as provisional.

## 8. Recommended Phase 06C

1. Test a hidden and alt-tabbed guest; extend the pacing rule to guests if it stalls.
2. Run seven players on physical Wi-Fi with a packet capture on the host.
3. Repeat compression and compact snapshots against this baseline at 4, 7 and 10 players, with CPU, recovery and latency checks.
4. Only then consider input batching or lower send rates, with a movement-feel test.

## Reproduction

```sh
godot --headless --path . --script tests/enet_init_regression.gd
godot --headless --path . --script tools/enet_delivery_probe.gd
python3 tools/host_window_matrix.py          # moves and covers windows; leave the desktop alone
python3 tools/arena_bench.py --world complete --defer-extraction --players 7 --warmup 5 --duration 30 --seed 2026 --repeat 3
python3 tools/baseline_summary.py <result.json> ...
```

Raw evidence (gitignored): `benchmarks/results/phase-06b/` — probe output, window matrix, `baseline-paths.txt`, `baseline-summary.jsonl`, regression logs.

## Repository state

Started on `phase-05e-environments` at `6ade104`. External automation committed `778c849` with this work in progress and pushed it at 16:39. No commit or push was issued by this session. Local push guards are absent; `master` was not modified. The baselines ran before the final two-line change that gave the settings toggle its own signal.
