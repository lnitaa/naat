#!/usr/bin/env bash
# =============================================================================
# install-naat.sh - installs the `naat` CLI (toolbox for the banyan tools)
#
#   curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-naat.sh | sudo bash
#
# or download first, then install:
#   curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-naat.sh -O
#   sudo bash install-naat.sh
#
# Installs:
#   /usr/local/bin/naat                       the CLI
#   /usr/local/share/doc/naat/README.md       offline user guide
#   /usr/local/lib/naat/prompt.bash           optional Bash group indicator
#   /usr/local/lib/naat/{glow,less}           viewers if missing from the host
#   /usr/local/lib/naat/age                   bundled encryption tool
#   /usr/local/lib/naat/age-plugin-batchpass  (non-interactive passphrase mode)
#   /usr/local/lib/naat/linux-<other cpu>/    same two binaries for the other CPU
#                                             type, so `naat --host` can install
#                                             naat on remote servers of either kind
#
# Options:      --uninstall     remove naat (user configuration in ~/.naat is kept)
#               --ui            also install the searchable terminal interface
#   curl -fsSL https://get.naatb.com/ | sudo bash
# Environment:  NAAT_OWNER, NAAT_REPO, NAAT_BRANCH   where to download from
#               NAAT_PREFIX                           install prefix (/usr/local)
#               NAAT_SOURCE_DIR                       install from a local clone
#                                                     of the naat repo (offline)
# =============================================================================
set -euo pipefail

main() {
    local owner="${NAAT_OWNER:-lnitaa}"
    local repo="${NAAT_REPO:-naat}"
    local branch="${NAAT_BRANCH:-main}"
    local prefix="${NAAT_PREFIX:-/usr/local}"
    local base_url="${NAAT_RAW_URL:-https://raw.githubusercontent.com}/$owner/$repo/$branch"
    local bin_dir="$prefix/bin" lib_dir="$prefix/lib/naat" doc_dir="$prefix/share/doc/naat"
    local source_dir="${NAAT_SOURCE_DIR:-}"

    say()  { printf '%s\n' "$*"; }
    fail() { printf 'install-naat: error: %s\n' "$*" >&2; exit 1; }

    local with_ui=0 viewers_only=0 aws_only=0
    (( $# <= 1 )) || fail "usage: install-naat.sh [--ui | --uninstall]"
    case "${1:-}" in
        --ui) with_ui=1 ;;
        --ensure-doc-viewers) viewers_only=1 ;; # Used by the UI installer on an existing base install.
        --ensure-aws-cli) aws_only=1 ;; # Used by the UI installer on an existing base install.
        ''|--uninstall) ;;
        *) fail "unknown option: $1 (expected --ui or --uninstall)" ;;
    esac
    if [[ "${1:-}" == "--uninstall" ]]; then
        [[ -w "$prefix" || "$(id -u)" == "0" ]] || fail "run with sudo."
        rm -f "$bin_dir/naat" "$lib_dir/age" "$lib_dir/age-plugin-batchpass" "$lib_dir/LICENSE.age" "$lib_dir/VERSION.age"
        rm -f "$lib_dir/history.bash" "$lib_dir/prompt.bash" "$doc_dir/README.md" "$lib_dir"/{glow,less,LICENSE.glow,LICENSE.less}
        rmdir "$doc_dir" 2>/dev/null || true
        rm -f "$lib_dir"/linux-*/age "$lib_dir"/linux-*/age-plugin-batchpass
        rmdir "$lib_dir"/linux-* 2>/dev/null || true
        rmdir "$lib_dir" 2>/dev/null || true
        say "naat removed. Per-user configuration (~/.naat) was left untouched."
        exit 0
    fi

    [[ "$(uname -s)" == "Linux" ]] || fail "only Linux is supported."
    local arch
    case "$(uname -m)" in
        x86_64|amd64)  arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) fail "unsupported CPU architecture: $(uname -m) (amd64 and arm64 are bundled)." ;;
    esac
    if [[ "$(id -u)" != "0" && ! -w "$prefix" ]]; then
        fail "root is required to write in $prefix. Use: sudo bash install-naat.sh"
    fi

    # When run from inside a clone of the repo, install from it (no network).
    if [[ -z "$source_dir" && -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
        local here
        here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
        if [[ -f "$here/bin/naat" && -d "$here/vendor/age" ]]; then source_dir="$here"; fi
    fi

    local tmp
    tmp="$(mktemp -d)"
    # shellcheck disable=SC2064  # expand $tmp now on purpose
    trap "rm -rf '$tmp'" EXIT

    try_fetch() {   # try_fetch REPO_PATH DEST
        if [[ -n "$source_dir" ]]; then
            cp -- "$source_dir/$1" "$2"
        else
            curl -fsSL --retry 3 -o "$2" "$base_url/$1"
        fi
    }

    fetch() { try_fetch "$@" || fail "could not read $1 from ${source_dir:-$base_url}"; }

    ensure_unzip() {
        if command -v unzip >/dev/null 2>&1; then return; fi
        [[ "$(id -u)" == 0 ]] || fail "unzip is required for AWS CLI setup. Install unzip or rerun the installer with sudo."
        say "Installing unzip for AWS CLI setup ..."
        if command -v apt-get >/dev/null 2>&1; then
            apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends unzip ||
                fail "could not install unzip using APT. Review the package manager output and retry."
        elif command -v dnf >/dev/null 2>&1; then
            dnf install -y unzip || fail "could not install unzip using DNF. Review the package manager output and retry."
        elif command -v yum >/dev/null 2>&1; then
            yum install -y unzip || fail "could not install unzip using YUM. Review the package manager output and retry."
        else
            fail "unzip is required for AWS CLI setup. Install unzip with your package manager and retry."
        fi
        command -v unzip >/dev/null 2>&1 || fail "unzip is still unavailable after package installation. Check your PATH."
    }

    ensure_aws_cli() {
        if PATH="$bin_dir:$PATH" aws --version >/dev/null 2>&1; then return; fi
        if [[ -n "$source_dir" ]]; then
            say "AWS CLI unavailable. The offline install skips it; S3 vault commands and self-enrollment require it."
            return
        fi

        curl -fsSL --retry 3 -o "$tmp/install-aws-cli.sh" https://awscli.amazonaws.com/v2/install.sh ||
            fail "could not download the AWS CLI installer from AWS. Check network access and retry."
        ensure_unzip
        say "Installing AWS CLI v2 ..."
        if [[ "$prefix" == /usr/local ]]; then
            bash "$tmp/install-aws-cli.sh" --system || fail "AWS CLI installation failed. Review the AWS installer output and retry."
        else
            XDG_DATA_HOME="$prefix/share" XDG_BIN_HOME="$bin_dir" bash "$tmp/install-aws-cli.sh" ||
                fail "AWS CLI installation failed. Review the AWS installer output and retry."
        fi
        PATH="$bin_dir:$PATH" aws --version || fail "the AWS CLI installer finished, but aws --version failed."
    }

    install_viewer() {
        local name="$1" stage="$tmp/$1-assets" host_path
        host_path="$(type -P "$name")"
        if [[ -n "$host_path" ]] && "$host_path" --version >/dev/null 2>&1; then return 0; fi
        if [[ -x "$lib_dir/$name" ]] && "$lib_dir/$name" --version >/dev/null 2>&1; then return 0; fi

        mkdir -p -- "$stage/linux-$arch" || return 1
        local asset expected
        try_fetch "vendor/$name/SHA256SUMS" "$stage/SHA256SUMS" || return 1
        for asset in LICENSE "linux-$arch/$name"; do
            try_fetch "vendor/$name/$asset" "$stage/$asset" || return 1
            expected="$(awk -v path="$asset" '$2 == path {print $1}' "$stage/SHA256SUMS")"
            [[ "$expected" =~ ^[0-9a-f]{64}$ && "$expected" == "$(sha256sum < "$stage/$asset" | cut -d' ' -f1)" ]] || return 1
        done
        chmod 755 "$stage/linux-$arch/$name" || return 1
        "$stage/linux-$arch/$name" --version >/dev/null 2>&1 || return 1
        install -d -m 755 "$lib_dir" &&
            install -m 644 "$stage/LICENSE" "$lib_dir/LICENSE.$name" &&
            install -m 755 "$stage/linux-$arch/$name" "$lib_dir/$name"
    }

    ensure_viewers() {
        local viewer
        for viewer in glow less; do
            install_viewer "$viewer" || printf 'install-naat: optional %s unavailable; naat docs will use another viewer.\n' "$viewer" >&2
        done
    }

    if (( viewers_only )); then ensure_viewers; return; fi
    if (( aws_only )); then ensure_aws_cli; return; fi

    if [[ -n "$source_dir" ]]; then
        say "Installing naat from $source_dir ..."
    else
        command -v curl >/dev/null 2>&1 || fail "curl is required."
        say "Installing naat from github.com/$owner/$repo ($branch) ..."
    fi

    fetch "bin/naat"                                  "$tmp/naat"
    fetch bin/history.bash "$tmp/history.bash"
    fetch bin/prompt.bash "$tmp/prompt.bash"
    fetch README.md                                   "$tmp/README.md"
    [[ -s "$tmp/README.md" ]] || fail "empty NAAT user guide"
    if (( with_ui )); then fetch "install-naat-ui.sh" "$tmp/install-naat-ui.sh"; fi
    fetch "vendor/age/linux-$arch/age"                  "$tmp/age"
    fetch "vendor/age/linux-$arch/age-plugin-batchpass" "$tmp/age-plugin-batchpass"
    local other="arm64"
    [[ "$arch" == "arm64" ]] && other="amd64"
    mkdir "$tmp/other"
    fetch "vendor/age/linux-$other/age"                  "$tmp/other/age"
    fetch "vendor/age/linux-$other/age-plugin-batchpass" "$tmp/other/age-plugin-batchpass"
    fetch "vendor/age/SHA256SUMS"                       "$tmp/SHA256SUMS"
    fetch "vendor/age/LICENSE"                          "$tmp/LICENSE.age"
    fetch "vendor/age/VERSION"                          "$tmp/VERSION.age"

    # Integrity check of the bundled binaries.
    local f want got
    for f in age age-plugin-batchpass; do
        want="$(awk -v p="linux-$arch/$f" '$2 == p { print $1 }' "$tmp/SHA256SUMS")"
        got="$(sha256sum "$tmp/$f" | awk '{ print $1 }')"
        [[ -n "$want" && "$want" == "$got" ]] || fail "checksum mismatch for $f (download corrupted?)."
    done
    for f in age age-plugin-batchpass; do
        want="$(awk -v p="linux-$other/$f" '$2 == p { print $1 }' "$tmp/SHA256SUMS")"
        got="$(sha256sum "$tmp/other/$f" | awk '{ print $1 }')"
        [[ -n "$want" && "$want" == "$got" ]] || fail "checksum mismatch for linux-$other/$f (download corrupted?)."
    done
    head -n 1 "$tmp/naat" | grep -q '^#!' || fail "the downloaded naat script looks wrong."
    sed -i 's/\r$//' "$tmp/naat"

    ensure_aws_cli
    install -d -m 755 "$bin_dir" "$lib_dir" "$doc_dir"
    install -m 644 "$tmp/history.bash" "$lib_dir/history.bash"
    install -m 644 "$tmp/prompt.bash" "$lib_dir/prompt.bash"
    if ! cmp -s "$tmp/README.md" "$doc_dir/README.md"; then install -m 644 "$tmp/README.md" "$doc_dir/README.md"; fi
    install -m 755 "$tmp/age" "$tmp/age-plugin-batchpass" "$lib_dir/"
    install -m 644 "$tmp/LICENSE.age" "$tmp/VERSION.age" "$lib_dir/"
    install -d -m 755 "$lib_dir/linux-$other"
    install -m 755 "$tmp/other/age" "$tmp/other/age-plugin-batchpass" "$lib_dir/linux-$other/"
    install -m 755 "$tmp/naat" "$bin_dir/naat"

    "$lib_dir/age" --version >/dev/null 2>&1 || fail "the bundled age binary does not run on this system."

    ensure_viewers
    say ""
    say "Installed: $(NAAT_INTERNAL_QUERY=1 "$bin_dir/naat" version) (age $(cat "$lib_dir/VERSION.age"), linux-$arch)"
    if (( with_ui )); then
        NAAT_PREFIX="$prefix" NAAT_SOURCE_DIR="$source_dir" bash "$tmp/install-naat-ui.sh" ||
            fail "the CLI is installed, but UI setup failed. Review the diagnostic above before retrying."
    fi
    case ":$PATH:" in
        *":$bin_dir:"*) ;;
        *) say "Note: $bin_dir is not in your PATH." ;;
    esac
    say ""
    say "Next steps on the central machine:"
    say "  naat configure                   # enter the MASTER phrase"
    say "  naat env pull --all              # get your groups from the S3 vault"
    say "  naat env use GROUP               # choose the group to work with"
    say "  source $lib_dir/prompt.bash on   # optional Bash group indicator"
    say "  naat --host SERVER configure     # set a server of that group up"
    say ""
    say "On a server that central already enrolled:"
    say "  naat configure                   # enter the phrase of its GROUP"
    say ""
    say "To enroll a server without central access:"
    say "  naat enroll GROUP                # enter the MASTER phrase on a trusted server"
    say ""
    say "All commands: naat help"
}

# The whole script is wrapped in main() so that a truncated `curl | bash`
# download can never run half an installation.
main "$@"
