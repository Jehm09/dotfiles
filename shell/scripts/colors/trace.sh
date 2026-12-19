#!/usr/bin/env bash
# Tiempos de la última corrida de switchwall.sh: ms desde el inicio y (+ms) del paso (ver _t en switchwall.sh)
f="${XDG_RUNTIME_DIR:-/tmp}/switchwall-trace.log"
[[ -f "$f" ]] || { echo "Todavía no hay corridas"; exit 0; }
awk 'NR == 1 { t0 = $1; prev = $1 }
     { t = $1; $1 = ""; printf "%6.0f ms  (+%4.0f)%s\n", (t - t0) * 1000, (t - prev) * 1000, $0; prev = t }' "$f"
