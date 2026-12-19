#!/usr/bin/env bash
# Abre Settings del shell (Super+I). Si ya estaba abierta en otro workspace o monitor, el shell la trae al
# actual. $1 = página opcional; acepta también los nombres de ii (SoundConfig → sound).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
page=$(printf '%s' "${1:-}" | sed 's/Config$//' | tr '[:upper:]' '[:lower:]')
exec qs -p "$here/../.." ipc call settings open "$page"
