#!/usr/bin/env bash
set -euo pipefail

# The phone package (plan item 88): build/<version>/DiabloDefinitiveEdition-<version>-android.apk, signed and checked.
# With forward_plus the name ends in -android-forward_plus.apk. The version is the one in the file VERSION.
#
#   ./scripts/build_android.sh [mobile|forward_plus]  # Godot's renderer, default mobile
#
# The engine for arm64 is brought up to date first (build_gdextension.sh --android, which needs a PC build and the NDK):
# while that was a step of its own, packages went out with an old one (24 and 25 December 2026).
#
# It is signed with this machine's Android debug key (~/.android/debug.keystore, the same one the Android tools use), so a
# new build installs over an old one. It never contains game data: tools/check_apk.py refuses anything that is not
# this project's own (Rule #12).

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RENDERER="${1:-mobile}"
case "$RENDERER" in mobile|forward_plus) ;; *) echo "usage: build_android.sh [mobile|forward_plus]" >&2; exit 2 ;; esac
PROJ="$REPO/godot_d1_3d"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
BT="$SDK/build-tools/36.1.0"
KEY="$HOME/.android/debug.keystore"
LIB="$PROJ/bin/libdiablo.android.template_release.arm64.so"
OUT="$REPO/scratch/android"
VERSION="$(python3 "$REPO/tools/version.py" for-build)" || exit 1
CODE="$(python3 "$REPO/tools/version.py" code)"
PACKAGES="$REPO/build/$VERSION"
APK="$PACKAGES/DiabloDefinitiveEdition-$VERSION-android$([ "$RENDERER" = mobile ] || echo "-$RENDERER").apk"

for need in "$GODOT_BIN" "$BT/zipalign" "$BT/apksigner" "$BT/aapt2" "$KEY"; do
  [ -e "$need" ] || { echo "[build_android] missing: $need" >&2; exit 2; }
done

mkdir -p "$OUT" "$PACKAGES"
"$REPO/build_gdextension.sh" --android > "$OUT/engine.log" 2>&1 && [ -f "$LIB" ] || {
  echo "[build_android] the engine for phones could not be built; the end of $OUT/engine.log:" >&2
  tail -15 "$OUT/engine.log" >&2
  exit 1
}
rm -f "$APK" "$OUT/raw.apk" "$OUT/aligned.apk"
python3 "$REPO/tools/pack_core_assets.py" "$PROJ/core_assets.zip"
# Which package it is, for the note after a crash (last_run.gd)
echo "$VERSION, $(git -C "$REPO" rev-parse --short HEAD), $(date +%Y-%m-%d)" > "$PROJ/build_id.txt"

# The renderer is a word on the app's command line; the version comes from VERSION. The preset in git stays as it is: this
# one is put back at the end.
PRESET="$PROJ/export_presets.cfg"
SAVED="$(mktemp "$OUT/preset.XXXXXX")"
cp "$PRESET" "$SAVED"
trap 'cp "$SAVED" "$PRESET"; rm -f "$SAVED"' EXIT
sed -i "s|^command_line/extra_args=.*|command_line/extra_args=\"--rendering-method $RENDERER\"|; s|^version/code=.*|version/code=$CODE|; s|^version/name=.*|version/name=\"$VERSION\"|" "$PRESET"

# Godot may call a good export failed (it looks for a phone at the end), so only the checks below count.
"$GODOT_BIN" --headless --path "$PROJ" --export-release "Android" "$OUT/raw.apk" > "$OUT/export-$RENDERER.log" 2>&1 || true
if [ ! -s "$OUT/raw.apk" ]; then
  echo "[build_android] Godot made no package; the end of $OUT/export-$RENDERER.log:" >&2
  grep -E "ERROR|error" "$OUT/export-$RENDERER.log" | tail -15 >&2
  exit 1
fi
"$BT/zipalign" -f -P 16 4 "$OUT/raw.apk" "$OUT/aligned.apk"
"$BT/apksigner" sign --ks "$KEY" --ks-pass pass:android --key-pass pass:android --ks-key-alias androiddebugkey \
  --out "$APK" "$OUT/aligned.apk"
rm -f "$OUT/raw.apk" "$OUT/aligned.apk" "$APK.idsig"
"$BT/apksigner" verify "$APK"
python3 "$REPO/tools/check_apk.py" "$APK" --aapt2 "$BT/aapt2" || { mv "$APK" "$APK.refused"; exit 1; }
echo "[build_android] $APK"
