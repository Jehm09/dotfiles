#!/usr/bin/env bash
# Limine: the boot menu, plain like systemd-boot (Joe, 2026-12-23): black, the
# entries centered in grey, no title, no help line (S still opens the firmware).
#
# Entries: Arch (one per kernel), Arch console (TTY) for when the greeter or
# compositor is broken, and Windows chainloaded from its own ESP on another disk
# (found through its firmware boot entry, by partition GUID).
#
# How it boots: each kernel is a UKI (/boot/EFI/Linux/arch-<kernel>.efi, built
# by mkinitcpio with the Arch logo as splash, like the laptop). The UKI carries
# NO command line: Limine passes it from limine.conf. That is what lets the
# console entry boot the same UKI with other parameters under Secure Boot
# (systemd-stub ignores a passed command line only when the UKI embeds one), and
# limine.conf is protected anyway: its BLAKE2B is enrolled in the signed Limine
# binary, and a config that does not match stops the boot.
#
# The command line lives in /etc/kernel/cmdline. limine.conf is generated: never
# edit it by hand, change this script or /etc/kernel/cmdline and run
# 'setup limine apply' (it re-enrolls and re-signs).
#
# Migrating from GRUB: 'install' leaves GRUB installed and in the firmware boot
# order, behind Limine, and keeps building the initramfs GRUB boots. If Limine
# fails, press F8 at the ASUS logo and pick GRUB. Once Limine has booted fine,
# 'finalize' removes GRUB.
#
# Usage: setup limine install | apply | console | status | finalize  (--help)

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$DOTFILES_DIR/cmd/lib/utils.sh"
source "$DOTFILES_DIR/cmd/lib/secureboot.sh"
source "$DOTFILES_DIR/cmd/lib/bootloader.sh"

ASSETS="$SCRIPT_DIR/limine"
KERNEL_CMDLINE=/etc/kernel/cmdline
PRESET_DIR=/etc/mkinitcpio.d
UKI_DIR="$BOOT_ESP/EFI/Linux"
SPLASH=/usr/share/systemd/bootctl/splash-arch.bmp
REFRESH=/usr/local/sbin/limine-refresh
HOOK=/etc/pacman.d/hooks/99-limine.hook
NVRAM_LABEL="Limine"
LOADER='\EFI\limine\BOOTX64.EFI'
# Wallpaper of the first theme (no longer used): removed from the ESP when the config is rewritten
OLD_WALLPAPER="$LIMINE_DIR/wallpaper.jpg"
# Menu timeout: whatever the config already has (Settings → Startup changes it), 5 s the first time
TIMEOUT="$(sed -n 's/^timeout: *\([0-9]\+\)$/\1/p' "$LIMINE_CONF" 2>/dev/null | head -1)"
TIMEOUT="${TIMEOUT:-5}"

# ------------------------------------------------------------------
# What goes in limine.conf
# ------------------------------------------------------------------
# Kernels with a mkinitcpio preset (linux-zen, linux...)
_kernels() {
    local p
    for p in "$PRESET_DIR"/*.preset; do
        [[ -f "$p" ]] && basename "$p" .preset
    done
    return 0
}

# Kernel parameters: /etc/kernel/cmdline, or the running ones on the first run
_cmdline() {
    if [[ -f "$KERNEL_CMDLINE" ]]; then
        grep -v '^[[:space:]]*#' "$KERNEL_CMDLINE" | tr -s '\n' ' ' | sed -E 's/^ +//; s/ +$//'
    else
        local t out=()
        for t in $(cat /proc/cmdline); do
            [[ "$t" == BOOT_IMAGE=* || "$t" == initrd=* ]] || out+=("$t")
        done
        echo "${out[*]}"
    fi
}

# Windows' loader as a Limine path, read from its firmware boot entry:
#   HD(1,GPT,<partition guid>,...)/\EFI\MICROSOFT\BOOT\BOOTMGFW.EFI
_windows_path() {
    local line guid file esp_guid
    line="$(efibootmgr 2>/dev/null | grep -i 'Windows Boot Manager' | grep -io 'HD([^)]*)/[^ ]*BOOTMGFW\.EFI' | head -1)" || true
    [[ -n "$line" ]] || return 0
    guid="$(cut -d, -f3 <<<"$line")"
    file="$(sed -E 's|^HD\([^)]*\)||; s|\\|/|g; s|^/*|/|' <<<"$line")"
    esp_guid="$(lsblk -no PARTUUID "$(findmnt -no SOURCE "$BOOT_ESP")" 2>/dev/null)"
    if [[ "${guid,,}" == "${esp_guid,,}" ]]; then
        echo "boot():$file"
    else
        echo "guid($guid):$file"
    fi
}

# limine.conf on stdout; the kernel parameters default to /etc/kernel/cmdline.
# Limine's own colors (grey on black); an empty branding hides the title.
_render_conf() {
    local cmdline="${1:-}" size win k first=true
    [[ -n "$cmdline" ]] || cmdline="$(_cmdline)"
    size="$(boot_main_size)"
    win="$(_windows_path)"
    cat <<EOF
# Written by 'setup limine' (cmd/lib/limine.sh). Do not edit by hand: under
# Secure Boot Limine checks this file against the hash enrolled in its binary,
# and a hand edit stops the boot. Change the script or /etc/kernel/cmdline,
# then run 'setup limine apply'.
timeout: $TIMEOUT
EOF
    [[ -n "$size" ]] && echo "interface_resolution: $size"
    # Only the BIOS reminder on top (Limine's help would show Edit/Blank Entry, disabled with Secure Boot)
    cat <<EOF
interface_branding: Press S for firmware setup (BIOS)
interface_branding_colour: 808080
interface_help_hidden: yes
EOF
    for k in $(_kernels); do
        printf '\n/Arch Linux (%s)\n    protocol: efi\n    path: boot():/EFI/Linux/arch-%s.efi\n    cmdline: %s\n' \
            "$k" "$k" "$cmdline"
        if $first; then
            printf '\n/%s\n    protocol: efi\n    path: boot():/EFI/Linux/arch-%s.efi\n    cmdline: %s\n' \
                "$RESCUE_TITLE" "$k" "$(boot_rescue_cmdline "$cmdline")"
            first=false
        fi
    done
    [[ -n "$win" ]] && printf '\n/Windows\n    protocol: efi\n    path: %s\n' "$win"
    return 0
}

# EFI/BOOT is Limine's too: archinstall put it there, or there is no GRUB to keep
_fallback_is_limine() {
    [[ -f "$BOOT_FALLBACK_DIR/limine.conf" || ! -f "$BOOT_FALLBACK_DIR/BOOTX64.EFI" || ! -d "$BOOT_ESP/EFI/GRUB" ]]
}

# Write limine.conf (and the fallback copy), then enroll + sign
_write_conf() {
    local tmp="$1"
    sudo rm -f "$OLD_WALLPAPER"
    sudo install -Dm0644 "$tmp" "$LIMINE_CONF"
    _fallback_is_limine && sudo install -Dm0644 "$tmp" "$BOOT_FALLBACK_DIR/limine.conf"
    sudo install -Dm0755 "$ASSETS/limine-refresh" "$REFRESH"
    sudo "$REFRESH"
}

_confirm() {   # _confirm <question> <yes flag>
    $2 && return 0
    local answer=""
    read -r -p "$1 [y/N] " answer
    [[ "$answer" =~ ^[yY]$ ]]
}

_parse_flags() {   # sets yes / dry
    yes=false dry=false
    local a
    for a in "$@"; do
        case "$a" in
            --yes) yes=true ;;
            --dry-run) dry=true ;;
            *) error "Unknown option: $a"; exit 1 ;;
        esac
    done
}

# ------------------------------------------------------------------
# mkinitcpio: one UKI per kernel, Arch logo, no embedded command line
# ------------------------------------------------------------------
# _preset_render <preset file> <kernel> <keep initramfs: true|false>
_preset_render() {
    python3 -B - "$1" "$2" "$3" "$UKI_DIR" "$SPLASH" <<'PY'
import re, sys
path, kernel, keep_image, uki_dir, splash = sys.argv[1:]
lines = open(path).read().splitlines()
want = {
    "default_uki": f'default_uki="{uki_dir}/arch-{kernel}.efi"',
    "default_options": f'default_options="--splash {splash} --no-cmdline"',
}
out, seen = [], set()
for line in lines:
    m = re.match(r'^#?\s*(default_uki|default_options|default_image)=', line)
    if m and m.group(1) in want:
        if m.group(1) not in seen:
            out.append(want[m.group(1)])
            seen.add(m.group(1))
        continue
    if m and m.group(1) == "default_image":
        value = line.lstrip("#").strip()
        # GRUB boots this initramfs: keep generating it until 'finalize'
        out.append(value if keep_image == "true" else "#" + value)
        continue
    out.append(line)
out += [want[k] for k in want if k not in seen]
print("\n".join(out))
PY
}

_presets_changed() {   # _presets_changed <keep image>: kernels whose preset would change
    local k
    for k in $(_kernels); do
        [[ "$(_preset_render "$PRESET_DIR/$k.preset" "$k" "$1")" == "$(cat "$PRESET_DIR/$k.preset")" ]] || echo "$k"
    done
}

_write_presets() {   # _write_presets <keep image>
    local k tmp
    for k in $(_presets_changed "$1"); do
        tmp="$(mktemp)"
        _preset_render "$PRESET_DIR/$k.preset" "$k" "$1" >"$tmp"
        [[ -f "$PRESET_DIR/$k.preset.bak" ]] || sudo cp "$PRESET_DIR/$k.preset" "$PRESET_DIR/$k.preset.bak"
        sudo install -m0644 "$tmp" "$PRESET_DIR/$k.preset"
        rm -f "$tmp"
        success "$PRESET_DIR/$k.preset (backup: $k.preset.bak)"
    done
}

# ------------------------------------------------------------------
# Firmware boot entry
# ------------------------------------------------------------------
_nvram_entry() {   # Boot number of the Limine entry, or empty
    efibootmgr 2>/dev/null | grep -i 'EFI\\limine\\BOOTX64\.EFI' \
        | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\).*/\1/p' | head -1 || true
}

_nvram_first() {   # put the Limine entry first, keep the rest in order
    local n order
    n="$(_nvram_entry)"
    [[ -n "$n" ]] || return 0
    order="$(efibootmgr | sed -n 's/^BootOrder: //p')"
    [[ "${order%%,*}" == "$n" ]] && return 0
    order="$(tr ',' '\n' <<<"$order" | grep -vx "$n" | paste -sd,)"
    sudo efibootmgr -o "$n${order:+,$order}" >/dev/null
}

_nvram_create() {
    [[ -n "$(_nvram_entry)" ]] && { _nvram_first; return 0; }
    local src disk part
    src="$(findmnt -no SOURCE "$BOOT_ESP")"
    disk="/dev/$(lsblk -no PKNAME "$src")"
    part="$(cat "/sys/class/block/${src##*/}/partition")"
    # --create puts it first in the boot order; the others (GRUB, Windows) stay behind
    sudo efibootmgr --create --disk "$disk" --part "$part" --label "$NVRAM_LABEL" --loader "$LOADER" >/dev/null
    _nvram_first
}

# ------------------------------------------------------------------
# Commands
# ------------------------------------------------------------------
_require_uefi() {
    [[ -d /sys/firmware/efi ]] || { error "This machine boots in BIOS mode — only UEFI is handled here."; exit 1; }
    [[ "$(findmnt -no FSTYPE "$BOOT_ESP" 2>/dev/null)" == vfat ]] \
        || { error "$BOOT_ESP is not the EFI partition (vfat) — this setup expects the ESP mounted on $BOOT_ESP."; exit 1; }
    [[ -n "$(_kernels)" ]] || { error "No mkinitcpio presets in $PRESET_DIR."; exit 1; }
}

_require_limine() {
    [[ -f "$LIMINE_CONF" ]] && return 0
    info "Limine is not set up here — run 'setup limine install' first."
    return 1
}

cmd_install() {
    prevent_root
    local yes dry
    _parse_flags "$@"
    _require_uefi

    local keep_image=false cmdline k need=0 free conf
    boot_has_grub && keep_image=true
    cmdline="$(boot_console_cmdline "$(_cmdline)")"
    conf="$(mktemp)"
    _render_conf "$cmdline" >"$conf"

    info "This will:"
    echo "      1. install limine + efibootmgr (pacman)"
    echo "      2. kernel parameters → $KERNEL_CMDLINE:"
    echo "           $cmdline"
    echo "      3. mkinitcpio presets: a UKI per kernel in $UKI_DIR, Arch logo, no embedded parameters"
    $keep_image && echo "         (still building the initramfs GRUB boots, until 'setup limine finalize')"
    echo "      4. mkinitcpio -P (sbctl signs the UKIs)"
    echo "      5. $LIMINE_DIR: limine.conf, BOOTX64.EFI — config enrolled, signed"
    _fallback_is_limine && echo "         and the same in $BOOT_FALLBACK_DIR (the firmware's fallback)"
    echo "      6. pacman hook $HOOK: re-enroll and sign on every limine upgrade"
    echo "      7. firmware boot entry \"$NVRAM_LABEL\", first in the boot order"
    boot_has_grub && echo "         GRUB stays installed and in the boot order: F8 at the ASUS logo → GRUB"
    echo
    info "limine.conf:"
    sed 's/^/      /' "$conf"
    echo
    [[ -n "$(_windows_path)" ]] || warn "No 'Windows Boot Manager' firmware entry — no Windows entry in the menu."

    # Each UKI takes ~kernel + initramfs on the ESP
    for k in $(_kernels); do
        need=$((need + $(stat -c %s "$BOOT_ESP/vmlinuz-$k" 2>/dev/null || echo 0) \
            + $(stat -c %s "$BOOT_ESP/initramfs-$k.img" 2>/dev/null || echo 0) \
            - $(stat -c %s "$UKI_DIR/arch-$k.efi" 2>/dev/null || echo 0)))
    done
    free=$(( $(df -B1 --output=avail "$BOOT_ESP" | tail -1) ))
    if (( need + 20 * 1024 * 1024 > free )); then
        error "Not enough space on $BOOT_ESP: the UKIs need ~$((need / 1048576)) MB, $((free / 1048576)) MB free."
        rm -f "$conf"; exit 1
    fi

    if $dry; then info "[dry-run] Nothing changed."; rm -f "$conf"; return 0; fi
    _confirm "Set up Limine?" "$yes" || { info "Cancelled — nothing changed."; rm -f "$conf"; return 0; }

    step "Packages"
    sudo pacman -S --needed --noconfirm limine efibootmgr

    step "Kernel parameters"
    printf '%s\n' "$cmdline" | sudo install -Dm0644 /dev/stdin "$KERNEL_CMDLINE"
    success "$KERNEL_CMDLINE"

    step "UKIs"
    sudo mkdir -p "$UKI_DIR"
    _write_presets "$keep_image"
    sudo mkinitcpio -P
    if command -v sbctl &>/dev/null && sbctl status --json 2>/dev/null | jq -e .installed &>/dev/null; then
        for k in $(_kernels); do
            [[ -f "$UKI_DIR/arch-$k.efi" ]] && sudo sbctl sign -s "$UKI_DIR/arch-$k.efi" >/dev/null
        done
    fi
    for k in $(_kernels); do
        [[ -f "$UKI_DIR/arch-$k.efi" ]] || { error "mkinitcpio did not build $UKI_DIR/arch-$k.efi"; rm -f "$conf"; exit 1; }
    done

    step "Limine"
    _render_conf >"$conf"
    _write_conf "$conf"
    rm -f "$conf"
    sudo install -Dm0644 "$ASSETS/99-limine.hook" "$HOOK"
    success "$HOOK"

    step "Firmware boot entry"
    _nvram_create
    efibootmgr | grep -E '^Boot(Order|[0-9A-F]{4})' | sed 's/\t.*//; s/^/      /'

    step "Check"
    if secureboot_report; then
        success "Limine is set up. Reboot: a plain menu, Arch first."
        boot_has_grub && info "If it does not boot, F8 at the ASUS logo → GRUB. When it all works: setup limine finalize"
    else
        error "Something is unsigned — do NOT reboot with Secure Boot on until it is fixed."
        exit 1
    fi
}

# Regenerate limine.conf, re-enroll and re-sign (after a cmdline/monitor change)
cmd_apply() {
    prevent_root
    local yes dry
    _parse_flags "$@"
    _require_limine || return 0
    local tmp
    tmp="$(mktemp)"
    _render_conf >"$tmp"
    if cmp -s "$tmp" "$LIMINE_CONF"; then
        success "limine.conf is up to date"
        rm -f "$tmp"; return 0
    fi
    info "limine.conf changes:"
    diff -u "$LIMINE_CONF" "$tmp" | tail -n +3 | sed 's/^/      /' || true
    if $dry; then info "[dry-run] Nothing changed."; rm -f "$tmp"; return 0; fi
    _confirm "Write it, enroll and sign?" "$yes" || { info "Cancelled — nothing changed."; rm -f "$tmp"; return 0; }
    _write_conf "$tmp"
    rm -f "$tmp"
    success "limine.conf updated — takes effect on the next boot"
}

# Boot console at the main monitor's resolution, without 'quiet' (see bootloader.sh)
cmd_console() {
    prevent_root
    local yes dry
    _parse_flags "$@"
    [[ -f "$LIMINE_CONF" ]] || { info "No Limine here — boot console parameters not managed by it."; return 0; }
    local cur new
    cur="$(_cmdline)"
    new="$(boot_console_cmdline "$cur")"
    if [[ "$new" != "$cur" ]]; then
        info "Kernel parameters ($KERNEL_CMDLINE):"
        echo "      before: $cur"
        echo "      after:  $new"
        if $dry; then info "[dry-run] Nothing changed."; return 0; fi
        _confirm "Apply it?" "$yes" || { info "Cancelled — nothing changed."; return 0; }
        printf '%s\n' "$new" | sudo install -Dm0644 /dev/stdin "$KERNEL_CMDLINE"
    fi
    if $dry; then cmd_apply --yes --dry-run; else cmd_apply --yes; fi
}

cmd_status() {
    local cur n f k
    echo
    cur="$(efibootmgr 2>/dev/null | sed -n 's/^BootCurrent: //p')"
    n="$(_nvram_entry)"
    if [[ -n "$n" && "$cur" == "$n" ]]; then
        success "This boot came from Limine (Boot$n)"
    else
        info "This boot came from Boot${cur:-?}: $(efibootmgr 2>/dev/null | sed -n "s/^Boot$cur\*\{0,1\} \([^\t]*\).*/\1/p")"
    fi
    [[ -n "$n" ]] && success "Firmware entry \"$NVRAM_LABEL\" = Boot$n" || warn "No \"$NVRAM_LABEL\" firmware entry"
    info "Boot order: $(efibootmgr 2>/dev/null | sed -n 's/^BootOrder: //p')"
    for f in "$LIMINE_DIR" "$BOOT_FALLBACK_DIR"; do
        [[ -f "$f/limine.conf" ]] || continue
        if grep -qaF "$(b2sum "$f/limine.conf" | cut -d' ' -f1)" "$f/BOOTX64.EFI" 2>/dev/null; then
            success "$f/limine.conf matches the hash enrolled in its BOOTX64.EFI"
        else
            error "$f/limine.conf does NOT match its BOOTX64.EFI — Secure Boot will stop the boot. Run: sudo $REFRESH"
        fi
    done
    for k in $(_kernels); do
        [[ -f "$UKI_DIR/arch-$k.efi" ]] && success "UKI $UKI_DIR/arch-$k.efi" || warn "No UKI for $k"
    done
    [[ -f "$HOOK" ]] && success "pacman hook $HOOK" || warn "No pacman hook $HOOK"
    boot_has_grub && info "GRUB is still installed (backup) — remove it with 'setup limine finalize' once Limine works"
    step "Secure Boot"
    secureboot_report || true
    echo
}

# Remove GRUB once Limine has booted fine
# Remove from the sbctl database the files under those prefixes: otherwise every 'sbctl sign-all'
# (hook of each kernel) fails on files that no longer exist.
_sbctl_forget() {
    command -v sbctl &>/dev/null || return 0
    local f
    sudo sbctl list-files --json 2>/dev/null \
        | python3 -Bc 'import json, sys
for e in json.load(sys.stdin) or []:
    if e.get("file", "").startswith(tuple(sys.argv[1:])): print(e["file"])' "$@" \
        | while IFS= read -r f; do sudo sbctl remove-file "$f" >/dev/null && info "sbctl: forgot $f"; done
}

cmd_finalize() {
    prevent_root
    local yes dry
    _parse_flags "$@"
    _require_limine || return 0
    local cur n grub_entry
    cur="$(efibootmgr | sed -n 's/^BootCurrent: //p')"
    n="$(_nvram_entry)"
    if [[ -z "$n" || "$cur" != "$n" ]]; then
        error "This boot did not come from Limine (BootCurrent $cur). Boot once with Limine, then finalize."
        exit 1
    fi
    grub_entry="$(efibootmgr | grep -i 'EFI\\GRUB\\grubx64\.efi' | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\).*/\1/p' | head -1 || true)"

    info "This will:"
    echo "      1. make $BOOT_FALLBACK_DIR Limine too (today it is GRUB's copy)"
    [[ -n "$grub_entry" ]] && echo "      2. delete the GRUB firmware entry (Boot$grub_entry)"
    echo "      3. stop building the initramfs GRUB booted, and delete $BOOT_ESP/initramfs-*.img (the UKIs carry it)"
    pacman -Q grub &>/dev/null && echo "      4. pacman -Rns grub"
    echo "      5. delete $GRUB_DIR and $BOOT_ESP/EFI/GRUB (and drop them from sbctl's list)"
    if $dry; then info "[dry-run] Nothing changed."; return 0; fi
    _confirm "Remove GRUB?" "$yes" || { info "Cancelled — nothing changed."; return 0; }

    step "Fallback"
    sudo install -Dm0644 "$LIMINE_CONF" "$BOOT_FALLBACK_DIR/limine.conf"
    sudo "$REFRESH"
    step "GRUB"
    [[ -n "$grub_entry" ]] && sudo efibootmgr -b "$grub_entry" -B >/dev/null && success "Boot$grub_entry deleted"
    _write_presets false
    sudo rm -f "$BOOT_ESP"/initramfs-*.img
    pacman -Q grub &>/dev/null && sudo pacman -Rns --noconfirm grub
    _sbctl_forget "$GRUB_DIR/" "$BOOT_ESP/EFI/GRUB/"
    sudo rm -rf -- "$GRUB_DIR" "$BOOT_ESP/EFI/GRUB"
    sudo rm -f /etc/pacman.d/hooks/grub-reinstall-reminder.hook
    sudo mkinitcpio -P
    step "Check"
    cmd_status
}

_usage() {
    cat <<EOF

Usage: setup limine <subcommand> [--dry-run] [--yes]

    install    Set up Limine: UKIs with the Arch logo, limine.conf with the
               a plain look (Arch, console/TTY, Windows), Secure Boot (config
               enrolled, signed), pacman hook and a firmware entry first in
               the boot order. GRUB stays as a backup. Shows it all and asks.
    apply      Regenerate limine.conf (after editing $KERNEL_CMDLINE or a
               monitor change), then enroll and sign again
    console    Boot text at the main monitor's resolution and without 'quiet'
               (same as 'setup grub console', for Limine)
    status     Which loader booted, enrolled hash, UKIs, signatures
    finalize   Once Limine has booted fine: Limine as fallback too, remove GRUB

Never edit limine.conf by hand: under Secure Boot a config that does not match
the hash enrolled in Limine stops the boot.

EOF
}

case "${1:-}" in
    install) shift; cmd_install "$@" ;;
    apply) shift; cmd_apply "$@" ;;
    console) shift; cmd_console "$@" ;;
    status) shift; cmd_status "$@" ;;
    finalize) shift; cmd_finalize "$@" ;;
    -h|--help|help|"") _usage ;;
    *) error "Unknown subcommand: $1"; _usage; exit 1 ;;
esac
