#!/bin/bash
set -euo pipefail
profile=${1:-minimal}
case "$profile" in minimal|standard|debug) ;; *) exit 2 ;; esac
out="$HOME/KernelLab/build/$profile"
if [[ -f $HOME/KernelLab/.prebuilt ]]; then
  cd "$out"
  sha256sum --check --quiet prebuilt.sha256
  echo "Verified prebuilt $profile"
  exit 0
fi
mkdir -p "$out"
cd "$HOME/KernelLab/src-7.4"
export KBUILD_OUTPUT="$out"
export LLVM=1 KBUILD_BUILD_TIMESTAMP='2026-12-01 00:00:00 UTC' KBUILD_BUILD_USER=lab KBUILD_BUILD_HOST=kernellab KBUILD_BUILD_VERSION=1
export KCONFIG_NOTIMESTAMP=1
make rustavailable
make allnoconfig
config() { scripts/config --file "$out/.config" "$@"; }
config --set-str LOCALVERSION "-$profile" -e EXPERT -e PRINTK -e BUG -e MULTIUSER -e MODULES -e MODULE_UNLOAD \
  -e RUST -e SAMPLES -e SAMPLES_RUST -m SAMPLE_RUST_MINIMAL -e TTY -e SERIAL_AMBA_PL011 \
  -e SERIAL_AMBA_PL011_CONSOLE -e BLK_DEV_INITRD -e BINFMT_ELF -e BINFMT_SCRIPT \
  -e PROC_FS -e SYSFS -e DEVTMPFS -e SHMEM -e TMPFS -e KALLSYMS -e SYSCTL -e CLOCKSOURCE_WATCHDOG -e FILE_LOCKING -e EPOLL -e TIMERFD -e EVENTFD -e AIO -e MEMBARRIER -e RSEQ -e FUTEX -e POSIX_TIMERS -e ARM_PSCI_FW
extra=(VIRTIO_MENU VIRTIO_MMIO VIRTIO_CONSOLE)
if [[ $profile != minimal ]]; then
  extra+=(BLOCK BLK_DEV EXT4_FS NET INET UNIX NETDEVICES NET_CORE VIRTIO_BLK VIRTIO_NET FTRACE FTRACE_SYSCALLS TRACING DEBUG_FS IKCONFIG IKCONFIG_PROC)
fi
if [[ $profile == debug ]]; then
  extra+=(DEBUG_KERNEL PROVE_LOCKING LOCKDEP DEBUG_ATOMIC_SLEEP DEBUG_LIST FUNCTION_TRACER)
fi
for opt in "${extra[@]}"; do config -e "$opt"; done
make olddefconfig
for option in RUST MODULE_UNLOAD SERIAL_AMBA_PL011_CONSOLE BLK_DEV_INITRD BINFMT_ELF BINFMT_SCRIPT PROC_FS DEVTMPFS "${extra[@]}"; do
  grep -qx "CONFIG_$option=y" "$out/.config" || { echo "Missing $option"; exit 1; }
done
grep -x CONFIG_SAMPLE_RUST_MINIMAL=m "$out/.config"
make -j"$(nproc)" Image modules
