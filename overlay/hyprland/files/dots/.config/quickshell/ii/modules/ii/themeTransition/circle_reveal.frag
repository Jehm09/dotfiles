#version 440
// Revelado circular: la captura congelada se ve fuera del círculo y desaparece dentro, con un borde
// suavizado de `feather` px. Compilado a circle_reveal.frag.qsb con:
//   /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o circle_reveal.frag.qsb circle_reveal.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float revealRadius;
    float feather;
    vec2 center;
    vec2 resolution;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    float d = distance(qt_TexCoord0 * resolution, center);
    float keep = smoothstep(revealRadius - feather, revealRadius + feather, d);
    fragColor = texture(source, qt_TexCoord0) * keep * qt_Opacity;
}
