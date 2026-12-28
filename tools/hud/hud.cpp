// The art of the PC's stone HUD (plan item 145): scripts/render_hud_art.sh builds and runs this.
//   hud places                                       writes scripts/ui/stone_places.gd: where everything stands
//   hud bar|medal|frame|plaque|fist|window|slab <out> <pixels a unit> <samples> [x0 x1]
// Units are pixels at 2560x1440; the bar's middle is x = 0 and the screen's lower edge y = 0, y goes up.
#include "orbs.hpp"
#include <cstring>
#include <memory>

struct Place { const char *name; float x, y, w, h; };                                               // its middle and its size
constexpr float ORB_X = 655, ORB_Y = 113, TOP = 156, SLOT_Y = 72, SLOT = 78, POTION = 62, MENU = 34, KEY_Y = 17;
static std::vector<Place> places()
{
	std::vector<Place> o; float x = -492.5f;
	auto row = [&](std::vector<const char *> names, float w) { for (const char *n : names) { o.push_back({ n, x + w / 2, SLOT_Y, w, SLOT }); x += w + 11; } x += 13; };
	row({ "quick_1", "quick_2", "quick_3", "quick_4" }, SLOT); row({ "attack", "right" }, SLOT); row({ "potion_life", "potion_mana", "potion_rejuv", "town_portal" }, POTION);
	const char *menu[] = { "character", "inventory", "spellbook", "quests", "automap", "menu" };
	for (int i = 0; i < 6; i++) o.push_back({ menu[i], x + MENU / 2 + (i % 3) * (MENU + 9), SLOT_Y + (i < 3 ? 22 : -22), MENU, MENU });
	o.push_back({ "xp", 0, 134, 962, 10 }); o.push_back({ "level", 0, 134, 158, 20 });
	return o;
}
static bool is(const Place &p, const char *a) { return !std::strcmp(p.name, a); }

// ---- a relief: how high the face is, and of what ----
enum { STONE, IRON, GOLD, DARK };
struct Relief {
	float x0, y0, x1, y1; int w, h; static constexpr float S = 4; std::vector<float> z; std::vector<uint8_t> m;
	Relief(float a, float b, float c, float d, const std::function<void(float, float, float &, int &)> &f) : x0(a), y0(b), x1(c), y1(d), w(int((c - a) * S) + 2), h(int((d - b) * S) + 2), z(size_t(w) * h), m(size_t(w) * h)
	{
#pragma omp parallel for schedule(dynamic, 8)
		for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) { float v = 0; int k = STONE; f(x0 + i / S, y0 + j / S, v, k); z[size_t(j) * w + i] = v; m[size_t(j) * w + i] = uint8_t(k); }
	}
	float at(float x, float y) const
	{
		const float u = std::min(std::max((x - x0) * S, 0.f), w - 1.01f), v = std::min(std::max((y - y0) * S, 0.f), h - 1.01f); const int i = int(u), j = int(v); const float *q = &z[size_t(j) * w + i];
		return mix(mix(q[0], q[1], u - i), mix(q[w], q[w + 1], u - i), v - j);
	}
	int of(float x, float y) const { const int i = std::min(std::max(int((x - x0) * S + .5f), 0), w - 1), j = std::min(std::max(int((y - y0) * S + .5f), 0), h - 1); return m[size_t(j) * w + i]; }
};
static void put(Scene &s, std::shared_ptr<Relief> r, float back, float high, V tone = { .125f, .118f, .115f })
{
	const Paint of[4] = { rock(tone), iron(), gold(), iron({ .045f, .042f, .042f }, { .20f, .18f, .16f }) };
	s.add({ r->x0, r->y0, back }, { r->x1, r->y1, high }, [=](V p) { const float z = r->at(p.x, p.y); return z < -500 ? 3.f : std::max(p.z - z, back - p.z) * .8f; },
		[=](V p, V n, float edge, float hollow) { return of[r->of(p.x, p.y)](p, n, edge, hollow); }, .55f, 2);
}
static float line2(float x, float y, float ax, float ay, float bx, float by) { const float u = x - ax, v = y - ay, c = bx - ax, d = by - ay, h = clamp01((u * c + v * d) / (c * c + d * d)); return std::hypot(u - c * h, v - d * h); }
static float rough(float x, float y) { return 1.1f * fbm(V { x * .05f, y * .05f, 2 }, 4) + .55f * fbm(V { x * .35f, y * .35f, 7 }, 3) - 2.2f * clamp01(crackle(V { x * .013f, y * .013f, 4 })); }
// A frame round a hole: d is the distance from the hole's edge, outwards.
static void frame(float d, float corner, float wide, float deep, float &z, int &k)
{
	if (d > wide + 1) return;
	const float f = 4.6f * step(-.2f, 1.5f, d) * step(wide + .8f, wide - 1.4f, d) - 1.5f * std::exp(-std::pow((d - wide * .58f) / .8f, 2.f));
	if (d > -.6f) { z = std::max(z, z * .3f + f); k = corner < wide + 3.5f ? GOLD : IRON; if (corner < wide + 3.5f) z += .9f; if (d < 1.5f) k = GOLD; }
	else { z = -deep; k = DARK; }
}
static float glyph(int i, float x, float y)                                                          // the menu's signs, 24 units wide: < 0 inside
{
	const float a = std::fabs(x);
	if (i == 0) return std::min(std::hypot(x, (y - 5) * .9f) - 5.2f, std::max(std::hypot(x, y + 11) - 10.5f, -y - 10.5f));                                                              // a head and shoulders
	if (i == 1) return std::min({ smin(std::hypot(x, (y + 3.2f) * 1.06f) - 8.6f, box2(x, y - 4, 3.6f, 3, 1), 2.5f), std::max(box2(x, y - 8.2f, 2.4f + (y - 6) * .9f, 2.6f, .5f), 6.6f - y) }) + (std::fabs(y - 5.2f) < .7f ? 1.4f : 0); // a tied pouch
	if (i == 2) { const float c = box2(x, y, 8.6f, 10.6f, 1.6f); return std::max({ c, -(std::fabs(x + 5.6f) - .55f), -(std::fabs((std::fabs(x - 1.8f) + std::fabs(y) * .8f) - 4.0f) - .75f) }); }                     // a book with a diamond on it
	if (i == 3) { float d = box2(x, y, 6.2f, 9.6f, .6f); d = std::min({ d, line2(x, y, -7.5f, 9.4f, 7.5f, 9.4f) - 2.1f, line2(x, y, -7.5f, -9.4f, 7.5f, -9.4f) - 2.1f }); for (float l : { 4.f, .3f, -3.4f }) d = std::max(d, -(box2(x, y - l, 3.8f, .62f, .3f))); return d; } // a scroll
	if (i == 4) { const float q = std::hypot(x, y), u = std::fabs(x), v = std::fabs(y), big = std::max(u, v), low = std::min(u, v); return std::min(std::fabs(q - 7.6f) - .75f, big + low * 3.2f - 11.6f); }                   // a compass
	float d = 9; for (float l : { 6.4f, 0.f, -6.4f }) d = std::min(d, box2(a, y - l, 9.6f, 1.75f, 1)); return d;                                                                           // three bars
}

static void bar(Scene &s)
{
	const auto all = places();
	auto r = std::make_shared<Relief>(-ORB_X, 0, ORB_X, TOP + 1, [&](float x, float y, float &z, int &k) {
		const float ax = std::fabs(x), ex = ax - (ORB_X - 65), low = y - 70; float out = std::max(ex, y - TOP);                                     // its ends turn in under the rings
		if (low < 0) out = std::max(out, std::hypot(std::max(ex + 70, 0.f), low) - 70);
		if (out > -.2f) { z = -999; return; }
		z = rough(x, y); k = STONE; const float e = -out;
		auto rail = [&](float d, float half) { if (std::fabs(d) < half) { z = 1.0f + 4.6f * std::sqrt(clamp01(1 - (d / half) * (d / half))) + .25f * fbm(V { x * .3f, y * .3f, 1 }, 2); k = IRON; } };
		rail(e - 4.5f, 4.5f); rail(TOP - 4.5f - y, 4.5f); { const float d = TOP - 11 - y; if (std::fabs(d) < 1.4f && e > 9) { z = 1.8f + 1.6f * std::sqrt(1 - d * d / 2); k = GOLD; } }
		for (const Place &p : all) {
			const float dx = x - p.x, dy = y - p.y, d = box2(dx, dy, p.w / 2, p.h / 2, 3); if (d > 26) continue;
			const float corner = std::hypot(std::fabs(dx) - p.w / 2, std::fabs(dy) - p.h / 2);
			if (is(p, "xp")) { frame(d, 99, 3.4f, 7, z, k); continue; }
			if (is(p, "level")) {                                                                                                  // a plate over the line's middle, pointed at both ends
				const float g = std::max(std::fabs(dy) - 12.5f, (std::fabs(dx) + std::fabs(dy) * .8f - p.w / 2 - 8) * .78f);
				if (g < 0) { z = 5.2f * step(0, -1.6f, g) - 6.2f * step(-3.0f, -4.4f, g); k = g > -3.4f ? GOLD : DARK; } continue; }
			const bool small = p.w < 40; frame(d, corner, small ? 3.6f : 5.4f, small ? 5 : 13, z, k);
			if (small && d < -.6f) { int i = 0; for (const char *n : { "character", "inventory", "spellbook", "quests", "automap", "menu" }) { if (is(p, n)) { const float g = glyph(i, dx, dy); if (g < 0) { z = -5 + 3.4f * std::sqrt(clamp01(-g / 2.6f)); k = GOLD; } } i++; } }
			if (!small) {                                                                                                         // the key's plate under the place
				const float w = is(p, "attack") || is(p, "right") ? 15 : 17, g = box2(dx, y - KEY_Y, w, 7.6f, 3);
				if (g < 3.2f) { frame(g, 99, 2.6f, 3.2f, z, k); }
			}
		}
		for (size_t i = 1; i < all.size(); i++) if (all[i].h == SLOT || is(all[i], "character")) {                                                       // a rod between the groups
			const Place &a = all[i - 1], &b = all[i]; const float l = a.x + a.w / 2, q = b.x - b.w / 2; if (q - l < 20) continue;
			const float dx = x - (l + q) / 2, dy = y - SLOT_Y; if (std::fabs(dx) > 9 || std::fabs(dy) > 58) continue;
			if (std::fabs(dx) < 3.2f && std::fabs(dy) < 46) { const float t = std::fmod(dy + 100, 7.f) / 7; z = 1.5f + (4.0f + .8f * step(.2f, .5f, t) * step(1, .7f, t)) * std::sqrt(clamp01(1 - dx * dx / 10.2f)); k = IRON; }
			for (float c : { -46.f, 0.f, 46.f }) { const float g = std::fabs(dx) + std::fabs(dy - c) * .8f - (c ? 5.6f : 7.4f); if (g < 0) { z = 3.5f - g * .75f; k = GOLD; } }
		}
	});
	put(s, r, -40, 12);
	for (const Place &p : all) if (p.h == SLOT || is(p, "xp")) { const float deep = p.h == SLOT ? -12.f : -6.4f; s.add({ p.x - p.w / 2, p.y - p.h / 2, deep - 2 }, { p.x + p.w / 2, p.y + p.h / 2, deep + 1 }, [=](V v) { return v.z - deep; }, ember({ .05f, .05f, .05f }), 1, 2, true); }
	s.at = { -ORB_X, ORB_Y, 18 }; demon(s); s.at = { ORB_X, ORB_Y, 18 }; angel(s); s.at = {};
}
// The medallion that holds the sign of a Warlock's demons: radius 33 for the sign, 0,0 is its middle.
static void medal(Scene &s)
{
	s.add({ -46, -46, -8 }, { 46, 46, 16 }, [](V p) {
		const float r = std::hypot(p.x, p.y), a = std::atan2(p.y, p.x); float d = smin(std::hypot(r - 38, p.z) - 4.6f, std::hypot(r - 34, p.z - 3) - 2.0f, .8f);
		if (d < 3) d += 1.0f * step(.9f, .2f, std::fabs(std::fmod(a / (2 * PI) * 28 + 28, 1.f) - .5f) / 28 * 2 * PI * r) * step(36, 38, r) - .3f * fbm(p * .35f, 3); return d;
	}, [](V p, V n, float e, float h) { return std::hypot(p.x, p.y) < 36 ? gold()(p, n, e, h) : iron()(p, n, e, h); }, .65f, 1.6f);
	for (int i = 0; i < 6; i++) { const float a = PI / 6 + i * PI / 3; const Tube t = Tube::through({ V { 36 * std::cos(a), 36 * std::sin(a), 3 }, V { 42 * std::cos(a), 42 * std::sin(a), 5 }, V { 48.5f * std::cos(a), 48.5f * std::sin(a), 3 } }, { 2.6f, 2.6f, .3f }, 8); V lo, hi; t.bounds(lo, hi, 1); s.add(lo, hi, [=](V p) { return t.d(p); }, iron(), .8f, 1.6f); }
	s.add({ -34, -34, -4 }, { 34, 34, 0 }, [](V p) { return p.z + 1.f; }, ember({ .1f, .02f, .02f }), 1, 2, true);
}
// A frame for one place, nine parts: 96 x 96 with a hole of 78 x 78 in its middle.
static void holder(Scene &s, float half, float out)
{
	put(s, std::make_shared<Relief>(-half - out, -half - out, half + out, half + out, [=](float x, float y, float &z, int &k) { z = -999; const float d = box2(x, y, half, half, 3); if (d < 5.6f) { z = 0; frame(d, std::hypot(std::fabs(x) - half, std::fabs(y) - half), 5.4f, 40, z, k); } }), -20, 12);
	s.add({ -half, -half, -14 }, { half, half, -11 }, [](V v) { return v.z + 12.f; }, ember({ .05f, .05f, .05f }), 1, 2, true);
}
static void fist(Scene &s)                                                                            // no weapon in the hand: a gauntlet, 78 x 78
{
	const float turn = -.32f, c = std::cos(turn), n = std::sin(turn);
	auto in = [=](V p) { return V { p.x * c - p.y * n, p.x * n + p.y * c, p.z }; };
	auto part = [&](const std::function<float(V)> &f, Paint paint) { s.add({ -37, -37, -14 }, { 37, 37, 24 }, [=](V p) { return f(in(p)); }, paint, .7f, 1.8f); };
	const Paint plate = steel(), dark = iron();
	for (int i = 0; i < 4; i++) {                                                                      // each finger: the first joint, and the second bent under it
		const float x = -13.5f + i * 9.1f, up = i == 0 || i == 3 ? -1.6f : 0;
		part([=](V p) { const float a = box(p - V { x, 13 + up, 4 }, { 4.1f, 7.2f, 6.5f }, 3.2f), b = box(p - V { x, 1.5f + up, 6.5f }, { 3.9f, 5.0f, 5.5f }, 3.0f); return std::min(a, b) - .15f * fbm(p * .4f, 3); }, plate);
		part([=](V p) { return len(p - V { x, 17.5f + up, 9.5f }) - 2.0f; }, gold());
	}
	part([](V p) { const V q = p - V { -2, -7.5f, 7.5f }; const float a = .25f; const V r { q.x * std::cos(a) - q.y * std::sin(a), q.x * std::sin(a) + q.y * std::cos(a), q.z }; return std::min(box(r, { 11.5f, 4.2f, 5.0f }, 3.6f), box(r - V { -12, 1.5f, -1.5f }, { 5.5f, 4.8f, 4.5f }, 3.6f)) - .15f * fbm(p * .4f, 3); }, plate);
	part([](V p) { return box(p - V { 0, -1, -2 }, { 19.0f, 14.5f, 5 }, 4); }, dark);
	part([](V p) { const float y = p.y + 24, w = 13.5f - y * .22f; const float d = std::max(box(p - V { 0, -24, 1 }, { w + 1.5f, 8.5f, 7.5f }, 3), std::hypot(p.x, (p.z + 9) * 1.1f) - w - 2.0f); return d - .3f * step(1.6f, .4f, std::fabs(std::fabs(y) - 6)); }, plate);
	part([](V p) { const float y = p.y + 31.2f; return std::hypot(y, std::hypot(p.x, (p.z + 9) * 1.1f) - 16.8f) - 1.5f + (p.z < -6 ? 3.f : 0.f); }, gold());
}
static void plaque(Scene &s)                                                                          // 160 x 48: words stand on it
{
	put(s, std::make_shared<Relief>(-80.f, -24.f, 80.f, 24.f, [](float x, float y, float &z, int &k) { z = -999; const float d = box2(x, y, 76, 20, 4); if (d > -.2f) return; const float e = -d; z = 5 * step(0, 1.8f, e) - 5.4f * step(4.2f, 6, e) + .2f * fbm(V { x * .3f, y * .3f, 3 }, 2); k = e < 4.8f ? GOLD : DARK; }), -10, 12);
}
static void window(Scene &s)                                                                          // the frame of a window: 400 x 400, 28 wide, its middle is empty
{
	put(s, std::make_shared<Relief>(-200.f, -200.f, 200.f, 200.f, [](float x, float y, float &z, int &k) {
		z = -999; const float d = -box2(x, y, 198, 198, 3); if (d < .2f || d > 20) return; const float ax = std::fabs(x), ay = std::fabs(y); z = 0; k = IRON;
		z = 6.5f * std::sqrt(clamp01(1 - std::pow((d - 5.5f) / 5.8f, 2.f))) + .3f * fbm(V { x * .25f, y * .25f, 1 }, 3);
		if (std::fabs(d - 13) < 1.9f) { z = 2.6f + 2 * std::sqrt(clamp01(1 - std::pow((d - 13) / 1.9f, 2.f))); k = GOLD; } else if (d > 11) z = std::max(.8f, 3.4f - (d - 11) * .5f);
		const float cx = 198 - ax, cy = 198 - ay, c = std::max(cx, cy), q = cx + cy; if (c < 34 && std::min(cx, cy) < 12 && q > 2) { z += 1.6f * step(34, 32, c) + .9f * std::exp(-std::pow((c - 28) / 1.2f, 2.f)); k = GOLD; if (c > 23 && c < 26) z -= 1.8f; } // caps on its corners
		const float g = std::hypot(cx - 9.5f, cy - 9.5f); if (g < 6.4f) { z = std::max(z, 6 + 3.6f * std::sqrt(1 - g * g / 41)); k = IRON; }
	}), -10, 16);
	s.add({ -182, -182, -3 }, { 182, 182, 0 }, [](V v) { return v.z + 1.5f; }, ember({ .05f, .05f, .05f }), 1, 2, true);        // the stone inside, for the frame's shadow on it
}
static void slab(Scene &s)                                                                            // the stone behind the words of a window, the bar's own (owner, 2026-12-28): 700 x 960
{
	put(s, std::make_shared<Relief>(-352.f, -482.f, 352.f, 482.f, [](float x, float y, float &z, int &k) { z = 1.6f * fbm(V { x * .012f, y * .012f, 3 }, 4) + .9f * rough(x * .8f, y * .8f); k = STONE; }), -20, 12);
}

int main(int argc, char **argv)
{
	const std::string what = argc > 1 ? argv[1] : "";
	if (what == "places") {
		std::printf("extends RefCounted\n\n## Written by tools/hud/hud.cpp (`hud places`), as its pictures are: where everything stands on the PC's bar, in pixels at\n## 2560x1440. x goes from the bar's middle, y from the screen's lower edge upwards; a Rect2 here has its corner at the upper left.\n\nconst TOP := %g\nconst ORB := Vector2(%g, %g)\nconst GLASS := 84.0\nconst PICTURE := Rect2(-820, -310, 1640, 310)\nconst KEY_Y := %g\nconst PLACES := {\n", TOP, ORB_X, ORB_Y, KEY_Y);
		for (const Place &p : places()) std::printf("\t&\"%s\": Rect2(%g, %g, %g, %g),\n", p.name, p.x - p.w / 2, -(p.y + p.h / 2), p.w, p.h);
		std::printf("}\n"); return 0;
	}
	if (argc < 5) return 1;
	Scene s; light(s); float b[4] = { -820, 0, 820, 310 };
	auto size = [&](float x, float y) { b[0] = -x; b[1] = -y; b[2] = x; b[3] = y; };
	if (what == "bar") bar(s); else if (what == "hood" || what == "wings") { s.at = { ORB_X, ORB_Y, 18 }; if (what == "hood") hood(s); else wings(s); s.at = {}; } else if (what == "medal") { medal(s); size(50, 50); } else if (what == "frame") { holder(s, 39, 9); size(48, 48); } else if (what == "plaque") { plaque(s); size(80, 24); } else if (what == "window") { window(s); size(200, 200); } else if (what == "fist") { fist(s); size(39, 39); } else if (what == "slab") { slab(s); size(350, 480); } else return 1;
	if (argc > 6) { b[0] = float(std::atof(argv[5])); b[2] = float(std::atof(argv[6])); }
	s.ready(); s.picture(argv[2], b[0], b[1], b[2], b[3], float(std::atof(argv[3])), std::atoi(argv[4])); return 0;
}
