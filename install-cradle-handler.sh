#!/bin/sh
# install-cradle-handler.sh — make app.cradle:// links open Cradle Hub under Wine.
#
# Cradle Hub signs in through the browser. The browser returns to
# app.cradle://... and that only works if Linux has a handler for the scheme.
# This writes a small launcher, registers it with xdg-mime, and points it at
# the Cradle Hub inside your Wine prefix.
#
# Usage:
#   ./install-cradle-handler.sh [--prefix ~/.wine] [--wine /usr/bin/wine]
#
# GGD instruments use the same Cradle Hub sign-in, so this fixes GGD too.
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine}"
WINE_BIN="${WINE:-wine}"
DRY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --wine)   WINE_BIN="${2:?--wine needs a path}"; shift ;;
        --dry-run) DRY=1 ;;
        -h|--help)
            sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

BIN="$HOME/.local/bin"
APPS="$HOME/.local/share/applications"
HANDLER="$BIN/cradlehub-handler"
DESKTOP="$APPS/cradlehub-handler.desktop"

mkdir -p "$BIN" "$APPS"

if [ "$DRY" -eq 1 ]; then
    echo "would write $HANDLER"
    echo "would write $DESKTOP"
    echo "would register x-scheme-handler/app.cradle and x-scheme-handler/cradle"
    exit 0
fi

cat > "$HANDLER" <<'SH'
#!/bin/sh
# Receives app.cradle://... (or cradle://...) from the browser.
set -u
PREFIX="${CRADLE_WINEPREFIX:-$HOME/.wine}"
WINE_BIN="${CRADLE_WINE:-wine}"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/cradle-hub-handler.log"
mkdir -p "$(dirname "$LOG")"

url="${1:-}"
[ -n "$url" ] || exit 0
printf '%s %s\n' "$(date -Is)" "$url" >>"$LOG"

# Wine may be started with a stripped environment. Restore the session basics.
: "${XDG_RUNTIME_DIR:=/run/user/$(id -u)}"
export XDG_RUNTIME_DIR
if [ -z "${DISPLAY:-}" ]; then
    for s in /tmp/.X11-unix/X*; do
        [ -S "$s" ] && export DISPLAY=":${s##*X}" && break
    done
fi
if [ -z "${WAYLAND_DISPLAY:-}" ]; then
    for s in "$XDG_RUNTIME_DIR"/wayland-*; do
        [ -S "$s" ] && export WAYLAND_DISPLAY="${s##*/}" && break
    done
fi
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "$XDG_RUNTIME_DIR/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
fi

HUB="C:\\Program Files\\Cradle\\Cradle Hub.exe"
if [ ! -f "$PREFIX/drive_c/Program Files/Cradle/Cradle Hub.exe" ]; then
    printf 'Cradle Hub not found in %s\n' "$PREFIX" >>"$LOG"
    command -v notify-send >/dev/null 2>&1 && \
        notify-send -a "Cradle Hub" "Cradle Hub is not installed in $PREFIX" || true
    exit 1
fi

# Single-instance apps usually forward the URL to the running window.
setsid env WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE_BIN" "$HUB" "$url" \
    >>"$LOG" 2>&1 </dev/null &
exit 0
SH
chmod +x "$HANDLER"

cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=Cradle Hub URL Handler
Comment=Open app.cradle:// sign-in links in Cradle Hub under Wine
Exec=$HANDLER %u
Terminal=false
NoDisplay=true
MimeType=x-scheme-handler/app.cradle;x-scheme-handler/cradle;
EOF

# Keep the prefix and Wine build in the launcher without exposing them in the
# .desktop file (the handler reads these environment defaults).
if [ "$PREFIX" != "$HOME/.wine" ] || [ "$WINE_BIN" != "wine" ]; then
    sed -i "s#^PREFIX=.*#PREFIX=\"\${CRADLE_WINEPREFIX:-$PREFIX}\"#" "$HANDLER"
    sed -i "s#^WINE_BIN=.*#WINE_BIN=\"\${CRADLE_WINE:-$WINE_BIN}\"#" "$HANDLER"
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPS" >/dev/null 2>&1 || true
fi
if command -v xdg-mime >/dev/null 2>&1; then
    xdg-mime default cradlehub-handler.desktop x-scheme-handler/app.cradle || true
    xdg-mime default cradlehub-handler.desktop x-scheme-handler/cradle || true
fi

echo "Cradle Hub URL handler installed."
echo "  handler: $HANDLER"
echo "  desktop: $DESKTOP"
echo "  prefix:  $PREFIX"
echo
echo "Test it with:  xdg-open 'app.cradle://auth?test=1'"
echo "Then open Cradle Hub, sign in, and retry the GGD/Cradle download."
