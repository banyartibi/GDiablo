shader_type canvas_item;

// Remake dark fantasy finish: a heavy vignette that pulls the eye to the middle, and a faint film grain.

uniform float strength = 0.55;
uniform float radius = 0.75;
uniform float grain = 0.035;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.25, 1.0);
	float v = smoothstep(radius * 0.45, radius, length(d));
	float n = (hash(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) * grain;
	COLOR = vec4(vec3(clamp(n, 0.0, 1.0)), clamp(v * strength - n, 0.0, 1.0));
}
