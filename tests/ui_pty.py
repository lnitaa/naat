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

    def choose(self, query, prompt=rb"Search commands(?: and scripts)? >"):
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
    terminal.choose(rb"^[Menu]\ Saved\ tools" if saved else rb"^[Menu]\ Browse\ tools")
    terminal.expect(rb"Search commands and scripts >")
    terminal.send(b"/diagnostic")
    terminal.expect(rb"\b0/\d+")  # Present in the description only.
    terminal.send(b"\x15")  # Clear query and restore normal search.
    terminal.expect(rb"\b[1-9]\d*/\d+")
    terminal.send(b"/hello.sh" if saved else b"remote desktop")
    terminal.expect(rb"\b1/\d+")
    terminal.send(b"\r")
    terminal.expect(rb"<picker-closed>")
    terminal.expect(rb"Usage: \[MESSAGE\]")
    if not saved:
        terminal.choose(b"^execute", prompt=rb"Action >")
        terminal.expect(rb"Optional repository ref")
        terminal.send(b"\r")
    terminal.expect(rb"Repository: demo")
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
        group = Path(env["NAAT_HOME"], "envs", "lab")
        group.mkdir(parents=True)
        (group / "env.conf").write_text("description = Test group\n")
        (group / "hosts.conf").write_text("web1 | tester@example.invalid | 22 |\n")
        Path(env["NAAT_HOME"], "current-env").write_text("lab\n")
        pid, fd = pty.fork()
        if pid == 0:
            fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 36, 120, 0, 0))
            args = [str(launcher), "ui"] if launcher.name == "naat" else [str(launcher)]
            os.execve(launcher, args, env)

        terminal = Terminal(fd)
        try:
            terminal.expect(rb"\[Menu\] Browse tools")
            terminal.send(rb"^[Menu]\ Change\ environment")
            terminal.expect(rb"\b1/\d+")
            terminal.send(b"\r")
            terminal.expect(rb"<picker-closed>")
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
            terminal.choose(rb"^[Menu]\ Change\ repository")
            terminal.choose(b"^demo", prompt=rb"source >")
            terminal.expect(rb"Search commands >")
            terminal.send(b"/repo set")
            # Fuzzy search can also find "repo reset"; the full name ranks first.
            terminal.expect(rb"\b[12]/\d+")
            terminal.send(b"\r")
            terminal.expect(rb"Usage: repo set NAME URL")
            terminal.expect(rb"Registration >")
            terminal.send(b"\x1b")
            run_tool(terminal, saved=False)
            run_tool(terminal, saved=True)
            terminal.choose(rb"^[Menu]\ Change\ target")
            terminal.choose(b"^web1", prompt=rb"host >")
            terminal.choose(b"/configure$")
            terminal.expect(rb"Enroll web1")
            terminal.expect(rb"Target: web1 \(SSH\)")
            terminal.expect(rb"Environment: lab")
            terminal.expect(rb"  naat --host web1 configure")
            terminal.expect(rb"Run this command\?")
            terminal.send(b"n\r")
            terminal.choose(b"/repo list$")
            terminal.expect(rb"Target: this machine")
            terminal.expect(rb"Repository: all registrations on this machine")
            terminal.expect(rb"  naat repo list")
            terminal.expect(rb"Run this command\?")
            terminal.send(b"n\r")
            terminal.choose(b"/docs$")
            terminal.expect(rb"Target: this machine")
            terminal.expect(rb"  naat docs")
            terminal.expect(rb"Run this command\?")
            terminal.send(b"y\r")
            terminal.expect(rb"Toolbox CLI", timeout=20)
            terminal.send(b"q")
            terminal.expect(rb"Last command: docs .*exit 0")
            terminal.expect(rb"Press Enter to continue")
            terminal.send(b"\r")
            terminal.expect(rb"Search commands(?: and scripts)? >")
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
    print("PASS: menu labels, local offline guide, scoped command details, name and description search, tool execution")
