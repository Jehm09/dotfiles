#!/usr/bin/env bash
# Checks the scripts: shellcheck, ruff, and clippy + tests for shellctl.
#
#   setup check           files changed in git (staged, unstaged and new)
#   setup check --staged  only what is about to be committed
#   setup check --all     every tracked file
#   setup check --hook    run it before every commit in this clone (undo: git config --unset core.hooksPath)
#   setup check FILE...   those files
#
# Exit: 0 clean, 1 findings, 2 could not run.
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
command -v shellcheck >/dev/null || { echo "shellcheck is missing: ./setup dev" >&2; exit 2; }

case "${1-}" in
    -h|--help) sed -n '2,10s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
    --all)     list=$(git ls-files) ;;
    --staged)  list=$(git diff --cached --name-only --diff-filter=d) ;;
    --hook)    git config core.hooksPath .githooks && echo "Checks will run before every commit"; exit ;;
    "")        list=$(git diff --name-only --diff-filter=d HEAD; git ls-files --others --exclude-standard) ;;
    *)         list=$(printf '%s\n' "$@") ;;
esac

bash_files=() python_files=() rust=false status=0
while IFS= read -r file; do
    [[ -f $file ]] || continue
    case "$file" in
        *.py) python_files+=("$file") ;;
        shell/tools/shellctl/*.rs|shell/tools/shellctl/Cargo.*) rust=true ;;
        *)    read -r first <"$file" 2>/dev/null
              [[ $first == '#!'*bash* || $first == '#!/bin/sh'* ]] && bash_files+=("$file") ;;
    esac
done <<<"$list"

if (( ${#bash_files[@]} )); then
    echo "== bash (${#bash_files[@]})"
    # SC1087: "$img[0]" is ImageMagick's first frame. SC1089: fuzzel-emoji.sh carries its data after `exit`.
    # SC2154: post-install.sh sets its _do_* variables with printf -v.
    shellcheck -x -S warning -f gcc -e SC1087,SC1089,SC2154 "${bash_files[@]}" || status=1
fi

if (( ${#python_files[@]} )); then
    echo "== python (${#python_files[@]})"
    if command -v ruff >/dev/null; then ruff=(ruff); else ruff=(uvx --quiet ruff); fi
    "${ruff[@]}" check --isolated --no-cache --output-format concise \
        --select E9,W605,F,B,PLE,PERF,S602,S605,S701 "${python_files[@]}" || status=1
fi

if $rust; then
    echo "== rust"
    manifest=shell/tools/shellctl/Cargo.toml
    cargo clippy --quiet --all-targets --manifest-path "$manifest" -- -D warnings -W clippy::perf || status=1
    cargo test --quiet --manifest-path "$manifest" || status=1
fi

(( status )) || echo "Clean"
exit $status
