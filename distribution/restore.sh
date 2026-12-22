#!/bin/bash
# Run inside the dedicated offline VM in a network namespace with no external NIC.
set -euo pipefail
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 && $(uname -m) == aarch64 ]]
media=$PWD
lab=$HOME/KernelLab
[[ $(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " ") == lo ]] || { echo "Offline restore requires network isolation" >&2; exit 1; }
sha256sum -c payload.sha256
revision=$(cat REVISION)
[[ $revision =~ ^[0-9a-f]{40}$ ]]
if [[ -e $lab/.prebuilt ]]; then
  [[ $(cat "$lab/.prebuilt") == "$revision" ]] || { echo "Different offline revision installed" >&2; exit 1; }
  echo "Already installed $revision"
  exit 0
fi
[[ ! -e $lab ]] || { echo "Preserving existing $lab" >&2; exit 1; }
mkdir debs
tar -xf packages.tar -C debs
sudo env DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-recommends \
  -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- \
  -o Dir::State::Lists="$media/empty" install "$media"/debs/*.deb
stage=$(mktemp -d "$HOME/.restore.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
git clone --quiet course.bundle "$stage/course"
git -C "$stage/course" remote remove origin
git -C "$stage/course" switch -qc participant "$revision"
test "$(git -C "$stage/course" rev-parse HEAD)" = "$revision"
dpkg-query -W > "$stage/packages.tsv"
tar -xf linux-7.4.tar.xz -C "$stage"
mv "$stage/linux-7.4" "$stage/src-7.4"
for p in minimal standard debug; do
  tree=$stage/build/$p
  mkdir -p "$tree/arch/arm64/boot"
  cp "Image-$p" "$tree/arch/arm64/boot/Image"
  tar --zstd -xf "tree-$p.tar.zst" -C "$tree"
  ln -s ../../src-7.4 "$tree/source"
  printf 'export KBUILD_OUTPUT = %s\ninclude %s/Makefile\n' "$lab/build/$p" "$lab/src-7.4" > "$tree/Makefile"
  if [[ $p != minimal ]]; then
    tar --zstd -xf "docs-$p.tar.zst" -C "$tree"
    python3 - "$tree" "$(cat build-prefix)" "$lab" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
old, new = (s.encode() for s in sys.argv[2:])
for path in [root / "rust-project.json", *(root / "Documentation").rglob("*.html")]:
    data = path.read_bytes()
    if old in data:
        path.write_bytes(data.replace(old, new))
PY
  fi
  (cd "$tree" && sha256sum arch/arm64/boot/Image .config Module.symvers \
    rust/lib*.rmeta rust/lib*.so include/generated/autoconf.h samples/rust/rust_minimal.ko > prebuilt.sha256)
  grep -Fx "7.4.0-$p" "$tree/include/config/kernel.release"
  test -s "$tree/Module.symvers" && test -s "$tree/rust/libkernel.rmeta" || exit 1
done
cp REVISION "$stage/.prebuilt"
mv -T "$stage" "$lab"
echo "Installed $revision"
