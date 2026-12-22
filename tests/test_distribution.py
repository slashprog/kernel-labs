"""Offline media validation without Lima or an Ubuntu download."""
import hashlib
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class DistributionTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.media = Path(directory.name)
        files = ["install.sh", "restore.sh", "course.bundle", "ubuntu.img", "packages.tar",
                 "build-prefix", "linux-7.4.tar.xz", "REVISION"]
        for profile in ("minimal", "standard", "debug"):
            files.extend([f"Image-{profile}", f"tree-{profile}.tar.zst"])
            if profile != "minimal":
                files.append(f"docs-{profile}.tar.zst")
        for name in files:
            (self.media / name).write_text(name)
        (self.media / "install.sh").write_bytes((ROOT / "distribution/install.sh").read_bytes())
        self.manifest = self.media / "SHA256SUMS"
        self.manifest.write_text("".join(
            f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n"
            for p in sorted(self.media.iterdir())))

    def verify(self):
        return subprocess.run(["bash", "install.sh", "--verify"], cwd=self.media,
                              capture_output=True).returncode

    def test_detect_corruption(self):
        self.assertEqual(self.verify(), 0)
        (self.media / "Image-debug").write_bytes(b"changed")
        self.assertNotEqual(self.verify(), 0)

    def test_detect_incomplete_manifest(self):
        self.manifest.write_text(self.manifest.read_text().split("\n", 1)[1])
        self.assertNotEqual(self.verify(), 0)

    def test_package_lock(self):
        rows = [s.split() for s in (ROOT / "distribution/arm64.lock").read_text().splitlines()]
        self.assertEqual(len({spec.split("=")[0] for _, _, spec in rows}), len(rows))
        for digest, filename, spec in rows:
            self.assertRegex(digest, r"^[0-9a-f]{64}$")
            self.assertTrue(filename.endswith(("_arm64.deb", "_all.deb")))
            self.assertTrue(filename.startswith(spec.split("=")[0] + "_"))
