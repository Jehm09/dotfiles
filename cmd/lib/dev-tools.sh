#!/usr/bin/env bash
# Installs packages/dev-tools.conf on Arch (pacman/AUR) or macOS (Homebrew).
#
#   setup dev              install what is missing
#   setup dev --dry-run    only show what is missing
#
# Must run on the bash 3.2 that macOS ships: no mapfile, no associative arrays, and no
# "${array[@]}" of an empty array under `set -u`.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/utils.sh"

CONF="$SCRIPT_DIR/../../packages/dev-tools.conf"
DRY_RUN=false

for arg in "$@"; do
    case "$arg" in
        -n|--dry-run) DRY_RUN=true ;;
        -h|--help)    sed -n '2,5s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *)            error "Unknown option: $arg"; exit 1 ;;
    esac
done

case "$(uname -s)" in
    Darwin) OS=mac;  COLUMN=2 ;;
    Linux)  OS=arch; COLUMN=1
            command -v pacman &>/dev/null || { error "Only Arch and macOS are supported."; exit 1; } ;;
    *)      error "Only Arch and macOS are supported."; exit 1 ;;
esac

# This system's column, one entry per line. A line without both columns is a typo: stop.
list_entries() {
    awk -v col="$COLUMN" '
        { sub(/#.*/, "") }
        NF == 0 { next }
        NF != 2 { printf "dev-tools.conf:%d: expected 2 columns, got %d\n", NR, NF > "/dev/stderr"; exit 1 }
        $col != "-" { print $col }' "$CONF"
}

# --- package manager -------------------------------------------------
if [[ $OS == mac ]]; then
    load_homebrew || exit 1
    installed_formulae=" $(brew list --formula -1 | tr '\n' ' ') "
    installed_casks=" $(brew list --cask -1 | tr '\n' ' ') "
else
    HELPER=""
    for _h in paru yay; do command -v "$_h" &>/dev/null && { HELPER="$_h"; break; }; done
fi

is_installed() {
    if [[ $OS == arch ]]; then
        pacman -T "$1" &>/dev/null    # also true if another package provides it
    elif [[ "$1" == cask:* ]]; then
        [[ "$installed_casks" == *" ${1##*[:/]} "* ]]    # cask:user/tap/NAME is listed as NAME
    else
        [[ "$installed_formulae" == *" $1 "* ]]
    fi
}

# --- what is missing -------------------------------------------------
entries="$(list_entries)"
packages=() casks=() runtimes=()
for entry in $entries; do
    case "$entry" in
        asdf:*) grep -q "^${entry#asdf:} " "$HOME/.tool-versions" 2>/dev/null || runtimes+=("${entry#asdf:}") ;;
        *)      is_installed "$entry" && continue
                case "$entry" in
                    cask:*) casks+=("${entry#cask:}") ;;
                    *)      packages+=("$entry") ;;
                esac ;;
    esac
done

missing=$(( ${#packages[@]} + ${#casks[@]} + ${#runtimes[@]} ))
if (( missing == 0 )); then
    success "Development tools: everything is installed"
    exit 0
fi
info "Development tools to install ($missing)"
(( ${#packages[@]} )) && echo "  packages: ${packages[*]}"
(( ${#casks[@]} ))    && echo "  casks:    ${casks[*]}"
(( ${#runtimes[@]} )) && echo "  asdf:     ${runtimes[*]}"
[[ $DRY_RUN == true ]] && exit 0

# --- install ---------------------------------------------------------
if (( ${#packages[@]} )); then
    if [[ $OS == mac ]]; then
        brew install "${packages[@]}"
    elif [[ -n "$HELPER" ]]; then
        "$HELPER" -S --needed --noconfirm "${packages[@]}"
    else
        error "No AUR helper found: run 'setup post --only aur' first."
        exit 1
    fi
fi
# Installing by full name (user/tap/name) is what makes Homebrew trust a third-party cask
(( ${#casks[@]} )) && brew install --cask "${casks[@]}"

if (( ${#runtimes[@]} )); then
    for runtime in "${runtimes[@]}"; do
        grep -qx "$runtime" <<<"$(asdf plugin list 2>/dev/null)" || asdf plugin add "$runtime"
        asdf install "$runtime" latest
        asdf set -u "$runtime" latest
    done
fi
success "Development tools installed"
