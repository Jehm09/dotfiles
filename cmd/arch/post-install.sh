#!/usr/bin/env bash
# Post-install setup — run after first boot into the new Arch system.
# Handles everything archinstall cannot.
#
# This is the only script you re-run. 'setup install' is the one-off that runs
# archinstall from the live ISO; everything else lives here, and can be run
# whole, a step at a time, or again later.
#
# Steps run in this order, and the order is the point: each assumes the ones
# above it are done. Skipping one means "already handled some other way".
#
#   1   multilib   enable the [multilib] repo (Steam, 32-bit apps)
#   2   aur        install yay / paru / both — steps 3+ install through it
#   3   desktop    deps-hyprland + deps-quickshell + Python venv
#   4   apps       everything in apps.conf (official + AUR)
#   5   boot       Limine: menu entries, UKIs with the Arch logo, Secure Boot (cmd/lib/limine.sh)
#   6   greeter    greetd + sysc-greet (Hyprland)
#   7   hooks      install packages/hooks/enabled/ to /etc/pacman.d/hooks
#   8   dotfiles   symlink ~/.config — dots/common + dots/hyprland
#   9   shell      set fish as the login shell
#   10  hwfix      udev rules from packages/udev + polkit/modules-load + Logitech mouse blacklist + initramfs
#
# Usage:
#   setup post                        Pick steps in a menu
#   setup post --all                  Everything, no prompts
#   setup post --only greeter         One step
#   setup post --skip apps,hwfix      Everything but those
#   setup post --help                 Full flag reference

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

source "$REPO_ROOT/cmd/lib/utils.sh"

prevent_root
# sudo_keepalive is deliberately NOT called here: it would prompt for a password
# before the flags are even parsed, so `--help` could not run without one. It is started further down, once we know work will happen.

# ------------------------------------------------------------------
# Steps
# ------------------------------------------------------------------
# Every step has a name. --only and --skip take those names, the menu shows
# them, and each numbered section below is guarded by its _do_<name> variable.
# Adding a step means adding it here, to STEP_DESC, and to its own section.
STEPS=(multilib aur desktop apps boot greeter hooks dotfiles shell hwfix)

# Descriptions double as the menu labels. The order of STEPS above is the order
# things must happen in, and the numbers make that visible: each step assumes the
# ones above it are done. Skipping one is fine — it just means "I already have
# this handled some other way".
declare -A STEP_DESC=(
    [multilib]="1. base     [multilib] repo — Steam, 32-bit apps"
    [aur]="2. base     paru/yay — every step below installs through it"
    [desktop]="3. desktop  graphical stack — Hyprland/Quickshell"
    [apps]="4. apps     browsers, editors, games — apps.conf"
    [boot]="5. boot     Limine menu, Arch logo, Secure Boot"
    [greeter]="6. login    greetd + sysc-greet"
    [hooks]="7. system   pacman hooks from hooks/enabled/"
    [dotfiles]="8. config   ~/.config — kitty, fish, fastfetch, hypr, quickshell"
    [shell]="9. config   fish as the login shell"
    [hwfix]="10. hardware udev rules, Logitech mouse fix + initramfs"
)

# One label format for both the menu and --help, so they cannot drift.
_step_label() { printf '%-10s %s' "$1" "${STEP_DESC[$1]}"; }

# Which AUR helpers are already installed. Everything from step 3 down installs
# through one, so when there is none the AUR step stops being optional.
_installed_helpers() {
    local h
    for h in paru yay; do command -v "$h" &>/dev/null && echo "$h"; done
    # Sin esto, si falta el último (yay) el && deja la función en 1 y set -e corta el script en silencio
    # (pasaba en un equipo recién instalado, sin ningún helper).
    return 0
}

for _s in "${STEPS[@]}"; do declare "_do_${_s}=true"; done

# Which helper to install, and to use for every package list afterwards.
# yay by default: it builds faster and needs less setup than paru on a bare
# system, which is the situation where this actually gets installed.
_aur_helper="yay"         # yay | paru | both

_flag_noninteractive=false

_set_steps() {   # _set_steps <on|off> <comma-separated names>
    local state="$1" list="${2//,/ }" s
    for s in $list; do
        if [[ " ${STEPS[*]} " != *" $s "* ]]; then
            error "Unknown step: $s"
            error "Valid: ${STEPS[*]}"
            exit 1
        fi
        declare -g "_do_${s}=$state"
    done
}

_only() {  # keep just the named steps
    local s
    for s in "${STEPS[@]}"; do declare -g "_do_${s}=false"; done
    _set_steps true "$1"
    _flag_noninteractive=true
}

# ------------------------------------------------------------------
# Parse flags
# ------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        --all)       _flag_noninteractive=true ;;
        --hyprland)  ;;  # Hyprland es el único escritorio; se acepta por compatibilidad
        # greetd es el único greeter (SDDM se eliminó); se acepta por compatibilidad
        --greeter=greetd) ;;
        --greeter=*) error "Only greetd is supported (SDDM was removed)"; exit 1 ;;
        --aur-helper=*) _aur_helper="${1#*=}"
                     [[ "$_aur_helper" =~ ^(yay|paru|both)$ ]] || {
                         error "--aur-helper must be yay, paru or both"; exit 1; } ;;
        --only)      _only "$2"; shift ;;
        --only=*)    _only "${1#*=}" ;;
        --skip)      _set_steps false "$2"; _flag_noninteractive=true; shift ;;
        --skip=*)    _set_steps false "${1#*=}"; _flag_noninteractive=true ;;

        # Shorthands kept for the combinations used most often.
        --dotfiles)     _only dotfiles ;;
        --pkgs)         _only aur,desktop,apps ;;
        --desktop-only) _only desktop,dotfiles ;;

        -h|--help)
            cat <<EOF
Usage: setup post [options]

Everything except the initial Arch install, which is 'setup install' and only
runs once from the live ISO. Run it whole or a step at a time.

Steps:
$(for s in "${STEPS[@]}"; do printf '    %s\n' "$(_step_label "$s")"; done)

Options:
    --all               Run every step without prompting
    --only a,b,c        Run only these steps
    --skip a,b          Run everything except these
    --aur-helper=yay    Which helper to install and use (default; or paru, both)
    -h, --help          Show this help

Examples:
    setup post                     pick steps in a menu
    setup post --all               everything, no prompts
    setup post --only greeter      just the login screen
    setup post --skip apps,hwfix   everything but those two
    setup post --only dotfiles     just the ~/.config symlinks

To undo the dotfiles:
    setup dotfiles --unlink
EOF
            exit 0
            ;;
        *)
            # Without this a typo like --onyl would be ignored silently.
            error "Unknown option: $1"
            error "See: setup post --help"
            exit 1
            ;;
    esac
    shift
done

# ------------------------------------------------------------------
# Interactive selection
# ------------------------------------------------------------------
# whiptail gives real checkboxes on a bare TTY, which is where this runs after a
# fresh install. has_menu() falls back when it is missing or stdin is a pipe.
_have_helpers="$(_installed_helpers)"

if [[ "$_flag_noninteractive" == false ]] && has_menu; then
    # The AUR step only makes sense as a choice when a helper already exists.
    # With none installed nothing below step 2 can run, so it is forced on and
    # the only question is which one to install.
    if [[ -z "$_have_helpers" ]]; then
        _do_aur=true
        _aur_helper="$(menu_radiolist "AUR helper — required" \
"No AUR helper found. Steps 3 and below install through one, so this cannot be\n\
skipped. Which do you want?" \
            yay  "yay  — faster to build, less setup (recommended)" on \
            paru "paru — nicer output, written in Rust"             off \
            both "both — install the two of them"                   off)" \
            || { info "Cancelled."; exit 0; }
    else
        # One is already there, so installing is opt-in; the existing one is
        # what the package steps will use.
        _do_aur=false
        _aur_helper="$(echo "$_have_helpers" | head -1)"
        info "AUR helper found: $(echo "$_have_helpers" | tr '\n' ' ')— using $_aur_helper"
    fi

    # Steps are listed in the order they must run. Each assumes the ones above
    # are done; unchecking one means "already handled some other way".
    _items=()
    for _s in "${STEPS[@]}"; do
        _v="_do_${_s}"
        _items+=("$_s" "${STEP_DESC[$_s]}" "$([[ ${!_v} == true ]] && echo on || echo off)")
    done
    _chosen="$(menu_checklist "Post-install — hyprland" \
"Space toggles · Tab to the buttons · Enter confirms\n\
Listed in the order they run; each assumes the ones above it." \
        "${_items[@]}")" || { info "Cancelled."; exit 0; }

    for _s in "${STEPS[@]}"; do declare "_do_${_s}=false"; done
    while read -r _s; do [[ -n "$_s" ]] && declare "_do_${_s}=true"; done <<<"$_chosen"

    # Unticking the AUR step with no helper installed would make every package
    # step below fail one by one. Put it back rather than let that happen.
    if [[ -z "$_have_helpers" && "$_do_aur" == false ]]; then
        for _s in desktop apps greeter; do
            _v="_do_${_s}"; [[ ${!_v} == true ]] || continue
            warn "Re-enabling the AUR step: '$_s' installs packages and no helper exists yet."
            _do_aur=true
            break
        done
    fi

elif [[ "$_flag_noninteractive" == false && -t 0 ]]; then
    # whiptail missing: confirm the defaults rather than silently doing everything.
    echo
    info "whiptail not available — running with defaults:"
    for _s in "${STEPS[@]}"; do
        _v="_do_${_s}"
        printf "    [%s] %s\n" "$([[ ${!_v} == true ]] && echo x || echo ' ')" "$(_step_label "$_s")"
    done
    echo
    read -rp "  Continue? [y/N] " _yn
    [[ "$_yn" =~ ^[Yy]$ ]] || { info "Cancelled."; exit 0; }
fi

echo
info "Steps: $(for s in "${STEPS[@]}"; do v="_do_$s"; [[ ${!v} == true ]] && printf '%s ' "$s"; done)"
echo

# Everything below this point can need root, so ask once and keep it alive.
# Una sola vez para toda la instalación (antes la pedía cada paso que perdía la marca de tiempo de sudo).
sudo_unlock_once || exit 1
sudo_keepalive   # para lo que llama /usr/bin/sudo directo, sin pasar por el PATH
trap 'sudo_stop_keepalive; sudo_askpass_cleanup' EXIT INT TERM

# ------------------------------------------------------------------
# 1. Multilib
# ------------------------------------------------------------------
if [[ $_do_multilib == true ]]; then
    step "Multilib repository"
    multilib_enable
fi

# ------------------------------------------------------------------
# 2. AUR helper (yay, paru, or both)
# ------------------------------------------------------------------
# Bootstrapped from source with makepkg, because installing an AUR package is
# the one thing you cannot do with an AUR helper you do not have yet.
if [[ $_do_aur == true ]]; then
    step "AUR helper ($_aur_helper)"

    case "$_aur_helper" in
        both) _want_helpers=(yay paru) ;;
        *)    _want_helpers=("$_aur_helper") ;;
    esac

    for _h in "${_want_helpers[@]}"; do
        if command -v "$_h" &>/dev/null; then
            info "$_h is already installed, skipping"
            continue
        fi
        AUR_TMP=$(mktemp -d)
        trap 'rm -rf "$AUR_TMP"; sudo_stop_keepalive' EXIT INT TERM
        git clone "https://aur.archlinux.org/${_h}.git" "$AUR_TMP"
        (cd "$AUR_TMP" && makepkg -si --noconfirm)
        rm -rf "$AUR_TMP"
        success "$_h installed"
    done
fi

# ------------------------------------------------------------------
# helper: which AUR helper the package steps below should use
# ------------------------------------------------------------------
# Honours the choice made above when it names one, so asking for paru does not
# silently install through yay just because yay sorts first. With 'both', or
# when the step was skipped, fall back to whatever is on the system.
_find_aur_helper() {
    if [[ "$_aur_helper" != "both" ]] && command -v "$_aur_helper" &>/dev/null; then
        echo "$_aur_helper"; return
    fi
    for h in paru yay; do
        command -v "$h" &>/dev/null && { echo "$h"; return; }
    done
}

# ------------------------------------------------------------------
# 3. Desktop packages — Hyprland + Quickshell
# ------------------------------------------------------------------
if [[ $_do_desktop == true ]]; then
    step "Desktop packages (hyprland)"

    _pkg_files=(deps-hyprland.conf deps-quickshell.conf)

    _helper="$(_find_aur_helper)"
    if [[ -z "$_helper" ]]; then
        warn "No AUR helper found — skipping desktop packages (enable step 2 to install one)"
    else
        mapfile -t _pkgs < <(
            for _f in "${_pkg_files[@]}"; do
                parse_packages "$REPO_ROOT/packages/$_f"
            done
        )
        # Equipos que venían del shell de end-4: sus metapaquetes illogical-impulse-* ya no se usan y su
        # quickshell-git choca con el quickshell de extra (--noconfirm responde "N" y falla todo el paso).
        # -R sin -s: solo se van los metapaquetes, lo que instalaron se queda. pacman pide confirmación
        mapfile -t _end4 < <(pacman -Qq 2>/dev/null | grep '^illogical-impulse-' || true)
        if ((${#_end4[@]})); then
            info "Removing end-4 meta packages (${_end4[*]}) — they conflict with quickshell"
            sudo pacman -R "${_end4[@]}" || warn "Could not remove ${_end4[*]} — quickshell will not install"
        fi
        if [[ ${#_pkgs[@]} -gt 0 ]]; then
            info "Installing ${#_pkgs[@]} desktop packages with $_helper..."
            "$_helper" -S --needed --noconfirm "${_pkgs[@]}"
            success "Desktop packages installed"
        else
            warn "No packages found in ${_pkg_files[*]}"
        fi
    fi

    # Lo que archinstall instala y este escritorio no usa. network-manager-applet viene con la red de
    # NetworkManager y su ícono de bandeja duplicaba el Wi-Fi de la barra (la red se maneja desde la barra y
    # Settings → Network). NetworkManager se queda: es el que hace funcionar la red.
    _unwanted=(network-manager-applet)
    mapfile -t _present < <(pacman -Qq "${_unwanted[@]}" 2>/dev/null || true)
    if ((${#_present[@]})); then
        info "Removing ${_present[*]} — not used by this desktop"
        sudo pacman -Rns --noconfirm "${_present[@]}" || warn "Could not remove ${_present[*]} — something depends on it"
    fi
fi

# ------------------------------------------------------------------
# 3b. Python venv — what the plain package lists cannot express.
# ------------------------------------------------------------------
if [[ $_do_desktop == true ]]; then
    step "Python virtualenv for the shell's helper scripts"

    # shell/hypr/config/env.lua exports this path as ILLOGICAL_IMPULSE_VIRTUAL_ENV.
    # Wallpaper colour extraction, thumbnail generation and region detection all
    # shell out to it, and fail quietly when it is missing.
    _venv="$HOME/.local/state/quickshell/.venv"
    if ! command -v uv &>/dev/null; then
        warn "uv not installed — skipping the venv (colour and thumbnail scripts will fail)"
    else
        [[ -d "$_venv" ]] || uv venv "$_venv"
        uv pip install --python "$_venv/bin/python" -r "$REPO_ROOT/packages/requirements.txt"
        success "venv ready at $_venv"
    fi
fi

# ------------------------------------------------------------------
# 4. Apps (official + AUR — full apps.conf)
# ------------------------------------------------------------------
if [[ $_do_apps == true ]]; then
    step "Apps (apps.conf)"

    _helper="$(_find_aur_helper)"
    if [[ -z "$_helper" ]]; then
        warn "No AUR helper found — skipping apps (enable step 2 to install one)"
    else
        mapfile -t _pkgs < <(parse_packages "$REPO_ROOT/packages/apps.conf")
        if [[ ${#_pkgs[@]} -gt 0 ]]; then
            info "Installing ${#_pkgs[@]} packages with $_helper..."
            "$_helper" -S --needed --noconfirm "${_pkgs[@]}"
            success "Apps installed"
        else
            warn "No packages found in apps.conf"
        fi
    fi
fi

# ------------------------------------------------------------------
# 5. Boot menu — Limine
# ------------------------------------------------------------------
# archinstall installs Limine (user_configuration.json); this adds the console
# and Windows entries, UKIs with the Arch logo and the
# Secure Boot enrollment. A machine still on GRUB is not migrated here: that is
# 'setup limine install' on purpose, with GRUB kept as a backup.
if [[ $_do_boot == true ]]; then
    step "Boot menu (Limine)"
    source "$REPO_ROOT/cmd/lib/bootloader.sh"
    if boot_has_limine; then
        bash "$REPO_ROOT/cmd/lib/limine.sh" install --yes
    elif boot_has_grub; then
        info "This machine boots with GRUB — to switch: setup limine install (GRUB stays as a backup)"
    else
        warn "No Limine or GRUB found on $BOOT_ESP — boot menu left as it is"
    fi
fi

# ------------------------------------------------------------------
# 6. Login screen
# ------------------------------------------------------------------
if [[ $_do_greeter == true ]]; then
    step "Login screen (greetd)"

    # All of it lives in cmd/lib/greeter.sh, so the same code serves
    # 'setup greeter apply' later — after a monitor layout change, say. It
    # installs the packages, writes the config, adds the GRUB console entry as
    # a way back in, and switches display-manager.service.
    bash "$REPO_ROOT/cmd/lib/greeter.sh" greetd

    # gnome-keyring PAM integration (auto-unlock on login).
    # Each of these is a separate PAM stack: /etc/pam.d/login covers TTY logins,
    # and greetd has its own.
    for _pam in /etc/pam.d/login /etc/pam.d/greetd; do
        if [[ -f "$_pam" ]] && ! grep -q 'pam_gnome_keyring' "$_pam"; then
            info "Configuring gnome-keyring PAM integration in $_pam..."
            sudo sed -i '/^auth.*pam_unix\.so/a auth       optional     pam_gnome_keyring.so' "$_pam"
            sudo sed -i '/^session.*pam_unix\.so/a session    optional     pam_gnome_keyring.so auto_start' "$_pam"
        fi
    done

    # NVIDIA Wayland environment variables
    if lspci 2>/dev/null | grep -qi nvidia; then
        info "Writing NVIDIA Wayland environment variables..."
        sudo tee /etc/environment > /dev/null <<'ENV'
XDG_SESSION_TYPE=wayland
LIBVA_DRIVER_NAME=nvidia
GBM_BACKEND=nvidia-drm
__GLX_VENDOR_LIBRARY_NAME=nvidia
WLR_NO_HARDWARE_CURSORS=1
QT_QPA_PLATFORM=wayland
QT_WAYLAND_DISABLE_WINDOWDECORATION=1
GDK_BACKEND=wayland,x11
MOZ_ENABLE_WAYLAND=1
NIXOS_OZONE_WL=1
ENV
    fi

    # XDG desktop portals
    sudo systemctl --global enable xdg-desktop-portal || true

    success "Login screen configured"
fi

# ------------------------------------------------------------------
# 7. Pacman hooks
# ------------------------------------------------------------------
if [[ $_do_hooks == true ]]; then
    step "Pacman hooks"
    HOOKS_SRC="$REPO_ROOT/packages/hooks/enabled"
    if [[ -d "$HOOKS_SRC" ]] && compgen -G "$HOOKS_SRC/*.hook" > /dev/null; then
        sudo mkdir -p /etc/pacman.d/hooks
        for hook in "$HOOKS_SRC"/*.hook; do
            # El aviso de grub-install sobra en una máquina sin GRUB (Limine tras 'setup limine finalize')
            [[ "$(basename "$hook")" == grub-* ]] && ! pacman -Q grub &>/dev/null && continue
            sudo install -Dm644 "$hook" "/etc/pacman.d/hooks/$(basename "$hook")"
            info "Installed: $(basename "$hook")"
        done
        success "Hooks installed"
    else
        warn "No active hooks in packages/hooks/enabled/ — move hooks there to enable them"
    fi
fi

# ------------------------------------------------------------------
# 8. Dotfiles
# ------------------------------------------------------------------
if [[ $_do_dotfiles == true ]]; then
    step "Dotfiles"
    # Any real dir/file displaced by a symlink is saved as <name>.backup.TIMESTAMP.
    bash "$REPO_ROOT/cmd/lib/symlink.sh"
    success "Dotfiles linked  (undo: setup dotfiles --unlink)"
fi

# ------------------------------------------------------------------
# 9. Fish as default shell
# ------------------------------------------------------------------
if [[ $_do_shell == true ]]; then
    step "Default shell"
    FISH_BIN="$(command -v fish 2>/dev/null || true)"
    if [[ -z "$FISH_BIN" ]]; then
        warn "fish not found — install it first (it should be in apps.conf)"
    elif [[ "$(getent passwd "$USER" | cut -d: -f7)" == "$FISH_BIN" ]]; then
        info "fish is already the default shell"
    else
        chsh -s "$FISH_BIN"
        success "Default shell set to fish"
    fi
    # asdf: lo configura config.fish (shims de asdf ≥0.16). El viejo `source /opt/asdf-vm/asdf.fish` ya no
    # existe en el paquete y daba un error en cada fish.
fi

# ------------------------------------------------------------------
# 10. Hardware fixes (udev rules, Logitech mouse scroll wheel)
# ------------------------------------------------------------------
if [[ $_do_hwfix == true ]]; then
    step "Hardware fixes (udev rules, Logitech mouse)"

    # Cada regla solo matchea su propio hardware (por vendor/device o nombre), así que se instalan
    # todas: en un equipo sin ese dispositivo no hacen nada.
    _udev_changed=false
    for _rule in "$REPO_ROOT"/packages/udev/*.rules; do
        _rule_dst="/etc/udev/rules.d/$(basename "$_rule")"
        sudo cmp -s "$_rule" "$_rule_dst" 2>/dev/null && continue
        info "Installing udev rule $(basename "$_rule")..."
        sudo install -m 0644 "$_rule" "$_rule_dst"
        _udev_changed=true
    done
    if [[ $_udev_changed == true ]]; then
        sudo udevadm control --reload-rules
        sudo udevadm trigger
        # Las reglas de drivers (70-camera-toggle: uvcvideo/bind) no entran en el trigger de dispositivos
        sudo udevadm trigger --type=subsystems --subsystem-match=drivers
        success "udev rules installed and applied"
    else
        info "udev rules already installed"
    fi

    # Settings → Camera: 70-camera-toggle.rules deja prender/apagar la cámara al grupo video
    if ! id -nG "$USER" | grep -qw video; then
        info "Adding $USER to the video group (Settings → Camera, applies on next login)..."
        sudo usermod -aG video "$USER"
    fi

    # Settings → Lighting: OpenLinkHub sin contraseña (polkit) e i2c-dev para la RAM (OpenRGB)
    # Y el apagado: servicios de usuario colgados se matan a los 10 s (systemd/user.conf.d)
    # Settings → Display: shell-outputs conecta por la sesión las pantallas que arrancan apagadas (la TV)
    _units_changed=false
    for _src in "$REPO_ROOT"/packages/polkit/*.rules "$REPO_ROOT"/packages/modules-load/*.conf \
                "$REPO_ROOT"/packages/systemd/user.conf.d/*.conf "$REPO_ROOT"/packages/systemd/system/*.service \
                "$REPO_ROOT"/packages/systemd/system/*.d/*.conf "$REPO_ROOT"/packages/systemd/sbin/*; do
        _mode=644
        case "$_src" in
            */user.conf.d/*) _dst="/etc/systemd/user.conf.d/$(basename "$_src")" ;;
            */systemd/system/*.d/*) _dst="/etc/systemd/system/$(basename "$(dirname "$_src")")/$(basename "$_src")" ;;
            */systemd/system/*) _dst="/etc/systemd/system/$(basename "$_src")" ;;
            */systemd/sbin/*) _dst="/usr/local/sbin/$(basename "$_src")"; _mode=755 ;;
            *.rules) _dst="/etc/polkit-1/rules.d/$(basename "$_src")" ;;
            *) _dst="/etc/modules-load.d/$(basename "$_src")" ;;
        esac
        sudo cmp -s "$_src" "$_dst" 2>/dev/null && continue
        info "Installing $_dst..."
        sudo install -Dm"$_mode" "$_src" "$_dst"
        [[ "$_dst" == /etc/systemd/system/* ]] && _units_changed=true
        [[ "$_dst" == /etc/systemd/system/bluetooth.service.d/* ]] && _bt_changed=true
    done
    [[ $_units_changed == true ]] && sudo systemctl daemon-reload
    if [[ ${_bt_changed:-false} == true ]]; then
        info "Restarting Bluetooth (headphone buttons as media keys) — Bluetooth devices reconnect in a moment..."
        sudo systemctl try-restart bluetooth.service
    fi
    # mpris-proxy (bluez-utils) mandaba los botones de los audífonos a su propio reproductor (el navegador), no al
    # último que sonó; además colgaba el apagado. Con uinput los botones son teclas multimedia del shell
    if systemctl --user is-enabled -q mpris-proxy.service 2>/dev/null; then
        info "Turning off mpris-proxy (headphone buttons now go to the last player that played)..."
        systemctl --user disable --now mpris-proxy.service
    fi
    lsmod | grep -q '^i2c_dev' || sudo modprobe i2c-dev

    # OpenLinkHub decodifica al arrancar todos los GIF de su carpeta: solo queda el que sube Settings (shell.gif).
    # Los de ejemplo del paquete se borran y pacman no los vuelve a instalar al actualizar (NoExtract)
    _olh_gifs="var/lib/openlinkhub/database/lcd/images/*.gif"
    if ! grep -qF "$_olh_gifs" /etc/pacman.conf; then
        info "Skipping OpenLinkHub's sample GIFs on updates (pacman.conf NoExtract)..."
        sudo sed -i "/^\[options\]/a NoExtract   = $_olh_gifs" /etc/pacman.conf
    fi
    sudo rm -f /var/lib/openlinkhub/database/lcd/images/{concentric,openlinkhub}.gif

    # Pantallas solo en NVIDIA: sin el hook kms la imagen de arranque no lleva nouveau (desactivado) con su firmware
    # ni amdgpu con el suyo: el UKI baja de ~264 a ~115 MB, y el firmware lo lee y verifica entero con Secure Boot
    # (~2 s menos en Limine). Lo recomienda la wiki de Arch con el driver de NVIDIA, que sigue cargando temprano por
    # MODULES. Con la pantalla en la gráfica integrada (portátil) kms se queda: da la resolución desde el arranque.
    _rebuild_initramfs=false
    _only_nvidia_outputs() {
        local conn card any=1
        for conn in /sys/class/drm/card*-*; do
            [[ $(cat "$conn/status" 2>/dev/null) == connected ]] || continue
            card=${conn##*/}; card=${card%%-*}
            [[ $(basename "$(readlink -f "/sys/class/drm/$card/device/driver")") == nvidia ]] || return 1
            any=0
        done
        return $any
    }
    if _only_nvidia_outputs && grep -qE '^HOOKS=\(.*\bkms\b' /etc/mkinitcpio.conf; then
        info "Removing the kms hook from /etc/mkinitcpio.conf (NVIDIA only: keeps nouveau out of the boot image)..."
        sudo cp /etc/mkinitcpio.conf /etc/mkinitcpio.conf.bak
        sudo sed -i -E '/^HOOKS=/ s/ kms\b//' /etc/mkinitcpio.conf
        _rebuild_initramfs=true
    fi

    _modprobe_src="$REPO_ROOT/packages/modprobe/blacklist-hid-logitech-hidpp.conf"
    _modprobe_dst="/etc/modprobe.d/blacklist-hid-logitech-hidpp.conf"

    if [[ ! -f "$_modprobe_src" ]]; then
        warn "Missing $_modprobe_src — skipping Logitech mouse fix"
    elif sudo cmp -s "$_modprobe_src" "$_modprobe_dst" 2>/dev/null; then
        info "Logitech hid_logitech_hidpp blacklist already installed"
    else
        info "Installing hid_logitech_hidpp blacklist to $_modprobe_dst..."
        sudo install -Dm644 "$_modprobe_src" "$_modprobe_dst"
        _rebuild_initramfs=true
        success "Logitech mouse fix installed — reboot for the scroll wheel to work"
    fi
    if [[ $_rebuild_initramfs == true ]]; then
        # Con una actualización en curso que trae kernel, pacman saca el preset un momento y -P falla ("No presets found")
        if [[ -e /var/lib/pacman/db.lck ]]; then
            info "A package update is running — waiting for it to finish before rebuilding the initramfs..."
            while [[ -e /var/lib/pacman/db.lck ]]; do sleep 2; done
        fi
        info "Rebuilding initramfs (mkinitcpio -P)..."
        sudo mkinitcpio -P
    fi
fi

# ------------------------------------------------------------------
# Done
# ------------------------------------------------------------------
echo ""
success "Post-install complete."
echo "  Log out and back in (or reboot) to start the session."

# The login screen's output config is generated from ~/.config/hypr/monitors.lua,
# which does not exist yet on a fresh machine: it is written once the display
# layout is set in the session, and it is in local.ignore so it never ships with
# the repo. Until then the greeter lands on the first enabled output, which can
# be a screen that is switched off.
if [[ $_do_greeter == true && ! -f "$HOME/.config/hypr/monitors.lua" ]]; then
    echo ""
    warn "Multi-monitor machines: set up your displays in the session first,"
    warn "then re-run 'setup greeter apply' so the login screen lands on the right one."
fi
