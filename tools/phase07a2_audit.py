"""Run a sequential Phase 07A.2 exported Linux audit using the existing arena harness."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import threading
import time
from datetime import datetime, timezone
from types import SimpleNamespace

from arena_bench import ROOT, run_once

EXPORT = ROOT / "build/linux/v0.9.0/stage/signal-lost.x86_64"
RESULTS = ROOT / "benchmarks/results"
CLOCK_TICKS = os.sysconf("SC_CLK_TCK")
CASES = {
    "endurance": [(6, 5, 480), (6, 7, 480), (7, 7, 480), (7, 5, 480)],
    "matched": [(n, v, 30) for n in (6, 7, 10) for v in (4, 5, 7)],
    "pilot": [(6, 5, 30)],
    "behavior": [(7, 5, 30), (7, 7, 30)],
    "rescue": [(7, 4, 6)],
    "proxy": [(7, 5, 20), (7, 7, 20)],
}
VARIANTS = {4: {"reference": True}, 5: {}, 7: {"compact_snapshots": True}}


def render_engine_ns(proc):
    """Read Intel DRM render-engine time if procfs exports it for this process."""
    clients = {}
    for fdinfo in (proc / "fdinfo").glob("*"):
        try:
            fields = dict(line.split(":\t", 1) for line in fdinfo.read_text().splitlines() if ":\t" in line)
            if fields.get("drm-driver") not in ("i915", "xe"):
                continue
            value = fields.get("drm-engine-render")
            if value is not None:
                clients[fields["drm-client-id"]] = int(value.removesuffix(" ns"))
        except (OSError, KeyError, ValueError):
            continue
    return sum(clients.values()) if clients else None


def sample_resources(stop, port, rows):
    """Scope procfs samples to the harness config and retain the time series."""
    while not stop.wait(2):
        for proc in Path("/proc").iterdir():
            if not proc.name.isdecimal():
                continue
            try:
                argv = (proc / "cmdline").read_bytes().split(b"\0")
                marker = argv.index(b"complete-bench")
                cfg = Path(os.fsdecode(argv[marker + 1]))
                if not cfg.is_relative_to(RESULTS) or json.loads(cfg.read_text())["port"] != port:
                    continue
                slot = int(argv[marker + 2])
                stat = (proc / "stat").read_text().rsplit(")", 1)[1].split()
                status = (proc / "status").read_text().splitlines()
                rss = next(int(line.split()[1]) for line in status if line.startswith("VmRSS:"))
                cpu = (int(stat[11]) + int(stat[12])) / CLOCK_TICKS
            except (OSError, ValueError, IndexError, StopIteration, KeyError):
                continue
            rows.append({"slot": slot, "time": time.time(), "cpu_s": cpu, "rss_kib": rss,
                         "gpu_render_ns": render_engine_ns(proc) if slot == 0 else None})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("group", choices=CASES)
    parser.add_argument("--engine", type=Path, default=EXPORT)
    parser.add_argument("--port", type=int, default=33070)
    parser.add_argument("--players", type=int, choices=(6, 7, 10))
    parser.add_argument("--wire", type=int, choices=(4, 5, 7))
    parser.add_argument("--headless-host", action="store_true")
    parser.add_argument("--natural-endurance", action="store_true",
                        help="leave the host vulnerable during endurance; early defeat may invalidate the run")
    parser.add_argument("--source-project", action="store_true",
                        help="pass the repository path when using the Godot editor binary")
    args = parser.parse_args()
    cases = [(n, v, duration) for n, v, duration in CASES[args.group]
             if args.players in (None, n) and args.wire in (None, v)]
    if not cases or not 1024 <= args.port <= 65536 - len(cases):
        parser.error("no matching cases or invalid base port")
    engine = args.engine.resolve()
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT))
    version = subprocess.check_output([engine, "--version"], text=True).strip()
    with engine.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    now = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    output = RESULTS / "phase-07a2" / f"{args.group}-{now}"
    output.mkdir(parents=True)
    os.environ.update(SIGNAL_ENVIRONMENT="0", SIGNAL_FULL_PRESENTATION="1",
                      XDG_DATA_HOME=str(output / "xdg-data"), XDG_CONFIG_HOME=str(output / "xdg-config"))
    source_paths = ("tools/phase07a2_audit.py", "tools/arena_bench.py", "tools/udp_fault_proxy.py", "tests/arena_workload.gd")
    manifest = {"engine": str(engine), "version": version, "engine_sha256": digest,
                "revision": revision, "dirty": dirty, "planned": cases, "cases": [],
                "runner_sha256": {path: hashlib.sha256((ROOT / path).read_bytes()).hexdigest()
                                  for path in source_paths}}
    manifest_path = output / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
    print(manifest_path, flush=True)
    for index, (players, wire, duration) in enumerate(cases):
        options = dict(port=args.port + index, warmup=0 if duration == 480 or args.group in ("behavior", "rescue") else 5,
                       duration=duration, simulation_hz=60, input_hz=30, snapshot_hz=20,
                       seed=2026, workload="mixed",
                       world="hunter" if args.group == "rescue" else "complete", environment=0,
                       reference=False, enet_compression=False, input_suppression=False,
                       compact_snapshots=False, render_host=not args.headless_host,
                       full_presentation=not args.headless_host, render_guest=False,
                       defer_extraction=args.group != "rescue", exported=not args.source_project,
                       keep_host_alive=not args.natural_endurance,
                       measure_through_expiry=duration == 480,
                       audit_intervals=args.group in ("matched", "behavior", "rescue"),
                       movement_probe=args.group == "behavior",
                       udp_fault="0" if args.group == "proxy" else None,
                       track_proxy_session=args.group == "proxy")
        options.update(VARIANTS[wire])
        stop = threading.Event()
        resources = []
        sampler = threading.Thread(target=sample_resources, args=(stop, options["port"], resources))
        sampler.start()
        try:
            result = run_once(SimpleNamespace(**options), str(engine), version,
                              revision, dirty, players, 1)
        finally:
            stop.set()
            sampler.join()
        timestamp = datetime.fromisoformat(result["timestamp"])
        result_path = RESULTS / timestamp.date().isoformat() / revision / (
            f"{options['world']}-{players}-{result['run_id']}") / "result.json"
        resource_path = result_path.with_name("resources.json")
        resource_path.write_text(json.dumps(sorted(resources, key=lambda r: r["time"])) + "\n")
        manifest["cases"].append({"players": players, "wire": wire if args.group != "rescue" else None,
                                  "world": options["world"],
                                  "planned_seconds": duration,
                                  "result": str(result_path.relative_to(ROOT)),
                                  "errors": result["errors"]})
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
        print(players, wire, duration, result["errors"] or "passed", flush=True)
    return int(any(item["errors"] for item in manifest["cases"]))


if __name__ == "__main__":
    raise SystemExit(main())
