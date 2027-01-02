#include "engine/render_bridge.hpp"
#include "checkpoints.hpp"
#include "host/environment.hpp"
#include "host/event_queue.hpp"
#include "host/log.hpp"
#include "host/paths.hpp"
#include "host/thread.hpp"
#include "host/time.hpp"
#include "utils/ui_fwd.h"
#include "stores.h"
#include "gmenu.h"
#include "multi.h"
#include "options.h"
#include "engine/render/scrollrt.h"
#include "engine/render/clx_render.hpp"
#include "engine/load_cel.hpp"
#include "engine/dev_class_rules.hpp"
#include "engine/message_queue.hpp"
#include "utils/clx_decode.hpp"
#include "engine/render/dun_render.hpp"
#include "engine/backbuffer_state.hpp"
#include "engine/random.hpp"
#include "engine/sight.hpp"
#include "levels/trigs.h"   // trigs[] / numtrigs: level transition trigger tiles
#include "controls/plrctrls.h"
#include "controls/touch_items.h"
#include "debug.h"
#include "gamemenu.h"
#include "menu.h"

#ifndef _WIN32
#include <pthread.h>
#include <signal.h>
#endif
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <optional>
#include <condition_variable>
#include <vector>
#include <thread>
#include <tuple>
#include <utility>
#include <chrono>
#include <atomic>
#include <fmt/format.h>
#include "pfile.h"

#include "control.h"
#include "player.h"
#include "playerdat.hpp"
#include "monster.h"
#include "movie.h"
#include "engine/path.h"
#include "levels/gendung.h"
#include "diablo.h"
#include "utils/file_util.h"
#include "utils/paths.h"
#include "engine.h"
#include "engine/assets.hpp"
#include "pact/pact_books.hpp"
#include "pact/pact_life.hpp"
#include "pact/pact_demons.hpp"
#include "pact/pact_rules.hpp"
#include "pact/pact_save.hpp"
#include "pact/pact_spells.hpp"
#include "pact/pact_weapons.hpp"
#include "pact/recolour.hpp"
#include "panels/spell_icons.hpp"
#include "panels/spell_book.hpp"
#include "utils/language.h"
#include "utils/format_int.hpp"
#include "engine/palette.h"
#include "engine/sound_defs.hpp"
#include "engine/surface.hpp"
#include "items.h"
#include "leave_save.h"
#include "quests.h"
#include "minitext.h"
#include "inv.h"
#include "qol/stash.h"
#include "DiabloUI/diabloui.h"
#include "msg.h"
#include "cursor.h"
#include "init.h"
#include "sound.h"
#include "effects.h"
#include "error.h"
#include "plrmsg.h"
#include "lighting.h"
#include "objects.h"
#include "objdat.h"
#include "itemdat.h"
#include "dead.h"
#include "missiles.h"
#include "towners.h"
#include "stores.h"
#include "gmenu.h"
#include "qol/itemlabels.h"
#include "automap.h"
#include <cmath>

namespace devilution {

#ifdef _DEBUG
void DevEnchantedShrine(Player &player); // objects.cpp
#endif

bool gbGodotBridgeActive = true;
std::atomic<bool> g_D1LevelTransitioning{false};
D1EngineData g_D1EngineData;

namespace {
std::recursive_mutex g_BridgeStateMutex;
std::atomic<int> g_D1TransitionScopeDepth{0};
std::atomic<D1LoadingLevel> g_LoadingLevel{D1LoadingLevel{-1, 0}};
thread_local int t_BridgeStateLockDepth = 0; // how often this thread holds g_BridgeStateMutex
} // namespace

ScopedBridgeStateLock::ScopedBridgeStateLock()
{
	g_BridgeStateMutex.lock();
	++t_BridgeStateLockDepth;
}

ScopedBridgeStateLock::~ScopedBridgeStateLock()
{
	--t_BridgeStateLockDepth;
	g_BridgeStateMutex.unlock();
}

ScopedBridgeStateRelease::ScopedBridgeStateRelease()
    : depth_(std::exchange(t_BridgeStateLockDepth, 0))
{
	for (int i = 0; i < depth_; ++i)
		g_BridgeStateMutex.unlock();
}

ScopedBridgeStateRelease::~ScopedBridgeStateRelease()
{
	for (int i = 0; i < depth_; ++i)
		g_BridgeStateMutex.lock();
	t_BridgeStateLockDepth = depth_;
}

void AbandonBridgeStateLocks()
{
	for (int i = std::exchange(t_BridgeStateLockDepth, 0); i > 0; --i)
		g_BridgeStateMutex.unlock();
}

void SetBridgeLoadingLevel(D1LoadingLevel to)
{
	g_LoadingLevel.store(to, std::memory_order_release);
}

D1LoadingLevel GetBridgeLoadingLevel()
{
	return g_LoadingLevel.load(std::memory_order_acquire);
}

ScopedLevelTransitionGuard::ScopedLevelTransitionGuard()
{
	g_D1TransitionScopeDepth.fetch_add(1, std::memory_order_acq_rel);
	g_D1LevelTransitioning.store(true, std::memory_order_seq_cst);
	// Wait for any Godot reader already past IsBridgeSafeToRead() to finish
	// before teardown or level load mutates/frees engine memory.
	ScopedBridgeStateLock barrier;
}

ScopedLevelTransitionGuard::~ScopedLevelTransitionGuard()
{
	if (g_D1TransitionScopeDepth.fetch_sub(1, std::memory_order_acq_rel) == 1) {
		g_D1LevelTransitioning.store(false, std::memory_order_release);
	}
}

bool IsBridgeSafeToRead()
{
	return gbRunGame && !g_D1LevelTransitioning.load() && sgbFadedIn.load() && MyPlayer != nullptr && MyPlayer->_pmode != PM_NEWLVL && !MyPlayer->_pLvlChanging;
}

D1BridgeReadGate GetBridgeReadGate()
{
	D1BridgeReadGate gate;
	gate.gameRunning = gbRunGame;
	gate.playerReady = MyPlayer != nullptr;
	gate.pmode = MyPlayer != nullptr ? static_cast<int>(MyPlayer->_pmode) : -1;
	gate.lvlChanging = MyPlayer != nullptr && MyPlayer->_pLvlChanging;
	gate.transitioning = g_D1LevelTransitioning.load();
	gate.fadedIn = sgbFadedIn.load();
	gate.safe = IsBridgeSafeToRead();
	return gate;
}

D1BridgeMessages GetBridgeMessages(uint32_t afterId)
{
	ScopedBridgeStateLock lock;
	D1BridgeMessages messages;
	if (!IsBridgeSafeToRead())
		return messages;
	const uint32_t now = host::GetTicks();
	const MessageCenter &center = GetMessageCenter();
	messages.valid = true;
	messages.session = center.Session();
	if (const ScreenMessage *current = center.Current(); current != nullptr) {
		// The game loop ends a message; between two of its turns one may be over by a few milliseconds.
		const uint32_t shownMs = now - current->startedAt;
		messages.screenId = current->id;
		messages.screenText = current->text;
		messages.screenLeftMs = shownMs < current->durationMs ? current->durationMs - shownMs : 0;
	}
	for (const MessageLogEntry &entry : center.LogAfter(afterId))
		messages.entries.push_back({ entry.id, static_cast<uint8_t>(entry.kind), entry.text, now - entry.time });
	return messages;
}

namespace {
uint32_t g_BridgeFrameCount = 0;

std::mutex g_D1FrameMutex;
std::vector<uint8_t> g_D1InternalFrame;

std::mutex g_DirectInputMutex;
std::vector<D1InputMsg> g_DirectInputQueue;

// Queued high-level game actions (modal activations, belt/spell clicks, toggles, ...).
// These are pushed by the Godot layer and drained ONLY on this engine thread so they never race
// with the engine thread's own RenderPresent()/game state. See PushBridgeAction / D1BridgeActionType.
struct D1BridgeJob {
	D1BridgeActionType type;
	int a = 0, b = 0, c = 0, d = 0;
	// Native item-use decision travelling with this job (see D1NativeItemEffect in the header).
	// Empty for every action the native layer does not decide.
	std::optional<D1NativeItemEffect> nativeEffect;
	// Godot-staged plan decision travelling with a StagePlanStep job (P-1 staging shadow).
	std::optional<D1StagedPlanStep> stagedPlan;
};
std::mutex g_BridgeJobMutex;
std::vector<D1BridgeJob> g_BridgeJobs;
// Result of the last DevSaveHeroCopy (see GetBridgeDevSaveHeroStatus).
std::atomic<int> g_BridgeDevSaveHeroStatus { 0 };
std::mutex g_BridgeDevClassRulesMutex;
std::string g_BridgeDevClassRules;

// The decision the CURRENTLY EXECUTING job armed. Set from the job right before its switch runs
// and cleared when the drained batch finishes, so it can never outlive the action it belongs to.
// Touched only on the engine thread (UseItem runs inside the drain), but the Godot thread reads
// the fallback counter, so that one is atomic.
std::optional<D1NativeItemEffect> g_NativeItemEffect;
std::atomic<int> g_NativeItemFallbacks{0};

// P-1 staging shadow: per-monster staged plan decisions (engine thread only: armed by the
// job drain, taken by AiPlanWalk - both run on the engine thread, so no lock is needed).
// The counters are atomics read lock-free from Godot (same pattern as the item fallbacks).
static D1StagedPlanStep g_StagedPlans[MaxMonsters];
static bool g_StagedPlanArmed[MaxMonsters] = {};
std::atomic<uint64_t> g_StagedPlanSubmitted{0};
std::atomic<uint64_t> g_StagedPlanWouldAccept{0};
std::atomic<uint64_t> g_StagedPlanDiscardExpired{0};
std::atomic<uint64_t> g_StagedPlanDiscardFromMismatch{0};
std::atomic<uint64_t> g_StagedPlanDiscardGoalMismatch{0};
std::atomic<uint64_t> g_StagedPlanDiscardNotStand{0};
std::atomic<uint64_t> g_StagedPlanDiscardNotAccessible{0};
std::atomic<uint64_t> g_StagedPlanNoStaged{0};

// LCG state snapshot taken at the moment a queued job is executed on the engine thread.
// The native logic layer must predict with the seed the C++ engine actually had when the action
// ran. Reading GetLCGEngineState() from Godot's main thread at prediction time is NOT
// deterministic: the engine consumes RNG between the read and the drain. Atomic so the Godot
// thread can read it without a mutex (read-only getters are safe per the thread-safety rule).
std::atomic<uint32_t> g_BridgeLastActionSeed{0};
// LCG state immediately AFTER the job ran. The seed pair (before/after) is what lets the native
// layer check the RNG *stream* itself, not just the outcome: if the mirror consumed the same draws
// from the same start, its end state must equal this value bit for bit.
std::atomic<uint32_t> g_BridgeLastActionEndSeed{0};
std::atomic<int> g_BridgeLastActionType{-1};
// Monotonic execution counter: lets the caller prove that a specific pushed job actually ran on
// the engine thread, instead of guessing with a fixed sleep (belt counts come from the frame
// snapshot and are not reliable in headless mode).
std::atomic<uint64_t> g_BridgeLastActionSeq{0};

// Tick-boundary RNG pair of the last completed GameLogic tick (C-RNG-1). Written only by
// PublishTickEndRng on the engine thread; read lock-free from Godot, coherence via the seq
// counter (same release/acquire pairing as the job seeds). The pending start values are
// engine-thread only: CaptureTickStartRng overwrites them at every GameLogic entry, so a
// held/rejected GameLogic call (which never reaches PublishTickEndRng) publishes nothing.
std::atomic<uint32_t> g_LastTickRngTick{0};
std::atomic<uint32_t> g_LastTickRngStartSeed{0};
std::atomic<uint32_t> g_LastTickRngEndSeed{0};
std::atomic<uint64_t> g_LastTickRngSeq{0};
static uint32_t g_PendingTickRngTick = 0;
static uint32_t g_PendingTickRngStartSeed = 0;
static bool g_PendingTickRngValid = false;

// The engine's own thread. 8 MB of stack is what Linux gives every thread; Android gives about 1 MB (plan item 88).
host::Thread g_DiabloThread;
constexpr size_t EngineStackBytes = 8 * 1024 * 1024;
} // namespace

static void RunItemAction(const D1BridgeJob &job);
static void RunStoreDeal(int index);

std::atomic<bool> g_DiabloThreadRunning{false};
std::atomic<int> g_DevilutionXExitStatus{-1};
std::atomic<bool> g_D1EngineQuitRequested{false};

namespace {

// The frame's last word on what is under the mouse. Engine thread only: InfoString changes without the state lock.
D1CursorTarget g_CursorTarget;

D1CursorTarget ReadCursorTarget()
{
	D1CursorTarget target;
	target.valid = gbRunGame;
	target.item = pcursitem;
	target.monster = pcursmonst;
	target.object = ObjectUnderCursor != nullptr ? static_cast<int>(ObjectUnderCursor->GetId()) : -1;
	target.player = pcursplr;
	target.tileX = cursPosition.x;
	target.tileY = cursPosition.y;
	target.onItemLabel = IsItemLabelHighlighted();
	target.info = std::string(InfoString.str());
	return target;
}

} // namespace

D1CursorTarget GetBridgeCursorTarget()
{
	if (!IsBridgeSafeToRead())
		return {};
	std::lock_guard<std::mutex> lock(g_D1FrameMutex);
	return g_CursorTarget;
}

void ExportGodotFrame(const host::PixelBuffer *surface)
{
	if (!gbGodotBridgeActive || surface == nullptr || surface->pixels == nullptr || surface->w <= 0 || surface->h <= 0)
		return;

	// Godot draws the game itself, so the engine's picture is only copied out for a video
	// (scripts/ui/video_screen.gd) and outside the game.
	const bool needsPixelExport = movie_playing || !gbRunGame;

	// 1. Update In-Process Direct Engine Data (Zero IPC!)
	{
		std::lock_guard<std::mutex> lock(g_D1FrameMutex);
		g_BridgeFrameCount++;
		g_D1EngineData.frameId = g_BridgeFrameCount;
		g_CursorTarget = ReadCursorTarget();
		g_D1EngineData.width = surface->w;
		g_D1EngineData.height = surface->h;
		g_D1EngineData.playerNormX = 0.50f;
		g_D1EngineData.playerNormY = 0.52f;

		if (MyPlayer != nullptr) {
			g_D1EngineData.playerTileX = MyPlayer->position.tile.x;
			g_D1EngineData.playerTileY = MyPlayer->position.tile.y;
			g_D1EngineData.playerHp = MyPlayer->_pHitPoints >> 6;
			g_D1EngineData.playerMaxHp = MyPlayer->_pMaxHP >> 6;
			g_D1EngineData.playerMana = MyPlayer->_pMana >> 6;
			g_D1EngineData.playerMaxMana = MyPlayer->_pMaxMana >> 6;
			g_D1EngineData.playerHpRaw = MyPlayer->_pHitPoints;
			g_D1EngineData.playerMaxHpRaw = MyPlayer->_pMaxHP;
			g_D1EngineData.playerHeldLife = (FullMaxLife(*MyPlayer) >> 6) - (MyPlayer->_pMaxHP >> 6);
			g_D1EngineData.playerManaRaw = MyPlayer->_pMana;
			g_D1EngineData.playerMaxManaRaw = MyPlayer->_pMaxMana;
			g_D1EngineData.playerIFlags = static_cast<uint32_t>(MyPlayer->_pIFlags);
			g_D1EngineData.playerGold = MyPlayer->_pGold;
			g_D1EngineData.playerClass = static_cast<int>(MyPlayer->_pClass);
			g_D1EngineData.playerLevel = MyPlayer->_pLevel;
			g_D1EngineData.playerExp = MyPlayer->_pExperience;
			g_D1EngineData.playerNextExp = MyPlayer->_pNextExper;
			g_D1EngineData.playerSpell = static_cast<int>(MyPlayer->_pRSpell);
			g_D1EngineData.playerSpellType = static_cast<int>(MyPlayer->_pRSplType);

			for (size_t i = 0; i < 8; ++i) {
				if (i < sizeof(MyPlayer->SpdList) / sizeof(MyPlayer->SpdList[0]) && !MyPlayer->SpdList[i].isEmpty()) {
					const Item &item = MyPlayer->SpdList[i];
					int type = 11;
					if (item._iMiscId == IMISC_HEAL) type = 1;
					else if (item._iMiscId == IMISC_FULLHEAL) type = 2;
					else if (item._iMiscId == IMISC_MANA) type = 3;
					else if (item._iMiscId == IMISC_FULLMANA) type = 4;
					else if (item._iMiscId == IMISC_REJUV) type = 5;
					else if (item._iMiscId == IMISC_FULLREJUV) type = 6;
					else if (item._iMiscId > IMISC_OILFIRST && item._iMiscId < IMISC_OILLAST) type = 9;
					else if (item.isScroll()) type = 8;
					else if (item.isRune()) type = 10;
					else if (item._iMiscId == IMISC_ELIXSTR || item._iMiscId == IMISC_ELIXMAG || item._iMiscId == IMISC_ELIXDEX || item._iMiscId == IMISC_ELIXVIT) type = 7;
					g_D1EngineData.beltTypes[i] = type;
					g_D1EngineData.beltCounts[i] = 1;
					std::strncpy(g_D1EngineData.beltNames[i], item._iIName, 63);
					g_D1EngineData.beltNames[i][63] = '\0';
				} else {
					g_D1EngineData.beltTypes[i] = 0;
					g_D1EngineData.beltCounts[i] = 0;
					g_D1EngineData.beltNames[i][0] = '\0';
				}
			}
		}

		g_D1EngineData.currentLevel = currlevel;
		g_D1EngineData.dungeonType = leveltype;
		g_D1EngineData.leftPanelOpen = IsLeftPanelOpen();
		g_D1EngineData.rightPanelOpen = IsRightPanelOpen();
		const Rectangle &lp = GetLeftPanel();
		g_D1EngineData.leftPanelX = lp.position.x;
		g_D1EngineData.leftPanelY = lp.position.y;
		g_D1EngineData.leftPanelW = lp.size.width;
		g_D1EngineData.leftPanelH = lp.size.height;

		const Rectangle &rp = GetRightPanel();
		g_D1EngineData.rightPanelX = rp.position.x;
		g_D1EngineData.rightPanelY = rp.position.y;
		g_D1EngineData.rightPanelW = rp.size.width;
		g_D1EngineData.rightPanelH = rp.size.height;

		g_D1EngineData.isSpeedbookOpen = spselflag;
		if (spselflag) {
			const Rectangle &mp = GetMainPanel();
			g_D1EngineData.speedbookX = mp.position.x;
			g_D1EngineData.speedbookY = mp.position.y - 320;
			g_D1EngineData.speedbookW = 640;
			g_D1EngineData.speedbookH = 320 + mp.size.height;
		} else {
			g_D1EngineData.speedbookX = 0;
			g_D1EngineData.speedbookY = 0;
			g_D1EngineData.speedbookW = 0;
			g_D1EngineData.speedbookH = 0;
		}

		// Export Hover Item Info
		if (!InfoString.empty() && gbRunGame) {
			g_D1EngineData.hasHoverInfo = true;
			string_view fullInfo = InfoString.str();
			size_t firstNl = fullInfo.find('\n');
			if (firstNl != string_view::npos) {
				string_view nameStr = fullInfo.substr(0, firstNl);
				string_view statsStr = fullInfo.substr(firstNl + 1);
				std::strncpy(g_D1EngineData.hoverItemName, nameStr.data(), std::min(sizeof(g_D1EngineData.hoverItemName) - 1, nameStr.size()));
				g_D1EngineData.hoverItemName[std::min(sizeof(g_D1EngineData.hoverItemName) - 1, nameStr.size())] = '\0';
				std::strncpy(g_D1EngineData.hoverItemStats, statsStr.data(), std::min(sizeof(g_D1EngineData.hoverItemStats) - 1, statsStr.size()));
				g_D1EngineData.hoverItemStats[std::min(sizeof(g_D1EngineData.hoverItemStats) - 1, statsStr.size())] = '\0';
			} else {
				std::strncpy(g_D1EngineData.hoverItemName, fullInfo.data(), std::min(sizeof(g_D1EngineData.hoverItemName) - 1, fullInfo.size()));
				g_D1EngineData.hoverItemName[std::min(sizeof(g_D1EngineData.hoverItemName) - 1, fullInfo.size())] = '\0';
				g_D1EngineData.hoverItemStats[0] = '\0';
			}

			if (HasAnyOf(InfoColor, UiFlags::ColorBlue))
				g_D1EngineData.hoverItemQuality = 1;
			else if (HasAnyOf(InfoColor, UiFlags::ColorWhitegold))
				g_D1EngineData.hoverItemQuality = 2;
			else if (HasAnyOf(InfoColor, UiFlags::ColorRed))
				g_D1EngineData.hoverItemQuality = 3;
			else
				g_D1EngineData.hoverItemQuality = 0;

			g_D1EngineData.hoverMouseX = MousePosition.x;
			g_D1EngineData.hoverMouseY = MousePosition.y;

			const Rectangle &rpRect = GetRightPanel();
			g_D1EngineData.isInventoryHover = IsRightPanelOpen() &&
				(MousePosition.x >= rpRect.position.x && MousePosition.x <= rpRect.position.x + rpRect.size.width &&
				 MousePosition.y >= rpRect.position.y && MousePosition.y <= rpRect.position.y + rpRect.size.height);
			g_D1EngineData.isMonsterHover = (pcursmonst != -1);
		} else {
			g_D1EngineData.hasHoverInfo = false;
			g_D1EngineData.hoverItemName[0] = '\0';
			g_D1EngineData.hoverItemStats[0] = '\0';
			g_D1EngineData.hoverItemQuality = 0;
			g_D1EngineData.isInventoryHover = false;
			g_D1EngineData.isMonsterHover = false;
		}

		g_D1EngineData.isGameRunning = gbRunGame;
		g_D1EngineData.zoomMode = static_cast<int>(CurrentZoomMode);
		g_D1EngineData.isModalActive = (stextflag != TalkID::None || talkflag || qtextflag || gmenu_is_active() || PauseMode != 0 || MyPlayerIsDead);
		g_D1EngineData.isTextInputActive = IsTextInputActiveLive();
		g_D1EngineData.isPlayerDead = MyPlayerIsDead || (MyPlayer != nullptr && MyPlayer->_pmode == PM_DEATH);

		if (needsPixelExport) {
			// Already R, G, B, A and opaque, the layout of Godot's Image.FORMAT_RGBA8, with no padding between rows.
			size_t reqBytes = static_cast<size_t>(surface->w) * surface->h * 4;
			if (g_D1InternalFrame.size() != reqBytes) {
				g_D1InternalFrame.resize(reqBytes);
			}
			std::memcpy(g_D1InternalFrame.data(), surface->pixels, reqBytes);
		}
	}
}

void PushBridgeAction(D1BridgeActionType type, int arg1, int arg2, int arg3, int arg4)
{
	D1BridgeJob job;
	job.type = type;
	job.a = arg1;
	job.b = arg2;
	job.c = arg3;
	job.d = arg4;
	// Only enqueue; execution happens on the engine thread in the drain below.
	std::lock_guard<std::mutex> lock(g_BridgeJobMutex);
	g_BridgeJobs.push_back(job);
}

void PushBridgeActionWithNativeEffect(D1BridgeActionType type, int arg1, const D1NativeItemEffect &fx,
    int arg2, int arg3, int arg4)
{
	D1BridgeJob job;
	job.type = type;
	job.a = arg1;
	job.b = arg2;
	job.c = arg3;
	job.d = arg4;
	job.nativeEffect = fx;
	std::lock_guard<std::mutex> lock(g_BridgeJobMutex);
	g_BridgeJobs.push_back(job);
}

uint32_t GetLastBridgeActionSeed()
{
	return g_BridgeLastActionSeed.load(std::memory_order_relaxed);
}

uint32_t GetLastBridgeActionEndSeed()
{
	return g_BridgeLastActionEndSeed.load(std::memory_order_relaxed);
}

int GetLastBridgeActionType()
{
	return g_BridgeLastActionType.load(std::memory_order_relaxed);
}

uint64_t GetLastBridgeActionSeq()
{
	return g_BridgeLastActionSeq.load(std::memory_order_acquire);
}

void CaptureTickStartRng()
{
	g_PendingTickRngTick = GetGameTick();
	g_PendingTickRngStartSeed = GetLCGEngineState();
	g_PendingTickRngValid = true;
}

void PublishTickEndRng()
{
	if (!g_PendingTickRngValid)
		return;
	g_PendingTickRngValid = false;
	g_LastTickRngTick.store(g_PendingTickRngTick, std::memory_order_relaxed);
	g_LastTickRngStartSeed.store(g_PendingTickRngStartSeed, std::memory_order_relaxed);
	g_LastTickRngEndSeed.store(GetLCGEngineState(), std::memory_order_relaxed);
	g_LastTickRngSeq.fetch_add(1, std::memory_order_release);
}

D1TickRngPair GetLastTickRngPair()
{
	D1TickRngPair pair;
	const uint64_t seqBefore = g_LastTickRngSeq.load(std::memory_order_acquire);
	if (seqBefore == 0)
		return pair;
	pair.tick = g_LastTickRngTick.load(std::memory_order_relaxed);
	pair.startSeed = g_LastTickRngStartSeed.load(std::memory_order_relaxed);
	pair.endSeed = g_LastTickRngEndSeed.load(std::memory_order_relaxed);
	if (g_LastTickRngSeq.load(std::memory_order_acquire) != seqBefore)
		return D1TickRngPair{}; // torn read: caller polls again
	pair.valid = true;
	return pair;
}

bool ConsumeNativeItemEffect(int miscId, D1NativeItemEffect &out)
{
	if (!g_NativeItemEffect)
		return false;
	if (g_NativeItemEffect->miscId != miscId) {
		// The mirror and the engine disagree about which item is being used. Never apply a decision
		// computed for another item: drop it, let the vanilla switch run, and record the fallback.
		g_NativeItemEffect.reset();
		g_NativeItemFallbacks.fetch_add(1, std::memory_order_relaxed);
		return false;
	}
	out = *g_NativeItemEffect;
	g_NativeItemEffect.reset();
	return true;
}

void PushStagedPlanStep(const D1StagedPlanStep &step)
{
	D1BridgeJob job;
	job.type = D1BridgeActionType::StagePlanStep;
	job.stagedPlan = step;
	std::lock_guard<std::mutex> lock(g_BridgeJobMutex);
	g_BridgeJobs.push_back(job);
}

bool TakeStagedPlanStep(int monsterId, D1StagedPlanStep &out)
{
	if (monsterId < 0 || monsterId >= static_cast<int>(MaxMonsters) || !g_StagedPlanArmed[monsterId])
		return false;
	g_StagedPlanArmed[monsterId] = false;
	out = g_StagedPlans[monsterId];
	return true;
}

void CountStagedPlanOutcome(int outcome)
{
	switch (outcome) {
	case 0: g_StagedPlanWouldAccept.fetch_add(1, std::memory_order_relaxed); break;
	case 1: g_StagedPlanDiscardExpired.fetch_add(1, std::memory_order_relaxed); break;
	case 2: g_StagedPlanDiscardFromMismatch.fetch_add(1, std::memory_order_relaxed); break;
	case 3: g_StagedPlanDiscardGoalMismatch.fetch_add(1, std::memory_order_relaxed); break;
	case 4: g_StagedPlanDiscardNotStand.fetch_add(1, std::memory_order_relaxed); break;
	default: g_StagedPlanDiscardNotAccessible.fetch_add(1, std::memory_order_relaxed); break;
	}
}

void CountStagedPlanNoStaged()
{
	g_StagedPlanNoStaged.fetch_add(1, std::memory_order_relaxed);
}

D1StagedPlanStats GetStagedPlanStats()
{
	D1StagedPlanStats s;
	s.submitted = g_StagedPlanSubmitted.load(std::memory_order_relaxed);
	s.wouldAccept = g_StagedPlanWouldAccept.load(std::memory_order_relaxed);
	s.discardExpired = g_StagedPlanDiscardExpired.load(std::memory_order_relaxed);
	s.discardFromMismatch = g_StagedPlanDiscardFromMismatch.load(std::memory_order_relaxed);
	s.discardGoalMismatch = g_StagedPlanDiscardGoalMismatch.load(std::memory_order_relaxed);
	s.discardNotStand = g_StagedPlanDiscardNotStand.load(std::memory_order_relaxed);
	s.discardNotAccessible = g_StagedPlanDiscardNotAccessible.load(std::memory_order_relaxed);
	s.noStaged = g_StagedPlanNoStaged.load(std::memory_order_relaxed);
	return s;
}

int GetNativeItemFallbacks()
{
	return g_NativeItemFallbacks.load(std::memory_order_relaxed);
}

// Plan item 63: the game-logic hold (HoldGameLogic). Written on the engine thread by the queued action, read by
// GameLogic() on the same thread and by Godot through is_game_logic_held().
std::atomic<bool> g_BridgeHoldGameLogic { false };
std::atomic<uint32_t> g_BridgeHoldSinceMs { 0 };

void BridgeSetGameLogicHold(bool hold)
{
	PushBridgeAction(D1BridgeActionType::HoldGameLogic, hold ? 1 : 0);
}

bool IsBridgeGameLogicHeld()
{
	if (!g_BridgeHoldGameLogic.load(std::memory_order_acquire))
		return false;
	// the cap: a hold that outlives BRIDGE_GAME_LOGIC_HOLD_MAX_MS (a failed build, a lost release) lets go by itself
	if (host::GetTicks() - g_BridgeHoldSinceMs.load(std::memory_order_relaxed) > BRIDGE_GAME_LOGIC_HOLD_MAX_MS) {
		g_BridgeHoldGameLogic.store(false, std::memory_order_release);
		return false;
	}
	return true;
}

/** The options' sliders. `track`: the music that is to play here. */
static void RunSettingJob(const D1BridgeJob &job, _music_id track)
{
	switch (job.type) {
	case D1BridgeActionType::SetMusicVolume: {
		int volume = job.a;
		if (volume < VOLUME_MIN) volume = VOLUME_MIN;
		else if (volume > VOLUME_MAX) volume = VOLUME_MAX;
		sound_get_or_set_music_volume(volume);
		// Keep gbMusicOn in sync with the slider, mirroring D1's own options
		// screen: dragging to minimum mutes music, dragging up resumes it.
		if (volume > VOLUME_MIN && !gbMusicOn) {
			gbMusicOn = true;
			music_start(track);
		} else if (volume == VOLUME_MIN && gbMusicOn) {
			gbMusicOn = false;
			music_stop();
		}
		break;
	}
	case D1BridgeActionType::SetSoundVolume: {
		int volume = job.a;
		if (volume < VOLUME_MIN) volume = VOLUME_MIN;
		else if (volume > VOLUME_MAX) volume = VOLUME_MAX;
		sound_get_or_set_sound_volume(volume);
		// Keep gbSoundOn in sync with the slider, mirroring D1's own options screen.
		if (volume > VOLUME_MIN && !gbSoundOn) {
			gbSoundOn = true;
		} else if (volume == VOLUME_MIN && gbSoundOn) {
			gbSoundOn = false;
			sound_stop();
		}
		break;
	}
	case D1BridgeActionType::SetGamma:            UpdateGamma(job.a); break;
	case D1BridgeActionType::SetSpeed: {
		int rate = job.a;
		if (rate < 20) rate = 20;
		else if (rate > 50) rate = 50;
		sgGameInitInfo.nTickRate = static_cast<uint8_t>(rate);
		gnTickDelay = static_cast<uint16_t>(1000 / rate);
		sgOptions.Gameplay.tickRate.SetValue(rate);
		break;
	}
	default: break;
	}
}

static std::atomic<int> g_LeaveAsked { 0 };
static std::atomic<int> g_LeaveSeq { 0 };
static std::atomic<const char *> g_LeaveAnswer { "" };

static void RunSaveOnLeave(int seq)
{
	g_LeaveAnswer.store(SaveOnLeave());
	g_LeaveSeq.store(seq);
}

int BridgeSaveOnLeave()
{
	const int seq = ++g_LeaveAsked;
	PushBridgeAction(D1BridgeActionType::SaveOnLeave, seq);
	return seq;
}

D1ItemAnswer GetLeaveSave()
{
	const int seq = g_LeaveSeq.load();
	return { seq, g_LeaveAnswer.load() };
}

/** In the menus no game polls the queue, so the options' changes, and leaving, are taken out of it there. */
static void RunSettingJobsInMenu()
{
	std::vector<D1BridgeJob> settings;
	{
		std::lock_guard<std::mutex> lock(g_BridgeJobMutex);
		const auto isSetting = [](const D1BridgeJob &job) {
			return IsAnyOf(job.type, D1BridgeActionType::SetMusicVolume, D1BridgeActionType::SetSoundVolume, D1BridgeActionType::SetGamma, D1BridgeActionType::SetSpeed, D1BridgeActionType::SaveOnLeave);
		};
		std::copy_if(g_BridgeJobs.begin(), g_BridgeJobs.end(), std::back_inserter(settings), isSetting);
		g_BridgeJobs.erase(std::remove_if(g_BridgeJobs.begin(), g_BridgeJobs.end(), isSetting), g_BridgeJobs.end());
	}
	for (const D1BridgeJob &job : settings) {
		if (job.type == D1BridgeActionType::SaveOnLeave)
			RunSaveOnLeave(job.a);
		else
			RunSettingJob(job, TMUSIC_INTRO);
	}
}

#ifdef _DEBUG
namespace {

/** New monsters around the hero. Unlike the debug chat's "spawn" every type gets a place of its own on the level's list. */
void DevSpawnType(_monster_id type, int count, bool weak)
{
	ScopedBridgeStateLock bridgeLock;
	const size_t before = LevelMonsterTypeCount;
	const size_t index = AddLevelMonsterType(type);
	if (index >= before)
		LevelMonsterTypes[index].corpseId = 1; // a new one has no corpse of its own; what stands there is from an earlier level
	for (int i = 0; i < count; i++) {
		const std::optional<Point> cell = FindClosestValidPosition([](Point p) { return InDungeonBounds(p) && IsTileAvailable(Monsters[0], p); }, MyPlayer->position.tile, 1, 10);
		if (!cell)
			return;
		Monster *monster = AddMonster(*cell, Direction::South, index, true);
		if (monster != nullptr && weak)
			monster->hitPoints = 3 << 6; // before anybody has struck at it
	}
}

void DevBring(Monster &monster)
{
	ScopedBridgeStateLock bridgeLock;
	const std::optional<Point> cell = FindClosestValidPosition([&monster](Point p) { return InDungeonBounds(p) && IsTileAvailable(monster, p); }, MyPlayer->position.tile, 1, 10);
	if (!cell || monster.hitPoints >> 6 <= 0)
		return;
	M_ClearSquares(monster);
	monster.position.tile = *cell;
	monster.position.future = *cell;
	monster.position.old = *cell;
	dMonster[cell->x][cell->y] = static_cast<int16_t>(monster.getId() + 1);
	monster.flags &= ~(MFLAG_LOCK_ANIMATION | MFLAG_ALLOW_SPECIAL);
	if (monster.talkMsg == TEXT_NONE) // who has something to say waits to be spoken to
		monster.goal = MonsterGoal::Normal;
	monster.activeForTicks = UINT8_MAX;
	M_StartStand(monster, Direction::South);
}

} // namespace
#endif

void PollGodotBridgeInput()
{
	// Drain queued high-level game actions on the ENGINE thread. This runs every frame from
	// PollEvent(), i.e. on g_DiabloThread, so these state-mutating calls (which can trigger a full
	// RenderPresent cycle) never run concurrently with the engine thread's own rendering. Calling
	// them directly from Godot's main thread races on shared SDL/heap state and corrupts the heap.
	// Snapshot and clear queued jobs UNDER the lock, then execute them OUTSIDE the lock.
	// Long-running actions (e.g. Save Game -> DrawAndBlit / interface_msg_pump) must never run
	// while holding g_BridgeJobMutex: that would block any re-entrant PushBridgeAction() from Godot
	// and can deadlock/freeze the engine thread. Clearing first also removes the unlocked-clear
	// data race on the previous implementation.
	std::vector<D1BridgeJob> drainedJobs;
	{
		std::lock_guard<std::mutex> lock(g_BridgeJobMutex);
		drainedJobs.swap(g_BridgeJobs);
	}
	for (const auto &job : drainedJobs) {
		// Snapshot the RNG state BEFORE the job runs. This is the seed the native logic layer
		// must use for a bit-exact parity prediction of any RNG-dependent action.
		g_BridgeLastActionSeed.store(GetLCGEngineState(), std::memory_order_relaxed);
		g_BridgeLastActionType.store(static_cast<int>(job.type), std::memory_order_relaxed);
		// Release ordering: a reader that sees the counter move is guaranteed to see the seed/type
		// stores above (acquire in GetLastBridgeActionSeq()).
		g_BridgeLastActionSeq.fetch_add(1, std::memory_order_release);
		// Arm the native decision for THIS job only. A job without one clears any leftover.
		g_NativeItemEffect = job.nativeEffect;
		switch (job.type) {
		case D1BridgeActionType::ActivateModal:       ActivateModalItem(job.a); break;
		case D1BridgeActionType::SelectModal:         SelectModalItem(job.a); break;
		case D1BridgeActionType::ScrollStore: {
			ScopedBridgeStateLock lock;
			if (IsBridgeSafeToRead())
				devilution::ScrollStore(job.a);
			break;
		}
		case D1BridgeActionType::UseBeltSlot:         UseBeltSlot(job.a); break;
		case D1BridgeActionType::ClickBeltSlot:       ClickBeltSlot(job.a); break;
		case D1BridgeActionType::DismissQText:        DismissQText(); break;
		case D1BridgeActionType::SelectSpell:         SelectSpell(job.a, job.b); break;
		case D1BridgeActionType::AddAttributePoint:   AddAttributePoint(job.a); break;
		case D1BridgeActionType::ToggleCharacterSheet: ToggleCharacterSheet(); break;
		case D1BridgeActionType::SelectQuest:         SelectQuest(job.a); break;
		case D1BridgeActionType::ToggleQuestLog:      ToggleQuestLog(); break;
		case D1BridgeActionType::ToggleInventory:     ToggleInventory(); break;
		case D1BridgeActionType::ClickInventorySlot:  ClickInventorySlot(job.a, job.b, job.c != 0, job.d != 0); break;
		case D1BridgeActionType::UseInventorySlot:    UseInventorySlot(job.a, job.b); break;
		case D1BridgeActionType::SetMusicVolume:
		case D1BridgeActionType::SetSoundVolume:
		case D1BridgeActionType::SetGamma:
		case D1BridgeActionType::SetSpeed:            RunSettingJob(job, GetLevelMusic(leveltype)); break;
		case D1BridgeActionType::CloseStash:          CloseStash(); break;
		case D1BridgeActionType::StashChangePage:     StashChangePage(job.a); break;
		case D1BridgeActionType::StashSetPage:        StashSetPage(job.a); break;
		case D1BridgeActionType::ClickStashSlot:      ClickStashSlot(job.a, job.b != 0, job.c != 0); break;
		case D1BridgeActionType::StashWithdrawGold:   StashWithdrawGold(job.a); break;
		case D1BridgeActionType::GoldDialogSetValue:      GoldDialogSetValue(job.a); break;
		case D1BridgeActionType::GoldDialogConfirm:       GoldDialogConfirm(); break;
		case D1BridgeActionType::GoldDialogCancel:        GoldDialogCancel(); break;
		case D1BridgeActionType::GoldDialogOpenWithdraw:  GoldDialogOpenWithdraw(); break;
		case D1BridgeActionType::ToggleSpellBook:     ToggleSpellBook(); break;
		case D1BridgeActionType::SetSpellBookPage:    SetSpellBookPage(job.a); break;
		case D1BridgeActionType::SelectSpellBookEntry: SelectSpellBookEntry(job.a, job.b); break;
		case D1BridgeActionType::SetZoomVisionRadius: {
			SetZoomSight(job.a - PlainSight); // on top of what his items give him
			if (MyPlayer != nullptr && MyPlayer->lightId != NO_LIGHT)
				ShowSight(*MyPlayer);
			break;
		}
		case D1BridgeActionType::UseSmartPotion:      UseSmartPotion(job.a); break;
		case D1BridgeActionType::BindSpellHotkey:     BindSpellHotkey(job.a, job.b, job.c); break;
		case D1BridgeActionType::QuickCastHotkey:     QuickCastHotkey(job.a); break;
		case D1BridgeActionType::UseSmartTownPortal:  UseSmartTownPortal(); break;
		case D1BridgeActionType::SetTouchControls:    SetTouchControls(job.a != 0); break;
		case D1BridgeActionType::TouchMain:
			if (gbRunGame)
				TouchMain(job.a != 0);
			break;
		case D1BridgeActionType::CastAtNearest:       CastHotkeyAt(job.a, nullptr); break;
		case D1BridgeActionType::CastAtCell: {
			const Point cell { job.b, job.c };
			CastHotkeyAt(job.a, &cell);
			break;
		}
		case D1BridgeActionType::TalkToTowner:
			if (gbRunGame && MyPlayer != nullptr && leveltype == DTYPE_TOWN && job.a >= 0 && job.a < NUM_TOWNERS)
				NetSendCmdLocParam1(true, CMD_TALKXY, Towners[job.a].position, static_cast<uint16_t>(job.a));
			break;
		case D1BridgeActionType::StoreDealItem:       RunStoreDeal(job.a); break;
		case D1BridgeActionType::SaveOnLeave:         RunSaveOnLeave(job.a); break;
		case D1BridgeActionType::UseCursorAt: {
			ScopedBridgeStateLock lock;
			if (IsBridgeSafeToRead())
				TouchCursor({ job.a, job.b });
			break;
		}
		case D1BridgeActionType::UseCursorOnItem:     UseCursorOnItem(job.a, job.b); break;
		case D1BridgeActionType::EquipItem:
		case D1BridgeActionType::TakeOff:
		case D1BridgeActionType::DropItem:
		case D1BridgeActionType::MoveItem:
		case D1BridgeActionType::StowHeldItem:        RunItemAction(job); break;
		case D1BridgeActionType::SetActiveUiPanel:   SetActiveUiPanel(job.a); break;
		case D1BridgeActionType::CloseAllUiPanels:   CloseAllUiPanels(); break;
		case D1BridgeActionType::SetUiPanels:        SetUiPanels(job.a, job.b); break;
		case D1BridgeActionType::CancelTargetingCursor: CancelTargetingCursor(); break;
		case D1BridgeActionType::InteractWithItem: {
			int itemIdx = job.a;
			Point pos { job.b, job.c };
			if (MyPlayer != nullptr && itemIdx >= 0 && itemIdx < MAXITEMS) {
				if (pos.x <= 0 && pos.y <= 0) {
					pos = Items[itemIdx].position;
				}
				NetSendCmdLocParam1(true, invflag ? CMD_GOTOGETITEM : CMD_GOTOAGETITEM, pos, static_cast<uint16_t>(itemIdx));
			}
			break;
		}
		case D1BridgeActionType::InteractWithObject: {
			int objId = job.a;
			Point pos { job.b, job.c };
			if (MyPlayer != nullptr) {
				if ((pos.x <= 0 && pos.y <= 0) && objId >= 0 && objId < ActiveObjectCount) {
					int realObjIdx = ActiveObjects[objId];
					pos = Objects[realObjIdx].position;
				}
				NetSendCmdLoc(MyPlayerId, true, pcurs == CURSOR_DISARM ? CMD_DISARMXY : CMD_OPOBJXY, pos);
			}
			break;
		}
		case D1BridgeActionType::InteractWithMonster: {
			int monsterId = job.a;
			if (MyPlayer != nullptr && monsterId >= 0 && monsterId < MaxMonsters) {
				// As a click does: a monster that talks is walked up to with ATTACKID (CMD_TALKXY is for the townsmen).
				const bool shoot = MyPlayer->UsesRangedWeapon() && !CanTalkToMonst(Monsters[monsterId]);
				NetSendCmdParam1(true, shoot ? CMD_RATTACKID : CMD_ATTACKID, static_cast<uint16_t>(monsterId));
			}
			break;
		}
		case D1BridgeActionType::StagePlanStep: {
			// P-1 staging shadow: arm the submitted decision per monster (no consumption this
			// slice - AiPlanWalk only validates + counts it; FindPath still decides the step).
			if (job.stagedPlan.has_value()) {
				const int mid = job.stagedPlan->monsterId;
				if (mid >= 0 && mid < static_cast<int>(MaxMonsters)) {
					g_StagedPlans[mid] = *job.stagedPlan;
					g_StagedPlanArmed[mid] = true;
					g_StagedPlanSubmitted.fetch_add(1, std::memory_order_relaxed);
				}
			}
			break;
		}
		case D1BridgeActionType::WalkToTile: {
			Point pos { job.a, job.b };
			if (MyPlayer != nullptr && InDungeonBounds(pos)) {
				NetSendCmdLoc(MyPlayerId, true, CMD_WALKXY, WalkToCheckpoint(pos));
			}
			break;
		}
		case D1BridgeActionType::TravelToCheckpoint: TravelToCheckpoint(job.a); break;
		case D1BridgeActionType::CastFromBar:         CastFromBar(job.a); break;
		case D1BridgeActionType::CloseCheckpointList: CloseCheckpointList(); break;
		case D1BridgeActionType::DevWarpToLevel: {
#ifdef _DEBUG
			// Engine thread only (Rule #6): the same path as typing `goto N` in the debug chat.
			CheckDebugTextCommand(fmt::format("goto {}", job.a));
#endif
			break;
		}
		case D1BridgeActionType::DevSaveHeroCopy: {
#ifdef _DEBUG
			// Engine thread only (Rule #6): SaveGame() runs here like the game menu's Save Game.
			g_BridgeDevSaveHeroStatus.store(pfile_dev_save_hero_copy(static_cast<uint32_t>(job.a), job.b), std::memory_order_release);
#endif
			break;
		}
		case D1BridgeActionType::RunKeyAction:
			if (gbRunGame)
				RunKeyAction(job.a, job.b != 0);
			break;
		case D1BridgeActionType::SetHostKeys:         sgOptions.Keymapper.SetHostHasKeys(job.a != 0); break;
		case D1BridgeActionType::SetItemLabelUnderMouse: {
			ScopedBridgeStateLock lock;
			if (IsBridgeSafeToRead())
				SetItemLabelUnderMouse(job.a);
			break;
		}
		case D1BridgeActionType::DevClassRules: {
#ifdef _DEBUG
			std::string rules = DumpClassRules();
			std::lock_guard<std::mutex> answerLock(g_BridgeDevClassRulesMutex);
			g_BridgeDevClassRules = std::move(rules);
#endif
			break;
		}
		case D1BridgeActionType::DevLoadSaveSlot: {
#ifdef _DEBUG
			if (!gbIsMultiplayer && job.a >= 0 && job.a < MAX_CHARACTERS && OpenSaveArchive(static_cast<uint32_t>(job.a))) {
				gSaveNumber = static_cast<uint32_t>(job.a);
				gamemenu_load_game(false);
			}
#endif
			break;
		}
		case D1BridgeActionType::HoldGameLogic:
			// Engine thread (Rule #6). Single player only: a held peer would desync a multiplayer game.
			if (job.a != 0 && !gbIsMultiplayer) {
				g_BridgeHoldSinceMs.store(host::GetTicks(), std::memory_order_relaxed);
				g_BridgeHoldGameLogic.store(true, std::memory_order_release);
			} else {
				g_BridgeHoldGameLogic.store(false, std::memory_order_release);
			}
			break;
		case D1BridgeActionType::DevDebugCommand: {
#ifdef _DEBUG
			// Engine thread only (Rule #6): the debug chat's own quest-map commands, for captures.
			const char *name = job.a == 1 ? "questmap" : job.a == 2 ? "givequest" : job.a == 3 ? "restart" : nullptr;
			if (name != nullptr)
				CheckDebugTextCommand(fmt::format("{} {}", name, job.b));
			else if (job.a == 4)
				CheckDebugTextCommand("god");   // the hero survives unattended captures
			else if (job.a == 5) {
				ScopedBridgeStateLock bridgeLock; // GameLogic() holds it when Lazarus starts his scene
				PlayInGameMovie("gendata\\fprst3.smk");
			} else if (job.a == 6 && job.b > EMSG_NONE && job.b <= EMSG_SHRINE_MURPHYS)
				InitDiabloMsg(static_cast<diablo_message>(job.b));
			else if (job.a == 7)
				EventPlrMsg("test line");
			else if (job.a == 8)
				CheckDebugTextCommand(fmt::format("talkto {}", // their menu, from anywhere in Town
				    std::array { "Griswold", "Pepin", "Adria", "Cain", "Gillian", "Wirt", "Ogden", "Farnham" }[std::clamp(job.b, 0, 7)]));
			else if (job.a == 9)
				CheckDebugTextCommand("givegold"); // a full bag
			else if (job.a == 10) // item number, plus 1000 times what is left of it
				CheckDebugTextCommand(fmt::format("giveitem {} {}", job.b % 1000, job.b / 1000));
			else if (job.a == 11)
				CheckDebugTextCommand("strip");
			else if (job.a == 12)
				CheckDebugTextCommand("takegold");
			else if (job.a == 13 && MyPlayer != nullptr && IsValidSpell(static_cast<SpellID>(job.b))) // another class's skill
				MyPlayer->_pAblSpells |= GetSpellBitmask(static_cast<SpellID>(job.b));
			else if (job.a == 14 && MyPlayer != nullptr) { // vitality back into points to give
				ModifyPlrVit(*MyPlayer, -job.b);
				MyPlayer->_pStatPts += job.b;
			} else if (job.a == 15)
				CheckDebugTextCommand(fmt::format("changehp {}", job.b)); // down to 0 he dies
			else if (job.a == 16 && job.b >= 0 && job.b % 1000 < NUM_MTYPES) // monster type, plus 1000 times how many: a crowd
				CheckDebugTextCommand(fmt::format("spawn {} {}", MonstersData[job.b % 1000].name, job.b / 1000));
			else if (job.a == 17)
				CheckDebugTextCommand("fill");
			else if (job.a == 18)
				CheckDebugTextCommand(fmt::format("setspells {}", job.b));
			else if (job.a == 19 && MyPlayer != nullptr) { // hero level
				while (MyPlayer->_pLevel < std::min(job.b, static_cast<int>(MaxCharacterLevel)))
					NextPlrLevel(*MyPlayer);
				MyPlayer->_pExperience = std::max(MyPlayer->_pExperience, ExpLvlsTbl[MyPlayer->_pLevel - 1]);
			} else if (job.a == 20 && job.b / 10000 < static_cast<int>(MaxMonsters)) // monster's number * 10000 + its life
{
				Monster &monster = Monsters[job.b / 10000];
				if (job.b % 10000 != 0)
					monster.hitPoints = (job.b % 10000) << 6;
				else if (monster.hitPoints >> 6 > 0 && MyPlayer != nullptr)
					M_StartKill(monster, *MyPlayer);
			}
			else if (job.a == 22 && MyPlayer != nullptr && MyPlayer->_pClass == HeroClass::Warlock) { // his own demon is away: dead, or with 1 only looking for a place
				PutDemonAway();
				if (job.b == 0)
					SetDemonState({ false, 0 });
				UpdateHeldLife(*MyPlayer);
			} else if (job.a == 21 && MyPlayer != nullptr) { // as if so many demons were bound
				DevPretendBound(job.b);
				UpdateHeldLife(*MyPlayer);
			} else if (job.a == 23 && MyPlayer != nullptr) { // the hero's life; 0 kills him
				if (job.b == 0)
					SyncPlrKill(*MyPlayer, DeathReason::Unknown);
				else
					SetPlayerHitPoints(*MyPlayer, std::min(job.b << 6, MyPlayer->_pMaxHP));
			}
			else if (job.a == 24 && MyPlayer != nullptr && job.b / 100 < NUM_SPELLS) { // spell * 100 + its level
				MyPlayer->_pMemSpells |= GetSpellBitmask(static_cast<SpellID>(job.b / 100));
				MyPlayer->_pSplLvl[job.b / 100] = static_cast<uint8_t>(job.b % 100);
			} else if (job.a == 25) // a Warlock's save without his part
				DevSkipPact(job.b != 0);
			else if (job.a == 26 && job.b % 100 < NUMLEVELS) // the dice of a level: seed * 100 + level
				glSeedTbl[job.b % 100] = static_cast<uint32_t>(job.b / 100);
			else if (job.a == 27 && job.b >= 0 && job.b % 1000 < NUM_MTYPES && leveltype != DTYPE_TOWN) // monster type + 1000 * how many + 1000000 for weak ones
				DevSpawnType(static_cast<_monster_id>(job.b % 1000), std::max(job.b / 1000 % 1000, 1), job.b >= 1000000);
			else if (job.a == 28 && job.b >= 0 && job.b < static_cast<int>(MaxMonsters)) // a monster to the hero's side
				DevBring(Monsters[job.b]);
			else if (job.a == 29 && job.b >= 0 && job.b < static_cast<int>(MaxMonsters)) { // stands still for good
				ScopedBridgeStateLock bridgeLock;
				M_StartStand(Monsters[job.b], Monsters[job.b].direction);
				Monsters[job.b].petrify();
			} else if (job.a == 30 && MyPlayer != nullptr) { // an enchanted shrine with these dice
				SetRndSeed(static_cast<uint32_t>(job.b) * 7919 + 1);
				DevEnchantedShrine(*MyPlayer);
			} else if (job.a == 31 && MyPlayer != nullptr && job.b / 1000 < NUM_INVLOC) // place * 1000 + the durability of what he wears there
				MyPlayer->InvBody[job.b / 1000]._iDurability = job.b % 1000;
			else if (job.a == 32 && MyPlayer != nullptr && job.b >= 0 && job.b < NUM_INVLOC) // what he wears there takes a blow
				WearDown(*MyPlayer, static_cast<inv_body_loc>(job.b));
			else if (job.a == 33 && MyPlayer != nullptr) // so much experience, as for a monster of his level
				AddPlrExperience(*MyPlayer, MyPlayer->_pLevel, job.b);
			else if (job.a == 34 && MyPlayer != nullptr) { // the light radius his items give him, 10 without any
				MyPlayer->_pLightRad = job.b;
				ShowSight(*MyPlayer);
			} else if (job.a == 35 && MyPlayer != nullptr) // the hero's mana, and the most he can have
				MyPlayer->_pMana = MyPlayer->_pMaxMana = MyPlayer->_pManaBase = MyPlayer->_pMaxManaBase = job.b << 6;
			else if (job.a == 36) // the whole level is on the map: 4 as if he had been everywhere, 2 as from a shrine
				std::memset(AutomapView, job.b, sizeof(AutomapView));
			else if (job.a == 37 && MyPlayer != nullptr && job.b >= 0 && job.b < MAXOBJECTS) // works an object from afar
				OperateObject(*MyPlayer, Objects[job.b]);
			else if (job.a == 38 && job.b >= 0 && job.b < MAXQUESTS) // the quest is there, before its level is made
				Quests[job.b]._qactive = QUEST_INIT;
			else if (job.a == 39 && job.b / 1000 < static_cast<int>(MaxMonsters)) { // monster * 1000 + speech: he says it now
				Monster &monster = Monsters[job.b / 1000];
				monster.talkMsg = static_cast<_speech_id>(job.b % 1000);
				monster.mode = MonsterMode::Talk;
			} else if (job.a == 40) { // makes so many levels like this one and looks where their checkpoints are; + 1000000: with all that stands on them
				ScopedLevelTransitionGuard transitionGuard;
				DevTryCheckpoints(job.b % 1000000, job.b >= 1000000);
			} else if (job.a == 41) { // every checkpoint of this difficulty, or none
				DevOpenCheckpoints(job.b != 0);
			} else if (job.a == 42 && MyPlayer != nullptr) { // Town Portal: 0 a scroll for the bag, else a staff in his hand with so many charges
				Item item;
				InitializeItem(item, job.b == 0 ? IDI_PORTAL : IDI_SORCERER);
				GenerateNewSeed(item);
				if (job.b == 0) {
					AutoPlaceItemInInventory(*MyPlayer, item, true);
				} else {
					item._iSpell = SpellID::TownPortal;
					item._iCharges = item._iMaxCharges = job.b;
					MyPlayer->InvBody[INVLOC_HAND_LEFT] = item;
				}
				CalcPlrInv(*MyPlayer, true);
			}
#endif
			break;
		}
		default: break;
	}
	// Captured on the engine thread, right after the job: no other code consumed RNG in between.
	// Not consumed by the harness yet - see the note in GetLastBridgeActionEndSeed.
	g_BridgeLastActionEndSeed.store(GetLCGEngineState(), std::memory_order_relaxed);
	}
	// The batch is done. A decision that no action consumed (the item turned out not to be usable,
	// the cursor was holding something, ...) must never survive into a later action.
	g_NativeItemEffect.reset();

	// 1. Process in-process GDExtension direct input queue
	{
		std::lock_guard<std::mutex> lock(g_DirectInputMutex);
		for (const auto &msg : g_DirectInputQueue) {
			host::Event ev;
			if (msg.type == 1) { // Mouse Motion
				ev.type = host::EventType::MouseMotion;
				ev.motion.x = msg.x;
				ev.motion.y = msg.y;
				host::PushEvent(ev);
			} else if (msg.type == 2) { // Mouse Button
				host::PushEvent(host::MakeMouseButtonEvent(msg.code, msg.state, msg.x, msg.y));
			} else if (msg.type == 3) { // Key
				ev = host::MakeKeyEvent(msg.code, msg.state, msg.x, static_cast<uint32_t>(msg.y));
				host::SetModState(ev.key.keysym.mod);
				host::PushEvent(ev);
			} else if (msg.type == 4) { // Zoom In
				ZoomInMode();
			} else if (msg.type == 5) { // Zoom Out
				ZoomOutMode();
			} else if (msg.type >= 6 && msg.type <= 9) { // Gamepad: x = the pad, y = the axis value
				host::PushEvent(host::MakeControllerEvent(msg.type, msg.code, msg.state, msg.x, msg.y));
			}
		}
		g_DirectInputQueue.clear();
	}
}

#ifndef _WIN32 // Windows has no such signals: there Godot alone takes Ctrl+C and the closing of the window
namespace {
using SignalHandler = void (*)(int);
SignalHandler g_PrevIntHandler = nullptr;
SignalHandler g_PrevTermHandler = nullptr;
pthread_t g_GodotMainThread {};
volatile sig_atomic_t g_TermSignalsSeen = 0;

// SIGINT/SIGTERM (Ctrl+C, `kill`, `timeout`). Plan item 15 (2026-12-13):
// - Godot's own handler (the one we chain to) quits through the scene tree, which only works on Godot's main
//   thread. The kernel may deliver the signal to any thread (the engine thread, Godot's workers), and
//   there Godot's handler failed ("can't call propagate_notification()") and the process kept running, so a
//   signal reaching another thread is forwarded to the main thread (pthread_kill is async-signal-safe).
// - SIGTERM used to be chained to the handler saved for SIGINT, and the handler ran RequestDevilutionXQuit()
//   (host::PushEvent, sleep, join), which is not async-signal-safe. The engine thread is stopped and joined by
//   ~DiabloBridge when the tree is freed; nothing is done here but chaining.
// - A second signal, or one with no earlier handler, takes the default action, so a run stuck in shutdown can
//   still be stopped without SIGKILL.
void d1_term_handler(int sig)
{
	if (!pthread_equal(pthread_self(), g_GodotMainThread)) {
		pthread_kill(g_GodotMainThread, sig);
		return;
	}
	const SignalHandler prev = sig == SIGINT ? g_PrevIntHandler : g_PrevTermHandler;
	const bool chain = prev != nullptr && prev != reinterpret_cast<SignalHandler>(SIG_DFL)
	    && prev != reinterpret_cast<SignalHandler>(SIG_IGN);
	if (chain && g_TermSignalsSeen++ == 0) {
		prev(sig);
		return;
	}
	if (prev == reinterpret_cast<SignalHandler>(SIG_IGN))
		return;
	signal(sig, SIG_DFL);
	raise(sig);
}
} // namespace
#endif

namespace {

// The arguments every engine start shares.
std::vector<std::string> EngineArgs(const char *basePath)
{
	const std::string base = (basePath != nullptr && basePath[0] != '\0') ? basePath : host::DefaultPrefPath("diasurgical", "devilution");
	// D1DE_CONFIG_DIR: where diablo.ini is read and written (default: the data folder, as before). The SDL-free
	// core's settings check (test_settings_dump.gd, plan item 87) uses it so the player's own diablo.ini is
	// never touched.
	const std::string configDir = host::Environment("D1DE_CONFIG_DIR").value_or(base);
	std::vector<std::string> args { "devilutionx", "--data-dir", base, "--config-dir", configDir };
	// No "--hellfire": LoadGameArchives() sees whether all four of its files are there, and the player's Game Mode decides
	// (item 149). Until 0.3.2 it was forced here, and "Diablo" in the settings lasted only until the next start.
	// D1DE_SAVE_DIR: where the *.hsv saves are read and written (default: the engine's own save folder, as
	// before). The menu probe (scripts/probe_menu_paths.sh) runs on a temp copy so the player's saves are
	// never written.
	if (const std::optional<std::string> saves = host::Environment("D1DE_SAVE_DIR")) {
		args.emplace_back("--save-dir");
		args.emplace_back(*saves);
	}
	// D1DE_SKIP_INTRO=1: no start-up videos, whatever diablo.ini says. Tests, soaks and captures run on the
	// player's settings and wait for the main menu.
	if (host::Environment("D1DE_SKIP_INTRO") == "1")
		args.emplace_back("-n");
	return args;
}

std::mutex g_FatalErrorMutex;
std::string g_FatalError;

// Engine thread. Only the first error is kept: what follows it is usually its consequence.
void StoreFatalError(const char *title, const char *text)
{
	std::lock_guard<std::mutex> lock(g_FatalErrorMutex);
	if (g_FatalError.empty())
		g_FatalError = std::string(title) + "\n\n" + text;
}

// Caller has set g_DiabloThreadRunning.
void LaunchEngineThread(std::vector<std::string> args)
{
	// If a previous engine run was not yet joined, finish it before starting a new one.
	if (g_DiabloThread.Joinable()) {
		g_DiabloThread.Join();
	}

	host::SetFatalErrorHandler(StoreFatalError);
	g_DevilutionXExitStatus = -1;
	const bool started = g_DiabloThread.Start([args = std::move(args)]() mutable {
		std::vector<char *> argv;
		for (std::string &arg : args)
			argv.push_back(arg.data());
		argv.push_back(nullptr);

		if (const std::optional<std::string> assets = host::Environment("D1_ASSETS_DIR"))
			devilution::paths::SetAssetsPath(*assets);
		g_DevilutionXExitStatus = devilution::DiabloMain(static_cast<int>(args.size()), argv.data());
		g_DiabloThreadRunning = false;
	}, EngineStackBytes);
	if (!started) {
		StoreFatalError("Diablo", "The system gave the engine no thread to run on.");
		g_DiabloThreadRunning = false;
	}
}

} // namespace

std::string TakeBridgeFatalError()
{
	std::lock_guard<std::mutex> lock(g_FatalErrorMutex);
	return std::exchange(g_FatalError, {});
}

void SetBridgeDesktopMode(int width, int height, int refreshRate)
{
	SetDesktopMode({ width, height }, refreshRate);
}

void StartDevilutionXThread(const char *basePath)
{
	if (g_DiabloThreadRunning)
		return;

	g_DiabloThreadRunning = true;

#ifndef _WIN32
	// Ctrl+C / `kill`: see d1_term_handler (installed once; signal dispositions are process-wide).
	static bool s_SignalsHooked = false;
	if (!s_SignalsHooked) {
		g_GodotMainThread = pthread_self(); // called from DiabloBridge::init_engine on Godot's main thread
		g_PrevIntHandler = reinterpret_cast<SignalHandler>(signal(SIGINT, d1_term_handler));
		g_PrevTermHandler = reinterpret_cast<SignalHandler>(signal(SIGTERM, d1_term_handler));
		s_SignalsHooked = true;
	}
#endif

	LaunchEngineThread(EngineArgs(basePath));
}

bool StartDevilutionXToolRun(const char *basePath, const std::vector<std::string> &extraArgs)
{
	if (g_DiabloThreadRunning)
		return false;

	g_DiabloThreadRunning = true;
	std::vector<std::string> args = EngineArgs(basePath);
	args.insert(args.end(), extraArgs.begin(), extraArgs.end());
	LaunchEngineThread(std::move(args));
	return true;
}

int GetDevilutionXExitStatus()
{
	return g_DiabloThreadRunning ? -1 : g_DevilutionXExitStatus.load();
}

void PushDevilutionXInput(uint32_t type, uint32_t code, uint32_t state, int32_t x, int32_t y)
{
	std::lock_guard<std::mutex> lock(g_DirectInputMutex);
	g_DirectInputQueue.push_back({ type, code, state, x, y });
}

void BridgeInteractWithItem(int itemId, int tileX, int tileY)
{
	PushBridgeAction(D1BridgeActionType::InteractWithItem, itemId, tileX, tileY);
}

void BridgeInteractWithObject(int objectId, int tileX, int tileY)
{
	PushBridgeAction(D1BridgeActionType::InteractWithObject, objectId, tileX, tileY);
}

void BridgeInteractWithMonster(int monsterId)
{
	PushBridgeAction(D1BridgeActionType::InteractWithMonster, monsterId);
}

void BridgeWalkToTile(int tileX, int tileY)
{
	PushBridgeAction(D1BridgeActionType::WalkToTile, tileX, tileY);
}

bool BridgeDevDebugCommand(int command, int arg)
{
#ifdef _DEBUG
	if (command < 1 || command > 42)
		return false;
	PushBridgeAction(D1BridgeActionType::DevDebugCommand, command, arg);
	return true;
#else
	(void)command;
	(void)arg;
	return false;
#endif
}

std::string BridgeDevClassRules()
{
#ifdef _DEBUG
	static std::atomic<bool> asked { false };
	if (!asked.exchange(true))
		PushBridgeAction(D1BridgeActionType::DevClassRules);
	std::lock_guard<std::mutex> lock(g_BridgeDevClassRulesMutex);
	return g_BridgeDevClassRules;
#else
	return {};
#endif
}

bool BridgeDevSaveHeroCopy(int targetSlot, int suffix)
{
#ifdef _DEBUG
	g_BridgeDevSaveHeroStatus.store(0, std::memory_order_release);
	PushBridgeAction(D1BridgeActionType::DevSaveHeroCopy, targetSlot, suffix);
	return true;
#else
	(void)targetSlot;
	(void)suffix;
	return false;
#endif
}

bool BridgeDevLoadSaveSlot(int slot)
{
#ifdef _DEBUG
	PushBridgeAction(D1BridgeActionType::DevLoadSaveSlot, slot);
	return true;
#else
	(void)slot;
	return false;
#endif
}

int GetBridgeDevSaveHeroStatus()
{
	return g_BridgeDevSaveHeroStatus.load(std::memory_order_acquire);
}

bool BridgeDevWarpToLevel(int level)
{
#ifdef _DEBUG
	PushBridgeAction(D1BridgeActionType::DevWarpToLevel, level);
	return true;
#else
	(void)level;
	return false;
#endif
}

bool CopyD1FrameBytes(uint8_t *dest, size_t maxBytes, uint32_t *outFrameId, int *outW, int *outH)
{
	std::lock_guard<std::mutex> lock(g_D1FrameMutex);
	if (g_D1InternalFrame.empty() || dest == nullptr)
		return false;

	size_t toCopy = std::min(maxBytes, g_D1InternalFrame.size());
	std::memcpy(dest, g_D1InternalFrame.data(), toCopy);

	if (outFrameId) *outFrameId = g_D1EngineData.frameId;
	if (outW) *outW = g_D1EngineData.width;
	if (outH) *outH = g_D1EngineData.height;

	return true;
}

void CopyD1DungeonGrid(int32_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				dest[idx] = static_cast<int32_t>(dPiece[x][y]);
			}
		}
	}
}

void CleanupGodotBridge()
{
	RequestDevilutionXQuit();
}

bool IsDevilutionXRunning()
{
	return g_DiabloThreadRunning.load();
}

bool IsBridgeVideoPlaying()
{
	return movie_playing;
}

bool IsGameRunningLive()
{
	return gbRunGame && (GetBridgeMenuMode() == D1MenuMode::None);
}

bool IsDevilutionXQuitRequested()
{
	return g_D1EngineQuitRequested.load();
}

void RequestDevilutionXQuit()
{
	if (!g_D1EngineQuitRequested.exchange(true)) {
		// Break DiabloMain's event loop (mainmenu_loop) so the engine thread exits
		// promptly via the pushed Quit event.
		host::Event quitEv;
		quitEv.type = host::EventType::Quit;
		host::PushEvent(quitEv);
	}
	// Join whenever called off the engine thread, also when the engine asked to quit first (diablo_quit() sets
	// g_D1EngineQuitRequested itself): skipping the join then left g_DiabloThread running into
	// the static destruction (plan item 15). A second call finds it joined.
	const bool onEngineThread = g_DiabloThread.IsCurrent();
	if (!onEngineThread && g_DiabloThread.Joinable()) {
		// Wait (bounded) for the engine thread to finish its wind-down after the Quit event, then JOIN
		// it so it is fully stopped BEFORE Godot tears down what the thread still uses.
		// Detaching (the previous approach) left the thread racing with Godot's shutdown ->
		// SIGSEGV at static destruction. If the thread does not finish within the timeout, fall
		// back to detach to avoid an infinite hang.
		bool finished = false;
		for (int i = 0; i < 100; ++i) { // up to ~5s
			if (!g_DiabloThreadRunning.load()) { finished = true; break; }
			std::this_thread::sleep_for(std::chrono::milliseconds(50));
		}
		if (finished) {
			g_DiabloThread.Join();
		} else {
			std::fprintf(stderr, "[render_bridge] engine thread did not stop within 5 s of the quit request; detaching it\n");
			g_DiabloThread.Detach(); // fallback: avoid infinite hang if thread did not wind down
		}
	}
	g_DiabloThreadRunning = false;
}

namespace {
std::mutex g_AudioEventMutex;
std::vector<D1AudioEvent> g_AudioEventQueue;
} // namespace

void PushDevilutionXAudioEvent(D1AudioEvent::Type type, const char *path, int32_t volume, int32_t pan, int32_t tileX, int32_t tileY, bool hasPos, bool mayOverlap)
{
	std::lock_guard<std::mutex> lock(g_AudioEventMutex);
	D1AudioEvent ev;
	ev.type = type;
	ev.path[0] = '\0';
	if (path != nullptr) {
		std::strncpy(ev.path, path, sizeof(ev.path) - 1);
		ev.path[sizeof(ev.path) - 1] = '\0';
	}
	ev.volume = volume;
	ev.pan = pan;
	ev.tileX = tileX;
	ev.tileY = tileY;
	ev.hasPos = hasPos;
	ev.mayOverlap = mayOverlap;
	g_AudioEventQueue.push_back(ev);
}

size_t PopDevilutionXAudioEvents(D1AudioEvent *outEvents, size_t maxEvents)
{
	std::lock_guard<std::mutex> lock(g_AudioEventMutex);
	if (outEvents == nullptr || maxEvents == 0 || g_AudioEventQueue.empty())
		return 0;
	size_t count = std::min(maxEvents, g_AudioEventQueue.size());
	for (size_t i = 0; i < count; ++i) {
		outEvents[i] = g_AudioEventQueue[i];
	}
	g_AudioEventQueue.erase(g_AudioEventQueue.begin(), g_AudioEventQueue.begin() + count);
	return count;
}

namespace {

host::PcmRing g_VideoPcmRing;
std::atomic<bool> g_VideoAudioActive { false };
std::atomic<int> g_VideoAudioId { 0 };

} // namespace

host::PcmRing &GetVideoPcmRing()
{
	return g_VideoPcmRing;
}

void BeginVideoAudio(int sampleRate, int channels)
{
	constexpr int BufferSeconds = 2;
	g_VideoPcmRing.Reset(sampleRate, channels, static_cast<size_t>(sampleRate) * BufferSeconds);
	++g_VideoAudioId;
	g_VideoAudioActive = true;
}

void EndVideoAudio()
{
	if (!g_VideoAudioActive.exchange(false))
		return;
	static const bool logged = host::Environment("D1DE_LOG_VIDEO_AUDIO").has_value();
	if (logged)
		Log("Video sound {} ended: {} Hz, {} channel(s), dropped={}", g_VideoAudioId.load(), g_VideoPcmRing.SampleRate(), g_VideoPcmRing.Channels(), g_VideoPcmRing.DroppedFrames());
	g_VideoPcmRing.Reset(0, 0, 0);
}

bool IsVideoAudioActive()
{
	return g_VideoAudioActive;
}

int GetVideoAudioId()
{
	return g_VideoAudioId;
}

std::vector<uint8_t> LoadDevilutionXAsset(const char *path)
{
	if (path == nullptr || path[0] == '\0')
		return {};

	AssetRef ref = FindAsset(path);
	if (!ref.ok())
		return {};

	size_t sz = ref.size();
	if (sz == 0)
		return {};

	AssetHandle handle = OpenAsset(std::move(ref), /*threadsafe=*/true);
	if (!handle.ok())
		return {};

	std::vector<uint8_t> buffer(sz);
	if (!handle.read(buffer.data(), sz))
		return {};

	return buffer;
}

// Native Godot Diablo IV Inventory Bridge Synchronization
static std::atomic<uint32_t> g_InventoryVersion { 1 };

uint32_t GetInventoryVersion()
{
	return g_InventoryVersion.load();
}

void UseBeltSlot(int slotIndex)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	if (pcurs > CURSOR_HAND && pcurs < CURSOR_FIRSTITEM) {
		NewCursor(CURSOR_HAND);
		CalcPlrInv(*MyPlayer, true);
		g_InventoryVersion.fetch_add(1);
		return;
	}
	if (slotIndex < 0 || slotIndex >= 8)
		return;
	Player &myPlayer = *MyPlayer;
	if (!myPlayer.SpdList[slotIndex].isEmpty() && myPlayer.SpdList[slotIndex]._itype != ItemType::Gold) {
		int prevCurs = pcurs;
		const int8_t prevCursInv = pcursinvitem;
		pcurs = CURSOR_HAND;
		// R-5b: StartGoldDrop (inv.cpp) picks the stack from pcursinvitem; the engine's mouse path keeps it
		// in sync every frame, the Godot panels do not - set it around the use so item use sees the slot.
		pcursinvitem = INVITEM_BELT_FIRST + slotIndex;
		UseInvItem(INVITEM_BELT_FIRST + slotIndex);
		pcursinvitem = prevCursInv;
		if (pcurs == CURSOR_HAND) {
			pcurs = prevCurs;
		}
		CalcPlrInv(myPlayer, true);
		g_InventoryVersion.fetch_add(1);
	}
}

void ClickBeltSlot(int slotIndex)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	if (slotIndex < 0 || slotIndex >= 8)
		return;
	Player &player = *MyPlayer;
	if (player._pmode == PM_DEATH || player._pmode == PM_QUIT)
		return;

	if (player.HoldItem.isEmpty()) {
		// Pick up item from belt onto cursor
		Item &beltItem = player.SpdList[slotIndex];
		if (!beltItem.isEmpty()) {
			player.HoldItem = beltItem;
			player.RemoveSpdBarItem(slotIndex);
			PlaySFX(IS_IGRAB);
			NewCursor(player.HoldItem);
			NetSendCmdChBeltItem(false, slotIndex);
		}
	} else {
		// Place held item into belt slot or swap
		if (CanBePlacedOnBelt(player.HoldItem)) {
			if (player.SpdList[slotIndex].isEmpty()) {
				player.SpdList[slotIndex] = player.HoldItem.pop();
			} else {
				std::swap(player.SpdList[slotIndex], player.HoldItem);
			}
			PlaySFX(ItemInvSnds[ItemCAnimTbl[player.SpdList[slotIndex]._iCurs]]);
			NewCursor(player.HoldItem);
			NetSendCmdChBeltItem(false, slotIndex);
		}
	}
	CalcPlrInv(player, true);
	g_InventoryVersion.fetch_add(1);
}

std::vector<uint8_t> GetSpellIconRgba(int spellId, int spellType)
{
	if (!gbRunGame || spellId <= 0 || spellId > static_cast<int>(SpellID::LAST))
		return {};

	// system_palette holds the active, gamma-corrected master palette loaded from town/dungeon data
	const auto &pal = sgbFadedIn.load() ? system_palette : orig_palette;
	bool paletteReady = false;
	for (int i = 16; i < 256; ++i) {
		if (pal[i].r > 40 || pal[i].g > 40 || pal[i].b > 40) {
			paletteReady = true;
			break;
		}
	}
	if (!paletteReady)
		return {};

	if (!HasLargeSpellIcons()) {
		LoadLargeSpellIcons();
		if (!HasLargeSpellIcons())
			return {};
	}

	OwnedSurface surface(56, 56);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	SpellType st = static_cast<SpellType>(spellType);
	if (st == SpellType::Invalid || static_cast<int>(st) < 0 || static_cast<int>(st) > 3) {
		st = SpellType::Spell;
	}
	SetSpellTrans(st);
	DrawLargeSpellIcon(surface, { 0, 55 }, static_cast<SpellID>(spellId));

	bool hasPixels = false;
	std::vector<uint8_t> rgba(56 * 56 * 4, 0);
	for (int y = 0; y < 56; ++y) {
		const uint8_t *src = surface.at(0, y);
		uint8_t *dst = rgba.data() + (y * 56 * 4);
		for (int x = 0; x < 56; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				if (c.r > 30 || c.g > 30 || c.b > 30) {
					hasPixels = true;
				}
				dst[x * 4 + 0] = c.r;
				dst[x * 4 + 1] = c.g;
				dst[x * 4 + 2] = c.b;
				dst[x * 4 + 3] = 255;
			}
		}
	}
	if (!hasPixels)
		return {};

	return rgba;
}

D1ItemIconRgba GetBeltItemIconRgba(int slotIndex)
{
	if (!gbRunGame || MyPlayer == nullptr || slotIndex < 0 || slotIndex >= 8)
		return {};

	if (MyPlayer->SpdList[slotIndex].isEmpty())
		return {};

	const Item &item = MyPlayer->SpdList[slotIndex];
	int cursId = item._iCurs + CURSOR_FIRSTITEM;
	const ClxSprite sprite = GetInvItemSprite(cursId);
	int w = sprite.width();
	int h = sprite.height();
	if (w <= 0 || h <= 0 || w > 64 || h > 64)
		return {};

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	ClxDraw(surface, { 0, h - 1 }, sprite);

	const auto &pal = sgbFadedIn.load() ? system_palette : orig_palette;
	D1ItemIconRgba res;
	res.width = w;
	res.height = h;
	res.rgba.resize(w * h * 4, 0);

	bool hasPixels = false;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		uint8_t *dst = res.rgba.data() + (y * w * 4);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				hasPixels = true;
				dst[x * 4 + 0] = c.r;
				dst[x * 4 + 1] = c.g;
				dst[x * 4 + 2] = c.b;
				dst[x * 4 + 3] = 255;
			}
		}
	}
	if (!hasPixels)
		return {};

	return res;
}

std::vector<AvailableSpellItem> GetAvailableSpells()
{
	// Called from d1de_hud.gd every frame while the engine thread writes _pMemSpells /
	// _pAblSpells on level-up and book reads.
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || !IsBridgeSafeToRead())
		return {};

	std::vector<AvailableSpellItem> result;
	Player &myPlayer = *MyPlayer;

	for (auto i : enum_values<SpellType>()) {
		uint64_t mask = 0;
		switch (static_cast<SpellType>(i)) {
		case SpellType::Skill:
			mask = myPlayer._pAblSpells;
			break;
		case SpellType::Spell:
			mask = myPlayer._pMemSpells;
			break;
		case SpellType::Scroll:
			mask = myPlayer._pScrlSpells;
			break;
		case SpellType::Charges:
			mask = myPlayer._pISpells;
			break;
		default:
			continue;
		}

		int8_t j = static_cast<int8_t>(SpellID::Firebolt);
		for (uint64_t spl = 1; j < NUM_SPELLS; spl <<= 1, j++) {
			if ((mask & spl) == 0)
				continue;
			SpellID splId = static_cast<SpellID>(j);
			AvailableSpellItem item;
			item.id = static_cast<int>(splId);
			item.type = static_cast<int>(i);
			string_view name = pgettext("spell", GetSpellData(splId).sNameText);
			std::strncpy(item.name, name.data(), std::min(sizeof(item.name) - 1, name.size()));
			item.name[std::min(sizeof(item.name) - 1, name.size())] = '\0';
			if (static_cast<SpellType>(i) == SpellType::Spell) {
				item.manaCost = PaysWithLife(myPlayer, splId) ? 0 : GetManaAmount(myPlayer, splId) >> 6;
				item.lifeCost = LifePriceOf(myPlayer, splId);
			} else {
				item.manaCost = 0;
			}

			for (size_t t = 0; t < NumHotkeys; t++) {
				if (t != RightButtonPlace && myPlayer._pSplHotKey[t] == splId && myPlayer._pSplTHotKey[t] == static_cast<SpellType>(i)) {
					std::snprintf(item.hotkey, sizeof(item.hotkey), "F%zu", t + 1);
					break;
				}
			}

			result.push_back(item);
		}
	}
	return result;
}

std::vector<BeltItemData> GetBeltItemsLive()
{
	// Called from d1de_hud.gd / d1de_inventory.gd every frame while belt use and inventory
	// swaps mutate MyPlayer->SpdList.
	ScopedBridgeStateLock lock;
	std::vector<BeltItemData> result(8);
	if (!IsBridgeSafeToRead())
		return result;
	for (size_t i = 0; i < 8; ++i) {
		result[i].slot = static_cast<int>(i);
		if (gbRunGame && MyPlayer != nullptr && i < sizeof(MyPlayer->SpdList) / sizeof(MyPlayer->SpdList[0]) && !MyPlayer->SpdList[i].isEmpty()) {
			const Item &item = MyPlayer->SpdList[i];
			int type = 11;
			if (item._iMiscId == IMISC_HEAL) type = 1;
			else if (item._iMiscId == IMISC_FULLHEAL) type = 2;
			else if (item._iMiscId == IMISC_MANA) type = 3;
			else if (item._iMiscId == IMISC_FULLMANA) type = 4;
			else if (item._iMiscId == IMISC_REJUV) type = 5;
			else if (item._iMiscId == IMISC_FULLREJUV) type = 6;
			else if (item._iMiscId > IMISC_OILFIRST && item._iMiscId < IMISC_OILLAST) type = 9;
			else if (item.isScroll()) type = 8;
			else if (item.isRune()) type = 10;
			else if (item._iMiscId == IMISC_ELIXSTR || item._iMiscId == IMISC_ELIXMAG || item._iMiscId == IMISC_ELIXDEX || item._iMiscId == IMISC_ELIXVIT) type = 7;
			result[i].type = type;
			result[i].count = 1;
			std::strncpy(result[i].name, item._iIName, 63);
			result[i].name[63] = '\0';
		} else {
			result[i].type = g_D1EngineData.beltTypes[i];
			result[i].count = g_D1EngineData.beltCounts[i];
			std::strncpy(result[i].name, g_D1EngineData.beltNames[i], 63);
			result[i].name[63] = '\0';
		}
	}
	return result;
}

void SelectSpell(int spellId, int spellType)
{
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	MyPlayer->_pRSpell = static_cast<SpellID>(spellId);
	MyPlayer->_pRSplType = static_cast<SpellType>(spellType);
	if (MyPlayer->_pRSplType == SpellType::Spell || MyPlayer->_pRSplType == SpellType::Skill) {
		MyPlayer->_pPrevRSpell = MyPlayer->_pRSpell;
		MyPlayer->_pPrevRSplType = MyPlayer->_pRSplType;
	}
	spselflag = false;
	RedrawEverything();
}

void BindSpellHotkey(int spellId, int spellType, int slotIdx)
{
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	if (slotIdx < 0 || slotIdx >= static_cast<int>(NumHotkeys))
		return;

	if (slotIdx == RightButtonPlace) {
		SelectSpell(spellId, spellType);
		return;
	}

	Player &myPlayer = *MyPlayer;
	SpellID splId = static_cast<SpellID>(spellId);
	SpellType splType = static_cast<SpellType>(spellType);

	// If already bound to this slot, unbind it
	if (myPlayer._pSplHotKey[slotIdx] == splId && myPlayer._pSplTHotKey[slotIdx] == splType) {
		myPlayer._pSplHotKey[slotIdx] = SpellID::Invalid;
		myPlayer._pSplTHotKey[slotIdx] = SpellType::Invalid;
		return;
	}

	// Remove this spell from any other hotkey slot
	for (size_t i = 0; i < NumHotkeys; ++i) {
		if (myPlayer._pSplHotKey[i] == splId && myPlayer._pSplTHotKey[i] == splType) {
			myPlayer._pSplHotKey[i] = SpellID::Invalid;
			myPlayer._pSplTHotKey[i] = SpellType::Invalid;
		}
	}

	myPlayer._pSplHotKey[slotIdx] = splId;
	myPlayer._pSplTHotKey[slotIdx] = splType;
}

/** The spell on a quick-cast key, if the hero can still use it. */
static bool HotkeySpell(int slotIdx, SpellID &spell, SpellType &spellType)
{
	if (!gbRunGame || MyPlayer == nullptr)
		return false;
	if (slotIdx < 0 || slotIdx >= static_cast<int>(NumHotkeys))
		return false;

	Player &myPlayer = *MyPlayer;
	spell = slotIdx == RightButtonPlace ? myPlayer._pRSpell : myPlayer._pSplHotKey[slotIdx];
	spellType = slotIdx == RightButtonPlace ? myPlayer._pRSplType : myPlayer._pSplTHotKey[slotIdx];

	if (!IsValidSpell(spell) || spellType == SpellType::Invalid)
		return false;

	// Verify player still has access to this spell / scroll / charges
	uint64_t spells = 0;
	switch (spellType) {
	case SpellType::Skill:
		spells = myPlayer._pAblSpells;
		break;
	case SpellType::Spell:
		spells = myPlayer._pMemSpells;
		break;
	case SpellType::Scroll:
		spells = myPlayer._pScrlSpells;
		break;
	case SpellType::Charges:
		spells = myPlayer._pISpells;
		break;
	default:
		return false;
	}

	return (spells & GetSpellBitmask(spell)) != 0;
}

void QuickCastHotkey(int slotIdx)
{
	SpellID spell;
	SpellType spellType;
	if (!HotkeySpell(slotIdx, spell, spellType))
		return;

	CheckPlrSpell(false, spell, spellType);
	RedrawEverything();
}

/**
 * A choice among his things for what waits for one. Unlike a click it does nothing without a question (a click would take
 * the item up), nor on a place without an item.
 */
void UseCursorOnItem(int container, int index)
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr || IsNoneOf(pcurs, CURSOR_IDENTIFY, CURSOR_REPAIR, CURSOR_RECHARGE, CURSOR_OIL))
		return;
	const Player &player = *MyPlayer;
	switch (container) {
	case 0:
		if (index >= 0 && index < NUM_INVLOC && !player.InvBody[index].isEmpty())
			ClickInventorySlot(0, index);
		break;
	case 1:
		if (index >= 0 && index < InventoryGridCells && player.InvGrid[index] != 0)
			ClickInventorySlot(1, index);
		break;
	case 3:
		if (IsStashOpen && index >= 0 && index < 100 && Stash.GetItemIdAtPosition({ index % 10, index / 10 }) != StashStruct::EmptyCell)
			ClickStashSlot(index);
		break;
	default:
		break;
	}
}

void CastHotkeyAt(int slotIdx, const Point *cell)
{
	SpellID spell;
	SpellType spellType;
	if (HotkeySpell(slotIdx, spell, spellType))
		TouchCast(spell, spellType, cell);
}

void CastFromBar(int slotIdx)
{
	SpellID spell;
	SpellType spellType;
	if (HotkeySpell(slotIdx, spell, spellType))
		CastWithoutPointer(spell, spellType, nullptr);
}

static std::mutex g_VisualEventMutex;
static std::vector<D1VisualEvent> g_VisualEventQueue;

static std::mutex g_CombatEventMutex;
static std::vector<D1CombatEvent> g_CombatEventQueue;
static std::atomic<bool> g_NextHitIsCrit { false };

void SetNextHitIsCrit(bool isCrit)
{
	g_NextHitIsCrit.store(isCrit, std::memory_order_release);
}

bool GetAndClearNextHitIsCrit()
{
	// Read-modify-write across threads: engine thread sets it, Godot thread consumes it.
	// exchange() makes the consume atomic; a plain read-then-clear could drop a hit that
	// arrived in between, or report the same crit twice.
	return g_NextHitIsCrit.exchange(false, std::memory_order_acq_rel);
}

static bool IsTorchOrFireObject(int objType)
{
	switch (objType) {
	case OBJ_TORCHL:
	case OBJ_TORCHR:
	case OBJ_TORCHL2:
	case OBJ_TORCHR2:
	case OBJ_L1LIGHT:
	case OBJ_SKFIRE:
	case OBJ_CANDLE1:
	case OBJ_CANDLE2:
	case OBJ_CANDLEO:
	case OBJ_BOOKCANDLE:
	case OBJ_STORYCANDLE:
	case OBJ_L5CANDLE:
	case OBJ_BCROSS:
	case OBJ_TBCROSS:
	case OBJ_FLAMEHOLE:
		return true;
	default:
		return false;
	}
}

void PushVisualEvent(uint32_t type, Point tile, Displacement offset, Direction dir, float intensity)
{
	// Resurrected Effects ON/OFF (Options): when disabled no VFX are queued in any display mode.
	if (*sgOptions.Resurrected.resurrectedEffects == false)
		return;

	Point screenPos = TileToScreenCoords(tile, offset);
	int yOffset = 22;
	if (CurrentZoomMode == ZoomMode::Balanced_1_5x) yOffset = 33;
	else if (CurrentZoomMode == ZoomMode::Zoomed_2x) yOffset = 44;
	else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) yOffset = 55;
	else if (CurrentZoomMode == ZoomMode::MacroClose_3x) yOffset = 66;
	screenPos.y -= yOffset;

	float normX = (gnScreenWidth > 0) ? (static_cast<float>(screenPos.x) / static_cast<float>(gnScreenWidth)) : 0.5f;
	float normY = (gnScreenHeight > 0) ? (static_cast<float>(screenPos.y) / static_cast<float>(gnScreenHeight)) : 0.5f;

	Displacement dirDisp = Displacement(dir);
	float len = std::sqrt(static_cast<float>(dirDisp.deltaX * dirDisp.deltaX + dirDisp.deltaY * dirDisp.deltaY));
	float dx = 0.0f;
	float dy = -1.0f;
	if (len > 0.001f) {
		dx = static_cast<float>(dirDisp.deltaX) / len;
		dy = static_cast<float>(dirDisp.deltaY) / len;
	}

	D1VisualEvent ev;
	ev.type = type;
	ev.normX = normX;
	ev.normY = normY;
	ev.tileX = tile.x;
	ev.tileY = tile.y;
	ev.dirX = dx;
	ev.dirY = dy;
	ev.intensity = intensity;

	std::lock_guard<std::mutex> lock(g_VisualEventMutex);
	if (g_VisualEventQueue.size() < 64) {
		g_VisualEventQueue.push_back(ev);
	}
}

std::vector<D1VisualEvent> DrainVisualEvents()
{
	std::vector<D1VisualEvent> result;
	std::lock_guard<std::mutex> lock(g_VisualEventMutex);
	result.swap(g_VisualEventQueue);
	return result;
}

void PushCombatEvent(const D1CombatEvent &event)
{
	std::lock_guard<std::mutex> lock(g_CombatEventMutex);
	if (g_CombatEventQueue.size() < 128) {
		g_CombatEventQueue.push_back(event);
	}
}

std::vector<D1CombatEvent> DrainCombatEvents()
{
	std::vector<D1CombatEvent> result;
	std::lock_guard<std::mutex> lock(g_CombatEventMutex);
	result.swap(g_CombatEventQueue);
	return result;
}

std::vector<D1EngineLight> GetActiveEngineLights()
{
	ScopedBridgeStateLock lock;
	std::vector<D1EngineLight> lights;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr || gnScreenWidth <= 0 || gnScreenHeight <= 0)
		return lights;

	// 1. Hero Torch (Type 0)
	{
		D1EngineLight heroLight;
		heroLight.normX = g_D1EngineData.playerNormX;
		heroLight.normY = g_D1EngineData.playerNormY;
		heroLight.radius = static_cast<float>(MyPlayer->_pLightRad);
		heroLight.type = 0; // Hero Torch
		heroLight.tileX = MyPlayer->position.tile.x;
		heroLight.tileY = MyPlayer->position.tile.y;
		lights.push_back(heroLight);
	}

	// 2. Static Dungeon Torches, Braziers & Candles (Type 1)
	int objCount = std::min(ActiveObjectCount, MAXOBJECTS);
	for (int i = 0; i < objCount; ++i) {
		int oi = ActiveObjects[i];
		if (oi < 0 || oi >= MAXOBJECTS)
			continue;
		const Object &obj = Objects[oi];
		if (!IsTorchOrFireObject(obj._otype))
			continue;

		Point screenPos = TileToScreenCoords(obj.position);
		int yOffset = 22;
		if (obj._otype == OBJ_TORCHL || obj._otype == OBJ_TORCHR || obj._otype == OBJ_TORCHL2 || obj._otype == OBJ_TORCHR2) {
			yOffset = 60;
		} else if (obj._otype == OBJ_L1LIGHT) {
			yOffset = 76;
		} else if (obj._otype == OBJ_SKFIRE) {
			yOffset = 32;
		}

		if (CurrentZoomMode == ZoomMode::Balanced_1_5x) yOffset = (yOffset * 3) / 2;
		else if (CurrentZoomMode == ZoomMode::Zoomed_2x) yOffset *= 2;
		else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) yOffset = (yOffset * 5) / 2;
		else if (CurrentZoomMode == ZoomMode::MacroClose_3x) yOffset *= 3;
		screenPos.y -= yOffset;

		float normX = static_cast<float>(screenPos.x) / static_cast<float>(gnScreenWidth);
		float normY = static_cast<float>(screenPos.y) / static_cast<float>(gnScreenHeight);

		if (normX < -0.2f || normX > 1.2f || normY < -0.2f || normY > 1.2f)
			continue;

		float rad = 8.0f;
		if (obj._otype == OBJ_L1LIGHT || obj._otype == OBJ_SKFIRE) rad = 7.0f;
		else if (obj._otype == OBJ_CANDLE1 || obj._otype == OBJ_CANDLE2 || obj._otype == OBJ_CANDLEO || obj._otype == OBJ_BOOKCANDLE || obj._otype == OBJ_STORYCANDLE || obj._otype == OBJ_L5CANDLE) rad = 4.0f;

		D1EngineLight el;
		el.normX = normX;
		el.normY = normY;
		el.radius = rad;
		el.tileX = obj.position.x;
		el.tileY = obj.position.y;
		el.type = 1;
		lights.push_back(el);

		if (lights.size() >= 16)
			break;
	}

	// 3. Dynamic Engine Lights (Missiles, Spells, Special Lights) (Type 2)
	for (int i = 0; i < ActiveLightCount; ++i) {
		int lid = ActiveLights[i];
		if (lid < 0 || lid >= MAXLIGHTS) continue;
		const Light &light = Lights[lid];
		if (light.isInvalid) continue;

		// Skip hero torch
		if (lid == MyPlayer->lightId) continue;
		if (light.position.tile == MyPlayer->position.tile) continue;

		Point screenPos = TileToScreenCoords(light.position.tile, light.position.offset);
		float normX = static_cast<float>(screenPos.x) / static_cast<float>(gnScreenWidth);
		float normY = static_cast<float>(screenPos.y) / static_cast<float>(gnScreenHeight);

		if (normX < -0.25f || normX > 1.25f || normY < -0.25f || normY > 1.25f)
			continue;

		D1EngineLight el;
		el.normX = normX;
		el.normY = normY;
		el.radius = static_cast<float>(light.radius);
		el.tileX = light.position.tile.x;
		el.tileY = light.position.tile.y;
		el.type = 2; // Missile/Spell
		lights.push_back(el);

		if (lights.size() >= 24)
			break;
	}

	return lights;
}

std::vector<D1WallOccluder> GetActiveWallOccluders()
{
	ScopedBridgeStateLock lock;
	std::vector<D1WallOccluder> occluders;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr || gnScreenWidth <= 0 || gnScreenHeight <= 0)
		return occluders;

	auto lights = GetActiveEngineLights();
	bool visited[112][112] = { false };

	for (const auto &light : lights) {
		int startX = std::max(0, light.tileX - 6);
		int endX = std::min(111, light.tileX + 6);
		int startY = std::max(0, light.tileY - 6);
		int endY = std::min(111, light.tileY + 6);

		for (int y = startY; y <= endY; ++y) {
			for (int x = startX; x <= endX; ++x) {
				if (visited[x][y]) continue;
				visited[x][y] = true;

				if (TileHasAny(dPiece[x][y], TileProperties::BlockLight)) {
					Point screenPos = TileToScreenCoords(Point{ x, y });
					int yOffset = 16;
					if (CurrentZoomMode == ZoomMode::Balanced_1_5x) yOffset = 24;
					else if (CurrentZoomMode == ZoomMode::Zoomed_2x) yOffset = 32;
					else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) yOffset = 40;
					else if (CurrentZoomMode == ZoomMode::MacroClose_3x) yOffset = 48;
					screenPos.y -= yOffset;

					float normX = static_cast<float>(screenPos.x) / static_cast<float>(gnScreenWidth);
					float normY = static_cast<float>(screenPos.y) / static_cast<float>(gnScreenHeight);
					if (normX >= -0.1f && normX <= 1.1f && normY >= -0.1f && normY <= 1.1f) {
						occluders.push_back(D1WallOccluder{ normX, normY });
						if (occluders.size() >= 64)
							return occluders;
					}
				}
			}
		}
	}
	return occluders;
}

D1PactState GetPactState()
{
	ScopedBridgeStateLock lock;
	D1PactState state;
	if (!IsBridgeSafeToRead() || MyPlayer->_pClass != HeroClass::Warlock)
		return state;
	const Player &player = *MyPlayer;
	state.here = true;
	state.fullMaxLife = FullMaxLife(player) >> 6;
	state.heldLife = state.fullMaxLife - (player._pMaxHP >> 6);
	state.limit = BindLimit(player._pLevel);
	const DemonView demon = ViewDemon(player);
	state.demonId = demon.here ? player.getId() : -1;
	state.demonStage = demon.stage;
	state.demonHp = demon.life >> 6;
	state.demonMaxHp = demon.maxLife >> 6;
	state.demonName = std::string(pgettext("monster", MonstersData[MT_PACT1 + demon.stage].name));
	state.demonAlive = HasDemon(player);
	const DemonNumbers numbers = OwnDemon(player._pLevel);
	state.demonToHit = numbers.toHit;
	state.demonMinDamage = FuryActive(player) ? DamageInFury(numbers.leastDamage) : numbers.leastDamage;
	state.demonMaxDamage = FuryActive(player) ? DamageInFury(numbers.mostDamage) : numbers.mostDamage;
	state.demonArmor = numbers.armour;
	state.fury = FuryLeft();
	state.furyOnHim = FuryOnHim(player);
	state.bound = BoundDemons();
	state.waiting = static_cast<int>(LeftDemons().size());
	for (const int id : state.bound) {
		const Monster &monster = Monsters[id];
		state.boundOnes.push_back({ std::string(monster.name()), monster.hitPoints >> 6, monster.maxHitPoints >> 6 });
	}
	for (size_t i = 0; leveltype != DTYPE_TOWN && i < ActiveMonsterCount; i++) {
		if (CanBind(player, Monsters[ActiveMonsters[i]]) == BindResult::Ok)
			state.bindable.push_back(ActiveMonsters[i]);
	}
	return state;
}

D1CharacterInfo GetCharacterInfo()
{
	ScopedBridgeStateLock lock;
	D1CharacterInfo info;
	if (MyPlayer == nullptr)
		return info;

	Player &p = *MyPlayer;
	std::strncpy(info.name, p._pName, sizeof(info.name) - 1);
	info.playerClass = static_cast<int>(p._pClass);
	info.level = p._pLevel;
	info.exp = p._pExperience;
	info.nextExp = p._pNextExper;
	info.gold = p._pGold;

	info.strBase = p._pBaseStr;
	info.strNow = p._pStrength;
	info.strMax = p.GetMaximumAttributeValue(CharacterAttribute::Strength);

	info.magBase = p._pBaseMag;
	info.magNow = p._pMagic;
	info.magMax = p.GetMaximumAttributeValue(CharacterAttribute::Magic);

	info.dexBase = p._pBaseDex;
	info.dexNow = p._pDexterity;
	info.dexMax = p.GetMaximumAttributeValue(CharacterAttribute::Dexterity);

	info.vitBase = p._pBaseVit;
	info.vitNow = p._pVitality;
	info.vitMax = p.GetMaximumAttributeValue(CharacterAttribute::Vitality);

	info.statPts = p._pStatPts;

	info.hp = p._pHitPoints >> 6;
	info.maxHp = p._pMaxHP >> 6;
	info.mana = p._pMana >> 6;
	info.maxMana = p._pMaxMana >> 6;

	info.armor = p.GetArmor() + p._pLevel * 2;
	info.toHit = (p.InvBody[INVLOC_HAND_LEFT]._itype == ItemType::Bow) ? p.GetRangedToHit() : p.GetMeleeToHit();

	int damageMod = p._pIBonusDamMod;
	if (p.InvBody[INVLOC_HAND_LEFT]._itype == ItemType::Bow && p._pClass != HeroClass::Rogue) {
		damageMod += p._pDamageMod / 2;
	} else {
		damageMod += p._pDamageMod;
	}
	info.dmgMin = p._pIMinDam + p._pIBonusDam * p._pIMinDam / 100 + damageMod;
	info.dmgMax = p._pIMaxDam + p._pIBonusDam * p._pIMaxDam / 100 + damageMod;

	info.resMagic = p._pMagResist;
	info.resFire = p._pFireResist;
	info.resLightning = p._pLghtResist;

	return info;
}

void AddAttributePoint(int attrIdx)
{
	if (MyPlayer == nullptr || MyPlayer->_pStatPts <= 0)
		return;

	CharacterAttribute attr = static_cast<CharacterAttribute>(attrIdx);
	if (MyPlayer->GetBaseAttributeValue(attr) >= MyPlayer->GetMaximumAttributeValue(attr))
		return;

	switch (attr) {
	case CharacterAttribute::Strength:
		NetSendCmdParam1(true, CMD_ADDSTR, 1);
		MyPlayer->_pStatPts -= 1;
		break;
	case CharacterAttribute::Magic:
		NetSendCmdParam1(true, CMD_ADDMAG, 1);
		MyPlayer->_pStatPts -= 1;
		break;
	case CharacterAttribute::Dexterity:
		NetSendCmdParam1(true, CMD_ADDDEX, 1);
		MyPlayer->_pStatPts -= 1;
		break;
	case CharacterAttribute::Vitality:
		NetSendCmdParam1(true, CMD_ADDVIT, 1);
		MyPlayer->_pStatPts -= 1;
		break;
	}
}

bool IsCharacterSheetOpen()
{
	return chrflag;
}

void ToggleCharacterSheet()
{
	PlaySFX(IS_TITLEMOV);
	chrflag = !chrflag;
	if (chrflag && QuestLogIsOpen)
		QuestLogIsOpen = false;
}

bool IsQuestLogOpen()
{
	return QuestLogIsOpen;
}

void ToggleQuestLog()
{
	PlaySFX(IS_TITLEMOV);
	QuestLogIsOpen = !QuestLogIsOpen;
	if (QuestLogIsOpen) {
		if (chrflag) chrflag = false;
		StartQuestlog();
	}
}

bool IsInventoryOpen()
{
	return invflag;
}

void ToggleInventory()
{
	PlaySFX(IS_TITLEMOV);
	sbookflag = false;
	CloseGoldWithdraw();
	CloseStash();
	if (invflag && MyPlayer != nullptr && !MyPlayer->HoldItem.isEmpty()) {
		devilution::TryDropItem();
		if (pcurs > CURSOR_HAND)
			NewCursor(CURSOR_HAND);
	}
	invflag = !invflag;
	if (DropGoldFlag) {
		CloseGoldDrop();
	}
}

void SetActiveUiPanel(int panel)
{
	if (!gbRunGame) return;
	// panel: 0 = Character, 1 = Inventory, 2 = SpellBook, 3 = QuestLog, -1 = Close all
	if (panel == -1) {
		CloseAllUiPanels();
		return;
	}
	PlaySFX(IS_TITLEMOV);
	if (panel != 0 && chrflag) chrflag = false;
	if (panel != 1 && invflag) {
		if (MyPlayer != nullptr && !MyPlayer->HoldItem.isEmpty()) {
			devilution::TryDropItem();
			if (pcurs > CURSOR_HAND)
				NewCursor(CURSOR_HAND);
		}
		invflag = false;
		CloseGoldWithdraw();
		CloseStash();
		if (DropGoldFlag) CloseGoldDrop();
	}
	if (panel != 2 && sbookflag) sbookflag = false;
	if (panel != 3 && QuestLogIsOpen) QuestLogIsOpen = false;

	if (panel == 0 && !chrflag) chrflag = true;
	if (panel == 1 && !invflag) {
		invflag = true;
		CloseGoldWithdraw();
		CloseStash();
		if (DropGoldFlag) CloseGoldDrop();
	}
	if (panel == 2 && !sbookflag) sbookflag = true;
	if (panel == 3 && !QuestLogIsOpen) StartQuestlog();
}

void CloseAllUiPanels()
{
	if (!gbRunGame) return;
	bool had_open = chrflag || invflag || sbookflag || QuestLogIsOpen;
	if (chrflag) chrflag = false;
	if (invflag) {
		if (MyPlayer != nullptr && !MyPlayer->HoldItem.isEmpty()) {
			devilution::TryDropItem();
			if (pcurs > CURSOR_HAND)
				NewCursor(CURSOR_HAND);
		}
		invflag = false;
		CloseGoldWithdraw();
		CloseStash();
		if (DropGoldFlag) CloseGoldDrop();
	}
	if (sbookflag) sbookflag = false;
	if (QuestLogIsOpen) QuestLogIsOpen = false;
	if (had_open) PlaySFX(IS_TITLEMOV);
}

// RC-3: quest set levels (the Skeleton King's lair, the Bone Chamber, Poisoned Water, Lazarus' lair, ...) reuse
// currlevel and leveltype, so the Remake view cannot tell them from the regular level without this.
// -1 = not safe to read now, 0 = a regular level, otherwise the _setlevels value (SL_SKELKING = 1 ...).
int GetBridgeSetLevelNum()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead()) return -1;
	if (!setlevel) return 0;
	return static_cast<int>(setlvlnum);
}

int GetActiveUiPanel()
{
	if (!IsBridgeSafeToRead()) return -1;
	if (invflag) return 1;
	if (chrflag) return 0;
	if (sbookflag) return 2;
	if (QuestLogIsOpen) return 3;
	return -1;
}

void SetUiPanels(int left, int right)
{
	if (!gbRunGame || MyPlayer == nullptr) return;
	const bool wantInv = right == 1;
	const bool wantChr = left == 1;
	const bool wantQuest = left == 2;
	const bool wantBook = left == 3;
	const bool keepStash = left == 4;   // the stash is opened by the engine's stash object, never here
	bool changed = false;
	if (!wantInv && invflag) {
		// as SetActiveUiPanel: closing the inventory drops a held item and closes gold withdraw/stash/gold drop
		if (!MyPlayer->HoldItem.isEmpty()) {
			devilution::TryDropItem();
			if (pcurs > CURSOR_HAND)
				NewCursor(CURSOR_HAND);
		}
		invflag = false;
		CloseGoldWithdraw();
		CloseStash();
		if (DropGoldFlag) CloseGoldDrop();
		changed = true;
	}
	if (wantInv && !invflag) {
		invflag = true;
		if (DropGoldFlag) CloseGoldDrop();
		changed = true;
	}
	if (!keepStash && IsStashOpen) {
		CloseGoldWithdraw();
		CloseStash();
		changed = true;
	}
	if (chrflag != wantChr) {
		chrflag = wantChr;
		changed = true;
	}
	if (wantQuest && !QuestLogIsOpen) {
		StartQuestlog();
		changed = true;
	} else if (!wantQuest && QuestLogIsOpen) {
		QuestLogIsOpen = false;
		changed = true;
	}
	if (sbookflag != wantBook) {
		sbookflag = wantBook;
		changed = true;
	}
	if (changed) PlaySFX(IS_TITLEMOV);
}

void GetUiPanels(int &left, int &right)
{
	ScopedBridgeStateLock lock;
	left = 0;
	right = 0;
	if (!IsBridgeSafeToRead()) return;
	if (IsStashOpen) left = 4;
	else if (chrflag) left = 1;
	else if (QuestLogIsOpen) left = 2;
	else if (sbookflag) left = 3;
	right = invflag ? 1 : 0;
}

namespace {
struct Fnv64 {
	uint64_t h = 1469598103934665603ULL;
	void add(uint64_t v)
	{
		for (int i = 0; i < 8; ++i) {
			h ^= (v >> (i * 8)) & 0xFF;
			h *= 1099511628211ULL;
		}
	}
	void item(const Item &it)
	{
		add(static_cast<uint64_t>(static_cast<int>(it._itype)));
		if (it.isEmpty()) return;
		add(static_cast<uint64_t>(it.IDidx));
		add(it._iSeed);
		add(it._iCreateInfo);
		add(it._iIdentified ? 1 : 0);
		add(static_cast<uint64_t>(it._iDurability));
		add(static_cast<uint64_t>(it._iCharges));
		add(it._iStatFlag ? 1 : 0);
		add(static_cast<uint64_t>(it._ivalue));
	}
};
} // namespace

std::vector<int64_t> GetHudStateHashes()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr) return {};
	const Player &p = *MyPlayer;
	std::vector<int64_t> out(6, 0);
	Fnv64 inv;
	for (const Item &it : p.InvBody) inv.item(it);
	inv.add(static_cast<uint64_t>(p._pNumInv));
	for (int i = 0; i < p._pNumInv && i < InventoryGridCells; ++i) inv.item(p.InvList[i]);
	for (int8_t g : p.InvGrid) inv.add(static_cast<uint64_t>(static_cast<uint8_t>(g)));
	inv.add(static_cast<uint64_t>(p._pGold));
	out[0] = static_cast<int64_t>(inv.h);
	Fnv64 belt;
	for (const Item &it : p.SpdList) belt.item(it);
	out[1] = static_cast<int64_t>(belt.h);
	Fnv64 chr;
	for (int v : { p._pBaseStr, p._pStrength, p._pBaseMag, p._pMagic, p._pBaseDex, p._pDexterity, p._pBaseVit, p._pVitality,
	         p._pStatPts, p._pMaxHP, p._pMaxMana, p._pIAC, p._pIBonusToHit, p._pIMinDam, p._pIMaxDam, p._pDamageMod, p._pGold,
	         static_cast<int>(p._pLevel), static_cast<int>(p._pMagResist), static_cast<int>(p._pFireResist), static_cast<int>(p._pLghtResist) })
		chr.add(static_cast<uint64_t>(static_cast<int64_t>(v)));
	chr.add(p._pExperience);
	out[2] = static_cast<int64_t>(chr.h);
	Fnv64 book;
	book.add(p._pMemSpells);
	book.add(p._pAblSpells);
	book.add(p._pScrlSpells);
	book.add(p._pISpells);
	for (uint8_t l : p._pSplLvl) book.add(l);
	book.add(static_cast<uint64_t>(sbooktab));
	if (p._pClass == HeroClass::Warlock) { // his prices, and whether he can pay them
		book.add(static_cast<uint64_t>(FullMaxLife(p)));
		book.add(static_cast<uint64_t>(p._pHitPoints >> 6));
	}
	out[3] = static_cast<int64_t>(book.h);
	Fnv64 q;
	for (const auto &quest : Quests) {
		q.add(static_cast<uint64_t>(quest._qactive));
		q.add(quest._qlog ? 1 : 0);
		q.add(quest._qvar1);
	}
	out[4] = static_cast<int64_t>(q.h);
	Fnv64 st;
	st.add(Stash.GetPage());
	st.add(static_cast<uint64_t>(Stash.gold));
	st.add(Stash.stashList.size());
	auto grid = Stash.stashGrids.find(Stash.GetPage());
	if (grid != Stash.stashGrids.end()) {
		for (const auto &col : grid->second)
			for (auto cell : col) {
				st.add(cell);
				if (cell != 0 && cell - 1u < Stash.stashList.size()) st.item(Stash.stashList[cell - 1]);
			}
	}
	out[5] = static_cast<int64_t>(st.h);
	return out;
}

std::vector<D1QuestEntry> GetQuestsInfo()
{
	// Quests[] is rewritten during level load; d1de_quest_log.gd reads it while the HUD is open.
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead())
		return {};
	std::vector<D1QuestEntry> list;
	// 1. Active quests with log flag
	for (const auto &quest : Quests) {
		if (quest._qactive == QUEST_ACTIVE && quest._qlog) {
			D1QuestEntry qe;
			qe.idx = quest._qidx;
			std::string_view sv = _(QuestsData[quest._qidx]._qlstr);
			size_t len = std::min(sv.size(), sizeof(qe.name) - 1);
			std::memcpy(qe.name, sv.data(), len);
			qe.name[len] = '\0';
			qe.isFinished = false;
			qe.level = quest._qlevel;
			list.push_back(qe);
		}
	}
	// 2. Finished quests
	for (const auto &quest : Quests) {
		if (quest._qactive == QUEST_DONE || quest._qactive == QUEST_HIVE_DONE) {
			D1QuestEntry qe;
			qe.idx = quest._qidx;
			std::string_view sv = _(QuestsData[quest._qidx]._qlstr);
			size_t len = std::min(sv.size(), sizeof(qe.name) - 1);
			std::memcpy(qe.name, sv.data(), len);
			qe.name[len] = '\0';
			qe.isFinished = true;
			qe.level = quest._qlevel;
			list.push_back(qe);
		}
	}
	return list;
}

static std::string g_ActiveQuestTitle = "";

void SetActiveQuestTitle(std::string_view title)
{
	g_ActiveQuestTitle = std::string(title);
}

void SelectQuest(int questIdx)
{
	if (questIdx >= 0 && questIdx < MAXQUESTS) {
		_speech_id msg = Quests[questIdx]._qmsg;
		if (msg == TEXT_NONE || msg < 0) {
			msg = QuestsData[questIdx]._qdmsg;
		}
		if (msg != TEXT_NONE && msg >= 0) {
			std::string_view sv = _(QuestsData[questIdx]._qlstr);
			g_ActiveQuestTitle = std::string(sv);
			InitQTextMsg(msg);
			PlaySFX(IS_TITLSLCT);
			QuestLogIsOpen = false;
		}
	}
}

static std::string SanitizeUtf8(std::string_view sv)
{
	std::string out;
	out.reserve(sv.size());
	for (size_t i = 0; i < sv.size(); ++i) {
		unsigned char c = static_cast<unsigned char>(sv[i]);
		if (c >= 32 && c <= 126) {
			out.push_back(c);
		} else if (c == '\n' || c == '\t' || c == '\r') {
			out.push_back(c);
		} else if (c >= 0xC0 && c <= 0xFD && i + 1 < sv.size()) {
			out.push_back(c);
			while (i + 1 < sv.size() && (static_cast<unsigned char>(sv[i + 1]) & 0xC0) == 0x80) {
				out.push_back(sv[++i]);
			}
		} else if (c == 0xA0) {
			out.push_back(' ');
		}
	}
	return out;
}

/** `powers` gets the lines that are its magic, `classLines` those of what it does for this hero alone. */
static std::string FormatItemStats(const Item &item, std::vector<std::string> &powers, std::vector<std::string> &classLines)
{
	std::string res;
	auto addLine = [&](const std::string &line) {
		if (line.empty()) return;
		if (!res.empty()) res += "\n";
		res += line;
	};

	auto addPower = [&](item_effect_type power) {
		powers.push_back(SanitizeUtf8(PrintItemPower(power, item).str()));
		addLine(powers.back());
	};

	if (MyPlayer != nullptr)
		addLine(WhyNot(*MyPlayer, item));
	if (item._iClass == ICLASS_WEAPON) {
		if (item._iMinDam == item._iMaxDam) {
			if (item._iMaxDur == DUR_INDESTRUCTIBLE)
				addLine(fmt::format("Damage: {:d}  Indestructible", item._iMinDam));
			else
				addLine(fmt::format("Damage: {:d}  Dur: {:d}/{:d}", item._iMinDam, item._iDurability, item._iMaxDur));
		} else {
			if (item._iMaxDur == DUR_INDESTRUCTIBLE)
				addLine(fmt::format("Damage: {:d}-{:d}  Indestructible", item._iMinDam, item._iMaxDam));
			else
				addLine(fmt::format("Damage: {:d}-{:d}  Dur: {:d}/{:d}", item._iMinDam, item._iMaxDam, item._iDurability, item._iMaxDur));
		}
	}
	if (item._iClass == ICLASS_ARMOR) {
		if (item._iMaxDur == DUR_INDESTRUCTIBLE)
			addLine(fmt::format("Armor: {:d}  Indestructible", item._iAC));
		else
			addLine(fmt::format("Armor: {:d}  Dur: {:d}/{:d}", item._iAC, item._iDurability, item._iMaxDur));
	}
	if (item._iMiscId == IMISC_STAFF && item._iMaxCharges != 0) {
		addLine(fmt::format("Charges: {:d}/{:d}", item._iCharges, item._iMaxCharges));
	}
	if (item._iIdentified) {
		if (item._iPrePower != -1) {
			addPower(static_cast<item_effect_type>(item._iPrePower));
		}
		if (item._iSufPower != -1) {
			addPower(static_cast<item_effect_type>(item._iSufPower));
		}
		if (item._iMagical == ITEM_QUALITY_UNIQUE && item._iUid >= 0) {
			addLine("Unique Item");
			const UniqueItem &uitem = UniqueItems[item._iUid];
			for (const auto &power : uitem.powers) {
				if (power.type == IPL_INVALID) break;
				addPower(power.type);
			}
		}
	} else {
		if (item._iMagical != ITEM_QUALITY_NORMAL) {
			addLine("Not Identified");
		}
	}

	if (MyPlayer != nullptr) {
		for (const std::string &line : ClassLines(*MyPlayer, item)) {
			classLines.push_back(SanitizeUtf8(line));
			addLine(classLines.back());
		}
	}

	if (item._iMinStr > 0) addLine(fmt::format("Required Strength: {:d}", item._iMinStr));
	if (item._iMinMag > 0) addLine(fmt::format(fmt::runtime(NeedsVitality(*MyPlayer, item) ? "Required Vitality: {:d}" : "Required Magic: {:d}"), item._iMinMag));
	if (item._iMinDex > 0) addLine(fmt::format("Required Dexterity: {:d}", item._iMinDex));

	return SanitizeUtf8(res);
}

static D1InvItemData ConvertItemToInvData(const Item &item, int slotId, int cellX, int cellY, int invListIndex)
{
	D1InvItemData data;
	data.slotId = slotId;
	data.type = static_cast<int>(item._itype);
	data.miscId = static_cast<int>(item._iMiscId);
	data.spellId = static_cast<int>(item._iSpell);
	data.curs = item._iCurs;
	data.cursId = PictureOf(item) + CURSOR_FIRSTITEM;
	data.quality = static_cast<int>(item._iMagical);

	std::string cleanName = SanitizeUtf8(item.getName());
	size_t nameLen = std::min(cleanName.size(), sizeof(data.name) - 1);
	std::memcpy(data.name, cleanName.data(), nameLen);
	data.name[nameLen] = '\0';

	data.stats = FormatItemStats(item, data.powers, data.classLines);

	data.cellX = cellX;
	data.cellY = cellY;
	Size sz = GetInventorySize(item);
	data.cellW = sz.width;
	data.cellH = sz.height;

	if (MyPlayer != nullptr) {
		data.canUse = MyPlayer->CanUseItem(item);
		data.needsMet = MeetsNeeds(*MyPlayer, item, MyPlayer->_pStrength, MyPlayer->_pMagic, MyPlayer->_pDexterity, MyPlayer->_pVitality);
		if (!data.canUse)
			data.refused = WhyNot(*MyPlayer, item);
	} else {
		data.canUse = true;
	}

	data.isIdentified = item._iIdentified;
	data.durability = item._iDurability;
	data.maxDurability = item._iMaxDur;
	data.value = item._ivalue;
	data.invListIndex = invListIndex;
	data.minDam = item._iMinDam;
	data.maxDam = item._iMaxDam;
	data.armor = item._iAC;
	switch (MyPlayer != nullptr ? MyPlayer->GetItemLocation(item) : item._iLoc) {
	case ILOC_ONEHAND: data.place = "hand"; break;
	case ILOC_TWOHAND: data.place = "hands"; break;
	case ILOC_ARMOR: data.place = "body"; break;
	case ILOC_HELM: data.place = "head"; break;
	case ILOC_RING: data.place = "ring"; break;
	case ILOC_AMULET: data.place = "neck"; break;
	default: break;
	}
	return data;
}

std::vector<D1InvItemData> GetPlayerEquipmentData()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return {};

	std::vector<D1InvItemData> result;
	Player &player = *MyPlayer;
	for (int s = 0; s < NUM_INVLOC; ++s) {
		const Item &item = player.InvBody[s];
		if (!item.isEmpty()) {
			result.push_back(ConvertItemToInvData(item, s, 0, 0, -1));
		}
	}
	return result;
}

std::vector<D1InvItemData> GetPlayerBackpackData()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return {};

	std::vector<D1InvItemData> result;
	Player &player = *MyPlayer;
	for (int j = 0; j < InventoryGridCells; ++j) {
		if (player.InvGrid[j] > 0) {
			int ii = player.InvGrid[j] - 1;
			if (ii >= 0 && ii < player._pNumInv) {
				const Item &item = player.InvList[ii];
				Size sz = GetInventorySize(item);
				int cellX = j % 10;
				int bottomRow = j / 10;
				int cellY = bottomRow - (sz.height - 1);
				result.push_back(ConvertItemToInvData(item, j, cellX, cellY, ii));
			}
		}
	}
	return result;
}

std::vector<D1InvItemData> GetPlayerBeltData()
{
	ScopedBridgeStateLock lock;
	std::vector<D1InvItemData> result(MaxBeltItems);
	for (D1InvItemData &empty : result)
		empty.type = -1;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr)
		return result;
	for (int i = 0; i < MaxBeltItems; ++i) {
		if (!MyPlayer->SpdList[i].isEmpty())
			result[i] = ConvertItemToInvData(MyPlayer->SpdList[i], i, i, 0, -1);
	}
	return result;
}

D1InvItemData GetPlayerHoldItemData()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || MyPlayer->HoldItem.isEmpty())
		return {};

	return ConvertItemToInvData(MyPlayer->HoldItem, -1, 0, 0, -1);
}

bool HasHeldItem()
{
	ScopedBridgeStateLock lock;
	return gbRunGame && MyPlayer != nullptr && !MyPlayer->HoldItem.isEmpty();
}

bool DropHeldItem()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || MyPlayer->HoldItem.isEmpty())
		return false;

	bool dropped = devilution::TryDropItem();
	if (dropped) {
		devilution::CalcPlrInv(*MyPlayer, true);
		g_InventoryVersion.fetch_add(1);
	}
	return dropped;
}

int GetPlayerGold()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return 0;
	return MyPlayer->_pGold;
}

D1ItemIconRgba GetItemSpriteRgba(int cursId)
{
	ScopedBridgeStateLock lock;
	if (cursId <= 0 || !IsInvItemSpriteLoaded() || cursId > static_cast<int>(GetNumInvItems()))
		return {};

	const ClxSprite sprite = GetInvItemSprite(cursId);
	int w = sprite.width();
	int h = sprite.height();
	if (w <= 0 || h <= 0 || w > 128 || h > 128)
		return {};

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	ClxDraw(surface, { 0, h - 1 }, sprite);

	bool orig_has_color = (orig_palette[1].r != 0 || orig_palette[1].g != 0 || orig_palette[1].b != 0 ||
	                       orig_palette[15].r != 0 || orig_palette[15].g != 0 || orig_palette[15].b != 0 ||
	                       orig_palette[240].r != 0 || orig_palette[240].g != 0 || orig_palette[240].b != 0);
	bool sys_has_color = (system_palette[1].r != 0 || system_palette[1].g != 0 || system_palette[1].b != 0 ||
	                      system_palette[2].r != 0 || system_palette[2].g != 0 || system_palette[2].b != 0);
	if (!orig_has_color && !sys_has_color)
		return {};
	const auto &pal = (sgbFadedIn.load() && sys_has_color) ? system_palette : orig_palette;
	D1ItemIconRgba res;
	res.width = w;
	res.height = h;
	res.rgba.resize(w * h * 4, 0);

	bool hasPixels = false;
	uint8_t maxChannel = 0;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		uint8_t *dst = res.rgba.data() + (y * w * 4);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				hasPixels = true;
				maxChannel = std::max(maxChannel, std::max(c.r, std::max(c.g, c.b)));
				dst[x * 4 + 0] = c.r;
				dst[x * 4 + 1] = c.g;
				dst[x * 4 + 2] = c.b;
				dst[x * 4 + 3] = 255;
			}
		}
	}
	if (!hasPixels || (maxChannel == 0 && !sys_has_color))
		return {};

	return res;
}

static int GetDurIconIndex(const Item &item, inv_body_loc slot)
{
	if (slot == INVLOC_HEAD)
		return 3;
	if (slot == INVLOC_CHEST)
		return 2;
	switch (item._itype) {
	case ItemType::Sword:
		return 1;
	case ItemType::Axe:
		return 5;
	case ItemType::Bow:
		return 6;
	case ItemType::Mace:
		return 4;
	case ItemType::Staff:
		return 7;
	case ItemType::Shield:
	default:
		return 0;
	}
}

std::vector<D1DurabilityWarning> GetPlayerDurabilityWarnings()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return {};

	const int durabilityThresholdGold = 5;
	const int durabilityThresholdRed = 2;

	std::vector<D1DurabilityWarning> result;
	Player &myPlayer = *MyPlayer;

	// In Diablo 1, the slots checked are Head, Chest, Hand Left, Hand Right
	const inv_body_loc slotsToCheck[] = { INVLOC_HEAD, INVLOC_CHEST, INVLOC_HAND_LEFT, INVLOC_HAND_RIGHT };

	for (inv_body_loc slot : slotsToCheck) {
		const Item &item = myPlayer.InvBody[slot];
		if (item.isEmpty())
			continue;
		if (item._iMaxDur <= 0)
			continue;
		if (item._iDurability > durabilityThresholdGold)
			continue;

		D1DurabilityWarning w;
		w.slotId = static_cast<int>(slot);
		w.durability = item._iDurability;
		w.maxDurability = item._iMaxDur;
		w.iconIdx = GetDurIconIndex(item, slot);
		w.cursId = PictureOf(item) + CURSOR_FIRSTITEM;

		if (item._iDurability <= durabilityThresholdRed) {
			w.status = 2; // Critical / Red
			w.frameIdx = w.iconIdx;
		} else {
			w.status = 1; // Warning / Gold
			w.frameIdx = w.iconIdx + 8;
		}

		std::string cleanName = SanitizeUtf8(item.getName());
		size_t nameLen = std::min(cleanName.size(), sizeof(w.name) - 1);
		std::memcpy(w.name, cleanName.data(), nameLen);
		w.name[nameLen] = '\0';

		result.push_back(w);
	}

	return result;
}

D1ItemIconRgba GetDurabilityIconRgba(int frameIdx)
{
	ScopedBridgeStateLock lock;
	if (frameIdx < 0 || frameIdx >= 16)
		return {};

	if (!pDurIcons) {
		if (!FindAsset("items\\duricons" DEVILUTIONX_CEL_EXT).ok())
			return {};
		pDurIcons = LoadCel("items\\duricons", 32);
		if (!pDurIcons)
			return {};
	}

	if (frameIdx >= static_cast<int>((*pDurIcons).numSprites()))
		return {};

	const ClxSprite sprite = (*pDurIcons)[frameIdx];
	int w = sprite.width();
	int h = sprite.height();
	if (w <= 0 || h <= 0 || w > 128 || h > 128)
		return {};

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	ClxDraw(surface, { 0, h - 1 }, sprite);

	const auto &pal = sgbFadedIn.load() ? system_palette : orig_palette;
	D1ItemIconRgba res;
	res.width = w;
	res.height = h;
	res.rgba.resize(w * h * 4, 0);

	bool hasPixels = false;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		uint8_t *dst = res.rgba.data() + (y * w * 4);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				hasPixels = true;
				dst[x * 4 + 0] = c.r;
				dst[x * 4 + 1] = c.g;
				dst[x * 4 + 2] = c.b;
				dst[x * 4 + 3] = 255;
			}
		}
	}
	if (!hasPixels)
		return {};

	return res;
}

D1ItemIconRgba GetDurabilityCompositeIconRgba(int iconIdx, int durability)
{
	ScopedBridgeStateLock lock;
	if (iconIdx < 0 || iconIdx >= 8)
		return {};

	if (!pDurIcons) {
		if (!FindAsset("items\\duricons" DEVILUTIONX_CEL_EXT).ok())
			return {};
		pDurIcons = LoadCel("items\\duricons", 32);
		if (!pDurIcons)
			return {};
	}

	if (iconIdx + 8 >= static_cast<int>((*pDurIcons).numSprites()))
		return {};

	const int durabilityThresholdGold = 5;
	const int durabilityThresholdRed = 2;

	const ClxSprite redSprite = (*pDurIcons)[iconIdx];
	const ClxSprite goldSprite = (*pDurIcons)[iconIdx + 8];

	int w = redSprite.width();
	int h = redSprite.height();
	if (w <= 0 || h <= 0 || w > 128 || h > 128)
		return {};

	int partition = 0;
	if (durability > durabilityThresholdRed) {
		int current = std::min(durability, durabilityThresholdGold) - durabilityThresholdRed;
		partition = (h * current) / (durabilityThresholdGold - durabilityThresholdRed);
	}

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	if (partition > 0) {
		const Surface stenciledBuffer = surface.subregionY(h - partition, partition);
		ClxDraw(stenciledBuffer, { 0, partition }, goldSprite);
	}
	if (partition != h) {
		const Surface stenciledBuffer = surface.subregionY(0, h - partition);
		ClxDraw(stenciledBuffer, { 0, h }, redSprite);
	}

	const auto &pal = sgbFadedIn.load() ? system_palette : orig_palette;

	D1ItemIconRgba res;
	res.width = w;
	res.height = h;
	res.rgba.resize(w * h * 4, 0);

	bool hasPixels = false;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		uint8_t *dst = res.rgba.data() + (y * w * 4);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				hasPixels = true;
				dst[x * 4 + 0] = c.r;
				dst[x * 4 + 1] = c.g;
				dst[x * 4 + 2] = c.b;
				dst[x * 4 + 3] = 255;
			}
		}
	}
	if (!hasPixels)
		return {};

	return res;
}

void ClickInventorySlot(int slotType, int slotIdx, bool isShift, bool isCtrl)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;

	Player &player = *MyPlayer;
	if (player._pmode == PM_DEATH || player._pmode == PM_QUIT)
		return;

	// Targeting cursors (CURSOR_IDENTIFY, CURSOR_REPAIR, CURSOR_RECHARGE, CURSOR_OIL)
	if (pcurs > CURSOR_HAND && pcurs < CURSOR_FIRSTITEM) {
		int targetCii = -1;
		Item *targetItem = nullptr;

		if (slotType == 0) {
			// Equipment slot (0..6)
			if (slotIdx >= 0 && slotIdx <= 6 && !player.InvBody[slotIdx].isEmpty()) {
				targetCii = slotIdx;
				targetItem = &player.InvBody[slotIdx];
			}
		} else if (slotType == 1) {
			// Backpack grid cell (0..39)
			if (slotIdx >= 0 && slotIdx < 40 && player.InvGrid[slotIdx] != 0) {
				int itemIndex = std::abs(player.InvGrid[slotIdx]) - 1;
				if (itemIndex >= 0 && itemIndex < player._pNumInv) {
					targetCii = INVITEM_INV_FIRST + itemIndex;
					targetItem = &player.InvList[itemIndex];
				}
			} else if (slotIdx >= 0 && slotIdx < player._pNumInv) {
				targetCii = INVITEM_INV_FIRST + slotIdx;
				targetItem = &player.InvList[slotIdx];
			}
		} else if (slotType == 2) {
			// Direct InvList index
			if (slotIdx >= 0 && slotIdx < player._pNumInv) {
				targetCii = INVITEM_INV_FIRST + slotIdx;
				targetItem = &player.InvList[slotIdx];
			}
		}

		if (targetCii != -1 && targetItem != nullptr) {
			if (pcurs == CURSOR_IDENTIFY) {
				CheckIdentify(player, targetCii);
				PlaySFX(ItemInvSnds[ItemCAnimTbl[targetItem->_iCurs]]);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_REPAIR) {
				DoRepair(player, targetCii);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_RECHARGE) {
				DoRecharge(player, targetCii);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_OIL) {
				if (DoOil(player, targetCii))
					NewCursor(CURSOR_HAND);
			}
		} else {
			// Clicked on empty space while in targeting mode -> cancel targeting cursor
			NewCursor(CURSOR_HAND);
		}

		CalcPlrInv(player, true);
		g_InventoryVersion.fetch_add(1);
		return;
	}

	if (slotType == 0) {
		// Equipment slot (0..6: Head, RingL, RingR, Amulet, HandL, HandR, Chest)
		if (slotIdx < 0 || slotIdx > 6)
			return;

		Point clickPos { InvRect[slotIdx].Center().x + GetRightPanel().position.x, InvRect[slotIdx].Center().y + GetRightPanel().position.y };
		if (!player.HoldItem.isEmpty()) {
			DoCheckInvPaste(player, clickPos);
		} else {
			DoCheckInvCut(player, clickPos, isShift, isCtrl);
		}
	} else if (slotType == 1) {
		// Backpack slot (0..39)
		if (slotIdx < 0 || slotIdx >= 40)
			return;

		if (!player.HoldItem.isEmpty()) {
			int targetSlot = SLOTXY_INV_FIRST + slotIdx;
			Point clickPos { InvRect[targetSlot].Center().x + GetRightPanel().position.x, InvRect[targetSlot].Center().y + GetRightPanel().position.y };
			DoCheckInvPaste(player, clickPos);
		} else {
			if (isCtrl && devilution::IsStashOpen && player.InvGrid[slotIdx] != 0) {
				int iv = std::abs(player.InvGrid[slotIdx]) - 1;
				if (iv >= 0 && iv < player._pNumInv) {
					TransferItemToStash(player, INVITEM_INV_FIRST + iv); // with its sound; with no room left he says so and it stays
					CalcPlrInv(player, true);
					g_InventoryVersion.fetch_add(1);
					return;
				}
			}
			int targetSlot = SLOTXY_INV_FIRST + slotIdx;
			Point clickPos { InvRect[targetSlot].Center().x + GetRightPanel().position.x, InvRect[targetSlot].Center().y + GetRightPanel().position.y };
			DoCheckInvCut(player, clickPos, isShift, isCtrl);
		}
	}
	CalcPlrInv(player, true);
	g_InventoryVersion.fetch_add(1);
}

void UseInventorySlot(int slotType, int slotIdx)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;

	Player &player = *MyPlayer;
	if (player._pmode == PM_DEATH || player._pmode == PM_QUIT)
		return;

	// Right-click while targeting cancels targeting mode
	if (pcurs > CURSOR_HAND && pcurs < CURSOR_FIRSTITEM) {
		NewCursor(CURSOR_HAND);
		CalcPlrInv(player, true);
		g_InventoryVersion.fetch_add(1);
		return;
	}

	if (slotType == 0) {
		// Equipment slot unequip
		if (slotIdx < 0 || slotIdx > 6)
			return;
		if (!player.InvBody[slotIdx].isEmpty()) {
			TakeOffItem(slotIdx);
		}
	} else if (slotType == 1 || slotType == 2) {
		// Backpack item right-click:
		// slotType == 2: direct InvList index (0.._pNumInv-1)
		// slotType == 1: backpack grid cell (0..39)
		int itemIndex = -1;
		if (slotType == 2) {
			if (slotIdx >= 0 && slotIdx < player._pNumInv) {
				itemIndex = slotIdx;
			}
		} else {
			if (slotIdx >= 0 && slotIdx < 40 && player.InvGrid[slotIdx] != 0) {
				itemIndex = abs(player.InvGrid[slotIdx]) - 1;
			} else if (slotIdx >= 0 && slotIdx < player._pNumInv) {
				itemIndex = slotIdx;
			}
		}

		if (itemIndex >= 0 && itemIndex < player._pNumInv) {
			Item &item = player.InvList[itemIndex];
			if (item.isUsable()) {
				int prevCurs = pcurs;
				const int8_t prevCursInv = pcursinvitem;
				pcurs = CURSOR_HAND;
				// R-5b: StartGoldDrop (inv.cpp) picks the stack from pcursinvitem; the engine's mouse path
				// keeps it in sync every frame, the Godot panels do not - set it around the use (without it
				// gold split read and wrote InvList[-8]: the design's "Current state").
				pcursinvitem = INVITEM_INV_FIRST + itemIndex;
				UseInvItem(INVITEM_INV_FIRST + itemIndex);
				pcursinvitem = prevCursInv;
				// If UseInvItem changed cursor to targeting mode (e.g. CURSOR_TELEPORT, CURSOR_IDENTIFY), preserve it!
				if (pcurs == CURSOR_HAND) {
					pcurs = prevCurs;
				}
				CalcPlrInv(player, true);
			} else {
				// Weapon, armor, ring, amulet: put on, what was worn goes into the bag. (AutoEquip() alone left the item in
				// the bag as well: it was doubled.)
				for (int cell = 0; cell < InventoryGridCells; ++cell) {
					if (std::abs(player.InvGrid[cell]) - 1 == itemIndex) {
						EquipBagItem(cell);
						break;
					}
				}
			}
		}
	}
	g_InventoryVersion.fetch_add(1);
}

static std::atomic<int> g_ItemAnswerSeq { 0 };
static std::atomic<ItemAnswer> g_ItemAnswer { ItemAnswer::Done };

static void RunItemAction(const D1BridgeJob &job)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	ItemAnswer answer = ItemAnswer::Nothing;
	const auto known = [](int place) { return place >= 0 && place <= static_cast<int>(ItemPlace::Stash); };
	if (MyPlayer->_pmode == PM_DEATH || MyPlayer->_pmode == PM_QUIT)
		answer = ItemAnswer::Busy;
	else if (job.type == D1BridgeActionType::EquipItem)
		answer = EquipBagItem(job.a, job.b);
	else if (job.type == D1BridgeActionType::TakeOff)
		answer = TakeOffItem(job.a);
	else if (job.type == D1BridgeActionType::DropItem && known(job.a))
		answer = DropItemFrom(static_cast<ItemPlace>(job.a), job.b);
	else if (job.type == D1BridgeActionType::MoveItem && known(job.a) && known(job.c))
		answer = MoveItem(static_cast<ItemPlace>(job.a), job.b, static_cast<ItemPlace>(job.c), job.d);
	else if (job.type == D1BridgeActionType::StowHeldItem)
		answer = StowHeldItem(job.a != 0);
	g_ItemAnswer.store(answer);
	g_ItemAnswerSeq.fetch_add(1);
	g_InventoryVersion.fetch_add(1);
}

static void RunStoreDeal(int index)
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead())
		return;
	DealWithStoreItem(index);
	g_InventoryVersion.fetch_add(1);
}

D1ItemAnswer GetItemAnswer()
{
	constexpr const char *Words[] = { "", "no_room", "no_floor", "cannot_wear", "which", "busy", "nothing" };
	return { g_ItemAnswerSeq.load(), Words[static_cast<size_t>(g_ItemAnswer.load())] };
}

void CancelTargetingCursor()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame)
		return;
	if (pcurs > CURSOR_HAND && pcurs < CURSOR_FIRSTITEM) {
		NewCursor(CURSOR_HAND);
		if (MyPlayer != nullptr) {
			MyPlayer->inventorySpell = SpellID::Invalid;
			MyPlayer->spellFrom = 0;
			CalcPlrInv(*MyPlayer, true);
		}
		g_InventoryVersion.fetch_add(1);
	}
}

int GetCurrentCursorId()
{
	if (!IsBridgeSafeToRead())
		return CURSOR_HAND;
	return pcurs;
}

int GetCursorSpell()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr || pcurs != CURSOR_TELEPORT)
		return -1;
	return static_cast<int>(MyPlayer->inventorySpell);
}

D1PotionSummary GetPotionSummary()
{
	ScopedBridgeStateLock lock;
	D1PotionSummary sum;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr)
		return sum;

	const Player &myPlayer = *MyPlayer;

	auto examineItem = [&](const Item &item) {
		if (item.isEmpty()) return;

		// Health
		if (item._iMiscId == IMISC_FULLHEAL) {
			sum.hpCount++;
			if (sum.hpBestType == 0 || sum.hpBestType > 1) sum.hpBestType = 1;
		} else if (item._iMiscId == IMISC_HEAL) {
			sum.hpCount++;
			if (sum.hpBestType == 0 || sum.hpBestType > 2) sum.hpBestType = 2;
		} else if (item.isScrollOf(SpellID::Healing)) {
			sum.hpCount++;
			if (sum.hpBestType == 0) sum.hpBestType = 3;
		}

		// Mana
		if (item._iMiscId == IMISC_FULLMANA) {
			sum.manaCount++;
			if (sum.manaBestType == 0 || sum.manaBestType > 1) sum.manaBestType = 1;
		} else if (item._iMiscId == IMISC_MANA) {
			sum.manaCount++;
			if (sum.manaBestType == 0) sum.manaBestType = 2;
		}

		// Rejuv
		if (item._iMiscId == IMISC_FULLREJUV) {
			sum.rejuvCount++;
			if (sum.rejuvBestType == 0 || sum.rejuvBestType > 1) sum.rejuvBestType = 1;
		} else if (item._iMiscId == IMISC_REJUV) {
			sum.rejuvCount++;
			if (sum.rejuvBestType == 0) sum.rejuvBestType = 2;
		}
	};

	// 1. Belt items
	for (int i = 0; i < 8; ++i) {
		examineItem(myPlayer.SpdList[i]);
	}
	// 2. Backpack items
	for (int i = 0; i < myPlayer._pNumInv; ++i) {
		examineItem(myPlayer.InvList[i]);
	}

	return sum;
}

void UseSmartPotion(int category)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;

	Player &myPlayer = *MyPlayer;

	auto matchesTarget = [&](const Item &item, int priority) -> bool {
		if (item.isEmpty()) return false;
		if (category == 0) { // HP
			if (priority == 1) return item._iMiscId == IMISC_FULLHEAL;
			if (priority == 2) return item._iMiscId == IMISC_HEAL;
			if (priority == 3) return item.isScrollOf(SpellID::Healing);
		} else if (category == 1) { // Mana
			if (priority == 1) return item._iMiscId == IMISC_FULLMANA;
			if (priority == 2) return item._iMiscId == IMISC_MANA;
		} else if (category == 2) { // Rejuv
			if (priority == 1) return item._iMiscId == IMISC_FULLREJUV;
			if (priority == 2) return item._iMiscId == IMISC_REJUV;
		}
		return false;
	};

	int maxPrio = (category == 0) ? 3 : 2;
	for (int prio = 1; prio <= maxPrio; ++prio) {
		// Belt first
		for (int i = 0; i < 8; ++i) {
			if (matchesTarget(myPlayer.SpdList[i], prio)) {
				UseInvItem(INVITEM_BELT_FIRST + i);
				g_InventoryVersion.fetch_add(1);
				return;
			}
		}
		// Backpack next
		for (int i = 0; i < myPlayer._pNumInv; ++i) {
			if (matchesTarget(myPlayer.InvList[i], prio)) {
				int prevCurs = pcurs;
				pcurs = CURSOR_HAND;
				UseInvItem(INVITEM_INV_FIRST + i);
				pcurs = prevCurs;
				g_InventoryVersion.fetch_add(1);
				return;
			}
		}
	}
}

D1TownPortalSummary GetTownPortalSummary()
{
	ScopedBridgeStateLock lock;
	D1TownPortalSummary s;
	if (!gbRunGame || MyPlayer == nullptr)
		return s;

	const Player &myPlayer = *MyPlayer;
	uint64_t tpMask = GetSpellBitmask(SpellID::TownPortal);

	// 1. Check learned spell
	if ((myPlayer._pMemSpells & tpMask) != 0) {
		s.hasSpell = true;
		s.spellManaCost = GetManaAmount(myPlayer, SpellID::TownPortal) >> 6;
		int curMana = myPlayer._pMana >> 6;
		s.canCastSpell = (curMana >= s.spellManaCost);
	}

	// 2. Count scrolls in belt and backpack
	for (int i = 0; i < 8; ++i) {
		const auto &item = myPlayer.SpdList[i];
		if (!item.isEmpty() && item.isScrollOf(SpellID::TownPortal)) {
			s.scrollCount++;
		}
	}
	for (int i = 0; i < myPlayer._pNumInv; ++i) {
		const auto &item = myPlayer.InvList[i];
		if (!item.isEmpty() && item.isScrollOf(SpellID::TownPortal)) {
			s.scrollCount++;
		}
	}

	// 3. Count staff/charges
	if ((myPlayer._pISpells & tpMask) != 0) {
		for (const auto &item : myPlayer.InvBody) {
			if (!item.isEmpty() && item._iSpell == SpellID::TownPortal && item._iCharges > 0) {
				s.chargeCount += item._iCharges;
			}
		}
	}

	// Determine best mode
	if (s.hasSpell && s.canCastSpell) {
		s.bestMode = 1;
	} else if (s.scrollCount > 0) {
		s.bestMode = 2;
	} else if (s.chargeCount > 0) {
		s.bestMode = 3;
	} else if (s.hasSpell) {
		s.bestMode = 1;
	} else {
		s.bestMode = 0;
	}

	return s;
}

namespace {

/** Casts the portal beside the hero, wherever the mouse is: the aiming cursor of the scroll and the thing under the mouse are not asked. */
void OpenTownPortalBeside(const Player &player, SpellType type, int spellFrom)
{
	const Point here = player.position.future;
	const Point ahead = here + Displacement(player._pdir);
	const Point target = InDungeonBounds(ahead) && !IsTileSolid(ahead) ? ahead : here;
	NetSendCmdLocParam3(true, CMD_SPELLXY, target, static_cast<int8_t>(SpellID::TownPortal), static_cast<uint8_t>(type), static_cast<uint16_t>(spellFrom));
}

} // namespace

void UseSmartTownPortal()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;

	Player &myPlayer = *MyPlayer;
	if (pcurs != CURSOR_HAND || stextflag != TalkID::None || myPlayer._pHitPoints >> 6 <= 0)
		return;
	if (leveltype == DTYPE_TOWN) {
		myPlayer.Say(HeroSpeech::ICantCastThatHere);
		return;
	}
	const uint64_t tpMask = GetSpellBitmask(SpellID::TownPortal);
	const bool knows = (myPlayer._pMemSpells & tpMask) != 0;

	// The spell if he has the mana for it, then a scroll from the belt or the bag, then a staff
	if (knows && CheckSpell(myPlayer, SpellID::TownPortal, SpellType::Spell, false) == SpellCheckResult::Success) {
		OpenTownPortalBeside(myPlayer, SpellType::Spell, 0);
		return;
	}
	if (CanUseScroll(myPlayer, SpellID::TownPortal)) {
		const auto isPortal = [](const Item &item) { return !item.isEmpty() && item.isScrollOf(SpellID::TownPortal); };
		int from = -1;
		for (int i = 0; i < MaxBeltItems && from < 0; ++i) {
			if (isPortal(myPlayer.SpdList[i]))
				from = INVITEM_BELT_FIRST + i;
		}
		for (int i = 0; i < myPlayer._pNumInv && from < 0; ++i) {
			if (isPortal(myPlayer.InvList[i]))
				from = INVITEM_INV_FIRST + i;
		}
		if (from >= 0) {
			OpenTownPortalBeside(myPlayer, SpellType::Scroll, from);
			g_InventoryVersion.fetch_add(1);
			return;
		}
	}
	if (CanUseStaff(myPlayer, SpellID::TownPortal)) {
		OpenTownPortalBeside(myPlayer, SpellType::Charges, 0);
		return;
	}
	if (knows)
		CheckPlrSpell(false, SpellID::TownPortal, SpellType::Spell); // says what is missing
}

D1TargetMonsterSummary GetTargetMonsterSummary(int targetId)
{
	ScopedBridgeStateLock lock;
	D1TargetMonsterSummary s;
	if (!gbRunGame || leveltype == DTYPE_TOWN) {
		return s;
	}

	int mIdx = targetId;
	if (mIdx < 0) {
		mIdx = pcursmonst >= 0 ? pcursmonst : pcursminion;
	}

	if (mIdx < 0 || mIdx >= static_cast<int>(MaxMonsters)) {
		return s;
	}

	const Monster &m = Monsters[mIdx];
	if (m.isInvalid || (m.isPlayerMinion() && !IsPactMinion(m))) {
		return s;
	}

	s.hasTarget = true;
	s.isOwn = IsPactMinion(m);
	s.isHovered = (s.isOwn ? pcursminion : pcursmonst) == mIdx;
	s.monsterId = mIdx;

	string_view nView = m.name();
	size_t nLen = std::min(nView.size(), sizeof(s.name) - 1);
	std::memcpy(s.name, nView.data(), nLen);
	s.name[nLen] = '\0';

	s.hp = std::max(0, m.hitPoints >> 6);
	s.maxHp = std::max(1, m.maxHitPoints >> 6);
	s.mode = static_cast<int>(m.mode);
	s.isUnique = m.isUnique();
	s.isChampion = (m.leader != Monster::NoLeader);
	s.monsterClass = static_cast<int>(m.data().monsterClass);

	const char *classStr = "";
	switch (m.data().monsterClass) {
	case MonsterClass::Undead:
		classStr = "Undead";
		break;
	case MonsterClass::Demon:
		classStr = "Demon";
		break;
	case MonsterClass::Animal:
		classStr = IsDemonFor(*MyPlayer, m) ? "Animal, Demon" : "Animal";
		break;
	default:
		break;
	}
	std::strncpy(s.classText, classStr, sizeof(s.classText) - 1);

	int mt = m.type().type;
	s.killCount = (mt >= 0 && mt < NUM_MTYPES) ? MonsterKillCounts[mt] : 0;

	// Resistances and Immunities
	if (m.isUnique() || s.killCount >= 15) {
		std::string resists;
		if ((m.resistance & RESIST_MAGIC) != 0) resists += "Magic, ";
		if ((m.resistance & RESIST_FIRE) != 0) resists += "Fire, ";
		if ((m.resistance & RESIST_LIGHTNING) != 0) resists += "Lightning, ";
		if (!resists.empty()) {
			resists.resize(resists.size() - 2);
			std::strncpy(s.resistText, resists.c_str(), sizeof(s.resistText) - 1);
		}

		std::string immunes;
		if ((m.resistance & IMMUNE_MAGIC) != 0) immunes += "Magic, ";
		if ((m.resistance & IMMUNE_FIRE) != 0) immunes += "Fire, ";
		if ((m.resistance & IMMUNE_LIGHTNING) != 0) immunes += "Lightning, ";
		if (!immunes.empty()) {
			immunes.resize(immunes.size() - 2);
			std::strncpy(s.immuneText, immunes.c_str(), sizeof(s.immuneText) - 1);
		}
	}

	return s;
}

/** Where he is between two cells while he walks. */
static std::pair<float, float> SmoothCell(const Player &player)
{
	const Point at = player.position.tile;
	if (!player.isWalking())
		return { static_cast<float>(at.x), static_cast<float>(at.y) };
	const bool south = player._pmode == PM_WALK_SOUTHWARDS;
	const Point origin = south ? Point(player.position.temp) : at;
	const Point target = south ? at : Point(player.position.future);
	const float progress = std::clamp(static_cast<float>(player.AnimInfo.getAnimationProgress()) / static_cast<float>(AnimationInfo::baseValueFraction), 0.0f, 1.0f);
	return { static_cast<float>(origin.x) + static_cast<float>(target.x - origin.x) * progress,
		static_cast<float>(origin.y) + static_cast<float>(target.y - origin.y) * progress };
}

D1PlayerEntityData GetPlayerEntityData()
{
	ScopedBridgeStateLock lock;
	D1PlayerEntityData data;
	if (!IsBridgeSafeToRead())
		return data;

	const Player &player = *MyPlayer;
	data.tileX = player.position.tile.x;
	data.tileY = player.position.tile.y;
	data.dir = static_cast<int>(player._pdir);
	data.mode = static_cast<int>(player._pmode);
	data.isWalking = player.isWalking();
	data.animFrame = player.AnimInfo.getFrameToUseForRendering();
	data.hp = player._pHitPoints >> 6;
	data.maxHp = player._pMaxHP >> 6;
	data.mana = player._pMana >> 6;
	data.maxMana = player._pMaxMana >> 6;
	data.playerClass = static_cast<int>(player._pClass);
	std::strncpy(data.name, player._pName, sizeof(data.name) - 1);
	data.numFrames = player.AnimInfo.numberOfFrames;
	data.ticksPerFrame = player.AnimInfo.ticksPerFrame;
	data.tickInFrame = player.AnimInfo.tickCounterOfCurrentFrame;
	data.gfxNum = player._pgfxnum;
	if (player._pmode == PM_ATTACK || player._pmode == PM_RATTACK)
		data.actionFrame = player._pAFNum;
	else if (player._pmode == PM_SPELL)
		data.actionFrame = player._pSFNum;
	{
		const Item &hl = player.InvBody[INVLOC_HAND_LEFT];
		if (!hl.isEmpty()) {
			data.handLType = static_cast<int>(hl._itype);
			data.handLIdx = static_cast<int>(hl.IDidx);
			data.handL2h = hl._iLoc == ILOC_TWOHAND;
		}
		const Item &hr = player.InvBody[INVLOC_HAND_RIGHT];
		if (!hr.isEmpty()) {
			data.handRType = static_cast<int>(hr._itype);
			data.handRIdx = static_cast<int>(hr.IDidx);
			data.handR2h = hr._iLoc == ILOC_TWOHAND;
		}
	}

	const char *pact = "STAND";
	switch (player._pmode) {
	case PM_STAND: pact = "STAND"; break;
	case PM_WALK_NORTHWARDS:
	case PM_WALK_SOUTHWARDS:
	case PM_WALK_SIDEWAYS: pact = "WALK"; break;
	case PM_ATTACK: pact = "ATTACK"; break;
	case PM_RATTACK: pact = "RATTACK"; break;
	case PM_BLOCK: pact = "BLOCK"; break;
	case PM_GOTHIT: pact = "HIT"; break;
	case PM_DEATH: pact = "DEATH"; break;
	case PM_SPELL:
		switch (player.getGraphic()) {
		case player_graphic::Lightning: pact = "SPELL_LM"; break;
		case player_graphic::Magic: pact = "SPELL_QM"; break;
		default: pact = "SPELL"; break;
		}
		break;
	case PM_NEWLVL: pact = "NEWLVL"; break;
	case PM_QUIT: pact = "QUIT"; break;
	default: pact = "STAND"; break;
	}
	std::strncpy(data.action, pact, sizeof(data.action) - 1);

	std::tie(data.posX, data.posY) = SmoothCell(player);
	return data;
}

namespace {
std::atomic<uint32_t> GameTick { 0 };
} // namespace

host::FrameBeat &GodotFrames()
{
	static host::FrameBeat frames;
	return frames;
}

uint32_t GetGameTick()
{
	return GameTick.load(std::memory_order_acquire);
}

void CountGameTick()
{
	GameTick.fetch_add(1, std::memory_order_release);
}

std::vector<D1MonsterEntityData> GetActiveMonstersData()
{
	ScopedBridgeStateLock lock;
	std::vector<D1MonsterEntityData> result;
	if (!IsBridgeSafeToRead())
		return result;

	if (currlevel == 0) {
		// Town has Towners (Griswold, Pepin, Cain, Wirt, Ogden, Adria, Gillian, Farnham, Cows...)
		for (int i = 0; i < NUM_TOWNERS; ++i) {
			const auto &towner = Towners[i];
			if (!towner.ownedAnim.has_value() || !towner.anim.has_value() || static_cast<int>(towner._ttype) < 0 || towner._ttype >= NUM_TOWNER_TYPES || (towner.position.x == 0 && towner.position.y == 0))
				continue;

			D1MonsterEntityData med;
			med.id = i;
			med.type = 1000 + static_cast<int>(towner._ttype);
			med.dir = static_cast<int>(towner.dir);   // the NPC's table facing (plan item 5, R-6)
			med.mode = 0;
			med.hp = 100;
			med.hpRaw = 100 << 6;
			med.maxHp = 100;
			med.isAlive = true;
			med.isWalking = false;
			med.animFrame = towner._tAnimFrame;
			std::strncpy(med.action, "STAND", sizeof(med.action) - 1);
			med.hpPct = 1.0f;

			string_view nameView = towner.name;
			size_t copyLen = std::min(nameView.size(), sizeof(med.name) - 1);
			std::memcpy(med.name, nameView.data(), copyLen);
			med.name[copyLen] = '\0';

			med.posX = static_cast<float>(towner.position.x);
			med.posY = static_cast<float>(towner.position.y);
			med.tileX = towner.position.x;
			med.tileY = towner.position.y;
			// Towners have no enemy: hasTarget stays false, target stays -1 (struct defaults).
			med.isVisible = true;

			result.push_back(med);
		}
		return result;
	}

	size_t count = std::min(ActiveMonsterCount, MaxMonsters);
	result.reserve(count);

	for (size_t i = 0; i < count; ++i) {
		int mIdx = ActiveMonsters[i];
		if (mIdx < 0 || mIdx >= static_cast<int>(MaxMonsters))
			continue;

		const Monster &m = Monsters[mIdx];
		if (!m.animInfo.sprites.has_value() || (m.hitPoints <= 0 && m.mode != MonsterMode::Death))
			continue;
		D1MonsterEntityData med;
		med.id = mIdx;
		med.type = static_cast<int>(m.type().type);
		med.dir = static_cast<int>(m.direction);
		med.mode = static_cast<int>(m.mode);
		med.hp = m.hitPoints >> 6;
		med.hpRaw = m.hitPoints;
		med.maxHp = m.maxHitPoints >> 6;
		med.isAlive = (m.hitPoints > 0 || m.mode == MonsterMode::Death);
		med.isWalking = m.isWalking();
		med.isOwn = m.isPlayerMinion();
		med.tileX = m.position.tile.x;
		med.tileY = m.position.tile.y;
		med.goal = static_cast<int>(m.goal);
		med.hasTarget = m.activeForTicks > 0 && (m.flags & MFLAG_NO_ENEMY) == 0;
		if (med.hasTarget) {
			med.targetX = m.enemyPosition.x;
			med.targetY = m.enemyPosition.y;
		}
		med.tickNow = GetGameTick();
		med.planValid = m.planValid;
		if (m.planValid) {
			med.planFromX = m.planFrom.x;
			med.planFromY = m.planFrom.y;
			med.planDirX = m.planDirX;
			med.planDirY = m.planDirY;
			med.planJitter = m.planJitter;
			med.planTick = m.planTick;
			med.planAge = static_cast<int>(GetGameTick() - m.planTick);
		}
		med.animFrame = m.animInfo.sprites ? m.animInfo.getFrameToUseForRendering() : 0;
		med.hpPct = (m.maxHitPoints > 0) ? std::clamp(static_cast<float>(m.hitPoints) / static_cast<float>(m.maxHitPoints), 0.0f, 1.0f) : 0.0f;

		const char *mact = "STAND";
		switch (m.mode) {
		case MonsterMode::Stand:
		case MonsterMode::SpecialStand: mact = "STAND"; break;
		case MonsterMode::MoveNorthwards:
		case MonsterMode::MoveSouthwards:
		case MonsterMode::MoveSideways: mact = "WALK"; break;
		case MonsterMode::MeleeAttack:
		case MonsterMode::SpecialMeleeAttack: mact = "ATTACK"; break;
		case MonsterMode::HitRecovery: mact = "HIT"; break;
		case MonsterMode::Death: mact = "DEATH"; break;
		case MonsterMode::RangedAttack:
		case MonsterMode::SpecialRangedAttack: mact = "RANGED"; break;
		case MonsterMode::Charge: mact = "CHARGE"; break;
		case MonsterMode::FadeIn: mact = "FADEIN"; break;
		case MonsterMode::FadeOut: mact = "FADEOUT"; break;
		default: mact = "STAND"; break;
		}
		std::strncpy(med.action, mact, sizeof(med.action) - 1);

		string_view nameView = m.name();
		size_t copyLen = std::min(nameView.size(), sizeof(med.name) - 1);
		std::memcpy(med.name, nameView.data(), copyLen);
		med.name[copyLen] = '\0';

		if (m.isWalking() && m.animInfo.numberOfFrames > 0) {
			Point origin = m.position.tile;
			Point target = m.position.future;
			if (m.mode == MonsterMode::MoveSouthwards) {
				origin = m.position.old;
				target = m.position.tile;
			}
			float progress = static_cast<float>(m.animInfo.currentFrame) / static_cast<float>(m.animInfo.numberOfFrames);
			progress = std::clamp(progress, 0.0f, 1.0f);
			med.posX = static_cast<float>(origin.x) + static_cast<float>(target.x - origin.x) * progress;
			med.posY = static_cast<float>(origin.y) + static_cast<float>(target.y - origin.y) * progress;
		} else {
			med.posX = static_cast<float>(m.position.tile.x);
			med.posY = static_cast<float>(m.position.tile.y);
		}

		Point mTile = m.position.tile;
		bool isLit = IsTileLit(mTile);
		bool isVis = IsTileVisible(mTile);
		if (m.isWalking()) {
			isLit = isLit || IsTileLit(m.position.future);
			isVis = isVis || IsTileVisible(m.position.future);
		}
		bool hasInfra = (MyPlayer != nullptr && MyPlayer->_pInfraFlag);
		// a Hidden waiting for its prey or a Counselor between two places: the 1996 drawing skipped it too
		const bool isHidden = (m.flags & MFLAG_HIDDEN) != 0;
		med.isVisible = isLit && (isVis || hasInfra) && !isHidden;

		result.push_back(med);
	}
	return result;
}

std::vector<uint8_t> GetDungeonSolidityGrid()
{
	ScopedBridgeStateLock lock;
	std::vector<uint8_t> grid(MAXDUNX * MAXDUNY, 0);
	if (!IsBridgeSafeToRead())
		return grid;

	for (int y = 0; y < MAXDUNY; ++y) {
		for (int x = 0; x < MAXDUNX; ++x) {
			uint16_t piece = dPiece[x][y];
			if (piece >= MAXTILES) {
				grid[y * MAXDUNX + x] = 0;
				continue;
			}

			// In town and dungeons, piece 0 can be a valid piece if it has microtiles!
			if (piece == 0 && currlevel != 0 && !LevelCelBlock(DPieceMicros[0].mt[0]).hasValue()) {
				grid[y * MAXDUNX + x] = 0; // Truly empty void
				continue;
			}

			// In dungeons, tiles outside the generated bounds are TRULY EMPTY VOID
			if (currlevel != 0) {
				if (x < 16 || x >= 96 || y < 16 || y >= 96) {
					grid[y * MAXDUNX + x] = 0;
					continue;
				}
			}

			if (TileHasAny(piece, TileProperties::Solid)) {
				grid[y * MAXDUNX + x] = 2; // Solid Wall / Pillar
			} else if (dSpecial[x][y] != 0) {
				grid[y * MAXDUNX + x] = 3; // Doorway / Archway
			} else {
				grid[y * MAXDUNX + x] = 1; // Walkable Floor
			}
		}
	}
	return grid;
}

static void RasterizeClxSpriteRgba(const ClxSprite &sprite, int &outW, int &outH, std::vector<uint8_t> &outRgba, const uint8_t *trn = nullptr)
{
	int w = sprite.width();
	int h = sprite.height();
	if (w <= 0 || h <= 0 || w > 1024 || h > 1024) {
		outW = 0;
		outH = 0;
		outRgba.clear();
		return;
	}

	outW = w;
	outH = h;
	outRgba.assign(w * h * 4, 0);

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());

	if (trn != nullptr) {
		ClxDrawTRN(surface, { 0, h - 1 }, sprite, trn);
	} else {
		ClxDraw(surface, { 0, h - 1 }, sprite);
	}

	// Ensure we use a valid non-black palette (system_palette if faded in and non-black, else orig_palette)
	bool sys_has_color = (system_palette[1].r != 0 || system_palette[1].g != 0 || system_palette[1].b != 0 ||
	                      system_palette[2].r != 0 || system_palette[2].g != 0 || system_palette[2].b != 0);
	const auto &pal = (sgbFadedIn.load() && sys_has_color) ? system_palette : orig_palette;

	uint8_t *dst = outRgba.data();
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				int px = (y * w + x) * 4;
				dst[px + 0] = c.r;
				dst[px + 1] = c.g;
				dst[px + 2] = c.b;
				dst[px + 3] = 255;
			}
		}
	}
}

/** The picture of the hero's movement now. The Warlock has his own numbers of frames and the Warrior's pictures (item 149). */
static ClxSprite HeroPicture(const Player &player)
{
	if (player._pClass != HeroClass::Warlock)
		return player.AnimInfo.currentSprite();
	const PlayerAnimData &warrior = PlayersAnimData[static_cast<size_t>(HeroClass::Warrior)];
	int action = 0;
	int pictureAction = 0;
	if (player._pmode == PM_ATTACK || player._pmode == PM_RATTACK) {
		action = player._pAFNum;
		switch (static_cast<PlayerWeaponGraphic>(player._pgfxnum & 0xF)) {
		case PlayerWeaponGraphic::Bow: pictureAction = warrior.bowActionFrame; break;
		case PlayerWeaponGraphic::Axe: pictureAction = warrior.axeActionFrame; break;
		case PlayerWeaponGraphic::Staff: pictureAction = warrior.staffActionFrame; break;
		default: pictureAction = warrior.swordActionFrame; break; // the same for the rest
		}
	} else if (player._pmode == PM_SPELL) {
		action = player._pSFNum;
		pictureAction = warrior.castingActionFrame;
	}
	const ClxSpriteList pictures = *player.AnimInfo.sprites;
	return pictures[WarriorPicture(player.AnimInfo.getFrameToUseForRendering(), player.AnimInfo.numberOfFrames, action, static_cast<int>(pictures.numSprites()), pictureAction)];
}

D1SpriteFrameRgba GetPlayerSpriteRgba()
{
	ScopedBridgeStateLock lock;
	D1SpriteFrameRgba result;
	if (!IsBridgeSafeToRead())
		return result;

	const Player &player = *MyPlayer;
	if (!player.AnimInfo.sprites)
		return result;

	const ClxSprite sprite = (player._pmode == PM_STAND && player.previewCelSprite) ? *player.previewCelSprite : HeroPicture(player);
	result.frame = player.AnimInfo.getFrameToUseForRendering();
	result.dir = static_cast<int>(player._pdir);
	RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba);
	return result;
}

D1SpriteFrameRgba GetMonsterSpriteRgba(int monsterId)
{
	ScopedBridgeStateLock lock;
	D1SpriteFrameRgba result;
	if (!IsBridgeSafeToRead() || g_D1LevelTransitioning.load() || monsterId < 0)
		return result;

	if (currlevel == 0) {
		if (monsterId >= NUM_TOWNERS)
			return result;
		const auto &towner = Towners[monsterId];
		if (!towner.ownedAnim.has_value() || !towner.anim.has_value() || static_cast<int>(towner._ttype) < 0 || towner._ttype >= NUM_TOWNER_TYPES || towner.anim->numSprites() == 0)
			return result;
		size_t frameIdx = static_cast<size_t>(towner._tAnimFrame);
		if (frameIdx >= towner.anim->numSprites())
			frameIdx = 0;
		const ClxSprite sprite = (*towner.anim)[frameIdx];
		result.frame = static_cast<int>(frameIdx);
		result.dir = 0;
		RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba);
		return result;
	}

	if (monsterId >= static_cast<int>(MaxMonsters))
		return result;

	const Monster &m = Monsters[monsterId];
	if (!m.animInfo.sprites.has_value() || m.animInfo.sprites->numSprites() == 0)
		return result;
	if (m.hitPoints <= 0 && m.mode != MonsterMode::Death)
		return result;

	size_t mFrame = static_cast<size_t>(m.animInfo.getFrameToUseForRendering());
	if (mFrame >= m.animInfo.sprites->numSprites())
		mFrame = 0;
	const ClxSprite sprite = (*m.animInfo.sprites)[mFrame];
	result.frame = static_cast<int>(mFrame);
	result.dir = static_cast<int>(m.direction);

	const uint8_t *trn = nullptr;
	if (m.isUnique())
		trn = m.uniqueMonsterTRN.get();

	RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba, trn);
	return result;
}

namespace {

/** @brief The colours a piece is drawn with, and the Gamma exponent that is already in them. */
std::pair<const host::Color *, float> PiecePalette()
{
	if (!sgbFadedIn.load())
		return { orig_palette.data(), 1.0F };
	return { system_palette.data(), *sgOptions.Graphics.gammaCorrection / 100.0F };
}

} // namespace

D1TilePieceRgba GetDungeonPieceRgba(int pieceId)
{
	ScopedBridgeStateLock lock;
	D1TilePieceRgba result;
	if (!IsBridgeSafeToRead() || pieceId < 0 || pieceId >= MAXTILES || pDungeonCels == nullptr)
		return result;

	const MICROS &micros = DPieceMicros[pieceId];
	int maxRow = -1;
	uint_fast8_t numMicros = std::min<uint_fast8_t>(MicroTileLen, 16);
	for (int i = 0; i < numMicros; i += 2) {
		if (LevelCelBlock(micros.mt[i]).hasValue() || (i + 1 < numMicros && LevelCelBlock(micros.mt[i + 1]).hasValue())) {
			maxRow = i / 2;
		}
	}
	if (maxRow < 0)
		return result;

	int numRows = maxRow + 1;
	int w = 64;
	int h = numRows * 32;

	result.width = w;
	result.height = h;
	result.numRows = numRows;

	// Dual-surface render: identify untouched background pixels even when the
	// DevilutionX dungeon piece intentionally draws palette index 0 (black mortar/shadow).
	OwnedSurface surface0(w, h);
	OwnedSurface surface1(w, h);
	std::memset(surface0.begin(), 0x00, surface0.pitch() * surface0.h());
	std::memset(surface1.begin(), 0xFF, surface1.pitch() * surface1.h());

	const uint8_t *tbl = LightTables[0].data();

	Point renderPos { 0, h - 1 };

	for (int r = 0; r < numRows; ++r) {
		int i = r * 2;
		LevelCelBlock leftBlock { micros.mt[i] };
		if (leftBlock.hasValue()) {
			RenderTile(surface0, renderPos, leftBlock, MaskType::Solid, tbl);
			RenderTile(surface1, renderPos, leftBlock, MaskType::Solid, tbl);
		}
		if (i + 1 < numMicros) {
			LevelCelBlock rightBlock { micros.mt[i + 1] };
			if (rightBlock.hasValue()) {
				RenderTile(surface0, renderPos + Displacement { 32, 0 }, rightBlock, MaskType::Solid, tbl);
				RenderTile(surface1, renderPos + Displacement { 32, 0 }, rightBlock, MaskType::Solid, tbl);
			}
		}
		renderPos.y -= 32;
	}

	result.rgba.resize(w * h * 4, 0);
	uint8_t *dst = result.rgba.data();
	const auto [pal, gamma] = PiecePalette();
	result.gamma = gamma;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src0 = surface0.at(0, y);
		const uint8_t *src1 = surface1.at(0, y);
		for (int x = 0; x < w; ++x) {
			uint8_t idx0 = src0[x];
			if (idx0 == src1[x]) {
				host::Color c = pal[idx0];
				int px = (y * w + x) * 4;
				dst[px + 0] = c.r;
				dst[px + 1] = c.g;
				dst[px + 2] = c.b;
				dst[px + 3] = 255;
			}
		}
	}

	return result;
}

D1SpecialCelRgba GetSpecialCelRgba(int specialId)
{
	ScopedBridgeStateLock lock;
	D1SpecialCelRgba result;
	if (!IsBridgeSafeToRead() || !pSpecialCels.has_value() || specialId <= 0 || static_cast<size_t>(specialId) > pSpecialCels->numSprites())
		return result;

	const ClxSprite sprite = (*pSpecialCels)[specialId - 1];
	int w = sprite.width();
	int h = sprite.height();
	if (w <= 0 || h <= 0 || w > 512 || h > 512)
		return result;

	result.width = w;
	result.height = h;

	OwnedSurface surface(w, h);
	std::memset(surface.begin(), 0, surface.pitch() * surface.h());
	RenderClxSprite(surface, sprite, { 0, 0 });

	result.rgba.resize(w * h * 4, 0);
	uint8_t *dst = result.rgba.data();
	const auto [pal, gamma] = PiecePalette();
	result.gamma = gamma;
	for (int y = 0; y < h; ++y) {
		const uint8_t *src = surface.at(0, y);
		for (int x = 0; x < w; ++x) {
			uint8_t idx = src[x];
			if (idx != 0) {
				host::Color c = pal[idx];
				int px = (y * w + x) * 4;
				dst[px + 0] = c.r;
				dst[px + 1] = c.g;
				dst[px + 2] = c.b;
				dst[px + 3] = 255;
			}
		}
	}
	return result;
}

void CopyD1SpecialGrid(int32_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	if (!IsBridgeSafeToRead()) {
		std::memset(dest, 0, count * sizeof(int32_t));
		return;
	}
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				dest[idx] = static_cast<int32_t>(dSpecial[x][y]);
			}
		}
	}
}

void CopyD1LightGrid(uint8_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	if (!IsBridgeSafeToRead()) {
		std::memset(dest, 15, count);
		return;
	}
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				dest[idx] = dLight[x][y];
			}
		}
	}
}

void CopyD1FlagsGrid(uint8_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	if (!IsBridgeSafeToRead()) {
		std::memset(dest, 0, count);
		return;
	}
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				dest[idx] = static_cast<uint8_t>(dFlags[x][y]);
			}
		}
	}
}

void CopyD1TransGrid(uint8_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	if (!IsBridgeSafeToRead()) {
		std::memset(dest, 0, count);
		return;
	}
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				dest[idx] = static_cast<uint8_t>(dTransVal[x][y]);
			}
		}
	}
}

void CopyD1TransparencyMask(uint8_t *dest, size_t maxTiles)
{
	ScopedBridgeStateLock lock;
	if (dest == nullptr) return;
	size_t count = std::min<size_t>(maxTiles, 112 * 112);
	if (!IsBridgeSafeToRead()) {
		std::memset(dest, 0, count);
		return;
	}
	for (size_t y = 0; y < 112; ++y) {
		for (size_t x = 0; x < 112; ++x) {
			size_t idx = y * 112 + x;
			if (idx < count) {
				int piece = dPiece[x][y];
				dest[idx] = (piece > 0 && TileHasAny(piece, TileProperties::Transparent)) ? 1 : 0;
			}
		}
	}
}

std::vector<uint8_t> GetTransList()
{
	ScopedBridgeStateLock lock;
	std::vector<uint8_t> result(256, 0);
	if (!IsBridgeSafeToRead())
		return result;
	for (size_t i = 0; i < 256; ++i) {
		result[i] = TransList[i] ? 1 : 0;
	}
	return result;
}

std::vector<D1LevelTrigger> GetLevelTriggers()
{
	ScopedBridgeStateLock lock;
	std::vector<D1LevelTrigger> list;
	if (!IsBridgeSafeToRead()) return list;
	for (int i = 0; i < numtrigs; ++i) {
		D1LevelTrigger t;
		t.x = trigs[i].position.x;
		t.y = trigs[i].position.y;
		t.msg = static_cast<int>(trigs[i]._tmsg);
		t.targetLevel = trigs[i]._tlvl;
		list.push_back(t);
	}
	return list;
}

std::vector<D1ObjectInfo> GetActiveObjectsList()
{
	ScopedBridgeStateLock lock;
	std::vector<D1ObjectInfo> list;
	if (!IsBridgeSafeToRead() || currlevel == 0) return list;

	int count = std::min(ActiveObjectCount, MAXOBJECTS);
	for (int i = 0; i < count; ++i) {
		int oi = ActiveObjects[i];
		if (oi < 0 || oi >= MAXOBJECTS) continue;
		const Object &obj = Objects[oi];

		D1ObjectInfo info;
		info.id = oi;
		info.type = obj._otype;
		info.tileX = obj.position.x;
		info.tileY = obj.position.y;
		info.animFrame = obj._oAnimFrame;
		info.animTotal = obj._oAnimLen;
		info.preFlag = obj._oPreFlag;
		info.solid = obj._oSolidFlag;
		info.selectable = (obj._oSelFlag != 0);
		info.width = 0;
		info.height = 0;
		info.isOpen = false;
		info.isBroken = false;
		const char *cat = "MISC";
		if (obj.IsBarrel()) {
			cat = "BARREL";
			info.isBroken = obj.IsBroken();
		} else if (obj.IsChest()) {
			cat = "CHEST";
			info.isOpen = (obj._oAnimFrame > 1 || obj._oSelFlag == 0);
		} else if (IsAnyOf(obj._otype, _object_id::OBJ_L1LDOOR, _object_id::OBJ_L1RDOOR, _object_id::OBJ_L2LDOOR, _object_id::OBJ_L2RDOOR, _object_id::OBJ_L3LDOOR, _object_id::OBJ_L3RDOOR, _object_id::OBJ_L5LDOOR, _object_id::OBJ_L5RDOOR)) {
			cat = "DOOR";
			// R-9: doors carry no Solid ObjectData flag (objdat.cpp: Light | Trap), so _oSolidFlag is always 0
			// and the old `(obj._oVar4 == 1 || obj._oAnimFrame > 1 || !obj._oSolidFlag)` was true for EVERY door:
			// closed doors exported as open, the Remake leaves drew permanently open and the capture harness
			// found no closed door to shoot. _oVar4 is the authoritative state (DOOR_CLOSED=0, DOOR_OPEN=1,
			// DOOR_BLOCKED=2 in objects.cpp; the enum is file-local there). DOOR_BLOCKED means "cannot close
			// while occupied" (OperateDoor) - the engine DRAWS such a door open (SyncDoor -> SetDoorStateOpen,
			// pieces 392/394), so every non-closed state exports open, matching the drawn state.
			info.isOpen = (obj._oVar4 != 0);
		} else if (IsAnyOf(obj._otype, _object_id::OBJ_SARC, _object_id::OBJ_L5SARC)) {
			cat = "SARCOPHAGUS";
			info.isOpen = (obj._oAnimFrame > 1 || obj._oSelFlag == 0);
		} else if (IsAnyOf(obj._otype, _object_id::OBJ_L1LIGHT, _object_id::OBJ_TORCHL, _object_id::OBJ_TORCHR, _object_id::OBJ_TORCHL2, _object_id::OBJ_TORCHR2)) {
			cat = "TORCH";
		} else if (IsAnyOf(obj._otype, _object_id::OBJ_BOOKSTAND, _object_id::OBJ_BOOK2L, _object_id::OBJ_BOOK2R, _object_id::OBJ_BOOKSHELF, _object_id::OBJ_BOOKCASEL, _object_id::OBJ_BOOKCASER, _object_id::OBJ_SKELBOOK, _object_id::OBJ_BLINDBOOK, _object_id::OBJ_BLOODBOOK, _object_id::OBJ_STORYBOOK, _object_id::OBJ_STEELTOME, _object_id::OBJ_L5BOOKS)) {
			cat = "BOOK";
			info.isOpen = (obj._oSelFlag == 0);
		} else if (IsAnyOf(obj._otype, _object_id::OBJ_SHRINEL, _object_id::OBJ_SHRINER, _object_id::OBJ_GOATSHRINE, _object_id::OBJ_CAULDRON)) {
			cat = "SHRINE";
			info.isOpen = (obj._oSelFlag == 0);
		}
		std::strncpy(info.category, cat, sizeof(info.category) - 1);
		// HD sprite lookup key: CEL graphic family name for this object type.
		// AllObjects[_otype].ofindex -> ObjMasterLoadList[ofindex] (same table the
		// engine and RemasterExporter use to load/export objects\<name>.cel).
		{
			const int ot = static_cast<int>(obj._otype);
			if (ot >= 0 && ot < 109) {
				const int gid = static_cast<int>(AllObjects[ot].ofindex);
				if (gid >= 0 && gid < 65 && ObjMasterLoadList[gid] != nullptr) {
					std::strncpy(info.graphic, ObjMasterLoadList[gid], sizeof(info.graphic) - 1);
				}
			}
		}
		if (obj._oAnimData.has_value() && obj._oAnimFrame > 0 &&
		    static_cast<size_t>(obj._oAnimFrame) <= (*obj._oAnimData).numSprites()) {
			const ClxSprite sprite = (*obj._oAnimData)[obj._oAnimFrame - 1];
			info.width = sprite.width();
			info.height = sprite.height();
		}
		list.push_back(info);
	}
	return list;
}

D1ObjectSpriteRgba GetObjectSpriteRgba(int objectId)
{
	ScopedBridgeStateLock lock;
	D1ObjectSpriteRgba result;
	if (!IsBridgeSafeToRead() || currlevel == 0 || objectId < 0 || objectId >= MAXOBJECTS) return result;
	const Object &obj = Objects[objectId];
	if (!obj._oAnimData.has_value() || obj._oAnimFrame <= 0 ||
	    static_cast<size_t>(obj._oAnimFrame) > (*obj._oAnimData).numSprites())
		return result;

	const ClxSprite sprite = (*obj._oAnimData)[obj._oAnimFrame - 1];
	RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba);
	return result;
}

D1ObjectSpriteRgba GetCheckpointPictureRgba(bool isActive)
{
	ScopedBridgeStateLock lock;
	D1ObjectSpriteRgba result;
	if (!IsBridgeSafeToRead())
		return result;
	static const OwnedClxSpriteList Circles = LoadCel("objects\\mcirl", 96); // star, star lit, rings, rings lit
	constexpr size_t Grey = 2;
	constexpr size_t Lit = 3;
	RasterizeClxSpriteRgba(ClxSpriteList { Circles }[isActive ? Lit : Grey], result.width, result.height, result.rgba);
	if (!isActive)
		return result;
	for (size_t i = 0; i + 3 < result.rgba.size(); i += 4) {
		uint8_t *pixel = &result.rgba[i];
		const int red = pixel[0];
		if (red <= pixel[1] + 18)
			continue;
		pixel[0] = static_cast<uint8_t>(red * 35 / 100);
		pixel[1] = static_cast<uint8_t>(red * 72 / 100);
		pixel[2] = static_cast<uint8_t>(std::min(255, red * 5 / 4));
	}
	return result;
}

std::vector<D1ItemInfo> GetActiveItemsList()
{
	ScopedBridgeStateLock lock;
	std::vector<D1ItemInfo> list;
	if (!IsBridgeSafeToRead()) return list;

	for (int y = 0; y < 112; ++y) {
		for (int x = 0; x < 112; ++x) {
			int8_t bItem = dItem[x][y];
			if (bItem <= 0) continue;
			int ii = bItem - 1;
			if (ii < 0 || ii >= MAXITEMS) continue;
			Item &item = Items[ii];
			if (item.isEmpty()) continue;

			if (!item.AnimInfo.sprites.has_value()) {
				GetItemFrm(item);
			}

			D1ItemInfo info;
			info.id = ii;
			info.tileX = x;
			info.tileY = y;
			info.cursId = PictureOf(item);
			info.quality = static_cast<int>(item._iMagical);
			info.identified = item._iIdentified;
			const char *qName = "NORMAL";
			switch (item._iMagical) {
			case ITEM_QUALITY_NORMAL: qName = "NORMAL"; break;
			case ITEM_QUALITY_MAGIC: qName = "MAGIC"; break;
			case ITEM_QUALITY_UNIQUE: qName = "UNIQUE"; break;
			default: qName = "NORMAL"; break;
			}
			std::strncpy(info.qualityName, qName, sizeof(info.qualityName) - 1);
			if (item._itype == ItemType::Gold) {
				std::string valStr = FormatInteger(item._ivalue);
				std::string goldStr = fmt::format(fmt::runtime(_("{:s} gold")), valStr);
				strncpy(info.name, goldStr.c_str(), sizeof(info.name) - 1);
			} else {
				std::string cleanName = SanitizeUtf8(item.getName());
				size_t copyLen = std::min(cleanName.size(), sizeof(info.name) - 1);
				std::memcpy(info.name, cleanName.data(), copyLen);
				info.name[copyLen] = '\0';
			}
			info.name[sizeof(info.name) - 1] = '\0';
			info.width = 0;
			info.height = 0;
			size_t frameToUse = 0;
			if (item.AnimInfo.sprites.has_value()) {
				if (!item._iAnimFlag && item.AnimInfo.numberOfFrames > 0) {
					frameToUse = static_cast<size_t>(item.AnimInfo.numberOfFrames - 1);
				} else {
					frameToUse = static_cast<size_t>(item.AnimInfo.currentFrame);
				}
				if (frameToUse >= (*item.AnimInfo.sprites).numSprites()) {
					frameToUse = (*item.AnimInfo.sprites).numSprites() - 1;
				}
				const ClxSprite sprite = (*item.AnimInfo.sprites)[frameToUse];
				info.width = sprite.width();
				info.height = sprite.height();
			}
			info.animFrame = static_cast<int>(frameToUse);

			// Rich ARPG Item Stats (D4 Tooltip)
			info.itemType = static_cast<int>(item._itype);
			info.minDam = item._iMinDam;
			info.maxDam = item._iMaxDam;
			info.ac = item._iAC;
			info.durability = item._iDurability;
			info.maxDur = item._iMaxDur;
			info.reqStr = item._iMinStr;
			info.reqDex = item._iMinDex;
			(NeedsVitality(*MyPlayer, item) ? info.reqVit : info.reqMag) = item._iMinMag;
			info.value = (item._iIdentified ? item._iIvalue : item._ivalue);

			const char *typeDesc = "Item";
			switch (item._itype) {
			case ItemType::Sword: typeDesc = "Sword"; break;
			case ItemType::Axe: typeDesc = "Axe"; break;
			case ItemType::Bow: typeDesc = "Bow"; break;
			case ItemType::Mace: typeDesc = "Mace"; break;
			case ItemType::Staff: typeDesc = "Staff"; break;
			case ItemType::Shield: typeDesc = "Shield"; break;
			case ItemType::HeavyArmor: typeDesc = "Heavy Armor"; break;
			case ItemType::LightArmor: typeDesc = "Light Armor"; break;
			case ItemType::Helm: typeDesc = "Helm"; break;
			case ItemType::Ring: typeDesc = "Ring"; break;
			case ItemType::Amulet: typeDesc = "Amulet"; break;
			case ItemType::Gold: typeDesc = "Gold"; break;
			case ItemType::Misc: typeDesc = "Consumable"; break;
			default: typeDesc = "Equipment"; break;
			}
			std::strncpy(info.itemTypeDesc, typeDesc, sizeof(info.itemTypeDesc) - 1);

			if (item._iIdentified) {
				std::string mDesc;
				if (item._iPrePower != IPL_INVALID) {
					mDesc += PrintItemPower(item._iPrePower, item);
				}
				if (item._iSufPower != IPL_INVALID) {
					if (!mDesc.empty()) mDesc += " | ";
					mDesc += PrintItemPower(item._iSufPower, item);
				}
				if (item._iMagical == ITEM_QUALITY_UNIQUE && item._iUid >= 0) {
					const UniqueItem &uitem = UniqueItems[item._iUid];
					for (const auto &power : uitem.powers) {
						if (power.type == IPL_INVALID) break;
						if (!mDesc.empty()) mDesc += " | ";
						mDesc += PrintItemPower(power.type, item);
					}
				}
				std::strncpy(info.magicDesc, mDesc.c_str(), sizeof(info.magicDesc) - 1);
			}

			list.push_back(info);
		}
	}
	return list;
}

D1ItemSpriteRgba GetGroundItemSpriteRgba(int itemId)
{
	ScopedBridgeStateLock lock;
	D1ItemSpriteRgba result;
	if (!IsBridgeSafeToRead() || itemId < 0 || itemId >= MAXITEMS) return result;
	Item &item = Items[itemId];
	if (!item.AnimInfo.sprites.has_value()) {
		GetItemFrm(item);
	}
	if (!item.AnimInfo.sprites.has_value()) return result;

	size_t frameToUse = 0;
	if (!item._iAnimFlag && item.AnimInfo.numberOfFrames > 0) {
		frameToUse = static_cast<size_t>(item.AnimInfo.numberOfFrames - 1);
	} else {
		frameToUse = static_cast<size_t>(item.AnimInfo.getFrameToUseForRendering());
	}
	if (frameToUse >= (*item.AnimInfo.sprites).numSprites()) {
		frameToUse = (*item.AnimInfo.sprites).numSprites() - 1;
	}

	const ClxSprite sprite = (*item.AnimInfo.sprites)[frameToUse];
	RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba);
	return result;
}

bool IsItemLabelHighlightEnabled()
{
	if (!IsBridgeSafeToRead()) return true;
	return devilution::IsHighlightingLabelsEnabled();
}

std::vector<D1CorpseInfo> GetActiveCorpsesList()
{
	ScopedBridgeStateLock lock;
	std::vector<D1CorpseInfo> list;
	if (!IsBridgeSafeToRead()) return list;

	for (int y = 0; y < 112; ++y) {
		for (int x = 0; x < 112; ++x) {
			int8_t bDead = dCorpse[x][y];
			if (bDead == 0) continue;
			int corpseIdx = (bDead & 0x1F) - 1;
			if (corpseIdx < 0 || corpseIdx >= static_cast<int>(MaxCorpses)) continue;
			int dir = (bDead >> 5) & 7;
			const Corpse &corpse = Corpses[corpseIdx];
			if (!corpse.sprites.has_value()) continue;

			D1CorpseInfo info;
			info.tileX = x;
			info.tileY = y;
			info.corpseIdx = corpseIdx;
			info.dir = dir;
			info.frame = corpse.frame;
			info.width = corpse.width;
			info.height = 0;

			// Lookup monster name corresponding to this corpse
			const char *mName = "";
			if (corpse.translationPaletteIndex != 0 && static_cast<size_t>(corpse.translationPaletteIndex - 1) < MaxMonsters) {
				info.monsterType = static_cast<int>(Monsters[corpse.translationPaletteIndex - 1].type().type);
				auto nv = Monsters[corpse.translationPaletteIndex - 1].name();
				size_t clen = std::min(nv.size(), sizeof(info.monsterName) - 1);
				std::memcpy(info.monsterName, nv.data(), clen);
				info.monsterName[clen] = '\0';
			} else {
				for (size_t i = 0; i < LevelMonsterTypeCount; ++i) {
					if (LevelMonsterTypes[i].corpseId == (corpseIdx + 1)) {
						info.monsterType = static_cast<int>(LevelMonsterTypes[i].type);
						if (LevelMonsterTypes[i].data != nullptr) {
							mName = LevelMonsterTypes[i].data->name;
						}
						break;
					}
				}
				if (mName != nullptr && mName[0] != '\0') {
					strncpy(info.monsterName, mName, sizeof(info.monsterName) - 1);
					info.monsterName[sizeof(info.monsterName) - 1] = '\0';
				}
			}

			list.push_back(info);
		}
	}
	return list;
}

D1CorpseSpriteRgba GetCorpseSpriteRgba(int corpseIdx, int dir)
{
	ScopedBridgeStateLock lock;
	D1CorpseSpriteRgba result;
	if (!IsBridgeSafeToRead() || corpseIdx < 0 || corpseIdx >= static_cast<int>(MaxCorpses))
		return result;

	const Corpse &corpse = Corpses[corpseIdx];
	if (!corpse.sprites.has_value())
		return result;

	Direction d = static_cast<Direction>(std::clamp(dir, 0, 7));
	auto sprites = corpse.spritesForDirection(d);
	if (sprites.numSprites() == 0)
		return result;

	int frameIdx = std::clamp(corpse.frame, 0, static_cast<int>(sprites.numSprites()) - 1);
	const ClxSprite sprite = sprites[frameIdx];
	const uint8_t *trn = nullptr;
	if (corpse.translationPaletteIndex != 0 && static_cast<size_t>(corpse.translationPaletteIndex - 1) < MaxMonsters) {
		trn = Monsters[corpse.translationPaletteIndex - 1].uniqueMonsterTRN.get();
	}
	RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba, trn);
	return result;
}

Point MapIsometricToScreenCoords(float isoX, float isoY)
{
	float fx = (isoX / 32.0f + isoY / 16.0f) * 0.5f;
	float fy = (isoY / 16.0f - isoX / 32.0f) * 0.5f;
	int tx = static_cast<int>(std::floor(fx));
	int ty = static_cast<int>(std::floor(fy));
	float subX = fx - static_cast<float>(tx);
	float subY = fy - static_cast<float>(ty);
	int dx = static_cast<int>((subX - subY) * 32.0f);
	int dy = static_cast<int>((subX + subY) * 16.0f);
	return TileToScreenCoords(Point { tx, ty }, Displacement { dx, dy });
}

std::vector<D1MissileInfo> GetActiveMissilesList()
{
	ScopedBridgeStateLock lock;
	std::vector<D1MissileInfo> list;
	if (!IsBridgeSafeToRead()) return list;

	int index = 0;
	for (const auto &missile : Missiles) {
		int currentId = index++;
		if (!missile._miDrawFlag || !missile._miAnimData.has_value() || missile._miAnimFrame <= 0 ||
		    static_cast<size_t>(missile._miAnimFrame) > (*missile._miAnimData).numSprites()) {
			continue;
		}

		const ClxSprite sprite = (*missile._miAnimData)[missile._miAnimFrame - 1];
		int w = sprite.width();
		int h = sprite.height();

		Point mTile = (missile.position.tileForRendering != Point { 0, 0 }) ? missile.position.tileForRendering : missile.position.tile;
		Displacement mOffset = (missile.position.offsetForRendering != Displacement {}) ? missile.position.offsetForRendering : missile.position.offset;

		float isoX = static_cast<float>(mTile.x - mTile.y) * 32.0f + static_cast<float>(mOffset.deltaX);
		float isoY = static_cast<float>(mTile.x + mTile.y) * 16.0f + static_cast<float>(mOffset.deltaY);

		D1MissileInfo info;
		info.id = currentId;
		info.type = static_cast<int>(missile._miAnimType);
		info.dir = static_cast<int>(missile._mimfnum);
		info.posX = isoX;
		info.posY = isoY;
		info.tileX = mTile.x;
		info.tileY = mTile.y;
		info.animFrame = missile._miAnimFrame;
		info.width = w;
		info.height = h;
		info.lightFlag = missile._miLightFlag;
		info.preFlag = missile._miPreFlag;
		info.pact = static_cast<int>(LookOf(missile));
		info.reach = ReachOf(missile);
		// HD sprite lookup key: MissileSpriteData cel name for _miAnimType
		// (same table the engine and RemasterExporter use for missiles\<name>.cl2).
		{
			// MissileSpriteData is declared as an unsized extern array (misdat.h),
			// so bound it by the MissileGraphicID enum instead of sizeof.
			const int gidx = static_cast<int>(missile._miAnimType);
			if (gidx >= 0 && gidx <= static_cast<int>(MissileGraphicID::None)
			    && MissileSpriteData[gidx].name[0] != '\0') {
				std::strncpy(info.cel, MissileSpriteData[gidx].name, sizeof(info.cel) - 1);
			}
		}
		list.push_back(info);
	}
	return list;
}

D1MissileSpriteRgba GetMissileSpriteRgba(int missileId)
{
	ScopedBridgeStateLock lock;
	D1MissileSpriteRgba result;
	if (!IsBridgeSafeToRead() || missileId < 0) return result;

	int index = 0;
	for (const auto &missile : Missiles) {
		if (index++ == missileId) {
			if (!missile._miAnimData.has_value() || missile._miAnimFrame <= 0 ||
			    static_cast<size_t>(missile._miAnimFrame) > (*missile._miAnimData).numSprites()) {
				return result;
			}
			const ClxSprite sprite = (*missile._miAnimData)[missile._miAnimFrame - 1];
			const uint8_t *trn = nullptr;
			if (missile._miUniqTrans != 0 && missile._misource >= 0 && static_cast<size_t>(missile._misource) < MaxMonsters) {
				trn = Monsters[missile._misource].uniqueMonsterTRN.get();
			}
			RasterizeClxSpriteRgba(sprite, result.width, result.height, result.rgba, trn);
			return result;
		}
	}
	return result;
}

int GetModalType()
{
	if (!IsBridgeSafeToRead()) return 0;
	if (gmenu_is_active() || PauseMode != 0 || MyPlayerIsDead) return 1; // Esc Menu / Pause / Death Menu
	if (stextflag != TalkID::None || qtextflag || talkflag) return 2; // NPC Dialog / Store
	return 0;
}

bool IsModalActiveLive()
{
	if (!IsBridgeSafeToRead()) return false;
	// R-5b: the gold dialogs are drawn by Godot; they still make the modal active so the Godot panel opens
	// and world input is blocked.
	return (stextflag != TalkID::None || talkflag || qtextflag || gmenu_is_active() || PauseMode != 0 || MyPlayerIsDead || DropGoldFlag || IsWithdrawGoldOpen);
}

bool IsAutomapActive()
{
	if (!IsBridgeSafeToRead()) return false;
	return AutomapActive;
}

bool IsTextInputActiveLive()
{
	if (IsTextInputActive()) return true;
	if (gbRunGame && (talkflag || DropGoldFlag || IsWithdrawGoldOpen)) return true;
	return false;
}

bool IsPlayerDeadLive()
{
	if (!IsBridgeSafeToRead()) return false;
	return MyPlayerIsDead || (MyPlayer != nullptr && MyPlayer->_pmode == PM_DEATH);
}

// =====================================================================
// Godot native-modal-overlay bridge.
// Exports the ACTIVE menu items + current selection for every D1 modal
// (pause/gamemenu, dialog/store, death-restart) so the Godot overlay can
// render D1's own menus with Control nodes instead of blitting its vanilla
// frame onto the mesh. Selection/buy/enter actions stay handled by D1's own
// keyboard input; Godot just renders rows and forwards keys.
// =====================================================================

std::vector<D1MenuItemInfo> GetCurrentMenuItems()
{
	auto out = std::vector<D1MenuItemInfo>();
	if (!IsBridgeSafeToRead())
		return out;
	ScopedBridgeStateLock lock;
	const int t = GetModalType();
	if (t == 2) {
		if (qtextflag) {
			return out;
		}
		// Dialog / store: stext lines.
		auto lines = devilution::GetStoreDialogLines();
		for (const auto &s : lines)
			out.push_back(D1MenuItemInfo{ s.text, true, s.selectable, s.price, s.power });
	} else if (t == 1) {
		// Pause / death-restart: gamemenu items.
		auto items = devilution::GetCurrentGamemenuItems();
		for (const auto &it : items)
			out.push_back(D1MenuItemInfo{ it.text, it.enabled, it.enabled });
	}
	return out;
}

int GetCurrentModalSelectionIndex()
{
	if (!IsBridgeSafeToRead()) return -1;
	ScopedBridgeStateLock lock;
	const int t = GetModalType();
	if (t == 2) return devilution::GetCurrentStextSel();
	if (t == 1) return GetCurrentGamemenuSelection();
	return -1;
}

void ActivateModalItem(int index)
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead()) return;
	const int t = GetModalType();
	if (t == 1) {
		devilution::ActivateGamemenuItem(index);
	} else if (t == 2) {
		if (qtextflag) {
			devilution::DismissQText();
		} else {
			devilution::ActivateStextItem(index);
		}
	}
}

void SelectModalItem(int index)
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead()) return;
	const int t = GetModalType();
	if (t == 1) {
		devilution::SelectGamemenuItem(index);
	} else if (t == 2) {
		devilution::SelectStextItem(index);
	}
}

bool IsQTextActive()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead()) return false;
	return qtextflag;
}

std::vector<std::string> GetQTextLines()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || !qtextflag) return {};
	return devilution::GetRawQTextLines();
}

std::string GetQTextTitle()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead()) return "";
	if (qtextflag && !g_ActiveQuestTitle.empty()) {
		return g_ActiveQuestTitle;
	}

	if (qtextflag && g_ActiveSpeechId >= 0 && g_ActiveSpeechId < 258) {
		_speech_id sid = static_cast<_speech_id>(g_ActiveSpeechId);
		_sfx_id sfx = Speeches[sid].sfxnr;

		// Match any quest from QuestsData FIRST!
		for (size_t q = 0; q < MAXQUESTS; ++q) {
			if (QuestsData[q]._qdmsg == sid || Quests[q]._qmsg == sid) {
				return std::string(_(QuestsData[q]._qlstr));
			}
		}

		// Towners
		if (sfx >= TSFX_STORY0 && sfx <= TSFX_STORY38) return std::string(_("Cain the Elder"));
		if (sfx >= TSFX_TAVERN0 && sfx <= TSFX_TAVERN45) return std::string(_("Ogden the Tavern Owner"));
		if (sfx >= TSFX_HEALER1 && sfx <= TSFX_HEALER47) return std::string(_("Pepin the Healer"));
		if (sfx >= TSFX_BMAID1 && sfx <= TSFX_BMAID40) return std::string(_("Gillian the Barmaid"));
		if (sfx >= TSFX_SMITH1 && sfx <= TSFX_SMITH56) return std::string(_("Griswold the Blacksmith"));
		if (sfx >= TSFX_DRUNK1 && sfx <= TSFX_DRUNK35) return std::string(_("Farnham the Drunk"));
		if (sfx >= TSFX_WITCH1 && sfx <= TSFX_WITCH42) return std::string(_("Adria the Witch"));
		if (sfx >= TSFX_PEGBOY1 && sfx <= TSFX_PEGBOY43) return std::string(_("Wirt the Peg-legged boy"));
		if (sfx >= TSFX_COW1 && sfx <= TSFX_COW8) return std::string(_("Complete Nut"));
		if (sfx >= TSFX_FARMER1 && sfx <= TSFX_FARMER9) return std::string(_("Lester the Farmer"));
		if (sid >= TEXT_GIRL1 && sid <= TEXT_GIRL4) return std::string(_("Celia"));

		// Bosses & Unique Monsters
		if (sfx == USFX_CLEAVER) return std::string(_("The Butcher"));
		if (sfx >= USFX_GARBUD1 && sfx <= USFX_GARBUD4) return std::string(_("Gharbad the Weak"));
		if (sfx >= USFX_LACH1 && sfx <= USFX_LACH3) return std::string(_("Lachdanan"));
		if (sfx == USFX_LAZ1 || sfx == USFX_LAZ2) return std::string(_("Archbishop Lazarus"));
		if (sfx == USFX_SKING1) return std::string(_("The Skeleton King"));
		if (sfx >= USFX_SNOT1 && sfx <= USFX_SNOT3) return std::string(_("Snotspill"));
		if (sfx == USFX_WARLRD1 || sfx == USFX_WLOCK1) return std::string(_("Warlord of Blood"));
		if (sfx == USFX_ZHAR1 || sfx == USFX_ZHAR2) return std::string(_("Zhar the Mad"));
		if (sfx >= USFX_DEFILER1 && sfx <= USFX_DEFILER8) return std::string(_("The Defiler"));
		if (sfx >= USFX_NAKRUL1 && sfx <= USFX_NAKRUL6) return std::string(_("Na-Krul"));

		// Dungeon books / special lore speeches
		if (sid == TEXT_BOOK9) return std::string(_("Tome of Knowledge"));
		if (sid == TEXT_BUTCH9) return std::string(_("Wounded Townsman"));
		if (sid >= TEXT_BLOOD1 && sid <= TEXT_BLOOD8) return std::string(_("Book of Blood"));
		if (sid == TEXT_BLOODWAR) return std::string(_("Book of Blood"));
		if (sid >= TEXT_BLIND1 && sid <= TEXT_BLIND8) return std::string(_("Book of the Blind"));
		if (sid == TEXT_BLINDING) return std::string(_("Book of the Blind"));
		if (sid >= TEXT_BONE1 && sid <= TEXT_BONE8) return std::string(_("Mythical Book"));
		if (sid == TEXT_BONER || sid == TEXT_BLOODY) return std::string(_("Mythical Book"));
	}

	if (stextflag != TalkID::None && leveltype == DTYPE_TOWN) {
		return devilution::GetActiveTalkerName();
	}

	return "Dialogue";
}

void DismissQText()
{
	g_ActiveQuestTitle.clear();
	if (!IsBridgeSafeToRead()) return;
	devilution::DismissRawQText();
}

D1MapLevel GetMapLevel()
{
	ScopedBridgeStateLock lock;
	D1MapLevel level;
	if (!IsBridgeSafeToRead())
		return level;
	level.level = currlevel;
	level.kind = static_cast<int>(leveltype);
	level.places = GetAutomapPlaces();
	level.words = GetAutomapLines();
	const int first = AutomapFirstCell();
	const auto known = [&](Point place) {
		for (int y = std::max(place.y - 1, 0); y <= std::min(place.y + 1, DMAXY - 1); y++) {
			for (int x = std::max(place.x - 1, 0); x <= std::min(place.x + 1, DMAXX - 1); x++) {
				if (level.places[static_cast<size_t>(y) * DMAXX + x].known != 0)
					return true;
			}
		}
		return false;
	};
	for (int i = 0; i < numtrigs; ++i) {
		const Point cell = trigs[i].position;
		if (known({ (cell.x - first) / 2, (cell.y - first) / 2 }))
			level.ways.push_back({ (cell.x - first) / 2.0F, (cell.y - first) / 2.0F, static_cast<int>(trigs[i]._tmsg), trigs[i]._tlvl });
	}
	const auto mark = [&](Point cell, D1MapMarkKind kind) {
		if (known({ (cell.x - first) / 2, (cell.y - first) / 2 }))
			level.marks.push_back({ (cell.x - first) / 2.0F, (cell.y - first) / 2.0F, kind });
	};
	if (leveltype == DTYPE_HELL && !setlevel) {
		for (int i = 0; i < ActiveObjectCount; i++) {
			const Object &object = Objects[ActiveObjects[i]];
			if (currlevel == 16 && object._otype == OBJ_SWITCHSKL)
				mark(object.position, object._oSelFlag != 0 ? D1MapMarkKind::Lever : D1MapMarkKind::PulledLever);
			else if (object._otype == OBJ_LAZSTAND && object._oSelFlag != 0)
				mark(object.position, D1MapMarkKind::StaffStand);
		}
		const bool isOpen = UseMultiplayerQuests() || IsAnyOf(Quests[Q_DIABLO]._qactive, QUEST_ACTIVE, QUEST_DONE);
		if (currlevel == Quests[Q_DIABLO]._qlevel && !isOpen)
			mark(Quests[Q_BETRAYER].position + Displacement { 2, 2 }, D1MapMarkKind::ClosedGate); // the pentagram's middle
	}
	for (const Missile &missile : Missiles) {
		if (missile._mitype == MissileID::RedPortal && !missile._miDelFlag)
			mark(missile.position.tile, D1MapMarkKind::RedPortal);
	}
	if (const std::optional<Point> checkpoint = CheckpointHere())
		mark(*checkpoint, IsCheckpointActive(currlevel) ? D1MapMarkKind::Checkpoint : D1MapMarkKind::SleepingCheckpoint);
	return level;
}

D1MapState GetMapState()
{
	ScopedBridgeStateLock lock;
	D1MapState state;
	if (!IsBridgeSafeToRead())
		return state;
	state.there = true;
	state.big = AutomapActive;
	state.small = *sgOptions.Resurrected.smallMap;
	state.scale = AutoMapScale;
	const auto first = static_cast<float>(AutomapFirstCell());
	for (size_t id = 0; id < Players.size(); ++id) {
		const Player &player = Players[id];
		const bool own = &player == MyPlayer;
		if (!player.plractive || !player.isOnActiveLevel() || player._pLvlChanging || !(own || player.friendlyMode))
			continue;
		const auto [x, y] = SmoothCell(player);
		state.players.push_back({ (x - first) / 2, (y - first) / 2, static_cast<int>(player._pdir), static_cast<int>(id), own });
		if (own) {
			state.middleX = state.players.back().x + static_cast<float>(AutomapOffset.deltaX);
			state.middleY = state.players.back().y + static_cast<float>(AutomapOffset.deltaY);
		}
	}
	if (AutoMapShowItems) {
		const Point tile = MyPlayer->position.tile;
		for (int y = std::max(tile.y - 8, 0); y < std::min(tile.y + 8, MAXDUNY); y++) {
			for (int x = std::max(tile.x - 8, 0); x < std::min(tile.x + 8, MAXDUNX); x++) {
				if (dItem[x][y] != 0)
					state.items.emplace_back((static_cast<float>(x) - first) / 2, (static_cast<float>(y) - first) / 2);
			}
		}
	}
	return state;
}

D1Checkpoint GetCheckpoint()
{
	ScopedBridgeStateLock lock;
	const std::optional<Point> here = IsBridgeSafeToRead() ? CheckpointHere() : std::nullopt;
	if (!here)
		return {};
	return { currlevel, here->x, here->y, IsCheckpointActive(currlevel), IsCheckpointListOpen() };
}

D1CheckpointList GetCheckpointList()
{
	ScopedBridgeStateLock lock;
	D1CheckpointList list;
	if (!IsBridgeSafeToRead())
		return list;
	for (const CheckpointWay &way : CheckpointWays())
		list.ways.push_back({ way.level, static_cast<int>(GetLevelType(way.level)), way.isActive, way.isHere });
	const CheckpointFee fee = CheckpointFeeOf(*MyPlayer);
	constexpr const char *Names[] = { "free", "mana", "charge", "scroll", "missing" };
	list.price = Names[static_cast<size_t>(fee.kind)];
	list.amount = fee.amount;
	list.left = fee.left;
	return list;
}

D1CheckpointTrial GetCheckpointTrial()
{
#ifdef _DEBUG
	ScopedBridgeStateLock lock;
	const CheckpointTrial trial = DevCheckpointTrial();
	return { trial.levels, trial.without, { trial.room[0], trial.room[1], trial.room[2] }, trial.covered, trial.crowded, trial.leastSteps };
#else
	return {};
#endif
}

D1TouchTarget GetTouchTargetInfo()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead())
		return {};
	const TouchTarget target = GetTouchTarget();
	constexpr const char *Kinds[] = { "none", "attack", "talk", "open", "pickup", "stairs" };
	return { Kinds[static_cast<size_t>(target.kind)], target.cell.x, target.cell.y };
}

D1StoreGoods GetBridgeStoreGoods()
{
	D1StoreGoods result;
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr)
		return result;
	constexpr const char *Kinds[] = { "", "buy", "sell", "repair", "recharge", "identify" };
	const StoreListKind kind = GetStoreListKind();
	result.kind = Kinds[static_cast<size_t>(kind)];
	result.deals = GetLastStoreDeal().count;
	const uint32_t gold = devilution::GetStoreGold();
	int row = 0;
	for (const StoreGood &good : devilution::GetStoreGoods()) {
		D1StoreGood &out = result.goods.emplace_back();
		out.item = ConvertItemToInvData(*good.item, row++, 0, 0, -1);
		out.price = good.price;
		out.affordable = kind == StoreListKind::Sell || gold >= static_cast<uint32_t>(good.price);
		out.worn = good.worn;
	}
	return result;
}

D1StoreRev GetBridgeStoreRev()
{
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead())
		return {};
	return { GetStoreListKind() != StoreListKind::None ? static_cast<int>(stextflag) : 0, GetLastStoreDeal().count };
}

D1StoreAnswer GetBridgeStoreAnswer()
{
	D1StoreAnswer result;
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr)
		return result;
	const StoreDeal &deal = GetLastStoreDeal();
	if (deal.count == 0)
		return result;
	constexpr const char *Words[] = { "done", "no_money", "no_room", "nothing" };
	result.answer = Words[static_cast<size_t>(deal.answer)];
	result.hasItem = !deal.item.isEmpty();
	if (result.hasItem)
		result.item = ConvertItemToInvData(deal.item, -1, 0, 0, -1);
	return result;
}

int GetBridgeStoreGold()
{
	if (!IsBridgeSafeToRead()) return -1;
	ScopedBridgeStateLock lock;
	if (!devilution::IsRenderGold()) return -1;
	return static_cast<int>(devilution::GetStoreGold());
}

bool GetBridgeStorePage(int &first, int &max)
{
	if (!IsBridgeSafeToRead()) return false;
	ScopedBridgeStateLock lock;
	const devilution::D1StorePage page = devilution::GetStorePage();
	first = page.first;
	max = page.max;
	return page.first >= 0;
}

bool IsBridgeStashOpen()
{
	if (!IsBridgeSafeToRead()) return false;
	return devilution::IsStashOpen;
}

void CloseBridgeStash()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame) return;
	devilution::CloseStash();
	g_InventoryVersion.fetch_add(1);
}

D1StashInfo GetStashInfo()
{
	D1StashInfo info;
	if (!IsBridgeSafeToRead()) return info;
	ScopedBridgeStateLock lock;
	info.page = devilution::Stash.GetPage() + 1;
	info.totalPages = 100;
	info.gold = devilution::Stash.gold;
	return info;
}

std::vector<D1InvItemData> GetStashItems()
{
	if (!IsBridgeSafeToRead() || !devilution::IsStashOpen) return {};
	ScopedBridgeStateLock lock;

	std::vector<D1InvItemData> result;
	for (int y = 0; y < 10; ++y) {
		for (int x = 0; x < 10; ++x) {
			Point slot { x, y };
			devilution::StashStruct::StashCell itemId = devilution::Stash.GetItemIdAtPosition(slot);
			if (itemId == devilution::StashStruct::EmptyCell)
				continue;
			if (itemId >= devilution::Stash.stashList.size())
				continue;
			const Item &item = devilution::Stash.stashList[itemId];
			if (item.position != slot)
				continue; // Only take the root slot of multi-cell items
			Size sz = GetInventorySize(item);
			int topX = item.position.x;
			int topY = item.position.y - (sz.height - 1);
			result.push_back(ConvertItemToInvData(item, topY * 10 + topX, topX, topY, itemId));
		}
	}
	return result;
}

void StashChangePage(int delta)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || !devilution::IsStashOpen) return;
	if (delta > 0)
		devilution::Stash.NextPage(static_cast<unsigned>(delta));
	else if (delta < 0)
		devilution::Stash.PreviousPage(static_cast<unsigned>(-delta));
	g_InventoryVersion.fetch_add(1);
}

void StashSetPage(int page)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || !devilution::IsStashOpen) return;
	if (page >= 1 && page <= 100)
		devilution::Stash.SetPage(static_cast<unsigned>(page - 1));
	g_InventoryVersion.fetch_add(1);
}

void ClickStashSlot(int cellIdx, bool isShift, bool isCtrl)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || !devilution::IsStashOpen)
		return;

	if (cellIdx < 0 || cellIdx >= 100)
		return;

	int cellX = cellIdx % 10;
	int cellY = cellIdx / 10;
	Point slot { cellX, cellY };

	// Targeting cursors in stash (CURSOR_IDENTIFY, CURSOR_REPAIR, CURSOR_RECHARGE, CURSOR_OIL)
	if (pcurs > CURSOR_HAND && pcurs < CURSOR_FIRSTITEM) {
		devilution::StashStruct::StashCell itemId = devilution::Stash.GetItemIdAtPosition(slot);
		if (itemId != devilution::StashStruct::EmptyCell && itemId < devilution::Stash.stashList.size()) {
			Item &item = devilution::Stash.stashList[itemId];
			if (pcurs == CURSOR_IDENTIFY) {
				item._iIdentified = true;
				PlaySFX(ItemInvSnds[ItemCAnimTbl[item._iCurs]]);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_REPAIR) {
				RepairItem(item, MyPlayer->_pLevel);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_RECHARGE) {
				RechargeItem(item, *MyPlayer);
				NewCursor(CURSOR_HAND);
			} else if (pcurs == CURSOR_OIL) {
				if (ApplyOilToItem(item, *MyPlayer))
					NewCursor(CURSOR_HAND);
			}
		} else {
			NewCursor(CURSOR_HAND);
		}
		CalcPlrInv(*MyPlayer, true);
		g_InventoryVersion.fetch_add(1);
		return;
	}

	if (!MyPlayer->HoldItem.isEmpty()) {
		devilution::PasteItemToStashSlot(slot);
	} else if (isCtrl) {
		devilution::StashStruct::StashCell itemId = devilution::Stash.GetItemIdAtPosition(slot);
		if (itemId != devilution::StashStruct::EmptyCell) {
			devilution::TransferItemToInventory(*MyPlayer, itemId);
		}
	} else {
		devilution::CutItemFromStashSlot(slot, isShift);
	}

	CalcPlrInv(*MyPlayer, true);
	g_InventoryVersion.fetch_add(1);
}

void StashWithdrawGold(int amount)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || !devilution::IsStashOpen)
		return;
	if (amount <= 0 || amount > devilution::Stash.gold)
		amount = devilution::Stash.gold;
	if (amount <= 0)
		return;
	int leftover = AddGoldToInventory(*MyPlayer, amount);
	int taken = amount - leftover;
	devilution::Stash.gold -= taken;
	devilution::Stash.dirty = true;
	CalcPlrInv(*MyPlayer, true);
	g_InventoryVersion.fetch_add(1);
}

// R-5b: the gold split / withdraw dialogs. Godot draws them; the engine keeps the
// input state (max, value buffer) and applies the gold math through its own key handlers.
D1GoldDialogInfo GetGoldDialogInfo()
{
	D1GoldDialogInfo info;
	if (!IsBridgeSafeToRead())
		return info;
	ScopedBridgeStateLock lock;
	if (DropGoldFlag) {
		info.open = true;
		info.kind = 1;
		info.max = GoldDropMax();
		info.value = GoldDropValue();
	} else if (IsWithdrawGoldOpen) {
		info.open = true;
		info.kind = 2;
		info.max = GoldWithdrawMax();
		info.value = GoldWithdrawValue();
	}
	return info;
}

void GoldDialogSetValue(int value)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	if (DropGoldFlag)
		GoldDropSetInputValue(value);
	else if (IsWithdrawGoldOpen)
		GoldWithdrawSetInputValue(value);
}

void GoldDialogConfirm()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	// The engine's own key handlers apply the split / withdraw (Rule #8): Enter on an empty or 0 value
	// just closes the dialog; a dead player closes without applying.
	if (DropGoldFlag)
		control_drop_gold(host::Key::Return);
	else if (IsWithdrawGoldOpen)
		WithdrawGoldKeyPress(host::Key::Return);
}

void GoldDialogCancel()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr)
		return;
	if (DropGoldFlag)
		CloseGoldDrop();
	else if (IsWithdrawGoldOpen)
		CloseGoldWithdraw();
}

void GoldDialogOpenWithdraw()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr || !devilution::IsStashOpen)
		return;
	StartGoldWithdraw();
}

bool IsSpellBookOpen()
{
	if (!IsBridgeSafeToRead()) return false;
	return devilution::sbookflag;
}

void ToggleSpellBook()
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame) return;
	devilution::SpellBookKeyPressed();
	g_InventoryVersion.fetch_add(1);
}

int GetSpellBookPage()
{
	if (!IsBridgeSafeToRead()) return 0;
	return devilution::sbooktab;
}

void SetSpellBookPage(int page)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame) return;
	devilution::sbooktab = std::clamp(page, 0, static_cast<int>(SpellBookPageCount()) - 1);
}

int GetSpellBookPages()
{
	ScopedBridgeStateLock lock;
	return IsBridgeSafeToRead() ? static_cast<int>(SpellBookPageCount()) : 0;
}

/** What the spell does at the hero's level of it, as the engine's book says it. */
static std::string SpellEffectText(SpellID sn)
{
	if (sn == SpellID::BoneSpirit)
		return std::string(_("Dmg: 1/3 target hp"));
	if (const std::optional<BurningDamage> fire = GetBurningDamage(*MyPlayer, sn))
		return fmt::format(fmt::runtime(_("Damage per second: {:d} - {:d}. It burns for {:d} seconds.")), fire->least, fire->most, fire->seconds);
	int minDmg = 0;
	int maxDmg = 0;
	GetDamageAmt(sn, &minDmg, &maxDmg);
	if (minDmg == -1)
		return {};
	if (sn == SpellID::Healing || sn == SpellID::HealOther)
		return fmt::format(fmt::runtime(_("Heals: {:d} - {:d}")), minDmg, maxDmg);
	return fmt::format(fmt::runtime(_("Damage: {:d} - {:d}")), minDmg, maxDmg);
}

D1SpellBookEntry GetSpellInfo(int spellId, int spellType)
{
	D1SpellBookEntry entry;
	const SpellID sn = static_cast<SpellID>(spellId);
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr || !IsValidSpell(sn))
		return entry;
	const Player &player = *MyPlayer;
	const SpellType type = static_cast<SpellType>(spellType);
	entry.spellId = spellId;
	entry.spellType = spellType;
	entry.name = pgettext("spell", GetSpellData(sn).sNameText);
	entry.isEquipped = sn == player._pRSpell && type == player._pRSplType;
	entry.level = player.GetSpellLevel(sn);
	entry.mana = type == SpellType::Spell && !PaysWithLife(player, sn) ? GetManaAmount(player, sn) >> 6 : 0;
	entry.life = type == SpellType::Spell ? LifePriceOf(player, sn) : 0;
	entry.canCast = CheckSpell(player, sn, type, true) == SpellCheckResult::Success
	    && (leveltype != DTYPE_TOWN || GetSpellData(sn).isAllowedInTown());
	if (type == SpellType::Skill) {
		entry.typeText = _("Skill");
	} else if (type == SpellType::Charges) {
		const int charges = player.InvBody[INVLOC_HAND_LEFT]._iCharges;
		entry.typeText = fmt::format(fmt::runtime(ngettext("Staff ({:d} charge)", "Staff ({:d} charges)", charges)), charges);
	} else if (type == SpellType::Scroll) {
		int scrolls = 0;
		for (const Item &item : InventoryAndBeltPlayerItemsRange { *MyPlayer }) {
			if (item.isScrollOf(sn))
				scrolls++;
		}
		entry.typeText = fmt::format(fmt::runtime(ngettext("{:d} Scroll", "{:d} Scrolls", scrolls)), scrolls);
	} else {
		entry.typeText = fmt::format(fmt::runtime(_("Level {:d}")), entry.level);
	}
	if (type == SpellType::Skill)
		entry.detail = SpellCard(player, sn);
	else if (entry.level > 0)
		entry.detail = SpellEffectText(sn);
	if (type != SpellType::Skill)
		entry.note = SpellCard(player, sn);
	return entry;
}

std::vector<D1SpellBookEntry> GetSpellBookEntries()
{
	if (!IsBridgeSafeToRead() || MyPlayer == nullptr) return {};
	ScopedBridgeStateLock lock;

	std::vector<D1SpellBookEntry> result;
	Player &player = *MyPlayer;
	uint64_t spl = player._pMemSpells | player._pISpells | player._pAblSpells;

	for (size_t pageEntry = 0; pageEntry < 7; pageEntry++) {
		SpellID sn = devilution::GetSpellFromSpellPage(devilution::sbooktab, pageEntry);
		if (IsValidSpell(sn) && (spl & GetSpellBitmask(sn)) != 0) {
			D1SpellBookEntry entry;
			entry.spellId = static_cast<int>(sn);
			SpellType st = devilution::GetSBookTrans(sn, true);
			entry.spellType = static_cast<int>(st);
			entry.name = pgettext("spell", GetSpellData(sn).sNameText);
			entry.isEquipped = (sn == player._pRSpell && st == player._pRSplType);
			entry.level = player.GetSpellLevel(sn);
			entry.mana = PaysWithLife(player, sn) ? 0 : GetManaAmount(player, sn) >> 6;
			entry.life = LifePriceOf(player, sn);
			entry.canCast = (st != SpellType::Invalid);

			switch (devilution::GetSBookTrans(sn, false)) {
			case SpellType::Skill:
				entry.typeText = _("Skill");
				entry.detail = SpellCard(player, sn);
				break;
			case SpellType::Charges: {
				int charges = player.InvBody[INVLOC_HAND_LEFT]._iCharges;
				entry.typeText = fmt::format(fmt::runtime(ngettext("Staff ({:d} charge)", "Staff ({:d} charges)", charges)), charges);
			} break;
			default:
				entry.typeText = fmt::format(fmt::runtime(_("Level {:d}")), entry.level);
				if (entry.level == 0) {
					entry.detail = _("Unusable");
				} else {
					entry.detail = SpellEffectText(sn);
					entry.note = SpellCard(player, sn);
				}
				break;
			}
			result.push_back(entry);
		}
	}
	return result;
}

void SelectSpellBookEntry(int spellId, int spellType)
{
	ScopedBridgeStateLock lock;
	if (!gbRunGame || MyPlayer == nullptr) return;

	SpellID sn = static_cast<SpellID>(spellId);
	if (!IsValidSpell(sn)) return;

	Player &player = *MyPlayer;
	uint64_t spl = player._pMemSpells | player._pISpells | player._pAblSpells;
	if ((spl & GetSpellBitmask(sn)) == 0) return;

	SpellType st = static_cast<SpellType>(spellType);
	player._pRSpell = sn;
	player._pRSplType = st;
}

// -----------------------------------------------------------------------------
// Native Godot Menu Bridge Implementation
// -----------------------------------------------------------------------------
static std::mutex g_MenuMutex;
static std::condition_variable g_MenuCond;
static D1MenuMode g_CurrentMenuMode = D1MenuMode::None;
static _mainmenu_selections g_PendingMainMenuResult = static_cast<_mainmenu_selections>(0); // MAINMENU_NONE

static bool (*g_pfnHeroInfo)(bool (*fninfofunc)(_uiheroinfo *)) = nullptr;
static bool (*g_pfnHeroCreate)(_uiheroinfo *) = nullptr;
static bool (*g_pfnHeroRemove)(_uiheroinfo *) = nullptr;
static void (*g_pfnHeroStats)(unsigned int, _uidefaultstats *) = nullptr;

static bool g_HeroSelectDone = false;
static _selhero_selections g_HeroSelectResult = static_cast<_selhero_selections>(3); // SELHERO_PREVIOUS
static uint32_t g_SelectedSaveNumber = 0;
static _difficulty g_SelectedDifficulty = static_cast<_difficulty>(0); // DIFF_NORMAL

D1MenuMode GetBridgeMenuMode()
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	return g_CurrentMenuMode;
}

static std::vector<D1HeroEntry> *g_pTempHeroList = nullptr;

static bool AccumulateHeroInfoBridge(_uiheroinfo *info)
{
	if (g_pTempHeroList != nullptr && info != nullptr) {
		// The Warlock's switch hides the class for new heroes only.
		if (info->heroclass != HeroClass::Warlock && !IsClassAllowed(static_cast<int>(info->heroclass)))
			return true;
		D1HeroEntry entry {};
		entry.saveNumber = info->saveNumber;
		std::strncpy(entry.name, info->name, sizeof(entry.name) - 1);
		entry.name[sizeof(entry.name) - 1] = '\0';
		entry.level = info->level;
		entry.heroClass = static_cast<int>(info->heroclass);
		entry.heroRank = info->herorank;
		entry.strength = info->strength;
		entry.magic = info->magic;
		entry.dexterity = info->dexterity;
		entry.vitality = info->vitality;
		entry.hasSaved = info->hassaved;
		entry.savedDifficulty = info->savedDifficulty;
		entry.openDifficulty = info->openDifficulty;
		entry.autosaveOf = info->autosaveOf;
		g_pTempHeroList->push_back(entry);
	}
	return true;
}

// Plan item 57 (Rule #6): the engine's hero scan (pfile_ui_set_hero_infos) unpacks every save into Players[0] as
// scratch. That is only safe while the engine thread is parked in the character-select dialog; called from Godot
// during a game it overwrote the live hero (MyPlayer) without a lock: ResetPlayerGFX emptied its sprites and the
// engine's next DrawPlayer asserted, leaving the game "loading" behind the error dialog. Outside the dialog the
// list from the last scan is returned instead.
static std::vector<D1HeroEntry> g_LastBridgeHeroList;

static bool IsHeroScanSafeLocked()
{
	return g_CurrentMenuMode == D1MenuMode::CharacterSelect && g_pfnHeroInfo != nullptr;
}

// The scan also fills the engine's hero_names[], which pfile_ui_get_first_unused_save_num() reads to pick a free
// save slot. Caller holds g_MenuMutex and has checked IsHeroScanSafeLocked().
static std::vector<D1HeroEntry> ScanBridgeHeroesLocked()
{
	std::vector<D1HeroEntry> heroes;
	g_pTempHeroList = &heroes;
	g_pfnHeroInfo(AccumulateHeroInfoBridge);
	g_pTempHeroList = nullptr;
	g_LastBridgeHeroList = heroes;
	return heroes;
}

std::vector<D1HeroEntry> GetBridgeHeroList()
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	if (!IsHeroScanSafeLocked())
		return g_LastBridgeHeroList;
	return ScanBridgeHeroesLocked();
}


D1ClassDefaultStats GetBridgeClassStats(int heroClass)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	_uidefaultstats rawStats {};
	if (g_pfnHeroStats != nullptr) {
		g_pfnHeroStats(static_cast<unsigned int>(heroClass), &rawStats);
	} else {
		pfile_ui_set_class_stats(static_cast<unsigned int>(heroClass), &rawStats);
	}
	D1ClassDefaultStats stats;
	stats.strength = rawStats.strength;
	stats.magic = rawStats.magic;
	stats.dexterity = rawStats.dexterity;
	stats.vitality = rawStats.vitality;
	return stats;
}

std::string GetBridgeRandomName(int heroClass)
{
	static const char *const Names[enum_size<HeroClass>::value][10] = {
		{ "Aidan", "Qarak", "Born", "Cathan", "Halbu", "Lenalas", "Maximus", "Vane", "Myrdgar", "Rothat" },
		{ "Moreina", "Akara", "Kashya", "Flavie", "Divo", "Oriana", "Iantha", "Shikha", "Basanti", "Elexa" },
		{ "Jazreth", "Drognan", "Armin", "Fauztin", "Jere", "Kazzulk", "Ranslor", "Sarnakyle", "Valthek", "Horazon" },
		{ "Akyev", "Dvorak", "Kekegi", "Kharazim", "Mikulov", "Shenlong", "Vedenin", "Vhalit", "Vylnas", "Zhota" },
		{ "Moreina", "Akara", "Kashya", "Flavie", "Divo", "Oriana", "Iantha", "Shikha", "Basanti", "Elexa" },
		{ "Alaric", "Barloc", "Egtheow", "Guthlaf", "Heorogar", "Hrothgar", "Oslaf", "Qual-Kehk", "Ragnar", "Ulf" },
		{ "Mordan", "Varkas", "Ozrek", "Sethar", "Kaldrun", "Morvek", "Ashgar", "Dravik", "Halvek", "Belzar" }
	};
	int c = std::clamp(heroClass, 0, static_cast<int>(HeroClass::LAST));
	int idx = rand() % 10;
	return Names[c][idx];
}

bool BridgeCreateHero(const char *name, int heroClass)
{
	if (!IsClassAllowed(heroClass))
		return false;
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	if (!IsHeroScanSafeLocked())   // plan item 57: the save helpers use Players[0]; never during a game
		return false;
	// Scan the saves first: without it hero_names[] is empty until Godot asks for the hero list, and the first
	// "unused" slot is 0, so a create before any list call overwrote the hero in slot 0 (found 2026-12-21).
	ScanBridgeHeroesLocked();
	_uiheroinfo info {};
	info.saveNumber = pfile_ui_get_first_unused_save_num();
	std::strncpy(info.name, name, sizeof(info.name) - 1);
	info.name[sizeof(info.name) - 1] = '\0';
	info.heroclass = static_cast<HeroClass>(heroClass);
	info.level = 1;
	info.herorank = 0;
	info.hassaved = false;
	info.spawned = false;

	_uidefaultstats rawStats {};
	if (g_pfnHeroStats != nullptr) {
		g_pfnHeroStats(static_cast<unsigned int>(heroClass), &rawStats);
	} else {
		pfile_ui_set_class_stats(static_cast<unsigned int>(heroClass), &rawStats);
	}
	info.strength = rawStats.strength;
	info.magic = rawStats.magic;
	info.dexterity = rawStats.dexterity;
	info.vitality = rawStats.vitality;

	if (g_pfnHeroCreate != nullptr) {
		return g_pfnHeroCreate(&info);
	}
	return pfile_ui_save_create(&info);
}

bool BridgeDeleteHero(uint32_t saveNumber)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	if (g_CurrentMenuMode != D1MenuMode::CharacterSelect)   // plan item 57: menu only, like the engine's own dialog
		return false;
	_uiheroinfo info {};
	info.saveNumber = saveNumber;
	if (g_pfnHeroRemove != nullptr) {
		return g_pfnHeroRemove(&info);
	}
	return pfile_delete_save(&info);
}

bool BridgeTakeBackLeaveCopy(uint32_t saveNumber)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	return g_CurrentMenuMode == D1MenuMode::CharacterSelect && TakeBackLeaveCopy(saveNumber);
}

std::string BridgeReadHeroFile(uint32_t saveNumber)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	return g_CurrentMenuMode == D1MenuMode::CharacterSelect ? ReadHeroFile(saveNumber) : std::string();
}

HeroFile BridgeLookAtHeroFile(const std::string &bytes)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	return g_CurrentMenuMode == D1MenuMode::CharacterSelect ? LookAtHeroFile(bytes) : HeroFile();
}

int BridgeTakeHeroFile(int over)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	return g_CurrentMenuMode == D1MenuMode::CharacterSelect ? TakeHeroFile(over) : -1;
}

// Godot's menu is up before the engine waits in its own (start-up, coming back from a game), so a choice made early is
// kept until GodotBridgeMainMenuDialog() takes it. One made while the engine is past its menu, in hero select, is a
// second tap: kept, it would undo the next BACK.
static void ChooseInMainMenu(_mainmenu_selections choice)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	if (g_CurrentMenuMode == D1MenuMode::CharacterSelect)
		return;
	g_PendingMainMenuResult = choice;
	g_MenuCond.notify_all();
}

void BridgeSelectSinglePlayer()
{
	ChooseInMainMenu(MAINMENU_SINGLE_PLAYER);
}

void BridgeSelectMultiplayer()
{
	ChooseInMainMenu(MAINMENU_MULTIPLAYER);
}

void BridgeShowCredits()
{
	ChooseInMainMenu(MAINMENU_SHOW_CREDITS);
}

void BridgeLaunchHero(uint32_t saveNumber, int difficulty, bool loadExisting)
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	g_SelectedSaveNumber = saveNumber;
	g_SelectedDifficulty = static_cast<_difficulty>(difficulty);
	g_HeroSelectResult = loadExisting ? SELHERO_CONTINUE : SELHERO_NEW_DUNGEON;
	g_HeroSelectDone = true;
	g_MenuCond.notify_all();
}

void BridgeCancelHeroSelect()
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	g_HeroSelectResult = SELHERO_PREVIOUS;
	g_HeroSelectDone = true;
	g_MenuCond.notify_all();
}

void BridgeExitGame()
{
	std::lock_guard<std::mutex> lock(g_MenuMutex);
	g_PendingMainMenuResult = MAINMENU_EXIT_DIABLO;
	g_MenuCond.notify_all();
}

/** Waits for a choice; the lock is free while settings change. */
static void WaitInMenu(std::unique_lock<std::mutex> &lock)
{
	g_MenuCond.wait_for(lock, std::chrono::milliseconds(50));
	lock.unlock();
	RunSettingJobsInMenu();
	lock.lock();
}

bool GodotBridgeMainMenuDialog(_mainmenu_selections *pdwResult)
{
	{
		std::lock_guard<std::mutex> frameLock(g_D1FrameMutex);
		g_D1EngineData.isGameRunning = false;
	}
	std::unique_lock<std::mutex> lock(g_MenuMutex);
	g_CurrentMenuMode = D1MenuMode::MainMenu;

	while (g_PendingMainMenuResult == MAINMENU_NONE && !g_D1EngineQuitRequested.load()) {
		WaitInMenu(lock);
	}

	if (g_D1EngineQuitRequested.load()) {
		*pdwResult = MAINMENU_EXIT_DIABLO;
		g_CurrentMenuMode = D1MenuMode::None;
		return true;
	}

	*pdwResult = g_PendingMainMenuResult;
	g_PendingMainMenuResult = MAINMENU_NONE;
	g_CurrentMenuMode = D1MenuMode::None;
	return true;
}

void GodotBridgeSelHeroDialog(
    bool (*fninfo)(bool (*fninfofunc)(_uiheroinfo *)),
    bool (*fncreate)(_uiheroinfo *),
    bool (*fnremove)(_uiheroinfo *),
    void (*fnstats)(unsigned int, _uidefaultstats *),
    _selhero_selections *dlgresult,
    uint32_t *saveNumber,
    _difficulty *difficulty)
{
	{
		std::lock_guard<std::mutex> frameLock(g_D1FrameMutex);
		g_D1EngineData.isGameRunning = false;
	}
	std::unique_lock<std::mutex> lock(g_MenuMutex);
	g_pfnHeroInfo = fninfo;
	g_pfnHeroCreate = fncreate;
	g_pfnHeroRemove = fnremove;
	g_pfnHeroStats = fnstats;
	g_HeroSelectDone = false;
	g_PendingMainMenuResult = MAINMENU_NONE; // a double tap on the button that led here
	g_CurrentMenuMode = D1MenuMode::CharacterSelect;

	while (!g_HeroSelectDone && !g_D1EngineQuitRequested.load()) {
		WaitInMenu(lock);
	}

	if (g_D1EngineQuitRequested.load()) {
		*dlgresult = SELHERO_PREVIOUS;
		g_CurrentMenuMode = D1MenuMode::None;
		return;
	}

	*dlgresult = g_HeroSelectResult;
	*saveNumber = g_SelectedSaveNumber;
	*difficulty = g_SelectedDifficulty;
	g_CurrentMenuMode = D1MenuMode::None;
}

static bool IsValidOptionEntry(OptionEntryBase *pOptionEntry)
{
	auto flags = pOptionEntry->GetFlags();
	if (HasAnyOf(flags, OptionEntryFlags::NeedDiabloMpq) && !HaveDiabdat())
		return false;
	if (HasAnyOf(flags, OptionEntryFlags::NeedHellfireMpq) && !HaveHellfire())
		return false;
	return HasNoneOf(flags, OptionEntryFlags::Invisible | (gbIsHellfire ? OptionEntryFlags::OnlyDiablo : OptionEntryFlags::OnlyHellfire));
}

int GetBridgeSpeed()
{
	return sgGameInitInfo.nTickRate != 0 ? sgGameInitInfo.nTickRate : *sgOptions.Gameplay.tickRate;
}

int GetBridgeKeyAction(const char *actionKey)
{
	return sgOptions.Keymapper.IndexOf(actionKey);
}

std::vector<D1SettingCategory> GetBridgeSettingsCategories()
{
	std::vector<D1SettingCategory> result;
	auto categories = sgOptions.GetCategories();
	for (size_t i = 0; i < categories.size(); ++i) {
		auto *cat = categories[i];
		D1SettingCategory sc;
		sc.id = static_cast<int>(i);
		sc.key = std::string(cat->GetKey());
		sc.name = std::string(cat->GetName());
		sc.description = std::string(cat->GetDescription());
		result.push_back(sc);
	}
	return result;
}

std::vector<D1SettingEntry> GetBridgeSettingsEntries(int categoryId)
{
	std::vector<D1SettingEntry> result;
	auto categories = sgOptions.GetCategories();
	if (categoryId < 0 || categoryId >= static_cast<int>(categories.size()))
		return result;

	auto entries = categories[categoryId]->GetEntries();
	for (size_t i = 0; i < entries.size(); ++i) {
		auto *entry = entries[i];
		if (!entry || !IsValidOptionEntry(entry))
			continue;

		D1SettingEntry se;
		se.id = static_cast<int>(i);
		se.categoryId = categoryId;
		se.key = std::string(entry->GetKey());
		se.name = std::string(entry->GetName());
		se.description = std::string(entry->GetDescription());
		se.valueStr = std::string(entry->GetValueDescription());

		auto type = entry->GetType();
		se.type = static_cast<int>(type);
		se.fixedInGame = HasAnyOf(entry->GetFlags(), OptionEntryFlags::CantChangeInGame);
		se.boolValue = false;
		se.listIndex = 0;

		if (type == OptionEntryType::Boolean) {
			auto *bEntry = static_cast<OptionEntryBoolean *>(entry);
			se.boolValue = **bEntry;
		} else if (type == OptionEntryType::List) {
			auto *lEntry = static_cast<OptionEntryListBase *>(entry);
			se.listIndex = static_cast<int>(lEntry->GetActiveListIndex());
			size_t listSize = lEntry->GetListSize();
			for (size_t l = 0; l < listSize; ++l) {
				se.listOptions.push_back(std::string(lEntry->GetListDescription(l)));
			}
		}
		result.push_back(se);
	}
	return result;
}

void SetBridgeSettingBool(int categoryId, int entryId, bool value)
{
	auto categories = sgOptions.GetCategories();
	if (categoryId < 0 || categoryId >= static_cast<int>(categories.size()))
		return;
	auto entries = categories[categoryId]->GetEntries();
	if (entryId < 0 || entryId >= static_cast<int>(entries.size()))
		return;
	auto *entry = entries[entryId];
	if (entry && entry->GetType() == OptionEntryType::Boolean) {
		static_cast<OptionEntryBoolean *>(entry)->SetValue(value);
	}
}

void SetBridgeSettingList(int categoryId, int entryId, int listIndex)
{
	auto categories = sgOptions.GetCategories();
	if (categoryId < 0 || categoryId >= static_cast<int>(categories.size()))
		return;
	auto entries = categories[categoryId]->GetEntries();
	if (entryId < 0 || entryId >= static_cast<int>(entries.size()))
		return;
	auto *entry = entries[entryId];
	if (entry && entry->GetType() == OptionEntryType::List) {
		auto *lEntry = static_cast<OptionEntryListBase *>(entry);
		if (listIndex >= 0 && listIndex < static_cast<int>(lEntry->GetListSize())) {
			lEntry->SetActiveListIndex(static_cast<size_t>(listIndex));
		}
	}
}

void SaveBridgeSettings()
{
	SaveOptions();
}

bool GetVsyncEnabled()
{
	return static_cast<bool>(*sgOptions.Graphics.vSync);
}

int GetFpsLimit()
{
	return static_cast<int>(*sgOptions.Graphics.fpsLimit);
}

bool GetShowFpsEnabled()
{
	return static_cast<bool>(*sgOptions.Graphics.showFPS);
}

bool GetResurrectedTorchlight()
{
	return static_cast<bool>(*sgOptions.Resurrected.softTorchlight);
}

int GetResurrectedFogLevel()
{
	return static_cast<int>(*sgOptions.Resurrected.atmosphericFog);
}

int GetResurrectedColorProfile()
{
	return static_cast<int>(*sgOptions.Resurrected.colorProfile);
}

int GetResurrectedHdrLevel()
{
	return static_cast<int>(*sgOptions.Resurrected.hdrLevel);
}

int GetResurrectedUpscalerMode()
{
	return static_cast<int>(*sgOptions.Resurrected.upscalerMode);
}

int GetResurrectedReliefMode()
{
	return static_cast<int>(*sgOptions.Resurrected.reliefMode);
}

bool GetResurrectedWetFloor()
{
	return static_cast<bool>(*sgOptions.Resurrected.wetFloor);
}

bool GetResurrectedEffects()
{
	return static_cast<bool>(*sgOptions.Resurrected.resurrectedEffects);
}

bool IsHellfireMode()
{
	return gbIsHellfire;
}

bool IsClassAllowed(int heroClass)
{
	// Shareware, the demo alone or "Restrict to Shareware", in Diablo and in Hellfire: the Warrior, and the Warlock in his
	// pictures (owner, 2026-12-29). The engine's own menu left the Monk and the Barbarian in.
	if (gbIsSpawn && heroClass != 0 && heroClass != 6)
		return false;
	switch (heroClass) {
	case 0: // Warrior
	case 1: // Rogue
	case 2: // Sorcerer
		return true;
	case 3: // Monk
		return gbIsHellfire;
	case 4: // Bard
		return gbIsHellfire && (gbBard || *sgOptions.Gameplay.testBard);
	case 5: // Barbarian
		return gbIsHellfire && (gbBarbarian || *sgOptions.Gameplay.testBarbarian);
	case 6: // Warlock (plan item 105)
		return *sgOptions.Gameplay.warlockClass && !gbIsMultiplayer;
	default:
		return false;
	}
}

std::string GetBridgeLanguageCode()
{
	return std::string(*sgOptions.Language.code);
}

} // namespace devilution

