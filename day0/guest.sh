#!/bin/busybox sh
set -e
echo "DAY0 STEP cpu-and-filesystems"
[ "$(grep -c '^processor' /proc/cpuinfo)" = 2 ]
for pair in /dev:devtmpfs /proc:proc /sys:sysfs /sys/kernel/debug:debugfs /sys/kernel/tracing:tracefs; do
  grep -F " ${pair%:*} ${pair#*:} " /proc/mounts
done
test -r /sys/kernel/tracing/available_tracers
echo "DAY0 READY"
echo "DAY0 STEP external-module"
insmod /hello_lab.ko
grep '^hello_lab ' /proc/modules
dmesg | grep -F 'Hello from KernelLab!'
rmmod hello_lab
dmesg | grep -F 'Goodbye from KernelLab!'
if grep -q '^hello_lab ' /proc/modules; then exit 1; fi
if [ -f /stress ]; then
  echo "DAY0 STEP telemetry-load"
  insmod /rust_telemetry.ko
  test -c /dev/rust_telemetry
  echo "DAY0 STEP stress"
  /stress
  echo "DAY0 STEP telemetry-unload"
  rmmod rust_telemetry
  test ! -e /dev/rust_telemetry
fi
echo "DAY0 COMPLETE"
