#!/bin/sh
# check-ilok.sh — diagnose iLok/PACE plugins that hang or fail to scan under Wine.
#
# Usage: ./check-ilok.sh [PluginName]
#
# Reports: plugin prefix, PACE version, PACE service per prefix, stray
# patched-Wine services, Bonjour status, and the licenses visible to iLok.
set -u

PAT="${1:-}"
PATCHED="$HOME/.local/share/wine-d2d1-dcomp"
PREFIX="${WINEPREFIX:-$HOME/.wine}"
# .wine-slate and .wine-bsa must use the patched Wine build, not system Wine.
WINE_BIN="wine"
case "${PREFIX%/}" in
    "$HOME/.wine-slate"|"$HOME/.wine-bsa")
        [ -x "$PATCHED/bin/wine" ] && WINE_BIN="$PATCHED/bin/wine" ;;
esac
say() { printf '%s\n' "$*"; }
hr() { say "------------------------------------------------------------"; }

say "== iLok / PACE diagnostics =="
say "prefix:       ${PREFIX}"
say "wine used:    $($WINE_BIN --version 2>/dev/null || echo missing) ($WINE_BIN)"
say "patched wine: $([ -x "$PATCHED/bin/wine" ] && "$PATCHED/bin/wine" --version 2>/dev/null || echo missing)"

ILOK="$PREFIX/drive_c/Program Files (x86)/iLok License Manager"
ILOKTOOL="$ILOK/iloktool.exe"
if [ -f "$ILOKTOOL" ]; then
    say "PACE:         $(WINEPREFIX="$PREFIX" timeout 15 "$WINE_BIN" "$ILOKTOOL" -V </dev/null 2>/dev/null | head -n1)"
else
    say "PACE:         iLok License Manager not installed in $PREFIX"
fi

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
        real="$(readlink -f "$f" 2>/dev/null || echo "$f")"
        printf '%s\n    -> %s\n' "$f" "$real"
    done
done

hr
say "PACE service / stray Wine services"
for p in $(pgrep -f 'LDSvc\.exe' 2>/dev/null); do
    [ "$p" = "$$" ] && continue
    pre="$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^WINEPREFIX=//p')"
    exe="$(readlink "/proc/$p/exe" 2>/dev/null)"
    say "pid $p  prefix=${pre:-<default ~/.wine>}  wine=$exe"
    case "$exe" in
        "$PATCHED"/*)
            case "${pre%/}" in
                "$HOME/.wine-bsa"|"$HOME/.wine-slate") ;;
                *)
                    say "  !! PATCHED Wine is serving an unexpected prefix."
                    say "     Allowed: ~/.wine-bsa and ~/.wine-slate."
                    say "     Kill this pid, then wineserver -k / wineboot -u for the real prefix."
                    ;;
            esac
            ;;
    esac
done

hr
say "Filesystem attributes"
ATTR_BAD=0
for d in "$PREFIX/drive_c/users/$USER/AppData/Local" "$PREFIX/drive_c/ProgramData"; do
    [ -d "$d" ] || continue
    a="$(lsattr -d "$d" 2>/dev/null | awk '{print $1}')"
    case "$a" in
        *[ai]*)
            ATTR_BAD=1
            say "!! $d has attribute '$a' (append-only/immutable)."
            say "   PACE and installers cannot rename/delete files. Fix with:"
            say "   sudo chattr -a \"$d\"   # or -i for immutable"
            ;;
    esac
done
[ "$ATTR_BAD" -eq 0 ] && say "ok (no append-only/immutable dirs in the usual paths)"

hr
say "Bonjour"
if [ -f "$PREFIX/drive_c/Program Files/Bonjour/mDNSResponder.exe" ]; then
    say "installed:    yes"
    if pgrep -f 'mDNSResponder\.exe' >/dev/null 2>&1; then
        say "running:      yes"
    else
        say "running:      no"
    fi
else
    say "installed:    no (PACE local licenses can still work; iLok Cloud will not)"
fi

hr
say "Licenses visible to this prefix"
if [ -f "$ILOKTOOL" ]; then
    OUT="$(WINEPREFIX="$PREFIX" timeout 35 "$WINE_BIN" "$ILOKTOOL" auths </dev/null 2>&1)"
    RC=$?
    if [ "$RC" -ne 0 ] || { ! printf '%s' "$OUT" | grep -q 'AuthChain\|eInvalidDatabaseMachineBindings\|Number of'; }; then
        say "!! PACE daemon did not respond (timeout/exit $RC)."
        say "   See PACE-ILOK.md: install the current License Support, then open"
        say "   iLok License Manager once to rebuild the bindings."
    fi
    if printf '%s' "$OUT" | grep -q 'eInvalidDatabaseMachineBindings'; then
        say "!! PACE says the local database needs repair."
        say "   Open iLok License Manager in this prefix and wait for 'Operation in progress'."
    fi
    CLOUD="$(WINEPREFIX="$PREFIX" timeout 20 "$WINE_BIN" "$ILOKTOOL" cloud --status </dev/null 2>&1 | tail -n1)"
    say "iLok Cloud:   ${CLOUD:-unknown}"
    if printf '%s' "$CLOUD" | grep -qi 'closed'; then
        say "!! Cloud session is closed. Cloud licenses (often Slate/JST) will not"
        say "   appear in auths and the plugin will hang. Open it with:"
        say "   WINEPREFIX=\"$PREFIX\" $WINE_BIN \"$ILOKTOOL\" cloud --open --account ID --password PASS"
    fi
    N="$(printf '%s\n' "$OUT" | grep -c '^[[:space:]]*authId')"
    say "auth entries: $N"
    printf '%s\n' "$OUT" | sed -n 's/.*authId *= *//p' | sed 's/^/  /' | head -40
    if [ "$N" -eq 0 ]; then
        say "!! No licenses. An unlicensed PACE plugin will hang while it tries to"
        say "   open an authorization dialog. Activate the product in iLok License"
        say "   Manager; this is not a yabridge/router problem."
    fi
    if [ -n "$PAT" ] && ! printf '%s' "$OUT" | grep -qi "$PAT"; then
        say "!! '$PAT' is not in the license list. Expect it to hang/fail until activated."
    fi
else
    say "iLok License Manager not installed; skipping."
fi

hr
N_HOSTS="$(pgrep -fc 'yabridge-host\.exe' 2>/dev/null || true)"
say "Stale yabridge hosts: ${N_HOSTS:-0}"
say "If this is large, close the DAW and run: WINEPREFIX=\"$PREFIX\" wineserver -k"

hr
say "See PACE-ILOK.md for the full repair procedure."
