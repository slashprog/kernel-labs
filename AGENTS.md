# KernelLab

## Project owner

Chandrashekar Babu — Linux kernel developer,
FOSS technologist and corporate instructor.

## Purpose

Develop a reproducible, cross-platform Linux kernel
training environment for corporate engineering teams.

## Target platforms

- macOS Apple Silicon
- Windows x86_64
- Windows Snapdragon ARM64
- Linux x86_64 and ARM64

## Architecture

- Ubuntu 26.04 LTS development environment
- Lima on macOS
- WSL2 on Windows
- Rootless Podman on Linux
- QEMU disposable experimental guests
- Linux 7.4 with Rust support
- Standard and debug kernel configurations

## Engineering requirements

- Idempotent provisioning scripts.
- Reproducible, version-pinned builds.
- Minimal dependencies on externally hosted images.
- All mandatory labs must work without physical hardware.
- Never load experimental modules into the host kernel.
- Test both successful and failed execution paths.
- Preserve participant source code across guest crashes.
- Document all tested configurations and known limitations.
