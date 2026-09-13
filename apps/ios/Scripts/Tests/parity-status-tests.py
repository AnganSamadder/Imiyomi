#!/usr/bin/env python3
"""One focused source-of-truth/staleness regression; no native runtime needed."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "parity-status.py"


class ParityStatusTests(unittest.TestCase):
    def test_inventory_counts_update_only_generated_block_and_detect_staleness(self):
        item = {
            "id": "REVIEW-026", "verdict": "partial",
            "native": {"status": "implemented"},
            "website": {"status": "observed"},
            "verification": {
                "manualSimulator": {"status": "pass"},
                "visualComparison": {"status": "fail"},
                "lightMode": "pass", "darkMode": "fail",
                "dynamicType": "pass", "accessibility": "unverified",
                "automated": {"status": "pass"},
            },
        }
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            inventory, dashboard = folder / "inventory.json", folder / "status.md"
            inventory.write_text(json.dumps({"items": [item]}))
            original = inventory.read_bytes()
            dashboard.write_text("Preserved narrative.\n<!-- parity-totals:start -->\nstale\n<!-- parity-totals:end -->\nPreserved evidence.\n")
            command = [sys.executable, str(SCRIPT), "--inventory", str(inventory), "--dashboard", str(dashboard)]
            result = subprocess.run(command + ["--write"], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            rendered = dashboard.read_text()
            self.assertIn("| Final verdict | partial: 1 |", rendered)
            self.assertIn("| Visual acceptance | fail: 1 |", rendered)
            self.assertIn("Preserved narrative.", rendered)
            self.assertTrue(rendered.endswith("Preserved evidence.\n"))
            self.assertEqual(inventory.read_bytes(), original)
            self.assertEqual(subprocess.run(command + ["--check"], capture_output=True).returncode, 0)
            item["verification"]["visualComparison"]["status"] = "pass"
            inventory.write_text(json.dumps({"items": [item]}))
            self.assertEqual(subprocess.run(command + ["--check"], capture_output=True).returncode, 1)
            self.assertEqual(dashboard.read_text(), rendered)


if __name__ == "__main__":
    unittest.main()
