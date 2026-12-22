# Linux hosts

Follow the [x86_64 walkthrough](Linux_x86_setup.md) or the
[ARM64 walkthrough](Linux_ARM64_setup.md) for prerequisites, checks,
interactive reload and recovery. Linux x86_64 passed on Omarchy.
Raspberry Pi 5 hardware testing is pending.

The Linux launcher uses rootless Podman to keep Ubuntu 26.04 packages
and build files separate from the host distribution. The workspace
shares the Linux host kernel. Only the disposable QEMU guest loads
experimental modules. Never run insmod or rmmod in the container.

## First run

Install Git and rootless Podman using your distribution's package manager.
Run these commands as your regular user. Allow network access to GitHub,
Docker Hub, Ubuntu mirrors and kernel.org. Budget 40 GB of free space
where Podman stores volumes, and preferably 16 GB RAM.

```bash
git clone https://github.com/slashprog/kernel-labs.git
cd kernel-labs
podman info --format '{{.Host.Security.Rootless}}'
podman ps -a --filter name=kernellab74
podman volume ls --filter name=kernellab74-work
```

Proceed only if Podman reports rootless mode and neither resource
belongs to an unrelated project.

```bash
./lab.sh minimal
./lab.sh day0
```

KernelLab creates a container called
`kernellab74` and a persistent volume called `kernellab74-work`. Reserve
these names for this lab. The first run downloads a digest-pinned
multi-architecture Ubuntu image and compiles Linux. Subsequent runs
reuse the volume. Day 0 generates local documentation and editor files,
boots standard and debug twice each and runs the 60-second telemetry
check. Reports appear under `reports/` in the checkout.

## Module development

Open the guest from terminal 1 in the checkout.

```bash
./lab.sh shell debug examples/hello_lab
```

Leave the QEMU prompt open. Edit the example in the checkout, then run
this from terminal 2 in the same directory.

```bash
./lab.sh reload debug examples/hello_lab
```

The guest loads the new module. Check `lsmod` and `dmesg` at the QEMU
prompt. Repeat after saving another change. Type `exit` to power down
the disposable guest.

## Manage the workspace

```bash
podman ps -a --filter name=kernellab74
podman exec -it kernellab74 bash
```

The container user is root inside a user namespace. The workspace
is `/root/KernelLab`. Use `exit` to leave the container. After closing
all guests and waiting for builds to finish, stop it with
`podman stop kernellab74`. The launcher restarts it on demand.
Keep project sources in the host checkout and back up any work stored
only in the volume. Removing the volume deletes its contents.

## Acceleration

KernelLab passes /dev/kvm to the container on creation if the current
user can access it. The launcher probes QEMU and falls back to TCG if
necessary. It uses no privileged container or host kernel module tools.
Check `KernelLab accelerator` in the serial output or the Day 0 JSON.
To request software emulation explicitly, run

```bash
KERNELLAB_ACCEL=tcg ./lab.sh shell minimal
```

If the runtime rejects keep-groups, use a rootless Podman installation
with crun. KVM access is determined at container creation. Avoid changing
global device permissions for the course.

## ARM64

The same entry point selects native ARM64 and QEMU virt on a 64-bit Linux
host. Raspberry Pi 5 is untested. Use a 64-bit OS with Podman, an SSD
for the build volume and adequate cooling. A Pi validation run should
check both guest CPUs, module reload and the Day 0 report. Report host
page size with `getconf PAGESIZE` and the actual acceleration mode.

## Linux x86_64 validation

On Omarchy 4.6.1 with rootless Podman 6.2.1 and QEMU 10.2.1, Linux
7.4.0 standard and debug each passed two KVM cold boots and external
Rust module checks. Day 0 passed with 14,939,302 telemetry records in
60 seconds on debug. This count describes one run and is not a threshold.
The workspace used rustc 1.93.1, bindgen 0.72.1 and Clang 21.1.8.

Minimal passed with both KVM and software emulation. A live edit and
reload preserved guest state. A deliberate compilation failure left
the previous module loaded and available for clean removal.

The complete `./lab.sh all` run passed on KVM. The debug shell also
preserved guest state across a rebuild and reload of hello_lab and
allowed manual unload. A reload after poweroff failed as expected.
