# KernelLab

Build Rust modules against Linux 7.4 in a persistent Ubuntu 26.04
workspace. Boot a matching disposable QEMU guest to test them.
**Run module commands only in QEMU.** The workspace kernel and host
kernel must stay free of experimental modules.

| Host | Workspace | Guest | Start here |
| --- | --- | --- | --- |
| Linux x86_64 | Rootless Podman | x86_64 PC | [Quick start](LINUX.md) or [step-by-step setup and testing](Linux_x86_setup.md) |
| Windows x86_64 | WSL2 | x86_64 PC | [Quick start](WINDOWS.md) or [step-by-step setup and testing](Windows_x86_setup.md) |
| macOS Apple Silicon | Lima VZ | ARM64 virt | [Offline](#install-the-prebuilt-course-offline) · [Source](#first-run-from-source) · [Step-by-step setup and testing](macOS_ARM64_setup.md) |
| Linux ARM64 | Rootless Podman | ARM64 virt | [ARM64 notes](LINUX.md#arm64) or [Raspberry Pi 5 setup and testing](Linux_ARM64_setup.md) (validation pending) |
| Windows ARM64 | WSL2 | ARM64 virt | [Quick start](WINDOWS.md) or [Snapdragon setup and testing](Windows_ARM64_setup.md) (experimental, untested) |

Intel Macs are outside the supported targets. The offline release below
is for Apple Silicon only. Linux and Windows currently build from source.
The detailed Mac examples use Lima. On Linux, use the same `./lab.sh`
profile and module commands. On Windows, use `.\lab.ps1` after setup.
See the platform guides for workspace management.

## Install the prebuilt course offline

Use the [v0.2.0 release](https://github.com/slashprog/kernel-labs/releases/tag/v0.2.0)
for Apple Silicon. An instructor downloads the release assets once and
copies the complete directory to participants. The GitHub-generated
source ZIP alone does not contain binaries. On a connected Mac with
access to the private repository, run

```bash
gh release download v0.2.0 --repo slashprog/kernel-labs --dir KernelLab-0.2.0
cd KernelLab-0.2.0
shasum -a 256 SHA256SUMS
shasum -a 256 -c SHA256SUMS
```

Compare the manifest digest with the trusted release notes before running
any installer. Preserve the filenames. Use a local path with letters,
numbers, spaces, dots, underscores and hyphens. The media is about 1.6 GB.
Participants need **Git and Lima already installed** on an Apple Silicon
Mac with permission to run VZ. The tested host uses Lima 2.3.0. No Homebrew
or GitHub sign-in is required during installation. Reserve at least 40 GB
on the Lima volume and close other large VMs before starting.

On the participant Mac, from the copied release directory, run

```bash
shasum -a 256 -c SHA256SUMS
bash install.sh
cd ~/KernelLab-offline
./lab.sh day0
```

The installer creates the separate `kernellab74-offline` Lima instance
with 8 vCPUs, 8 GiB RAM and an 80 GiB virtual disk. It installs the
checksummed Ubuntu packages, Linux source, three images and paired module
trees. Standard and debug include local rustdoc and editor projects. Both
Mac and Ubuntu checkouts start on a local `participant` branch at the
release revision. You can disconnect the media after installation.

Use the same `./lab.sh` commands from the offline checkout. It detects
the offline instance automatically. Day 0 verifies the prebuilt kernels
and builds the external modules locally. It skips network provisioning
and kernel rebuilds. For VM management, substitute `kernellab74-offline`
for `kernellab74` in the commands below. The VM checkout is
`~/KernelLab/course`, already initialized. Skip the manual Git import.

```bash
./lab.sh all
./lab.sh shell debug examples/hello_lab
# In a second terminal, from the same offline checkout
./lab.sh reload debug examples/hello_lab
```

Repeat installation with the same release to resume or verify the media.
It preserves existing checkouts and refuses a different installed revision.
Use `KERNELLAB_DEST=/absolute/new/path bash install.sh` for an alternate
Mac checkout. Run `bash install.sh --verify` for a media-only check.
For packaging, file layout and recovery, see [Distribution](DISTRIBUTION.md).

## First run from source

For a course checkout, run `gh repo clone slashprog/kernel-labs ~/Projects/KernelLab`
once with an authorized GitHub account. Skip this if you already have a checkout.
Allow at least 40 GB of free space for a staged lab and more for debug builds.
We recommend 16 GB of laptop RAM. Confirm your
organization allows virtualization and Ubuntu package downloads.

The tested setup uses Apple Silicon, Homebrew and Lima 2.3.0. The
[VM configuration](kernellab74.yaml) allocates 8 CPUs, 12 GiB RAM and
an 80 GiB virtual disk. Check free space on the volume holding Lima's
data. Connect that volume first if you keep VMs on an external drive.

```bash
cd ~/Projects/KernelLab
command -v limactl || brew install lima
limactl --version
limactl list
df -h .
```

Reserve the name `kernellab74` for this project. If it already belongs to
another VM, stop here. For a new lab or an existing KernelLab installation,
run [Day 0](#day-0-readiness) before class. For a shorter smoke test
you can instead run the default minimal profile.

```bash
./lab.sh
```

The first run downloads Ubuntu 26.04 LTS ARM64, Ubuntu packages and the
Linux 7.4 archive. Later runs reuse the VM and source tree but still run
`apt-get update`. QEMU and the compiler tools are installed inside Ubuntu.

Look for this sequence in the serial output.

```text
rust_minimal: Rust minimal sample (init)
...
insmod: can't insert '/rust_minimal.ko': File exists
Duplicate load rejected
...
rust_minimal: Rust minimal sample (exit)
KERNELLAB PASS
reboot: Power down
```

The second insertion deliberately fails. The test also checks the booted
release, confirms the module is live and verifies removal. A successful
run exits with status zero and leaves the development VM running.

## Day 0 readiness

Close interactive guests and run this in the prepared checkout on Linux
or macOS. On Windows, run `.\lab.ps1 day0`. Allow several minutes for kernel
builds, local documentation and a mandatory 60-second measurement.

```bash
./lab.sh day0
```

The launcher provisions Ubuntu, builds **standard and debug**, checks
Rust availability and external module metadata, generates the editor
project and opens the local kernel docs. Each profile boots twice in
separate QEMU processes. Each boot verifies the release, two CPUs,
devtmpfs, procfs, sysfs, debugfs and tracefs. It builds the external
`hello_lab` sample once per profile and tests insertion, kernel messages
and removal on both boots.

The second debug boot also exercises `/dev/rust_telemetry` for 60 seconds.
An injector and collector check ordered records in a bounded FIFO. No
physical hardware, host module insertion or guest networking is needed.

**Success** means exit status zero and `"status": "pass"`. The launcher
prints the paths to a timestamped JSON report and matching log under
`reports/` in the checkout. Share the JSON with the instructor. Check the log
for local paths before sharing it. On failure, start at
`first_failed_step`, fix the issue and rerun the same command. Earlier
reports are preserved. The short smoke test and `./lab.sh all` skip these
readiness measurements.

### Read the local API docs and open the kernel project

Open the persistent Linux workspace using your platform guide. On the
Mac source installation use `limactl shell --workdir=/ kernellab74`. In **Ubuntu**, substitute
`standard` for `debug` as appropriate.

```bash
cd ~/KernelLab/build/debug
w3m Documentation/output/rust/rustdoc/kernel/index.html
vim -R rust-project.json
```

Press `q` to leave w3m and type `:q` in Vim. The automated check opens
the same files in w3m and headless Vim and verifies that the core,
kernel and sample source paths resolve. Open the Linux workspace remotely
if using a desktop editor. The generated project uses absolute Linux paths.
Day 0 also loads both crate graphs in Ubuntu's packaged rust-analyzer
at `/usr/lib/rust-1.97/bin/rust-analyzer`. For a remote editor, use that
server path and select the profile's rust-project.json as the linked
project. The automated check covers project loading with procedural
macros and inference disabled. Kernel builds use rustc 1.93.1. A warning
about unavailable perf counters during analyzer statistics is harmless
if the database loads and the check exits successfully.

Keep edits outside `~/KernelLab/scripts` and the generated build directories.
See [the instructor guide](COURSE.md) for timings and failure recovery.

### Keep a Git checkout inside Ubuntu

For a persistent terminal-based workflow, you can seed a Linux checkout
from the current committed Mac branch without copying GitHub credentials.
Run this once **on the Mac** after Day 0, with the VM running. The command
refuses to clone into an existing course directory.

```bash
git bundle create - HEAD | limactl shell --workdir=/ kernellab74 bash -ec '
  cd ~/KernelLab
  test ! -e course
  bundle=$(mktemp)
  cat > "$bundle"
  git clone "$bundle" course
  git -C course remote remove origin
  git -C course switch -c participant
  unlink "$bundle"
'
```

In **Ubuntu**, open `~/KernelLab/course/examples/hello_lab/hello_lab.rs`
with Vim. Use the [Ubuntu build workflow](#alternative-workflow-for-projects-stored-in-ubuntu)
to compile it. Local commits and shell history survive QEMU restarts.
Back up this checkout before deleting Lima.

## Choose a profile

| Linux or macOS command | Use it for |
| --- | --- |
| `./lab.sh minimal` | Quick module exercises. Same as `./lab.sh`. |
| `./lab.sh standard` | Adds ext4, networking, VirtIO drivers, debugfs, tracefs and embedded kernel configuration. |
| `./lab.sh debug` | Adds lockdep, atomic sleep checks, list validation and function tracing to standard. |
| `./lab.sh all` | Runs standard, debug and minimal in sequence. Stops at the first failure. |

Expect three `KERNELLAB PASS` lines for a successful full run. Keep kernel builds separate from interactive sessions. During a shell
session you can [reload a module](#reload-a-module-without-rebooting)
from a second terminal.

## Boot an interactive QEMU shell

Choose one command in a Mac terminal.

```bash
./lab.sh shell minimal
./lab.sh shell standard
./lab.sh shell debug
```

The default for `./lab.sh shell` is minimal. Lima starts automatically.
The launcher reuses the profile's kernel Image and sample module when
both exist. If either is missing it provisions Ubuntu and builds the
profile. After kernel changes, run the corresponding automated command
such as `./lab.sh debug` to force a rebuild before opening the shell.

**Run module commands only at the QEMU prompt**, for example
`qemu-7.4.0-debug #`. The BusyBox root shell starts in `/modules`.
No module is loaded automatically. Try the bundled sample first.

```sh
uname -r
insmod /rust_minimal.ko test_parameter=42
lsmod
dmesg | tail -n 10
rmmod rust_minimal
lsmod
dmesg | tail -n 5
exit
```

Typing `exit` powers down QEMU and returns to macOS. Lima stays running.
Interactive sessions have no timeout and preserve the automated serial
log. Guest files disappear on shutdown or a crash. Keep source on the Mac or in Ubuntu.

## Reload a module without rebooting

Use two macOS terminals in the KernelLab directory. Choose the same
profile in both. Live reload works with minimal, standard and debug.

**Terminal 1** starts the guest. Keep the QEMU prompt open. If upgrading
from an earlier version, close the old guest first. The launcher builds
a kernel with VirtIO console support the first time it needs one.

```bash
./lab.sh shell debug
```

**Terminal 2** builds the Mac project in Lima and loads it in that
running guest. Wait until the QEMU prompt appears before running this.

```bash
./lab.sh reload debug examples/hello_lab
```

Edit the greeting in [hello_lab.rs](examples/hello_lab/hello_lab.rs)
on your Mac, save it and repeat the same reload command. The first run
loads the module. Subsequent runs unload the old version and insert the
new one. You can also reload a module you initially loaded by hand.

**At the QEMU prompt in Terminal 1**, check for the previous module's
farewell and the edited greeting. The updated file is in `/modules`.

```sh
lsmod
dmesg | tail -n 12
cat /proc/uptime
```

Leave the shell running for the next edit. Type `exit` when finished.

### Reloading your own code

For a project producing one module, replace `examples/hello_lab` with
your project directory. For multiple outputs, specify one filename.

```bash
./lab.sh reload debug "$HOME/Projects/My Rust Module" sensor.ko
```

- Run one reload at a time. Only one interactive guest per profile can
  listen for updates. The command targets that profile's running guest.
- Lima sends the selected module over a dedicated VirtIO serial port.
  The guest checks the release and SHA-256 digest before unloading.
  The shell stays open and the guest keeps its files and uptime.
- A compile failure leaves the current module running. If removal fails,
  close open device handles or unload dependent modules first. Reload
  dependencies in order. The command never forces removal.
- If insertion fails, the guest attempts to reinsert the previous file
  from `/modules` when available. Check `lsmod` and `dmesg`. Each insertion
  uses default parameters and resets module state. Use manual removal and
  insertion for custom parameters.
- A timeout leaves the result uncertain. Check the guest console before
  retrying. A guest panic or a kernel configuration change requires a new
  guest. Source remains on macOS.

## Develop a Rust module on macOS

Keep your project on the Mac and use your preferred editor. Lima builds a
temporary copy with the selected kernel's LLVM and Rust toolchain. You
need no local Rust installation, shared folders or manual file transfers.

From the KernelLab directory on **macOS**, try the included
[hello_lab source](examples/hello_lab/hello_lab.rs) and
[Kbuild](examples/hello_lab/Kbuild).

```bash
./lab.sh shell debug examples/hello_lab
```

Wait for **`qemu-7.4.0-debug #`**. The compiled file is already in
`/modules`. Loading it is a manual step inside QEMU.

```sh
insmod ./hello_lab.ko
lsmod
rmmod hello_lab
dmesg | tail -n 8
exit
```

Look for `Hello from KernelLab!` and `Goodbye from KernelLab!`. Edit
the messages on macOS and use `./lab.sh reload debug examples/hello_lab`
from another Mac terminal before exiting to update the running guest.
Launching again after exit also takes a fresh snapshot.

### Use your own project

Pass a self-contained project directory with a top-level Kbuild or
kernel-compatible Makefile. For example, `obj-m := sensor.o` builds
`sensor.rs` into `sensor.ko`. Use a matching Rust module name.
Choose any one profile and quote paths containing spaces.

```bash
./lab.sh shell minimal "$HOME/Projects/My Rust Module"
./lab.sh shell standard "$HOME/Projects/My Rust Module"
./lab.sh shell debug "$HOME/Projects/My Rust Module"
```

- Select only the module directory. The launcher copies the directory
  tree, including hidden files, except Git metadata, target directories
  and common build artifacts. Keep secrets outside this directory.
  Only build trusted projects because Kbuild runs commands in Lima.
- Lima runs external-module Kbuild against the selected profile. A failed
  build or a build producing no modules stops before boot. Fix errors on
  the Mac and rerun the same command.
- All resulting `.ko` files appear together in `/modules`. Give each a
  unique filename. A Mac-built file takes precedence over a same-named
  Ubuntu inbox file for this session only. Load dependencies first.
- The launcher cleans up the temporary VM build on exit. A later shell
  without the project argument uses only the normal Ubuntu inbox and
  bundled sample. The original Mac files stay in place.

### Alternative workflow for projects stored in Ubuntu

On the Mac, build the desired profile with `./lab.sh debug` if needed,
then enter Ubuntu with `limactl shell --workdir=/ kernellab74`.

**In Ubuntu**, create a starter project once from the upstream Rust
sample. For an existing project, change to its Kbuild directory instead.

```bash
cd ~/KernelLab &&
  mkdir my_demo && cd my_demo &&
  sed 's/rust_minimal/kl_demo/g' ../src-7.4/samples/rust/rust_minimal.rs > kl_demo.rs &&
  echo 'obj-m := kl_demo.o' > Kbuild
```

After each edit, build from the project directory in Ubuntu. Use the
same profile for compilation and boot. Substitute your own module name
for `kl_demo` if needed.

```bash
profile=debug
lab="$HOME/KernelLab"
mkdir -p "$lab/modules/$profile"
make -C "$lab/build/$profile" LLVM=1 M="$PWD" modules &&
  cp kl_demo.ko "$lab/modules/$profile/" &&
  modinfo -F vermagic kl_demo.ko
```

Check that the version starts with `7.4.0-debug`. In a **Mac terminal**
run `./lab.sh shell debug`. Each boot copies regular `.ko` files directly
inside Ubuntu's `~/KernelLab/modules/debug/` into the guest's `/modules`.
Symlinks and subdirectories are skipped. Relaunch after staging changes.

**Inside QEMU only**, test the module.

```sh
ls -l
insmod ./kl_demo.ko
lsmod
dmesg | tail -n 10
rmmod kl_demo
dmesg | tail -n 5
exit
```

An external module may produce a kernel taint notice. For an invalid
module format, compare the guest's `uname -r` with the module's vermagic
and rebuild against the matching profile. Stage any external dependencies
alongside your module, load them first and unload in reverse order.
Automated tests use only the bundled sample.

## Manage the development VM

Use these commands after the first run. Each targets only `kernellab74`.

| Task | macOS command |
| --- | --- |
| Check status and resources | `limactl list kernellab74` |
| Start a stopped VM without rebuilding | `limactl start kernellab74` |
| Open an Ubuntu shell | `limactl shell --workdir=/ kernellab74` |
| Check Ubuntu disk space | `limactl shell --workdir=/ kernellab74 df -h /` |
| Shut down cleanly | `limactl stop kernellab74` |

Type `exit` to leave the Ubuntu shell. The VM keeps running. To restart,
finish any builds, stop the VM, then start it again. Wait for a clean stop
before disconnecting external storage. The next `./lab.sh` also starts a
stopped VM automatically.

### Repeat a test without rebuilding

After building the debug profile, run this from macOS. Substitute
`standard` or `minimal` to test another existing build.

```bash
limactl shell --workdir=/ kernellab74 bash -c 'bash ~/KernelLab/scripts/smoke.sh debug'
```

### Run individual stages inside Ubuntu

Open the Ubuntu shell as shown above. These examples use the copies
installed by the most recent `./lab.sh` run.

```bash
cd ~/KernelLab
bash scripts/build.sh standard && bash scripts/smoke.sh standard
tail -n 30 build/standard/serial.log
```

| Script | What it changes |
| --- | --- |
| [lab.sh](lab.sh) | Runs on the Mac. Checks the VM configuration, starts Lima and copies the runtime scripts below plus [packages.lock](packages.lock) into Ubuntu. |
| [provision.sh](provision.sh) | Installs pinned packages, records installed versions in `packages.tsv`, verifies the archive checksum and extracts missing sources. Run `bash scripts/provision.sh` in Ubuntu to repeat this stage. |
| [build.sh](build.sh) | Checks Rust availability, regenerates the selected profile's `.config`, validates required settings and compiles the Image and modules. |
| [smoke.sh](smoke.sh) | Recreates the initramfs, runs a 120-second smoke test, a 240-second Day 0 boot or an interactive shell without a timeout. |

[reload.py](reload.py) runs in Lima using Python's standard library.
[guest-reload.sh](guest-reload.sh) runs only in the interactive initramfs.
The automated smoke test has no reload port.

Edit automation on the Mac. The next full run replaces the VM's script
copies. Put persistent configuration changes in [build.sh](build.sh)
because manual edits to the generated `.config` are lost on rebuild.

## Find and preserve your work

Inside Ubuntu, paths are relative to `~/KernelLab/`. Replace `<profile>`
with `minimal`, `standard` or `debug`.

```text
src-7.4/samples/rust/rust_minimal.rs       Sample source shared by all profiles
build/<profile>/.config                    Resolved kernel configuration
build/<profile>/arch/arm64/boot/Image      Bootable kernel
build/<profile>/samples/rust/rust_minimal.ko
build/<profile>/initramfs.cpio             Disposable guest filesystem
build/<profile>/serial.log                 Most recent guest console output
```

Keep participant projects outside the generated build directories.
QEMU has no persistent disk or network interface. Its crashes leave the
Ubuntu files intact. The VM has no shared Mac directories, so **deleting
the Lima VM also deletes work stored only inside it**.

To save a copy of the sample and the debug log on the Mac, run the
following while the VM is running. Add any other edited files to your
backup before recreating a VM.

```bash
backup=$(mktemp -d "$HOME/KernelLab-backup.XXXXXX")
guest_home=$(limactl shell --workdir=/ kernellab74 printenv HOME)
limactl copy "kernellab74:$guest_home/KernelLab/src-7.4/samples/rust/rust_minimal.rs" "$backup/"
limactl copy "kernellab74:$guest_home/KernelLab/build/debug/serial.log" "$backup/"
ls -lh "$backup"
```

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| VM configuration differs | From the project directory, run `diff -u kernellab74.yaml "${LIMA_HOME:-$HOME/.lima}/kernellab74/lima.yaml"`. The launcher requires identical files. Confirm the instance belongs to KernelLab before changing anything. |
| VM missing or slow to start | Check `limactl list`, the external volume if applicable and free disk space. First boot includes image conversion and Ubuntu initialization. |
| Package version unavailable | Check network access and [packages.lock](packages.lock). Ubuntu may retire pinned versions. Use a mirror retaining the tested versions for repeatable classroom builds. |
| Build reports a missing option | Inspect the selected `.config` after dependency resolution. Check parent options in [build.sh](build.sh). |
| Guest times out or no pass marker appears | Read the selected `serial.log` before rerunning. Rebuild the same profile if its kernel and module are out of sync. |

## Validation and further reading

Live reload was tested on all three ARM64 profiles. On standard, an
edited greeting appeared while a guest file in /tmp survived. An
intentional compilation error left the module running and a failed
module initialization triggered successful reinsertion of the previous
file. Reloading with no active guest returned an error.

The Mac-hosted hello_lab example compiled, loaded and unloaded on all three
profiles. An intentional Rust compile error stopped the launch before boot.
All three profiles passed automated and interactive tests on Apple Silicon with Ubuntu 26.04.1 ARM64.
See the platform guides for validation status. The smoke test covers module loading and unloading.
It does not exercise block or network I/O.

- [Architecture and isolation](ARCHITECTURE.md)
- [Course exercises and validation results](COURSE.md)
