#!/usr/bin/env bash
# Timings of the last switchwall.sh run: ms since start and (+ms) per step (see _t in switchwall.sh)
f="${XDG_RUNTIME_DIR:-/tmp}/switchwall-trace.log"
[[ -f "$f" ]] || { echo "No runs yet"; exit 0; }
awk 'NR == 1 { t0 = $1; prev = $1 }
     { t = $1; $1 = ""; printf "%6.0f ms  (+%4.0f)%s\n", (t - t0) * 1000, (t - prev) * 1000, $0; prev = t }' "$f"
