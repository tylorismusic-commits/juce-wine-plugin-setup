#!/usr/bin/env bash
# setup-juce-wine-plugins.sh
#
# Prepare or repair a Wine prefix for JUCE 8/9 Windows VST3 plugins whose GUIs
# appear as a white/blank box under Wine.  The usual cause is JUCE's Direct2D
# renderer asking DXGI for a composition swap chain, which older Wine/DXVK
# builds do not implement.  Newer DXVK (3.x) handles it; older DXVK needs
# dxgi.enableDummyCompositionSwapchain = True.
#
# Tested on Arch (Wine 11.x, DXVK 3.2.1, yabridge 5.1.1-git); intended for
# Fedora with the distro Wine or a WineHQ/Wine-Staging build.
#
# Fedora prerequisites (examples):
#   sudo dnf install wine winetricks cabextract p7zip
#   # yabridge + yabridgectl, e.g. from the patrickl/wine-tkg COPR:
#   sudo dnf copr enable patrickl/wine-tkg
#   sudo dnf install yabridge yabridgectl
#   # or use the Terra repo / a yabridge development build
#
# Examples:
#   # Fresh dedicated prefix + DXVK + VC runtime + yabridge registration
#   ./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create
#
#   # Retrofitting an existing prefix (e.g. ~/.wine)
#   ./setup-juce-wine-plugins.sh --prefix ~/.wine
#
#   # Also install Eloy Drums from its MSI
#   ./setup-juce-wine-plugins.sh --prefix ~/.wine-plugins --create \
#       --install-msi "$HOME/Downloads/Eloy Drums 1.2.1 Windows.msi"
#
set -euo pipefail

PREFIX="${WINEPREFIX:-$HOME/.wine-plugins}"
CREATE=0
DRY_RUN=0
DO_DXVK=1
DO_FONTS=0
DO_YABRIDGE=1
GLOBAL_ENV=0
MSI=""
PLUGIN_DIR=""

usage() {
    cat <<'EOF'
Usage: setup-juce-wine-plugins.sh --prefix PATH [options]

Required:
  --prefix PATH          Wine prefix to create or repair

Options:
  --create               Create the prefix if it does not exist (win64)
  --install-msi FILE     Install an MSI into the prefix (quietly)
  --plugin-dir DIR       VST3 directory to register with yabridgectl
                         (default: PREFIX/drive_c/Program Files/Common Files/VST3)
  --no-dxvk              Skip winetricks dxvk
  --fonts                Also install corefonts (slower, more downloads)
  --no-yabridge          Do not add/sync yabridgectl
  --global-env           Also write ~/.config/environment.d/90-juce-wine.conf
  --dry-run              Print actions without changing anything
  -h, --help             Show this help

What it does:
  1. Creates a win64 prefix (with --create) and sets Windows 10 mode.
  2. Installs DXVK + vcrun2022 through winetricks (unless --no-dxvk).
  3. Writes the DUMMY composition-swapchain setting for older DXVK builds.
  4. Registers the prefix's VST3 directory with yabridgectl and syncs.
  5. Optionally installs an MSI.

Notes:
  * DXVK 3.x normally fixes JUCE Direct2D GUIs without any override.  The
    dxvk.conf entry is a harmless compatibility fallback for DXVK 2.x.
  * Some plugins (e.g. Drumforge DF-Q 2, JUCE 8.0.8) still crash inside Wine's
    D2D image code; that is a Wine limitation, not a prefix problem.
  * Wine >= 10 with yabridge 5.1.1 release builds can be unstable.  If sync
    fails, use a yabridge development build or Wine 9.21.
EOF
}

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '    [dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix)       PREFIX="${2:?--prefix needs a value}"; shift 2 ;;
        --create)       CREATE=1; shift ;;
        --install-msi)  MSI="${2:?--install-msi needs a value}"; shift 2 ;;
        --plugin-dir)   PLUGIN_DIR="${2:?--plugin-dir needs a value}"; shift 2 ;;
        --no-dxvk)      DO_DXVK=0; shift ;;
        --fonts)        DO_FONTS=1; shift ;;
        --no-yabridge)  DO_YABRIDGE=0; shift ;;
        --global-env)   GLOBAL_ENV=1; shift ;;
        --dry-run)      DRY_RUN=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
done

PREFIX="${PREFIX%/}"
[ -n "$PREFIX" ] || die "Empty prefix path"
[ -n "$PLUGIN_DIR" ] || PLUGIN_DIR="$PREFIX/drive_c/Program Files/Common Files/VST3"

# --- Locate real wine/wineserver binaries -----------------------------------
WINE_BIN="$(command -v wine || true)"
WINESERVER_BIN="$(command -v wineserver || true)"
[ -n "$WINE_BIN" ] || die "wine not found in PATH"

# winetricks uses 'file' to detect the Wine architecture.  Wrapper scripts
# (common with Wine-TKG / custom installs) confuse it, so resolve the real ELF.
if [ -n "$WINE_BIN" ] && file -b "$WINE_BIN" 2>/dev/null | grep -qi 'shell script'; then
    REAL_WINE="$(sed -n 's/.*exec[[:space:]]\+\([^[:space:]]*\).*/\1/p' "$WINE_BIN" | head -n1)"
    if [ -n "$REAL_WINE" ] && [ -x "$REAL_WINE" ]; then
        WINE_BIN="$REAL_WINE"
    fi
fi
if [ -z "$WINESERVER_BIN" ] || file -b "$WINESERVER_BIN" 2>/dev/null | grep -qi 'shell script'; then
    for cand in "$(dirname "$WINE_BIN")/wineserver" /usr/bin/wineserver; do
        [ -x "$cand" ] && WINESERVER_BIN="$cand" && break
    done
fi

log "Wine:        $WINE_BIN ($("$WINE_BIN" --version 2>/dev/null || echo '?'))"
log "Wine prefix: $PREFIX"
log "VST3 dir:    $PLUGIN_DIR"

# --- Create prefix ----------------------------------------------------------
if [ ! -d "$PREFIX/drive_c" ]; then
    [ "$CREATE" -eq 1 ] || die "Prefix does not exist: $PREFIX (pass --create)"
    log "Creating win64 prefix..."
    if [ "$DRY_RUN" -eq 0 ]; then
        WINEPREFIX="$PREFIX" WINEARCH=win64 WINEDEBUG=-all \
            WINEDLLOVERRIDES="mscoree,mshtml=" "$WINE_BIN" wineboot -u
    else
        echo "    [dry-run] wineboot -u ($PREFIX)"
    fi
else
    log "Using existing prefix"
fi

# --- winetricks dependencies ------------------------------------------------
WT="$(command -v winetricks || true)"
[ -n "$WT" ] || die "winetricks not found (Fedora: sudo dnf install winetricks)"

wt() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '    [dry-run] winetricks -q %s\n' "$*"
    else
        # Keep /usr/bin first so winetricks prefers the real ELF over wrappers.
        PATH="/usr/bin:$PATH" WINEPREFIX="$PREFIX" WINEDEBUG=-all \
            WINE="$WINE_BIN" WINESERVER="$WINESERVER_BIN" \
            WINEDLLOVERRIDES="mscoree,mshtml=" \
            "$WT" -q "$@"
    fi
}

# Windows 10 mode is required by many current installers.
log "Setting Windows 10 mode"
wt win10

if [ "$DO_DXVK" -eq 1 ]; then
    log "Installing/updating DXVK (this also installs d3d11/dxgi/d3d10core...)"
    wt dxvk
    log "Installing Visual C++ 2022 runtime"
    wt vcrun2022
fi

if [ "$DO_FONTS" -eq 1 ]; then
    log "Installing core fonts"
    wt corefonts
fi

# --- DXVK compatibility setting --------------------------------------------
# Newer DXVK handles composition swap chains directly.  Older builds need this
# option, and it is harmless on newer builds.
write_dxvk_conf() {
    local file="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $file"
        return
    fi
    mkdir -p "$(dirname "$file")"
    if [ -f "$file" ] && grep -q 'enableDummyCompositionSwapchain' "$file"; then
        log "DXVK setting already present in $file"
        return
    fi
    {
        echo ""
        echo "# Added by setup-juce-wine-plugins.sh for JUCE Direct2D under Wine"
        echo "[dxgi]"
        echo "enableDummyCompositionSwapchain = True"
    } >> "$file"
    log "Wrote DXVK compatibility setting to $file"
}

YABRIDGE_HOME="${YABRIDGE_HOME:-$HOME/.local/share/yabridge}"
if [ -d "$YABRIDGE_HOME" ]; then
    write_dxvk_conf "$YABRIDGE_HOME/dxvk.conf"
else
    warn "yabridge not found at $YABRIDGE_HOME; skipping yabridge dxvk.conf"
fi
write_dxvk_conf "$PREFIX/dxvk.conf"

if [ "$GLOBAL_ENV" -eq 1 ]; then
    ENV_FILE="$HOME/.config/environment.d/90-juce-wine.conf"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $ENV_FILE"
    else
        mkdir -p "$(dirname "$ENV_FILE")"
        if ! grep -q 'enableDummyCompositionSwapchain' "$ENV_FILE" 2>/dev/null; then
            printf 'DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"\n' >> "$ENV_FILE"
            log "Wrote $ENV_FILE (takes effect on next login)"
        fi
    fi
fi

# --- yabridge registration --------------------------------------------------
if [ "$DO_YABRIDGE" -eq 1 ]; then
    if command -v yabridgectl >/dev/null 2>&1; then
        if [ -d "$PLUGIN_DIR" ]; then
            if ! yabridgectl list 2>/dev/null | grep -Fxq "$PLUGIN_DIR"; then
                log "Adding plugin directory to yabridgectl"
                run yabridgectl add "$PLUGIN_DIR"
            else
                log "Plugin directory already registered"
            fi
            log "Running yabridgectl sync"
            run yabridgectl sync
        else
            warn "VST3 directory not found: $PLUGIN_DIR"
        fi
    else
        warn "yabridgectl not found; skipping sync"
    fi
fi

# --- Optional MSI -----------------------------------------------------------
if [ -n "$MSI" ]; then
    [ -f "$MSI" ] || die "MSI not found: $MSI"
    log "Installing MSI: $MSI"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] wine msiexec /i \"$MSI\" /qn"
    else
        WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE_BIN" \
            msiexec /i "$MSI" /qn
    fi
fi

# --- Report -----------------------------------------------------------------
if [ "$DRY_RUN" -eq 0 ]; then
    echo ""
    log "Done."
    if [ -f "$PREFIX/drive_c/windows/system32/dxgi.dll" ]; then
        log "dxgi.dll present: $(stat -c '%s' "$PREFIX/drive_c/windows/system32/dxgi.dll" 2>/dev/null || echo '?') bytes"
    fi
    cat <<EOF

Next steps:
  1. Start your DAW from a session that inherits the environment
     (log out/in if you used --global-env).
  2. Rescan VST3 plugins; yabridge plugins live in ~/.vst3/yabridge.
  3. If a plugin still shows a white box, check the Wine stderr log for:
       DxgiFactory::CreateSwapChainForComposition: Not implemented
     That means DXVK is too old or not active in that prefix.
EOF
fi
