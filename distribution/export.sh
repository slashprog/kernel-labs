#!/bin/bash
# Run as the build user in the online Ubuntu workspace.
set -euo pipefail
cd "$HOME/KernelLab"
[[ $(uname -m) == aarch64 ]]
out=$(mktemp -d "$HOME/KernelLab/export.XXXXXXXX")
echo "$out" > .last-export
export LC_ALL=C
archive() {
  local name=$1
  shift
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
    --exclude='*.cmd' --exclude='*.o' --exclude='*.a' \
    -cf - "$@" | zstd -q -T4 -6 -o "$out/$name.tar.zst"
}
echo '59e4a4492710120c2bbbb4308a230137d40e5c3addfda656ef443153f02c5db6  linux-7.4.tar.xz' | sha256sum -c -
cp linux-7.4.tar.xz "$out/"
for p in minimal standard debug; do
  (
    cd "build/$p"
    test "$(cat include/config/kernel.release)" = "7.4.0-$p"
    test -s Module.symvers && test -s rust/libkernel.rmeta || exit 1
    test "$(modinfo -F vermagic samples/rust/rust_minimal.ko | cut -d' ' -f1)" = "7.4.0-$p"
    cp arch/arm64/boot/Image "$out/Image-$p"
    archive "tree-$p" .config Module.symvers System.map arch/arm64/include include scripts rust \
      samples/rust/rust_minimal.ko
    if [[ $p != minimal ]]; then
      test -s Documentation/output/rust/rustdoc/kernel/index.html
      archive "docs-$p" Documentation/output/rust/rustdoc rust-project.json
    fi
  )
done
printf '%s\n' "$HOME/KernelLab" > "$out/build-prefix"
du -sh "$out"
