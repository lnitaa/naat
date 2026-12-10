#!/usr/bin/env bash
# Run on a disposable Linux guest. The already-reviewed base installer and
# existing Banyan payloads are outside this test.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work/home" NAAT_HOME="$work/home/.naat" NAAT_PREFIX="$work/prefix"
export NAAT_SOURCE_DIR="$work/source"
mkdir -p "$NAAT_PREFIX/bin" "$NAAT_HOME/scripts" "$HOME/.aws" "$NAAT_SOURCE_DIR/bin"
install -m 755 "$project/bin/naat" "$NAAT_PREFIX/bin/naat"
install -Dm644 "$project/bin/history.bash" "$NAAT_PREFIX/lib/naat/history.bash"
install -Dm644 "$project/bin/prompt.bash" "$NAAT_PREFIX/lib/naat/prompt.bash"
install -Dm644 "$project/README.md" "$NAAT_PREFIX/share/doc/naat/README.md"
cp "$project/README.md" "$NAAT_SOURCE_DIR/"
cp "$project/install-naat.sh" "$NAAT_SOURCE_DIR/"
cp "$project/bin/naat-ui" "$NAAT_SOURCE_DIR/bin/"
ln -s "$project/vendor" "$NAAT_SOURCE_DIR/vendor"
printf 'ref=main\n' >"$NAAT_HOME/config"
printf 'fixture credentials\n' >"$HOME/.aws/credentials"
printf 'saved operator changes\n' >"$NAAT_HOME/scripts/local-operator-file"
chmod 600 "$HOME/.aws/credentials"
preserve=("$NAAT_HOME/config" "$HOME/.aws/credentials" "$NAAT_HOME/scripts/local-operator-file" "$NAAT_PREFIX/bin/naat" "$NAAT_PREFIX/share/doc/naat/README.md")
sha256sum "${preserve[@]}" >"$work/baseline"
install_ui() { bash "$project/install-naat-ui.sh" "$@"; }
launcher="$NAAT_PREFIX/bin/naat-ui"
mkdir "$work/blocked-network"
printf '#!/usr/bin/env bash\nexit 99\n' >"$work/blocked-network/curl"
chmod +x "$work/blocked-network/curl"
export PATH="$work/blocked-network:$PATH"
install_ui
"$NAAT_PREFIX/lib/naat-ui/fzf" --version
files=("$launcher" "$NAAT_PREFIX/lib/naat-ui/fzf" "$NAAT_PREFIX/lib/naat-ui/LICENSE.fzf" "$NAAT_PREFIX/lib/naat-ui/installed.sha256")
stat -c '%i %y %a %n' "${files[@]}" >"$work/first"
install_ui
stat -c '%i %y %a %n' "${files[@]}" >"$work/second"
cmp "$work/first" "$work/second"
printf '\n# new fixture release\n' >>"$NAAT_SOURCE_DIR/bin/naat-ui"
install_ui
cmp "$launcher" "$NAAT_SOURCE_DIR/bin/naat-ui"
python3 "$project/tests/ui_pty.py" "$launcher"
printf '\n# operator edit\n' >>"$launcher"
sha256sum "$launcher" >"$work/local-edit"
if install_ui || install_ui --uninstall; then echo 'Expected a refusal for edited files' >&2; exit 1; fi
sha256sum -c --status "$work/local-edit"
cp "$NAAT_SOURCE_DIR/bin/naat-ui" "$launcher"
install_ui --uninstall
install_ui --uninstall
[[ ! -e "$launcher" && ! -d "$NAAT_PREFIX/lib/naat-ui" ]]
"$NAAT_PREFIX/bin/naat" help execute >/dev/null
sha256sum -c --status "$work/baseline"
printf 'Offline UI installation, update, terminal and removal checks passed.\n'
