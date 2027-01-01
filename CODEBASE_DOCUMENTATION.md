# ⚔️ Diablo: Definitive Edition – Complete System and Code Architecture Documentation

> How the game is built: architecture, source files, data flows, the bridge between the DevilutionX core and Godot. For playing it, see `README.md`.

> **Words.** *Definitive Edition* is the look's name everywhere, code and docs included (owner, 2027-01-01; it was "Indie" in code until then, and older plans and log entries still say so). Comments in the code cite *Rule #N*: these are the rules in §10. They also cite "plan item N", `STATUS_UPDATE.md` and specs in `docs/superpowers/`: these belong to the author's private work log and are not in the public repository.

---

## 1. 🌟 Project Overview and Philosophy

**Diablo: Definitive Edition (D1DE)** is a next-generation **hybrid game engine** that combines:
1. **DevilutionX Core (C++17):** the 100% authentic, bug-fixed, deterministic game rules, artificial intelligence, item/inventory system, saves and network code of the 1996 Diablo 1 + Hellfire.
2. **Godot Engine 4.8 Forward+ Vulkan Renderer (C++ / GDScript):** modern 3D/2.5D rendering, PBR materials, dynamic lighting, particle systems, procedural shadows, a modern UI and a spatial audio system.

### Why this hybrid architecture?
Instead of rewriting Diablo 1's game logic of several hundred thousand lines and its random number generation (RNG) in Godot (which would inevitably change the original gameplay), **DevilutionX runs embedded directly (in-process)** in Godot's address space through a native **GDExtension** module. Godot queries the game state (tiles, monsters, items, character, HP/Mana) through direct memory access, while it sends input events directly into DevilutionX's internal event handler.

---

## 2. 🏛️ System Architecture & Data Flow

### 2.1 Evolution of the architecture
* **Initial phase (Legacy Dual-Engine IPC):** DevilutionX ran as a separate process and sent the rendered frame to Godot through `/dev/shm/d1_godot_frame` shared memory (POSIX Shared Memory). *(Retired: the Godot-side SHM reader was deleted on 2026-11-28, and a missing GDExtension now makes `bridge_receiver.gd` print an error and quit. `render_bridge.cpp` still opens and writes `/dev/shm/d1_godot_frame`, and `run_d1_godot3d.sh` still deletes it at launch, but nothing reads it.)*
* **Current phase (Native In-Process GDExtension):** the DevilutionX source code is compiled directly into the `libdiablo.so` GDExtension shared library. When Godot starts, the `DiabloBridge` Node is instantiated, it starts the DevilutionX background thread (`g_DiabloThread`), and the two engines communicate **with 0 ms IPC latency** through direct C++ memory buffers.

### 2.2 Thread model and synchronization
* **Godot main thread (Main/Render Thread):** runs the Godot scene tree, the GDScript code (`bridge_receiver.gd`, `native_25d_view.gd`, `scripts/ui/hud_root.gd`), the Vulkan renderer and the audio server (144Hz+).
* **DevilutionX thread (`g_DiabloThread`):** `StartDevilutionXThread()` calls `devilution::DiabloMain()` on an independent thread, which updates the game state at the authentic tick rate (20 TPS).
* **Synchronization & safety** (all in `DevilutionX/Source/engine/render_bridge.cpp`):
  * `g_BridgeStateMutex` (`std::recursive_mutex`, taken through `ScopedBridgeStateLock`): the main lock. Every bridge reader of live engine state holds it, and so do `GameLogic()`, `FreeGameMem()`, the `Missiles` mutators and the level-transition guard (below). It replaced the older per-area `g_InventoryMutex`, which no longer exists.
  * `g_BridgeJobMutex`: protects the job queue (`g_BridgeJobs`) that `PushBridgeAction()` fills from the Godot thread. The engine thread drains it with swap-then-execute: it swaps the queue out under the lock, then runs the jobs after releasing it (§10, "Save-freeze hardening").
  * `g_D1FrameMutex`: protects the internal frame buffer (`g_D1InternalFrame`).
  * `g_DirectInputMutex`: a thread-safe ring buffer for input messages arriving from Godot (`g_DirectInputQueue`).
  * `g_AudioEventMutex`: protects the audio event queue that `poll_audio_events()` drains.
  * Atomics: `g_D1LevelTransitioning` and `g_D1TransitionScopeDepth` (transition state), `g_NativeItemFallbacks` (native item-use watchdog), and `g_BridgeLastActionSeed` / `…Type` / `…Seq` (parity observability: the RNG state and type of the last drained job, and a release-ordered counter).
  * **No engine picture in play (2026-12-22, plan item 90):** `UpdateGameFrame()` (`engine/frame_update.cpp`) runs once per engine frame and only decides: where missiles are between two ticks, which item's label is under the mouse (Godot says so, `set_item_label_under_mouse()`), the info text, the life and mana values, the game menu's key repeat. The 1996 scene, HUD, panels, stores and menus have no drawing code any more. What the core still draws goes to Godot as single pictures (sprites, level pieces, the automap, spell and item icons) or, for videos, cutscenes and the start menus, as a frame.
  * `IsBridgeSafeToRead()`: a critical safety gate! It returns `false` unless the game is running (`gbRunGame`), there is no level transition (`g_D1LevelTransitioning`), the screen has faded in (`sgbFadedIn`), `MyPlayer` exists, and the player is neither loading (`PM_NEWLVL`) nor changing level (`_pLvlChanging`). This prevents garbage-memory reads and crashes.
  * `ScopedBridgeStateLock`: **the gate alone is not enough.** `IsBridgeSafeToRead()` only checks whether reading is allowed right now; it does not hold the reader, and it does not stop the engine thread from freeing the memory in the meantime. Every bridge function that reads live engine state must open `ScopedBridgeStateLock` **first**, and only then check the safety gate together with it. (2026-11-29: this lock was missing from `GetBeltItemsLive`, `GetAvailableSpells`, `GetQuestsInfo`, `IsQTextActive`, `GetQTextLines`, `GetQTextTitle` — the Godot main thread calls all of them every frame from `_process()` in `d1de_hud.gd`, while the engine thread writes the same state.)
  * `g_NextHitIsCrit`: `std::atomic<bool>` + `exchange(false)`. A plain `bool` read–clear pair could drop a critical hit or report the same one twice, because the engine thread writes it in between.
  * `ScopedLevelTransitionGuard`: the level-transition guard takes the same recursive mutex (`g_BridgeStateMutex`), so the guard and the readers exclude each other: teardown cannot free memory while the Godot thread is reading.

### 2.2a The host layer (`DevilutionX/Source/host/`, plan item 87, 2026-12-22)
The core has no SDL: no window, no audio device, no input device and no library of it. What it used SDL for is either
Godot's (sound, pads, window, cutscene sound) or a small module of its own:

| Module | What |
|---|---|
| `events.hpp`, `event_queue.*` | input messages; filled by `PushDevilutionXInput()` (Godot), read by the engine through `PollInputEvent()` (`controls/input.h`) |
| `keys.hpp` | key codes, modifiers, mouse buttons. The values equal SDL's, so saved bindings and `diablo.ini` stay valid |
| `image.*`, `png.*` | palette pictures the engine draws into, blits (pixel-identical to SDL's), the RGBA picture for Godot, PNG reading |
| `stream.*`, `paths.*` | files and memory as one stream type; data, save and config folders |
| `time.*`, `log.*`, `error.hpp` | milliseconds and sleep; log lines; the last error text |
| `pcm_ring.hpp` | cutscene sound on its way to Godot (`scripts/video_sound_player.gd`) |

`scripts/check_no_sdl.sh` (in `check_all.sh`) keeps SDL out; `scripts/build_host_tests.sh` builds the module tests.

### 2.3 System overview diagram

```
+-------------------------------------------------------------------------------+
|                             GODOT ENGINE 4.8                                  |
|                                                                               |
|  +-------------------------------------------------------------------------+  |
|  | Main Scene: res://scenes/main_3d.tscn                                   |  |
|  | Controller: res://scripts/bridge_receiver.gd                            |  |
|  +-------------------------------------------------------------------------+  |
|                                       |                                       |
|                                       v                                       |
|  +-------------------------------------------------------------------------+  |
|  | One game view: native_25d_view.gd (sprites sorted by depth, lit)        |  |
|  |   +-------------------------------+   +-------------------------------+  |  |
|  |   | LEGACY look                   |   | DEFINITIVE look (default)          |  |  |
|  |   | the engine's 1x sprites and   | G | the project's own art: 3D     |  |  |
|  |   | tile pieces, smoothed and lit |<->| Town and dungeons, atlas      |  |  |
|  |   | by Godot                      |   | characters; the rest as Legacy|  |  |
|  |   +-------------------------------+   +-------------------------------+  |  |
|  +-------------------------------------------------------------------------+  |
|                                       ^                                       |
|                                       |                                       |
|  +-------------------------------------------------------------------------+  |
|  | D1DE HUD (CanvasLayer, ui/hud_root.gd) & Native Audio Manager           |  |
|  | - Liquid Health & Mana Globes (GLSL Shaders)                            |  |
|  | - 8-Slot Belt Action Bar, XP Bar, Level Up Banner                       |  |
|  | - Native Character Sheet, Quest Log & 40-slot Inventory Frame           |  |
|  | - 3D Positional Audio & Crossfading Music (res://scripts/audio_manager) |  |
|  +-------------------------------------------------------------------------+  |
|                                       ^                                       |
|                                       | (GDExtension C++ Binding)             |
+---------------------------------------|---------------------------------------+
                                        v
+-------------------------------------------------------------------------------+
|                 NATIVE GDEXTENSION: godot_d1_extension                        |
|                                                                               |
|  Class: DiabloBridge (inherits Node)                                          |
|  Files: diablo_bridge.h / diablo_bridge.cpp / register_types.cpp              |
|  Outputs: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so           |
+-------------------------------------------------------------------------------+
                                        ^
                                        | Direct C++ Linking (DVL_OBJECTS)
                                        v
+-------------------------------------------------------------------------------+
|                    DEVILUTIONX CORE (C++17 ENGINE)                            |
|                                                                               |
|  Bridge Hook: DevilutionX/Source/engine/render_bridge.cpp & .hpp              |
|  Gameplay Logic: player.cpp, monsters.cpp, items.cpp, spells.cpp, dthread.cpp |
|  Assets: diabdat.mpq, hellfire.mpq, CLX/CEL sprites, PCX palettes            |
+-------------------------------------------------------------------------------+
```

---

## 3. 🎮 The Game View: Legacy and Definitive Looks

Since 2026-12-22 (plan item 90, stage 1) the game has one in-game view and two looks. **Legacy** is the 1996 pixels (the engine's own 1x sprites and tile pieces), drawn, smoothed and lit by Godot. **Definitive** (default) is the project's own art, drawn by code and 3D; what Definitive has not redrawn yet is drawn the Legacy way. The player switches with `G`, **Esc → Options → Visuals** or main menu → Settings → Definitive Edition → Visuals. The choice is `look` in `user://d1de_view.cfg` (0 Legacy, 1 Definitive; `art_style_pref.gd`, which moves a player's older choice once). In code: `enum ArtStyle { LEGACY, DEFINITIVE }` in `native_25d_view.gd`, set through `set_art_style()`.

The two display modes (the engine's own 1996 frame and the Definitive Edition view) **ended on 2026-12-22**: `DisplayMode`, `switch_display_mode()`, the `Display Mode` option, the `Ctrl+F12` key, the invisible `AI Tile Upscaler` option, the art styles HD 4x, HD 2x and Authentic 1996, and the 3D quad of the old frame with `d1_3d_material.gdshader` are gone. The project's own HUD shows in both looks; the engine's 1996 panel never shows. The engine copies its picture out only for a video and outside the game, where the main menu covers it (`apply_game_view()`).

The 3D sandbox (the old "Mode 2") was disabled on 2026-12-02 and removed on 2026-12-22 (item 90; see §3.3). The HD code (`hd_sprite_provider.gd`, `UpscalerModelConfig`), the HD tools and the HD gates are removed from the repository (2026-12-22); old HD folders may still be on a disk, but nothing reads them.

**Definitive after the original (item 92, first round, 2026-12-22).** The measure is the 1996 picture: `scripts/look_pairs.sh` shoots the same place in Legacy and Definitive and `tools/look_colors.py` compares hue, saturation and brightness of floor, wall, liquid and plants.
* **Light:** the key light from above and, at High and Medium, the figures' light from the side (`_share_light()`; only heroes and monsters throw shadows in it, the mist shows them); the hero carries a shadow-casting lantern; a dungeon wall reads the engine's light map in front of its face and a part of its own cell's.
* **Languages:** the game's language is the engine's ([Language] Code in `diablo.ini`). The project's own texts are written in English in the code and
  translated in `godot_d1_3d/texts/<code>.po`, one for each of the engine's 21 other languages (gettext; class names with `msgctxt "class"`).
  `scripts/ui/game_language.gd` loads the one the engine uses and follows it (`follow()`); controls translate themselves, drawn text goes through `tr()` or
  `GameLanguage.say()`. The names and descriptions on the settings pages are translated there as well, and the rows of the engine's game menu, which it hands over in
  English. A new text needs its line in every file: `test_game_language.gd` finds what is missing, `test_words_fit.gd` and `test_touch_menu.gd` tell whether the words fit,
  `test_letters.gd` whether the letters come from one font. The engine's own texts are in `DevilutionX/Translations/<code>.po`
  (then `msgfmt -o assets/<code>.gmo DevilutionX/Translations/<code>.po`).
  Japanese, Korean and Chinese are written with a font of the system, which `scripts/ui_font_fallbacks.gd` puts before the signs' fonts (`write_in()`, called by
  `GameLanguage`). The engine has no pictures of their letters and counts them one em wide; it writes nothing on the screen itself any more, the map's words neither.
* **A hero as a file:** `read_hero_file(save)`, `look_at_hero_file(bytes)` and `take_hero_file(over)` (`DevilutionX/Source/hero_file.cpp`; only in the choice of heroes), used by
  `scripts/platform/hero_files.gd` for *Export Hero* and *Import Hero* on the PC and the phone.
* **What an item's powers add** is blue: item dictionaries have `powers` (those lines of `stats` that a prefix, a suffix or a unique item adds), rows of
  `get_current_menu_items()` have `power`. `get_settings_categories()` rows have `key`, the name in `diablo.ini`, the same in every language.
* **Item Labels:** Esc → Options, the engine's "Show Item Labels" (`scripts/ui/engine_setting.gd` finds an engine option by its name). A phone switches it on once (`touch_hud.gd` `show_labels_once()`, `touch_labels_given` in `user://d1de_view.cfg`).
* **Floor Mist:** Esc → Options and main menu → Settings → Definitive Edition; `floor_mist` beside `look` in `user://d1de_view.cfg`, on by default, applied to the level on screen (`remake_dungeon_layer.gd`).
* **Rows of the picture's settings:** `scripts/ui/visual_rows.gd` says which are there in which look and in what order; Esc → Options, the main menu's Settings and the phone's options all ask it. Relief, wet floor and soft torchlight belong to the Definitive Effects (`picture_settings()` in `bridge_receiver.gd`).
* **The map** (plan item 147): the engine knows the level and draws nothing. `get_map_level()` and `get_map_state()` give what the hero has seen and where he is; `scripts/ui/map/map_shape.gd` makes floor, water, walls, doors, grates and
  columns of it (engine-free), `map_drawing.gd` draws them once per change and only moves them while he walks. `game_map.gd` (CanvasLayer 9, over the world, under the HUD) shows the PC's small one or the big one; `touch_minimap.gd` is the
  phone's small one. The key's circle nothing, small, big is `DoAutoMap()` in `control.cpp`; the small one is kept in `diablo.ini` ("Small Map"), on a phone the key only opens and closes the big one.
* **Map Transparency** (`scripts/ui/map/map_look.gd`): 0 to 100%, `map_transparency` in `user://d1de_view.cfg`; Esc → Options, the main menu's Settings and the phone's options.
* **Upscaler of the 3D picture** (PC, Definitive Edition): `scripts/platform/upscaler_3d.gd`, `upscaler_3d` and `quality_3d` in `user://d1de_view.cfg`; Native, FSR 2 (100% "Native AA", 67, 59, 50%; shown in the order of `QUALITY_ORDER`, stored by number) or 150%. `RenderQuality.fit()` puts it on the two layers' viewports; a measurement's own size (`hold()`) comes first. A phone follows `quality_level.gd` instead.
* **Walls** (`cathedral_kit.gd`): Cathedral blind arches over two cells (`arcade_half()` in the builder pairs the cells), Hell's flesh in a frame of bone, faceted rock in the Caves whose shape comes from the world position, so it runs on over the cells. `RemakeMeshKit.flat_uv` marks dressed stone for `remake_crypt_stone.gdshader`; set it back after use.
* **A flail in the hand** (`figures/flail.gd`, item 152) is a shaft on the grip bone and a `FlailHead` (chain and ball) that `RemakeCharacter._swing()` moves once a frame like a pendulum. The Warlock's stance `flail` is asked for in `RemakeCharacter.library()`.
* **The Crypt** (item 151) follows the original's tiles of two cells: a pier stands where two of them meet (even cells). In `cathedral_level_builder.gd`, `crypt_seam()` says which half of it a wall brings, `crypt_end()` where a wall is only a pillar, `crypt_open()` and
  `crypt_pillars()` which tile is a bay of a colonnade. The carvings are worked out in `remake_crypt_stone.gdshader` (`carving()`, chosen by `Kit._carve()`), the ring floor in `remake_ring_floor.gdshader`; the map of flowers, glow, rubble and melted places comes from the piece
  lists in `cathedral_blood.gd`. Masks (`masks` in the builder's result), statues and door heads are baked objects of `tools/figures/objects_statues.py`.
* **Rock mass:** solid cells show rock instead of black near the walls (all themes but Hell; `MASS_REACH` 0 switches it off).
* **Stairs** (`dungeon/stairs_kit.gd`): every way up and down of the seven themes, the town warps included, on the original's side and in its shape. **Caves and Hive** stand in one sloping rock terrain whose height comes from the world position; timber (Caves) and tube coils (Hive) stand on it.
  Hell's gate on level 15 (`HELL_GATE`) is found by its megatiles, shut (98..106) or open (107..115), because it has no trigger while it is shut.
  What stands on a level's floor without being an object of the engine (the sarcophagi and the king's tomb in the Skeleton King's lair) is named in `cathedral_tiles.gd` (`"stands"`), collected by the builder (`furniture`) and placed with the set pieces.
* **Level palettes** (`dungeon/level_palette.gd`): the engine draws one theme in up to four palettes (Hive 1-4, Hell, Cathedral 2-4). At level load `_remake_level_look()` averages the engine's commonest pieces per kind (floor, wall, mass, bone, pool) and hands the kit how far the level is from the one the theme was painted after; one material per palette, nothing measured per frame. `CAPTURE_MODE=palettes` prints the measured colours of the levels in `CAPTURE_LEVELS`.
* **Town** is laid out by the engine's piece numbers (`town/town_layout.gd`: `_buildings()`, `TREE_PIECES`, `BOULDERS`, `RIVER_PIECES`, `WALL_PIECES`, `GRAVE_PIECES`; `_river_and_rocks()` for the river, its plank bridges and the rocks). `cottage_generator.gd` holds the nine buildings with their cells (`SPOTS`), `church_generator.gd` the Cathedral and the headstones, `entrance_generator.gd` the other five ways down, open and closed. If the nine buildings are not on their cells (a changed Town), the reader's older guess and `house_generator.gd` are used. `make_river_map()` draws the stream at the original's width along the middle of its cells. `town/ground_cover.gd` adds turf, leaves and pebbles.
* **Pictures of the Town's places:** `DOORS_DEFINITIVE=1` with `LOOK_PLACES="door_cathedral,...,door_tavern,..."` (`capture_look_pairs.gd`, `DOORS`); `DOORS_OPEN=1` opens the Hellfire ways down.
* **Globes:** `shaders/ui/ui_orb.gdshader` draws glass, liquid and ring; numbers and layout are unchanged.

### 3.1 The old Legacy mode (retired 2026-12-22)
The former Legacy display mode showed DevilutionX's own 2560x1440 frame on a `QuadMesh` with a relief shader. It is gone; "Legacy" now names the look above. The visual settings of that shader (relief, wet floor, CAS, color profiles) live in Esc → Options, and there are no effect hotkeys.

### 3.2 The game view: native Godot 2.5D engine (144 Hz smooth engine)
* **Implementation:** `scenes/views/native_25d_view.tscn` and `scripts/native_25d_view.gd`.
* **How it works:** Godot does not display one continuous video image; instead it **builds the world piece by piece from Godot Node2D elements**:
  * **Dungeon DPieces (level pieces):** based on `diablo_bridge.get_dungeon_grid()`, it extracts the elements of the 56x56 / 112x112 level grid directly and places them, cached (`get_dungeon_piece_texture()`), on an isometric diamond grid ($X_{screen} = (X - Y) \cdot 32$, $Y_{screen} = (X + Y) \cdot 16$).
  * **Arches and columns (Special CELs):** automatic masking and overlaying of column tops, door frames and arches (`get_dungeon_special_grid()`) in Cathedral, Catacombs and Crypt. `_watch_specials()` brings only the changed cells up to date.
  * **Front-wall transparency (Wall Transparency):** walls/arches now take per-pixel alpha from their own texture ("blend_mix") — the flat 0.65 ghost-tile hack was removed; the native-mode textures do not bake in the authentic TRN transparency, so transparency is purely texture-driven alpha.
  * **Organic lighting (Smooth Per-Tile Lighting):** the 112x112 `dLight` grid is smoothed by averaging neighbouring tiles and Hermite smoothstep interpolation, eliminating blocky lighting boundaries.
  * **Entities and Y-sorting:**
    * **Player and monsters:** the CLX sprites are rasterized onto the screen (`get_player_sprite_data`, `get_monster_sprite_data`), depth-sorted correctly with Godot Y-sorting.
    * **Towners (NPCs):** animated display and interactions of Griswold, Pepin, Cain, Wirt, etc.
    * **Items and loot (Ground Items):** items on the ground with gold/blue/white labels and icons by rarity.
    * **Corpses & missiles:** real-time positioning of fire arrows, lightning bolts and skeleton remains.
  * **144Hz smoothed camera follow:** follows the player with lerp interpolation, without jitter.
  * **Modal windows:** NPC store/dialog overlay.

### 3.3 3D sandbox (removed)
> Disabled on 2026-12-02 and removed on 2026-12-22 with plan item 90, together with its scene, its entity controllers, its shaders and its test suites. The game view is the native 2.5D view (§3.2).

---

### 3.4 Definitive figures: heroes, townsfolk, monsters (`godot_d1_3d/scripts/remake/`, 2026-12-23)

The engine decides everything (Rule #8); these files only draw and time it.

**Baking** (`tools/figures/`, Python): `sculpt.py` (distance-field bodies to mesh, weights, painted colours), `pose.py` (key poses, foot
planting, distance per walk round), `heroes.py`, `hero_poses.py`, `town.py`, `monsters_<band>.py` (the figures), `mob.py`, `kit.py`
(shared parts), `colours.py` (each variant's and unique's colours, measured by `measure_colours.py`), `compare.py` (sheets beside the
original, local only). `./scripts/bake_figures.sh [name|glob|module]` bakes and `scripts/tools/pack_figures.gd` packs
`assets/figures/<id>.res` (about 80 s for all 88). Then `scripts/tools/measure_reach.gd` writes how far
each figure reaches (`figure_reach.gd`, for the shadows on the still picture). `./scripts/show_figures.sh` renders any pose on the processor.
Micro-detail: `tools/figures/detail_maps.py` synthesizes a 16-tile atlas (`assets/figures/detail_atlas.png`, the project's
own); the figure shader samples it triplanar behind `use_detail` (warlock only so far).

| File | Responsibility |
|---|---|
| `figures/figure_data.gd`, `figure_store.gd`, `figure_body.gd` | One figure's resource; background loading and shared materials (colour keys, stone); the skinned body in the scene |
| `figures/hero_items.gd` | The worn weapon, shield and helm from the item models |
| `character/remake_engine_tables.gd` | Numbers copied from DevilutionX (animation frames, action frames); do not retune by eye |
| `character/remake_animator.gd` | Engine state to pose; the action key lands on the engine's action frame; specials follow the engine both ways; walks step by distance |
| `character/remake_character.gd`, `remake_gear.gd` | The hero node; what is worn and held (`RemakeGearState`) |
| `town/townsfolk.gd` | Tristram's people and cows |
| `monster/monster_families.gd` | Engine monster type to family; engine frames, strike frames, names (checked against `monstdat.cpp` by a test) |
| `monster/monster_figure.gd` | One monster: engine modes, specials, fades, stone, smoke, corpse and blood pool |
| `figures/figure_poses.gd` | Poses worked out once and shared by all monsters of a kind that stand in the same moment (plan item 99) |
| `monster/monster_host.gd` | Spawns, moves and frees the monsters of a level; the engine's sprite shows until a figure is loaded |
| `character/remake_character_atlas.gd` | Shared SubViewport that renders characters where there is no live Definitive 3D world |
| `character/remake_atlas_crowd.gd` | Dev-only `REMAKE_CROWD=<n>` stand-ins for the performance run |
| `character/remake_light_map_sync.gd` | Keeps a 3D host's hero on the level's published light map |

**Host decision** (`native_25d_view.gd`, `_remake_hero_host()`, one place): a live Remake 3D layer that `has_method("set_hero_node")`
(today the Town layer) gets the hero through `_remake_set_host_hero(host, cls)`; otherwise the atlas draws it as the player sprite on
every other level (`char_lit_remake_material`, ground disc). The Cathedral layer joins by being returned from the same function.
Dev env vars (never keys, Rule #7): `REMAKE_HERO_CLASS`, `REMAKE_HERO_ANY_CLASS`, `REMAKE_HERO_TRACE`, `REMAKE_CROWD`.
Tests: `test_definitive_figures`, `test_remake_engine_tables`, `_animator`, `_character`, `_character_atlas`, `_townsfolk`, `_monster_families`,
`_monster_figures`, `_monster_host`.

### 3.5 Definitive level objects (`godot_d1_3d/scripts/remake/objects/`, `dungeon/cathedral_objects.gd`, 2026-12-23)

The engine decides type, place and state; these files only draw.

- **Baking** (`tools/figures/`): `thing.py` (one object: parts, states, flames, size), `objects_stone.py`, `objects_wood.py`,
  `objects_bodies.py`, `objects_light.py`, `objects_quest.py`, `compare_objects.py` (sheets beside the original, local only; one run at a
  time, they share a job list). `./scripts/bake_figures.sh <name|module>` bakes and packs `assets/objects/<name>.res`.
- **Blender** (optional, 2026-12-31): a piece of an object or a figure may be a Blender model, `tools/blender/models/<name>.py` (a script, the
  usual way) or `.blend`. `Thing.blend('<name>')` and `Fig.blend('<name>')` (`tools/figures/blend.py`) run Blender without a window, and
  `tools/blender/kit.py` writes the meshes out: the model looks to -y, 1 unit is 1 cell, the material's name or its property `kind` is
  the surface pattern, vertex groups called like the bones carry a figure's weights, and a mesh with a UV layer keeps its UVs (meshes without one bake
  exactly as before). Image textures and Blender's own animations are not taken along yet: the shaders know painted points and a grain, and movement comes
  from the pose tables; `remake_figure.gdshader` has the `detail_tex` hook and the `aaa_hero` path (finer grain, stronger metal, a rim in the floor's own
  light) for them. The Warlock bakes at an AAA budget of 36,000 triangles (the other classes stay at 12,000); `show_figures.sh` jobs take `"aaa": true`
  to render that path. `./scripts/show_blend.sh <name>` shows a model in the game's look without
  touching `assets/`; `tools/test_blender.py` checks axes, faces, materials and weights. To get one into a level it needs what every object needs: a `Thing` in
  `objects_*.py`, `bake_figures.sh`, `cathedral_objects.gd`. Blender itself: 5.2 LTS from blender.org, on the PATH or in `BLENDER_BIN`. Baked models are
  committed, so only who changes a Blender model needs it.
- **Runtime:** `object_data.gd` (one object's resource), `object_store.gd` (loading, materials, `add_fire()`), `cathedral_objects.gd`
  (`BY_TYPE`: engine type and frame to model, state and turn), `cathedral_props.gd` (the same models by name, for dressing and stills).
- **Place in the cell:** `place_of()`: `PLACE` holds the original's offset in its pixels per kind and turn, `BACK` the depth of shelves and
  shrines, which are moved until they touch the wall behind them.
- **Shaders:** `remake_object.gdshader`, `remake_fire.gdshader` (`render_priority = 4`, after the floor mist).
- **Rule:** what the engine places is never placed a second time by `cathedral_set_pieces.gd` (the Butcher's twelve bodies: `BUTCHER_BODIES`).

**Liquids (item 95):** `dungeon/shore_kit.gd` builds a pool cell from two surfaces, the liquid and the bank (floor that ends in a ragged edge).
The edge comes from noise at the place in the world, so neighbouring cells meet. `pool_at()` (level builder) says what a cell shows of a pool:
where a stream turns over a corner, the two ground cells beside it carry a part of it, and beside rock the bank takes the rock foot's height. `cathedral_kit.gd` `liquid_material()` / `bank_material()`
choose colours per theme; `clear_water()` cleans the Poisoned Water. Test: `test_definitive_liquids`.

**What a dungeon material may skip (item 97):** a material that covers the screen works out its pattern only where a picture shows it. In the
sprites' depth view (`remake_depth_view(CAMERA_VISIBLE_LAYERS)`, `remake_view.gdshaderinc`) it writes black, after any `discard`, because only
distances are read there; at or below `REMAKE_LIGHT_DARK` (`remake_lightmap.gdshaderinc`) it writes the pattern's mean colour. A normal map is
paid twice, SSAO's normal pass runs the whole fragment code. Never compare the light with a number of its own. Test: `test_remake_view_cost`.

- **At a wall** (items 111 and 112): a cell's `wall_thing` names the model that stands in its niche or before it. The Cathedral has it in
  `cathedral_tiles.gd` (with `apse` for the deep niche), the Catacombs in `piece_structure.gd` `THINGS`, the table of pieces that are solid
  because of what stands on them. `remake_dungeon_layer.gd` `_place_wall_things()` puts it there (`WALL_THING_AT`), and it fades with its wall.
  Pictures: `CAPTURE_MODE=niches CAPTURE_LEVELS=1,5 ./scripts/capture_remake_cathedral.sh`.
- **What a piece carries on its wall or floor** (item 114): `piece_dressing.gd` `dress()` adds it to the cells by piece number: `RUBBLE` (1 to 10, built
  into the floor's mesh by `cathedral_kit.gd` `build_rubble()`), `WALLS` (a `wall_thing`, or the wall variant `collapsed`). Blood and damp are not in
  that table: `cathedral_blood.gd` `lay()` writes them into one map (red, green: blood; blue: damp) that the floor's shader reads. Test: `test_remake_piece_dressing`.
- **The Cathedral's doors** (item 115): `build_door_frame()` / `build_door_leaf()` make the round-headed ones for this theme only; the cell beside a door gets
  the wall variant `door_bay` (`cathedral_level_builder.gd` `arcade_half()`), the blind twin of its arch.
- **The Caves' doors** (item 118) are gates in a fence: `caves_terrain.gd` `build_gate_post()` / `build_gate_leaf()`. The engine's left one
  (type 74) runs along x, the right one (75) along z, the other way round than in the Catacombs (`remake_door_cells()`).
- **Open doors** (item 118): `cell_structure(..., doors)` works out the level as if every door were shut, whatever piece lies there, and marks
  the doors last. So a level looks the same whether it was built with its doors open or shut.
- **A map that changes** (item 118; a lever, a book, Arkaine's three stones): `_watch_map()` looks at the engine's map twice a second, for both looks; `remake_map_changed()` tells it from a door that opens, and
  `remake_dungeon_layer.gd` `rebuild()` builds the level anew beside the one on screen, with the same colours and seed, then takes its place.
  Below 70% equal pieces it is another dungeon and gets a layer of its own (`remake_same_dungeon()`). An object that stands in rock waits
  until its room opens (`_buried`).
- **Solid walls, and who stands behind them** (item 118): in the Definitive look no wall turns see-through; Legacy keeps the rule of 1996. `silhouette.gd`
  has the shapes that show through a wall: the hero, his demons and a Golem blue, enemies red, townsfolk gold. A monster gets its shape
  (`monster_figure.gd` `set_shape()`) only where a wall may stand before it (`may_hide()`) and the engine says that the hero sees it. Only
  a wall counts, not another figure in front, his own weapon or a tree: the shader looks up the cell of what covers it (`walls_map`, `cover_of()`; in Town
  houses and walls with their eaves, `RemakeTownLayout.hiding_cells()`, `town_is()`, item 142). A fence of the Caves hides nobody. Things show too (item 154), only where light falls: `THING`, grey, an object the
  engine calls selectable (`remake_dungeon_layer.gd` `_shape_thing()`), `LOOT`, dull gold, what lies on the floor (`item_host.gd` `update()`).
- **The Catacombs' arches, columns and falls** (item 118): `piece_structure.gd` `ARCADES` (three pieces make one arch from column to column),
  `cathedral_kit.gd` `build_arcade()`, `build_bones()`, `build_inlay()`, `_fallen_face()` (neighbouring fallen cells are one hole). A quest
  room the engine changes has two `.dun` files: `cathedral_set_pieces.gd` `two_states()`. Test: `test_remake_catacombs_rooms`.

Tests: `test_definitive_objects`, `test_remake_cathedral_props`, `test_remake_cathedral_set_pieces`, `test_remake_dungeon_layer`.

**How far the hero sees** (item 118): `engine/sight.hpp`. `_pLightRad` is what his items give (10 without any); the view's zoom adds to it for the
one who plays here (`SetZoomSight()`), never writes over it. Everything that lights the hero asks `SightOf()`. Tests: `test_sight.cpp`, `test_light_radius_engine`.

### 3.6 The Warlock (`DevilutionX/Source/pact/`, plan item 105, 2026-12-26)

The class is the engine's (Rule #8); Godot only shows what it says.

| File | What |
|---|---|
| `classtraits.{hpp,cpp}` (in `Source/`) | what a class is in numbers, for all seven, instead of `if`s |
| `pact/pact_rules` | every number of his, plain arithmetic without the engine (host tests). **Tuning happens here only**, and every change goes into `WARLOCK.md`, the players' page |
| `pact/pact_life` | the life his demons lock, paying, stealing |
| `pact/pact_spells` | *Bind* and his six spells; `PactLook`: which of them a missile belongs to, for the picture |
| `pact/pact_demons` | his own demon (monster place 0, the Golem's), binding (`MFLAG_BOUND`), who can be bound, the pack for a level without a demon; `FindPrey()` and `Ways` (steps over free cells within his screen): how they hunt, roam and come home |
| `pact/pact_books` | his five books, items 168 to 172 |
| `pact/pact_weapons` | what he may hold and what counts towards its needs; whether he fights with a flail (`HoldsFlail()`), whether *Demonic Fury* is on him (`FuryOnHim()`), how fast he strikes (`SkippedBySwing()`) |
| `pact/pact_save` | the file `pact` in his save: his spells' levels, his demon, the bound ones, those that wait on other levels (`LeftDemon`, plan item 163) |
| `pact/recolour` | Legacy, worked out in memory (Rule #12): dark red for his demon and serpents, lighter shades for the Sorcerer's sprite on him, red for the cloud of his spells |

- **Bridge:** `get_pact_state()` (own demon, bound, bindable, what is locked, fury; `demon_name`, `demon_alive`, `demon_to_hit`, `demon_dmg_min`, `demon_dmg_max`, `demon_armor` and `bound_ones` for the character sheet), `get_player_held_life()`, `pact` in `get_active_missiles()`, `life_cost` in the spell lists.
- **Godot:** `scripts/remake/pact_marks.gd` (rings, the glow of Demonic Fury), `fx/missile_fx.gd` + `fx/fx_parts.gd` (his effects), figures `tools/figures/heroes.py` `warlock()` and the monster kinds 138 to 140, icons `tools/hud_icon_art/spells.py` 16, 17 and 52 to 56.
- **Tests:** `test_warlock_*_engine.gd` on `warlock_play.gd` / `warlock_binding.gd` (engine without a picture), `test_warlock_fx.gd`, `test_pact_marks.gd`; `test_class_rules_engine.gd` holds the six older classes to their old values.

### 3.7 Diablo's end (`DevilutionX/Source/diablo_end.cpp`, plan item 153, 2026-12-30)

Single player only; in multiplayer everything is as in 1996.

* **Course.** `DiabloDeath()` (`monster.cpp`) kills the monsters of the level (not a Warlock's demons), holds the hero still and calls `DiabloHasFallen()`: the hero's rank (`pDiabloKillLevel`) goes into his file at once. When the death animation is over, `EndDiabloScene()`
  drops `EndLootFor()` and says where the portal stands (`Quests[Q_DIABLO]._qvar1`, `_qvar2`, so a saved game knows it). `CheckRedPortal()` in every quest tick puts the portal there and, when the hero stands in it, saves the victory and begins the films (`PrepDoEnding()`).
  A game loaded in the portal does not end again at once. A hero who died with Diablo gets the end of 1996.
* **Numbers** (`diablo_end_rules`, host tests): item level, number of rolls, range of the unique items, elixirs and gold by difficulty; `OpenDifficulty()`: which difficulty a hero may choose. Every thing is made by the engine's own item dice from a seed, so his file
  and a new game build it again (`RecreateItem()`).
* **Places.** Things and portal lie where the hero can walk to in a few steps without crossing the stairs; the things a cell apart, so that their names can be read. The body stays (`dead.cpp`), in both looks, over saves too.
* **Choice of heroes.** `get_hero_list()` has `saved_difficulty` (read in the saved game itself, `SavedDifficulty()`; -1: none) and `open_difficulty`. Both menus take their rules from `scripts/ui/hero_rounds.gd`: closed difficulties wear a padlock, a new round asks first.
* **The way to him.** `get_map_level()` has `marks`: levers, the closed gate of level 15, Lazarus's staff, the red portal (`scripts/ui/map/map_marks.gd`). `SayWhatLeverDid()` (`objects.cpp`) tells what a lever opened.
* **Tests:** `test_diablo_end_engine.gd` (the whole way, on fixed level dice), `test_class_rules_engine.gd` (`end_loot/`, all classes, difficulties and both games), `test_map_drawing.gd`, `test_remake_menu.gd`, `test_touch_menu.gd`. Dev command 26 fixes a level's dice, 37 pulls a lever from afar.

### 3.8 Checkpoints (`DevilutionX/Source/checkpoints.cpp`, plan item 155, 2026-12-30)

One stone circle on every level but Diablo's and the quest maps, one in Town (cell 60, 44), in single player and both looks. Spec: `docs/superpowers/specs/2026-12-30-checkpoints-design.md`.

* **Where it stands.** `checkpoint_place.{hpp,cpp}` knows nothing of the engine (host tests feed it maps): a walk from the way up over what is not solid, then free cells with room around them, then those far from all stairs, one of them by the level's dice.
  New levels keep things and monsters away from it (`IsKeptForCheckpoint()`); a level from before 0.6.0 gets its place with what stands there. Dev command 40 makes thousands of levels and counts what is wrong with their places.
* **State.** A bit for each level and difficulty, and the places, in the part `checkpoints` of the hero's file (`SaveCheckpoints()`), also while the system is off. No level's own save has anything of it, so older games open the file and lose nothing but this.
* **Course.** `ProcessCheckpoint()` in every tick wakes the one the hero stands on (3x3 cells). The list opens only for one who was sent there (`WalkToCheckpoint()`: a click, a tap, the phone's button), not for one who passes. `TravelToCheckpoint()` pays
  (`CheckpointFeeOf()`: free, mana, a charge, a scroll, or missing) and goes with `WM_DIABCHECKPOINT` / `ENTRY_CHECKPOINT`.
* **Bridge.** `get_checkpoint()` (level, cell, active, open), `get_checkpoint_list()` (ways, price, amount, left), `travel_to_checkpoint(level)`, `close_checkpoint_list()`, `get_checkpoint_picture()` (Legacy: Lazarus's rings from the player's MPQ, red turned
  into blue, made at run time, Rule #12); map marks 5 and 6.
* **Definitive look.** `scripts/remake/objects/checkpoint_stone.gd`: a mason's disc with a star (Town, Cathedral, Catacombs), a slab among standing stones (Caves, Nest), iron horns (Hell, Crypt), made by `tools/figures/objects_checkpoint.py`. They are raised:
  `remake_projection.gd` has a `mound`, so that who stands on one stands higher. The runes light up with `remake_checkpoint.gdshader`.
* **The list.** `scripts/ui/checkpoint_words.gd` (one line for each level) for both windows: `panels/checkpoint_panel.gd` on the PC, `touch/touch_checkpoints.gd` on the phone. At the left edge, scrolling, never wider than a quarter of the picture (owner).
* **Tests:** `test_checkpoints_engine.gd` (the whole way with every price, saves, switches), `test_checkpoints_ui.gd`, host test `test_checkpoint_place.cpp`. Dev command 41 opens or closes all, 42 gives a scroll or a staff of Town Portal.

### 3.9 Autosave (`DevilutionX/Source/autosave.cpp`, plan item 160, 2026-12-30)

A second save beside the hero's own, a hero of its own in the list: `Biti_autosave` for `Biti`. Single player only. Settings `Gameplay`: *Autosave* (off at first), *Autosave Interval* (0, 1, 3, 5, 10, 30 minutes; 5 at first).

* **When.** At each new level of the hero, on arriving at another level of the dungeon, and at the interval, which counts played time only (`AutosaveClock` in `autosave_rules.{hpp,cpp}`, host tests). It waits while the hero is dead, a thing hangs on the mouse,
  a menu is open, a film runs or a level loads (`CanSaveNow()`). `ProcessAutosave()` runs after each step on the engine's thread, outside the bridge's lock.
* **What it never does.** It never writes the save that is being played, nor the stash all heroes share: what was moved into the stash or out of it since the last save lies in the autosave (`SaveStashChanges()`) and goes into the shared stash with that hero's first own save.
* **How.** The hero's save is copied to `single_N.hsv.new`, the game is written into it, it is read back, and only then it takes the place of the old autosave: a cut leaves the old one whole.
* **Whose it is.** The part `autosave` of the file names the save it was made from. The first save the player makes from it, a new hero under that number or the owner's end takes the part out: from then on it is a hero like any other, and the next autosave gets a new name (`_autosave2`).
  `get_hero_list()` has `autosave_of`; both menus show an autosave right after its hero (`hero_saves.gd`).
* **Tests:** `test_autosave_engine.gd`, `test_autosave_rules.cpp`.

### 3.10 FPS limit and the place of a thing in the bag (plan items 159 and 162, 2026-12-30)

* **FPS limit.** Setting `Graphics` / *FPS Limit*, another list on the phone than on the PC (`FpsLimits` in `options.cpp`). `scripts/platform/frame_clock.gd` applies it: on the PC as `Engine.max_fps`, on the phone in whole refreshes of the screen (45 on 120 Hz is 40). Test: `test_render_quality.gd`.
* **A held thing.** The engine puts a held thing around the cell it is told, and for an even width or height it matters where in that cell the mouse is. `scripts/ui/held_thing.gd` works out the thing's own corner from the point of the click and names the cell the engine
  needs for it, in the bag and in the stash; a click between two cells counts as well (`components/ui_slot.gd`). Test: `test_held_thing_engine.gd` (180 clicks with five sizes in each).

## 4. 📁 Detailed Directory and File Map

```
GDiablo/
│
├── DevilutionX/                    # The original C++ DevilutionX source tree (vendored, no own .git)
│   ├── Source/
│   │   ├── engine/
│   │   │   ├── render_bridge.hpp   # C++ bridge header: structs, D1BridgeActionType, ScopedBridgeStateLock, API
│   │   │   ├── frame_update.cpp    # What one frame of the game decides; draws nothing
│   │   │   └── render_bridge.cpp   # C++ bridge implementation: locked readers, job queue, rasterizers, frame export
│   │   ├── host/                   # What the core needs from its host instead of SDL (§2.2a)
│   │   ├── pact/                   # The Warlock (§3.6): his rules, demons, spells, books, weapons, part of the save
│   │   ├── DiabloUI/
│   │   │   └── text_input.cpp      # Fixed text input (Shift, Delete, clipboard, name entry)
│   │   ├── diablo.cpp              # Main entry point, DiabloMain(), tick loop, keymapper actions
│   │   ├── options.cpp             # Options, incl. the "Resurrected" category and the mode-switch binding
│   │   ├── player.cpp              # Player state, movement, level-up, LoadPlrGFX
│   │   ├── monsters.cpp            # Monster AI, animations, hit points
│   │   └── items.cpp               # Item generation, drops, inventory
│   ├── tools/                      # Upstream DevilutionX helper scripts (untracked in this repo)
│   └── build/                      # CMake/Ninja build output (libdevilutionx object files; gitignored)
│
├── godot-cpp/                      # Godot C++ bindings (gitignored; static libs built by build_gdextension.sh)
├── godot_d1_extension/             # The Godot 4.8 GDExtension C++ module
│   ├── CMakeLists.txt              # Links the DevilutionX .o files with godot-cpp; -DTEMPLATE=template_debug|template_release
│   └── src/
│       ├── diablo_bridge.h         # DiabloBridge Godot class declaration
│       ├── diablo_bridge.cpp       # DiabloBridge methods and ClassDB bindings (_bind_methods, ~225 methods)
│       ├── register_types.h        # GDExtension module registration header
│       └── register_types.cpp      # GDExtension entry point (diablo_library_init)
│
├── godot_d1_3d/                    # The Godot 4.8 project root
│   ├── project.godot               # Project settings (2560x1440 borderless, Forward+, MSAA 3D 2x; the layers' own viewports: upscaler_3d.gd)
│   ├── assets -> ../assets         # Symlink: res://assets/ is the repo-root assets/ folder
│   ├── bin/
│   │   ├── diablo.gdextension      # GDExtension manifest (linux.debug → template_debug, linux.release → template_release)
│   │   ├── libdiablo.linux.template_debug.x86_64.so    # Dev build (~38 MB; gitignored)
│   │   └── libdiablo.linux.template_release.x86_64.so  # Export build (~38 MB; gitignored)
│   ├── scenes/
│   │   ├── main_3d.tscn            # Main scene (world environment, camera)
│   │   ├── views/
│   │   │   └── native_25d_view.tscn # the game view: native Godot 2.5D scene
│   │   ├── modals/
│   │   │   └── native_modal_layer.gd # Esc menu, NPC dialog/store, qtext, Options panel
│   │   ├── menu/
│   │   │   └── settings_dialog.gd  # Game Settings → Resurrected (mode-switch key rebinding)
│   │   ├── ui/
│   │   │   └── hud_root.tscn               # R-5 HUD root (scripts/ui/hud_root.gd); every style but Legacy
│   │   └── effects/                # 3D particle effects (blood, bones, torches)
│   ├── scripts/
│   │   ├── ui/                     # R-5 HUD: hud_root, hud_model (the only bridge reader), hud_bar, panel_manager,
│   │   │                           #   message_line, message_log, speedbook_popup, ui_theme, stone_art, ui_letters, icon_provider, components/, panels/
│   │   ├── bridge_receiver.gd      # Main controller (game view switch, input routing, post-process)
│   │   ├── native_25d_view.gd      # the game view (tiles, `get_piece_texture()` / `get_special_texture()`, lighting, entities)
│   │   ├── audio_manager.gd        # Native Godot audio system (spatial 3D SFX, music crossfade)
│   │   ├── logic/                  # Native logic slices: d1_logic_authority.gd (autoload; AUTH_SHADOW / AUTH_NATIVE),
│   │   │                           #   d1_item_logic.gd, d1_rng.gd, d1_level_transition_logic.gd
│   │   └── tools/                  # Dev tools (capture_hud_icons.gd, engine_tool_run.gd)
│   ├── shaders/
│   │   ├── d1de_25d_pbr.gdshader   # 2.5D PBR tile and entity shader
│   │   ├── view_brightness.gdshader # Global brightness/gamma post-process (engine invariant #4)
│   │   ├── entity_hd_upscaler.gdshader # Unshaded entity sprites with the Options → Upscaler smoothing (xBRZ, SDF, ...)
│   │   ├── entity_lit.gdshader     # Lit hero, monsters, Town NPCs (floor light at the feet, derived normals)
│   │   ├── entity_color_step.gdshaderinc # Shared entity colour step (smoothing modes, gamma, brightness)
│   │   ├── floor_light_curve.gdshaderinc # Shared floor light curve (min_amb, tint, Town exponent, sun term)
│   │   ├── atmospheric_fog_2d.gdshader # 2D dungeon fog and haze
│   │   ├── liquid_globe.gdshader   # Rippling liquid health and mana globes
│   │   ├── hud_panel_bg.gdshader   # Gothic stone surface and gilded borders
│   │   └── action_slot.gdshader    # Shading for skill and potion buttons
│   ├── test_*.gd                   # Live GDScript test suites (run by scripts/run_tests.sh)
│   └── tests_archive/              # Print-only probes, not run
│
├── assets/                         # All art and data: see §4.1 for what each folder is
│
├── requirements.txt                # Python deps for the asset tools (numpy, Pillow, mpyq) → .venv; the game gate needs none
├── scripts/                        # Drivers: check_all.sh, check_no_sdl.sh, run_tests.sh, soak_parity.sh,
│                                   #   export_raw_sprites.sh (1x frames from your MPQ); lib/venv.sh (Python = .venv)
├── tools/                          # Asset pipeline + verification gates
│   ├── godot4/godot4               # Portable Godot 4.8 engine binary (gitignored; 4.7.2 backup: godot4-4.7.2)
│   ├── verify_pbr_invariants.py    # "Engine pictures only" gate (Rules #1 and #2; python3, standard library only)
│   └── extract_mpq.py / mpq_extract.cpp / extract_mpq_file.cpp # MPQ file extractors
│
├── build_gdextension.sh            # One-click build script (DevilutionX + GDExtension; --release / --all)
├── run_d1_godot3d.sh               # Game launch script with isolated environment variables
└── README.md                       # General GitHub introduction
```

### 4.1 Asset storage map

Sizes were measured on the development machine on 2026-12-01 and drift over time; re-measure with
`du -sh assets/*`.

**Nothing is shipped (Rule #12).** No file made from Blizzard's art is in git or on a release. The game needs
only your own `diabdat.mpq`: both looks draw the engine's own pictures or the project's own art. The game reads
no picture from a folder of upscaled or exported art. `./scripts/export_raw_sprites.sh` still exports the 1x
frames into `scratch/raw_sprites/<category>_<folder>/gG_fFFF.png` (gitignored); `scripts/sdl_baseline.sh`,
`tools/monster_compare_sheet.py` and `godot_d1_3d/test_engine_tool_run.gd` use them.

**Tracked art:** `hud/`, `icons/`, `textures/`, `remake/` and
`fonts/` hold art made for this project. The rest of `assets/` (`*.gmo`, `arena/`, `data/`, `gendata/`,
`levels/`, `nlevels/`, `ui_art/`) is DevilutionX's own asset folder.

**Old local folders.** Until 2026-12-22 the game read upscaled sprites (`assets/hd_sprites*`) and tile sets
(`assets/dungeon_pbr_*`) from disk. That code, the build tools and the HD gates are gone. These folders are
gitignored (Rule #12) and may still be on a disk; nothing reads them. `scripts/lib/ensure_asset_gdignore.sh` puts
a `.gdignore` in them so Godot does not scan them. You can delete them.

**Art styles.** `G` switches two looks. **Legacy** is the engine's own pixels. A level piece is the engine's own
picture of the level shown (Rule #1), with light maps the core works out from its pixels, scaled in the tile
shader with sharp bilinear. **Definitive** is the code-drawn art in `scripts/remake/`, live in Town and Cathedral
levels 1-4 so far (`scripts/remake/town/`, `scripts/remake/dungeon/`; every hero is code-drawn:
`scripts/remake/character/`). What it has not redrawn yet is drawn the Legacy way.

**Items (plan item 93, 2026-12-23).** One code-drawn 3D model per item graphic (170, Diablo and Hellfire), drawn after the
original's bag picture and in its pixel coordinates. The same mesh lies on the floor and is rendered as the bag picture.

| File (`godot_d1_3d/scripts/remake/items/`) | Responsibility |
|---|---|
| `item_kit.gd` | Mesh builder: lofts, plates, rings, stones, cords; paints (`INKS`) and surface patterns (`PATTERNS`, drawn by `shaders/remake/remake_item.gdshader`) |
| `models/weapons.gd`, `armour.gd`, `headgear.gd`, `small.gd` | The models, one `match` case per `_iCurs` |
| `item_models.gd` | Mesh, cells and floor pose per `_iCurs`; builds all of them on a background thread when a level opens (`warm`, `request`, `collect`, `ready`) |
| `item_floor.gd` | The engine's 43 kinds of floor pictures: how the model lies, its size in the original's pixels, the fall over the engine's frames |
| `item_host.gd` | The floor items in the Town and dungeon layers; gold stays `gold_pile.gd`. An item whose model is not built yet is shown as the engine's sprite |

`./scripts/render_item_icons.sh` renders the pictures of `assets/icons/items/` (processor only, half a minute) and
`tools/item_icons.py` makes the 110 uniques from them: rim, glow and jewel in the colour of the item's power. The belt shows
the same pictures (`icon_provider.gd`). Run it after changing a model.

**Tile pictures (engine invariants #1 and #2).** `native_25d_view.gd` has two functions:
`get_piece_texture(piece_id)` takes the engine's lit picture of a piece (`get_dungeon_piece_lit_texture`), and
`get_special_texture(special_id)` takes the lit picture of an archway or column top
(`get_special_cel_lit_texture`). The second returns null where `has_special_pieces()` says no:
only Cathedral, Catacombs and Crypt have them (the level's kind decides, so quest levels too); Town's `dSpecial`
values are tree leaves. The light maps (normal and specular) are computed by the core when a level loads
(`DevilutionX/Source/engine/light_maps.{hpp,cpp}`), from the piece's own pixels. No file is read.
`tools/verify_pbr_invariants.py` checks this (see 9.2a).

**DevilutionX's own asset folder:** `*.gmo` (translations), `arena/`, `data/`, `fonts/`, `gendata/`,
`levels/`, `nlevels/` and `ui_art/` match DevilutionX's standard `assets/` folder
(`DevilutionX/Packaging/resources/assets/`), which the engine reads. Godot also uses two of them:
`fonts/` (the theme font `Cinzel.ttf`, SIL Open Font License) and the HUD `*.clx` files in `data/`.
Do not drop override files into the engine folders casually: the broken `levels/*/l?s.clx` overrides
removed on 2026-11-28 are an example of what goes wrong.

**Outside `assets/`:**

| Path | What |
|---|---|
| `scratch/raw_sprites/<category>_<folder>/gG_fFFF.png` | raw 1x frames from the user's own MPQs (never shipped): rebuild with `./scripts/export_raw_sprites.sh` (gitignored) |

---

## 5. 🔌 DiabloBridge GDExtension API Reference

The `DiabloBridge` Node class (accessible from GDScript) forms a direct bridge to DevilutionX's internal C++ engine. Readers take `ScopedBridgeStateLock` + `IsBridgeSafeToRead()` (§2.2); mutators only enqueue a `D1BridgeActionType` job for the engine thread.

This section lists the core methods only. About 225 methods are bound; the authoritative list is `_bind_methods()` in `godot_d1_extension/src/diablo_bridge.cpp`. Groups not listed below: spells and Speedbook (`get_available_spells`, `select_spell`, `bind_spell_hotkey`, `quick_cast_hotkey`, …), belt (`get_belt_items`, `use_belt_slot`, `use_belt_slot_native`, `click_belt_slot`), quest text and quests (`is_qtext_active`, `get_qtext_lines`, `get_quests_info`, `select_quest`, …), stash and spellbook windows, options (`get/set_music_volume`, `…sound_volume`, `…gamma`, `…speed`, mode-switch binding), parity observability (`get_last_action_rng_seed`, `…type`, `…seq`), display state (`get_d1de_display_mode`, `get_d1de_hdr_level`), and event queues (`poll_visual_events`, `poll_combat_events`).

### 5.1 Engine lifecycle & state
* `bool init_engine(String mpq_dir)`: starts the DevilutionX background thread with the given MPQ path.
* `bool is_engine_ready() const`: whether the bridge is ready to receive data.
* `bool is_game_running() const`: whether the game is active (the player is in a dungeon or in town, not in the main menu).
* `bool is_level_loading() const`: whether a level change is in progress.
* `Vector2i get_loading_level() const`: where the running load is heading, `(dungeon type, quest level)`; x is -1 when no load runs and -2 while a saved
  game has not told yet. `ShowProgress()` and `LoadGame()` set it, so it is right at the start of a load too, also before the engine calls it a running game.
* `bool is_modal_active() const`: whether a modal menu is open (Esc menu, NPC dialog, store, etc.).
* `int get_modal_type() const`: 0 = none, 1 = Esc menu/Pause/Death, 2 = NPC dialog/Store.
* `bool is_automap_active() const`: whether the big map is open (Tab key).
* `Dictionary get_map_level() const`: `level`, `kind` (dungeon type), `cells` (40 x 40 places of three bytes each: `AutomapTile` type, flags, `MapExplorationType`; all 0 where the hero has not been), `words` (level, difficulty; with others the
  game's name first), `ways` (`at`, `msg`, `target_level`; only the stairs he has seen). A place is 2 x 2 cells of the level and walls run along whole numbers. `{}` without a game and between two levels.
* `Dictionary get_map_state() const`: `big`, `small`, `scale` (50 to 200), `middle` (the hero, or where the arrow keys have moved the big map), `players` (`at`, smooth while they walk, `dir`, `id`, `own`), `items` (while a Search spell shows them).
* `void quit_engine()`: stops the engine and frees the memory.

### 5.2 Player stats & inventory
* `Vector2i get_player_tile_pos() const`: the player's discrete tile position (e.g. `(25, 25)`).
* `Vector2 get_player_norm_pos() const`: the player position normalized to the screen (`0.0 .. 1.0`).
* `Dictionary get_player_continuous_pos() const`: floating-point world position for smoothed movement (`posX`, `posY`, `isWalking`, `mode`, `dir`).
* `int get_player_hp() / get_player_max_hp()`: current and maximum hit points.
* `int get_player_mana() / get_player_max_mana()`: current and maximum mana points.
* `int get_player_level() / get_player_xp() / get_player_next_xp()`: level and experience points.
* `int get_player_gold() const`: the amount of gold carried.
* `Array get_player_equipment() const`: array of equipped items (head, neck, body, hands, rings).
* `Array get_player_backpack() const`: contents of the 40 backpack slots with size, stats and icon ID.
* `Dictionary get_character_info() const`: Strength, Magic, Dexterity, Vitality, Damage, Defense, Resistances.
* `void add_attribute_point(int attr_idx)`: allocate a stat point (0=Str, 1=Mag, 2=Dex, 3=Vit).
* `void click_inventory_slot(int slot_type, int slot_idx, bool is_shift, bool is_ctrl)`: move / click an item in the inventory.
* `void use_inventory_slot(int slot_type, int slot_idx)`: use an item (right click: drink, identify).

### 5.3 Dungeon grid & rendering
* `PackedInt32Array get_dungeon_grid() const`: the level's 112x112 tile ID array (`dPiece`).
* `Dictionary get_dungeon_piece_data(int piece_id) const`: metadata of a level piece (size, number of rows).
* `Ref<ImageTexture> get_dungeon_piece_texture(int piece_id)`: RGBA texture of a level piece (cached).
* `PackedInt32Array get_dungeon_special_grid() const`: special architectural elements (arches, doorways).
* `PackedByteArray get_dungeon_light_grid() const`: 112x112 lighting values (0 = full light, 15 = pitch dark).
* `PackedByteArray get_dungeon_trans_grid() const`: room transparency mask (`dTransVal`).
* `PackedByteArray get_trans_list() const`: IDs of the zones currently made transparent.
* `PackedByteArray get_dungeon_solidity_grid() const`: 112x112 solidity map (0 = walkable, 1 = wall/obstacle).

### 5.4 Entities (monsters, items, missiles, sounds)
* `Array get_active_monsters_data() const`: list of active monsters (ID, name, floating-point position, HP, animation, direction, state).
* `Dictionary get_monster_sprite_data(int monster_id) const`: the current animation frame of a given monster or Towner NPC in RGBA format.
* `Dictionary get_player_sprite_data() const`: the animation frame matching the player's class and armor.
* `Array get_active_objects() const`: props (chests, shrines, barrels, wall torches).
* `Array get_active_items() const`: position, name and rarity of loot on the ground.
* `Array get_active_corpses() const`: fallen monsters and corpses on the ground.
* `Array get_active_missiles() const`: flying spells and projectiles (fireball, arrow, lightning).
* `Array poll_audio_events()`: reads DevilutionX sound and music events for the audio engine.
* `bool is_video_playing()`: true while the engine plays a video; `scripts/ui/video_screen.gd` then covers the menu or the game with the engine's picture and sends it the keys and clicks.
* `Dictionary get_video_audio_state()`, `PackedVector2Array pop_video_pcm(max_frames)`: the sound of a running cutscene, for `scripts/video_sound_player.gd`.
* `String take_fatal_error()`: an error the engine wants the player to read, once; `scripts/ui/fatal_error_watch.gd` shows it.

### 5.5 Input control
* `void send_input(int type, int code, int state, int x, int y)`: sends a mouse move (1), click (2), key (3), zoom (4, 5) or gamepad event (6-9, see §8) to DevilutionX.
  With a click the bits of `state` are: 1 pressed, 2 Shift, 4 Ctrl, 8 Alt. A click that gets there is always one on the world: the belt, the
  panels, the game menu, the shops and the speedbook are Godot's, and the engine no longer looks for buttons of 1996 under the mouse (item 116).
* `bool run_key_action(String key, bool pressed)`: runs an entry of the engine's Keymapper by its key in `diablo.ini` ("Toggle Automap").
  `set_host_keys(bool on)`: Godot decides about the keys (`scripts/platform/key_map.gd`); the engine's own key table is not asked then.
* `void set_item_label_under_mouse(int item_id)`: the name on the floor that the mouse is on (-1 none); it counts as the item itself.
* `void send_key_event(int keycode, bool pressed)`: sends a key press; takes one of Godot's `KEY_` codes or the engine's own code (`host/keys.hpp`).

---

## 6. 🎨 Modern Diablo: Definitive Edition (D1DE) User Interface

R-5 (2026-12-06) replaced the gothic modern
HUD. Since 2026-12-22 both looks (Legacy and Definitive) show this one minimal HUD, and the engine's factory 1996
panel never shows. Since 0.3.0 the PC's bar and windows are of stone and metal (plan item 145, spec
`docs/superpowers/specs/2026-12-28-pc-stone-hud-design.md`); root `scenes/ui/hud_root.tscn` (`scripts/ui/hud_root.gd`):

0. **The art:** `tools/hud/` (C++, shapes made for this project, lit by path tracing) and `./scripts/render_hud_art.sh [part …]` make
   `assets/hud/stone/*.png` and the table of places `scripts/ui/stone_places.gd`: change them there, never by hand. `stone_art.gd` brings each
   picture once to the exact size this screen needs (`picture(name, k)`) and makes nine-part frames of it (`nine(name, k)`); 1.0 is 2560x1440,
   the smallest is 0.62. A nine-part frame needs `texture_filter = LINEAR` on its node: the project's default is nearest. The phone loads none of it.
1. **Data:** `scripts/ui/hud_model.gd` is the only bridge reader. Life/mana/XP every frame; belt, smart
   potions/portal, quick skills, durability, inventory, character, spellbook, quests and stash only when the
   bridge's change keys move (`get_hud_state_hashes()`, action seq), and only while a visible panel wants them.
   Signals fire only on change; components update in place (no tear-down / rebuild).
2. **Bar** (`hud_bar.gd`): `places` by name (`stone_places.gd`): `quick_1`–`quick_4`, `attack` (the left button, fixed: the weapon in hand
   with its damage), `right` (the right button's spell, a click opens the Speedbook), `Q` `W` `E` `T`, six buttons for the windows and the menu,
   lit while theirs is open. A click does what the key does (`hud_root.gd::_on_place_pressed`); on a skill the left button casts it at the nearest enemy (`cast_from_bar(place)`, which leaves the mouse in charge) and the right one opens or closes the Speedbook for it. Between the orbs the experience and the level;
   over the stone a Warlock's demons, the level-up button (over the third skill) and what is about to break. `covers(p)` tells clicks on the HUD from
   those on the world, `top_over(x0, x1)` how far down a window may reach. All words go through `ui_letters.gd` (on whole pixels, 9 px at least).
3. **Side panels** (`panel_manager.gd`, `panels/`): left = character (`C`), quest log (`J`/`L`), spellbook
   (`B`) or stash (opened by the engine's stash object); right = inventory (`I`). Left and right can be open
   together (`set_ui_panels(left, right)`); `Esc` closes them. While Godot draws the panels the engine's own
   panel rectangles neither swallow world clicks nor shift the camera. All are `ui_side_panel.gd` on `ui_stone_box.gd` (the stone, a dark
   field for words, plates for single ones); `ui_scale.gd` sizes them, and `hud_root.gd::_settle()` makes one smaller that would reach into
   the bar. The bag (`panels/inventory_panel.gd`) also holds the belt with `F1`–`F8` (`belt_slots`, native item-use handover as before).
4. **Speedbook** (`S`, `speedbook_popup.gd`): spell picker for one place of the bar, named in its heading and lit, always at the same spot over the skills: with `S` the right button's (a click readies the spell), with the key of an empty `1`–`4`, a click on it or a right click on any of the four that one (a left click binds the spell there, a right click closes; `_choose_for()` in `hud_root.gd`). A right click in the world with nothing readied opens it too. `1`–`4` while hovering binds.
   **Messages** (`message_line.gd`, `message_log.gd` on `M`): shrine texts, "Game saved" and the like in the upper
   middle, player lines at the lower left for 10 s, and a log of the session. Queue and timing are the engine's
   (`DevilutionX/Source/engine/message_queue.hpp`); Godot reads them with `get_messages(after_id)` ten times a second.
5. **Tooltips and cursor:** item tooltip for panel items, the engine's hovered ground item; held-item software cursor (`components/ui_cursor.gd`).
6. **Icons** come only from `scripts/ui/icon_provider.gd` (item art via the bridge, project-made
   potion and portal icons), so the planned icon art round is a single swap.

Not yet in the new style (R-5b): shops, NPC dialogue, the gold-split dialog and the Esc menu.

---

## 7. 🔊 Native Spatial Audio System (`audio_manager.gd`)

This project's own sounds are `assets/sounds/*.wav`, made by `tools/make_sounds.py`. The engine asks for them with `PlayOwnSound()` (`effects.h`): the
level-up and a thing that breaks. `get_or_load_stream()` takes them from the project, everything else from the player's MPQ (item 116).

Godot does not tell the engine when a sound ends. For speeches the engine keeps the time itself: `effect_is_playing()` (`effects.cpp`) knows the speech that began last
and its length from the head of the WAV file (`engine/wav_length.hpp`, item 154). Gharbad, Snotspill, Zhar, Lazarus and the Warlord of Blood fight when it is over.

The game's sound is handled by Godot's native audio engine, which intercepts DevilutionX's sound calls:
* **Music system (Music Crossfade):**
  * Two independent `AudioStreamPlayer` channels (`D1_MusicPlayerA` and `D1_MusicPlayerB`).
  * On a level change or when entering town, it switches between the authentic tracks with a smooth volume crossfade (Tween).
* **2D UI & dialog sounds:**
  * A 16-voice sound buffer for inventory clicks, buttons, level-ups and NPC speech.
* **3D spatial SFX (Spatial Positional Audio):**
  * A pool of 24 `AudioStreamPlayer3D` objects.
  * Monster growls, slamming doors, crackling torches and exploding spells play from their real isometric or 3D coordinates.
  * Built-in crypt reverb (Reverb Bus: room size 0.18, wet 0.03).
* **One sound over itself (item 169):** of the same sound asked for more than once in one moment the nearest is played, none again within 80 ms (the engine's rule of 1996),
  three over each other at most, each 6 dB softer. An event with `overlap` false (monsters, menus) stays silent while the same sound still plays. Master ends in a limiter at -1 dB.

---

## 8. ⌨️ Keyboard & Controls Reference

>
> **Note:** Every visual setting (HDR, fog, color profile, relief, upscaler, wet floor, torchlight) is configured in **Esc → Options**; effect toggles have no hotkeys. Debug toggles exist only when the game is started with `D1DE_DEBUG_KEYS=1` (engine invariant #7). The keys below are the modern-HUD bindings; the classic HUD no longer shows.

The keys are those at first. The player changes them in main menu → Settings → Keymapping (`scripts/platform/key_map.gd`; stored in `user://d1de_keys.cfg`).

| Key | Function |
|---|---|
| **Mouse wheel** | Zoom: 0.75x, 1.0x, 1.25x, 1.5x, 2.0x, 2.5x |
| **Mouse wheel**, `Page Up` / `Page Down`, `Up` / `Down` past the edge | In a shop: scroll a list of more than four items |
| **Shift** + left / right button | Strike / cast from where the hero stands |
| Left button on a name | Picks up the thing it belongs to |
| **[C]** | Open / close the character sheet |
| **[I]** | Open / close the inventory |
| **[J] / [L]** | Open / close the quest log (left panel) |
| **[M]** | Open / close the message log (right half; not while a dialog is open) |
| **[Q] / [W] / [E] / [T]** | Smart healing / mana / rejuvenation potion, smart town portal |
| **[B]** | Open / close the spellbook |
| **[S]** | Open / close the Speedbook spell strip |
| **[Tab]** | The map: small, big, none |
| **[G]** | The look: switches between Legacy (1996 pixels, smoothed) and Definitive (our own art, code-drawn; what is not redrawn yet is drawn the Legacy way); see §3 |
| *(no key)* | Both looks show the R-5 HUD; the engine's factory 1996 panel never shows. The `[H]` switch was retired on 2026-12-06 |
| **[F1] - [F8]** | Use belt slot 1–8 |
| **[1] - [4]** | Quick-cast the bound skills; without one the Speedbook opens for that place (with the Speedbook open and a spell hovered: bind it to that slot) |
| Left / right button on a skill of the bar | Cast it at the nearest enemy / open the Speedbook for its place (again: close it) |
| **[F9] - [F12]** | Secondary quick-cast slots |
| **Gamepad** | The engine's own pad play; default bindings below |

**Gamepad** (plan item 87, stage 3). Godot reads the pads and hands them to the engine.
`scripts/input/joypad_input.gd` (node, created by `bridge_receiver.gd`) sends each event to one side only: to the
engine in the game and during its videos, otherwise to Godot's `ui_*` focus (main menu, open Definitive panel; see
`engine_takes_pads()`). `scripts/input/joypad_forwarder.gd` maps it to `DiabloBridge.send_input` types 6 (button),
7 (axis), 8 (pad added, with its layout) and 9 (pad removed), and releases everything held when a panel opens or
the pad is unplugged. In C++ `host::MakeControllerEvent()` turns the message into an event and `GameController`
keeps the state; what the buttons do is decided by `controls/plrctrls.cpp` and the Padmapper, as before. `StepRound()` there takes the hero round a rock, water or a wall's end when the stick is held against it.

| Pad (Xbox names, by position) | Function |
|---|---|
| Left stick, d-pad / right stick | Walk / move the pointer |
| B / Y / X / A | Attack or talk / open or pick up / cast the active spell / choose the active spell or cancel |
| LB / RB | Healing / mana potion from the belt |
| LT / RT | Character / inventory; with BACK held: quest log / spellbook |
| Left stick click | The map, as Tab |
| BACK held + X, Y, A, B | Quick spells 1-4 |
| START held + d-pad up | Game menu |

Other actions (belt slots, stand ground, ...) have no default button; the bindings are the `[Padmapping]` section of
`diablo.ini`, not in the Godot options panel. Known limits: no pad focus in the shops, the options and the Definitive
panels (spec non-goal of item 87), and the engine's on-screen button hints are visible in Legacy only.

---

## 9. 🛠️ Building, Running & Developer Workflow

### 9.1 Prerequisites (Ubuntu / Debian Linux)
* Installed Vulkan drivers (`libvulkan1`, `mesa-vulkan-drivers`).
* `cmake`, `ninja-build`, `g++` (C++20).
* `diabdat.mpq` (the original game's data file) placed in the `~/.local/share/diasurgical/devilution/` directory.
* The Godot 4.8 binary at `tools/godot4/godot4` (4.7.2 backup: `godot4-4.7.2`) (not in git; scripts also honor `GODOT_BIN`).
* The Python venv for the asset tools: `python3 -m venv .venv && .venv/bin/pip install -r requirements.txt`. Scripts that need numpy or Pillow run Python from it (`scripts/lib/venv.sh`); system `python3` has no numpy. The game gate (`check_all.sh`) needs only `python3`.
* The game needs no other art: both looks draw the engine's own pictures or the project's own art (Rule #12: nothing made from Blizzard's art is downloaded or shipped).
* `./scripts/export_raw_sprites.sh` exports the raw 1x frames from your MPQs into `scratch/raw_sprites/` (used by `scripts/sdl_baseline.sh` and `tools/monster_compare_sheet.py`).

### 9.2 Rebuilding (Build)
If you change the DevilutionX C++ source code or the `godot_d1_extension` files, run:
```bash
./build_gdextension.sh             # template_debug (dev run path)
./build_gdextension.sh --release   # template_release from the development core (captures, measurements)
./build_gdextension.sh --all       # both
```
This script:
1. Configures `DevilutionX/build` when it is missing (downloads the core's libraries), then compiles the changed C++ parts with Ninja.
2. The first time per template, builds the godot-cpp static library (~2 min).
3. Compiles the GDExtension C++ layer (`diablo_bridge.cpp`) against the matching godot-cpp template.
4. Writes `godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so` (or `…template_release…`).

### 9.2c Windows and Linux packages (plan item 22)
```bash
./scripts/build_desktop.sh windows|linux     # the engine (build_gdextension.sh --windows|--linux), then build/<version>/…-windows.zip or …-linux.tar.gz
./scripts/build_host_tests.sh --windows      # the host tests that need no SDL, as a Windows program under Wine
./scripts/run_tests_windows.sh [suite…]      # the engine-driven suites in a debug export under Wine
SOAK_SYSTEM=windows ./scripts/soak_warlock.sh  # the soak with the picture on, in the same export
```
* The package's engine has a core of its own (`DevilutionX/build_linux`, `build_windows`): release, everything static, no path of the build machine in it. The debug export's is
  `build_windows_debug`, with the dev actions the suites use. Toolchain: `DevilutionX/CMake/platforms/mingw_posix.toolchain.cmake` (GCC with POSIX threads).
* What Windows does otherwise is in `host/`: `environment.hpp` (`std::getenv()` does not see what Godot has set; `check_no_sdl.sh` refuses it for the game's own switches),
  `stream.cpp` and `file_util.cpp` (names in UTF-16, renaming over an existing file), `paths.cpp`, `thread.hpp` `ExitThread()`. Windows has no `SIGINT` handler: there Godot alone ends the game.
* `godot_d1_extension/src/older_linux.c` keeps the Linux package at glibc 2.35.
* `phone_setup.gd` `prepare_pc()` unpacks `core_assets.zip` and names the folders to the engine, only in an exported game (`packaged()`); a start from the source tree is as before.
  `game_paths.gd` has the folders of each system. `game_file_search.gd` looks for the MPQs and `touch_first_start.gd` (`on_pc`) remembers them or asks.
  On a PC nothing is copied: `game_paths.gd` keeps the places in `user://game_files.cfg` and `tell_engine()` hands them over as `D1DE_FILE_<NAME>`, which `LoadMPQ()` (`init.cpp`) tries first.
* **The free demo** (item 149): `game_demo.gd` downloads it (Blizzard's installer, then two copies of `spawn.mpq`), checks the SHA-256 and takes `spawn.mpq` out with `read_from_archive()`. `OnlyDemo()` (`init.h`) says that nothing else is
  there: then only the Warrior and the Warlock are allowed. The Warlock always has the Warrior's pictures and voice (`GetPlayerSpriteClass()`, `classtraits.cpp`), recoloured by `WarlockTable()`; his numbers of frames stay his own and `WarriorPicture()` finds the picture for each. `test_shareware_engine.gd` plays both (needs the installer in `scratch/shareware/dl/`).
* An exported game does not take Godot's `-s <script>`: the preset "Windows test" (feature `suites`) starts `scripts/tools/suite_runner.tscn`, which hands the SceneTree over to the suite.
* Under Wine Godot's `--write-movie` ends the program; pictures come from a suite or the screenshot file.

### 9.2b Android (plan item 88)
```bash
./build_gdextension.sh --android             # libdiablo.android.template_release.arm64.so (NDK r29, minSdk 24, 16 KB pages)
./scripts/build_android.sh [mobile|forward_plus]   # builds that engine, then build/<version>/DiabloDefinitiveEdition-<version>-android.apk, signed with the debug key
./scripts/phone.sh check|install|push|start|probe|heat|chooser|pull|log   # the phone on the cable
```
* The PC packages write into `logs/` of the player's folder (Windows: `%APPDATA%\DiabloDefinitiveEdition\logs`; the runs before stand beside
  `godot.log`): the graphics card and its driver, `LastRun.step()` for each part of a level's building, and every 15 s the memory left, the
  graphics memory and the frame rate. Each line is flushed at once (item 116).
* `scripts/platform/last_run.gd` (item 104): a mark while the game is in front, `LastRun.step()` in the log during a load, and after a crash `touch_crash_note.gd` before the engine starts. In a dry run
* `scripts/platform/picture_test.gd` (item 104): the parts of the Definitive Town drawn one at a time, for a phone whose graphics driver ends the app; the course is kept in a file beside the mark. Page: `scripts/ui/touch/touch_picture_test.gd`, from the crash note.
* `scripts/render_brand.sh`: GDiablo's own emblem (a horn, a wing, a gold G before a steel D in a ring), traced by `tools/brand/emblem.cpp` with the HUD's tracer (`tools/hud/`), no picture read,
  and the app's icon made of it (whole and Android's two layers, `tools/brand/icons.py`).
  on the PC only with `D1DE_LAST_RUN=1`.
* `scripts/platform/phone_setup.gd` is the first autoload. On Android it unpacks `core_assets.zip` (the core's own files, made by
  `tools/pack_core_assets.py` from git) and sets the engine's folders; the player's MPQs and the saves are in the app's shared folder. On the PC
  `D1DE_PHONE_DIR=<folder>` does the same with that folder, without a phone.
  Without the files of the game the main scene shows `touch_first_start.gd` and loads itself again when they are there (`test_first_start_engine.gd` does it with the real file).
* `scripts/platform/raw_image.gd` loads a picture from its import when the source file is not in the package.
* The engine runs on `host::Thread` with 8 MB of stack: Android gives a plain `std::thread` about 1 MB.
* **The touch HUD, `scripts/ui/touch/`** (stage 2), on Android or with `D1DE_TOUCH=1` on the PC (the mouse is a finger; `D1DE_TOUCH_INCHES` is the
  screen's size). It stands in the place of the HUD bar (`hud_root.gd`, `set_touch()`); model, panels and messages are the PC's.
  * `touch_layout.gd` places everything in millimetres on the glass. `touch_fingers.gd` gives each finger to one part from down to up. Every control is
    a `touch_part.gd`; `touch_hud.gd` puts them together and hides them while a panel is open.
  * `touch_stick.gd` feeds the engine's own gamepad play (`joypad_forwarder.gd`), so the hero walks and finds targets as with a pad.
  * `touch_main.gd` asks `get_touch_target()` what a press would do now and shows that; `touch_main(pressed)` does it and goes on while held.
  * `touch_way.gd`: while that button shows the stairs, where they lead, at the top in the middle: the engine's own words, or the same made from the level's triggers while a monster's name has the engine's line. (On the PC `hud_root.gd` shows them over the stairs, `_place_hover()`.)
  * `touch_demons.gd` (item 122): a Warlock's demons beside the hero's button, "bound/limit" at a demon's head, faded at 0; the ring is his own demon's life. Nobody else has it. The PC's bar shows the same picture beside the life orb (`components/ui_demons.gd`, fed by `hud_model.gd` `pact_changed`, five times a second).
  * The tag beside the portal (item 110) turns the engine's "Show Item Labels", the option of the menu; struck out while the names are off.
  * `touch_skill.gd`: `cast_at_nearest(slot)`, `cast_at_cell(slot, cell)` with `touch_aim_mark.gd` in the world. Slots 0 to 3 are the spell hotkeys 1 to 4; slot 4 is the readied spell, the one on the PC's right mouse button (`RightButtonPlace` in `render_bridge.hpp`).
  * `touch_label_room.gd` keeps the names of the things on the floor and of the townsmen out from under the controls and on the glass; the game view asks it in
    `_snap_item_labels()`.
  * `screen_names.gd` (CanvasLayer 1): on a phone the names of the things on the floor and of the townsmen lie on the screen itself, not in the game view, which has half of the screen's lines at Low. The view's `names_on`; null on the PC, where a
    name hangs on its thing. `item_label(node)` finds it in both cases.
  * `touch_world.gd` is behind all of them: a tap within 5 mm of a thing does what a click does, on bare floor nothing. Zoom 1.0 to 2.5; the
    start zoom shows 640 px of the 2D world from top to bottom on every screen.
  * `touch_minimap.gd` is the map round the hero (`map_drawing.gd`); it asks what he has seen four times a second and where he is in every picture.
  * In the engine `set_touch_controls(true)` (`plrctrls.cpp`) keeps the pad mode when keys arrive and offers only items that fit into the bag.
  * **The full screens** (stage 3). `touch_sheet.gd` shows the page for what `PanelManager` has open: `touch_bag.gd` (hero, bag, belt, the chosen
    item's `touch_item_card.gd`), `touch_stash.gd`, `touch_character.gd`, `touch_spells.gd`, `touch_quests.gd`. Every page is a `touch_page.gd` in the places
    of `TouchLayout.sheet()`; `touch_item_grid.gd` turns a finger into `tapped`, `dragged`, `let_go`. A tap never changes anything, the buttons and a drag do.
  * **Dialogs of the engine** are `modal_root.gd`'s with other panels (`use_panels()`): `touch_rows.gd` (talk, game menu, death), `touch_text.gd`, `touch_gold.gd`,
    `touch_shop.gd`. The shop reads whole items (`get_store_goods()`, key `get_store_rev()`) and deals in one action (`store_deal(index)`, `get_store_answer()`).
  * **Items without a pointer:** `controls/touch_items.{h,cpp}`, bridge `equip_item`, `take_off`, `move_item`, `drop_item`, `stow_held_item`. Each is one action: all of it
    happens or nothing, the hand is empty afterwards, and `get_item_answer()` says why not (`no_room`, `no_floor`, `cannot_wear`, `which`, `busy`, `nothing`).
  * **What waits for a target** (`get_cursor_id()` 2 to 10): identify, repair and oil are answered in the bag (`use_cursor_on_item(container, index)`), the rest on the
    level (`touch_target.gd` is the line at the top; `touch_world.gd` sends `use_cursor_at(cell)`, or walks to the trap). Nothing is taken from a pointer.
  * **The menus** (stage 4) are panes that take the place of the PC's in `main_menu.gd` (`use_panes()`), which keeps the flow, and tell the scene behind what they leave free (`set_room()`: all seven heroes stand there): `touch_menus.gd` (all together,
    Back), `touch_main_menu.gd`, `touch_heroes.gd`, `touch_new_hero.gd`, `touch_question.gd`. `touch_options.gd` is one screen for the main menu and the game
    (in `modal_root.gd` by `use_panels()`); its `HIDDEN_KEYS` says which engine options a phone does not show, and why.
  * **Videos:** `touch_video.gd` stands in `video_screen.gd`; no finger reaches the engine, whose videos end at any key or click.
  * Tests: `test_touch_*.gd` (the engine-free ones share `touch_test_kit.gd`); `test_touch_play_engine.gd` plays a level, `test_touch_town_play_engine.gd` a visit to Town and
    `test_touch_menu_play_engine.gd` the way through the menus with fingers only. Pictures: `scripts/capture_touch.sh [folder] [phone|small|wide|tablet]`, with `SHEETS=bag,hero,book,quests,talk,stash,gold,target,death,menu,options,video` the full screens, with
    `MENU=main,options,files,heroes,delete,new,keyboard` the menus.
* **The game's files.** `game_paths.gd` knows what is needed (`NEEDED`, `HELLFIRE`), `game_archive.gd` tells by the MPQ's table of names which file one is and whether its end is
  there, `game_file_import.gd` copies the chosen ones (on a phone) on a thread (`<name>.part`, renamed when whole), `touch_first_start.gd` is the screen: instead of the engine while DIABDAT.MPQ is
  missing, and in the options. With all four of Hellfire's files *Game Mode* (`[GameMode] Game` in `diablo.ini`) decides at the start; `LoadGameArchives()`
  drops a part of them, and the game is plain Diablo.
* **Leaving the app.** `leave_saver.gd` gets Android's pause, asks `save_on_leave()` and waits up to 1.5 s for `get_leave_save()`. The engine's half is `leave_save.cpp`: it refuses while a
  hero is dead, a level loads or a video plays, writes into a copy beside the save and renames it. The first leaving after the player's own save keeps that one, with
  the stash, in `saves/before_leave/`; `take_back_leave_copy()` puts both back, unless another hero has used the stash since.
* `scripts/perf/phone_probe.gd` measures one place per start when `phone_test.cfg` has a `[probe]` section; `set_render_scale()` of the two
  3D layers sets the resolution of the 3D picture alone.
* `tools/check_apk.py` lets only files through that are tracked in git or made from one (Rule #12); CI runs its `--self-test`.
* **What is different on the Mobile renderer** (the PC's Forward+ picture is not touched):
  * The stone, floor and rock materials read their noise from three pictures (`assets/textures/remake/`, made by
    `tools/make_noise_maps.py`, set by `scripts/remake/remake_noise_maps.gd`) instead of working it out in every pixel. The switch is
    `#if CURRENT_RENDERER == RENDERER_MOBILE` in `remake_noise.gdshaderinc`, so `--rendering-method mobile` shows it on the PC.
  * The sprites' depth picture has half the width and height.
  * `scripts/platform/render_quality.gd` chooses the resolution of the 3D picture: it starts at 0.7 of the screen and follows the measured GPU time in
    steps from 0.5 to 1.0. `set_render_scale()` of a layer (the measuring part) switches that off.
    A phone that does not tell that time is judged by the frame's length and the processor's part of it (`frame_clock.gd`). `speed_test.gd` (Options -> Picture -> Speed Test) times the picture without one part after the other.
    `quality_level.gd` (Options -> Picture -> Quality) says what High, Medium and Low leave out; a layer asks it in `take_quality()`. At Low the 3D picture is a viewport of half the screen's size (`RenderQuality.picture_px()`), enlarged by its display, and so is the game view with its brightness pass (`flat`; `_size_game_view()`, `_brighten_small()` in `bridge_receiver.gd`). Bodies are in the render layer `FIGURES` too, so Low's key light throws their shadows only.
    `RemakeProjection.close_camera` keeps a phone's camera low, for Godot works out sun shadows for all an orthographic camera's depth range holds.
* **On both:** the depth picture is drawn only while a 2D sprite on the screen reads it (`needs_depth()`); what a 3D layer draws has no 2D work at
  all; objects, corpses and walls are asked for only when the engine has made a step (`get_game_tick()`, 20 a second), monsters only around the
  screen (`get_active_monsters_data(near)`), all of them once a second. What a step brings is shared out over the frames after it (`step_share.gd`).
* **The engine keeps step with the frames:** it locks the game while it makes a step, so its loop waits (`WaitForGodotFrame()` in `dx.cpp`, 40 ms at most) until the last node of a
  frame (`frame_end.gd`) has said that all is read (`frame_read()`). Without frames for 200 ms it runs on its own clock (`LimitFrameRate()`). Still 20 steps a second.
* **A fight on a phone** (plan item 99): monsters of a kind share their poses, a missile is one mesh that its shader moves (`fx/fx_parts.gd`), and on the Mobile renderer
  only the two nearest torches throw shadows and four spells light the walls at a time (`PHONE_TORCH_SHADOWS`, `PHONE_FX_LIGHTS`). The key light throws everybody's shadow
  on both renderers. `./scripts/probe_fight.sh` measures it: 40 monsters and many spells on a test hero's level (`FIGHT_SPLIT=1`: part by part; `FIGHT_LONG=8`: the worst
  frames). "Show FPS" on Long also shows what holds a phone up: processor, video card, resolution of the 3D picture, the longest frame (`fps_line.gd`).
* **The loading screen** (`_update_loading_screen()` in `bridge_receiver.gd`, plan items 60, 71, 100) covers every load of the engine, also the one that starts a game, and in
  Definitive the building of the level after it. Definitive shows a picture by `get_loading_level()` (`remake/loading/remake_loading_screen.gd`), Legacy the black screen. The eight pictures are
  staged and rendered by `./scripts/render_remake_loading_screens.sh` (`loading_portrait_scene.gd`, `loading_town_scene.gd`); its head says how to bake the monsters finer for it.
* **Under the Loading screen** a new dungeon level draws once what a fight can bring on (`fx/fx_rehearsal.gd`, `rehearse()` of the dungeon layer): a video
  card works out how to draw a thing at its first use, which held the game up for 60 to 140 ms. A new kind of effect or material belongs in there.

After any C++ or bridge change, rebuild and soak Town → Cathedral → Hell transitions before calling it done (engine invariant #6).

### 9.2a Verification
```bash
./scripts/check_all.sh --quick           # GDScript parse gate on the core scripts (seconds)
python3 tools/verify_pbr_invariants.py   # "engine pictures only" gate (--self-test proves it; exit 1 = violation)
./scripts/check_all.sh                   # parse + no SDL + engine pictures only + the GDScript suites
./scripts/run_tests.sh                   # engine-free GDScript suites; --all adds engine-driven ones (needs MPQ data)
./scripts/build_host_tests.sh && scratch/host_tests/host_tests   # C++ tests of the host layer
./scripts/check_no_sdl.sh                # no SDL in the core's sources and in the built library
./scripts/soak_parity.sh                 # native-logic parity soak (SOAK_TRANSITION=1, SOAK_RESET=all)
```
CI (`.github/workflows/d1de-checks.yml`) runs the parse gate, the engine-free suites and the engine-pictures gate on every push and PR.

### 9.3 Running the game (Run)
```bash
./run_d1_godot3d.sh
```
The launch script takes care of:
* Checking that the `.so` exists. (Until 2026-12-22 it also killed any stray standalone `devilutionx` process; the standalone program no longer exists since plan item 87, so that guard was removed.)
* The required dynamic libraries (`LD_LIBRARY_PATH`: bzip2 and the extension's folder; no SDL since plan item 87).
* Isolated Godot data, settings and cache folders under `tools/godot4/` (`XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`).
* Deleting the leftover legacy shared-memory file (`/dev/shm/d1_godot_frame`).
* Launching the Godot 4.8 Forward+ engine directly.

---

## 10. 📏 Rules of the Engine ("Rule #N")

Each of these was learned from a real fault. Comments in the code cite them by number, at times as "GEMINI.md Rule #N".

| Rule | What it says |
|---|---|
| #1 | Every level piece comes from the engine, for the level that is shown. Piece numbers mean something else in every theme, so no piece picture is kept over a level change or read from a disk. |
| #2 | `dSpecial` means archways, open doorways and column tops in Cathedral, Catacombs and Crypt only (in Town it orders tree leaves). `get_special_texture()` returns null elsewhere. `tools/verify_pbr_invariants.py` checks #1 and #2. |
| #3 | Cathedral pieces 180 and 185 to 188 (the Butcher's room) are 4-row walls, 64x128 px. |
| #4 | The engine's pictures carry the gamma already; the project's own art gets it once. A gamma change goes to the Godot post-process and to the engine. Characters are lit like the floor under them, with no tint and no lift, and have one ground shadow. |
| #5 | One game view, two looks (Legacy and Definitive). Both keep working. |
| #6 | The engine runs in its own thread. Reads of its state take `ScopedBridgeStateLock` and ask `IsBridgeSafeToRead()`; changes go through the action queue. After a C++ change: rebuild and play through level changes. |
| #7 | Debug toggles exist only behind `D1DE_DEBUG_KEYS=1`. Effects are set in the menu, never by a key. |
| #8 | Movement, collision, monsters and items are decided by the engine. Godot draws what it says. |
| #9 | The work log is kept up to date (private). |
| #10 | A change is done when the checks that cover it pass (§9). |
| #11 | Retired. |
| #12 | Nothing made from Blizzard's art is committed or released. The game takes the original pictures from the player's own MPQ at run time. |
