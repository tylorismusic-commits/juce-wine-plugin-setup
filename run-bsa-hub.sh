#!/bin/sh
# Launch the repacked (unpacked) Black Salt Audio Hub under Wine.
# Build it first with ./build-hub-unpacked.sh.
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine-eloy}"
HUB="$PREFIX/drive_c/users/tylor/AppData/Local/Programs/Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe"
if [ ! -x "$HUB" ]; then
    # Fall back to any user profile in the prefix.
    HUB="$(find "$PREFIX/drive_c/users" -maxdepth 8 -type f \
        -path '*Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe' 2>/dev/null | head -n1)"
fi
if [ -z "${HUB:-}" ] || [ ! -x "$HUB" ]; then
    echo "Unpacked Hub not found. Run ./build-hub-unpacked.sh first." >&2
    exit 1
fi

export WINEPREFIX="$PREFIX"
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/fix-x-focus" ]; then
    "$HOME/.local/bin/fix-x-focus" >/dev/null 2>&1 || true
fi

HUB_WIN="$(WINEPREFIX="$PREFIX" winepath -w "$HUB" 2>/dev/null | tail -n1)"
exec wine "$HUB_WIN"
