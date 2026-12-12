#!/bin/sh
# bsa-auto-install.sh — watch the Hub downloads, patch a JUCE installer to
# software rendering, and run it headless under the patched Wine.
#
# Usage:
#   ./bsa-auto-install.sh
#   # then click Install in the Hub
#
# The Hub's own attempt will still fail (it runs the unpatched installer);
# this script installs the patched copy. Restart the Hub afterwards so it
# detects and activates the product.
set -eu

case "${1:-}" in
    -h|--help)
        echo "Usage: $0"
        echo "Runs a watcher, then patch+install the next Hub download."
        echo "See BSA-INSTALLERS.md for details."
        exit 0 ;;
esac

PREFIX="${BSA_PREFIX:-$HOME/.wine-bsa}"
WINE="$HOME/.local/share/wine-d2d1-dcomp/bin/wine"
WINEPATH="$HOME/.local/share/wine-d2d1-dcomp/bin/winepath"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCHER="$SCRIPT_DIR/patch-juce-software.py"
[ -f "$PATCHER" ] || PATCHER="$HOME/patch-juce-software.py"
[ -f "$PATCHER" ] || {
    echo "patch-juce-software.py not found next to this script." >&2
    echo "Put both files in the same folder. See BSA-INSTALLERS.md." >&2
    exit 1
}
OUT="$HOME/BSA-installers"

WUSER="$(find "$PREFIX/drive_c/users" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null | grep -vxE 'Public|Default' | head -n1)"
DIR="$PREFIX/drive_c/users/${WUSER:-$USER}/AppData/Local/Black Salt Audio/Hub/downloads"
mkdir -p "$OUT"

echo "Watching: $DIR"
echo "Click Install in the Hub for the failing product now."
echo "The Hub will report a failure; this script will then install a patched copy."

while :; do
    f="$(find "$DIR" -maxdepth 1 -type f -iname '*.exe' -size +5M 2>/dev/null | head -1)"
    [ -n "$f" ] || { sleep 0.2; continue; }

    s1="$(stat -c %s "$f" 2>/dev/null || echo 0)"
    sleep 1
    s2="$(stat -c %s "$f" 2>/dev/null || echo 0)"
    [ "$s1" = "$s2" ] && [ "$s1" -gt 5000000 ] || continue

    base="$(basename "$f")"
    cp -a "$f" "$OUT/$base" || continue
    echo "Captured: $OUT/$base ($s2 bytes)"

    # Wait for the Hub to launch/delete the original.
    i=0
    while [ -f "$f" ] && [ "$i" -lt 150 ]; do
        sleep 0.2
        i=$((i + 1))
    done
    sleep 3

    cp -a "$OUT/$base" "$OUT/$base.patched"
    if ! python3 "$PATCHER" "$OUT/$base.patched" --apply; then
        echo "This installer does not look like JUCE 8.0.x; not patched."
        echo "Original saved at: $OUT/$base"
        echo "See BSA-INSTALLERS.md for other options."
        exit 1
    fi

    echo "Running patched installer headless..."
    WINE_WIN="$(WINEPREFIX="$PREFIX" "$WINEPATH" -w "$OUT/$base.patched")"
    WINEPREFIX="$PREFIX" DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
        "$WINE" "$WINE_WIN" --headless
    echo
    echo "Patched install finished."
    echo "Restart the Hub so it detects and activates the product:"
    echo "  kill the Hub, then: ~/run-bsa-hub.sh"
    echo "Then run: yabridgectl sync"
    exit 0
done
