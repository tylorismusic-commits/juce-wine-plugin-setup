#!/bin/sh
# Prepare a Fedora prefix for Eloy Drums (JUCE 9, system Wine + DXVK 2.7.1).
#
# Usage:
#   ./install-eloy-fedora.sh [--no-deps] [--force]
#
# This does not install Eloy itself. After it finishes, run the Eloy installer
# from your Bogren account and let it download the CasaGrande content.
set -eu

PREFIX="${ELOY_PREFIX:-$HOME/.wine-eloy}"
NO_DEPS=0
FORCE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --no-deps) NO_DEPS=1 ;;
        --force) FORCE=1 ;;
        -h|--help)
            echo "Usage: $0 [--no-deps] [--force]"
            exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

export PATH="$HOME/.local/bin:$PATH"

if [ -f /etc/fedora-release ]; then
    if [ "$NO_DEPS" -eq 0 ]; then
        echo "==> Installing Fedora packages"
        sudo dnf install -y wine winetricks cabextract p7zip curl tar xz zstd \
            python3 openssl xdg-utils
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
    fi
elif [ "$FORCE" -eq 0 ]; then
    echo "This installer targets Fedora. Re-run with --force to try anyway." >&2
    exit 1
fi

echo "==> Creating $PREFIX with system Wine"
if [ ! -d "$PREFIX/drive_c" ]; then
    WINEPREFIX="$PREFIX" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u
fi
WINEPREFIX="$PREFIX" wineserver -k 2>/dev/null || true

echo "==> Installing DXVK 2.7.1 + VC runtime"
WINEPREFIX="$PREFIX" winetricks -q dxvk2071 vcrun2022

echo "==> Installing Wine browser redirect"
HANDLER="$HOME/.local/share/juce-wine-tools/open-url"
mkdir -p "$(dirname "$HANDLER")"
cat > "$HANDLER" <<'SH'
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
chmod +x "$HANDLER"
WINEPREFIX="$PREFIX" WINEDEBUG=-all wine reg add \
    "HKCU\\Software\\Wine\\WineBrowser" /v Browsers /t REG_SZ \
    /d "/bin/sh $HANDLER" /f >/dev/null

if command -v yabridgectl >/dev/null 2>&1; then
    [ -x "$HOME/.local/share/yabridge/yabridgectl" ] && \
        yabridgectl set --path="$HOME/.local/share/yabridge" >/dev/null 2>&1 || true
    timeout 30 yabridgectl add \
        "$PREFIX/drive_c/Program Files/Common Files/VST3" 2>/dev/null || true
    timeout 120 yabridgectl sync || true
fi

echo
echo "Prefix ready: $PREFIX"
echo
echo "Now run the Eloy Drums installer from your Bogren account:"
echo
echo "  WINEPREFIX=\"$PREFIX\" \\"
echo "  DXVK_CONFIG=\"dxgi.enableDummyCompositionSwapchain = True\" \\"
echo "  wine /path/to/EloyDrumsInstaller.exe"
echo
echo "Then let it download the CasaGrande content, run 'yabridgectl sync',"
echo "and launch REAPER with ~/.local/bin/reaper."
echo
echo "Do NOT apply patch-juce-software.py to Eloy; it is JUCE 9."
