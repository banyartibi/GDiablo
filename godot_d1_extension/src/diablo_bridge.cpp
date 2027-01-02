#include "diablo_bridge.h"
#include "host/environment.hpp"

#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/classes/display_server.hpp>
#include <godot_cpp/classes/global_constants.hpp>
#include <godot_cpp/classes/image.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include "engine/light_maps.hpp"
#include "engine/render_bridge.hpp"
#include "host/keys.hpp"
#include "mpq/mpq_reader.hpp"
#include "leave_save.h"      // HasLeaveCopy
#include "engine/sound.h"    // sound_get_or_set_music_volume / sound_get_or_set_sound_volume
#include "engine/sound_defs.hpp" // VOLUME_MIN
#include "engine/palette.h"  // UpdateGamma (0 = read-only)
#include "multi.h"           // sgGameInitInfo.nTickRate
#include "engine/random.hpp"  // GetLCGEngineState (vanilla LCG, for native logic parity)

using namespace godot;

void DiabloBridge::_bind_methods() {
	ClassDB::bind_method(D_METHOD("init_engine", "mpq_dir"), &DiabloBridge::init_engine);
	ClassDB::bind_method(D_METHOD("start_tool_run", "data_dir", "extra_args"), &DiabloBridge::start_tool_run);
	ClassDB::bind_method(D_METHOD("get_engine_exit_status"), &DiabloBridge::get_engine_exit_status);
	ClassDB::bind_method(D_METHOD("take_fatal_error"), &DiabloBridge::take_fatal_error);
	ClassDB::bind_method(D_METHOD("step_tick"), &DiabloBridge::step_tick);
	ClassDB::bind_method(D_METHOD("is_engine_ready"), &DiabloBridge::is_engine_ready);
	ClassDB::bind_method(D_METHOD("is_engine_running"), &DiabloBridge::is_engine_running);
	ClassDB::bind_method(D_METHOD("is_video_playing"), &DiabloBridge::is_video_playing);
	ClassDB::bind_method(D_METHOD("is_quit_requested"), &DiabloBridge::is_quit_requested);
	ClassDB::bind_method(D_METHOD("quit_engine"), &DiabloBridge::quit_engine);

	// Player Stats & Status
	ClassDB::bind_method(D_METHOD("get_player_tile_pos"), &DiabloBridge::get_player_tile_pos);
	ClassDB::bind_method(D_METHOD("get_player_norm_pos"), &DiabloBridge::get_player_norm_pos);
	ClassDB::bind_method(D_METHOD("get_player_hp"), &DiabloBridge::get_player_hp);
	ClassDB::bind_method(D_METHOD("get_player_max_hp"), &DiabloBridge::get_player_max_hp);
	ClassDB::bind_method(D_METHOD("get_player_mana"), &DiabloBridge::get_player_mana);
	ClassDB::bind_method(D_METHOD("get_player_max_mana"), &DiabloBridge::get_player_max_mana);
	ClassDB::bind_method(D_METHOD("get_player_item_flags"), &DiabloBridge::get_player_item_flags);
	ClassDB::bind_method(D_METHOD("get_player_hp_raw"), &DiabloBridge::get_player_hp_raw);
	ClassDB::bind_method(D_METHOD("get_player_max_hp_raw"), &DiabloBridge::get_player_max_hp_raw);
	ClassDB::bind_method(D_METHOD("get_player_held_life"), &DiabloBridge::get_player_held_life);
	ClassDB::bind_method(D_METHOD("get_pact_state"), &DiabloBridge::get_pact_state);
	ClassDB::bind_method(D_METHOD("get_player_mana_raw"), &DiabloBridge::get_player_mana_raw);
	ClassDB::bind_method(D_METHOD("get_player_max_mana_raw"), &DiabloBridge::get_player_max_mana_raw);
	ClassDB::bind_method(D_METHOD("engine_generate_rnd", "bound"), &DiabloBridge::engine_generate_rnd);
	ClassDB::bind_method(D_METHOD("get_read_gate_state"), &DiabloBridge::get_read_gate_state);
	ClassDB::bind_method(D_METHOD("get_messages", "after_id"), &DiabloBridge::get_messages);
	ClassDB::bind_method(D_METHOD("get_cursor_target"), &DiabloBridge::get_cursor_target);
	ClassDB::bind_method(D_METHOD("get_level_triggers"), &DiabloBridge::get_level_triggers);
	ClassDB::bind_method(D_METHOD("get_player_gold"), &DiabloBridge::get_player_gold);
	ClassDB::bind_method(D_METHOD("get_player_class"), &DiabloBridge::get_player_class);
	ClassDB::bind_method(D_METHOD("get_current_level"), &DiabloBridge::get_current_level);
	ClassDB::bind_method(D_METHOD("get_dungeon_type"), &DiabloBridge::get_dungeon_type);
	ClassDB::bind_method(D_METHOD("get_set_level_num"), &DiabloBridge::get_set_level_num);
	ClassDB::bind_method(D_METHOD("is_left_panel_open"), &DiabloBridge::is_left_panel_open);
	ClassDB::bind_method(D_METHOD("is_right_panel_open"), &DiabloBridge::is_right_panel_open);
	ClassDB::bind_method(D_METHOD("get_left_panel_rect"), &DiabloBridge::get_left_panel_rect);
	ClassDB::bind_method(D_METHOD("get_right_panel_rect"), &DiabloBridge::get_right_panel_rect);
	ClassDB::bind_method(D_METHOD("is_speedbook_open"), &DiabloBridge::is_speedbook_open);
	ClassDB::bind_method(D_METHOD("get_speedbook_rect"), &DiabloBridge::get_speedbook_rect);
	ClassDB::bind_method(D_METHOD("get_player_level"), &DiabloBridge::get_player_level);
	ClassDB::bind_method(D_METHOD("get_player_xp"), &DiabloBridge::get_player_xp);
	ClassDB::bind_method(D_METHOD("get_player_next_xp"), &DiabloBridge::get_player_next_xp);
	ClassDB::bind_method(D_METHOD("get_player_spell"), &DiabloBridge::get_player_spell);
	ClassDB::bind_method(D_METHOD("get_player_spell_type"), &DiabloBridge::get_player_spell_type);
	ClassDB::bind_method(D_METHOD("get_belt_items"), &DiabloBridge::get_belt_items);
	ClassDB::bind_method(D_METHOD("use_belt_slot", "slot_index"), &DiabloBridge::use_belt_slot);
	ClassDB::bind_method(D_METHOD("use_belt_slot_native", "slot_index", "misc_id", "hp_mode", "hp_delta", "mana_mode", "mana_delta", "str_delta", "mag_delta", "dex_delta", "vit_delta"), &DiabloBridge::use_belt_slot_native);
	ClassDB::bind_method(D_METHOD("get_native_item_fallbacks"), &DiabloBridge::get_native_item_fallbacks);
	ClassDB::bind_method(D_METHOD("click_belt_slot", "slot_index"), &DiabloBridge::click_belt_slot);
	ClassDB::bind_method(D_METHOD("is_game_running"), &DiabloBridge::is_game_running);
	ClassDB::bind_method(D_METHOD("is_level_loading"), &DiabloBridge::is_level_loading);
	ClassDB::bind_method(D_METHOD("get_loading_level"), &DiabloBridge::get_loading_level);
	ClassDB::bind_method(D_METHOD("is_modal_active"), &DiabloBridge::is_modal_active);
	ClassDB::bind_method(D_METHOD("is_text_input_active"), &DiabloBridge::is_text_input_active);
	ClassDB::bind_method(D_METHOD("is_player_dead"), &DiabloBridge::is_player_dead);
	ClassDB::bind_method(D_METHOD("get_modal_type"), &DiabloBridge::get_modal_type);
	ClassDB::bind_method(D_METHOD("get_current_menu_items"), &DiabloBridge::get_current_menu_items);
	ClassDB::bind_method(D_METHOD("get_modal_selection_index"), &DiabloBridge::get_modal_selection_index);
	ClassDB::bind_method(D_METHOD("get_store_gold"), &DiabloBridge::get_store_gold);
	ClassDB::bind_method(D_METHOD("activate_modal_item", "index"), &DiabloBridge::activate_modal_item);
	ClassDB::bind_method(D_METHOD("select_modal_item", "index"), &DiabloBridge::select_modal_item);
	ClassDB::bind_method(D_METHOD("get_store_page"), &DiabloBridge::get_store_page);
	ClassDB::bind_method(D_METHOD("scroll_store", "items"), &DiabloBridge::scroll_store);
	ClassDB::bind_method(D_METHOD("is_qtext_active"), &DiabloBridge::is_qtext_active);
	ClassDB::bind_method(D_METHOD("get_qtext_lines"), &DiabloBridge::get_qtext_lines);
	ClassDB::bind_method(D_METHOD("get_qtext_title"), &DiabloBridge::get_qtext_title);
	ClassDB::bind_method(D_METHOD("dismiss_qtext"), &DiabloBridge::dismiss_qtext);
	ClassDB::bind_method(D_METHOD("is_automap_active"), &DiabloBridge::is_automap_active);
	ClassDB::bind_method(D_METHOD("get_map_level"), &DiabloBridge::get_map_level);
	ClassDB::bind_method(D_METHOD("get_map_state"), &DiabloBridge::get_map_state);
	ClassDB::bind_method(D_METHOD("get_spell_icon_texture", "spell_id", "spell_type"), &DiabloBridge::get_spell_icon_texture);
	ClassDB::bind_method(D_METHOD("get_belt_item_texture", "slot_index"), &DiabloBridge::get_belt_item_texture);
	ClassDB::bind_method(D_METHOD("has_hover_item"), &DiabloBridge::has_hover_item);
	ClassDB::bind_method(D_METHOD("get_hover_item_info"), &DiabloBridge::get_hover_item_info);
	ClassDB::bind_method(D_METHOD("get_available_spells"), &DiabloBridge::get_available_spells);
	ClassDB::bind_method(D_METHOD("select_spell", "spell_id", "spell_type"), &DiabloBridge::select_spell);
	ClassDB::bind_method(D_METHOD("get_potion_summary"), &DiabloBridge::get_potion_summary);
	ClassDB::bind_method(D_METHOD("use_smart_potion", "category"), &DiabloBridge::use_smart_potion);
	ClassDB::bind_method(D_METHOD("get_town_portal_summary"), &DiabloBridge::get_town_portal_summary);
	ClassDB::bind_method(D_METHOD("use_smart_town_portal"), &DiabloBridge::use_smart_town_portal);
	ClassDB::bind_method(D_METHOD("get_target_monster_summary", "target_id"), &DiabloBridge::get_target_monster_summary, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("bind_spell_hotkey", "spell_id", "spell_type", "slot_idx"), &DiabloBridge::bind_spell_hotkey);
	ClassDB::bind_method(D_METHOD("quick_cast_hotkey", "slot_idx"), &DiabloBridge::quick_cast_hotkey);
	ClassDB::bind_method(D_METHOD("get_zoom_mode"), &DiabloBridge::get_zoom_mode);

	// Native Godot Options menu (Music/Sound/Gamma/Speed)
	ClassDB::bind_method(D_METHOD("get_music_volume"), &DiabloBridge::get_music_volume);
	ClassDB::bind_method(D_METHOD("get_sound_volume"), &DiabloBridge::get_sound_volume);
	ClassDB::bind_method(D_METHOD("get_gamma"), &DiabloBridge::get_gamma);
	ClassDB::bind_method(D_METHOD("get_speed"), &DiabloBridge::get_speed);
	ClassDB::bind_method(D_METHOD("set_music_volume", "volume"), &DiabloBridge::set_music_volume);
	ClassDB::bind_method(D_METHOD("set_sound_volume", "volume"), &DiabloBridge::set_sound_volume);
	ClassDB::bind_method(D_METHOD("set_gamma", "gamma"), &DiabloBridge::set_gamma);
	ClassDB::bind_method(D_METHOD("set_speed", "tick_rate"), &DiabloBridge::set_speed);

	// Native Godot Diablo IV Character Sheet & Quest Log
	ClassDB::bind_method(D_METHOD("get_character_info"), &DiabloBridge::get_character_info);
	ClassDB::bind_method(D_METHOD("add_attribute_point", "attr_idx"), &DiabloBridge::add_attribute_point);
	ClassDB::bind_method(D_METHOD("is_character_open"), &DiabloBridge::is_character_open);
	ClassDB::bind_method(D_METHOD("toggle_character_sheet"), &DiabloBridge::toggle_character_sheet);
	ClassDB::bind_method(D_METHOD("get_quests_info"), &DiabloBridge::get_quests_info);
	ClassDB::bind_method(D_METHOD("select_quest", "quest_idx"), &DiabloBridge::select_quest);
	ClassDB::bind_method(D_METHOD("is_quest_log_open"), &DiabloBridge::is_quest_log_open);
	ClassDB::bind_method(D_METHOD("toggle_quest_log"), &DiabloBridge::toggle_quest_log);
	ClassDB::bind_method(D_METHOD("is_inventory_open"), &DiabloBridge::is_inventory_open);
	ClassDB::bind_method(D_METHOD("toggle_inventory"), &DiabloBridge::toggle_inventory);
	ClassDB::bind_method(D_METHOD("set_active_ui_panel", "panel"), &DiabloBridge::set_active_ui_panel);
	ClassDB::bind_method(D_METHOD("close_all_ui_panels"), &DiabloBridge::close_all_ui_panels);
	ClassDB::bind_method(D_METHOD("get_active_ui_panel"), &DiabloBridge::get_active_ui_panel);
	ClassDB::bind_method(D_METHOD("set_ui_panels", "left", "right"), &DiabloBridge::set_ui_panels);
	ClassDB::bind_method(D_METHOD("get_ui_panels"), &DiabloBridge::get_ui_panels);
	ClassDB::bind_method(D_METHOD("get_hud_state_hashes"), &DiabloBridge::get_hud_state_hashes);

	// Native Godot Diablo IV Inventory
	ClassDB::bind_method(D_METHOD("get_inventory_version"), &DiabloBridge::get_inventory_version);
	ClassDB::bind_method(D_METHOD("get_player_equipment"), &DiabloBridge::get_player_equipment);
	ClassDB::bind_method(D_METHOD("get_player_backpack"), &DiabloBridge::get_player_backpack);
	ClassDB::bind_method(D_METHOD("get_player_hold_item"), &DiabloBridge::get_player_hold_item);
	ClassDB::bind_method(D_METHOD("has_held_item"), &DiabloBridge::has_held_item);
	ClassDB::bind_method(D_METHOD("drop_held_item"), &DiabloBridge::drop_held_item);
	ClassDB::bind_method(D_METHOD("get_item_texture", "curs_id"), &DiabloBridge::get_item_texture);
	ClassDB::bind_method(D_METHOD("click_inventory_slot", "slot_type", "slot_idx", "is_shift", "is_ctrl"), &DiabloBridge::click_inventory_slot, DEFVAL(false), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("use_inventory_slot", "slot_type", "slot_idx"), &DiabloBridge::use_inventory_slot);
	ClassDB::bind_method(D_METHOD("use_inventory_slot_native", "slot_type", "slot_idx", "misc_id", "hp_mode", "hp_delta", "mana_mode", "mana_delta", "str_delta", "mag_delta", "dex_delta", "vit_delta"), &DiabloBridge::use_inventory_slot_native);
	ClassDB::bind_method(D_METHOD("get_cursor_id"), &DiabloBridge::get_cursor_id);
	ClassDB::bind_method(D_METHOD("get_rng_seed"), &DiabloBridge::get_rng_seed);
	ClassDB::bind_method(D_METHOD("get_last_action_rng_seed"), &DiabloBridge::get_last_action_rng_seed);
	ClassDB::bind_method(D_METHOD("get_last_action_end_seed"), &DiabloBridge::get_last_action_end_seed);
	ClassDB::bind_method(D_METHOD("get_last_action_type"), &DiabloBridge::get_last_action_type);
	ClassDB::bind_method(D_METHOD("get_last_action_seq"), &DiabloBridge::get_last_action_seq);
	ClassDB::bind_method(D_METHOD("get_last_tick_rng"), &DiabloBridge::get_last_tick_rng);
	ClassDB::bind_method(D_METHOD("stage_plan_step", "monster_id", "from_x", "from_y", "dir_dx", "dir_dy", "plan_tick", "goal_x", "goal_y"), &DiabloBridge::stage_plan_step);
	ClassDB::bind_method(D_METHOD("get_staged_plan_stats"), &DiabloBridge::get_staged_plan_stats);
	ClassDB::bind_method(D_METHOD("cancel_targeting_cursor"), &DiabloBridge::cancel_targeting_cursor);
	ClassDB::bind_method(D_METHOD("get_cursor_texture", "curs_id"), &DiabloBridge::get_cursor_texture);
	ClassDB::bind_method(D_METHOD("get_player_durability_warnings"), &DiabloBridge::get_player_durability_warnings);
	ClassDB::bind_method(D_METHOD("get_durability_icon", "frame_idx"), &DiabloBridge::get_durability_icon);
	ClassDB::bind_method(D_METHOD("get_durability_icon_composite", "icon_idx", "durability"), &DiabloBridge::get_durability_icon_composite);

	// Native Godot Diablo IV Stash
	ClassDB::bind_method(D_METHOD("is_stash_open"), &DiabloBridge::is_stash_open);
	ClassDB::bind_method(D_METHOD("close_stash"), &DiabloBridge::close_stash);
	ClassDB::bind_method(D_METHOD("get_stash_info"), &DiabloBridge::get_stash_info);
	ClassDB::bind_method(D_METHOD("get_stash_items"), &DiabloBridge::get_stash_items);
	ClassDB::bind_method(D_METHOD("stash_change_page", "delta"), &DiabloBridge::stash_change_page);
	ClassDB::bind_method(D_METHOD("stash_set_page", "page"), &DiabloBridge::stash_set_page);
	ClassDB::bind_method(D_METHOD("click_stash_slot", "cell_idx", "is_shift", "is_ctrl"), &DiabloBridge::click_stash_slot, DEFVAL(false), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("stash_withdraw_gold", "amount"), &DiabloBridge::stash_withdraw_gold);
	// R-5b: the gold split / withdraw dialogs (Godot-drawn while the vanilla HUD is hidden).
	ClassDB::bind_method(D_METHOD("get_gold_dialog_info"), &DiabloBridge::get_gold_dialog_info);
	ClassDB::bind_method(D_METHOD("gold_dialog_set_value", "value"), &DiabloBridge::gold_dialog_set_value);
	ClassDB::bind_method(D_METHOD("gold_dialog_confirm"), &DiabloBridge::gold_dialog_confirm);
	ClassDB::bind_method(D_METHOD("gold_dialog_cancel"), &DiabloBridge::gold_dialog_cancel);
	ClassDB::bind_method(D_METHOD("gold_dialog_open_withdraw"), &DiabloBridge::gold_dialog_open_withdraw);

	// Native Godot Diablo IV SpellBook
	ClassDB::bind_method(D_METHOD("is_spell_book_open"), &DiabloBridge::is_spell_book_open);
	ClassDB::bind_method(D_METHOD("toggle_spell_book"), &DiabloBridge::toggle_spell_book);
	ClassDB::bind_method(D_METHOD("get_spell_book_page"), &DiabloBridge::get_spell_book_page);
	ClassDB::bind_method(D_METHOD("get_spell_book_pages"), &DiabloBridge::get_spell_book_pages);
	ClassDB::bind_method(D_METHOD("set_spell_book_page", "page"), &DiabloBridge::set_spell_book_page);
	ClassDB::bind_method(D_METHOD("get_spell_book_entries"), &DiabloBridge::get_spell_book_entries);
	ClassDB::bind_method(D_METHOD("get_spell_info", "spell_id", "spell_type"), &DiabloBridge::get_spell_info);
	ClassDB::bind_method(D_METHOD("select_spell_book_entry", "spell_id", "spell_type"), &DiabloBridge::select_spell_book_entry);

	// Native Godot Menu Bridge
	ClassDB::bind_method(D_METHOD("get_menu_mode"), &DiabloBridge::get_menu_mode);
	ClassDB::bind_method(D_METHOD("is_hellfire"), &DiabloBridge::is_hellfire);
	ClassDB::bind_method(D_METHOD("is_class_allowed", "hero_class"), &DiabloBridge::is_class_allowed);
	ClassDB::bind_method(D_METHOD("get_allowed_classes"), &DiabloBridge::get_allowed_classes);
	ClassDB::bind_method(D_METHOD("get_language_code"), &DiabloBridge::get_language_code);
	ClassDB::bind_method(D_METHOD("menu_select_single_player"), &DiabloBridge::menu_select_single_player);
	ClassDB::bind_method(D_METHOD("menu_select_multiplayer"), &DiabloBridge::menu_select_multiplayer);
	ClassDB::bind_method(D_METHOD("menu_show_credits"), &DiabloBridge::menu_show_credits);
	ClassDB::bind_method(D_METHOD("menu_exit_game"), &DiabloBridge::menu_exit_game);
	ClassDB::bind_method(D_METHOD("get_hero_list"), &DiabloBridge::get_hero_list);
	ClassDB::bind_method(D_METHOD("get_class_base_stats", "hero_class"), &DiabloBridge::get_class_base_stats);
	ClassDB::bind_method(D_METHOD("get_random_hero_name", "hero_class"), &DiabloBridge::get_random_hero_name);
	ClassDB::bind_method(D_METHOD("create_hero", "name", "hero_class"), &DiabloBridge::create_hero);
	ClassDB::bind_method(D_METHOD("delete_hero", "save_num"), &DiabloBridge::delete_hero);
	ClassDB::bind_method(D_METHOD("launch_hero_game", "save_num", "difficulty", "load_saved"), &DiabloBridge::launch_hero_game);
	ClassDB::bind_method(D_METHOD("cancel_hero_select"), &DiabloBridge::cancel_hero_select);

	// Native Godot Full DevilutionX Settings Bridge
	ClassDB::bind_method(D_METHOD("get_settings_categories"), &DiabloBridge::get_settings_categories);
	ClassDB::bind_method(D_METHOD("get_settings_entries", "category_id"), &DiabloBridge::get_settings_entries);
	ClassDB::bind_method(D_METHOD("set_setting_bool", "category_id", "entry_id", "value"), &DiabloBridge::set_setting_bool);
	ClassDB::bind_method(D_METHOD("set_setting_list", "category_id", "entry_id", "list_index"), &DiabloBridge::set_setting_list);
	ClassDB::bind_method(D_METHOD("save_settings"), &DiabloBridge::save_settings);
	ClassDB::bind_method(D_METHOD("get_vsync_enabled"), &DiabloBridge::get_vsync_enabled);
	ClassDB::bind_method(D_METHOD("get_fps_limit"), &DiabloBridge::get_fps_limit);
	ClassDB::bind_method(D_METHOD("get_show_fps"), &DiabloBridge::get_show_fps);

	ClassDB::bind_method(D_METHOD("get_d1de_torchlight"), &DiabloBridge::get_d1de_torchlight);
	ClassDB::bind_method(D_METHOD("get_d1de_fog_level"), &DiabloBridge::get_d1de_fog_level);
	ClassDB::bind_method(D_METHOD("get_d1de_color_profile"), &DiabloBridge::get_d1de_color_profile);
	ClassDB::bind_method(D_METHOD("get_d1de_hdr_level"), &DiabloBridge::get_d1de_hdr_level);
	ClassDB::bind_method(D_METHOD("get_d1de_upscaler_mode"), &DiabloBridge::get_d1de_upscaler_mode);
	ClassDB::bind_method(D_METHOD("get_d1de_relief_mode"), &DiabloBridge::get_d1de_relief_mode);
	ClassDB::bind_method(D_METHOD("get_d1de_wet_floor"), &DiabloBridge::get_d1de_wet_floor);
	ClassDB::bind_method(D_METHOD("get_d1de_effects"), &DiabloBridge::get_d1de_effects);

	ClassDB::bind_method(D_METHOD("get_resurrected_torchlight"), &DiabloBridge::get_resurrected_torchlight);
	ClassDB::bind_method(D_METHOD("get_resurrected_fog_level"), &DiabloBridge::get_resurrected_fog_level);
	ClassDB::bind_method(D_METHOD("get_resurrected_color_profile"), &DiabloBridge::get_resurrected_color_profile);
	ClassDB::bind_method(D_METHOD("get_resurrected_hdr_level"), &DiabloBridge::get_resurrected_hdr_level);
	ClassDB::bind_method(D_METHOD("get_resurrected_upscaler_mode"), &DiabloBridge::get_resurrected_upscaler_mode);
	ClassDB::bind_method(D_METHOD("get_resurrected_relief_mode"), &DiabloBridge::get_resurrected_relief_mode);
	ClassDB::bind_method(D_METHOD("get_resurrected_wet_floor"), &DiabloBridge::get_resurrected_wet_floor);

	// 112x112 Dungeon Grid
	ClassDB::bind_method(D_METHOD("get_dungeon_grid"), &DiabloBridge::get_dungeon_grid);
	ClassDB::bind_method(D_METHOD("get_dungeon_tile", "x", "y"), &DiabloBridge::get_dungeon_tile);
	ClassDB::bind_method(D_METHOD("get_dungeon_piece_id", "x", "y"), &DiabloBridge::get_dungeon_piece_id);
	ClassDB::bind_method(D_METHOD("get_dungeon_solidity_grid"), &DiabloBridge::get_dungeon_solidity_grid);
	ClassDB::bind_method(D_METHOD("get_dungeon_piece_data", "piece_id"), &DiabloBridge::get_dungeon_piece_data);
	ClassDB::bind_method(D_METHOD("get_dungeon_piece_texture", "piece_id"), &DiabloBridge::get_dungeon_piece_texture);
	ClassDB::bind_method(D_METHOD("get_dungeon_piece_lit_texture", "piece_id"), &DiabloBridge::get_dungeon_piece_lit_texture);
	ClassDB::bind_method(D_METHOD("clear_dungeon_piece_cache"), &DiabloBridge::clear_dungeon_piece_cache);
	ClassDB::bind_method(D_METHOD("get_light_map_cost_us"), &DiabloBridge::get_light_map_cost_us);
	ClassDB::bind_method(D_METHOD("get_dungeon_special_grid"), &DiabloBridge::get_dungeon_special_grid);
	ClassDB::bind_method(D_METHOD("get_special_cel_data", "special_id"), &DiabloBridge::get_special_cel_data);
	ClassDB::bind_method(D_METHOD("get_special_cel_texture", "special_id"), &DiabloBridge::get_special_cel_texture);
	ClassDB::bind_method(D_METHOD("get_special_cel_lit_texture", "special_id"), &DiabloBridge::get_special_cel_lit_texture);
	ClassDB::bind_method(D_METHOD("get_dungeon_light_grid"), &DiabloBridge::get_dungeon_light_grid);
	ClassDB::bind_method(D_METHOD("get_dungeon_flags_grid"), &DiabloBridge::get_dungeon_flags_grid);
	ClassDB::bind_method(D_METHOD("get_dungeon_trans_grid"), &DiabloBridge::get_dungeon_trans_grid);
	ClassDB::bind_method(D_METHOD("get_dungeon_trans_mask"), &DiabloBridge::get_dungeon_trans_mask);
	ClassDB::bind_method(D_METHOD("get_trans_list"), &DiabloBridge::get_trans_list);
	ClassDB::bind_method(D_METHOD("set_zoom_vision_radius", "radius"), &DiabloBridge::set_zoom_vision_radius);

	// Native Godot 2.5D Dungeon Objects (Torches, Barrels, Chests, Shrines)
	ClassDB::bind_method(D_METHOD("get_active_objects"), &DiabloBridge::get_active_objects);
	ClassDB::bind_method(D_METHOD("get_object_sprite_data", "object_id"), &DiabloBridge::get_object_sprite_data);

	// Native Godot 2.5D Ground Items & Loot
	ClassDB::bind_method(D_METHOD("get_active_items"), &DiabloBridge::get_active_items);
	ClassDB::bind_method(D_METHOD("get_ground_item_sprite_data", "item_id"), &DiabloBridge::get_ground_item_sprite_data);
	ClassDB::bind_method(D_METHOD("is_item_label_highlight_enabled"), &DiabloBridge::is_item_label_highlight_enabled);

	// Native Godot 2.5D Corpses & Fallen Monsters
	ClassDB::bind_method(D_METHOD("get_active_corpses"), &DiabloBridge::get_active_corpses);
	ClassDB::bind_method(D_METHOD("get_corpse_sprite_data", "corpse_idx", "dir"), &DiabloBridge::get_corpse_sprite_data);

	// Coordinate Mapping
	ClassDB::bind_method(D_METHOD("map_world_to_screen", "world_pos"), &DiabloBridge::map_world_to_screen);

	// Native Godot 2.5D Missiles & Spell Projectiles
	ClassDB::bind_method(D_METHOD("get_active_missiles"), &DiabloBridge::get_active_missiles);
	ClassDB::bind_method(D_METHOD("get_missile_sprite_data", "missile_id"), &DiabloBridge::get_missile_sprite_data);

	// Native 3D World & Entity Tracking
	ClassDB::bind_method(D_METHOD("get_player_continuous_pos"), &DiabloBridge::get_player_continuous_pos);
	ClassDB::bind_method(D_METHOD("get_active_monsters_data", "near"), &DiabloBridge::get_active_monsters_data, DEFVAL(Rect2()));
	ClassDB::bind_method(D_METHOD("get_game_tick"), &DiabloBridge::get_game_tick);
	ClassDB::bind_method(D_METHOD("frame_read"), &DiabloBridge::frame_read);
	ClassDB::bind_method(D_METHOD("get_player_sprite_data"), &DiabloBridge::get_player_sprite_data);
	ClassDB::bind_method(D_METHOD("get_monster_sprite_data", "monster_id"), &DiabloBridge::get_monster_sprite_data);

	// Direct Input
	ClassDB::bind_method(D_METHOD("send_input", "type", "code", "state", "x", "y"), &DiabloBridge::send_input);
	ClassDB::bind_method(D_METHOD("send_key_event", "keycode", "pressed"), &DiabloBridge::send_key_event);
	ClassDB::bind_static_method("DiabloBridge", D_METHOD("godot_to_host_key", "godot_keycode"), &DiabloBridge::godot_to_host_key);
	ClassDB::bind_static_method("DiabloBridge", D_METHOD("read_from_archive", "archive", "file"), &DiabloBridge::read_from_archive);
	ClassDB::bind_static_method("DiabloBridge", D_METHOD("lit_bytes", "levels", "lut", "shown"), &DiabloBridge::lit_bytes);
	ClassDB::bind_method(D_METHOD("send_click_to_tile", "tile_x", "tile_y", "button_mask"), &DiabloBridge::send_click_to_tile, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("interact_with_item", "item_id", "tile_x", "tile_y"), &DiabloBridge::interact_with_item, DEFVAL(-1), DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("interact_with_object", "object_id", "tile_x", "tile_y"), &DiabloBridge::interact_with_object, DEFVAL(-1), DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("interact_with_monster", "monster_id"), &DiabloBridge::interact_with_monster);
	ClassDB::bind_method(D_METHOD("walk_to_tile", "tile_x", "tile_y"), &DiabloBridge::walk_to_tile);
	ClassDB::bind_method(D_METHOD("set_touch_controls", "on"), &DiabloBridge::set_touch_controls);
	ClassDB::bind_method(D_METHOD("run_key_action", "key", "pressed"), &DiabloBridge::run_key_action);
	ClassDB::bind_method(D_METHOD("set_host_keys", "on"), &DiabloBridge::set_host_keys);
	ClassDB::bind_method(D_METHOD("set_item_label_under_mouse", "item_id"), &DiabloBridge::set_item_label_under_mouse);
	ClassDB::bind_method(D_METHOD("touch_main", "pressed"), &DiabloBridge::touch_main);
	ClassDB::bind_method(D_METHOD("get_touch_target"), &DiabloBridge::get_touch_target);
	ClassDB::bind_method(D_METHOD("get_checkpoint"), &DiabloBridge::get_checkpoint);
	ClassDB::bind_method(D_METHOD("get_checkpoint_list"), &DiabloBridge::get_checkpoint_list);
	ClassDB::bind_method(D_METHOD("get_checkpoint_picture", "active"), &DiabloBridge::get_checkpoint_picture);
	ClassDB::bind_method(D_METHOD("travel_to_checkpoint", "level"), &DiabloBridge::travel_to_checkpoint);
	ClassDB::bind_method(D_METHOD("close_checkpoint_list"), &DiabloBridge::close_checkpoint_list);
	ClassDB::bind_method(D_METHOD("dev_checkpoint_trial"), &DiabloBridge::dev_checkpoint_trial);
	ClassDB::bind_method(D_METHOD("cast_at_nearest", "slot"), &DiabloBridge::cast_at_nearest);
	ClassDB::bind_method(D_METHOD("cast_from_bar", "slot"), &DiabloBridge::cast_from_bar);
	ClassDB::bind_method(D_METHOD("cast_at_cell", "slot", "cell"), &DiabloBridge::cast_at_cell);
	ClassDB::bind_method(D_METHOD("talk_to_towner", "towner"), &DiabloBridge::talk_to_towner);
	ClassDB::bind_method(D_METHOD("equip_item", "cell", "body"), &DiabloBridge::equip_item, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("take_off", "body"), &DiabloBridge::take_off);
	ClassDB::bind_method(D_METHOD("drop_item", "container", "index"), &DiabloBridge::drop_item);
	ClassDB::bind_method(D_METHOD("move_item", "from", "from_index", "to", "to_index"), &DiabloBridge::move_item);
	ClassDB::bind_method(D_METHOD("stow_held_item", "on_floor"), &DiabloBridge::stow_held_item);
	ClassDB::bind_method(D_METHOD("get_item_answer"), &DiabloBridge::get_item_answer);
	ClassDB::bind_method(D_METHOD("save_on_leave"), &DiabloBridge::save_on_leave);
	ClassDB::bind_method(D_METHOD("get_leave_save"), &DiabloBridge::get_leave_save);
	ClassDB::bind_method(D_METHOD("has_leave_copy", "save_num"), &DiabloBridge::has_leave_copy);
	ClassDB::bind_method(D_METHOD("take_back_leave_copy", "save_num"), &DiabloBridge::take_back_leave_copy);
	ClassDB::bind_method(D_METHOD("read_hero_file", "save_num"), &DiabloBridge::read_hero_file);
	ClassDB::bind_method(D_METHOD("look_at_hero_file", "bytes"), &DiabloBridge::look_at_hero_file);
	ClassDB::bind_method(D_METHOD("take_hero_file", "over"), &DiabloBridge::take_hero_file);
	ClassDB::bind_method(D_METHOD("get_store_goods"), &DiabloBridge::get_store_goods);
	ClassDB::bind_method(D_METHOD("get_store_rev"), &DiabloBridge::get_store_rev);
	ClassDB::bind_method(D_METHOD("store_deal", "index"), &DiabloBridge::store_deal);
	ClassDB::bind_method(D_METHOD("get_store_answer"), &DiabloBridge::get_store_answer);
	ClassDB::bind_method(D_METHOD("use_cursor_at", "cell"), &DiabloBridge::use_cursor_at);
	ClassDB::bind_method(D_METHOD("use_cursor_on_item", "container", "index"), &DiabloBridge::use_cursor_on_item);
	ClassDB::bind_method(D_METHOD("get_cursor_spell"), &DiabloBridge::get_cursor_spell);
	ClassDB::bind_method(D_METHOD("dev_warp_to_level", "level"), &DiabloBridge::dev_warp_to_level);
	ClassDB::bind_method(D_METHOD("dev_save_hero_copy", "target_slot", "suffix"), &DiabloBridge::dev_save_hero_copy);
	ClassDB::bind_method(D_METHOD("get_dev_save_hero_status"), &DiabloBridge::get_dev_save_hero_status);
	ClassDB::bind_method(D_METHOD("dev_load_save_slot", "slot"), &DiabloBridge::dev_load_save_slot);
	ClassDB::bind_method(D_METHOD("dev_debug_command", "command", "arg"), &DiabloBridge::dev_debug_command);
	ClassDB::bind_method(D_METHOD("dev_class_rules"), &DiabloBridge::dev_class_rules);
	ClassDB::bind_method(D_METHOD("set_game_logic_hold", "hold"), &DiabloBridge::set_game_logic_hold);
	ClassDB::bind_method(D_METHOD("is_game_logic_held"), &DiabloBridge::is_game_logic_held);

	// Video Frame Blitting
	ClassDB::bind_method(D_METHOD("get_frame_bytes"), &DiabloBridge::get_frame_bytes);
	ClassDB::bind_method(D_METHOD("get_frame_width"), &DiabloBridge::get_frame_width);
	ClassDB::bind_method(D_METHOD("get_frame_height"), &DiabloBridge::get_frame_height);
	ClassDB::bind_method(D_METHOD("get_frame_id"), &DiabloBridge::get_frame_id);
	ClassDB::bind_method(D_METHOD("update_image_texture", "texture"), &DiabloBridge::update_image_texture);

	// Audio & Asset Interception
	ClassDB::bind_method(D_METHOD("poll_audio_events"), &DiabloBridge::poll_audio_events);
	ClassDB::bind_method(D_METHOD("pop_video_pcm", "max_frames"), &DiabloBridge::pop_video_pcm);
	ClassDB::bind_method(D_METHOD("get_video_audio_state"), &DiabloBridge::get_video_audio_state);
	ClassDB::bind_method(D_METHOD("get_asset_bytes", "path"), &DiabloBridge::get_asset_bytes);
	ClassDB::bind_method(D_METHOD("load_wav_stream", "path", "loop"), &DiabloBridge::load_wav_stream, DEFVAL(false));

	// Native Godot 3D Lighting, Shadows & GPUParticles
	ClassDB::bind_method(D_METHOD("get_active_lights"), &DiabloBridge::get_active_lights);
	ClassDB::bind_method(D_METHOD("get_wall_occluders"), &DiabloBridge::get_wall_occluders);
	ClassDB::bind_method(D_METHOD("poll_visual_events"), &DiabloBridge::poll_visual_events);
	ClassDB::bind_method(D_METHOD("poll_combat_events"), &DiabloBridge::poll_combat_events);
}

DiabloBridge::DiabloBridge() {
}

DiabloBridge::~DiabloBridge() {
	quit_engine();
}

bool DiabloBridge::init_engine(const String &mpq_dir) {
	if (engine_started) {
		return true;
	}

	UtilityFunctions::print("[DiabloBridge] Starting embedded DevilutionX core with MPQ dir: ", mpq_dir);
	if (DisplayServer *display = DisplayServer::get_singleton(); display != nullptr) {
		const Vector2i desktop = display->screen_get_size(DisplayServer::SCREEN_PRIMARY);
		const float refresh_rate = display->screen_get_refresh_rate(DisplayServer::SCREEN_PRIMARY);
		devilution::SetBridgeDesktopMode(desktop.x, desktop.y, static_cast<int>(std::lround(refresh_rate)));
	}
	devilution::StartDevilutionXThread(mpq_dir.utf8().get_data());
	engine_started = true;
	return true;
}

bool DiabloBridge::start_tool_run(const String &data_dir, const PackedStringArray &extra_args) {
	if (engine_started) {
		return false;
	}

	std::vector<std::string> args;
	for (const String &arg : extra_args) {
		args.emplace_back(arg.utf8().get_data());
	}
	engine_started = devilution::StartDevilutionXToolRun(data_dir.utf8().get_data(), args);
	return engine_started;
}

int DiabloBridge::get_engine_exit_status() const {
	return devilution::GetDevilutionXExitStatus();
}

String DiabloBridge::take_fatal_error() {
	return String::utf8(devilution::TakeBridgeFatalError().c_str());
}

void DiabloBridge::step_tick() {
	// Engine tick is driven asynchronously by internal DevilutionX thread,
	// step_tick() can be used to synchronize or signal state updates if needed.
}

bool DiabloBridge::is_engine_ready() const {
	return devilution::g_D1EngineData.frameId > 0 || (devilution::IsDevilutionXRunning() && devilution::GetBridgeMenuMode() != devilution::D1MenuMode::None);
}

bool DiabloBridge::is_video_playing() const {
	return devilution::IsBridgeVideoPlaying();
}

bool DiabloBridge::is_engine_running() const {
	return devilution::IsDevilutionXRunning();
}

bool DiabloBridge::is_quit_requested() const {
	return devilution::IsDevilutionXQuitRequested();
}

void DiabloBridge::quit_engine() {
	devilution::RequestDevilutionXQuit();
}

Vector2i DiabloBridge::get_player_tile_pos() const {
	return Vector2i(devilution::g_D1EngineData.playerTileX, devilution::g_D1EngineData.playerTileY);
}

Vector2 DiabloBridge::get_player_norm_pos() const {
	return Vector2(devilution::g_D1EngineData.playerNormX, devilution::g_D1EngineData.playerNormY);
}

int DiabloBridge::get_player_hp() const {
	return devilution::g_D1EngineData.playerHp;
}

int DiabloBridge::get_player_max_hp() const {
	return devilution::g_D1EngineData.playerMaxHp;
}

int DiabloBridge::get_player_mana() const {
	return devilution::g_D1EngineData.playerMana;
}

int DiabloBridge::get_player_max_mana() const {
	return devilution::g_D1EngineData.playerMaxMana;
}

int DiabloBridge::get_player_item_flags() const {
	return static_cast<int>(devilution::g_D1EngineData.playerIFlags);
}

int DiabloBridge::get_player_hp_raw() const {
	return devilution::g_D1EngineData.playerHpRaw;
}

int DiabloBridge::get_player_max_hp_raw() const {
	return devilution::g_D1EngineData.playerMaxHpRaw;
}

int DiabloBridge::get_player_held_life() const {
	return devilution::g_D1EngineData.playerHeldLife;
}

Dictionary DiabloBridge::get_pact_state() const {
	Dictionary d;
	const devilution::D1PactState state = devilution::GetPactState();
	if (!state.here)
		return d;
	Array bound;
	for (int id : state.bound)
		bound.push_back(id);
	Array bindable;
	for (int id : state.bindable)
		bindable.push_back(id);
	d["held_life"] = state.heldLife;
	d["full_max_life"] = state.fullMaxLife;
	d["limit"] = state.limit;
	d["bound"] = bound;
	d["bindable"] = bindable;
	d["demon_id"] = state.demonId;
	d["demon_stage"] = state.demonStage;
	d["demon_hp"] = state.demonHp;
	d["demon_max_hp"] = state.demonMaxHp;
	d["demon_name"] = String::utf8(state.demonName.c_str());
	d["demon_alive"] = state.demonAlive;
	d["demon_to_hit"] = state.demonToHit;
	d["demon_dmg_min"] = state.demonMinDamage;
	d["demon_dmg_max"] = state.demonMaxDamage;
	d["demon_armor"] = state.demonArmor;
	Array boundOnes;
	for (const auto &one : state.boundOnes) {
		Dictionary b;
		b["name"] = String::utf8(one.name.c_str());
		b["hp"] = one.hp;
		b["max_hp"] = one.maxHp;
		boundOnes.push_back(b);
	}
	d["bound_ones"] = boundOnes;
	d["waiting"] = state.waiting;
	d["fury"] = state.fury;
	d["fury_on_him"] = state.furyOnHim;
	return d;
}

int DiabloBridge::get_player_mana_raw() const {
	return devilution::g_D1EngineData.playerManaRaw;
}

int DiabloBridge::get_player_max_mana_raw() const {
	return devilution::g_D1EngineData.playerMaxManaRaw;
}

int DiabloBridge::engine_generate_rnd(int bound) {
	return devilution::GenerateRnd(bound);
}

Dictionary DiabloBridge::get_read_gate_state() const {
	const devilution::D1BridgeReadGate gate = devilution::GetBridgeReadGate();
	Dictionary d;
	d["game_running"] = gate.gameRunning;
	d["player_ready"] = gate.playerReady;
	d["pmode"] = gate.pmode;
	d["lvl_changing"] = gate.lvlChanging;
	d["transitioning"] = gate.transitioning;
	d["faded_in"] = gate.fadedIn;
	d["safe"] = gate.safe;
	return d;
}

// The item, monster, object and tile under the mouse as the engine saw them at the end of its last frame
// ({} while it is not safe to read).
Dictionary DiabloBridge::get_cursor_target() const {
	Dictionary d;
	const devilution::D1CursorTarget target = devilution::GetBridgeCursorTarget();
	if (!target.valid)
		return d;
	d["item"] = target.item;
	d["monster"] = target.monster;
	d["object"] = target.object;
	d["player"] = target.player;
	d["x"] = target.tileX;
	d["y"] = target.tileY;
	d["label"] = target.onItemLabel;
	d["info"] = String::utf8(target.info.c_str());
	return d;
}

// What the game says: the screen message of the moment and the log entries after `after_id`. Empty while the bridge is
// not safe to read (no game, loading, saving).
Dictionary DiabloBridge::get_messages(int after_id) const {
	Dictionary d;
	const devilution::D1BridgeMessages messages = devilution::GetBridgeMessages(static_cast<uint32_t>(std::max(after_id, 0)));
	if (!messages.valid)
		return d;
	d["session"] = messages.session;
	d["screen_id"] = messages.screenId;
	d["screen_text"] = String::utf8(messages.screenText.c_str());
	d["screen_left_ms"] = messages.screenLeftMs;
	Array entries;
	for (const auto &m : messages.entries) {
		Dictionary e;
		e["id"] = m.id;
		e["kind"] = m.kind;
		e["text"] = String::utf8(m.text.c_str());
		e["age_ms"] = m.ageMs;
		entries.push_back(e);
	}
	d["entries"] = entries;
	return d;
}

Array DiabloBridge::get_level_triggers() const {
	Array arr;
	for (const auto &t : devilution::GetLevelTriggers()) {
		Dictionary d;
		d["x"] = t.x;
		d["y"] = t.y;
		d["msg"] = t.msg;
		d["target_level"] = t.targetLevel;
		arr.push_back(d);
	}
	return arr;
}

int DiabloBridge::get_player_gold() const {
	return devilution::g_D1EngineData.playerGold;
}

int DiabloBridge::get_player_class() const {
	return devilution::g_D1EngineData.playerClass;
}

int DiabloBridge::get_current_level() const {
	return devilution::g_D1EngineData.currentLevel;
}

int DiabloBridge::get_dungeon_type() const {
	return devilution::g_D1EngineData.dungeonType;
}

int DiabloBridge::get_set_level_num() const {
	return devilution::GetBridgeSetLevelNum();
}

bool DiabloBridge::is_left_panel_open() const {
	return devilution::g_D1EngineData.leftPanelOpen;
}

bool DiabloBridge::is_right_panel_open() const {
	return devilution::g_D1EngineData.rightPanelOpen;
}

Rect2 DiabloBridge::get_left_panel_rect() const {
	return Rect2(
		devilution::g_D1EngineData.leftPanelX,
		devilution::g_D1EngineData.leftPanelY,
		devilution::g_D1EngineData.leftPanelW,
		devilution::g_D1EngineData.leftPanelH
	);
}

Rect2 DiabloBridge::get_right_panel_rect() const {
	return Rect2(
		devilution::g_D1EngineData.rightPanelX,
		devilution::g_D1EngineData.rightPanelY,
		devilution::g_D1EngineData.rightPanelW,
		devilution::g_D1EngineData.rightPanelH
	);
}

bool DiabloBridge::is_speedbook_open() const {
	return devilution::g_D1EngineData.isSpeedbookOpen;
}

Rect2 DiabloBridge::get_speedbook_rect() const {
	return Rect2(
		devilution::g_D1EngineData.speedbookX,
		devilution::g_D1EngineData.speedbookY,
		devilution::g_D1EngineData.speedbookW,
		devilution::g_D1EngineData.speedbookH
	);
}

int DiabloBridge::get_player_level() const {
	return devilution::g_D1EngineData.playerLevel;
}

int DiabloBridge::get_player_xp() const {
	return devilution::g_D1EngineData.playerExp;
}

int DiabloBridge::get_player_next_xp() const {
	return devilution::g_D1EngineData.playerNextExp;
}

int DiabloBridge::get_player_spell() const {
	return devilution::g_D1EngineData.playerSpell;
}

int DiabloBridge::get_player_spell_type() const {
	return devilution::g_D1EngineData.playerSpellType;
}

static Dictionary InvDataToDict(const devilution::D1InvItemData &item);

Array DiabloBridge::get_belt_items() const {
	Array items;
	auto belt = devilution::GetBeltItemsLive();
	const auto data = devilution::GetPlayerBeltData();
	for (const auto &b : belt) {
		Dictionary d;
		// What the bag says of an item, under the belt's own type and name.
		if (b.slot < static_cast<int>(data.size()) && data[b.slot].type >= 0)
			d = InvDataToDict(data[b.slot]);
		d["slot"] = b.slot;
		d["type"] = b.type;
		d["count"] = b.count;
		d["name"] = String::utf8(b.name);
		items.push_back(d);
	}
	return items;
}

void DiabloBridge::use_belt_slot(int slot_index) {
	// Route to engine thread (queued): mutates state, can trigger a render cycle.
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseBeltSlot, slot_index);
}

namespace {
// Build the native item-use decision payload from the flat GDScript arguments. Kept as one helper
// so the belt and the inventory path cannot drift apart.
devilution::D1NativeItemEffect make_native_item_effect(int misc_id, int hp_mode, int hp_delta,
    int mana_mode, int mana_delta, int str_delta, int mag_delta, int dex_delta, int vit_delta)
{
	devilution::D1NativeItemEffect fx;
	fx.miscId = misc_id;
	fx.hpMode = hp_mode;
	fx.hpDelta = hp_delta;
	fx.manaMode = mana_mode;
	fx.manaDelta = mana_delta;
	fx.str = str_delta;
	fx.mag = mag_delta;
	fx.dex = dex_delta;
	fx.vit = vit_delta;
	return fx;
}
} // namespace

void DiabloBridge::use_belt_slot_native(int slot_index, int misc_id, int hp_mode, int hp_delta,
    int mana_mode, int mana_delta, int str_delta, int mag_delta, int dex_delta, int vit_delta) {
	// Same engine-thread routing as use_belt_slot; the native decision travels WITH the job so it
	// can never be picked up by a different action.
	devilution::PushBridgeActionWithNativeEffect(devilution::D1BridgeActionType::UseBeltSlot, slot_index,
	    make_native_item_effect(misc_id, hp_mode, hp_delta, mana_mode, mana_delta,
	        str_delta, mag_delta, dex_delta, vit_delta));
}

int DiabloBridge::get_native_item_fallbacks() const {
	return devilution::GetNativeItemFallbacks();
}

void DiabloBridge::click_belt_slot(int slot_index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ClickBeltSlot, slot_index);
}

bool DiabloBridge::is_game_running() const {
	return devilution::IsGameRunningLive();
}

bool DiabloBridge::is_level_loading() const {
	return devilution::g_D1LevelTransitioning.load() || (devilution::IsGameRunningLive() && !devilution::IsBridgeSafeToRead());
}

// Where the running load is heading: (dungeon type, quest level); x -1 no load runs, -2 not known yet.
Vector2i DiabloBridge::get_loading_level() const {
	const devilution::D1LoadingLevel to = devilution::GetBridgeLoadingLevel();
	return Vector2i(to.type, to.questLevel);
}

bool DiabloBridge::is_modal_active() const {
	return devilution::IsModalActiveLive();
}

bool DiabloBridge::is_text_input_active() const {
	return devilution::g_D1EngineData.isTextInputActive || devilution::IsTextInputActiveLive();
}

bool DiabloBridge::is_player_dead() const {
	return devilution::g_D1EngineData.isPlayerDead || devilution::IsPlayerDeadLive();
}

int DiabloBridge::get_modal_type() const {
	return devilution::GetModalType();
}

// Export the active menu items (gamemenu for pause/death OR stext for dialog/store)
// to the Godot native UI overlay. Navigation and buy/select actions remain handled
// by D1's own keyboard handling; Godot just renders + forwards input.
Array DiabloBridge::get_current_menu_items() const {
	if (!devilution::IsModalActiveLive()) return {};
	auto items = devilution::GetCurrentMenuItems();
	Array arr;
	for (const auto &it : items) {
		Dictionary d;
		d["text"] = String::utf8(it.text.c_str());
		d["enabled"] = it.enabled;
		d["selectable"] = it.selectable;
		d["price"] = it.price;
		d["power"] = it.power;
		arr.push_back(d);
	}
	return arr;
}

int DiabloBridge::get_modal_selection_index() const {
	if (!devilution::IsModalActiveLive()) return -1;
	return devilution::GetCurrentModalSelectionIndex();
}

int DiabloBridge::get_store_gold() const {
	return devilution::GetBridgeStoreGold();
}

void DiabloBridge::activate_modal_item(int index) {
	// CRASH FIX: enqueue -> engine thread. Inline call runs on Godot's main thread and races
	// with the engine thread's RenderPresent(), corrupting SDL/heap state (malloc corruption).
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ActivateModal, index);
}

void DiabloBridge::select_modal_item(int index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SelectModal, index);
}

Dictionary DiabloBridge::get_store_page() const {
	Dictionary page;
	int first = 0;
	int max = 0;
	if (devilution::GetBridgeStorePage(first, max)) {
		page["first"] = first;
		page["max"] = max;
	}
	return page;
}

void DiabloBridge::scroll_store(int items) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ScrollStore, items);
}

bool DiabloBridge::is_qtext_active() const {
	return devilution::IsQTextActive();
}

Array DiabloBridge::get_qtext_lines() const {
	Array arr;
	auto lines = devilution::GetQTextLines();
	for (const auto &s : lines) {
		arr.push_back(String::utf8(s.c_str()));
	}
	return arr;
}

String DiabloBridge::get_qtext_title() const {
	return String::utf8(devilution::GetQTextTitle().c_str());
}

void DiabloBridge::dismiss_qtext() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::DismissQText);
}

bool DiabloBridge::is_automap_active() const {
	return devilution::IsAutomapActive();
}

Dictionary DiabloBridge::get_map_level() const {
	const devilution::D1MapLevel level = devilution::GetMapLevel();
	Dictionary d;
	if (level.places.empty())
		return d;
	PackedByteArray cells;
	cells.resize(level.places.size() * 3);
	uint8_t *to = cells.ptrw();
	for (const devilution::AutomapPlace &place : level.places) {
		*to++ = place.type;
		*to++ = place.flags;
		*to++ = place.known;
	}
	Array words;
	for (const std::string &line : level.words)
		words.push_back(String::utf8(line.c_str()));
	Array ways;
	for (const devilution::D1MapWay &way : level.ways) {
		Dictionary w;
		w["at"] = Vector2(way.x, way.y);
		w["msg"] = way.msg;
		w["target_level"] = way.targetLevel;
		ways.push_back(w);
	}
	d["level"] = level.level;
	d["kind"] = level.kind;
	d["cells"] = cells;
	d["words"] = words;
	d["ways"] = ways;
	Array marks;
	for (const devilution::D1MapMark &mark : level.marks) {
		Dictionary m;
		m["at"] = Vector2(mark.x, mark.y);
		m["kind"] = static_cast<int>(mark.kind);
		marks.push_back(m);
	}
	d["marks"] = marks;
	return d;
}

Dictionary DiabloBridge::get_map_state() const {
	const devilution::D1MapState state = devilution::GetMapState();
	Dictionary d;
	if (!state.there)
		return d;
	d["big"] = state.big;
	d["small"] = state.small;
	d["scale"] = state.scale;
	d["middle"] = Vector2(state.middleX, state.middleY);
	Array players;
	for (const devilution::D1MapPlayer &player : state.players) {
		Dictionary p;
		p["at"] = Vector2(player.x, player.y);
		p["dir"] = player.dir;
		p["id"] = player.id;
		p["own"] = player.own;
		players.push_back(p);
	}
	d["players"] = players;
	PackedVector2Array items;
	for (const auto &[x, y] : state.items)
		items.push_back(Vector2(x, y));
	d["items"] = items;
	return d;
}

Ref<ImageTexture> DiabloBridge::get_spell_icon_texture(int spell_id, int spell_type) {
	std::vector<uint8_t> rgba = devilution::GetSpellIconRgba(spell_id, spell_type);
	if (rgba.empty())
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(rgba.size());
	std::memcpy(pba.ptrw(), rgba.data(), rgba.size());

	Ref<Image> img = Image::create_from_data(56, 56, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	return ImageTexture::create_from_image(img);
}

Ref<ImageTexture> DiabloBridge::get_belt_item_texture(int slot_index) {
	auto icon = devilution::GetBeltItemIconRgba(slot_index);
	if (icon.rgba.empty() || icon.width <= 0 || icon.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(icon.rgba.size());
	std::memcpy(pba.ptrw(), icon.rgba.data(), icon.rgba.size());

	Ref<Image> img = Image::create_from_data(icon.width, icon.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	return ImageTexture::create_from_image(img);
}

bool DiabloBridge::has_hover_item() const {
	return devilution::g_D1EngineData.hasHoverInfo;
}

Dictionary DiabloBridge::get_hover_item_info() const {
	Dictionary d;
	d["has_hover"] = devilution::g_D1EngineData.hasHoverInfo;
	d["name"] = String::utf8(devilution::g_D1EngineData.hoverItemName);
	d["stats"] = String::utf8(devilution::g_D1EngineData.hoverItemStats);
	d["quality"] = devilution::g_D1EngineData.hoverItemQuality;
	d["is_inventory"] = devilution::g_D1EngineData.isInventoryHover;
	d["is_monster"] = devilution::g_D1EngineData.isMonsterHover;
	d["mouse_pos"] = Vector2i(devilution::g_D1EngineData.hoverMouseX, devilution::g_D1EngineData.hoverMouseY);
	return d;
}

Array DiabloBridge::get_available_spells() const {
	Array arr;
	auto spells = devilution::GetAvailableSpells();
	for (const auto &sp : spells) {
		Dictionary d;
		d["id"] = sp.id;
		d["type"] = sp.type;
		d["name"] = String::utf8(sp.name);
		d["mana_cost"] = sp.manaCost;
		d["life_cost"] = sp.lifeCost;
		d["hotkey"] = String::utf8(sp.hotkey);
		arr.push_back(d);
	}
	return arr;
}

void DiabloBridge::select_spell(int spell_id, int spell_type) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SelectSpell, spell_id, spell_type);
}

Dictionary DiabloBridge::get_potion_summary() const {
	Dictionary d;
	auto sum = devilution::GetPotionSummary();
	d["hp_count"] = sum.hpCount;
	d["hp_best_type"] = sum.hpBestType;
	d["mana_count"] = sum.manaCount;
	d["mana_best_type"] = sum.manaBestType;
	d["rejuv_count"] = sum.rejuvCount;
	d["rejuv_best_type"] = sum.rejuvBestType;
	return d;
}

void DiabloBridge::use_smart_potion(int category) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseSmartPotion, category);
}

Dictionary DiabloBridge::get_town_portal_summary() const {
	Dictionary d;
	auto sum = devilution::GetTownPortalSummary();
	d["has_spell"] = sum.hasSpell;
	d["spell_mana_cost"] = sum.spellManaCost;
	d["can_cast_spell"] = sum.canCastSpell;
	d["scroll_count"] = sum.scrollCount;
	d["charge_count"] = sum.chargeCount;
	d["best_mode"] = sum.bestMode;
	return d;
}

void DiabloBridge::use_smart_town_portal() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseSmartTownPortal);
}

Dictionary DiabloBridge::get_target_monster_summary(int target_id) const {
	devilution::D1TargetMonsterSummary s = devilution::GetTargetMonsterSummary(target_id);
	Dictionary d;
	d["has_target"] = s.hasTarget;
	d["is_hovered"] = s.isHovered;
	d["monster_id"] = s.monsterId;
	d["name"] = String::utf8(s.name);
	d["hp"] = s.hp;
	d["max_hp"] = s.maxHp;
	d["hp_percent"] = (s.maxHp > 0) ? (static_cast<float>(s.hp) / static_cast<float>(s.maxHp)) : 0.0f;
	d["mode"] = s.mode;
	d["is_unique"] = s.isUnique;
	d["is_champion"] = s.isChampion;
	d["is_own"] = s.isOwn;
	d["monster_class"] = s.monsterClass;
	d["class_name"] = String::utf8(s.classText);
	d["resists"] = String::utf8(s.resistText);
	d["immunes"] = String::utf8(s.immuneText);
	d["kill_count"] = s.killCount;
	return d;
}

void DiabloBridge::bind_spell_hotkey(int spell_id, int spell_type, int slot_idx) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::BindSpellHotkey, spell_id, spell_type, slot_idx);
}

void DiabloBridge::quick_cast_hotkey(int slot_idx) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::QuickCastHotkey, slot_idx);
}

int DiabloBridge::get_zoom_mode() const {
	return devilution::g_D1EngineData.zoomMode;
}

// ---------------------------------------------------------------------------
// Native Godot Options menu: Music/Sound volume, Gamma, Speed.
// Getters read plain ints (safe from the main thread). Setters are queued to
// the engine thread via PushBridgeAction — audio/palette/tick-rate state must
// never be mutated from Godot's main thread (see Bridge Thread-Safety docs).
// ---------------------------------------------------------------------------

int DiabloBridge::get_music_volume() const {
	return devilution::sound_get_or_set_music_volume(1); // 1 = read-only
}

int DiabloBridge::get_sound_volume() const {
	return devilution::sound_get_or_set_sound_volume(1); // 1 = read-only
}

int DiabloBridge::get_gamma() const {
	return devilution::UpdateGamma(0); // 0 = no-op, returns current gamma (30..100)
}

int DiabloBridge::get_speed() const {
	return devilution::GetBridgeSpeed(); // ticks per second (20..50)
}

void DiabloBridge::set_music_volume(int volume) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetMusicVolume, volume);
}

void DiabloBridge::set_sound_volume(int volume) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetSoundVolume, volume);
}

void DiabloBridge::set_gamma(int gamma) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetGamma, gamma);
}

void DiabloBridge::set_speed(int tick_rate) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetSpeed, tick_rate);
}

PackedInt32Array DiabloBridge::get_dungeon_grid() const {
	PackedInt32Array grid;
	grid.resize(112 * 112);
	int32_t *w = grid.ptrw();
	devilution::CopyD1DungeonGrid(w, 112 * 112);
	return grid;
}

int DiabloBridge::get_dungeon_tile(int x, int y) const {
	if (x < 0 || x >= 112 || y < 0 || y >= 112) {
		return 0;
	}
	// Direct access can also be queried from grid
	int32_t temp[112 * 112];
	devilution::CopyD1DungeonGrid(temp, 112 * 112);
	return temp[y * 112 + x];
}

int DiabloBridge::get_dungeon_piece_id(int x, int y) const {
	return get_dungeon_tile(x, y);
}

PackedByteArray DiabloBridge::get_dungeon_solidity_grid() const {
	PackedByteArray arr;
	std::vector<uint8_t> grid = devilution::GetDungeonSolidityGrid();
	arr.resize(grid.size());
	if (!grid.empty()) {
		std::memcpy(arr.ptrw(), grid.data(), grid.size());
	}
	return arr;
}

Dictionary DiabloBridge::get_dungeon_piece_data(int piece_id) const {
	Dictionary d;
	devilution::D1TilePieceRgba p = devilution::GetDungeonPieceRgba(piece_id);
	d["width"] = p.width;
	d["height"] = p.height;
	d["num_rows"] = p.numRows;
	PackedByteArray bytes;
	if (!p.rgba.empty()) {
		bytes.resize(p.rgba.size());
		std::memcpy(bytes.ptrw(), p.rgba.data(), p.rgba.size());
	}
	d["rgba"] = bytes;
	return d;
}

Ref<ImageTexture> DiabloBridge::get_dungeon_piece_texture(int piece_id) {
	if (piece_id < 0)
		return Ref<ImageTexture>();

	auto it = piece_pictures.find(piece_id);
	if (it != piece_pictures.end())
		return it->second.plain;

	devilution::D1TilePieceRgba p = devilution::GetDungeonPieceRgba(piece_id);
	if (p.rgba.empty() || p.width <= 0 || p.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(p.rgba.size());
	std::memcpy(pba.ptrw(), p.rgba.data(), p.rgba.size());

	// Seal 1px diagonal isometric floor seams under fractional zoom (e.g. Town 1x 64x32
	// floor tiles and the 64x32 floor base of tall pieces) by 1px Voronoi RGB+Alpha
	// dilation outward from opaque diamond edge pixels before creating the GPU texture.
	if (p.width == 64 && p.height >= 32) {
		uint8_t *dst = pba.ptrw();
		const uint8_t *src = p.rgba.data();
		const int base_y = p.height - 32;
		const int y_start = (p.height == 32) ? 0 : base_y;
		for (int y = y_start; y < p.height; ++y) {
			const int ly = y - base_y;
			const int d = (ly < 16) ? (16 - ly) : (ly - 16);
			const int d_min = (ly == 0) ? 32 : (2 * d);
			const int d_max = (ly == 0) ? 31 : (63 - 2 * d);
			for (int x = 0; x < 64; ++x) {
				const int px = (y * 64 + x) * 4;
				if (src[px + 3] != 0)
					continue;
				if (p.height > 32) {
					const bool outside_diamond = (ly == 0) ? (x >= 29 && x <= 34) : (x < d_min || x > d_max);
					if (!outside_diamond)
						continue;
				}
				int sum_r = 0, sum_g = 0, sum_b = 0, count = 0;
				for (int dy = -1; dy <= 1; ++dy) {
					const int ny = y + dy;
					if (ny < y_start || ny >= p.height)
						continue;
					for (int dx = -1; dx <= 1; ++dx) {
						if (dx == 0 && dy == 0)
							continue;
						const int nx = x + dx;
						if (nx < 0 || nx >= 64)
							continue;
						const int npx = (ny * 64 + nx) * 4;
						if (src[npx + 3] == 255) {
							sum_r += src[npx + 0];
							sum_g += src[npx + 1];
							sum_b += src[npx + 2];
							count++;
						}
					}
				}
				if (count > 0) {
					dst[px + 0] = static_cast<uint8_t>(sum_r / count);
					dst[px + 1] = static_cast<uint8_t>(sum_g / count);
					dst[px + 2] = static_cast<uint8_t>(sum_b / count);
					dst[px + 3] = 255;
				}
			}
		}
	}

	Ref<Image> img = Image::create_from_data(p.width, p.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null() || img->is_empty())
		return Ref<ImageTexture>();

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	piece_pictures[piece_id] = { tex, img, Ref<CanvasTexture>(), p.gamma };
	return tex;
}

Ref<CanvasTexture> DiabloBridge::get_dungeon_piece_lit_texture(int piece_id) {
	if (get_dungeon_piece_texture(piece_id).is_null())
		return Ref<CanvasTexture>();
	return light_picture(piece_pictures[piece_id]);
}

// The picture's own pixels are the input, so this needs no engine state and no lock.
Ref<CanvasTexture> DiabloBridge::light_picture(LevelPicture &picture) {
	if (picture.lit.is_valid())
		return picture.lit;

	const auto start = std::chrono::steady_clock::now();
	const int width = picture.pixels->get_width();
	const int height = picture.pixels->get_height();
	const devilution::LightMaps maps = devilution::ComputeLightMaps(
	    picture.pixels->ptr(), width, height, devilution::LightMapStrength, picture.gamma);
	const auto to_texture = [&](const std::vector<uint8_t> &map) {
		PackedByteArray bytes;
		bytes.resize(static_cast<int64_t>(map.size()));
		std::memcpy(bytes.ptrw(), map.data(), map.size());
		return ImageTexture::create_from_image(Image::create_from_data(width, height, false, Image::FORMAT_RGBA8, bytes));
	};
	picture.lit.instantiate();
	picture.lit->set_diffuse_texture(picture.plain);
	picture.lit->set_normal_texture(to_texture(maps.normal));
	picture.lit->set_specular_texture(to_texture(maps.specular));
	picture.lit->set_specular_shininess(1.0);
	picture.lit->set_specular_color(Color(1, 1, 1));
	picture.lit->set_texture_filter(CanvasItem::TEXTURE_FILTER_LINEAR);
	picture.pixels.unref();
	light_map_cost_us += std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - start).count();
	return picture.lit;
}

int64_t DiabloBridge::get_light_map_cost_us() const {
	return light_map_cost_us;
}

void DiabloBridge::clear_dungeon_piece_cache() {
	piece_pictures.clear();
	special_pictures.clear();
	light_map_cost_us = 0;
}

PackedInt32Array DiabloBridge::get_dungeon_special_grid() const {
	PackedInt32Array arr;
	arr.resize(112 * 112);
	int32_t *w = arr.ptrw();
	devilution::CopyD1SpecialGrid(w, 112 * 112);
	return arr;
}

Dictionary DiabloBridge::get_special_cel_data(int special_id) const {
	Dictionary d;
	devilution::D1SpecialCelRgba s = devilution::GetSpecialCelRgba(special_id);
	d["width"] = s.width;
	d["height"] = s.height;
	PackedByteArray bytes;
	if (!s.rgba.empty()) {
		bytes.resize(s.rgba.size());
		std::memcpy(bytes.ptrw(), s.rgba.data(), s.rgba.size());
	}
	d["rgba"] = bytes;
	return d;
}

Ref<ImageTexture> DiabloBridge::get_special_cel_texture(int special_id) {
	if (special_id <= 0)
		return Ref<ImageTexture>();

	auto it = special_pictures.find(special_id);
	if (it != special_pictures.end())
		return it->second.plain;

	devilution::D1SpecialCelRgba s = devilution::GetSpecialCelRgba(special_id);
	if (s.rgba.empty() || s.width <= 0 || s.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(s.rgba.size());
	std::memcpy(pba.ptrw(), s.rgba.data(), s.rgba.size());

	Ref<Image> img = Image::create_from_data(s.width, s.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null() || img->is_empty())
		return Ref<ImageTexture>();

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	special_pictures[special_id] = { tex, img, Ref<CanvasTexture>(), s.gamma };
	return tex;
}

Ref<CanvasTexture> DiabloBridge::get_special_cel_lit_texture(int special_id) {
	if (get_special_cel_texture(special_id).is_null())
		return Ref<CanvasTexture>();
	return light_picture(special_pictures[special_id]);
}

PackedByteArray DiabloBridge::get_dungeon_light_grid() const {
	PackedByteArray arr;
	arr.resize(112 * 112);
	uint8_t *w = arr.ptrw();
	devilution::CopyD1LightGrid(w, 112 * 112);
	return arr;
}

PackedByteArray DiabloBridge::get_dungeon_flags_grid() const {
	PackedByteArray arr;
	arr.resize(112 * 112);
	uint8_t *w = arr.ptrw();
	devilution::CopyD1FlagsGrid(w, 112 * 112);
	return arr;
}

void DiabloBridge::set_zoom_vision_radius(int radius) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetZoomVisionRadius, radius);
}

PackedByteArray DiabloBridge::get_dungeon_trans_grid() const {
	PackedByteArray arr;
	arr.resize(112 * 112);
	uint8_t *w = arr.ptrw();
	devilution::CopyD1TransGrid(w, 112 * 112);
	return arr;
}

PackedByteArray DiabloBridge::get_dungeon_trans_mask() const {
	PackedByteArray arr;
	arr.resize(112 * 112);
	uint8_t *w = arr.ptrw();
	devilution::CopyD1TransparencyMask(w, 112 * 112);
	return arr;
}

PackedByteArray DiabloBridge::get_trans_list() const {
	PackedByteArray arr;
	std::vector<uint8_t> list = devilution::GetTransList();
	arr.resize(list.size());
	if (!list.empty()) {
		std::memcpy(arr.ptrw(), list.data(), list.size());
	}
	return arr;
}

Dictionary DiabloBridge::get_player_continuous_pos() const {
	Dictionary d;
	devilution::D1PlayerEntityData data = devilution::GetPlayerEntityData();
	d["pos_x"] = data.posX;
	d["pos_y"] = data.posY;
	d["tile_x"] = data.tileX;
	d["tile_y"] = data.tileY;
	d["dir"] = data.dir;
	d["is_walking"] = data.isWalking;
	d["mode"] = data.mode;
	d["anim_frame"] = data.animFrame;
	d["action"] = String::utf8(data.action);
	d["hp"] = data.hp;
	d["max_hp"] = data.maxHp;
	d["hp_pct"] = (data.maxHp > 0) ? std::clamp(static_cast<float>(data.hp) / static_cast<float>(data.maxHp), 0.0f, 1.0f) : 0.0f;
	d["mana"] = data.mana;
	d["max_mana"] = data.maxMana;
	d["mana_pct"] = (data.maxMana > 0) ? std::clamp(static_cast<float>(data.mana) / static_cast<float>(data.maxMana), 0.0f, 1.0f) : 0.0f;
	d["player_class"] = data.playerClass;
	d["name"] = String::utf8(data.name);
	d["num_frames"] = data.numFrames;
	d["ticks_per_frame"] = data.ticksPerFrame;
	d["tick_in_frame"] = data.tickInFrame;
	d["action_frame"] = data.actionFrame;
	d["gfx_num"] = data.gfxNum;
	d["hand_l_type"] = data.handLType;
	d["hand_l_idx"] = data.handLIdx;
	d["hand_l_2h"] = data.handL2h;
	d["hand_r_type"] = data.handRType;
	d["hand_r_idx"] = data.handRIdx;
	d["hand_r_2h"] = data.handR2h;
	return d;
}

int64_t DiabloBridge::get_game_tick() const {
	return devilution::GetGameTick();
}

void DiabloBridge::frame_read() const {
	devilution::GodotFrames().Beat();
}

Array DiabloBridge::get_active_monsters_data(const Rect2 &near) const {
	Array arr;
	const bool all = !near.has_area();
	std::vector<devilution::D1MonsterEntityData> monsters = devilution::GetActiveMonstersData();
	for (const auto &m : monsters) {
		// the feet as native_25d_view.gd update_monsters() places them
		if (!all && !near.has_point(Vector2((m.posX - m.posY) * 32.0f, (m.posX + m.posY) * 16.0f + 20.0f)))
			continue;
		Dictionary md;
		md[keys_.id] = m.id;
		md[keys_.name] = String::utf8(m.name);
		md[keys_.type] = m.type;
		md[keys_.pos_x] = m.posX;
		md[keys_.pos_y] = m.posY;
		md[keys_.dir] = m.dir;
		md[keys_.hp] = m.hp;
		md[keys_.hp_raw] = m.hpRaw;
		md[keys_.max_hp] = m.maxHp;
		md[keys_.is_alive] = m.isAlive;
		md[keys_.is_walking] = m.isWalking;
		md[keys_.mode] = m.mode;
		md[keys_.anim_frame] = m.animFrame;
		md[keys_.is_visible] = m.isVisible;
		md[keys_.action] = String::utf8(m.action);
		md[keys_.hp_pct] = m.hpPct;
		md[keys_.is_own] = m.isOwn;
		md[keys_.tile_x] = m.tileX;
		md[keys_.tile_y] = m.tileY;
		md[keys_.target_x] = m.targetX;
		md[keys_.target_y] = m.targetY;
		md[keys_.has_target] = m.hasTarget;
		md[keys_.goal] = m.goal;
		md[keys_.plan_valid] = m.planValid;
		md[keys_.plan_from_x] = m.planFromX;
		md[keys_.plan_from_y] = m.planFromY;
		md[keys_.plan_dir_x] = m.planDirX;
		md[keys_.plan_dir_y] = m.planDirY;
		md[keys_.plan_jitter] = m.planJitter;
		md[keys_.plan_age] = m.planAge;
		md[keys_.plan_tick] = int64_t(m.planTick);
		md[keys_.tick_now] = int64_t(m.tickNow);
		arr.push_back(md);
	}
	return arr;
}

Dictionary DiabloBridge::get_player_sprite_data() const {
	Dictionary d;
	devilution::D1SpriteFrameRgba s = devilution::GetPlayerSpriteRgba();
	d["width"] = s.width;
	d["height"] = s.height;
	d["frame"] = s.frame;
	d["dir"] = s.dir;
	PackedByteArray bytes;
	if (!s.rgba.empty()) {
		bytes.resize(s.rgba.size());
		std::memcpy(bytes.ptrw(), s.rgba.data(), s.rgba.size());
	}
	d["rgba"] = bytes;
	return d;
}

Dictionary DiabloBridge::get_monster_sprite_data(int monster_id) const {
	Dictionary d;
	devilution::D1SpriteFrameRgba s = devilution::GetMonsterSpriteRgba(monster_id);
	d["width"] = s.width;
	d["height"] = s.height;
	d["frame"] = s.frame;
	d["dir"] = s.dir;
	PackedByteArray bytes;
	if (!s.rgba.empty()) {
		bytes.resize(s.rgba.size());
		std::memcpy(bytes.ptrw(), s.rgba.data(), s.rgba.size());
	}
	d["rgba"] = bytes;
	return d;
}

void DiabloBridge::send_input(int type, int code, int state, int x, int y) {
	devilution::PushDevilutionXInput(static_cast<uint32_t>(type),
									 static_cast<uint32_t>(code),
									 static_cast<uint32_t>(state),
									 static_cast<int32_t>(x),
									 static_cast<int32_t>(y));
}

// The view's light map from the engine's light levels: lut[level] for each cell, 0 beyond the table and where `shown` (may be
// empty) has a 0. Reads no engine state. 12,544 cells with every step of a fight took a script 1.3 ms on the PC (item 88).
PackedByteArray DiabloBridge::lit_bytes(const PackedByteArray &levels, const PackedByteArray &lut, const PackedByteArray &shown) {
	PackedByteArray out;
	const int64_t count = levels.size();
	out.resize(count);
	const uint8_t *from = levels.ptr();
	const uint8_t *table = lut.ptr();
	const uint8_t *mask = shown.ptr();
	const int64_t entries = lut.size();
	const int64_t masked = shown.size();
	uint8_t *to = out.ptrw();
	for (int64_t i = 0; i < count; ++i)
		to[i] = from[i] >= entries || (i < masked && mask[i] == 0) ? 0 : table[from[i]];
	return out;
}

PackedByteArray DiabloBridge::read_from_archive(const String &archive, const String &file) {
	PackedByteArray out;
	int32_t error = 0;
	auto mpq = devilution::MpqArchive::Open(archive.utf8().get_data(), error);
	if (!mpq)
		return out;
	std::size_t size = 0;
	const auto bytes = mpq->ReadFile(file.utf8().get_data(), size, error);
	if (error != 0 || bytes == nullptr)
		return out;
	out.resize(static_cast<int64_t>(size));
	std::memcpy(out.ptrw(), bytes.get(), size);
	return out;
}

int32_t DiabloBridge::godot_to_host_key(int64_t godot_keycode) {
	namespace HostKey = devilution::host::Key;
	const int32_t code = static_cast<int32_t>(godot_keycode);
	// Runs of keys that lie side by side in both numberings.
	if (code >= KEY_A && code <= KEY_Z)
		return HostKey::A + (code - KEY_A);
	if (code >= KEY_F1 && code <= KEY_F12)
		return HostKey::F1 + (code - KEY_F1);
	if (code >= KEY_F13 && code <= KEY_F24)
		return HostKey::F13 + (code - KEY_F13);
	if (code >= KEY_KP_1 && code <= KEY_KP_9)
		return HostKey::Kp1 + (code - KEY_KP_1);
	switch (code) {
	case KEY_ESCAPE: return HostKey::Escape;
	case KEY_TAB:
	case KEY_BACKTAB: return HostKey::Tab;
	case KEY_BACKSPACE: return HostKey::Backspace;
	case KEY_ENTER: return HostKey::Return;
	case KEY_INSERT: return HostKey::Insert;
	case KEY_DELETE: return HostKey::Delete;
	case KEY_PAUSE: return HostKey::Pause;
	case KEY_PRINT: return HostKey::PrintScreen;
	case KEY_HOME: return HostKey::Home;
	case KEY_END: return HostKey::End;
	case KEY_LEFT: return HostKey::Left;
	case KEY_UP: return HostKey::Up;
	case KEY_RIGHT: return HostKey::Right;
	case KEY_DOWN: return HostKey::Down;
	case KEY_PAGEUP: return HostKey::PageUp;
	case KEY_PAGEDOWN: return HostKey::PageDown;
	case KEY_SHIFT: return HostKey::LeftShift;
	case KEY_CTRL: return HostKey::LeftCtrl;
	case KEY_ALT: return HostKey::LeftAlt;
	case KEY_META: return HostKey::LeftMeta;
	case KEY_CAPSLOCK: return HostKey::CapsLock;
	case KEY_NUMLOCK: return HostKey::NumLock;
	case KEY_SCROLLLOCK: return HostKey::ScrollLock;
	case KEY_MENU: return HostKey::Menu;
	case KEY_KP_0: return HostKey::Kp0;
	case KEY_KP_ENTER: return HostKey::KpEnter;
	case KEY_KP_PERIOD: return HostKey::KpPeriod;
	case KEY_KP_DIVIDE: return HostKey::KpDivide;
	case KEY_KP_MULTIPLY: return HostKey::KpMultiply;
	case KEY_KP_SUBTRACT: return HostKey::KpMinus;
	case KEY_KP_ADD: return HostKey::KpPlus;
	default: return code; // printable keys have their character's code on both sides; engine codes pass too
	}
}

void DiabloBridge::send_key_event(int keycode, bool pressed) {
	const int32_t key = godot_to_host_key(keycode);
	send_input(3, key, pressed ? 1 : 0, key, 0);
}

void DiabloBridge::send_click_to_tile(int tile_x, int tile_y, int button_mask) {
	Vector2 world_pos = Vector2(static_cast<float>(tile_x - tile_y) * 32.0f, static_cast<float>(tile_x + tile_y) * 16.0f);
	Vector2i screen_pos = map_world_to_screen(world_pos);
	int btn = (button_mask == 2) ? 3 : 1;
	send_input(2, btn, 1, screen_pos.x, screen_pos.y);
	send_input(2, btn, 0, screen_pos.x, screen_pos.y);
}

void DiabloBridge::interact_with_item(int item_id, int tile_x, int tile_y) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::InteractWithItem, item_id, tile_x, tile_y);
}

void DiabloBridge::interact_with_object(int object_id, int tile_x, int tile_y) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::InteractWithObject, object_id, tile_x, tile_y);
}

void DiabloBridge::interact_with_monster(int monster_id) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::InteractWithMonster, monster_id);
}

void DiabloBridge::set_touch_controls(bool on) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetTouchControls, on ? 1 : 0);
}

bool DiabloBridge::run_key_action(const String &key, bool pressed) {
	const int index = devilution::GetBridgeKeyAction(key.utf8().get_data());
	if (index < 0)
		return false;
	devilution::PushBridgeAction(devilution::D1BridgeActionType::RunKeyAction, index, pressed ? 1 : 0);
	return true;
}

void DiabloBridge::set_host_keys(bool on) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetHostKeys, on ? 1 : 0);
}

void DiabloBridge::set_item_label_under_mouse(int item_id) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetItemLabelUnderMouse, item_id);
}

void DiabloBridge::touch_main(bool pressed) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::TouchMain, pressed ? 1 : 0);
}

Dictionary DiabloBridge::get_touch_target() const {
	const devilution::D1TouchTarget target = devilution::GetTouchTargetInfo();
	Dictionary d;
	d["kind"] = target.kind;
	d["cell"] = Vector2i(target.tileX, target.tileY);
	return d;
}

Dictionary DiabloBridge::get_checkpoint() const {
	const devilution::D1Checkpoint checkpoint = devilution::GetCheckpoint();
	Dictionary d;
	if (checkpoint.level < 0)
		return d;
	d["level"] = checkpoint.level;
	d["cell"] = Vector2i(checkpoint.tileX, checkpoint.tileY);
	d["active"] = checkpoint.isActive;
	d["open"] = checkpoint.isListOpen;
	return d;
}

Dictionary DiabloBridge::get_checkpoint_list() const {
	const devilution::D1CheckpointList list = devilution::GetCheckpointList();
	Array ways;
	for (const devilution::D1CheckpointWay &way : list.ways) {
		Dictionary w;
		w["level"] = way.level;
		w["kind"] = way.kind;
		w["active"] = way.isActive;
		w["here"] = way.isHere;
		ways.push_back(w);
	}
	Dictionary d;
	d["ways"] = ways;
	d["price"] = list.price;
	d["amount"] = list.amount;
	d["left"] = list.left;
	return d;
}

void DiabloBridge::travel_to_checkpoint(int level) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::TravelToCheckpoint, level);
}

void DiabloBridge::close_checkpoint_list() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CloseCheckpointList);
}

// Dev only: what dev_debug_command(40) counted; {} in a release core.
Dictionary DiabloBridge::dev_checkpoint_trial() const {
	Dictionary d;
	const devilution::D1CheckpointTrial trial = devilution::GetCheckpointTrial();
	if (trial.levels == 0)
		return d;
	d["levels"] = trial.levels;
	d["without"] = trial.without;
	d["room"] = Array::make(trial.room[0], trial.room[1], trial.room[2]);
	d["covered"] = trial.covered;
	d["crowded"] = trial.crowded;
	d["least_steps"] = trial.leastSteps;
	return d;
}

void DiabloBridge::cast_at_nearest(int slot) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CastAtNearest, slot);
}

void DiabloBridge::cast_from_bar(int slot) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CastFromBar, slot);
}

void DiabloBridge::cast_at_cell(int slot, const Vector2i &cell) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CastAtCell, slot, cell.x, cell.y);
}

void DiabloBridge::equip_item(int cell, int body) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::EquipItem, cell, body);
}

void DiabloBridge::take_off(int body) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::TakeOff, body);
}

void DiabloBridge::drop_item(int container, int index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::DropItem, container, index);
}

void DiabloBridge::move_item(int from, int from_index, int to, int to_index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::MoveItem, from, from_index, to, to_index);
}

void DiabloBridge::stow_held_item(bool on_floor) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::StowHeldItem, on_floor ? 1 : 0);
}

Dictionary DiabloBridge::get_store_goods() const {
	const auto store = devilution::GetBridgeStoreGoods();
	Dictionary d;
	if (store.kind[0] == '\0')
		return d;
	Array goods;
	for (const auto &good : store.goods) {
		Dictionary g = InvDataToDict(good.item);
		g["price"] = good.price;
		g["affordable"] = good.affordable;
		g["worn"] = good.worn;
		goods.push_back(g);
	}
	d["kind"] = String(store.kind);
	d["goods"] = goods;
	d["deal"] = store.deals;
	return d;
}

Vector2i DiabloBridge::get_store_rev() const {
	const auto rev = devilution::GetBridgeStoreRev();
	return Vector2i(rev.list, rev.deals);
}

void DiabloBridge::store_deal(int index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::StoreDealItem, index);
}

Dictionary DiabloBridge::get_store_answer() const {
	const auto last = devilution::GetBridgeStoreAnswer();
	Dictionary d;
	d["answer"] = String(last.answer);
	if (last.hasItem)
		d["item"] = InvDataToDict(last.item);
	return d;
}

void DiabloBridge::use_cursor_at(const Vector2i &cell) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseCursorAt, cell.x, cell.y);
}

void DiabloBridge::use_cursor_on_item(int container, int index) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseCursorOnItem, container, index);
}

int DiabloBridge::get_cursor_spell() const {
	return devilution::GetCursorSpell();
}

int DiabloBridge::save_on_leave() {
	return devilution::BridgeSaveOnLeave();
}

Dictionary DiabloBridge::get_leave_save() const {
	const auto last = devilution::GetLeaveSave();
	Dictionary d;
	d["seq"] = last.seq;
	d["answer"] = String(last.answer);
	return d;
}

bool DiabloBridge::has_leave_copy(int save_num) const {
	return devilution::HasLeaveCopy(static_cast<uint32_t>(save_num));
}

bool DiabloBridge::take_back_leave_copy(int save_num) {
	return devilution::BridgeTakeBackLeaveCopy(static_cast<uint32_t>(save_num));
}

// A hero out of the game as a file and into it (hero_file.h, plan item 143), only in the hero choice.
PackedByteArray DiabloBridge::read_hero_file(int save_num) {
	const std::string bytes = devilution::BridgeReadHeroFile(static_cast<uint32_t>(save_num));
	PackedByteArray out;
	out.resize(static_cast<int64_t>(bytes.size()));
	std::copy(bytes.begin(), bytes.end(), out.ptrw());
	return out;
}

// `problem`: "", "no_hero", "hellfire" or "class".
Dictionary DiabloBridge::look_at_hero_file(const PackedByteArray &bytes) {
	const auto hero = devilution::BridgeLookAtHeroFile(std::string(reinterpret_cast<const char *>(bytes.ptr()), static_cast<size_t>(bytes.size())));
	static const char *const problems[] = { "", "no_hero", "hellfire", "class" };
	Dictionary d;
	d["problem"] = String(problems[static_cast<size_t>(hero.problem)]);
	d["name"] = String::utf8(hero.name.c_str());
	d["level"] = hero.level;
	d["class_id"] = hero.heroClass;
	return d;
}

int DiabloBridge::take_hero_file(int over) {
	return devilution::BridgeTakeHeroFile(over);
}

Dictionary DiabloBridge::get_item_answer() const {
	const auto last = devilution::GetItemAnswer();
	Dictionary d;
	d["seq"] = last.seq;
	d["answer"] = String(last.answer);
	return d;
}

void DiabloBridge::talk_to_towner(int towner) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::TalkToTowner, towner);
}

void DiabloBridge::walk_to_tile(int tile_x, int tile_y) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::WalkToTile, tile_x, tile_y);
}

// Dev only: does nothing (false) unless env D1DE_DEV_WARP=1 and the core is a _DEBUG build.
bool DiabloBridge::dev_warp_to_level(int level) {
	if (devilution::host::Environment("D1DE_DEV_WARP") != "1") {
		return false;
	}
	return devilution::BridgeDevWarpToLevel(level);
}

// Dev only, same gate as dev_warp_to_level: "save as" a new slot (CAPTURE_MODE=clone_heroes). Queued (Rule #6).
bool DiabloBridge::dev_save_hero_copy(int target_slot, int suffix) {
	if (devilution::host::Environment("D1DE_DEV_WARP") != "1") {
		return false;
	}
	return devilution::BridgeDevSaveHeroCopy(target_slot, suffix);
}

// Dev only, same gate: the game menu's Load Game from another slot (CAPTURE_MODE=clone_verify). Queued (Rule #6).
bool DiabloBridge::dev_load_save_slot(int slot) {
	if (devilution::host::Environment("D1DE_DEV_WARP") != "1") {
		return false;
	}
	return devilution::BridgeDevLoadSaveSlot(slot);
}

int DiabloBridge::get_dev_save_hero_status() {
	return devilution::GetBridgeDevSaveHeroStatus();   // an atomic, no engine memory
}

// Dev only, gated like dev_warp_to_level: 1 questmap N, 2 givequest N, 3 restart N (the engine's debug commands).
// Plan item 63: hold the engine's game logic while the Loading screen covers the Remake build (a queued action, Rule #6).
void DiabloBridge::set_game_logic_hold(bool hold) {
	devilution::BridgeSetGameLogicHold(hold);
}

bool DiabloBridge::is_game_logic_held() const {
	return devilution::IsBridgeGameLogicHeld();
}

// Dev only, gated like dev_warp_to_level: the numbers of the classes as JSON (test_class_rules_engine.gd); "" until the engine has them.
String DiabloBridge::dev_class_rules() {
	if (devilution::host::Environment("D1DE_DEV_WARP") != "1") {
		return String();
	}
	return String::utf8(devilution::BridgeDevClassRules().c_str());
}

bool DiabloBridge::dev_debug_command(int command, int arg) {
	if (devilution::host::Environment("D1DE_DEV_WARP") != "1") {
		return false;
	}
	return devilution::BridgeDevDebugCommand(command, arg);
}

PackedByteArray DiabloBridge::get_frame_bytes() {
	PackedByteArray arr;
	int w = devilution::g_D1EngineData.width;
	int h = devilution::g_D1EngineData.height;
	if (w <= 0 || h <= 0) return arr;

	size_t reqSize = static_cast<size_t>(w) * h * 4;
	arr.resize(reqSize);
	uint8_t *dest = arr.ptrw();

	uint32_t outId = 0;
	int outW = 0, outH = 0;
	if (!devilution::CopyD1FrameBytes(dest, reqSize, &outId, &outW, &outH)) {
		arr.clear();
	}
	return arr;
}

int DiabloBridge::get_frame_width() const {
	return devilution::g_D1EngineData.width;
}

int DiabloBridge::get_frame_height() const {
	return devilution::g_D1EngineData.height;
}

int DiabloBridge::get_frame_id() const {
	return devilution::g_D1EngineData.frameId;
}

bool DiabloBridge::update_image_texture(Ref<ImageTexture> p_texture) {
	if (p_texture.is_null()) {
		return false;
	}

	int w = devilution::g_D1EngineData.width;
	int h = devilution::g_D1EngineData.height;
	if (w <= 0 || h <= 0) {
		return false;
	}

	PackedByteArray buffer;
	size_t reqSize = static_cast<size_t>(w) * h * 4;
	buffer.resize(reqSize);
	uint8_t *dest = buffer.ptrw();

	uint32_t outId = 0;
	int outW = 0, outH = 0;
	if (!devilution::CopyD1FrameBytes(dest, reqSize, &outId, &outW, &outH)) {
		return false;
	}

	Ref<Image> img = Image::create_from_data(outW, outH, false, Image::FORMAT_RGBA8, buffer);
	if (img.is_null() || img->is_empty()) {
		return false;
	}

	p_texture->set_image(img);
	return true;
}

PackedVector2Array DiabloBridge::pop_video_pcm(int max_frames) {
	PackedVector2Array result;
	const int64_t frames = std::min<int64_t>(std::max(max_frames, 0), devilution::GetVideoPcmRing().Available());
	if (frames == 0) {
		return result;
	}
	std::vector<float> samples(static_cast<size_t>(frames) * 2);
	const size_t popped = devilution::GetVideoPcmRing().PopStereo(samples.data(), static_cast<size_t>(frames));
	result.resize(static_cast<int64_t>(popped));
	Vector2 *out = result.ptrw();
	for (size_t i = 0; i < popped; ++i) {
		out[i] = Vector2(samples[2 * i], samples[2 * i + 1]);
	}
	return result;
}

// No bridge lock: the ring has its own, and the flags are atomic.
Dictionary DiabloBridge::get_video_audio_state() const {
	const devilution::host::PcmRing &ring = devilution::GetVideoPcmRing();
	Dictionary state;
	state["active"] = devilution::IsVideoAudioActive();
	state["id"] = devilution::GetVideoAudioId();
	state["sample_rate"] = ring.SampleRate();
	state["channels"] = ring.Channels();
	// DevilutionX's own formula for its videos: the slider's percent as a linear gain, like the SFX bus.
	state["volume_linear"] = static_cast<float>(devilution::sound_get_or_set_sound_volume(1) - VOLUME_MIN) / -VOLUME_MIN;
	state["dropped"] = static_cast<int64_t>(ring.DroppedFrames());
	return state;
}

Array DiabloBridge::poll_audio_events() {
	devilution::D1AudioEvent events[64];
	size_t count = devilution::PopDevilutionXAudioEvents(events, 64);
	Array result;
	for (size_t i = 0; i < count; ++i) {
		Dictionary d;
		d["type"] = (int)events[i].type; // 1 = MUSIC_PLAY, 2 = MUSIC_STOP, 3 = SFX_PLAY
		d["path"] = String(events[i].path);
		d["volume"] = events[i].volume;
		d["pan"] = events[i].pan;
		d["tile_x"] = events[i].tileX;
		d["tile_y"] = events[i].tileY;
		d["has_pos"] = events[i].hasPos;
		d["overlap"] = events[i].mayOverlap;
		result.push_back(d);
	}
	return result;
}

PackedByteArray DiabloBridge::get_asset_bytes(const String &path) {
	CharString cs = path.utf8();
	std::vector<uint8_t> bytes = devilution::LoadDevilutionXAsset(cs.get_data());
	PackedByteArray pba;
	if (!bytes.empty()) {
		pba.resize(bytes.size());
		std::memcpy(pba.ptrw(), bytes.data(), bytes.size());
	}
	return pba;
}

// A WAV parsed from memory tolerantly (plan item 81): some original Diablo WAVs carry chunk or header sizes past
// their data, and Godot's strict AudioStreamWAV::load_from_buffer answers with "p_position > length" seek errors
// and "Reading less data than requested" (owner's log 2026-12-16). Chunk sizes are clamped to the bytes that
// exist, unknown chunks are skipped, and anything that still makes no sense returns invalid so the caller falls
// back to the strict parser. `warn` receives a one-line note about the first clamp, so the log names the defect.
static Ref<AudioStreamWAV> wav_load_tolerant(const PackedByteArray &pba, String &warn) {
	const int64_t n = pba.size();
	const uint8_t *d = pba.ptr();
	if (n < 12 || memcmp(d, "RIFF", 4) != 0 || memcmp(d + 8, "WAVE", 4) != 0) {
		return Ref<AudioStreamWAV>();
	}
	auto u16 = [&](int64_t o) -> int { return (o + 2 <= n) ? (int)(d[o] | (d[o + 1] << 8)) : -1; };
	auto u32 = [&](int64_t o) -> int64_t {
		if (o + 4 > n) {
			return -1;
		}
		return (int64_t)d[o] | ((int64_t)d[o + 1] << 8) | ((int64_t)d[o + 2] << 16) | ((int64_t)d[o + 3] << 24);
	};
	int fmt_tag = -1, fmt_ch = -1, fmt_rate = -1, fmt_bits = -1;
	int64_t data_off = -1, data_len = 0;
	int64_t pos = 12;
	while (pos + 8 <= n) {
		const char id0 = (char)d[pos], id1 = (char)d[pos + 1], id2 = (char)d[pos + 2], id3 = (char)d[pos + 3];
		int64_t sz = u32(pos + 4);
		if (sz < 0) {
			break;
		}
		const int64_t avail = n - (pos + 8);
		if (sz > avail && fmt_tag >= 0 && data_off >= 0) {
			// Junk after the fmt and data chunks (sfx/misc/fballbow.wav: an odd-sized data chunk without its
			// pad byte, so the LIST chunk after it reads one byte off as 'ISTn' with a garbage size). The sound
			// is complete; this junk is what sent Godot's strict parser seeking past the end (item 81).
			break;
		}
		if (sz > avail) {
			if (warn.is_empty()) {
				warn = vformat("wav chunk '%c%c%c%c' size %lld clamped to %lld (file overstates its data)", id0, id1, id2, id3, sz, avail);
			}
			sz = avail;
		}
		if (memcmp(d + pos, "fmt ", 4) == 0 && sz >= 16) {
			fmt_tag = u16(pos + 8);
			fmt_ch = u16(pos + 10);
			fmt_rate = (int)u32(pos + 12);
			fmt_bits = u16(pos + 22); // tag u16, channels u16, rate u32, byte rate u32, block align u16, bits u16
		} else if (memcmp(d + pos, "data", 4) == 0) {
			data_off = pos + 8;
			data_len = sz;
		}
		pos += 8 + sz + (sz & 1);
	}
	if (data_off < 0 || fmt_tag != 1 || (fmt_bits != 8 && fmt_bits != 16) || fmt_ch < 1 || fmt_ch > 2 || fmt_rate <= 0) {
		return Ref<AudioStreamWAV>();
	}
	Ref<AudioStreamWAV> stream;
	stream.instantiate();
	stream->set_format(fmt_bits == 8 ? AudioStreamWAV::FORMAT_8_BITS : AudioStreamWAV::FORMAT_16_BITS);
	stream->set_mix_rate(fmt_rate);
	stream->set_stereo(fmt_ch == 2);
	PackedByteArray data;
	data.resize(data_len);
	uint8_t *out = data.ptrw();
	memcpy(out, d + data_off, data_len);
	if (fmt_bits == 8) {
		// 8-bit WAV samples are unsigned (silence is 128), Godot's are signed.
		for (int64_t i = 0; i < data_len; ++i) {
			out[i] ^= 0x80;
		}
	}
	stream->set_data(data);
	return stream;
}

Ref<AudioStreamWAV> DiabloBridge::load_wav_stream(const String &path, bool loop) {
	PackedByteArray pba = get_asset_bytes(path);
	if (pba.is_empty()) {
		return Ref<AudioStreamWAV>();
	}

	String warn;
	Ref<AudioStreamWAV> stream = wav_load_tolerant(pba, warn);
	if (!stream.is_valid()) {
		stream = AudioStreamWAV::load_from_buffer(pba);
	}
	if (!warn.is_empty()) {
		WARN_PRINT(vformat("load_wav_stream %s: %s", path, warn));
	}
	if (stream.is_valid() && loop) {
		int bytes_per_sample = (stream->get_format() == AudioStreamWAV::FORMAT_16_BITS) ? 2 : 1;
		int channels = stream->is_stereo() ? 2 : 1;
		int frame_size = bytes_per_sample * channels;
		int total_frames = (frame_size > 0) ? (stream->get_data().size() / frame_size) : 0;
		stream->set_loop_mode(AudioStreamWAV::LOOP_FORWARD);
		stream->set_loop_begin(0);
		stream->set_loop_end(total_frames);
	}
	return stream;
}

Array DiabloBridge::get_active_lights() const {
	Array arr;
	auto lights = devilution::GetActiveEngineLights();
	for (const auto &l : lights) {
		Dictionary d;
		d["norm_pos"] = Vector2(l.normX, l.normY);
		float wx = (l.normX - 0.5f) * 16.0f;
		float wy = (0.5f - l.normY) * 9.0f;
		d["world_pos"] = Vector3(wx, wy, 0.55f);
		d["radius"] = l.radius;
		d["type"] = l.type;
		d["tile_x"] = l.tileX;
		d["tile_y"] = l.tileY;
		arr.append(d);
	}
	return arr;
}

Array DiabloBridge::get_wall_occluders() const {
	Array arr;
	auto occluders = devilution::GetActiveWallOccluders();
	for (const auto &o : occluders) {
		float wx = (o.normX - 0.5f) * 16.0f;
		float wy = (0.5f - o.normY) * 9.0f;
		arr.append(Vector3(wx, wy, 0.35f));
	}
	return arr;
}

Array DiabloBridge::poll_visual_events() {
	Array arr;
	auto events = devilution::DrainVisualEvents();
	for (const auto &ev : events) {
		Dictionary d;
		d["type"] = static_cast<int>(ev.type);
		d["norm_pos"] = Vector2(ev.normX, ev.normY);
		float wx = (ev.normX - 0.5f) * 16.0f;
		float wy = (0.5f - ev.normY) * 9.0f;
		d["world_pos"] = Vector3(wx, wy, 0.50f);
		d["tile"] = Vector2i(ev.tileX, ev.tileY);
		d["dir"] = Vector2(ev.dirX, ev.dirY);
		d["intensity"] = ev.intensity;
		arr.append(d);
	}
	return arr;
}

Array DiabloBridge::poll_combat_events() {
	Array arr;
	auto events = devilution::DrainCombatEvents();
	for (const auto &ev : events) {
		Dictionary d;
		d["type"] = static_cast<int>(ev.type);
		d["source_id"] = ev.sourceId;
		d["target_id"] = ev.targetId;
		d["tile"] = Vector2i(ev.tileX, ev.tileY);
		d["damage"] = ev.damage;
		d["damage_raw"] = ev.damageRaw;
		d["target_hp_raw"] = ev.targetHpRaw;
		d["target_hp"] = ev.targetHp;
		d["target_max_hp"] = ev.targetMaxHp;
		d["damage_type"] = ev.damageType;
		d["is_crit"] = ev.isCrit;
		d["exp_gained"] = ev.expGained;
		d["new_level"] = ev.newLevel;
		d["tick"] = static_cast<int64_t>(ev.tick);
		arr.append(d);
	}
	return arr;
}

Dictionary DiabloBridge::get_character_info() const {
	Dictionary d;
	auto info = devilution::GetCharacterInfo();
	d["name"] = String::utf8(info.name);
	d["class"] = info.playerClass;
	d["level"] = info.level;
	d["exp"] = info.exp;
	d["next_exp"] = info.nextExp;
	d["gold"] = info.gold;

	d["str_base"] = info.strBase;
	d["str_now"] = info.strNow;
	d["str_max"] = info.strMax;

	d["mag_base"] = info.magBase;
	d["mag_now"] = info.magNow;
	d["mag_max"] = info.magMax;

	d["dex_base"] = info.dexBase;
	d["dex_now"] = info.dexNow;
	d["dex_max"] = info.dexMax;

	d["vit_base"] = info.vitBase;
	d["vit_now"] = info.vitNow;
	d["vit_max"] = info.vitMax;

	d["stat_pts"] = info.statPts;

	d["hp"] = info.hp;
	d["max_hp"] = info.maxHp;
	d["mana"] = info.mana;
	d["max_mana"] = info.maxMana;

	d["armor"] = info.armor;
	d["to_hit"] = info.toHit;
	d["dmg_min"] = info.dmgMin;
	d["dmg_max"] = info.dmgMax;

	d["res_magic"] = info.resMagic;
	d["res_fire"] = info.resFire;
	d["res_lightning"] = info.resLightning;

	return d;
}

void DiabloBridge::add_attribute_point(int attr_idx) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::AddAttributePoint, attr_idx);
}

bool DiabloBridge::is_character_open() const {
	return devilution::IsCharacterSheetOpen();
}

void DiabloBridge::toggle_character_sheet() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ToggleCharacterSheet);
}

Array DiabloBridge::get_quests_info() const {
	Array arr;
	auto list = devilution::GetQuestsInfo();
	for (const auto &qe : list) {
		Dictionary q;
		q["id"] = qe.idx;
		q["idx"] = qe.idx;
		q["name"] = String::utf8(qe.name);
		q["is_finished"] = qe.isFinished;
		q["isFinished"] = qe.isFinished;
		q["level"] = qe.level;
		q["state"] = qe.isFinished ? 3 : 2;
		arr.push_back(q);
	}
	return arr;
}

void DiabloBridge::select_quest(int quest_idx) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SelectQuest, quest_idx);
}

bool DiabloBridge::is_quest_log_open() const {
	return devilution::IsQuestLogOpen();
}

void DiabloBridge::toggle_quest_log() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ToggleQuestLog);
}

bool DiabloBridge::is_inventory_open() const {
	return devilution::IsInventoryOpen();
}

void DiabloBridge::toggle_inventory() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ToggleInventory);
}

void DiabloBridge::set_active_ui_panel(int panel) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetActiveUiPanel, panel);
}

void DiabloBridge::close_all_ui_panels() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CloseAllUiPanels);
}

void DiabloBridge::set_ui_panels(int left, int right) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetUiPanels, left, right);
}

Vector2i DiabloBridge::get_ui_panels() const {
	int left = 0;
	int right = 0;
	devilution::GetUiPanels(left, right);
	return Vector2i(left, right);
}

PackedInt64Array DiabloBridge::get_hud_state_hashes() const {
	PackedInt64Array out;
	for (int64_t h : devilution::GetHudStateHashes())
		out.push_back(h);
	return out;
}

int DiabloBridge::get_active_ui_panel() const {
	return devilution::GetActiveUiPanel();
}


static Dictionary InvDataToDict(const devilution::D1InvItemData &item) {
	Dictionary d;
	d["slot_id"] = item.slotId;
	d["type"] = item.type;
	d["misc_id"] = item.miscId;
	d["spell_id"] = item.spellId;
	d["curs"] = item.curs;
	d["curs_id"] = item.cursId;
	d["quality"] = item.quality;
	d["name"] = String::utf8(item.name);
	d["stats"] = String::utf8(item.stats.c_str());
	PackedStringArray powers;
	for (const std::string &power : item.powers)
		powers.push_back(String::utf8(power.c_str()));
	d["powers"] = powers;
	PackedStringArray class_lines;
	for (const std::string &line : item.classLines)
		class_lines.push_back(String::utf8(line.c_str()));
	d["class_lines"] = class_lines;
	d["cell_x"] = item.cellX;
	d["cell_y"] = item.cellY;
	d["cell_w"] = item.cellW;
	d["cell_h"] = item.cellH;
	d["can_use"] = item.canUse;
	d["needs_met"] = item.needsMet;
	d["refused"] = String::utf8(item.refused.c_str());
	d["is_identified"] = item.isIdentified;
	d["durability"] = item.durability;
	d["max_durability"] = item.maxDurability;
	d["value"] = item.value;
	d["inv_list_index"] = item.invListIndex;
	d["min_dam"] = item.minDam;
	d["max_dam"] = item.maxDam;
	d["ac"] = item.armor;
	d["place"] = String::utf8(item.place);
	return d;
}

int DiabloBridge::get_inventory_version() const {
	return static_cast<int>(devilution::GetInventoryVersion());
}

Array DiabloBridge::get_player_equipment() const {
	Array arr;
	auto eq = devilution::GetPlayerEquipmentData();
	for (const auto &item : eq) {
		arr.push_back(InvDataToDict(item));
	}
	return arr;
}

Array DiabloBridge::get_player_backpack() const {
	Array arr;
	auto bp = devilution::GetPlayerBackpackData();
	for (const auto &item : bp) {
		arr.push_back(InvDataToDict(item));
	}
	return arr;
}

Dictionary DiabloBridge::get_player_hold_item() const {
	auto hold = devilution::GetPlayerHoldItemData();
	if (hold.cursId <= 0)
		return Dictionary();
	return InvDataToDict(hold);
}

bool DiabloBridge::has_held_item() const {
	return devilution::HasHeldItem();
}

bool DiabloBridge::drop_held_item() {
	return devilution::DropHeldItem();
}

Ref<ImageTexture> DiabloBridge::get_item_texture(int curs_id) {
	if (curs_id <= 0)
		return Ref<ImageTexture>();

	auto it = item_texture_cache.find(curs_id);
	if (it != item_texture_cache.end() && it->second.is_valid())
		return it->second;

	auto icon = devilution::GetItemSpriteRgba(curs_id);
	if (icon.rgba.empty() || icon.width <= 0 || icon.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(icon.rgba.size());
	std::memcpy(pba.ptrw(), icon.rgba.data(), icon.rgba.size());

	Ref<Image> img = Image::create_from_data(icon.width, icon.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	// Upscale 4X with nearest-neighbor to match 4X HD cell dimensions (28x28 -> 112x112, 28x84 -> 112x336, 56x84 -> 224x336)
	img->resize(icon.width * 4, icon.height * 4, Image::INTERPOLATE_NEAREST);

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	item_texture_cache[curs_id] = tex;
	return tex;
}

void DiabloBridge::click_inventory_slot(int slot_type, int slot_idx, bool is_shift, bool is_ctrl) {
	// bool args encoded as 0/1; drained on the engine thread each frame.
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ClickInventorySlot, slot_type, slot_idx, is_shift ? 1 : 0, is_ctrl ? 1 : 0);
}

void DiabloBridge::use_inventory_slot(int slot_type, int slot_idx) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::UseInventorySlot, slot_type, slot_idx);
}

void DiabloBridge::use_inventory_slot_native(int slot_type, int slot_idx, int misc_id, int hp_mode, int hp_delta,
    int mana_mode, int mana_delta, int str_delta, int mag_delta, int dex_delta, int vit_delta) {
	devilution::PushBridgeActionWithNativeEffect(devilution::D1BridgeActionType::UseInventorySlot,
	    slot_type, make_native_item_effect(misc_id, hp_mode, hp_delta, mana_mode, mana_delta,
	        str_delta, mag_delta, dex_delta, vit_delta), slot_idx);
}

int DiabloBridge::get_cursor_id() const {
	return devilution::GetCurrentCursorId();
}

int DiabloBridge::get_rng_seed() const {
	// Read-only: the native logic layer must reproduce the C++ RNG stream exactly.
	return static_cast<int>(devilution::GetLCGEngineState());
}

int DiabloBridge::get_last_action_rng_seed() const {
	// Seed the engine had when the last queued action actually ran. Use this (not get_rng_seed())
	// for parity predictions of RNG-dependent actions.
	return static_cast<int>(devilution::GetLastBridgeActionSeed());
}

int DiabloBridge::get_last_action_end_seed() const {
	// LCG state right after the last queued action ran. The mirror replays its own draws from
	// get_last_action_rng_seed(); if it consumed the same draws, this state matches exactly.
	return static_cast<int>(devilution::GetLastBridgeActionEndSeed());
}

int DiabloBridge::get_last_action_type() const {
	return devilution::GetLastBridgeActionType();
}

int DiabloBridge::get_last_action_seq() const {
	return static_cast<int>(devilution::GetLastBridgeActionSeq());
}

Dictionary DiabloBridge::get_last_tick_rng() const {
	// Tick-boundary seed pair of the last completed engine tick (C-RNG-1, read-only, atomic).
	// Keys: tick (the tick that ran), startSeed (LCG state at its start), endSeed (state after
	// CountGameTick), valid (false when no tick has completed yet or the read was torn).
	Dictionary d;
	const auto pair = devilution::GetLastTickRngPair();
	d["tick"] = static_cast<int64_t>(pair.tick);
	d["startSeed"] = static_cast<int64_t>(pair.startSeed);
	d["endSeed"] = static_cast<int64_t>(pair.endSeed);
	d["valid"] = pair.valid;
	return d;
}

void DiabloBridge::stage_plan_step(int monster_id, int from_x, int from_y, int dir_dx, int dir_dy, int plan_tick, int goal_x, int goal_y) {
	// P-1 staging shadow: route through the bridge job queue like every mutator; the drain arms
	// the decision on the engine thread and AiPlanWalk currently only validates + counts it.
	devilution::D1StagedPlanStep step;
	step.monsterId = monster_id;
	step.fromX = from_x;
	step.fromY = from_y;
	step.dirDx = dir_dx;
	step.dirDy = dir_dy;
	step.planTick = plan_tick;
	step.goalX = goal_x;
	step.goalY = goal_y;
	devilution::PushStagedPlanStep(step);
}

Dictionary DiabloBridge::get_staged_plan_stats() const {
	const auto s = devilution::GetStagedPlanStats();
	Dictionary d;
	d["submitted"] = static_cast<int64_t>(s.submitted);
	d["would_accept"] = static_cast<int64_t>(s.wouldAccept);
	d["discard_expired"] = static_cast<int64_t>(s.discardExpired);
	d["discard_from_mismatch"] = static_cast<int64_t>(s.discardFromMismatch);
	d["discard_goal_mismatch"] = static_cast<int64_t>(s.discardGoalMismatch);
	d["discard_not_stand"] = static_cast<int64_t>(s.discardNotStand);
	d["discard_not_accessible"] = static_cast<int64_t>(s.discardNotAccessible);
	d["no_staged"] = static_cast<int64_t>(s.noStaged);
	return d;
}

void DiabloBridge::cancel_targeting_cursor() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CancelTargetingCursor);
}

Ref<ImageTexture> DiabloBridge::get_cursor_texture(int curs_id) {
	if (curs_id <= 0)
		return Ref<ImageTexture>();

	auto it = cursor_texture_cache.find(curs_id);
	if (it != cursor_texture_cache.end() && it->second.is_valid())
		return it->second;

	auto icon = devilution::GetItemSpriteRgba(curs_id);
	if (icon.rgba.empty() || icon.width <= 0 || icon.height <= 0)
		return Ref<ImageTexture>();

	uint8_t max_rgb = 0;
	for (size_t i = 0; i + 3 < icon.rgba.size(); i += 4) {
		if (icon.rgba[i + 3] > 0) {
			uint8_t ch = std::max(icon.rgba[i], std::max(icon.rgba[i + 1], icon.rgba[i + 2]));
			if (ch > max_rgb)
				max_rgb = ch;
		}
	}
	if (max_rgb <= 16)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(icon.rgba.size());
	std::memcpy(pba.ptrw(), icon.rgba.data(), icon.rgba.size());

	Ref<Image> img = Image::create_from_data(icon.width, icon.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	// 2X scale for crisp, appropriately sized custom OS mouse cursor
	img->resize(icon.width * 2, icon.height * 2, Image::INTERPOLATE_NEAREST);

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	cursor_texture_cache[curs_id] = tex;
	return tex;
}

Array DiabloBridge::get_player_durability_warnings() const {
	Array arr;
	auto warnings = devilution::GetPlayerDurabilityWarnings();
	for (const auto &w : warnings) {
		Dictionary d;
		d["slot_id"] = w.slotId;
		d["icon_idx"] = w.iconIdx;
		d["curs_id"] = w.cursId;
		d["frame_idx"] = w.frameIdx;
		d["durability"] = w.durability;
		d["max_durability"] = w.maxDurability;
		d["status"] = w.status;
		d["name"] = String::utf8(w.name);
		arr.push_back(d);
	}
	return arr;
}

Ref<ImageTexture> DiabloBridge::get_durability_icon(int frame_idx) {
	if (frame_idx < 0 || frame_idx >= 16)
		return Ref<ImageTexture>();

	auto it = durability_texture_cache.find(frame_idx);
	if (it != durability_texture_cache.end() && it->second.is_valid())
		return it->second;

	auto icon = devilution::GetDurabilityIconRgba(frame_idx);
	if (icon.rgba.empty() || icon.width <= 0 || icon.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(icon.rgba.size());
	std::memcpy(pba.ptrw(), icon.rgba.data(), icon.rgba.size());

	Ref<Image> img = Image::create_from_data(icon.width, icon.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	durability_texture_cache[frame_idx] = tex;
	return tex;
}

Ref<ImageTexture> DiabloBridge::get_durability_icon_composite(int icon_idx, int durability) {
	if (icon_idx < 0 || icon_idx >= 8)
		return Ref<ImageTexture>();

	int clamped_dur = std::clamp(durability, 0, 5);
	int cache_key = 100 + icon_idx * 10 + clamped_dur;

	auto it = durability_texture_cache.find(cache_key);
	if (it != durability_texture_cache.end() && it->second.is_valid())
		return it->second;

	auto icon = devilution::GetDurabilityCompositeIconRgba(icon_idx, clamped_dur);
	if (icon.rgba.empty() || icon.width <= 0 || icon.height <= 0)
		return Ref<ImageTexture>();

	PackedByteArray pba;
	pba.resize(icon.rgba.size());
	std::memcpy(pba.ptrw(), icon.rgba.data(), icon.rgba.size());

	Ref<Image> img = Image::create_from_data(icon.width, icon.height, false, Image::FORMAT_RGBA8, pba);
	if (img.is_null())
		return Ref<ImageTexture>();

	Ref<ImageTexture> tex = ImageTexture::create_from_image(img);
	durability_texture_cache[cache_key] = tex;
	return tex;
}

Array DiabloBridge::get_active_objects() const {
	Array arr;
	auto list = devilution::GetActiveObjectsList();
	for (const auto &obj : list) {
		Dictionary d;
		d["id"] = obj.id;
		d["type"] = obj.type;
		d["tile_x"] = obj.tileX;
		d["tile_y"] = obj.tileY;
		d["anim_frame"] = obj.animFrame;
		d["anim_total"] = obj.animTotal;
		d["pre_flag"] = obj.preFlag;
		d["solid"] = obj.solid;
		d["selectable"] = obj.selectable;
		d["width"] = obj.width;
		d["height"] = obj.height;
		d["is_open"] = obj.isOpen;
		d["is_broken"] = obj.isBroken;
		d["category"] = String::utf8(obj.category);
		d["graphic"] = String::utf8(obj.graphic);
		arr.push_back(d);
	}
	return arr;
}

static Dictionary object_picture(const devilution::D1ObjectSpriteRgba &data) {
	Dictionary d;
	d["width"] = data.width;
	d["height"] = data.height;
	PackedByteArray pba;
	pba.resize(data.rgba.size());
	if (!data.rgba.empty()) {
		std::memcpy(pba.ptrw(), data.rgba.data(), data.rgba.size());
	}
	d["rgba"] = pba;
	return d;
}

Dictionary DiabloBridge::get_object_sprite_data(int object_id) const {
	return object_picture(devilution::GetObjectSpriteRgba(object_id));
}

Dictionary DiabloBridge::get_checkpoint_picture(bool active) const {
	return object_picture(devilution::GetCheckpointPictureRgba(active));
}

Array DiabloBridge::get_active_items() const {
	Array arr;
	auto list = devilution::GetActiveItemsList();
	for (const auto &item : list) {
		Dictionary d;
		d["id"] = item.id;
		d["tile_x"] = item.tileX;
		d["tile_y"] = item.tileY;
		d["curs_id"] = item.cursId;
		d["quality"] = item.quality;
		d["identified"] = item.identified;
		d["name"] = String::utf8(item.name);
		d["width"] = item.width;
		d["height"] = item.height;
		d["anim_frame"] = item.animFrame;
		d["quality_name"] = String::utf8(item.qualityName);
		d["item_type"] = item.itemType;
		d["min_dam"] = item.minDam;
		d["max_dam"] = item.maxDam;
		d["ac"] = item.ac;
		d["durability"] = item.durability;
		d["max_dur"] = item.maxDur;
		d["req_str"] = item.reqStr;
		d["req_dex"] = item.reqDex;
		d["req_mag"] = item.reqMag;
		d["req_vit"] = item.reqVit;
		d["value"] = item.value;
		d["type_desc"] = String::utf8(item.itemTypeDesc);
		d["magic_desc"] = String::utf8(item.magicDesc);
		arr.push_back(d);
	}
	return arr;
}

Dictionary DiabloBridge::get_ground_item_sprite_data(int item_id) const {
	Dictionary d;
	auto data = devilution::GetGroundItemSpriteRgba(item_id);
	d["width"] = data.width;
	d["height"] = data.height;
	PackedByteArray pba;
	pba.resize(data.rgba.size());
	if (!data.rgba.empty()) {
		std::memcpy(pba.ptrw(), data.rgba.data(), data.rgba.size());
	}
	d["rgba"] = pba;
	return d;
}

bool DiabloBridge::is_item_label_highlight_enabled() const {
	return devilution::IsItemLabelHighlightEnabled();
}

Array DiabloBridge::get_active_corpses() const {
	Array arr;
	auto list = devilution::GetActiveCorpsesList();
	for (const auto &corpse : list) {
		Dictionary d;
		d["tile_x"] = corpse.tileX;
		d["tile_y"] = corpse.tileY;
		d["corpse_idx"] = corpse.corpseIdx;
		d["dir"] = corpse.dir;
		d["frame"] = corpse.frame;
		d["width"] = corpse.width;
		d["height"] = corpse.height;
		d["monster_name"] = String(corpse.monsterName);
		d["monster_type"] = corpse.monsterType;   // plan item 50: a unique's corpse lies as its base type
		arr.push_back(d);
	}
	return arr;
}

Dictionary DiabloBridge::get_corpse_sprite_data(int corpse_idx, int dir) const {
	Dictionary d;
	auto data = devilution::GetCorpseSpriteRgba(corpse_idx, dir);
	d["width"] = data.width;
	d["height"] = data.height;
	PackedByteArray pba;
	pba.resize(data.rgba.size());
	if (!data.rgba.empty()) {
		std::memcpy(pba.ptrw(), data.rgba.data(), data.rgba.size());
	}
	d["rgba"] = pba;
	return d;
}

Vector2i DiabloBridge::map_world_to_screen(const Vector2 &world_pos) const {
	devilution::Point p = devilution::MapIsometricToScreenCoords(world_pos.x, world_pos.y);
	return Vector2i(p.x, p.y);
}

Array DiabloBridge::get_active_missiles() const {
	Array arr;
	auto list = devilution::GetActiveMissilesList();
	for (const auto &m : list) {
		Dictionary d;
		d[keys_.id] = m.id;
		d[keys_.type] = m.type;
		d[keys_.dir] = m.dir;
		d[keys_.pos_x] = m.posX;
		d[keys_.pos_y] = m.posY;
		d[keys_.tile_x] = m.tileX;
		d[keys_.tile_y] = m.tileY;
		d[keys_.anim_frame] = m.animFrame;
		d[keys_.width] = m.width;
		d[keys_.height] = m.height;
		d[keys_.light_flag] = m.lightFlag;
		d[keys_.pre_flag] = m.preFlag;
		d[keys_.pact] = m.pact;
		if (m.reach > 0)
			d["reach"] = m.reach;
		d[keys_.cel] = String::utf8(m.cel);
		arr.push_back(d);
	}
	return arr;
}

Dictionary DiabloBridge::get_missile_sprite_data(int missile_id) const {
	Dictionary d;
	auto data = devilution::GetMissileSpriteRgba(missile_id);
	d["width"] = data.width;
	d["height"] = data.height;
	PackedByteArray pba;
	pba.resize(data.rgba.size());
	if (!data.rgba.empty()) {
		std::memcpy(pba.ptrw(), data.rgba.data(), data.rgba.size());
	}
	d["rgba"] = pba;
	return d;
}

// Native Godot Diablo IV Stash
bool DiabloBridge::is_stash_open() const {
	return devilution::IsBridgeStashOpen();
}

void DiabloBridge::close_stash() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::CloseStash);
}

Dictionary DiabloBridge::get_stash_info() const {
	Dictionary d;
	auto info = devilution::GetStashInfo();
	d["page"] = info.page;
	d["total_pages"] = info.totalPages;
	d["gold"] = info.gold;
	return d;
}

// R-5b: the gold split / withdraw dialogs.
Dictionary DiabloBridge::get_gold_dialog_info() const {
	Dictionary d;
	auto info = devilution::GetGoldDialogInfo();
	d["open"] = info.open;
	d["kind"] = info.kind;
	d["max"] = info.max;
	d["value"] = info.value;
	return d;
}

void DiabloBridge::gold_dialog_set_value(int value) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::GoldDialogSetValue, value);
}

void DiabloBridge::gold_dialog_confirm() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::GoldDialogConfirm);
}

void DiabloBridge::gold_dialog_cancel() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::GoldDialogCancel);
}

void DiabloBridge::gold_dialog_open_withdraw() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::GoldDialogOpenWithdraw);
}

Array DiabloBridge::get_stash_items() const {
	Array arr;
	auto items = devilution::GetStashItems();
	for (const auto &item : items) {
		arr.push_back(InvDataToDict(item));
	}
	return arr;
}

void DiabloBridge::stash_change_page(int delta) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::StashChangePage, delta);
}

void DiabloBridge::stash_set_page(int page) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::StashSetPage, page);
}

void DiabloBridge::click_stash_slot(int cell_idx, bool is_shift, bool is_ctrl) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ClickStashSlot, cell_idx, is_shift ? 1 : 0, is_ctrl ? 1 : 0);
}

void DiabloBridge::stash_withdraw_gold(int amount) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::StashWithdrawGold, amount);
}

// Native Godot Diablo IV SpellBook
bool DiabloBridge::is_spell_book_open() const {
	return devilution::IsSpellBookOpen();
}

void DiabloBridge::toggle_spell_book() {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::ToggleSpellBook);
}

int DiabloBridge::get_spell_book_page() const {
	return devilution::GetSpellBookPage();
}

void DiabloBridge::set_spell_book_page(int page) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SetSpellBookPage, page);
}

static Dictionary SpellEntryToDict(const devilution::D1SpellBookEntry &e) {
	Dictionary d;
	d["spell_id"] = e.spellId;
	d["spell_type"] = e.spellType;
	d["name"] = String::utf8(e.name.c_str());
	d["type_text"] = String::utf8(e.typeText.c_str());
	d["level"] = e.level;
	d["mana"] = e.mana;
	d["life_cost"] = e.life;
	d["detail"] = String::utf8(e.detail.c_str());
	d["note"] = String::utf8(e.note.c_str());
	d["is_equipped"] = e.isEquipped;
	d["can_cast"] = e.canCast;
	return d;
}

int DiabloBridge::get_spell_book_pages() const {
	return devilution::GetSpellBookPages();
}

Array DiabloBridge::get_spell_book_entries() const {
	Array arr;
	for (const auto &e : devilution::GetSpellBookEntries())
		arr.push_back(SpellEntryToDict(e));
	return arr;
}

Dictionary DiabloBridge::get_spell_info(int spell_id, int spell_type) const {
	return SpellEntryToDict(devilution::GetSpellInfo(spell_id, spell_type));
}

void DiabloBridge::select_spell_book_entry(int spell_id, int spell_type) {
	devilution::PushBridgeAction(devilution::D1BridgeActionType::SelectSpellBookEntry, spell_id, spell_type);
}

// -----------------------------------------------------------------------------
// Native Godot Menu Bridge Implementations
// -----------------------------------------------------------------------------
int DiabloBridge::get_menu_mode() const {
	return static_cast<int>(devilution::GetBridgeMenuMode());
}

bool DiabloBridge::is_hellfire() const {
	return devilution::IsHellfireMode();
}

bool DiabloBridge::is_class_allowed(int hero_class) const {
	return devilution::IsClassAllowed(hero_class);
}

Array DiabloBridge::get_allowed_classes() const {
	Array result;
	for (int c = 0; c < 7; ++c) {
		if (devilution::IsClassAllowed(c)) {
			result.push_back(c);
		}
	}
	return result;
}

String DiabloBridge::get_language_code() const {
	return String::utf8(devilution::GetBridgeLanguageCode().c_str());
}

void DiabloBridge::menu_select_single_player() {
	devilution::BridgeSelectSinglePlayer();
}

void DiabloBridge::menu_select_multiplayer() {
	devilution::BridgeSelectMultiplayer();
}

void DiabloBridge::menu_show_credits() {
	devilution::BridgeShowCredits();
}

void DiabloBridge::menu_exit_game() {
	devilution::BridgeExitGame();
}

Array DiabloBridge::get_hero_list() const {
	Array result;
	auto heroes = devilution::GetBridgeHeroList();
	static const char *const classNames[] = {
		"Warrior", "Rogue", "Sorcerer", "Monk", "Bard", "Barbarian", "Warlock"
	};
	for (const auto &h : heroes) {
		Dictionary d;
		d["save_num"] = static_cast<int>(h.saveNumber);
		d["name"] = String::utf8(h.name);
		d["level"] = static_cast<int>(h.level);
		d["class_id"] = h.heroClass;
		int c = std::max(0, std::min(static_cast<int>(std::size(classNames)) - 1, h.heroClass));
		d["class_name"] = String::utf8(classNames[c]);
		d["rank"] = static_cast<int>(h.heroRank);
		d["strength"] = static_cast<int>(h.strength);
		d["magic"] = static_cast<int>(h.magic);
		d["dexterity"] = static_cast<int>(h.dexterity);
		d["vitality"] = static_cast<int>(h.vitality);
		d["has_saved"] = h.hasSaved;
		d["saved_difficulty"] = h.savedDifficulty;
		d["open_difficulty"] = h.openDifficulty;
		d["autosave_of"] = h.autosaveOf;
		result.push_back(d);
	}
	return result;
}

Dictionary DiabloBridge::get_class_base_stats(int hero_class) const {
	Dictionary d;
	auto stats = devilution::GetBridgeClassStats(hero_class);
	d["strength"] = static_cast<int>(stats.strength);
	d["magic"] = static_cast<int>(stats.magic);
	d["dexterity"] = static_cast<int>(stats.dexterity);
	d["vitality"] = static_cast<int>(stats.vitality);
	return d;
}

String DiabloBridge::get_random_hero_name(int hero_class) const {
	return String::utf8(devilution::GetBridgeRandomName(hero_class).c_str());
}

bool DiabloBridge::create_hero(const String &name, int hero_class) {
	CharString cs = name.utf8();
	return devilution::BridgeCreateHero(cs.get_data(), hero_class);
}

bool DiabloBridge::delete_hero(int save_num) {
	return devilution::BridgeDeleteHero(static_cast<uint32_t>(save_num));
}

void DiabloBridge::launch_hero_game(int save_num, int difficulty, bool load_saved) {
	devilution::BridgeLaunchHero(static_cast<uint32_t>(save_num), difficulty, load_saved);
}

void DiabloBridge::cancel_hero_select() {
	devilution::BridgeCancelHeroSelect();
}

Array DiabloBridge::get_settings_categories() const {
	Array result;
	auto cats = devilution::GetBridgeSettingsCategories();
	for (const auto &c : cats) {
		Dictionary d;
		d["id"] = c.id;
		d["key"] = String::utf8(c.key.c_str());
		d["name"] = String::utf8(c.name.c_str());
		d["description"] = String::utf8(c.description.c_str());
		result.push_back(d);
	}
	return result;
}

Array DiabloBridge::get_settings_entries(int category_id) const {
	Array result;
	auto entries = devilution::GetBridgeSettingsEntries(category_id);
	for (const auto &e : entries) {
		Dictionary d;
		d["id"] = e.id;
		d["category_id"] = e.categoryId;
		d["key"] = String::utf8(e.key.c_str());
		d["name"] = String::utf8(e.name.c_str());
		d["description"] = String::utf8(e.description.c_str());
		d["type"] = e.type;
		d["value_str"] = String::utf8(e.valueStr.c_str());
		d["bool_val"] = e.boolValue;
		d["list_index"] = e.listIndex;
		Array opts;
		for (const auto &opt : e.listOptions) {
			opts.push_back(String::utf8(opt.c_str()));
		}
		d["list_options"] = opts;
		d["fixed_in_game"] = e.fixedInGame;
		result.push_back(d);
	}
	return result;
}

void DiabloBridge::set_setting_bool(int category_id, int entry_id, bool value) {
	devilution::SetBridgeSettingBool(category_id, entry_id, value);
}

void DiabloBridge::set_setting_list(int category_id, int entry_id, int list_index) {
	devilution::SetBridgeSettingList(category_id, entry_id, list_index);
}

void DiabloBridge::save_settings() {
	devilution::SaveBridgeSettings();
}

bool DiabloBridge::get_vsync_enabled() const {
	return devilution::GetVsyncEnabled();
}

int DiabloBridge::get_fps_limit() const {
	return devilution::GetFpsLimit();
}

bool DiabloBridge::get_show_fps() const {
	return devilution::GetShowFpsEnabled();
}

bool DiabloBridge::get_resurrected_torchlight() const {
	return devilution::GetResurrectedTorchlight();
}

int DiabloBridge::get_resurrected_fog_level() const {
	return devilution::GetResurrectedFogLevel();
}

int DiabloBridge::get_resurrected_color_profile() const {
	return devilution::GetResurrectedColorProfile();
}

int DiabloBridge::get_resurrected_hdr_level() const {
	return devilution::GetResurrectedHdrLevel();
}

int DiabloBridge::get_resurrected_upscaler_mode() const {
	return devilution::GetResurrectedUpscalerMode();
}

int DiabloBridge::get_resurrected_relief_mode() const {
	return devilution::GetResurrectedReliefMode();
}

bool DiabloBridge::get_d1de_torchlight() const {
	return get_resurrected_torchlight();
}

int DiabloBridge::get_d1de_fog_level() const {
	return get_resurrected_fog_level();
}

int DiabloBridge::get_d1de_color_profile() const {
	return get_resurrected_color_profile();
}

int DiabloBridge::get_d1de_hdr_level() const {
	return get_resurrected_hdr_level();
}

int DiabloBridge::get_d1de_upscaler_mode() const {
	return get_resurrected_upscaler_mode();
}

int DiabloBridge::get_d1de_relief_mode() const {
	return get_resurrected_relief_mode();
}

bool DiabloBridge::get_d1de_wet_floor() const {
	return get_resurrected_wet_floor();
}

bool DiabloBridge::get_d1de_effects() const {
	return devilution::GetResurrectedEffects();
}

bool DiabloBridge::get_resurrected_wet_floor() const {
	return devilution::GetResurrectedWetFloor();
}

