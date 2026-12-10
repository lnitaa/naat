#!/usr/bin/env bash
# Install the optional NAAT terminal interface, including NAAT's own copy of fzf.
# A source checkout or NAAT_SOURCE_DIR supplies everything offline.
set -euo pipefail

fail() { printf 'install-naat-ui: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage: bash install-naat-ui.sh [--uninstall]
Install naat if needed, then install or update naat-ui and its bundled picker.
Uninstall removes
the files owned by this installer. User-edited files are preserved.

NAAT_PREFIX       install prefix (default /usr/local)
NAAT_SOURCE_DIR   NAAT source checkout for a fully offline installation
NAAT_OWNER, NAAT_REPO, NAAT_BRANCH, NAAT_RAW_URL   online source overrides
EOF
}

# The receipt contains hashes for three fixed destinations. Never use a path
# read from a receipt as an install or deletion target.
names=(naat-ui fzf LICENSE.fzf)
modes=(755 755 644)
receipt_header='# NAAT UI owned files v1'
work=''
incoming=''
cleanup() {
    if [[ -n "$incoming" ]]; then rm -f -- "$incoming"; fi
    if [[ -n "$work" ]]; then rm -rf -- "$work"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

digest() { sha256sum < "$1" | cut -d' ' -f1; }

# Publish a file by rename on the destination filesystem.
publish() {
    local src=$1 dest=$2 mode=$3
    incoming=$(mktemp -- "${dest%/*}/.naat-ui.XXXXXXXX")
    install -m "$mode" -- "$src" "$incoming"
    mv -fT -- "$incoming" "$dest"
    incoming=''
}

fetch() {
    if [[ -n "$source_dir" ]]; then
        cp -- "$source_dir/$1" "$2" || fail "missing $1 in the NAAT checkout"
    else
        curl -fsSL --retry 3 -o "$2" "$base_url/$1" || fail "could not fetch $1 from the NAAT repository"
    fi
}

verify_vendor_file() {
    local expected
    expected=$(awk -v path="$1" '$2 == path { print $1 }' "$work/SHA256SUMS")
    [[ "$expected" =~ ^[0-9a-f]{64}$ && "$expected" == "$(digest "$2")" ]] || fail "checksum mismatch for $1"
}

main() {
    local action=install prefix="${NAAT_PREFIX:-/usr/local}"
    case "${1:-}" in
        -h|--help) usage; return ;;
        --uninstall) action=uninstall ;;
        '') ;;
        *) fail "unknown option: $1 (try --help)" ;;
    esac
    (( $# <= 1 )) || fail "too many arguments (try --help)"
    [[ "$prefix" == /* ]] || fail 'NAAT_PREFIX must be an absolute path'
    [[ "$(uname -s)" == Linux ]] || fail 'Linux is required'
    local bindir="$prefix/bin" libdir="$prefix/lib/naat-ui"
    local receipt="$libdir/installed.sha256"
    local -a destinations=("$bindir/naat-ui" "$libdir/fzf" "$libdir/LICENSE.fzf")
    local source_dir="${NAAT_SOURCE_DIR:-}" arch here
    local base_url="${NAAT_RAW_URL:-https://raw.githubusercontent.com}/${NAAT_OWNER:-lnitaa}/${NAAT_REPO:-naat}/${NAAT_BRANCH:-main}"

    if [[ "$action" == install ]]; then
        case "$(uname -m)" in
            x86_64|amd64) arch=amd64 ;;
            aarch64|arm64) arch=arm64 ;;
            *) fail "unsupported Linux architecture: $(uname -m)" ;;
        esac
        if [[ -z "$source_dir" && -f "${BASH_SOURCE[0]:-}" ]]; then
            here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
            if [[ -d "$here/vendor/fzf" ]]; then source_dir=$here; fi
        fi
        [[ -n "$source_dir" ]] || command -v curl >/dev/null || fail 'curl is required for an online installation'
        work=$(mktemp -d)
        fetch bin/naat-ui "$work/naat-ui"
        fetch "vendor/fzf/linux-$arch/fzf" "$work/fzf"
        fetch vendor/fzf/LICENSE "$work/LICENSE.fzf"
        fetch vendor/fzf/SHA256SUMS "$work/SHA256SUMS"
        verify_vendor_file "linux-$arch/fzf" "$work/fzf"
        verify_vendor_file LICENSE "$work/LICENSE.fzf"
        bash -n "$work/naat-ui" || fail "invalid NAAT UI launcher"
        mkdir -p -- "$prefix"
    elif [[ ! -d "$prefix" ]]; then
        printf 'No NAAT UI installation in %s.\n' "$prefix"
        return
    fi

    command -v flock >/dev/null || fail "flock (util-linux) is required to serialize installer updates"
    # Lock the stable prefix inode. No lock file survives uninstall.
    exec 9<"$prefix"
    flock -x 9
    [[ ! -L "$libdir" && ! -L "$receipt" ]] || fail "refusing a symlinked UI directory or receipt in $prefix"
    if [[ -e "$receipt" ]]; then
        [[ -f "$receipt" && "$(head -n 1 -- "$receipt")" == "$receipt_header" ]] || fail "unrecognized ownership receipt: $receipt"
    elif [[ "$action" == uninstall ]]; then
        printf 'No NAAT UI installation recorded in %s.\n' "$prefix"
        return
    fi

    local i dest hash name
    local -a old=()
    for i in "${!names[@]}"; do
        dest=${destinations[i]}
        name=${names[i]}
        old[i]=''
        if [[ -e "$dest" || -L "$dest" ]]; then
            [[ -f "$dest" && ! -L "$dest" && -f "$receipt" ]] || fail "unmanaged file preserved: $dest"
            hash=$(digest "$dest")
            if ! awk -v key="$name" -v sha="$hash" '$1 == sha && $2 == key { found=1 } END { exit !found }' "$receipt" ||
                [[ "$(stat -c %a -- "$dest")" != "${modes[i]}" ]]; then
                fail "edited or unowned file preserved: $dest (move it aside before retrying)"
            fi
            old[i]=$hash
        fi
    done

    if [[ "$action" == uninstall ]]; then
        rm -f -- "${destinations[@]}" "$receipt"
        rmdir -- "$libdir" 2>/dev/null || true
        printf 'Removed NAAT UI files from %s.\n' "$prefix"
        return
    fi

    # Upgrade older installations so the UI and CLI share the history and guide commands.
    if [[ ! -x "$bindir/naat" || ! -s "$prefix/lib/naat/history.bash" || ! -s "$prefix/lib/naat/prompt.bash" || ! -s "$prefix/share/doc/naat/README.md" ]] ||
        ! grep -q '^ui[[:blank:]]' "$bindir/naat" || ! grep -q '^docs[[:blank:]]' "$bindir/naat" ||
        ! grep -q 'forget-naat-hst)' "$prefix/lib/naat/history.bash" ||
        ! grep -q '^hst[[:blank:]]' "$bindir/naat" || ! grep -q '^ssh[[:blank:]]' "$bindir/naat"; then
        fetch install-naat.sh "$work/install-naat.sh"
        NAAT_PREFIX="$prefix" NAAT_SOURCE_DIR="$source_dir" bash "$work/install-naat.sh"
    else
        if [[ -z "$source_dir" ]] && ! PATH="$bindir:$PATH" aws --version >/dev/null 2>&1; then
            fetch install-naat.sh "$work/install-naat.sh"
            NAAT_PREFIX="$prefix" bash "$work/install-naat.sh" --ensure-aws-cli
        fi
        # Keep the existing CLI and its matching guide. Retry optional viewers
        # that could not be installed previously or have since been removed.
        local viewer host_path
        for viewer in glow less; do
            host_path="$(type -P "$viewer" || true)"
            if [[ -n "$host_path" ]] && "$host_path" --version >/dev/null 2>&1; then continue; fi
            if [[ -x "$prefix/lib/naat/$viewer" ]] && "$prefix/lib/naat/$viewer" --version >/dev/null 2>&1; then continue; fi
            ( fetch install-naat.sh "$work/install-naat.sh" &&
                NAAT_PREFIX="$prefix" NAAT_SOURCE_DIR="$source_dir" bash "$work/install-naat.sh" --ensure-doc-viewers ) ||
                printf 'install-naat-ui: optional viewer setup unavailable; naat docs can still display the guide.\n' >&2
            break
        done
    fi

    mkdir -p -- "$bindir" "$libdir"
    local -a new=()
    printf '%s\n' "$receipt_header" > "$work/receipt"
    for i in "${!names[@]}"; do
        new[i]=$(digest "$work/${names[i]}")
        printf '%s  %s\n' "${new[i]}" "${names[i]}" >> "$work/receipt"
    done
    # Record the old and incoming hashes before publishing. An interrupted
    # copy can be retried without mistaking either version for a local edit.
    cp -- "$work/receipt" "$work/updating"
    for i in "${!names[@]}"; do
        if [[ -n "${old[i]}" && "${old[i]}" != "${new[i]}" ]]; then
            printf '%s  %s\n' "${old[i]}" "${names[i]}" >> "$work/updating"
        fi
    done
    if ! cmp -s -- "$work/updating" "$receipt"; then publish "$work/updating" "$receipt" 644; fi
    for i in "${!names[@]}"; do
        if [[ "${old[i]}" != "${new[i]}" ]]; then
            publish "$work/${names[i]}" "${destinations[i]}" "${modes[i]}"
        fi
    done
    if ! cmp -s -- "$work/receipt" "$receipt"; then publish "$work/receipt" "$receipt" 644; fi
    printf 'NAAT UI is installed. Open it as your normal user with %s/naat-ui or naat ui.\n' "$bindir"
}

main "$@"
