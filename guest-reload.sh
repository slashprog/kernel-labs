#!/bin/busybox sh
# Runs only in the initramfs. The port carries metadata and bytes, never commands.
port=/dev/vport0p1
receive() {
  read -r release file size digest <&3 || return 1
  [ "$release" = "$(uname -r)" ] || return 1
  case "$file" in *[!a-zA-Z0-9_.-]*|.*|-*) return 1 ;; *.ko) ;; *) return 1 ;; esac
  [ "$size" -gt 0 ] || return 1
  echo READY >&3
  head -c "$size" <&3 > /tmp/incoming.ko || return 1
  actual=$(sha256sum /tmp/incoming.ko)
  [ "${actual%% *}" = "$digest" ] || { echo "Checksum mismatch" >&3; return 1; }
  name=$(echo "${file%.ko}" | tr - _)
  old="/modules/$file"
  loaded=no
  if [ -d "/sys/module/$name" ]; then
    loaded=yes
    if ! rmmod "$name"; then
      echo "Cannot unload $name (in use?)" >&3
      return 1
    fi
  fi
  if ! insmod /tmp/incoming.ko; then
    if [ "$loaded" = yes ] && [ -f "$old" ] && insmod "$old"; then
      echo "Insertion failed; previous file reloaded" >&3
    else
      echo "Insertion failed; check dmesg and lsmod" >&3
    fi
    return 1
  fi
  mv /tmp/incoming.ko "$old" || { echo "Loaded but could not save file" >&3; return 1; }
  echo OK >&3
}
while [ ! -c "$port" ]; do sleep 0.2; done
exec 3<>"$port"
while :; do
  receive || sleep 0.2
done
