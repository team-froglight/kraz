#version 150

#moj_import <light.glsl>
#moj_import <fog.glsl>

// Scene terrain: Vanilla's chunk vertex shader, with the texture coordinate taken at the centroid.
// Scenes draw with multisampling, and at a face's edge a pixel's centre can lie outside the face: interpolated
// there, the coordinate would reach into the neighbouring texture in the block atlas and draw a line along the edge.

in vec3 Position;
in vec4 Color;
in vec2 UV0;
in ivec2 UV2;
in vec3 Normal;

uniform sampler2D Sampler2;

uniform mat4 ModelViewMat;
uniform mat4 ProjMat;
uniform vec3 ChunkOffset;
uniform int FogShape;

out float vertexDistance;
out vec4 vertexColor;
centroid out vec2 texCoord0;

void main() {
    vec3 pos = Position + ChunkOffset;
    gl_Position = ProjMat * ModelViewMat * vec4(pos, 1.0);

    vertexDistance = fog_distance(pos, FogShape);
    vertexColor = Color * minecraft_sample_lightmap(Sampler2, UV2);
    texCoord0 = UV0;
}
