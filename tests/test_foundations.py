import subprocess
import sys
import tempfile
import unittest
from contextlib import ExitStack
from pathlib import Path

from benchmarks.metrics import summarize, throughput
from map_contract import digest, safe_layout
from tools.smoke import expect, launch, matches_engine, wait_ready

ROWS = ("#####", "#...#", "#####")
FIXTURE = (42, 0, ROWS, [(1, 1)], [(2, 1)], [], (3, 1))


class Foundations(unittest.TestCase):
    def test_engine_pin(self):
        for version in ("4.7.2.stable", "4.7.2.stable.arch_linux.ed1daf0bf\n"):
            with self.subTest(version=version):
                self.assertTrue(matches_engine(version))
        for version in ("4.6.3.stable", "4.7.3.stable", "4.7.2.rc1", "4.7.2.stableish", "4.7.2.stable."):
            with self.subTest(version=version):
                self.assertFalse(matches_engine(version))

    def test_percentiles(self):
        self.assertEqual(summarize(range(1, 101)),
                         dict(p50=50, p95=95, p99=99, mean=50.5, max=100, count=100))
        self.assertIsNone(summarize([]))
        self.assertEqual(summarize([0])["mean"], 0)

    def test_throughput(self):
        self.assertEqual(throughput(125, 2.5), 50)
        self.assertEqual(throughput(0, 1), 0)
        self.assertIsNone(throughput(None, 1))
        self.assertIsNone(throughput(125, 0))

    def test_digest(self):
        self.assertEqual(digest(*FIXTURE),
                         "455abf008eff7cc081376abf037e78863af9e91abad372bfbbc26ad141626b0c")
        left = digest(42, 0, ROWS, [(1, 1), (2, 1)], [], [], (3, 1))
        right = digest(42, 0, ROWS, [(2, 1), (1, 1)], [], [], (3, 1))
        self.assertEqual(left, right)
        with self.assertRaises(ValueError):
            digest(42, 0, ROWS, [(1, 1), (1, 1)], [], [], (3, 1))

    def test_valid_and_rejected_mutations(self):
        self.assertTrue(safe_layout(ROWS, [(1, 1)], [(2, 1), (3, 1)]))
        self.assertTrue(safe_layout(("#####", "#...#", "#.###"), [(1, 1)], [(3, 1)]))
        self.assertFalse(safe_layout(("#####", "#.#.#", "#####"), [(1, 1)], [(3, 1)]))
        self.assertFalse(safe_layout(ROWS, [(1, 1)], [(3, 1)], [(2, 2)]))

    def test_readiness_and_execution_timeout_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory)
            with ExitStack() as stack:
                child = launch(stack, [sys.executable, "-u", "-c",
                               "import time; print('SMOKE ready '); time.sleep(20)"], logs, "child")
                wait_ready(child, logs / "child.stdout", 2)
                with self.assertRaises(subprocess.TimeoutExpired):
                    expect(child, logs, "child", 0, "done", 0.05)
            self.assertIsNotNone(child.poll())

    def test_readiness_timeout_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory)
            with ExitStack() as stack:
                child = launch(stack, [sys.executable, "-c", "import time; time.sleep(20)"],
                               logs, "silent")
                with self.assertRaises(TimeoutError):
                    wait_ready(child, logs / "silent.stdout", 0.05)
            self.assertIsNotNone(child.poll())
