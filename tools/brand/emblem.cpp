// GDiablo's emblem and its name in gold, our own shapes, traced like the HUD's (tools/hud/). scripts/render_brand.sh builds and runs this.
//   emblem <what> <light> <out> <pixels a unit> <samples> <folder of the letters>
//     what:  all | core | horn | wing | title
//     light: all | lit (without what glows) | glow | s0..s4 (one lamp that walks from left to right)
#include "../hud/orbs.hpp"
#include <cstring>
#include <memory>
struct Letters {
	int w, h; float s, cx, cy; std::vector<float> d;
	explicit Letters(const std::string &file) { FILE *f = std::fopen(file.c_str(), "rb"); int a[2]; float b[3]; if (!f || std::fread(a, 4, 2, f) != 2 || std::fread(b, 4, 3, f) != 3) std::exit(2); w = a[0]; h = a[1]; s = b[0]; cx = b[1]; cy = b[2]; d.resize(size_t(w) * h); if (std::fread(d.data(), 4, d.size(), f) != d.size()) std::exit(2); std::fclose(f); }
	float operator()(float x, float y) const
	{
		const float u = std::clamp(x * s + cx, 0.f, w - 1.01f), v = std::clamp(cy - y * s, 0.f, h - 1.01f); const int i = int(u), j = int(v); const float a = u - i, b = v - j; auto at = [&](int p, int q) { return d[size_t(q) * w + p]; };
		return mix(mix(at(i, j), at(i + 1, j), a), mix(at(i, j + 1), at(i + 1, j + 1), a), b);
	}
};
static Paint oldgold()
{
	return [](V p, V, float edge, float hollow) {
		const float a = fbm(p * .045f, 3), b = fbm(p * .22f, 3), worn = clamp01(edge * 1.0f + .62f + a * .40f - hollow * 1.2f); Look l;
		l.color = mix(V { .22f, .095f, .025f }, V { 1.0f, .66f, .25f }, worn); l.metal = mix(.6f, 1.f, worn); l.rough = clamp01(mix(.50f, .22f, worn) + .10f * b); return l;
	};
}
static Paint coldsteel()
{
	return [](V p, V, float edge, float hollow) {
		const float a = fbm(p * .045f, 3), b = fbm(p * .22f, 3), worn = clamp01(edge * 1.0f + .60f + a * .40f - hollow * 1.2f); Look l;
		l.color = mix(V { .06f, .09f, .15f }, V { .66f, .78f, .95f }, worn); l.metal = mix(.6f, 1.f, worn); l.rough = clamp01(mix(.50f, .22f, worn) + .10f * b); return l;
	};
}
// letters cut like a roof, with a rim round their foot
static void carve(Scene &s, std::shared_ptr<Letters> L, float X, float Y, float z0, float body, float steep, float cap, const Paint &paint, std::function<float(V)> away = {})
{
	s.add({ -X, -Y, z0 - 6 }, { X, Y, z0 + body + cap * steep + 4 }, [=](V p) {
		const float e = (*L)(p.x, p.y), in = std::min(-e, cap), top = z0 + body + in * steep;
		float d = std::max(e, (p.z - top) * .72f); d = std::min(d, box2(e - .2f, p.z - z0 - 1.2f, 2.6f, 2.4f, 1.2f));
		d -= .30f * fbm(p * .07f, 2) * step(3, 0, d); if (away) d = std::max(d, -away(p)); return std::max(d, z0 - 5 - p.z);
	}, paint, .55f, 1.8f);
}
static void horn(Scene &s, std::vector<V> k, std::vector<float> r, float rings, float deep, float dark)
{
	const Tube c = Tube::through(k, r, 60); V lo, hi; c.bounds(lo, hi, 4);
	const auto wave = [=](float t, V p) { const float u = std::pow(t, .82f) * rings + .10f * fbm(p * .03f, 2), f = u - std::floor(u); return f < .82f ? step(0, .82f, f) : step(1.f, .82f, f); };
	s.add(lo, hi, [=](V p) {
		float t; V on; float d = c.d(p, &t, &on); if (d > 6) return d;
		const float a = std::atan2(on.z, std::hypot(on.x, on.y)); { const float much = deep * step(.98f, .45f, t); d -= much * (wave(t, p) - .4f); }
		d += .55f * std::pow(std::fabs(std::sin(a * 7 + 1.5f * fbm(p * .02f, 2))), 8.f) * step(1.f, .7f, t); return d - .20f * fbm(p * .16f, 3);      // fine grooves along it
	}, [=](V p, V, float edge, float hollow) {
		float t; c.d(p, &t); const float w = wave(t, p), a = fbm(p * .05f, 3), b = fbm(p * .5f, 3), tip = clamp01(t * 1.25f - .12f + a * .25f + dark); Look l;
		l.color = lerp3(V { .33f, .17f, .085f }, V { .13f, .070f, .045f }, V { .028f, .022f, .024f }, tip); l.color = mix(l.color, V { .78f, .50f, .27f }, clamp01(w * w * .55f + edge * .5f - .25f + b * .2f) * mix(.75f, .22f, tip)); l.color = l.color * (1 - .85f * clamp01(hollow + .35f * step(.16f, 0, w) * step(.95f, .6f, t)));
		l.rough = mix(.42f, .20f, tip) + .10f * b; l.glow = V { 2.2f, .30f, .04f } * (step(.14f, .0f, w) * step(.62f, .10f, t) * .55f); return l;
	}, .5f, 2.2f);
}
static void horns(Scene &s)
{
	auto P = [](float deg, float r, float z) { const float a = deg * PI / 180; return V { r * std::cos(a), r * std::sin(a), z }; };
	horn(s, { P(264, 113, 10), P(240, 121, 16), P(214, 129, 20), P(188, 133, 20), P(163, 134, 18), P(141, 141, 15), P(126, 158, 12), P(118, 184, 10), P(117, 214, 9) }, { 12, 20, 24, 23.5f, 21, 17, 12, 6.6f, .5f }, 17, 3.4f, 0);
	horn(s, { P(219, 136, 2), P(209, 158, 3), P(199, 172, 3), P(190, 192, 1) }, { 11, 9, 5.5f, .4f }, 5, 1.8f, .45f);
	horn(s, { P(189, 140, 2), P(179, 160, 3), P(170, 173, 3), P(162, 194, 1) }, { 10, 8, 5.0f, .4f }, 5, 1.6f, .45f);
}
// a feather: a quill, two vanes that hang to its sides, dark where the next one lies over it
static void plume(Scene &s, V lo, V hi, std::function<On(V)> on, float z0, float w, uint32_t seed)
{
	const float cut = .55f + .30f * (hash3(seed, 1, 3) % 100) * .01f, side = hash3(seed, 4, 4) & 1 ? 1.f : -1.f, lift = .8f * ((hash3(seed, 7, 2) % 100) * .01f - .5f);
	const auto wide = [=](float t, float v) {
		float k = std::min(1.f, .5f + t * 3); if (t > .70f) k *= std::sqrt(std::max(1 - std::pow((t - .70f) / .30f, 2.4f), 0.f)); const float e = clamp01(std::fabs(v) / w), u = (t - cut + .05f * e) / (.004f + .010f * e); if (v * side > 0) k *= 1 - .6f * std::exp(-u * u) * step(.3f, .8f, e); return w * k; };
	s.add(lo, hi, [=](V p) {
		const On o = on(p); const float e = std::fabs(o.v), W = wide(clamp01(o.t), o.v), q = clamp01(e / w), u = o.t * o.L;
		float top = z0 + lift + 4.2f * (1 - q * q) + 1.3f * std::exp(-o.v * o.v / .55f) * (1 - .7f * clamp01(o.t)) - 2.5f * step(.70f, 1, o.t);
		top += .11f * std::sin((u - e * 2.0f) * 3.4f + 2.f * fbm(p * .08f, 2)) * step(.5f, 1.5f, e);
		return std::max({ std::fabs(p.z - top + .9f) - .9f, (e - W) * .8f, -o.t * o.L, (o.t - 1) * o.L }) * .55f;
	}, [=](V p, V, float edge, float hollow) {
		const On o = on(p); const float t = clamp01(o.t), q = clamp01(std::fabs(o.v) / w), a = fbm(p * .06f + V { float(seed), 0, 0 }, 3), b = fbm(V { o.t * o.L * .05f, o.v * 1.3f, float(seed) }, 3); Look l;
		l.color = mix(V { .10f, .15f, .29f }, V { .80f, .83f, .88f }, clamp01(-.02f + 1.05f * std::pow(t, .8f) + edge * .25f + a * .45f + b * .35f - .35f * q * q)); l.color = mix(l.color, V { .03f, .06f, .16f }, clamp01(hollow * 1.2f)); l.rough = .48f;
		l.glow = V { .03f, .14f, .42f } * (.8f * t * t * t) + V { .30f, .55f, 1.0f } * (.35f * std::exp(-o.v * o.v / .4f) * step(.2f, .9f, t)); return l; }, .55f, 1.6f);
}
static void wing(Scene &s)
{
	uint32_t seed = 11;
	auto row = [&](int n, float a0, float a1, float r0, float r1, float e0, float e1, float out0, float out1, float z, float up, float w) {        // the innermost one ends highest
		for (int i = 0; i < n; i++) {
			const float k = i / float(n - 1), A = mix(a0, a1, k) * PI / 180, E = mix(e0, e1, k) * PI / 180, R0 = mix(r0, r1, k), R1 = mix(out0, out1, k), L = (E - A) * (R0 + R1) / 2;
			auto way = [=](float t) { return R0 + (R1 - R0) * (.25f * t + .75f * t * t * t); };
			V lo { 1e9f, 1e9f, z + i * up - 4 }, hi { -1e9f, -1e9f, z + i * up + 5 };
			for (int j = 0; j <= 24; j++) { const float t = j / 24.f, a = mix(A, E, t), R = way(t); const V c { R * std::cos(a), R * std::sin(a), 0 }; lo.x = std::min(lo.x, c.x - w - 2); lo.y = std::min(lo.y, c.y - w - 2); hi.x = std::max(hi.x, c.x + w + 2); hi.y = std::max(hi.y, c.y + w + 2); }
			plume(s, lo, hi, [=](V p) { const float a = std::atan2(p.y, p.x), R = std::hypot(p.x, p.y), t = (a - A) / (E - A), c = clamp01(t), slope = (R1 - R0) * (.25f + 2.25f * c * c) / L; return On { t, (R - way(c)) / std::sqrt(1 + slope * slope), L }; }, z + i * up, w, seed++);
		}
	};
	row(8, -84, -58, 112, 130, 74, 2, 178, 204, 0.f, 2.0f, 13.5f);
	row(6, -82, -54, 110, 128, 38, -12, 146, 176, 17.f, 1.7f, 12.0f);
	row(5, -80, -52, 108, 124, 6, -27, 127, 152, 28.f, 1.5f, 10.5f);
}
static void core(Scene &s, std::shared_ptr<Letters> g, std::shared_ptr<Letters> d)
{
	ring(s, iron({ .045f, .042f, .046f }, { .34f, .31f, .29f }), oldgold(), V { 1.9f, .45f, .08f }, false);
	s.add({ -86, -86, -22 }, { 86, 86, 8 }, [](V p) { const float r = std::hypot(p.x, p.y); const float z = -9 + 2.4f * fbm(p * .05f, 4) + .8f * fbm(p * .3f, 3) - 3.2f * clamp01(crackle(V { p.x * .024f, p.y * .024f, 9 })) + 7 * step(66, 86, r); return std::max((p.z - z) * .6f, r - 85.5f); }, [](V p, V n, float e, float h) {
		Look l = rock({ .022f, .020f, .023f })(p, n, e, h); const float c = clamp01(crackle(V { p.x * .024f, p.y * .024f, 9 })), t = step(-34, 34, p.x + .25f * p.y); l.glow = (V { 3.2f, .55f, .06f } * step(.42f, .0f, t) + V { .10f, .55f, 2.6f } * step(.58f, 1.f, t)) * (c * c * c * 1.2f); return l; }, .7f, 2.4f);
	// the monogram: the gold G stands before the D of cold steel, which is a step lower, and cuts a gap into it
	const V G { -24, 7, 20 }, D { 32, -9, 6 };
	s.at = G; carve(s, g, 84, 72, 0, 8, 1.05f, 9, oldgold()); s.at = D; carve(s, d, 84, 72, 0, 7, 1.05f, 9, coldsteel(), [=](V p) { const V q = p + D - G; return (*g)(q.x, q.y) - 4.2f; }); s.at = {};
	const V c { 0, -112, 34 };                                                                          // the clasp that holds horn and wing, an ember in it
	s.add(c - V { 26, 26, 22 }, c + V { 26, 26, 14 }, [=](V p) { const V q = p - c; const float r = std::hypot(q.x, q.y), a = std::atan2(q.y, q.x), star = 17.5f + 5.0f * std::pow(std::fabs(std::cos(a * 2)), 10.f) + 2.2f * std::pow(std::fabs(std::sin(a * 2)), 14.f); return std::min(std::max(r - star, std::fabs(q.z + 4 + r * .22f) - 6.f) * .55f, std::hypot(r - 12.2f, q.z - 1.5f) - 2.6f) ; }, oldgold(), .55f, 1.8f);
	s.add(c - V { 12, 12, 6 }, c + V { 12, 12, 13 }, [=](V p) { const V q = p - c; float d = q.z - 7.5f; for (int k = 0; k < 8; k++) { const float a = k * PI / 4 + .2f; d = std::max(d, (std::cos(a) * q.x + std::sin(a) * q.y) * .70f + q.z * .71f - 9.8f); } return std::max({ d, std::hypot(q.x, q.y) - 11.0f, -q.z - 5 }); },
		[](V, V n, float, float) { Look l; const float k = clamp01(dot(n, norm({ .45f, -.55f, .70f }))); l.color = { .30f, .04f, .01f }; l.rough = .07f; l.glow = V { 2.6f, .50f, .05f } * (.25f + 1.6f * k * k * k); return l; }, .7f, .4f);
}
int main(int argc, char **argv)
{
	if (argc < 7) return 1;
	const std::string folder = argv[6];
	const std::string what = argv[1], by = argv[2]; Scene s; light(s); const auto lamps = s.lamps; const auto sky = s.sky; const auto none = [](V) { return V {}; };
	if (by != "all") { s.lamps.clear(); s.sky = none; }
	if (by == "lit") { s.lamps = lamps; s.sky = sky; }
	if (by[0] == 's') { const float x = -1.5f + .75f * (by[1] - '0'); s.lamps.push_back({ norm({ x, .35f, .75f }), .07f, V { 1, .93f, .82f } * 3.6f }); }      // one light walks from left to right
	const bool dark = by != "all" && by != "glow";
	float X = 216, Y = 216, mid = 26;
	if (what == "title") { carve(s, std::make_shared<Letters>(folder + "/title.sdf"), 236, 46, 0, 6, 1.05f, 6, oldgold()); X = 240; Y = 46; mid = 0; }
	else { auto g = std::make_shared<Letters>(folder + "/g.sdf"), d = std::make_shared<Letters>(folder + "/d.sdf"); if (what == "all" || what == "core") core(s, g, d); if (what == "all" || what == "horn") horns(s); if (what == "all" || what == "wing") wing(s); }
	if (dark) for (Part &p : s.parts) { const Paint old = p.paint; p.paint = [old](V a, V n, float e, float h) { Look l = old(a, n, e, h); l.glow = {}; return l; }; }      // what glows is a light of its own
	s.ready(); s.picture(argv[3], -X, mid - Y, X, mid + Y, float(std::atof(argv[4])), std::atoi(argv[5])); return 0;
}
