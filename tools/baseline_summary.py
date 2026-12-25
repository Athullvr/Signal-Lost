#!/usr/bin/env python3
"""Summarize arena_bench result.json files: delivery, bandwidth, timing and agreement."""
import json
import statistics
import sys
from pathlib import Path


def summarize(path):
    path = Path(path)
    result = json.loads(path.read_text())
    row = {"result": str(path), "players": result["player_count"], "workload": result["workload"],
           "environment": result.get("environment"), "rendered": result.get("render_host"),
           "errors": result["errors"]}
    if result["errors"]:
        return row
    host, clients = result["peers"][0], [p for p in result["peers"] if p["role"] == "client"]
    raw = [json.loads(p.read_text()) for p in sorted(path.parent.glob("peer-*.json"))]
    seconds = host["duration_seconds"]
    submitted = sum(s["input_count"] for s in raw if s["role"] == "client")
    accepted = next(s for s in raw if s["role"] == "host")["input_count"]
    total = lambda peer, key, way: peer[key][way]
    mean = lambda key, way: statistics.mean(total(p, key, way) for p in clients)
    for way in ("download", "upload"):
        row[f"client_app_{way}"] = mean("application_bytes_per_second", way)
        row[f"client_enet_{way}"] = mean("transport_bytes_per_second", way)
        row[f"client_packets_{way}"] = mean("packet_counts_per_second", way)
        row[f"host_enet_{way}"] = total(host, "transport_bytes_per_second", way)
    rtt = [s["rtt_ms"] for p in clients for s in p["transport_peers"].values()]
    row.update(
        seconds=seconds, input_submitted=submitted, input_accepted=accepted,
        input_delivery=accepted / submitted,
        input_submit_hz=submitted / len(clients) / seconds,
        snapshot_hz_min=min(p["snapshot_hz_observed"] for p in clients),
        rtt_p50=max(r["p50"] for r in rtt), rtt_p95=max(r["p95"] for r in rtt), rtt_p99=max(r["p99"] for r in rtt),
        ticks_per_s=host["server_tick_ms"]["count"] / seconds,
        tick_p95=host["server_tick_ms"]["p95"], tick_p99=host["server_tick_ms"]["p99"],
        frame=host.get("frame_ms"), position_error_px=result["convergence"]["maximum_position_error_px"],
        matched_ticks=result["convergence"]["matching_tick_count"], map_revision=result.get("map_revision"),
        outcome=result.get("round_outcome"), checks=sum(v == "passed" for v in result["checks"].values()))
    return row


if __name__ == "__main__":
    for name in sys.argv[1:]:
        print(json.dumps(summarize(name)))
