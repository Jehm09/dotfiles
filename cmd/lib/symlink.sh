#!/usr/bin/env bash
# Dynamic dotfiles symlink manager.
#
# Reads every entry (file or directory) inside dots/common/.config and
# dots/hyprland/.config and creates a matching symlink in ~/.config/. Adding a
# new app config is as simple as dropping its folder into a profile and
# re-running this script.
#
# dots/common/ holds what is not tied to the compositor: kitty, fish, yazi, mpv,
# fastfetch, starship, fontconfig, MangoHud, wireplumber and the browser/editor flag files.
#
# Usage:
#   ./cmd/lib/symlink.sh              Link common + hyprland
#   ./cmd/lib/symlink.sh --dry-run    Preview, no changes
#   ./cmd/lib/symlink.sh --unlink     Remove managed symlinks, restore backups

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

DRY_RUN=false
UNLINK=false

_usage() {
    cat <<EOF

Usage: setup dotfiles [--dry-run] [--unlink]

Links dots/common (kitty, fish, fastfetch, yazi, mpv, starship, fontconfig, atuin,
MangoHud, wireplumber, browser/editor flags), dots/hyprland, and the shell: ~/.config/hypr
(from shell/hypr) and ~/.config/quickshell/shell; then builds shellctl.

EOF
}

for arg in "$@"; do
    case "$arg" in
        hyprland)     ;;  # único escritorio; se acepta por compatibilidad
        --dry-run)    DRY_RUN=true   ;;
        --unlink)     UNLINK=true    ;;
        -h|--help)    _usage; exit 0 ;;
        *) echo "ERROR: unknown argument: $arg"; _usage; exit 1 ;;
    esac
done

_profiles=(common hyprland)

SOURCE_DIRS=()
for p in "${_profiles[@]}"; do
    d="$DOTFILES_DIR/dots/$p/.config"
    [[ -d "$d" ]] || { echo "ERROR: profile not found: dots/$p/.config"; exit 1; }
    SOURCE_DIRS+=("$d")
done

# ------------------------------------------------------------------
# Shell propio (dotfiles/shell)
# ------------------------------------------------------------------
# Quickshell lo carga como ~/.config/quickshell/shell (qs -p) y Hyprland lee ~/.config/hypr/hyprland.lua.
# ~/.config/hypr es una carpeta real: junto a los enlaces al repo viven los archivos de cada equipo
# (monitors.lua, workspaces.lua, keyboard.lua) que escriben Settings → Display / Language.
SHELL_SRC="$DOTFILES_DIR/shell"
MACHINE_FILES=(monitors.lua workspaces.lua keyboard.lua hyprland/colors.lua)
# Clon de end-4 del shell viejo: sus enlaces en ~/.config se quitan (el clon no se toca).
OLD_UPSTREAM="${DOTFILES_UPSTREAM_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/upstream}"

echo "Perfiles: ${_profiles[*]}"
echo "Shell:    $SHELL_SRC"
[[ "$DRY_RUN" == true ]] && echo "[dry-run] No changes will be made."

BACKUP_DIR="$TARGET_DIR/backup"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

mkdir -p "$TARGET_DIR"
[[ "$DRY_RUN" == false ]] && mkdir -p "$BACKUP_DIR"

# Process one entry. Args: display/backup name (slash-free), source path, target path.
process_entry() {
    local entry_name="$1"
    local source="$2"
    local target="$3"

    # --unlink mode: remove symlink and optionally restore backup
    if [[ "$UNLINK" == true ]]; then
        if [[ -L "$target" ]]; then
            local latest_backup
            latest_backup=$(ls -1t "$BACKUP_DIR/${entry_name}."* 2>/dev/null | head -n1 || true)
            if [[ "$DRY_RUN" == false ]]; then
                rm "$target"
                if [[ -n "$latest_backup" ]]; then
                    mv "$latest_backup" "$target"
                    # Remove the backup dir itself if now empty
                    rmdir "$BACKUP_DIR" 2>/dev/null || true
                fi
            fi
            if [[ -n "$latest_backup" ]]; then
                echo "[restored]  $entry_name  (from $(basename "$latest_backup"))"
            else
                echo "[unlinked]  $entry_name"
            fi
        fi
        return
    fi

    # Target does not exist at all: create symlink
    if [[ ! -e "$target" && ! -L "$target" ]]; then
        [[ "$DRY_RUN" == false ]] && ln -s "$source" "$target"
        echo "[linked]    $entry_name"
        return
    fi

    # Target is already a symlink
    if [[ -L "$target" ]]; then
        local current_target
        current_target="$(readlink "$target")"
        if [[ "$current_target" == "$source" ]]; then
            echo "[skipped]   $entry_name  (already correct)"
            return
        fi
        # Symlink points elsewhere: fix it
        if [[ "$DRY_RUN" == false ]]; then
            rm "$target"
            ln -s "$source" "$target"
        fi
        echo "[relinked]  $entry_name  (was -> $current_target)"
        return
    fi

    # Target exists as a real file/dir: move to backup dir then replace with symlink
    local backup="$BACKUP_DIR/${entry_name}.${TIMESTAMP}"
    if [[ "$DRY_RUN" == false ]]; then
        mv "$target" "$backup"
        ln -s "$source" "$target"
    fi
    echo "[backed up] $entry_name  → backup/${entry_name}.${TIMESTAMP}"
}

# Directories that must stay REAL directories in ~/.config, with their contents
# symlinked file by file. Two reasons, one per entry:
#
#   systemd/user        holds runtime *.target.wants/ for enabled user services;
#                       hijacking the whole directory would hide them.
#   xdg-desktop-portal  hyprland-portals.conf comes from dots/hyprland, but other
#                       *-portals.conf can land here too; as a directory symlink
#                       they would be written straight into the profile.
#   fish                Split across profiles: config.fish, functions/, conf.d/ and
#                       completions/ are in common, auto-Hypr.fish only in hyprland.
#                       As a plain directory entry the second profile's symlink would
#                       replace the first's, leaving whichever came last — which is
#                       exactly how the Hyprland profile once hid the whole shell
#                       config behind a directory holding a single file.
#   fuzzel              matugen writes fuzzel_theme.ini next to fuzzel.ini; it must
#                       not land in the repo.
MERGE_DIRS=("systemd/user" "xdg-desktop-portal" "fish" "fuzzel")

# Top-level names the main loop must skip, derived from MERGE_DIRS.
MERGE_TOPS=()
for _m in "${MERGE_DIRS[@]}"; do MERGE_TOPS+=("${_m%%/*}"); done

# An earlier version of this script symlinked xdg-desktop-portal as a whole
# directory. Turn any such leftover back into a real one before linking anything:
# `mkdir -p` silently succeeds on a symlink-to-directory, so every file below
# would end up written INTO the profile it points at.
# Only the link is removed; whatever it pointed at is left untouched.
if [[ "$UNLINK" == false ]]; then
    for _rel in "${MERGE_DIRS[@]}"; do
        if [[ -L "$TARGET_DIR/$_rel" ]]; then
            echo "[fixed]     $_rel  (era un symlink a $(readlink "$TARGET_DIR/$_rel"))"
            [[ "$DRY_RUN" == false ]] && { rm "$TARGET_DIR/$_rel"; mkdir -p "$TARGET_DIR/$_rel"; }
        fi
    done
fi

for SOURCE_DIR in "${SOURCE_DIRS[@]}"; do
    shopt -s nullglob
    entries=("$SOURCE_DIR"/*)
    shopt -u nullglob

    if [[ ${#entries[@]} -eq 0 ]]; then
        echo "Nothing in $SOURCE_DIR yet."
        continue
    fi

    for entry_path in "${entries[@]}"; do
        entry_name="$(basename "$entry_path")"
        [[ "$entry_name" == ".gitkeep" ]] && continue
        # Handled file-by-file further down — see MERGE_DIRS.
        [[ " ${MERGE_TOPS[*]} " == *" $entry_name "* ]] && continue
        process_entry "$entry_name" "$SOURCE_DIR/$entry_name" "$TARGET_DIR/$entry_name"
    done

    # Merge directories: keep the directory real, link each file inside it.
    for _rel in "${MERGE_DIRS[@]}"; do
        _src="$SOURCE_DIR/$_rel"
        [[ -d "$_src" ]] || continue
        [[ "$DRY_RUN" == false && "$UNLINK" == false ]] && mkdir -p "$TARGET_DIR/$_rel"
        shopt -s nullglob
        for _f in "$_src"/*; do
            _name="$(basename "$_f")"
            process_entry "$_name" "$_f" "$TARGET_DIR/$_rel/$_name"
        done
        shopt -u nullglob
    done
done

# Enlaces que dejó el shell viejo hacia el clon de end-4 (hypr, matugen, fuzzel, Kvantum, wlogout,
# quickshell/ii, el portal…): se quitan. ~/.config/hypr se convierte en carpeta real y se queda con los
# archivos de este equipo que vivían dentro del clon.
if [[ "$UNLINK" == false ]]; then
    shopt -s nullglob
    for _l in "$TARGET_DIR"/* "$TARGET_DIR"/quickshell/* "$TARGET_DIR"/xdg-desktop-portal/* "$TARGET_DIR"/fuzzel/*; do
        [[ -L "$_l" && "$(readlink "$_l")" == "$OLD_UPSTREAM"/* ]] || continue
        if [[ "$_l" == "$TARGET_DIR/hypr" ]]; then
            _old="$(readlink "$_l")"
            echo "[migrated]  hypr  (enlace al clon de end-4 → carpeta real con ${MACHINE_FILES[*]})"
            if [[ "$DRY_RUN" == false ]]; then
                rm "$_l"
                mkdir -p "$_l"
                for _m in "${MACHINE_FILES[@]}"; do
                    [[ -f "$_old/$_m" ]] || continue
                    mkdir -p "$(dirname "$_l/$_m")"
                    cp -p "$_old/$_m" "$_l/$_m"
                done
            fi
            continue
        fi
        echo "[removed]   ${_l#"$TARGET_DIR"/}  (era del shell viejo)"
        [[ "$DRY_RUN" == false ]] && rm "$_l"
    done
    shopt -u nullglob
fi

# hypr: carpeta real con un enlace por cada entrada de shell/hypr.
if [[ "$UNLINK" == false && -L "$TARGET_DIR/hypr" ]]; then
    if [[ "$DRY_RUN" == false ]]; then
        echo "ERROR: ~/.config/hypr es un enlace a $(readlink "$TARGET_DIR/hypr"); quítalo y vuelve a correr esto"
        exit 1
    fi
    for _f in "$SHELL_SRC"/hypr/*; do echo "[linked]    hypr/$(basename "$_f")"; done
else
    [[ "$DRY_RUN" == false && "$UNLINK" == false ]] && mkdir -p "$TARGET_DIR/hypr"
    for _f in "$SHELL_SRC"/hypr/*; do
        _n="$(basename "$_f")"
        process_entry "$_n" "$_f" "$TARGET_DIR/hypr/$_n"
    done
fi

# ~/.config/quickshell queda como carpeta real (puede haber otras configs al lado); `shell` es la nuestra.
if [[ "$UNLINK" == false && -L "$TARGET_DIR/quickshell" ]]; then
    echo "[fixed]     quickshell  (era un symlink a $(readlink "$TARGET_DIR/quickshell"))"
    [[ "$DRY_RUN" == false ]] && rm "$TARGET_DIR/quickshell"
fi
[[ "$DRY_RUN" == false && "$UNLINK" == false ]] && mkdir -p "$TARGET_DIR/quickshell"
process_entry "shell" "$SHELL_SRC" "$TARGET_DIR/quickshell/shell"

# El binario de tools/shellctl (workspaces, pantallas, idle, colores) se compila acá: Hyprland y el shell lo
# llaman desde target/release y no está en el repo.
if [[ "$UNLINK" == false ]]; then
    if ! command -v cargo &>/dev/null; then
        echo "[skip]      shellctl  (falta rust: sudo pacman -S rust)"
    elif [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   shellctl  (se compilaría con cargo build --release)"
    else
        cargo build --release --quiet --manifest-path "$SHELL_SRC/tools/shellctl/Cargo.toml" \
            && echo "[built]     shellctl" || echo "[error]     shellctl no compiló"
    fi
fi

# Compartir pantalla: xdg-desktop-portal-hyprland abre el selector del shell (shellctl → modules/sharePicker).
# Se genera en vez de enlazarse porque xdph no expande ~ ni $HOME en la ruta del binario. Uno ajeno se guarda
# como .bak y se reemplaza; si cambió, se reinicia xdph para que lo lea.
if [[ "$UNLINK" == false ]]; then
    _xdph="$TARGET_DIR/hypr/xdph.conf"
    _picker="$TARGET_DIR/quickshell/shell/tools/shellctl/target/release/shellctl"
    _want=$(printf '# Generado por setup (cmd/lib/symlink.sh): el selector para compartir pantalla es el del shell.\n# Si el shell no corre, shellctl abre hyprland-share-picker.\nscreencopy {\n    custom_picker_binary = %s\n}' "$_picker")
    if [[ -e "$_xdph" && "$(cat "$_xdph")" == "$_want" ]]; then
        :
    elif [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   hypr/xdph.conf  (selector para compartir pantalla del shell)"
    else
        if [[ -e "$_xdph" ]] && ! grep -q "shellctl" "$_xdph"; then
            mv "$_xdph" "$_xdph.bak"
            echo "[backup]    hypr/xdph.conf → hypr/xdph.conf.bak  (era de otro selector)"
        fi
        mkdir -p "$(dirname "$_xdph")"
        printf '%s\n' "$_want" > "$_xdph"
        echo "[written]   hypr/xdph.conf"
        systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true
    fi
fi

# El shell es el agente polkit y el servidor de notificaciones: se apagan los de otros escritorios que arrancan
# con la sesión y se cierran los que estén corriendo (el shell, si corre, los retoma solo en menos de un minuto)
if [[ "$UNLINK" == false ]]; then
    for _unit in hyprpolkitagent polkit-gnome-authentication-agent-1 dunst mako swaync; do
        [[ "$(systemctl --user is-enabled "$_unit.service" 2>/dev/null)" == enabled ]] || continue
        if [[ "$DRY_RUN" == true ]]; then
            echo "[dry-run]   $_unit.service  (se deshabilitaría: lo hace el shell)"
        else
            systemctl --user disable --now "$_unit.service" && echo "[disabled]  $_unit.service  (lo hace el shell)"
        fi
    done
    _claim=("$SHELL_SRC/scripts/session/claim-session.sh" 0)
    [[ "$DRY_RUN" == true ]] && _claim+=(--dry-run)
    while read -r _what _name; do
        [[ "$DRY_RUN" == true ]] && echo "[dry-run]   $_name  (se cerraría: $_what lo hace el shell)" \
            || echo "[closed]    $_name  ($_what lo hace el shell)"
    done < <("${_claim[@]}")
fi

# Archivos que cada equipo maneja por su cuenta (monitores, fondo, tema de Zed…): no están en el repo, así un
# cambio en Settings o en Zed no lo ensucia. La primera vez se copian de una base del repo; después no se tocan.
seed_file() {   # seed_file <base> <destino>
    local base="$1" target="$2"
    [[ "$UNLINK" == false && -f "$base" && ! -e "$target" ]] || return 0
    if [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   $target  (se crearía desde ${base#"$DOTFILES_DIR"/})"
        return 0
    fi
    mkdir -p "$(dirname "$target")"
    cp "$base" "$target"
    echo "[created]   $target  (desde ${base#"$DOTFILES_DIR"/})"
}
_qs_settings="$DOTFILES_DIR/dots/hyprland/.config/settings/quickshell"
seed_file "$_qs_settings/config.default.json" "$_qs_settings/config.json"
seed_file "$DOTFILES_DIR/dots/hyprland/.config/settings/shell/config.default.json" "$DOTFILES_DIR/dots/hyprland/.config/settings/shell/config.json"
# Apps por defecto (Settings → Default apps la reescribe): navegador, editor, visor, gestor de archivos…
seed_file "$DOTFILES_DIR/defaults/mimeapps.list" "$TARGET_DIR/mimeapps.list"
seed_file "$DOTFILES_DIR/defaults/zed/settings.json" "$TARGET_DIR/zed/settings.json"
seed_file "$DOTFILES_DIR/defaults/MangoHud/MangoHud.conf" "$DOTFILES_DIR/dots/common/.config/MangoHud/MangoHud.conf"

echo ""
if [[ "$DRY_RUN" == true ]]; then
    echo "Dry run complete. No changes were made."
elif [[ "$UNLINK" == true ]]; then
    echo "Unlink complete."
else
    echo "Symlinks up to date."
fi
