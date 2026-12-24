#!/usr/bin/env bash
# Updates the shell: git pull of the dotfiles repo and, if its code changed (or the binary is missing), rebuilds shellctl.
# Runs apart from the shell (services/ShellRepo.qml launches it with setsid): new files reload it and the reload
# kills its processes. Progress goes to a JSON (state, steps, last log line) the shell reads.
# Usage: shell-update.sh <shell folder> <state file> <log> <expected commits>
set -u
shell_dir="$1" state="$2" log="$3" expected="${4:-0}"
started=$(date +%s%3N)
steps='["download"]' step=0 commits=0 built=false

write() {   # write <running|ok|error> [mensaje]
    jq -n --arg state "$1" --arg message "${2:-}" --argjson steps "$steps" --argjson step "$step" \
        --argjson started "$started" --argjson expected "$expected" --argjson commits "$commits" --argjson built "$built" \
        --arg last "$(grep -v '^\s*$' "$log" 2>/dev/null | tail -n 1 | sed 's/^\s*//' | cut -c1-200)" --argjson pid $$ \
        '{state: $state, message: $message, steps: $steps, step: $step, started: $started, expected: $expected,
          commits: $commits, built: $built, last: $last, pid: $pid, log: $ENV.LOG}' >"$state.tmp" && mv "$state.tmp" "$state"
}
export LOG="$log"

# Runs a command with its output to the log and refreshes the state every second (the last line goes to the card)
run() {
    "$@" >>"$log" 2>&1 &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do write running; sleep 1; done
    wait "$pid"
}

: >"$log"
cd "$shell_dir" || { write error "Couldn't update: $shell_dir doesn't exist"; exit 1; }
# shellctl is rebuilt if its code changed (what the last revision brought) or the binary is missing
needs_build() { ! git diff --quiet "$1" "$2" -- tools/shellctl 2>/dev/null || [[ ! -x tools/shellctl/target/release/shellctl ]]; }
needs_build HEAD '@{u}' && steps='["download","build"]'
write running
old=$(git rev-parse HEAD)
if ! run git pull --ff-only; then
    # git explains on the first fatal:/error: line (the following ones are generic hints)
    reason=$(grep -m1 -E '^(fatal|error): ' "$log" | sed -E 's/^(fatal|error): //')
    write error "Couldn't update: ${reason:-$(grep -v '^\s*$' "$log" | tail -n 1)}"
    exit 1
fi
commits=$(git rev-list --count "$old"..HEAD)
done_msg="Updated: $commits commit$([[ $commits == 1 ]] || echo s) pulled"

steps='["download"]'
if needs_build "$old" HEAD; then
    steps='["download","build"]' step=1
    if ! command -v cargo >/dev/null; then
        write error "$done_msg, but shellctl needs rebuilding and Rust isn't installed (sudo pacman -S rust)"
        exit 1
    fi
    if ! run cargo build --release --manifest-path tools/shellctl/Cargo.toml; then
        write error "$done_msg, but shellctl didn't compile: $(grep -E '^error' "$log" | tail -n 1)"
        exit 1
    fi
    built=true done_msg+=" · shellctl rebuilt"
fi
step=$(jq length <<<"$steps")
write ok "$done_msg"
