#!/usr/bin/env bash
# Copia a /var/lib/greeter/shared lo que la pantalla de inicio necesita y no puede leer de $HOME (corre como
# `greeter`): qué greeter usar y en qué monitores (greeter.conf, lo lee /etc/greetd/hyprland-greeter-config.lua),
# y para el greeter Quickshell la config del shell, los colores de matugen y los fondos, con las rutas reescritas.
# La carpeta la crea `setup greeter apply` a nombre del usuario; si no existe o no es escribible no hace nada.
# Solo reescribe lo que cambió, así que se puede llamar seguido (services/GreeterSync.qml lo hace al cambiar la config).

set -uo pipefail

SHARED="${GREETER_SHARED_DIR:-/var/lib/greeter/shared}"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/settings/quickshell/config.json"
GENERATED="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated"

[[ -d "$SHARED" && -w "$SHARED" && -f "$CONFIG" ]] || exit 0

# Escribe stdin en $1 solo si el contenido cambió (atómico, 644).
write_if_changed() {
    local target="$1" tmp
    mkdir -p "$(dirname "$target")"
    tmp=$(mktemp "$target.XXXXXX") || return 1
    cat > "$tmp"
    if cmp -s "$tmp" "$target"; then
        rm -f "$tmp"
    else
        chmod 644 "$tmp" && mv -f "$tmp" "$target"
    fi
}

copy_if_changed() {
    [[ -f "$1" ]] || return 0
    write_if_changed "$2" < "$1"
}

user=$(jq -r '.lock.login.user // "" | select(. != "")' "$CONFIG")
user=${user:-$USER}

jq -r --arg user "$user" '
    "# Generado por scripts/greeter/sync-greeter.sh desde Settings → Lock & login. No editar.",
    "greeter=\(.lock.login.greeter // "sysc")",
    "monitors=\(.lock.login.monitors // "main")",
    "user=\($user)",
    "# Posición de cada monitor habilitado, como en Settings → Display (x y descripción del EDID).",
    ((.display.monitors // [])[] | select(.enabled != false and (.desc // "") != "")
        | "layout=\(.x // 0)x\(.y // 0) \(.desc)")' "$CONFIG" | write_if_changed "$SHARED/greeter.conf"

# Fondos: uno por ruta distinta (global y por monitor), con nombre estable por ruta.
declare -A copies=()
while IFS= read -r path; do
    [[ -n "$path" && -f "$path" ]] || continue
    name="$(printf '%s' "$path" | sha1sum | cut -c1-16).${path##*.}"
    copies["$path"]="$SHARED/wallpapers/$name"
    copy_if_changed "$path" "$SHARED/wallpapers/$name"
done < <(jq -r '.background.wallpaperPath // empty, (.background.monitorWallpapers // [])[].path' "$CONFIG")

# Borra fondos que ya no se usan.
if [[ -d "$SHARED/wallpapers" ]]; then
    for file in "$SHARED"/wallpapers/*; do
        [[ -e "$file" ]] || continue
        keep=0
        for target in "${copies[@]}"; do [[ "$file" == "$target" ]] && keep=1; done
        ((keep)) || rm -f "$file"
    done
fi

map_json="{}"
for path in "${!copies[@]}"; do
    map_json=$(jq -c --arg from "$path" --arg to "${copies[$path]}" '. + {($from): $to}' <<< "$map_json")
done

jq --argjson map "$map_json" --arg user "$user" '
    .background.wallpaperPath = ($map[.background.wallpaperPath] // "")
    | .background.monitorWallpapers = [(.background.monitorWallpapers // [])[] | .path = ($map[.path] // "")]
    | .lock.login.user = $user' "$CONFIG" \
    | write_if_changed "$SHARED/config/settings/quickshell/config.json"

# Config propia del shell (tamaño, reloj, bloqueo): greeter.qml usa la misma LockSurface.
# Tu foto va aparte (el greeter no lee $HOME); su nombre ya cambia en cada guardado, así que se copia tal cual.
SHELL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/settings/shell/config.json"
if [[ -f "$SHELL_CONFIG" ]]; then
    picture=$(jq -r '.user.picture // ""' "$SHELL_CONFIG")
    shared_picture=""
    if [[ -n "$picture" && -f "$picture" ]]; then
        shared_picture="$SHARED/avatar/${picture##*/}"
        copy_if_changed "$picture" "$shared_picture"
    fi
    for file in "$SHARED"/avatar/*; do
        [[ -e "$file" && "$file" != "$shared_picture" ]] && rm -f "$file"
    done
    jq --arg picture "$shared_picture" 'if .user then .user.picture = $picture else . end' "$SHELL_CONFIG" \
        | write_if_changed "$SHARED/config/settings/shell/config.json"
fi
copy_if_changed "$GENERATED/colors.json" "$SHARED/state/quickshell/user/generated/colors.json"
copy_if_changed "$GENERATED/wallpaper/category.txt" "$SHARED/state/quickshell/user/generated/wallpaper/category.txt"

exit 0
