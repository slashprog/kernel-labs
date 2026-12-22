# KernelLab on Linux ARM64 — Raspberry Pi 5 with 16 GiB RAM

Use this checklist for the first hardware validation. **Pi 5 testing is
pending.** The results below are expectations. The Pi runs the build
in rootless Podman. QEMU boots Linux 7.4 on a virtual ARM64 machine
with two CPUs and 1 GiB RAM. The Pi keeps its existing boot kernel.

Run Bash commands as the same regular user on the Pi. For remote testing,
open two interactive SSH sessions to the Pi. **Run insmod and rmmod only
at the QEMU prompt.** The Podman workspace shares the Pi's kernel.

Run each step separately. Stop on unexpected errors. Close interactive
guests before Day 0 or a full build. See the [common test checklist](README.md#test-checklist)
for pass criteria and what to save if a check fails.

## 1. Clone the repository and check the Pi

Use a 64-bit Linux installation with Git, Bash and rootless
Podman with crun. Ensure access to the private repository, Docker Hub,
Ubuntu mirrors and kernel.org. Use adequate cooling and preferably an
SSD for Podman storage. The build uses all available CPU cores.

```bash
cd "$HOME"
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
git rev-parse HEAD
tr -d '\0' < /proc/device-tree/model
echo
cat /etc/os-release
uname -a
uname -m
getconf LONG_BIT
getconf PAGESIZE
nproc
free -h
podman --version
podman ps -a --filter name=kernellab74
podman volume ls --filter name=kernellab74-work
podman info --format '{{.Host.Security.Rootless}} {{.Host.OCIRuntime.Name}}'
store=$(podman info --format '{{.Store.GraphRoot}}')
echo "$store"
df -h "$store"
if [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
  echo "KVM device accessible"
else
  echo "Expect QEMU software emulation (TCG)"
fi
```

For an existing clone on `main`, replace the clone step with
`cd ~/kernel-labs && git pull --ff-only`. Record the revision, OS,
kernel and host page size with your results.

- Expect `aarch64`, `64` and `true crun`. Stop if the OS is 32-bit or
  Podman reports `false`. Run the launcher without sudo.
- Check that the Pi sees roughly 16 GiB RAM and that the filesystem
  holding the Podman store has at least 40 GB free. Moving the Git
  checkout alone does not change where Podman stores the build volume.
- Device access lets the launcher probe KVM. Record the accelerator
  QEMU actually selects. Leave system-wide device permissions unchanged.

## 2. Provision Ubuntu and boot minimal

Check the container and volume lists above. Stop if `kernellab74` or
`kernellab74-work` belongs to another project. The launcher reuses
the named volume. Run it as your regular user without sudo.

```bash
./lab.sh minimal
```

The launcher creates `kernellab74` and mounts the persistent volume
`kernellab74-work` at `/root/KernelLab`. It provisions Ubuntu 26.04,
builds the ARM64 kernel and initramfs, and boots the guest. This is a
source build. The Apple Silicon offline bundle uses Lima.

Look for `KernelLab accelerator: kvm` or `KernelLab accelerator: tcg`,
`7.4.0-minimal`, `Duplicate load rejected` and `KERNELLAB PASS`.
The second load deliberately tests rejection. The guest must unload
the Rust sample and power off. Check the workspace on the Pi.

```bash
podman ps -a --filter name=kernellab74
podman volume inspect kernellab74-work
podman exec kernellab74 dpkg --print-architecture
podman exec kernellab74 rustc --version
podman exec kernellab74 qemu-system-aarch64 --version
podman exec kernellab74 ls -lh /root/KernelLab/build/minimal/arch/arm64/boot/Image
```

Expect `arm64` from dpkg and a nonempty `Image`. To check software
emulation separately, reuse the completed build.

```bash
podman exec -e KERNELLAB_ACCEL=tcg kernellab74 \
  bash /root/KernelLab/scripts/smoke.sh minimal
```

Expect `tcg` and `KERNELLAB PASS`. If the default boot fails but TCG
passes, save both outputs and the host page size. Prefix subsequent
launcher commands with `KERNELLAB_ACCEL=tcg` to continue testing under
software emulation. For example, run `KERNELLAB_ACCEL=tcg ./lab.sh day0`.
Record that result separately from KVM validation.

## 3. Run Day 0 and all three profiles

Close interactive guests first. Run the checks from the host checkout.

```bash
./lab.sh day0
echo "$?"
```

Expect exit code `0`. Read the JSON printed by this run. Check for
`status` of `pass`, `architecture` of `aarch64` and `first_failed_step`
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

## 4. Check both guest CPUs and load a Rust module

**Terminal 1 on the Pi**

```bash
cd ~/kernel-labs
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

## 5. Edit on the Pi and reload without rebooting

**Terminal 2 on the Pi** — work on a temporary copy to preserve the
tracked example. Keep this terminal open for the failure test.

```bash
cd ~/kernel-labs
project=$(mktemp -d) &&
  cp examples/hello_lab/{Kbuild,hello_lab.rs} "$project/" &&
  sed -i 's/Hello from KernelLab!/Hello from Pi 5!/' "$project/hello_lab.rs" &&
  ./lab.sh reload debug "$project"
```

Expect `Loaded hello_lab.ko on 7.4.0-debug`.

**Terminal 1 in QEMU**

```sh
cat /tmp/session
dmesg | grep 'Hello from Pi 5!'
lsmod
```

Expect `alive`, the edited greeting and a loaded `hello_lab` module.

## 6. Test a failed build and unload the previous module

**Terminal 2 on the Pi** — introduce a deliberate error in the copy.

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

**Terminal 2 on the Pi** — wait for terminal 1 to return to the Pi
shell. Use the original, valid example to test the missing guest.

```bash
./lab.sh reload debug examples/hello_lab
echo "$?"
```

Expect `Start ./lab.sh shell debug first` and a nonzero exit status.

## 7. Stop the workspace and preserve the builds

After all builds and guest sessions finish, run on the Pi

```bash
podman top kernellab74 args
podman stop kernellab74
podman inspect --format '{{.State.Status}}' kernellab74
podman volume exists kernellab74-work && echo "Build volume preserved"
```

Expect `exited` and `Build volume preserved`. To resume later, run
`./lab.sh shell debug examples/hello_lab` from the checkout. The
launcher starts the workspace and boots a fresh guest.

For the validation record, keep the host checks from step 1, the
accelerator and smoke-test results, the Day 0 JSON and log, and the
CPU count and reload results. Include the first error if a test failed.
See [Linux workspace management](LINUX.md#manage-the-workspace) for
additional commands.
