# Day 0 instructor guide

Before the first session, have participants run `./lab.sh day0` from an
Linux or Apple Silicon checkout and return the generated JSON. The full run needs
network access for source builds and a working platform workspace.
On Windows use `.\lab.ps1 day0` after setup. Reserve time for two local
kernel builds and two rustdoc builds. Stop interactive guests before running
readiness checks. No classroom module belongs in the persistent VM kernel.

## Interpret the report

1. Check `status` before comparing timings. For `fail`, look up
   `first_failed_step` and the corresponding line in the matching log.
   The run stops at the first failure. A partial report is not a pass.
2. Confirm `architecture` matches the guest (x86_64 or aarch64) and the two entries under each of
   `profiles.standard` and `profiles.debug` show the matching 7.4.0 release.
   Each entry represents an independent boot. Check `acceleration`
   separately on each machine. TCG is supported.
3. For Day 1 pacing, allow for the slowest debug `cold_boot_seconds`.
   The timer starts immediately before QEMU launch and stops after the
   guest validates its release, online CPU count and five mounts. It
   excludes compilation, VM startup and initramfs creation.
4. For Day 4, compare `records` divided by `stress_seconds` on the second
   debug boot. The fixed-duration test measures how much work fits in a
   minute. Allow extra time for participants with lower throughput.
   These measurements apply to the virtual lab.

## Recovery

- For a provisioning failure, verify free space, APT connectivity and
  the pinned packages. For a toolchain or metadata failure, read the
  first compiler error above the failing step.
- For an editor failure, check the Linux paths in rust-project.json.
  Use the project under the same profile as the kernel you are building.
- For a guest failure, inspect the last DAY0 STEP marker and serial messages.
  A stuck guest times out after 240 seconds. Fix the cause and rerun
  `./lab.sh day0`. No VM deletion or reset is required.
- A firmware or host policy that disables nested virtualization is
  acceptable when both profiles pass under TCG.

## Boot Linux 7.4 and test a Rust module

From a prepared KernelLab checkout on Linux or Apple Silicon, run `./lab.sh`.
The default is minimal. Choose a profile or run the complete sequence.

```sh
./lab.sh standard
./lab.sh debug
./lab.sh all
```

The last command runs standard, debug and minimal in order, stopping on
the first error. Each run updates only the selected profile outputs.
Allow network access for Ubuntu, APT and kernel.org. The script creates
or starts kernellab74 and checks the Lima YAML before provisioning.
It transfers the required scripts and package lock. Reserve this VM name
for the lab. Repeated runs reuse the extracted kernel tree and regenerate
.config, initramfs.cpio and serial.log.

1. In Ubuntu, provision.sh installs the versions in packages.lock and
   records all installed versions in ~/KernelLab/packages.tsv. It verifies
   the Linux 7.4 archive before extraction. Ubuntu may retire package
   versions. Preserve a package mirror for offline or long-term use.
   Transitive dependencies are recorded but not pinned.
2. build.sh runs make rustavailable with LLVM, starts with allnoconfig,
   and enables the PL011 console, initramfs, modules and Rust sample.
   Inspect ~/KernelLab/src-7.4/samples/rust/rust_minimal.rs and the generated
   ~/KernelLab/build/<profile>/.config.
3. smoke.sh packages static BusyBox, /init and rust_minimal.ko and boots
   QEMU. Check for the init message, a live /proc/modules entry, File exists
   on duplicate insertion, the exit message and KERNELLAB PASS. QEMU
   powers down. Never run the embedded module commands in Ubuntu.

To repeat only the debug guest test from macOS while Lima is running, use

```sh
limactl shell --workdir=/ kernellab74 bash -c 'bash ~/KernelLab/scripts/smoke.sh debug'
```

Stop the development VM when finished with `limactl stop kernellab74`.
The next full run starts it again.

## Original minimal validation on 2026-12-21

Ubuntu 26.04.1 LTS ARM64 ran 7.0.0-48-generic. Rust 1.93.1,
bindgen 0.72.1 and Clang 21.1.8 built Linux 7.4.0 (5.4 MiB Image)
and the 14 KiB sample. QEMU 10.2.1 booted the 2 MiB initramfs twice.
Both runs exercised successful load, rejected duplicate insertion and
successful unload. The first build reported missing rustfmt, now included
in the lock. The first serial console consumed script input. Scripts now
run from files with QEMU stdin redirected from /dev/null. The second run
verified the serial markers and reused the installed packages.

## Profile validation on 2026-12-21

On the same Ubuntu ARM64 VM, `./lab.sh all` completed with exit status 0.
Each guest loaded its own Rust sample, reported a live module, rejected a
duplicate load with File exists, unloaded the module and powered down.
The debug console also reported the lock dependency validator starting.

| Guest release | Image bytes | Rust module bytes |
| --- | ---: | ---: |
| 7.4.0-minimal | 5,574,664 | 13,432 |
| 7.4.0-standard | 8,595,464 | 13,432 |
| 7.4.0-debug | 13,131,784 | 14,008 |

The initial standard configuration lost VIRTIO_BLK during olddefconfig.
The build now enables BLK_DEV and NET_CORE for the VirtIO drivers and
checks resolved options before compilation. An invalid profile returned
status 2 before VM access.

## Day 0 validation on 2026-12-22

Apple M4 Pro, macOS 27.2.1, Lima 2.3.0, Ubuntu 26.04.1 ARM64,
QEMU 10.2.1, Clang 21.1.8, rustc 1.93.1 and bindgen 0.72.1.
This was a repeat run on the existing workspace. Both fresh QEMU boots
per profile used TCG, 2 vCPUs and 1 GiB RAM. The VM did not expose
/dev/kvm, so successful KVM acceleration remains unverified.

| Release | First boot | Second boot | External module |
| --- | ---: | ---: | --- |
| 7.4.0-standard | 0.365 s | 0.369 s | Passed twice |
| 7.4.0-debug | 0.965 s | 0.971 s | Passed twice |

The debug guest verified 5,450,512 FIFO records in 60.002 seconds.
Both profiles passed the local documentation, editor, crate graph and
filesystem checks. The standard guest rejected a deliberately invalid
external module and reported the external-module step. A separate check
with Lima absent from PATH produced a host-preflight failure report.
The three smoke profiles passed, and the interactive debug guest accepted
two successive loads with debugfs and tracefs mounted.

Run `python3 -m unittest discover -s tests` from the repository root with
Python 3.10 or newer for the host-side failure fixtures. They simulate
provisioning failure, wrong release, guest panic and an abbreviated stress
test. The real guest checks run via `./lab.sh day0`.

## Offline classroom preparation

Follow [the distribution guide](DISTRIBUTION.md) to copy the complete
release to each participant. Record the release's trusted manifest
digest separately. Check Git and Lima on the Mac before disconnecting.
Have participants run the installer, then run Day 0 from the offline
checkout. Compare offline_revision across reports before comparing
timings. The offline workspace already has a Git checkout in
~/KernelLab/course. Students can commit locally without a GitHub login.
