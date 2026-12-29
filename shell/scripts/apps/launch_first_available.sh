#!/usr/bin/env bash
# Runs the first command whose binary is available.
# Each arg runs through `bash -c` so variables (~, $BROWSER) and
# operators ($'&& || ;') work. Special case: "command -v X && Y" checks X
# (instead of the literal "command") and runs Y.
for cmd in "$@"; do
    [[ -z "$cmd" ]] && continue
    if [[ "$cmd" == "command -v "*" && "* ]]; then
        after="${cmd#command -v }"
        bin="${after%% *}"
        rest="${after#* && }"
    else
        bin="${cmd%% *}"
        rest="$cmd"
    fi
    command -v "$bin" >/dev/null 2>&1 || continue
    # shellcheck disable=SC2093  # on purpose: the first available one replaces this script
    exec bash -c "$rest"
done
exit 1
