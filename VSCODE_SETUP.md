# VS Code on Apple Silicon

Use VS Code on the Mac to edit a project stored inside the KernelLab
Ubuntu VM. The integrated QEMU terminal is the only place to run
`insmod`, `rmmod` and guest diagnostics. This workflow is optional.
The original [host checkout workflow](README.md#reload-a-module-without-rebooting)
continues to work independently.

## Open the workspace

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
should show the Lima alias. The Explorer has two roots.

* **Labs** holds participant projects in `~/KernelLab/labs` inside Ubuntu.
  The starter `hello_lab` is created only if absent. Back up or commit
  your changes before deleting the VM. These files are independent of
  the Mac checkout.
* **Linux 7.4** opens `~/KernelLab/src-7.4`. Browse `samples/rust` and
  `rust/kernel`. Use the Labs folder for experiments.

## First live edit

1. Open **Labs → hello_lab → hello_lab.rs**. Try Go to Definition on
   `Module` in `impl kernel::Module`. Use **⇧⌘B** to build the saved file.
2. Press **⇧⌘P**, choose **Tasks: Run Task**, then **KernelLab: Boot debug**.
   Wait for `qemu-7.4.0-debug #`. Leave this terminal running.
3. Return to the source tab and run **KernelLab: Build and reload**.
   The first invocation inserts the module. Select the Boot terminal
   again and run the following in QEMU.

```sh
echo alive > /tmp/session
lsmod
dmesg | tail
```

4. Change the greeting in `hello_lab.rs`, save with **⌘S** and repeat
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
| Day 0 | Runs the existing Ubuntu readiness runner for standard and debug. JSON stays in `~/KernelLab/reports` inside Ubuntu. Run `./lab.sh day0` on the Mac for host preflight and the paired Mac report and log. |

Use a single top-level `.ko` per project, a `Kbuild` and a root Rust
file named after its directory. Tasks use the directory of the active
editor. Save first. If the module is busy, close open handles and retry.
Reboot a crashed guest using the Boot task. A compile error leaves the
current guest module loaded. An insertion failure can require recovery.
Inspect `lsmod` and `dmesg` before retrying.

## Troubleshooting and offline preparation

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

On a prepared source VM with all three kernels built and no live guests,
run the following from the Mac checkout after launching the editor.

```bash
ssh lima-kernellab74 'cd ~/KernelLab && python3 -u' < vscode/verify.py
```

The verifier exercises the generated process tasks over SSH with a
unique disposable project per profile. It checks duplicate creation,
build, boot, load, live edit, compilation failure, guest state, unload,
cleanup and reindexing. It does not drive the VS Code interface.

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
