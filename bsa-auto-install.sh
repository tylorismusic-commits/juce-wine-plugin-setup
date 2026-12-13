#!/bin/sh
# bsa-auto-install.sh — watch the Hub downloads, patch JUCE installers to
# software rendering, and install them under the patched Wine.
#
# By default it keeps watching and processes every queued download until there
# has been no new file for BSA_IDLE_TIMEOUT seconds (default 900). That lets you
# click Install on several BSA products in one Hub session.
#
# Usage:
#   ./bsa-auto-install.sh            # multi, idle timeout 15 min
#   ./bsa-auto-install.sh --once     # old one-shot behavior
#   BSA_IDLE_TIMEOUT=1800 ./bsa-auto-install.sh
set -u

ONCE=0
IDLE="${BSA_IDLE_TIMEOUT:-900}"
while [ $# -gt 0 ]; do
    case "$1" in
        --once) ONCE=1 ;;
        --multi) ONCE=0 ;;
        --timeout) IDLE="${2:?--timeout needs seconds}"; shift ;;
        -h|--help)
            echo "Usage: $0 [--once|--multi] [--timeout seconds]"
            echo "Runs a watcher, then patches+installs Hub downloads."
            echo "See BSA-INSTALLERS.md for details."
            exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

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
echo "Click Install in the Hub for each product. Ctrl+C to stop."
[ "$ONCE" -eq 1 ] && echo "One-shot mode: stops after the first installer."
END=$(( $(date +%s) + IDLE ))

while :; do
    f="$(find "$DIR" -maxdepth 1 -type f -iname '*.exe' -size +5M 2>/dev/null | head -1)"
    if [ -z "$f" ]; then
        [ "$(date +%s)" -ge "$END" ] && break
        sleep 0.5
        continue
    fi

    # Wait for the download to stop growing.
    s1="$(stat -c %s "$f" 2>/dev/null || echo 0)"
    sleep 1
    s2="$(stat -c %s "$f" 2>/dev/null || echo 0)"
    [ "$s1" = "$s2" ] && [ "$s1" -gt 5000000 ] || continue

    base="$(basename "$f")"
    cp -a "$f" "$OUT/$base" || continue
    echo "Captured: $OUT/$base ($s2 bytes)"

    # Wait for the Hub to launch/delete its copy.
    i=0
    while [ -f "$f" ] && [ "$i" -lt 150 ]; do
        sleep 0.2
        i=$((i + 1))
    done
    sleep 3

    cp -a "$OUT/$base" "$OUT/$base.patched"
    if ! python3 "$PATCHER" "$OUT/$base.patched" --apply; then
        echo "Not a JUCE 8.0.x installer; leaving it for the Hub."
        mv -f "$OUT/$base" "$OUT/$base.unpatched" 2>/dev/null || true
        rm -f "$f" "$OUT/$base.patched" 2>/dev/null || true
        [ "$ONCE" -eq 1 ] && exit 1
        END=$(( $(date +%s) + IDLE ))
        continue
    fi

    echo "Running patched installer headless..."
    WINE_WIN="$(WINEPREFIX="$PREFIX" "$WINEPATH" -w "$OUT/$base.patched")"
    WINEPREFIX="$PREFIX" DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
        "$WINE" "$WINE_WIN" --headless || true
    rm -f "$f" "$OUT/$base.patched" 2>/dev/null || true
    echo "Patched install finished."

    if [ "$ONCE" -eq 1 ]; then
        echo "Restart the Hub so it detects and activates the product."
        echo "Then run: ~/.local/bin/bsa-sync"
        exit 0
    fi
    END=$(( $(date +%s) + IDLE ))
    echo "Ready for the next BSA download..."
done

echo "No new BSA download for ${IDLE}s; watcher stopped."
echo "Close the Hub to run bsa-sync automatically (or run bsa-sync now)."
