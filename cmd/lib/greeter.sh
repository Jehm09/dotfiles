#!/usr/bin/env bash
# Login screen: greetd + sysc-greet (Hyprland variant). The greeter runs under
# its own Hyprland (shell/scripts/greeter/hyprland-greeter-config.lua), the same
# compositor as the session.
#
# seatd BREAKS IT. libseat prefers seatd when its socket exists and does not
# fall back to logind when the socket is there but unreadable. /run/seatd.sock
# is root:seat and the greeter runs as `greeter`, which is not in that group, so
# enabling seatd gives "Permission denied" and the greeter dies on EGL. logind
# handles seats on its own; seatd stays off.
#
# Usage:
#   setup greeter greetd    Install, configure and enable greetd + sysc-greet
#   setup greeter apply     Re-apply its config (after a monitor layout change)
#   setup greeter check     Validate the setup without changing anything
#   setup greeter status    Whether it is active, and what would break

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$DOTFILES_DIR/cmd/lib/utils.sh"
source "$DOTFILES_DIR/cmd/lib/bootloader.sh"

GREETD_CONF="/etc/greetd/config.toml"
HYPRLAND_GREETER_CONF="/etc/greetd/hyprland-greeter-config.lua"

# Restrict the greeter to one output. Takes a connector name (GREETER_OUTPUT=DP-5)
# or a monitor description (GREETER_OUTPUT="Samsung Electric Company LC32G5xT
# HNTT800017"); a connector name is converted to the description before being
# saved, because connector names move — a GPU driver update renumbers them, and
# so does swapping the cable to another port.
#
# Empty by default: the greeter then follows the session's monitor order
# (display.order). Set it only to pin the login to specific monitors on this
# machine.
GREETER_OUTPUT="${GREETER_OUTPUT:-}"

# What local.conf had before this run. Lets 'apply' tell "never pinned" (leave
# the machine alone) apart from "explicitly unpinned" (undo what we set), so a
# fresh install never deletes an output config it did not write.
_PREV_OUTPUT="$GREETER_OUTPUT"

_active_dm() {
    basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || echo none)" .service
}

_install_pkgs() {
    local conf="$DOTFILES_DIR/packages/$1" helper
    helper=""
    for h in paru yay; do command -v "$h" &>/dev/null && { helper="$h"; break; }; done
    [[ -n "$helper" ]] || { error "No AUR helper found (paru/yay)"; exit 1; }

    local pkgs=()
    mapfile -t pkgs < <(parse_packages "$conf")
    info "Installing ${#pkgs[@]} packages from $(basename "$conf")..."
    "$helper" -S --needed --noconfirm "${pkgs[@]}"
}

# Refuse to switch display managers without a way back to a console. A greeter
# that fails to start leaves no TTY to fix it from, and the only recourse is
# editing the kernel line from GRUB by hand on every boot.
_require_rescue() {
    boot_rescue_present && return 0
    if boot_has_limine; then
        warn "Limine has no console entry yet — run 'setup limine install' (the 'boot' step of 'setup post')."
        warn "Until then, if the login screen fails to start, press Ctrl+Alt+F2 for a console."
        return 0
    fi
    # Sin GRUB ni Limine (systemd-boot, o GRUB en otra ruta) la entrada no se puede agregar: antes esto cortaba
    # todo `setup post` en un portátil. Queda el aviso; Ctrl+Alt+F2 sigue dando una consola si el greeter falla.
    if ! boot_has_grub; then
        warn "No GRUB or Limine here — cannot add a console entry to the boot menu."
        warn "If the login screen ever fails to start, press Ctrl+Alt+F2 for a console."
        return 0
    fi
    warn "There is no GRUB console entry — if the greeter fails you are locked out."
    info "Adding one now..."
    bash "$DOTFILES_DIR/cmd/lib/grub.sh" rescue
}

# ------------------------------------------------------------------
# Outputs
# ------------------------------------------------------------------

# Put the greeter on one output.
#
# The pin is stored as the monitor's EDID description — connector names move:
# writing "DP-5" into a file once is how the login screen ended up on a TV that
# is normally off, after nvidia-open renumbered DP-4/DP-5 into DP-2/DP-3.
# Hyprland reports the same description, so the greeter config
# (scripts/greeter/hyprland-greeter-config.lua in the shell) matches it directly at every start
# and opens the login on the first one connected. The other outputs stay lit
# with the wallpaper.
GREETD_OUTPUT_FILE=/etc/greetd/greeter-output
# Teclado de la pantalla de login (layout=/variant=). Queda tuyo para que Settings → General → Language lo
# actualice sin sudo, igual que greeter-output.
GREETD_KEYBOARD_FILE=/etc/greetd/greeter-keyboard

# Pantalla de inicio igual al bloqueo (Settings → Lock screen → Login screen). El greeter corre como
# `greeter` y no puede leer $HOME: se le copia el shell (solo lectura) y una carpeta de joe donde
# scripts/greeter/sync-greeter.sh deja greeter.conf, config, colores y fondos, sin sudo.
GREETER_QS_DIR=/usr/share/dotfiles-greeter/shell
GREETER_SHARED_DIR=/var/lib/greeter/shared
GREETER_QS_SOURCE="$DOTFILES_DIR/shell"
GREETER_SYNC="$GREETER_QS_SOURCE/scripts/greeter/sync-greeter.sh"
# Lo privilegiado (copia del shell, fuentes, carpeta compartida, Lua) lo hace un solo script, que Settings también
# corre con pkexec.
GREETER_INSTALL="$GREETER_QS_SOURCE/scripts/greeter/install-greeter.sh"
GREETER_LUA="$GREETER_QS_SOURCE/scripts/greeter/hyprland-greeter-config.lua"

# Left behind by the Cagebreak variant, which needed a wrapper to turn the
# description into a connector name. Removed on apply.
_LEGACY_GREETER_FILES=(
    /usr/local/bin/greeter-start-cagebreak
    /usr/local/bin/greeter-resolve-output
)

_install_greeter_config() {
    sudo install -Dm644 "$GREETER_LUA" "$HYPRLAND_GREETER_CONF"
    sudo rm -f "${_LEGACY_GREETER_FILES[@]}"
}

# EDID descriptions of the connected monitors, from the running Hyprland session.
# Empty outside of one (e.g. from a TTY).
_connected_descriptions() {
    hyprctl -j monitors all 2>/dev/null | jq -r '.[].description' 2>/dev/null
}

# Connector name -> EDID description. Passes anything it cannot look up straight
# through: it is probably already a description.
_output_description() {
    local want="$1" desc
    desc=$(hyprctl -j monitors all 2>/dev/null \
        | jq -r --arg n "$want" '.[] | select(.name == $n) | .description // empty' 2>/dev/null \
        | head -1)
    [[ -n "$desc" ]] && { echo "$desc"; return 0; }
    echo "$want"
}

# A GREETER_OUTPUT spec — one or more entries separated by ';', most wanted
# first — as one description per line.
_output_descriptions() {
    local entry
    while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        _output_description "$entry"
    done < <(printf '%s\n' "$1" | tr ';' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
}

# Takes descriptions, most wanted first. The greeter lands on the first that is
# connected; the rest are the fallback chain.
_greetd_pin_output() {
    local desc connected
    {
        echo "# Monitors the greeter prefers, most wanted first."
        echo "# Managed by 'setup greeter apply'. These are EDID descriptions,"
        echo "# matched against Hyprland's monitor description at every greeter start."
        printf '%s\n' "$@"
    } | sudo tee "$GREETD_OUTPUT_FILE" >/dev/null
    # Root-owned = pinned: sync-greeter-output.sh only writes a file you own.
    sudo chown root:root "$GREETD_OUTPUT_FILE"

    connected="$(_connected_descriptions)"
    for desc in "$@"; do
        if grep -qxF "$desc" <<<"$connected"; then
            success "greeter prefers '$desc'"
        else
            warn "'$desc' is not connected right now — kept, it matches when it is back"
        fi
    done
}

_greetd_unpin_output() {
    sudo rm -f "$GREETD_OUTPUT_FILE"
    success "greetd: not pinned — the greeter lands on the first enabled output"
}

# Default when GREETER_OUTPUT is empty: the greeter uses the same monitor order
# as the session (display.order in quickshell's config.json; first = main).
# The file is handed to you so the Hyprland display scripts can rewrite it
# whenever that order changes, without sudo.
GREETD_ORDER_SYNC="$DOTFILES_DIR/shell/tools/shellctl/target/release/shellctl"

# El teclado de la sesión si se corre dentro de Hyprland; si no (TTY recién instalado), se conserva el que ya
# tenga el archivo, o "us" la primera vez.
_greetd_keyboard() {
    local layout="" variant=""
    if hyprctl version &>/dev/null; then
        layout="$(hyprctl getoption input:kb_layout 2>/dev/null | awk '/^str:/ {print $2; exit}' || true)"
        variant="$(hyprctl getoption input:kb_variant 2>/dev/null | awk '/^str:/ {print $2; exit}' || true)"
        [[ "$variant" == "[[EMPTY]]" ]] && variant=""
    fi
    if [[ -f "$GREETD_KEYBOARD_FILE" ]]; then
        sudo chown "$USER:$(id -gn)" "$GREETD_KEYBOARD_FILE"
    else
        sudo install -m644 -o "$USER" -g "$(id -gn)" /dev/null "$GREETD_KEYBOARD_FILE"
        [[ -n "$layout" ]] || layout=us
    fi
    if [[ -n "$layout" ]]; then
        printf '# Teclado de la pantalla de login. Lo escribe Settings → General → Language.\nlayout=%s\nvariant=%s\n' \
            "$layout" "$variant" >"$GREETD_KEYBOARD_FILE"
    fi
    success "greeter keyboard: $(awk -F= '$1=="layout" {print $2}' "$GREETD_KEYBOARD_FILE")"
}

_greetd_follow_display_order() {
    if [[ ! -x "$GREETD_ORDER_SYNC" ]]; then
        warn "shellctl is not built ($GREETD_ORDER_SYNC; 'setup dotfiles' builds it) — cannot follow display.order"
        _greetd_unpin_output
        return 0
    fi
    sudo install -m644 -o "$USER" -g "$(id -gn)" /dev/null "$GREETD_OUTPUT_FILE"
    "$GREETD_ORDER_SYNC" display sync-greeter
    local main
    main="$(grep -vE '^[[:space:]]*(#|$)' "$GREETD_OUTPUT_FILE" | head -1 || true)"
    if [[ -n "$main" ]]; then
        success "greeter follows display.order — main: '$main'"
    else
        warn "display.order has no enabled monitor"
        _greetd_unpin_output
    fi
}

_greeter_quickshell() {
    step "Quickshell greeter"
    if [[ ! -f "$GREETER_QS_SOURCE/greeter.qml" ]]; then
        warn "No $GREETER_QS_SOURCE/greeter.qml — only sysc-greet is available"
        return 0
    fi
    sudo "$GREETER_INSTALL" "$USER"
    [[ -x "$GREETER_SYNC" ]] && "$GREETER_SYNC"
    success "settings shared in $GREETER_SHARED_DIR ($(awk -F= '$1=="greeter" {print $2}' "$GREETER_SHARED_DIR/greeter.conf" 2>/dev/null || echo sysc))"
}

# Connector names as the kernel reports them: DP-5, HDMI-A-2, eDP-1...
# Same names as in Hyprland's monitors.lua.
_connected_outputs() {
    local card status name
    for status in /sys/class/drm/card*-*/status; do
        [[ -r "$status" ]] || continue
        [[ "$(cat "$status")" == connected ]] || continue
        card="${status%/status}"
        name="${card##*/}"
        echo "${name#card*-}"
    done
}

# ------------------------------------------------------------------
# greetd + sysc-greet (Hyprland)
# ------------------------------------------------------------------
# Unlock the login keyring with the login password.
#
# Appends after the LAST auth/session line rather than after pam_unix: greetd's
# stack has no pam_unix of its own, it does `include system-local-login`, so
# anchoring on pam_unix silently does nothing. Without this you get a password
# prompt from gnome-keyring on every login.
_pam_keyring() {
    local f="$1"
    [[ -f "$f" ]] || return 0
    grep -q pam_gnome_keyring "$f" && return 0

    sudo awk '
        { lines[NR] = $0 }
        /^auth/    { last_auth = NR }
        /^session/ { last_session = NR }
        END {
            for (i = 1; i <= NR; i++) {
                print lines[i]
                if (i == last_auth)    print "auth       optional     pam_gnome_keyring.so"
                if (i == last_session) print "session    optional     pam_gnome_keyring.so auto_start"
            }
        }
    ' "$f" | sudo tee "$f.tmp" >/dev/null
    sudo mv "$f.tmp" "$f"
    success "gnome-keyring unlock added to $f"
}

_greetd_configure() {
    step "greetd configuration"
    sudo mkdir -p "$(dirname "$GREETD_CONF")"

    _install_greeter_config

    # Output selection. Stored as descriptions; the greeter config matches them
    # at each start. GREETER_OUTPUT pins it; empty means follow display.order.
    if [[ -n "$GREETER_OUTPUT" ]]; then
        # Accepts several monitors separated by ';', most wanted first, each a
        # connector name or a description. Names are converted to descriptions.
        local -a descs=()
        mapfile -t descs < <(_output_descriptions "$GREETER_OUTPUT")
        _greetd_pin_output "${descs[@]}"
        local_conf_set GREETER_OUTPUT "$(printf '%s;' "${descs[@]}" | sed 's/;$//')"
    else
        [[ -n "${_PREV_OUTPUT:-}" ]] && local_conf_set GREETER_OUTPUT ""
        _greetd_follow_display_order
    fi
    _greetd_keyboard
    _greeter_quickshell

    # Texto del arranque/apagado a la resolución del monitor principal (una TV 4K lo dejaba con zoom y cortado)
    step "Boot console"
    # Los dos mientras GRUB queda de respaldo de Limine; cada uno no hace nada si su gestor no está
    bash "$DOTFILES_DIR/cmd/lib/grub.sh" console --yes \
        || warn "Could not set the boot console resolution — run 'setup grub console'"
    bash "$DOTFILES_DIR/cmd/lib/limine.sh" console --yes \
        || warn "Could not set the boot console resolution — run 'setup limine console'"

    # Matches what the sysc-greet-hyprland package writes on install
    # (https://github.com/Nomadcxx/sysc-greet). start-hyprland is Hyprland's
    # own launcher: it restarts the compositor in safe mode if it crashes.
    #
    # No [initial_session]: that is greetd's autologin slot and runs WITHOUT
    # GREETD_SOCK, so a greeter there cannot log anyone in. It used to start one
    # throwaway greeter per boot that exited at once — and crashed Hyprland on
    # the way out (aquamarine#383) — before the real default_session took over.
    sudo tee "$GREETD_CONF" >/dev/null <<TOML
# Managed by 'setup greeter apply'.
[terminal]
vt = 1

[default_session]
command = "start-hyprland -- --config $HYPRLAND_GREETER_CONF"
user = "greeter"
TOML
    success "Wrote $GREETD_CONF"

    step "Keyring"
    _pam_keyring /etc/pam.d/greetd

    # seatd is deliberately not touched. The upstream installer does not use it
    # and logind handles seats on its own. Enabling it breaks the greeter:
    # /run/seatd.sock is root:seat, greetd's greeter runs as `greeter` which is
    # not in that group, and libseat does not fall back to logind when the socket
    # exists but is unreadable — it fails with "Permission denied" and the
    # compositor dies on EGL.
}

# sysc-greet variants conflict with each other, and --noconfirm answers "no" to
# pacman's "remove the conflicting package?", so the install would just fail.
# Removing one also disables greetd (its pre_remove); cmd_greetd re-enables it.
# Matches installed names exactly: every variant provides "sysc-greet", so
# `pacman -Q sysc-greet` would also hit -cagebreak and then fail to remove it.
_remove_other_greeter_variants() {
    local -a others=()
    mapfile -t others < <(pacman -Qq | grep -xE 'sysc-greet(-(cagebreak|sway|mango))?')
    [[ ${#others[@]} -gt 0 ]] || return 0
    info "Removing ${others[*]} — conflicts with sysc-greet-hyprland"
    sudo pacman -R --noconfirm "${others[@]}"
}

cmd_greetd() {
    prevent_root
    _remove_other_greeter_variants
    _install_pkgs deps-greeter-greetd.conf
    _greetd_configure
    _require_rescue

    step "Enabling greetd"
    # display-manager.service is a single symlink: whatever archinstall enabled goes.
    local dm
    dm="$(_active_dm)"
    [[ "$dm" == greetd || "$dm" == none ]] || sudo systemctl disable "$dm"
    sudo systemctl enable greetd
    success "greetd enabled."
}

# ------------------------------------------------------------------
# Shared
# ------------------------------------------------------------------
cmd_apply() {
    prevent_root
    [[ "$(_active_dm)" == greetd ]] \
        || { error "greetd is not the enabled display manager. Run 'setup greeter greetd'."; exit 1; }
    _greetd_configure
}

cmd_status() {
    local dm
    dm="$(_active_dm)"
    echo
    echo -e "  ${_CLR_BOLD}Active${_CLR_RST}   $dm"
    echo

    if ! boot_rescue_present; then
        warn "No console entry in the boot menu — a broken greeter would lock you out."
        boot_has_limine && warn "Run 'setup limine install'." || warn "Run 'setup grub rescue'."
    else
        success "Boot menu has a console entry"
    fi

    case "$dm" in
    greetd)
        [[ -f "$GREETD_CONF" ]] && {
            success "greetd session:"
            grep -E '^command' "$GREETD_CONF" | sed 's/^/      /'
        }
        systemctl is-enabled seatd &>/dev/null \
            && error "seatd is enabled — the greeter cannot read its socket and will fail on EGL. Disable it." \
            || success "seatd disabled (logind handles seats)"
        ;;
    *)
        warn "greetd is not enabled. Run 'setup greeter greetd'."
        ;;
    esac
    echo
}

# Pre-flight: everything that has ever broken this greeter, checked without
# changing a thing.
cmd_check() {
    local fail=0
    echo

    step "greetd config"
    local cmd bin
    cmd="$(grep -m1 '^command' "$GREETD_CONF" 2>/dev/null | cut -d'"' -f2 || true)"
    bin="${cmd%% *}"
    if [[ -z "$cmd" ]]; then
        error "No command in $GREETD_CONF"; fail=1
    elif command -v "$bin" &>/dev/null || [[ -x "$bin" ]]; then
        success "command: $cmd"
    else
        error "command names '$bin', which does not exist"; fail=1
    fi

    step "Binaries the greeter session runs"
    local b
    for b in start-hyprland Hyprland kitty gslapper /usr/local/bin/sysc-greet; do
        if command -v "$b" &>/dev/null || [[ -x "$b" ]]; then
            success "$(basename "$b")"
        else
            error "$(basename "$b") missing"; fail=1
        fi
    done

    step "Hyprland greeter config parses"
    if [[ ! -f "$HYPRLAND_GREETER_CONF" ]]; then
        error "$HYPRLAND_GREETER_CONF missing — run 'setup greeter apply'"; fail=1
    elif Hyprland --verify-config -c "$HYPRLAND_GREETER_CONF" 2>&1 | grep -qx 'config ok'; then
        success "$HYPRLAND_GREETER_CONF accepted"
    else
        error "Hyprland rejects $HYPRLAND_GREETER_CONF:"
        Hyprland --verify-config -c "$HYPRLAND_GREETER_CONF" 2>&1 \
            | sed -n '/Config parsing result/,$p' | tail -n +2 | sed 's/^/      /'
        fail=1
    fi

    step "Seat access"
    # The greeter runs as `greeter`. libseat prefers seatd when its socket exists
    # and will NOT fall back to logind if it cannot read it.
    if systemctl is-enabled seatd &>/dev/null; then
        if id -nG greeter 2>/dev/null | grep -qw seat; then
            success "seatd enabled and greeter is in the seat group"
        else
            error "seatd is enabled but greeter is not in the seat group"
            error "  the greeter will fail: Permission denied on /run/seatd.sock"
            error "  fix: sudo systemctl disable --now seatd"
            fail=1
        fi
    else
        success "seatd disabled (logind handles seats)"
    fi

    step "Outputs"
    local f connected pinned
    echo "      connected: $(_connected_outputs | tr '\n' ' ')"

    connected="$(_connected_descriptions)"
    if [[ -O "$GREETD_OUTPUT_FILE" ]]; then
        info "follows display.order (synced by the Hyprland display scripts)"
    elif [[ -r "$GREETD_OUTPUT_FILE" ]]; then
        info "pinned by GREETER_OUTPUT — drop it from local.conf and 'setup greeter apply' to follow display.order"
    fi
    if [[ ! -r "$GREETD_OUTPUT_FILE" ]]; then
        info "not pinned — the greeter lands on the first enabled output"
        info "Pin it with: GREETER_OUTPUT=DP-3 setup greeter apply"
    elif [[ -z "$connected" ]]; then
        info "not inside Hyprland — cannot tell which pinned monitor is connected"
    else
        local any=0
        while IFS= read -r pinned; do
            [[ -n "$pinned" ]] || continue
            if grep -qxF "$pinned" <<<"$connected"; then
                [[ $any -eq 0 ]] \
                    && success "greeter lands on '$pinned'" \
                    || info "fallback: '$pinned'"
                any=1
            else
                warn "not connected: '$pinned'"
            fi
        done < <(grep -vE '^[[:space:]]*(#|$)' "$GREETD_OUTPUT_FILE")
        [[ $any -eq 1 ]] || \
            warn "nothing in $GREETD_OUTPUT_FILE is connected — the greeter falls back to the first output"
    fi

    step "Quickshell greeter"
    if [[ ! -f "$GREETER_QS_DIR/greeter.qml" ]]; then
        info "not installed — 'setup greeter apply' copies it (sysc-greet is used meanwhile)"
    elif ! diff -rq --exclude=target --exclude=.runtime --exclude=__pycache__ "$(readlink -f "$GREETER_QS_SOURCE")" "$GREETER_QS_DIR" &>/dev/null; then
        warn "the copy in $GREETER_QS_DIR is older than the shell — run 'setup greeter apply'"
    else
        success "copy in $GREETER_QS_DIR up to date"
    fi
    if [[ -O "$GREETER_SHARED_DIR" ]]; then
        success "shared settings: $(grep -vE '^#' "$GREETER_SHARED_DIR/greeter.conf" 2>/dev/null | tr '\n' ' ')"
    else
        warn "$GREETER_SHARED_DIR is missing or not yours — 'setup greeter apply' creates it"
    fi

    for f in "${_LEGACY_GREETER_FILES[@]}"; do
        [[ -e "$f" ]] && warn "$f is left over from the Cagebreak variant — 'setup greeter apply' removes it"
    done

    step "Keyring"
    grep -q pam_gnome_keyring /etc/pam.d/greetd 2>/dev/null \
        && success "pam_gnome_keyring present in /etc/pam.d/greetd" \
        || warn "no pam_gnome_keyring — you will be asked for the keyring password"

    step "Way back in"
    boot_rescue_present \
        && success "Boot menu has a console entry" \
        || { error "no console entry in the boot menu — run 'setup limine install' or 'setup grub rescue' first"; fail=1; }

    echo
    if [[ $fail -eq 0 ]]; then
        success "All checks passed."
    else
        error "Fix the errors above before switching."
        return 1
    fi
}

_usage() {
    cat <<EOF

Usage: setup greeter <subcommand>

    greetd    Install, configure and enable greetd + sysc-greet (Hyprland)
    apply     Re-apply its config (run after changing the monitor layout)
    check     Validate the setup without changing anything
    status    Whether it is active, and what would break

'greetd' adds a GRUB console entry first, so a greeter that fails to start
cannot lock you out.

EOF
}

case "${1:-}" in
    greetd) shift; cmd_greetd "$@" ;;
    apply)  shift; cmd_apply  "$@" ;;
    check)  shift; cmd_check  "$@" ;;
    status) shift; cmd_status "$@" ;;
    -h|--help|help|"") _usage ;;
    *) error "Unknown subcommand: $1"; _usage; exit 1 ;;
esac
