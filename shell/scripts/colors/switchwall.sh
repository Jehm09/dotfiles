#!/usr/bin/env bash

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
# Carpeta del shell propio (SHELL_DIR la exporta hyprland.lua; si no, relativa al script)
CONFIG_DIR="${SHELL_DIR:-$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)}"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# plasma-apply-colorscheme propio (kde/bin): plasma-workspace ya no se instala. Va en el PATH para que
# también lo encuentre kde-material-you-colors, que lo llama por nombre.
export PATH="$SCRIPT_DIR/kde/bin:$PATH"
SHELL_CONFIG_FILE="$XDG_CONFIG_HOME/settings/quickshell/config.json"
# matugen del shell (dotfiles/shell/matugen); las plantillas son relativas a ese config
MATUGEN_CONFIG="$CONFIG_DIR/matugen/config.toml"
terminalscheme="$SCRIPT_DIR/terminal/scheme-base.json"

# El camino habitual (fondo de imagen, claro/oscuro, tema fijo) lo hace `shellctl colors` en un solo proceso
# (tools/shellctl/src/colors.rs); este script queda para lo poco común y vuelve acá con SWITCHWALL_LEGACY=1.
SHELLCTL="$CONFIG_DIR/tools/shellctl/target/release/shellctl"
if [[ -z "${SWITCHWALL_LEGACY:-}" && "${1:-}" != "--check-upscale" && -x "$SHELLCTL" ]]; then
    exec "$SHELLCTL" colors "$@"
fi

# Tiempos de cada paso de la última corrida (para medir qué se siente lento). $EPOCHREALTIME es de bash:
# no lanza procesos, cuesta microsegundos. Leerlo: scripts/colors/trace.sh
SWITCHWALL_TRACE="${XDG_RUNTIME_DIR:-/tmp}/switchwall-trace.log"
[[ "${1:-}" == "--check-upscale" ]] && SWITCHWALL_TRACE=/dev/null   # corre junto a shellctl colors: no le pisa el log
printf '%s start %s\n' "$EPOCHREALTIME" "$*" > "$SWITCHWALL_TRACE"
_t() { printf '%s %s\n' "$EPOCHREALTIME" "$*" >> "$SWITCHWALL_TRACE"; }

handle_kde_material_you_colors() {
    # Check if Qt app theming is enabled in config
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        enable_qt_apps=$(jq -r '.appearance.wallpaperTheming.enableQtApps' "$SHELL_CONFIG_FILE")
        if [ "$enable_qt_apps" == "false" ]; then
            return
        fi
    fi

    # Map $type_flag to allowed scheme variants for kde-material-you-colors-wrapper.sh
    local kde_scheme_variant=""
    case "$type_flag" in
        scheme-content|scheme-expressive|scheme-fidelity|scheme-fruit-salad|scheme-monochrome|scheme-neutral|scheme-rainbow|scheme-tonal-spot|scheme-vibrant)
            kde_scheme_variant="$type_flag"
            ;;
        *)
            kde_scheme_variant="scheme-tonal-spot" # default
            ;;
    esac
    # Esquema KDE que matugen ya generó (matugen/templates/kde); antes kde-material-you-colors (~0,5 s de Python)
    plasma-apply-colorscheme MaterialYouShell >/dev/null 2>&1
}

pre_process() {
    local mode_flag="$1"
    # Claro/oscuro de GTK: es un cambio visible, así que espera la captura; en segundo plano, para que
    # mientras tanto se sigan calculando los colores.
    (
        transition_wait_capture
        if [[ "$mode_flag" == "dark" ]]; then
            gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
            gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
        elif [[ "$mode_flag" == "light" ]]; then
            gsettings set org.gnome.desktop.interface color-scheme 'prefer-light'
            gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3'
        fi
    ) &

    if [ ! -d "$CACHE_DIR"/user/generated ]; then
        mkdir -p "$CACHE_DIR"/user/generated
    fi
}

darken_kde_colors() {
    local factor="${1:-0}"
    local mode="${2:-dark}"
    [[ "$mode" != "dark" ]] && return
    [[ -z "$factor" || "$factor" == "0" || "$factor" == "null" ]] && return

    local boost
    boost=$(python3 -c "print(1.0 + float('$factor') * 0.5)")

    # Darken BackgroundNormal/Alternate in .colors files AND directly in kdeglobals,
    # then force Plasma to re-broadcast the color change to running apps.
    python3 - "$HOME/.local/share/color-schemes" "$HOME/.config/kdeglobals" "$boost" <<'PYKDE'
import sys, re, os

def darken(hex_col, boost):
    h = hex_col.lstrip('#')
    if len(h) != 6: return hex_col
    r, g, b = (max(0, int(int(h[i:i+2], 16) / boost)) for i in (0, 2, 4))
    return f"#{r:02X}{g:02X}{b:02X}"

def darken_ini(path, boost, strip_hash=False):
    if not os.path.exists(path): return
    lines = open(path).readlines()
    result = []
    for line in lines:
        # Skip ColorSchemeHash so plasma-apply-colorscheme sees it as "new"
        if strip_hash and line.startswith('ColorSchemeHash='):
            continue
        m = re.match(r'((?:Background|Inactive\.Background)(?:Normal|Alternate))=(#[0-9a-fA-F]{6})$', line.strip())
        if m:
            result.append(f"{m.group(1)}={darken(m.group(2), boost)}\n")
        else:
            result.append(line)
    open(path, 'w').writelines(result)

color_dir, kdeglobals, boost = sys.argv[1], sys.argv[2], float(sys.argv[3])

for fname in os.listdir(color_dir):
    if fname in ('MaterialYouShell.colors',) or (fname.startswith('MaterialYouDark') and fname.endswith('.colors')):
        darken_ini(os.path.join(color_dir, fname), boost)

# Patch kdeglobals and remove hash so plasma-apply-colorscheme forces a reload
darken_ini(kdeglobals, boost, strip_hash=True)
PYKDE

    # Use kwriteconfig6 --notify to broadcast the color change to running KDE apps.
    # plasma-apply-colorscheme skips the signal when it thinks the scheme is "already set",
    # so we trigger the reload via kconfig's own D-Bus notification mechanism instead.
    if command -v kwriteconfig6 &>/dev/null; then
        # Re-write one key with --notify to make KDE apps (Dolphin, etc.) reload colors
        local bg
        bg=$(grep -A10 '^\[Colors:Window\]' "$HOME/.config/kdeglobals" | grep '^BackgroundNormal=' | head -1 | cut -d= -f2)
        [[ -n "$bg" ]] && kwriteconfig6 --file kdeglobals \
            --group "Colors:Window" --key "BackgroundNormal" "$bg" --notify &>/dev/null &
    fi
}

post_process() {
    local screen_width="$1"
    local screen_height="$2"
    local wallpaper_path="$3"

    # Qt antes de revelar: el esquema ya lo generó matugen, aplicarlo es instantáneo
    handle_kde_material_you_colors
    darken_kde_colors "${dark_surfaces:-0}" "${mode_flag:-dark}"
    _t "qt colors"
    transition_reveal

    "$SCRIPT_DIR/code/material-code-set-color.sh" &
}

check_and_prompt_upscale() {
    local img="$1"
    min_width_desired="$(hyprctl monitors -j | jq '([.[].width] | max)' | xargs)" # max monitor width
    min_height_desired="$(hyprctl monitors -j | jq '([.[].height] | max)' | xargs)" # max monitor height

    if command -v identify &>/dev/null && [ -f "$img" ]; then
        local img_width img_height
        if is_video "$img"; then # Not check resolution for videos, just let em pass
            img_width=$min_width_desired
            img_height=$min_height_desired
        else
            img_width=$(identify -format "%w" "$img" 2>/dev/null)
            img_height=$(identify -format "%h" "$img" 2>/dev/null)
        fi
        if [[ "$img_width" -lt "$min_width_desired" || "$img_height" -lt "$min_height_desired" ]]; then
            action=$(notify-send "Upscale?" \
                "Image resolution (${img_width}x${img_height}) is lower than screen resolution (${min_width_desired}x${min_height_desired})" \
                -A "open_upscayl=Open Upscayl"\
                -a "Wallpaper switcher")
            if [[ "$action" == "open_upscayl" ]]; then
                if command -v upscayl &>/dev/null; then
                    nohup upscayl > /dev/null 2>&1 &
                else
                    action2=$(notify-send \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        -A "install_upscayl=Install Upscayl (Arch)" \
                        "Install Upscayl?" \
                        "yay -S upscayl-bin")
                    if [[ "$action2" == "install_upscayl" ]]; then
                        kitty -1 yay -S upscayl-bin
                        if command -v upscayl &>/dev/null; then
                            nohup upscayl > /dev/null 2>&1 &
                        fi
                    fi
                fi
            fi
        fi
    fi
}

# Fondo de video: se guarda un script que lo vuelve a poner al iniciar sesión (lo corre hypr/config/autostart.lua)
RESTORE_SCRIPT_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/shell"
RESTORE_SCRIPT="$RESTORE_SCRIPT_DIR/restore-video-wallpaper.sh"
THUMBNAIL_DIR="$RESTORE_SCRIPT_DIR/mpvpaper_thumbnails"
VIDEO_OPTS="no-audio loop hwdec=auto scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-scale-x=1.0 video-scale-y=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"

is_video() {
    local extension="${1##*.}"
    [[ "$extension" == "mp4" || "$extension" == "webm" || "$extension" == "mkv" || "$extension" == "avi" || "$extension" == "mov" ]] && return 0 || return 1
}

kill_existing_mpvpaper() {
    # Por nombre exacto: -f leía la línea de comandos de todos los procesos (~12 ms).
    pkill -9 -x mpvpaper || true
}

create_restore_script() {
    local video_path=$1
    cat > "$RESTORE_SCRIPT.tmp" << EOF
#!/bin/bash
# Generated by switchwall.sh - Don't modify it by yourself.
# Time: $(date)

pkill -f -9 mpvpaper

for monitor in \$(hyprctl monitors -j | jq -r '.[] | .name'); do
    mpvpaper -o "$VIDEO_OPTS" "\$monitor" "$video_path" &
    sleep 0.1
done
EOF
    mv "$RESTORE_SCRIPT.tmp" "$RESTORE_SCRIPT"
    chmod +x "$RESTORE_SCRIPT"
}

remove_restore() {
    cat > "$RESTORE_SCRIPT.tmp" << EOF
#!/bin/bash
# The content of this script will be generated by switchwall.sh - Don't modify it by yourself.
EOF
    mv "$RESTORE_SCRIPT.tmp" "$RESTORE_SCRIPT"
}

# Fondo nuevo con --output: cada monitor conectado queda fijado en el fondo que ya muestra y el elegido en el nuevo;
# sin --output se borran los fijados. Todo en una sola escritura (y ya congelada la pantalla): el shell nunca ve un
# estado a medias, que hacía asomar el fondo de otro monitor. Con --noswitch (claro/oscuro) los fijados no se tocan.
set_wallpaper_path() {
    local path="$1" outputs="[]"
    [ -f "$SHELL_CONFIG_FILE" ] || return 0
    [[ -n "$output_flag" ]] && outputs=$(hyprctl monitors -j | jq -c '[.[].name]')
    jq --arg path "$path" --arg out "$output_flag" --argjson outs "$outputs" --arg keep "$noswitch_flag" '
        (.background.monitorWallpapers // []) as $own
        | .background.wallpaperPath as $old
        | .background.wallpaperPath = $path
        | if $keep != "" then .
          elif $out == "" then .background.monitorWallpapers = []
          else .background.monitorWallpapers = [$outs[] as $o | {output: $o, path: (
              if $o == $out then $path else (($own | map(select(.output == $o)))[0].path // $old) end)}]
          end' "$SHELL_CONFIG_FILE" > "$SHELL_CONFIG_FILE.tmp" && mv "$SHELL_CONFIG_FILE.tmp" "$SHELL_CONFIG_FILE"
}

set_thumbnail_path() {
    local path="$1"
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        jq --arg path "$path" '.background.thumbnailPath = $path' "$SHELL_CONFIG_FILE" > "$SHELL_CONFIG_FILE.tmp" && mv "$SHELL_CONFIG_FILE.tmp" "$SHELL_CONFIG_FILE"
    fi
}

# Transición (Settings → Wallpaper & Colors → Transition): el shell congela la pantalla antes de
# tocar colores y la revela con una animación al terminar, en vez de ver cada parte cambiar por su
# cuenta. El trap EXIT revela en cualquier salida; si el shell no corre, las llamadas fallan sin más.
transition_freeze() {
    # Si se viene de un selector (diálogo de archivos o el del shell) que se está cerrando, se espera a que
    # termine su animación (~270 ms): si no, la captura del efecto lo dejaba como fantasma sobre el fondo.
    [[ -n "${SWITCHWALL_SETTLE:-}" ]] && sleep "$SWITCHWALL_SETTLE"
    # Por Hyprland (~3 ms) y no con `qs ipc call` (~50 ms: arranca un proceso qs entero cada vez).
    # Sin shell corriendo no hace nada (y revelar tampoco).
    hyprctl dispatch 'hl.dsp.global("quickshell:themeTransitionFreeze")' >/dev/null 2>&1 || return 0
    _freeze_at=$EPOCHREALTIME
    _t freeze
    trap transition_reveal EXIT
}

# La captura tarda un par de cuadros en estar en pantalla: antes del primer cambio visible se esperan los
# ~40 ms que falten desde freeze. Mientras tanto ya se pudo calcular todo lo que no se ve (colores, archivos).
transition_wait_capture() {
    [[ -n "${_freeze_at:-}" ]] || return 0
    local remaining
    remaining=$(awk -v a="$_freeze_at" -v b="$EPOCHREALTIME" 'BEGIN { r = 0.04 - (b - a); if (r > 0) printf "%.3f", r }')
    [[ -n "$remaining" ]] && sleep "$remaining"
    _freeze_at=""
    _t "capture ready"
}
transition_reveal() {
    # Los colores ya están escritos: la barra los vuelve a leer si al arrancar no existían (equipo nuevo).
    hyprctl dispatch 'hl.dsp.global("quickshell:themeReload")' >/dev/null 2>&1
    hyprctl dispatch 'hl.dsp.global("quickshell:themeTransitionReveal")' >/dev/null 2>&1
    _t reveal
}

# Tema fijo (Catppuccin, Tokyo Night...) en vez de colores del fondo: themes/build_theme.py arma lo
# mismo que matugen genera desde la imagen y se aplica por el mismo camino (plantillas, kitty, Qt).
apply_theme() {
    local mode="$1" dark light term_mode="$1" tmp
    dark=$(jq -r '.appearance.palette.theme.dark // ""' "$SHELL_CONFIG_FILE")
    light=$(jq -r '.appearance.palette.theme.light // ""' "$SHELL_CONFIG_FILE")
    [[ $(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode' "$SHELL_CONFIG_FILE") == "true" ]] && term_mode="dark"
    tmp="$STATE_DIR/user/generated/theme-matugen.json"
    python3 "$SCRIPT_DIR/themes/build_theme.py" --dark "$dark" --light "$light" \
        --mode "$mode" --term-mode "$term_mode" --matugen "$tmp" \
        --scss "$STATE_DIR/user/generated/material_colors.scss" \
        --image "$(jq -r '.background.wallpaperPath // ""' "$SHELL_CONFIG_FILE")" \
        --kde-dir "$XDG_DATA_HOME/color-schemes" || return 1
    # Shell/GTK/Hyprland (matugen), kitty y Qt no dependen entre sí: en paralelo, y se revela al terminar los tres.
    # Solo estos tres: un `wait` pelado esperaría también el aviso de escalar el fondo (notify-send con acciones).
    local -a jobs=()
    transition_wait_capture
    matugen -c "$MATUGEN_CONFIG" json "$tmp" -m "$mode" &
    jobs+=($!)
    "$SCRIPT_DIR"/applycolor.sh &
    jobs+=($!)
    if [[ $(jq -r '.appearance.wallpaperTheming.enableQtApps' "$SHELL_CONFIG_FILE") != "false" ]]; then
        (
            for key in AccentColor LastUsedCustomAccentColor accentColorFromWallpaper; do
                kwriteconfig6 --file kdeglobals --group General --key "$key" --delete 2>/dev/null
            done
            # Una vez alcanza: el plasma-apply-colorscheme propio (kde/bin) recarga aunque sea el mismo esquema.
            plasma-apply-colorscheme ThemePreset >/dev/null 2>&1
        ) &
        jobs+=($!)
    fi
    wait "${jobs[@]}"
    _t "theme preset: matugen + kitty + qt"
    # Zed: si el tema tiene versión oficial instalada, sus colores exactos (matugen ya escribió el generado).
    python3 "$SCRIPT_DIR/themes/zed_official.py" --dark "$dark" --light "$light" 2>/dev/null || true
}

# Copia de ≤512 px del fondo para sacar colores (cacheada por ruta + fecha): matugen tardaba ~300 ms
# leyendo un PNG de 4K en cada cambio claro/oscuro; con la miniatura ~20 ms y el mismo resultado.
colorgen_image() {
    local img="$1" key thumb
    key=$(printf '%s:%s' "$img" "$(stat -c %Y "$img" 2>/dev/null)" | sha1sum | cut -c1-16)
    thumb="$CACHE_DIR/colorgen/$key.png"
    if [[ ! -f "$thumb" ]]; then
        mkdir -p "$CACHE_DIR/colorgen"
        magick "$img" -resize '512x512>' "$thumb" 2>/dev/null || { echo "$img"; return; }
        # Solo los últimos 60 fondos (~125 KB cada uno, ~7 MB en total): los más viejos se recalculan si vuelven.
        ls -1t "$CACHE_DIR/colorgen"/*.png 2>/dev/null | tail -n +61 | xargs -r -d '\n' rm -f --
        ls -1t "$CACHE_DIR/scheme-type"/* 2>/dev/null | tail -n +61 | xargs -r -d '\n' rm -f --
    fi
    echo "$thumb"
}

# Los colores salen del fondo (matugen) salvo con tema fijo o el theming apagado.
colors_follow_wallpaper() {
    [[ $(jq -r '.appearance.wallpaperTheming.enableAppsAndShell' "$SHELL_CONFIG_FILE" 2>/dev/null) != "false" &&
       $(jq -r '.appearance.palette.source // "wallpaper"' "$SHELL_CONFIG_FILE" 2>/dev/null) != "theme" ]]
}

# Con fondos distintos por monitor los colores salen de una imagen con un trozo de cada uno (en el orden en que
# están los monitores): el tema combina con todos, no solo con el último elegido. Si no, la miniatura del fondo.
colorgen_source() {
    local img="$1" key out w n i
    local -a paths=() parts=()
    mapfile -t paths < <(jq -r --argjson mons "$(hyprctl monitors -j)" '
        (.background.monitorWallpapers // []) as $own | .background.wallpaperPath as $g
        | [$mons | sort_by(.x)[] | .name as $n | (($own | map(select(.output == $n)))[0].path // $g)]
        | reduce .[] as $p ([]; if index([$p]) then . else . + [$p] end) | .[]' "$SHELL_CONFIG_FILE" 2>/dev/null)
    n=${#paths[@]}
    if (( n < 2 )); then colorgen_image "$img"; return; fi
    for i in "${paths[@]}"; do
        [[ -f "$i" ]] && ! is_video "$i" || { colorgen_image "$img"; return; }
        key+="$i:$(stat -c %Y "$i");"
    done
    out="$CACHE_DIR/colorgen/composite-$(printf '%s' "$key" | sha1sum | cut -c1-16).png"
    if [[ ! -f "$out" ]]; then
        mkdir -p "$CACHE_DIR/colorgen"
        w=$((1024 / n))
        for i in "${paths[@]}"; do parts+=(\( "$i[0]" -resize "${w}x512^" -gravity center -extent "${w}x512" \)); done
        magick "${parts[@]}" +append +repage "$out" 2>/dev/null || { colorgen_image "$img"; return; }
    fi
    echo "$out"
}

switch() {
    # Solo cambiar de fondo sin que cambien los colores: lo anima el propio fondo (con el mismo estilo de transición),
    # sin congelar la pantalla. Lo demás (colores del fondo, claro/oscuro, tema) usa la transición de colores.
    if [[ -n "$noswitch_flag" || "$4" == "1" ]] || colors_follow_wallpaper; then
        transition_freeze
    elif [[ -n "${SWITCHWALL_SETTLE:-}" ]]; then
        sleep "$SWITCHWALL_SETTLE" # que el selector termine de cerrarse antes de que el fondo empiece a fundirse
    fi
    imgpath="$1"
    mode_flag="$2"
    type_flag="$3"
    color_flag="$4"
    color="$5"

    # (Upstream calculaba aquí la posición del cursor para transiciones de swww que ya no existen: ~20 ms de
    # hyprctl/jq/bc sin uso. El círculo de ThemeTransition toma el cursor por su cuenta.)

    matugen_args=(--source-color-index 0)

    if [[ "$color_flag" == "1" ]]; then
        matugen_args+=(color hex "$color")
        generate_colors_material_args=(--color "$color")
    else
        if [[ -z "$imgpath" ]]; then
            echo 'Aborted'
            exit 0
        fi

        # Sugerir escalar un fondo chico solo al elegir uno nuevo (no al reaplicar colores o cambiar de tema).
        [[ -z "$noswitch_flag" ]] && check_and_prompt_upscale "$imgpath" &
        kill_existing_mpvpaper

        if is_video "$imgpath"; then
            mkdir -p "$THUMBNAIL_DIR"

            missing_deps=()
            if ! command -v mpvpaper &> /dev/null; then
                missing_deps+=("mpvpaper")
            fi
            if ! command -v ffmpeg &> /dev/null; then
                missing_deps+=("ffmpeg")
            fi
            if [ ${#missing_deps[@]} -gt 0 ]; then
                echo "Missing deps: ${missing_deps[*]}"
                echo "Arch: sudo pacman -S ${missing_deps[*]}"
                action=$(notify-send \
                    -a "Wallpaper switcher" \
                    -c "im.error" \
                    -A "install_arch=Install (Arch)" \
                    "Can't switch to video wallpaper" \
                    "Missing dependencies: ${missing_deps[*]}")
                if [[ "$action" == "install_arch" ]]; then
                    kitty -1 sudo pacman -S "${missing_deps[*]}"
                    if command -v mpvpaper &>/dev/null && command -v ffmpeg &>/dev/null; then
                        notify-send 'Wallpaper switcher' 'Alright, try again!' -a "Wallpaper switcher"
                    fi
                fi
                exit 0
            fi

            # Set wallpaper path
            set_wallpaper_path "$imgpath"

            # Set video wallpaper
            local video_path="$imgpath"
            monitors=$(hyprctl monitors -j | jq -r '.[] | .name')
            for monitor in $monitors; do
                mpvpaper -o "$VIDEO_OPTS" "$monitor" "$video_path" &
                sleep 0.1
            done

            # Extract first frame for color generation
            thumbnail="$THUMBNAIL_DIR/$(basename "$imgpath").jpg"
            ffmpeg -y -i "$imgpath" -vframes 1 "$thumbnail" 2>/dev/null

            # Set thumbnail path
            set_thumbnail_path "$thumbnail"

            if [ -f "$thumbnail" ]; then
                matugen_args+=(image "$thumbnail")
                generate_colors_material_args=(--path "$thumbnail")
                create_restore_script "$video_path"
            else
                echo "Cannot create image to colorgen"
                remove_restore
                exit 1
            fi
        else
            # Update wallpaper path in config (antes de los colores: con fondos por monitor se mezclan todos)
            set_wallpaper_path "$imgpath"
            matugen_args+=(image "$(colorgen_source "$imgpath")")
            _t "colorgen image"
            generate_colors_material_args=(--path "$imgpath")
            remove_restore
        fi
    fi

    # Determine mode if not set
    if [[ -z "$mode_flag" ]]; then
        current_mode=$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | tr -d "'")
        if [[ "$current_mode" == "prefer-dark" ]]; then
            mode_flag="dark"
        else
            mode_flag="light"
        fi
    fi

    # enforce dark mode for terminal
    if [[ -n "$mode_flag" ]]; then
        matugen_args+=(--mode "$mode_flag")
        if [[ $(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode' "$SHELL_CONFIG_FILE") == "true" ]]; then
            generate_colors_material_args+=(--mode "dark")
        else
            generate_colors_material_args+=(--mode "$mode_flag")
        fi
    fi
    [[ -n "$type_flag" ]] && matugen_args+=(--type "$type_flag") && generate_colors_material_args+=(--scheme "$type_flag")
    generate_colors_material_args+=(--termscheme "$terminalscheme" --blend_bg_fg)
    generate_colors_material_args+=(--cache "$STATE_DIR/user/generated/color.txt")

    pre_process "$mode_flag"

    # Check if app and shell theming is enabled in config
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        enable_apps_shell=$(jq -r '.appearance.wallpaperTheming.enableAppsAndShell' "$SHELL_CONFIG_FILE")
        if [ "$enable_apps_shell" == "false" ]; then
            echo "App and shell theming disabled, skipping matugen and color generation"
            return
        fi
        if [[ $(jq -r '.appearance.palette.source // "wallpaper"' "$SHELL_CONFIG_FILE") == "theme" ]]; then
            apply_theme "$mode_flag"
            return
        fi
    fi

    # Set harmony and related properties
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        harmony=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.harmony' "$SHELL_CONFIG_FILE")
        harmonize_threshold=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold' "$SHELL_CONFIG_FILE")
        term_fg_boost=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost' "$SHELL_CONFIG_FILE")
        [[ "$harmony" != "null" && -n "$harmony" ]] && generate_colors_material_args+=(--harmony "$harmony")
        [[ "$harmonize_threshold" != "null" && -n "$harmonize_threshold" ]] && generate_colors_material_args+=(--harmonize_threshold "$harmonize_threshold")
        [[ "$term_fg_boost" != "null" && -n "$term_fg_boost" ]] && generate_colors_material_args+=(--term_fg_boost "$term_fg_boost")
        # Dark surface depth: darkens terminals and GTK apps to match quickshell's dark mode
        dark_surfaces=$(jq -r '.appearance.darkModeSurfaces // 0' "$SHELL_CONFIG_FILE" 2>/dev/null)
        [[ "$dark_surfaces" != "null" && -n "$dark_surfaces" && "$dark_surfaces" != "0" ]] && generate_colors_material_args+=(--darken_factor "$dark_surfaces")
    fi

    _t "options read"
    matugen -c "$MATUGEN_CONFIG" "${matugen_args[@]}"
    _t matugen
    # matugen escribe ahí la imagen que recibió (la miniatura): se deja la ruta real del fondo.
    [[ -n "$imgpath" ]] && printf '%s\n' "$imgpath" > "$STATE_DIR/user/generated/wallpaper/path.txt"
    # Miniatura para la vista previa de Settings (en segundo plano: no demora el cambio de colores).
    [[ -n "$imgpath" ]] && setsid -f "$SCRIPT_DIR/wallpaper_preview.sh" "$imgpath" >/dev/null 2>&1
    # La paleta de terminal sale de la misma semilla que el shell (su primary), no de analizar la
    # imagen otra vez: ese análisis propio elegía otro color (casi negro con un tinte rojo sobre un
    # fondo verde) y la terminal quedaba con otra paleta. --path gana sobre --color, así que se saca.
    if [[ "$color_flag" != "1" ]]; then
        local seed
        seed=$(jq -r '.primary // empty' "$STATE_DIR/user/generated/colors.json" 2>/dev/null)
        if [[ -n "$seed" ]]; then
            local -a seeded=()
            local i
            for ((i = 0; i < ${#generate_colors_material_args[@]}; i++)); do
                if [[ "${generate_colors_material_args[i]}" == "--path" ]]; then
                    ((i++))
                    continue
                fi
                seeded+=("${generate_colors_material_args[i]}")
            done
            generate_colors_material_args=(--color "$seed" "${seeded[@]}")
        fi
    fi
    source "$(eval echo $ILLOGICAL_IMPULSE_VIRTUAL_ENV)/bin/activate"
    python3 "$SCRIPT_DIR/generate_colors_material.py" "${generate_colors_material_args[@]}" \
        > "$STATE_DIR"/user/generated/material_colors.scss
    deactivate
    _t "terminal palette (generate_colors_material.py)"

    # Darken GTK css surface colors if dark_surfaces > 0 and mode is dark
    if [[ "${mode_flag:-}" == "dark" && -n "${dark_surfaces:-}" && "${dark_surfaces:-0}" != "0" ]]; then
        python3 - "$dark_surfaces" "${XDG_CONFIG_HOME:-$HOME/.config}" <<'PYGTKDARKEN'
import sys, re, os
factor = float(sys.argv[1])
boost = 1.0 + factor * 0.5
config_dir = sys.argv[2]

def darken_hex(h, boost):
    h = h.lstrip('#')
    return '#{:02X}{:02X}{:02X}'.format(*[max(0, int(int(h[i:i+2], 16) / boost)) for i in (0, 2, 4)])

gtk_surface_vars = {'window_bg_color', 'headerbar_bg_color', 'popover_bg_color',
                    'view_bg_color', 'card_bg_color', 'sidebar_bg_color'}

for gtk_ver in ['gtk-3.0', 'gtk-4.0']:
    css_path = os.path.join(config_dir, gtk_ver, 'gtk.css')
    if not os.path.exists(css_path):
        continue
    with open(css_path) as f:
        css = f.read()
    in_dark = False
    result = []
    for line in css.splitlines():
        if 'prefers-color-scheme: dark' in line:
            in_dark = True
        elif in_dark and '@media' in line:
            in_dark = False
        if in_dark:
            m = re.match(r'(\s*@define-color\s+(\S+)\s+)(#[0-9a-fA-F]{6})(.*)', line)
            if m and m.group(2) in gtk_surface_vars:
                line = m.group(1) + darken_hex(m.group(3), boost) + m.group(4)
        result.append(line)
    with open(css_path, 'w') as f:
        f.write('\n'.join(result))
PYGTKDARKEN
    fi

    "$SCRIPT_DIR"/applycolor.sh
    _t applycolor

    # Pass screen width, height, and wallpaper path to post_process
    max_width_desired="$(hyprctl monitors -j | jq '([.[].width] | min)' | xargs)"
    max_height_desired="$(hyprctl monitors -j | jq '([.[].height] | min)' | xargs)"
    post_process "$max_width_desired" "$max_height_desired" "$imgpath"
}

main() {
    # Solo el aviso de escalar un fondo chico (lo lanza shellctl colors en segundo plano)
    if [[ "${1:-}" == "--check-upscale" ]]; then
        check_and_prompt_upscale "$2"
        return
    fi
    imgpath=""
    mode_flag=""
    type_flag=""
    color_flag=""
    color=""
    noswitch_flag=""
    output_flag=""

    get_type_from_config() {
        jq -r '.appearance.palette.type' "$SHELL_CONFIG_FILE" 2>/dev/null || echo "auto"
    }
    get_accent_color_from_config() {
        jq -r '.appearance.palette.accentColor' "$SHELL_CONFIG_FILE" 2>/dev/null || echo ""
    }
    set_accent_color() {
        local color="$1"
        jq --arg color "$color" '.appearance.palette.accentColor = $color' "$SHELL_CONFIG_FILE" > "$SHELL_CONFIG_FILE.tmp" && mv "$SHELL_CONFIG_FILE.tmp" "$SHELL_CONFIG_FILE"
    }

    # ~140 ms de Python (analiza la imagen): con un tema fijo el tipo de esquema no se usa, y con un fondo
    # se guarda por imagen para calcularlo una sola vez.
    detect_scheme_type_from_image() {
        local img="$1" key cache
        [[ $(jq -r '.appearance.palette.source // "wallpaper"' "$SHELL_CONFIG_FILE") == "theme" ]] && { echo auto; return; }
        key=$(printf '%s:%s' "$img" "$(stat -c %Y "$img" 2>/dev/null)" | sha1sum | cut -c1-16)
        cache="$CACHE_DIR/scheme-type/$key"
        if [[ -s "$cache" ]]; then
            cat "$cache"
            return
        fi
        source "$(eval echo $ILLOGICAL_IMPULSE_VIRTUAL_ENV)/bin/activate"
        local detected
        detected=$("$SCRIPT_DIR"/scheme_for_image.py "$img" 2>/dev/null | tr -d '\n')
        deactivate
        [[ -n "$detected" ]] && mkdir -p "$CACHE_DIR/scheme-type" && printf '%s' "$detected" > "$cache"
        echo "$detected"
    }

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --mode)
                mode_flag="$2"
                shift 2
                ;;
            --type)
                type_flag="$2"
                shift 2
                ;;
            --color)
                if [[ "$2" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
                    set_accent_color "$2"
                    shift 2
                elif [[ "$2" == "clear" ]]; then
                    set_accent_color ""
                    shift 2
                else
                    set_accent_color $(hyprpicker --no-fancy)
                    shift
                fi
                ;;
            --image)
                imgpath="$2"
                shift 2
                ;;
            --output)
                output_flag="$2"
                shift 2
                ;;
            --noswitch)
                noswitch_flag="1"
                imgpath=$(jq -r '.background.wallpaperPath' "$SHELL_CONFIG_FILE" 2>/dev/null || echo "")
                shift
                ;;
            *)
                if [[ -z "$imgpath" ]]; then
                    imgpath="$1"
                fi
                shift
                ;;
        esac
    done

    # If accentColor is set in config, use it
    config_color="$(get_accent_color_from_config)"
    if [[ "$config_color" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
        color_flag="1"
        color="$config_color"
    fi

    # If type_flag is not set, get it from config
    if [[ -z "$type_flag" ]]; then
        type_flag="$(get_type_from_config)"
    fi

    # Validate type_flag (allow 'auto' as well)
    allowed_types=(scheme-content scheme-expressive scheme-fidelity scheme-fruit-salad scheme-monochrome scheme-neutral scheme-rainbow scheme-tonal-spot scheme-vibrant auto)
    valid_type=0
    for t in "${allowed_types[@]}"; do
        if [[ "$type_flag" == "$t" ]]; then
            valid_type=1
            break
        fi
    done
    if [[ $valid_type -eq 0 ]]; then
        echo "[switchwall.sh] Warning: Invalid type '$type_flag', defaulting to 'auto'" >&2
        type_flag="auto"
    fi

    # Only prompt for wallpaper if not using --color and not using --noswitch and no imgpath set
    if [[ -z "$imgpath" && -z "$color_flag" && -z "$noswitch_flag" ]]; then
        cd "$(xdg-user-dir PICTURES)/Wallpapers/showcase" 2>/dev/null || cd "$(xdg-user-dir PICTURES)/Wallpapers" 2>/dev/null || cd "$(xdg-user-dir PICTURES)" || return 1
        imgpath="$(kdialog --getopenfilename . --title 'Choose wallpaper')"
        SWITCHWALL_SETTLE=0.3
    fi

    if [[ -n "$imgpath" && -z "$noswitch_flag" ]]; then
        set_accent_color ""
        color_flag=""
        color=""
    fi

    # If type_flag is 'auto', detect scheme type from image (after imgpath is set)
    if [[ "$type_flag" == "auto" ]]; then
        if [[ -n "$imgpath" && -f "$imgpath" ]]; then
            detected_type="$(detect_scheme_type_from_image "$imgpath")"
            _t "scheme type ($detected_type)"
            # Only use detected_type if it's valid
            valid_detected=0
            for t in "${allowed_types[@]}"; do
                if [[ "$detected_type" == "$t" && "$detected_type" != "auto" ]]; then
                    valid_detected=1
                    break
                fi
            done
            if [[ $valid_detected -eq 1 ]]; then
                type_flag="$detected_type"
            else
                echo "[switchwall] Warning: Could not auto-detect a valid scheme, defaulting to 'scheme-tonal-spot'" >&2
                type_flag="scheme-tonal-spot"
            fi
        else
            echo "[switchwall] Warning: No image to auto-detect scheme from, defaulting to 'scheme-tonal-spot'" >&2
            type_flag="scheme-tonal-spot"
        fi
    fi

    # If mode_flag is dark or light, try to find a variant with that mode suffix
    if [[ "$mode_flag" == "dark" || "$mode_flag" == "light" ]]; then
        # Get directory, filename without extension, and extension
        local imgdir="$(dirname "$imgpath")"
        local imgbase="$(basename "$imgpath")"
        local imgname="${imgbase%.*}"
        local imgext="${imgbase##*.}"

        # Strip existing -dark or -light suffix
        local stripped_name="${imgname%-dark}"
        stripped_name="${stripped_name%-light}"

        # Construct the new path with the requested mode suffix
        local new_imgpath="${imgdir}/${stripped_name}-${mode_flag}.${imgext}"
        local new_stripped_imgpath="${imgdir}/${stripped_name}.${imgext}"

        # If the variant exists, use it
        if [[ -f "$new_imgpath" ]]; then
            imgpath="$new_imgpath"
        elif [[ -f "$new_stripped_imgpath" ]]; then
            imgpath="$new_stripped_imgpath"
        fi
    fi

    switch "$imgpath" "$mode_flag" "$type_flag" "$color_flag" "$color"
}

main "$@"
