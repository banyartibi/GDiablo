// The shape of a still piece (scripts/remake/dungeon/still_picture.gd), three bytes a pixel: how far it is along the view
// (two bytes over the piece's own range) and which way it faces (an octahedron of 15 x 15 steps; every axis is one of them).

const float STILL_STEPS = 14.0;

float still_face_pack(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	vec2 o = n.y >= 0.0 ? n.xz : (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
	vec2 s = floor((o * 0.5 + 0.5) * STILL_STEPS + 0.5);
	return s.y * 15.0 + s.x;
}

vec3 still_face_unpack(float v) {
	float y = floor(v / 15.0);
	vec2 o = vec2(v - y * 15.0, y) / STILL_STEPS * 2.0 - 1.0;
	vec3 n = vec3(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
	if (n.y < 0.0) {
		n.xz = (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
	}
	return normalize(n);
}
