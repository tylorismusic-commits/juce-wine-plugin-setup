#!/bin/sh
# Watch UA Connect's .tgz downloads and install each one automatically.
# Start it, then click Download / Download All in UA Connect. Runs for
# UAD_TIMEOUT seconds (default 1800).
set -eu
PREFIX="${WINEPREFIX:-$HOME/.wine}"
UA="${UA_ROOT:-$PREFIX/drive_c/users/$USER/AppData/Local/Universal Audio}"
WATCH="$UA/workspace/temp"
CAP="${1:-/tmp/uad-auto-capture}"
TIMEOUT="${UAD_TIMEOUT:-1800}"
mkdir -p "$CAP"
echo "Watching $WATCH"
echo "Click Download / Download All in UA Connect. Ctrl+C to stop."
END=$(( $(date +%s) + TIMEOUT ))
while [ "$(date +%s)" -lt "$END" ]; do
    find "$WATCH" -name '*.tgz' 2>/dev/null | while IFS= read -r f; do
        rel=${f#"$WATCH/"}
        dest="$CAP/$rel"
        [ -e "$dest" ] && continue
        mkdir -p "$(dirname "$dest")"
        cp -a "$f" "$dest" 2>/dev/null || continue
        echo "installing $(basename "$f")"
        WINEPREFIX="$PREFIX" "$(dirname "$0")/uad-install-captured.sh" "$dest" >/dev/null 2>&1 || true
    done
    sleep 0.02
done
if command -v yabridgectl >/dev/null 2>&1; then
    yabridgectl sync >/dev/null 2>&1 || true
fi
echo "Done."
