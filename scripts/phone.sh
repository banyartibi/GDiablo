#!/usr/bin/env bash
set -uo pipefail

# The phone test over the cable (plan item 88, stage 1). The phone needs USB debugging, and "Install via USB" on a Xiaomi.
#
#   ./scripts/phone.sh check                       # which phone, Android, screen, free room
#   ./scripts/phone.sh install [mobile|forward_plus]
#   ./scripts/phone.sh push                        # the five game files and the test heroes (slots 50-73 only)
#   ./scripts/phone.sh start                       # play: starts the app, no measuring
#   ./scripts/phone.sh probe [Town,L2,...]         # measures place by place, then fetches the results
#   ./scripts/phone.sh heat [minutes]              # walks on L21, with the phone's temperature each minute
#   ./scripts/phone.sh chooser                     # tries Android's file chooser
#   ./scripts/phone.sh pull | log | stop
#
# Results: scratch/android/results/<date>/. The game files go into the app's own folder on the phone and nowhere else.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ADB="${ADB:-$HOME/Android/Sdk/platform-tools/adb}"
APP=org.d1de.game
# the one entry of a Godot 4.8 app that may be started from outside
ACTIVITY="$APP/com.godot.game.GodotAppLauncher"
DIR="/sdcard/Android/data/$APP/files/Documents"
GAME="${GAME_DIR:-$HOME/.local/share/diasurgical/devilution}"
OUT="$REPO/scratch/android/results/$(date +%F)"
FILES=(DIABDAT.MPQ hellfire.mpq hfmonk.mpq hfmusic.mpq hfvoice.mpq)
declare -A SLOT=([Town]=50 [L2]=51 [L10]=59 [L13]=62 [L21]=70)

die() { echo "[phone] $*" >&2; exit 1; }

one_phone() {
  [ -x "$ADB" ] || die "adb not found: $ADB"
  local list
  list="$("$ADB" devices 2>/dev/null | awk 'NR>1 && NF==2')"
  case "$(printf '%s' "$list" | grep -c .)" in
    0) die "no phone on the cable: plug it in, set USB to file transfer and switch on USB debugging" ;;
    1) ;;
    *) die "more than one phone is connected: leave only one" ;;
  esac
  case "$list" in
    *unauthorized*) die "the phone asks for permission: unlock it and allow USB debugging for this computer" ;;
    *device) ;;
    *) die "the phone is not ready: $list" ;;
  esac
}

sh_() { "$ADB" shell "$@" < /dev/null | tr -d '\r'; }
installed() { sh_ pm path "$APP" | grep -q package: || die "the app is not on the phone yet: ./scripts/phone.sh install"; }
stop_app() { sh_ am force-stop "$APP" > /dev/null; }
# the pause: a start right after a stop can find the old window still there ("Couldn't create Android Surface")
start_app() { stop_app; sleep 2; "$ADB" logcat -c; sh_ am start -n "$ACTIVITY" | grep -i error && die "the app did not start"; return 0; }

# $1 file on the PC, $2 file on the phone; skipped when the same size is there already
send() {
  local want have
  want="$(stat -Lc %s "$1")"
  have="$(sh_ stat -c %s "$2" 2>/dev/null)"
  [ "$want" = "$have" ] && { echo "[phone] already there: $(basename "$2")"; return 0; }
  "$ADB" push "$1" "$2" > /dev/null 2>&1 || die "could not copy $(basename "$1")"
  have="$(sh_ stat -c %s "$2" 2>/dev/null)"
  [ "$want" = "$have" ] || die "$(basename "$1") arrived with $have bytes instead of $want"
  echo "[phone] copied: $(basename "$2") ($((want / 1000000)) MB)"
}

# $1 seconds, $2 text that ends the wait; the app's own lines are shown
wait_for() {
  local end=$((SECONDS + $1)) seen
  while [ $SECONDS -lt $end ]; do
    seen="$("$ADB" logcat -d -s godot:V 2>/dev/null | grep -E "\[PHONE\] (done|FAIL)" | head -1)"
    [ -n "$seen" ] && { echo "$seen" | sed 's/.*\[PHONE\]/[PHONE]/'; case "$seen" in *FAIL*) return 1 ;; esac; return 0; }
    [ -n "$(sh_ pidof "$APP")" ] || { sleep 2; [ -n "$(sh_ pidof "$APP")" ] || { crash; return 1; }; }
    sleep 3
  done
  echo "[phone] nothing finished within $1 s" >&2
  return 1
}

crash() {
  mkdir -p "$OUT"
  local log="$OUT/crash-$(date +%H%M%S).log"
  "$ADB" logcat -d -b main,crash > "$log" 2>/dev/null
  echo "[phone] the app is gone; log: $log" >&2
  local full="$REPO/godot_d1_extension/build_android/full" stack
  stack="$(ls -d "${ANDROID_NDK:-$HOME/Android/Sdk/ndk/29.0.14206865}/ndk-stack" 2>/dev/null)"
  [ -n "$stack" ] && [ -d "$full" ] && "$stack" -sym "$full" -dump "$log" 2>/dev/null | head -40 >&2
}

write_test_file() { # the [probe] lines come from the caller
  local f; f="$(mktemp "$REPO/scratch/android/cfg.XXXXXX")"
  printf '[env]\nD1DE_SKIP_INTRO="1"\n%s\n' "$1" > "$f"
  "$ADB" push "$f" "$DIR/phone_test.cfg" > /dev/null 2>&1 || die "could not write phone_test.cfg"
  rm -f "$f"
}

cmd="${1:-}"; shift || true
case "$cmd" in
  check)
    one_phone
    echo "phone:   $(sh_ getprop ro.product.manufacturer) $(sh_ getprop ro.product.model), Android $(sh_ getprop ro.build.version.release) (API $(sh_ getprop ro.build.version.sdk))"
    echo "chip:    $(sh_ getprop ro.soc.model), $(sh_ getprop ro.product.cpu.abi), page size $(sh_ getconf PAGE_SIZE)"
    echo "screen:  $(sh_ wm size | tail -1), $(sh_ wm density | tail -1)"
    echo "battery: $(sh_ dumpsys battery | awk '$1=="level:"{l=$2} $1=="temperature:"{t=$2/10} END{print l"%, "t" C"}')"
    echo "room:    $(sh_ df -h /data | awk 'NR==2{print $4}') free"
    echo "app:     $(sh_ pm path "$APP" | grep -q package: && echo installed || echo "not installed")"
    ;;
  install)
    one_phone
    version="$(python3 "$REPO/tools/version.py")"
    apk="$REPO/build/$version/DiabloDefinitiveEdition-$version-android$([ "${1:-mobile}" = mobile ] || echo "-$1").apk"
    [ -f "$apk" ] || die "no package: ./scripts/build_android.sh ${1:-mobile}"
    "$ADB" install -r "$apk"
    ;;
  push)
    one_phone; installed
    sh_ mkdir -p "$DIR/saves" > /dev/null
    for f in "${FILES[@]}"; do [ -f "$GAME/$f" ] || die "missing on the PC: $GAME/$f"; send "$GAME/$f" "$DIR/$f"; done
    for n in $(seq 50 73); do [ -f "$GAME/single_$n.hsv" ] && send "$GAME/single_$n.hsv" "$DIR/saves/single_$n.hsv"; done
    ;;
  start)
    one_phone; installed
    sh_ rm -f "$DIR/phone_test.cfg"
    start_app
    ;;
  probe)
    one_phone; installed
    IFS=, read -ra places <<< "${1:-Town,L2,L10,L13,L21}"
    failed=0
    for p in "${places[@]}"; do
      [ -n "${SLOT[$p]:-}" ] || die "unknown place: $p"
      new=""; [ "$p" = Town ] && new=$'\nnew_game=true'
      write_test_file "[probe]"$'\n'"place=\"$p\""$'\n'"slot=${SLOT[$p]}$new"$'\n'"scales=[1.0, 0.8, 0.65, 0.5]"$'\n'"seconds=8"
      start_app; wait_for 240 || failed=1
    done
    stop_app; sh_ rm -f "$DIR/phone_test.cfg"
    "$0" pull; exit $failed
    ;;
  heat)
    one_phone; installed
    min="${1:-15}"; mkdir -p "$OUT"
    write_test_file "[probe]"$'\n'"place=\"L21-heat\""$'\n'"slot=${SLOT[L21]}"$'\n'"scales=[${HEAT_SCALE:-1.0}]"$'\n'"heat=$min"
    start_app
    ( for m in $(seq 0 "$min"); do
        echo "$m,$(sh_ dumpsys battery | awk '$1=="temperature:"{print $2/10}'),$(sh_ dumpsys thermalservice | awk -F: '/Thermal Status/{gsub(/ /,"",$2); print $2; exit}')"
        sleep 60
      done > "$OUT/heat_temperature.csv" ) &
    watcher=$!
    wait_for $((min * 60 + 240)); rc=$?
    kill "$watcher" 2>/dev/null
    stop_app; sh_ rm -f "$DIR/phone_test.cfg"
    "$0" pull; exit $rc
    ;;
  chooser)
    one_phone; installed
    write_test_file $'[probe]\nchooser=true'
    start_app; echo "[phone] pick DIABDAT.MPQ on the phone now"; wait_for 300; rc=$?
    stop_app; sh_ rm -f "$DIR/phone_test.cfg"; exit $rc
    ;;
  pull) one_phone; mkdir -p "$OUT"; "$ADB" pull "$DIR/results/." "$OUT/" > /dev/null 2>&1 || die "could not fetch the results"; ls "$OUT" ;;
  log) one_phone; "$ADB" logcat -d -s godot:V DEBUG:V AndroidRuntime:E libc:F ;;
  stop) one_phone; stop_app ;;
  *) grep '^#  ' "${BASH_SOURCE[0]}" | sed 's/^# *//'; exit 2 ;;
esac
