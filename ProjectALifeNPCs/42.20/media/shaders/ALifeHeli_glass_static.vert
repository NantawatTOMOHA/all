#version 330 core
layout(location = 0) in vec3 position;
layout(location = 3) in vec2 texCoord;
uniform mat4 ModelViewProjection;
uniform mat4 transform;
uniform float targetDepth;
out vec2 uv;
void main() {
    vec4 p = transform * vec4(position, 1.0);
    gl_Position = ModelViewProjection * p;
    gl_Position.z += (targetDepth - 0.5) * 2.0 * gl_Position.w;
    uv = texCoord;
}
