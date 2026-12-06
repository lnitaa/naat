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

# Reading from stdin exercises the same argument and download path as curl | bash.
bash -s <"$project/install-naat.sh" >/dev/null
[[ ! -e "$NAAT_PREFIX/bin/naat-ui" ]]
"$NAAT_PREFIX/bin/naat" docs | cmp "$project/README.md" -
if "$NAAT_PREFIX/bin/naat" ui >"$work/message" 2>&1; then exit 1; fi
grep -Fq -- 'https://get.naatb.com/ | sudo bash' "$work/message"
# The default route must bootstrap from stdin on an empty prefix.
export NAAT_PREFIX="$work/default"
bash -s <"$project/install-naat-ui.sh"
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
"$NAAT_PREFIX/bin/naat-ui" --help | grep -F 'Usage: naat-ui'
# Existing base-installer callers can still opt in with --ui.
bash "$project/install-naat.sh" --ui >/dev/null
"$NAAT_PREFIX/bin/naat" ui --help | grep -F 'Usage: naat-ui'
printf 'PASS: CLI-only, default CLI + UI, offline checkout, --ui compatibility and naat ui\n'
