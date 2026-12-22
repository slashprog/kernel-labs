# Day 0 instructor guide

Assign the [platform walkthrough](README.md#choose-your-setup-guide)
for each participant's host. Use the [test checklist](README.md#test-checklist)
to distinguish a smoke pass from complete readiness. Apple Silicon,
Linux x86_64 and [Windows x86_64](WINDOWS.md#validation-so-far) have
passed Day 0 on hardware. Schedule a pilot
before relying on a pending platform in class.

Have participants close interactive guests, run `./lab.sh day0` on
Linux or macOS, or `.\lab.ps1 day0` on Windows after setup, and return
the JSON from that run. Source installations need network access and
time for two kernel builds and two rustdoc builds. The Apple Silicon
offline release includes both prepared trees and documentation.
Load experimental modules only in the disposable QEMU guest.

For Apple Silicon and Windows x64 cohorts, [prepare VS Code](VSCODE_SETUP.md) before
class and test a reload using the instructor verifier. Keep the terminal
workflow available. Have participants back up projects stored inside Lima
or KernelLab74. On Windows, finish builds and close lab sessions before
first launch. Check Workspace Trust per profile and run the instructor
verifier without competing guests. Windows ARM64 is experimental and untested.

## Interpret the report

1. Require exit code zero and `status` of `pass` before comparing timings. For `fail`, look up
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
   debug boot. Require at least 60 seconds and more than 64 records.
   The fixed-duration test measures how much work fits in a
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
  the same Day 0 command for that platform.
- A firmware or host policy that disables nested virtualization is
  acceptable when both profiles pass under TCG.

## Boot Linux 7.4 and test a Rust module

Use `./lab.sh` on Linux and macOS. On Windows replace it with `.\lab.ps1`.
The default is minimal. Choose a profile or run the complete sequence.

```sh
./lab.sh standard
./lab.sh debug
./lab.sh all
```

The last command runs standard, debug and minimal in order, stopping on
the first error. Each run updates only the selected profile outputs.
The launcher uses Lima on Apple Silicon, rootless Podman on Linux
and a dedicated WSL2 distribution on Windows. See [architecture](ARCHITECTURE.md)
for workspace paths and boot images.

1. Source builds use the package versions in `packages.lock` with
   architecture-specific additions in `provision.sh`. Windows installs
   packages during setup and checks them on subsequent builds.
   Provisioning records installed versions in `~/KernelLab/packages.tsv`
   and checks the Linux 7.4 archive before extraction. Preserve a mirror
   for long-term use because Ubuntu may retire pinned packages.
   Offline builds verify the prepared files and skip compilation of the kernel.
2. For source builds, build.sh runs make rustavailable with LLVM, starts with allnoconfig,
   and enables the serial console (PL011 on ARM64 or 8250 on x86_64),
   initramfs, modules and Rust sample.
   Inspect ~/KernelLab/src-7.4/samples/rust/rust_minimal.rs and the generated
   ~/KernelLab/build/<profile>/.config.
3. smoke.sh packages static BusyBox, /init and rust_minimal.ko and boots
   QEMU. Check for the init message, a live /proc/modules entry, File exists
   on duplicate insertion, the exit message and KERNELLAB PASS. QEMU
   powers down. Never run the embedded module commands in Ubuntu.

To repeat only the debug guest test from a macOS source setup while Lima is running, use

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
/dev/kvm, so KVM remains unverified on this Mac.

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

The [Omarchy run](LINUX.md#linux-x86_64-validation) also passed both
Day 0 profiles on KVM. Compare timings only with the accelerator,
architecture and profile recorded.

## Offline classroom preparation

Follow [the distribution guide](DISTRIBUTION.md) to copy the complete
release to each participant. Record the release's trusted manifest
digest separately. Check Git and Lima on the Mac before disconnecting.
Have participants run the installer, then run Day 0 from the offline
checkout. Compare offline_revision across reports before comparing
timings. The offline workspace already has a Git checkout in
~/KernelLab/course. Students can commit locally without a GitHub login.
