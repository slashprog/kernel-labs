# KernelLab quick start

You'll need Git, access to this repository, internet and 40 GB of free space.
Choose your platform below. If you already cloned the repository, open
its folder and skip the first two commands.

## Windows

Use PowerShell with [WSL2 installed](WINDOWS.md#prepare-windows).

```powershell
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
.\lab.ps1 setup
.\lab.ps1 day0
```

## Linux or macOS

Use a terminal with [rootless Podman](LINUX.md#first-run) on Linux
or [Lima](macOS_ARM64_setup.md#1-check-the-mac-and-lima) on Apple Silicon.

```bash
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
./lab.sh day0
```

## Am I ready?

The first run builds two kernels and can take a while. **You're ready
when the final report shows `"status": "pass"`.** Send the JSON file
from `reports/` to your instructor.

If a step fails, save the first error and check your [platform guide](README.md#choose-your-setup-guide).

Optional after Day 0: [open VS Code](VSCODE_SETUP.md) with
`.\vscode.ps1` on Windows x64 or `./vscode.sh` on Apple Silicon.
