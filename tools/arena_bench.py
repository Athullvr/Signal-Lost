"""Run production ENet arena or procedural-world peers and preserve raw samples and validation results."""
import argparse
from contextlib import ExitStack
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import time
import uuid

from smoke import ROOT, expect, launch, matches_engine
from udp_fault_proxy import UdpFaultProxy

sys.path.insert(0, str(ROOT))
from benchmarks.metrics import summarize, throughput


def wait_for(peers, predicate, timeout, label):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        exited = {slot: code for slot, process in peers.items() if (code := process.poll()) is not None}
        if exited:
            raise RuntimeError(f"peer exit codes {exited} before {label}")
        time.sleep(0.02)
    raise TimeoutError(f"timed out waiting for {label}")


def text(logs, slot):
    path = logs / f"peer-{slot}.stdout"
    return path.read_text(errors="replace") if path.exists() else ""


def compare_states(samples, tolerance=0.001):
    """Compare decoded authoritative checkpoints at the same tick."""
    host = samples[0]
    expected = {str(sample["peer_id"]) for sample in samples}
    if len(expected) != len(samples) or "1" not in expected or host["peer_id"] != 1:
        raise ValueError("unexpected or duplicate peer identities")
    for sample in samples:
        if set(sample["roster"]) != expected or sample["roster"] != host["roster"]:
            raise ValueError("roster disagreement")
    common = set.intersection(*(set(sample["checkpoints"]) for sample in samples))
    if not common:
        raise ValueError("no comparable authoritative ticks")
    maximum = 0.0
    for tick in common:
        authoritative = host["checkpoints"][tick]
        if set(authoritative) != expected:
            raise ValueError(f"incomplete host checkpoint at tick {tick}")
        for sample in samples[1:]:
            actual = sample["checkpoints"][tick]
            if set(actual) != expected:
                raise ValueError(f"incomplete client checkpoint at tick {tick}")
            for player, position in authoritative.items():
                x, y = actual[player]
                maximum = max(maximum, ((x - position[0]) ** 2 + (y - position[1]) ** 2) ** 0.5)
    if maximum > tolerance:
        raise ValueError(f"authoritative state disagreement: {maximum:.6f} px")
    return {"matching_tick_count": len(common), "latest_tick": max(map(int, common)),
            "maximum_position_error_px": maximum}


VALID_COMPLETE_OUTCOMES = {"VICTORY", "PARTIAL_ESCAPE", "DEFEAT", "TIME_EXPIRED"}


def outcome_agreement(logs, peers, round_id):
    """Verify every peer recorded the same valid authoritative terminal outcome."""
    prefix = f"WORLD ended round={round_id} outcome="
    reported = []
    for slot in peers:
        outcomes = [line.removeprefix(prefix).strip() for line in text(logs, slot).splitlines()
                    if line.startswith(prefix)]
        if len(outcomes) != 1 or outcomes[0] not in VALID_COMPLETE_OUTCOMES:
            raise ValueError(f"missing or invalid round outcome for slot {slot}, round {round_id}: {outcomes}")
        reported.append(outcomes[0])
    if len(set(reported)) != 1:
        raise ValueError(f"round outcome disagreement in round {round_id}: {reported}")
    return reported[0]


def map_agreement(logs, peers, round_id):
    prefix = f"WORLD map round={round_id} digest="
    reported = []
    for slot in peers:
        digests = [line.removeprefix(prefix) for line in text(logs, slot).splitlines()
                 if line.startswith(prefix)]
        if len(digests) != 1 or len(digests[0]) != 64:
            raise ValueError(f"missing or duplicate map digest for slot {slot}, round {round_id}")
        reported.append(digests[0])
    if len(set(reported)) != 1:
        raise ValueError(f"map digest disagreement in round {round_id}")
    return reported[0]


def summarize_peer(raw):
    elapsed = raw["duration_seconds"]
    if elapsed <= 0 or raw["errors"] or raw["disconnections"]:
        raise ValueError(f"invalid measured window on peer {raw['peer_id']}")
    rates = {}
    for field in ("application_bytes", "transport_bytes", "packet_counts"):
        values = raw[field]
        rates[f"{field}_per_second"] = (
            {direction: throughput(value, elapsed) for direction, value in values.items()}
            if values is not None else None
        )
    remote = {}
    for sample in raw["enet_samples"] or []:
        remote.setdefault(str(sample["peer"]), []).append(sample)
    stats = {}
    for peer, samples in remote.items():
        rtts = [sample["rtt_ms"] for sample in samples]
        variations = summarize(abs(a - b) for a, b in zip(rtts, rtts[1:]))
        stats[peer] = {
            "rtt_ms": summarize(rtts),
            "jitter_ms": variations["p95"] if variations else None,
            "enet_rtt_variance_ms": summarize(sample["rtt_variance_ms"] for sample in samples),
            "reliable_loss_ratio": summarize(sample["reliable_loss_ratio"] for sample in samples
                                             if sample["reliable_loss_ratio"] is not None),
        }
    return {
        "peer_id": raw["peer_id"], "role": raw["role"], "display": raw["display"],
        "duration_seconds": elapsed, **rates, "transport_peers": stats,
        "snapshot_hz_observed": throughput(raw["snapshot_count"], elapsed),
        "input_hz_observed": throughput(raw["input_count"], elapsed),
        "server_tick_ms": summarize(raw["server_tick_ms"] or []),
        "frame_ms": summarize(raw["client_frame_ms"] or []),
        "wire_bytes": None, "reconciliation_count": None, "reconciliation_magnitude_px": None,
    }


def run_once(args, engine, version, revision, dirty, players, repeat):
    timestamp = datetime.now(timezone.utc)
    run_id = uuid.uuid4().hex
    logs = ROOT / "benchmarks/results" / timestamp.date().isoformat() / revision / f"{args.world}-{players}-{run_id}"
    logs.mkdir(parents=True)
    config = dict(players=players, port=args.port, warmup=args.warmup, duration=args.duration,
                  simulation_hz=args.simulation_hz, input_hz=args.input_hz, snapshot_hz=args.snapshot_hz,
                  seed=args.seed, workload=args.workload)
    if args.reference:
        config.update(enet_compression=False, compact_snapshots=False, input_suppression=False)
    if args.enet_compression:
        config["enet_compression"] = True
    if args.compact_snapshots:
        config["compact_snapshots"] = True
    if args.input_suppression:
        config["input_suppression"] = True
    if args.world != "arena":
        config.update(countdown_ms=600, active_ms=round((args.warmup + args.duration + 4) * 1000))
    if args.world in ("hunter", "complete"):
        # Fault probes check short, bounded recovery windows rather than routine
        # terminal-outcome timing. Preserve the standard workload's grace period.
        config["active_ms"] += 8000 if getattr(args, "udp_fault", None) is not None else 24000
        config["hunter_rescue_ms"] = 900
    if args.world == "complete":
        config.update(terminal_seconds=2, relay_seconds=6, exit_hold_ms=400,
                      door_open_ms=1500, door_close_ms=6000, blackout_duration_ms=1200)
    if getattr(args, "defer_extraction", False):
        config["defer_extraction"] = True
    if getattr(args, "measure_through_expiry", False):
        config.update(active_ms=480000, measure_through_expiry=True,
                      keep_host_alive=getattr(args, "keep_host_alive", False))
    if getattr(args, "audit_intervals", False):
        config["audit_intervals"] = True
    if getattr(args, "movement_probe", False):
        config["movement_probe"] = True
    config_path = logs / "config.json"
    config_path.write_text(json.dumps(config, indent=2) + "\n")
    cpu = next((line.partition(":")[2].strip() for line in Path("/proc/cpuinfo").read_text().splitlines()
                if line.startswith("model name")), platform.machine())
    result = {
        "schema_version": 1, "run_id": run_id, "timestamp": timestamp.isoformat(), "repeat": repeat,
        "git_revision": None if revision == "uncommitted" else revision, "dirty_worktree": dirty,
        "godot_version": version, "hardware": {"cpu": cpu, "visible_ram_kib": int(
            Path("/proc/meminfo").read_text().splitlines()[0].split()[1])},
        "operating_system": platform.platform(), "topology": "localhost", "player_count": players,
        "workload": ("complete-mixed-deferred-extraction-v2" if config.get("defer_extraction")
                     else f"{args.world}-{args.workload}-v1"),
        "config": config, "render_host": args.render_host,
        "full_presentation": getattr(args, "full_presentation", False),
        "environment": getattr(args, "environment", 0),
        "duration_seconds": None, "frequencies_hz": dict(
            simulation=args.simulation_hz, input=args.input_hz, snapshot=args.snapshot_hz),
        "metrics": dict.fromkeys(("transport_rtt_ms", "jitter_ms", "application_bytes", "wire_bytes",
                                  "packet_counts", "server_tick_ms", "client_frame_ms")),
        "peers": [], "convergence": None, "errors": [], "disconnections": None,
        "checks": dict.fromkeys(("roster", "movement_and_convergence", "instrumentation",
                                 "client_disconnect", "host_disconnect"), "blocked"),
    }
    if args.world != "arena":
        result["checks"].update(map_agreement="blocked", round_lifecycle="blocked")
    stage = "roster"
    proxy = None
    try:
        with ExitStack() as stack:
            fault_profile = getattr(args, "udp_fault", None)
            if fault_profile is not None:
                result["udp_fault"] = {"profile": fault_profile, "seed": args.seed,
                                       "activation": "all active, then wall-clock warmup"}
                proxy = stack.enter_context(UdpFaultProxy(
                    args.port, players - 1, fault_profile, args.seed, args.warmup, args.duration,
                    track_session=getattr(args, "track_proxy_session", False)))
                config["guest_ports"] = proxy.ports
                config_path.write_text(json.dumps(config, indent=2) + "\n")

            def start(slot):
                shown = (slot == 0 and args.render_host) or (slot == 1 and args.render_guest)
                display = [] if shown else ["--headless"]
                project_path = [] if getattr(args, "exported", False) else ["--path", str(ROOT)]
                command = [engine, *display, *project_path, "--log-file",
                           str(logs / f"peer-{slot}.engine.log"), "--",
                           f"{args.world}-bench", str(config_path), str(slot), str(logs)]
                return launch(stack, command, logs, f"peer-{slot}")

            peers = {0: start(0)}
            wait_for(peers, lambda: "ARENA ready " in text(logs, 0), 8, "host bind")
            for slot in range(1, players):
                peers[slot] = start(slot)
            wait_for(peers, lambda: all(f"ARENA roster count={players}\n" in text(logs, slot)
                                        for slot in peers), 12, "full roster on each peer")
            (logs / "start").touch()
            wait_for(peers, lambda: all(f"ARENA started roster={players}\n" in text(logs, slot)
                                        for slot in peers), 8, "authoritative spawning")
            if config.get("keep_host_alive") and "AUDIT extended host immunity" not in text(logs, 0):
                raise ValueError("staged endurance host protection marker missing")
            if proxy is not None:
                proxy.arm()
            result["checks"][stage] = "passed"
            stage = "movement_and_convergence"
            wait_for(peers, lambda: all((logs / f"peer-{slot}.json").exists() for slot in peers),
                     args.warmup + args.duration + (34 if args.world in ("hunter", "complete") else 12), "measurement and convergence checkpoints")
            samples = [json.loads((logs / f"peer-{slot}.json").read_text()) for slot in peers]
            # 1/32 px quantization bounds compact-snapshot error at about 0.044 px.
            tolerance = 0.045 if config.get("compact_snapshots") else 0.001
            result["convergence"] = compare_states(samples, tolerance)
            if args.world in ("hunter", "complete"):
                common = set.intersection(*(set(sample["hunter_checkpoints"]) for sample in samples))
                if not common:
                    raise ValueError("no comparable hunter checkpoints")
                for tick in common:
                    expected = samples[0]["hunter_checkpoints"][tick]
                    for sample in samples[1:]:
                        actual = sample["hunter_checkpoints"][tick]
                        if actual[0] != expected[0] or actual[2] != expected[2] or sum(
                            (a - b) ** 2 for a, b in zip(actual[1], expected[1])
                        ) > tolerance ** 2:
                            raise ValueError(f"hunter pose or durable state mismatch at tick {tick}")
                    if args.world == "complete" and all("complete_checkpoints" in sample for sample in samples):
                        ledger = samples[0]["complete_checkpoints"].get(tick)
                        if ledger is None or any(sample["complete_checkpoints"].get(tick) != ledger
                                                 for sample in samples[1:]):
                            raise ValueError(f"map digest or objective state mismatch at tick {tick}")
                marks = samples[0]["hunter_events"]
                if any(sample["hunter_events"] != marks for sample in samples):
                    raise ValueError("hunter event sequence disagreement")
                result["hunter_checkpoints"] = len(common)
                result["hunter_events"] = marks
                result["hunter_measurement"] = samples[0]["hunter"]
            if args.world == "complete":
                revs = {sample["map_revision"] for sample in samples}
                if len(revs) != 1:
                    raise ValueError(f"map revision disagreement: {revs}")
                if any(sample.get("early_end") for sample in samples):
                    result["early_round_end"] = True
                    raise ValueError("complete round ended before full measurement window completed")
                result["complete_measurement"] = samples[0].get("complete")
                result["map_revision"] = samples[0]["map_revision"]
                result["fragments"] = samples[0]["fragments"]
                result["exit_unlocked"] = samples[0]["exit_unlocked"]
            result["checks"][stage] = "passed"
            stage = "instrumentation"
            result["peers"] = [summarize_peer(sample) for sample in samples]
            host = samples[0]
            if not host["server_tick_ms"]:
                raise ValueError("missing host tick measurements")
            for client in samples[1:]:
                if (not client["enet_samples"] or not client["snapshot_count"] or not client["input_count"]
                        or not all(client["application_bytes"].values())
                        or not all(client["transport_bytes"].values())
                        or not all(client["packet_counts"].values())):
                    raise ValueError(f"missing traffic measurements for peer {client['peer_id']}")
            result["duration_seconds"] = host["duration_seconds"]
            for key in result["metrics"]:
                if key in host:
                    result["metrics"][key] = host[key]
            result["checks"][stage] = "passed"
            if args.world != "arena":
                stage = "map_agreement"
                first_digest = map_agreement(logs, peers, 1)
                result["checks"][stage] = "passed"
                stage = "round_lifecycle"

                def all_logged(marker):
                    return all(marker in text(logs, slot) for slot in peers)

                end_timeout = 36 if args.world in ("hunter", "complete") else 12
                if args.world == "complete":
                    end_marker = "WORLD ended round=1 outcome="
                    wait_for(peers, lambda: all_logged(end_marker), end_timeout, "round terminal outcome")
                    result["round_outcome"] = outcome_agreement(logs, peers, 1)
                else:
                    wait_for(peers, lambda: all_logged("WORLD expired round=1"), end_timeout, "round expiry")
                (logs / "return").touch()
                wait_for(peers, lambda: all_logged("WORLD reset round=1"), 8, "round reset")
                (logs / "restart").touch()
                wait_for(peers, lambda: all_logged("WORLD active round=2"), 12, "second round")
                second_digest = map_agreement(logs, peers, 2)
                if first_digest == second_digest:
                    raise ValueError("restarted round reused the first map digest")
                result["map_digests"] = [first_digest, second_digest]
                result["checks"][stage] = "passed"
            if players > 1:
                stage = "client_disconnect"
                (logs / "close-1").touch()
                expect(peers[1], logs, "peer-1", 0, "ARENA exit slot=1", 8)
                surviving = {slot: process for slot, process in peers.items() if slot != 1}
                lost_id = samples[1]["peer_id"]
                wait_for(surviving, lambda: f"ARENA client_left id={lost_id} roster={players - 1}" in text(logs, 0)
                         and all(f"ARENA final_roster count={players - 1}" in text(logs, slot)
                                 for slot in surviving), 8, "client removal on all remaining peers")
                result["disconnections"] = [lost_id]
                result["checks"][stage] = "passed"
            stage = "host_disconnect"
            (logs / "close-0").touch()
            expect(peers[0], logs, "peer-0", 0, "ARENA exit slot=0", 8)
            for slot in range(2, players):
                expect(peers[slot], logs, f"peer-{slot}", 0, "reason=Host disconnected.", 8)
            if players > 2:
                result["checks"][stage] = "passed"
    except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
        result["checks"][stage] = "failed"
        result["errors"].append(str(error))
    finally:
        if proxy is not None:
            result["udp_fault"].update(per_guest=proxy.stats, error=proxy.error)
            if proxy.session_stats is not None:
                result["udp_fault"]["whole_run_per_guest"] = proxy.session_stats
            if proxy.error is not None:
                result["errors"].append("UDP relay: " + proxy.error)
        (logs / "result.json").write_text(json.dumps(result, indent=2) + "\n")
        print(logs / "result.json", flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--port", type=int, default=31853)
    parser.add_argument("--players", type=int, nargs="+", choices=(1, 4, 7, 10), default=[4, 7, 10])
    parser.add_argument("--warmup", type=int, default=5)
    parser.add_argument("--duration", type=int, default=40)
    parser.add_argument("--repeat", type=int, default=3)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--world", choices=("arena", "procedural", "hunter", "complete"), default="arena")
    parser.add_argument("--defer-extraction", action="store_true",
                        help="complete v2: start extraction holds after measurement and convergence")
    parser.add_argument("--workload", choices=("mixed", "idle"), default="mixed")
    parser.add_argument("--simulation-hz", type=int, default=60)
    parser.add_argument("--input-hz", type=int, default=30)
    parser.add_argument("--snapshot-hz", type=int, default=20)
    parser.add_argument("--enet-compression", action="store_true", help="range-code ENet datagrams on every peer")
    parser.add_argument("--compact-snapshots", action="store_true", help="complete-mode quantized snapshots")
    parser.add_argument("--udp-fault", choices=("0", "1", "3", "5", "burst", "reorder"),
                        help="loopback relay: seeded percent loss, 350 ms burst, or delayed downlink datagrams")
    parser.add_argument("--input-suppression", action="store_true", help="keepalive-rate unchanged input")
    parser.add_argument("--reference", action="store_true",
                        help="protocol 4 wire behaviour: no compression, compact snapshots or suppression")
    parser.add_argument("--render-guest", action="store_true", help="render and present guest slot 1")
    parser.add_argument("--render-host", action="store_true")
    parser.add_argument("--full-presentation", action="store_true",
                        help="rendered host also runs spatial audio and the production HUD")
    parser.add_argument("--environment", type=int, choices=(0, 1, 2), default=0,
                        help="1 = Bunker, 2 = Woods preview (complete world only)")
    args = parser.parse_args()
    if args.udp_fault is not None and any(n < 2 for n in args.players):
        parser.error("--udp-fault requires remote peers")
    if args.defer_extraction and args.world != "complete":
        parser.error("--defer-extraction requires --world complete")
    if args.environment and args.world != "complete":
        parser.error("--environment requires --world complete")
    os.environ["SIGNAL_ENVIRONMENT"] = str(args.environment)
    if args.full_presentation and not (args.render_host or args.render_guest):
        parser.error("--full-presentation requires --render-host")
    # Only the rendered host reacts; headless peers never create presentation nodes.
    os.environ["SIGNAL_FULL_PRESENTATION"] = "1" if args.full_presentation else "0"
    if not (1 <= args.port <= 65535 and 0 <= args.warmup <= 60 and 3 <= args.duration <= 120
            and 1 <= args.repeat <= 10 and 20 <= args.simulation_hz <= 120
            and 1 <= args.input_hz <= args.simulation_hz and 5 <= args.snapshot_hz <= args.simulation_hz):
        parser.error("invalid port, duration, repeat count, or frequencies")
    if args.world != "arena" and not 0 <= args.seed <= 0xffffffff:
        parser.error("procedural map seed must fit an unsigned 32-bit integer")
    if args.world in ("hunter", "complete") and (1 in args.players or args.workload != "mixed"):
        parser.error("hunter/complete workload requires 4, 7, or 10 players and mixed inputs")
    engine = shutil.which(args.godot)
    if engine is None:
        parser.error("Godot executable is missing")
    probe = subprocess.run([engine, "--version"], capture_output=True, text=True, timeout=5, check=True)
    if not matches_engine(probe.stdout):
        parser.error(f"unexpected Godot build {probe.stdout.strip()!r}")
    revision = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True,
                              text=True, timeout=5).stdout.strip() or "uncommitted"
    git_state = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True,
                               text=True, timeout=5)
    dirty = bool(git_state.stdout) if git_state.returncode == 0 else None
    print("Players | Trial | Peak client ENet B/s | Host ENet B/s | Host tick P95 ms")
    for players in args.players:
        for trial in range(1, args.repeat + 1):
            result = run_once(args, engine, probe.stdout.strip(), revision, dirty, players, trial)
            if result["errors"]:
                print(result["errors"][0], file=sys.stderr)
                return 1

            def combined(peer):
                return sum((peer["transport_bytes_per_second"] or {}).values())

            host, *clients = result["peers"]
            peak = f"{max(map(combined, clients)):.1f}" if clients else "n/a"
            print(f"{players} | {trial} | {peak} | {combined(host):.1f} | {host['server_tick_ms']['p95']:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
