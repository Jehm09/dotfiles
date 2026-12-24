#!/usr/bin/env bash
# After resuming from suspend (NVIDIA), Hyprland doesn't repaint monitors until the mouse moves:
# the lock screen stays frozen on the pre-sleep image. Moving the cursor over each monitor forces a repaint.

nudge_cursor() {
    local original x y
    original=$(hyprctl cursorpos) || return
    hyprctl monitors -j | jq -r '.[] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"' |
        while read -r x y; do
            hyprctl dispatch "hl.dsp.cursor.move({ x = $x, y = $y })" >/dev/null
            hyprctl dispatch "hl.dsp.cursor.move({ x = $((x + 1)), y = $y })" >/dev/null
        done
    x=${original%,*}
    y=${original#*, }
    hyprctl dispatch "hl.dsp.cursor.move({ x = $x, y = $y })" >/dev/null
}

# Hyprland restores DRM outputs a moment after resume; repeat in case the first one comes too early.
for delay in 1 2 4; do
    sleep "$delay"
    nudge_cursor
done
