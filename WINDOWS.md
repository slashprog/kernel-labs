# Windows validation guide

For the full workflow use the [x86_64 walkthrough](Windows_x86_setup.md)
or the [Snapdragon walkthrough](Windows_ARM64_setup.md).

Windows x86_64 passed Day 0 and live reload under QEMU TCG. Windows ARM64
(Snapdragon) is experimental and untested. The Windows launcher uses a
dedicated WSL2 import of Ubuntu Base 26.04.1. There is no dependency on
Docker Desktop, Hyper-V nested virtualization or a Windows Rust toolchain.

## Prepare Windows

Use 64-bit Windows 11 with virtualization enabled, current WSL2,
Git for Windows and PowerShell. Reserve at least 40 GB on the Windows
volume containing your local application data. A source build needs
internet access to GitHub, Ubuntu and kernel.org. The Apple Silicon
offline assets cannot be used here.

In PowerShell, check `wsl.exe --version`. If WSL is absent, use an
administrator PowerShell window for the following step and restart
Windows if requested.

```powershell
wsl.exe --install --no-distribution
```

The [Microsoft WSL command reference](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)
covers enabling WSL and importing a distribution. Run the remaining
commands from a regular PowerShell window. Use a local Windows directory
rather than a network drive or a Linux filesystem from a dual-boot install.

```powershell
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
wsl.exe --list --verbose
```

Check that `KernelLab74` is available or already belongs to this lab.
Stop if the name belongs to another distribution.

```powershell
.\lab.ps1 setup
wsl.exe --list --verbose
```

If your organization restricts script execution, use its approved
PowerShell signing or execution process. The launcher checks the downloaded
archive against the digest pinned in lab.ps1. See the
[Ubuntu Base release hashes](https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release/SHA256SUMS)
for the published values. Setup imports the archive as
`KernelLab74` under `%LOCALAPPDATA%\KernelLab74`. It provisions packages
as root, then runs normal builds and QEMU under the Linux account
`student`. Other registered distributions are left alone. Verify that
the list shows **version 2** for KernelLab74.

## First test after switching from Linux

```powershell
.\lab.ps1 minimal
.\lab.ps1 day0
.\lab.ps1 all
```

Look for `KERNELLAB PASS`, a passing JSON file under `reports`, then
three more smoke-test passes. Day 0 records the mode actually used.
TCG is expected if WSL does not expose a usable /dev/kvm. On x64,
verify the report says x86_64. On Snapdragon, expect aarch64.
If something fails, retain the first error, the report and the
output of `wsl.exe --version` and `wsl.exe --list --verbose`.

### Interactive test

From the checkout in terminal 1, run

```powershell
.\lab.ps1 shell debug examples\hello_lab
```

Wait for the QEMU prompt. In another PowerShell window in the same
checkout, run

```powershell
.\lab.ps1 reload debug examples\hello_lab
```

Edit `examples\hello_lab\hello_lab.rs` on Windows, save and repeat the
reload. In **QEMU only**, use `lsmod`, `dmesg | tail`, `rmmod hello_lab`
and `exit`. The launcher converts Windows project paths and copies
the project to a temporary Linux build directory. It keeps the compiler,
kernel source and profile builds inside WSL's Linux filesystem.

## Optional VS Code development

After Day 0 follow [the Windows editor guide](VSCODE_SETUP.md#windows-x86_64).
First launch may stop KernelLab74 when switching its default account from
root to student. Finish builds and close sessions first. Existing CLI
commands select their own accounts. Windows ARM64 remains experimental
and untested.

## Workspace management

If APT reports that an InRelease file is `not valid yet`, check Windows
and WSL against a trusted UTC source. Both clocks can agree and still
be wrong. In PowerShell run

```powershell
[DateTime]::UtcNow.ToString('u')
wsl.exe -d KernelLab74 --exec date -u
```

Use **Settings → Time & language → Date & time → Sync now** if Windows
is behind. Allow time for WSL to catch up, check again, then rerun
`.\lab.ps1 setup`. Keep APT date and signature checks enabled.
If only WSL is behind, save work before stopping the course distro.
Avoid shutting down other distributions.

```powershell
wsl.exe -d KernelLab74 -u student --cd /home/student
```

Check `~/KernelLab` there. Type `exit` to return to Windows. Once all
builds and guest sessions have finished, you can stop just this distro
with `wsl.exe --terminate KernelLab74`. The next launcher command starts
it again. Never unregister a distro containing work you want to keep.

Retry `.\lab.ps1 setup` for a failed package installation. If an import
failed before the marker was written, check the registered distributions
and installation directory first. The launcher deliberately refuses to
overwrite an existing directory or reuse an unrelated registration.

## Validation so far

### Windows x86_64 hardware run on 2026-12-22

Tested revision `4fbc9f3` on Windows 11 build 26200.8457, Intel Core
i7-8750H (12 logical processors), 32 GB RAM and 191 GiB free on C:.
PowerShell 7.6.11 launched WSL 3.0.5.0 (kernel 6.18.58.1-1).
Ubuntu 26.04.1 amd64 used Rust 1.93.1, Clang 21.1.8, bindgen 0.72.1
and QEMU 10.2.1. The Windows hypervisor was active. WSL had no
`/dev/kvm`, so all guest tests used TCG.

The dedicated WSL2 import already existed with the expected path and
archive marker. Fresh import was covered by simulation only. APT
rejected the updates index while both clocks lagged UTC by 5½ hours.
Initial installation used the signed Ubuntu snapshot at
`20261221T200000Z` for resolute-updates only. After clock sync, normal
setup passed twice with the original repositories and unchanged pins.
Unreachable E: entries were omitted from the test process PATH to
silence WSL path translation warnings.

Day 0 run `day0-20261222T053922Z.xIGWRY` returned 0 with status
`pass`, architecture `x86_64` and no failed step.

| Release | Cold boot 1 | Cold boot 2 | Stress on boot 2 |
| --- | ---: | ---: | --- |
| 7.4.0-standard | 2.046 s | 2.012 s | Not scheduled |
| 7.4.0-debug | 3.190 s | 3.158 s | 979,043 records in 60.007 s |

Minimal passed independently. The full smoke run passed standard,
debug and minimal in order. All three interactive shells reported two
CPUs and loaded and unloaded `hello_lab`. Debug accepted a Windows edit
from a path with spaces and retained the session marker. A deliberate
Rust error returned 2 and left the module loaded. Reload after shutdown
returned 1. The message names `./lab.sh`. Use `.\lab.ps1 shell debug`
from PowerShell.

After stopping and restarting only KernelLab74, SHA-256 checks matched
for all three kernel images and the restored Windows source. Reload
succeeded in a fresh debug guest. All 13 regression tests passed under
WSL with temporary Linux PowerShell 7.6.11 and the cached Base archive.

### Earlier simulations

PowerShell 7 tests on macOS exercised setup, checksum rejection, paths
with spaces and error propagation using a simulated wsl.exe. On Linux,
the pinned amd64 Ubuntu Base filesystem was provisioned in a temporary
rootless container. The student account built Linux 7.4 minimal and
passed the Rust module smoke test using QEMU TCG. Neither test covered Snapdragon.
