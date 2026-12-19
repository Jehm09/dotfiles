#!/usr/bin/env bash
# Fallback for Super+Shift+A when quickshell isn't running.
# uguu.se, the host this used for lens.google.com/uploadbyurl, no longer resolves, so let the
# browser upload the snip to Google Lens itself (same helper as the ii region selector).
lens="$(dirname "$(readlink -f "$0")")/lens-search.sh"
img=$(mktemp --suffix=.png)
grim -g "$(slurp)" "$img" && bash "$lens" "$img"
rm -f "$img"
