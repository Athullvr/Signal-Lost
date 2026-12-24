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

For graphical and headless validation, run `godot --path .` and `godot --headless --path .`. Each must print `SMOKE script_ok` and exit with status 0. Intel OpenGL Compatibility is acceptable for this phase.

For real LAN validation, use the same project and build on both machines. After observing the host readiness line, run the client command on a second machine, substituting the host's actual LAN address.

```bash
godot --headless --path . -- host 0.0.0.0 31852 1 60
godot --headless --path . -- client HOST_LAN_IP 31852 1 20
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
