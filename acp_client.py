"""One ACP turn per invocation. The durable identity belongs to the PR, not this process."""

import json
import os
import queue
import shutil
import subprocess
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ADAPTERS = {"Codex": "codex-acp", "Claude": "claude-agent-acp"}


def save(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)


class Agent:
    def __init__(self, provider, folder, progress, command=None):
        self.folder = folder
        self.progress = progress
        self.seq = 0
        self.messages = queue.Queue()
        if not command:
            script = (
                ROOT
                / "node_modules/@agentclientprotocol"
                / ADAPTERS[provider]
                / "dist/index.js"
            )
            node = shutil.which("node")
            if not node or not script.exists():
                raise RuntimeError(
                    "Install Node.js and run npm ci in the Papertrail directory."
                )
            command = [node, str(script)]
        # Never pass GitHub credentials to a provider via the bridge.
        env = {
            k: v for k, v in os.environ.items() if not k.startswith(("GH_", "GITHUB_"))
        }
        if provider == "Codex":
            env["INITIAL_AGENT_MODE"] = "read-only"
        self.proc = subprocess.Popen(
            command,
            cwd=folder / "work",
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        try:
            for line in self.proc.stdout:
                self.messages.put(json.loads(line))
        finally:
            self.messages.put(None)

    def send(self, **fields):
        self.proc.stdin.write(
            (json.dumps(dict(jsonrpc="2.0", **fields)) + "\n").encode()
        )
        self.proc.stdin.flush()

    def call(self, method, params, timeout=60):
        self.seq += 1
        self.send(id=self.seq, method=method, params=params)
        end = time.monotonic() + timeout
        text = ""
        while True:
            try:
                msg = self.messages.get(timeout=max(0, end - time.monotonic()))
            except queue.Empty:
                raise RuntimeError(
                    f"{method} timed out. Check the provider login."
                ) from None
            if msg is None:
                raise RuntimeError(
                    f"Adapter exited during {method}. Check the provider CLI and login."
                )
            if "method" in msg:
                if "id" in msg:
                    if msg["method"] == "session/request_permission":
                        self.send(
                            id=msg["id"], result={"outcome": {"outcome": "cancelled"}}
                        )
                    else:
                        self.send(
                            id=msg["id"],
                            error={
                                "code": -32601,
                                "message": "Unsupported client request",
                            },
                        )
                elif method == "session/prompt" and msg["method"] == "session/update":
                    data = msg["params"]
                    update = data["update"]
                    if (
                        data.get("sessionId") == params["sessionId"]
                        and update["sessionUpdate"] == "agent_message_chunk"
                    ):
                        text += update["content"].get("text", "")
                continue
            if msg.get("id") != self.seq:
                continue
            if "error" in msg:
                raise RuntimeError(
                    f"{method} failed. " + str(msg["error"]["message"])[:260]
                )
            result = msg["result"]
            if method == "session/prompt":
                if result.get("stopReason") != "end_turn" or not text.strip():
                    raise RuntimeError(
                        "The agent did not finish. Check your provider login and retry."
                    )
                return text.strip()
            return result

    def turn(self, prompt):
        init = self.call(
            "initialize",
            {
                "protocolVersion": 1,
                "clientCapabilities": {},
                "clientInfo": {"name": "papertrail", "version": "1"},
            },
        )
        caps = init["agentCapabilities"]
        if init["protocolVersion"] != 1 or not caps.get("loadSession"):
            raise RuntimeError("This adapter does not support persistent ACP sessions.")
        path = self.folder / "session.json"
        params = {"cwd": str(self.folder / "work"), "mcpServers": []}
        if path.exists():
            sid = json.loads(path.read_text(encoding="utf-8"))["id"]
            if not sid:
                raise RuntimeError(
                    "Session creation was interrupted. Reset explicitly to start another chat."
                )
            self.progress("Resuming this PR conversation…")
            method = (
                "session/resume"
                if "resume" in caps.get("sessionCapabilities", {})
                else "session/load"
            )
            result = self.call(method, dict(params, sessionId=sid))
            if result.get("sessionId", sid) != sid:
                raise RuntimeError(
                    "The adapter returned a different session. No prompt was sent."
                )
        else:
            self.progress("Opening the PR conversation…")
            save(path, {"id": None})
            sid = self.call("session/new", params)["sessionId"]
            save(path, {"id": sid})
        self.progress("Reading the changes and preparing an explanation…")
        return self.call(
            "session/prompt",
            {"sessionId": sid, "prompt": [{"type": "text", "text": prompt}]},
            300,
        )

    def close(self):
        try:
            self.proc.stdin.close()
            self.proc.wait(timeout=3)
        except (BrokenPipeError, subprocess.TimeoutExpired):
            self.proc.kill()
            self.proc.wait()
        self.proc.stdout.close()
