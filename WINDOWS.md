# Windows validation guide

For the full workflow use the [x86_64 walkthrough](Windows_x86_setup.md)
or the [Snapdragon walkthrough](Windows_ARM64_setup.md).

Windows x86_64 is ready for a first Windows test. Windows ARM64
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

## Workspace management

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

PowerShell 7 tests on macOS exercised setup, checksum rejection, paths
with spaces and error propagation using a simulated wsl.exe. On Linux,
the pinned amd64 Ubuntu Base filesystem was provisioned in a temporary
rootless container. The student account built Linux 7.4 minimal and
passed the Rust module smoke test using QEMU TCG. Actual WSL2 import,
Windows filesystem access, serial interaction and Day 0 are pending
validation on Windows x86_64. Neither test covered Snapdragon.
