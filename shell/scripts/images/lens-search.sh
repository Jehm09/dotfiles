#!/usr/bin/env bash
# Searches an image with Google Lens in the default browser.
#   lens-search.sh <image>
# The browser itself has to upload the image (Lens ties results to the uploader; a curl upload
# opens without the photo): builds a page with the image inside that posts it to Lens as a form on load.
# It's visible while uploading, so it follows dark mode. PNG, not JPEG: smaller for UI screenshots.
set -euo pipefail

img=${1:?usage: lens-search.sh <image>}
[[ -s $img ]] || { echo "lens-search: no image at $img" >&2; exit 1; }

dir=${XDG_RUNTIME_DIR:-/tmp}/ii-lens
mkdir -p "$dir" && chmod 700 "$dir"
find "$dir" -name 'lens-*.html' -mmin +5 -delete 2>/dev/null || true
page=$(mktemp "$dir/lens-XXXXXXXX.html")

{
    printf '%s' '<!doctype html>
<html><head><meta charset="utf-8"><title>Google Lens</title>
<meta name="color-scheme" content="dark light">
<style>
  html, body { height: 100%; margin: 0; }
  body { display: grid; place-items: center; font: 15px system-ui, sans-serif;
         background: #fff; color: #5f6368; }
  @media (prefers-color-scheme: dark) { body { background: #1f1f1f; color: #9aa0a6; } }
  form { display: none; }
</style></head>
<body>
<p>Uploading to Google Lens…</p>
<form id="f" method="POST" enctype="multipart/form-data"><input type="file" name="encoded_image" id="i" hidden></form>
<script>
const b64 = "'
    base64 -w0 "$img"
    printf '%s' '";
const bin = atob(b64);
const bytes = new Uint8Array(bin.length);
for (let k = 0; k < bin.length; k++) bytes[k] = bin.charCodeAt(k);
const dt = new DataTransfer();
dt.items.add(new File([bytes], "image.png", { type: "image/png" }));
document.getElementById("i").files = dt.files;
const form = document.getElementById("f");
form.action = "https://lens.google.com/v3/upload?ep=ccm&s=&st=" + Date.now();
form.submit();
</script>
</body></html>
'
} > "$page"

xdg-open "$page"
# The page carries the capture: deleted once the browser has read it.
setsid -f sh -c 'sleep 60; rm -f "$1"' sh "$page" >/dev/null 2>&1
