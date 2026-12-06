#!/usr/bin/env bash
# Exercise the CLI against a disposable Git repository and a simulated Banyan.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home" NAAT_HOME="$scratch/config"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_TERMINAL_PROMPT=0
unset NAAT_PHRASE NAAT_ENV NAAT_API_URL NAAT_RAW_URL NAAT_REMOTE_PREFIX
mkdir -p "$HOME" "$scratch/origins/tools/bin" "$scratch/mocks"
naat() { bash "$project/bin/naat" "$@"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
expect_failure() { if "$@" >"$scratch/out" 2>"$scratch/err"; then fail "unexpected success: $1 $2"; fi; }

repo="$scratch/origins/tools"
cat >"$repo/bin/hello.sh" <<'SCRIPT'
#!/usr/bin/env bash
printf 'sibling=%s\n' "$(cat "$(dirname "$0")/label.txt")"
printf 'arg=<%s>\n' "$@"
printf 'fixture diagnostic\n' >&2
exit "${FIXTURE_EXIT:-0}"
SCRIPT
chmod +x "$repo/bin/hello.sh"
printf 'first version\n' >"$repo/bin/label.txt"
printf 'bin/hello.sh\tPrint a greeting\t[WORDS...]\n' >"$repo/naat-tools.tsv"
git -C "$repo" init -q
git -C "$repo" symbolic-ref HEAD refs/heads/main
git -C "$repo" add .
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
git -C "$repo" tag v1
git config --global advice.detachedHead false
git config --global url."file://$scratch/origins/".insteadOf https://fixture.invalid/
url=https://fixture.invalid/tools
entry=sample:bin/hello.sh
naat repo add sample "$url" --ref v1
naat repo add sample "$url" --ref v1
naat repo show sample >"$scratch/out"
grep -Fq "$url" "$scratch/out" || fail 'repository inspection'
naat repo list --rows >"$scratch/out"
grep -Fxq naat-rows-v1 "$scratch/out" || fail 'row version'
[[ $(grep -c '^sample[[:space:]]' "$scratch/out") == 1 ]] || fail 'duplicate registration'
naat list --source sample --rows >"$scratch/out"
grep -Fq 'Print a greeting' "$scratch/out" || fail 'source descriptions'
naat download --no-edit "$entry"
checkout="$NAAT_HOME/checkouts/sample"
naat list local --rows >"$scratch/out"
grep -Fq $'sample:bin/hello.sh\tPrint a greeting\t[WORDS...]' "$scratch/out" || fail 'saved tool metadata'
printf 'operator edit\n' >"$checkout/bin/label.txt"
naat download --no-edit "$entry"
[[ $(cat "$checkout/bin/label.txt") == 'operator edit' ]] || fail 'repeated download replaced local data'
rc=0
FIXTURE_EXIT=23 naat run "$entry" 'two words' --host 'literal value' >"$scratch/out" 2>"$scratch/err" || rc=$?
[[ $rc == 23 ]] || fail "lost child exit status ($rc)"
grep -Fxq 'arg=<two words>' "$scratch/out" && grep -Fxq 'arg=<--host>' "$scratch/out" || fail 'argument boundaries'
grep -Fxq 'fixture diagnostic' "$scratch/err" || fail 'stderr forwarding'
naat execute "$entry" >"$scratch/out"
grep -Fxq 'sibling=first version' "$scratch/out" || fail 'temporary execution used the edited checkout'
printf 'second version\n' >"$repo/bin/label.txt"
git -C "$repo" add bin/label.txt
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm update
naat repo set sample "$url" --ref main
expect_failure naat download --no-edit "$entry"
[[ $(cat "$checkout/bin/label.txt") == 'operator edit' ]] || fail 'new upstream revision replaced edits'
naat download --no-edit --force "$entry"
grep -RlxF 'operator edit' "$NAAT_HOME/repo-backups" >"$scratch/out" || fail 'forced refresh lost previous edits'
[[ $(cat "$checkout/bin/label.txt") == 'second version' ]] || fail 'forced refresh failed to install new revision'
printf 'edit after refresh\n' >"$checkout/bin/label.txt"
naat repo remove sample
expect_failure naat repo show sample
naat run "$entry" >"$scratch/out"
grep -Fxq 'sibling=edit after refresh' "$scratch/out" || fail 'unregister affected downloads'
expect_failure naat repo add bad https://user:fixture-password@fixture.invalid/tools
if grep -Fq fixture-password "$scratch/err"; then fail 'credential echoed in diagnostic'; fi

# Only this subsection configures the dummy Banyan credential. Real credentials
# and the network are never used. A new home exercises first-use shared discovery.
export NAAT_HOME="$scratch/enrolled" NAAT_AGE_DIR="$scratch/mocks"
export PATH="$scratch/mocks:$PATH" FIXTURE_SHARED="$scratch/shared.tsv"
mkdir -p "$NAAT_HOME"
printf 'ref=main\nphrase=fixture\n' >"$NAAT_HOME/config"
printf 'fixture\n' >"$NAAT_HOME/banyan-token.age"
cat >"$scratch/mocks/age" <<'MOCK'
#!/usr/bin/env bash
printf 'test-only\n'
MOCK
cp "$scratch/mocks/age" "$scratch/mocks/age-plugin-batchpass"
cat >"$scratch/mocks/curl" <<'MOCK'
#!/usr/bin/env bash
set -eu
out=''
while (($#)); do
    if [[ $1 == -o ]]; then out=$2; shift 2; else shift; fi
done
request=$(cat)
case "$request" in
    *'/git/trees/'*) printf '{"tree":[{"path":"naat-repos.tsv","type":"blob"}]}' >"$out" ;;
    *'/contents/naat-repos.tsv'*) cp "$FIXTURE_SHARED" "$out" ;;
    *) printf '404'; exit 0 ;;
esac
printf '200'
MOCK
chmod +x "$scratch/mocks/"*
printf 'shared\t%s\tv1\n' "$url" >"$FIXTURE_SHARED"
naat repo show shared >"$scratch/out"
grep -Fq "$url" "$scratch/out" || fail 'first-use shared discovery'
naat repo sync
naat download --no-edit shared:bin/hello.sh
naat repo set shared "$url" --ref main
naat repo show shared >"$scratch/out"
grep -Fq main "$scratch/out" || fail 'local override'
naat repo remove shared
naat repo sync
expect_failure naat repo show shared
naat run shared:bin/hello.sh >"$scratch/out"
grep -Fxq 'sibling=first version' "$scratch/out" || fail 'shared unregister affected saved copy'
naat repo reset shared
naat repo show shared >"$scratch/out"
grep -Fq 'origin: shared' "$scratch/out" || fail 'reset should reveal the shared registration'
printf 'invalid shared row\n' >"$FIXTURE_SHARED"
expect_failure naat repo sync
naat repo show shared >"$scratch/out"
grep -Fq "$url" "$scratch/out" || fail 'failed refresh replaced last usable definitions'
printf 'Repository tests passed.\n'
