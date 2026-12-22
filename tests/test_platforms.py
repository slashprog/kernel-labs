"""Check launcher selection and QEMU argv without needing either hypervisor."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PlatformTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.env = dict(os.environ, HOME=tmp.name, TMPDIR=tmp.name, PATH=tmp.name + ":" + os.environ["PATH"],
                        KERNELLAB_ACCEL="tcg")
        self.stub("uname", 'echo "$PLATFORM"')
        self.stub("busybox", "exit 1")
        self.stub("flock", "exit 0")
        (self.home / "KernelLab/scripts").mkdir(parents=True)
        (self.home / "KernelLab/scripts/guest-reload.sh").touch()
        self.stub("cpio", "cat")
        self.stub("timeout", 'shift; exec "$@"')
        self.stub("qemu-system-x86_64", 'echo "$@"')
        self.stub("qemu-system-aarch64", 'echo "$@"')
        sample = self.home / "KernelLab/build/minimal/samples/rust"
        sample.mkdir(parents=True)
        (sample / "rust_minimal.ko").touch()

    def stub(self, name, command):
        path = self.home / name
        path.write_text("#!/bin/sh\n" + command + "\n")
        path.chmod(0o755)

    def launch(self, platform):
        self.env["PLATFORM"] = platform
        return subprocess.run(["bash", ROOT / "smoke.sh", "minimal", "shell"],
                              capture_output=True, text=True, env=self.env)

    def test_native_guest_targets(self):
        for arch, machine, image, console, serial in [
            ("x86_64", "pc", "arch/x86/boot/bzImage", "ttyS0", "virtio-serial-pci"),
            ("aarch64", "virt", "arch/arm64/boot/Image", "ttyAMA0", "virtio-serial-device"),
        ]:
            with self.subTest(arch=arch):
                result = self.launch(arch)
                self.assertEqual(result.returncode, 0, result.stderr)
                for arg in (f"-machine {machine},accel=tcg", "-smp 2", f"-kernel {image}",
                            f"console={console}", f"-device {serial}", "-nic none"):
                    self.assertIn(arg, result.stdout)

    def test_unknown_guest_rejected(self):
        self.assertEqual(self.launch("unsupported").returncode, 2)
