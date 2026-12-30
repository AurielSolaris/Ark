import json
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MetricCollectorTest(unittest.TestCase):
    def test_monotonic_rates_counter_reset_and_missing_controllers(self):
        source = ROOT / "tests/fixtures/supervisor/metrics.rsc"
        with tempfile.TemporaryDirectory(prefix="ark-metric-test-") as directory:
            result = subprocess.run(["runescript", "run", "--module-dir", ROOT, source, directory],
                                    capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        first, second, missing, bounded = json.loads(result.stdout)
        self.assertEqual(first["cpu"]["usage_usec"], 2000)
        self.assertEqual((first["processes"], first["tasks"]), (2, 3))
        self.assertEqual(first["memoryBytes"], 33554432)
        self.assertEqual(first["memoryLimitBytes"], "max")
        self.assertEqual(first["memoryEvents"]["oom_kill"], 2)
        self.assertEqual((first["io"]["rbytes"], first["io"]["rios"]), (25, 3))
        self.assertIsNone(first["cpuPercent"])
        self.assertIsNone(first["ioPerSecond"])
        self.assertGreater(second["cpuPercent"], 0)
        self.assertLess(second["cpuPercent"], 100)
        self.assertGreater(second["sampledAtMs"], first["sampledAtMs"])
        self.assertGreater(second["ioPerSecond"]["rbytes"], 0)
        self.assertEqual(second["ioPerSecond"]["rios"], 0)
        for key in ("cpuPercent", "memoryBytes", "io", "ioPerSecond", "tasks"):
            self.assertIsNone(missing[key], key)
        self.assertEqual(bounded["memoryLimitBytes"], 67108864)
