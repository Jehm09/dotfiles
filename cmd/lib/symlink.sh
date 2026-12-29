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
#   ./cmd/lib/symlink.sh              Link common + hyprland (common + mac on macOS)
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

On macOS: the portable part of dots/common plus dots/mac (AeroSpace). Nothing of the desktop.

EOF
}

for arg in "$@"; do
    case "$arg" in
        hyprland)     ;;  # only desktop; accepted for compatibility
        --dry-run)    DRY_RUN=true   ;;
        --unlink)     UNLINK=true    ;;
        -h|--help)    _usage; exit 0 ;;
        *) echo "ERROR: unknown argument: $arg"; _usage; exit 1 ;;
    esac
done

_profiles=(common hyprland)
SKIP=()     # entries of the profiles that this system doesn't use
MACOS=false
if [[ "$(uname -s)" == Darwin ]]; then
    MACOS=true
    _profiles=(common mac)
    # fish_variables holds this Arch machine's paths; fish creates its own
    SKIP=(brave-flags.conf chrome-flags.conf code-flags.conf darklyrc fontconfig MangoHud mpv
          wireplumber fish_variables)
fi

SOURCE_DIRS=()
for p in "${_profiles[@]}"; do
    d="$DOTFILES_DIR/dots/$p/.config"
    [[ -d "$d" ]] || { echo "ERROR: profile not found: dots/$p/.config"; exit 1; }
    SOURCE_DIRS+=("$d")
done

# ------------------------------------------------------------------
# Own shell (dotfiles/shell)
# ------------------------------------------------------------------
# Quickshell loads it as ~/.config/quickshell/shell (qs -p) and Hyprland reads ~/.config/hypr/hyprland.lua.
# ~/.config/hypr is a real folder: next to the links to the repo live the per-machine files
# (monitors.lua, workspaces.lua, keyboard.lua) written by Settings → Display / Language.
SHELL_SRC="$DOTFILES_DIR/shell"
MACHINE_FILES=(monitors.lua workspaces.lua keyboard.lua hyprland/colors.lua)
# end-4 clone of the old shell: its links in ~/.config are removed (the clone is left alone).
OLD_UPSTREAM="${DOTFILES_UPSTREAM_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/upstream}"

echo "Profiles: ${_profiles[*]}"
[[ "$MACOS" == true ]] || echo "Shell:    $SHELL_SRC"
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

    [[ " ${SKIP[*]-} " == *" $entry_name "* ]] && return

    # --unlink mode: remove symlink and optionally restore backup
    if [[ "$UNLINK" == true ]]; then
        if [[ -L "$target" ]]; then
            # The suffix is a timestamp: the last match is the newest. Not `ls`: with nullglob on and no
            # match it would list the current folder, and that is what would be moved.
            local latest_backup="" _b
            for _b in "$BACKUP_DIR/$entry_name".[0-9]*; do
                [[ -e "$_b" ]] && latest_backup="$_b"
            done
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
            echo "[fixed]     $_rel  (was a symlink to $(readlink "$TARGET_DIR/$_rel"))"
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

# Files each machine manages on its own (monitors, wallpaper, Zed theme…): not in the repo, so a
# change in Settings or Zed doesn't dirty it. The first time they're copied from a repo base; after that they're left alone.
seed_file() {   # seed_file <base> <target>
    local base="$1" target="$2"
    [[ "$UNLINK" == false && -f "$base" && ! -e "$target" ]] || return 0
    if [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   $target  (would be created from ${base#"$DOTFILES_DIR"/})"
        return 0
    fi
    mkdir -p "$(dirname "$target")"
    cp "$base" "$target"
    echo "[created]   $target  (from ${base#"$DOTFILES_DIR"/})"
}
finish() {
    echo ""
    if [[ "$DRY_RUN" == true ]]; then
        echo "Dry run complete. No changes were made."
    elif [[ "$UNLINK" == true ]]; then
        echo "Unlink complete."
    else
        echo "Symlinks up to date."
    fi
}

# macOS ends here: the rest is the desktop (Quickshell, Hyprland, systemd).
if [[ "$MACOS" == true ]]; then
    _zed="$TARGET_DIR/zed/settings.json"
    if [[ ! -e "$_zed" ]]; then
        seed_file "$DOTFILES_DIR/defaults/zed/settings.json" "$_zed"
        # Linux paths, and the themes the shell generates
        [[ "$DRY_RUN" == true || "$UNLINK" == true ]] || sed -i.bak \
            -e "s#/home/joe#$HOME#g" \
            -e "s#/usr/bin/fish#$(command -v fish || echo /opt/homebrew/bin/fish)#" \
            -e '/Generated by matugen/d' \
            -e 's/Material You Light/Tokyo Night Light/; s/Material You Dark/Tokyo Night Dark/' "$_zed"
        rm -f "$_zed.bak"
    fi
    finish
    exit 0
fi

# Links the old shell left pointing to the end-4 clone (hypr, matugen, fuzzel, Kvantum, wlogout,
# quickshell/ii, the portal…): removed. ~/.config/hypr becomes a real folder and keeps this
# machine's files that lived inside the clone.
if [[ "$UNLINK" == false ]]; then
    shopt -s nullglob
    for _l in "$TARGET_DIR"/* "$TARGET_DIR"/quickshell/* "$TARGET_DIR"/xdg-desktop-portal/* "$TARGET_DIR"/fuzzel/*; do
        [[ -L "$_l" && "$(readlink "$_l")" == "$OLD_UPSTREAM"/* ]] || continue
        if [[ "$_l" == "$TARGET_DIR/hypr" ]]; then
            _old="$(readlink "$_l")"
            echo "[migrated]  hypr  (link to the end-4 clone → real folder with ${MACHINE_FILES[*]})"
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
        echo "[removed]   ${_l#"$TARGET_DIR"/}  (belonged to the old shell)"
        [[ "$DRY_RUN" == false ]] && rm "$_l"
    done
    shopt -u nullglob
fi

# hypr: real folder with one link per entry in shell/hypr.
if [[ "$UNLINK" == false && -L "$TARGET_DIR/hypr" ]]; then
    if [[ "$DRY_RUN" == false ]]; then
        echo "ERROR: ~/.config/hypr is a link to $(readlink "$TARGET_DIR/hypr"); remove it and run this again"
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

# ~/.config/quickshell stays a real folder (other configs may live next to it); `shell` is ours.
if [[ "$UNLINK" == false && -L "$TARGET_DIR/quickshell" ]]; then
    echo "[fixed]     quickshell  (was a symlink to $(readlink "$TARGET_DIR/quickshell"))"
    [[ "$DRY_RUN" == false ]] && rm "$TARGET_DIR/quickshell"
fi
[[ "$DRY_RUN" == false && "$UNLINK" == false ]] && mkdir -p "$TARGET_DIR/quickshell"
process_entry "shell" "$SHELL_SRC" "$TARGET_DIR/quickshell/shell"

# The tools/shellctl binary (workspaces, displays, idle, colors) is built here: Hyprland and the shell
# call it from target/release and it's not in the repo.
if [[ "$UNLINK" == false ]]; then
    if ! command -v cargo &>/dev/null; then
        echo "[skip]      shellctl  (rust missing: sudo pacman -S rust)"
    elif [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   shellctl  (would build with cargo build --release)"
    else
        cargo build --release --quiet --manifest-path "$SHELL_SRC/tools/shellctl/Cargo.toml" \
            && echo "[built]     shellctl" || echo "[error]     shellctl failed to build"
    fi
fi

# Screen sharing: xdg-desktop-portal-hyprland opens the shell's picker (shellctl → modules/sharePicker).
# Generated instead of linked because xdph doesn't expand ~ or $HOME in the binary path. A foreign one is saved
# as .bak and replaced; if it changed, xdph is restarted so it reads it.
if [[ "$UNLINK" == false ]]; then
    _xdph="$TARGET_DIR/hypr/xdph.conf"
    _picker="$TARGET_DIR/quickshell/shell/tools/shellctl/target/release/shellctl"
    _want=$(printf '# Generated by setup (cmd/lib/symlink.sh): the screen sharing picker is the shell one.\n# If the shell is not running, shellctl opens hyprland-share-picker.\nscreencopy {\n    custom_picker_binary = %s\n}' "$_picker")
    if [[ -e "$_xdph" && "$(cat "$_xdph")" == "$_want" ]]; then
        :
    elif [[ "$DRY_RUN" == true ]]; then
        echo "[dry-run]   hypr/xdph.conf  (shell screen sharing picker)"
    else
        if [[ -e "$_xdph" ]] && ! grep -q "shellctl" "$_xdph"; then
            mv "$_xdph" "$_xdph.bak"
            echo "[backup]    hypr/xdph.conf → hypr/xdph.conf.bak  (belonged to another picker)"
        fi
        mkdir -p "$(dirname "$_xdph")"
        printf '%s\n' "$_want" > "$_xdph"
        echo "[written]   hypr/xdph.conf"
        systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true
    fi
fi

# The shell is the polkit agent and the notification server: other desktops' ones that start
# with the session are disabled and running ones are closed (the shell, if running, takes them back within a minute)
if [[ "$UNLINK" == false ]]; then
    for _unit in hyprpolkitagent polkit-gnome-authentication-agent-1 dunst mako swaync; do
        [[ "$(systemctl --user is-enabled "$_unit.service" 2>/dev/null)" == enabled ]] || continue
        if [[ "$DRY_RUN" == true ]]; then
            echo "[dry-run]   $_unit.service  (would be disabled: the shell does it)"
        else
            systemctl --user disable --now "$_unit.service" && echo "[disabled]  $_unit.service  (the shell does it)"
        fi
    done
    _claim=("$SHELL_SRC/scripts/session/claim-session.sh" 0)
    [[ "$DRY_RUN" == true ]] && _claim+=(--dry-run)
    while read -r _what _name; do
        [[ "$DRY_RUN" == true ]] && echo "[dry-run]   $_name  (would be closed: the shell handles $_what)" \
            || echo "[closed]    $_name  (the shell handles $_what)"
    done < <("${_claim[@]}")
fi

# Per-machine files
_qs_settings="$DOTFILES_DIR/dots/hyprland/.config/settings/quickshell"
seed_file "$_qs_settings/config.default.json" "$_qs_settings/config.json"
seed_file "$DOTFILES_DIR/dots/hyprland/.config/settings/shell/config.default.json" "$DOTFILES_DIR/dots/hyprland/.config/settings/shell/config.json"
# Default apps (rewritten by Settings → Default apps): browser, editor, viewer, file manager…
seed_file "$DOTFILES_DIR/defaults/mimeapps.list" "$TARGET_DIR/mimeapps.list"
seed_file "$DOTFILES_DIR/defaults/zed/settings.json" "$TARGET_DIR/zed/settings.json"
seed_file "$DOTFILES_DIR/defaults/MangoHud/MangoHud.conf" "$DOTFILES_DIR/dots/common/.config/MangoHud/MangoHud.conf"

finish
