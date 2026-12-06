# Source in the interactive Bash whose history you want to control.
naat_bash_history() {
    local patterns=$'naat:naat *:naat\t*:sudo naat:sudo naat *:sudo naat\t*'
    case "${1-}" in
        on)
            if [[ "${_naat_histignore_enabled:-}" != 1 ]]; then
                _naat_histignore_was_set=${HISTIGNORE+x}
                HISTIGNORE="${HISTIGNORE:+$HISTIGNORE:}$patterns"
                _naat_histignore_enabled=1
            fi ;;
        off)
            if [[ "${_naat_histignore_enabled:-}" == 1 ]]; then
                # Remove our appended block only. Keep other user patterns.
                local list=":${HISTIGNORE-}:"
                list="${list/":$patterns:"/:}"
                list="${list#:}"
                HISTIGNORE="${list%:}"
                if [[ -z "$HISTIGNORE" && -z "$_naat_histignore_was_set" ]]; then unset HISTIGNORE; fi
                unset _naat_histignore_enabled _naat_histignore_was_set
            fi ;;
        forget-naat-hst)
            local helper="source ${BASH_SOURCE[0]}" entry line newest index last route action found=0
            local -a installs=()
            for route in / /naat; do
                installs+=("curl -fsSL https://get.naatb.com$route | sudo bash")
                for action in forget-install forget-naat-hst; do
                    installs+=("(set -o pipefail; curl -fsSL https://get.naatb.com$route | sudo bash) && $helper $action $route")
                done
            done
            installs+=('curl -fsSL https://get.naatb.com | sudo bash')
            entry="$(HISTTIMEFORMAT= builtin history 1)"
            [[ "$entry" =~ ^[[:blank:]]*([0-9]+)[[:blank:]]{2}(.*)$ ]] || return 0
            last=${BASH_REMATCH[1]}; newest=${BASH_REMATCH[2]}
            for (( index=last; index>0 && index>last-30; index-- )); do
                # Read one entire event, including embedded newlines. Delete newest first.
                if (( index == last )); then line="$newest"
                else line="$(builtin history -p "!$index" 2>/dev/null)" || continue; fi
                [[ "$line" != *$'\n'* ]] || continue
                if [[ "$line" == "$helper on" || "$line" == "$helper off" || "$line" == "$helper forget-naat-hst" ||
                      "$line" =~ ^(.+)[[:blank:]]+(on|off)[[:blank:]]+#[^[:cntrl:]]*$ && "${BASH_REMATCH[1]}" == "$helper" ]]; then
                    builtin history -d "$index"
                elif (( ! found )); then
                    for entry in "${installs[@]}"; do
                        if [[ "$line" == "$entry" ]]; then builtin history -d "$index"; found=1; break; fi
                    done
                fi
            done ;;
        forget-install)
            local route="${2-}" entry expected index
            case "$route" in /|/naat) ;; *) return 2 ;; esac
            expected="(set -o pipefail; curl -fsSL https://get.naatb.com$route | sudo bash) && source ${BASH_SOURCE[0]} forget-install $route"
            entry="$(HISTTIMEFORMAT= builtin history 1)"
            if [[ "$entry" =~ ^[[:blank:]]*([0-9]+)[[:blank:]]{2}(.*)$ ]]; then
                index=${BASH_REMATCH[1]}
                if [[ "${BASH_REMATCH[2]}" == "$expected" ]]; then builtin history -d "$index"; fi
            fi ;;
        *) printf 'Use: source %s on|off|forget-naat-hst\n' "${BASH_SOURCE[0]}" >&2; return 2 ;;
    esac
}
if [[ "${BASH_SOURCE[0]}" == "$0" || $- != *i* ]]; then
    printf 'Source this helper from an interactive Bash session.\n' >&2
    return 2 2>/dev/null || exit 2
fi
naat_bash_history "$@"
