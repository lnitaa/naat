"""Drive the installed NAAT UI and its bundled fzf in a Linux pseudo-terminal.

Usage: python3 tests/ui_pty.py /path/to/prefix/bin/naat-ui (or bin/naat for "naat ui")
"""
import errno
import fcntl
import os
from pathlib import Path
import pty
import re
import select
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time

CSI = re.compile(rb"\x1b\[[0-?]*[ -/]*[@-~]")


class Terminal:
    def __init__(self, fd):
        self.fd = fd
        self.buffer = b""

    def send(self, keys):
        os.write(self.fd, keys)

    def expect(self, pattern, timeout=10):
        deadline = time.monotonic() + timeout
        while True:
            # Preserve the full-screen picker's exit boundary when stripping
            # ANSI. A last redraw may still contain the previous prompt/count.
            plain = CSI.sub(b"", self.buffer.replace(b"\x1b[?1049l", b"<picker-closed>"))
            match = re.search(pattern, plain)
            if match:
                self.buffer = plain[match.end():]
                return
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([self.fd], [], [], remaining)[0]:
                break
            try:
                chunk = os.read(self.fd, 65536)
            except OSError as error:
                if error.errno != errno.EIO:
                    raise
                break
            if not chunk:
                break
            self.buffer += chunk
        raise AssertionError(f"missing {pattern!r}; terminal tail: {plain[-800:]!r}")

    def choose(self, query, prompt=rb"NAAT >"):
        self.expect(prompt)
        self.send(query)
        # Wait for fzf's result count before choosing. Sending Enter with the
        # query can accept the previous selection on a slow terminal.
        self.expect(rb"\b1/\d+")
        self.send(b"\r")
        self.expect(rb"<picker-closed>")


def prepare_source(cli, env):
    repo = Path(env["HOME"], "origin")
    repo.mkdir()
    script = repo / "hello.sh"
    script.write_text('#!/usr/bin/env bash\nprintf "fixture arg=<%s> argc=%s\\n" "$1" "$#"\nexit 7\n')
    script.chmod(0o755)
    (repo / "naat-tools.tsv").write_text("hello.sh\tPrint remote desktop diagnostic\t[MESSAGE]\n")
    url = "https://ui-fixture.invalid/tools"

    def call(*args):
        subprocess.run(args, cwd=repo, env=env, check=True, stdout=subprocess.DEVNULL)

    call("git", "init", "-q")
    call("git", "add", "hello.sh", "naat-tools.tsv")
    call("git", "-c", "user.name=UI fixture", "-c", "user.email=test@example.invalid",
         "commit", "-qm", "Harmless picker test")
    call("git", "config", "--global", f"url.{repo.as_uri()}.insteadOf", url)
    call(cli, "repo", "add", "demo", url)
    call(cli, "download", "--no-edit", "demo:hello.sh")


def run_tool(terminal, saved):
    terminal.choose(b"^Saved tools" if saved else b"^Browse tools")
    terminal.choose(b"remote desktop")
    terminal.expect(rb"Usage: \[MESSAGE\]")
    if not saved:
        terminal.choose(b"^execute", prompt=rb"Action >")
        terminal.expect(rb"Optional repository ref")
        terminal.send(b"\r")
    terminal.expect(rb"Argument \(empty to finish\):")
    terminal.send(b"round trip\r")
    terminal.expect(rb"Argument \(empty to finish\):")
    terminal.send(b"\r")
    action = b"run" if saved else b"execute"
    terminal.expect(rb"  naat " + action + rb" demo:hello\.sh round\\ trip")
    terminal.expect(rb"Run this command\? \[y/N\]")
    terminal.send(b"y\r")
    terminal.expect(rb"fixture arg=<round trip> argc=1")
    terminal.expect(rb"Last command: " + action + rb" .*exit 7")
    terminal.expect(rb"Press Enter to continue")
    terminal.send(b"\r")


def test_ui(launcher):
    with tempfile.TemporaryDirectory(prefix="naat-ui-pty-") as home:
        env = {"HOME": home, "NAAT_HOME": f"{home}/.naat", "TERM": "xterm-256color",
               "LC_ALL": "C.UTF-8", "PATH": os.defpath, "GIT_CONFIG_NOSYSTEM": "1",
               "GIT_TERMINAL_PROMPT": "0", "GIT_ALLOW_PROTOCOL": "file"}
        prepare_source(launcher.with_name("naat"), env)
        pid, fd = pty.fork()
        if pid == 0:
            fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 36, 120, 0, 0))
            args = [str(launcher), "ui"] if launcher.name == "naat" else [str(launcher)]
            os.execve(launcher, args, env)

        terminal = Terminal(fd)
        try:
            terminal.choose(b"^Environment")
            terminal.expect(rb"group >")
            terminal.send(b"\x1b")  # Cancel the context picker.
            terminal.choose(b"display installed cli")  # Search the description.
            terminal.expect(rb"Usage: version")
            terminal.expect(rb"Target: this machine")
            terminal.expect(rb"  naat version")
            terminal.expect(rb"Run this command\? \[y/N\]")
            terminal.send(b"y\r")
            terminal.expect(rb"\r?\nnaat [0-9]+\.")
            terminal.expect(rb"Last command: version .*exit 0")
            terminal.expect(rb"Press Enter to continue")
            terminal.send(b"\r")
            terminal.choose(b"^Repository")
            terminal.choose(b"^demo", prompt=rb"source >")
            run_tool(terminal, saved=False)
            run_tool(terminal, saved=True)
            terminal.expect(rb"NAAT >")
            terminal.send(b"\x1b")  # Cancel the main picker and exit.
            for _ in range(100):
                done, status = os.waitpid(pid, os.WNOHANG)
                if done:
                    pid = 0
                    assert os.WIFEXITED(status) and os.WEXITSTATUS(status) == 0, f"UI exit status {status}"
                    break
                time.sleep(0.05)
            else:
                raise AssertionError("UI did not exit after Esc")
        finally:
            os.close(fd)
            if pid:
                try:
                    os.killpg(pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                os.waitpid(pid, 0)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    test_ui(Path(sys.argv[1]).resolve(strict=True))
    print("PASS: bundled fzf, context cancellation, help, tool description search, temporary and saved execution")
