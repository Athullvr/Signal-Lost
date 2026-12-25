#!/usr/bin/env python3
"""Join guest and host input traces from phase06c_experiments rows.

Report the full cumulative guest distribution first. Host residence can be
computed only for the subset matched to the same applied input sequence.
Never use that subset to estimate the overall guest percentiles.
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
            if not changed:
                continue
            record = at_host.get((int(sample["peer_id"]), int(seq)))
            sample_row = {"total": total, "host_matched": record is not None}
            if record:
                sample_row.update(apply=record[2], send=record[3], transit=total - record[2] - record[3],
                                  observed_tick=tick, host_send_tick=record[4])
            joined.append(sample_row)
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
        matched = sum(s["host_matched"] for s in samples)
        print(f"{row['variant']:9} {row['trial']} n={len(totals)} host_matched={matched} "
              f"p50={q(totals,.5):.1f} p95={q(totals,.95):.1f} p99={q(totals,.99):.1f} "
              f"max={max(totals, default=float('nan')):.1f} slow_guests={slow_guests}")
        pooled.setdefault(row["variant"], []).extend(samples)
    for variant, samples in pooled.items():
        print(variant, "pooled n", len(samples))
        matched = [s for s in samples if s["host_matched"]]
        for label, group in (("fast", [s for s in matched if s["total"] <= SLOW_MS]),
                             ("slow", [s for s in matched if s["total"] > SLOW_MS])):
            if group:
                print(f"  host-matched {label} n={len(group)} " + " ".join(
                    f"{k}={statistics.median(s[k] for s in group):.1f}" for k in ("total", "apply", "send", "transit")),
                    "observed after host send tick:", sum(s["observed_tick"] > s["host_send_tick"] for s in group))


if __name__ == "__main__":
    main(sys.argv[1])
