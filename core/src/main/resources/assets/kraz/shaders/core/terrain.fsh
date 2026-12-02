#version 150

#moj_import <fog.glsl>

// Scene terrain: Vanilla's solid, cutout and translucent chunk shaders in one, the cutout set by AlphaCutoff (0 for
// solid and translucent), with the texture coordinate taken at the centroid (see terrain.vsh) and the part's colour
// grade (ColorGrade): a wash toward a haze that keeps the shading, a loss of colour, then a multiplier.

uniform sampler2D Sampler0;

uniform vec4 ColorModulator;
uniform float FogStart;
uniform float FogEnd;
uniform vec4 FogColor;
uniform float AlphaCutoff;
uniform vec4 Flat;      // alpha above 0: no texture, the modulator times this at the vertex alpha times this (water's mask)
uniform vec4 Grade;     // x: desaturate, y: mist
uniform vec3 GradeMist;
uniform vec3 GradeMul;

in float vertexDistance;
in vec4 vertexColor;
centroid in vec2 texCoord0;

out vec4 fragColor;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

void main() {
    vec4 color = texture(Sampler0, texCoord0) * vertexColor * ColorModulator;
    // the mask's colour is constant; only the vertex alpha (how much water) comes from the geometry
    if (Flat.a > 0.0) color = vec4(ColorModulator.rgb * Flat.rgb, vertexColor.a * Flat.a);
    if (color.a < AlphaCutoff) {
        discard;
    }
    // what a cutout keeps covers its pixel whole (shaded scenes read alpha as coverage), at the part's opacity
    // (a flat mask keeps its own alpha: how much water there is)
    if (AlphaCutoff > 0.0 && Flat.a <= 0.0) color.a = ColorModulator.a;
    if (Grade.y > 0.0) color.rgb = mix(color.rgb, GradeMist * (0.55 + 0.45 * dot(color.rgb, LUMA)), Grade.y);
    if (Grade.x > 0.0) color.rgb = mix(color.rgb, vec3(dot(color.rgb, LUMA)), Grade.x);
    color.rgb *= GradeMul;
    fragColor = linear_fog(color, vertexDistance, FogStart, FogEnd, FogColor);
}
