"""KernelLab tasks executed by VS Code's remote extension host in Ubuntu."""
import json
import os
import platform
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

LAB = Path.home() / "KernelLab"
LABS = LAB / "labs"
EDITOR = LAB / ".editor"
ANALYZER = "/usr/lib/rust-1.97/bin/rust-analyzer"
PROFILES = ("minimal", "standard", "debug")


def create(name):
    if not re.fullmatch(r"[a-z][a-z0-9_]{0,39}", name):
        sys.exit("Use a lowercase module name starting with a letter (up to 40 characters).")
    dest = LABS / name
    dest.mkdir()  # never overwrite an existing participant project
    sample = EDITOR / "examples/hello_lab"
    for filename in ("Kbuild", "hello_lab.rs"):
        text = (sample / filename).read_text().replace("hello_lab", name)
        (dest / filename.replace("hello_lab", name)).write_text(text)
    print("Created", dest / (name + ".rs"))


def write_json(path, value):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as f:
        json.dump(value, f, indent=2)
    os.replace(f.name, path)


def index(profile):
    tree = LAB / "build" / profile
    source = tree / "rust-project.json"
    if not source.exists():
        subprocess.run(["make", "-C", tree, "LLVM=1", "rust-analyzer"], check=True)
    graph = json.loads(source.read_text())
    # Reuse the target's Kbuild flags and dependency IDs, leaving its graph intact.
    sample = next(c for c in graph["crates"] if c.get("display_name") == "rust_minimal")
    for project in sorted(LABS.iterdir()):
        root = project / (project.name + ".rs")
        if project.is_dir() and root.is_file() and not project.is_symlink() and not root.is_symlink():
            graph["crates"].append(dict(sample, root_module=str(root), display_name=project.name))
    write_json(EDITOR / profile / "rust-project.json", graph)


def workspace(profile):
    def task(label, action, *args):
        return {"label": "KernelLab: " + label, "type": "process", "command": "python3",
                "args": [str(EDITOR / "vscode/editor.py"), action, profile, *args],
                "options": {"cwd": str(LABS)}, "problemMatcher": [],
                "presentation": {"panel": "dedicated", "focus": action == "boot",
                                 "reveal": "always", "clear": True}}
    tasks = [
        task("Build current module", "build", "${fileDirname}"),
        task("Boot " + profile, "boot"),
        task("Build and reload", "reload", "${fileDirname}"),
        task("New module", "new", "${input:module}"),
        task("Refresh Rust project", "index"),
        task("Clean current module", "clean", "${fileDirname}"),
        task("Smoke test", "smoke"),
        task("Last smoke log", "log"),
        task("Day 0", "day0"),
    ]
    if profile != "minimal":
        tasks.append(task("Rust API docs", "docs"))
    tasks[0]["group"] = {"kind": "build", "isDefault": True}
    return {
        "folders": [{"name": "Labs", "path": str(LABS)},
                    {"name": "Linux 7.4", "path": str(LAB / "src-7.4")}],
        "extensions": {"recommendations": ["rust-lang.rust-analyzer"]},
        "settings": {
            "rust-analyzer.server.path": ANALYZER,
            "rust-analyzer.linkedProjects": [str(EDITOR / profile / "rust-project.json")],
            "rust-analyzer.procMacro.enable": False,
            "rust-analyzer.cargo.buildScripts.enable": False,
            "rust-analyzer.checkOnSave": False,
            "files.watcherExclude": {str(LAB / "src-7.4") + "/**": True},
        },
        "tasks": {"version": "2.0.0", "tasks": tasks,
                  "inputs": [{"id": "module", "type": "promptString",
                              "description": "New Rust module name, e.g. my_sensor"}]},
    }


def module_task(action, profile, directory):
    project = Path(directory).resolve()
    if project.parent != LABS.resolve() or not (project / "Kbuild").is_file():
        sys.exit("Select a saved source file directly inside Labs/<project> with a Kbuild.")
    out = EDITOR / profile / "modules" / project.name
    out.mkdir(parents=True, exist_ok=True)
    if action == "clean":
        for module in out.glob("*.ko"):
            module.unlink()
        if not any(out.iterdir()):
            out.rmdir()
        return
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp) / "src"
        shutil.copytree(project, work, symlinks=True,
                        ignore=shutil.ignore_patterns(".git", "target", "*.ko", "*.o",
                                                       "*.cmd", "Module.symvers", "modules.order"))
        subprocess.run(["make", "-C", LAB / "build" / profile, "LLVM=1",
                        f"M={work}", "modules"], check=True)
        modules = list(work.glob("*.ko"))
        if len(modules) != 1:
            sys.exit("Expected one top-level .ko in this project")
        module = modules[0]
        shutil.copyfile(module, out / module.name)
        print("Built", out / module.name, flush=True)
        if action == "reload":
            subprocess.run([sys.executable, EDITOR / "reload.py", profile, work, module.name],
                           check=True)


def main(action, profile, arg=None):
    if profile not in PROFILES or os.geteuid() == 0:
        sys.exit("Use a KernelLab profile as the non-root development user.")
    wsl = "WSL_DISTRO_NAME" in os.environ
    if wsl:
        import pwd
        if (os.environ["WSL_DISTRO_NAME"] != "KernelLab74"
                or pwd.getpwuid(os.geteuid()).pw_name != "student"
                or LAB.resolve() != Path("/home/student/KernelLab")
                or LAB.owner() != "student"):
            sys.exit("Open KernelLab74 as student.")
        os.environ["KERNELLAB_WSL"] = "1"
    tree = LAB / "build" / profile
    image = {"x86_64": "arch/x86/boot/bzImage", "aarch64": "arch/arm64/boot/Image"}.get(platform.machine())
    command = r".\lab.ps1" if wsl else "./lab.sh"
    if not image or not all((tree / p).is_file() and (tree / p).stat().st_size
                            for p in (image, "Module.symvers", "samples/rust/rust_minimal.ko")):
        sys.exit(f"Prepare the profile on the host with {command} {profile}")
    if action == "prepare":
        if not os.access(ANALYZER, os.X_OK):
            sys.exit("Missing KernelLab rust-analyzer. Restore the pinned Ubuntu toolchain.")
        LABS.mkdir(exist_ok=True)
        (EDITOR / profile).mkdir(exist_ok=True)
        if not (LABS / "hello_lab").exists():
            create("hello_lab")
        index(profile)
        path = EDITOR / f"KernelLab-{profile}.code-workspace"
        if not path.exists():
            write_json(path, workspace(profile))
    elif action in ("new", "index"):
        if action == "new":
            try:
                create(arg)
            except FileExistsError:
                sys.exit("Module already exists. Open the existing project or choose a new name.")
        index(profile)
    elif action in ("build", "reload", "clean"):
        module_task(action, profile, arg)
    elif action in ("boot", "smoke"):
        subprocess.run(["bash", EDITOR / "smoke.sh", profile,
                        "shell" if action == "boot" else "test"], check=True)
    elif action == "docs":
        subprocess.run(["w3m", tree / "Documentation/output/rust/rustdoc/kernel/index.html"], check=True)
    elif action == "log":
        print((tree / "serial.log").read_text())
    elif action == "day0":
        if not (LAB / "scripts/day0/check.py").is_file():
            sys.exit(f"Run {command} day0 on the host first.")
        reports = LAB / "reports"
        reports.mkdir(exist_ok=True)
        command = ["python3", str(LAB / "scripts/day0/check.py")]
        if (LAB / ".prebuilt").exists():
            command = ["sudo", "unshare", "--net", "--", "sudo", "-Hu", os.environ["USER"], *command]
        with tempfile.NamedTemporaryFile(dir=reports, prefix="day0-", suffix=".json",
                                         delete=False) as report:
            print("Ubuntu report:", report.name, flush=True)
            result = subprocess.run(command, cwd=LAB / "scripts", stdout=report)
        print(Path(report.name).read_text())
        result.check_returncode()
    else:
        sys.exit("Unknown KernelLab task")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
