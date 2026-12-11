#!/bin/sh
# Run a Windows plugin installer in a Wine prefix with the JUCE/Direct2D fix.
#
# Usage:
#   WINEPREFIX="$HOME/.wine-eloy" ./run-wine-installer.sh "/path/to/Installer.exe"
#
# The important part is DXVK_CONFIG: BSA/Black Salt installers are JUCE apps
# that paint through Direct2D. Without it the installer window can be blank.
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine}"
if [ ! -d "$PREFIX/drive_c" ]; then
    echo "No Wine prefix at $PREFIX (set WINEPREFIX)" >&2
    exit 1
fi

export WINEPREFIX="$PREFIX"
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
export PATH="$HOME/.local/share/juce-wine-tools/bin:$PATH"

# Only needed if a previous crash left stale X focus; harmless otherwise.
if [ -x "$HOME/.local/bin/fix-x-focus" ]; then
    "$HOME/.local/bin/fix-x-focus" >/dev/null 2>&1 || true
fi

exec wine "$@"
