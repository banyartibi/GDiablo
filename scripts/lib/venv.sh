# Shared helper: every project script runs Python through the repo-local venv.
# Source it, then call `require_venv` before the first Python call; afterwards use "$PY".
#
#   . "$REPO/scripts/lib/venv.sh"
#   require_venv            # exits 2 with setup instructions if the venv is missing or incomplete
#   "$PY" tools/png_pixel_manifest.py ...
#
# Override the interpreter with D1DE_PYTHON=/path/to/python (e.g. a CI runner's python3).

_VENV_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_VENV_REPO="$(cd "$_VENV_LIB_DIR/../.." && pwd)"
PY="${D1DE_PYTHON:-$_VENV_REPO/.venv/bin/python}"

require_venv() {
  if [ ! -x "$PY" ]; then
    echo "ERROR: no Python venv at $PY" >&2
    echo "Create it once from the repo root:" >&2
    echo "  python3 -m venv .venv && .venv/bin/pip install -r requirements.txt" >&2
    exit 2
  fi
  if ! "$PY" -c 'import numpy, PIL' >/dev/null 2>&1; then
    echo "ERROR: $PY is missing numpy or Pillow" >&2
    echo "Install them with:  $PY -m pip install -r $_VENV_REPO/requirements.txt" >&2
    exit 2
  fi
}
