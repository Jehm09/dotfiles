#!/usr/bin/env bash
# Lanza el shell (qs -p <esta carpeta del shell>). Lo usan autostart.lua, Ctrl+Super+R y `setup` al reiniciar la barra.
#
# Si todas las pantallas conectadas están en la NVIDIA, solo carga el EGL de NVIDIA: si no, glvnd carga también Mesa
# (la gráfica integrada AMD), que el shell nunca usa (~30 MB de RAM). Con alguna pantalla en otra gráfica (portátil,
# un monitor en la salida de la placa) arranca como siempre. Las apps que abre el shell heredan la variable; con todas
# las pantallas en la NVIDIA usarían esa igual.
#
#   launch-shell.sh            arranca el shell
#   launch-shell.sh --check    solo dice qué EGL usaría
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

# Sin los mensajes de depuración de Quickshell (D-Bus de NetworkManager, Bluetooth, MPRIS): llenaban el log y
# `qs log -f` se caía al leerlo. Los console.log del shell (qml) se quedan; tampoco los avisos de propiedades D-Bus.
exec qs -p "$dir" --log-rules '*.debug=false;qml.debug=true;quickshell.dbus.properties.warning=false' "$@"
