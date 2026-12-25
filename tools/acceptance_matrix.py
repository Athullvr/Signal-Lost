#!/usr/bin/env python3
"""Phase 05E acceptance: run the unchanged arena_bench matrix and record evidence.

Adds only an external 1 Hz /proc sample of each peer process (CPU time, resident
memory) and a manifest. The workload and its measurements are arena_bench.py's.
"""
import json
import os
import re
import subprocess
import sys
import threading
import time
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TICKS = os.sysconf("SC_CLK_TCK")
NAMES = {0: "Facility", 1: "Bunker", 2: "Woods"}


def sample_peers(stop, samples):
    """Record {pid: (slot, first/last CPU seconds and time, peak RSS KiB)}."""
    while not stop.wait(1.0):
        for entry in Path("/proc").iterdir():
            if not entry.name.isdigit():
                continue
            try:
                argv = (entry / "cmdline").read_bytes().split(b"\0")
                if b"complete-bench" not in argv:
                    continue
                slot = int(argv[argv.index(b"complete-bench") + 2])
                stat = (entry / "stat").read_text().rsplit(")", 1)[1].split()
                cpu = (int(stat[11]) + int(stat[12])) / TICKS
                rss = next(int(line.split()[1]) for line in (entry / "status").read_text().splitlines()
                           if line.startswith("VmRSS:"))
            except (OSError, ValueError, IndexError, StopIteration):
                continue
            now = time.monotonic()
            row = samples.setdefault(entry.name, {"slot": slot, "t0": now, "cpu0": cpu, "rss_kib": 0})
            row.update(t1=now, cpu1=cpu, rss_kib=max(row["rss_kib"], rss))


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()


def run(environment, players, rendered, port):
    command = [sys.executable, "tools/arena_bench.py", "--godot", "godot", "--world", "complete",
               "--players", str(players), "--repeat", "1", "--warmup", "5", "--duration", "30",
               "--seed", "2026", "--port", str(port), "--environment", str(environment)]
    if rendered:
        command += ["--render-host", "--full-presentation"]
    record = {"environment": NAMES[environment], "players": players, "rendered_host": rendered,
              "seed": 2026, "command": " ".join(["python3", *command[1:]]),
              "started_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
              "git_revision": git("rev-parse", "HEAD"),
              "working_tree": git("status", "--porcelain").splitlines(), "vsync_workaround": False}
    stop, samples = threading.Event(), {}
    sampler = threading.Thread(target=sample_peers, args=(stop, samples))
    sampler.start()
    try:
        done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=300)
        record["exit_code"] = done.returncode
        paths = [line for line in done.stdout.splitlines() if line.endswith("result.json")]
        record["stderr"] = done.stderr.strip()[-600:]
    finally:
        stop.set()
        sampler.join()
    record["result"] = str(Path(paths[-1]).relative_to(ROOT)) if paths else None
    if not paths:
        return record
    logs = Path(paths[-1]).parent
    result = json.loads(Path(paths[-1]).read_text())
    record["configuration"] = result["config"]
    record["checks_passed"] = sum(v == "passed" for v in result["checks"].values())
    record["checks_total"] = len(result["checks"])
    for key in ("errors", "round_outcome", "fragments", "exit_unlocked", "map_revision",
                "map_digests", "convergence"):
        record[key] = result.get(key)
    host_log = (logs / "peer-0.stdout").read_text()
    record["events"] = dict(Counter(re.findall(r"^(?:HUNTER|COMPLETE) event=(\w+)", host_log, re.M)))
    record["presentation"] = next((l for l in host_log.splitlines() if l.startswith("PRESENTATION")), None)
    text = "".join(p.read_text(errors="replace") for p in logs.glob("peer-*.std*"))
    record["log_errors"] = len(re.findall(r"^(?:SCRIPT )?ERROR", text, re.M))
    record["log_warnings"] = len(re.findall(r"^WARNING", text, re.M))
    measured = result.get("complete_measurement") or {}
    record["recovery_requests"] = measured.get("recovery_requests")
    peers = result["peers"]
    if peers:
        host, clients = peers[0], peers[1:]
        total = lambda p, key: sum((p[key] or {}).values())
        record["host"] = {"app_bps": total(host, "application_bytes_per_second"),
                          "enet_bps": total(host, "transport_bytes_per_second"),
                          "tick_ms": host["server_tick_ms"], "frame_ms": host["frame_ms"]}
        record["client"] = {
            key: [min(total(p, source) for p in clients), max(total(p, source) for p in clients)]
            for key, source in (("app_bps", "application_bytes_per_second"),
                                ("enet_bps", "transport_bytes_per_second"))}
        record["client"]["snapshot_hz"] = [min(p["snapshot_hz_observed"] for p in clients),
                                           max(p["snapshot_hz_observed"] for p in clients)]
        record["client"]["input_hz"] = [min(p["input_hz_observed"] for p in clients),
                                        max(p["input_hz_observed"] for p in clients)]
        rtts = [s["rtt_ms"] for p in clients for s in p["transport_peers"].values()]
        record["client"]["rtt_ms_worst"] = {q: max(r[q] for r in rtts) for q in ("p50", "p95", "p99")}
    record["processes"] = sorted((
        {"slot": row["slot"], "peak_rss_mib": round(row["rss_kib"] / 1024, 1),
         "cpu_percent_of_one_core": round(100 * (row["cpu1"] - row["cpu0"]) / max(row["t1"] - row["t0"], 1), 1)}
        for row in samples.values()), key=lambda row: row["slot"])
    return record


def main():
    out = ROOT / "benchmarks/results" / f"phase05e5-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}"
    out.mkdir(parents=True)
    matrix = [(e, p, False) for e in (0, 1, 2) for p in (4, 7, 10)] + [(e, 7, True) for e in (0, 1, 2)]
    records = []
    for index, (environment, players, rendered) in enumerate(matrix):
        record = run(environment, players, rendered, 32000 + index)
        records.append(record)
        (out / "manifest.json").write_text(json.dumps(records, indent=1) + "\n")
        print(record["environment"], players, "rendered" if rendered else "headless",
              f"exit={record.get('exit_code')} checks={record.get('checks_passed')}/{record.get('checks_total')}",
              f"outcome={record.get('round_outcome')}", flush=True)
    print("MANIFEST", out / "manifest.json")


if __name__ == "__main__":
    main()
