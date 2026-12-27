shader_type spatial;

// A piece of the still picture in the game's world (scripts/remake/dungeon/still_picture.gd): a flat quad that looks, hides
// and takes light like the stone it was drawn from. `picture` is that stone in the light from above and the room's own, at the
// engine's full light; `glow` the same stone in the light of the lamps that stand there; `shape` says where each pixel lies and
// which way it faces. The engine's light map goes on here, and the hero's lantern, worked out by hand.
//
// still_picture.gd makes two kinds of it. Most tiles of a piece are STILL_PLAIN: no Godot light at all, for a phone's chip works out
// every one of them for every pixel. Where a figure keeps the light from above off, or a spell shines, the tile is drawn by the other
// kind: spells light it, and the light that a figure keeps off is taken away again. Without either both look the same.

render_mode specular_disabled, ambient_light_disabled, fog_disabled, cull_disabled;

#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_still_shape.gdshaderinc"

global uniform vec4 remake_still_lantern;         // the hero's lantern: where, and how far it reaches
global uniform vec4 remake_still_lantern_light;   // its light, linear; w: how bright the flames burn now

uniform sampler2D picture : filter_linear, repeat_disable;
uniform sampler2D glow : filter_linear, repeat_disable;
uniform highp sampler2D shape : filter_nearest, repeat_disable;
uniform float d_first;
uniform float d_range;
uniform float side;            // of the piece, in units
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0);   // of the piece that is shown: its corner and its size
uniform ivec2 tiles = ivec2(-1);   // and of its 8 x 8 tiles these, a bit each
uniform vec2 inside;           // of the textures: the piece's share, and the margin's
uniform float around;          // the room's own light, linear
uniform vec3 key_from;         // where the light from above comes from
uniform float key_energy;

const float LANTERN_DECAY = 1.1;   // RemakeDungeonLayer's lantern.omni_attenuation

void vertex() {
	UV = clamp(UV, part.xy, part.xy + part.zw);
	int i = int(UV2.x + 0.5);
	if ((((i < 32 ? tiles.x : tiles.y) >> (i & 31)) & 1) == 0) {
		UV = part.xy;          // all four corners in one place
	}
	VERTEX = vec3((UV.x - 0.5) * side, (0.5 - UV.y) * side, 0.0);
}

vec3 linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void fragment() {
	vec2 uv = UV * inside.x + inside.y;
	vec2 px = uv * vec2(textureSize(shape, 0));
	vec3 s = floor(texelFetch(shape, ivec2(px), 0).rgb * 255.0 + 0.5);
	bool nothing = s.b > 254.0;
#ifdef STILL_VEIL
	// see-through walls: one pixel in four is what lies behind them
	ivec2 on = ivec2(FRAGCOORD.xy) & ivec2(1);
	nothing = nothing || on.x + on.y == 2;
#endif
	if (nothing) {
		ALBEDO = vec3(0.0);
		DEPTH = 0.0;
	} else {
		float d = d_first + (s.r * 256.0 + s.g) / 65535.0 * d_range;
		vec3 n = still_face_unpack(s.b);
		vec3 facing = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
		// the depth is that of the pixel's middle: from there along the face to here, or a stain would sink into the floor it lies on
		vec2 off = (fract(px) - 0.5) * vec2(1.0, -1.0) * side / (inside.x * float(textureSize(shape, 0).x));
		d += clamp(dot(facing.xy, off) / max(facing.z, 0.2), -0.1, 0.1);
		vec3 at = vec3(VERTEX.xy, VERTEX.z - (d - d_first - d_range * 0.5));
		vec3 place = (INV_VIEW_MATRIX * vec4(at, 1.0)).xyz;
		float light = remake_light_sample_wall(place, n, 0.6);
		vec3 c = linear(texture(picture, uv).rgb) * light;
		vec3 stone = c / (around + key_energy * max(dot(n, key_from), 0.0));
		// as Godot's own lamp
		vec3 to = remake_still_lantern.xyz - place;
		float far = max(length(to), 0.0001);
		float edge = far / max(remake_still_lantern.w, 0.01);
		edge *= edge;
		edge = max(1.0 - edge * edge, 0.0);
		c += stone * remake_still_lantern_light.rgb * (max(dot(n, to), 0.0) / far * edge * edge * pow(far, -LANTERN_DECAY));
		c += linear(texture(glow, uv).rgb) * (2.0 * light * remake_still_lantern_light.w);   // 2: half as bright in there, for what is over 1
#ifdef STILL_PLAIN
		ALBEDO = c;
#else
		EMISSION = c;
		ALBEDO = stone;
		NORMAL = facing;
		LIGHT_VERTEX = at;
#endif
		vec4 clip = PROJECTION_MATRIX * vec4(at, 1.0);
		DEPTH = clip.z / clip.w;
	}
}

void light() {
	float shine = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * shine * (LIGHT_IS_DIRECTIONAL ? ATTENUATION - 1.0 : ATTENUATION);
}
