"""PowerShell launcher contract tests on a POSIX CI host with pwsh."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix" and shutil.which("pwsh"), "requires POSIX and pwsh")
class WindowsLauncherTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.calls = self.home / "calls"
        self.env = dict(os.environ, LOCALAPPDATA=tmp.name, PROCESSOR_ARCHITECTURE="AMD64",
                        PROCESSOR_ARCHITEW6432="", PATH=tmp.name + ":" + os.environ["PATH"],
                        CALLS=str(self.calls))
        self.state = self.home / "KernelLab74"
        self.state.mkdir()
        self.archive = self.state / "ubuntu-base-26.04.1-base-amd64.tar.gz"
        wsl = self.home / "wsl.exe"
        wsl.write_text("""#!/usr/bin/env python3
import json, os, sys, tarfile
from pathlib import Path
args = sys.argv[1:]
with open(os.environ["CALLS"], "a") as out:
    print(json.dumps(args), file=out)
if "--import" in args:
    assert args[-2:] == ["--version", "2"]
    assert tarfile.is_tarfile(args[3])
elif "wslpath" in args:
    print("/mnt/c/module with spaces")
elif "id" in args:
    print(os.getenv("ACCOUNT", "student"))
elif "ps" in args:
    print("make")
elif "vscode/verify.py" in args:
    sys.exit(int(os.environ.get("VERIFY_CODE", 0)))
elif "student" in args:
    sys.exit(int(os.environ.get("RETURN_CODE", 0)))
""")
        wsl.chmod(0o755)

    def invoke(self, *args):
        return subprocess.run(["pwsh", "-NoProfile", "-File", ROOT / "lab.ps1", *args],
                              env=self.env, capture_output=True, text=True)

    def editor(self, *args):
        checkout = self.home / "course files"
        checkout.mkdir(exist_ok=True)
        shutil.copyfile(ROOT / "vscode.ps1", checkout / "vscode.ps1")
        shutil.copy(self.home / "wsl.exe", self.home / "code.cmd")
        wrapper = checkout / "test.ps1"
        wrapper.write_text("""
function Get-ChildItem { 'registration' }
function Get-ItemProperty { process {
    [pscustomobject]@{DistributionName='KernelLab74'; Version=2
        BasePath=(Join-Path $env:LOCALAPPDATA 'KernelLab74/Ubuntu')}
} }
if ($args -contains '-Verify') {
    & "$PSScriptRoot/vscode.ps1" $args[0] -Verify
} else {
    & "$PSScriptRoot/vscode.ps1" @args
}
exit $LASTEXITCODE
""")
        return subprocess.run(["pwsh", "-NoProfile", "-File", wrapper, *args],
                              env=self.env, capture_output=True, text=True)

    def test_verify_propagates_failure_without_opening_code(self):
        self.env.update(VERIFY_CODE="7", ACCOUNT="root")
        result = self.editor("standard", "-Verify")
        self.assertEqual(result.returncode, 7, result.stderr)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[-1][:4], ["-d", "KernelLab74", "-u", "student"])
        self.assertEqual(calls[-1][-4:], ["python3", "-u", "vscode/verify.py", "standard"])

    def test_editor_launch(self):
        result = self.editor()
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertIn(str(self.home / "course files"), calls[0])
        self.assertEqual(calls[0][-3:], ["vscode/wsl.sh", "x86_64", "debug"])
        self.assertIn(["--install-extension", "ms-vscode-remote.remote-wsl"], calls)
        self.assertEqual(calls[-1], ["--new-window", "--file-uri",
            "vscode-remote://wsl+KernelLab74/home/student/KernelLab/.editor/KernelLab-debug.code-workspace"])

    def test_editor_refuses_busy_root_and_failed_prepare(self):
        self.assertNotEqual(self.editor("invalid").returncode, 0)
        self.assertFalse(self.calls.exists())
        self.env["ACCOUNT"] = "root"
        self.assertNotEqual(self.editor("minimal").returncode, 0)
        self.env.update(RETURN_CODE="5", PROCESSOR_ARCHITEW6432="ARM64")
        self.assertNotEqual(self.editor("standard").returncode, 0)
        calls = self.calls.read_text()
        self.assertIn("aarch64", calls)
        self.assertNotIn("--manage", calls)
        self.assertNotIn("--new-window", calls)

    def test_reject_corrupt_import(self):
        self.archive.write_bytes(b"broken")
        self.assertNotEqual(self.invoke("setup").returncode, 0)
        self.assertFalse(self.calls.exists())

    def test_no_use_before_setup(self):
        self.assertNotEqual(self.invoke("minimal").returncode, 0)
        self.assertFalse(self.calls.exists())

    def test_unsupported_arch(self):
        self.env["PROCESSOR_ARCHITECTURE"] = "x86"
        self.assertNotEqual(self.invoke("setup").returncode, 0)
        self.assertFalse(self.calls.exists())

    @unittest.skipUnless(os.getenv("KERNELLAB_TEST_BASE"), "supply the verified Ubuntu Base archive")
    def test_import_reentry_and_module_path(self):
        shutil.copyfile(os.environ["KERNELLAB_TEST_BASE"], self.archive)
        for _ in range(2):
            result = self.invoke("setup")
            self.assertEqual(result.returncode, 0, result.stderr)
        project = self.home / "module with spaces"
        project.mkdir()
        self.env["RETURN_CODE"] = "7"
        self.assertEqual(self.invoke("reload", "debug", str(project)).returncode, 7)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertEqual(sum("--import" in c for c in calls), 1)
        self.assertEqual(calls[-1][-3:], ["reload", "debug", "/mnt/c/module with spaces"])
        self.assertIn("student", calls[-1])
