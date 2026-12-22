#!/bin/bash
# Assemble release assets on a connected instructor Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 0 || ( $# == 1 && $1 == --prepared ) ]] || { echo 'Usage: ./lab.sh bundle [--prepared]' >&2; exit 2; }
[[ ! -e .offline.yaml && $(uname -sm) == 'Darwin arm64' ]]
[[ -z $(git status --porcelain) ]] || { echo "Commit changes before packaging" >&2; exit 1; }
tag=$(git describe --tags --exact-match HEAD)
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Use a vX.Y.Z release tag" >&2; exit 1; }
if [[ $# == 0 ]]; then
  ./lab.sh minimal
  ./lab.sh day0
fi
cmp kernellab74.yaml "${LIMA_HOME:-$HOME/.lima}/kernellab74/lima.yaml"
remote() { limactl shell --workdir=/ kernellab74 "$@"; }
mkdir -p dist
out="$PWD/dist/$tag-arm64"
[[ ! -e $out ]] || { echo "Preserving $out" >&2; exit 1; }
stage=$(mktemp -d "$PWD/dist/.bundle.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
url=$(awk '/location:/ {print $3}' kernellab74.yaml)
digest=$(awk -Fsha256: '/digest:/ {print $2}' kernellab74.yaml)
cache="${LIMA_CACHE_HOME:-$HOME/Library/Caches/lima}/download/by-url-sha256/$(printf %s "$url" | shasum -a 256 | cut -d' ' -f1)/data"
if [[ -f $cache ]]; then
  cp "$cache" "$stage/ubuntu.img"
else
  curl -fsSL --retry 4 "$url" -o "$stage/ubuntu.img"
fi
echo "$digest  $stage/ubuntu.img" | shasum -a 256 -c -
remote bash -s < distribution/export.sh
remote bash -ec 'cd ~/KernelLab; cd "$(cat .last-export)"; tar -cf - Image-* tree-* docs-* build-prefix linux-7.4.tar.xz' |
  tar -xf - -C "$stage"
remote bash -ec "$(cat distribution/packages.sh)" <distribution/arm64.lock > "$stage/packages.tar"
cp distribution/{install,restore}.sh "$stage/"
git bundle create "$stage/course.bundle" HEAD "refs/tags/$tag"
git rev-parse HEAD > "$stage/REVISION"
(
  cd "$stage"
  export LC_ALL=C
  shasum -a 256 * > SHA256SUMS
  bash install.sh --verify
)
mv "$stage" "$out"
echo "$out"
