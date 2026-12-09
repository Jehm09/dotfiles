#version 440
// Glitch: franjas y bloques que saltan, colores RGB separados, franjas invertidas o teñidas, líneas de barrido,
// y bandas que desaparecen al azar.
// Compilado con: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o glitch.frag.qsb glitch.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0 = se ve todo lo anterior, 1 = ya se fue
    vec2 resolution;  // tamaño de esta captura en px
    vec2 offset;      // su esquina en el espacio de todas las pantallas juntas
    vec2 extent;      // tamaño de todas las pantallas juntas
};
layout(binding = 1) uniform sampler2D source;


float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void main() {
    vec2 px = qt_TexCoord0 * resolution;
    float tick = floor(progress * 24.0);            // el patrón salta ~24 veces en toda la transición
    // Fuerte casi todo el tiempo: sube rápido al empezar y baja recién al final
    float strength = smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.88, 1.0, progress));

    // Franjas horizontales de alto variable que saltan de lado
    float bandH = mix(4.0, 90.0, hash(vec2(floor(px.y / 90.0), tick)));
    float band = floor(px.y / bandH);
    float r = hash(vec2(band, tick + 7.0));
    vec2 shift = vec2(r > 0.35 ? (r - 0.675) * 600.0 * strength : 0.0, 0.0);

    // Bloques sueltos que se desplazan en las dos direcciones (sacan píxeles de otro lado)
    vec2 cellId = floor(px / vec2(140.0, 48.0));
    float rb = hash(cellId + tick * 1.7);
    if (rb > 0.82) shift += (vec2(hash(cellId + 3.1), hash(cellId + 5.3)) - 0.5) * vec2(500.0, 120.0) * strength;

    vec2 uv = qt_TexCoord0 + shift / resolution;
    // Canales RGB separados (horizontal y un poco vertical)
    vec2 split = vec2(28.0, 6.0) * strength * (0.5 + r) / resolution;
    vec4 c = texture(source, uv);
    c.r = texture(source, uv + split).r;
    c.b = texture(source, uv - split).b;

    // Algunas franjas se invierten o se tiñen
    float flash = hash(vec2(band, tick + 13.0));
    if (flash > 0.94) c.rgb = vec3(c.a) - c.rgb;
    else if (flash > 0.89) c.rgb *= vec3(0.4, 1.4, 1.6);
    // Líneas de barrido
    c.rgb *= 1.0 - 0.18 * strength * step(1.0, mod(px.y, 3.0));

    // Bandas gruesas que se van apagando cada una en su momento
    const float soft = 0.08;
    float t = progress * (1.0 + soft) - soft;
    float keep = smoothstep(t, t + soft, hash(vec2(floor(px.y / 24.0), 3.0)));
    fragColor = c * keep * qt_Opacity;
}
