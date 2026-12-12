#!/bin/sh
# Make Wine open http(s) URLs in the Linux browser (needed for Hub/plugin login).
# Uses HKCU\Software\Wine\WineBrowser\Browsers, which winebrowser honors.
set -eu

PREFIX="${PREFIX:-${WINEPREFIX:-${1:-$HOME/.wine-bsa}}}"
URL_HANDLER="$HOME/.local/share/juce-wine-tools/open-url"
mkdir -p "$(dirname "$URL_HANDLER")"

cat > "$URL_HANDLER" <<'SH'
#!/bin/sh
url="$1"
log="$HOME/.local/share/juce-wine-tools/urls.log"
mkdir -p "$(dirname "$log")"
printf '%s %s\n' "$(date -Is)" "$url" >> "$log"
# Wine can launch this with a stripped environment; restore session basics.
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

if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Wine plugin" "Opening activation page" "$url" >/dev/null 2>&1 &
fi

app="$(xdg-settings get default-web-browser 2>/dev/null || true)"
app="${app%.desktop}"
if [ -n "$app" ] && command -v flatpak >/dev/null 2>&1 && flatpak info "$app" >/dev/null 2>&1; then
    if flatpak run "$app" --new-window "$url" >>"$log" 2>&1; then
        exit 0
    fi
fi
if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$url" >>"$log" 2>&1 && exit 0
fi
if command -v gio >/dev/null 2>&1; then
    gio open "$url" >>"$log" 2>&1 && exit 0
fi
exit 1

SH
chmod +x "$URL_HANDLER"

WINE="wine"
if [ "$PREFIX" = "$HOME/.wine-bsa" ] && \
   [ -x "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" ]; then
    WINE="$HOME/.local/share/wine-d2d1-dcomp/bin/wine"
    unset WINESERVER
fi

WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE" reg add \
    "HKCU\\Software\\Wine\\WineBrowser" /v Browsers /t REG_SZ \
    /d "/bin/sh $URL_HANDLER" /f >/dev/null
echo "Wine browser handler -> /bin/sh $URL_HANDLER"
