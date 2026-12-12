#!/bin/sh
# Install .tgz files captured by uad-capture.sh into the Wine prefix.
# Extracts VST3 bundles and algo.bundle/gui.bundle into the paths UA Connect
# expects. UA Connect's own extractor is missing under Wine.
set -eu
SRC="${1:-/tmp/ua-capture}"
if [ -n "${WINEPREFIX:-}" ]; then UAD_PREFIX="$WINEPREFIX"
elif [ -d "$HOME/.wine-slate/drive_c" ]; then UAD_PREFIX="$HOME/.wine-slate"
else UAD_PREFIX="$HOME/.wine"; fi
W="$UAD_PREFIX/drive_c"
VST3="$W/Program Files/Common Files/VST3"
PLUGROOT="$W/Program Files/Common Files/Universal Audio/Plug-Ins"
[ -d "$SRC" ] || { echo "No capture dir: $SRC" >&2; exit 1; }
mkdir -p "$VST3" "$PLUGROOT"
if [ -f "$SRC" ]; then
    FILES=$(printf '%s\n' "$SRC")
else
    FILES=$(find "$SRC" -name '*.tgz' 2>/dev/null)
fi
printf '%s\n' "$FILES" | while IFS= read -r f; do
    [ -n "$f" ] || continue
    plugin=$(printf '%s\n' "$f" | sed -n 's#.*/\(uaudio_[^/]*\)/components/.*#\1#p')
    [ -n "$plugin" ] || continue
    T=$(mktemp -d)
    tar -xzf "$f" -C "$T" 2>/dev/null || { rm -rf "$T"; continue; }
    for top in "$T"/*; do
        [ -e "$top" ] || continue
        name=$(basename "$top")
        case "$name" in
            *.vst3)
                target="$VST3/$name"
                if [ -e "$target" ]; then
                    bk="$HOME/.local/share/plugin-disabled/uad-pre"
                    mkdir -p "$bk"
                    mv "$target" "$bk/$(basename "$target").$(date +%s)"
                fi
                cp -a "$top" "$target"
                echo "VST3:       $name"
                ;;
            algo.bundle|gui.bundle)
                dest="$PLUGROOT/$plugin.lunacomponent"
                mkdir -p "$dest"
                rm -rf "$dest/$name"
                cp -a "$top" "$dest/$name"
                echo "component:  $name -> $plugin"
                ;;
        esac
    done
    rm -rf "$T"
done
