#!/bin/bash
set -euo pipefail
usage() {
  echo "Usage: ./lab.sh day0 or ./lab.sh [minimal|standard|debug|all] or ./lab.sh shell [minimal|standard|debug] [project-directory] or ./lab.sh reload PROFILE PROJECT [file.ko]" >&2
  exit 2
}
if [[ ${1:-} == bundle ]]; then
  shift
  exec bash "$(dirname "$0")/distribution/bundle.sh" "$@"
fi
mode=test
selected=
if [[ ${1:-} == shell || ${1:-} == reload ]]; then
  mode=$1
  shift
fi
if [[ $mode == test && ${1:-} == day0 ]]; then
  [[ $# == 1 ]] || usage
  mode=day0
  shift
fi
if [[ $mode == reload ]]; then
  [[ $# == 2 || $# == 3 ]] || usage
  selected=${3:-}
  set -- "$1" "$2"
fi
project=
if [[ $mode != test && $# == 2 ]]; then
  project=$(cd -- "$2" && pwd -P)
  if [[ ! -f $project/Kbuild && ! -f $project/Makefile ]]; then
    echo "Expected Kbuild or Makefile in $project" >&2
    exit 2
  fi
elif [[ $# -gt 1 ]]; then
  usage
fi
cd "$(dirname "$0")"
profile=${1:-minimal}
case "$profile" in
  minimal|standard|debug) ;;
  all) [[ $mode == test ]] || usage ;;
  *) usage ;;
esac
if [[ $mode == day0 ]]; then
  mkdir -p reports
  report=$(mktemp "$PWD/reports/day0-$(date -u +%Y%m%dT%H%M%SZ).XXXXXX")
  mv "$report" "$report.json"
  echo "Day 0 report: $report.json"
  echo "Build and serial log: $report.log"
  step=host-preflight
  finish_report() {
    if [[ ! -s $report.json ]]; then
      printf '{"status":"fail","architecture":"%s","first_failed_step":"%s"}\n' \
        "$(uname -m)" "$step" > "$report.json"
    fi
    cat "$report.json"
  }
  trap finish_report EXIT
  exec 2> >(tee "$report.log" >&2)
fi
source ./workspace.sh
step=workspace-start
workspace_start
if [[ $mode == reload ]]; then
  remote bash -ec '
    [[ -S "$HOME/KernelLab/build/$1/.live/port" ]] ||
      { echo "Start ./lab.sh shell $1 first" >&2; exit 1; }
  ' lab "$profile"
else
  if [[ $mode == day0 ]]; then
    step=script-transfer
    COPYFILE_DISABLE=1 tar -cf - packages.lock provision.sh build.sh smoke.sh \
      reload.py guest-reload.sh day0/*.{py,sh,c,rs,vim} day0/Kbuild \
      examples/hello_lab/{Kbuild,hello_lab.rs} |
      input_mode=archive remote bash -ec 'mkdir -p "$HOME/KernelLab/scripts"; tar -xf - -C "$HOME/KernelLab/scripts"'
    step=readiness-runner
    remote bash -ec '
      if [[ -f "$HOME/KernelLab/.prebuilt" ]]; then
        exec sudo unshare --net -- sudo -Hu "$USER" python3 "$HOME/KernelLab/scripts/day0/check.py"
      fi
      command -v python3 >/dev/null || bash "$HOME/KernelLab/scripts/provision.sh" >&2
      exec python3 "$HOME/KernelLab/scripts/day0/check.py"
    ' > "$report.json"
    exit
  fi
  COPYFILE_DISABLE=1 tar -cf - packages.lock provision.sh build.sh smoke.sh reload.py guest-reload.sh |
    input_mode=archive remote bash -ec '
      mkdir -p "$HOME/KernelLab/scripts"
      cd "$HOME/KernelLab/scripts"
      tar -xf -
      image=arch/arm64/boot/Image
      if [[ $(uname -m) == x86_64 ]]; then image=arch/x86/boot/bzImage; fi
      if [[ $2 == shell && ! -f ../.prebuilt && -s ../build/$1/$image &&
            -s ../build/$1/samples/rust/rust_minimal.ko ]] &&
          grep -qx CONFIG_VIRTIO_CONSOLE=y "../build/$1/.config"; then
        exit 0
      fi
      bash provision.sh
      mode=$2
      set -- "$1"
      if [[ $1 == all ]]; then set -- standard debug minimal; fi
      for profile do
        echo "Building $profile"
        bash build.sh "$profile"
        if [[ $mode == test ]]; then bash smoke.sh "$profile"; fi
      done
    ' lab "$profile" "$mode"
fi
# The archive pipe owns stdin above. Reconnect with the terminal for QEMU.
if [[ $mode != test ]]; then
  stage=
  if [[ -n $project ]]; then
    stage=$(remote mktemp -d /tmp/kernellab.XXXXXXXXXX)
    [[ $stage =~ ^/tmp/kernellab\.[a-zA-Z0-9]{10}$ ]] || exit 1
    trap 'remote rm -rf -- "$stage" </dev/null' EXIT
    COPYFILE_DISABLE=1 tar -C "$project" --exclude=.git --exclude=target \
      --exclude=.DS_Store --exclude='*.ko' --exclude='*.o' --exclude='*.cmd' \
      --exclude=Module.symvers --exclude=modules.order -cf - . |
      input_mode=archive remote bash -ec '
        mkdir "$1/src" "$1/out"
        tar -xf - -C "$1/src"
      ' lab "$stage"
    remote bash -ec '
      set -eu
      make -C "$HOME/KernelLab/build/$2" LLVM=1 M="$1/src" modules
      while IFS= read -r -d "" ko; do
        dest="$1/out/${ko##*/}"
        [[ ! -e $dest ]] || { echo "Duplicate module name: $dest" >&2; exit 1; }
        cp "$ko" "$dest"
      done < <(find "$1/src" -type f -name "*.ko" -print0)
      compgen -G "$1/out/*.ko" || { echo "No modules built" >&2; exit 1; }
    ' lab "$stage" "$profile"
  fi
  if [[ $mode == reload ]]; then
    remote bash -ec '
      command -v python3 >/dev/null || bash "$HOME/KernelLab/scripts/provision.sh" >&2
      exec python3 "$HOME/KernelLab/scripts/reload.py" "$1" "$2/out" "${3:-}"
    ' lab "$profile" "$stage" "$selected"
    exit
  fi
  input_mode=console remote bash -ec '
    exec bash "$HOME/KernelLab/scripts/smoke.sh" "$1" shell "${2:-}"
  ' lab "$profile" "$stage"
fi
