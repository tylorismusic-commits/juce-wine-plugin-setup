#!/bin/sh
# Build a portable bundle for another machine (e.g. Fedora).
#
#   ./make-bundle.sh                 # Hub only (sign in on the target)
#   ./make-bundle.sh --with-session  # also copy the Hub session/licenses
#
# The bundle contains the already-repacked, signed Hub and all installer
# scripts. The target machine only needs the patched Wine (downloaded by the
# installer) and the BSA plugins are installed through the Hub there.
set -eu

WITH_SESSION=0
OUT="${OUT:-$PWD/juce-wine-bundle.tar.zst}"

while [ $# -gt 0 ]; do
    case "$1" in
        --with-session) WITH_SESSION=1 ;;
        -o|--output) OUT="$2"; shift ;;
        -h|--help)
            echo "Usage: $0 [--with-session] [-o bundle.tar.zst]"
            exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

HUB_PARENT="$HOME/.wine-bsa/drive_c/users"
HUB_DIR="$(find "$HUB_PARENT" -maxdepth 8 -type d \
    -path '*Programs/Black Salt Audio Hub (Wine)' 2>/dev/null | head -n1)"
[ -n "$HUB_DIR" ] || { echo "Repacked Hub not found in ~/.wine-bsa" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
mkdir -p "$TMP/hub"

echo "==> Copying Hub"
cp -a "$HUB_DIR" "$TMP/hub/"
rm -f "$TMP/hub/Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe.unsigned"
rm -f "$TMP/hub/Black Salt Audio Hub (Wine)/"*.pdb

echo "==> Copying scripts"
for f in install-bsa-fedora.sh install-bsa-arch.sh install-browser-handler.sh \
         install-wine-d2d.sh wine-prefix-router run-bsa-hub.sh bsa-sync.sh \
         bsa-auto-install.sh setup-daw-compat.sh patch-juce-software.py \
         BSA-INSTALLERS.md check-prerequisites.sh PREREQUISITES.md START-HERE.md \
         juce-wine-setup.sh WIZARD.md STUDIO-SETUP.md OPTIMIZE.md KONTAKT.md \
         CRADLE-GGD.md \
         wine-sni-bridge.service WINE-D2D.md HUB.md TRAY.md ARCH.md ELOY.md \
         install-eloy-fedora.sh install-desktop-entries.sh install-wine-warmup.sh \
         wine-plugin-warmup.sh install-yabridge-groups.sh install-cradle-handler.sh \
         install-waves.sh install-waves-powershell-shim.sh WAVES.md UNINSTALL.md REPAIR.md \
         uninstall-waves.sh \
         patch-wine-sni-bridge.py clean-reaper-plugin-cache.py slim-wine-fonts.sh \
         FEDORA.md DEBIAN-UBUNTU.md FROM-SCRATCH.md README.md; do
    src="$(dirname "$0")/$f"
    [ -f "$src" ] && cp -a "$src" "$TMP/"
done

if [ -d "$(dirname "$0")/docs" ]; then
    cp -a "$(dirname "$0")/docs" "$TMP/"
fi

# Include the patched Wine tarball so the target does not need to download it.
WINE_NAME=wine-d2d1-dcomp-11.0-1428-g72a2955fc3
WINE_DIR="${WINE_TARBALL_DIR:-/tmp/opencode/wine-d2d}"
if [ -f "$WINE_DIR/$WINE_NAME-x86_64.tar.xz" ]; then
    cp -a "$WINE_DIR/$WINE_NAME-x86_64.tar.xz" "$TMP/"
    [ -f "$WINE_DIR/$WINE_NAME.sha256" ] && cp -a "$WINE_DIR/$WINE_NAME.sha256" "$TMP/"
    echo "==> Including patched Wine tarball"
else
    echo "NOTE: patched Wine tarball not found in $WINE_DIR; target will download it"
fi

ICON="$HOME/.local/share/icons/hicolor/256x256/apps/black-salt-audio-hub.png"
if [ ! -f "$ICON" ]; then
    ICON="$(find "$HUB_DIR" -maxdepth 1 -name icon.ico 2>/dev/null | head -n1)"
fi
if [ -f "$ICON" ]; then
    cp -a "$ICON" "$TMP/black-salt-audio-hub.png"
fi

if [ "$WITH_SESSION" -eq 1 ]; then
    echo "==> Copying Hub session/licenses"
    WUSER="$(find "$HUB_PARENT" -maxdepth 1 -mindepth 1 -type d \
        -printf '%f\n' | grep -vx Public | head -n1)"
    APPS="$HUB_PARENT/$WUSER/AppData"
    mkdir -p "$TMP/hub-session/Local" "$TMP/hub-session/Roaming/Application Support"
    [ -d "$APPS/Local/Black Salt Audio" ] && \
        cp -a "$APPS/Local/Black Salt Audio" "$TMP/hub-session/Local/"
    [ -d "$APPS/Roaming/Black Salt Audio" ] && \
        cp -a "$APPS/Roaming/Black Salt Audio" "$TMP/hub-session/Roaming/"
    [ -d "$APPS/Roaming/Application Support/Black Salt Audio" ] && \
        cp -a "$APPS/Roaming/Application Support/Black Salt Audio" \
            "$TMP/hub-session/Roaming/Application Support/"
fi

echo "==> Creating $OUT"
tar --zstd -cf "$OUT" -C "$TMP" .
echo "Done: $OUT ($(du -h "$OUT" | cut -f1))"
echo
echo "On the target machine:"
echo "  mkdir -p ~/juce-wine-bundle"
echo "  tar -xf $(basename "$OUT") -C ~/juce-wine-bundle"
echo "  cd ~/juce-wine-bundle && ./install-bsa-arch.sh      # Arch"
echo "                           ./install-bsa-fedora.sh   # Fedora"
