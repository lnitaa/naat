#!/usr/bin/env bash
# Exercise NAAT's offline documentation installation and viewer selection on a disposable Linux guest.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work/home" NAAT_HOME="$work/home/.naat" NAAT_SOURCE_DIR="$project"
mkdir -p "$HOME" "$work/path"
# Hide distribution-provided pagers without changing anything in /usr/bin.
ln -s -t "$work/path" /usr/bin/*
rm -f -- "$work/path/glow" "$work/path/less" "$work/path/curl"
export PATH="$work/path" TERM=xterm-256color
printf '#!/bin/sh\necho attempted >> "$HOME/network-attempts"\nexit 99\n' >"$work/path/curl"
chmod +x "$work/path/curl"

install_base() {
    mkdir -p "$NAAT_PREFIX"
    bash "$project/install-naat.sh" >/dev/null
}
check_guide() {
    cmp "$project/README.md" "$NAAT_PREFIX/share/doc/naat/README.md"
    "$NAAT_PREFIX/bin/naat" docs | cmp "$project/README.md" -
}
open_guide() {
    # script(1) supplies a controlling terminal so NAAT takes the interactive path.
    script -qec '"$NAAT_PREFIX/bin/naat" docs' /dev/null </dev/null >"$work/screen"
}

export NAAT_PREFIX="$work/private"
install_base
check_guide
private_viewers=("$NAAT_PREFIX/lib/naat/glow" "$NAAT_PREFIX/lib/naat/less")
for viewer in "${private_viewers[@]}"; do
    "$viewer" --version 2>"$work/viewer.stderr"
    if [[ -s "$work/viewer.stderr" ]]; then cat "$work/viewer.stderr" >&2; exit 1; fi
done
# With Glow unavailable, naat docs should open the first page in private less.
# Send q after its first page is visible, with a timeout for a broken pager.
mv "${private_viewers[0]}" "$work/glow"
: >"$work/screen"
{
    for (( i=0; i<100; i++ )); do
        grep -Fq 'Toolbox CLI' "$work/screen" && break
        sleep 0.1
    done
    printf q
} | timeout 15 script -qefc 'stty rows 24 cols 100; exec "$NAAT_PREFIX/bin/naat" docs' /dev/null >"$work/screen"
mv "$work/glow" "${private_viewers[0]}"
grep -Fq 'Toolbox CLI' "$work/screen"
if grep -Fq '## Automation' "$work/screen"; then echo 'Expected a paged first screen' >&2; exit 1; fi
if grep -Ei 'no version information|error while loading shared libraries|symbol lookup error' "$work/screen"; then exit 1; fi
stat -c '%i %y %n' "${private_viewers[@]}" >"$work/first"
install_base
stat -c '%i %y %n' "${private_viewers[@]}" >"$work/second"
cmp "$work/first" "$work/second"
bash "$project/install-naat.sh" --uninstall >/dev/null
[[ ! -e "$NAAT_PREFIX/share/doc/naat/README.md" ]]
for viewer in "${private_viewers[@]}"; do [[ ! -e "$viewer" ]]; done

# A working system installation needs no private copy. The stand-ins also
# exercise each interactive fallback, including a viewer failing after its version check.
export NAAT_PREFIX="$work/system"
for viewer in glow less; do
    cat >"$work/path/$viewer" <<'VIEWER'
#!/usr/bin/env bash
[[ "$1" != --version ]] || exit 0
[[ "${DOCS_TEST_FAIL:-}" != "${0##*/}" ]] || exit 1
cmp "${!#}" "$NAAT_PREFIX/share/doc/naat/README.md" || exit 2
printf 'Selected viewer %s\n' "${0##*/}"
VIEWER
    chmod +x "$work/path/$viewer"
done
install_base
check_guide
for viewer in glow less; do [[ ! -e "$NAAT_PREFIX/lib/naat/$viewer" ]]; done
open_guide
grep -Fq 'Selected viewer glow' "$work/screen"
DOCS_TEST_FAIL=glow open_guide
grep -Fq 'Selected viewer less' "$work/screen"
rm -- "$work/path/glow"
open_guide
grep -Fq 'Selected viewer less' "$work/screen"
rm -- "$work/path/less"
open_guide
tr -d '\r' <"$work/screen" | cmp "$project/README.md" -

# An incomplete offline mirror must still install the CLI and the guide.
export NAAT_PREFIX="$work/incomplete" NAAT_SOURCE_DIR="$work/source"
mkdir -p "$NAAT_SOURCE_DIR/vendor"
ln -s "$project/vendor/age" "$NAAT_SOURCE_DIR/vendor/age"
ln -s "$project/bin" "$NAAT_SOURCE_DIR/bin"
ln -s "$project/README.md" "$NAAT_SOURCE_DIR/README.md"
install_base
check_guide
"$NAAT_PREFIX/bin/naat" version
[[ ! -e "$HOME/network-attempts" ]]
printf 'PASS: offline viewers, system tool reuse, repeated install, missing assets, viewer priority and raw guide output\n'
