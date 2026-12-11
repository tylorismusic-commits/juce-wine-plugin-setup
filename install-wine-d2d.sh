#!/bin/sh
# Install the d2d1/dcomp-patched Wine used by JUCE 8 / Black Salt Audio plugins.
#
# Tested release: wine-d2d1-dcomp-11.0-1428-g72a2955fc3
# Upstream builds: https://github.com/giang17/wine/releases
set -eu

VERSION="${VERSION:-build-11.0-1428-g72a2955fc3}"
NAME="wine-d2d1-dcomp-11.0-1428-g72a2955fc3"
DEST="${DEST:-$HOME/.local/share/wine-d2d1-dcomp}"
BASE="https://github.com/giang17/wine/releases/download/$VERSION/$NAME-x86_64.tar.xz"

if [ -x "$DEST/bin/wine" ]; then
    echo "Already installed: $DEST"
    "$DEST/bin/wine" --version
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

echo "==> Downloading $NAME"
curl -sSL -o "$TMP/wine.tar.xz" "$BASE"
curl -sSL -o "$TMP/wine.tar.xz.sha256" "$BASE.sha256" || true

if [ -s "$TMP/wine.tar.xz.sha256" ]; then
    expected="$(cut -d' ' -f1 "$TMP/wine.tar.xz.sha256")"
    actual="$(sha256sum "$TMP/wine.tar.xz" | cut -d' ' -f1)"
    if [ "$expected" != "$actual" ]; then
        echo "Checksum mismatch" >&2
        exit 1
    fi
    echo "    checksum ok"
fi

echo "==> Extracting"
tar -xf "$TMP/wine.tar.xz" -C "$TMP"
mkdir -p "$DEST"
cp -a "$TMP/$NAME/." "$DEST/"

echo "==> Installing yabridge WINELOADER shim"
cp -a "$(dirname "$0")/wine-prefix-router" "$HOME/.local/bin/wine-prefix-router"
chmod +x "$HOME/.local/bin/wine-prefix-router"

echo
echo "Installed: $DEST"
"$DEST/bin/wine" --version
echo
echo "Close any running Hub/REAPER in ~/.wine-eloy first, then relaunch:"
echo "  ./run-bsa-hub.sh"
echo "  ~/.local/bin/reaper"
