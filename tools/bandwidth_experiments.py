#!/usr/bin/env python3
"""Run 7-player complete-mode bandwidth variants and summarize client traffic."""
import json
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UDP_IPV4_HEADER = 28  # computed per datagram, not captured
SETS = {
    "rates": {
        "baseline": [],
        "compression": ["--enet-compression"],
        "input20": ["--input-hz", "20"],
        "snapshot15": ["--snapshot-hz", "15"],
        "compression+input20": ["--enet-compression", "--input-hz", "20"],
    },
    "compact": {
        "compact": ["--compact-snapshots"],
        "compact+compression": ["--compact-snapshots", "--enet-compression"],
        "compact+compression+input20": ["--compact-snapshots", "--enet-compression", "--input-hz", "20"],
    },
}
NAME = sys.argv[1] if len(sys.argv) > 1 else "rates"
VARIANTS = SETS[NAME]

rows = {}
for index, (name, flags) in enumerate(VARIANTS.items()):
    done = subprocess.run(
        [sys.executable, "tools/arena_bench.py", "--world", "complete", "--players", "7", "--repeat", "3",
         "--warmup", "5", "--duration", "30", "--seed", "2026", "--port", str(32200 + index * 10 + (100 if NAME == "compact" else 0)), *flags],
        cwd=ROOT, capture_output=True, text=True, timeout=600)
    trials = []
    for line in done.stdout.splitlines():
        if not line.endswith("result.json"):
            continue
        result = json.loads(Path(line).read_text())
        clients = [p for p in result["peers"] if p["role"] == "client"]
        if result["errors"] or not clients:
            trials.append({"result": line, "errors": result["errors"]})
            continue
        mean = lambda key, way: statistics.mean(p[key][way] for p in clients)
        trial = {"result": line, "errors": [],
                 "outcome": result.get("round_outcome"),
                 "max_position_error_px": result["convergence"]["maximum_position_error_px"],
                 "host_tick_p95_ms": result["peers"][0]["server_tick_ms"]["p95"],
                 "rtt_p95_ms": max(s["rtt_ms"]["p95"] for p in clients for s in p["transport_peers"].values()),
                 "host_enet": sum(result["peers"][0]["transport_bytes_per_second"].values())}
        for way in ("download", "upload"):
            trial[f"app_{way}"] = mean("application_bytes_per_second", way)
            trial[f"enet_{way}"] = mean("transport_bytes_per_second", way)
            trial[f"packets_{way}"] = mean("packet_counts_per_second", way)
        trial["enet_total"] = trial["enet_download"] + trial["enet_upload"]
        trial["ip_estimate"] = trial["enet_total"] + UDP_IPV4_HEADER * (trial["packets_download"] + trial["packets_upload"])
        trials.append(trial)
    rows[name] = {"flags": flags, "exit_code": done.returncode, "trials": trials}
    good = [t for t in trials if not t["errors"]]
    if good:
        avg = {k: statistics.mean(t[k] for t in good) for k in
               ("enet_download", "enet_upload", "enet_total", "packets_download", "packets_upload", "ip_estimate", "host_enet")}
        print(name, f"passed={len(good)}/{len(trials)}", {k: round(v, 1) for k, v in avg.items()},
              "rtt_p95", max(t["rtt_p95_ms"] for t in good),
              "pos_err", max(t["max_position_error_px"] for t in good),
              "tick_p95", round(max(t["host_tick_p95_ms"] for t in good), 3), flush=True)
    else:
        print(name, "no passing trial", done.stdout[-600:], done.stderr[-600:], flush=True)

out = ROOT / f"benchmarks/results/phase06-bandwidth-{NAME}.json"
out.write_text(json.dumps(rows, indent=2) + "\n")
print("wrote", out.relative_to(ROOT))
