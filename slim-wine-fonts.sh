#!/bin/sh
# slim-wine-fonts.sh — move large unused CJK font files out of a Wine prefix.
#
# Wine prefixes can accumulate hundreds of megabytes of CJK/emoji fonts from
# installers. Plugins still enumerate every installed font, which slows the
# first GUI open. This keeps the Latin fonts and moves only the large CJK sets
# to a backup directory. `--restore` puts them back.
#
# Usage:
#   ./slim-wine-fonts.sh [--prefix ~/.wine-eloy] [--dry-run]
#   ./slim-wine-fonts.sh --prefix ~/.wine-eloy --restore
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine-eloy}"
DRY=0
RESTORE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --dry-run) DRY=1 ;;
        --restore) RESTORE=1 ;;
        -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

FONTS="$PREFIX/drive_c/windows/Fonts"
BACKUP="$HOME/.local/share/plugin-disabled/wine-fonts/$(basename "$PREFIX")"
[ -d "$FONTS" ] || { echo "No font directory: $FONTS" >&2; exit 1; }

if [ "$RESTORE" -eq 1 ]; then
    [ -d "$BACKUP" ] || { echo "No backup: $BACKUP"; exit 0; }
    n=0
    for f in "$BACKUP"/*; do
        [ -e "$f" ] || continue
        if [ "$DRY" -eq 1 ]; then
            echo "would restore $(basename "$f")"
        else
            mv "$f" "$FONTS/"
        fi
        n=$((n + 1))
    done
    echo "Restored $n font files into $FONTS"
    exit 0
fi

# Large CJK/legacy font sets that audio plugin GUIs do not use. Latin fonts
# (Arial, Calibri, Cambria, Liberation, Tahoma, Times) are kept.
PATTERNS='sourcehansans* batang* gulim* dotum* gungsuh* baekmuk* nanum*
meiryo* msmincho* msgothic* simsun* simhei* mingliu* malgun* yoon*
wqy-* unifont* takao* ipam* ipag* ipagp* ipagui* vl-*gothic*
droidsansfallback* droidsansjapanese* noto*cjk* noto*sans*cjk*'

mkdir -p "$BACKUP"
total=0
count=0
for pat in $PATTERNS; do
    for f in "$FONTS"/$pat; do
        [ -f "$f" ] || continue
        base="$(basename "$f")"
        size="$(stat -c %s "$f" 2>/dev/null || echo 0)"
        if [ "$DRY" -eq 1 ]; then
            printf 'would move %8.1f MB  %s\n' "$(awk -v s="$size" 'BEGIN{print s/1048576}')" "$base"
        else
            mv "$f" "$BACKUP/"
        fi
        total=$((total + size))
        count=$((count + 1))
    done
done

printf '%s %d font files (%.1f MB); backup: %s\n' \
    "$([ "$DRY" -eq 1 ] && echo 'Would move' || echo 'Moved')" \
    "$count" "$(awk -v s="$total" 'BEGIN{print s/1048576}')" "$BACKUP"
[ "$DRY" -eq 1 ] || echo "Restore with: $0 --prefix $PREFIX --restore"
