#!/usr/bin/env bash
# Disposable SSH-server VM only. From the NAAT checkout, as the SSH login user:
#   bash tests/remote-fixture.sh --disposable-vm
# Requires Bash, Git, Python 3, OpenSSH client/server on localhost:22, and bundled age
# binaries for the guest CPU. Two temporary, loopback-only keys authorize the
# NAAT transport and Git upload separately. No external Git or AWS access.
set -euo pipefail
[[ $# == 1 && $1 == --disposable-vm ]] || { echo 'Use --disposable-vm on a disposable SSH test guest.' >&2; exit 2; }
[[ $(id -u) != 0 ]] || { echo 'Run as the normal SSH login user.' >&2; exit 2; }
umask 077
project=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d "$HOME/naat-ssh-fixture.XXXXXXXX")
auth="$HOME/.ssh/authorized_keys"
changed=0
created_ssh=0
http_pid=""
cleanup() {
    if [[ -n "$http_pid" ]]; then
        kill "$http_pid" 2>/dev/null || :
        wait "$http_pid" 2>/dev/null || :
    fi
    if (( changed )); then
        if [[ -f "$scratch/original" ]]; then
            cat "$scratch/original" > "$auth"
            touch -r "$scratch/original" "$auth"
        else
            rm -f -- "$auth"
        fi
    fi
    if (( created_ssh )); then rmdir "$HOME/.ssh" 2>/dev/null || :; fi
    rm -rf -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64) arch=arm64 ;; *) exit 2 ;; esac
export NAAT_AGE_DIR="$project/vendor/age/linux-$arch"
[[ -x "$NAAT_AGE_DIR/age" && -x "$NAAT_AGE_DIR/age-plugin-batchpass" ]] || { echo 'Missing executable vendored age helpers.' >&2; exit 1; }
export NAAT_HOME="$scratch/central" NAAT_REMOTE_PREFIX="$scratch/prefix" NAAT_SSH="$scratch/ssh"
unset NAAT_ENV NAAT_PHRASE
export NAAT_API_URL=http://127.0.0.1:1 NAAT_RAW_URL=http://127.0.0.1:1
group="$NAAT_HOME/envs/lab"
remote_home="$scratch/remote"
mkdir -p "$group/keys" "$scratch/seed/tools"
naat() { bash "$project/bin/naat" "$@"; }
repo="$scratch/seed"
url="ssh://$(id -un)@127.0.0.1$repo"
naat repo add private "$url" --ref main
printf 'phrase=synthetic NAAT fixture phrase\nref=main\n' > "$NAAT_HOME/config"
printf 'name=lab\nphrase=synthetic lab fixture phrase\n' > "$group/env.conf"
printf 'loop|%s@127.0.0.1|22|login\n' "$(id -un)" > "$group/hosts.conf"
printf 'synthetic-token-for-loopback-only\n' | PATH="$NAAT_AGE_DIR:$PATH" AGE_PASSPHRASE='synthetic NAAT fixture phrase' "$NAAT_AGE_DIR/age" -e -a -j batchpass > "$NAAT_HOME/banyan-token.age"

cat > "$repo/tools/logger.sh" <<'SCRIPT'
#!/usr/bin/env bash
printf 'target=<%s>\n' "$NAAT_HOME"
printf 'argument=<%s>\n' "$@"
printf 'sibling=<%s>\n' "$(cat tools/message)"
echo 'private SSH fixture diagnostic' >&2
exit 23
SCRIPT
printf 'git copy\n' > "$repo/tools/message"
git -C "$repo" init -q -b main
git -C "$repo" add tools
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'Fixture'

ssh-keygen -q -t ed25519 -N '' -C naat-loopback-transport -f "$group/keys/login"
ssh-keygen -q -t ed25519 -N '' -C naat-loopback-git -f "$scratch/deploy"
printf '#!/usr/bin/env bash\nexec ssh -o UserKnownHostsFile=%q "$@"\n' "$scratch/known_hosts" > "$NAAT_SSH"
printf '#!/usr/bin/env bash\nexport NAAT_HOME=%q\n' "$remote_home" > "$scratch/remote-login"
printf 'export NAAT_API_URL=http://127.0.0.1:1 NAAT_RAW_URL=http://127.0.0.1:1\n' >> "$scratch/remote-login"
printf 'export GIT_SSH_COMMAND=%q\n' "ssh -F /dev/null -i '$scratch/deploy' -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile='$scratch/known_hosts'" >> "$scratch/remote-login"
printf 'exec bash -c "$SSH_ORIGINAL_COMMAND"\n' >> "$scratch/remote-login"
chmod 700 "$NAAT_SSH" "$scratch/remote-login"

if [[ ! -d "$HOME/.ssh" ]]; then mkdir -m 700 "$HOME/.ssh"; created_ssh=1; fi
[[ ! -L "$auth" ]] || { echo 'Fixture expects a regular authorized_keys file.' >&2; exit 1; }
if [[ -f "$auth" ]]; then cp -p "$auth" "$scratch/original"; fi
changed=1
{
    printf '\nfrom="127.0.0.1",restrict,pty,command="%s" %s\n' "$scratch/remote-login" "$(cat "$group/keys/login.pub")"
    printf 'from="127.0.0.1",restrict,command="git-upload-pack %s" %s\n' "$repo" "$(cat "$scratch/deploy.pub")"
} >> "$auth"

remote() { naat --env lab --host loop "$@"; }
expect_fixture() {
    local expected="$1" rc=0
    shift
    remote "$@" > "$scratch/out" 2>"$scratch/err" || rc=$?
    if [[ "$rc" != 23 ]]; then cat "$scratch/err" >&2; echo "Expected child exit 23, got $rc." >&2; exit 1; fi
    grep -Fxq "target=<$remote_home>" "$scratch/out"
    grep -Fxq 'argument=<two words>' "$scratch/out"
    grep -Fxq 'argument=<--host>' "$scratch/out"
    grep -Fxq "sibling=<$expected>" "$scratch/out"
    grep -Fxq 'private SSH fixture diagnostic' "$scratch/err"
}
# Existing local registrations and duplicates must still work offline.
naat repo add private "$url" --ref main
naat repo show private | grep -Fx 'origin: local'
[[ $(wc -l < "$NAAT_HOME/repos.tsv") == 1 ]]
expect_fixture 'git copy' execute private:tools/logger.sh 'two words' --host
cmp "$project/README.md" "$NAAT_REMOTE_PREFIX/share/doc/naat/README.md"
remote download --no-edit private:tools/logger.sh
checkout="$remote_home/checkouts/private"
[[ -d "$checkout/.git" && ! -f "$remote_home/repos.tsv" ]]
printf 'saved edit\n' > "$checkout/tools/message"
remote download --no-edit private:tools/logger.sh
naat repo remove private
expect_fixture 'saved edit' run private:tools/logger.sh 'two words' --host

python3 "$project/tests/ui_pty.py" --remote-history "$project/bin/naat-ui"
[[ ! -e "$remote_home/history.tsv" ]]

# A second central has its own synthetic login and host group, but has never
# registered a source or synchronized a cache. Its first qualified execution
# must discover the alias over HTTP and forward it to the real SSH server.
previous="$NAAT_HOME"
export NAAT_HOME="$scratch/new-central"
mkdir -p "$NAAT_HOME/envs"
cp "$previous/config" "$previous/banyan-token.age" "$NAAT_HOME/"
cp -R "$group" "$NAAT_HOME/envs/lab"
python3 - "$url" "$scratch/http-port" <<'PY' &
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import sys

class Catalog(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/repos/lnitaa/banyan/contents/naat-repos.tsv?ref=main":
            return self.send_error(404)
        if self.headers.get("Authorization") != "Bearer synthetic-token-for-loopback-only":
            return self.send_error(403)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(f"shared\t{sys.argv[1]}\tmain\n".encode())

with HTTPServer(("127.0.0.1", 0), Catalog) as server:
    Path(sys.argv[2]).write_text(str(server.server_port))
    server.serve_forever()
PY
http_pid=$!
for _ in {1..100}; do
    [[ -s "$scratch/http-port" ]] && break
    kill -0 "$http_pid" || { echo 'Loopback catalog failed to start.' >&2; exit 1; }
    sleep 0.05
done
[[ -s "$scratch/http-port" ]] || { echo 'Loopback catalog timed out.' >&2; exit 1; }
export NAAT_API_URL="http://127.0.0.1:$(cat "$scratch/http-port")"
export no_proxy=127.0.0.1 NO_PROXY=127.0.0.1
expect_fixture 'git copy' execute shared:tools/logger.sh 'two words' --host
naat repo show shared | grep -Fx 'origin: shared'
[[ ! -e "$NAAT_HOME/repos.tsv" && ! -e "$remote_home/repos.tsv" ]]
printf '%s\n' 'PASS: shared Banyan first-use over loopback HTTP, real remote execution, private Git over SSH, saved edits, arguments and child status'
