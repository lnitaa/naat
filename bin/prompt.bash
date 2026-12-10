# Source this helper at the end of Central's interactive Bash setup.
if [[ $- != *i* || ${BASH_SOURCE[0]} == "$0" ]]; then
    printf 'Source this helper from an interactive Bash session.\n' >&2
    return 2 2>/dev/null || exit 2
fi

__naat_group_prompt() {
    # Read the selection on each prompt without starting the CLI or loading secrets.
    local base="${NAAT_HOME:-$HOME/.naat}" group="${NAAT_ENV:-}"
    if [[ -z "$group" && -f "$base/current-env" && -r "$base/current-env" ]]; then
        IFS= read -r group < "$base/current-env" || :
        group=${group//[[:space:]]/}
    fi
    if [[ "$group" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && -f "$base/envs/$group/env.conf" ]]; then
        printf '(%s) ' "$group"
    fi
}

case "${1:-on}" in
    on)
        if ! shopt -q promptvars; then
            printf 'The active group prompt needs Bash promptvars enabled.\n' >&2
            return 2
        fi
        if [[ ${PS1-} != *'$(__naat_group_prompt)'* ]]; then
            PS1='$(__naat_group_prompt)'"${PS1-}"
        fi ;;
    off)
        PS1=${PS1/'$(__naat_group_prompt)'/}
        unset -f __naat_group_prompt ;;
    *) printf 'Use: source %s on|off\n' "${BASH_SOURCE[0]}" >&2; return 2 ;;
esac
