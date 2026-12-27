shader_type canvas_item;

// Shows the Remake Town layer's 3D image in the 2D view: the engine's palette gamma curve (Rule #4, same
// exponent as upscaled art) and the dark fantasy vignette.

uniform float gamma_exponent = 1.0;
uniform float vignette_strength = 0.45;
uniform float vignette_radius = 0.8;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb = pow(max(c.rgb, vec3(0.0)), vec3(gamma_exponent));
	vec2 d = (UV - 0.5) * vec2(1.25, 1.0);
	float v = smoothstep(vignette_radius * 0.45, vignette_radius, length(d));
	c.rgb *= 1.0 - v * vignette_strength;
	COLOR = vec4(c.rgb, 1.0);
}
