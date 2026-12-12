#!/bin/sh
# slate-cpu-render.sh — force Slate Digital plugins that expose the setting to
# use CPU/software rendering instead of Direct2D under Wine.
#
# Infinity EQ 2 crashes on Direct2D with:
#   EXCEPTION_ACCESS_VIOLATION in Inf EQ.vst3
#   err:virtual:virtual_setup_exception stack overflow
# Setting UseCpuRendering=1 in its settings.xml avoids it.
#
# Usage: ./slate-cpu-render.sh [--revert]
set -eu

MODE="${1:-apply}"
PREFIX="${WINEPREFIX:-$HOME/.wine}"
case "$PREFIX" in
    */.wine-slate)
        echo "This prefix runs the patched D2D Wine; CPU rendering is not needed." >&2
        exit 0
        ;;
esac
BASE="$PREFIX/drive_c/ProgramData/Slate Digital"

if [ ! -d "$BASE" ]; then
    echo "No Slate Digital settings in $BASE" >&2
    echo "Open the plugin once, or set WINEPREFIX to the right prefix." >&2
    exit 1
fi

case "$MODE" in
    apply) VALUE=1 ;;
    --revert|revert) VALUE=0 ;;
    *) echo "Usage: $0 [--revert]" >&2; exit 2 ;;
esac

found=0
for f in "$BASE"/*/settings.xml; do
    [ -f "$f" ] || continue
    grep -q 'UseCpuRendering' "$f" || continue
    found=$((found + 1))
    cp -a "$f" "$f.bak.$(date +%s)" 2>/dev/null || true
    sed -i "s/\\(id=\"UseCpuRendering\" type=\"uint32\" value=\"\\)[01]\"/\\1$VALUE\"/" "$f"
    echo "UseCpuRendering=$VALUE  $(basename "$(dirname "$f")")"
done

if [ "$found" -eq 0 ]; then
    echo "No plugin exposes UseCpuRendering yet."
    echo "Load each Slate plugin once so it writes settings.xml, then rerun."
fi
