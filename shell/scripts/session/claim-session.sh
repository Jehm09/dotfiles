#!/usr/bin/env bash
# The shell is the session's polkit agent and notification server: closes other desktops' ones
# (KDE, GNOME, dunst, mako…) that hold them; Quickshell takes back only the notifications name.
# Other shells (quickshell) are left alone.
# Usage: claim-session.sh <shell pid> [--dry-run]. Prints "polkit|notifications <process>" for each one.
shell_pid="$1"
dry_run=false; [[ "${2:-}" == "--dry-run" ]] && dry_run=true

close() {   # close <polkit|notifications> <pid>
    local pid="$2" exe name
    exe=$(readlink "/proc/$pid/exe" 2>/dev/null); name="${exe##*/}"
    [[ -n "$name" ]] || name=$(cat "/proc/$pid/comm" 2>/dev/null)
    case "$name" in quickshell|qs) return ;; esac
    if [[ "$dry_run" == false ]]; then
        kill "$pid" 2>/dev/null || return
        # Let it drop the agent before the shell registers again (a zombie has no exe anymore)
        for _ in {1..30}; do readlink "/proc/$pid/exe" &>/dev/null || break; sleep 0.1; done
    fi
    echo "$1 $name"
}

# Only one polkit agent per session and polkit doesn't say which: look for the known ones
agents=" polkit-kde-authentication-agent-1 hyprpolkitagent polkit-gnome-authentication-agent-1 polkit-mate-authentication-agent-1 lxpolkit lxqt-policykit-agent xfce-polkit soteria "
for proc in /proc/[0-9]*; do
    exe=$(readlink "$proc/exe" 2>/dev/null) || continue
    [[ "$agents" == *" ${exe##*/} "* ]] && close polkit "${proc#/proc/}"
done

owner=$(busctl --user status org.freedesktop.Notifications 2>/dev/null | sed -n 's/^PID=//p')
[[ -n "$owner" && "$owner" != "$shell_pid" ]] && close notifications "$owner"
exit 0
