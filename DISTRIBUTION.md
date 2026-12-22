# KernelLab offline distribution

## Supported target

See the [Apple Silicon walkthrough](macOS_ARM64_setup.md) for participant
installation and testing. Linux and Windows use source builds, including
on ARM64. The Lima release is specific to macOS.

Release v0.2.0 targets Apple Silicon, Lima VZ, Ubuntu 26.04 ARM64 and
Linux 7.4. The release is a directory of separately downloadable assets.
Keep the files together. Installation uses macOS Bash, Git, shasum, tar
and a working Lima installation including its guest agent. The media
does not bootstrap Homebrew, Lima or Apple's command-line tools.

See [editor preparation](VSCODE_SETUP.md#troubleshooting-and-offline-preparation)
for optional VS Code staging. The release contains no VS Code binaries
and requires no editor for readiness testing.

## Release contents

| Asset | Purpose |
| --- | --- |
| install.sh, restore.sh | macOS entry point and Ubuntu restore script |
| SHA256SUMS | SHA-256 of every other release asset |
| REVISION, course.bundle | Full Git commit ID and repository history with the release tag |
| ubuntu.img | Unmodified Ubuntu 26.04 ARM64 cloud image dated 20261212 |
| packages.tar | 98 verified Ubuntu packages selected against that image |
| linux-7.4.tar.xz | Pinned upstream source, shared by all three build trees |
| Image-{minimal,standard,debug} | Uncompressed ARM64 boot images |
| tree-PROFILE.tar.zst | Configuration, generated headers, scripts, Module.symvers, Rust metadata, proc macros and matching sample |
| docs-{standard,debug}.tar.zst | rustdoc and rust-project.json for each Day 0 target |
| build-prefix | Original workspace prefix used to relocate editor and documentation paths |

All binaries remain subject to their upstream licenses. Preserve the Linux
source and package copyright notices when distributing course media.
Use the release notes or another trusted channel to authenticate the
manifest digest. Checksums alone cannot detect replacement of both the
manifest and the files by an untrusted distributor.

## Instructor build

On a clean, connected Apple Silicon instructor checkout with a working
Lima installation and the exact release tag checked out, run

```bash
./lab.sh bundle
```

The command runs the minimal build and Day 0, then exports the verified
trees, Linux archive, Ubuntu base image, APT payload and Git bundle into
`dist/<tag>-arm64/`. It refuses to replace an existing output directory.
Use `./lab.sh bundle --prepared` only with the matching build VM running
after a successful Day 0 and minimal build on the same revision. Use a
clean source tree for instructor builds. A dedicated online build VM
avoids distributing local code changes. Never export a participant disk.

The Ubuntu image digest comes from kernellab74.yaml. The additional
packages are versioned and hashed in distribution/arm64.lock. The builder
uses matching APT cache files first and downloads missing ones at their
exact versions. Retain the release assets because Ubuntu mirrors can
retire versions. Regenerate the lock when changing the base image or
toolchain. Resolve packages.lock with APT against a fresh image's
/var/lib/dpkg/status with no recommended packages, then verify the
selected versions against signed APT metadata. The lock contains the
SHA-256, APT archive filename and package=version on each line.

Archives use sorted entries, normalized owner IDs and fixed tar
timestamps. The reproducibility guarantee is restoration of the same
verified binaries. Independent source builds can differ with the build
path, generated documentation, tool versions and host environment.

## Isolation and recovery

The dedicated VM boots from a local image and has no host mounts.
The restore script runs in a separate network namespace with only
loopback. APT receives only local DEBs and has no configured mirrors.
The installer reconstructs the Kbuild Makefiles and source links and
updates generated document paths for the new Linux home. It stages the
workspace before moving it into place. SSH to Lima remains available.
The full offline Day 0 runner also executes in a network namespace.
This does not disable the Lima VM's network globally.

The prepared trees support external modules. Use the connected source
workflow to change kernel configuration or rebuild the kernel. The
offline launcher checks key installed hashes and package versions.
Keep participant edits in the Git checkouts, outside generated trees.
A different release needs a separate installation plan. Back up work
before retiring any VM. If verification fails, restore the named asset
from the same trusted release and repeat installation. A failure after
installation requires diagnosis of the local tree. Reinstalling the same
revision intentionally avoids overwriting existing work.
