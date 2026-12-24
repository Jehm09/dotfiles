#!/usr/bin/env bash
# Browser preference order (the only place it lives). Opens the first one installed;
# with --incognito, in private mode. Each entry is "binary|private-flag".
browsers=(
    "brave|--incognito"
    "google-chrome-stable|--incognito"
    "zen-browser|--private-window"
    "firefox|--private-window"
    "chromium|--incognito"
    "microsoft-edge-stable|--inprivate"
    "opera|--private"
    "librewolf|--private-window"
)

incognito=false
[[ "$1" == "--incognito" ]] && incognito=true

args=()
for entry in "${browsers[@]}"; do
    bin="${entry%%|*}"
    flag="${entry#*|}"
    if [[ "$incognito" == true ]]; then
        args+=("$bin $flag")
    else
        args+=("$bin")
    fi
done

exec "$(dirname "$0")/launch_first_available.sh" "${args[@]}"
