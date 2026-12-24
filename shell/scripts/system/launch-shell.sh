#!/usr/bin/env bash
# Launches the shell (qs -p <this shell folder>). Used by autostart.lua, Ctrl+Super+R and `setup` when restarting the bar.
#
# If every connected screen is on the NVIDIA card, only NVIDIA's EGL is loaded: otherwise glvnd also loads Mesa
# (the AMD iGPU), which the shell never uses (~30 MB of RAM). With any screen on another GPU (laptop,
# a monitor on the board output) it starts as usual. Apps the shell opens inherit the variable; with every
# screen on the NVIDIA card they'd use it anyway.
#
#   launch-shell.sh            starts the shell
#   launch-shell.sh --check    only says which EGL it would use
set -uo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
nvidia_egl=/usr/share/glvnd/egl_vendor.d/10_nvidia.json

only_nvidia_outputs() {
    [[ -f $nvidia_egl ]] || return 1
    local conn card driver any=1
    for conn in /sys/class/drm/card*-*; do
        [[ $(cat "$conn/status" 2>/dev/null) == connected ]] || continue
        card=${conn##*/}
        card=${card%%-*}
        driver=$(basename "$(readlink -f "/sys/class/drm/$card/device/driver")")
        [[ $driver == nvidia ]] || return 1
        any=0
    done
    return $any
}

only_nvidia_outputs && export __EGL_VENDOR_LIBRARY_FILENAMES=$nvidia_egl

if [[ ${1-} == --check ]]; then
    echo "${__EGL_VENDOR_LIBRARY_FILENAMES:-all EGL vendors (NVIDIA and Mesa)}"
    exit 0
fi

# Without Quickshell debug messages (NetworkManager D-Bus, Bluetooth, MPRIS): they filled the log and
# `qs log -f` crashed reading it. The shell's console.log (qml) stays; D-Bus property warnings don't.
exec qs -p "$dir" --log-rules '*.debug=false;qml.debug=true;quickshell.dbus.properties.warning=false' "$@"
