#version 440
// Barrido: un borde suave cruza todas las pantallas de izquierda a derecha (algo en diagonal) y deja ver lo nuevo.
// Compilado con: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wipe.frag.qsb wipe.frag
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


void main() {
    vec2 g = (offset + qt_TexCoord0 * resolution) / extent;   // 0..1 sobre todas las pantallas
    float d = (g.x + 0.25 * g.y) / 1.25;
    const float soft = 0.06;
    float edge = mix(-soft, 1.0 + soft, progress);
    float keep = smoothstep(edge - soft, edge + soft, d);
    fragColor = texture(source, qt_TexCoord0) * keep * qt_Opacity;
}
