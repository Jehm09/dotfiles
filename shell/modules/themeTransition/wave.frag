#version 440
// Onda: un barrido de izquierda a derecha con el borde ondulado, que se mueve mientras avanza.
// Compilado con: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wave.frag.qsb wave.frag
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
    vec2 g = (offset + qt_TexCoord0 * resolution) / extent;
    const float soft = 0.03;
    const float amp = 0.05;
    float edge = mix(-amp - soft, 1.0 + amp + soft, progress)
        + amp * sin(g.y * 18.0 + progress * 9.0) * sin(g.y * 5.0 - progress * 4.0);
    float keep = smoothstep(edge - soft, edge + soft, g.x);
    fragColor = texture(source, qt_TexCoord0) * keep * qt_Opacity;
}
