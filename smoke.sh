#!/bin/bash
set -euo pipefail
profile=${1:-minimal}
case "$profile" in minimal|standard|debug) ;; *) exit 2 ;; esac
mode=${2:-test}
case "$mode" in test|shell|day0) ;; *) exit 2 ;; esac
cd "$HOME/KernelLab/build/$profile"
work=$(mktemp -d)
root=$work/root
mkdir "$root"
trap 'rm -rf "$work"' EXIT
mkdir "$root"/{bin,dev,proc,sys,tmp}
if [[ $mode == shell ]]; then
  mkdir -p -m 700 .live
  exec 9>.live/lock
  flock -n 9 || { echo "A $profile shell is already running" >&2; exit 1; }
  cp "$HOME/KernelLab/scripts/guest-reload.sh" "$root/guest-reload.sh"
  inbox="$HOME/KernelLab/modules/$profile"
  mkdir -p "$inbox" "$root/modules"
  for ko in "$inbox"/*.ko; do
    [[ -f $ko && ! -L $ko ]] || continue
    cp "$ko" "$root/modules/"
  done
  if [[ -n ${3:-} ]]; then
    # The current Mac build takes precedence over same-named inbox files.
    cp "$3/out/"*.ko "$root/modules/"
  fi
  touch "$root/interactive"
fi
if [[ $mode == day0 ]]; then
  cp "$HOME/KernelLab/scripts/day0/guest.sh" "$root/day0"
  cp "$3/hello_lab.ko" "$root/"
  if [[ $4 == stress ]]; then
    cp "$3/rust_telemetry.ko" "$3/stress" "$root/"
  fi
fi
cp "$(command -v busybox)" "$root/bin/"
cp samples/rust/rust_minimal.ko "$root/"
echo "7.4.0-$profile" > "$root/release"
cat > "$root/init" <<'INIT'
#!/bin/busybox sh
export PATH=/bin
/bin/busybox --install -s /bin
mount -t devtmpfs devtmpfs /dev
exec </dev/console >/dev/console 2>&1
set -e
mount -t proc proc /proc
mount -t sysfs sysfs /sys
uname -a
[ "$(uname -r)" = "$(cat /release)" ]
if [ -f /day0 ] || [ -f /interactive ]; then
  if grep -qw debugfs /proc/filesystems; then mount -t debugfs debugfs /sys/kernel/debug; fi
  if grep -qw tracefs /proc/filesystems; then mount -t tracefs tracefs /sys/kernel/tracing; fi
fi
if [ -f /day0 ]; then
  sh /day0
  poweroff -f
  exit 1
fi
if [ -f /interactive ]; then
  sh /guest-reload.sh &
  cd /modules
  echo "KernelLab QEMU guest. Sample: /rust_minimal.ko. Type exit to power down."
  ls -l
  export PS1="qemu-$(uname -r) # "
  setsid -c sh -i </dev/ttyAMA0 >/dev/ttyAMA0 2>&1 || :
  poweroff -f
  exit 1
fi
insmod /rust_minimal.ko
grep '^rust_minimal ' /proc/modules
if insmod /rust_minimal.ko; then exit 1; fi
echo "Duplicate load rejected"
rmmod rust_minimal
cat /proc/modules
[ -z "$(cat /proc/modules)" ]
echo "KERNELLAB PASS"
poweroff -f
INIT
chmod +x "$root/init"
archive=initramfs.cpio
if [[ $mode != test ]]; then archive="$work/session.cpio"; fi
(cd "$root" && find . | cpio -o -H newc --owner=0:0) > "$archive"
accel=tcg
cpu=cortex-a72
if [[ -c /dev/kvm ]] && timeout 8 qemu-system-aarch64 -machine virt,accel=kvm \
    -cpu host -smp 2 -S -nodefaults -display none -monitor stdio <<<quit >/dev/null 2>&1; then
  accel=kvm
  cpu=host
fi
echo "KernelLab accelerator: $accel"
qemu=(qemu-system-aarch64 -machine "virt,accel=$accel" -cpu "$cpu" -smp 2 -m 1024M
  -nodefaults -display none -serial stdio -nic none -no-reboot
  -kernel arch/arm64/boot/Image -initrd "$archive"
  -append 'console=ttyAMA0 earlycon=pl011,0x9000000 panic=1 rdinit=/init')
if [[ $mode == shell ]]; then
  "${qemu[@]}" -device virtio-serial-device \
    -chardev socket,id=lab,path=.live/port,server=on,wait=off \
    -device virtserialport,chardev=lab,name=kernellab.reload
  exit
fi
if [[ $mode == day0 ]]; then
  echo "DAY0 LAUNCH"
  exec timeout 240 "${qemu[@]}" </dev/null
fi
timeout 120 "${qemu[@]}" </dev/null | tee serial.log
grep -Fq "Rust minimal sample (init)" serial.log
grep -Fq "Rust minimal sample (exit)" serial.log
grep -Fq "File exists" serial.log
grep -q '^KERNELLAB PASS' serial.log
