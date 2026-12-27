shader_type spatial;
render_mode cull_disabled;

// Autumn leaves of the Town's trees (item 92): single small leaves on the twigs, lit as one crown (the mesh gives
// them normals that point out of it), light shining through, each with its own tint. COLOR.r: tint, COLOR.g: how
// high in the crown. Meshes are one unit high, so the wind works in model space and scales with the tree.

uniform vec4 leaf_color : source_color = vec4(0.36, 0.155, 0.10, 1.0);
uniform float sway = 0.012;

varying vec3 tint;

void vertex() {
	vec3 wp = NODE_POSITION_WORLD;
	float k = max(VERTEX.y - 0.35, 0.0);
	float t = TIME * 1.3 + wp.x * 0.7 + wp.z * 0.5;
	VERTEX.x += (sin(t + VERTEX.y * 5.0) + 0.35 * sin(t * 3.1 + COLOR.r * 40.0)) * sway * k;
	VERTEX.z += cos(t * 0.8 + VERTEX.x * 4.0) * sway * 0.6 * k;
	// some leaves nearly brown, a few still orange; the inside of the crown is darker
	tint = leaf_color.rgb * mix(0.55, 1.35, COLOR.r) * mix(0.55, 1.05, COLOR.g);
	tint = mix(tint, tint.rrr * vec3(1.0, 0.76, 0.56), step(0.86, COLOR.r) * 0.6);
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = tint * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
