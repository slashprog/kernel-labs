#!/bin/bash
# Run by lab.ps1 only inside the dedicated imported Ubuntu distribution.
set -euo pipefail
[[ ${WSL_DISTRO_NAME:-} == KernelLab74 && $EUID == 0 ]]
case "$1/$(uname -m)" in amd64/x86_64|arm64/aarch64) ;; *) exit 2 ;; esac
if ! id student >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash student
fi
if [[ -c /dev/kvm ]] && getent group kvm >/dev/null; then
  usermod -aG kvm student
fi
if ! bash provision.sh --packages; then
  echo "KernelLab74 UTC: $(date -u). If APT says 'not valid yet', sync Windows time and compare UTC clocks before retrying. See WINDOWS.md." >&2
  exit 1
fi
echo KernelLab74 > /etc/kernellab-workspace
