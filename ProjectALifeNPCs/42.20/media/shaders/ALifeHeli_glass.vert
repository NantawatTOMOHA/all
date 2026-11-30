#version 330 core
layout(location = 0) in vec3 position;
layout(location = 3) in vec2 texCoord;
layout(location = 4) in vec4 boneWeights;
layout(location = 5) in vec4 boneIndices;
uniform mat4 ModelViewProjection;
uniform mat4 MatrixPalette[64];
uniform float targetDepth;
out vec2 uv;
void main() {
    mat4 skin = MatrixPalette[int(boneIndices.x)] * boneWeights.x
              + MatrixPalette[int(boneIndices.y)] * boneWeights.y
              + MatrixPalette[int(boneIndices.z)] * boneWeights.z
              + MatrixPalette[int(boneIndices.w)] * boneWeights.w;
    vec4 p = skin * vec4(position, 1.0);
    gl_Position = ModelViewProjection * p;
    gl_Position.z += (targetDepth - 0.5) * 2.0 * gl_Position.w;
    uv = texCoord;
}
