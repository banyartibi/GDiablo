// Shared floor light curve (character lighting spec section 1). Included by d1de_25d_pbr.gdshader (floor)
// and entity_lit.gdshader (hero, monsters, Town NPCs) so the two cannot drift apart.
// Dungeon: colour = albedo * mix(vec3(FLOOR_MIN_AMB), FLOOR_LIGHT_TINT, light_map_value).
// Town: albedo is raised to FLOOR_TOWN_ALBEDO_EXP and multiplied by the daylight; the sun's relief term is
// FLOOR_SUN_MOD through the normal (floor: 0.90 + 0.10 * sun_diff).
const float FLOOR_MIN_AMB = 0.18;
const vec3 FLOOR_LIGHT_TINT = vec3(1.0, 0.95, 0.88);
const float FLOOR_TOWN_ALBEDO_EXP = 0.95;
const float FLOOR_SUN_MOD = 0.10;
