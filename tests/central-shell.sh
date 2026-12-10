#!/usr/bin/env bash
# Isolated user home and local CLI only.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work" NAAT_HOME="$work/central data"
unset NAAT_ENV NAAT_PHRASE
for group in acutus-group lab; do
    mkdir -p "$NAAT_HOME/envs/$group/keys"
    touch "$NAAT_HOME/envs/$group/env.conf"
done

bash --noprofile --norc -ic '
    set -eu
    PS1="central> "
    helper="$1/bin/prompt.bash"
    source "$helper" on
    source "$helper" on
    [[ "${PS1@P}" == "central> " ]]
    bash "$1/bin/naat" env use acutus-group
    [[ "${PS1@P}" == "(acutus-group) central> " ]]
    bash "$1/bin/naat" env use lab
    [[ "${PS1@P}" == "(lab) central> " ]]
    export NAAT_ENV=acutus-group
    [[ "${PS1@P}" == "(acutus-group) central> " ]]
    export NAAT_ENV=unknown
    [[ "${PS1@P}" == "central> " ]]
    unset NAAT_ENV
    source "$helper" off
    [[ "$PS1" == "central> " ]]
' bash "$project"
echo 'PASS: active group prompt'

naat() { bash "$project/bin/naat" "$@"; }
export NAAT_SSH="$work/test-ssh"
cat > "$NAAT_SSH" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/ssh-args"
read -r input
[[ "$input" == exit ]] || exit 91
exit 23
MOCK
chmod +x "$NAAT_SSH"
touch "$work/login key"
naat --env acutus-group host add terra ubuntu@terra.example --port 2222 --key "$work/login key"
naat host add localtest dev@lab.example
if naat ssh terra 2>"$work/error"; then exit 1; fi
grep -q "belongs to group 'acutus-group'" "$work/error"
if naat ssh unknown 2>"$work/error"; then exit 1; fi
if naat ssh terra extra 2>"$work/error"; then exit 1; fi
if naat --host localtest ssh terra 2>"$work/error"; then exit 1; fi
[[ ! -e "$HOME/ssh-args" ]]
status=0
naat --env acutus-group ssh terra <<<exit || status=$?
[[ $status == 23 ]]
mapfile -t args < "$HOME/ssh-args"
[[ "${args[-1]}" == ubuntu@terra.example && "${args[-2]}" == -- ]]
[[ " ${args[*]} " == *" -p 2222 -i $NAAT_HOME/envs/acutus-group/keys/login key -o IdentitiesOnly=yes "* ]]
grep -Fqx "$NAAT_HOME/envs/acutus-group/keys/login key" "$HOME/ssh-args"
grep -Fq $'\t23\tnaat --env acutus-group ssh terra' "$NAAT_HOME/history.tsv"
[[ "$(cat "$NAAT_HOME/current-env")" == lab ]]
status=0
naat ssh localtest <<<exit || status=$?
[[ $status == 23 && "$(tail -1 "$HOME/ssh-args")" == dev@lab.example ]]
if grep -Eq '^(-p|-i|ControlMaster=.*)$' "$HOME/ssh-args"; then exit 1; fi
echo 'PASS: direct SSH, saved settings, group scope, input, history and exit status'
