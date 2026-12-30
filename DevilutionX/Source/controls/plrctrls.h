#pragma once
// Controller actions implementation

#include <cstddef>
#include <cstdint>


#include "controls/controller.h"
#include "controls/game_controls.h"
#include "host/events.hpp"
#include "player.h"

namespace devilution {

typedef enum belt_item_type : uint8_t {
	BLT_HEALING,
	BLT_MANA,
} belt_item_type;

enum class ControlTypes : uint8_t {
	None,
	KeyboardAndMouse,
	Gamepad,
	VirtualGamepad,
};

extern ControlTypes ControlMode;

/**
 * @brief Controlling device type.
 *
 * While simulating a mouse, `ControlMode` is set to `KeyboardAndMouse`,
 * even though a gamepad is used to control it.
 *
 * This value is always set to the actual active device type.
 */
extern ControlTypes ControlDevice;

extern GameActionType ControllerActionHeld;

extern GamepadLayout GamepadType;

extern bool StandToggle;

// Runs every frame.
// Handles menu movement.
void plrctrls_every_frame();

// Run after every game logic iteration.
// Handles player movement.
void plrctrls_after_game_logic();

// Runs at the end of CheckCursMove()
// Handles item, object, and monster auto-aim.
void plrctrls_after_check_curs_move();

// Moves the map if active, the cursor otherwise.
void HandleRightStickMotion();

// Whether we're in a dialog menu that the game handles natively with keyboard controls.
bool InGameMenu();

void SetPointAndClick(bool value);

bool IsPointAndClick();
bool IsMovementHandlerActive();

void DetectInputMethod(const host::Event &event, const ControllerButtonEvent &gamepadEvent);
void ProcessGameAction(const GameAction &action);

void UseBeltItem(int type);

// Talk to towners, click on inv items, attack, etc.
void PerformPrimaryAction();

// Open chests, doors, pickup items.
void PerformSecondaryAction();
void UpdateSpellTarget(SpellID spell);
bool TryDropItem();
void InvalidateInventorySlot();
void FocusOnInventory();
void PerformSpellAction();
void QuickCast(size_t slot);

// Touch controls (plan item 88): one main button, a skill at the nearest enemy or at a cell. They are the pad's own
// targets and actions, chosen for a thumb. Engine thread only, but for GetTouchTarget (a read under the bridge lock).
enum class TouchTargetKind : uint8_t {
	None,
	Attack,
	Talk,
	Open,
	PickUp,
	Stairs,
};
struct TouchTarget {
	TouchTargetKind kind = TouchTargetKind::None;
	Point cell { -1, -1 };
};
void SetTouchControls(bool on);
/** What the main button would do now. */
TouchTarget GetTouchTarget();
void TouchMain(bool pressed);
/** At the monster on `cell` or at the cell itself; without a cell at the nearest enemy, else straight ahead. */
void TouchCast(SpellID spell, SpellType type, const Point *cell);
/** The same while the mouse stays in charge: its pointer is on the bar, not on an enemy. */
void CastWithoutPointer(SpellID spell, SpellType type, const Point *cell);
/** True while the game is played with the fingers: no pointer rests on anything. */
bool IsTouchControlled();
/** Answers a scroll or skill that waits for a target (CURSOR_TELEPORT, CURSOR_TELEKINESIS) with a cell. */
void TouchCursor(Point cell);

extern int speedspellcount;

} // namespace devilution
