#!/bin/sh
# install-waves.sh — reproducible Waves Central setup in its own prefix.
#
# Waves Central is Electron + a bundled Python installer. It refuses to start
# under Wine unless PowerShell answers its version probe, so this also installs
# the compatibility shim from install-waves-powershell-shim.sh.
#
# Usage:
#   ./install-waves.sh --installer "/path/to/Install_Waves_Central.exe"
#   ./install-waves.sh --installer ... --silent
#   ./install-waves.sh --skip-install          # already installed
#
# Run Waves Central afterward, sign in, then use Licenses -> Disconnected
# Devices to move/recover old-machine licenses.
set -eu

PREFIX="${WAVES_PREFIX:-$HOME/.wine-waves}"
INSTALLER=""
SILENT=0
LAUNCH=1
while [ $# -gt 0 ]; do
    case "$1" in
        --installer) INSTALLER="${2:?--installer needs a path}"; shift ;;
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --silent) SILENT=1 ;;
        --no-launch) LAUNCH=0 ;;
        --skip-install) INSTALLER="" ;;
        -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UA="$(find "$PREFIX/drive_c/Program Files" -maxdepth 4 -iname 'Waves Central.exe' 2>/dev/null | head -n1)"
VST3="$PREFIX/drive_c/Program Files/Common Files/VST3"

if [ ! -d "$PREFIX/drive_c" ]; then
    echo "==> Creating $PREFIX"
    env WINEPREFIX="$PREFIX" WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml=' wineboot -u
fi

if [ -n "$INSTALLER" ]; then
    [ -f "$INSTALLER" ] || { echo "installer not found: $INSTALLER" >&2; exit 1; }
    echo "==> Installing Waves Central"
    echo "WAITING: click through the Waves Central installer."
    if [ "$SILENT" -eq 1 ]; then
        env WINEPREFIX="$PREFIX" WINEDEBUG=-all wine "$(WINEPREFIX="$PREFIX" winepath -w "$INSTALLER")" /S
    else
        env WINEPREFIX="$PREFIX" WINEDEBUG=-all wine "$(WINEPREFIX="$PREFIX" winepath -w "$INSTALLER")"
    fi
fi

[ -f "$UA" ] || { echo "Waves Central not found at $UA" >&2; exit 1; }

echo "==> Installing the PowerShell compatibility shim"
if [ -x "$SCRIPT_DIR/install-waves-powershell-shim.sh" ]; then
    "$SCRIPT_DIR/install-waves-powershell-shim.sh" --prefix "$PREFIX"
else
    echo "WARNING: install-waves-powershell-shim.sh not found" >&2
fi

if command -v yabridgectl >/dev/null 2>&1; then
    echo "==> Registering the Waves VST3 folder"
    yabridgectl add "$VST3" 2>/dev/null || true
    yabridgectl sync || true
fi

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
cat > "$HOME/.local/bin/waves-central" <<EOF
#!/bin/sh
export WINEPREFIX="\${WAVES_PREFIX:-$PREFIX}"
export WINEDEBUG="\${WINEDEBUG:--all}"
wine "C:\\\\Program Files\\\\Waves Central\\\\Waves Central.exe" --no-sandbox "\$@"
rc=\$?
# A Waves update can install a new WaveShell; refresh yabridge after closing.
if command -v yabridgectl >/dev/null 2>&1; then
    yabridgectl add "$PREFIX/drive_c/Program Files/Common Files/VST3" 2>/dev/null || true
    yabridgectl sync --prune >/dev/null 2>&1 || true
fi
exit \$rc
EOF
chmod +x "$HOME/.local/bin/waves-central"
cat > "$HOME/.local/share/applications/waves-central.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Waves Central
Comment=Waves plugin manager and licenses
Exec=$HOME/.local/bin/waves-central
Icon=wine
Terminal=false
Categories=AudioVideo;
StartupNotify=true
StartupWMClass=waves central.exe
EOF
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi
for k in kbuildsycoca6 kbuildsycoca5; do
    command -v "$k" >/dev/null 2>&1 && { "$k" >/dev/null 2>&1 || true; break; }
done

if [ "$LAUNCH" -eq 1 ]; then
    echo "==> Launching Waves Central"
    setsid "$HOME/.local/bin/waves-central" >/tmp/waves-central.log 2>&1 </dev/null &
fi

cat <<EOF

Waves Central prefix: $PREFIX
Launcher:             $HOME/.local/bin/waves-central
VST3:                 $VST3
PowerShell shim:      $PREFIX/drive_c/windows/system32/WindowsPowerShell/v1.0/powershell.exe

Next:
  1. Sign in to Waves Central.
  2. Install products under Install Products.
  3. Licenses -> Disconnected Devices to move/recover licenses from an old Mac.
     If the old computer still works, deactivate there first (no yearly limit).
  4. In REAPER, search for the individual Waves names, for example
     "Magma Lil Tube Stereo (Waves)" or "VComp Mono (Waves)".
     WaveShell exposes them as separate plugins after yabridgectl sync.

See WAVES.md for the full notes.
EOF
