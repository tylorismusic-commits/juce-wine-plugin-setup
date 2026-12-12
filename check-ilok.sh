#!/bin/sh
# check-ilok.sh — diagnose iLok/PACE plugins that hang or fail to scan under Wine.
#
# It reports:
#   - where each plugin link points (which Wine prefix)
#   - the PACE background service state per prefix
#   - duplicate/stray Wine services started by the wrong Wine build
#   - leftover yabridge host processes
#
# Usage: ./check-ilok.sh [PluginName]
set -u

PAT="${1:-}"
PATCHED="$HOME/.local/share/wine-d2d1-dcomp"
say() { printf '%s\n' "$*"; }
hr() { say "------------------------------------------------------------"; }

say "== iLok / PACE diagnostics =="
say "system wine: $(wine --version 2>/dev/null || echo missing)"
say "patched wine: $([ -x "$PATCHED/bin/wine" ] && "$PATCHED/bin/wine" --version 2>/dev/null || echo missing)"

hr
say "Plugin links (yabridge)"
for root in "$HOME/.vst3/yabridge" "$HOME/.vst/yabridge"; do
    [ -d "$root" ] || continue
    find "$root" -maxdepth 3 \( -name '*.vst3' -o -name '*.dll' \) 2>/dev/null |
    while IFS= read -r f; do
        case "$f" in
            *"$PAT"*) ;;
            *) [ -n "$PAT" ] && continue ;;
        esac
        if [ -d "$f" ]; then
            t="$(find "$f/Contents" -type f -name '*.vst3' 2>/dev/null | head -n1)"
        else
            t="$f"
        fi
        [ -n "${t:-}" ] || continue
        # Resolve the wine-side file through the portable link target.
        real="$(readlink -f "$t" 2>/dev/null || echo "$t")"
        printf '%s\n    -> %s\n' "$f" "$real"
    done
done

hr
say "PACE service (per running prefix)"
for p in $(pgrep -f 'LDSvc\.exe' 2>/dev/null); do
    [ "$p" = "$$" ] && continue
    pre="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^WINEPREFIX=//p')"
    exe="$(readlink "/proc/$p/exe" 2>/dev/null)"
    say "pid $p  prefix=${pre:-<default ~/.wine>}  wine=$exe"
    case "$exe" in
        "$PATCHED"/*)
            if [ "${pre:-}" != "$HOME/.wine-bsa" ]; then
                say "  !! PATCHED Wine is serving the wrong prefix."
                say "     This starts a second PACE service and makes iLok hang."
                say "     Kill this pid, then rerun wineboot for the real prefix."
            fi
            ;;
    esac
done
[ -z "$(pgrep -f 'LDSvc\.exe' 2>/dev/null | grep -v "$$")" ] && say "no LDSvc process running"

hr
say "services.exe per prefix"
for p in $(pgrep -f 'C:\\windows\\system32\\services\.exe' 2>/dev/null); do
    [ "$p" = "$$" ] && continue
    pre="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^WINEPREFIX=//p')"
    exe="$(readlink "/proc/$p/exe" 2>/dev/null)"
    say "pid $p  prefix=${pre:-<default ~/.wine>}  wine=$exe"
done

hr
say "Stale yabridge hosts: $(pgrep -fc 'yabridge-host\.exe' 2>/dev/null || echo 0)"
say "If this is large, close the DAW and run: WINEPREFIX=~/.wine wineserver -k"

hr
say "Fix for a duplicate PACE service in ~/.wine:"
say "  WINEPREFIX=~/.wine wineserver -k"
say "  WINEPREFIX=~/.wine wineboot -u"
say "Then start iLok License Manager and load the plugin once."
say "Also ensure wine-prefix-router exports WINEPREFIX=.wine-bsa for BSA paths."
