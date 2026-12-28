// A small path tracer for the HUD's art (plan item 145): shapes are distance functions, materials get their wear from the
// shape itself (bright on edges, dirt in hollows), light is worked out by following it. One unit is one pixel at 2560x1440.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <functional>
#include <string>
#include <vector>

constexpr float PI = 3.14159265f;
struct V { float x = 0, y = 0, z = 0; };
inline V operator+(V a, V b) { return { a.x + b.x, a.y + b.y, a.z + b.z }; }
inline V operator-(V a, V b) { return { a.x - b.x, a.y - b.y, a.z - b.z }; }
inline V operator-(V a) { return { -a.x, -a.y, -a.z }; }
inline V operator*(V a, float s) { return { a.x * s, a.y * s, a.z * s }; }
inline V operator*(V a, V b) { return { a.x * b.x, a.y * b.y, a.z * b.z }; }
inline V &operator+=(V &a, V b) { return a = a + b; }
inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline V cross(V a, V b) { return { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; }
inline float len(V a) { return std::sqrt(dot(a, a)); }
inline V norm(V a) { return a * (1.f / std::max(len(a), 1e-9f)); }
inline float clamp01(float x) { return std::min(std::max(x, 0.f), 1.f); }
inline float mix(float a, float b, float t) { return a + (b - a) * t; }
inline V mix(V a, V b, float t) { return a + (b - a) * t; }
inline float step(float a, float b, float x) { const float t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); }
inline float smin(float a, float b, float k) { const float h = clamp01(.5f + .5f * (b - a) / k); return mix(b, a, h) - k * h * (1 - h); }
inline float smax(float a, float b, float k) { return -smin(-a, -b, k); }

// ---- shapes ----
inline float ellipsoid(V p, V r) { const float k0 = len({ p.x / r.x, p.y / r.y, p.z / r.z }), k1 = len({ p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z) }); return k0 * (k0 - 1) / std::max(k1, 1e-6f); }
inline float box(V p, V h, float r) { const V q { std::fabs(p.x) - h.x + r, std::fabs(p.y) - h.y + r, std::fabs(p.z) - h.z + r }; return len({ std::max(q.x, 0.f), std::max(q.y, 0.f), std::max(q.z, 0.f) }) + std::min(std::max({ q.x, q.y, q.z }), 0.f) - r; }
inline float box2(float x, float y, float hx, float hy, float r) { const float a = std::fabs(x) - hx + r, b = std::fabs(y) - hy + r; return std::hypot(std::max(a, 0.f), std::max(b, 0.f)) + std::min(std::max(a, b), 0.f) - r; }
inline float cone(V p, V a, V b, float ra, float rb) { const V pa = p - a, ba = b - a; const float h = clamp01(dot(pa, ba) / dot(ba, ba)); return len(pa - ba * h) - mix(ra, rb, h); }
inline V turn(V p, float a) { const float c = std::cos(a), s = std::sin(a); return { c * p.x + s * p.y, -s * p.x + c * p.y, p.z }; }      // the shape turned by +a about z
inline V tilt(V p, float a) { const float c = std::cos(a), s = std::sin(a); return { p.x, c * p.y + s * p.z, -s * p.y + c * p.z }; }      // about x
inline V yaw(V p, float a) { const float c = std::cos(a), s = std::sin(a); return { c * p.x - s * p.z, p.y, s * p.x + c * p.z }; }       // about y

// ---- noise ----
inline uint32_t hash3(int x, int y, int z) { uint32_t h = uint32_t(x) * 374761393u + uint32_t(y) * 668265263u + uint32_t(z) * 2147483647u; h = (h ^ (h >> 13)) * 1274126177u; return h ^ (h >> 16); }
inline float noise(V p)
{
	const float fx = std::floor(p.x), fy = std::floor(p.y), fz = std::floor(p.z);
	const int ix = int(fx), iy = int(fy), iz = int(fz);
	float x = p.x - fx, y = p.y - fy, z = p.z - fz;
	x = x * x * x * (x * (x * 6 - 15) + 10); y = y * y * y * (y * (y * 6 - 15) + 10); z = z * z * z * (z * (z * 6 - 15) + 10);
	auto h = [&](int a, int b, int c) { return float(hash3(ix + a, iy + b, iz + c) & 0xffff) / 32767.5f - 1.f; };
	return mix(mix(mix(h(0, 0, 0), h(1, 0, 0), x), mix(h(0, 1, 0), h(1, 1, 0), x), y), mix(mix(h(0, 0, 1), h(1, 0, 1), x), mix(h(0, 1, 1), h(1, 1, 1), x), y), z);
}
inline float fbm(V p, int n) { float s = 0, a = .5f; p = V { .82f * p.x + .57f * p.y, -.57f * p.x + .82f * p.y, p.z }; for (int i = 0; i < n; i++) { s += a * noise(p); a *= .5f; p = V { .80f * p.y + .60f * p.z, -.80f * p.x + .36f * p.y - .48f * p.z, -.60f * p.x - .48f * p.y + .64f * p.z } * 2.03f + V { 7.1f, -3.7f, 1.3f }; } return s; }   // each layer turned, or the grid shows
inline float crackle(V p) { return 1 - std::fabs(fbm(p, 3)) * 9; }                            // over 0 only in thin winding lines

// A curve with a thickness: horns, claws, bones. `t` runs along it; `side` is the angle round it.
struct Tube {
	std::vector<V> p; std::vector<float> r;
	static Tube through(std::vector<V> k, std::vector<float> rk, int n)                   // Catmull-Rom through the given points
	{
		Tube o; const int m = int(k.size()) - 1;
		for (int i = 0; i <= n; i++) {
			const float u = float(i) / n * m; const int s = std::min(int(u), m - 1); const float t = u - s;
			auto at = [&](int j) { return j < 0 ? k[0] * 2 - k[1] : j > m ? k[m] * 2 - k[m - 1] : k[j]; };
			const V a = at(s - 1), b = at(s), c = at(s + 1), d = at(s + 2);
			o.p.push_back((b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t)) * .5f);
			o.r.push_back(mix(rk[s], rk[s + 1], t * t * (3 - 2 * t)));
		}
		return o;
	}
	float d(V q, float *t = nullptr, V *on = nullptr) const
	{
		float best = 1e9f, bt = 0; V bo; const int n = int(p.size()) - 1;
		for (int i = 0; i < n; i++) {
			const V pa = q - p[i], ba = p[i + 1] - p[i]; const float h = clamp01(dot(pa, ba) / dot(ba, ba)); const V o = pa - ba * h; const float e = len(o) - mix(r[i], r[i + 1], h);
			if (e < best) { best = e; bt = (i + h) / n; bo = o; }
		}
		if (t) *t = bt; if (on) *on = bo;
		return best;
	}
	void bounds(V &lo, V &hi, float more) const
	{
		lo = { 1e9f, 1e9f, 1e9f }; hi = { -1e9f, -1e9f, -1e9f };
		for (size_t i = 0; i < p.size(); i++) { const float e = r[i] + more; lo = { std::min(lo.x, p[i].x - e), std::min(lo.y, p[i].y - e), std::min(lo.z, p[i].z - e) }; hi = { std::max(hi.x, p[i].x + e), std::max(hi.y, p[i].y + e), std::max(hi.z, p[i].z + e) }; }
	}
};

// ---- the scene ----
struct Look { V color { .5f, .5f, .5f }; float metal = 0, rough = .6f; V glow {}; };
struct Hit;
using Shape = std::function<float(V)>;
using Paint = std::function<Look(V p, V n, float edge, float hollow)>;                        // edge, hollow: 0..1, how much the shape is one there
struct Part { V lo, hi; Shape f; Paint paint; float slack = .8f; float feel = 2.2f; bool glass = false; };
struct Rng { uint64_t s; float operator()() { s = s * 6364136223846793005ull + 1442695040888963407ull; uint32_t x = uint32_t(((s >> 18) ^ s) >> 27), r = uint32_t(s >> 59); x = (x >> r) | (x << ((32 - r) & 31)); return float(x >> 8) * (1.f / 16777216.f); } };
struct Hit { float t = 1e9f; const Part *part = nullptr; };
struct Lamp { V dir; float spread; V color; };

struct Scene {
	std::vector<Part> parts; std::vector<Lamp> lamps; std::function<V(V)> sky;
	struct Node { V lo, hi; int a, b, first, n; };
	std::vector<Node> tree; std::vector<int> order;
	V at;                                                                                        // where what is added next stands
	void add(V lo, V hi, Shape f, Paint paint, float slack = .8f, float feel = 2.2f, bool glass = false)
	{
		const V o = at; parts.push_back({ lo + o, hi + o, [f = std::move(f), o](V p) { return f(p - o); }, [paint = std::move(paint), o](V p, V n, float e, float h) { return paint(p - o, n, e, h); }, slack, feel, glass });
	}
	int build(int first, int n)
	{
		V lo { 1e9f, 1e9f, 1e9f }, hi { -1e9f, -1e9f, -1e9f };
		for (int i = first; i < first + n; i++) { const Part &q = parts[order[i]]; lo = { std::min(lo.x, q.lo.x), std::min(lo.y, q.lo.y), std::min(lo.z, q.lo.z) }; hi = { std::max(hi.x, q.hi.x), std::max(hi.y, q.hi.y), std::max(hi.z, q.hi.z) }; }
		const int me = int(tree.size()); tree.push_back({ lo, hi, -1, -1, first, n });
		if (n > 2) {
			const V e = hi - lo; const int ax = e.x > e.y ? 0 : 1;
			std::sort(order.begin() + first, order.begin() + first + n, [&](int a, int b) { const V u = parts[a].lo + parts[a].hi, w = parts[b].lo + parts[b].hi; return ax ? u.y < w.y : u.x < w.x; });
			const int l = build(first, n / 2), r = build(first + n / 2, n - n / 2); tree[me].a = l; tree[me].b = r;
		}
		return me;
	}
	void ready() { order.clear(); tree.clear(); for (int i = 0; i < int(parts.size()); i++) order.push_back(i); build(0, int(parts.size())); }
	static bool slab(V o, V inv, V lo, V hi, float far, float &t0, float &t1)
	{
		const float ax = (lo.x - o.x) * inv.x, bx = (hi.x - o.x) * inv.x, ay = (lo.y - o.y) * inv.y, by = (hi.y - o.y) * inv.y, az = (lo.z - o.z) * inv.z, bz = (hi.z - o.z) * inv.z;
		t0 = std::max({ std::min(ax, bx), std::min(ay, by), std::min(az, bz), 0.f }); t1 = std::min({ std::max(ax, bx), std::max(ay, by), std::max(az, bz), far }); return t0 <= t1;
	}
	Hit shoot(V o, V d, float far = 1e9f, bool any = false) const
	{
		auto safe = [](float v) { return std::fabs(v) < 1e-7f ? (v < 0 ? -1e-7f : 1e-7f) : v; };
		const V inv { 1 / safe(d.x), 1 / safe(d.y), 1 / safe(d.z) }; Hit h; h.t = far; int stack[64], top = 0; stack[top++] = 0;
		while (top) {
			const Node &n = tree[stack[--top]]; float a, b; if (!slab(o, inv, n.lo, n.hi, h.t, a, b)) continue;
			if (n.a >= 0) { stack[top++] = n.a; stack[top++] = n.b; continue; }
			for (int i = n.first; i < n.first + n.n; i++) {
				const Part &q = parts[order[i]]; if (!slab(o, inv, q.lo, q.hi, h.t, a, b)) continue;
				float t = a;
				for (int k = 0; k < 220 && t <= b; k++) {
					const float e = q.f(o + d * t) * q.slack;
					if (e < .025f) { if (t < h.t) { h.t = t; h.part = &q; } break; }
					t += std::max(e, .03f);
				}
				if (any && h.part) return h;
			}
		}
		return h;
	}
	V trace(V o, V d, Rng &r, float &alpha, int deep) const
	{
		V sum, through { 1, 1, 1 }; alpha = 1;
		for (int k = 0; k <= deep; k++) {
			const Hit h = shoot(o, d);
			if (!h.part) { if (k == 0) { alpha = 0; return {}; } sum += through * sky(d); break; }
			const V p = o + d * h.t; const Part &q = *h.part;
			const float e = .22f; auto f = [&](V v) { return q.f(v); };
			V n = norm({ f(p + V { e, 0, 0 }) - f(p - V { e, 0, 0 }), f(p + V { 0, e, 0 }) - f(p - V { 0, e, 0 }), f(p + V { 0, 0, e }) - f(p - V { 0, 0, e }) });
			if (dot(n, d) > 0) n = norm(n - d * (1.02f * dot(n, d)));
			if (q.glass && k == 0) {                                                 // only the shadow that lies on the glass
				const V w = around(n, r); const Hit s = shoot(p + n * .3f, w, 46.f, true); alpha = s.part && !s.part->glass ? .78f : 0.f; return {};
			}
			float edge = 0, hollow = 0;
			if (k == 0) { const float s = q.feel; edge = clamp01((q.f(p - n * s) + s) / s * 1.5f); hollow = clamp01((s - q.f(p + n * s)) / s * 1.3f); }
			const Look m = q.paint(p, n, edge, hollow);
			sum += through * m.glow; if (q.glass) break;
			const V v = -d; const float a = std::max(m.rough * m.rough, .02f); const V f0 = mix(V { .04f, .04f, .04f }, m.color, m.metal), body = m.color * (1 - m.metal);
			const V at = p + n * .08f; const float nv = std::max(dot(n, v), .02f);
			auto lit = [&](V l) -> V {
				const float nl = dot(n, l); if (nl <= 0) return {};
				const V hv = norm(l + v); const float nh = std::max(dot(n, hv), 0.f), vh = std::max(dot(v, hv), 0.f), a2 = a * a, q1 = nh * nh * (a2 - 1) + 1, D = a2 / (PI * q1 * q1);
				const float g = .5f / (nl * std::sqrt(nv * nv * (1 - a2) + a2) + nv * std::sqrt(nl * nl * (1 - a2) + a2)); const V F = f0 + (V { 1, 1, 1 } - f0) * std::pow(1 - vh, 5.f);
				return (F * (D * g) + body * (1 / PI)) * nl;
			};
			for (const Lamp &L : lamps) {
				const V l = norm(L.dir + ball(r) * L.spread); if (dot(n, l) <= 0) continue;
				if (!shoot(at, l, 1e9f, true).part) { V c = lit(l) * L.color; const float top = std::max({ c.x, c.y, c.z }); if (top > 5) c = c * (5 / top); sum += through * c; }
			}
			const float spec = mix(.25f, 1.f, m.metal);
			if (r() < spec) {
				const V hv = micro(n, a, r); d = norm(hv * (2 * dot(v, hv)) - v); if (dot(d, n) <= .001f) break;
				const float vh = std::max(dot(v, hv), 0.f), nl = dot(n, d), nh = std::max(dot(n, hv), 1e-3f), a2 = a * a; const V F = f0 + (V { 1, 1, 1 } - f0) * std::pow(1 - vh, 5.f);
				const float g = .5f / (nl * std::sqrt(nv * nv * (1 - a2) + a2) + nv * std::sqrt(nl * nl * (1 - a2) + a2)); through = through * F * std::min(4 * g * nl * vh / nh / spec, 4.f);
			} else { d = around(n, r); through = through * body * (1 / (1 - spec)); }
			o = at; if (std::max({ through.x, through.y, through.z }) < .01f) break;
		}
		const float top = std::max({ sum.x, sum.y, sum.z }); return top > 9 ? sum * (9 / top) : sum;
	}
	static V ball(Rng &r) { for (;;) { const V v { r() * 2 - 1, r() * 2 - 1, r() * 2 - 1 }; if (dot(v, v) <= 1) return v; } }
	static V around(V n, Rng &r) { V v = ball(r); return norm(n + v * (1 / std::max(len(v), 1e-4f))); }
	static V micro(V n, float a, Rng &r)
	{
		const float u = r(), f = 2 * PI * r(), c = std::sqrt((1 - u) / (1 + (a * a - 1) * u)), s = std::sqrt(std::max(1 - c * c, 0.f));
		const V t = norm(cross(std::fabs(n.z) < .9f ? V { 0, 0, 1 } : V { 1, 0, 0 }, n)), b = cross(n, t); return norm(t * (s * std::cos(f)) + b * (s * std::sin(f)) + n * c);
	}
	// The picture of x0..x1, y0..y1 (y up), `ss` pixels a unit: float RGBA, colour times cover, top row first.
	void picture(const char *file, float x0, float y0, float x1, float y1, float ss, int spp, int deep = 3) const
	{
		const int w = int(std::lround((x1 - x0) * ss)), h = int(std::lround((y1 - y0) * ss)); std::vector<float> out(size_t(w) * h * 4);
#pragma omp parallel for schedule(dynamic, 4)
		for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
			Rng r { uint64_t(j) * 7919u * 65537u + uint64_t(i) * 104729u + 12345u }; r(); r(); V c; float a = 0;
			for (int s = 0; s < spp; s++) { float al; const V o { x0 + (i + r()) / ss, y1 - (j + r()) / ss, 400 }; c += trace(o, { 0, 0, -1 }, r, al, deep); a += al; }
			float *q = &out[(size_t(j) * w + i) * 4]; q[0] = c.x / spp; q[1] = c.y / spp; q[2] = c.z / spp; q[3] = a / spp;
		}
		FILE *f = std::fopen(file, "wb"); const int head[2] = { w, h }; std::fwrite(head, 4, 2, f); std::fwrite(out.data(), 4, out.size(), f); std::fclose(f);
	}
};
