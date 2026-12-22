#!/bin/bash
set -euo pipefail
source ./workspace.sh
[[ $backend == wsl && $(uname -m) == "$1" && $HOME == /home/student ]] ||
  { echo "Expected a native KernelLab74 student workspace ($1)" >&2; exit 1; }
lab=$HOME/KernelLab
[[ -d $lab ]] || { echo "Run lab.ps1 day0 first" >&2; exit 1; }
for path in "$lab" "$lab"/{.editor,labs,src-7.4} "$lab/build/$2"; do
  [[ $(realpath -m "$path") == "$path" ]] ||
    { echo "Keep KernelLab files on the WSL Linux filesystem" >&2; exit 1; }
done
dest=$lab/.editor
mkdir -p "$dest"
tar cf - smoke.sh guest-reload.sh reload.py examples/hello_lab/{Kbuild,hello_lab.rs} vscode/editor.py |
  tar xf - -C "$dest"
exec python3 "$dest/vscode/editor.py" prepare "$2"
