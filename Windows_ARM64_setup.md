# KernelLab on Windows ARM64 — Snapdragon setup and testing

**Experimental and untested on Snapdragon.** This walkthrough describes
expected results for Windows 11 on ARM64. The Ubuntu import, kernel
builds, QEMU boots and live reload have not been validated on this
hardware. See [Windows validation status](WINDOWS.md#validation-so-far)
for the scope of earlier tests.

The [optional WSL editor](VSCODE_SETUP.md#windows-arm64) is also
experimental and untested. Verify native ARM64 tools before a pilot.

Use a regular, native ARM64 PowerShell session unless a step explicitly calls for
administrator access. **Run insmod and rmmod only at the QEMU prompt.**
WSL2 is the build workspace and shares its kernel across distributions.

Run each step separately. Stop on unexpected errors. Close interactive
guests before Day 0 or a full build. See the [common test checklist](README.md#test-checklist)
for pass criteria and what to save if a check fails.

## 1. Clone the repository and check prerequisites

Install Git for Windows and sign in with an account that can access the
private repository. Use a local Windows checkout, separate from any
dual-boot Linux checkout.

```powershell
Set-Location $HOME
git clone https://github.com/slashprog/kernel-labs.git
Set-Location .\kernel-labs
git rev-parse --short HEAD
$nativeArch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
$nativeArch
Get-PSDrive -PSProvider FileSystem
$env:LOCALAPPDATA
wsl.exe --version
```

For an existing clone, use `Set-Location "$HOME\kernel-labs"` and
`git pull --ff-only` on `main` instead of cloning again. The architecture check
mirrors the launcher. **Proceed only if it prints `ARM64`.** If it
reports another architecture, reopen the checkout in native ARM64
PowerShell and check again before importing Ubuntu.

Enable hardware virtualization and allow at least 40 GB free on the drive
containing `LOCALAPPDATA`.
The first build needs internet access to GitHub, Ubuntu and kernel.org.
Use current WSL2. The launcher relies on Windows drive mounts and
`wsl.exe --cd` to reach your checkout and temporary project.

If WSL is absent, run only this step in **administrator PowerShell**.

```powershell
wsl.exe --install --no-distribution
```

Restart Windows if requested. Return to regular PowerShell. If WSL is
already installed, skip installation. See Microsoft's
[WSL command reference](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)
for installation and version checks.

## 2. Create the Ubuntu 26.04 workspace

```powershell
Set-Location "$HOME\kernel-labs"
wsl.exe --version
wsl.exe --list --verbose
```

If an unrelated distribution already uses `KernelLab74`, stop here.
Reserve this name and `$env:LOCALAPPDATA\KernelLab74` for the lab.
Setup checks the pinned Ubuntu Base 26.04.1 archive digest, imports
Ubuntu into WSL2 and installs the toolchain. Allow setup to finish
successfully before running the checks below.
Expect an experimental ARM64 warning on each launcher invocation.

```powershell
.\lab.ps1 setup
```

Check the WSL version, Ubuntu architecture and toolchain.

```powershell
wsl.exe --list --verbose
wsl.exe -d KernelLab74 -u student --exec uname -m
wsl.exe -d KernelLab74 -u student --exec dpkg --print-architecture
wsl.exe -d KernelLab74 -u student --exec rustc --version
wsl.exe -d KernelLab74 -u student --exec qemu-system-aarch64 --version
```

Confirm `KernelLab74` shows version **2**, `uname` prints `aarch64`,
dpkg prints `arm64` and both tools print their versions.

If PowerShell blocks the script, follow your organization's approved
script execution process. If package installation fails after import,
correct the reported problem and rerun `.\lab.ps1 setup`. For an incomplete
import, see [workspace recovery](WINDOWS.md#workspace-management).

## 3. Boot minimal and test the Rust sample

```powershell
.\lab.ps1 minimal
$LASTEXITCODE
```

Wait for QEMU to power off. Expect `7.4.0-minimal`, `Duplicate load rejected`,
`KERNELLAB PASS` and exit code `0`. The test deliberately tries a second
load before unloading the module. Software emulation (`tcg`) is expected
when WSL lacks usable KVM access. It can take longer than `kvm`.
Record the actual accelerator shown in the serial output. The launcher
uses QEMU's ARM64 `virt` machine with two virtual CPUs and 1 GiB RAM.

## 4. Run Day 0 and all three profiles

```powershell
.\lab.ps1 day0
$LASTEXITCODE
```

Check for exit code `0`. The launcher prints the JSON and log paths
using WSL notation. Copy just the JSON filename from this run, including
`.json`. If no report was created, troubleshoot setup and the launcher
first. Do not substitute a report from an earlier run.

```powershell
$name = Read-Host 'Day 0 JSON filename'
$report = Get-Item -LiteralPath (Join-Path .\reports $name) -ErrorAction Stop
$result = Get-Content -Raw -LiteralPath $report.FullName | ConvertFrom-Json
$result | Format-List status, architecture, first_failed_step
$result.profiles.standard
$result.profiles.debug
```

Confirm that the file matches the path printed by this run. Expect
`pass`, `aarch64` and an empty `first_failed_step`. Look for two cold boots
per profile. Record `acceleration` for each boot. The second debug boot
must show `stress_seconds` of at least 60 and `records` above 64.
If Day 0 fails, keep its JSON and matching `.log` from `reports` along with the first
error and WSL version output. Resolve the failure before continuing.

```powershell
.\lab.ps1 all
$LASTEXITCODE
```

Expect three `KERNELLAB PASS` lines for standard, debug and minimal,
followed by exit code `0`.

## 5. Load a module and reload a Windows edit

**PowerShell window 1** — start an interactive debug guest with the
sample module. The same command accepts `minimal` or `standard`.

```powershell
Set-Location "$HOME\kernel-labs"
.\lab.ps1 shell debug examples\hello_lab
```

**QEMU in window 1** — wait for `qemu-7.4.0-debug #` before running
these Linux commands. Leave the guest running.

```sh
uname -m
uname -r
grep -c '^processor' /proc/cpuinfo
insmod /modules/hello_lab.ko
lsmod
echo alive > /tmp/session
```

Expect `aarch64`, `7.4.0-debug`, a count of `2` and a loaded `hello_lab`.

**PowerShell window 2** — make a temporary copy on Windows to keep
the tracked example unchanged. Keep this window open for the next test.

```powershell
Set-Location "$HOME\kernel-labs"
$project = Join-Path $env:TEMP ("KernelLab-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $project | Out-Null
Copy-Item .\examples\hello_lab\Kbuild, .\examples\hello_lab\hello_lab.rs -Destination $project
$source = Join-Path $project 'hello_lab.rs'
$text = [IO.File]::ReadAllText($source)
[IO.File]::WriteAllText($source, $text.Replace('Hello from KernelLab!', 'Hello from Windows!'))
.\lab.ps1 reload debug $project
$LASTEXITCODE
```

Expect `Loaded hello_lab.ko on 7.4.0-debug` and exit code `0`.
For further edits, open the copy with `notepad.exe $source`, save
and repeat the reload command.

**QEMU in window 1**

```sh
cat /tmp/session
dmesg | grep 'Hello from Windows!'
lsmod
```

Expect `alive`, the new greeting and a loaded `hello_lab`. The marker
shows that the original guest survived the reload.

## 6. Check failure recovery and unload

**PowerShell window 2** — introduce a deliberate compiler error in the
temporary copy. Expect a compiler diagnostic and a nonzero exit code.

```powershell
$good = [IO.File]::ReadAllText($source)
try {
    [IO.File]::AppendAllText($source, [Environment]::NewLine + 'compile_error!("intentional test");')
    .\lab.ps1 reload debug $project
    $LASTEXITCODE
} finally {
    [IO.File]::WriteAllText($source, $good)
}
```

**QEMU in window 1** — the previous module should still be listed.
Unload it, check for the farewell and power off.

```sh
lsmod
rmmod hello_lab
dmesg | grep 'Goodbye from KernelLab!'
lsmod
exit
```

**PowerShell window 2** — after window 1 returns to PowerShell,
confirm that reload fails when no guest is running.

```powershell
.\lab.ps1 reload debug $project
$LASTEXITCODE
```

Expect a message asking you to start the debug shell and a nonzero
exit code. The temporary project remains at `$project` for inspection.

## 7. Stop and resume the workspace

After all builds and guests have exited, close other sessions in
`KernelLab74` and stop only the course distro.

```powershell
wsl.exe --terminate KernelLab74
wsl.exe --list --verbose
```

Expect `KernelLab74` to show `Stopped`. The build trees remain under
`/home/student/KernelLab` in WSL. To resume later, run the following
from regular PowerShell and type `exit` at the QEMU prompt when done.

```powershell
Set-Location "$HOME\kernel-labs"
.\lab.ps1 shell debug examples\hello_lab
```
