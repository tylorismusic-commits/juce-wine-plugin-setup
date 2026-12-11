#!/bin/sh
# Launch Black Salt Audio Hub with Avalonia forced to software/RedirectionSurface.
# Build the hook once with ./build-hub-hook.sh.
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine-eloy}"
HUB_DIR="$(find "$PREFIX/drive_c/users" -type d -path '*Programs/Black Salt Audio Hub' 2>/dev/null | head -n1)"
[ -n "$HUB_DIR" ] || { echo "BSA Hub is not installed in $PREFIX" >&2; exit 1; }
[ -f "$HUB_DIR/HubHook.dll" ] || { echo "Run ./build-hub-hook.sh first" >&2; exit 1; }

export WINEPREFIX="$PREFIX"
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"

HOOK_WIN="$(WINEPREFIX="$PREFIX" winepath -w "$HUB_DIR/HubHook.dll" 2>/dev/null | tail -n1)"
export DOTNET_STARTUP_HOOKS="$HOOK_WIN"

if [ -x "$HOME/.local/bin/fix-x-focus" ]; then
    "$HOME/.local/bin/fix-x-focus" >/dev/null 2>&1 || true
fi

HUB_WIN="$(WINEPREFIX="$PREFIX" winepath -w "$HUB_DIR/BlackSaltAudioHub.exe" 2>/dev/null | tail -n1)"
exec wine "$HUB_WIN"
