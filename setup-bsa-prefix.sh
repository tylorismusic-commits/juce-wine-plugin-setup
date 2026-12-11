#!/bin/sh
# Create ~/.wine-bsa with the d2d1/dcomp-patched Wine and move the BSA plugin
# links there, while leaving ~/.wine-eloy (Hub + other plugins) on system Wine.
#
# This migrates an existing install from ~/.wine-eloy. If you are installing
# BSA for the first time, run the BSA installer inside ~/.wine-bsa instead and
# skip the copy steps.
set -eu

SRC="${SRC:-$HOME/.wine-eloy}"
DST="${DST:-$HOME/.wine-bsa}"
VST3_REL="drive_c/Program Files/Common Files/VST3"

[ -d "$SRC" ] || { echo "Source prefix not found: $SRC" >&2; exit 1; }
[ -d "$SRC/$VST3_REL" ] || { echo "No VST3 dir in $SRC" >&2; exit 1; }

echo "==> Creating $DST with system Wine"
if [ ! -d "$DST" ]; then
    WINEPREFIX="$DST" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u
fi
WINEPREFIX="$DST" wineserver -k 2>/dev/null || true

WUSER="$(find "$DST/drive_c/users" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' | grep -vx Public | head -n1)"
SUSER="$(find "$SRC/drive_c/users" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' | grep -vx Public | head -n1)"
[ -n "$WUSER" ] && [ -n "$SUSER" ] || { echo "Could not determine Wine user" >&2; exit 1; }
R="${DST}/drive_c/users/${WUSER}/AppData/Roaming"

echo "==> Copying BSA plugins"
mkdir -p "$DST/$VST3_REL"
for p in "Black Salt Audio - BSA Mix Bus.vst3" "BSAClipper.vst3"; do
    [ -e "$SRC/$VST3_REL/$p" ] || continue
    rm -rf "$DST/$VST3_REL/$p"
    cp -a "$SRC/$VST3_REL/$p" "$DST/$VST3_REL/"
done

echo "==> Copying BSA licenses"
mkdir -p "$R/Black Salt Audio/BSA Mix Bus" \
         "$R/Application Support/Black Salt Audio/BSAClipper"
cp -a "$SRC/drive_c/users/${SUSER}/AppData/Roaming/Black Salt Audio/BSA Mix Bus/license.mb" \
      "$R/Black Salt Audio/BSA Mix Bus/" 2>/dev/null || true
cp -a "$SRC/drive_c/users/${SUSER}/AppData/Roaming/Application Support/Black Salt Audio/BSAClipper/license.yfs" \
      "$R/Application Support/Black Salt Audio/BSAClipper/" 2>/dev/null || true

if [ -x "$(dirname "$0")/install-browser-handler.sh" ]; then
    PREFIX="$DST" "$(dirname "$0")/install-browser-handler.sh"
fi

echo "==> Copying the repacked Hub and its session data"
SAPPS="$SRC/drive_c/users/$SUSER/AppData"
DAPPS="$DST/drive_c/users/$WUSER/AppData"
mkdir -p "$DAPPS/Local/Programs" "$DAPPS/Roaming/Application Support"
for rel in "Local/Black Salt Audio" \
           "Local/Programs/Black Salt Audio Hub (Wine)" \
           "Roaming/Black Salt Audio" \
           "Roaming/Application Support/Black Salt Audio"; do
    src="$SAPPS/$rel"
    [ -e "$src" ] || continue
    dest="$DAPPS/$(dirname "$rel")"
    mkdir -p "$dest"
    cp -a "$src" "$dest/"
done

echo "==> Copying DXVK 2.7.1 DLLs"
for d in system32 syswow64; do
    mkdir -p "$DST/drive_c/windows/$d"
    for f in d3d8.dll d3d9.dll d3d10.dll d3d10_1.dll d3d10core.dll d3d11.dll dxgi.dll; do
        [ -f "$SRC/drive_c/windows/$d/$f" ] && \
            cp -a "$SRC/drive_c/windows/$d/$f" "$DST/drive_c/windows/$d/$f"
    done
done

echo "==> Registering the BSA prefix with yabridgectl"
if command -v yabridgectl >/dev/null 2>&1; then
    yabridgectl add "$DST/$VST3_REL" 2>/dev/null || true
    yabridgectl sync || true
    echo
    echo "Check these point into $DST:"
    readlink "$HOME/.vst3/yabridge/BSAClipper.vst3/Contents/x86_64-win/BSAClipper.vst3" || true
    readlink "$HOME/.vst3/yabridge/Black Salt Audio - BSA Mix Bus.vst3/Contents/x86_64-win/Black Salt Audio - BSA Mix Bus.vst3" || true
fi

echo
echo "Done. Launch REAPER with ~/.local/bin/reaper (it exports WINELOADER"
echo "pointing at wine-prefix-router). Close any running Wine apps first."
