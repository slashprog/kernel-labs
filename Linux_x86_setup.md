# KernelLab on Linux x86_64 — from clone to live Rust reload

This walkthrough reproduces the Omarchy 4.6.1 run with rootless Podman
6.2.1, Ubuntu 26.04 and Linux 7.4. It consolidates the development runs
into one sequence using the merged launcher. The original run used SSH.
Run host commands as your regular user on the Linux machine, locally or
in an interactive SSH session. **Run insmod and rmmod only at the QEMU
guest prompt.** The Podman container shares the host kernel.

## 1. Clone and check the host

Git, Podman with crun, Python 3 and access to the private GitHub repo
were already available. No host package installation was needed.

```bash
cd "$HOME"
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
git rev-parse --short HEAD
uname -m
nproc
free -h
podman --version
podman info --format '{{.Host.Security.Rootless}}'
df -h "$(podman info --format '{{.Store.GraphRoot}}')"
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  echo "KVM device accessible"
else
  echo "Expect QEMU software emulation (TCG)"
fi
```

Expect `x86_64` and `true` for rootless mode. Allow 40 GB of free space
for the workspace and preferably 16 GB RAM. Downloads require access to
GitHub, Docker Hub, Ubuntu mirrors and kernel.org.

For an existing clone, use `cd ~/kernel-labs && git pull --ff-only` on
`main` instead of cloning again. The original tests used the
`phase3-platforms` branch and pulled fixes between runs. To reproduce the
merged revision in a fresh clone, optionally run the following before
continuing.

```bash
git switch --detach 019c2e411f1cee81a6271356e90de23d41ae5909
```

## 2. Provision Ubuntu and boot minimal

```bash
./lab.sh minimal
podman ps -a --filter name=kernellab74
podman volume inspect kernellab74-work
```

The first run creates and starts `kernellab74`, installs the toolchain,
builds the kernel and initramfs, and boots QEMU. The persistent volume
`kernellab74-work` holds `/root/KernelLab`. The original development
run created the container manually with this command **before** running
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

Look for `KernelLab accelerator: kvm`, `7.4.0-minimal`, `Duplicate load rejected`
and `KERNELLAB PASS`. The duplicate-load error is intentional. The guest
must unload the Rust sample and power off.

Repeat the smoke test with software emulation using the existing build.

```bash
podman exec -e KERNELLAB_ACCEL=tcg kernellab74 \
  bash /root/KernelLab/scripts/smoke.sh minimal
```

Expect `KernelLab accelerator: tcg` and `KERNELLAB PASS`.

## 3. Run Day 0 and verify all three profiles

```bash
./lab.sh day0
ls -lt reports/
python3 -m json.tool "$(ls -t reports/day0-*.json | head -n 1)"
./lab.sh all
python3 -m unittest discover -s tests
```

- Day 0 prints the paths to its JSON report and build/serial log.
  Check for `"status": "pass"` and `"first_failed_step": null`.
  Standard and debug each completed two KVM cold boots. Debug processed
  14,939,302 telemetry records in 60 seconds on this machine. Counts vary.
- `all` printed `KERNELLAB PASS` three times, once each for standard,
  debug and minimal. Each guest tested Rust module load and unload.
- Nine Python tests passed on Linux. Four Windows-specific tests skipped
  because PowerShell was unavailable there.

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
insmod /modules/hello_lab.ko
echo alive > /tmp/session
```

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

After all guests and builds have finished, run on the Linux host

```bash
podman top kernellab74 args
podman stop -t 3 kernellab74
podman inspect --format '{{.State.Status}}' kernellab74
podman volume exists kernellab74-work && echo "Build volume preserved"
```

The test container's idle `sleep infinity` process required Podman's
forced stop after the timeout. The final state was `exited` and the volume
remained available. Run `./lab.sh shell debug examples/hello_lab` to
restart the workspace and boot a fresh guest.
