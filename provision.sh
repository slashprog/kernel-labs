#!/bin/bash
set -euo pipefail
lock=$(cd "$(dirname "$0")" && pwd)/packages.lock
cd "$HOME"
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 && ( $(uname -m) == aarch64 || $(uname -m) == x86_64 ) ]]
mkdir -p KernelLab
cd KernelLab
mapfile -t packages < "$lock"
if [[ -f .prebuilt ]]; then
  for pin in "${packages[@]}"; do
    [[ $(dpkg-query -W -f='${Version}' "${pin%%=*}") == "${pin#*=}" ]] ||
      { echo "Incorrect offline package: $pin" >&2; exit 1; }
  done
  echo "Using offline release $(cat .prebuilt)"
  exit 0
fi
if [[ $(uname -m) == x86_64 ]]; then
  packages=("${packages[@]/qemu-system-arm=/qemu-system-x86=}" seabios=1.17.0-1ubuntu1)
fi
packages+=(ca-certificates=20261130ubuntu0.26.04.1 kmod=34.2-2ubuntu2 file=1:5.46-5build2)
if [[ ${KERNELLAB_WSL:-0} == 1 && ${1:-} != --packages ]]; then
  for pin in "${packages[@]}"; do
    [[ $(dpkg-query -W -f='${Version}' "${pin%%=*}") == "${pin#*=}" ]] ||
      { echo "Run lab.ps1 setup to restore $pin" >&2; exit 1; }
  done
else
  admin=()
  if (( EUID != 0 )); then admin=(sudo); fi
  "${admin[@]}" apt-get update
  "${admin[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
  if [[ ${1:-} == --packages ]]; then exit 0; fi
fi
dpkg-query -W > packages.tsv
archive=linux-7.4.tar.xz
verify() {
  echo "59e4a4492710120c2bbbb4308a230137d40e5c3addfda656ef443153f02c5db6  $archive" | sha256sum -c -
}
if ! verify 2>/dev/null; then
  curl -fSL --retry 4 "https://cdn.kernel.org/pub/linux/kernel/v7.x/$archive" -o "$archive"
  verify
fi
if [[ ! -d src-7.4 ]]; then
  temp=$(mktemp -d .extract.XXXXXX)
  tar -xf "$archive" -C "$temp"
  mv "$temp/linux-7.4" src-7.4
  rmdir "$temp"
fi
