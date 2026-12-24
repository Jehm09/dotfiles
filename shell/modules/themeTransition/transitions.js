.pragma library
// Transition styles (appearance.themeTransition). Used by ThemeTransition (whole screen capture) and
// Background (capture of the previous wallpaper when only the wallpaper changes). "fade" animates opacity.

// circle and center use the radius (revealRadius); the rest advance with progress 0→1.
function shaderFor(style) {
    switch (style) {
    case "circle":
    case "center":
        return "circle_reveal.frag.qsb";
    case "dissolve":
    case "wipe":
    case "wave":
    case "blur":
    case "glitch":
        return `${style}.frag.qsb`;
    default: // fade: with a negative radius the circle leaves everything visible and opacity does the rest
        return "circle_reveal.frag.qsb";
    }
}

function usesRadius(style) {
    return style === "circle" || style === "center";
}

// Rectangle covering every screen (wipe and wave cross from one to the other).
function screensBounds(screens) {
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (const s of screens) {
        minX = Math.min(minX, s.x);
        minY = Math.min(minY, s.y);
        maxX = Math.max(maxX, s.x + s.width);
        maxY = Math.max(maxY, s.y + s.height);
    }
    if (minX === Infinity) return { x: 0, y: 0, width: 1, height: 1 };
    return { x: minX, y: minY, width: Math.max(1, maxX - minX), height: Math.max(1, maxY - minY) };
}
