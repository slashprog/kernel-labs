#!/bin/bash
# Register only the specific Lima host. Leave existing directives intact.
set -euo pipefail
vm=${1:-kernellab74}
case $vm in kernellab74|kernellab74-offline) ;; *) exit 2 ;; esac
alias_name=lima-$vm
config="${LIMA_HOME:-$HOME/.lima}/$vm/ssh.config"
[[ -r $config && $config != *'"'* && $config != *$'\n'* ]]
options() {
  ssh -G "$@" "$alias_name" 2>/dev/null |
    grep -E '^(hostname|port|user|hostkeyalias|identityfile|userknownhostsfile) '
}
expected=$(options -F "$config")
grep -qx 'hostname 127.0.0.1' <<< "$expected"
if [[ $(options) != "$expected" ]]; then
  if [[ $(options | grep '^hostname ') != "hostname $alias_name" ]]; then
    echo "Conflicting SSH settings for $alias_name. Check ~/.ssh/config." >&2
    exit 1
  fi
  umask 077
  mkdir -p "$HOME/.ssh"
  if ! grep -Fqx "  Include \"$config\"" "$HOME/.ssh/config" 2>/dev/null; then
    printf '\n# KernelLab (Lima)\nHost %s\n  Include "%s"\n' "$alias_name" "$config" >> "$HOME/.ssh/config"
  fi
fi
[[ $(options) == "$expected" ]] || { echo "Check the KernelLab Include in ~/.ssh/config" >&2; exit 1; }
ssh -o BatchMode=yes "$alias_name" true
