shader_type canvas_item;
render_mode unshaded;

// Diablo: Definitive Edition - Entity (Hero, Monster, Object) High-Definition Subpixel Upscaler
// Mode 0: xBRZ (4x/5x Rule-Based Vector Contour Reconstruction)
// Mode 1: SDF Silhouette Smoothing (Signed Distance Field Subpixel Alpha)
// Mode 2: Kuwahara / Fast Bilateral Filter (Edge-Preserving Dither Remover)
// Mode 3: AMD FSR 1.0 (EASU + RCAS Full-Screen Pass)
// Mode 4: Native 1:1 Direct Retro Pixel-Art (Authentic 1996)

#include "res://shaders/entity_color_step.gdshaderinc"
#include "res://shaders/remake/remake_depth_cut.gdshaderinc"   // Remake Cathedral: off unless remake_depth_cut

// In Godot 4 the fragment COLOR already holds texture(TEXTURE, UV) x modulate, and entity_color_step()
// samples the texture itself, so it gets the vertex COLOR (the node's modulate) instead. Passing the
// fragment COLOR squared the albedo (items, corpses, objects and missiles were drawn too dark until
// 2026-12-03; same fix as entity_lit.gdshader).
varying vec4 v_modulate;
varying vec2 v_remake_view2d;

void vertex() {
    v_modulate = COLOR;
    v_remake_view2d = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
    if (remake_depth_cut_discards(v_remake_view2d, SCREEN_UV)) {
        discard;
    }
    vec4 col = entity_color_step(TEXTURE, UV, v_modulate);
    // The passthrough path (mode 4) gives alpha 0 below 0.01, the smoothing modes below 0.005.
    if (col.a < 0.005) {
        discard;
    }
    COLOR = col;
}
