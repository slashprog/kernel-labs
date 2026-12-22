#!/bin/bash
set -euo pipefail
profile=${1:-minimal}
case "$profile" in minimal|standard|debug) ;; *) exit 2 ;; esac
mode=${2:-test}
case "$mode" in test|shell|day0) ;; *) exit 2 ;; esac
cd "$HOME/KernelLab/build/$profile"
case $(uname -m) in
  x86_64)
    machine=pc cpu=max serial=ttyS0 transport=virtio-serial-pci
    image=arch/x86/boot/bzImage
    console="console=ttyS0,115200 earlyprintk=serial,ttyS0,115200"
    ;;
  aarch64)
    machine=virt cpu=cortex-a72 serial=ttyAMA0 transport=virtio-serial-device
    image=arch/arm64/boot/Image
    console="console=ttyAMA0 earlycon=pl011,0x9000000"
    ;;
  *) exit 2 ;;
esac
emulator=qemu-system-$(uname -m)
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
  echo "$serial" > "$root/interactive"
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
  dmesg -n 7
  sh /guest-reload.sh &
  cd /modules
  echo "KernelLab QEMU guest. Sample: /rust_minimal.ko. Type exit to power down."
  ls -l
  export PS1="qemu-$(uname -r) # "
  tty=/dev/$(cat /interactive)
  setsid -c sh -i <"$tty" >"$tty" 2>&1 || :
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
dmesg | grep -F 'Rust minimal sample (init)'
dmesg | grep -F 'Rust minimal sample (exit)'
echo "KERNELLAB PASS"
poweroff -f
INIT
chmod +x "$root/init"
archive=initramfs.cpio
if [[ $mode != test ]]; then archive="$work/session.cpio"; fi
(cd "$root" && find . | cpio -o -H newc --owner=0:0) > "$archive"
accel=tcg
if [[ ${KERNELLAB_ACCEL:-auto} != tcg && -c /dev/kvm ]] &&
    timeout 8 "$emulator" -machine "$machine,accel=kvm" \
    -cpu host -smp 2 -S -nodefaults -display none -monitor stdio <<<quit >/dev/null 2>&1; then
  accel=kvm
  cpu=host
fi
echo "KernelLab accelerator: $accel"
# Avoid interleaving asynchronous PCI printk with serial readiness markers.
if [[ $machine == pc ]]; then console="$console quiet"; fi
qemu=("$emulator" -machine "$machine,accel=$accel" -cpu "$cpu" -smp 2 -m 1024M
  -nodefaults -display none -serial stdio -nic none -no-reboot
  -kernel "$image" -initrd "$archive"
  -append "$console panic=1 rdinit=/init")
if [[ $mode == shell ]]; then
  "${qemu[@]}" -device "$transport" \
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
