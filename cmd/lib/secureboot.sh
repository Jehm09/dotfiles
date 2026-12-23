#!/usr/bin/env bash
#
# secureboot.sh — library: are the files the firmware boots signed by sbctl?
# Sourced by grub.sh, limine.sh, update.sh and system-update.sh. Needs no root: it reads
# the Authenticode signature straight from each PE file instead of asking
# `sbctl verify`, which opens the private key. See docs/secure-boot.md.

ESP_DIR="/boot"
# What the firmware loads: the boot manager (Limine and/or GRUB), the fallback
# copy (what the BIOS boots when it loses its entries: BIOS update, CMOS reset)
# and the kernels: the UKIs Limine chainloads, the vmlinuz GRUB hands over to.
SECUREBOOT_EFI_FILES=("$ESP_DIR/EFI/limine/BOOTX64.EFI" "$ESP_DIR/EFI/GRUB/grubx64.efi" "$ESP_DIR/EFI/BOOT/BOOTX64.EFI")
# Common Name of the certificate `sbctl create-keys` signs with.
SECUREBOOT_CERT_CN="Database Key"

# Secure Boot on and managed by sbctl; machines without it skip every check.
secureboot_enabled() {
    command -v sbctl &>/dev/null || return 1
    sbctl status --json 2>/dev/null | jq -e '.secure_boot == true' &>/dev/null
}

secureboot_files() {
    local f
    for f in "${SECUREBOOT_EFI_FILES[@]}" "$ESP_DIR"/EFI/Linux/*.efi "$ESP_DIR"/vmlinuz-*; do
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

# Limine: cada limine.conf tiene que coincidir con el hash registrado en su BOOTX64.EFI (limine enroll-config); si
# no, con Secure Boot el arranque se detiene. El hash queda escrito en el binario como texto.
secureboot_limine_mismatch() {
    local dir
    for dir in "$ESP_DIR/EFI/limine" "$ESP_DIR/EFI/BOOT"; do
        [[ -f "$dir/limine.conf" && -f "$dir/BOOTX64.EFI" ]] || continue
        grep -qaF "$(b2sum "$dir/limine.conf" | cut -d' ' -f1)" "$dir/BOOTX64.EFI" || echo "$dir/limine.conf"
    done
    return 0
}

# Lo que impediría arrancar con Secure Boot: archivos sin firmar y limine.conf sin registrar
secureboot_unsigned() {
    local f
    while IFS= read -r f; do
        secureboot_signed "$f" || echo "$f"
    done < <(secureboot_files)
    secureboot_limine_mismatch
}

# Human report for `setup grub|limine status` and `setup update check`; 1 = something unsigned.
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
    while IFS= read -r f; do
        warn "NOT enrolled $f — Limine would stop the boot"
        rc=1
    done < <(secureboot_limine_mismatch)
    ((rc == 0)) || warn "Fix before rebooting: sudo sbctl sign-all (unsigned files), sudo limine-refresh (Limine)"
    return "$rc"
}
