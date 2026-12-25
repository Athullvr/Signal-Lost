#!/usr/bin/env python3
"""Verify door checkpoint recovery through UdpFaultProxy on v5 lossless and v7 compact."""
import json
import subprocess
import sys
from pathlib import Path

from udp_fault_proxy import UdpFaultProxy

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "benchmarks/results/phase-06f"


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    cases = [
        ("v5-loss5", False, "5", 32961),
        ("v7-loss5", True, "5", 32962),
        ("v5-burst", False, "burst", 32963),
        ("v7-burst", True, "burst", 32964),
    ]
    rows = []
    for label, compact, profile, port in cases:
        with UdpFaultProxy(port, 3, profile, 2026, warmup=0.0, duration=30.0) as proxy:
            proxy.arm()
            cmd = [
                "godot", "--headless", "--path", str(ROOT),
                "--script", "tools/environment_rounds.gd", "--",
                "--development", "--force-door-recovery", "--no-screenshots",
                "--port", str(port), "--guest-ports", ",".join(str(p) for p in proxy.ports),
            ]
            if compact:
                cmd.append("--compact-snapshots")
            done = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=60)
            row = {
                "case": label,
                "compact": compact,
                "profile": profile,
                "exit_code": done.returncode,
                "passed": done.returncode == 0 and "ENVIRONMENT ROUNDS failed=0" in done.stdout,
                "proxy_error": proxy.error,
                "proxy_stats": proxy.stats,
                "stdout": done.stdout.strip().splitlines(),
            }
            rows.append(row)
            status = "PASS" if row["passed"] else "FAIL"
            print(f"{label} {status} exit={done.returncode}", flush=True)
    (OUT / "phase06f-door-fault-recovery.json").write_text(json.dumps(rows, indent=2) + "\n")
    return int(any(not r["passed"] for r in rows))


if __name__ == "__main__":
    raise SystemExit(main())
