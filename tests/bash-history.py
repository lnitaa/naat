"""Exercise the installed helper in a real interactive Bash on a disposable guest."""
import os
import pty
import select
import shlex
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
        on, off = f"source {helper} on", f"source {helper} off"
        run(on)
        run(off)
        for n in range(30):
            run(f"echo filler-{n}")
        run(on + "    # activar el filtro")
        run(off)
        run("history -s '" + line + "'")
        run("history -s '" + line + "'")
        run(f"source {helper} forget-naat-hst")
        run('history -w "$HOME/check"')
        cleaned = Path(tmp, "check").read_text().splitlines()
        assert on + "    # activar el filtro" not in cleaned
        assert cleaned.count(off) == 2 and cleaned.count(line) == 3, cleaned
        assert f"source {helper} forget-naat-hst" not in cleaned and neighbor in cleaned, cleaned

        cli = str(prefix / "bin/naat")
        repo = Path(tmp, "checkout with spaces")
        repo.mkdir()
        token = "only-a-test-marker"
        cli_env = dict(env, NAAT_PHRASE="long synthetic test phrase for a disposable test")
        for verb in ["update-token", "update-banyan-token"]:
            for args in [["--token", token], ["--token=" + token]]:
                subprocess.run([cli, verb, *args, "--repo", str(repo), "--no-verify"],
                               env=cli_env, cwd=tmp, check=True, stdout=subprocess.DEVNULL)
            rejected = subprocess.run([cli, verb, token], env=cli_env, cwd=tmp, capture_output=True)
            assert rejected.returncode and token.encode() not in rejected.stderr
        log = Path(env["NAAT_HOME"], "history.tsv").read_text()
        assert token not in log and "--token" not in log
        command = log.splitlines()[-2].split("\t")[-1]
        assert shlex.split(command) == ["naat", "update-banyan-token", "--repo", str(repo), "--no-verify"]
        for tool_args, recorded in [
            (["ubuntu_rdp", "--desktop", "xfce"], ["ubuntu_rdp", "--desktop", "xfce"]),
            (["s3_restore", "2026/12/06-14-30"], ["s3_restore", "2026/12/06-14-30"]),
            (["other.sh", "--token", token], ["other.sh"]),
        ]:
            # The scripts are deliberately absent. Verify the failed invocation's history only.
            result = subprocess.run([cli, "run", *tool_args], env=cli_env, cwd=tmp, capture_output=True)
            assert result.returncode
            row = Path(env["NAAT_HOME"], "history.tsv").read_text().splitlines()[-1]
            assert shlex.split(row.split("\t")[-1]) == ["naat", "run", *recorded]
        print("PASS: exact single-entry cleanup, failed install retention, reversible Bash filter and CLI recording")
    finally:
        shell.terminate()
        os.close(master)
        shell.kill()
        shell.wait()
