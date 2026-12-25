#!/usr/bin/env python3
"""Seven peers, guest slot 1 rendered with full presentation; only its window changes.

    python3 tools/guest_window_matrix.py LABEL CASE...   (cases as in host_window_matrix)
Leave the desktop alone while it runs.
"""
import json
import statistics
import sys
from pathlib import Path

import host_window_matrix as window

ROOT = window.ROOT
OUT = ROOT / "benchmarks/results/phase-06c"
_popen = window.subprocess.Popen


def popen(command, *args, **kwargs):
    if "tools/arena_bench.py" in command:
        command = [c if c != "--render-host" else "--render-guest" for c in command]
    return _popen(command, *args, **kwargs)


def summarize(record):
    result = json.loads((ROOT / record["result"]).read_text())
    row = {"case": record["case"], "errors": result["errors"], "actions": record["actions"]}
    if result["errors"]:
        return row
    folder = (ROOT / record["result"]).parent
    raw = {s["slot"]: s for s in (json.loads(p.read_text()) for p in folder.glob("peer-*.json"))}
    host, guest, others = raw[0], raw[1], [raw[k] for k in raw if k > 1]
    rtt = result["peers"][0]["transport_peers"][str(guest["peer_id"])]["rtt_ms"]
    frames = sorted(guest["client_frame_ms"])
    acks = sorted(guest["ack_ms"])
    row.update(
        guest_seconds=round(guest["duration_seconds"], 2),
        guest_input_hz=round(guest["input_count"] / guest["duration_seconds"], 2),
        guest_snapshot_hz=round(guest["snapshot_count"] / guest["duration_seconds"], 2),
        guest_frame_p99_ms=round(frames[int(.99 * len(frames))], 1), guest_frame_max_ms=round(frames[-1], 1),
        guest_ack_p50_ms=round(acks[len(acks) // 2], 1), guest_ack_p95_ms=round(acks[int(.95 * len(acks))], 1),
        host_rtt_to_guest_p95_ms=rtt["p95"],
        host_ticks_per_s=round(len(host["server_tick_ms"]) / host["duration_seconds"], 2),
        other_snapshot_hz=round(statistics.mean(s["snapshot_count"] / s["duration_seconds"] for s in others), 2),
        other_input_hz=round(statistics.mean(s["input_count"] / s["duration_seconds"] for s in others), 2),
        recovery_requests=guest["complete"]["recovery_requests"] if guest["complete"] else 0,
        map_revision=guest["map_revision"], matched_ticks=result["convergence"]["matching_tick_count"],
        position_error_px=result["convergence"]["maximum_position_error_px"])
    return row


if __name__ == "__main__":
    label, cases = sys.argv[1], sys.argv[2:]
    OUT.mkdir(parents=True, exist_ok=True)
    window.OUT = OUT
    window.subprocess.Popen = popen
    records = []
    for index, case in enumerate(cases):
        record = window.run(case, 32900 + index + (20 if label == "after" else 0), False, 30)
        record["summary"] = summarize(record) if record["result"] else {"case": case, "errors": ["no result"]}
        records.append(record)
        print("GUEST", label, json.dumps(record["summary"]), flush=True)
        (OUT / f"guest-{label}.json").write_text(json.dumps(records, indent=1) + "\n")
