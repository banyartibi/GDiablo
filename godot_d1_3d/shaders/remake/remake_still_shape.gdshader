shader_type spatial;

// The studio's second picture of a still piece: a quad over the screen that reads the depth and writes the piece's shape
// (remake_still_shape.gdshaderinc). Blue 255: nothing stands or lies here.

render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, blend_mix;

#include "res://shaders/remake/remake_still_shape.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float d_first;
uniform float d_range;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 srgb_to_linear(vec3 c) {   // the target's tonemap pass goes the other way
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThanEqual(c, vec3(0.04045)));
}

vec3 at(ivec2 p, ivec2 size, mat4 inv_projection, mat4 inv_view) {
	p = clamp(p, ivec2(0), size - 1);
	float z = texelFetch(depth_tex, p, 0).r;
	vec4 v = inv_projection * vec4((vec2(p) + 0.5) / vec2(size) * 2.0 - 1.0, z, 1.0);
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}

vec3 shorter(vec3 a, vec3 b) {
	return dot(a, a) < dot(b, b) ? a : b;
}

void fragment() {
	ivec2 size = textureSize(depth_tex, 0);
	ivec2 p = ivec2(FRAGCOORD.xy);
	vec3 enc = vec3(1.0);
	if (texelFetch(depth_tex, p, 0).r > 0.0) {
		vec3 w = at(p, size, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		vec3 dx = shorter(at(p + ivec2(1, 0), size, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) - w, w - at(p - ivec2(1, 0), size, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX));
		vec3 dy = shorter(at(p + ivec2(0, 1), size, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) - w, w - at(p - ivec2(0, 1), size, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX));
		vec3 n = normalize(cross(dy, dx));
		n *= dot(n, INV_VIEW_MATRIX[2].xyz) < 0.0 ? -1.0 : 1.0;
		float v = floor(clamp((dot(w, -INV_VIEW_MATRIX[2].xyz) - d_first) / d_range, 0.0, 1.0) * 65535.0 + 0.5);
		float hi = floor(v / 256.0);
		enc = vec3(hi, v - hi * 256.0, still_face_pack(n)) / 255.0;
	}
	ALBEDO = srgb_to_linear(enc);
	ALPHA = 1.0;
}
