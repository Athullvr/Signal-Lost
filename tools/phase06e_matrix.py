"""Run the Phase 06E scale, rendered and UDP-fault cases one at a time."""

import argparse
import json

from phase06c_experiments import OUT, run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("group", choices=("scale", "faults"))
    parser.add_argument("--label", default="phase06e")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if args.group == "scale":
        cases = [
            ("compact-facility4", "combined", 4, 0, 5, 30, ()),
            ("compact-bunker10", "combined", 10, 1, 5, 30, ()),
            ("compact-rendered7", "combined", 7, 0, 5, 30, ("--render-host", "--full-presentation")),
        ]
    else:
        cases = [(f"{variant}-{fault}", variant, 7, 0, 2, 12, ("--udp-fault", fault))
                 for fault in ("0", "1", "3", "5", "burst", "reorder")
                 for variant in ("lossless", "combined")]
    rows = []
    for index, (label, variant, players, environment, warmup, duration, extra) in enumerate(cases):
        result = run(variant, players, environment, 32900 + index,
                     warmup=warmup, duration=duration, extra=extra)
        result["case"] = label
        rows.append(result)
        (OUT / f"{args.label}-{args.group}.json").write_text(json.dumps(rows, indent=2) + "\n")
        print(label, result.get("errors") or "passed", result.get("result", ""), flush=True)
    return int(any(row["errors"] for row in rows))


if __name__ == "__main__":
    raise SystemExit(main())
