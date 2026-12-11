#!/bin/sh
# Restore font registrations that a Wine prefix upgrade can drop.
# Symptom: Avalonia apps (BSA Hub) render text with missing glyphs.
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine-eloy}"
export WINEPREFIX="$PREFIX"

add() {
    WINEDEBUG=-all wine reg add \
        "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
        /v "$1" /t REG_SZ /d "$2" /f >/dev/null
}

add "Arial (TrueType)"           "C:\\windows\\Fonts\\arial.ttf"
add "Courier New (TrueType)"     "C:\\windows\\Fonts\\cour.ttf"
add "Tahoma (TrueType)"          "C:\\windows\\Fonts\\tahoma.ttf"
add "Tahoma Bold (TrueType)"     "C:\\windows\\Fonts\\tahomabd.ttf"
add "Times New Roman (TrueType)" "C:\\windows\\Fonts\\times.ttf"
add "Webdings (TrueType)"        "C:\\windows\\Fonts\\webdings.ttf"

echo "Font registrations restored in $PREFIX"
