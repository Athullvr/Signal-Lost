#!/usr/bin/env python3
"""Summarize Phase 07 manual LAN telemetry JSON files and optional tshark UDP captures.

Strictly separates application payload, ENet transport, and IP-level capture layers.
Does NOT report IP-level capture as Wi-Fi link/airtime overhead.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path


def pct(values, q):
    if not values:
        return None
    s = sorted(values)
    return s[min(len(s) - 1, int(q * len(s)))]


def fmt(val, digits=1):
    return f"{val:.{digits}f}" if val is not None else "n/a"


def summarize_telemetry(paths):
    for p in sorted(paths):
        doc = json.loads(Path(p).read_text())
        t = doc["telemetry"]
        dur = float(t.get("duration_seconds") or 0.0)
        if dur <= 0:
            print(f"{Path(p).name}: zero duration")
            continue
        app = t.get("application_bytes") or {}
        enet = t.get("transport_bytes") or {}
        pkts = t.get("packet_counts") or {}
        rtts = [s["rtt_ms"] for s in (t.get("enet_samples") or [])]
        ack = t.get("change_ack_ms") or []
        ticks = t.get("server_tick_ms") or []
        frames = t.get("client_frame_ms") or []
        app_tot = (app.get("upload", 0) + app.get("download", 0)) / dur
        enet_up = enet.get("upload", 0) / dur
        enet_dn = enet.get("download", 0) / dur
        enet_tot = enet_up + enet_dn
        pkt_hz = (pkts.get("upload", 0) + pkts.get("download", 0)) / dur
        print(
            f"{Path(p).name} role={doc['role']} wire=v{doc['wire_version']} players={doc['players']} "
            f"env={doc['environment']} dur={dur:.1f}s | "
            f"app={app_tot:.1f}B/s enet={enet_tot:.1f}B/s (up={enet_up:.1f}, down={enet_dn:.1f}) "
            f"pkt={pkt_hz:.1f}/s | rtt P50/P95/P99={fmt(pct(rtts,.5))}/{fmt(pct(rtts,.95))}/{fmt(pct(rtts,.99))}ms | "
            f"resp P50/P95/P99={fmt(pct(ack,.5))}/{fmt(pct(ack,.95))}/{fmt(pct(ack,.99))}ms | "
            f"tick95={fmt(pct(ticks,.95),3)}ms frame95={fmt(pct(frames,.95),3)}ms rec={ (t.get('complete') or {}).get('recovery_requests', 0) }"
        )


def summarize_pcap(pcap, host_ip, port=31853):
    cmd = [
        "tshark", "-r", str(pcap), "-Y", f"udp.port == {port}",
        "-T", "fields", "-e", "frame.time_relative", "-e", "ip.src", "-e", "ip.dst", "-e", "frame.len",
    ]
    out = subprocess.run(cmd, capture_output=True, text=True, check=True)
    times, up_b, dn_b, up_p, dn_p = [], 0, 0, 0, 0
    for line in out.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) != 4 or not parts[3]:
            continue
        t_rel, src, dst, flen = float(parts[0]), parts[1], parts[2], int(parts[3])
        times.append(t_rel)
        if src == host_ip:
            up_b += flen
            up_p += 1
        elif dst == host_ip:
            dn_b += flen
            dn_p += 1
    dur = max(times) - min(times) if len(times) >= 2 else 0.0
    if dur <= 0:
        print("PCAP has insufficient packet timestamps.")
        return
    print(
        f"IP CAPTURE (Ethernet+IPv4+UDP+payload; NOT radio airtime) host={host_ip} port={port} dur={dur:.2f}s | "
        f"up={up_b/dur:.1f}B/s ({up_p/dur:.1f}pkt/s) dn={dn_b/dur:.1f}B/s ({dn_p/dur:.1f}pkt/s) "
        f"total={(up_b+dn_b)/dur:.1f}B/s ({(up_p+dn_p)/dur:.1f}pkt/s)"
    )


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("telemetry", nargs="*", help="LAN telemetry JSON files")
    p.add_argument("--pcap", help="Optional pcapng capture file")
    p.add_argument("--host-ip", help="Host LAN IPv4 for uplink/downlink classification in --pcap")
    p.add_argument("--port", type=int, default=31853)
    args = p.parse_args()
    if args.telemetry:
        summarize_telemetry(args.telemetry)
    if args.pcap:
        if not args.host_ip:
            sys.exit("--host-ip is required with --pcap")
        summarize_pcap(args.pcap, args.host_ip, args.port)


if __name__ == "__main__":
    main()
