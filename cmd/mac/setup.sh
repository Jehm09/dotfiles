#!/usr/bin/env bash
# macOS setup: development tools, configs and login shell. Safe to run again.
#
#   setup mac              everything
#   setup mac --dry-run    only show what would change
#
# Must run on the bash 3.2 that macOS ships (see cmd/lib/dev-tools.sh).

set -euo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)"
source "$LIB_DIR/utils.sh"

DRY_RUN=()
for arg in "$@"; do
    case "$arg" in
        -n|--dry-run) DRY_RUN=(--dry-run) ;;
        -h|--help)    sed -n '2,5s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *)            error "Unknown option: $arg"; exit 1 ;;
    esac
done

[[ "$(uname -s)" == Darwin ]] || { error "'setup mac' is only for macOS. On Arch: setup post"; exit 1; }
load_homebrew || exit 1

step "Development tools"
tools_ok=true
bash "$LIB_DIR/dev-tools.sh" ${DRY_RUN[@]+"${DRY_RUN[@]}"} || tools_ok=false

step "Configs"
bash "$LIB_DIR/symlink.sh" ${DRY_RUN[@]+"${DRY_RUN[@]}"}

step "Login shell"
fish_bin="$(command -v fish || true)"
current="$(dscl . -read "/Users/$USER" UserShell | awk '{print $2}')"
if [[ -z "$fish_bin" ]]; then
    warn "fish is not installed yet"
elif [[ "$current" == "$fish_bin" ]]; then
    info "fish is already the login shell"
elif (( ${#DRY_RUN[@]} )); then
    info "Would change the login shell from $current to $fish_bin"
else
    # chsh only accepts shells listed in /etc/shells
    grep -qx "$fish_bin" /etc/shells || echo "$fish_bin" | sudo tee -a /etc/shells >/dev/null
    chsh -s "$fish_bin" && success "Login shell set to fish"
fi

if [[ $tools_ok == false ]]; then
    warn "Some development tools failed — run 'setup dev' again"
    exit 1
fi
(( ${#DRY_RUN[@]} )) && exit 0

step "By hand, once"
cat <<'EOF'
  AeroSpace   open it and allow it in System Settings → Privacy & Security → Accessibility
  Docker      colima start
  atuin       atuin login (only to sync the shell history between machines)
EOF
