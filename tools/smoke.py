"""Run independent Godot smoke processes and preserve their evidence."""
import argparse
from contextlib import ExitStack
from datetime import datetime, timezone
import json
from pathlib import Path
import platform
import re
import shutil
import socket
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
ENGINE = "4.7.2.stable"


def matches_engine(version):
    return re.fullmatch(re.escape(ENGINE) + r"(?:\.[A-Za-z0-9_-]+)*", version.strip()) is not None


def launch(stack, command, logs, name):
    stdout = stack.enter_context((logs / f"{name}.stdout").open("wb"))
    stderr = stack.enter_context((logs / f"{name}.stderr").open("wb"))
    process = subprocess.Popen(command, stdout=stdout, stderr=stderr, cwd=ROOT)
    stack.callback(stop, process)
    return process


def stop(process):
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=2)


def wait_ready(process, path, timeout):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if "SMOKE ready " in path.read_text(errors="replace"):
            return
        if process.poll() is not None:
            raise RuntimeError(f"Host exited before readiness ({process.returncode}); see {path.parent}")
        time.sleep(0.02)
    raise TimeoutError(f"Host readiness timed out; see {path.parent}")


def expect(process, logs, name, code, marker, timeout):
    actual = process.wait(timeout=timeout)
    if actual != code or marker not in (logs / f"{name}.stdout").read_text(errors="replace"):
        raise RuntimeError(f"{name}: expected exit {code} and {marker!r}, got {actual}; see {logs}")
    return (logs / f"{name}.stdout").read_text(errors="replace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--port", type=int, default=31852)
    parser.add_argument("--players", type=int, choices=range(2, 11), default=2)
    parser.add_argument("--timeout", type=float, default=12)
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or args.timeout < 4:
        parser.error("use port 1–65535 and a timeout of at least four seconds")
    timestamp = datetime.now(timezone.utc)
    run_id = uuid.uuid4().hex
    git = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True,
                         text=True, timeout=5) if shutil.which("git") else None
    revision = git.stdout.strip() if git and git.returncode == 0 else None
    logs = ROOT / "benchmarks/results" / timestamp.date().isoformat() / (revision or "uncommitted") / f"smoke-{args.players}-{run_id}"
    logs.mkdir(parents=True)
    cpu = next((line.partition(":")[2].strip() for line in Path("/proc/cpuinfo").read_text().splitlines()
                if line.startswith("model name")), platform.machine())
    result = dict(schema_version=1, run_id=run_id, timestamp=timestamp.isoformat(),
                  git_revision=revision, godot_version=None, hardware={"cpu": cpu},
                  operating_system=platform.platform(), topology="localhost",
                  player_count=args.players, port=args.port, duration_seconds=None,
                  frequencies_hz=dict(simulation=None, input=None, snapshot=None),
                  metrics=dict(transport_rtt_ms=None, jitter_ms=None, application_bytes=None,
                               wire_bytes=None, packet_counts=None, server_tick_ms=None,
                               client_frame_ms=None),
                  errors=[], disconnections=None, checks={key: "pending" for key in
                  ("engine", "headless", "port_conflict", "enet", "connection_timeout")})
    started = time.monotonic()
    stage = "engine"
    try:
        engine = shutil.which(args.godot)
        if engine is None:
            raise RuntimeError(f"Godot executable {args.godot!r} is missing; see tests/README.md")
        probe = subprocess.run([engine, "--version"], capture_output=True, text=True, timeout=5)
        (logs / "version.stdout").write_text(probe.stdout)
        (logs / "version.stderr").write_text(probe.stderr)
        result["godot_version"] = probe.stdout.strip() or None
        if probe.returncode != 0 or not matches_engine(probe.stdout):
            raise RuntimeError(f"Expected Godot {ENGINE}; found {result['godot_version']!r}")
        result["checks"][stage] = "passed"
        base = [engine, "--headless", "--path", str(ROOT), "res://tests/smoke.tscn"]
        bind = "127.0.0.1"

        def role(mode, seconds):
            return base + ["--", mode, bind, str(args.port), str(args.players - 1), str(seconds)]

        with ExitStack() as stack:
            stage = "headless"
            app = launch(stack, base, logs, "headless")
            expect(app, logs, "headless", 0, "SMOKE script_ok display=headless", args.timeout)
            result["checks"][stage] = "passed"
            stage = "enet"
            host = launch(stack, role("host", args.timeout * 3), logs, "host")
            wait_ready(host, logs / "host.stdout", args.timeout)
            stage = "port_conflict"
            conflict = launch(stack, role("host", args.timeout), logs, "conflict")
            expect(conflict, logs, "conflict", 3, "server_create_failed", args.timeout)
            result["checks"][stage] = "passed"
            stage = "enet"
            clients = [(f"client-{i}", launch(stack, role("client", args.timeout), logs, f"client-{i}"))
                       for i in range(1, args.players)]
            deadline = time.monotonic() + args.timeout
            for name, client in clients:
                output = expect(client, logs, name, 0, "client_disconnected",
                                max(0, deadline - time.monotonic()))
                if "reliable_and_ordered_ok" not in output:
                    raise RuntimeError(f"{name} did not verify both transfer modes")
            output = expect(host, logs, "host", 0, "host_shutdown", args.timeout)
            disconnections = [int(line.split("=")[-1]) for line in output.splitlines()
                              if line.startswith("SMOKE peer_disconnected peer=")]
            if len(set(disconnections)) != args.players - 1 or len(disconnections) != len(clients):
                raise RuntimeError("Host did not observe distinct client disconnections")
            result["disconnections"] = disconnections
            result["checks"][stage] = "passed"
            stage = "connection_timeout"
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as silent:
                silent.bind((bind, args.port))
                client = launch(stack, role("client", 2), logs, "timeout")
                expect(client, logs, "timeout", 6, "deadline_exceeded", args.timeout)
            result["checks"][stage] = "passed"
    except (OSError, RuntimeError, TimeoutError, subprocess.TimeoutExpired) as exc:
        result["checks"][stage] = "failed"
        result["errors"].append(str(exc))
        print(exc)
    finally:
        result["checks"] = {k: "blocked" if v == "pending" else v for k, v in result["checks"].items()}
        result["duration_seconds"] = time.monotonic() - started
        (logs / "result.json").write_text(json.dumps(result, indent=2) + "\n")
        print(logs / "result.json")
    return int(bool(result["errors"]))


if __name__ == "__main__":
    raise SystemExit(main())
