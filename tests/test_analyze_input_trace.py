import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from analyze_input_trace import load, q


class InputTraceTests(unittest.TestCase):
    def test_cumulative_latency_keeps_guest_samples_without_exact_host_row(self):
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            (folder / "peer-0.json").write_text(json.dumps({
                "role": "host", "host_trace": [[100, 5, 16.0, 0.2, 120]],
            }))
            (folder / "peer-1.json").write_text(json.dumps({
                "role": "client", "peer_id": 100,
                "input_trace": [[4, 83.0, 120, True], [5, 33.0, 120, True], [6, 50.0, 123, False]],
            }))
            guest, = load({"result": folder / "result.json"})
        self.assertEqual([sample["host_matched"] for sample in guest], [False, True])
        self.assertEqual(q([sample["total"] for sample in guest], .95), 83.0)
