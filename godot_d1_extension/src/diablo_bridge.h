#ifndef DIABLO_BRIDGE_H
#define DIABLO_BRIDGE_H

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/canvas_texture.hpp>
#include <godot_cpp/classes/image_texture.hpp>
#include <godot_cpp/classes/audio_stream_wav.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <unordered_map>

namespace godot {

class DiabloBridge : public Node {
	GDCLASS(DiabloBridge, Node)

private:
	// The words of the two lists asked for in every frame, made once: a crowd's lists named theirs 2,000 times a frame (item 88).
	// Not static: a Variant must be gone before Godot is.
	struct ListKeys {
		const Variant id = "id";
		const Variant name = "name";
		const Variant type = "type";
		const Variant pos_x = "pos_x";
		const Variant pos_y = "pos_y";
		const Variant dir = "dir";
		const Variant hp = "hp";
		const Variant hp_raw = "hp_raw";
		const Variant max_hp = "max_hp";
		const Variant is_alive = "is_alive";
		const Variant is_walking = "is_walking";
		const Variant mode = "mode";
		const Variant anim_frame = "anim_frame";
		const Variant is_visible = "is_visible";
		const Variant action = "action";
		const Variant hp_pct = "hp_pct";
		const Variant is_own = "is_own";
		const Variant tile_x = "tile_x";
		const Variant tile_y = "tile_y";
		const Variant target_x = "target_x";
		const Variant target_y = "target_y";
		const Variant has_target = "has_target";
		const Variant goal = "goal";
		const Variant plan_valid = "plan_valid";
		const Variant plan_from_x = "plan_from_x";
		const Variant plan_from_y = "plan_from_y";
		const Variant plan_dir_x = "plan_dir_x";
		const Variant plan_dir_y = "plan_dir_y";
		const Variant plan_jitter = "plan_jitter";
		const Variant plan_age = "plan_age";
		const Variant plan_tick = "plan_tick";
		const Variant tick_now = "tick_now";
		const Variant width = "width";
		const Variant height = "height";
		const Variant light_flag = "light_flag";
		const Variant pre_flag = "pre_flag";
		const Variant pact = "pact";
		const Variant cel = "cel";
	};
	const ListKeys keys_;
	bool engine_started = false;
	mutable std::unordered_map<int, Ref<ImageTexture>> item_texture_cache;
	// A wall, floor or archway picture of the level; `lit` is the same picture with its light maps
	// (engine/light_maps.hpp), made when first asked for.
	struct LevelPicture {
		Ref<ImageTexture> plain;
		Ref<Image> pixels; // the input of `lit`, dropped when that is made (reading `plain` back would wait for the GPU)
		Ref<CanvasTexture> lit;
		float gamma = 1.0F; // the Gamma option's exponent that is in the colours
	};
	std::unordered_map<int, LevelPicture> piece_pictures;
	std::unordered_map<int, LevelPicture> special_pictures;
	int64_t light_map_cost_us = 0; // spent on light maps since the last clear
	Ref<CanvasTexture> light_picture(LevelPicture &picture);
	mutable std::unordered_map<int, Ref<ImageTexture>> durability_texture_cache;
	mutable std::unordered_map<int, Ref<ImageTexture>> cursor_texture_cache;

protected:
	static void _bind_methods();

public:
	DiabloBridge();
	~DiabloBridge();

	// Engine Lifecycle
	bool init_engine(const String &mpq_dir);
	bool start_tool_run(const String &data_dir, const PackedStringArray &extra_args);
	int get_engine_exit_status() const;
	String take_fatal_error();
	void step_tick();
	bool is_engine_ready() const;
	bool is_engine_running() const;
	bool is_video_playing() const;
	bool is_quit_requested() const;
	void quit_engine();

	// Real-Time Direct Memory Access (Zero IPC, pure C++ memory pointers!)
	Vector2i get_player_tile_pos() const;
	Vector2 get_player_norm_pos() const;
	int get_player_hp() const;
	int get_player_max_hp() const;
	int get_player_mana() const;
	int get_player_max_mana() const;
	int get_player_item_flags() const;
	int get_player_hp_raw() const;
	int get_player_max_hp_raw() const;
	int get_player_held_life() const;
	Dictionary get_pact_state() const;
	int get_player_mana_raw() const;
	int get_player_max_mana_raw() const;
	// Draws one value from the engine's own RNG stream. Advances the stream exactly like gameplay
	// does, so a native mirror can be compared draw-for-draw against the real generator.
	int engine_generate_rnd(int bound);
	// Inputs and verdict of the engine's IsBridgeSafeToRead(), for parity-testing the native
	// mirror of the level-transition safety contract.
	Dictionary get_read_gate_state() const;
	Dictionary get_messages(int after_id) const;
	Dictionary get_cursor_target() const;
	// Level transition trigger tiles (walking onto one changes level). Needed to drive a real
	// transition from a soak instead of only sampling the steady state.
	Array get_level_triggers() const;
	int get_player_gold() const;
	int get_player_class() const;
	int get_current_level() const;
	int get_dungeon_type() const;
	int get_set_level_num() const;
	bool is_left_panel_open() const;
	bool is_right_panel_open() const;
	Rect2 get_left_panel_rect() const;
	Rect2 get_right_panel_rect() const;
	bool is_speedbook_open() const;
	Rect2 get_speedbook_rect() const;
	int get_player_level() const;
	int get_player_xp() const;
	int get_player_next_xp() const;
	int get_player_spell() const;
	int get_player_spell_type() const;
	Array get_belt_items() const;
	void use_belt_slot(int slot_index);
	// Native item-use authority: queue a belt use that carries the effect the Godot logic layer
	// decided, instead of letting the engine compute it. See D1NativeItemEffect in
	// DevilutionX/Source/engine/render_bridge.hpp for the field meanings.
	void use_belt_slot_native(int slot_index, int misc_id, int hp_mode, int hp_delta,
	    int mana_mode, int mana_delta, int str_delta, int mag_delta, int dex_delta, int vit_delta);
	// How many native decisions were dropped because they did not match the item the engine used.
	int get_native_item_fallbacks() const;
	void click_belt_slot(int slot_index);
	bool is_game_running() const;
	bool is_level_loading() const;
	Vector2i get_loading_level() const;
	bool is_modal_active() const;
	bool is_text_input_active() const;
	bool is_player_dead() const;
	int get_modal_type() const;
	// Native modal overlay data for pause/gamemenu and dialog/store menus.
	Array get_current_menu_items() const; // [{"text", "enabled", "selectable", "price"}] for the active menu
	int get_modal_selection_index() const; // visible selected row index (-1 none)
	int get_store_gold() const; // Player's gold amount in store (-1 if not rendering gold)
	void activate_modal_item(int index);
	void select_modal_item(int index);
	Dictionary get_store_page() const; // {first, max} of an open shop list, {} without one
	void scroll_store(int items);
	bool is_qtext_active() const;
	Array get_qtext_lines() const;
	String get_qtext_title() const;
	void dismiss_qtext();
	bool is_automap_active() const;
	/** The level as the hero knows it: level, cells (40 x 40 x what, how, how well known), words, ways; {} when there is none. */
	Dictionary get_map_level() const;
	/** big, small, scale, middle, players, items; {} when there is no map. In places of the map, not cells. */
	Dictionary get_map_state() const;
	Ref<ImageTexture> get_spell_icon_texture(int spell_id, int spell_type);
	Ref<ImageTexture> get_belt_item_texture(int slot_index);
	bool has_hover_item() const;
	Dictionary get_hover_item_info() const;
	Array get_available_spells() const;
	void select_spell(int spell_id, int spell_type);
	Dictionary get_potion_summary() const;
	void use_smart_potion(int category);
	Dictionary get_town_portal_summary() const;
	void use_smart_town_portal();
	Dictionary get_target_monster_summary(int target_id = -1) const;
	void bind_spell_hotkey(int spell_id, int spell_type, int slot_idx);
	void quick_cast_hotkey(int slot_idx);
	int get_zoom_mode() const;

	// Native Godot Options menu (Music/Sound/Gamma/Speed).
	// Getters return raw D1 units; setters are queued to the engine thread.
	int get_music_volume() const;  // -1600..0 (-1600 = mute, 0 = max)
	int get_sound_volume() const;  // -1600..0
	int get_gamma() const;         // 30..100 (vanilla slider range)
	int get_speed() const;         // ticks per second: 20..50
	void set_music_volume(int volume);
	void set_sound_volume(int volume);
	void set_gamma(int gamma);
	void set_speed(int tick_rate);

	// Native Godot Diablo IV Character Sheet & Quest Log
	Dictionary get_character_info() const;
	void add_attribute_point(int attr_idx);
	bool is_character_open() const;
	void toggle_character_sheet();

	Array get_quests_info() const;
	void select_quest(int quest_idx);
	bool is_quest_log_open() const;
	void toggle_quest_log();

	bool is_inventory_open() const;
	void toggle_inventory();
	void set_active_ui_panel(int panel);
	void close_all_ui_panels();
	int get_active_ui_panel() const;
	// R-5 two side panels (left/right independently), panel read-back and the HUD's change keys.
	void set_ui_panels(int left, int right);
	Vector2i get_ui_panels() const;
	PackedInt64Array get_hud_state_hashes() const;

	// Native Godot Diablo IV Inventory
	int get_inventory_version() const;
	Array get_player_equipment() const;
	Array get_player_backpack() const;
	Dictionary get_player_hold_item() const;
	bool has_held_item() const;
	bool drop_held_item();
	Ref<ImageTexture> get_item_texture(int curs_id);
	void click_inventory_slot(int slot_type, int slot_idx, bool is_shift = false, bool is_ctrl = false);
	void use_inventory_slot(int slot_type, int slot_idx);
	// Native item-use authority for inventory/belt-container use. Same payload as
	// use_belt_slot_native; see D1NativeItemEffect in render_bridge.hpp.
	void use_inventory_slot_native(int slot_type, int slot_idx, int misc_id, int hp_mode, int hp_delta,
	    int mana_mode, int mana_delta, int str_delta, int mag_delta, int dex_delta, int vit_delta);
	int get_cursor_id() const;
	int get_rng_seed() const; // vanilla LCG state (native logic parity harness)
	// LCG state captured at the moment the last queued bridge action executed on the engine
	// thread, plus that action's D1BridgeActionType. Needed for bit-exact parity predictions:
	// the engine consumes RNG between a Godot-thread seed read and the drain.
	int get_last_action_rng_seed() const;
	int get_last_action_end_seed() const;
	int get_last_action_type() const;
	// Execution counter of drained bridge jobs: proves a pushed job actually ran on the engine
	// thread (poll until it increments instead of guessing with a fixed sleep).
	int get_last_action_seq() const;
	Dictionary get_last_tick_rng() const;
	void stage_plan_step(int monster_id, int from_x, int from_y, int dir_dx, int dir_dy, int plan_tick, int goal_x, int goal_y);
	Dictionary get_staged_plan_stats() const;
	void cancel_targeting_cursor();
	Ref<ImageTexture> get_cursor_texture(int curs_id);
	Array get_player_durability_warnings() const;
	Ref<ImageTexture> get_durability_icon(int frame_idx);
	Ref<ImageTexture> get_durability_icon_composite(int icon_idx, int durability);

	// Native Godot Diablo IV Stash
	bool is_stash_open() const;
	void close_stash();
	Dictionary get_stash_info() const;
	Array get_stash_items() const;
	void stash_change_page(int delta);
	void stash_set_page(int page);
	void click_stash_slot(int cell_idx, bool is_shift = false, bool is_ctrl = false);
	void stash_withdraw_gold(int amount);

	// R-5b: the gold split / withdraw dialogs (Godot-drawn while the vanilla HUD is hidden).
	Dictionary get_gold_dialog_info() const;
	void gold_dialog_set_value(int value);
	void gold_dialog_confirm();
	void gold_dialog_cancel();
	void gold_dialog_open_withdraw();

	// Native Godot Diablo IV SpellBook
	bool is_spell_book_open() const;
	void toggle_spell_book();
	int get_spell_book_page() const;
	int get_spell_book_pages() const;
	void set_spell_book_page(int page);
	Dictionary get_spell_info(int spell_id, int spell_type) const; // one entry, whatever the page
	Array get_spell_book_entries() const;
	void select_spell_book_entry(int spell_id, int spell_type);

	// Native Godot Menu Bridge (Main Menu, Character Select, New Hero)
	int get_menu_mode() const; // 0 = None, 1 = MainMenu, 2 = CharacterSelect
	bool is_hellfire() const;
	bool is_class_allowed(int hero_class) const;
	Array get_allowed_classes() const;
	String get_language_code() const;
	void menu_select_single_player();
	void menu_select_multiplayer();
	void menu_show_credits();
	void menu_exit_game();
	Array get_hero_list() const;
	Dictionary get_class_base_stats(int hero_class) const;
	String get_random_hero_name(int hero_class) const;
	bool create_hero(const String &name, int hero_class);
	bool delete_hero(int save_num);
	void launch_hero_game(int save_num, int difficulty, bool load_saved);
	void cancel_hero_select();

	// Native Godot Full DevilutionX Settings Bridge
	Array get_settings_categories() const;
	Array get_settings_entries(int category_id) const;
	void set_setting_bool(int category_id, int entry_id, bool value);
	void set_setting_list(int category_id, int entry_id, int list_index);
	void save_settings();

	// V-Sync & Show FPS state (Graphics category) for the Godot host window.
	bool get_vsync_enabled() const;
	int get_fps_limit() const;
	bool get_show_fps() const;

	// Definitive Edition (D1DE) display effect states (Mode 0), polled by the Godot side.
	bool get_d1de_torchlight() const;
	int get_d1de_fog_level() const;
	int get_d1de_color_profile() const;
	int get_d1de_hdr_level() const;
	int get_d1de_upscaler_mode() const;
	int get_d1de_relief_mode() const;
	bool get_d1de_wet_floor() const;
	bool get_d1de_effects() const;

	// Backward-compatibility aliases
	bool get_resurrected_torchlight() const;
	int get_resurrected_fog_level() const;
	int get_resurrected_color_profile() const;
	int get_resurrected_hdr_level() const;
	int get_resurrected_upscaler_mode() const;
	int get_resurrected_relief_mode() const;
	bool get_resurrected_wet_floor() const;

	// Direct 112x112 Dungeon Grid Access for Godot TileMap / GridMap
	PackedInt32Array get_dungeon_grid() const;
	int get_dungeon_tile(int x, int y) const;
	int get_dungeon_piece_id(int x, int y) const;
	PackedByteArray get_dungeon_solidity_grid() const;

	// Native Godot 2.5D Tile Piece Extraction & Caching
	Dictionary get_dungeon_piece_data(int piece_id) const;
	Ref<ImageTexture> get_dungeon_piece_texture(int piece_id);
	Ref<CanvasTexture> get_dungeon_piece_lit_texture(int piece_id);
	void clear_dungeon_piece_cache();
	int64_t get_light_map_cost_us() const;

	// Special CELs (Archways, Column Tops, Doorways)
	PackedInt32Array get_dungeon_special_grid() const;
	Dictionary get_special_cel_data(int special_id) const;
	Ref<ImageTexture> get_special_cel_texture(int special_id);
	Ref<CanvasTexture> get_special_cel_lit_texture(int special_id);

	// Per-Tile Lighting & Transparency (Fog of War & Room Transparency)
	PackedByteArray get_dungeon_light_grid() const;
	PackedByteArray get_dungeon_flags_grid() const;
	PackedByteArray get_dungeon_trans_grid() const;
	PackedByteArray get_dungeon_trans_mask() const;
	PackedByteArray get_trans_list() const;
	void set_zoom_vision_radius(int radius);

	// Native Godot 2.5D Dungeon Objects (Torches, Barrels, Chests, Shrines)
	Array get_active_objects() const;
	Dictionary get_object_sprite_data(int object_id) const;

	// Native Godot 2.5D Ground Items & Loot
	Array get_active_items() const;
	Dictionary get_ground_item_sprite_data(int item_id) const;
	bool is_item_label_highlight_enabled() const;

	// Native Godot 2.5D Corpses & Fallen Monsters
	Array get_active_corpses() const;
	Dictionary get_corpse_sprite_data(int corpse_idx, int dir) const;

	// Coordinate Mapping
	Vector2i map_world_to_screen(const Vector2 &world_pos) const;

	// Native Godot 2.5D Missiles & Spell Projectiles
	Array get_active_missiles() const;
	Dictionary get_missile_sprite_data(int missile_id) const;

	// Native 3D World & Entity Tracking
	Dictionary get_player_continuous_pos() const;
	/** near: only the monsters whose feet are in this part of the game view's 2D world; an empty one means all. */
	Array get_active_monsters_data(const Rect2 &near = Rect2()) const;
	/** Grows by one with every step of the game's logic (20 a second). */
	int64_t get_game_tick() const;
	void frame_read() const;
	Dictionary get_player_sprite_data() const;
	Dictionary get_monster_sprite_data(int monster_id) const;

	// Direct Input Routing (In-memory C++ event dispatch, no SHM!)
	void send_input(int type, int code, int state, int x, int y);
	void send_key_event(int keycode, bool pressed);
	/** The engine's code (host/keys.hpp) for one of Godot's KEY_ codes; an engine code comes back unchanged. */
	static int32_t godot_to_host_key(int64_t godot_keycode);
	/// One file out of an MPQ archive, also of one inside a program (Blizzard's demo installer). Empty when it is not there. Needs no engine.
	static PackedByteArray read_from_archive(const String &archive, const String &file);
	static PackedByteArray lit_bytes(const PackedByteArray &levels, const PackedByteArray &lut, const PackedByteArray &shown);
	void send_click_to_tile(int tile_x, int tile_y, int button_mask = 1);
	void interact_with_item(int item_id, int tile_x = -1, int tile_y = -1);
	void interact_with_object(int object_id, int tile_x = -1, int tile_y = -1);
	void interact_with_monster(int monster_id);
	void walk_to_tile(int tile_x, int tile_y);

	// Touch controls (plan item 88): the pad's own targets and actions, chosen for a thumb.
	void set_touch_controls(bool on);
	bool run_key_action(const String &key, bool pressed);
	void set_host_keys(bool on);
	/** The item whose name on the floor the mouse is on, -1 for none: a click then means that item, wherever it lies. */
	void set_item_label_under_mouse(int item_id);
	/** One button for everything: strikes at an enemy near, held on and on; else picks up, opens, talks, takes the stairs. */
	void touch_main(bool pressed);
	/** What touch_main() would do now: {"kind": "attack"|"talk"|"open"|"pickup"|"stairs"|"none", "cell": Vector2i}. */
	Dictionary get_touch_target() const;
	Dictionary get_checkpoint() const;
	Dictionary get_checkpoint_picture(bool active) const;
	Dictionary get_checkpoint_list() const;
	void travel_to_checkpoint(int level);
	void close_checkpoint_list();
	Dictionary dev_checkpoint_trial() const;
	void cast_at_nearest(int slot);
	void cast_from_bar(int slot);
	void cast_at_cell(int slot, const Vector2i &cell);
	void talk_to_towner(int towner);
	void equip_item(int cell, int body);
	void take_off(int body);
	void drop_item(int container, int index);
	void move_item(int from, int from_index, int to, int to_index);
	void stow_held_item(bool on_floor);
	Dictionary get_store_goods() const; // {} without an open shop list
	Vector2i get_store_rev() const; // (list open, deals made): changes when get_store_goods() does
	void store_deal(int index);
	Dictionary get_store_answer() const;
	void use_cursor_at(const Vector2i &cell);
	void use_cursor_on_item(int container, int index);
	int get_cursor_spell() const;
	Dictionary get_item_answer() const;
	int save_on_leave();
	Dictionary get_leave_save() const;
	bool has_leave_copy(int save_num) const;
	bool take_back_leave_copy(int save_num);
	PackedByteArray read_hero_file(int save_num);
	Dictionary look_at_hero_file(const PackedByteArray &bytes);
	int take_hero_file(int over);
	bool dev_warp_to_level(int level);
	bool dev_save_hero_copy(int target_slot, int suffix);
	int get_dev_save_hero_status();
	bool dev_load_save_slot(int slot);
	bool dev_debug_command(int command, int arg);
	String dev_class_rules();
	void set_game_logic_hold(bool hold);   // plan item 63
	bool is_game_logic_held() const;

	// Direct Video Frame Access (In-memory blit directly to Godot Image)
	PackedByteArray get_frame_bytes();
	int get_frame_width() const;
	int get_frame_height() const;
	int get_frame_id() const;
	bool update_image_texture(Ref<ImageTexture> p_texture);

	// Audio & Asset Interception
	Array poll_audio_events();
	PackedVector2Array pop_video_pcm(int max_frames);
	Dictionary get_video_audio_state() const;
	PackedByteArray get_asset_bytes(const String &path);
	Ref<AudioStreamWAV> load_wav_stream(const String &path, bool loop = false);

	// Native Godot 3D Lighting, Shadows & GPUParticles
	Array get_active_lights() const;
	Array get_wall_occluders() const;
	Array poll_visual_events();
	Array poll_combat_events();
};

} // namespace godot

#endif // DIABLO_BRIDGE_H
