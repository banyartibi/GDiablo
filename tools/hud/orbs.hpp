// The life orb's demon and the mana orb's angel: ring, skull with horns and claws; ring, a hood with nobody in it, gilded shoulders
// and wings along the ring; tools/hud/pictures.py adds the light that they give.
// The orb's centre is 0,0; its glass has the radius 82 and stays empty but for the shadow that lies on it.
#pragma once
#include "art.hpp"

inline void ring(Scene &s, const Paint &metal, const Paint &trim, V glow, bool angel)
{
	const float R = 116;
	s.add({ -R, -R, -16 }, { R, R, 24 }, [=](V p) {
		const float r = std::hypot(p.x, p.y), a = std::atan2(p.y, p.x), z = p.z;
		float d = box2(r - 95.5f, z, 11.5f, 9, 4);                                                 // the band
		d = smax(d, -(std::hypot(r - 95, (z - 13.5f) * 1.25f) - 8.2f), 1.5f);                             // hollowed along its middle
		d = smin(d, std::hypot(r - 106, z - 3) - 5.2f, 1.2f);                                          // outer bead
		d = smin(d, std::hypot(r - 85.2f, z - 7) - 3.1f, .8f);                                          // the lip that holds the glass
		if (d < 4) {
			const float n = angel ? 48 : 40, c = std::fabs(std::fmod(a / (2 * PI) * n + n, 1.f) - .5f) / n * 2 * PI * r;       // notches in the outer bead
			d += 1.5f * step(1.3f, .3f, c) * step(102, 104, r);
			const float m = 24, u = (std::fmod(a / (2 * PI) * m + m, 1.f) - .5f) / m * 2 * PI * r; const uint32_t k = hash3(int(std::floor((a / (2 * PI) + 1) * m)) % int(m), angel, 5);
			const float v = r - 95; float g = std::fabs(u) + (std::fabs(v) > 5.5f ? 9 : 0);                      // runes in the hollow: a stem and one or two strokes
			auto line = [&](float x0, float y0, float x1, float y1) { const float ax = u - x0, ay = v - y0, bx = x1 - x0, by = y1 - y0, h = clamp01((ax * bx + ay * by) / (bx * bx + by * by)); g = std::min(g, std::hypot(ax - bx * h, ay - by * h)); };
			if (k & 1) line(0, 5, 4, 2); if (k & 2) line(0, 0, 4, -3); if (k & 4) line(0, 1, -4, 4); if (k & 8) line(0, -5, -4, -2); if (k & 16) line(4, 2, 0, -1);
			d += 1.6f * step(1.25f, .45f, g) * (z > 4 ? 1 : 0);
			d -= (angel ? .22f : .55f) * fbm(p * .35f, 3);
		}
		return d;
	}, [=](V p, V n, float edge, float hollow) {
		Look l = metal(p, n, edge, hollow); const float r = std::hypot(p.x, p.y);
		if (r < 88.6f) l = trim(p, n, edge, hollow);
		else if (r < 101 && hollow > .30f) l.glow = glow * (2.2f * step(.30f, .80f, hollow));
		return l;
	}, .62f, 1.6f);
	for (int i = 0; i < 8; i++) {                                                                   // bosses on the band; the angel has only the lowest two, the wings lie over the others
		if (angel && i != 5 && i != 6) continue;
		const float a = PI / 8 + i * PI / 4; const V c { 95.5f * std::cos(a), 95.5f * std::sin(a), 7 };
		s.add(c - V { 9, 9, 6 }, c + V { 9, 9, 9 }, [=](V p) { const V q = turn(p - c, a); float d = std::max((std::fabs(q.x) + std::fabs(q.y)) * .7071f - 5.4f, std::fabs(q.z) - 4.5f + .42f * (std::fabs(q.x) + std::fabs(q.y))); return d * .8f - .8f; }, trim, .8f, 1.6f);
	}
}
inline void glass(Scene &s, V glow) { s.add({ -84, -84, -34 }, { 84, 84, 30 }, [](V p) { return ellipsoid(p, { 83, 83, 28 }); }, ember(glow), .9f, 2, true); }

inline Paint horn()
{
	return [](V p, V, float edge, float hollow) {
		const float a = fbm(p * .07f, 4), b = fbm(p * .7f, 3), tip = step(70, 165, len(p - V { p.x > 0 ? 22.f : -22.f, 136, 6 }));
		Look l; l.color = lerp3(V { .20f, .125f, .08f }, V { .085f, .058f, .045f }, V { .030f, .025f, .025f }, clamp01(tip + a * .3f)); l.color = mix(l.color, V { .62f, .47f, .31f }, clamp01(edge * .85f + b * .3f - .22f) * mix(.75f, .45f, tip)); l.color = l.color * (1 - .75f * hollow); l.rough = mix(.48f, .30f, tip) + .14f * b; return l;
	};
}
inline void hornAt(Scene &s, std::vector<V> k, std::vector<float> r, float rings, float deep, bool mirror, const Paint &paint)
{
	if (mirror) for (V &v : k) v.x = -v.x;
	const Tube c = Tube::through(k, r, 44); V lo, hi; c.bounds(lo, hi, 3);
	s.add(lo, hi, [=](V p) {
		float t; V on; float d = c.d(p, &t, &on); if (d > 5) return d;
		const float u = t * rings + .25f * fbm(p * .06f, 2), f = u - std::floor(u), fade = step(1.f, .72f, t);         // each ring swells and drops back sharply
		d -= deep * fade * (f < .75f ? step(0, .75f, f) : step(1.f, .75f, f)) - deep * .4f; d -= .45f * fbm(V { p.x * .5f, p.y * .5f, p.z * .5f }, 3); return d;
	}, paint, .55f, 2);
}

inline void demon(Scene &s)
{
	const V red { 1.5f, .16f, .05f };
	glass(s, { .85f, .05f, .03f }); ring(s, iron(), gold(), red * .8f, false);
	const V at { 0, 121, 15 };
	const float big = 1.17f;
	const auto skull = [=](V w) {
		V p = tilt((w - at) * (1 / big), .10f); const float x = std::fabs(p.x); const V q { x, p.y, p.z };
		float d = ellipsoid(q - V { 0, 13, -4 }, { 28, 27, 29 });                                              // brain case
		d = smin(d, box(q - V { 0, -13, 9 }, { 14, 15, 13 }, 8), 9);                                              // upper jaw
		d = smin(d, cone(q, { 3, 6, 25 }, { 27, 15, 13 }, 5.5f, 5.0f), 5);                                         // brows, drawn down to the nose
		d = smin(d, cone(q, { 10, -9, 20 }, { 27, -1, 8 }, 4.4f, 4.2f), 4.5f);                                       // cheekbones
		d = smin(d, cone(q, { 26, -1, 8 }, { 25, 14, 2 }, 4, 4), 4);
		d = smin(d, cone(q, { 0, 8, 26 }, { 0, -4, 26 }, 3.8f, 2.8f), 3);                                            // the bridge of the nose
		d = smin(d, cone(q, { 0, 16, 23 }, { 0, 39, 8 }, 2.6f, 2.2f), 5);                                             // a crest over the forehead
		d = smax(d, -ellipsoid(turn(q - V { 13.2f, .8f, 25 }, .42f), { 9.2f, 5.9f, 15 }), 2);                             // eyes, slanted
		d = smax(d, -ellipsoid(turn(q - V { 3.3f, -8.5f, 26 }, -.28f), { 2.7f, 6.2f, 10 }), 1.4f);                          // nose
		d = smax(d, -ellipsoid(q - V { 33, 4, 8 }, { 8, 11, 13 }), 4);                                              // temples
		d = smax(d, -ellipsoid(q - V { 20, -21, 18 }, { 7, 9, 12 }), 4);                                             // hollow under the cheek
		if (d < 3) { d -= .8f * fbm(p * .16f, 4); d += .9f * clamp01(crackle(p * .055f + V { 4, 1, 7 })) * step(-6, 12, p.y); d += .5f * step(.5f, 0, std::fabs(std::fmod(x + 40, 5.2f) - 2.6f)) * step(-18, -24, p.y); }
		return d * big;
	};
	s.add({ -48, 70, -34 }, { 48, 176, 64 }, skull, bone(), .7f, 3);
	for (int i = -4; i <= 4; i++) {                                                                      // teeth: short ones, and four fangs
		const float x = (std::abs(i) == 4 ? 14.6f : std::abs(i) * 3.7f + (i ? .2f : 0)) * (i < 0 ? -1 : 1), tall = std::abs(i) == 3 ? 15 : std::abs(i) == 4 ? 10 : 7.f - .4f * std::abs(i), z = 34 - .055f * x * x;
		auto P = [&](float a, float b, float c) { return V { a * big, 121 + (b - 121) * big, 15 + (c - 15) * big }; };
		const Tube t = Tube::through({ P(x, 98, z - 2), P(x * 1.02f, 97 - tall * .55f, z + 1.5f), P(x * .93f, 97 - tall, z - 1) }, { 2.7f, 2.3f, .35f }, 10); V lo, hi; t.bounds(lo, hi, 1);
		s.add(lo, hi, [=](V p) { return t.d(p) - .25f * fbm(V { p.x * .8f, p.y * .2f, p.z }, 2); }, bone(), .8f, 1.6f);
	}
	for (int g : { -1, 1 }) {
		const V e { g * 14.2f, 121.7f, 33 }; s.add(e - V { 4, 4, 4 }, e + V { 4, 4, 4 }, [=](V p) { return len(p - e) - 2.6f; }, ember({ 9.f, 1.5f, .22f }));
		hornAt(s, { { 24, 131, 6 }, { 43, 130, 9 }, { 65, 111, 9 }, { 86, 83, 8 }, { 102, 50, 9 }, { 111, 15, 11 }, { 108, -26, 12 }, { 96, -57, 13 }, { 84, -78, 13 } }, { 13, 15, 14.8f, 13.6f, 11.8f, 9.6f, 7.2f, 4.5f, .5f }, 26, 1.7f, g < 0, horn());      // they lie on the ring all the way down (owner, 2026-12-28)
		hornAt(s, { { 13, 146, 24 }, { 19, 158, 25 }, { 30, 168, 19 }, { 36, 183, 9 } }, { 5.4f, 4.6f, 3, .4f }, 7, .7f, g < 0, horn());
		for (int i = 0; i < 3; i++) {                                                                       // talons: from behind the ring, over it, onto the glass
			const float a = (g > 0 ? 0 : PI) + g * (-.86f - i * .245f), c = std::cos(a), n = std::sin(a), b = g * (i - 1) * .03f; auto P = [&](float r, float z, float o) { return V { r * std::cos(a + o), r * std::sin(a + o), z }; }; (void)c; (void)n;
			const Tube t = Tube::through({ P(98, -12, b), P(112, 0, b), P(112, 17, 0), P(99, 26, 0), P(80, 32, -b), P(61, 27, -b * 2) }, { 4, 6.2f, 6.6f, 5.7f, 3.9f, .4f }, 30); V lo, hi; t.bounds(lo, hi, 3);
			s.add(lo, hi, [=](V p) { float u; float d = t.d(p, &u); if (d < 4) { d -= 1.6f * std::exp(-std::pow((u - .40f) / .035f, 2.f)) + 1.0f * std::exp(-std::pow((u - .56f) / .03f, 2.f)); d -= .5f * fbm(p * .4f, 3) * step(.95f, .5f, u); } return d; },
				[](V p, V, float edge, float hollow) { const float b = fbm(p * .5f, 3), r = std::hypot(p.x, p.y), tip = step(96, 74, r); Look l; l.color = mix(V { .20f, .105f, .075f }, V { .035f, .028f, .028f }, tip); l.color = mix(l.color, V { .60f, .42f, .28f }, clamp01(edge * .6f + b * .35f - .12f) * mix(.75f, .35f, tip)) * (1 - .7f * hollow); l.rough = mix(.55f, .20f, tip) + .12f * b; return l; }, .7f, 2);
		}
	}
}

// A feather, on a line of its own: `on` tells how far along it a point is (0..1), how far across, and how long the line is.
struct On { float t, v, L; };
inline void feather(Scene &s, V lo, V hi, std::function<On(V)> on, float z0, float w, uint32_t seed)
{
	const float cut1 = .45f + .2f * (hash3(seed, 1, 3) % 100) * .01f, cut2 = .70f + .15f * (hash3(seed, 2, 3) % 100) * .01f; const float side = hash3(seed, 4, 4) & 1 ? 1.f : -1.f;
	auto wide = [=](float t, float v) {
		float k = std::min(1.f, .45f + t * 3.4f); if (t > .62f) k *= std::pow(std::max(1 - std::pow((t - .62f) / .38f, 2.1f), 0.f), .62f);
		for (float c : { cut1, cut2 }) { const float e = clamp01(std::fabs(v) / w); const float u = (t - c - .035f * e) / (.004f + .012f * e); if (v * side * (c == cut1 ? 1 : -1) > 0) k *= 1 - .75f * std::exp(-u * u) * step(.35f, .8f, e); }      // the vane is parted here and there
		return w * k; };
	s.add(lo, hi, [=](V p) {
		const On o = on(p); const float e = std::fabs(o.v), W = wide(clamp01(o.t), o.v), q = clamp01(e / w); const float u = o.t * o.L;
		float top = z0 + 2.8f * (1 - q * q) + 1.0f * std::exp(-o.v * o.v / .8f) * (1 - .6f * clamp01(o.t)) - 1.5f * step(.75f, 1, o.t);      // arched, a quill along its middle
		top += .20f * std::sin((u - e * 1.25f) * 1.9f) * step(.6f, 1.6f, e);                                                       // the barbs
		return std::max({ std::fabs(p.z - top + .8f) - .8f, (e - W) * .8f, -o.t * o.L, (o.t - 1) * o.L }) * .55f;
	}, [=](V p, V, float edge, float hollow) {
		const On o = on(p); const float t = clamp01(o.t), q = clamp01(std::fabs(o.v) / w), a = fbm(p * .10f + V { float(seed), 0, 0 }, 3); Look l;
		l.color = mix(V { .20f, .27f, .42f }, V { .74f, .77f, .82f }, clamp01(-.04f + 1.15f * t + edge * .45f + a * .5f)); l.color = mix(l.color, V { .05f, .09f, .20f }, clamp01(hollow * 1.1f)); l.rough = .55f;      // in the shade of the row above, white at its end
		l.glow = V { .05f, .17f, .46f } * (.05f + .95f * t * t * t) + V { .30f, .55f, 1.0f } * (.30f * std::exp(-o.v * o.v / .5f) * step(.15f, .8f, t)) + V { .10f, .30f, .80f } * (.35f * step(.72f, 1.f, q) * t); return l; }, .55f, 1.4f);
}
// The angel's wings: they leave the shoulders and lie along the ring, long feathers at the bottom, shorter ones over them, and a few
// that stand up behind the hood. Each of a row ends higher up and further out than the one inside it.
inline void wings(Scene &s)
{
	uint32_t seed = 1;
	for (int g : { -1, 1 }) {
		auto row = [&](int n, float a0, float r0, float r1, float low, float high, float out0, float out1, float z, float up, float w) {
			for (int i = 0; i < n; i++) {
				const float k = i / float(n - 1), A = a0 * PI / 180, E = (low + (high - low) * std::pow(k, 1.12f)) * PI / 180, R0 = mix(r0, r1, k), R1 = mix(out0, out1, k), L = (A - E) * (R0 + R1) / 2;
				auto way = [=](float t) { return R0 + (R1 - R0) * (.35f * t + .65f * t * t * t); };
				V lo { 1e9f, 1e9f, z + i * up - 4 }, hi { -1e9f, -1e9f, z + i * up + 5 };
				for (int j = 0; j <= 20; j++) { const float t = j / 20.f, a = mix(A, E, t), R = way(t); const V c { g * R * std::cos(a), R * std::sin(a), 0 }; lo.x = std::min(lo.x, c.x - w - 1); lo.y = std::min(lo.y, c.y - w - 1); hi.x = std::max(hi.x, c.x + w + 1); hi.y = std::max(hi.y, c.y + w + 1); }
				feather(s, lo, hi, [=](V p) { const float a = std::atan2(p.y, p.x * g), R = std::hypot(p.x, p.y), t = (A - a) / (A - E), c = clamp01(t), slope = (R1 - R0) * (.35f + 1.95f * c * c) / L; return On { t, (R - way(c)) / std::sqrt(1 + slope * slope), L }; }, z + i * up, w, seed++);
			}
		};
		row(9, 64, 92, 112, -60, 20, 97, 134, 10.f, .9f, 7.2f);
		row(7, 62, 92, 112, -8, 33, 97, 128, 19.f, .8f, 6.6f);
		row(5, 60, 93, 111, 22, 42, 98, 121, 25.f, .7f, 6.2f);
		const V o { g * 40.f, 94, 0 };                                                                    // those behind the hood
		const float up[][3] = { { 80, 55, 6.4f }, { 66, 61, 7.0f }, { 52, 64, 7.4f }, { 38, 65, 7.6f }, { 25, 65, 7.6f }, { 12, 65, 7.6f }, { 0, 65, 7.6f }, { -12, 66, 7.4f } };
		for (int i = 0; i < 8; i++) {
			const float a = up[i][0] * PI / 180, L = up[i][1], w = up[i][2]; const V d { g * std::cos(a), std::sin(a), 0 }, n { d.y * g, -d.x * g, 0 }, foot = o; const V end = foot + d * L + n * (L * .13f);
			const float z = 1.f + i * 1.1f; const V lo { std::min(foot.x, end.x) - w - 3, std::min(foot.y, end.y) - w - 3, z - 4 }, hi { std::max(foot.x, end.x) + w + 3, std::max(foot.y, end.y) + w + 3, z + 5 };
			feather(s, lo, hi, [=](V p) { const V q = p - foot; const float t = dot(q, d) / L, c = clamp01(t); return On { t, dot(q, n) - L * .13f * c * c, L }; }, z, w, seed++);
		}
	}
}

// Who watches over the mana: a hood of white cloth, empty, between two gilded shoulders. `hood` and `wings` are each traced once
// more alone, to know what gives the light and what it lies behind.
inline void hood(Scene &s)
{
	const V at { 0, 121, 13 }; const float big = 1.10f;
	const auto in = [=](V w) { return tilt((w - at) * (1 / big), .10f); };
	const auto open = [](V p) { const float y = p.y + 7; return ellipsoid({ p.x * (1 + .012f * std::max(y, 0.f)), y, p.z - 17 }, { 14.6f, 22.5f, 19 }); };       // where a face would be
	const auto cloth = [](V p) {
		const float x = std::fabs(p.x); const V q { x, p.y, p.z };
		float d = ellipsoid(q - V { 0, 4, -3 }, { 21.5f, 26, 23 });
		d = smin(d, cone(q, { 0, 18, 8 }, { 0, 34.5f, -3 }, 8.5f, 1.6f), 9);                                         // drawn up to a point
		d = smin(d, cone(q, { 13, -12, 2 }, { 29, -26, 2 }, 11.0f, 8.0f), 10);                                       // and down over the shoulders
		if (d < 4) {
			const float a = std::atan2(p.x, p.z + 8), low = step(18, -18, p.y);
			const float f = std::sin(a * 6.5f + 1.5f * std::sin(p.y * .08f + 1) + (p.x > 0 ? .8f : 0)), g = std::sin(a * 15 + p.y * .13f + 1); d -= (1.9f * f * std::fabs(f) + .65f * g) * mix(.45f, 1.15f, low);                   // it falls in folds
			d += .9f * step(1.5f, .2f, x) * step(4, 14, p.y);                                                       // the seam
			d -= .10f * fbm(p * .5f, 3);
		}
		return d;
	};
	s.add({ -44, 82, -22 }, { 44, 164, 52 }, [=](V w) { const V p = in(w); return smax(cloth(p), -open(p), 1.2f) * big; }, [=](V w, V, float edge, float hollow) {
		const V p = in(w); const float a = fbm(p * .07f, 4), inside = step(1.6f, .2f, open(p)) ; Look l;
		l.color = mix(V { .42f, .43f, .46f }, V { .80f, .78f, .74f }, clamp01(.50f + edge * .7f + a * .6f)); l.color = mix(l.color, V { .13f, .13f, .16f }, clamp01(hollow * 1.1f)); l.color = mix(l.color, V { .006f, .006f, .009f }, inside); l.rough = .72f; return l; }, .55f, 1.8f);
	s.add({ -30, 88, 0 }, { 30, 156, 52 }, [=](V w) { const V p = in(w); const float o = open(p), c = cloth(p); return (std::hypot(std::max(std::fabs(o - .8f) - 1.3f, 0.f), c - .3f) - 1.0f) * .8f * big; }, gold(), .5f, 1.4f);     // its hem
	for (int g : { -1, 1 }) {
		for (int i = 2; i >= 0; i--) {                                                                    // the shoulder: three plates down the ring, each under the one above
			const float a = (63.f - i * 12.5f) * PI / 180, r = 98.5f - i * .5f; const V c { g * r * std::cos(a), r * std::sin(a), 11.f - i * 2.2f }; const V size { 20.0f - i * 2.2f, 17.0f - i * 1.8f, 15.5f - i * 1.7f };
			auto local = [=](V p) { V q = p - c; q.x *= g; return turn(q, PI / 2 - a); };                                  // x: from the glass outwards along the ring's width, y: up along the ring
			const V R { 27, 27, 21 };
			s.add(c - R, c + R, [=](V p) { const V q = local(p); const float e = ellipsoid(q, size); float d = std::max(std::fabs(e + 1.2f) - 1.2f, -q.y - size.y * .42f); d = std::min(d, std::hypot(e + .4f, q.y + size.y * .42f) - 1.35f);
				if (d < 3) { d -= .7f * step(1.1f, .3f, std::fabs(std::hypot(q.x, (q.y - 1) * 1.1f) - 8.5f)) * (i == 0 ? step(2, 5, q.z) : 0); d -= .16f * fbm(p * .35f, 3); } return d; }, gold(), .55f, 1.8f);
		}
	}
	const V c { 0, 90.5f, 26 };                                                                        // the clasp under the hood, with a sapphire
	s.add(c - V { 14, 14, 7 }, c + V { 14, 14, 9 }, [=](V p) { const V q = p - c; const float r = std::hypot(q.x, q.y), a = std::atan2(q.y, q.x), star = 9.2f + 2.6f * std::pow(std::fabs(std::cos(a * 4)), 6.f); return std::min(std::max(r - star, std::fabs(q.z + 1 + r * .16f) - 2.2f) * .6f, std::hypot(r - 6.6f, q.z - 1) - 1.6f); }, gold(), .55f, 1.4f);
	s.add(c - V { 7, 7, 4 }, c + V { 7, 7, 8 }, [=](V p) { const V q = p - c; float d = q.z - 4.4f; for (int k = 0; k < 8; k++) { const float a = k * PI / 4 + .2f; d = std::max(d, (std::cos(a) * q.x + std::sin(a) * q.y) * .70f + q.z * .71f - 5.6f); } return std::max({ d, std::hypot(q.x, q.y) - 6.0f, -q.z - 3 }); },
		[](V, V n, float, float) { Look l; const float k = clamp01(dot(n, norm({ .45f, -.55f, .70f }))); l.color = { .015f, .06f, .30f }; l.rough = .07f; l.glow = V { .04f, .24f, 1.1f } * (.25f + 1.6f * k * k * k); return l; }, .7f, .4f);
}

inline void angel(Scene &s)
{
	const V blue { .10f, .42f, 1.5f };
	glass(s, { .03f, .12f, .75f }); ring(s, steel(), gold(), blue * .8f, true); wings(s); hood(s);
}
