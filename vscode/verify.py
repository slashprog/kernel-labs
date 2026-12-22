"""Run in Lima or KernelLab74 after preparing the workspace, with no guest open."""
import json
import os
from pathlib import Path
import select
import signal
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

LAB = Path.home() / "KernelLab"
EDITOR = LAB / ".editor"


def checked_tasks(workspace, profile):
    # A participant may have customized this workspace. Validate the entire
    # invocation before creating anything or running a clean task.
    config = json.loads(workspace.read_text())
    settings = config["settings"]
    if (settings.get("rust-analyzer.server.path") != "/usr/lib/rust-1.97/bin/rust-analyzer"
            or settings.get("rust-analyzer.linkedProjects") != [str(EDITOR / profile / "rust-project.json")]):
        raise RuntimeError("Expected the generated KernelLab analyzer settings")
    tasks = config["tasks"]["tasks"]
    checked = {}
    for action in ("new", "build", "boot", "reload", "clean", "index"):
        args = [str(EDITOR / "vscode/editor.py"), action, profile]
        if action == "new":
            args.append("${input:module}")
        elif action in ("build", "reload", "clean"):
            args.append("${fileDirname}")
        matches = [t for t in tasks if t.get("type") == "process"
                   and t.get("command") == "python3" and t.get("args") == args
                   and t.get("options", {}).get("cwd") == str(LAB / "labs")]
        if len(matches) != 1:
            raise RuntimeError("Expected one generated KernelLab task", action)
        checked[action] = matches[0]
    return checked


def verify(profile):
    name = "klcheck_" + uuid.uuid4().hex[:12]
    project = LAB / "labs" / name
    workspace = EDITOR / f"KernelLab-{profile}.code-workspace"
    tasks = checked_tasks(workspace, profile)

    def task(action, expect_failure=False, env=None):
        entry = tasks[action]
        values = {"${input:module}": name, "${fileDirname}": str(project)}
        cmd = [entry["command"], *(values.get(a, a) for a in entry["args"])]
        cwd = entry["options"]["cwd"]
        if action == "boot":
            return subprocess.Popen(cmd, cwd=cwd, env=env, stdin=subprocess.PIPE, start_new_session=True,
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
        probe = (EDITOR / "vscode/navigation.py" if __file__ == "<stdin>"
                 else Path(__file__).with_name("navigation.py"))
        subprocess.run(["python3", probe, workspace, source], timeout=120, check=True)
        task("build")
        other = "standard" if profile == "debug" else "debug"
        output_dir = EDITOR / profile / "modules" / name
        mismatch = subprocess.run(["python3", EDITOR / "reload.py", other, output_dir, ""],
                                  capture_output=True, timeout=15)
        if not mismatch.returncode or b"does not match" not in mismatch.stderr:
            raise RuntimeError("Wrong-profile module not rejected")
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
            if b"survived" not in output or b"\n" + name.encode() + b" " not in output:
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
        saved = source.read_bytes()
        # Simulate abrupt loss of only this test's disposable process group.
        with tempfile.TemporaryDirectory() as tmp:
            guest = task("boot", env=dict(os.environ, TMPDIR=tmp))
            try:
                until(f"qemu-7.4.0-{profile} #".encode())
            finally:
                if guest.poll() is None:
                    os.killpg(guest.pid, signal.SIGKILL)
                guest.wait(timeout=20)
        guest = task("boot")
        try:
            until(f"qemu-7.4.0-{profile} #".encode())
            task("reload")
            until(b"Updated greeting!")
            send("rmmod " + name)
            until(b"Goodbye from KernelLab!")
        finally:
            if guest.poll() is None:
                send("exit")
                guest.wait(timeout=20)
        task("clean")
        if guest.returncode or source.read_bytes() != saved:
            raise RuntimeError("Restart or source persistence failed")
        print(profile, "PASS", flush=True)
    finally:
        shutil.rmtree(project)
        task("index")


if __name__ == "__main__":
    if sys.argv[1:]:
        verify(sys.argv[1])
    else:
        for profile in ("minimal", "standard", "debug"):
            subprocess.run(["python3", EDITOR / "vscode/editor.py", "prepare", profile], check=True)
            verify(profile)
