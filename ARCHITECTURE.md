# KernelLab architecture

## Apple Silicon

The Mac runs Lima with Apple's Virtualization.framework. The dedicated
`kernellab74` VM has eight CPUs, 12 GiB RAM, an 80 GiB virtual disk and
no host directory mounts. Lima checks the dated Ubuntu 26.04 ARM64
cloud image against the SHA-256 in kernellab74.yaml.

The development VM keeps the Linux tree, build output and logs in
`~/KernelLab`. Keep participant projects in sibling directories outside
the kernel tree. Rebuilding resets the kernel configuration. The lab
never installs its kernel or modules in Ubuntu.

QEMU runs in Ubuntu with two vCPUs. When /dev/kvm is a character device,
the launcher probes a paused two-CPU ARM64 virt machine with KVM and the
host CPU. On probe failure or without KVM it uses TCG and Cortex-A72.
The real boot explicitly selects one accelerator. Each successful Day 0
boot records that mode and checks the online CPU count.
The ARM64 virt machine receives only an Image and a newc initramfs.
It has a serial console, 1 GiB RAM, no persistent disk and no NIC.
A guest panic discards guest state while leaving the development tree intact.
Module loading and unloading take place only in QEMU. Interactive guests
add a VirtIO serial port connected to a profile-specific Unix socket in
Lima. The guest receiver checks the release and module digest and reports
the insertion result over that port. The serial login console remains
separate. No shared filesystem or network connection is required.

## VS Code execution boundary

The [editor launcher](vscode.sh) includes Lima's generated SSH connection
settings for the selected VM. Remote SSH runs the extension host inside
Ubuntu. [The task generator](vscode/editor.py) creates profile-specific
workspaces under `~/KernelLab/.editor` and adds participant crate roots
to a separate copy of Kbuild's Rust project using the sample's dependencies
and configuration. The original build metadata stays intact.

On Windows, [vscode.ps1](vscode.ps1) checks the registered WSL2 import
and [stages the runtime](vscode/wsl.sh) as student via the existing
workspace checks. Native Remote WSL uses the distro default account.
First launch changes a quiet root-default import to student and checks
the effective account before opening the remote workspace. This may
restart only KernelLab74. No SSH service is involved. Windows ARM64 is
experimental and untested.

Tasks run as the Lima user or WSL student with separate process arguments.
WSL tasks set `KERNELLAB_WSL=1` so Day 0 checks installed pins without sudo.
Saved projects
under `~/KernelLab/labs` are copied to a temporary build directory.
Only a successful single-module build reaches the existing release and
digest checks in the reload path. The QEMU terminal uses the same serial
channel as the CLI. The editor connects only to Ubuntu.

## Host inventory on 2026-12-21

macOS 27.2.1, Apple M4 Pro, 12 cores, 24 GiB RAM. The project volume
had 181 GiB free. ~/.lima pointed to /Volumes/Vashistha/VM/lima with
1.6 TiB free. Homebrew 7.0.21 under /opt/homebrew supplied Lima 2.3.0
and host QEMU 11.1.4. Both ARM64 and x86_64 system emulators were present.
The lab uses Ubuntu's QEMU. The pre-existing bpftrace-lab was stopped.

## Linux and Windows

workspace.sh selects the execution environment. Linux uses a rootless
Podman container from a digest-pinned multi-architecture Ubuntu image.
The `kernellab74-work` volume holds `/root/KernelLab` in `kernellab74`. The container shares the host
kernel and gets no module-loading capability. Windows imports a pinned
Ubuntu Base tarball into a dedicated WSL2 distribution. Setup installs
packages as root. In `KernelLab74` the student account owns `/home/student/KernelLab`. No module
is inserted in the shared WSL kernel.

| Ubuntu architecture | Kbuild output | QEMU | Serial | Live updates |
| --- | --- | --- | --- | --- |
| x86_64 | arch/x86/boot/bzImage | pc | ttyS0 | virtio-serial-pci |
| aarch64 | arch/arm64/boot/Image | virt | ttyAMA0 | virtio-serial-device |

KVM is probed inside the workspace. TCG selects max on x86 and Cortex-A72
on ARM. Hardware testing covers Apple Silicon and Windows x86_64 with
TCG and Linux x86_64 with KVM and TCG. Windows ARM64 and Linux ARM64 await hardware
validation. See the [platform matrix](README.md#choose-your-setup-guide).

On every backend, the launcher copies a host project into a temporary
Ubuntu directory for Kbuild. Reload checks the selected module's release
before sending it to the running profile over VirtIO serial. A build
failure leaves the guest untouched. If insertion fails after removal,
the receiver tries to restore the previous file from `/modules`.

## Linux 7.4 profiles

All three start with native allnoconfig and share the Rust, module,
serial console and initramfs settings in build.sh.

| Profile | Intended use | Additional features |
| --- | --- | --- |
| minimal | Fast module exercises | Common settings only |
| standard | Filesystem, networking and driver labs | ext4, IPv4, Unix sockets, VirtIO block and network drivers, debugfs, syscall tracing, tracefs and /proc/config.gz |
| debug | Diagnose locking and execution paths | Standard plus lockdep, lock correctness checks, atomic sleep checks, list validation and ftrace function tracing |

Both profiles use PCI on x86_64 and MMIO on ARM64 for VirtIO. Debug focuses on runtime
diagnostics. Neither requires physical devices. The smoke test leaves
the virtual disk and NIC disconnected, so it does not test device I/O.

Provisioning extracts a clean source tree in ~/KernelLab/src-7.4 and
preserves any earlier in-tree build under linux-7.4. KBUILD_OUTPUT
isolates each build under ~/KernelLab/build/<profile>. Its .config,
architecture-specific image (see table above) and sample module must
match. Smoke tests write `initramfs.cpio` and `serial.log` in that
directory. Interactive and Day 0 boots use temporary initramfs files. The release suffix identifies the
profile in uname and module version information. The build checks
required options after olddefconfig resolves dependencies.

## Day 0 execution boundary

The launcher creates a unique log and JSON report under `reports/` in
the host checkout. On Windows, lab.sh writes there via the WSL mount.
Ubuntu runs day0/check.py. It keeps the standard and debug source metadata
in their respective Kbuild output directories, compiles external examples
in temporary directories and launches a fresh QEMU process for each boot.
The guest runs day0/guest.sh from the initramfs. Serial milestones identify
the active check. A pass requires both a completion marker and power-down.
The host keeps reports independent of disposable filesystems and out of Git.

The reference module in day0/rust_telemetry.rs registers /dev/rust_telemetry
through Rust's miscdevice API. All opens share a mutex-protected 64-entry FIFO.
The 24-byte records hold three native-endian u64 fields for sequence,
monotonic timestamp and deterministic value. The device rejects invalid
write sizes and returns EAGAIN for an empty read or full write.

The static guest program in day0/stress.c tests empty, invalid and full
operations before using separate injector and reader processes. A zero
sequence terminates the stream. The reader checks ordering, timestamp
monotonicity, payload and producer exit. The guest measures elapsed time
using CLOCK_MONOTONIC, including the final drain. This readiness fixture
uses a user-space producer. The periodic in-kernel sampler, blocking reads
and versioned ABI are later course exercises.

## Offline distribution boundary

The [release workflow](DISTRIBUTION.md) separates the connected builder
from a new kernellab74-offline instance. Only the pinned cloud image,
selected packages, upstream source, generated SDK files and Git history
cross that boundary. No VM disk, SSH credentials or participant home is
exported. The Linux account is student. A release marker binds the
offline Mac checkout to the installed Ubuntu workspace. The launcher
checks its profile outputs and consumes them without invoking a kernel
rebuild. The external module build and disposable guest remain unchanged.
