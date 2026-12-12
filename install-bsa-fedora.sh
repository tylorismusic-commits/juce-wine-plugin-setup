#!/bin/sh
# One-command installer for the BSA Hub + BSA plugins on Fedora.
#
# Run this from the unpacked portable bundle:
#   ./install-bsa-fedora.sh
#
# It installs the patched Wine, creates ~/.wine-bsa, installs the repacked Hub,
# wires up yabridge/REAPER, and (optionally) the Wayland tray bridge.
# Then open the Hub, sign in, and click Install for each BSA product.
set -eu

BUNDLE_DIR="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.local/bin:$PATH"
PREFIX="${PREFIX:-$HOME/.wine-bsa}"
NO_DEPS=0
FORCE=0
TRAY=0
WITH_SESSION=0

while [ $# -gt 0 ]; do
    case "$1" in
        --no-deps) NO_DEPS=1 ;;
        --force) FORCE=1 ;;
        --tray) TRAY=1 ;;
        --with-session) WITH_SESSION=1 ;;
        --prefix) PREFIX="$2"; shift ;;
        -h|--help)
            echo "Usage: $0 [--no-deps] [--tray] [--with-session] [--prefix DIR] [--force]"
            exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

if [ -f /etc/fedora-release ]; then
    if [ "$NO_DEPS" -eq 0 ]; then
        echo "==> Installing Fedora packages"
        sudo dnf install -y wine winetricks curl tar xz zstd python3 openssl xdg-utils
        if ! command -v yabridgectl >/dev/null 2>&1; then
            echo "==> Installing prebuilt yabridge 5.1.1"
            mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
            curl -sSL -o /tmp/yabridge.tar.gz \
                "https://github.com/robbert-vdh/yabridge/releases/download/5.1.1/yabridge-5.1.1.tar.gz"
            tar -xzf /tmp/yabridge.tar.gz -C "$HOME/.local/share"
            chmod +x "$HOME/.local/share/yabridge/yabridgectl" \
                     "$HOME/.local/share/yabridge/"*.exe \
                     "$HOME/.local/share/yabridge/"*.exe.so 2>/dev/null || true
            ln -sf "$HOME/.local/share/yabridge/yabridgectl" "$HOME/.local/bin/yabridgectl"
            rm -f /tmp/yabridge.tar.gz
        fi
        if [ "$TRAY" -eq 1 ]; then
            sudo dnf install -y python3-xlib python3-dbus python3-gobject
        fi
    fi
elif [ "$FORCE" -eq 0 ]; then
    echo "This installer targets Fedora. Re-run with --force to try anyway." >&2
    exit 1
fi

[ -d "$BUNDLE_DIR/hub/Black Salt Audio Hub (Wine)" ] || {
    echo "Bundle is incomplete: missing hub/ directory." >&2
    exit 1
}

echo "==> Installing the patched Wine"
if [ ! -x "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" ]; then
    "$BUNDLE_DIR/install-wine-d2d.sh"
fi

echo "==> Creating $PREFIX with system Wine"
if [ ! -d "$PREFIX/drive_c" ]; then
    WINEPREFIX="$PREFIX" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u
fi
WINEPREFIX="$PREFIX" wineserver -k 2>/dev/null || true

if [ -x "$BUNDLE_DIR/install-browser-handler.sh" ]; then
    PREFIX="$PREFIX" "$BUNDLE_DIR/install-browser-handler.sh"
fi

WUSER="$(find "$PREFIX/drive_c/users" -maxdepth 1 -mindepth 1 -type d \
    -printf '%f\n' 2>/dev/null | grep -vx Public | head -n1)"
[ -n "$WUSER" ] || { echo "Could not find the Wine user in $PREFIX" >&2; exit 1; }

echo "==> Installing the repacked Hub"
DEST="$PREFIX/drive_c/users/$WUSER/AppData/Local/Programs"
mkdir -p "$DEST"
rm -rf "$DEST/Black Salt Audio Hub (Wine)"
cp -a "$BUNDLE_DIR/hub/Black Salt Audio Hub (Wine)" "$DEST/"

if [ "$WITH_SESSION" -eq 1 ] && [ -d "$BUNDLE_DIR/hub-session" ]; then
    echo "==> Copying Hub session/license data"
    for rel in Local/Black\ Salt\ Audio Roaming/Black\ Salt\ Audio \
               Roaming/Application\ Support/Black\ Salt\ Audio; do
        src="$BUNDLE_DIR/hub-session/$rel"
        [ -e "$src" ] || continue
        dst="$PREFIX/drive_c/users/$WUSER/AppData/$(dirname "$rel")"
        mkdir -p "$dst"
        cp -a "$src" "$dst/"
    done
fi

echo "==> Installing launchers"
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
cp -a "$BUNDLE_DIR/run-bsa-hub.sh" "$HOME/.local/bin/run-bsa-hub.sh"
cp -a "$BUNDLE_DIR/wine-prefix-router" "$HOME/.local/bin/wine-prefix-router"

# Keep the installer-patcher tools available after the bundle is deleted.
TOOLS="$HOME/.local/share/bsa-tools"
mkdir -p "$TOOLS"
for f in bsa-auto-install.sh patch-juce-software.py BSA-INSTALLERS.md; do
    [ -f "$BUNDLE_DIR/$f" ] && cp -a "$BUNDLE_DIR/$f" "$TOOLS/"
done
chmod +x "$TOOLS/bsa-auto-install.sh" 2>/dev/null || true
[ -f "$BUNDLE_DIR/bsa-sync.sh" ] && cp -a "$BUNDLE_DIR/bsa-sync.sh" "$HOME/.local/bin/bsa-sync"
chmod +x "$HOME/.local/bin/run-bsa-hub.sh" "$HOME/.local/bin/wine-prefix-router"
[ -f "$HOME/.local/bin/bsa-sync" ] && chmod +x "$HOME/.local/bin/bsa-sync"

if [ -f "$BUNDLE_DIR/black-salt-audio-hub.png" ]; then
    mkdir -p "$HOME/.local/share/icons/hicolor/256x256/apps"
    cp -a "$BUNDLE_DIR/black-salt-audio-hub.png" \
        "$HOME/.local/share/icons/hicolor/256x256/apps/black-salt-audio-hub.png"
fi

cat > "$HOME/.local/share/applications/black-salt-audio-hub.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Black Salt Audio Hub
Comment=Black Salt Audio Hub (patched-Wine prefix)
Exec=$HOME/.local/bin/run-bsa-hub.sh
Icon=black-salt-audio-hub
Terminal=false
Categories=AudioVideo;Audio;
StartupNotify=true
EOF

REAPER_BIN="$(command -v reaper 2>/dev/null || true)"
case "$REAPER_BIN" in
    */.local/bin/reaper) REAPER_BIN="" ;;
esac
for c in /usr/lib/REAPER/reaper /opt/REAPER/reaper /usr/bin/reaper; do
    [ -n "$REAPER_BIN" ] && break
    [ -x "$c" ] && REAPER_BIN="$c"
done
if [ -n "$REAPER_BIN" ]; then
    echo "==> Installing REAPER wrapper ($REAPER_BIN)"
    cat > "$HOME/.local/bin/reaper" <<EOF
#!/bin/sh
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "\$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="\$HOME/.local/bin/wine-prefix-router"
    unset WINESERVER
fi
exec "$REAPER_BIN" "\$@"
EOF
    chmod +x "$HOME/.local/bin/reaper"

    # Prefer a user-level desktop entry so the menu uses the wrapper.
    mkdir -p "$HOME/.local/share/applications"
    if [ -f /usr/share/applications/cockos-reaper.desktop ]; then
        sed "s|^Exec=.*|Exec=$HOME/.local/bin/reaper %F|" \
            /usr/share/applications/cockos-reaper.desktop \
            > "$HOME/.local/share/applications/cockos-reaper.desktop"
    fi
else
    echo "NOTE: REAPER not found; install it, then re-run this script." >&2
fi

if [ "$TRAY" -eq 1 ]; then
    echo "==> Installing the Wine tray bridge"
    if [ ! -x "$HOME/.local/bin/wine-sni-bridge.py" ]; then
        curl -sSL -o "$HOME/.local/bin/wine-sni-bridge.py" \
            "https://raw.githubusercontent.com/waliori/wine-sni-bridge/main/wine-sni-bridge.py"
        chmod +x "$HOME/.local/bin/wine-sni-bridge.py"
    fi
    mkdir -p "$HOME/.config/systemd/user"
    cp -a "$BUNDLE_DIR/wine-sni-bridge.service" "$HOME/.config/systemd/user/"
    systemctl --user daemon-reload || true
    systemctl --user enable --now wine-sni-bridge.service || true
fi

if [ -x "$BUNDLE_DIR/setup-daw-compat.sh" ]; then
    echo "==> Configuring other DAW launchers"
    "$BUNDLE_DIR/setup-daw-compat.sh" --quiet || true
fi

echo "==> Registering the VST3 directory with yabridgectl"
if command -v yabridgectl >/dev/null 2>&1; then
    if [ -x "$HOME/.local/share/yabridge/yabridgectl" ]; then
        yabridgectl set --path="$HOME/.local/share/yabridge" >/dev/null 2>&1 || true
    elif [ -f /usr/lib64/yabridge/libyabridge-chainloader-vst3.so ]; then
        yabridgectl set --path=/usr/lib64/yabridge >/dev/null 2>&1 || true
    elif [ -f /usr/lib/yabridge/libyabridge-chainloader-vst3.so ]; then
        yabridgectl set --path=/usr/lib/yabridge >/dev/null 2>&1 || true
    fi

    echo "  yabridgectl add (max 30s)"
    timeout 30 yabridgectl add \
        "$PREFIX/drive_c/Program Files/Common Files/VST3" || \
        echo "WARNING: yabridgectl add timed out/failed" >&2

    echo "  yabridgectl sync (max 120s)"
    timeout 120 yabridgectl sync || \
        echo "WARNING: yabridgectl sync timed out/failed; run 'yabridgectl sync' later" >&2
else
    echo "WARNING: yabridgectl not found; run yabridgectl add/sync manually." >&2
fi

echo
echo "Done."
echo "1. Launch the Hub:  $HOME/.local/bin/run-bsa-hub.sh"
echo "2. Sign in, then click Install for each BSA product."
echo "3. After installing, create the yabridge links:  yabridgectl sync"
echo "4. Launch REAPER from the desktop menu (or $HOME/.local/bin/reaper)."
echo
echo "The Hub and installs run in $PREFIX under the patched Wine."
echo
echo "If a product installer fails with -1073741819, see:"
echo "  $HOME/.local/share/bsa-tools/BSA-INSTALLERS.md"
echo "and run:"
echo "  $HOME/.local/share/bsa-tools/bsa-auto-install.sh"
