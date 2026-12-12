#!/bin/sh
# Install the d2d1/dcomp-patched Wine used by JUCE 8 / Black Salt Audio plugins.
#
# Tested release: wine-d2d1-dcomp-11.0-1428-g72a2955fc3
# Upstream builds: https://github.com/giang17/wine/releases
set -eu

VERSION="${VERSION:-build-11.0-1428-g72a2955fc3}"
NAME="wine-d2d1-dcomp-11.0-1428-g72a2955fc3"
DEST="${DEST:-$HOME/.local/share/wine-d2d1-dcomp}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOCAL_TAR="${WINE_TARBALL:-$SCRIPT_DIR/$NAME-x86_64.tar.xz}"
LOCAL_SHA="${WINE_SHA256:-$SCRIPT_DIR/$NAME.sha256}"
BASE="https://github.com/giang17/wine/releases/download/$VERSION/$NAME-x86_64.tar.xz"
CHECKSUM_URL="https://github.com/giang17/wine/releases/download/$VERSION/$NAME.sha256"

if [ -x "$DEST/bin/wine" ]; then
    echo "Already installed: $DEST"
    "$DEST/bin/wine" --version
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

if [ -f "$LOCAL_TAR" ]; then
    echo "==> Using bundled $NAME"
    cp "$LOCAL_TAR" "$TMP/wine.tar.xz"
    [ -f "$LOCAL_SHA" ] && cp "$LOCAL_SHA" "$TMP/wine.tar.xz.sha256"
else
    echo "==> Downloading $NAME"
    curl -fSL --retry 3 -o "$TMP/wine.tar.xz" "$BASE"
    curl -fsSL -o "$TMP/wine.tar.xz.sha256" "$CHECKSUM_URL" || true
fi

if [ -s "$TMP/wine.tar.xz.sha256" ]; then
    # The release checksum file lists both the source and x86_64 archives.
    expected="$(awk -v f="$(basename "$BASE")" \
        '$2 == f || $2 == "*" f { print $1; exit }' "$TMP/wine.tar.xz.sha256")"
    if [ -z "$expected" ]; then
        expected="$(grep -oE '^[0-9a-f]{64}' "$TMP/wine.tar.xz.sha256" | head -n1 || true)"
    fi
    actual="$(sha256sum "$TMP/wine.tar.xz" | cut -d' ' -f1)"
    if [ -z "$expected" ]; then
        echo "WARNING: no checksum entry found; skipping verification" >&2
    elif [ "$expected" != "$actual" ]; then
        echo "Checksum mismatch for $(basename "$BASE")" >&2
        echo "  expected: $expected" >&2
        echo "  actual:   $actual" >&2
        exit 1
    else
        echo "    checksum ok"
    fi
else
    echo "WARNING: checksum file unavailable; skipping verification" >&2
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
echo "Next: ./setup-bsa-prefix.sh (see WINE-D2D.md)"
echo "or run install-bsa-fedora.sh / install-bsa-arch.sh."
echo "Then launch REAPER with ~/.local/bin/reaper."
