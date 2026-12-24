#!/usr/bin/env bash
# Installs, as root, what the login screen needs from the shell (the greeter runs as `greeter` and can't
# read $HOME): the greeter's Hyprland config, a read-only copy of the shell, fonts that only live
# in ~/.local/share/fonts and the shared folder owned by the user (filled by sync-greeter.sh without sudo).
# Run by Settings → Lock screen → Login screen (with pkexec) and `setup greeter apply` (with sudo).
#
# Usage: install-greeter.sh USER

set -euo pipefail

user="${1:?usage: install-greeter.sh USER}"
[[ $EUID -eq 0 ]] || { echo "install-greeter.sh: must run as root (pkexec/sudo)" >&2; exit 1; }
home=$(getent passwd "$user" | cut -d: -f6)
group=$(id -gn "$user")
[[ -n "$home" && -d "$home" ]] || { echo "install-greeter.sh: unknown user $user" >&2; exit 1; }

shell_dir=$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)
[[ -f "$shell_dir/greeter.qml" ]] || { echo "install-greeter.sh: no greeter.qml in $shell_dir" >&2; exit 1; }

install -Dm644 "$shell_dir/scripts/greeter/hyprland-greeter-config.lua" /etc/greetd/hyprland-greeter-config.lua

install -d -m755 /usr/share/dotfiles-greeter
rsync -a --delete --exclude=target --exclude=.runtime --exclude=__pycache__ --chown=root:root --chmod=Da+rx,Fa+r \
    "$shell_dir/" /usr/share/dotfiles-greeter/shell/

install -d -m755 /usr/local/share/fonts
for font in "$home/.local/share/fonts/illogical-impulse-google-sans-flex"; do
    [[ -d "$font" ]] || continue
    rsync -a --delete --chown=root:root --chmod=Da+rx,Fa+r "$font/" "/usr/local/share/fonts/$(basename "$font")/"
done
fc-cache -f /usr/local/share/fonts >/dev/null

install -d -m755 -o "$user" -g "$group" /var/lib/greeter/shared
echo "install-greeter.sh: login screen files installed for $user"
