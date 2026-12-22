#!/bin/bash
# Open the course workspace over Lima's authenticated SSH connection.
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
if [[ $(uname -sm) != 'Darwin arm64' ]]; then echo "Requires Apple Silicon and Lima" >&2; exit 1; fi
profile=${1:-debug}
case "$profile" in minimal|standard|debug) ;; *) echo "Usage: ./vscode.sh [minimal|standard|debug] [--verify]" >&2; exit 2 ;; esac
[[ $# -le 1 || ( $# == 2 && $2 == --verify ) ]] || exit 2
code=$(command -v code || echo '/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code')
[[ -x "$code" ]] || { echo "Install Visual Studio Code first" >&2; exit 1; }
if [[ -n ${KERNELLAB_OFFLINE_DIR:-} ]]; then
  cd "$KERNELLAB_OFFLINE_DIR"
  [[ -s .offline-revision && -s .offline.yaml ]] || { echo "Expected installed offline checkout" >&2; exit 1; }
fi
mode=test
source "$root/workspace.sh"
[[ -d ${LIMA_HOME:-$HOME/.lima}/$vm ]] || { echo "Complete ./lab.sh day0 before opening VS Code" >&2; exit 1; }
workspace_start
bash "$root/vscode/ssh.sh" "$vm"
host=lima-$vm
home=$(ssh "$host" 'printf %s "$HOME"')
[[ $home =~ ^/home/[A-Za-z0-9._-]+$ ]]
# Keep the runtime paired with its checkout, including older offline releases.
COPYFILE_DISABLE=1 tar -cf - smoke.sh guest-reload.sh reload.py examples/hello_lab/{Kbuild,hello_lab.rs} \
  -C "$root" vscode/{editor,verify,navigation}.py | ssh "$host" 'set -e
  cd ~/KernelLab
  mkdir -p .editor
  tar -xf - -C .editor'
ssh "$host" python3 "$home/KernelLab/.editor/vscode/editor.py" prepare "$profile"
if [[ ${2:-} == --verify ]]; then
  exec ssh "$host" python3 -u "$home/KernelLab/.editor/vscode/verify.py" "$profile"
fi
extensions=$("$code" --list-extensions)
if ! grep -iqx ms-vscode-remote.remote-ssh <<<"$extensions"; then
  "$code" --install-extension ms-vscode-remote.remote-ssh
fi
uri="vscode-remote://ssh-remote+$host$home/KernelLab/.editor/KernelLab-$profile.code-workspace"
"$code" --new-window --file-uri "$uri"
echo "Open Labs/hello_lab/hello_lab.rs. Run Tasks: Run Task → KernelLab: Boot $profile."
echo "Install the recommended rust-analyzer extension in SSH: $host if prompted."
