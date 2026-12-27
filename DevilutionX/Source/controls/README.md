# Controls handling

The core supports mouse & keyboard and gamepad input. All of it comes from Godot:
`DiabloBridge` puts messages on the bridge's input queue, `engine/render_bridge.cpp`
turns them into `host::Event`s, and `host/event_queue.hpp` holds them until the
engine polls them.

This directory currently mostly handles gamepad input.

`devices/game_controller.cpp` keeps one `GameController` per pad, fed by the
"pad added", "pad removed", button and axis messages. Button and axis numbers are
those of `host::PadButton` and `host::PadAxis` (`host/events.hpp`).
