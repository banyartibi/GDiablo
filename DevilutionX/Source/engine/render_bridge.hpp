#pragma once
#include <cstdint>
#include <cstddef>
#include <atomic>
#include <filesystem>
#include <vector>
#include <string>
#include <utility>
#include "host/frame_beat.hpp"
#include "host/image.hpp"
#include "host/pcm_ring.hpp"
#include "automap_place.hpp"
#include "hero_file.h"
#include "engine/point.hpp"
#include "engine/direction.hpp"

namespace devilution {

#pragma pack(push, 1)
struct D1InputMsg {
	uint32_t type;  // 1 = MOUSE_MOTION, 2 = MOUSE_BUTTON, 3 = KEY, 4/5 = ZOOM IN/OUT, 6-9 = see host::MakeControllerEvent
	uint32_t code;  // 1 = Left, 2 = Middle, 3 = Right, or SDL keycode
	uint32_t state; // 1 = pressed/down, 0 = released/up
	int32_t x;
	int32_t y;
};

#pragma pack(pop)

extern bool gbGodotBridgeActive;
extern std::atomic<bool> g_D1LevelTransitioning;

// Guards shared engine state (Missiles, entities, tile grids, sprite tables)
// against concurrent Godot main-thread reads. Backed by a recursive mutex so
// re-entrant engine paths (e.g. ProcessMissiles -> AddMissile) cannot deadlock.
class ScopedBridgeStateLock {
public:
	ScopedBridgeStateLock();
	~ScopedBridgeStateLock();
	ScopedBridgeStateLock(const ScopedBridgeStateLock &) = delete;
	ScopedBridgeStateLock &operator=(const ScopedBridgeStateLock &) = delete;
};

// Lets go of every ScopedBridgeStateLock this thread holds and takes them back at the end of the scope. For long
// waits of the engine thread during which it leaves the game state alone (play_movie: the Lazarus scene starts
// inside GameLogic(), and Godot's reads would stand still until it ends).
class ScopedBridgeStateRelease {
public:
	ScopedBridgeStateRelease();
	~ScopedBridgeStateRelease();
	ScopedBridgeStateRelease(const ScopedBridgeStateRelease &) = delete;
	ScopedBridgeStateRelease &operator=(const ScopedBridgeStateRelease &) = delete;

private:
	int depth_;
};

// For the engine thread's last steps (diablo_quit): lets go of every ScopedBridgeStateLock it holds, for good. The
// thread ends without unwinding its stack, so a lock left behind would stop Godot's next read forever.
void AbandonBridgeStateLocks();

// Keeps g_D1LevelTransitioning true across nested load/transition scopes (e.g.
// LoadGameLevel inside LoadGame inside ShowProgress) and waits for any active
// bridge reader to exit before teardown/rebuild begins.
class ScopedLevelTransitionGuard {
public:
	ScopedLevelTransitionGuard();
	~ScopedLevelTransitionGuard();
	ScopedLevelTransitionGuard(const ScopedLevelTransitionGuard &) = delete;
	ScopedLevelTransitionGuard &operator=(const ScopedLevelTransitionGuard &) = delete;
};

/**
 * What the loading screen shows (plan item 100): the kind of level a load is heading for, and its quest level (0 none).
 * type: -1 no load runs, -2 one runs but a saved game has not said yet where it goes on. ShowProgress and LoadGame set it;
 * it is one atomic value, so it is read without the lock, also while the engine loads.
 */
struct D1LoadingLevel {
	int type;
	int questLevel;
};
void SetBridgeLoadingLevel(D1LoadingLevel to);
D1LoadingLevel GetBridgeLoadingLevel();

struct D1EngineData {
	uint32_t frameId = 0;
	int width = 2560;
	int height = 1440;
	int playerTileX = 25;
	int playerTileY = 25;
	float playerNormX = 0.5f;
	float playerNormY = 0.52f;
	int playerHp = 100;
	int playerMaxHp = 100;
	int playerMana = 50;
	int playerMaxMana = 50;
	// HP/mana are stored in 64ths internally. The display values above are raw >> 6, which throws
	// away the remainder; a native mirror that predicts gains must see the raw values or it will
	// be off by one display unit whenever the remainder is non-zero.
	int playerHpRaw = 6400;
	int playerMaxHpRaw = 6400;
	int playerHeldLife = 0; // points of life that a Warlock's demons lock (plan item 105)
	int playerManaRaw = 3200;
	int playerMaxManaRaw = 3200;
	uint32_t playerIFlags = 0;   // accumulated ItemSpecialEffect flags from equipment
	int playerGold = 0;
	int playerClass = 0;
	int currentLevel = 0;
	int dungeonType = 0;
	bool leftPanelOpen = false;
	bool rightPanelOpen = false;
	bool isGameRunning = false;
	int playerLevel = 1;
	int playerExp = 0;
	int playerNextExp = 0;
	int playerSpell = 0;
	int playerSpellType = 0;
	int beltTypes[8] = { 0 };
	int beltCounts[8] = { 0 };
	char beltNames[8][64] = { { 0 } };
	int leftPanelX = 0;
	int leftPanelY = 0;
	int leftPanelW = 320;
	int leftPanelH = 352;
	int rightPanelX = 0;
	int rightPanelY = 0;
	int rightPanelW = 320;
	int rightPanelH = 352;
	bool isSpeedbookOpen = false;
	int speedbookX = 0;
	int speedbookY = 0;
	int speedbookW = 0;
	int speedbookH = 0;
	bool hasHoverInfo = false;
	char hoverItemName[128] = { 0 };
	char hoverItemStats[512] = { 0 };
	int hoverItemQuality = 0;
	bool isInventoryHover = false;
	bool isMonsterHover = false;
	bool isModalActive = false;
	bool isTextInputActive = false;
	bool isPlayerDead = false;
	int hoverMouseX = 0;
	int hoverMouseY = 0;
	int zoomMode = 2; // 0=1.0x, 1=1.5x, 2=2.0x, 3=2.5x, 4=3.0x
};

struct AvailableSpellItem {
	int id = 0;
	int type = 0;
	char name[64] = { 0 };
	int manaCost = 0;
	int lifeCost = 0; // whole points; what a Warlock pays instead
	char hotkey[16] = { 0 };
};

extern D1EngineData g_D1EngineData;
bool IsTextInputActiveLive();
bool IsPlayerDeadLive();
std::vector<uint8_t> GetSpellIconRgba(int spellId, int spellType);
std::vector<AvailableSpellItem> GetAvailableSpells();
void SelectSpell(int spellId, int spellType);
struct BeltItemData {
	int slot = 0;
	int type = 0;
	int count = 0;
	char name[64] = { 0 };
};

std::vector<BeltItemData> GetBeltItemsLive();

void UseBeltSlot(int slotIndex);
void ClickBeltSlot(int slotIndex);

struct D1PotionSummary {
	int hpCount = 0;
	int hpBestType = 0; // 0=None, 1=Full Heal, 2=Heal, 3=Scroll of Heal
	int manaCount = 0;
	int manaBestType = 0; // 0=None, 1=Full Mana, 2=Mana
	int rejuvCount = 0;
	int rejuvBestType = 0; // 0=None, 1=Full Rejuv, 2=Rejuv
};

struct D1TownPortalSummary {
	bool hasSpell = false;
	int spellManaCost = 0;
	bool canCastSpell = false;
	int scrollCount = 0;
	int chargeCount = 0;
	int bestMode = 0; // 0=None, 1=Spell, 2=Scroll, 3=Charges
};

struct D1TargetMonsterSummary {
	bool hasTarget = false;
	bool isHovered = false;
	int monsterId = -1;
	char name[64] = { 0 };
	int hp = 0;
	int maxHp = 0;
	int mode = 0;
	bool isUnique = false;
	bool isChampion = false;
	bool isOwn = false; // fights for the Warlock
	int monsterClass = 0; // 0=Animal/Beast, 1=Demon, 2=Undead
	char classText[32] = { 0 };
	char resistText[64] = { 0 };
	char immuneText[64] = { 0 };
	int killCount = 0;
};

D1PotionSummary GetPotionSummary();
void UseSmartPotion(int category);
D1TownPortalSummary GetTownPortalSummary();
void UseSmartTownPortal();
D1TargetMonsterSummary GetTargetMonsterSummary(int targetId = -1);
/**
 * The fifth quick place is the spell of the right mouse button, on a PC and on the phone's fifth button (owner, 2026-12-28): the
 * readied spell of 1996, which the save keeps. The other places are the spell hotkeys.
 */
constexpr int RightButtonPlace = 4;
void BindSpellHotkey(int spellId, int spellType, int slotIdx);
void QuickCastHotkey(int slotIdx);
void UseCursorOnItem(int container, int index);
/** The touch controls' cast from a quick-cast slot: at `cell`, or at the nearest enemy when that is null. */
void CastHotkeyAt(int slotIdx, const Point *cell);
void CastFromBar(int slotIdx);

void ExportGodotFrame(const host::PixelBuffer *surface);
void PollGodotBridgeInput();
void CleanupGodotBridge();

// High-level game actions dispatched from the Godot layer. These MUST run on the DevilutionX
// ENGINE thread (drained here each frame), never directly from Godot's main thread: calling them
// inline mutates engine state and can trigger a full RenderPresent() cycle, which races with the
// engine thread's own rendering and corrupts SDL/heap state ("malloc(): unsorted double linked list
// corrupted"). See CODEBASE_DOCUMENTATION.md "Bridge Thread-Safety" section.
enum class D1BridgeActionType : int {
	ActivateModal = 0,
	SelectModal = 1,
	UseBeltSlot = 2,
	ClickBeltSlot = 3,
	// 4 is free (it hid the 1996 panel until 2026-12-22)
	DismissQText = 5,
	SelectSpell = 6,
	AddAttributePoint = 7,
	ToggleCharacterSheet = 8,
	SelectQuest = 9,
	ToggleQuestLog = 10,
	ToggleInventory = 11,
	ClickInventorySlot = 12,
	UseInventorySlot = 13,
	// Options-menu settings (Music/Sound volume, Gamma, Speed/tick-rate). Applied on the
	// engine thread so they never race RenderPresent()/SDL state from Godot's main thread.
	SetMusicVolume = 14,
	SetSoundVolume = 15,
	SetGamma = 16,
	SetSpeed = 17,
	// Stash actions
	CloseStash = 18,
	StashChangePage = 19,
	StashSetPage = 20,
	ClickStashSlot = 21,
	StashWithdrawGold = 22,
	// Spellbook actions
	ToggleSpellBook = 23,
	SetSpellBookPage = 24,
	SelectSpellBookEntry = 25,
	// Zoom-scaled vision radius
	SetZoomVisionRadius = 26,
	// Smart Potion & Spell Binding actions
	UseSmartPotion = 27,
	BindSpellHotkey = 28,
	QuickCastHotkey = 29,
	UseSmartTownPortal = 30,
	SetActiveUiPanel = 31,
	CloseAllUiPanels = 32,
	CancelTargetingCursor = 33,
	InteractWithItem = 34,
	InteractWithObject = 35,
	InteractWithMonster = 36,
	WalkToTile = 37,
	// R-5: left (0 none, 1 character, 2 quest log, 3 spellbook, 4 stash) and right (0 none, 1 inventory)
	// panels set independently; both can be open at once (Godot draws them).
	SetUiPanels = 38,
	// Dev only (_DEBUG build, gated by D1DE_DEV_WARP=1 in the extension): the engine's own `goto {level}`
	// debug command, so a capture or soak can reach any dungeon level. arg1 = level (0 = Town).
	DevWarpToLevel = 39,
	// R-5b: the gold split / withdraw dialogs. While they are open the engine keeps the NumberInputState
	// (max, value buffer) but does not draw them or take the keyboard; Godot draws the dialog and sends
	// the digits, the confirm and the cancel through these actions.
	GoldDialogSetValue = 40,
	GoldDialogConfirm = 41,
	GoldDialogCancel = 42,
	GoldDialogOpenWithdraw = 43,
	// Dev only (_DEBUG build, gated by D1DE_DEV_WARP=1 like DevWarpToLevel): one of the engine's own debug commands
	// for captures of quest maps (2026-12-13). arg1 = command (1 questmap, 2 givequest, 3 restart, 4 god), arg2 = its number.
	DevDebugCommand = 44,
	// Plan item 63: hold the game logic (GameLogic() skips its turn: no player, monster or missile step) while
	// Godot's Loading screen covers the Remake build after a level load. arg1 = 1 hold, 0 release. Single player
	// only; a hold older than BRIDGE_GAME_LOGIC_HOLD_MAX_MS releases itself, so a lost release cannot freeze the game.
	HoldGameLogic = 45,
	// Dev only (_DEBUG build, gated by D1DE_DEV_WARP=1 in the extension): save the running single-player game as a
	// NEW slot with the hero renamed `<name>_<suffix>` (pfile_dev_save_hero_copy). arg1 = target slot, arg2 = suffix.
	// Never overwrites a slot. Result: GetBridgeDevSaveHeroStatus(). Used by CAPTURE_MODE=clone_heroes.
	DevSaveHeroCopy = 46,
	// Dev only (same gate): the game menu's Load Game, but from slot arg1 (gSaveNumber = arg1, then
	// gamemenu_load_game). Lets one launch load and check every clone. Refused (no-op) if the slot file is missing.
	DevLoadSaveSlot = 47,
	// A shop list shows four items: move it by arg1 items (negative: back).
	ScrollStore = 48,
	// Touch controls (plan item 88, controls/plrctrls.cpp). SetTouchControls: arg1 = 1 on. TouchMain: arg1 = 1 pressed, 0 let go.
	// CastAtNearest: arg1 = quick-cast slot. CastAtCell: arg1 = slot, arg2/arg3 = cell. TalkToTowner: arg1 = towner.
	SetTouchControls = 49,
	TouchMain = 50,
	CastAtNearest = 51,
	CastAtCell = 52,
	TalkToTowner = 53,
	// Items without a pointer (plan item 88, controls/touch_items.h). Containers: 0 body, 1 bag, 2 belt, 3 stash.
	// EquipItem: arg1 = cell, arg2 = body place or -1. TakeOff: arg1 = body place. DropItem: arg1 = container, arg2 = index.
	// MoveItem: arg1/arg2 = from, arg3/arg4 = to (-1: first free place). StowHeldItem: arg1 = 1 on the floor.
	EquipItem = 54,
	TakeOff = 55,
	DropItem = 56,
	MoveItem = 57,
	StowHeldItem = 58,
	// The open shop list (stores.h, DealWithStoreItem): arg1 = row of the whole list.
	StoreDealItem = 59,
	// A scroll or skill that waits for a target gets it (controls/plrctrls.h, TouchCursor): arg1/arg2 = cell.
	UseCursorAt = 60,
	// The same for a choice among his things (identify, repair, recharge, oil): arg1 = container, arg2 = index.
	UseCursorOnItem = 61,
	// A phone takes the app away (leave_save.h). arg1 = the number of the request.
	SaveOnLeave = 62,
	// Dev only (_DEBUG build, gated by D1DE_DEV_WARP=1 in the extension): DumpClassRules() (engine/dev_class_rules.hpp).
	DevClassRules = 63,
	// The keyboard as Godot's key list has it (scripts/key_map.gd). RunKeyAction: arg1 = the action's place in the engine's own
	// list (KeymapperOptions::IndexOf), arg2 = 1 pressed, 0 let go. SetHostKeys: arg1 = 1, the engine's own list is out of use.
	RunKeyAction = 64,
	SetHostKeys = 65,
	// The item on the floor whose name the mouse is on (arg1, -1 = none): only Godot knows where it draws the names.
	SetItemLabelUnderMouse = 66,
	// The list of the checkpoints (checkpoints.hpp). TravelToCheckpoint: arg1 = level, 0 Town. CloseCheckpointList: he stays.
	TravelToCheckpoint = 67,
	CloseCheckpointList = 68,
	// A click on a skill's picture on the PC's bar: the pointer is there, so it goes at the nearest enemy. arg1 = the place, as for CastAtNearest.
	CastFromBar = 69,
	// P-1 staging shadow: Godot submits its replica's next-step plan direction for a monster;
	// the drain arms it per-monster and AiPlanWalk only VALIDATES + COUNTS it in this slice
	// (no consumption - the engine's FindPath+RandomWalk still decides the step).
	StagePlanStep = 70
};

void PushBridgeAction(D1BridgeActionType type, int arg1 = 0, int arg2 = 0, int arg3 = 0, int arg4 = 0);
void BridgeInteractWithItem(int itemId, int tileX = -1, int tileY = -1);
void BridgeInteractWithObject(int objectId, int tileX = -1, int tileY = -1);
void BridgeInteractWithMonster(int monsterId);
void BridgeWalkToTile(int tileX, int tileY);
// Queues DevWarpToLevel. Returns false (and queues nothing) in a build without _DEBUG.
bool BridgeDevWarpToLevel(int level);
// Queues DevSaveHeroCopy and resets the status to 0. Returns false (and queues nothing) in a build without _DEBUG.
bool BridgeDevSaveHeroCopy(int targetSlot, int suffix);
// 0 = queued / not run yet, 1 = saved and read back, negative = refused or failed (pfile_dev_save_hero_copy).
int GetBridgeDevSaveHeroStatus();
// Queues DevLoadSaveSlot. Returns false (and queues nothing) in a build without _DEBUG.
bool BridgeDevLoadSaveSlot(int slot);
// Queues DevClassRules on the first call; "" until the engine thread has answered, and in a build without _DEBUG.
std::string BridgeDevClassRules();
// Queues DevDebugCommand (1 `questmap N`, 2 `givequest N`, 3 `restart N`, 4 `god`, 5 the Lazarus scene,
// 6 screen message number N, 7 a player line, 8 Griswold's menu, 9 a bag full of gold). False in a build without _DEBUG.
bool BridgeDevDebugCommand(int command, int arg);
// Plan item 63: queue a game-logic hold (true) or its release (false); IsBridgeGameLogicHeld() is what GameLogic() asks
// (engine thread), also readable from Godot (an atomic, no engine memory).
constexpr uint32_t BRIDGE_GAME_LOGIC_HOLD_MAX_MS = 20000;
void BridgeSetGameLogicHold(bool hold);
bool IsBridgeGameLogicHeld();

// Read-only parity helpers: LCG state captured at the moment the last queued job was executed
// on the engine thread, and that job's type. Safe to call from Godot's main thread (atomics).
uint32_t GetLastBridgeActionSeed();
uint32_t GetLastBridgeActionEndSeed();
int GetLastBridgeActionType();
uint64_t GetLastBridgeActionSeq();

// Tick-boundary RNG observability (C-RNG-1, read-only): the LCG state at the start of the
// last completed GameLogic tick and after its CountGameTick, plus the tick number, published
// atomically by the engine thread (same pattern as the job seeds above). The Godot side can
// count LCG steps per tick from the pair and check whether the tick-boundary stream is
// reproducible natively. GameLogic() holds the bridge lock for the whole tick, so these are
// captured on the engine thread at the tick boundaries; reading them needs no lock.
// A Godot-staged monster plan decision (P-1 staging shadow, read-only measurement): the
// replica's predicted first step for the monster's NEXT plan, with the state it was
// computed against (from tile, goal tile, decision tick) for revalidation at AiPlanWalk.
struct D1StagedPlanStep {
	int32_t monsterId = -1;
	int32_t fromX = 0;
	int32_t fromY = 0;
	int32_t dirDx = 0;
	int32_t dirDy = 0;
	int32_t planTick = 0;
	int32_t goalX = 0;
	int32_t goalY = 0;
};

// Staging-shadow counters (P-1 phase 1): per-process totals, incremented on the engine
// thread at the drain (submitted) and at AiPlanWalk (outcomes / no_staged).
struct D1StagedPlanStats {
	uint64_t submitted = 0;
	uint64_t wouldAccept = 0;
	uint64_t discardExpired = 0;
	uint64_t discardFromMismatch = 0;
	uint64_t discardGoalMismatch = 0;
	uint64_t discardNotStand = 0;
	uint64_t discardNotAccessible = 0;
	uint64_t noStaged = 0;
};
void PushStagedPlanStep(const D1StagedPlanStep &step);
// Engine-thread staging store: takes (and disarms) the staged decision for a monster.
bool TakeStagedPlanStep(int monsterId, D1StagedPlanStep &out);
// Outcome codes: 0 wouldAccept, 1 expired, 2 fromMismatch, 3 goalMismatch, 4 notStand, 5 notAccessible.
void CountStagedPlanOutcome(int outcome);
void CountStagedPlanNoStaged();
D1StagedPlanStats GetStagedPlanStats();

struct D1TickRngPair {
	uint32_t tick = 0;
	uint32_t startSeed = 0;
	uint32_t endSeed = 0;
	bool valid = false;
};
void CaptureTickStartRng();
void PublishTickEndRng();
D1TickRngPair GetLastTickRngPair();

// --- Native item-use authority (Task 2 Step 5) ---------------------------------------------
// The Godot logic layer (godot_d1_3d/scripts/logic/d1_item_logic.gd) mirrors UseItem() and can
// decide what a consumable does. For the deterministic slice - full potions and elixirs, the
// effects that contain NO RNG draw - that decision is handed to the engine: the payload travels
// INSIDE the queued action, and UseItem() applies it instead of running its own switch.
// Anything RNG-dependent (partial heal / partial mana / rejuv) stays with the engine, because the
// native layer cannot know the engine's LCG state before the action is drained.
//
// Carrying the payload with the job (instead of arming a global) leaves no window where a stale
// decision could be consumed by a different action. The misc id is a guard: if the engine ends up
// using another item, the decision is dropped, the vanilla path runs, and the fallback counter
// increments so the caller can hand the subsystem back to C++.
struct D1NativeItemEffect {
	int miscId = -1;   // item_misc_id this decision was computed for
	// hp/mana: 0 = untouched, 1 = full restore, 2 = add delta (clamped to max, base follows)
	int hpMode = 0;
	int hpDelta = 0;
	int manaMode = 0;
	int manaDelta = 0;
	// attribute deltas, applied through ModifyPlr* so the caps and CalcPlrInv stay intact
	int str = 0;
	int mag = 0;
	int dex = 0;
	int vit = 0;
};

// Queue an action that carries a native decision. Same thread rules as PushBridgeAction.
void PushBridgeActionWithNativeEffect(D1BridgeActionType type, int arg1, const D1NativeItemEffect &fx,
    int arg2 = 0, int arg3 = 0, int arg4 = 0);

// Engine-thread only (called from UseItem). Consumes the decision armed for `miscId`.
// Returns false when the engine must decide itself; a decision armed for a DIFFERENT item is
// dropped and counted as a fallback.
bool ConsumeNativeItemEffect(int miscId, D1NativeItemEffect &out);
// How many times a native decision was dropped because it did not match the item the engine used.
int GetNativeItemFallbacks();

void SetActiveUiPanel(int panel);
void CloseAllUiPanels();
int GetActiveUiPanel();
int GetBridgeSetLevelNum();
// R-5 two-panel layout. SetUiPanels runs on the engine thread (queued action); GetUiPanels reads under the
// bridge lock and returns 0/0 while unsafe.
void SetUiPanels(int left, int right);
void GetUiPanels(int &left, int &right);
// R-5 HUD change keys: FNV-1a 64 over [0] backpack + equipment + gold, [1] belt, [2] character stats,
// [3] spellbook, [4] quests, [5] stash (page items, gold, page). Empty while the bridge is not safe to read.
std::vector<int64_t> GetHudStateHashes();

// The player's desktop, from Godot, before StartDevilutionXThread(): "Fit to Screen" works out the engine's screen
// size from it. 0x0 = no display (headless), which leaves the size from diablo.ini.
void SetBridgeDesktopMode(int width, int height, int refreshRate);
void StartDevilutionXThread(const char *basePath);
// Headless tool run (plan item 87): starts the engine thread with extra command-line flags such as
// --remaster-assets, after which the engine quits by itself. False when the engine thread already runs.
bool StartDevilutionXToolRun(const char *basePath, const std::vector<std::string> &extraArgs);
// The status the last engine run ended with (diablo_quit() or DiabloMain's return); -1 while it runs or before any.
int GetDevilutionXExitStatus();
// An error for the player, "title\n\ntext", once; empty when there is none. After most of them the engine quits.
std::string TakeBridgeFatalError();
void PushDevilutionXInput(uint32_t type, uint32_t code, uint32_t state, int32_t x, int32_t y);
bool CopyD1FrameBytes(uint8_t *dest, size_t maxBytes, uint32_t *outFrameId, int *outW, int *outH);
void CopyD1DungeonGrid(int32_t *dest, size_t maxTiles);

extern std::atomic<bool> g_D1EngineQuitRequested;
extern std::atomic<bool> g_DiabloThreadRunning;
extern std::atomic<int> g_DevilutionXExitStatus;
bool IsDevilutionXRunning();
// True from the start of a video (movie.cpp) to its end, with or without sound. Atomic, so it needs no lock.
bool IsBridgeVideoPlaying();
bool IsDevilutionXQuitRequested();
void RequestDevilutionXQuit();
bool IsGameRunningLive();

// Native Godot Audio Interception
struct D1AudioEvent {
	enum Type : uint32_t {
		MUSIC_PLAY = 1,
		MUSIC_STOP = 2,
		SFX_PLAY = 3,
		STREAM_PLAY = 4,
		STREAM_STOP = 5,
	} type;
	char path[128];
	int32_t volume;
	int32_t pan;
	int32_t tileX;
	int32_t tileY;
	bool hasPos;
	bool mayOverlap; // false: silent while the same sound still plays (monsters, words, menus), as in 1996
};

void PushDevilutionXAudioEvent(D1AudioEvent::Type type, const char *path, int32_t volume = 0, int32_t pan = 0, int32_t tileX = 0, int32_t tileY = 0, bool hasPos = false, bool mayOverlap = true);
size_t PopDevilutionXAudioEvents(D1AudioEvent *outEvents, size_t maxEvents);

// The sound of a cutscene (storm_svid.cpp). The engine thread begins, pushes into the ring and ends; Godot pops.
host::PcmRing &GetVideoPcmRing();
void BeginVideoAudio(int sampleRate, int channels);
void EndVideoAudio();
bool IsVideoAudioActive();
// Counts the videos with sound, so that Godot notices a new one that follows without a pause.
int GetVideoAudioId();
std::vector<uint8_t> LoadDevilutionXAsset(const char *path);

// Native Godot 3D Lighting & Shadows
struct D1EngineLight {
	float normX = 0.5f;
	float normY = 0.5f;
	float radius = 5.0f;
	int type = 0; // 0: Player Torch, 1: Wall Torch / Brazier, 2: Missile / Spell, 3: Monster / Ambient
	int tileX = 0;
	int tileY = 0;
};

struct D1WallOccluder {
	float normX = 0.0f;
	float normY = 0.0f;
};

// Native Godot 3D GPUParticles Visual Events
struct D1VisualEvent {
	uint32_t type = 0; // 1: Blood Splatter, 2: Bone Shards, 3: Fireball Explosion, 4: Hit Sparks
	float normX = 0.5f;
	float normY = 0.5f;
	int tileX = 0;
	int tileY = 0;
	float dirX = 0.0f;
	float dirY = -1.0f;
	float intensity = 1.0f;
};

void PushVisualEvent(uint32_t type, Point tile, Displacement offset, Direction dir, float intensity = 1.0f);
std::vector<D1EngineLight> GetActiveEngineLights();
std::vector<D1WallOccluder> GetActiveWallOccluders();
std::vector<D1VisualEvent> DrainVisualEvents();

// Native Godot 3D Combat Events & Floating Combat Text (Task 5.2)
enum class D1CombatEventType : uint32_t {
	DamageToMonster = 1,
	DamageToPlayer = 2,
	MonsterDeath = 3,
	PlayerDeath = 4,
	PlayerBlock = 5,
	CombatMiss = 6,
	PlayerLevelUp = 7
};

struct D1CombatEvent {
	uint32_t type = 0;
	int32_t sourceId = -1;
	int32_t targetId = -1;
	int32_t tileX = 0;
	int32_t tileY = 0;
	int32_t damage = 0;
	// The raw (64ths) damage as applied, for the Godot combat mirror: damage and targetHp are
	// display values (>> 6), and the remainder lost there is exactly what the mirror needs to
	// reproduce targetHp bit-exactly. Read-only exposure (P3-2 raw slice); the engine still decides.
	int32_t damageRaw = 0;
	// The target's raw (64ths) HP before this hit, as read at the push site. Monster rows cannot
	// supply it exactly: ProcessMonsters regenerates HP every tick, so a row snapshot is already
	// stale by the time its next hit lands. The event's own pre-hit value keeps the mirror's
	// post-hit arithmetic bit-exact regardless of regeneration between hits. Read-only (P3-2 raw slice).
	int32_t targetHpRaw = -1;
	int32_t targetHp = 0;
	int32_t targetMaxHp = 0;
	int32_t damageType = 0;
	bool isCrit = false;
	int32_t expGained = 0;
	int32_t newLevel = 0;
	// Tick number (GetGameTick) at the push site: lets the Godot side attribute this event's
	// rolls to a specific engine tick (C-RNG-1 measurement, read-only).
	uint32_t tick = 0;
};

void PushCombatEvent(const D1CombatEvent &event);
std::vector<D1CombatEvent> DrainCombatEvents();
void SetNextHitIsCrit(bool isCrit);
bool GetAndClearNextHitIsCrit();

struct D1ItemIconRgba {
	int width = 0;
	int height = 0;
	std::vector<uint8_t> rgba;
};
D1ItemIconRgba GetBeltItemIconRgba(int slotIndex);

// Native Godot Diablo IV Character Sheet & Quest Log
struct D1CharacterInfo {
	char name[32] = { 0 };
	int playerClass = 0;
	int level = 1;
	int exp = 0;
	int nextExp = 0;
	int gold = 0;

	int strBase = 0;
	int strNow = 0;
	int strMax = 0;

	int magBase = 0;
	int magNow = 0;
	int magMax = 0;

	int dexBase = 0;
	int dexNow = 0;
	int dexMax = 0;

	int vitBase = 0;
	int vitNow = 0;
	int vitMax = 0;

	int statPts = 0;

	int hp = 0;
	int maxHp = 0;
	int mana = 0;
	int maxMana = 0;

	int armor = 0;
	int toHit = 0;
	int dmgMin = 0;
	int dmgMax = 0;

	int resMagic = 0;
	int resFire = 0;
	int resLightning = 0;
};

D1CharacterInfo GetCharacterInfo();

/** One that he has bound, for the character sheet (plan item 116). */
struct D1BoundDemon {
	std::string name;
	int hp = 0;
	int maxHp = 0;
};

/** What a Warlock's demons are and hold (plan item 105). `here` is false for the other classes. */
struct D1PactState {
	bool here = false;
	int heldLife = 0; // whole points, as the HUD shows life
	int fullMaxLife = 0;
	int limit = 0; // bound at once, at most
	std::vector<int> bound;
	std::vector<int> bindable;
	int demonId = -1;
	int demonStage = 0;
	int demonHp = 0;
	int demonMaxHp = 0;
	std::string demonName;
	bool demonAlive = false; // in Town it waits outside: alive, but demonId is -1
	int demonToHit = 0;
	int demonMinDamage = 0;
	int demonMaxDamage = 0;
	int demonArmor = 0;
	std::vector<D1BoundDemon> boundOnes; // in the order of `bound`
	int waiting = 0; // bound ones on other levels
	int fury = 0; // Demonic Fury: ticks left
	bool furyOnHim = false; // and on himself: he holds a flail
};
D1PactState GetPactState();
void AddAttributePoint(int attrIdx);
bool IsCharacterSheetOpen();
void ToggleCharacterSheet();

struct D1QuestEntry {
	int idx = 0;
	char name[64] = { 0 };
	bool isFinished = false;
	int level = 0;
};

std::vector<D1QuestEntry> GetQuestsInfo();
void SelectQuest(int questIdx);
bool IsQuestLogOpen();
void ToggleQuestLog();

bool IsInventoryOpen();
void ToggleInventory();

// Native Godot Diablo IV Inventory
struct D1InvItemData {
	int slotId = 0; // 0..6 for equipment (SLOTXY_HEAD..SLOTXY_CHEST), or 0..39 for backpack index
	int type = 0;
	int miscId = 0; // item_misc_id, needed by the native logic layer (D1ItemLogic)
	int spellId = 0; // the spell of a scroll, book or staff
	int curs = 0;
	int cursId = 0;
	int quality = 0; // 0=normal, 1=magic, 2=unique
	char name[64] = { 0 };
	std::string stats;
	std::vector<std::string> powers; // those lines of `stats` that its prefix, suffix or unique nature adds
	std::vector<std::string> classLines; // and those that say what it does for this hero alone (a Warlock's flail)
	int cellX = 0;
	int cellY = 0;
	int cellW = 1;
	int cellH = 1;
	bool canUse = true;
	bool needsMet = true;  // his attributes are enough; what else is in the way says `refused`, a line of `stats`
	std::string refused;
	bool isIdentified = true;
	int durability = 0;
	int maxDurability = 0;
	int value = 0;
	int invListIndex = -1;
	int minDam = 0;
	int maxDam = 0;
	int armor = 0;
	const char *place = ""; // where it is worn: hand, hands, body, head, ring, neck
};

std::vector<D1InvItemData> GetPlayerEquipmentData();
std::vector<D1InvItemData> GetPlayerBackpackData();
// The eight belt places as item data; an empty place has type -1 (ItemType::None).
std::vector<D1InvItemData> GetPlayerBeltData();
// What became of the last action on an item: seq grows by one with each; answer is empty when it was done.
struct D1ItemAnswer {
	int seq = 0;
	const char *answer = "";
};
D1ItemAnswer GetItemAnswer();
// Leaving the app (leave_save.h): asks for the save, returns its number; the answer comes when `seq` has reached it.
int BridgeSaveOnLeave();
D1ItemAnswer GetLeaveSave();
/** Only in the hero choice. */
bool BridgeTakeBackLeaveCopy(uint32_t saveNumber);
/** The same for these (hero_file.h): a hero out as a file, one looked at, and he taken in. */
std::string BridgeReadHeroFile(uint32_t saveNumber);
HeroFile BridgeLookAtHeroFile(const std::string &bytes);
int BridgeTakeHeroFile(int over);
D1InvItemData GetPlayerHoldItemData();
bool HasHeldItem();
bool DropHeldItem();
int GetPlayerGold();
D1ItemIconRgba GetItemSpriteRgba(int cursId);
void ClickInventorySlot(int slotType, int slotIdx, bool isShift = false, bool isCtrl = false);
void UseInventorySlot(int slotType, int slotIdx);
void CancelTargetingCursor();
int GetCurrentCursorId();
/** The spell of the scroll that waits for a place or a monster (CURSOR_TELEPORT), or -1. */
int GetCursorSpell();
uint32_t GetInventoryVersion();

// Equipment Durability Damage Warning Indicators
struct D1DurabilityWarning {
	int slotId = 0;       // 0=Head, 6=Chest, 4=HandLeft, 5=HandRight
	int iconIdx = 0;      // 0=Shield, 1=Sword, 2=Chest, 3=Head, 4=Mace, 5=Axe, 6=Bow, 7=Staff
	int cursId = 0;       // its picture, as in the bag
	int frameIdx = 0;     // 0..7 for Red, 8..15 for Gold
	int durability = 0;
	int maxDurability = 0;
	int status = 0;       // 1 = Gold Warning (<=5), 2 = Red Critical/Broken (<=2)
	char name[64] = { 0 };
};

std::vector<D1DurabilityWarning> GetPlayerDurabilityWarnings();
D1ItemIconRgba GetDurabilityIconRgba(int frameIdx);
D1ItemIconRgba GetDurabilityCompositeIconRgba(int iconIdx, int durability);

// Native Godot 3D Sandbox & Spatial Entity Tracking
struct D1MonsterEntityData {
	int id = 0;
	char name[64] = { 0 };
	int type = 0;
	float posX = 0.0f;
	float posY = 0.0f;
	int dir = 0;
	int hp = 0;
	// Raw hitPoints in 64ths, mirroring the hero's playerHpRaw: the combat mirror chains raw HP
	// between events and needs the remainder the display hp (>> 6) drops. Read-only (P3-2 raw slice).
	int hpRaw = 0;
	int maxHp = 0;
	bool isAlive = true;
	bool isWalking = false;
	int mode = 0;
	int animFrame = 0;
	bool isVisible = true;
	bool isOwn = false; // fights for a player: a Golem, a Warlock's demon
	char action[16] = { 0 };
	float hpPct = 1.0f;
	// Discrete engine tile (position.tile), unlike the interpolated render posX/posY. Read-only.
	int tileX = -1;
	int tileY = -1;
	// The monster's current enemyPosition, exposed for the Godot pathfinding mirror (P3-4 slice 2).
	// Validity: the monster is active (activeForTicks > 0 — before its first UpdateEnemy scan it
	// carries NO_ENEMY-less ability flags and the (0,0) spawn default in enemyPosition, which must
	// not be judged) and has an enemy (!(flags & MFLAG_NO_ENEMY), set by UpdateEnemy every tick
	// before the monster acts). targetX/targetY are -1 when hasTarget is false. Read-only.
	int targetX = -1;
	int targetY = -1;
	bool hasTarget = false;
	// MonsterGoal (monster.h: None=0, Normal=1, Retreat=2, Healing=3, Move=4, Attack=5,
	// Inquiring=6, Talking=7): AiPlanPath only ever executes FindPath plans for Normal/Move/
	// Attack, so the mirror scopes its judging to those goals. Read-only (P3-4 slice 2b).
	int goal = 0;
	// Last AiPlanWalk execution (P3-4 slice 2c): the direction RandomWalk actually walked
	// (jitter already applied), its jitter flag, the plan start tile, the plan tick (identity:
	// each plan can be judged at most once) and the plan age in game ticks at read time (-1
	// when planValid is false). planFrom/planAge are -1 when invalid. Read-only.
	bool planValid = false;
	int planFromX = -1;
	int planFromY = -1;
	int planDirX = 0;
	int planDirY = 0;
	bool planJitter = false;
	int planAge = -1;
	uint32_t planTick = 0;
	// Game tick at read time, so the mirror can age a plan it saw in an earlier row (the
	// current row may already carry the next plan). Read-only (P3-4 slice 2c).
	uint32_t tickNow = 0;
};

struct D1PlayerEntityData {
	float posX = 0.0f;
	float posY = 0.0f;
	int tileX = 0;
	int tileY = 0;
	int dir = 0;
	bool isWalking = false;
	int mode = 0;
	int animFrame = 0;
	char action[16] = { 0 };
	int hp = 0;
	int maxHp = 0;
	int mana = 0;
	int maxMana = 0;
	int playerClass = 0;
	char name[32] = { 0 };
	// Animation timing (Remake heroes): action_frame is _pAFNum (attack/ranged) or _pSFNum (spell), else 0.
	int numFrames = 0;
	int ticksPerFrame = 0;
	int tickInFrame = 0;
	int actionFrame = 0;
	int gfxNum = 0;
	// Hand items: type -1 / idx -1 when the slot is empty.
	int handLType = -1;
	int handLIdx = -1;
	bool handL2h = false;
	int handRType = -1;
	int handRIdx = -1;
	bool handR2h = false;
};

D1PlayerEntityData GetPlayerEntityData();
std::vector<D1MonsterEntityData> GetActiveMonstersData();

/** How many times the game's logic has run (20 a second): between two steps no object, item or corpse changes. */
uint32_t GetGameTick();
/** The engine thread calls it at the end of every step. */
void CountGameTick();
/** Godot beats it when a frame has read all it wants; the engine thread waits for that (dx.cpp). */
host::FrameBeat &GodotFrames();
std::vector<uint8_t> GetDungeonSolidityGrid();

// Native Godot 3D Billboard Sprite Extraction
struct D1SpriteFrameRgba {
	int width = 0;
	int height = 0;
	int frame = 0;
	int dir = 0;
	std::vector<uint8_t> rgba;
};

D1SpriteFrameRgba GetPlayerSpriteRgba();
D1SpriteFrameRgba GetMonsterSpriteRgba(int monsterId);

// Native Godot 2.5D Dungeon Piece Extraction
struct D1TilePieceRgba {
	int width = 0;
	int height = 0;
	int numRows = 0;
	float gamma = 1.0F; // the Gamma option's exponent that is in the colours
	std::vector<uint8_t> rgba;
};

D1TilePieceRgba GetDungeonPieceRgba(int pieceId);

// Special CELs (Archways, Column Tops, Doorways)
struct D1SpecialCelRgba {
	int width = 0;
	int height = 0;
	float gamma = 1.0F; // as in D1TilePieceRgba
	std::vector<uint8_t> rgba;
};

D1SpecialCelRgba GetSpecialCelRgba(int specialId);
void CopyD1SpecialGrid(int32_t *dest, size_t maxTiles);

// Per-Tile Lighting & Transparency (Fog of War & Room Transparency)
void CopyD1LightGrid(uint8_t *dest, size_t maxTiles);
void CopyD1FlagsGrid(uint8_t *dest, size_t maxTiles);
void CopyD1TransGrid(uint8_t *dest, size_t maxTiles);
void CopyD1TransparencyMask(uint8_t *dest, size_t maxTiles);
std::vector<uint8_t> GetTransList();

// Native Godot 2.5D Dungeon Objects (Torches, Barrels, Chests, Shrines)
struct D1ObjectInfo {
	int id;
	int type;
	int tileX;
	int tileY;
	int animFrame;
	int animTotal;
	bool preFlag;
	bool solid;
	bool selectable;
	int width;
	int height;
	bool isOpen = false;
	bool isBroken = false;
	char category[16] = { 0 };
	// CEL graphic family name for this object type (ObjMasterLoadList[ofindex]);
	// used by the Godot HD sprite provider to locate assets/objects/<graphic>/.
	char graphic[24] = { 0 };
};

struct D1ObjectSpriteRgba {
	int width = 0;
	int height = 0;
	std::vector<uint8_t> rgba;
};

std::vector<D1ObjectInfo> GetActiveObjectsList();

// Level transition triggers (Source/levels/trigs.h). Walking onto one of these tiles is what
// makes the engine change level, so a soak can drive a real transition instead of only ever
// observing the steady state.
struct D1LevelTrigger
{
	int x = 0;
	int y = 0;
	int msg = 0;          // interface_mode (WM_DIABNEXTLVL = 0)
	int targetLevel = 0;  // _tlvl
};

std::vector<D1LevelTrigger> GetLevelTriggers();
D1ObjectSpriteRgba GetObjectSpriteRgba(int objectId);
/** Legacy's checkpoint: a circle of Lazarus' without a star, grey, or its red turned to blue. */
D1ObjectSpriteRgba GetCheckpointPictureRgba(bool isActive);
int GetModalType();
bool IsModalActiveLive();
bool IsAutomapActive();

// Godot native-modal-overlay bridge: active menu items + selection for the
// current D1 modal (pause/gamemenu, dialog/store, death-restart).
struct D1MenuItemInfo {
	std::string text;
	bool enabled = true;
	bool selectable = true;
	int price = 0;
	bool power = false; // a shop's line with what the magic of the item above adds
};
std::vector<D1MenuItemInfo> GetCurrentMenuItems();
int GetCurrentModalSelectionIndex();
int GetBridgeStoreGold();
struct D1StoreGood {
	D1InvItemData item;
	int price = 0;
	bool affordable = false;
	bool worn = false;
};
struct D1StoreGoods {
	const char *kind = ""; // buy, sell, repair, recharge, identify; empty: no list is open
	int deals = 0;
	std::vector<D1StoreGood> goods;
};
D1StoreGoods GetBridgeStoreGoods();
struct D1StoreRev {
	int list = 0;  // which of the engine's lists is open (TalkID), 0: none
	int deals = 0; // made so far
};
D1StoreRev GetBridgeStoreRev();
struct D1StoreAnswer {
	const char *answer = ""; // done, no_money, no_room, nothing
	bool hasItem = false;
	D1InvItemData item;
};
D1StoreAnswer GetBridgeStoreAnswer();
// False when no shop list is open; else its first item shown (from 0) and the last value `first` can take.
bool GetBridgeStorePage(int &first, int &max);
void ActivateModalItem(int index);
void SelectModalItem(int index);
bool IsQTextActive();
std::vector<std::string> GetQTextLines();
std::string GetQTextTitle();
void SetActiveQuestTitle(std::string_view title);
void DismissQText();

// Native Godot Modern Stash Bridge
struct D1StashInfo {
	int page = 0;
	int totalPages = 100;
	int gold = 0;
};
bool IsBridgeStashOpen();
void CloseBridgeStash();
D1StashInfo GetStashInfo();
std::vector<D1InvItemData> GetStashItems();
void StashChangePage(int delta);
void StashSetPage(int page);
void ClickStashSlot(int cellIdx, bool isShift = false, bool isCtrl = false);
void StashWithdrawGold(int amount);

// R-5b: the engine's gold dialogs, drawn by Godot. kind: 0 none, 1 split (drop),
// 2 withdraw. max/value mirror the engine's NumberInputState; confirm/cancel run the engine's own apply
// paths (control_drop_gold / WithdrawGoldKeyPress), so the gold math stays engine-decided (Rule #8).
struct D1GoldDialogInfo {
	bool open = false;
	int kind = 0;
	int max = 0;
	int value = 0;
};
D1GoldDialogInfo GetGoldDialogInfo();
void GoldDialogSetValue(int value);
void GoldDialogConfirm();
void GoldDialogCancel();
void GoldDialogOpenWithdraw();

// Native Godot Modern SpellBook Bridge
struct D1SpellBookEntry {
	int spellId = 0;
	int spellType = 0; // 0: Spell, 1: Skill, 2: Charges
	std::string name;
	std::string typeText;
	int level = 0;
	int mana = 0;
	int life = 0; // whole points; what a Warlock pays instead
	std::string detail;
	std::string note; // what a Warlock's spell does and gives back to him (item 134); a skill says it in `detail`
	bool isEquipped = false;
	bool canCast = true;
};
bool IsSpellBookOpen();
void ToggleSpellBook();
int GetSpellBookPage();
void SetSpellBookPage(int page);
int GetSpellBookPages();
std::vector<D1SpellBookEntry> GetSpellBookEntries();
/** One spell as the hero has it, whatever page the book is open at. type: SpellType. */
D1SpellBookEntry GetSpellInfo(int spellId, int spellType);
void SelectSpellBookEntry(int spellId, int spellType);

/** The map (plan item 147) in its own places, of 2 x 2 cells each; a wall runs along whole numbers. */
struct D1MapWay {
	float x = 0;
	float y = 0;
	int msg = 0; // interface_mode
	int targetLevel = 0;
};

/** What else is worth finding again on the way to Diablo (plan item 153). The numbers are map_marks.gd's. */
enum class D1MapMarkKind {
	Lever,
	PulledLever,
	ClosedGate,  // level 15's pentagram, while Lazarus lives
	StaffStand,  // his staff is still on it
	RedPortal,
	Checkpoint,
	SleepingCheckpoint, // not found yet, but seen
};

struct D1MapMark {
	float x = 0;
	float y = 0;
	D1MapMarkKind kind = D1MapMarkKind::Lever;
};

struct D1MapLevel {
	int level = 0;
	int kind = 0; // dungeon_type
	std::vector<AutomapPlace> places;
	std::vector<std::string> words; // the level's name, the difficulty
	std::vector<D1MapWay> ways;     // the stairs and portals the hero has seen
	std::vector<D1MapMark> marks;   // the same of what else he looks for
};

struct D1MapPlayer {
	float x = 0;
	float y = 0;
	int dir = 0;
	int id = 0;
	bool own = false;
};

struct D1MapState {
	bool there = false;
	bool big = false;
	bool small = false;
	int scale = 50; // 50 to 200
	float middleX = 0; // the big map's middle: the hero, or where the player has moved it
	float middleY = 0;
	std::vector<D1MapPlayer> players;
	std::vector<std::pair<float, float>> items; // near him, while a Search spell shows them
};

/** What changes when he sees more of the level; without places outside a game and between two levels. */
D1MapLevel GetMapLevel();
/** What changes with every frame. */
D1MapState GetMapState();

/** What the touch controls' main button would do now: "attack", "talk", "open", "pickup", "stairs" or "none". */
struct D1TouchTarget {
	const char *kind = "none";
	int tileX = -1;
	int tileY = -1;
};
D1TouchTarget GetTouchTargetInfo();

/** The checkpoint of the level that is shown (checkpoints.hpp); `level` -1 while there is none. */
struct D1Checkpoint {
	int level = -1;
	int tileX = 0;
	int tileY = 0;
	bool isActive = false;
	bool isListOpen = false;
};
D1Checkpoint GetCheckpoint();

struct D1CheckpointWay {
	int level = 0;
	int kind = 0; // dungeon_type
	bool isActive = false;
	bool isHere = false;
};
struct D1CheckpointList {
	std::vector<D1CheckpointWay> ways;
	const char *price = "missing"; // "free", "mana", "life", "charge", "scroll"
	int amount = 0;
	int left = 0;
};
D1CheckpointList GetCheckpointList();

/** Dev only: how the places of many levels came out (DevTryCheckpoints()). */
struct D1CheckpointTrial {
	int levels = 0;
	int without = 0;
	int room[3] = {};
	int covered = 0;
	int crowded = 0;
	int leastSteps = 0;
};
D1CheckpointTrial GetCheckpointTrial();

// Native Godot 2.5D Ground Items & Loot
struct D1ItemInfo {
	int id = 0;
	int tileX = 0;
	int tileY = 0;
	int cursId = 0;
	int quality = 0;
	bool identified = false;
	char name[64] = { 0 };
	int width = 0;
	int height = 0;
	int animFrame = 0;
	char qualityName[16] = { 0 };
	// Rich ARPG Stats (D4 Tooltip)
	int itemType = 0;
	int minDam = 0;
	int maxDam = 0;
	int ac = 0;
	int durability = 0;
	int maxDur = 0;
	int reqStr = 0;
	int reqDex = 0;
	int reqMag = 0;
	int reqVit = 0; // instead of reqMag: a book of Blood Star for a Warlock
	int value = 0;
	char itemTypeDesc[32] = { 0 };
	char magicDesc[128] = { 0 };
};

struct D1ItemSpriteRgba {
	int width = 0;
	int height = 0;
	std::vector<uint8_t> rgba;
};

std::vector<D1ItemInfo> GetActiveItemsList();
D1ItemSpriteRgba GetGroundItemSpriteRgba(int itemId);
bool IsItemLabelHighlightEnabled();

// Native Godot 2.5D Corpses & Fallen Monsters
struct D1CorpseInfo {
	int tileX;
	int tileY;
	int corpseIdx;
	int dir;
	int frame;
	int width;
	int height;
	char monsterName[64] = { 0 };
	int monsterType = -1; // _monster_id of the corpse's monster (a unique's base type), -1 unknown (plan item 50)
};

struct D1CorpseSpriteRgba {
	int width = 0;
	int height = 0;
	std::vector<uint8_t> rgba;
};

std::vector<D1CorpseInfo> GetActiveCorpsesList();
D1CorpseSpriteRgba GetCorpseSpriteRgba(int corpseIdx, int dir);

// Isometric <-> Screen Coordinate Mapping
Point MapIsometricToScreenCoords(float isoX, float isoY);

// Missiles & Spell Projectiles (Firebolt, Holy Bolt, Fireball, Lightning, Arrows)
struct D1MissileInfo {
	int id;
	int type;
	int dir;
	float posX;
	float posY;
	int tileX;
	int tileY;
	int animFrame;
	int width;
	int height;
	bool lightFlag;
	bool preFlag;
	int pact; // PactLook (pact/pact_spells.hpp): the Warlock's spell it belongs to, 0 for all others
	int reach; // cells round it that a Blood Ritual reaches, 0 for all others
	// MissileSpriteData cel name for _miAnimType (e.g. "acidbf1"); used by the
	// Godot HD sprite provider to locate assets/missiles/<cel>/.
	char cel[16] = { 0 };
};

struct D1MissileSpriteRgba {
	int width = 0;
	int height = 0;
	std::vector<uint8_t> rgba;
};

std::vector<D1MissileInfo> GetActiveMissilesList();
D1MissileSpriteRgba GetMissileSpriteRgba(int missileId);

bool IsBridgeSafeToRead();

// The individual inputs of IsBridgeSafeToRead(), exposed so a native mirror of the safety
// contract can be compared against the engine's own answer state by state.
struct D1BridgeReadGate
{
	bool gameRunning = false;
	bool playerReady = false;
	int pmode = 0;
	bool lvlChanging = false;
	bool transitioning = false;
	bool fadedIn = false;
	bool safe = false;
};

D1BridgeReadGate GetBridgeReadGate();

// What the game says (engine/message_queue.hpp): the screen message of the moment and the log after a known entry.
struct D1BridgeMessage
{
	uint32_t id = 0;
	uint8_t kind = 0; // MessageKind: 0 screen message, 1 player line
	std::string text;
	uint32_t ageMs = 0;
};

struct D1BridgeMessages
{
	bool valid = false; // false while the bridge is not safe to read
	uint32_t session = 0;
	uint32_t screenId = 0; // 0: no message on screen
	std::string screenText;
	uint32_t screenLeftMs = 0;
	std::vector<D1BridgeMessage> entries; // oldest first
};

D1BridgeMessages GetBridgeMessages(uint32_t afterId);

// What the engine takes for the target of the mouse: ids, or -1 for none. A click acts on this.
struct D1CursorTarget {
	bool valid = false;
	int item = -1;
	int monster = -1;
	int object = -1;
	int player = -1;
	int tileX = 0;
	int tileY = 0;
	bool onItemLabel = false; // the mouse is on an item's name label
	std::string info;
};

D1CursorTarget GetBridgeCursorTarget();

// Native Godot Menu Bridge (Main Menu, Character Select, New Hero)
enum class D1MenuMode : int32_t {
	None = 0,
	MainMenu = 1,
	CharacterSelect = 2,
};

struct D1HeroEntry {
	uint32_t saveNumber;
	char name[32];
	uint8_t level;
	int heroClass;
	uint8_t heroRank;
	uint16_t strength;
	uint16_t magic;
	uint16_t dexterity;
	uint16_t vitality;
	bool hasSaved;
	int savedDifficulty; // of his saved game; -1: none
	int openDifficulty;  // the highest one he may choose
	int autosaveOf;      // the save this one is an autosave of; -1: a hero of his own
};

struct D1ClassDefaultStats {
	uint16_t strength;
	uint16_t magic;
	uint16_t dexterity;
	uint16_t vitality;
};

enum _mainmenu_selections : uint8_t;
enum _selhero_selections : uint8_t;
enum _difficulty : uint8_t;
struct _uiheroinfo;
struct _uidefaultstats;

D1MenuMode GetBridgeMenuMode();
std::vector<D1HeroEntry> GetBridgeHeroList();
D1ClassDefaultStats GetBridgeClassStats(int heroClass);
std::string GetBridgeRandomName(int heroClass);
bool BridgeCreateHero(const char *name, int heroClass);
bool BridgeDeleteHero(uint32_t saveNumber);
void BridgeSelectSinglePlayer();
void BridgeSelectMultiplayer();
void BridgeShowCredits();
void BridgeLaunchHero(uint32_t saveNumber, int difficulty, bool loadExisting);
void BridgeCancelHeroSelect();
void BridgeExitGame();
bool IsHellfireMode();
bool IsClassAllowed(int heroClass);
std::string GetBridgeLanguageCode();

bool GodotBridgeMainMenuDialog(_mainmenu_selections *pdwResult);
void GodotBridgeSelHeroDialog(
    bool (*fninfo)(bool (*fninfofunc)(_uiheroinfo *)),
    bool (*fncreate)(_uiheroinfo *),
    bool (*fnremove)(_uiheroinfo *),
    void (*fnstats)(unsigned int, _uidefaultstats *),
    _selhero_selections *dlgresult,
    uint32_t *saveNumber,
    _difficulty *difficulty);

// Native Godot Full DevilutionX Settings Bridge
struct D1SettingCategory {
	int id;
	std::string key; // in diablo.ini: the same in every language
	std::string name;
	std::string description;
};

struct D1SettingEntry {
	int id;
	int categoryId;
	std::string key;  // in diablo.ini, the same in every language
	std::string name;
	std::string description;
	int type; // 0=Boolean, 1=List, 2=Key, 3=PadButton
	std::string valueStr;
	bool boolValue;
	int listIndex;
	std::vector<std::string> listOptions;
	bool fixedInGame; // only the main menu can change it
};

/** Ticks a second: the running game's, before the first one what the settings have for it. */
int GetBridgeSpeed();
std::vector<D1SettingCategory> GetBridgeSettingsCategories();
int GetBridgeKeyAction(const char *actionKey); // for RunKeyAction, or -1
std::vector<D1SettingEntry> GetBridgeSettingsEntries(int categoryId);
void SetBridgeSettingBool(int categoryId, int entryId, bool value);
void SetBridgeSettingList(int categoryId, int entryId, int listIndex);
void SaveBridgeSettings();

// V-Sync & Show FPS state for the Godot host window.
bool GetVsyncEnabled();
int GetFpsLimit(); // 0: none
bool GetShowFpsEnabled();


// Resurrected display effect states (Mode 0), polled by the Godot side.
bool GetResurrectedTorchlight();
int GetResurrectedFogLevel();
int GetResurrectedColorProfile();
int GetResurrectedHdrLevel();
int GetResurrectedUpscalerMode();
int GetResurrectedReliefMode();
bool GetResurrectedWetFloor();
bool GetResurrectedEffects();

} // namespace devilution

