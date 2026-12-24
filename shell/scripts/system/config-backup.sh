#!/usr/bin/env bash
# Copias del config.json compartido (~/.config/settings/quickshell/config.json) en
# ~/.local/state/shell/config-backups: latest.json (la última buena) y una por día (quedan las 7 últimas).
# El shell (services/IiConfig.qml) guarda al leerlo bien y restaura si lo encuentra vacío o roto.
#
#   config-backup.sh save [--dry-run]      copia el config actual si es un JSON válido
#   config-backup.sh restore [--dry-run]   si el config está vacío o roto, vuelve a la copia buena más nueva
set -u
src="${XDG_CONFIG_HOME:-$HOME/.config}/settings/quickshell/config.json"
dir="${XDG_STATE_HOME:-$HOME/.local/state}/shell/config-backups"
dry=false
[[ "${2:-}" == "--dry-run" ]] && dry=true
keep=7

valid() { jq -e 'type == "object" and length > 0' "$1" >/dev/null 2>&1; }
run() { if $dry; then echo "would run: $*"; else "$@"; fi; }

case "${1:-}" in
save)
    valid "$src" || { echo "config.json is empty or broken, not saved" >&2; exit 1; }
    run mkdir -p "$dir"
    run cp "$src" "$dir/latest.json.tmp"
    run mv "$dir/latest.json.tmp" "$dir/latest.json"
    run cp "$src" "$dir/$(date +%F).json"
    # Copias por día más viejas que las $keep últimas
    find "$dir" -maxdepth 1 -name '????-??-??.json' 2>/dev/null | sort -r | tail -n +$((keep + 1)) | while read -r old; do
        run rm -- "$old"
    done
    ;;
restore)
    valid "$src" && { echo "config.json is fine, nothing to restore"; exit 0; }
    backup=""
    for f in "$dir/latest.json" $(find "$dir" -maxdepth 1 -name '????-??-??.json' 2>/dev/null | sort -r); do
        valid "$f" && { backup="$f"; break; }
    done
    [[ -n "$backup" ]] || { echo "no valid backup in $dir" >&2; exit 1; }
    when=$(date -r "$backup" '+%b %d %H:%M')
    echo "restoring $src from $backup ($when)"
    run cp "$backup" "$src.restore.tmp"
    run chmod 644 "$src.restore.tmp"
    run mv "$src.restore.tmp" "$src"
    $dry || notify-send -a Shell -i dialog-warning "Settings restored" "config.json was empty or broken. Restored the copy from $when."
    ;;
*)
    sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
