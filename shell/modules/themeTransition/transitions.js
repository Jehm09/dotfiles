.pragma library
// Estilos de transición (appearance.themeTransition). Los usan ThemeTransition (captura de toda la pantalla) y
// Background (captura del fondo anterior cuando solo cambia el fondo). "fade" anima la opacidad.

// circle y center usan el radio (revealRadius); el resto avanza con progress 0→1.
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
    default: // fade: con el radio en negativo el círculo deja todo visible y la opacidad hace el resto
        return "circle_reveal.frag.qsb";
    }
}

function usesRadius(style) {
    return style === "circle" || style === "center";
}

// Rectángulo que cubre todas las pantallas (barrido y onda cruzan de una a otra).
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
