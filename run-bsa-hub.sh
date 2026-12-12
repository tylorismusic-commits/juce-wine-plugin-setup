#!/bin/sh
# Launch the repacked BSA Hub in the patched-Wine prefix (~/.wine-bsa).
set -eu

PREFIX="${BSA_PREFIX:-$HOME/.wine-bsa}"
WUSER="$USER"
[ -d "$PREFIX/drive_c/users/$WUSER" ] || WUSER="$(find "$PREFIX/drive_c/users" -maxdepth 1 -mindepth 1 -type d \
    -printf '%f\n' 2>/dev/null | grep -vxE 'Public|Default|All Users' | head -n1)"
HUB="$PREFIX/drive_c/users/${WUSER:-$USER}/AppData/Local/Programs/Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe"
if [ ! -x "$HUB" ]; then
    HUB="$(find "$PREFIX/drive_c/users" -maxdepth 8 -type f \
        -path '*Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe' 2>/dev/null | head -n1)"
fi
if [ -z "${HUB:-}" ] || [ ! -x "$HUB" ]; then
    echo "Unpacked Hub not found in $PREFIX." >&2
    echo "Build it with ./build-hub-unpacked.sh (see HUB.md)," >&2
    echo "or use install-bsa-fedora.sh / install-bsa-arch.sh (see FEDORA.md or ARCH.md)." >&2
    exit 1
fi

WINE_ROOT="$HOME/.local/share/wine-d2d1-dcomp"
if [ "$PREFIX" = "$HOME/.wine-bsa" ] && [ -x "$WINE_ROOT/bin/wine" ]; then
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
