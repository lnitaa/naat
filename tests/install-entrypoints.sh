#!/usr/bin/env bash
# Exercise the two installer entry points on a disposable Linux VM.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work/home" NAAT_PREFIX="$work/base" NAAT_HOME="$work/home/.naat"
mkdir -p "$NAAT_PREFIX" "$NAAT_HOME" "$work/raw/test/naat"
printf 'ref=main\n' >"$NAAT_HOME/config"
cp "$NAAT_HOME/config" "$work/original-config"
ln -s "$project" "$work/raw/test/naat/main"
export NAAT_RAW_URL="file://$work/raw" NAAT_OWNER=test NAAT_REPO=naat NAAT_BRANCH=main
unset NAAT_SOURCE_DIR

# Exercise the AWS setup without downloading or installing system software.
export NAAT_TEST_CURL
NAAT_TEST_CURL=$(command -v curl)
mkdir "$work/mock"
cat >"$work/mock/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "${*: -1}" in
    file://*) exec "$NAAT_TEST_CURL" "$@" ;;
    https://awscli.amazonaws.com/v2/install.sh) ;;
    *) exit 99 ;;
esac
[[ "${@: -3:1}" == -o && "${@: -2:1}" == /*/install-aws-cli.sh ]]
cat >"${@: -2:1}" <<'INSTALL'
#!/usr/bin/env bash
set -euo pipefail
[[ $# == 0 && "$XDG_BIN_HOME" == "$NAAT_PREFIX/bin" && "$XDG_DATA_HOME" == "$NAAT_PREFIX/share" ]]
if [[ -n "${NAAT_TEST_UNZIP_STATE:-}" ]]; then [[ -f "$NAAT_TEST_UNZIP_STATE" ]]; fi
[[ "${NAAT_TEST_AWS_FAIL:-0}" == 0 ]] || exit 42
mkdir -p -- "$XDG_BIN_HOME"
printf '#!/usr/bin/env bash\nprintf "aws-cli/2.fixture\\n"\n' >"$XDG_BIN_HOME/aws"
chmod +x "$XDG_BIN_HOME/aws"
INSTALL
EOF
printf '#!/usr/bin/env bash\nexit 1\n' >"$work/mock/aws"
printf '#!/usr/bin/env bash\nexit 0\n' >"$work/mock/unzip"
chmod +x "$work/mock/"{curl,aws,unzip}
export PATH="$work/mock:$PATH"

# Reading from stdin exercises the same argument and download path as curl | bash.
bash -s <"$project/install-naat.sh" >/dev/null
cmp "$project/bin/prompt.bash" "$NAAT_PREFIX/lib/naat/prompt.bash"
[[ ! -e "$NAAT_PREFIX/bin/naat-ui" ]]
"$NAAT_PREFIX/bin/aws" --version | grep -Fx 'aws-cli/2.fixture'
"$NAAT_PREFIX/bin/naat" docs | cmp "$project/README.md" -
if "$NAAT_PREFIX/bin/naat" ui >"$work/message" 2>&1; then exit 1; fi
grep -Fq -- 'https://get.naatb.com/ | sudo bash' "$work/message"
# The default route must bootstrap from stdin on an empty prefix.
export NAAT_PREFIX="$work/default"
bash -s <"$project/install-naat-ui.sh"
"$NAAT_PREFIX/bin/aws" --version | grep -Fx 'aws-cli/2.fixture'
rm -- "$NAAT_PREFIX/bin/aws"
# Repair a current installation after a partial AWS setup. Mask the host's
# unzip and use a fake root identity and package manager for this case only.
export NAAT_TEST_UNZIP_STATE="$work/unzip-installed"
command() {
    if [[ "$*" == '-v unzip' && -n "${NAAT_TEST_UNZIP_STATE:-}" && ! -f "$NAAT_TEST_UNZIP_STATE" ]]; then return 1; fi
    builtin command "$@"
}
export -f command
cat >"$work/mock/id" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == '-u' ]]; then printf '0\n'; else exec /usr/bin/id "$@"; fi
EOF
cat >"$work/mock/apt-get" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ ! -e "$NAAT_TEST_UNZIP_STATE" ]]
case "$*" in
    update) ;;
    'install -y --no-install-recommends unzip') touch "$NAAT_TEST_UNZIP_STATE" ;;
    *) exit 1 ;;
esac
EOF
chmod +x "$work/mock/"{id,apt-get}
touch -t 200001010000 "$NAAT_PREFIX/bin/naat"
cp "$NAAT_PREFIX/lib/naat-ui/installed.sha256" "$work/original-ui-receipt"
if NAAT_TEST_AWS_FAIL=1 bash -s <"$project/install-naat-ui.sh" >"$work/repair-error" 2>&1; then
    echo 'Expected the first AWS repair attempt to fail' >&2
    exit 1
fi
grep -Fq 'AWS CLI installation failed' "$work/repair-error"
[[ -f "$NAAT_TEST_UNZIP_STATE" && ! -e "$NAAT_PREFIX/bin/aws" ]]
cmp "$work/original-ui-receipt" "$NAAT_PREFIX/lib/naat-ui/installed.sha256"
bash -s <"$project/install-naat-ui.sh" >/dev/null
"$NAAT_PREFIX/bin/aws" --version | grep -Fx 'aws-cli/2.fixture'
[[ "$NAAT_PREFIX/bin/naat" -ot "$NAAT_PREFIX/bin/aws" ]]
cmp "$work/original-ui-receipt" "$NAAT_PREFIX/lib/naat-ui/installed.sha256"
unset NAAT_TEST_UNZIP_STATE
unset -f command
rm -- "$work/mock/"{id,apt-get}
# Simulate a preceding release with an older Bash history helper.
sed -i 's/forget-naat-hst/previous-helper/g' "$work/base/lib/naat/history.bash"
NAAT_PREFIX="$work/base" bash -s <"$project/install-naat-ui.sh" >/dev/null
"$work/base/bin/naat" ui --help | grep -F 'Usage: naat-ui'
"$work/base/bin/naat" help hst | grep -F hst
grep -q 'forget-naat-hst)' "$work/base/lib/naat/history.bash"
"$work/base/bin/naat" docs | cmp "$project/README.md" -
"$NAAT_PREFIX/bin/naat" ui --help | grep -F 'Usage: naat-ui'
python3 "$project/tests/ui_pty.py" "$NAAT_PREFIX/bin/naat"
cmp "$NAAT_HOME/config" "$work/original-config"

export NAAT_PREFIX="$work/offline" NAAT_RAW_URL=file:///nonexistent
mkdir "$NAAT_PREFIX"
bash "$project/install-naat-ui.sh" >/dev/null
[[ ! -e "$NAAT_PREFIX/bin/aws" ]]
"$NAAT_PREFIX/bin/naat-ui" --help | grep -F 'Usage: naat-ui'
# Existing base-installer callers can still opt in with --ui.
bash "$project/install-naat.sh" --ui >/dev/null
"$NAAT_PREFIX/bin/naat" ui --help | grep -F 'Usage: naat-ui'
printf 'PASS: CLI-only, default CLI + UI, offline checkout, --ui compatibility and naat ui\n'
