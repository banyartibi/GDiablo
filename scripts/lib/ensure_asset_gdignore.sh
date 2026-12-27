#!/bin/bash
# Nothing in the game reads assets/hd_sprites*, assets/dungeon_pbr* any more (the view draws the engine's own
# pictures since 2026-12-22). Old copies may still be on a disk, though: they are gitignored (Rule #12) and hold
# ~590,000 PNGs, and without a .gdignore Godot would scan them on every import (20+ minutes).
# This script (re)creates the marker, idempotently. assets/models and assets/kaykit_dungeon belonged to the
# 3D sandbox (removed 2026-12-22): nothing reads them either.
# Usage: source or run with the repo root as $1 (default: this script's repo).
ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
for d in "$ROOT"/assets/hd_sprites*/ "$ROOT"/assets/dungeon_pbr*/ "$ROOT"/assets/models/ "$ROOT"/assets/kaykit_dungeon/; do
	[ -d "$d" ] && [ ! -e "$d.gdignore" ] && touch "$d.gdignore"
done
true
