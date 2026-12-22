# KernelLab on Linux x86_64 — from clone to live Rust reload

This walkthrough reproduces the Omarchy 4.6.1 run with rootless Podman
6.2.1, Ubuntu 26.04 and Linux 7.4. It consolidates the development runs
into one sequence using the merged launcher. The original run used SSH.
Run host commands as your regular user on the Linux machine, locally or
in an interactive SSH session. **Run insmod and rmmod only at the QEMU
guest prompt.** The Podman container shares the host kernel.

Run each step separately. Stop on unexpected errors. Close interactive
guests before Day 0 or a full build. See the [common test checklist](README.md#test-checklist)
for pass criteria and what to save if a check fails.

## 1. Clone and check the host

Use Bash, Git, rootless Podman with crun and access to the private
GitHub repository. Python 3.10+ is optional for the host unit tests.

```bash
cd "$HOME"
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
git rev-parse --short HEAD
uname -m
nproc
free -h
podman --version
podman ps -a --filter name=kernellab74
podman volume ls --filter name=kernellab74-work
podman info --format '{{.Host.Security.Rootless}}'
df -h "$(podman info --format '{{.Store.GraphRoot}}')"
if [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
  echo "KVM device accessible"
else
  echo "Expect QEMU software emulation (TCG)"
fi
```

Expect `x86_64` and `true` for rootless mode. Allow 40 GB of free space
for the workspace and preferably 16 GB RAM. Downloads require access to
GitHub, Docker Hub, Ubuntu mirrors and kernel.org.

For an existing clone, use `cd ~/kernel-labs && git pull --ff-only` on
`main` instead of cloning again.

## 2. Provision Ubuntu and boot minimal

Check the container and volume lists above. Stop if `kernellab74` or
`kernellab74-work` belongs to another project. The launcher reuses
the named volume. Run it as your regular user without sudo.

```bash
./lab.sh minimal
```

After the smoke test passes, inspect the workspace.

```bash
podman ps -a --filter name=kernellab74
podman volume inspect kernellab74-work
```

The first run creates and starts `kernellab74`, installs the toolchain,
builds the kernel and initramfs, and boots QEMU. The persistent volume
`kernellab74-work` holds `/root/KernelLab`. The [launcher](workspace.sh) passes
through accessible KVM devices and preserves supplementary groups.
Check the native toolchain and boot image after a successful build.

```bash
podman exec kernellab74 dpkg --print-architecture
podman exec kernellab74 rustc --version
podman exec kernellab74 qemu-system-x86_64 --version
podman exec kernellab74 ls -lh /root/KernelLab/build/minimal/arch/x86/boot/bzImage
```

Expect `amd64` and a nonempty `bzImage`. In the smoke test output,
look for `KernelLab accelerator: kvm` or `KernelLab accelerator: tcg`, `7.4.0-minimal`, `Duplicate load rejected`
and `KERNELLAB PASS`. The duplicate-load error is intentional. The guest
must unload the Rust sample and power off.

Repeat the smoke test with software emulation using the existing build.

```bash
podman exec -e KERNELLAB_ACCEL=tcg kernellab74 \
  bash /root/KernelLab/scripts/smoke.sh minimal
```

Expect `KernelLab accelerator: tcg` and `KERNELLAB PASS`.

## 3. Run Day 0 and verify all three profiles

Close interactive guests first. Run the checks from the host checkout.

```bash
./lab.sh day0
echo "$?"
```

Expect exit code `0`. Read the JSON printed by this run. Check for
`status` of `pass`, `architecture` of `x86_64` and `first_failed_step`
of `null`. Standard and debug should each show two cold boots. Record
`acceleration` for each boot. The second debug boot must report at least
60 seconds (`stress_seconds`) and more than 64 records (`records`). On failure keep the JSON
and matching log under `reports/`. Fix the first failure before continuing.

```bash
./lab.sh all
```

Expect three `KERNELLAB PASS` lines, one each for standard, debug and
minimal. To run the optional host tests with Python 3.10+ use
`python3 -m unittest discover -s tests`. Windows launcher tests can
skip when PowerShell or the Ubuntu Base test archive is unavailable.

## 4. Test a live edit and a failed build on minimal

This replay uses a temporary copy so the failure test leaves the tracked
example intact. Keep both terminals open on the same Linux machine.

**Terminal 1, Linux host**

```bash
cd ~/kernel-labs
./lab.sh shell minimal examples/hello_lab
```

**Terminal 1, QEMU guest** — wait for `qemu-7.4.0-minimal #`.

```sh
uname -m
uname -r
grep -c '^processor' /proc/cpuinfo
insmod /modules/hello_lab.ko
echo alive > /tmp/session
lsmod
```

**Terminal 2, Linux host**

```bash
cd ~/kernel-labs
project=$(mktemp -d) &&
  cp examples/hello_lab/{Kbuild,hello_lab.rs} "$project/" &&
  sed -i 's/Hello from KernelLab!/Hello after reload!/' "$project/hello_lab.rs" &&
  ./lab.sh reload minimal "$project"
```

**Terminal 1, QEMU guest**

```sh
cat /tmp/session
dmesg | grep 'Hello after reload!'
lsmod
```

Expect `alive`, the new greeting and a loaded `hello_lab` module.

**Terminal 2, Linux host** — deliberately make the temporary copy fail
to compile. Expect a compiler error and a nonzero exit status.

```bash
printf '\ncompile_error!("intentional test");\n' >> "${project:?}/hello_lab.rs"
./lab.sh reload minimal "$project"
echo "$?"
```

**Terminal 1, QEMU guest** — verify the previous module is still listed,
then unload it and shut down.

```sh
lsmod
rmmod hello_lab
dmesg | grep 'Goodbye from KernelLab!'
exit
```

## 5. Verify the final launcher on debug

**Terminal 1, Linux host**

```bash
./lab.sh shell debug examples/hello_lab
```

**Terminal 1, QEMU guest** — wait for `qemu-7.4.0-debug #`.

```sh
uname -m
uname -r
grep -c '^processor' /proc/cpuinfo
insmod /modules/hello_lab.ko
echo alive > /tmp/session
```

Expect `x86_64`, `7.4.0-debug` and a count of `2`.

**Terminal 2, Linux host**

```bash
./lab.sh reload debug examples/hello_lab
```

Expect `Loaded hello_lab.ko on 7.4.0-debug`.

**Terminal 1, QEMU guest**

```sh
cat /tmp/session
lsmod
rmmod hello_lab
exit
```

The marker should still say `alive`. Wait for poweroff and the Linux
host prompt before testing the missing-guest error.

**Terminal 2, Linux host**

```bash
./lab.sh reload debug examples/hello_lab
echo "$?"
```

Expect `Start ./lab.sh shell debug first` and a nonzero status.

## 6. Stop the workspace and keep the builds

After all guests and builds have finished, run these on the Linux host.

```bash
podman top kernellab74 args
podman stop kernellab74
podman inspect --format '{{.State.Status}}' kernellab74
podman volume exists kernellab74-work && echo "Build volume preserved"
```

Expect `exited` and `Build volume preserved`. Run
`./lab.sh shell debug examples/hello_lab` to start a fresh guest.

## Historical Omarchy run

The [validation results](LINUX.md#linux-x86_64-validation) describe
the original run. The following commands are for historical reference
only. Skip them for a normal installation.

Testing used `phase3-platforms` and pulled fixes between runs.
This command selects the merged revision in a separate fresh clone.

```bash
git switch --detach 019c2e411f1cee81a6271356e90de23d41ae5909
```

The original development run created the container manually with this command **before** running
the launcher. Skip this block when following the guide. The merged
[workspace launcher](workspace.sh) handles creation and preserves
supplementary groups for KVM access.

```bash
podman run -d --name kernellab74 --label org.kernel-lab.workspace=74 \
  --device /dev/kvm --cap-drop=SYS_MODULE \
  -v kernellab74-work:/root/KernelLab \
  docker.io/library/ubuntu@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd \
  sleep infinity
```
