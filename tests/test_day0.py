"""Exercise report and serial checks without launching a VM."""
import contextlib
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from day0 import check


class DayZeroTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.script = self.root / "smoke.sh"
        scripts = patch.object(check, "SCRIPTS", self.root)
        scripts.start()
        self.addCleanup(scripts.stop)

    def simulate(self, output, code=0):
        self.script.write_text("cat <<'LOG'\n" + output + "\nLOG\nexit " + str(code))

    def test_guest_panics_before_completion(self):
        self.simulate("DAY0 LAUNCH\nDAY0 STEP external-module\nKernel panic")
        with self.assertRaisesRegex(RuntimeError, "guest failed"):
            check.boot("standard", 1, self.root, {})
        self.assertEqual(check.step, "standard/boot-1/external-module")

    def test_short_stress_never_passes(self):
        self.simulate("KernelLab accelerator: tcg\nDAY0 LAUNCH\nLinux (none) 7.4.0-debug\n"
                      "DAY0 READY\nDAY0 STRESS 59000000000 999\nDAY0 COMPLETE\nreboot: Power down")
        with patch.object(check.time, "monotonic", side_effect=[1.0, 2.0]):
            with self.assertRaisesRegex(RuntimeError, "incomplete telemetry"):
                check.boot("debug", 2, self.root, {})

        self.assertEqual(check.step, "debug/boot-2/stress")

    def test_wrong_profile_never_passes(self):
        self.simulate("KernelLab accelerator: tcg\nDAY0 LAUNCH\nLinux (none) 7.4.0-debug\n"
                      "DAY0 READY\nDAY0 COMPLETE\nreboot: Power down")
        with self.assertRaisesRegex(RuntimeError, "wrong release"):
            check.boot("standard", 1, self.root, {})
        self.assertEqual(check.step, "standard/boot-1/kernel-init")

    def test_provision_failure_is_reported(self):
        out = io.StringIO()
        with (
            patch.object(check, "report", {}),
            patch.object(check.platform, "machine", return_value="aarch64"),
            patch.object(check, "run", side_effect=subprocess.CalledProcessError(1, "apt")),
            contextlib.redirect_stdout(out),
        ):
            self.assertEqual(check.main(), 1)
        result = json.loads(out.getvalue())
        self.assertEqual(result["status"], "fail")
        self.assertEqual(result["first_failed_step"], "provision")
