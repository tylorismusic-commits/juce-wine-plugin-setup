#!/bin/sh
# Create/update the yabridge VST3 links for the BSA prefix.
set -eu
if ! command -v yabridgectl >/dev/null 2>&1; then
    echo "yabridgectl not found" >&2
    exit 1
fi
if [ -x "$HOME/.local/share/yabridge/yabridgectl" ]; then
    yabridgectl set --path="$HOME/.local/share/yabridge" >/dev/null 2>&1 || true
fi
yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3" 2>/dev/null || true
yabridgectl sync
echo "Done. Restart or rescan REAPER."
