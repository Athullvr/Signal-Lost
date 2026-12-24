import sys
import unittest
from unittest.mock import Mock
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from arena_bench import compare_states, summarize_peer, wait_for


class ArenaBenchTests(unittest.TestCase):
    def test_compare_at_same_tick_only(self):
        roster = {"1": "host", "2": "client"}
        point = {"1": [8, 4], "2": [9, 1]}
        host = {"peer_id": 1, "roster": roster, "checkpoints": {"7": {}, "9": point}}
        client = {"peer_id": 2, "roster": roster, "checkpoints": {"9": point, "12": {}}}
        self.assertEqual(compare_states([host, client]), {
            "latest_tick": 9, "matching_tick_count": 1, "maximum_position_error_px": 0,
        })
        client["checkpoints"]["9"] = {"1": [8, 4], "2": [12, 1]}
        with self.assertRaisesRegex(ValueError, "state disagreement"):
            compare_states([host, client])

    def test_wait_reports_all_observed_exit_codes(self):
        peers = {1: Mock(**{"poll.return_value": 0}), 0: Mock(**{"poll.return_value": -11}),
                 2: Mock(**{"poll.return_value": None})}
        with self.assertRaisesRegex(RuntimeError, r"peer exit codes \{1: 0, 0: -11\} before round expiry"):
            wait_for(peers, lambda: False, 1, "round expiry")

    def test_aggregation_keeps_measurement_layers_separate(self):
        report = summarize_peer({
            "duration_seconds": 2, "role": "client", "peer_id": 2, "display": "headless",
            "errors": [], "disconnections": [], "snapshot_count": 40, "input_count": 60,
            "application_bytes": {"upload": 64, "download": 160},
            "transport_bytes": {"upload": 128, "download": 320},
            "packet_counts": {"upload": 8, "download": 12},
            "server_tick_ms": None, "client_frame_ms": None,
            "enet_samples": [
                {"peer": 1, "rtt_ms": rtt, "rtt_variance_ms": 1, "reliable_loss_ratio": None}
                for rtt in (2, 5)
            ],
        })
        self.assertEqual(report["application_bytes_per_second"]["download"], 80)
        self.assertEqual(report["transport_bytes_per_second"]["download"], 160)
        self.assertEqual(report["snapshot_hz_observed"], 20)
        self.assertEqual(report["transport_peers"]["1"]["jitter_ms"], 3)
        self.assertIsNone(report["transport_peers"]["1"]["reliable_loss_ratio"])
        self.assertIsNone(report["wire_bytes"])
