#!/bin/sh
# Launch the repacked (unpacked) Black Salt Audio Hub under the d2d1/dcomp
# patched Wine (needed by the BSA plugin GUIs as well).
# Build the Hub first with ./build-hub-unpacked.sh.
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

WINE_ROOT="$HOME/.local/share/wine-d2d1-dcomp"
if [ -x "$WINE_ROOT/bin/wine" ] && [ "$PREFIX" = "$HOME/.wine-eloy" ]; then
    WINE="$WINE_ROOT/bin/wine"
    WINEPATH="$WINE_ROOT/bin/winepath"
    unset WINESERVER
else
    WINE="wine"
    WINEPATH="winepath"
fi

export WINEPREFIX="$PREFIX"
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/fix-x-focus" ]; then
    "$HOME/.local/bin/fix-x-focus" >/dev/null 2>&1 || true
fi

HUB_WIN="$(WINEPREFIX="$PREFIX" "$WINEPATH" -w "$HUB" 2>/dev/null | tail -n1)"
exec "$WINE" "$HUB_WIN"
