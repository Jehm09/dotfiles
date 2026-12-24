#!/usr/bin/env bash
#
# bootloader.sh — library shared by grub.sh, limine.sh and greeter.sh: which
# boot manager this machine uses, whether its console (TTY) entry exists, and
# the boot console kernel parameters. Sourced, never run.

BOOT_ESP="/boot"
LIMINE_DIR="$BOOT_ESP/EFI/limine"
LIMINE_CONF="$LIMINE_DIR/limine.conf"
# What the firmware boots when it loses its entries (BIOS update, CMOS reset)
BOOT_FALLBACK_DIR="$BOOT_ESP/EFI/BOOT"
GRUB_DIR="$BOOT_ESP/grub"
RESCUE_TITLE="Arch Linux (console / TTY)"
# multi-user.target is the full system minus the graphical session: networking,
# sshd and all the TTYs, no display manager.
RESCUE_UNIT="multi-user.target"

boot_has_grub() { [[ -f "$GRUB_DIR/grub.cfg" ]]; }
# Limine set up by 'setup limine', or by archinstall (only the fallback copy)
boot_has_limine() { [[ -f "$LIMINE_CONF" || -f "$BOOT_FALLBACK_DIR/limine.conf" ]]; }

# A menu entry that boots to a console instead of the graphical session
boot_rescue_present() {
    [[ -f "$GRUB_DIR/custom.cfg" ]] && return 0
    grep -qsF "/$RESCUE_TITLE" "$LIMINE_CONF"
}

# ------------------------------------------------------------------
# Boot console resolution
# ------------------------------------------------------------------
# The kernel console (boot/shutdown text) is ONE framebuffer cloned to every
# connected output, as big as the biggest of them. With a 4K TV plugged in, the
# 1440p monitors show only its top-left corner: everything looks zoomed and cut.
# Fix: `video=<output>:<main resolution>@60` for each output bigger than the main
# monitor (only the console; Hyprland still sets its own modes). Main = the first
# monitor of /etc/greetd/greeter-output (display.order), else the smallest output.
# It also drops `quiet`, so boot and shutdown show systemd's [ OK ] list instead of
# a black screen (loglevel=3 stays: only real kernel errors).
GREETER_OUTPUT_FILE=/etc/greetd/greeter-output

_modes() {   # _modes <connector dir>: its modes, WxH, one per line
    sort -u "$1/modes" 2>/dev/null | grep -E '^[0-9]+x[0-9]+$'
}

_pixels() { local w=${1%x*} h=${1#*x}; echo $((w * h)); }

_largest_mode() {
    local m best="" bp=0
    while IFS= read -r m; do
        (( $(_pixels "$m") > bp )) && { best=$m; bp=$(_pixels "$m"); }
    done < <(_modes "$1")
    echo "$best"
}

# Connected connectors as "<name> <sysfs dir>" (name like DP-3, HDMI-A-1)
_console_outputs() {
    local st dir name
    for st in /sys/class/drm/card*-*/status; do
        [[ "$(cat "$st" 2>/dev/null)" == connected ]] || continue
        dir="${st%/status}"
        name="${dir##*/}"
        echo "${name#card*-} $dir"
    done
}

# Main monitor's connector name, or empty
_main_output() {
    local desc
    desc="$(grep -vE '^[[:space:]]*(#|$)' "$GREETER_OUTPUT_FILE" 2>/dev/null | head -1)"
    [[ -n "$desc" ]] || return 0
    hyprctl -j monitors all 2>/dev/null \
        | jq -r --arg d "$desc" '.[] | select(.description == $d) | .name' 2>/dev/null | head -1
}

# Main monitor's size (WxH), or the smallest output's when there is no main one
boot_main_size() {
    local main name dir size="" mp=0 largest o
    local -a outs=()
    mapfile -t outs < <(_console_outputs)
    main="$(_main_output)"
    for o in "${outs[@]}"; do
        name=${o%% *}; dir=${o#* }
        largest="$(_largest_mode "$dir")"
        [[ -n "$largest" ]] || continue
        if [[ -n "$main" && "$name" == "$main" ]]; then size=$largest; break; fi
        if [[ -z "$main" ]] && { (( mp == 0 )) || (( $(_pixels "$largest") < mp )); }; then
            size=$largest; mp=$(_pixels "$largest")
        fi
    done
    echo "$size"
}

# Conectores que la sesión deja apagados (Settings → Display, display.monitors enabled=false). Arrancan con
# video=<conector>:d: ni la consola ni el login los tocan. Una TV en standby conectada así colgaba el driver de NVIDIA
# 3 s por pantalla al cerrar el login (reiniciar desde ahí tardaba ~17 s). Settings → Display la conecta cuando hace falta.
SHELL_CONFIG_JSON="${XDG_CONFIG_HOME:-$HOME/.config}/settings/quickshell/config.json"
boot_off_outputs() {
    jq -r '.display.monitors // [] | .[] | select(.enabled == false and (.name // "") != "") | .name' \
        "$SHELL_CONFIG_JSON" 2>/dev/null || true
}

# The video= parameters this machine needs, one per line
_console_params() {
    local size name dir largest o off
    local -a outs=()
    off="$(boot_off_outputs)"
    while IFS= read -r name; do
        [[ -n "$name" ]] && echo "video=$name:d"
    done <<<"$off"
    for o in $(_console_outputs | tr ' ' '|'); do
        grep -qxF "${o%%|*}" <<<"$off" || outs+=("${o/|/ }")
    done
    (( ${#outs[@]} > 1 )) || return 0
    size="$(boot_main_size)"
    [[ -n "$size" ]] || return 0
    for o in "${outs[@]}"; do
        name=${o%% *}; dir=${o#* }
        largest="$(_largest_mode "$dir")"
        [[ -n "$largest" ]] && (( $(_pixels "$largest") > $(_pixels "$size") )) || continue
        if _modes "$dir" | grep -qxF "$size"; then
            echo "video=$name:$size@60"
        else
            warn "$name does not offer $size — its boot console stays bigger than the main monitor" >&2
        fi
    done
}

# boot_console_cmdline "<kernel parameters>": the same parameters with the boot
# console fix — video= of the connected outputs recomputed, `quiet` dropped.
boot_console_cmdline() {
    local new="$1" name p
    # Fuera los video= de las salidas conectadas (los maneja este comando); los de otras se respetan
    while read -r name _; do
        [[ -n "$name" ]] && new="$(sed -E "s/(^| )video=${name}:[^ ]*//g" <<<"$new")"
    done < <(_console_outputs; boot_off_outputs)
    while IFS= read -r p; do
        [[ -n "$p" ]] && new="$new $p"
    done < <(_console_params)
    sed -E 's/(^| )quiet( |$)/ /g; s/  +/ /g; s/^ //; s/ $//' <<<"$new"
}

# boot_rescue_cmdline "<kernel parameters>": boot to the console, with every
# message visible — the whole point of that entry is seeing what went wrong.
boot_rescue_cmdline() {
    local t out=()
    for t in $1; do
        [[ "$t" == quiet || "$t" == loglevel=* || "$t" == systemd.unit=* ]] || out+=("$t")
    done
    echo "${out[*]} systemd.unit=$RESCUE_UNIT"
}
