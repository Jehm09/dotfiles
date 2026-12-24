#!/usr/bin/env bash
# Shows/hides the MangoHud overlay in every open game at once: toggles the
# `no_display` line in its config, which each game watches with inotify and reloads on change.
set -euo pipefail

conf="${MANGOHUD_CONFIGFILE:-${XDG_CONFIG_HOME:-$HOME/.config}/MangoHud/MangoHud.conf}"
[[ -f $conf ]] || { notify-send -a MangoHud "MangoHud" "No existe $conf"; exit 1; }

flag='^[[:space:]]*no_display[[:space:]]*$'
content="$(<"$conf")"

# Rewrite in the same inode (`>`): sed -i or mv create a new file and the inotify watch
# of already open games would keep watching the old one.
if grep -q "$flag" <<<"$content"; then
    printf '%s\n' "$(grep -v "$flag" <<<"$content" || true)" >"$conf"
else
    printf '%s\nno_display\n' "$content" >"$conf"
fi
