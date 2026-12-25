#!/usr/bin/env python3
"""Seven-peer rendered-host trials under window states on Hyprland/XWayland.

Each case runs the v2 complete workload with full presentation and changes only the
benchmark host window during the measurement. Leave the desktop alone while it runs.
"""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "benchmarks/results/phase-06b"
SPECIAL = "special:signal-lost-06b"


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout.strip()


def clients():
    return json.loads(hypr("-j", "clients") or "[]")


def host_window():
    for window in clients():
        try:
            argv = Path(f"/proc/{window['pid']}/cmdline").read_bytes().split(b"\0")
        except OSError:
            continue
        if b"complete-bench" in argv:
            return window
    return None


def dispatch(expression):
    return hypr("dispatch", expression)


def move(address, workspace):
    return dispatch(f'hl.dsp.window.move({{workspace={json.dumps(str(workspace))}, '
                    f'window={json.dumps("address:" + address)}, follow=false}})')


def focus(address):
    return dispatch(f'hl.dsp.focus({{window={json.dumps("address:" + address)}}})')


def run(case, port, vsync_on, duration):
    env = dict(os.environ)
    if vsync_on:
        env["SIGNAL_HOST_VSYNC"] = "on"
    command = [sys.executable, "tools/arena_bench.py", "--world", "complete", "--defer-extraction",
               "--players", "7", "--repeat", "1", "--warmup", "5", "--duration", str(duration),
               "--seed", "2026", "--port", str(port), "--render-host", "--full-presentation"]
    original_focus = json.loads(hypr("-j", "activewindow") or "{}").get("address")
    log = OUT / f"window-{case}-{'vsync' if vsync_on else 'fixed'}.txt"
    record = {"case": case, "vsync_forced_on": vsync_on, "command": command[1:], "actions": [], "observed": []}
    before = set(ROOT.glob("benchmarks/results/*/*/complete-7-*"))
    with log.open("w") as out:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=out, stderr=subprocess.STDOUT)
        window = run_dir = started = changed = restored = None
        while process.poll() is None:
            now = time.monotonic()
            run_dir = run_dir or next(iter(set(ROOT.glob("benchmarks/results/*/*/complete-7-*")) - before), None)
            if run_dir and started is None:
                path = run_dir / "peer-0.stdout"
                if path.exists() and "ARENA started roster=7" in path.read_text(errors="replace"):
                    started = now
            # Change state two seconds into the measurement; restore near its end.
            if started and changed is None and now - started >= 7 and case != "visible":
                window = host_window()
                if window:
                    address = window["address"]
                    if case == "inactive-workspace":
                        record["actions"].append(["move", move(address, SPECIAL)])
                    elif case == "unfocused":
                        # A tiled terminal beside the host takes keyboard focus.
                        record["actions"].append(["open beside", cover(address, fullscreen=False)])
                    elif case == "occluded":
                        record["actions"].append(["cover", cover(address)])
                    changed = now
            if changed and not restored:
                state = host_window()
                if state:
                    record["observed"].append([round(now - changed, 1), state["workspace"]["name"],
                                               state.get("focusHistoryID"), state.get("fullscreen")])
                if now - changed >= duration - 6:
                    restore(case, window, original_focus, record)
                    restored = True
            time.sleep(0.5)
        if changed and not restored:
            restore(case, window, original_focus, record)
        record["exit_code"] = process.wait()
    record["result"] = str((run_dir / "result.json").relative_to(ROOT)) if run_dir else None
    return record


_cover = None


def cover(address, fullscreen=True):
    """Open a terminal on the host's workspace, covering it when fullscreen."""
    global _cover
    focus(address)
    _cover = subprocess.Popen(["foot", *(["--fullscreen"] if fullscreen else []), "--app-id=signal-lost-cover", "sleep", "60"],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return "foot fullscreen" if fullscreen else "foot tiled"


def restore(case, window, original_focus, record):
    if case == "inactive-workspace":
        record["actions"].append(["restore", move(window["address"], window["workspace"]["id"])])
    if case in ("occluded", "unfocused") and _cover:
        _cover.terminate()
        _cover.wait()
    if original_focus:
        focus(original_focus)


def summarize(record):
    row = {"case": record["case"], "vsync_forced_on": record["vsync_forced_on"], "exit_code": record["exit_code"]}
    result = json.loads((ROOT / record["result"]).read_text())
    row["errors"] = result["errors"]
    if result["errors"]:
        return row
    host = result["peers"][0]
    nominal = 30 if "30" in record["command"] else None
    row.update(measurement_s=round(host["duration_seconds"], 2),
               snapshot_hz=round(host["snapshot_hz_observed"], 2), tick_p95=round(host["server_tick_ms"]["p95"], 3),
               frame_p95=round(host["frame_ms"]["p95"], 2), frame_p99=round(host["frame_ms"]["p99"], 2),
               frame_max=round(host["frame_ms"]["max"], 1), ticks_per_s=round(host["server_tick_ms"]["count"] / host["duration_seconds"], 2))
    return row


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    cases = sys.argv[1:] or ["visible:fixed", "inactive-workspace:vsync", "inactive-workspace:fixed",
                             "occluded:vsync", "occluded:fixed", "unfocused:fixed"]
    records = []
    for index, spec in enumerate(cases):
        case, mode = spec.split(":")
        record = run(case, 32500 + index, mode == "vsync", 30)
        record["summary"] = summarize(record)
        records.append(record)
        print("CASE", json.dumps(record["summary"]), flush=True)
        (OUT / ("window-matrix.json" if not sys.argv[1:] else "window-matrix-rerun.json")).write_text(json.dumps(records, indent=2) + "\n")
