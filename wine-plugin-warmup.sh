#!/bin/sh
# wine-plugin-warmup.sh — start Wine's servers/services and page-cache the heavy
# runtime files used by UAD, BSA and Canvas Audio plugins.
#
# Run at login (install-wine-warmup.sh does this). It does not open plugin GUIs
# and does not touch a project. The goal is to remove the 10-60 second cold-start
# cost from the first plugin in each prefix.
set -u

PATCHED="${PATCHED_WINE_ROOT:-$HOME/.local/share/wine-d2d1-dcomp}"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/wine-plugin-warmup.log"
mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1
printf '\n=== %s ===\n' "$(date -Is)"

# Avoid two warm-ups racing at login.
LOCK="${XDG_RUNTIME_DIR:-/tmp}/wine-plugin-warmup.lock"
if command -v flock >/dev/null 2>&1; then
    exec 9>"$LOCK"
    flock -n 9 || { echo "another warm-up is already running"; exit 0; }
fi

wine_bin() {
    case "$1" in
        "$HOME/.wine-slate"|"$HOME/.wine-bsa") echo "$PATCHED/bin/wine" ;;
        *) echo "wine" ;;
    esac
}

start_server() {
    pfx="$1"
    [ -d "$pfx/drive_c" ] || return 0
    w="$(wine_bin "$pfx")"
    [ -x "$w" ] || w="wine"
    ws="${w%/*}/wineserver"
    [ -x "$ws" ] || ws="wineserver"
    echo "server: $pfx ($w)"
    env WINEPREFIX="$pfx" WINEDEBUG=-all "$ws" -p 2>/dev/null 9>&- || true
}

start_pace() {
    pfx="$1"
    [ -f "$pfx/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ] || return 0
    w="$(wine_bin "$pfx")"
    echo "PACE:   $pfx"
    env WINEPREFIX="$pfx" WINEDEBUG=-all "$w" sc start PaceLicenseDServices >/dev/null 2>&1 || true
}

# Reopen the iLok Cloud session at login. The account password is saved by
# iLok License Manager / iloktool after the first successful open.
ILOK_ACCOUNT="${ILOK_CLOUD_ACCOUNT:-}"
if [ -z "$ILOK_ACCOUNT" ] && [ -f "$HOME/.config/wine-plugin-setup/ilok-cloud-account" ]; then
    ILOK_ACCOUNT="$(sed -n '1p' "$HOME/.config/wine-plugin-setup/ilok-cloud-account" | tr -d '[:space:]')"
fi

start_ilok_cloud() {
    pfx="$1"
    [ -n "$ILOK_ACCOUNT" ] || return 0
    tool="$pfx/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe"
    [ -f "$tool" ] || return 0
    w="$(wine_bin "$pfx")"
    status="$(env WINEPREFIX="$pfx" WINEDEBUG=-all "$w" "$tool" cloud --status 2>/dev/null | tail -n1)"
    case "$status" in
        *Open*) return 0 ;;
    esac
    echo "iLok Cloud: opening for $ILOK_ACCOUNT in $pfx"
    env WINEPREFIX="$pfx" WINEDEBUG=-all "$w" "$tool" cloud --open --account "$ILOK_ACCOUNT" >/dev/null 2>&1 ||         echo "iLok Cloud: open failed (sign in once with iLok License Manager)"
}

start_ua_helper() {
    pfx="$1"
    helper="$pfx/drive_c/Program Files/Universal Audio/UAHelperService/uahelperservice.exe"
    [ -f "$helper" ] || return 0
    if pgrep -f 'uahelperservice\.exe' >/dev/null 2>&1; then
        return 0
    fi
    echo "UA helper: $pfx"
    setsid env WINEPREFIX="$pfx" WINEDEBUG=-all "$PATCHED/bin/wine" \
        "C:\\Program Files\\Universal Audio\\UAHelperService\\uahelperservice.exe" \
        >/dev/null 2>&1 </dev/null 9>&- &
}

# Read files into the page cache at low priority. This is what makes the first
# WebView2/plugin launch fast after a reboot.
preload() {
    [ -e "$1" ] || return 0
    if command -v ionice >/dev/null 2>&1; then
        nice -n 19 ionice -c3 find "$1" -type f -exec cat {} + >/dev/null 2>&1 9>&- &
    else
        nice -n 19 find "$1" -type f -exec cat {} + >/dev/null 2>&1 9>&- &
    fi
}

start_server "$HOME/.wine-slate"
start_pace "$HOME/.wine-slate"
start_ilok_cloud "$HOME/.wine-slate"
start_ua_helper "$HOME/.wine-slate"

start_server "$HOME/.wine"
start_pace "$HOME/.wine"

start_server "$HOME/.wine-bsa"
start_server "$HOME/.wine-eloy"

# Warm the heavy startup files. These run in the background.
preload "$HOME/.wine-slate/drive_c/Program Files (x86)/Microsoft/EdgeWebView"
preload "$HOME/.wine-slate/drive_c/Program Files/Common Files/VST3"
preload "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"
preload "$HOME/.wine-eloy/drive_c/Program Files/Common Files/VST3"

echo "warm-up started"
