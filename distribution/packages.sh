#!/bin/bash
# Receive only the packages selected against the pristine pinned ARM64 image.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
while read -r hash file spec; do
  if [[ -f /var/cache/apt/archives/$file ]]; then
    cp "/var/cache/apt/archives/$file" "$file"
  else
    apt-get download "$spec" >&2
  fi
  echo "$hash  $file" | sha256sum --check --quiet
  mv "$file" "${spec%%=*}.deb"
done
tar --mtime=@0 --owner=0 --group=0 --numeric-owner -cf - *.deb
