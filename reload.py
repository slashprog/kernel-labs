"""Send a single freshly built module from Lima to the matching QEMU guest."""
import hashlib
import re
import socket
import subprocess
import sys
from pathlib import Path


def main():
    profile, directory, selected = sys.argv[1:]
    out = Path(directory)
    candidates = sorted(out.glob("*.ko"))
    if selected:
        candidates = [p for p in candidates if p.name == selected]
    if len(candidates) != 1:
        sys.exit("Select one built module by filename, e.g. hello_lab.ko")
    module = candidates[0]
    if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_-]*\.ko", module.name):
        sys.exit("Unsupported module filename")
    release = f"7.4.0-{profile}"
    vermagic = subprocess.check_output(["modinfo", "-F", "vermagic", module], text=True)
    if vermagic.split()[0] != release:
        sys.exit("Module does not match the requested kernel profile")
    payload = module.read_bytes()
    digest = hashlib.sha256(payload).hexdigest()
    endpoint = Path.home() / "KernelLab" / "build" / profile / ".live" / "port"
    with socket.socket(socket.AF_UNIX) as port:
        port.settimeout(30)
        port.connect(str(endpoint))
        header = f"{release} {module.name} {len(payload)} {digest}\n"
        port.sendall(header.encode())
        with port.makefile("rb") as reply:
            if reply.readline(128) != b"READY\n":
                sys.exit("Guest rejected the transfer. Check the profile and guest console.")
            port.sendall(payload)
            status = reply.readline(256).decode("ascii", errors="replace").strip()
            if status != "OK":
                sys.exit(f"Reload failed: {status or 'guest disconnected'}")
    print(f"Loaded {module.name} on {release}")


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        sys.exit(f"Reload channel unavailable ({error}). Check the running QEMU shell.")
