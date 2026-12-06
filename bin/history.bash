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
        forget-install)
            local route="${2-}" entry expected index
            case "$route" in /|/naat) ;; *) return 2 ;; esac
            expected="(set -o pipefail; curl -fsSL https://get.naatb.com$route | sudo bash) && source ${BASH_SOURCE[0]} forget-install $route"
            entry="$(HISTTIMEFORMAT= builtin history 1)"
            if [[ "$entry" =~ ^[[:blank:]]*([0-9]+)[[:blank:]]{2}(.*)$ ]]; then
                index=${BASH_REMATCH[1]}
                if [[ "${BASH_REMATCH[2]}" == "$expected" ]]; then builtin history -d "$index"; fi
            fi ;;
        *) printf 'Use: source %s on|off\n' "${BASH_SOURCE[0]}" >&2; return 2 ;;
    esac
}
if [[ "${BASH_SOURCE[0]}" == "$0" || $- != *i* ]]; then
    printf 'Source this helper from an interactive Bash session.\n' >&2
    return 2 2>/dev/null || exit 2
fi
naat_bash_history "$@"
