shader_type spatial;
render_mode cull_disabled;

// Rough grass of the Town (item 92): small tufts of blades and dry stalks (ground_cover.gd). The blades are lit like
// the ground they stand on (normal up), dark at the foot, and bend a little in the wind. INSTANCE_CUSTOM.x: tint.

uniform vec4 low_color : source_color = vec4(0.070, 0.070, 0.052, 1.0);
uniform vec4 high_color : source_color = vec4(0.215, 0.205, 0.140, 1.0);
uniform vec4 dry_color : source_color = vec4(0.30, 0.215, 0.155, 1.0);

varying vec3 blade;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float k = COLOR.r;          // 0 at the foot, 1 at the tip
	float t = TIME * 1.5 + wp.x * 0.9 + wp.z * 0.6;
	VERTEX.x += sin(t) * 0.018 * k;
	VERTEX.z += cos(t * 0.7) * 0.012 * k;
	NORMAL = vec3(0.0, 1.0, 0.0);
	vec3 tip = mix(high_color.rgb, dry_color.rgb, smoothstep(0.62, 0.95, INSTANCE_CUSTOM.x));
	blade = mix(low_color.rgb, tip * (0.75 + 0.5 * COLOR.g), k);
}

void fragment() {
	ALBEDO = blade;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
