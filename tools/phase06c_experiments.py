#!/usr/bin/env python3
"""Interleaved v2 complete-mode wire-format experiments with CPU and memory sampling.

    python3 tools/phase06c_experiments.py NAME PLAYERS ENVIRONMENT TRIALS VARIANT...
"""
import json
import os
import statistics
import subprocess
import sys
import threading
from pathlib import Path

from acceptance_matrix import sample_peers
from baseline_summary import summarize

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / os.environ.get("EXPERIMENT_DIR", "benchmarks/results/phase-06c")
VARIANTS = {
    "reference": ["--reference"],
    "compact": ["--reference", "--compact-snapshots"],
    "compression": ["--reference", "--enet-compression"],
    "suppression": ["--reference", "--input-suppression"],
    "lossless": [],  # production defaults
    "combined": ["--compact-snapshots"],
}
UDP_IPV4 = 28  # estimated per datagram; not captured


def percentile(values, q):
    return sorted(values)[min(len(values) - 1, int(q * len(values)))] if values else None


def run(variant, players, environment, port, *, warmup=5, duration=30, extra=()):
    command = [sys.executable, "tools/arena_bench.py", "--world", "complete", "--defer-extraction",
               "--players", str(players), "--environment", str(environment), "--repeat", "1",
               "--warmup", str(warmup), "--duration", str(duration), "--seed", "2026", "--port", str(port),
               *VARIANTS[variant], *extra]
    stop, samples = threading.Event(), {}
    sampler = threading.Thread(target=sample_peers, args=(stop, samples))
    sampler.start()
    try:
        done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=240)
    finally:
        stop.set()
        sampler.join()
    paths = [line for line in done.stdout.splitlines() if line.endswith("result.json")]
    if not paths:
        return {"variant": variant, "errors": [done.stdout[-500:], done.stderr[-500:]]}
    row = summarize(paths[-1])
    row.update(variant=variant, command=" ".join(["python3", *command[1:]]))
    row["exit_code"] = done.returncode
    row["stderr"] = done.stderr[-2000:]
    result = json.loads(Path(paths[-1]).read_text())
    if "udp_fault" in result:
        row["udp_fault"] = result["udp_fault"]
    if row["errors"]:
        return row
    raw = [json.loads(p.read_text()) for p in sorted(Path(paths[-1]).parent.glob("peer-*.json"))]
    host = next(s for s in raw if s["role"] == "host")
    guests = [s for s in raw if s["role"] == "client"]
    for key in ("ack_ms", "change_ack_ms"):
        values = [v for s in guests for v in s[key]]
        row[key] = {"count": len(values), "p50": percentile(values, .5), "p95": percentile(values, .95),
                    "p99": percentile(values, .99), "max": max(values, default=None)}
    row["unobserved_inputs"] = sum(s["unobserved_inputs"] for s in guests)
    row["guest_recovery_requests"] = sum(
        (s["complete"] or {}).get("recovery_requests", 0) for s in guests)
    row["snapshot_delivery"] = statistics.mean(s["snapshot_count"] / host["snapshot_count"] for s in guests)
    row["snapshot_app_bytes"] = result["peers"][1]["application_bytes_per_second"]["download"]
    row["recovery_requests"] = (result.get("complete_measurement") or {}).get("recovery_requests")
    row["events"] = (result.get("complete_measurement") or {}).get("events")
    cpu = {}
    for s in samples.values():
        if s.get("t1", 0) - s.get("t0", 0) > 10:
            cpu[s["slot"]] = (100 * (s["cpu1"] - s["cpu0"]) / (s["t1"] - s["t0"]), s["rss_kib"] / 1024)
    if cpu:
        row["host_cpu_percent"], row["host_rss_mib"] = cpu.get(0, (None, None))
        row["guest_cpu_percent"] = statistics.mean(v[0] for k, v in cpu.items() if k)
    row["client_enet_total"] = row["client_enet_download"] + row["client_enet_upload"]
    row["client_ip_estimate"] = row["client_enet_total"] + UDP_IPV4 * (
        row["client_packets_download"] + row["client_packets_upload"])
    return row


if __name__ == "__main__":
    name, players, environment, trials = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    OUT.mkdir(parents=True, exist_ok=True)
    rows = []
    for trial in range(trials):
        order = list(enumerate(sys.argv[5:]))
        for index, variant in (order if trial % 2 == 0 else order[::-1]):  # balance run order
            row = run(variant, players, environment, 32700 + 10 * trial + index + 100 * environment + players)
            row["trial"] = trial + 1
            rows.append(row)
            (OUT / f"{name}.json").write_text(json.dumps(rows, indent=1) + "\n")
            if row["errors"]:
                print(variant, trial + 1, "FAILED", row["errors"], flush=True)
            else:
                print(f"{variant} {trial + 1} enet={row['client_enet_total']:.0f} "
                      f"ip~{row['client_ip_estimate']:.0f} deliv={row['input_delivery']:.3f} "
                      f"ack_p95={row['change_ack_ms']['p95']}", flush=True)
