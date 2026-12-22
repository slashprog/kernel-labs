#!/bin/bash
# Standalone entry point shipped with the release. Requires macOS Git and Lima.
set -euo pipefail
cd "$(dirname "$0")"
payload=(Image-minimal Image-standard Image-debug tree-minimal.tar.zst tree-standard.tar.zst
  tree-debug.tar.zst docs-standard.tar.zst docs-debug.tar.zst linux-7.4.tar.xz
  packages.tar course.bundle build-prefix REVISION restore.sh)
check_manifest() {
  local list=$1
  shift
  diff -u <(printf '%s\n' "$@" | LC_ALL=C sort) <(awk '{print $2}' "$list" | LC_ALL=C sort)
  if command -v shasum >/dev/null; then
    shasum -a 256 -c "$list"
  else
    sha256sum -c "$list"
  fi
}
check_manifest SHA256SUMS "${payload[@]}" install.sh ubuntu.img
if [[ ${1:-} == --verify ]]; then exit 0; fi
[[ $# == 0 && $(uname -sm) == 'Darwin arm64' ]] || { echo "Usage on Apple Silicon: bash install.sh [--verify]" >&2; exit 2; }
command -v limactl >/dev/null || { echo "Install Lima before going offline" >&2; exit 1; }
vm=kernellab74-offline
target=${KERNELLAB_DEST:-$HOME/KernelLab-offline}
revision=$(cat REVISION)
[[ $revision =~ ^[0-9a-f]{40}$ && $target == /* ]]
if [[ -e $target && ! -f $target/.offline-revision && ! -f $target/.offline.yaml ]]; then
  echo "Choose an unused KERNELLAB_DEST. Preserving $target" >&2
  exit 1
fi
if [[ ! -e $target ]]; then
  git clone --quiet course.bundle "$target"
  git -C "$target" remote remove origin
  git -C "$target" switch -qc participant "$revision"
  touch "$target/.offline-revision"
fi
[[ $(git -C "$target" rev-parse HEAD) == "$revision" || $(cat "$target/.offline-revision" 2>/dev/null) == "$revision" ]] ||
  { echo "Preserving an existing checkout at $target" >&2; exit 1; }
cd "$target"
git merge-base --is-ancestor "$revision" HEAD
cd - >/dev/null
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
# Keep the original image location in the instance config after the media is removed.
config="$target/.offline.yaml"
if [[ ! -f $config ]]; then
  case "$PWD" in *[!a-zA-Z0-9_./\ -]*) echo "Use a simple bundle path" >&2; exit 2;; esac
  sed -e "s|https://.*img$|$PWD/ubuntu.img|" -e 's/^memory: .*/memory: 8GiB/' \
    "$target/kernellab74.yaml" > "$temp/base.yaml"
  printf 'user:\n  name: student\n  home: /home/student\n' >> "$temp/base.yaml"
  cp "$temp/base.yaml" "$config"
fi
instance="${LIMA_HOME:-$HOME/.lima}/$vm"
if [[ ! -d $instance ]]; then
  limactl create --tty=false --name="$vm" "$config"
fi
cmp "$config" "$instance/lima.yaml"
if [[ $(limactl list "$vm" --format '{{.Status}}') != Running ]]; then
  limactl start --tty=false "$vm"
fi
remote() { limactl shell --workdir=/ "$vm" "$@"; }
if ! remote bash -ec 'test "$(cat "$HOME/KernelLab/.prebuilt" 2>/dev/null)" = "$1"' lab "$revision"; then
  awk '$2 != "ubuntu.img" && $2 != "install.sh"' SHA256SUMS > "$temp/payload.sha256"
  COPYFILE_DISABLE=1 tar -cf - "${payload[@]}" -C "$temp" payload.sha256 |
    remote bash -ec '
      set -eu
      work=$(mktemp -d)
      trap "rm -rf -- \"$work\"" EXIT
      cd "$work"
      tar -xf -
      sha256sum --check --quiet payload.sha256
      sudo unshare --net -- sudo -Hu "$USER" bash restore.sh
    '
fi
echo "$revision" > "$target/.offline-revision"
echo "Offline checkout: $target"
echo "Run ./lab.sh day0 from that directory."
