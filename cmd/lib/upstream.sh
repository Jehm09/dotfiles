#!/usr/bin/env bash
# Upstream overlay manager.
#
# Keeps end-4/dots-hyprland out of this repository. The upstream tree is cloned
# into a cache directory outside git; this repo stores only our delta:
#
#   overlay/hyprland/upstream.lock   url + commit the overlay applies to
#   overlay/hyprland/remove.list     upstream paths we delete
#   overlay/hyprland/local.ignore    per-machine paths, never exported
#   overlay/hyprland/files/          files that are entirely ours
#   overlay/hyprland/patches/        edits on top of upstream files
#
# Overlay paths are relative to the upstream repository root, so the patches
# apply with plain `git apply` and need no path rewriting.
#
# The cache clone carries two branches:
#   base   the locked upstream commit, untouched
#   mine   base + overlay applied  <- this is what gets symlinked into ~/.config
#
# Because `mine` descends from a real upstream commit, `update` is a genuine
# three-way merge: conflicts can only appear in files we actually patched.
#
# Two commands change the system, and they are separate on purpose:
#
#   update   rewrites files in the clone. No root, instant, always safe to abort.
#   deps     rebuilds quickshell from the commit upstream pins. Needs sudo and
#            several minutes of Qt compilation.
#
# They are still linked: pulling new upstream code can move that pin, so `update`
# and `status` both report when `deps` has to run again.
#
# Usage:
#   setup upstream sync              Clone/checkout and rebuild `mine` from the overlay
#   setup upstream apply             Rebuild `mine` only (after editing patches by hand)
#   setup upstream update [--to REF] Fetch and merge upstream into `mine`
#   setup upstream export            Regenerate the overlay from `mine`
#   setup upstream deps              Build quickshell at the commit upstream pins
#   setup upstream status            Show lock, drift, pending changes and runtime pin

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$DOTFILES_DIR/cmd/lib/utils.sh"

OVERLAY_DIR="$DOTFILES_DIR/overlay/hyprland"
LOCK_FILE="$OVERLAY_DIR/upstream.lock"
REMOVE_LIST="$OVERLAY_DIR/remove.list"
IGNORE_FILE="$OVERLAY_DIR/local.ignore"
FILES_DIR="$OVERLAY_DIR/files"
PATCHES_DIR="$OVERLAY_DIR/patches"

CACHE_DIR="${DOTFILES_UPSTREAM_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/upstream}"
DEFAULT_URL="https://github.com/end-4/dots-hyprland.git"

# Lets the quickshell Update page find this repo's `setup` without a hardcoded path.
if [[ -d "$CACHE_DIR/.git" ]]; then
    echo "$DOTFILES_DIR" >"$CACHE_DIR/.git/dotfiles-repo-dir" 2>/dev/null || true
fi

# Only this prefix of the upstream repo is ours to care about. Everything else
# (setup, sdata, dots-extra, licenses) stays upstream's business.
TRACKED_PREFIX="dots/.config"

# Upstream vendors this as a git submodule; it must come from `git submodule
# update`, never from our overlay.
SUBMODULE_PATH="dots/.config/quickshell/ii/modules/common/widgets/shapes"

BASE_BRANCH="base"
MINE_BRANCH="mine"
# Where a conflicted update waits to be resolved, away from the live clone.
MERGE_DIR="${CACHE_DIR}-merge"
MERGE_BRANCH="mine-merge"

# ------------------------------------------------------------------
# Lock file
# ------------------------------------------------------------------
_lock_get() {
    [[ -f "$LOCK_FILE" ]] || return 1
    local v
    v="$(awk -F= -v k="$1" '$1==k {print $2; exit}' "$LOCK_FILE")"
    [[ -n "$v" ]] && echo "$v"
}

_lock_set() {
    mkdir -p "$OVERLAY_DIR"
    cat >"$LOCK_FILE" <<EOF
# Upstream commit this overlay applies to. Managed by 'setup upstream export'.
url=$1
commit=$2
EOF
}

_upstream_url() { _lock_get url || echo "$DEFAULT_URL"; }

# ------------------------------------------------------------------
# Path filtering
# ------------------------------------------------------------------
# A path is ignored when it is the submodule, lives inside it, or matches a
# glob in local.ignore (machine-specific files such as generated monitor
# layouts, which must never travel in the repo).
_is_ignored() {
    local path="$1" pattern
    [[ "$path" == "$SUBMODULE_PATH" || "$path" == "$SUBMODULE_PATH"/* ]] && return 0
    [[ -f "$IGNORE_FILE" ]] || return 1
    while read -r pattern; do
        [[ -z "$pattern" || "$pattern" == \#* ]] && continue
        # shellcheck disable=SC2053  # glob match is intentional
        [[ "$path" == $pattern ]] && return 0
    done <"$IGNORE_FILE"
    return 1
}

# ------------------------------------------------------------------
# Clone management
# ------------------------------------------------------------------
_ensure_clone() {
    local url
    url="$(_upstream_url)"

    if [[ ! -d "$CACHE_DIR/.git" ]]; then
        info "Cloning upstream into $CACHE_DIR"
        mkdir -p "$(dirname "$CACHE_DIR")"
        git clone "$url" "$CACHE_DIR"
    fi

    git -C "$CACHE_DIR" remote set-url origin "$url"
}

_require_clone() {
    [[ -d "$CACHE_DIR/.git" ]] || {
        error "No upstream clone at $CACHE_DIR"
        error "Run 'setup upstream sync' first."
        exit 1
    }
}

# Newest upstream commit already contained in `mine`. Before a merge this is the
# locked base; after one it is the upstream tip that was merged in. Either way it
# is the correct thing to diff our delta against, and to record in the lock.
#
# `update` records the ref it merged, because deriving this from `origin/main`
# alone is wrong whenever --to named something else: the export would then
# anchor to the old base and bake upstream's own changes into our patches.
_ANCHOR_FILE_REL=".git/dotfiles-upstream-anchor"

# Records which quickshell commit the installed package was built from. The
# PKGBUILD's pkgver is a fixed placeholder upstream never bumps, so pacman cannot
# answer this and there is nothing else to compare against.
_PIN_FILE_REL=".git/dotfiles-quickshell-pin"

# The quickshell commit the current upstream tree pins.
_pinned_commit() {
    awk -F"'" '/^_commit=/ {print $2; exit}' \
        "$CACHE_DIR/sdata/dist-arch/illogical-impulse-quickshell-git/PKGBUILD" 2>/dev/null
}

# The commit the installed package was built from, if we built it.
_installed_pin() {
    [[ -f "$CACHE_DIR/$_PIN_FILE_REL" ]] && cat "$CACHE_DIR/$_PIN_FILE_REL"
}

# True when the tree pins a quickshell we have not built yet. `update` and `deps`
# are separate commands — one needs no root, the other rebuilds a Qt package —
# but an update can move the pin, so both report this rather than let the shell
# silently run against a runtime it was not written for.
#
# No record means the build predates this tracking, not that it is stale; saying
# otherwise would nag on every run with no way to clear it.
_pin_is_stale() {
    local want have
    want="$(_pinned_commit)" || return 1
    [[ -n "$want" ]] || return 1
    have="$(_installed_pin || true)"
    [[ -n "$have" ]] || return 1
    [[ "$want" != "$have" ]]
}

_pin_is_tracked() { [[ -n "$(_installed_pin || true)" ]]; }

# quickshell links Qt's private API, so a qt6-base bump breaks the installed
# build even when the pin has not moved: same commit, same pkgrel, unloadable
# runtime. The package ships /usr/share/libalpm/hooks/quickshell-check.hook,
# which runs this same check after every Qt upgrade — but it only prints the
# symbol error into the pacman output and nothing acts on it, so `status` and
# `deps` have to ask as well. Missing binary is not a failure: that is the
# "no pinned build installed" case, which the pin checks already report.
_abi_ok() {
    command -v quickshell &>/dev/null || return 0
    quickshell --private-check-compat &>/dev/null
}

# Whether a package file on disk was built against the Qt that is installed now.
# There is no way to inspect a .pkg.tar.zst for ABI compatibility, but mtime
# against qt6-base's install date answers it well enough: a package built after
# the last Qt bump links the current Qt, an older one reproduces the break the
# moment it is installed.
_prebuilt_is_current() {   # _prebuilt_is_current <pkgfile>
    local pkg="$1" qt_date qt_epoch pkg_epoch
    [[ -f "$pkg" ]] || return 1
    qt_date="$(LC_ALL=C pacman -Qi qt6-base 2>/dev/null |
               awk -F': ' '/^Install Date/ {print $2; exit}')"
    [[ -n "$qt_date" ]] || return 1
    qt_epoch="$(date -d "$qt_date" +%s 2>/dev/null)" || return 1
    pkg_epoch="$(stat -c %Y "$pkg" 2>/dev/null)" || return 1
    ((pkg_epoch > qt_epoch))
}

_upstream_tip() {
    local anchor="$CACHE_DIR/$_ANCHOR_FILE_REL" candidate
    if [[ -f "$anchor" ]]; then
        candidate="$(cat "$anchor")"
        # A stale anchor from an aborted merge is not an ancestor of `mine`;
        # ignoring it makes the fallback self-correcting.
        if git -C "$CACHE_DIR" merge-base --is-ancestor "$candidate" "$MINE_BRANCH" 2>/dev/null; then
            echo "$candidate"
            return
        fi
    fi
    git -C "$CACHE_DIR" merge-base origin/main "$MINE_BRANCH"
}

# ------------------------------------------------------------------
# Per-machine files
# ------------------------------------------------------------------
# Files matching local.ignore are deliberately absent from the overlay, so a
# rebuild would otherwise delete them — and they are generated once (monitor
# layout, workspace rules) and read by the config from then on. Carry them
# across the rebuild instead.
_stash_local_files() {
    local dest="$1" pattern f rel
    [[ -f "$IGNORE_FILE" ]] || return 0
    while read -r pattern; do
        [[ -z "$pattern" || "$pattern" == \#* ]] && continue
        # shellcheck disable=SC2231  # unquoted glob expansion is intentional
        for f in "$CACHE_DIR"/$pattern; do
            [[ -f "$f" ]] || continue
            rel="${f#"$CACHE_DIR"/}"
            mkdir -p "$dest/$(dirname "$rel")"
            cp -p "$f" "$dest/$rel"
        done
    done <"$IGNORE_FILE"
}

# Mirror local.ignore into the clone's exclude file. Keeping these paths
# untracked is what actually protects them: a stash/restore only spans one
# rebuild, whereas any plain `git checkout` would delete tracked copies.
_sync_git_exclude() {
    local exclude="$CACHE_DIR/.git/info/exclude"
    mkdir -p "$(dirname "$exclude")"
    {
        echo "# Generated from overlay/hyprland/local.ignore by 'setup upstream'."
        if [[ -f "$IGNORE_FILE" ]]; then
            grep -v '^[[:space:]]*#' "$IGNORE_FILE" | grep -v '^[[:space:]]*$' | sed 's|^|/|'
        fi
    } >"$exclude"
}

# .git/info/exclude only covers UNTRACKED files. Several local.ignore entries are
# tracked upstream and rewritten at runtime — matugen regenerates colors.lua,
# hyprlock/colors.conf and fuzzel_theme.ini from the wallpaper on every colour
# change — so without this they show up as modified forever and `export` would
# bake one wallpaper's palette into the patches.
#
# skip-worktree tells git to ignore local changes to a tracked file. It lives in
# the index, so `checkout -B mine` clears it and it has to be re-applied after
# every rebuild.
_apply_skip_worktree() {
    [[ -f "$IGNORE_FILE" ]] || return 0
    local pattern f n=0
    while read -r pattern; do
        [[ -z "$pattern" || "$pattern" == \#* ]] && continue
        # shellcheck disable=SC2231  # unquoted glob expansion is intentional
        for f in "$CACHE_DIR"/$pattern; do
            [[ -f "$f" ]] || continue
            local rel="${f#"$CACHE_DIR"/}"
            git -C "$CACHE_DIR" ls-files --error-unmatch "$rel" &>/dev/null || continue
            git -C "$CACHE_DIR" update-index --skip-worktree "$rel" && n=$((n + 1))
        done
    done <"$IGNORE_FILE"
    ((n)) && info "Ignoring runtime changes to $n tracked file(s)"
    return 0
}

_unstash_local_files() {
    local src="$1" f rel n=0
    [[ -d "$src" ]] || return 0
    while IFS= read -r -d '' f; do
        rel="${f#"$src"/}"
        mkdir -p "$(dirname "$CACHE_DIR/$rel")"
        cp -p "$f" "$CACHE_DIR/$rel"
        n=$((n + 1))
    done < <(find "$src" -type f -print0)
    ((n)) && info "Preserved $n per-machine file(s)"
    return 0
}

# ------------------------------------------------------------------
# apply — rebuild `mine` from base + overlay
# ------------------------------------------------------------------
_apply_overlay() {
    local commit
    commit="$(_lock_get commit)" || { error "No commit in $LOCK_FILE"; exit 1; }

    _sync_git_exclude

    local stash
    stash="$(mktemp -d)"
    _stash_local_files "$stash"

    info "Checking out base at ${commit:0:8}"
    git -C "$CACHE_DIR" checkout -q -B "$BASE_BRANCH" "$commit"
    git -C "$CACHE_DIR" submodule update --init --recursive -q

    info "Rebuilding '$MINE_BRANCH' from the overlay"
    git -C "$CACHE_DIR" checkout -q -B "$MINE_BRANCH" "$BASE_BRANCH"

    local n_removed=0 n_files=0 n_patched=0 failed=()

    # 1. deletions
    if [[ -f "$REMOVE_LIST" ]]; then
        while read -r path; do
            [[ -z "$path" || "$path" == \#* ]] && continue
            rm -rf "${CACHE_DIR:?}/$path"
            n_removed=$((n_removed + 1))
        done <"$REMOVE_LIST"
    fi

    # 2. our own files
    if [[ -d "$FILES_DIR" ]]; then
        while IFS= read -r -d '' src; do
            local rel="${src#"$FILES_DIR"/}"
            mkdir -p "$(dirname "$CACHE_DIR/$rel")"
            cp -p "$src" "$CACHE_DIR/$rel"
            n_files=$((n_files + 1))
        done < <(find "$FILES_DIR" -type f -print0)
    fi

    # 3. patches on upstream files. --3way leaves conflict markers instead of
    #    failing outright, so a drifted patch is inspectable rather than fatal.
    if [[ -d "$PATCHES_DIR" ]]; then
        while IFS= read -r -d '' patch; do
            if git -C "$CACHE_DIR" apply --3way --whitespace=nowarn "$patch" 2>/dev/null; then
                n_patched=$((n_patched + 1))
            else
                failed+=("${patch#"$PATCHES_DIR"/}")
            fi
        done < <(find "$PATCHES_DIR" -name '*.patch' -print0 | sort -z)
    fi

    _unstash_local_files "$stash"
    rm -rf "$stash"
    _apply_skip_worktree

    # Removing every file in a directory leaves the directory behind, since git
    # does not track empty ones. Prune them so the tree matches a clean build.
    find "$CACHE_DIR/$TRACKED_PREFIX" -mindepth 1 -type d -empty -delete 2>/dev/null || true

    git -C "$CACHE_DIR" add -A
    if git -C "$CACHE_DIR" diff --cached --quiet; then
        warn "Overlay produced no changes"
    else
        git -C "$CACHE_DIR" -c user.name=setup -c user.email=setup@localhost \
            commit -q -m "overlay: local changes"
    fi

    success "Applied: $n_removed removed, $n_files own files, $n_patched patches"

    if ((${#failed[@]})); then
        warn "${#failed[@]} patch(es) did not apply cleanly:"
        printf '      %s\n' "${failed[@]}"
        warn "Inspect the conflict markers in $CACHE_DIR, then run 'setup upstream export'."
        return 1
    fi
}

# ------------------------------------------------------------------
# Subcommands
# ------------------------------------------------------------------
cmd_sync() {
    [[ -f "$LOCK_FILE" ]] || { error "Missing $LOCK_FILE"; exit 1; }
    _ensure_clone
    info "Fetching upstream"
    git -C "$CACHE_DIR" fetch -q origin
    _apply_overlay
    _reload_hyprland
    success "Upstream tree ready at $CACHE_DIR"
}

cmd_apply() {
    _require_clone
    _apply_overlay
    _reload_hyprland
}

cmd_update() {
    local target="origin/main"
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --to) target="$2"; shift 2 ;;
            --finish) _require_clone; _merge_finish; return ;;
            --abort)  _require_clone; _merge_discard; success "Pending merge dropped"; return ;;
            *) error "Unknown option: $1"; exit 1 ;;
        esac
    done

    _require_clone
    if [[ -d "$MERGE_DIR" ]]; then
        error "A conflicted merge is waiting in $MERGE_DIR."
        error "Finish it with 'setup upstream update --finish' or drop it with 'setup upstream update --abort'."
        exit 1
    fi

    info "Fetching upstream"
    git -C "$CACHE_DIR" fetch -q origin

    git -C "$CACHE_DIR" checkout -q "$MINE_BRANCH"
    if ! git -C "$CACHE_DIR" diff --quiet || ! git -C "$CACHE_DIR" diff --cached --quiet; then
        error "The clone has uncommitted changes."
        error "Run 'setup upstream export' to save them, or discard them with:"
        error "  git -C $CACHE_DIR checkout ."
        exit 1
    fi

    git -C "$CACHE_DIR" rev-parse --verify "$target^{commit}" \
        >"$CACHE_DIR/$_ANCHOR_FILE_REL"

    # Dry run first: the live tree only gets a merge that is known to be clean.
    info "Merging $target into $MINE_BRANCH"
    local rc=0 out
    out="$(git -C "$CACHE_DIR" merge-tree --write-tree --name-only --no-messages "$MINE_BRANCH" "$target")" || rc=$?
    case "$rc" in
        0) ;;
        1) _merge_in_worktree "$target" "$(tail -n +2 <<<"$out" | sort -u)"; return 2 ;;
        *) error "git merge-tree failed (exit $rc)"; exit "$rc" ;;
    esac

    git -C "$CACHE_DIR" -c user.name=setup -c user.email=setup@localhost \
        merge -q --no-edit "$target"
    git -C "$CACHE_DIR" submodule update --init --recursive -q
    _reload_hyprland
    success "Merged cleanly. Now run: setup upstream export"
    _warn_if_pin_stale
}

# ~/.config reads the clone live: conflict markers there (or git rewriting files
# mid-merge) leave Hyprland and the bar half-loaded. Conflicts are resolved in a
# separate worktree and only reach the clone once they are a finished commit.
_merge_in_worktree() {   # _merge_in_worktree <target> <conflicted files>
    local target="$1" files="$2"
    git -C "$CACHE_DIR" worktree add -q -B "$MERGE_BRANCH" "$MERGE_DIR" "$MINE_BRANCH"
    git -C "$MERGE_DIR" -c user.name=setup -c user.email=setup@localhost \
        merge -q --no-edit "$target" &>/dev/null || true

    echo
    warn "Merge conflicts in:"
    sed 's/^/      /' <<<"$files"
    echo
    info "Your session is untouched — the conflicted merge lives in $MERGE_DIR"
    info "Fix the markers there, then:"
    info "  git -C $MERGE_DIR add <files> && git -C $MERGE_DIR merge --continue"
    info "  setup upstream update --finish && setup upstream export"
    info "Or drop it with:  setup upstream update --abort"
}

_merge_finish() {
    [[ -d "$MERGE_DIR" ]] || { error "No pending merge in $MERGE_DIR."; exit 1; }
    if git -C "$MERGE_DIR" rev-parse -q --verify MERGE_HEAD >/dev/null; then
        error "The merge in $MERGE_DIR is not committed yet:"
        error "  git -C $MERGE_DIR add <files> && git -C $MERGE_DIR merge --continue"
        exit 1
    fi
    local changed leftover
    changed="$(git -C "$CACHE_DIR" diff --name-only "$MINE_BRANCH" "$MERGE_BRANCH")"
    if [[ -n "$changed" ]]; then
        leftover="$(xargs -d '\n' git -C "$CACHE_DIR" grep -l -E '^(<<<<<<<|>>>>>>>) ' "$MERGE_BRANCH" -- <<<"$changed" || true)"
        if [[ -n "$leftover" ]]; then
            error "Conflict markers are still committed in:"
            sed 's/^/      /' <<<"$leftover" >&2
            exit 1
        fi
    fi

    git -C "$CACHE_DIR" checkout -q "$MINE_BRANCH"
    git -C "$CACHE_DIR" merge -q --ff-only "$MERGE_BRANCH" \
        || { error "$MINE_BRANCH moved since the merge started — drop it with --abort and update again."; exit 1; }
    _merge_discard
    git -C "$CACHE_DIR" submodule update --init --recursive -q
    _reload_hyprland
    success "Merge applied. Now run: setup upstream export"
    _warn_if_pin_stale
}

_merge_discard() {
    [[ -d "$MERGE_DIR" ]] && git -C "$CACHE_DIR" worktree remove --force "$MERGE_DIR"
    git -C "$CACHE_DIR" worktree prune
    git -C "$CACHE_DIR" branch -q -D "$MERGE_BRANCH" 2>/dev/null || true
}

_reload_hyprland() {
    local errors
    errors="$(hypr_reload_errors)"
    [[ -z "$errors" ]] && return 0
    warn "Hyprland reports config errors:"
    sed 's/^/      /' <<<"$errors"
}

# Shown after an update and after an export: pulling new upstream code can move
# the quickshell pin, and the two are installed by different commands.
_warn_if_pin_stale() {
    command -v pacman &>/dev/null || return 0
    if _pin_is_stale; then
        echo
        warn "Upstream now pins quickshell at $(_pinned_commit | cut -c1-8), which is not the build you have."
        warn "Run 'setup upstream deps' to rebuild the runtime to match."
        return 0
    fi
    # The pin can be current and the runtime still dead, when a qt6-base bump
    # landed between two updates. Same remedy, so say it in the same place.
    _abi_ok || {
        echo
        warn "The pinned quickshell build no longer loads against the installed Qt."
        warn "Run 'setup upstream deps' to rebuild the runtime."
    }
}

cmd_export() {
    _require_clone
    git -C "$CACHE_DIR" checkout -q "$MINE_BRANCH"

    local tip
    tip="$(_upstream_tip)"

    # Fold any live edits (files symlinked into ~/.config are edited in place
    # here) into `mine` before diffing.
    git -C "$CACHE_DIR" add -A
    if ! git -C "$CACHE_DIR" diff --cached --quiet; then
        info "Committing live edits from the clone"
        git -C "$CACHE_DIR" -c user.name=setup -c user.email=setup@localhost \
            commit -q -m "overlay: live edits"
    fi

    info "Exporting delta against ${tip:0:8}"
    rm -rf "$FILES_DIR" "$PATCHES_DIR"
    mkdir -p "$FILES_DIR" "$PATCHES_DIR"
    : >"$REMOVE_LIST.tmp"

    local n_add=0 n_mod=0 n_del=0 status path
    while IFS=$'\t' read -r status path; do
        _is_ignored "$path" && continue
        case "${status:0:1}" in
            A)
                mkdir -p "$(dirname "$FILES_DIR/$path")"
                git -C "$CACHE_DIR" show "$MINE_BRANCH:$path" >"$FILES_DIR/$path"
                n_add=$((n_add + 1))
                ;;
            M|T)
                mkdir -p "$(dirname "$PATCHES_DIR/$path")"
                git -C "$CACHE_DIR" diff "$tip" "$MINE_BRANCH" -- "$path" \
                    >"$PATCHES_DIR/$path.patch"
                n_mod=$((n_mod + 1))
                ;;
            D)
                echo "$path" >>"$REMOVE_LIST.tmp"
                n_del=$((n_del + 1))
                ;;
        esac
    done < <(git -C "$CACHE_DIR" diff --name-status --no-renames \
                 "$tip" "$MINE_BRANCH" -- "$TRACKED_PREFIX")

    {
        echo "# Upstream paths removed by this overlay."
        echo "# Managed by 'setup upstream export'."
        sort "$REMOVE_LIST.tmp"
    } >"$REMOVE_LIST"
    rm -f "$REMOVE_LIST.tmp"

    # Restore file modes; git show does not carry the executable bit.
    while IFS= read -r -d '' f; do
        local rel="${f#"$FILES_DIR"/}"
        if [[ "$(git -C "$CACHE_DIR" ls-tree "$MINE_BRANCH" -- "$rel" | awk '{print $1}')" == "100755" ]]; then
            chmod +x "$f"
        fi
    done < <(find "$FILES_DIR" -type f -print0)

    _lock_set "$(_upstream_url)" "$tip"

    success "Exported: $n_add own files, $n_mod patches, $n_del removals"
    info "Lock now at ${tip:0:8} — commit overlay/ to record it."
}

cmd_deps() {
    local force=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --force) force=true; shift ;;
            *) error "Unknown option: $1"; exit 1 ;;
        esac
    done

    _require_clone
    prevent_root

    local pkgdir="$CACHE_DIR/sdata/dist-arch/illogical-impulse-quickshell-git"
    [[ -d "$pkgdir" ]] || { error "Not found: $pkgdir"; exit 1; }

    local pinned expected have cached
    pinned="$(_pinned_commit)"
    info "Upstream pins quickshell at ${pinned:0:8}"

    # Skip a pointless Qt rebuild when the installed package already came from
    # this PKGBUILD. Comparing pkgver-pkgrel is the only verifiable signal: the
    # pkgver is a fixed placeholder, but upstream bumps pkgrel every time it
    # moves _commit, so an exact match means the same pinned source.
    #
    # Matching pkgrel is necessary but not sufficient: a qt6-base bump breaks
    # the build without moving the pin, so the runtime has to be asked whether
    # it still loads before this is called done.
    #
    # Upstream does not always bump pkgrel either (7511545 -> 4f508be kept
    # pkgrel=8), so a recorded pin that differs from the tree's wins over it.
    # Same for the cached package below: it was built from the recorded pin.
    local stale=false
    _pin_is_stale && stale=true
    # `|| true`: con pipefail, un pacman -Q de un paquete que no está (equipo recién instalado) cortaba el
    # script en silencio.
    expected="$(basename "$(cd "$pkgdir" && makepkg --packagelist 2>/dev/null | head -1 || true)")"
    have="$(pacman -Q illogical-impulse-quickshell-git 2>/dev/null | awk '{print $2}' || true)"
    if [[ $force == false && $stale == false && -n "$have" && "$expected" == *"-$have-"* ]]; then
        if _abi_ok; then
            echo "$pinned" >"$CACHE_DIR/$_PIN_FILE_REL"
            success "Already at ${pinned:0:8} (installed $have) — nothing to build."
            return 0
        fi
        warn "Installed build matches the pin but does not load against the current Qt."
        warn "Rebuilding it against qt6-base $(pacman -Q qt6-base 2>/dev/null | awk '{print $2}')."
    fi

    # A package already built for this pkgrel *after* the last Qt bump is byte
    # for byte what a rebuild would produce. Installing it turns a ~40 minute Qt
    # compile into a few seconds, which is the difference between a restore that
    # is worth doing and one that gets skipped.
    cached="$pkgdir/$expected"
    if [[ $force == false && $stale == false ]] && _prebuilt_is_current "$cached"; then
        info "Reusing the cached build: $expected (newer than qt6-base)"
        if sudo pacman -U --noconfirm "$cached"; then
            echo "$pinned" >"$CACHE_DIR/$_PIN_FILE_REL"
            if _abi_ok; then
                success "quickshell pinned at ${pinned:0:8} (from cache, no rebuild)"
                info "Restart the shell to pick it up:  qs -c ii"
                return 0
            fi
            warn "The cached build does not load either — falling back to a rebuild."
        else
            warn "Installing the cached build failed — falling back to a rebuild."
        fi
    fi

    # The metapackage declares conflicts=(quickshell quickshell-git), so the AUR
    # build has to be removed before this one can be installed. Build first and
    # swap at the end: there is usually no cached package to roll back to, so a
    # build that fails after the removal would leave the desktop with no shell.
    info "Building illogical-impulse-quickshell-git (the running shell is untouched)"
    ( cd "$pkgdir" && makepkg -Afs --noconfirm )

    local built
    built="$(cd "$pkgdir" && makepkg --packagelist 2>/dev/null | head -1)"
    if [[ -z "$built" || ! -f "$built" ]]; then
        error "Build produced no package. Nothing was changed."
        exit 1
    fi
    success "Built $(basename "$built")"

    # Exact name only: `pacman -Q quickshell-git` also matches our own package,
    # which provides it, and then `-R` fails with "target not found".
    if pacman -Qq 2>/dev/null | grep -qx quickshell-git; then
        info "Removing the unpinned AUR build"
        sudo pacman -Rdd --noconfirm quickshell-git
    fi
    sudo pacman -U --noconfirm "$built"
    echo "$pinned" >"$CACHE_DIR/$_PIN_FILE_REL"

    # makepkg leaves the unpacked quickshell tree and the staged package behind —
    # around 2.5 GB of C++ sources inside the clone. Upstream gitignores them so
    # they never show up in `status`, they just sit there; and they make the
    # clone useless to open in an editor. The built package is kept for reinstalls.
    info "Cleaning the build tree"
    rm -rf "$pkgdir/src" "$pkgdir/pkg" "$pkgdir/quickshell"

    if _abi_ok; then
        success "quickshell pinned at ${pinned:0:8}"
        info "Restart the shell to pick it up:  qs -c ii"
    else
        error "The fresh build still does not load against the current Qt."
        error "Upstream's pinned commit may predate a breaking Qt change; try"
        error "'setup upstream update' to move the pin, then 'deps' again."
        return 1
    fi
}

# Where to open an editor to work on the shell. Prints the config directory, not
# the clone root: the root also holds sdata/, which is where makepkg unpacks a
# couple of gigabytes of quickshell C++ sources during 'deps'.
cmd_path() {
    _require_clone
    echo "$CACHE_DIR/$TRACKED_PREFIX"
}

cmd_status() {
    local commit url
    url="$(_upstream_url)"
    commit="$(_lock_get commit || echo '(none)')"

    echo
    echo -e "  ${_CLR_BOLD}Upstream${_CLR_RST}  $url"
    echo -e "  ${_CLR_BOLD}Locked${_CLR_RST}    ${commit:0:12}"
    echo -e "  ${_CLR_BOLD}Cache${_CLR_RST}     $CACHE_DIR"
    echo

    if [[ ! -d "$CACHE_DIR/.git" ]]; then
        warn "No clone yet. Run 'setup upstream sync'."
        return 0
    fi

    local behind
    behind="$(git -C "$CACHE_DIR" rev-list --count "$commit..origin/main" 2>/dev/null || echo '?')"
    if [[ "$behind" == "0" ]]; then
        success "Up to date with origin/main"
    else
        info "$behind upstream commit(s) not merged yet — run 'setup upstream update'"
    fi

    if git -C "$CACHE_DIR" diff --quiet && git -C "$CACHE_DIR" diff --cached --quiet; then
        success "Clone is clean"
    else
        warn "Clone has uncommitted edits — run 'setup upstream export'"
        git -C "$CACHE_DIR" status --short | sed 's/^/      /'
    fi
    if [[ -d "$MERGE_DIR" ]]; then
        warn "A conflicted update waits in $MERGE_DIR — 'update --finish' or 'update --abort'"
    fi

    if command -v pacman &>/dev/null; then
        local pinned
        pinned="$(_pinned_commit || true)"
        if ! pacman -Qq illogical-impulse-quickshell-git &>/dev/null; then
            warn "quickshell: unpinned AUR build installed — 'yay -Syu' can break the shell"
            warn "            run 'setup upstream deps' to switch to the pinned one"
        elif ! _abi_ok; then
            # Reported before the pin checks: the pin can be perfectly current
            # and the shell still refuse to start, which is the failure mode a
            # green 'installed and current' line used to hide.
            warn "quickshell: installed build does not load against qt6-base $(pacman -Q qt6-base 2>/dev/null | awk '{print $2}')"
            warn "            run 'setup upstream deps' to rebuild it"
        elif _pin_is_stale; then
            warn "quickshell: installed build is older than the pin (${pinned:0:8})"
            warn "            run 'setup upstream deps' to rebuild the runtime"
        elif ! _pin_is_tracked; then
            success "quickshell: pinned build installed (upstream pins ${pinned:0:8})"
            info "            built commit not recorded yet — the next 'deps' starts tracking it"
        else
            success "quickshell: pinned build installed and current (${pinned:0:8})"
        fi
    fi
    echo
}

_usage() {
    cat <<EOF

Usage: setup upstream <subcommand>

    sync              Clone/fetch upstream, check out the locked commit and
                      rebuild the working tree from the overlay
    apply             Rebuild the working tree only (after editing patches)
    update [--to REF] Fetch and merge upstream code. On conflicts the live clone
                      is left alone and the merge waits in <clone>-merge;
                      resolve it there, then 'update --finish' (or '--abort')
    export            Regenerate overlay/ and upstream.lock from the clone
    deps [--force]    Install quickshell at the commit upstream pins (needs sudo).
                      Reuses a cached build when one is newer than qt6-base;
                      --force always rebuilds from source
    status            Show lock, drift, pending changes and runtime health

'update' and 'deps' are separate on purpose: update only rewrites files and
needs no root, while deps installs a Qt package and does. They are related
though — an update can move the quickshell pin, so update and status both say
when deps needs rerunning.

Two things make the runtime stale, and both are reported the same way:
  - the pin moved       an update brought a new _commit in the PKGBUILD
  - Qt moved underneath a qt6-base bump breaks the build without touching the
                        pin, since quickshell links Qt's private API

Typical update:
    setup upstream update
    # on conflicts: fix them in <clone>-merge, 'git merge --continue' there, then
    setup upstream update --finish
    setup upstream export
    git add overlay && git commit
    setup upstream deps      # only if update or status asked for it

EOF
}

case "${1:-}" in
    path)   shift; cmd_path   "$@" ;;
    sync)   shift; cmd_sync   "$@" ;;
    apply)  shift; cmd_apply  "$@" ;;
    update) shift; cmd_update "$@" ;;
    export) shift; cmd_export "$@" ;;
    deps)   shift; cmd_deps   "$@" ;;
    status) shift; cmd_status "$@" ;;
    -h|--help|help|"") _usage ;;
    *) error "Unknown subcommand: $1"; _usage; exit 1 ;;
esac
