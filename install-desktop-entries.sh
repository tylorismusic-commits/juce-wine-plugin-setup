#!/bin/sh
# install-desktop-entries.sh — canonical, prefix-aware launchers for the
# studio apps, plus removal of Wine-generated duplicates.
#
# Installs:
#   iLok License Manager  -> ~/.wine-slate + patched Wine
#   iLok Cloud Session    -> opens the cloud session in ~/.wine-slate
#   UA Connect (UAD)      -> ~/.wine-slate + patched Wine
#   Black Salt Audio Hub  -> ~/.wine-bsa + patched Wine
#   Cradle Hub            -> ~/.wine + system Wine
#
# Safe to rerun. Existing duplicates under wine/Programs are removed.
set -eu

PATCHED="${PATCHED_WINE_ROOT:-$HOME/.local/share/wine-d2d1-dcomp}"
SLATE="${SLATE_PREFIX:-$HOME/.wine-slate}"
BSA="${BSA_PREFIX:-$HOME/.wine-bsa}"
MAIN="${WINE_PREFIX:-$HOME/.wine}"
BIN="$HOME/.local/bin"
APPS="$HOME/.local/share/applications"
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

mkdir -p "$BIN" "$APPS"

wine_for() {
    case "$1" in
        "$SLATE"|"$BSA") echo "$PATCHED/bin/wine" ;;
        *) echo "wine" ;;
    esac
}

# Pick a real themed icon when the app installed one; otherwise use Wine's.
have_icon() {
    find "$HOME/.local/share/icons" /usr/share/icons -maxdepth 5 \
        -name "$1.png" -o -name "$1.svg" 2>/dev/null | head -n1 | grep -q .
}
icon() {
    if have_icon "$1"; then echo "$1"; else echo "wine"; fi
}

if [ "$DRY" -eq 1 ]; then
    echo "would install launchers in $BIN"
    echo "would write desktop entries in $APPS"
    echo "would remove Wine-generated duplicates"
    exit 0
fi

# ---------------------------------------------------------------- launchers
cat > "$BIN/ilok-license-manager" <<EOF
#!/bin/sh
export WINEPREFIX="\${ILOK_PREFIX:-$SLATE}"
export WINEDEBUG="\${WINEDEBUG:--all}"
WINE="\${WINE_BIN:-$PATCHED/bin/wine}"
[ -x "\$WINE" ] || WINE=wine
exec "\$WINE" "C:\\\\Program Files (x86)\\\\iLok License Manager\\\\iLok License Manager.exe" "\$@"
EOF

cat > "$BIN/ilok-cloud-open" <<EOF
#!/bin/sh
export WINEPREFIX="\${ILOK_PREFIX:-$SLATE}"
export WINEDEBUG="\${WINEDEBUG:--all}"
WINE="\${WINE_BIN:-$PATCHED/bin/wine}"
[ -x "\$WINE" ] || WINE=wine
TOOL="C:\\\\Program Files (x86)\\\\iLok License Manager\\\\iloktool.exe"
ACCOUNT="\${ILOK_CLOUD_ACCOUNT:-}"
[ -n "\$ACCOUNT" ] || ACCOUNT="\$(cat "\$HOME/.config/wine-plugin-setup/ilok-cloud-account" 2>/dev/null || true)"
notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a "iLok Cloud" "\$@" || true; }
if [ -z "\$ACCOUNT" ]; then
    notify "Open iLok Cloud" "No account saved. Sign in with iLok License Manager once."
    exec "\$HOME/.local/bin/ilok-license-manager" "\$@"
fi
STATUS="\$("\$WINE" "\$TOOL" cloud --status 2>/dev/null | tail -n1)"
case "\$STATUS" in
    *Open*) notify "iLok Cloud" "Session is already open."; exit 0 ;;
esac
if "\$WINE" "\$TOOL" cloud --open --account "\$ACCOUNT" >/dev/null 2>&1; then
    notify "iLok Cloud" "Session opened for \$ACCOUNT."
else
    notify "iLok Cloud" "Could not open the session. Opening License Manager."
    exec "\$HOME/.local/bin/ilok-license-manager" "\$@"
fi
EOF

cat > "$BIN/ua-connect" <<EOF
#!/bin/sh
export WINEPREFIX="\${UA_PREFIX:-$SLATE}"
export WINEDEBUG="\${WINEDEBUG:--all}"
export DXVK_CONFIG="\${DXVK_CONFIG:-dxgi.enableDummyCompositionSwapchain = True}"
WINE="\${WINE_BIN:-$PATCHED/bin/wine}"
[ -x "\$WINE" ] || WINE=wine
# UA Connect downloads components with a Windows extractor that is missing
# under Wine. Start the capture/install watcher for this prefix automatically.
WATCH="\$HOME/.local/bin/uad-watch-install.sh"
if [ -x "\$WATCH" ] && ! pgrep -f 'uad-watch-install\\.sh' >/dev/null 2>&1; then
    setsid env WINEPREFIX="\$WINEPREFIX" "\$WATCH" >"\$HOME/.uad-watch.log" 2>&1 </dev/null &
fi
exec "\$WINE" "C:\\\\Program Files\\\\UA Connect\\\\UA Connect.exe" "\$@"
EOF

cat > "$BIN/bsa-hub" <<EOF
#!/bin/sh
# The Hub's own installer can fail on JUCE 8.0.x; the watcher patches the
# downloaded installer. New products are synced when the Hub closes.
AUTO="\$HOME/.local/bin/bsa-auto-install.sh"
if [ -x "\$AUTO" ] && ! pgrep -f 'bsa-auto-install\\.sh' >/dev/null 2>&1; then
    setsid "\$AUTO" >"\$HOME/.bsa-auto-install.log" 2>&1 </dev/null &
fi
if [ -x "\$HOME/.local/bin/run-bsa-hub.sh" ]; then
    "\$HOME/.local/bin/run-bsa-hub.sh" "\$@"
    rc=\$?
    if [ -x "\$HOME/.local/bin/bsa-sync" ]; then
        "\$HOME/.local/bin/bsa-sync" >/dev/null 2>&1 || true
    fi
    exit \$rc
fi
echo "run-bsa-hub.sh is missing; reinstall the BSA launcher." >&2
exit 1
EOF

cat > "$BIN/cradle-hub" <<EOF
#!/bin/sh
export WINEPREFIX="\${CRADLE_PREFIX:-$MAIN}"
export WINEDEBUG="\${WINEDEBUG:--all}"
WINE="\${WINE_BIN:-wine}"
exec "\$WINE" "C:\\\\Program Files\\\\Cradle\\\\Cradle Hub.exe" "\$@"
EOF

chmod +x "$BIN/ilok-license-manager" "$BIN/ilok-cloud-open" \
         "$BIN/ua-connect" "$BIN/bsa-hub" "$BIN/cradle-hub"

# Keep the BSA launcher in the expected place if the repo is next to this file.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
for f in run-bsa-hub.sh bsa-auto-install.sh bsa-sync.sh patch-juce-software.py \
         uad-watch-install.sh uad-install-captured.sh uad-capture.sh; do
    if [ -f "$SCRIPT_DIR/$f" ]; then
        cp -a "$SCRIPT_DIR/$f" "$BIN/$f"
        chmod +x "$BIN/$f" 2>/dev/null || true
    fi
done

# ------------------------------------------------------------ desktop files
ILM="$SLATE/drive_c/Program Files (x86)/iLok License Manager/iLok License Manager.exe"
UAC="$SLATE/drive_c/Program Files/UA Connect/UA Connect.exe"
CRADLE="$MAIN/drive_c/Program Files/Cradle/Cradle Hub.exe"

if [ -f "$ILM" ]; then
    cat > "$APPS/ilok-license-manager.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=iLok License Manager
Comment=Licenses and iLok Cloud for the Slate/UAD prefix
Exec=$BIN/ilok-license-manager
Icon=$(icon "2089_iLok License Manager.0")
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=ilok license manager.exe
EOF
    cat > "$APPS/ilok-cloud.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=iLok Cloud Session
Comment=Open the iLok Cloud session used by Slate/JST/UAD
Exec=$BIN/ilok-cloud-open
Icon=$(icon "2089_iLok License Manager.0")
Terminal=false
Categories=Utility;
StartupNotify=false
EOF
else
    rm -f "$APPS/ilok-license-manager.desktop" "$APPS/ilok-cloud.desktop"
fi

if [ -f "$UAC" ]; then
    cat > "$APPS/ua-connect.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=UA Connect (UAD)
Comment=Universal Audio UA Connect in ~/.wine-slate
Exec=$BIN/ua-connect
Icon=$(icon "5651_UA Connect.0")
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=ua connect.exe
EOF
else
    rm -f "$APPS/ua-connect.desktop"
fi

BSA_HUB="$(find "$BSA/drive_c/users" -maxdepth 8 -type f \
    -path '*Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe' 2>/dev/null | head -n1)"
if [ -n "$BSA_HUB" ] && [ -f "$BIN/run-bsa-hub.sh" ]; then
    cat > "$APPS/black-salt-audio-hub.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Black Salt Audio Hub
Comment=Black Salt Audio Hub in ~/.wine-bsa
Exec=$BIN/bsa-hub
Icon=audio-x-generic
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=blacksaltaudiohub.exe
EOF
else
    rm -f "$APPS/black-salt-audio-hub.desktop"
fi

if [ -f "$CRADLE" ]; then
    cat > "$APPS/cradle-hub.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Cradle Hub
Comment=Cradle Hub / GGD sign-in in ~/.wine
Exec=$BIN/cradle-hub
Icon=$(icon "0F30_Cradle Hub.0")
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=cradle hub.exe
EOF
else
    rm -f "$APPS/cradle-hub.desktop"
fi

WAVES="${WAVES_PREFIX:-$HOME/.wine-waves}"
if [ -f "$WAVES/drive_c/Program Files/Waves Central/Waves Central.exe" ]; then
    cat > "$BIN/waves-central" <<'EOF'
#!/bin/sh
export WINEPREFIX="${WAVES_PREFIX:-$HOME/.wine-waves}"
export WINEDEBUG="${WINEDEBUG:--all}"
wine "C:\\Program Files\\Waves Central\\Waves Central.exe" --no-sandbox "$@"
rc=$?
if command -v yabridgectl >/dev/null 2>&1; then
    yabridgectl add "$HOME/.wine-waves/drive_c/Program Files/Common Files/VST3" 2>/dev/null || true
    yabridgectl sync --prune >/dev/null 2>&1 || true
fi
exit $rc
EOF
    chmod +x "$BIN/waves-central"
    cat > "$APPS/waves-central.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Waves Central
Comment=Waves plugin manager and licenses
Exec=$BIN/waves-central
Icon=wine
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=waves central.exe
EOF
else
    rm -f "$BIN/waves-central" "$APPS/waves-central.desktop"
fi

# --------------------------------------------------------------- deduplicate
rm -f \
    "$APPS/wine/Programs/UA Connect.desktop" \
    "$APPS/wine/Programs/iLok License Manager.desktop" \
    "$APPS/wine/Programs/Cradle Hub.desktop" \
    "$APPS/wine/Programs/Black Salt Audio Hub/Black Salt Audio Hub.desktop" \
    "$APPS/UA Connect.desktop" \
    "$APPS/iLok License Manager.desktop" \
    "$APPS/Cradle Hub.desktop" 2>/dev/null || true
rmdir "$APPS/wine/Programs/Black Salt Audio Hub" 2>/dev/null || true

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPS" >/dev/null 2>&1 || true
fi
for k in kbuildsycoca6 kbuildsycoca5; do
    if command -v "$k" >/dev/null 2>&1; then
        "$k" >/dev/null 2>&1 || true
        break
    fi
done

echo "Desktop launchers installed in $BIN"
echo "Desktop entries installed in $APPS"
echo "Removed Wine-generated duplicates for UA Connect, iLok, BSA Hub and Cradle."
