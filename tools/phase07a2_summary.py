"""Summarize Phase 07A.2 raw files without adding host and guest traffic together."""
import argparse
import json
from collections import defaultdict
from pathlib import Path
from statistics import mean

from arena_bench import ROOT
from benchmarks.metrics import summarize


def average_rates(peers, field):
    return {direction: mean(peer[field][direction] / peer["duration_seconds"] for peer in peers)
            for direction in ("upload", "download")}


def resource_summary(samples):
    groups = {}
    for row in samples:
        groups.setdefault(row["slot"], []).append(row)
    peers = []
    for slot, series in sorted(groups.items()):
        first, last = series[0], series[-1]
        seconds = last["time"] - first["time"]
        if seconds <= 0:
            continue
        rss = [sample["rss_kib"] / 1024 for sample in series]
        settled = next((r["rss_kib"] / 1024 for r in series if r["time"] - first["time"] >= 15), None)
        gpu = [row for row in series if row.get("gpu_render_ns") is not None]
        gpu_fraction = ((gpu[-1]["gpu_render_ns"] - gpu[0]["gpu_render_ns"]) / 1e9 /
                        (gpu[-1]["time"] - gpu[0]["time"])) if len(gpu) > 1 else None
        peers.append({"slot": slot, "seconds": seconds,
                      "gpu_render_engine_pct": 100 * gpu_fraction if gpu_fraction is not None else None,
                      "cpu_percent_one_core": 100 * (last["cpu_s"] - first["cpu_s"]) / seconds,
                      "rss_first_mib": rss[0], "rss_last_mib": rss[-1],
                      "rss_peak_mib": max(rss), "rss_growth_mib": rss[-1] - rss[0],
                      "rss_after_15s_mib": settled,
                      "rss_growth_after_15s_mib": rss[-1] - settled if settled is not None else None})
    return {"host": peers[0] if peers and peers[0]["slot"] == 0 else None,
            "guests": [row for row in peers if row["slot"] != 0]}


def summarize_intervals(path):
    if not path.is_file():
        return None
    payload = json.loads(path.read_text())
    buckets = defaultdict(list)
    for start, end in zip(payload["samples"], payload["samples"][1:]):
        elapsed = end["elapsed_s"] - start["elapsed_s"]
        if elapsed < 0.25 or start["phase"] != end["phase"]:
            continue
        motion = {k: end["motion"][k] - v for k, v in start["motion"].items()}
        ticks = motion["sampling_ticks"]
        kinds = {event.get("complete_event", event.get("hunter_event"))
                 for event in payload["events"] if start["tick"] < event["tick"] <= end["tick"]}
        labels = set()
        if start["phase"] == "extraction":
            labels.add("extraction")
        if ticks and motion["idle_ticks"] == ticks:
            labels.add("all_idle")
        if ticks and motion["idle_ticks"] == 0:
            labels.add("continuous_move_intent")
        if motion["simultaneous_ticks"]:
            labels.add("simultaneous_move_intent")
        if motion["sprint_actor_ticks"]:
            labels.add("sprint_intent")
        if motion["pursuit_ticks"]:
            labels.add("hunter_pursuit")
        if kinds & {"delta_1", "delta_2"}:
            labels.add("objective_event")
        if "delta_6" in kinds:
            labels.add("shortcut_event")
        if kinds & {"capture", "hold_begin", "hold_cancel", "rescue"}:
            labels.add("capture_or_rescue_event")
        if kinds & {"delta_3", "escape"}:
            labels.add("extraction_event")
        for label in labels:
            buckets[label].append({"duration": elapsed,
                                   "bytes": sum(end["enet"].values()) - sum(start["enet"].values())})
    return {label: {"windows": len(rows), "seconds": sum(r["duration"] for r in rows),
                    "mean_host_enet_bps": sum(r["bytes"] for r in rows) / sum(r["duration"] for r in rows),
                    "peak_window_bps": max(r["bytes"] / r["duration"] for r in rows)}
            for label, rows in buckets.items()}


def summarize_case(case):
    path = ROOT / case["result"]
    result = json.loads(path.read_text())
    row = dict(case, checks=result["checks"])
    if case["errors"]:
        row["partial_raw_peers"] = len(list(path.parent.glob("peer-*.json")))
        return row
    peers = [json.loads((path.parent / f"peer-{i}.json").read_text())
             for i in range(case["players"])]
    host, *guests = peers
    duration = host["duration_seconds"]
    rtt = [s["rtt_ms"] for guest in guests for s in guest["enet_samples"]]
    loss = [s["reliable_loss_ratio"] for peer in peers for s in peer["enet_samples"]
            if s["reliable_loss_ratio"] is not None]
    guest_packets = average_rates(guests, "packet_counts")
    host_enet = sum(host["transport_bytes"].values())
    host_packets = sum(host["packet_counts"].values())
    # Host transmit plus host receive covers each flow direction once.
    header_bytes = 28 * host_packets
    snapshot_bytes = ((14 + 6 * case["players"]) if case["wire"] == 7
                      else (32 + 16 * case["players"]))
    snapshot_payload = (snapshot_bytes * host["snapshot_count"] * len(guests)
                        if case["wire"] is not None else None)
    return dict(row, duration_s=duration, host_enet_bytes=host["transport_bytes"],
                host_enet_bps={k: v / duration for k, v in host["transport_bytes"].items()},
                host_app_bytes=host["application_bytes"],
                host_app_bps={k: v / duration for k, v in host["application_bytes"].items()},
                host_packet_rates={k: v / duration for k, v in host["packet_counts"].items()},
                host_packets=host["packet_counts"], host_ipv4_header_est_bytes=header_bytes,
                host_ipv4_est_bytes=host_enet + header_bytes,
                client_enet_bps=average_rates(guests, "transport_bytes"),
                client_app_bps=average_rates(guests, "application_bytes"),
                client_packets_per_s=guest_packets,
                client_ipv4_header_est_bps=28 * sum(guest_packets.values()),
                client_input_hz=mean(p["input_count"] / p["duration_seconds"] for p in guests),
                host_accepted_input_count=host["input_count"],
                total_guest_input_count=sum(p["input_count"] for p in guests),
                snapshot_delivery=mean(p["snapshot_count"] / host["snapshot_count"] for p in guests),
                snapshot_payload_bytes=snapshot_payload,
                enet_rtt_ms=summarize(rtt),
                enet_reliable_loss_ratio=summarize(loss),
                changed_ack_ms=summarize(v for p in guests for v in p["change_ack_ms"]),
                unobserved_inputs=sum(p["unobserved_inputs"] for p in guests),
                host_tick_hz=len(host["server_tick_ms"]) / duration,
                host_tick_ms=summarize(host["server_tick_ms"]),
                host_frame_ms=summarize(host["client_frame_ms"] or []),
                convergence=result["convergence"], outcome=result.get("round_outcome"),
                complete=host["complete"], hunter_transitions=host["hunter"]["transitions"],
                hunter_events=host["hunter"]["events"],
                guest_recovery_requests=sum((p["complete"] or {}).get("recovery_requests", 0)
                                            for p in guests),
                unexpected_disconnects=sum(len(p["disconnections"]) for p in peers),
                proxy_whole_run=(result.get("udp_fault") or {}).get("whole_run_per_guest"),
                resources=resource_summary(json.loads(path.with_name("resources.json").read_text())),
                intervals=summarize_intervals(path.with_name("intervals-host.json")))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifests", nargs="+", type=Path)
    args = parser.parse_args()
    cases = [case for path in args.manifests for case in json.loads(path.read_text())["cases"]]
    print(json.dumps([summarize_case(case) for case in cases], indent=2))


if __name__ == "__main__":
    main()
