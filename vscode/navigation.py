"""Probe the workspace's actual Linux language server using JSON-RPC over stdio."""
import json
from pathlib import Path
import subprocess
import sys
import time


def check(workspace, source):
    settings = json.loads(workspace.read_text())["settings"]
    options = {"linkedProjects": settings["rust-analyzer.linkedProjects"],
               "procMacro": {"enable": False}, "cargo": {"buildScripts": {"enable": False}}}
    server = subprocess.Popen([settings["rust-analyzer.server.path"]], cwd=source.parent.parent,
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def send(**message):
        body = json.dumps({"jsonrpc": "2.0", **message}).encode()
        server.stdin.write(f"Content-Length: {len(body)}\r\n\r\n".encode() + body)
        server.stdin.flush()

    def request(number, method, **params):
        send(id=number, method=method, params=params)
        while True:
            headers = {}
            while line := server.stdout.readline():
                if not line.strip():
                    break
                key, value = line.decode().split(":", 1)
                headers[key.lower()] = value
            if not line:
                raise RuntimeError("Analyzer disconnected")
            msg = json.loads(server.stdout.read(int(headers["content-length"])))
            if "method" in msg and "id" in msg:
                send(id=msg["id"], result=None)
            elif msg.get("id") == number:
                return msg.get("result")

    try:
        request(1, "initialize", processId=None, rootUri=source.parent.parent.as_uri(),
                capabilities={}, initializationOptions=options)
        send(method="initialized", params={})
        text = source.read_text()
        doc = {"uri": source.as_uri()}
        send(method="textDocument/didOpen", params={"textDocument": dict(
            doc, languageId="rust", version=1, text=text)})
        prefix = text.split("impl kernel::")[0] + "impl kernel::"
        position = {"line": prefix.count("\n"), "character": len(prefix.split("\n")[-1])}
        for i in range(90):
            result = request(i + 2, "textDocument/definition", textDocument=doc, position=position)
            if "/src-7.4/rust/kernel/module.rs" in json.dumps(result):
                print("Module definition:", result, flush=True)
                return
            time.sleep(1)
        raise RuntimeError("Module definition did not resolve", result)
    finally:
        server.terminate()
        server.wait(timeout=10)


if __name__ == "__main__":
    check(*map(Path, sys.argv[1:]))
