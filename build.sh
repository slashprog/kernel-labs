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
  -e RUST -e SAMPLES -e SAMPLES_RUST -m SAMPLE_RUST_MINIMAL -e TTY -e BLK_DEV_INITRD -e BINFMT_ELF -e BINFMT_SCRIPT \
  -e PROC_FS -e SYSFS -e DEVTMPFS -e SHMEM -e TMPFS -e KALLSYMS -e SYSCTL -e CLOCKSOURCE_WATCHDOG -e FILE_LOCKING -e EPOLL -e TIMERFD -e EVENTFD -e AIO -e MEMBARRIER -e RSEQ -e FUTEX -e POSIX_TIMERS
extra=(VIRTIO_MENU VIRTIO_CONSOLE SMP)
case $(uname -m) in
  x86_64)
    image=bzImage
    extra+=(64BIT ACPI PCI VIRTIO_PCI SERIAL_8250 SERIAL_8250_CONSOLE)
    config --set-val NR_CPUS 8 --set-val SERIAL_8250_NR_UARTS 4 --set-val SERIAL_8250_RUNTIME_UARTS 4
    ;;
  aarch64)
    image=Image
    extra+=(VIRTIO_MMIO ARM_PSCI_FW SERIAL_AMBA_PL011 SERIAL_AMBA_PL011_CONSOLE)
    ;;
  *) exit 2 ;;
esac
if [[ $profile != minimal ]]; then
  extra+=(BLOCK BLK_DEV EXT4_FS NET INET UNIX NETDEVICES NET_CORE VIRTIO_BLK VIRTIO_NET FTRACE FTRACE_SYSCALLS TRACING DEBUG_FS IKCONFIG IKCONFIG_PROC)
fi
if [[ $profile == debug ]]; then
  extra+=(DEBUG_KERNEL PROVE_LOCKING LOCKDEP DEBUG_ATOMIC_SLEEP DEBUG_LIST FUNCTION_TRACER)
fi
for opt in "${extra[@]}"; do config -e "$opt"; done
make olddefconfig
for option in RUST MODULE_UNLOAD BLK_DEV_INITRD BINFMT_ELF BINFMT_SCRIPT PROC_FS DEVTMPFS "${extra[@]}"; do
  grep -qx "CONFIG_$option=y" "$out/.config" || { echo "Missing $option"; exit 1; }
done
grep -x CONFIG_SAMPLE_RUST_MINIMAL=m "$out/.config"
make -j"$(nproc)" "$image" modules
