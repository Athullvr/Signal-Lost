"""Test-only loopback relay. Faults apply to UDP datagrams, before ENet receives them."""

import heapq
import random
import selectors
import socket
import threading
import time
from contextlib import ExitStack


class UdpFaultProxy:
    def __init__(self, host_port, guests, profile, seed, warmup, duration, *, track_session=False):
        self.host = ("127.0.0.1", host_port)
        self.profile = profile
        self.warmup = warmup
        self.duration = duration
        self.started = None
        self.stop = threading.Event()
        self.stack = ExitStack()
        self.selector = self.stack.enter_context(selectors.DefaultSelector())
        self.delayed = []
        self.ordinal = 0
        self.ports = []
        self.stats = []
        self.error = None
        self.session_stats = [] if track_session else None
        try:
            for slot in range(1, guests + 1):
                peer = self.stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
                peer.bind(("127.0.0.1", 0))
                peer.setblocking(False)
                self.ports.append(peer.getsockname()[1])
                counters = {
                    way: dict(datagrams=0, bytes=0, dropped=0, delayed=0, forwarded=0, delayed_forwarded=0)
                    for way in ("up", "down")
                }
                self.stats.append(counters)
                session = None
                if self.session_stats is not None:
                    session = {way: {"datagrams": 0, "bytes": 0} for way in counters}
                    self.session_stats.append(session)
                self.selector.register(peer, selectors.EVENT_READ, {
                    "guest": None, "counters": counters, "session": session,
                    "rng": {way: random.Random(seed + 2 * slot + index)
                            for index, way in enumerate(("up", "down"))},
                })
        except BaseException:
            self.stack.close()
            raise

    def __enter__(self):
        self.thread = threading.Thread(target=self._run, name="benchmark UDP relay")
        self.thread.start()
        return self

    def arm(self):
        self.started = time.monotonic() + self.warmup

    def __exit__(self, *_exc):
        self.stop.set()
        self.thread.join()
        self.stack.close()

    def _run(self):
        try:
            while not self.stop.is_set():
                now = time.monotonic()
                while self.delayed and self.delayed[0][0] <= now:
                    _, _, peer, data, dest, counters = heapq.heappop(self.delayed)
                    peer.sendto(data, dest)
                    counters["forwarded"] += 1
                    counters["delayed_forwarded"] += 1
                timeout = min(0.02, max(0, self.delayed[0][0] - now)) if self.delayed else 0.02
                for key, _ in self.selector.select(timeout):
                    self._relay(key.fileobj, key.data)
        except OSError as exc:
            self.error = str(exc)

    def _relay(self, peer, link):
        data, sender = peer.recvfrom(65535)
        if sender == self.host:
            way, dest = "down", link["guest"]
        else:
            if link["guest"] is None:
                link["guest"] = sender
            if sender != link["guest"]:
                return
            way, dest = "up", self.host
        if dest is None:
            return
        if link["session"] is not None:
            session = link["session"][way]
            session["datagrams"] += 1
            session["bytes"] += len(data)
        elapsed = time.monotonic() - self.started if self.started is not None else -1
        if 0 <= elapsed < self.duration:
            counters = link["counters"][way]
            counters["datagrams"] += 1
            counters["bytes"] += len(data)
            drop = (self.profile in ("1", "3", "5") and
                    link["rng"][way].random() < int(self.profile) / 100)
            if drop or (self.profile == "burst" and self.duration / 2 <= elapsed < self.duration / 2 + 0.35):
                counters["dropped"] += 1
                return
            if self.profile == "reorder" and way == "down" and counters["datagrams"] % 21 == 0:
                self.ordinal += 1
                counters["delayed"] += 1
                heapq.heappush(self.delayed, (time.monotonic() + 0.12, self.ordinal, peer, data, dest, counters))
                return
            counters["forwarded"] += 1
        peer.sendto(data, dest)
