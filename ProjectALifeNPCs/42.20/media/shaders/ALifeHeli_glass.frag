#version 330 core
uniform sampler2D Texture0;
uniform sampler2D TextureRust;
uniform float TextureRustA;
uniform vec4 TexturePainColor;
uniform vec3 AmbientColour;
uniform vec3 TintColour;
in vec2 uv;
layout(location = 0) out vec4 fragColour;
void main() {
    vec4 glass = texture(Texture0, uv);
    vec4 rust = texture(TextureRust, uv);
    vec3 surface = mix(glass.rgb, rust.rgb, clamp(rust.a * TextureRustA, 0.0, 1.0));
    vec3 light = clamp(AmbientColour + vec3(0.25), 0.08, 1.0);
    vec3 colour = surface * light * TintColour;
    fragColour = vec4(colour, clamp(glass.a, 0.0, 0.30) * TexturePainColor.a);
}
