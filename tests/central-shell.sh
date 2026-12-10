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
