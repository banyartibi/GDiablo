shader_type canvas_item;

// Life and mana globes (item 92): a glass ball in a dark metal ring with rivets. The liquid swirls slowly, is darker
// where the ball curves away, and ends in a bright surface seen a little from above; the empty part is smoked glass.

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float held : hint_range(0.0, 1.0) = 0.0;   // the top part of the glass, locked by a Warlock's demons (item 105)
uniform vec4 top_color : source_color = vec4(0.77, 0.16, 0.16, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.43, 0.04, 0.05, 1.0);

uniform float glass = 0.885;     // radius of the ball; the metal ring lies outside it. 1: no ring (the PC's stone bar has its own)

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	// each layer turned against the last: value noise shows its square grid otherwise
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	vec2 q = turn * p * 2.03 + 7.0;
	return noise(p) * 0.52 + noise(q) * 0.28 + noise(turn * q * 2.01 + 3.0) * 0.20;
}

vec3 ring(vec2 p, float r) {
	// a rounded band of old iron, lit from the upper left
	float across = (r - glass) / max(1.0 - glass, 1e-3);          // 0 inner edge .. 1 outer edge
	float bulge = cos((across - 0.5) * 3.14159);
	vec2 dir = p / max(r, 1e-4);
	float lean = (across - 0.5) * 2.0;
	float light = clamp(dot(vec3(dir * lean, bulge), normalize(vec3(-0.55, -0.65, 0.55))), 0.0, 1.0);
	float worn = noise(dir * 9.0 + across * 3.0) * 0.25;
	vec3 iron = mix(vec3(0.045, 0.040, 0.038), vec3(0.62, 0.53, 0.40), pow(light, 1.6) * (0.75 + worn));
	float a = atan(p.y, p.x) / 6.28318 * 8.0;            // eight rivets
	vec2 q = vec2((fract(a) - 0.5) / 8.0 * 6.28318 * r, r - (glass + 1.0) * 0.5);
	float rivet = 1.0 - smoothstep(0.030, 0.040, length(q));
	float knob = clamp(0.55 - dot(normalize(q + 1e-4), normalize(vec2(0.0, 1.0))) * 0.2, 0.0, 1.0);
	iron = mix(iron, vec3(0.50, 0.42, 0.30) * knob, rivet);
	iron *= mix(0.35, 1.0, smoothstep(0.0, 0.22, across)) * mix(0.45, 1.0, 1.0 - smoothstep(0.86, 1.0, across));
	return iron;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float px = fwidth(r);
	float edge = 1.0 - smoothstep(1.0 - px * 1.5, 1.0, r);
	float inside = 1.0 - smoothstep(glass - px, glass + px, r);
	vec2 g = p / glass;                                  // the ball's own space
	float gr = min(length(g), 1.0);
	float z = sqrt(max(1.0 - gr * gr, 0.0));

	// the surface: a flat ellipse, its front edge at `level` and the far edge a little higher
	float level = mix(1.0, -1.0, fill) + 0.007 * sin(p.x * 6.0 + TIME * 1.7) + 0.004 * sin(p.x * 11.0 - TIME * 2.3);
	float half_width = sqrt(max(1.0 - level * level, 0.0));
	float tilt = 0.13 * half_width;
	float e = 1.0 - pow(clamp(g.x / max(half_width, 1e-3), -1.0, 1.0), 2.0);
	float front = level + tilt * sqrt(max(e, 0.0));
	float back = level - tilt * sqrt(max(e, 0.0));
	float soft = fwidth(g.y) * 0.8;                      // both edges of the surface run over about a pixel
	float some = step(0.001, fill);
	float wet = smoothstep(-soft, soft, g.y - front) * some;
	float top_face = smoothstep(-soft, soft, g.y - back) * step(abs(g.x), half_width) * some * step(fill, 0.999);

	// liquid: seen through a ball, so the pattern bends round it
	vec2 swirl_at = g * (1.0 + 0.55 * gr * gr) * 2.2;
	float turn = TIME * 0.10;
	swirl_at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * swirl_at;
	float c1 = cloud(swirl_at + vec2(0.0, TIME * 0.12));
	float c2 = cloud(swirl_at * 1.3 + vec2(c1 * 2.6, c1 * 1.4 - TIME * 0.07));
	float depth_t = clamp((g.y - level) / max(1.0 - level, 1e-3), 0.0, 1.0);
	vec3 liquid = mix(top_color.rgb, bottom_color.rgb, 0.25 + depth_t * 0.75);
	liquid *= mix(0.50, 1.12, smoothstep(0.20, 0.80, c2));
	liquid += top_color.rgb * 0.30 * smoothstep(0.58, 0.80, c2);          // thin bright smoke in the dark
	liquid *= mix(0.16, 1.0, smoothstep(0.0, 0.95, z));
	liquid += top_color.rgb * pow(clamp(dot(normalize(vec3(g, z)), normalize(vec3(0.35, 0.75, 0.55))), 0.0, 1.0), 4.0) * 0.22;  // light gathered at the bottom

	vec3 smoke = mix(vec3(0.030, 0.030, 0.036), vec3(0.085, 0.085, 0.095), pow(1.0 - z, 2.0));
	float along = clamp((front - g.y) / max(front - back, 1e-3), 0.0, 1.0);
	vec3 face = mix(top_color.rgb * 1.05, top_color.rgb * 0.42, along) * mix(0.55, 1.0, sqrt(max(e, 0.0)));
	liquid *= 0.90;
	liquid += top_color.rgb * 0.40 * (1.0 - smoothstep(0.0, 0.030, g.y - front)) * step(fill, 0.999);   // the bright line
	vec3 col = mix(mix(smoke, face, top_face), liquid, wet);
	float alpha = mix(0.72, 1.0, max(top_face, wet));
	// locked: burnt, cracked glass from the top down to a dull red edge; the liquid never reaches it
	float lock_edge = mix(-1.0, 1.0, held) + 0.05 * (noise(vec2(g.x * 7.0, 3.0)) - 0.5);
	float locked = (1.0 - smoothstep(-soft, soft, g.y - lock_edge)) * step(0.001, held);
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(cloud(g * 3.2 + 11.0) - 0.5));
	vec3 dead = mix(vec3(0.105, 0.088, 0.082), vec3(0.215, 0.178, 0.160), cloud(g * 5.0)) * mix(0.45, 1.0, z);
	dead = mix(dead, vec3(0.010, 0.006, 0.006), crack * 0.85);
	dead += vec3(0.55, 0.060, 0.030) * (1.0 - smoothstep(0.0, 0.045, lock_edge - g.y));
	col = mix(col, dead, locked);
	alpha = mix(alpha, 0.96, locked);
	// glass: one soft window up left, a thin rim light, a dark edge where the ball meets the ring
	vec2 hp = (g - vec2(-0.36, -0.50)) * mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float window = 1.0 - smoothstep(0.15, 1.0, length(hp * vec2(2.9, 5.6)));
	float rim = smoothstep(0.80, 0.94, gr) * (1.0 - smoothstep(0.94, 1.0, gr)) * clamp(-(g.x + g.y) * 0.6, 0.0, 1.0);
	col += vec3(1.0, 0.97, 0.92) * (window * 0.30 + rim * 0.26);
	col *= 1.0 - smoothstep(0.90, 1.0, gr) * 0.65;

	vec4 ball = vec4(col, max(alpha, window * 0.6));
	vec4 metal = vec4(ring(p, max(r, glass)), 1.0);
	vec4 o = mix(metal, ball, inside);
	COLOR = vec4(o.rgb, o.a * edge);
}
