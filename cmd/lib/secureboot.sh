#!/usr/bin/env bash
#
# secureboot.sh — library: are the files the firmware boots signed by sbctl?
# Sourced by grub.sh, update.sh and system-update.sh. Needs no root: it reads
# the Authenticode signature straight from each PE file instead of asking
# `sbctl verify`, which opens the private key. See docs/secure-boot.md.

ESP_DIR="/boot"
# What the firmware loads: GRUB, its fallback copy (what the BIOS boots when it
# loses the GRUB entry: BIOS update, CMOS reset) and the kernels GRUB hands over to.
SECUREBOOT_EFI_FILES=("$ESP_DIR/EFI/GRUB/grubx64.efi" "$ESP_DIR/EFI/BOOT/BOOTX64.EFI")
# Common Name of the certificate `sbctl create-keys` signs with.
SECUREBOOT_CERT_CN="Database Key"

# Secure Boot on and managed by sbctl; machines without it skip every check.
secureboot_enabled() {
    command -v sbctl &>/dev/null || return 1
    sbctl status --json 2>/dev/null | jq -e '.secure_boot == true' &>/dev/null
}

secureboot_files() {
    local f
    for f in "${SECUREBOOT_EFI_FILES[@]}" "$ESP_DIR"/vmlinuz-*; do
        [[ -f "$f" ]] && echo "$f"
    done
    return 0
}

_pe_uint() {   # _pe_uint <file> <offset> <bytes>
    od -An -t "u$3" -j "$2" -N "$3" "$1" 2>/dev/null | tr -d ' '
}

# The PE certificate table (data directory 4) holds the signature; a file that
# grub-install or pacman just replaced has none.
secureboot_signed() {
    local file="$1" pe magic dirs offset size count
    pe="$(_pe_uint "$file" 60 4)"
    [[ -n "$pe" ]] || return 1
    magic="$(_pe_uint "$file" $((pe + 24)) 2)"
    case "$magic" in
        267) dirs=$((pe + 24 + 96)) ;;    # PE32
        523) dirs=$((pe + 24 + 112)) ;;   # PE32+
        *)   return 1 ;;
    esac
    offset="$(_pe_uint "$file" $((dirs + 32)) 4)"
    size="$(_pe_uint "$file" $((dirs + 36)) 4)"
    ((size > 0 && offset + size <= $(stat -c %s "$file"))) || return 1
    count="$(tail -c "+$((offset + 1))" "$file" | head -c "$size" | grep -ac "$SECUREBOOT_CERT_CN" || true)"
    ((count > 0))
}

secureboot_unsigned() {
    local f
    while IFS= read -r f; do
        secureboot_signed "$f" || echo "$f"
    done < <(secureboot_files)
}

# Human report for `setup grub status` and `setup update check`; 1 = something unsigned.
secureboot_report() {
    if ! command -v sbctl &>/dev/null; then
        info "sbctl is not installed — Secure Boot is not managed here"
        return 0
    fi
    if secureboot_enabled; then
        success "Secure Boot is on (sbctl keys)"
    else
        info "Secure Boot is off — nothing is enforced, but the files below must be signed before turning it on"
    fi
    local f rc=0
    while IFS= read -r f; do
        if secureboot_signed "$f"; then
            success "signed      $f"
        else
            warn "NOT signed  $f"
            rc=1
        fi
    done < <(secureboot_files)
    ((rc == 0)) || warn "Fix: sudo sbctl sign -s <file>, then sudo sbctl verify — before rebooting"
    return "$rc"
}
