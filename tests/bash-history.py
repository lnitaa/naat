"""Exercise the installed helper in a real interactive Bash on a disposable guest."""
import os
import pty
import select
import subprocess
import tempfile
from pathlib import Path

project = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    prefix = Path(tmp, "prefix")
    prefix.mkdir()
    env = dict(os.environ, HOME=tmp, HISTFILE=f"{tmp}/bash_history", PS1="READY> ",
               NAAT_HOME=f"{tmp}/naat", NAAT_SOURCE_DIR=str(project), NAAT_PREFIX=str(prefix))
    master, slave = pty.openpty()
    shell = subprocess.Popen(["bash", "--noprofile", "--norc", "-i"], env=env,
                             stdin=slave, stdout=slave, stderr=slave)
    os.close(slave)

    def prompt():
        data = b""
        while not data.endswith(b"READY> "):
            if not select.select([master], [], [], 40)[0]:
                raise AssertionError(data[-500:])
            data += os.read(master, 8192)
        return data

    def run(line):
        os.write(master, line.encode() + b"\n")
        return prompt()

    try:
        prompt()
        helper = prefix / "lib/naat/history.bash"
        # Replace only network/privilege boundaries. Run the repository installer.
        run('curl() { cat "$NAAT_SOURCE_DIR/install-naat.sh"; }; sudo() { "$@"; }')
        run("HISTCONTROL=; HISTIGNORE='pwd'; history -c")
        neighbor = "echo curl https://get.naatb.com/naat"
        run(neighbor)
        line = f"(set -o pipefail; curl -fsSL https://get.naatb.com/naat | sudo bash) && source {helper} forget-install /naat"
        run("history -s '" + line + "'")
        run(line)
        assert helper.exists()
        run('history -w "$HOME/check"')
        entries = Path(tmp, "check").read_text().splitlines()
        assert entries.count(line) == 1 and neighbor in entries, entries
        run('curl() { return 22; }')
        run(line)
        run('history -w "$HOME/check"')
        assert Path(tmp, "check").read_text().splitlines().count(line) == 2
        run("export PATH=$NAAT_PREFIX/bin:$PATH")
        run(f"source {helper} on")
        run("naat version")
        run("sudo naat version")
        run("echo naat")
        run(f"source {helper} off")
        run("naat version")
        run('history -w "$HOME/check"')
        entries = Path(tmp, "check").read_text().splitlines()
        assert entries.count("naat version") == 1 and "sudo naat version" not in entries and "echo naat" in entries
        assert "orig=pwd" in run('echo "orig=$HISTIGNORE"').decode()
        rows = Path(env["NAAT_HOME"], "history.tsv").read_text().splitlines()
        assert len(rows) == 4 and all(row.endswith("\tnaat version") for row in rows[1:]), rows
        print("PASS: exact single-entry cleanup, failed install retention, reversible Bash filter and CLI recording")
    finally:
        shell.terminate()
        os.close(master)
        shell.kill()
        shell.wait()
