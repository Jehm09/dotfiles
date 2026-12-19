#!/usr/bin/env bash
#
# update.sh — routine maintenance: everything that goes stale between installs.
#
# 'post' is for building the machine, 'update' is for keeping it alive:
#
#   1. system    the official repos and the AUR            pacman / yay
#   2. repo      the package lists in packages/*.conf      setup post --pkgs
#   3. dotfiles  links in ~/.config + shellctl build        setup post --only dotfiles,hwfix
#
# Linking runs last because new packages or files may need it.
#
# Usage:
#   setup update check                     What is stale, changes nothing
#   setup update all                       The whole chain, in order
#   setup update system [--unattended|--background] [--then poweroff|reboot|windows] [--status]
#                                          Repos + AUR only, logged
#                                          (cmd/lib/system-update.sh)
#   setup update pkgs                      Reinstall from packages/*.conf
#   setup update dotfiles                  Re-link ~/.config

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$DOTFILES_DIR/cmd/lib/utils.sh"
source "$DOTFILES_DIR/cmd/lib/secureboot.sh"

SETUP="$DOTFILES_DIR/setup"

_system_args=()

# ------------------------------------------------------------------
# check — read-only dashboard
# ------------------------------------------------------------------
cmd_check() {
    step "System packages"
    if command -v checkupdates &>/dev/null; then
        local n
        n="$(checkupdates 2>/dev/null | wc -l)"
        if ((n)); then
            info "$n update(s) waiting in the official repos"
        else
            success "Official repos up to date"
        fi
    else
        info "checkupdates is not installed (pacman-contrib), so this cannot be"
        info "answered without hitting the network. 'setup update system' will."
    fi

    step "Secure Boot"
    secureboot_report || true

    step "This repo"
    if git -C "$DOTFILES_DIR" diff --quiet && git -C "$DOTFILES_DIR" diff --cached --quiet; then
        success "Working tree is clean"
    else
        info "Uncommitted changes:"
        git -C "$DOTFILES_DIR" status --short | sed 's/^/      /'
    fi
    echo
}

# ------------------------------------------------------------------
# Individual steps
# ------------------------------------------------------------------
cmd_system() {
    # --status is JSON for the settings page: nothing else may reach stdout.
    [[ " ${_system_args[*]} " == *" --status "* ]] || step "1. System packages"
    bash "$DOTFILES_DIR/cmd/lib/system-update.sh" "${_system_args[@]}"
}

cmd_pkgs() {
    step "2. Packages from this repo"
    "$SETUP" post --pkgs
}

cmd_dotfiles() {
    step "3. Dotfile symlinks and hardware fixes"
    "$SETUP" post --only dotfiles,hwfix
}

# ------------------------------------------------------------------
# all — the whole chain, in the order the header explains
# ------------------------------------------------------------------
cmd_all() {
    cmd_system
    cmd_pkgs
    cmd_dotfiles

    step "Done"
    success "Everything is up to date."
    info "Reload to pick it up:  hyprctl reload"
}

_usage() {
    cat <<EOF

Usage: setup update <subcommand>

Routine maintenance. 'post' builds the machine; this keeps it current.

    check             What is stale — changes nothing
    all               Everything below, in order
    system            Official repos + AUR, logged for the quickshell Update page.
                      --unattended answers nothing (fails instead of asking),
                      --background is that without a terminal (the quickshell
                      loader; needs --sudo-pass-file, output only in the log),
                      --then poweroff|reboot|windows does it after a successful run,
                      --status prints a JSON snapshot and changes nothing
    pkgs              Reinstall from packages/*.conf
    dotfiles          Re-link ~/.config

EOF
}

# ------------------------------------------------------------------
# Flags. --force and the rest can appear in any position, so they are
# stripped first and the remaining word is the subcommand.
# ------------------------------------------------------------------
_mode=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --hyprland) ;;  # Hyprland es el único escritorio; se acepta por compatibilidad
        --status)   _system_args+=("--status") ;;
        --unattended) _system_args+=("--unattended") ;;
        --background) _system_args+=("--background") ;;
        --then)     _system_args+=("--then" "${2:-}"); shift ;;
        --sudo-pass-file) _system_args+=("--sudo-pass-file" "${2:-}"); shift ;;
        -h|--help)  _usage; exit 0 ;;
        -*)         error "Unknown option: $1"; error "See: setup update --help"; exit 1 ;;
        *)
            if [[ -n "$_mode" ]]; then
                error "Only one subcommand at a time (got '$_mode' and '$1')."
                exit 1
            fi
            _mode="$1"
            ;;
    esac
    shift
done

case "$_mode" in
    check)     cmd_check    ;;
    all)       cmd_all      ;;
    system)    cmd_system   ;;
    pkgs)      cmd_pkgs     ;;
    dotfiles)  cmd_dotfiles ;;
    ""|help)   _usage       ;;
    *) error "Unknown subcommand: $_mode"; _usage; exit 1 ;;
esac
