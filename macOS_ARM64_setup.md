# KernelLab on macOS ARM64 — Apple Silicon setup and testing

Use Terminal on an Apple Silicon Mac. Lima runs an Ubuntu 26.04 ARM64
development VM using Apple's Virtualization framework (VZ). Inside
Ubuntu, QEMU boots a disposable Linux 7.4 guest with two virtual CPUs.
**Run insmod and rmmod only at the QEMU prompt.** Keep your Rust sources
on the Mac so they survive guest crashes.

Run each step separately. Stop on unexpected errors. Close interactive
guests before Day 0 or a full build. See the [common test checklist](README.md#test-checklist)
for pass criteria and what to save if a check fails.

## 1. Check the Mac and Lima

Use a native macOS terminal with Git installed. Allow at least 40 GB
free on the volume holding Lima's data and extra room for debug builds.
We recommend at least 16 GB of Mac memory. Connect any external volume
used for Lima before continuing.

```bash
uname -m
sw_vers
sysctl -n hw.memsize
git --version
command -v limactl || brew install lima
limactl --version
limactl list
lima_dir=${LIMA_HOME:-"$HOME/.lima"}
if [ -d "$lima_dir" ]; then df -h "$lima_dir"; else df -h "$HOME"; fi
```

Expect `arm64`. If you see `x86_64` on Apple Silicon, reopen Terminal
without Rosetta. The installation command assumes Homebrew is available
if Lima is missing. For offline use, install Git and Lima before going
offline. The tested Lima version is 2.3.0.

Choose **one** installation path below. Check the VM name against
`limactl list` first. Stop if the name belongs to an unrelated VM.

## 2A. Clone and build from source

Use a GitHub account with access to the private repo. Allow downloads
from GitHub, Ubuntu and kernel.org. The [source VM](kernellab74.yaml)
uses 8 vCPUs, 12 GiB RAM and an 80 GiB virtual disk.

```bash
mkdir -p "$HOME/Projects"
git clone https://github.com/slashprog/kernel-labs.git "$HOME/Projects/KernelLab"
cd "$HOME/Projects/KernelLab"
git rev-parse HEAD
vm=kernellab74
./lab.sh minimal
```

For an existing checkout, skip cloning. From the checkout on
`main`, run `git pull --ff-only`, then `git rev-parse HEAD` and the last
two commands above.
The launcher creates or starts the VM, provisions the Rust and LLVM
toolchain, builds the kernel and initramfs, and runs the smoke test.
Keep internet access available for package checks on later runs.
Continue at step 3.

## 2B. Install the prebuilt course offline

Use the complete [v0.2.0 release](https://github.com/slashprog/kernel-labs/releases/tag/v0.2.0)
provided by your instructor. See [media preparation](README.md#install-the-prebuilt-course-offline)
for download instructions. This example assumes the files are in
`~/Downloads/KernelLab-0.2.0`. The offline VM uses 8 vCPUs, 8 GiB RAM
and an 80 GiB virtual disk.

```bash
cd "$HOME/Downloads/KernelLab-0.2.0"
shasum -a 256 SHA256SUMS
```

Compare the digest with the trusted release notes. Stop on any mismatch.
After confirming the digest, verify the files and install.

```bash
shasum -a 256 -c SHA256SUMS && bash install.sh
```

For a failed install, see [offline recovery](DISTRIBUTION.md).
After installation succeeds, switch to the offline checkout. It selects
the separate offline VM and uses the prebuilt images and module trees.

```bash
cd "$HOME/KernelLab-offline"
vm=kernellab74-offline
git rev-parse HEAD
./lab.sh minimal
```

## 3. Verify the minimal boot, Day 0 and all profiles

Expect `7.4.0-minimal`, `Duplicate load rejected`, `KERNELLAB PASS`
and guest poweroff. The test attempts a second load deliberately, then
unloads the Rust sample. Ubuntu remains running. Stay in the same
Mac terminal and checkout for the following commands.

```bash
limactl list "$vm"
limactl shell --workdir=/ "$vm" uname -m
limactl shell --workdir=/ "$vm" df -h /
limactl shell --workdir=/ "$vm" rustc --version
limactl shell --workdir=/ "$vm" qemu-system-aarch64 --version
```

Expect `aarch64` inside Ubuntu and working compiler and emulator
version commands. Close any guest shells before continuing.

```bash
./lab.sh day0
echo "$?"
```

The launcher prints the JSON report and build log paths under `reports/`.
Expect exit code `0`. Use the report from this run. If a step fails,
save both files and check `first_failed_step` before retrying.

Expect `architecture` to be `aarch64`, `status` to be `pass` and `first_failed_step` to be
`null`. Standard and debug should each have two cold boots. Check
`acceleration` for each boot and look for at least 60 seconds of
telemetry and more than 64 records on the second debug boot.

```bash
./lab.sh all
```

Expect three `KERNELLAB PASS` lines, one each for standard, debug and
minimal. Earlier Apple Silicon Day 0 runs used QEMU software emulation
(`tcg`) inside the VZ development VM.

For an optional editor workflow, follow [VS Code setup](VSCODE_SETUP.md)
from the Mac source checkout. The steps below use the Mac terminal
workflow and a separate copy of the example.

## 4. Check both guest CPUs and load a Rust module

**Terminal 1 on macOS**

```bash
./lab.sh shell debug examples/hello_lab
```

**Terminal 1 in QEMU** — wait for `qemu-7.4.0-debug #`.

```sh
uname -m
uname -r
grep -c '^processor' /proc/cpuinfo
insmod /modules/hello_lab.ko
lsmod
echo alive > /tmp/session
```

Expect `aarch64`, `7.4.0-debug`, a count of `2` and a loaded `hello_lab`. Leave this guest running.

## 5. Edit on macOS and reload without rebooting

**Terminal 2 on macOS** — work on a temporary copy to preserve the
tracked example. Open the same checkout as terminal 1 and keep this terminal open
for the failure test. For offline use, replace the first line with
`cd "$HOME/KernelLab-offline"`.

```bash
cd "$HOME/Projects/KernelLab"
project=$(mktemp -d) &&
  cp examples/hello_lab/{Kbuild,hello_lab.rs} "$project/" &&
  sed -i '' 's/Hello from KernelLab!/Hello from Apple Silicon!/' "$project/hello_lab.rs" &&
  ./lab.sh reload debug "$project"
```

Expect `Loaded hello_lab.ko on 7.4.0-debug`.

**Terminal 1 in QEMU**

```sh
cat /tmp/session
dmesg | grep 'Hello from Apple Silicon!'
lsmod
```

Expect `alive`, the edited greeting and a loaded `hello_lab` module.

## 6. Test a failed build and unload the previous module

**Terminal 2 on macOS** — introduce a deliberate error in the copy.

```bash
printf '\ncompile_error!("intentional test");\n' >> "${project:?}/hello_lab.rs"
./lab.sh reload debug "$project"
echo "$?"
```

Expect a compiler diagnostic and a nonzero exit status.

**Terminal 1 in QEMU** — the previous module should still be listed.
Unload it and confirm that it disappears before powering off.

```sh
lsmod
rmmod hello_lab
dmesg | grep 'Goodbye from KernelLab!'
lsmod
exit
```

**Terminal 2 on macOS** — wait for terminal 1 to return to the Mac
shell. Use the original, valid example to test the missing guest.

```bash
./lab.sh reload debug examples/hello_lab
echo "$?"
```

Expect `Start ./lab.sh shell debug first` and a nonzero exit status.

## 7. Stop and resume the Lima VM

After all guests and builds have finished, return to **terminal 1**.
The `vm` variable was set in step 2. In a new terminal, set it again
to `kernellab74` for source or `kernellab74-offline` for offline use.

```bash
limactl stop "$vm"
limactl list "$vm"
```

Expect `Stopped`. The VM disk retains the build trees. The next
`./lab.sh shell debug examples/hello_lab` from the matching checkout
starts the VM automatically. To inspect Ubuntu without booting QEMU,
run these commands while the VM is stopped.

```bash
limactl start "$vm"
limactl shell --workdir=/ "$vm"
```

In Ubuntu, inspect `~/KernelLab` and type `exit` to return to macOS.
Use `limactl stop "$vm"` again when finished. See the
[README](README.md) for backup and recovery instructions.
