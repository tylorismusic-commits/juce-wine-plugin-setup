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
app="$(xdg-settings get default-web-browser 2>/dev/null || true)"
app="${app%.desktop}"
if [ -n "$app" ] && command -v flatpak >/dev/null 2>&1 && flatpak info "$app" >/dev/null 2>&1; then
    exec flatpak run "$app" --new-tab "$url"
fi
if command -v xdg-open >/dev/null 2>&1; then
    exec xdg-open "$url"
fi
exec gio open "$url"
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
