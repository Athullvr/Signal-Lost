# Phase 02 validation

## Reproduce

From the project root, run the offline foundation suite and then the required Godot suite.

```bash
python3 -m unittest discover -s tests -v && python3 tools/smoke.py --godot godot --players 2 --port 31852
```

Use an absolute executable path with `--godot` if it is outside PATH. The pin is **Godot 4.7.2 stable**. The verified build is `4.7.2.stable.arch_linux.ed1daf0bf`. The runner accepts the exact stable release with optional dot-separated build suffixes.

Run the remaining local counts from a terminal with UDP access after the two-process check succeeds.

```bash
for players in 4 7 10; do
  python3 tools/smoke.py --godot godot --players "$players" --port 31852 || break
done
```

For graphical and headless validation, run `godot --path . res://tests/smoke.tscn` and `godot --headless --path . res://tests/smoke.tscn`. Each must print `SMOKE script_ok` and exit with status 0. Intel OpenGL Compatibility is acceptable for this phase.

For real LAN validation, use the same project and build on both machines. After observing the host readiness line, run the client command on a second machine, substituting the host's actual LAN address.

```bash
godot --headless --path . res://tests/smoke.tscn -- host 0.0.0.0 31852 1 60
godot --headless --path . res://tests/smoke.tscn -- client HOST_LAN_IP 31852 1 20
```

Preserve both processes' stdout and stderr and record the physical topology. No sandbox or network configuration changes are required by these commands. For local capacity checks the Python runner supports 2–10 total processes including the host. It fails on missing prerequisites, waits for explicit readiness, validates both transfer modes and peer IDs, checks address-in-use and a silent UDP receiver, and reaps its subprocesses on exit. The ordered smoke exchange exercises the configured channel on a healthy path and does not establish sequencing behavior under impairment.

## Phase 02B environment

| Check | Observation |
| --- | --- |
| OS and hardware | Omarchy 4.5.0, i5-13450HX, 15 GiB visible RAM. The expected 24 GB is unverified. |
| GPU and renderer | Developer verified RTX 4050 Laptop GPU (6141 MiB), driver 615.78.08, and an X11 graphical smoke pass using Intel UHD OpenGL Compatibility. |
| Toolchain | Python 3.14.8 and Git 2.56.0 worked. Antigravity CLI and Codex wrappers were found. IDE graphical launch was outside the smoke suite. |
| Network | Developer confirmed active Wi-Fi. The coding session denied IPv4 loopback UDP bind. Cross-device LAN reachability is pending. |
| Capture and impairment | tshark installed but dumpcap denied. tcpdump and Wireshark GUI absent from PATH. tc 7.3.0 installed. No impairment was attempted. |
| Engine | Developer installed Godot. The coding session verified the build and passed headless GDScript. |

## ENet telemetry feasibility

- Use `ENetMultiplayerPeer.get_peer(id)` and `ENetPacketPeer.get_statistic()` for RTT estimates and reliable-packet loss. Interpret loss with `PACKET_LOSS_SCALE` and allow for the documented update interval. Record application update loss separately. [ENetMultiplayerPeer](https://docs.godotengine.org/en/stable/classes/class_enetmultiplayerpeer.html) · [ENetPacketPeer](https://docs.godotengine.org/en/stable/classes/class_enetpacketpeer.html)
- Use `ENetMultiplayerPeer.host` and `ENetConnection.pop_statistic()` for reset-on-read aggregate transport bytes and UDP packet counts. Poll from one collector. A client with one connection can attribute its totals to that connection. Host totals aggregate peers. Measure header-inclusive per-flow IP traffic with an authorized capture. [ENetConnection](https://docs.godotengine.org/en/stable/classes/class_enetconnection.html)
- Count game payload bytes at serialization/deserialization boundaries. Time application pings, input acknowledgment, ticks and frames with monotonic clocks. If capture is unavailable, keep measured wire bytes null. The installed 4.7.2 runtime exposes these methods and the host property. Sampling over an active connection remains pending.

## Artifacts and result format

The runner writes `result.json` and raw process logs under the directory convention in BENCHMARK_SPEC.md. The versioned schema is in `benchmarks/result.schema.json`. For future measured runs, preserve the timestamped per-peer raw samples in a sibling JSONL file and specify the capture layer and direction in the manifest. Keep run directories outside Git and archive the complete directories with the assessment evidence, including failures. Git revision identifies HEAD, so record the working-tree patch or a clean build identifier when comparisons matter.

Use nearest-rank percentiles, selecting element ceil(p × n / 100) in ascending order with one-based indexing. Use the arithmetic mean and divide directional bytes by measured positive seconds for throughput. Null means unavailable, while zero is an observed numerical value. Foundation fixtures are synthetic and the smoke suite is functional validation.

## Phase 03 arena

From the Phase 03 baseline checkout, launch the normal menu in each graphical instance. On the host, enter a distinct name and click **Host game**. The default bind address listens on local interfaces. On each client, enter a unique name, the host's actual IP and the same UDP port (default 31853), then click **Join game**. On one machine use `127.0.0.1` for the client IP. The host can click **Start arena** when at least four players are present. Move with WASD or arrows, and hold Shift to sprint.

```bash
godot --path .
godot --path . -- --development  # optional for a host with fewer than four players
```

Run these from the project root. The first two commands are socket-independent. The last set expects a terminal that allows UDP and independent child processes.

```bash
python3 -m unittest discover -s tests -v
godot --headless --path . --script res://tests/arena_regression.gd
python3 tools/smoke.py --players 2 --port 31852
python3 tools/arena_bench.py --players 4 --repeat 1 --warmup 1 --duration 3 --port 31853
python3 tools/arena_bench.py --players 1 4 7 10 --repeat 3 --warmup 5 --duration 40 --port 31853
python3 tools/arena_bench.py --players 4 --workload idle --repeat 1 --port 31853
```

The short production run checks admission, rosters, spawns, movement, checkpoints, telemetry, removal and shutdown. The matrix uses independent processes on loopback. Add `--render-host` for the same workload with a graphical host. Archive each result directory with the assessment evidence. For Wi-Fi integration, launch the graphical menu on separate devices and use the host's LAN address. Keep those observations separate from scripted localhost benchmark results.

## Phase 04A procedural world

From the project root, run the socket-independent checks with Godot 4.7.2 stable.

```bash
python3 -m unittest discover -s tests -v
godot --headless --path . --quit-after 5
godot --headless --path . res://tests/smoke.tscn
godot --headless --path . --script res://tests/arena_regression.gd
godot --headless --path . --script res://tests/procedural_regression.gd
```

The procedural script generates seeds 0–99 twice at each of 4, 7 and 10 players. It checks frozen digests, distinct layouts, spacing, path reachability, alternate routes, blocked overlay rejection, floor centers, open seams and wall boundaries. It also exercises host and client round code with serialized control messages, a seven-player acknowledgement barrier, rejection and timeout paths, round-stamped movement, HUD and camera state, and return to lobby.

Run these commands from a terminal with UDP access. Stop any Godot MCP gameplay session and verify `McpBridge` has been removed from `project.godot` first.

```bash
cd "$HOME/Documents/Signal Lost"
godot --version
rg -n 'McpBridge' project.godot  # expected to print nothing
python3 tools/arena_bench.py --godot godot --world procedural --players 1 4 7 10 --repeat 1 --warmup 1 --duration 3 --seed 2026 --port 31854
python3 tools/arena_bench.py --godot godot --world procedural --players 7 --repeat 1 --warmup 1 --duration 3 --seed 2026 --port 31854 --render-host
python3 tools/arena_bench.py --godot godot --players 4 --repeat 1 --warmup 1 --duration 3 --port 31853
```

The default arena command preserves the fixture. Use the exact [Phase 03 baseline revision and full replay command](../docs/reports/phase-03/PHASE_03_BASELINE.md#reproduce) when comparing measured performance. The sandbox attempts for the short procedural and arena runs failed during UDP socket creation. Reproduce them externally and retain the run manifests and per-peer logs.

For manual Wi-Fi validation, run `godot --path .` on the host and every client with the same project revision and engine. Use distinct names, the host's LAN IP for joining and the same UDP port. With seven total players, click **Start round**, verify the three-second countdown and separated spawns, then have independent players walk and sprint into corridors and walls while another player watches remote movement. Let the eight-minute clock expire, return to the lobby, start a second round, and check the remaining clients' status after the host disconnects. Use `godot --path . -- --development` for a solo or two-player graphical check. Record real Wi-Fi device counts and topology separately from localhost results.

## Phase 04B hunter

```bash
godot --headless --path . --script res://tests/hunter_regression.gd
python3 -m unittest discover -s tests -v
godot --headless --path . --script res://tests/arena_regression.gd
godot --headless --path . --script res://tests/procedural_regression.gd
```

From a terminal with loopback UDP, stop any Godot MCP runtime and confirm `project.godot` contains no `McpBridge` entry. Run from the project root.

```bash
python3 tools/arena_bench.py --world hunter --players 4 7 10 --repeat 1 --warmup 1 --duration 3 --port 31855
python3 tools/arena_bench.py --world hunter --players 7 --repeat 1 --warmup 1 --duration 3 --port 31855 --render-host
python3 tools/arena_bench.py --world procedural --players 4 --repeat 1 --warmup 1 --duration 3 --port 31854
```

## Phase 04C complete cooperative loop

From the project root, run the offline deterministic checks:

```bash
godot --headless --path . --script res://tests/complete_regression.gd
godot --headless --path . --script res://tests/hunter_regression.gd
godot --headless --path . --script res://tests/arena_regression.gd
godot --headless --path . --script res://tests/procedural_regression.gd
python3 -m unittest discover -s tests -v
```

From a terminal with loopback UDP access, stop any Godot MCP runtime and confirm `project.godot` has no `McpBridge` entry before running:

```bash
python3 tools/arena_bench.py --world complete --players 4 7 10 --repeat 1 --warmup 5 --duration 30 --seed 2026 --port 31856
python3 tools/arena_bench.py --world complete --players 7 --repeat 1 --warmup 5 --duration 30 --seed 2026 --port 31856 --render-host
```

Manual controls: `WASD`/arrows to move, `Shift` to sprint, `E` to hold (rescue / repair terminal / operate relay pad / extract at unlocked exit), `F` to toggle flashlight.
python3 tools/arena_bench.py --world arena --players 4 --repeat 1 --warmup 1 --duration 3 --port 31853
```

For a manual run use `godot --path .` on the host and clients. The host can use `godot --path . -- --development` for a smaller lobby. Join using the host IP and common port. Move with WASD or arrows, hold Shift to sprint, and hold **E** within reach and line of sight of a captive for three seconds. Verify the hunter can lose a target around corners, sprinting attracts attention, captives see a 45-second rescue window, release interrupts the hold, and a rescued player can move immediately. Let a rescue window expire, disconnect a player during a hold, and verify timeout and a fresh round. Record independent graphical controls and a seven-player Wi-Fi run separately.
