# Sourced by lab.sh after changing to the repository directory.
vm=kernellab74
config=$vm.yaml
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64)
    backend=lima
    if [[ -f .offline.yaml ]]; then
      vm=kernellab74-offline
      config=.offline.yaml
      [[ -s .offline-revision ]] || { echo "Finish the offline installation first" >&2; exit 1; }
    fi
    ;;
  Linux/x86_64|Linux/aarch64)
    backend=podman
    if [[ ${KERNELLAB_WSL:-0} == 1 ]]; then
      [[ ${WSL_DISTRO_NAME:-} == KernelLab74 && $(id -un) == student &&
         $(cat /etc/kernellab-workspace 2>/dev/null) == KernelLab74 ]] ||
        { echo "Run lab.ps1 setup in PowerShell first" >&2; exit 1; }
      backend=wsl
    fi
    ;;
  *) echo "Supported hosts: Apple Silicon or Linux x86_64/ARM64" >&2; exit 1 ;;
esac

remote() {
  case $backend in
    wsl) "$@" ;;
    lima) limactl shell --workdir=/ "$vm" "$@" ;;
    podman)
      local flags=()
      if [[ ${input_mode:-} == archive ]]; then
        flags=(-i)
      elif [[ ${input_mode:-} == console ]]; then
        flags=(-i)
        if [[ -t 0 && -t 1 ]]; then flags=(-it); fi
      fi
      podman exec "${flags[@]}" --env "KERNELLAB_ACCEL=${KERNELLAB_ACCEL:-auto}" "$vm" "$@"
      ;;
  esac
}

workspace_start() {
  if [[ $backend == wsl ]]; then return 0; fi
  if [[ $backend == podman ]]; then
    command -v podman >/dev/null || { echo "Install rootless Podman first" >&2; exit 1; }
    [[ $(podman info --format '{{.Host.Security.Rootless}}') == true ]] ||
      { echo "Run as a regular user with rootless Podman" >&2; exit 1; }
    local image=docker.io/library/ubuntu@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd
    if ! podman container exists "$vm"; then
      [[ $mode != reload ]] || { echo "Start a guest shell first" >&2; exit 1; }
      local device=()
      if [[ -r /dev/kvm && -w /dev/kvm ]]; then
        device=(--device /dev/kvm --group-add keep-groups)
      fi
      podman create --name "$vm" --label org.kernel-lab.workspace=74 --cap-drop SYS_MODULE \
        "${device[@]}" -v kernellab74-work:/root/KernelLab "$image" sleep infinity >/dev/null
    fi
    [[ $(podman inspect --format '{{index .Config.Labels "org.kernel-lab.workspace"}} {{.ImageName}}' "$vm") == "74 $image" ]] ||
      { echo "Existing container does not match KernelLab" >&2; exit 1; }
    if [[ $mode != reload && $(podman inspect --format '{{.State.Running}}' "$vm") != true ]]; then
      podman start "$vm" >/dev/null
    fi
    return 0
  fi
  command -v limactl >/dev/null || { echo "Install Lima first" >&2; exit 1; }
  local instance="${LIMA_HOME:-$HOME/.lima}/$vm"
  if [[ ! -d $instance ]]; then
    [[ $mode != reload && $vm == kernellab74 ]] || { echo "Missing Lima instance $vm" >&2; exit 1; }
    limactl create --tty=false "./$config"
  fi
  cmp "$config" "$instance/lima.yaml"
  if [[ $mode != reload && $(limactl list "$vm" --format '{{.Status}}') != Running ]]; then
    limactl start --tty=false "$vm"
  fi
  if [[ $vm == kernellab74-offline ]]; then
    remote bash -ec 'test "$(cat "$HOME/KernelLab/.prebuilt")" = "$1"' lab "$(cat .offline-revision)"
  fi
}
