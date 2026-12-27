#!/usr/bin/env bash
# Run one command (a Godot capture, soak or probe) on a PRIVATE headless Wayland compositor, never on the owner's
# desktop. Godot 4.8's Vulkan cannot present on Xvfb (no DRI3), and with the X11 driver failing it fell back to the
# desktop's wayland-0 (STATUS_UPDATE 2026-12-13, plan item 45). So:
#
#   scripts/lib/offscreen_run.sh <W>x<H> "$GODOT_BIN" --display-driver wayland ...
#
# - starts `weston --backend=headless` (GL renderer, so the GPU is used) on its own socket d1de-headless-<pid>
#   in XDG_RUNTIME_DIR, with an output of W x H;
# - runs the command with WAYLAND_DISPLAY set to that socket, DISPLAY unset (no X fallback either) and
#   D1DE_OFFSCREEN=1 (the game skips window calls a headless compositor cannot serve) and D1DE_SKIP_INTRO=1 (no
#   start-up videos; set it to 0 to see them);
# - kills only the weston it started, on any exit (also when `timeout` kills this script);
# - exits 3 when weston is missing or does not come up: the caller must not render anywhere else.
#
# The caller still greps its log for "Display driver ... failed" / present_queue_family and aborts (exit 3).

set -uo pipefail

SIZE="${1:?usage: offscreen_run.sh WxH command...}"
shift
W="${SIZE%x*}"
H="${SIZE#*x}"

if ! command -v weston >/dev/null 2>&1; then
  echo "[offscreen_run] ABORTED: weston is not installed (sudo apt install weston); refusing to render on the desktop" >&2
  exit 3
fi
RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
SOCK="d1de-headless-$$"
WLOG="${TMPDIR:-/tmp}/d1de-weston-$$.log"

weston --backend=headless --renderer=gl --socket="$SOCK" --width="$W" --height="$H" --idle-time=0 \
  > "$WLOG" 2>&1 &
WPID=$!
cleanup() {
  trap - EXIT INT TERM HUP
  if [ -n "${CPID:-}" ] && kill -0 "$CPID" 2>/dev/null; then
    kill -TERM "$CPID" 2>/dev/null
    for _ in $(seq 1 20); do kill -0 "$CPID" 2>/dev/null || break; sleep 0.25; done
    kill -KILL "$CPID" 2>/dev/null
  fi
  kill -TERM "$WPID" 2>/dev/null
  for _ in $(seq 1 20); do kill -0 "$WPID" 2>/dev/null || break; sleep 0.1; done
  kill -KILL "$WPID" 2>/dev/null
  wait "$WPID" 2>/dev/null
}
trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
trap 'exit 129' HUP

for _ in $(seq 1 50); do
  [ -S "$RUNTIME/$SOCK" ] && break
  kill -0 "$WPID" 2>/dev/null || break
  sleep 0.1
done
if [ ! -S "$RUNTIME/$SOCK" ]; then
  echo "[offscreen_run] ABORTED: the private weston did not start (log: $WLOG); refusing to render on the desktop" >&2
  cat "$WLOG" >&2
  exit 3
fi

env -u DISPLAY WAYLAND_DISPLAY="$SOCK" D1DE_OFFSCREEN=1 D1DE_SKIP_INTRO="${D1DE_SKIP_INTRO:-1}" "$@" &
CPID=$!
wait "$CPID"
RC=$?
CPID=""
exit "$RC"
