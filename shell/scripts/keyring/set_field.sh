#!/usr/bin/env bash
# Saves one field of the keyring JSON (shared with ii) without overwriting the others.
# Usage: printf %s value | set_field.sh holidays.apiKey   (empty value = remove the field)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
field="${1:?field path required}"
value="$(cat)"

rc=0
data="$("${SCRIPT_DIR}/try_lookup.sh" 2>/dev/null)" || rc=$?
case $rc in
    0) ;;
    1) data='{}' ;;
    *) echo 'Keyring is locked' >&2; exit 2 ;;
esac

updated="$(jq -c --arg path "$field" --arg value "$value" '
    ($path | split(".")) as $p
    | if $value == "" then delpaths([$p]) else setpath($p; $value) end' <<<"$data")"

# Same attributes ii uses, to replace the entry instead of creating another
printf '%s' "$updated" | secret-tool store --label='illogical-impulse Safe Storage' \
    application illogical-impulse \
    explanation 'For storing API keys and other sensitive information'
