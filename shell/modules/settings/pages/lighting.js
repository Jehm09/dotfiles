.pragma library
// Settings → Lighting: efectos y color de cada LED en el tiempo, para las vistas previas (igual que mockup 10)

var FX = [["static", "circle", "Static"], ["breathing", "air", "Breathing"], ["cycle", "autorenew", "Color cycle"],
          ["rainbow", "looks", "Rainbow wave"], ["wallpaper", "wallpaper", "Match wallpaper"], ["temp", "thermostat", "Temperature"],
          ["spectrum", "graphic_eq", "Gradient"], ["off", "power_settings_new", "Off"]];
var PRESETS = ["#ffffff", "#ff2a2a", "#ff8a1e", "#ffd21e", "#3cff6e", "#1ee6ff", "#2a5bff", "#b23cff", "#ff3cc8"];
var COLOR_FX = ["static", "breathing", "spectrum"];
var SPEED_FX = ["breathing", "cycle", "rainbow", "spectrum"];
var OFF = "#16161c";

function hsl(h, s, l) { return Qt.hsla(((h % 360) + 360) % 360 / 360, s, l, 1); }

// fx, color: el look; i de n: posición del LED; t: segundos; speed 1-100; wp: colores del fondo
function led(fx, color, i, n, t, speed, wp) {
    var sp = 0.2 + speed / 40;
    if (fx === "off") return OFF;
    if (fx === "static") return color;
    var c = Qt.color(color);
    if (fx === "breathing") return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 0.08 + 0.48 * (0.5 + 0.5 * Math.sin(t * sp * 2)), 1);
    if (fx === "cycle") return hsl(t * 40 * sp, 0.9, 0.58);
    if (fx === "rainbow") return hsl(t * 60 * sp + i * 360 / n, 0.95, 0.58);
    if (fx === "wallpaper") return wp[0];
    if (fx === "temp") { var deg = 48 + 12 * Math.sin(t * 0.4); return hsl(220 - (deg - 40) * 5.5, 0.85, 0.58); }
    if (fx === "spectrum") return hsl(Math.max(0, c.hslHue) * 360 + i * 50 / n, 0.85, 0.6);
    return color;
}

// Lugares de la cadena LINK según cuántos ventiladores hay por lado
var SIDES = [["top", "Top", 3], ["front", "Front", 3], ["rear", "Rear", 1], ["bottom", "Bottom", 3], ["side", "Side", 3]];
function slots(layout) {
    var out = [];
    for (var s = 0; s < SIDES.length; s++)
        for (var i = 1; i <= (layout[SIDES[s][0]] || 0); i++) out.push(SIDES[s][0] + "-" + i);
    out.push("pump");
    return out;
}
function slotName(v) {
    if (!v) return "Not placed";
    if (v === "pump") return "Pump";
    var p = v.split("-");
    return p[0].charAt(0).toUpperCase() + p[0].slice(1) + " " + p[1];
}
