shader_type spatial;

// The Town's entrances (item 92, after the original): stone, earth, growths and embers in the vertex colour (sRGB), with a
// grain from the place in the world. course > 0 lays bricks of that height on the UV; glow > 0 makes it light of its own.

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform float glow = 0.0;
uniform float rough = 0.86;
uniform float course = 0.0;
uniform float brick = 2.1;     // how long a brick is, of its height
uniform float shift = 0.5;    // how far every other course is moved along
uniform float joint = 0.42;    // how dark the joints are
uniform float grain = 9.0;
uniform float bump = 0.0;      // how rough the skin is to the light: flesh, slime, worms
uniform float spread = 0.55;   // how far the grain takes the colour up and down

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec2 p = lpos.xz + vec2(lpos.y * 0.8, -lpos.y * 0.6);
	float n = fbm(p * grain);
	if (COLOR.a < 0.99 && mix(n, hash12(floor(lpos.xz * 46.0)), 0.55) > COLOR.a * 1.1) {
		discard;   // an edge that runs out in grains
	}
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * (1.0 + spread * (n - 0.47) * 2.6);
	if (course > 0.0) {
		float row = floor(UV.y / course);
		vec2 b = vec2(fract(UV.x / (course * brick) + shift * mod(row, 2.0)), fract(UV.y / course));
		float face = smoothstep(0.02, 0.10, min(b.x, 1.0 - b.x) * brick) * smoothstep(0.03, 0.16, min(b.y, 1.0 - b.y));
		c *= mix(joint, 0.82 + 0.36 * hash12(vec2(floor(UV.x / (course * brick) + shift * mod(row, 2.0)), row)), face);
	}
	c = max(c, vec3(0.0));
	if (glow > 0.0) {
		float crust = smoothstep(0.30, 0.52, fbm(p * 7.0 + 3.0));
		ALBEDO = c * 0.25;
		EMISSION = c * glow * mix(0.30, 1.15, crust);
	} else {
		ALBEDO = c;
	}
	ROUGHNESS = rough;
	if (bump > 0.0) {
		vec2 e = vec2(0.012, 0.0);
		vec2 slope = vec2(fbm((p + e.xy) * grain * 1.6) - fbm((p - e.xy) * grain * 1.6), fbm((p + e.yx) * grain * 1.6) - fbm((p - e.yx) * grain * 1.6));
		NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz * bump * 2.2);
		ROUGHNESS = clamp(rough + (n - 0.5) * 0.7, 0.12, 1.0);   // wet in places, so the light breaks into glints
	}
	SPECULAR = 0.35;
}
