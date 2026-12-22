# KernelLab on Apple Silicon

The Mac runs Lima with Apple's Virtualization.framework. The dedicated
`kernellab74` VM has eight CPUs, 12 GiB RAM, an 80 GiB virtual disk and
no host directory mounts. Lima checks the dated Ubuntu 26.04 ARM64
cloud image against the SHA-256 in kernellab74.yaml.

The development VM keeps the Linux tree, build output and logs in
`~/KernelLab`. Keep participant projects in sibling directories outside
the kernel tree. Rebuilding resets the kernel configuration. The lab
never installs its kernel or modules in Ubuntu.

QEMU runs inside Ubuntu using TCG so nested virtualization is unnecessary.
The ARM64 virt machine receives only an Image and a newc initramfs.
It has a serial console, 1 GiB RAM, no persistent disk and no NIC.
A guest panic discards guest state while leaving the development tree intact.
Module loading and unloading take place only in QEMU. Interactive guests
add a VirtIO serial port connected to a profile-specific Unix socket in
Lima. The guest receiver checks the release and module digest and reports
the insertion result over that port. The serial login console remains
separate. No shared filesystem or network connection is required.

## Host inventory on 2026-12-21

macOS 27.2.1, Apple M4 Pro, 12 cores, 24 GiB RAM. The project volume
had 181 GiB free. ~/.lima pointed to /Volumes/Vashistha/VM/lima with
1.6 TiB free. Homebrew 7.0.21 under /opt/homebrew supplied Lima 2.3.0
and host QEMU 11.1.4. Both ARM64 and x86_64 system emulators were present.
The lab uses Ubuntu's QEMU. The pre-existing bpftrace-lab was stopped.

Intel Macs, Windows and native Linux remain untested.

## Linux 7.4 profiles

All three start with ARM64 allnoconfig and share the Rust, module,
serial console and initramfs settings in build.sh.

| Profile | Intended use | Additional features |
| --- | --- | --- |
| minimal | Fast module exercises | Common settings only |
| standard | Filesystem, networking and driver labs | ext4, IPv4, Unix sockets, VirtIO MMIO block and network drivers, debugfs and /proc/config.gz |
| debug | Diagnose locking and execution paths | Standard plus lockdep, lock correctness checks, atomic sleep checks, list validation and ftrace function tracing |

Standard targets the QEMU virt platform. Debug focuses on runtime
diagnostics. Neither requires physical devices. The smoke test leaves
the virtual disk and NIC disconnected, so it does not test device I/O.

Provisioning extracts a clean source tree in ~/KernelLab/src-7.4 and
preserves any earlier in-tree build under linux-7.4. KBUILD_OUTPUT
isolates each build under ~/KernelLab/build/<profile>. Its .config,
arch/arm64/boot/Image, samples/rust/rust_minimal.ko, initramfs.cpio
and serial.log belong together. The release suffix identifies the
profile in uname and module version information. The build checks
required options after olddefconfig resolves dependencies.
