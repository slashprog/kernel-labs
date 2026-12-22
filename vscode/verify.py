"""Run after preparing the workspace. Execute in Lima, with no guest open."""
import json
import os
from pathlib import Path
import select
import shutil
import subprocess
import time
import uuid

LAB = Path.home() / "KernelLab"
EDITOR = LAB / ".editor"


def verify(profile):
    name = "klcheck_" + uuid.uuid4().hex[:12]
    project = LAB / "labs" / name
    workspace = EDITOR / f"KernelLab-{profile}.code-workspace"
    tasks = json.loads(workspace.read_text())["tasks"]["tasks"]

    def task(action, expect_failure=False):
        entry = next(t for t in tasks if t["args"][1] == action)
        values = {"${input:module}": name, "${fileDirname}": str(project)}
        cmd = [entry["command"], *(values.get(a, a) for a in entry["args"])]
        cwd = entry["options"]["cwd"]
        if action == "boot":
            return subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.PIPE,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        result = subprocess.run(cmd, cwd=cwd, capture_output=True, timeout=180)
        if bool(result.returncode) != expect_failure:
            raise RuntimeError(action, result.stderr[-1200:])
        return result

    def until(marker):
        output = b""
        deadline = time.monotonic() + 90
        while marker not in output:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([guest.stdout], [], [], remaining)[0]:
                raise TimeoutError(marker, output[-500:])
            chunk = os.read(guest.stdout.fileno(), 4096)
            if not chunk:
                raise RuntimeError(marker, output[-500:])
            output += chunk
        return output

    def send(command):
        guest.stdin.write((command + "\n").encode())
        guest.stdin.flush()

    task("new")
    source = project / (name + ".rs")
    try:
        task("new", True)
        task("build")
        guest = task("boot")
        try:
            until(f"qemu-7.4.0-{profile} #".encode())
            send("echo survived >/tmp/session")
            task("reload")
            until(b"Hello from KernelLab!")
            source.write_text(source.read_text().replace("Hello from KernelLab!", "Updated greeting!"))
            task("reload")
            until(b"Updated greeting!")
            source.write_text(source.read_text() + '\ncompile_error!("expected failure");\n')
            if b"expected failure" not in task("reload", True).stderr:
                raise RuntimeError("Expected a Rust compiler diagnostic")
            send("cat /tmp/session; lsmod; rmmod " + name)
            output = until(b"Goodbye from KernelLab!")
            if b"survived" not in output or name.encode() not in output:
                raise RuntimeError("Lost guest state")
        finally:
            if guest.poll() is None:
                send("exit")
                guest.wait(timeout=20)
        if guest.returncode:
            raise RuntimeError("Guest failed to shut down")
        # Restore valid source so the negative test exercises the missing guest.
        source.write_text(source.read_text().split('compile_error!')[0])
        if b"Reload channel unavailable" not in task("reload", True).stderr:
            raise RuntimeError("Expected the guest socket to be unavailable")
        task("clean")
        if not source.is_file():
            raise RuntimeError("Clean removed source")
        print(profile, "PASS", flush=True)
    finally:
        shutil.rmtree(project)
        task("index")


if __name__ == "__main__":
    for profile in ("minimal", "standard", "debug"):
        subprocess.run(["python3", EDITOR / "vscode/editor.py", "prepare", profile], check=True)
        verify(profile)
