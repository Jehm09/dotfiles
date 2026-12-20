.pragma library
// Settings → Lighting: efectos y color de cada LED en el tiempo, para las vistas previas (igual que mockup 10)

var FX = [["static", "circle", "Static"], ["breathing", "air", "Breathing"], ["cycle", "autorenew", "Color cycle"],
          ["rainbow", "looks", "Rainbow wave"], ["wallpaper", "wallpaper", "Match wallpaper"], ["temp", "thermostat", "CPU temp"],
          ["spectrum", "graphic_eq", "Gradient"], ["spin", "cyclone", "Spin"],
          // El resto de efectos del hub (OpenLinkHub); placa y RAM usan el más parecido que traen
          ["marquee", "more_horiz", "Marquee"], ["spinner", "progress_activity", "Spinner"], ["arc", "line_curve", "Arc"],
          ["wave", "waves", "Wave"], ["rain", "water_drop", "Rain"],
          ["storm", "thunderstorm", "Storm"], ["flickering", "flare", "Flicker"], ["watercolor", "brush", "Watercolor"],
          ["nebula", "blur_on", "Nebula"], ["colorwarp", "shuffle", "Color warp"], ["pastel", "gradient", "Pastel rainbow"],
          ["spiral", "cyclone", "Spiral rainbow"], ["pastelspiral", "filter_vintage", "Pastel spiral"], ["rotator", "rotate_right", "Rotator"],
          ["rotarystack", "stacks", "Rotary stack"], ["sequential", "linear_scale", "Sequential"], ["circleshift", "donut_large", "Circle shift"],
          ["colorpulse", "favorite", "Color pulse"], ["liquid", "water_drop", "Liquid temp"],
          ["off", "power_settings_new", "Off"]];
var PRESETS = ["#ffffff", "#ff2a2a", "#ff8a1e", "#ffd21e", "#3cff6e", "#1ee6ff", "#2a5bff", "#b23cff", "#ff3cc8"];
var PRESET_NAMES = ["White", "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink"];
var COLOR_FX = ["static", "breathing", "spectrum", "spin", "marquee", "spinner", "arc", "wave", "rain", "storm", "flickering",
                "rotarystack", "sequential", "circleshift", "colorpulse"];
var SPEED_FX = ["breathing", "cycle", "rainbow", "spectrum", "spin", "marquee", "spinner", "arc", "wave", "rain", "flickering",
                "watercolor", "nebula", "colorwarp", "pastel", "spiral", "pastelspiral", "rotator", "rotarystack", "sequential", "circleshift", "colorpulse"];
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
    // Igual que en el hardware: el color va y viene ±50° (spectrum); una luz que da la vuelta (spin)
    if (fx === "spectrum") return hsl(Math.max(0, c.hslHue) * 360 + 50 * Math.sin(t * sp), 0.85, 0.6);
    if (["watercolor", "nebula", "colorwarp", "rotator", "pastel", "spiral", "pastelspiral"].indexOf(fx) >= 0) return hsl(t * 40 * sp, 0.9, 0.58);
    if (fx === "colorpulse") return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 0.08 + 0.48 * (0.5 + 0.5 * Math.sin(t * sp * 2)), 1);
    if (fx === "liquid") return led("temp", color, i, n, t * 0.4, speed, wp);
    if (fx === "spin") return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 0.06 + 0.5 * Math.pow(Math.max(0, Math.cos(t * sp * 2 * Math.PI / 2.5 - i * 2 * Math.PI / n)), 3), 1);
    return color;
}

// ---- Ventiladores y bomba LINK: el color de cada LED del aro tal como lo calcula OpenLinkHub con lo que le manda
// lighting.py (olh_effect): mismos perfiles, mismas paradas y mismos tiempos (segundos acotados a 1–10)
var WHEEL = ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff"];
function secs(x) { return Math.max(1, Math.min(10, x)); }
function mix(a, b, f) { return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1); }
function hueShift(color, deg) { var c = Qt.color(color); return Qt.hsla((((Math.max(0, c.hslHue) * 360 + deg) % 360) + 360) % 360 / 360, c.hslSaturation, c.hslLightness, 1); }
// Perfil gradient: paradas repartidas en el tiempo, de la última vuelve a la primera
function stops(list, p) {
    var n = list.length, x = (p % 1) * n, i = Math.floor(x);
    return mix(Qt.color(list[i % n]), Qt.color(list[(i + 1) % n]), x - i);
}
// Perfil rainbow: rojo → amarillo → verde → cian → azul → rojo
function rainbowAt(p) { return stops(["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff"], p); }
// fx, color: el look; k de K: LED del aro; t: segundos; speed 1-100; wp: colores del fondo
// Pseudoazar estable (mismo valor para el mismo LED y momento): imita los efectos al azar del hub
function noise(a, b) { var x = Math.sin(a * 12.9898 + b * 78.233) * 43758.5453; return x - Math.floor(x); }
var PASTEL = ["#f4fdff", "#ffdaf7", "#ff8ce6", "#fe60db", "#ff11ce", "#fe1cce", "#ff6ae1", "#ffb8f1", "#ffe6f8", "#ffffcb",
              "#ffff9b", "#ffff50", "#ffff21", "#d8fa34", "#a1f477", "#69edb9", "#0ed0fa", "#25d2ff", "#72e3ff", "#9febfd"];
function hsv(h, s, v) { return Qt.hsva((((h % 360) + 360) % 360) / 360, s, v, 1); }
function scale(c, f) { return Qt.rgba(c.r * f, c.g * f, c.b * f, 1); }
// Como lighting.py: más efectos con sus segundos al 45% de velocidad y el color final
var MORE = { marquee: [5, "same"], spinner: [1, "same"], arc: [2, "near"], wave: [5, "same"], rain: [2, "near"],
             storm: [4, "white"], flickering: [1, "same"], watercolor: [8, "same"], nebula: [5, "same"], colorwarp: [3, "same"],
             pastel: [4, "same"], spiral: [2, "same"], pastelspiral: [2, "same"], rotator: [5, "same"], rotarystack: [5, "near"],
             sequential: [5, "black"], circleshift: [5, "far"], colorpulse: [2, "black"] };
function ring(fx, color, k, K, t, speed, wp, fan) {
    var sp = 0.2 + speed / 40, c = Qt.color(color), dark = Qt.color(OFF);
    if (fx === "off") return OFF;
    if (fx === "static") return color;
    if (fx === "wallpaper") return wp[0];
    if (fx === "breathing") {          // colorshift: del color a apagado y de vuelta
        var cyc = t / secs(Math.PI / (2 * sp)), f = cyc % 1;
        return mix(c, dark, Math.floor(cyc) % 2 ? 1 - f : f);
    }
    if (fx === "cycle") return stops(WHEEL, t / secs(9 / sp));                    // todos del mismo color
    if (fx === "rainbow") return rainbowAt(k / K + t / secs(6 / sp));            // el arcoíris gira en cada aro
    if (fx === "spectrum") return stops([color, hueShift(color, 50), color, hueShift(color, -50)], t / secs(2 * Math.PI / sp));
    if (fx === "spin") {               // circle: un punto que brilla y da la vuelta a cada aro, el resto apagado
        var p = (t / secs(2.5 / sp)) % 1, d = Math.abs(p - k / K);
        if (d > 0.5) d = 1 - d;
        return mix(dark, c, Math.max(0, Math.cos(d * Math.PI * 6)));
    }
    if (MORE[fx]) return more(fx, c, dark, k, K, t, sp, fan || 0);
    if (fx === "liquid") return led("temp", color, 0, 1, t * 0.4, speed, wp);
    return led(fx, color, 0, 1, t, speed, wp);
}

// Los ventiladores QX tienen 34 LEDs: los efectos que avanzan LED por LED se calculan sobre 34 y se muestran en K
function more(fx, c, dark, k, K, t, sp, fan) {
    var S = secs(MORE[fx][0] * 1.325 / sp), e = MORE[fx][1], L = 34, i = Math.floor(k * L / K), p = (t / S) % 1;
    var c2 = e === "black" ? dark : e === "white" ? Qt.color("#ffffff") : e === "near" ? hueShift(c, 40) : e === "far" ? hueShift(c, 90) : c;
    var d, f;
    switch (fx) {
    case "marquee": return ((i + Math.floor(p * 4)) % 4) < 2 ? c : dark;                 // bloques de 2 encendidos y 2 apagados
    case "spinner": return i === Math.floor(p * L) ? c : dark;                            // un solo LED dando la vuelta
    case "arc":                                                                           // un arco que recorre el aro
        d = Math.abs(k / K - p); if (d > 0.5) d = 1 - d;
        f = d >= 0.23 ? 0 : 0.5 * (1 + Math.cos(Math.PI * d / 0.23));
        return mix(dark, mix(c, c2, 0.5 + 0.5 * Math.sin(2 * Math.PI * (t / (4 * S) + k / K))), 0.02 + f * 0.98);
    case "wave":                                                                          // ondas que avanzan
        f = 0.5 * (1 + Math.sin(2 * Math.PI * (t * 10 / S + i) / S));
        return mix(dark, c, f);
    case "rain":                                                                          // gotas que se apagan
        var step = 0.115 / 0.5, life = 0.55 / Math.sqrt(0.5), best = 0, col = c, slot = Math.floor(t / step);
        for (var back = 0; back < 6; back++) {
            var sl = slot - back;
            if (noise(sl, i + 1) > 0.18) continue;
            var age = t - (sl * step + noise(sl + 7, i) * step);
            if (age < 0 || age > life) continue;
            var it = Math.pow(1 - age / life, 1.9);
            if (it > best) { best = it; col = age / life < 0.5 ? c : c2; }
        }
        return mix(dark, col, best);
    case "storm": return noise(i, Math.floor(t * 12)) < 0.01 ? c2 : c;                    // relámpagos sueltos
    case "flickering": return noise(i, Math.floor(t * 20)) < 1 / (L * S) * 6 ? dark : c;  // un LED que se apaga a ratos
    case "watercolor": return hsv((k / K + t / S * 4) * 360, 0.4, 1);
    case "nebula":
        f = (Math.sin(2 * Math.PI * (k / K + t / (S * 5))) + 1) / 2;
        var h = f < 0.45 ? 220 + 80 * f / 0.45 : f < 0.75 ? 300 - 120 * (f - 0.45) / 0.3 : 180 + 40 * (f - 0.75) / 0.25;
        return hsv(h, 0.9, (f < 0.45 ? 0.4 + 0.5 * f : f < 0.75 ? 0.6 : 0.5) * 0.6);    // es tenue a propósito
    case "colorwarp":                                                                     // cada ventilador pasa a otro color al azar
        var cy = Math.floor(t / S);
        return mix(hsv(noise(cy, fan) * 360, 1, 1), hsv(noise(cy + 1, fan) * 360, 1, 1), p);
    case "pastel": return stops(PASTEL, k / K + t / S);
    case "spiral": return rainbowAt(t / S + k * 3 / K);
    case "pastelspiral": return stops(PASTEL, t / S + k * 3 / K);
    case "rotator": return hsv(t * 1000 / S / 2 + i * 5, 1, 1);
    case "rotarystack":                                                                   // un rotor que va dejando una pila
        var cyc = Math.floor(t / S) % (L + 1), trail = Math.min(cyc, L), rotor = Math.floor(p * (L - trail));
        return i >= L - trail ? c2 : i <= rotor ? c : dark;
    case "sequential":                                                                    // se llena de un color y después del otro
        var n = Math.floor(t / S), cur = n % 2 ? c2 : c, prev = n % 2 ? c : (n > 0 ? c2 : dark);
        return i <= Math.floor(p * L) ? cur : prev;
    case "circleshift":
        d = Math.abs(k / K - p); if (d > 0.5) d = 1 - d;
        return mix(dark, mix(c, c2, k / K), Math.max(0, Math.cos(d * Math.PI * 6)));
    case "colorpulse": return mix(c, c2, p);                                              // del color a apagado y salta de vuelta
    }
    return c;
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
