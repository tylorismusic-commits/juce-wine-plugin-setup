#!/bin/sh
# Capture UA Connect component .tgz downloads before Wine's extraction fails.
# Run this, then click Download/Download All in UA Connect. Ctrl+C to stop.
set -eu
if [ -n "${WINEPREFIX:-}" ]; then UAD_PREFIX="$WINEPREFIX"
elif [ -d "$HOME/.wine-slate/drive_c" ]; then UAD_PREFIX="$HOME/.wine-slate"
else UAD_PREFIX="$HOME/.wine"; fi
UA="${UA_ROOT:-$UAD_PREFIX/drive_c/users/$USER/AppData/Local/Universal Audio}"
OUT="${1:-/tmp/ua-capture}"
mkdir -p "$OUT"
echo "Watching $UA/workspace/temp -> $OUT (Ctrl+C to stop)"
while :; do
    find "$UA/workspace/temp" -name '*.tgz' 2>/dev/null | while IFS= read -r f; do
        rel=${f#"$UA/workspace/temp/"}
        dest="$OUT/$rel"
        [ -e "$dest" ] && continue
        mkdir -p "$(dirname "$dest")"
        cp -a "$f" "$dest" 2>/dev/null || true
    done
    sleep 0.05
done
