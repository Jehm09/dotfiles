.pragma library
// Settings → Lighting: effects and each LED's color over time, for the previews

var FX = [["static", "circle", "Static"], ["breathing", "air", "Breathing"], ["cycle", "autorenew", "Color cycle"],
          ["rainbow", "looks", "Rainbow wave"], ["wallpaper", "wallpaper", "Match wallpaper"], ["temp", "thermostat", "CPU temp"],
          ["spectrum", "graphic_eq", "Gradient"], ["spin", "cyclone", "Spin"],
          // Per fan (OpenLinkHub per-LED profile): per the Layout, and Music with what's playing (cava)
          ["split", "splitscreen", "Split"], ["fade", "blur_linear", "Fade across"], ["music", "music_note", "Music"],
          // The hub's other effects (OpenLinkHub); board and RAM use the closest one they have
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
                "rotarystack", "sequential", "circleshift", "colorpulse", "split", "fade", "music"];
// The ones using a second color (when not chosen: the usual one, see second); Gradient up to 4
var TWO_FX = ["breathing", "spectrum", "spin", "marquee", "spinner", "arc", "wave", "rain", "storm", "rotarystack",
              "sequential", "circleshift", "colorpulse", "split", "fade", "music"];
function colorCount(fx) { return fx === "spectrum" ? 4 : TWO_FX.indexOf(fx) >= 0 ? 2 : COLOR_FX.indexOf(fx) >= 0 ? 1 : 0; }
// Pairs that go well together (Colors → Pairs); "wp" = wallpaper primary and secondary
var PAIRS = [["Synthwave", "#1ee6ff", "#b23cff"], ["Fire", "#ff8a1e", "#ff2a2a"], ["Ice", "#2a5bff", "#ffffff"],
             ["Aurora", "#3cff6e", "#1ee6ff"], ["Neon", "#ff3cc8", "#2a5bff"], ["Royal", "#ffd21e", "#b23cff"],
             ["From your wallpaper", "wp:0", "wp:1"]];
var SPEED_FX = ["music", "breathing", "cycle", "rainbow", "spectrum", "spin", "marquee", "spinner", "arc", "wave", "rain", "flickering",
                "watercolor", "nebula", "colorwarp", "pastel", "spiral", "pastelspiral", "rotator", "rotarystack", "sequential", "circleshift", "colorpulse"];
var OFF = "#16161c";

function hsl(h, s, l) { return Qt.hsla(((h % 360) + 360) % 360 / 360, s, l, 1); }

// fx, color: the look; i of n: LED position; t: seconds; speed 1-100; wp: wallpaper colors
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
    // Same as the hardware: the color goes back and forth ±50° (spectrum); a light going around (spin)
    if (fx === "spectrum") return hsl(Math.max(0, c.hslHue) * 360 + 50 * Math.sin(t * sp), 0.85, 0.6);
    if (["watercolor", "nebula", "colorwarp", "rotator", "pastel", "spiral", "pastelspiral"].indexOf(fx) >= 0) return hsl(t * 40 * sp, 0.9, 0.58);
    if (fx === "colorpulse") return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 0.08 + 0.48 * (0.5 + 0.5 * Math.sin(t * sp * 2)), 1);
    if (fx === "liquid") return led("temp", color, i, n, t * 0.4, speed, wp);
    if (fx === "spin") return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 0.06 + 0.5 * Math.pow(Math.max(0, Math.cos(t * sp * 2 * Math.PI / 2.5 - i * 2 * Math.PI / n)), 3), 1);
    return color;
}

// ---- LINK fans and pump: each ring LED's color as OpenLinkHub computes it from what
// lighting.py sends (olh_effect): same profiles, same stops and same timings (seconds clamped to 1–10)
var WHEEL = ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff"];
function secs(x) { return Math.max(1, Math.min(10, x)); }
function mix(a, b, f) { return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1); }
function hueShift(color, deg) { var c = Qt.color(color); return Qt.hsla((((Math.max(0, c.hslHue) * 360 + deg) % 360) + 360) % 360 / 360, c.hslSaturation, c.hslLightness, 1); }
// gradient profile: stops spread over time, from the last one back to the first
function stops(list, p) {
    var n = list.length, x = (p % 1) * n, i = Math.floor(x);
    return mix(Qt.color(list[i % n]), Qt.color(list[(i + 1) % n]), x - i);
}
// Perfil rainbow: rojo → amarillo → verde → cian → azul → rojo
function rainbowAt(p) { return stops(["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff"], p); }
// fx, color: the look; k of K: ring LED; t: seconds; speed 1-100; wp: wallpaper colors
// Stable pseudo-random (same value for the same LED and moment): mimics the hub's random effects
function noise(a, b) { var x = Math.sin(a * 12.9898 + b * 78.233) * 43758.5453; return x - Math.floor(x); }
var PASTEL = ["#f4fdff", "#ffdaf7", "#ff8ce6", "#fe60db", "#ff11ce", "#fe1cce", "#ff6ae1", "#ffb8f1", "#ffe6f8", "#ffffcb",
              "#ffff9b", "#ffff50", "#ffff21", "#d8fa34", "#a1f477", "#69edb9", "#0ed0fa", "#25d2ff", "#72e3ff", "#9febfd"];
function hsv(h, s, v) { return Qt.hsva((((h % 360) + 360) % 360) / 360, s, v, 1); }
function scale(c, f) { return Qt.rgba(c.r * f, c.g * f, c.b * f, 1); }
// Like lighting.py: more effects with their seconds at 45% speed and the final color
var MORE = { marquee: [5, "same"], spinner: [1, "same"], arc: [2, "near"], wave: [5, "same"], rain: [2, "near"],
             storm: [4, "white"], flickering: [1, "same"], watercolor: [8, "same"], nebula: [5, "same"], colorwarp: [3, "same"],
             pastel: [4, "same"], spiral: [2, "same"], pastelspiral: [2, "same"], rotator: [5, "same"], rotarystack: [5, "near"],
             sequential: [5, "black"], circleshift: [5, "far"], colorpulse: [2, "black"] };
// look: { fx, color, color2 ("" = automatic), stops (Gradient colors 3 and 4), pos (0 bottom – 1 top),
// group (0 intake · 1 exhaust), level (Music, 0–1) }
function ring(look, k, K, t, speed, wp, fan) {
    var fx = look.fx, color = look.color, sp = 0.2 + speed / 40, c = Qt.color(color), dark = Qt.color(OFF);
    var two = look.color2 ? Qt.color(look.color2) : null;
    if (fx === "off") return OFF;
    if (fx === "static") return color;
    if (fx === "wallpaper") return wp[0];
    if (fx === "breathing") {          // colorshift: from the color to the second one (or to off) and back
        var cyc = t / secs(Math.PI / (2 * sp)), f = cyc % 1;
        return mix(c, two || dark, Math.floor(cyc) % 2 ? 1 - f : f);
    }
    if (fx === "cycle") return stops(WHEEL, t / secs(9 / sp));                    // all the same color
    if (fx === "rainbow") return rainbowAt(k / K + t / secs(6 / sp));            // the rainbow spins on each ring
    if (fx === "spectrum") return stops(gradient(look), t / secs(2 * Math.PI / sp));
    if (fx === "spin") {               // circle: a dot going around; its color goes from 1 to 2 around the ring
        var p = (t / secs(2.5 / sp)) % 1, d = Math.abs(p - k / K);
        if (d > 0.5) d = 1 - d;
        return mix(dark, two ? mix(c, two, k / K) : c, Math.max(0, Math.cos(d * Math.PI * 6)));
    }
    if (fx === "split") return (look.group || 0) ? (two || hueShift(c, 180)) : c;
    if (fx === "fade") return mix(c, two || hueShift(c, 90), look.pos === undefined ? 0.5 : look.pos);
    if (fx === "music") {              // with what's playing: dim at 1, beats push it toward 2
        var lv = look.level === undefined ? 0.5 + 0.5 * Math.sin(t * 6) * Math.sin(t * 2.3) : look.level;
        return mix(scale(c, 0.25), two || c, Math.max(0, Math.min(1, lv)));
    }
    if (MORE[fx]) return more(fx, c, dark, k, K, t, sp, fan || 0, two);
    if (fx === "liquid") return led("temp", color, 0, 1, t * 0.4, speed, wp);
    return led(fx, color, 0, 1, t, speed, wp);
}
// Gradient stops: the chosen ones (1–4) or, without a second color, the color going back and forth ±50°
function gradient(look) {
    if (!look.color2) return [look.color, hueShift(look.color, 50), look.color, hueShift(look.color, -50)];
    return [look.color, look.color2].concat((look.stops || []).filter(function (x) { return !!x; }));
}

// QX fans have 34 LEDs: effects that step LED by LED are computed over 34 and shown in K
function more(fx, c, dark, k, K, t, sp, fan, two) {
    var S = secs(MORE[fx][0] * 1.325 / sp), e = MORE[fx][1], L = 34, i = Math.floor(k * L / K), p = (t / S) % 1;
    var c2 = two ? two : e === "black" ? dark : e === "white" ? Qt.color("#ffffff") : e === "near" ? hueShift(c, 40) : e === "far" ? hueShift(c, 90) : c;
    // With a second color chosen, OpenLinkHub goes from 1 to 2 (by time or position on the ring)
    if (two && fx === "marquee") return ((i + Math.floor(p * 4)) % 4) < 2 ? mix(c, two, p) : dark;
    if (two && fx === "spinner") return i === Math.floor(p * L) ? mix(c, two, p) : dark;
    if (two && fx === "wave") return mix(c, two, 0.5 * (1 + Math.sin(2 * Math.PI * (t * 10 / S + i) / S)));
    var d, f;
    switch (fx) {
    case "marquee": return ((i + Math.floor(p * 4)) % 4) < 2 ? c : dark;                 // blocks of 2 on and 2 off
    case "spinner": return i === Math.floor(p * L) ? c : dark;                            // a single LED going around
    case "arc":                                                                           // an arc running around the ring
        d = Math.abs(k / K - p); if (d > 0.5) d = 1 - d;
        f = d >= 0.23 ? 0 : 0.5 * (1 + Math.cos(Math.PI * d / 0.23));
        return mix(dark, mix(c, c2, 0.5 + 0.5 * Math.sin(2 * Math.PI * (t / (4 * S) + k / K))), 0.02 + f * 0.98);
    case "wave":                                                                          // advancing waves
        f = 0.5 * (1 + Math.sin(2 * Math.PI * (t * 10 / S + i) / S));
        return mix(dark, c, f);
    case "rain":                                                                          // drops that fade out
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
    case "storm": return noise(i, Math.floor(t * 12)) < 0.01 ? c2 : c;                    // scattered lightning
    case "flickering": return noise(i, Math.floor(t * 20)) < 1 / (L * S) * 6 ? dark : c;  // a LED that goes off now and then
    case "watercolor": return hsv((k / K + t / S * 4) * 360, 0.4, 1);
    case "nebula":
        f = (Math.sin(2 * Math.PI * (k / K + t / (S * 5))) + 1) / 2;
        var h = f < 0.45 ? 220 + 80 * f / 0.45 : f < 0.75 ? 300 - 120 * (f - 0.45) / 0.3 : 180 + 40 * (f - 0.75) / 0.25;
        return hsv(h, 0.9, (f < 0.45 ? 0.4 + 0.5 * f : f < 0.75 ? 0.6 : 0.5) * 0.6);    // dim on purpose
    case "colorwarp":                                                                     // each fan moves to another random color
        var cy = Math.floor(t / S);
        return mix(hsv(noise(cy, fan) * 360, 1, 1), hsv(noise(cy + 1, fan) * 360, 1, 1), p);
    case "pastel": return stops(PASTEL, k / K + t / S);
    case "spiral": return rainbowAt(t / S + k * 3 / K);
    case "pastelspiral": return stops(PASTEL, t / S + k * 3 / K);
    case "rotator": return hsv(t * 1000 / S / 2 + i * 5, 1, 1);
    case "rotarystack":                                                                   // a rotor leaving a stack behind
        var cyc = Math.floor(t / S) % (L + 1), trail = Math.min(cyc, L), rotor = Math.floor(p * (L - trail));
        return i >= L - trail ? c2 : i <= rotor ? c : dark;
    case "sequential":                                                                    // fills with one color, then the other
        var n = Math.floor(t / S), cur = n % 2 ? c2 : c, prev = n % 2 ? c : (n > 0 ? c2 : dark);
        return i <= Math.floor(p * L) ? cur : prev;
    case "circleshift":
        d = Math.abs(k / K - p); if (d > 0.5) d = 1 - d;
        return mix(dark, mix(c, c2, k / K), Math.max(0, Math.cos(d * Math.PI * 6)));
    case "colorpulse": return mix(c, c2, p);                                              // from the color to off and jumps back
    }
    return c;
}

// LINK chain spots by how many fans there are per side
var SIDES = [["top", "Top", 3], ["front", "Front", 3], ["rear", "Rear", 1], ["bottom", "Bottom", 3], ["side", "Side", 3]];
function slots(layout) {
    var out = [];
    for (var s = 0; s < SIDES.length; s++)
        for (var i = 1; i <= (layout[SIDES[s][0]] || 0); i++) out.push(SIDES[s][0] + "-" + i);
    out.push("pump");
    return out;
}
// Where a spot is in the case: pos 0 (bottom) – 1 (top); group 0 = air intake (front, bottom, side) · 1 = exhaust
// (top, rear). Same as lighting.py (place) for Split and Fade across
function place(slot, layout) {
    if (!slot || slot === "pump") return { pos: 0.5, group: 0 };
    var p = slot.split("-"), side = p[0], i = Number(p[1]) || 1, n = (layout || {})[side] || 1;
    if (side === "top") return { pos: 1, group: 1 };
    if (side === "rear") return { pos: 0.8, group: 1 };
    if (side === "front") return { pos: n > 1 ? 0.85 - 0.7 * (i - 1) / (n - 1) : 0.5, group: 0 };
    if (side === "bottom") return { pos: 0, group: 0 };
    return { pos: 0.5, group: 0 };
}
function slotName(v) {
    if (!v) return "Not placed";
    if (v === "pump") return "Pump";
    var p = v.split("-");
    return p[0].charAt(0).toUpperCase() + p[0].slice(1) + " " + p[1];
}
