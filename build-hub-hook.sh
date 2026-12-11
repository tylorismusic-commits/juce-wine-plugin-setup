#!/bin/sh
# Build the Avalonia software-rendering hook and install it next to BSA Hub.
#
# Requires a .NET SDK (10.x). If you only have the runtime:
#   curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
#     --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PREFIX="${WINEPREFIX:-$HOME/.wine-eloy}"
DOTNET="${DOTNET:-$HOME/.dotnet-sdk/dotnet}"
if [ ! -x "$DOTNET" ]; then
    DOTNET="$(command -v dotnet || true)"
fi
[ -n "$DOTNET" ] || { echo "dotnet not found (set DOTNET=...)" >&2; exit 1; }

HUB_DIR="$(find "$PREFIX/drive_c/users" -type d -path '*Programs/Black Salt Audio Hub' 2>/dev/null | head -n1)"
[ -n "$HUB_DIR" ] || { echo "BSA Hub is not installed in $PREFIX" >&2; exit 1; }

OUT="$(mktemp -d)"
"$DOTNET" build "$SCRIPT_DIR/hub-hook/HubHook.csproj" -c Release \
    -p:CopyLocalLockFileAssemblies=true -o "$OUT" >/dev/null

cp "$OUT/HubHook.dll" "$OUT/0Harmony.dll" "$HUB_DIR/"
rm -rf "$OUT"
echo "Installed HubHook.dll and 0Harmony.dll in:"
echo "  $HUB_DIR"
