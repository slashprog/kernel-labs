"""Day 0 runner in Ubuntu. Progress goes to stderr, the final report to stdout."""
import datetime
import json
import platform
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

LAB = Path.home() / "KernelLab"
SCRIPTS = LAB / "scripts"
HERE = SCRIPTS / "day0"
report = dict(started_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
              architecture=platform.machine(), profiles={}, first_failed_step=None)
step = "workspace"


def progress(message):
    global step
    step = message
    print(f"[Day 0] {step}", file=sys.stderr, flush=True)


def require(condition, message, failed_step=None):
    if not condition:
        if failed_step:
            progress(failed_step)
        raise RuntimeError(message)


def run(*args, cwd=SCRIPTS):
    subprocess.run(args, cwd=cwd, check=True, stdout=sys.stderr)


def prepare(profile, work):
    tree = LAB / "build" / profile
    progress(f"{profile}/kernel-build")
    run("bash", "build.sh", profile)
    progress(f"{profile}/rustavailable")
    run("make", "-C", tree, "LLVM=1", "rustavailable")
    for path in ("include/generated/autoconf.h", "Module.symvers", "rust/libkernel.rmeta"):
        require((tree / path).stat().st_size, f"empty {path}")
    progress(f"{profile}/editor")
    if not (LAB / ".prebuilt").exists():
        run("make", "-C", tree, "LLVM=1", "rust-analyzer")
    run("vim", "-Nu", "NONE", "-i", "NONE", "-n", "-es", "-R", "rust-project.json",
        "-S", HERE / "check.vim", cwd=tree)
    progress(f"{profile}/rust-analyzer")
    # Load Kbuild's crate graph without depending on a matching proc-macro server.
    run("timeout", "120", "/usr/lib/rust-1.97/bin/rust-analyzer", "-q",
        "analysis-stats", ".", "--no-sysroot", "--no-test", "--disable-proc-macros",
        "--disable-build-scripts", "--skip-lowering", "--skip-inference",
        "--skip-const-eval", "--skip-mir-stats", "--skip-data-layout", cwd=tree)
    progress(f"{profile}/rustdoc")
    if not (LAB / ".prebuilt").exists():
        run("make", "-C", tree, "LLVM=1", "-j6", "rustdoc")
    index = tree / "Documentation/output/rust/rustdoc/kernel/index.html"
    pages = subprocess.check_output(["w3m", "-dump", index])
    require(b"Crate kernel" in pages, "Cannot read the kernel crate documentation")
    progress(f"{profile}/external-build")
    for name in ("Kbuild", "hello_lab.rs"):
        shutil.copy(SCRIPTS / "examples/hello_lab" / name, work)
    if profile == "debug":
        shutil.copy(HERE / "rust_telemetry.rs", work)
        with (work / "Kbuild").open("ab") as kbuild:
            kbuild.write((HERE / "Kbuild").read_bytes())
        run("gcc", "-O2", "-static", "-Wall", "-Werror", HERE / "stress.c", "-o", work / "stress")
    run("make", "-C", tree, "LLVM=1", f"M={work}", "modules")


def boot(profile, number, work, result):
    prefix = f"{profile}/boot-{number}"
    progress(prefix + "/launch")
    stress = profile == "debug" and number == 2
    args = ["bash", "smoke.sh", profile, "day0", work, "stress" if stress else "cold"]
    launch = None
    complete = powered_down = False
    with subprocess.Popen(args, cwd=SCRIPTS, stdout=subprocess.PIPE, text=True,
                          errors="replace") as proc:
        for raw in proc.stdout:
            line = raw.strip()
            if not line:
                continue
            print(line, file=sys.stderr, flush=True)
            if line.startswith("KernelLab accelerator: "):
                result["acceleration"] = line.split()[-1]
            elif line == "DAY0 LAUNCH":
                launch = time.monotonic()
                progress(prefix + "/kernel-init")
            elif line.startswith("Linux (none) "):
                result["release"] = line.split()[2]
            elif line.startswith("DAY0 STEP "):
                progress(prefix + "/" + line.split()[-1])
            elif line == "DAY0 READY" and launch is not None:
                result["cold_boot_seconds"] = round(time.monotonic() - launch, 3)
            elif line.startswith("DAY0 STRESS "):
                ns, count = map(int, line.split()[2:])
                result.update(stress_seconds=ns / 1e9, records=count)
            elif line == "DAY0 COMPLETE":
                complete = True
                progress(prefix + "/shutdown")
            elif "reboot: Power down" in line:
                powered_down = True
        require(proc.wait() == 0 and complete and powered_down,
                "guest failed or timed out, see serial log")
    require(result.get("release") == "7.4.0-" + profile, "wrong release", prefix + "/kernel-init")
    require(result.get("acceleration") in ("tcg", "kvm") and
            result.get("cold_boot_seconds", 0) > 0, "missing boot measurement", prefix + "/launch")
    if stress:
        require(result.get("stress_seconds", 0) >= 60 and result["records"] > 64,
                "incomplete telemetry run", prefix + "/stress")


def main():
    try:
        require(platform.machine() in ("aarch64", "x86_64"), "expected ARM64 or x86_64 Linux")
        progress("provision")
        run("bash", "provision.sh")
        if (LAB / ".prebuilt").exists():
            report["offline_revision"] = (LAB / ".prebuilt").read_text().strip()
        report["toolchain"] = {
            name: subprocess.check_output([name, "--version"], text=True).splitlines()[0]
            for name in ("rustc", "bindgen", "clang", "qemu-system-" + platform.machine())
        }
        for profile in ("standard", "debug"):
            boots = report["profiles"][profile] = []
            with tempfile.TemporaryDirectory() as tmp:
                prepare(profile, Path(tmp))
                for number in (1, 2):
                    boots.append({})
                    boot(profile, number, tmp, boots[-1])
        report["status"] = "pass"
    except (Exception, KeyboardInterrupt) as exc:
        report.update(status="fail", first_failed_step=step, error=str(exc))
    print(json.dumps(report, indent=2))
    return int(report["status"] != "pass")


if __name__ == "__main__":
    sys.exit(main())
