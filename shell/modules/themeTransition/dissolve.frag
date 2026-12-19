#version 440
// Disolver en píxeles: la captura se va pixelando y se deshace en bloques de `cell` px que
// desaparecen en orden aleatorio mientras `progress` va de 0 a 1. Compilado a dissolve.frag.qsb con:
//   /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o dissolve.frag.qsb dissolve.frag
// Lo usan la transición de colores (captura de la pantalla) y la del fondo solo (captura del fondo anterior).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float cell;
    vec2 resolution;
};
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void main() {
    vec2 px = qt_TexCoord0 * resolution;
    // Pixelado: el tamaño del píxel crece hasta `cell` en la primera mitad
    float size = max(1.0, cell * smoothstep(0.0, 0.5, progress));
    vec2 uv = (floor(px / size) + 0.5) * size / resolution;
    // Cada bloque desaparece cuando progress pasa su umbral aleatorio (con un borde suave)
    const float soft = 0.12;
    float t = progress * (1.0 + soft) - soft;
    float keep = smoothstep(t, t + soft, hash(floor(px / cell)));
    fragColor = texture(source, uv) * keep * qt_Opacity;
}
