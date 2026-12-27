shader_type spatial;
render_mode shadows_disabled;

// The solid parts of a missile (plan item 99), all in one mesh: an arrow, the drops of blood. Lit by the scene; the drops
// are thrown here and not by a script. COLOR the colour, UV roughness and metal; CUSTOM0 the part's middle and its kind;
// CUSTOM1 the speed, and the pull down or the place in the round of a dripping star.

const float KIND_THROWN = 1.0;
const float KIND_DRIP = 2.0;
const float KIND_BURN = 3.0;      // stands still, its edge burns (the Warlock's)
const float KIND_WIND = 4.0;      // the same, and winds

#include "res://shaders/remake/remake_fx_wind.gdshaderinc"

instance uniform float age = 1000.0;

varying flat float burns;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec3 middle = CUSTOM0.xyz;
	burns = step(KIND_BURN - 0.5, CUSTOM0.w);
	if (CUSTOM0.w == KIND_THROWN) {
		vec3 at = middle + CUSTOM1.xyz * age - vec3(0.0, CUSTOM1.w * age * age, 0.0);
		VERTEX = (MODEL_MATRIX * vec4(at, 1.0)).y > 0.03 ? VERTEX - middle + at : vec3(0.0);
	} else if (CUSTOM0.w == KIND_DRIP) {
		const float LIFE = 0.55;
		float a = fract(TIME / LIFE + CUSTOM1.w) * LIFE;
		VERTEX = middle + (VERTEX - middle) * vec3(1.0, 1.0 + 2.0 * a, 1.0) * (1.0 - 0.5 * a / LIFE) + vec3(0.0, -4.5 * a * a, 0.12 + 1.1 * a);
	} else if (CUSTOM0.w == KIND_WIND) {
		VERTEX.x += wind(VERTEX.z, -dot(MODEL_MATRIX[3].xyz, MODEL_MATRIX[2].xyz));
	}
}

void fragment() {
	ALBEDO = to_linear(COLOR.rgb);
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	EMISSION = burns * vec3(1.0, 0.05, 0.008) * 1.5 * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
}
