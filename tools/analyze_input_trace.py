#!/usr/bin/env python3
"""Join guest and host input traces from phase06c_experiments rows.

Guest total and host residence are each measured on one clock. "transit" is their
difference: both network legs plus both processes' poll waits.
"""
import json
import statistics
import sys
from pathlib import Path

SLOW_MS = 60.0


def q(values, p):
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(p * len(ordered)))] if ordered else float("nan")


def load(row):
    folder = Path(row["result"]).parent
    raw = [json.loads(p.read_text()) for p in sorted(folder.glob("peer-*.json"))]
    host = next(s for s in raw if s["role"] == "host")
    at_host = {(int(r[0]), int(r[1])): r for r in host["host_trace"]}
    guests = []
    for sample in (s for s in raw if s["role"] == "client"):
        joined = []
        for seq, total, tick, changed in sample["input_trace"]:
            record = at_host.get((int(sample["peer_id"]), int(seq)))
            if changed and record:
                joined.append(dict(total=total, apply=record[2], send=record[3],
                                   transit=total - record[2] - record[3], skipped=(tick - record[4]) // 3))
        guests.append(joined)
    return guests


def main(path):
    pooled = {}
    for row in json.loads(Path(path).read_text()):
        if row["errors"]:
            print(row["variant"], row["trial"], "FAILED", row["errors"])
            continue
        guests = load(row)
        samples = [s for g in guests for s in g]
        totals = [s["total"] for s in samples]
        slow_guests = sum(1 for g in guests if g and sum(s["total"] > SLOW_MS for s in g) / len(g) > .25)
        print(f"{row['variant']:9} {row['trial']} n={len(totals)} p50={q(totals,.5):.1f} p95={q(totals,.95):.1f} "
              f"p99={q(totals,.99):.1f} max={max(totals):.1f} slow_guests={slow_guests}")
        pooled.setdefault(row["variant"], []).extend(samples)
    for variant, samples in pooled.items():
        print(variant, "pooled n", len(samples))
        for label, group in (("fast", [s for s in samples if s["total"] <= SLOW_MS]),
                             ("slow", [s for s in samples if s["total"] > SLOW_MS])):
            if group:
                print(f"  {label} n={len(group)} " + " ".join(
                    f"{k}={statistics.median(s[k] for s in group):.1f}" for k in ("total", "apply", "send", "transit")),
                    "snapshots_skipped>0:", sum(s["skipped"] > 0 for s in group))


if __name__ == "__main__":
    main(sys.argv[1])
