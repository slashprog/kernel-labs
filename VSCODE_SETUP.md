# VS Code for KernelLab

Use desktop VS Code to edit a project stored inside KernelLab Ubuntu.
The integrated QEMU terminal is the only place to run
`insmod`, `rmmod` and guest diagnostics. This workflow is optional.
The original [host checkout workflow](README.md#reload-a-module-without-rebooting)
continues to work independently.

## Windows x86_64

Complete [Windows setup](Windows_x86_setup.md) through Day 0. Use current
WSL2 and Windows VS Code with its `code.cmd` CLI. From the checkout in
PowerShell, finish any running build and close lab sessions before the
first editor launch. Choose one workspace at a time.

```powershell
.\vscode.ps1              # debug by default
.\vscode.ps1 debug
.\vscode.ps1 standard
.\lab.ps1 minimal        # once, if minimal has not been built
.\vscode.ps1 minimal
```

The launcher starts the existing KernelLab74 import and checks its
architecture, account and build files. It changes the distro default
from root to student on first use if needed. WSL can stop the distro
during this operation. It installs Microsoft WSL
(`ms-vscode-remote.remote-wsl`) locally if absent. If already disabled,
review **Enable and Reload**. No SSH server or Docker Desktop is needed.

Check **WSL: KernelLab74** at lower left. Review each workspace before
granting trust. Install **rust-lang.rust-analyzer** in **WSL: KernelLab74**
when prompted. In an ordinary remote terminal, check `whoami` returns
`student` and `echo "$WSL_DISTRO_NAME"` returns `KernelLab74`.
Use **Ctrl+Shift+B** to build, **Ctrl+Shift+P** for the command palette
and **Ctrl+S** to save. Continue with [First live edit](#first-live-edit).

## Windows ARM64

**Experimental and untested on Snapdragon.** Follow the
[ARM64 walkthrough](Windows_ARM64_setup.md), then use the Windows
commands above. Expect native aarch64 Ubuntu, the arm64 Image and
a Linux ARM64 remote extension. No hardware result is available.

## macOS Apple Silicon

Complete [Mac setup](macOS_ARM64_setup.md) including `./lab.sh day0`.
Install Visual Studio Code on the Mac. In a Mac terminal at the root
of the source checkout, run

```bash
./vscode.sh debug
```

The launcher starts the existing Lima VM, checks its configuration,
registers `lima-kernellab74` in `~/.ssh/config` if needed, installs
Microsoft Remote - SSH if missing and opens the remote workspace.
The host entry includes Lima's generated configuration, so restarting
Lima can change its SSH port safely. No separate SSH server or forwarded
QEMU port is required.

On first connection, allow VS Code to install its server in Ubuntu.
Review the workspace before granting trust. Install the recommended
**rust-analyzer** extension in **SSH: lima-kernellab74**. If VS Code
asks for a platform, select Linux. The lower-left connection indicator
should show the Lima alias.

## Explorer and persistence

Both connections expose two roots.

* **Labs** holds participant projects in `~/KernelLab/labs` inside Ubuntu.
  The starter `hello_lab` is created only if absent. Back up or commit
  your changes outside the VM or distro before deleting it. A local
  Git commit alone will not survive unregistering WSL. The Windows
  or Mac checkout is independent of these projects.
* **Linux 7.4** opens `~/KernelLab/src-7.4`. Browse `samples/rust` and
  `rust/kernel`, `rust/bindings`, `rust/helpers`, `rust/macros` and
  `drivers`. Use Labs for experiments. Keep sources, builds and graphs
  on Linux storage, away from `/mnt/c`.

To start a project, run **Tasks: Run Task → KernelLab: New module**,
enter `my_sensor` and open `Labs/my_sensor/my_sensor.rs`. Substitute
that name in the exercise below. Reopening refreshes the profile graph
and preserves existing workspace files. To regenerate task definitions,
close the window and rename the corresponding `KernelLab-*.code-workspace`
under `~/KernelLab/.editor` before relaunching. Restore custom settings
from that backup.

## First live edit

1. Open **Labs → hello_lab → hello_lab.rs**. Try Go to Definition on
   `Module` in `impl kernel::Module` with **F12**. Use **⇧⌘B** on Mac
   or **Ctrl+Shift+B** on Windows to build the saved file.
2. Press **⇧⌘P** or **Ctrl+Shift+P**, choose **Tasks: Run Task**, then **KernelLab: Boot debug**.
   Wait for `qemu-7.4.0-debug #`. Leave this terminal running.
3. Return to the source tab and run **KernelLab: Build and reload**.
   The first invocation inserts the module. Select the Boot terminal
   again and run the following in QEMU.

```sh
echo alive > /tmp/session
lsmod
dmesg | tail
```

4. Change the greeting in `hello_lab.rs`, save with **⌘S** or **Ctrl+S** and repeat
   **Build and reload**. In the Boot terminal, verify the new greeting
   and that the guest retained its marker.

```sh
cat /tmp/session
dmesg | tail
```

5. Optionally add `compile_error!("test");` at file scope and save.
   Reload should fail while `lsmod` still shows `hello_lab`. Undo the
   edit, save and reload again. To finish, use the QEMU terminal.

```sh
rmmod hello_lab
dmesg | tail
exit
```

## Tasks and profiles

Open the desired profile from the Mac with `./vscode.sh standard`,
`./vscode.sh debug` or `./vscode.sh minimal`. Prepare minimal first with
`./lab.sh minimal`. The workspace title and Boot task identify the
profile. Each workspace builds and reloads only for that profile.
Avoid concurrent builds, Day 0 and competing shells for the same tree.

| KernelLab task | Effect |
| --- | --- |
| New module | Enter a lowercase name such as `my_sensor`. Open `Labs/my_sensor/my_sensor.rs` before building. Existing projects are preserved. |
| Build current module | Builds a temporary copy of the active file's project with Kbuild and LLVM. Saves the resulting module in `~/KernelLab/.editor/<profile>/modules/<project>/`. |
| Boot profile | Starts the interactive QEMU terminal. Leave it open for reloads. |
| Build and reload | Builds saved changes and transfers the resulting module to the running guest. |
| Clean current module | Removes cached module binaries for that project and profile. |
| Refresh Rust project | Regenerates the editor crate graph after adding projects manually. Restart the analyzer server if navigation is stale. |
| Smoke test / Last smoke log | Runs the profile's sample test or shows its most recent serial log. For live logs use `dmesg` in the Boot terminal. |
| Rust API docs | Opens local kernel rustdoc in w3m for standard or debug. Focus the terminal and press `q` to quit. |
| Day 0 | Runs the Ubuntu readiness runner for standard and debug. JSON stays in `~/KernelLab/reports`. Use `./lab.sh day0` on Mac or `.\lab.ps1 day0` on Windows for host preflight and paired report and log. |

Use a single top-level `.ko` per project, a `Kbuild` and a root Rust
file named after its directory. Tasks use the directory of the active
editor. Save first. If the module is busy, close open handles and retry.
Reboot a crashed guest using the Boot task. A compile error leaves the
current guest module loaded. An insertion failure can require recovery.
Inspect `lsmod` and `dmesg` before retrying.

## Troubleshooting and offline preparation

* On Windows check `wsl -l -v`, `wsl -d KernelLab74 --exec id -un`
  and **WSL: Show Log**. If the default is unexpected, inspect
  `/etc/wsl.conf`. Never unregister the distro to fix a connection.
  For future file timestamps [compare UTC clocks](WINDOWS.md#workspace-management).
  Prepare VS Code, WSL, its matching VS Code Server, the remote extension
  and all profiles online. Test reopening before class. Windows source
  setup needs network access and has no offline editor bundle.

* If the connection fails, check `limactl list kernellab74` and
  `ssh lima-kernellab74 true` on the Mac. Review conflicting host rules
  and custom Remote SSH configuration paths. To undo registration,
  remove only the launcher-added KernelLab comment, Host and Include
  lines from `~/.ssh/config`.
* The workspace uses Ubuntu's `/usr/lib/rust-1.97/bin/rust-analyzer`
  and a copy of the target crate graph. Procedural macro expansion,
  Cargo build scripts and check-on-save are disabled. Kbuild provides
  authoritative compiler diagnostics. Custom crate dependencies may
  need extra editor configuration.
* The v0.2.0 media predates this launcher. From the **current source
  checkout**, an instructor can target a separately installed offline
  workspace with `KERNELLAB_OFFLINE_DIR="$HOME/KernelLab-offline" ./vscode.sh debug`.
  This selects `lima-kernellab74-offline`. Prepare VS Code, its matching
  server and both extensions while connected, then test reconnection
  before class. Editor binaries are not included on the media. Changing
  VS Code versions may require downloading another server. This offline
  editor path has not been hardware-tested. Use the offline CLI if
  editor downloads are unavailable.

## Instructor verification

On Windows with all kernels prepared and no running guests or builds,
use PowerShell in the checkout.

```powershell
foreach ($p in 'minimal','standard','debug') {
    .\vscode.ps1 $p -Verify
    if ($LASTEXITCODE) { throw "Verification failed for $p" }
}
```

This runs the generated process tasks under student and queries the
configured analyzer directly for the Module definition. Use the generated
JSON workspace without comments for verification. The test also rejects
wrong-profile modules, interrupts its own QEMU process group and checks
reload after restart. It removes only its temporary participant project.
The interface must be checked separately.

On a prepared source VM with all three kernels built and no live guests,
run the following from the Mac checkout. This starts Lima if needed
and runs the checks without opening another editor window.

```bash
for profile in minimal standard debug; do
  ./vscode.sh "$profile" --verify || break
done
```

The verifier exercises the generated process tasks over SSH with a
unique disposable project per profile. Expect a Module definition in
`rust/kernel/module.rs` and a PASS for each profile. Both launchers
check the task arguments and analyzer settings before creating a test
project. If a check rejects a customized workspace, back it up as
described under [Explorer and persistence](#explorer-and-persistence)
and regenerate it. The verifier checks duplicate creation,
build, boot, load, live edit, compilation failure, guest state, unload,
wrong-profile rejection, recovery after abrupt guest loss, cleanup and
reindexing. It does not drive the VS Code interface.

## Validation on Windows x86_64

Tested on Windows 11 build 26200.9711, Intel Core i7-8750H, 32 GB
RAM, about 189 GiB free on C:, PowerShell 7.7.0 and WSL 3.0.5.0
(kernel 6.18.58.1-1). The existing Ubuntu 26.04.1 amd64 import had
about 16 GiB RAM and used TCG without /dev/kvm. The toolchain was
Rust 1.93.1, LLVM and Clang 21.1.8, bindgen 0.72.1, QEMU 10.2.1 and
rust-analyzer 1.97.1.

* **Desktop.** VS Code 1.151.1 opened all three workspaces via Microsoft
  WSL 1.104.7. Explorer showed Labs and Linux 7.4. The Linux x64 Rust
  extension was 0.3.3162. In debug, F12 on `kernel::Module` opened
  `rust/kernel/module.rs`, Ctrl+Shift+B built hello_lab and the task
  picker opened Last smoke log in an integrated terminal. Standard and
  minimal were in Restricted Mode. Their GUI tasks and F12 were not
  verified. The extension reported an implicitDrops inlay hint type
  mismatch. Navigation still worked. PowerShell 5.1 script execution
  was blocked by local policy. Use an approved PowerShell installation.
* **Generated tasks.** All profiles passed creation, compilation, boot,
  live insertion and replacement, failed compilation with the prior
  module loaded, marker retention, unload, shutdown, guest loss and
  restart, cleanup, smoke and log checks. These ran programmatically,
  including QEMU interaction. A direct language server request resolved
  the trait from each new project. The Day 0 task passed four TCG boots
  and processed 1,114,859 records in 60.005 seconds.
* **CLI.** Minimal, Day 0 (1,064,088 records in 60.016 seconds), all
  three smoke tests and a Windows-hosted debug reload passed. Windows
  and WSL initially lagged UTC, causing future timestamp warnings.
  The editor Day 0 run followed clock sync. First-time account selection
  interrupted an earlier build, so the launcher now checks for active
  processes before switching. Reopening from a path with spaces preserved
  the workspace and source hashes. A separate distro stop with active
  editor sessions was skipped. Offline editor use remains unverified.

## Validation on Apple Silicon

The source VM opened in VS Code 1.151.1 with Remote SSH 0.128.0
and the Linux ARM64 rust-analyzer extension 0.3.3162 installed.
Explorer showed the remote sample and Kbuild. A direct language server
request resolved the sample's Module trait to rust/kernel/module.rs.

The generated tasks were exercised through SSH, independently of the
VS Code task picker. Minimal, standard and debug passed the instructor
verifier, including a rejected reload after guest shutdown. Debug also
passed the smoke and serial log checks. The Day 0 task passed both
profiles and processed 4,254,865 records in 60.002 seconds on TCG.
This is one observation, not a speed requirement. Manual task picker
interaction and offline editor setup remain unverified.

After the Windows integration landed, the Mac verifier resolved
`kernel::Module` in all three profiles. Each passed live replacement,
failed-build recovery, wrong-profile rejection, abrupt guest loss and
reload after restart. The analyzer logged "No path was found" watcher
warnings during the probes. Definition lookup succeeded, but these
probes do not verify automatic refresh after edits. Run **Refresh Rust
project** and restart the analyzer if navigation becomes stale.

The Mac CLI regression passed all three smoke tests and four Day 0
TCG boots with 4,999,286 records in 60.003 seconds. Windows launcher
tests on this Mac used simulated WSL. The Windows hardware results
above describe the earlier Windows run.
