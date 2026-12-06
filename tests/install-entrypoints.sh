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
bash -s <"$project/install-banyan.sh" >/dev/null
[[ ! -e "$NAAT_PREFIX/bin/naat-ui" ]]
if "$NAAT_PREFIX/bin/naat" ui >"$work/message" 2>&1; then exit 1; fi
grep -Fq -- 'bash -s -- --ui' "$work/message"
bash -s -- --ui <"$project/install-banyan.sh"
"$NAAT_PREFIX/bin/naat" ui --help | grep -F 'Usage: naat-ui'
python3 "$project/tests/ui_pty.py" "$NAAT_PREFIX/bin/naat"
cmp "$NAAT_HOME/config" "$work/original-config"

export NAAT_PREFIX="$work/offline" NAAT_RAW_URL=file:///nonexistent
mkdir "$NAAT_PREFIX"
bash "$project/install-banyan.sh" --ui >/dev/null
"$NAAT_PREFIX/bin/naat" ui --help | grep -F 'Usage: naat-ui'
printf 'PASS: base install, piped --ui, offline checkout and naat ui\n'
