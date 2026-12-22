#!/usr/bin/env bash
# El shell es el agente polkit y el servidor de notificaciones de la sesión: cierra los de otros escritorios
# (KDE, GNOME, dunst, mako…) que los tengan tomados; Quickshell retoma solo el nombre de notificaciones.
# Otros shells (quickshell) no se tocan.
# Uso: claim-session.sh <pid del shell> [--dry-run]. Imprime "polkit|notifications <proceso>" por cada uno.
shell_pid="$1"
dry_run=false; [[ "${2:-}" == "--dry-run" ]] && dry_run=true

close() {   # close <polkit|notifications> <pid>
    local pid="$2" exe name
    exe=$(readlink "/proc/$pid/exe" 2>/dev/null); name="${exe##*/}"
    [[ -n "$name" ]] || name=$(cat "/proc/$pid/comm" 2>/dev/null)
    case "$name" in quickshell|qs) return ;; esac
    if [[ "$dry_run" == false ]]; then
        kill "$pid" 2>/dev/null || return
        # Que suelte el agente antes de que el shell se registre de nuevo (un zombi ya no tiene exe)
        for _ in {1..30}; do readlink "/proc/$pid/exe" &>/dev/null || break; sleep 0.1; done
    fi
    echo "$1 $name"
}

# Solo puede haber un agente polkit por sesión y polkit no dice cuál es: se buscan los conocidos
agents=" polkit-kde-authentication-agent-1 hyprpolkitagent polkit-gnome-authentication-agent-1 polkit-mate-authentication-agent-1 lxpolkit lxqt-policykit-agent xfce-polkit soteria "
for proc in /proc/[0-9]*; do
    exe=$(readlink "$proc/exe" 2>/dev/null) || continue
    [[ "$agents" == *" ${exe##*/} "* ]] && close polkit "${proc#/proc/}"
done

owner=$(busctl --user status org.freedesktop.Notifications 2>/dev/null | sed -n 's/^PID=//p')
[[ -n "$owner" && "$owner" != "$shell_pid" ]] && close notifications "$owner"
exit 0
