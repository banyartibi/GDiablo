// The surface grain of the sculpted figures and level objects (tools/figures/sculpt.py PATTERN): noise, the height of
// each pattern and how deep it is. Pattern 15 (liquid) belongs to remake_object.gdshader.

float h31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float n3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// height 0..1 of the surface's grain
float grain(int k, vec3 p) {
	if (k == 1) return n3(p * 60.0);
	if (k == 2) return 0.5 + 0.25 * sin(p.y * 420.0) * sin((p.x + p.z) * 420.0) + 0.35 * (n3(p * 26.0) - 0.5);
	if (k == 3) return n3(p * 52.0) * 0.6 + n3(p * 120.0) * 0.4;
	if (k == 4) return 0.5 + 0.5 * sin(p.y * 330.0) * sin((p.x + p.z) * 330.0);
	if (k == 5) return n3(p * vec3(150.0, 14.0, 150.0));
	if (k == 6) return n3(p * vec3(70.0, 24.0, 70.0));
	if (k == 7) return n3(p * vec3(130.0, 26.0, 130.0));
	if (k == 8) {
		vec2 q = fract(vec2(p.y * 17.0 + (p.x + p.z) * 13.0, p.y * 17.0 - (p.x + p.z) * 13.0));
		return smoothstep(0.0, 0.25, min(q.x, q.y)) * (1.0 - 0.6 * 0.5 * (q.x + q.y));
	}
	if (k == 9) return n3(p * 18.0) * 0.7 + n3(p * 47.0) * 0.3;
	if (k == 10) return n3(p * vec3(90.0, 9.0, 90.0));
	if (k == 11) return 0.5;
	return n3(p * 46.0) * 0.55 + n3(p * 110.0) * 0.45;
}

float depth_of(int k) {
	if (k == 1) return 0.0016;
	if (k == 2) return 0.0035;
	if (k == 4) return 0.007;
	if (k == 8) return 0.010;
	if (k == 9) return 0.020;
	if (k == 11) return 0.0;
	return 0.006;
}
