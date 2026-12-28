// The materials and the light that everything on the HUD shares, so that it looks like one piece of work.
#pragma once
#include "tracer.hpp"

inline V lerp3(V a, V b, V c, float t) { return t < .5f ? mix(a, b, t * 2) : mix(b, c, t * 2 - 1); }

inline Paint iron(V dark = { .16f, .15f, .15f }, V bright = { .62f, .58f, .53f })              // forged, black in the hollows, rubbed bare on the edges
{
	return [=](V p, V, float edge, float hollow) {
		const float a = fbm(p * .11f, 4), b = fbm(p * .55f + V { 9, 2, 5 }, 3), worn = clamp01(edge * 1.25f + b * .55f - .28f);
		Look l; l.color = mix(dark * (1 + .55f * a), bright, worn); l.color = mix(l.color, V { .13f, .065f, .035f }, clamp01(hollow * .75f + a * .5f - .1f) * .75f);
		l.metal = 1 - .65f * clamp01(hollow + a * .4f); l.rough = clamp01(mix(.50f, .27f, worn) + .16f * b + .2f * hollow); return l;
	};
}
inline Paint steel() { return iron({ .22f, .245f, .29f }, { .74f, .79f, .86f }); }
inline Paint gold()
{
	return [](V p, V, float edge, float hollow) {
		const float b = fbm(p * .5f, 3), worn = clamp01(edge * 1.1f + .35f + b * .5f - hollow * .9f);
		Look l; l.color = mix(V { .20f, .10f, .035f }, V { .98f, .68f, .30f }, worn); l.metal = mix(.5f, 1.f, worn); l.rough = mix(.55f, .26f, worn) + .08f * b; return l;
	};
}
inline Paint rock(V tone = { .30f, .285f, .27f })
{
	return [=](V p, V, float edge, float hollow) {
		const float a = fbm(p * .035f, 4), b = fbm(p * .30f, 4); Look l;
		l.color = tone * (1 + .55f * a + .40f * b) * (1 + .75f * edge) * (1 - .72f * hollow); l.rough = .82f + .1f * b; return l;
	};
}
inline Paint bone()
{
	return [](V p, V, float edge, float hollow) {
		const float a = fbm(p * .08f, 4), b = fbm(V { p.x * .6f, p.y * .22f, p.z * .5f }, 3);
		Look l; l.color = mix(V { .36f, .265f, .165f }, V { .74f, .62f, .44f }, clamp01(edge * .9f + .22f + a * .9f + b * .3f)); l.color = mix(l.color, V { .075f, .035f, .02f }, clamp01(hollow * 1.15f + b * .25f - .06f)); l.rough = .50f + .15f * b; return l;
	};
}
inline Paint marble()
{
	return [](V p, V, float edge, float hollow) {
		const float a = fbm(p * .05f, 4), vein = clamp01(crackle(p * .035f + V { 3, 8, 1 }));
		Look l; l.color = mix(V { .30f, .335f, .40f }, V { .70f, .735f, .78f }, clamp01(.30f + edge * .8f + a * .7f)); l.color = mix(l.color, V { .10f, .12f, .17f }, clamp01(hollow * 1.05f + vein * .22f)); l.rough = .42f + .15f * a; return l;
	};
}
inline Paint ember(V c) { return [=](V, V n, float, float) { Look l; l.color = { .02f, .02f, .02f }; l.glow = c * (.35f + .65f * clamp01(n.z)); return l; }; }

inline void light(Scene &s)
{
	s.lamps.push_back({ norm({ -.50f, .72f, .62f }), .16f, V { 1.0f, .88f, .72f } * 3.3f });       // the key, warm, from the upper left like in the game
	s.lamps.push_back({ norm({ .86f, .42f, -.12f }), .22f, V { .55f, .72f, 1.0f } * 3.0f });        // a cold rim from behind the right shoulder
	s.sky = [](V d) {                                                                              // two soft windows for the metal to mirror
		V c = mix(V { .035f, .032f, .035f }, V { .24f, .26f, .31f }, step(-.5f, .9f, d.y));
		const float a = dot(d, norm({ -.62f, .55f, .56f })), b = dot(d, norm({ .75f, .15f, .65f })), top = dot(d, norm({ .05f, .92f, .40f }));
		c += V { 1.0f, .90f, .75f } * 2.2f * step(.80f, .95f, a); c += V { .45f, .60f, .85f } * 1.0f * step(.86f, .97f, b); c += V { .85f, .88f, .95f } * .9f * step(.90f, .98f, top); return c;
	};
}
