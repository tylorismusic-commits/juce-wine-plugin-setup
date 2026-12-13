#!/bin/sh
# uninstall-waves.sh — deactivate Waves licenses, then remove Waves leftovers.
#
# Waves licenses are device-based. Deleting the prefix while licenses are still
# active leaves them tied to a ghost device. This helper refuses to continue
# until you deactivate the device in Waves Central (or pass --force).
#
# Usage:
#   ./uninstall-waves.sh --dry-run
#   ./uninstall-waves.sh                 # move prefix/files to a backup
#   ./uninstall-waves.sh --purge         # delete everything
#   ./uninstall-waves.sh --force --purge # skip the deactivation prompt
set -eu

PREFIX="${WAVES_PREFIX:-$HOME/.wine-waves}"
DRY=0
PURGE=0
FORCE=0
YES=0
while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --dry-run) DRY=1 ;;
        --purge) PURGE=1 ;;
        --force) FORCE=1 ;;
        --yes|-y) YES=1 ;;
        -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

say() { printf '\n== %s ==\n' "$*"; }
run() { if [ "$DRY" -eq 1 ]; then printf '  would: %s\n' "$*"; else "$@"; fi; }

UA="$PREFIX/drive_c/Program Files/Waves Central/Waves Central.exe"
WLE="$(find "$PREFIX/drive_c/ProgramData/Waves Audio/Modules/WavesLicenseEngine.bundle" \
    -path '*/Win64/exec/wle.exe' 2>/dev/null | head -n1)"
VST3="$PREFIX/drive_c/Program Files/Common Files/VST3"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.local/share/plugin-disabled/waves-uninstall-$STAMP"

say "Waves uninstall"
echo "Prefix: $PREFIX"
if [ ! -d "$PREFIX/drive_c" ]; then
    echo "No Waves prefix at $PREFIX. Cleaning launchers/links only."
fi

# ---------------------------------------------------------------- licenses
if [ "$FORCE" -eq 0 ] && [ -f "$UA" ]; then
    say "Licenses must be deactivated first"
    echo "Waves licenses are tied to this device. In Waves Central:"
    echo "  1. Licenses -> Connected Devices"
    echo "  2. Select this computer"
    echo "  3. Click Deactivate and wait until it shows no licenses"
    echo
    if [ "$DRY" -eq 1 ]; then
        echo "Dry run: would wait for you to deactivate."
    elif [ -t 0 ]; then
        if [ -x "$HOME/.local/bin/waves-central" ]; then
            setsid "$HOME/.local/bin/waves-central" >/tmp/waves-central.log 2>&1 </dev/null &
        else
            setsid env WINEPREFIX="$PREFIX" WINEDEBUG=-all \
                wine "C:\\Program Files\\Waves Central\\Waves Central.exe" --no-sandbox \
                >/tmp/waves-central.log 2>&1 </dev/null &
        fi
        echo "WAITING: deactivate this device in Waves Central."
        printf 'Press Enter after the device shows no licenses: '
        IFS= read -r _
    else
        echo "No terminal for the deactivation step." >&2
        echo "Run interactively, or deactivate first and rerun with --force." >&2
        exit 1
    fi

    if [ -n "$WLE" ]; then
        echo
        echo "Licenses still visible in this prefix:"
        env WINEPREFIX="$PREFIX" WINEDEBUG=-all timeout 20 wine "$WLE" licenses 2>/dev/null | head -20 || true
        echo
        if [ "$DRY" -eq 0 ] && [ "$FORCE" -eq 0 ]; then
            if [ ! -t 0 ]; then
                echo "Licenses are still listed. Deactivate them, or rerun with --force." >&2
                exit 1
            fi
            printf 'Continue if those are only demos/unlicensed? [y/N]: '
            IFS= read -r ans
            case "${ans:-}" in y|Y|yes|YES) ;; *) echo "Stopped. No files removed."; exit 1 ;; esac
        fi
    fi
fi

# ---------------------------------------------------------------- processes
say "Stopping Waves processes"
if [ -d "$PREFIX/drive_c" ]; then
    run env WINEPREFIX="$PREFIX" wineserver -k 2>/dev/null || true
fi

# --------------------------------------------------------------- yabridge
say "Removing yabridge links"
if command -v yabridgectl >/dev/null 2>&1; then
    run yabridgectl rm "$VST3" 2>/dev/null || true
    run yabridgectl sync --prune 2>/dev/null || true
fi
run rm -f "$HOME/.vst3/yabridge"/WaveShell*.vst3
run rm -f "$HOME/.vst/yabridge"/WaveShell*.so
run rm -f "$HOME/.vst/yabridge"/WaveShell*.dll

# ---------------------------------------------------------------- launchers
say "Removing launchers and menu entries"
for f in \
    "$HOME/.local/bin/waves-central" \
    "$HOME/.local/share/applications/waves-central.desktop" \
    "$HOME/Desktop/Waves Central.desktop" \
    "$HOME/.config/menus/applications-merged/wine-Programs-Waves Central.menu" \
    "$HOME/.local/share/applications/wine/Programs/Waves Central.desktop"; do
    [ -e "$f" ] && run rm -f "$f"
done
run find "$HOME/.local/share/icons" -type f -iname '*Waves Central*' -delete
run find "$HOME/.local/share/applications/wine/Programs" -maxdepth 2 -type f \
    -iname '*Waves Central*.desktop' -delete 2>/dev/null || true
if command -v update-desktop-database >/dev/null 2>&1 && [ "$DRY" -eq 0 ]; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi
for k in kbuildsycoca6 kbuildsycoca5; do
    command -v "$k" >/dev/null 2>&1 && [ "$DRY" -eq 0 ] && { "$k" >/dev/null 2>&1 || true; break; }
done

# ---------------------------------------------------------------- REAPER cache
say "Cleaning REAPER plug-in cache"
if pgrep -x reaper >/dev/null 2>&1; then
    echo "REAPER is open. Close it and run:"
    echo "  python3 $(dirname "$0")/clean-reaper-plugin-cache.py"
else
    if [ -x "$(dirname "$0")/clean-reaper-plugin-cache.py" ]; then
        if [ "$DRY" -eq 1 ]; then
            echo "  would: python3 $(dirname "$0")/clean-reaper-plugin-cache.py"
        else
            python3 "$(dirname "$0")/clean-reaper-plugin-cache.py" >/dev/null 2>&1 || true
        fi
    fi
fi

# ---------------------------------------------------------------- prefix
say "Removing the Waves prefix and leftovers"
if [ "$PURGE" -eq 1 ]; then
    [ -d "$PREFIX/drive_c" ] && run rm -rf "$PREFIX"
    echo "Purged $PREFIX"
else
    if [ -d "$PREFIX/drive_c" ] && [ "$DRY" -eq 0 ]; then
        mkdir -p "$BACKUP"
        mv "$PREFIX" "$BACKUP/prefix"
        echo "Moved prefix to $BACKUP/prefix"
    elif [ "$DRY" -eq 1 ]; then
        echo "  would move $PREFIX to $BACKUP/prefix"
    fi
fi

cat <<EOF

Done.
- Licenses: deactivate in Waves Central before deleting the prefix.
- yabridge links and launchers removed.
- REAPER cache cleaned if REAPER was closed.
$([ "$PURGE" -eq 0 ] && echo "- Backup: $BACKUP" )
$([ "$PURGE" -eq 0 ] && echo "  Delete it later with: rm -rf '$BACKUP'" )
EOF
