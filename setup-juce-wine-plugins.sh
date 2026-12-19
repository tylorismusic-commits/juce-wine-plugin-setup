#!/usr/bin/env bash
# setup-juce-wine-plugins.sh
#
# Prepare or repair a Wine prefix for JUCE 8/9 Windows VST3 plugins whose GUIs
# appear as a white/blank box under Wine.  The cause is JUCE's Direct2D
# renderer asking DXGI for a composition swap chain, which Wine/DXVK may not
# implement.  Some JUCE builds (e.g. 9.x) fall back to software under Wine;
# older JUCE 8.x builds do not and need this override in the DAW environment:
#     DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
# A dxvk.conf next to yabridge-host is NOT reliably read (verified with
# Zenbox 8.0.12 and Drumforge 8.0.8).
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${WINEPREFIX:-$HOME/.wine-plugins}"
CREATE=0
DRY_RUN=0
DO_DXVK=1
DO_FONTS=0
DO_YABRIDGE=1
GLOBAL_ENV=1
BROWSER_SHIM=1
REAPER=0
REAPER_BIN="${REAPER_BIN:-/usr/lib/REAPER/reaper}"
DXVK_VERB="${DXVK_VERB:-dxvk2071}"
MSI=""
PLUGIN_DIR=""
PATCH_PLUGINS=()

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
  --no-global-env        Do not write ~/.config/environment.d/90-juce-wine.conf
  --no-browser-shim      Do not install the detached xdg-open shim
  --reaper               Create a REAPER launcher wrapper + desktop entry
  --reaper-bin PATH      REAPER binary for --reaper
                         (default: /usr/lib/REAPER/reaper)
  --dxvk-verb VERB       winetricks DXVK verb (default: dxvk2071)
                         Use 'dxvk' for the latest release.
  --patch-plugin FILE    Apply the software-renderer patch to a JUCE 8.0.x
                         plugin binary (repeatable; only for plugins that
                         render correctly with software rendering)
  --dry-run              Print actions without changing anything
  -h, --help             Show this help

What it does:
  1. Creates a win64 prefix (with --create) and sets Windows 10 mode.
  2. Installs DXVK (default 2.7.1) + vcrun2022 through winetricks.
  3. Installs a prefix-aware ~/.local/bin/wine wrapper (DXVK_CONFIG for JUCE,
     stripped for Cradle/GGD). DXVK_CONFIG is never exported globally; only
     optional session variables and the REAPER launcher are written.
  4. Installs a detached xdg-open shim for activation links (unless disabled).
  5. Registers the prefix's VST3 directory with yabridgectl and syncs.
  6. Optionally installs an MSI.
  7. Optionally applies the software-renderer patch to listed plugins.

Notes:
  * DXVK 3.x can GPU-hang/crash some Direct2D plugins (verified with BSA Mix
    Bus).  DXVK 2.7.1 is the sweet spot: 2.6.1 renders but loses mouse input
    in Moonbase/JUCE 8.0.12 UIs; 2.7.1 restores input.
  * DXVK_CONFIG must be in the DAW process environment.  A dxvk.conf next to
    yabridge-host.exe is not sufficient for older JUCE 8.x plugins.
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
        --no-global-env) GLOBAL_ENV=0; shift ;;
        --no-browser-shim) BROWSER_SHIM=0; shift ;;
        --reaper)       REAPER=1; shift ;;
        --reaper-bin)   REAPER_BIN="${2:?--reaper-bin needs a value}"; shift 2 ;;
        --dxvk-verb)    DXVK_VERB="${2:?--dxvk-verb needs a value}"; shift 2 ;;
        --patch-plugin) PATCH_PLUGINS+=("${2:?--patch-plugin needs a value}"); shift 2 ;;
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
    log "Installing/updating DXVK ($DXVK_VERB)"
    wt "$DXVK_VERB"
    log "Installing Visual C++ 2022 runtime"
    wt vcrun2022
fi

if [ "$DO_FONTS" -eq 1 ]; then
    log "Installing core fonts"
    wt corefonts
fi

# --- Runtime environment ----------------------------------------------------
# DXVK_CONFIG is needed for JUCE 8.x plugins, but Cradle/GGD plugins crash if
# they inherit it. Never put it in the session environment: the prefix-aware
# wine wrapper, wine-prefix-router and DAW wrappers add it per launch, while
# stripping it for Cradle/GGD.

ROUTER="$HOME/.local/bin/wine-prefix-router"
WINE_WRAP="$HOME/.local/bin/wine"
if [ -f "$SCRIPT_DIR/wine-prefix-router" ] && [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$HOME/.local/bin"
    if [ -f "$ROUTER" ] && ! cmp -s "$SCRIPT_DIR/wine-prefix-router" "$ROUTER"; then
        cp -a "$ROUTER" "$ROUTER.bak.$(date +%s)" 2>/dev/null || true
    fi
    cp -a "$SCRIPT_DIR/wine-prefix-router" "$ROUTER"
    chmod +x "$ROUTER"
fi
if [ "$DRY_RUN" -eq 1 ]; then
    echo "    [dry-run] write $WINE_WRAP"
else
    mkdir -p "$HOME/.local/bin"
    if [ -e "$WINE_WRAP" ] || [ -L "$WINE_WRAP" ]; then
        if ! grep -q 'juce-wine prefix-aware wine wrapper' "$WINE_WRAP" 2>/dev/null; then
            cp -a "$WINE_WRAP" "$WINE_WRAP.bak.$(date +%s)" 2>/dev/null || true
        fi
    fi
    tmp="$WINE_WRAP.new.$$"
    cat > "$tmp" <<'EOF'
#!/bin/bash
# juce-wine prefix-aware wine wrapper.
# Cradle/GGD plugins crash when DXVK's dummy composition swapchain option is
# inherited. Keep it for other plugins/prefixes, but strip it for Cradle/GGD.
case " $* " in
    *"Program Files"*[Gg][Gg][Dd]*|*"Program Files"*[Cc][Rr][Aa][Dd][Ll][Ee]*|*"Program Files"*[Gg][Ee][Tt][Gg][Oo][Oo][Dd]*)
        unset DXVK_CONFIG ;;
    *)
        export DXVK_CONFIG="${DXVK_CONFIG:-dxgi.enableDummyCompositionSwapchain = True}" ;;
esac
exec /usr/bin/wine "$@"
EOF
    chmod +x "$tmp"
    mv -f "$tmp" "$WINE_WRAP"
    log "Wrote prefix-aware wrapper $WINE_WRAP"
fi

ENV_FILE="$HOME/.config/environment.d/90-juce-wine.conf"
if [ "$GLOBAL_ENV" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $ENV_FILE without DXVK_CONFIG"
    else
        mkdir -p "$(dirname "$ENV_FILE")"
        [ -f "$ENV_FILE" ] && cp -a "$ENV_FILE" "$ENV_FILE.bak.$(date +%s)" 2>/dev/null || true
        {
            echo "# Wine/JUCE plugin environment (generated by setup-juce-wine-plugins.sh)"
            echo "# DXVK_CONFIG is supplied per launch, not globally: Cradle/GGD crashes with it."
            echo "WINEDEBUG=-all"
            echo "YABRIDGE_DEBUG_LEVEL=0"
            echo "DXVK_STATE_CACHE=1"
            echo "DXVK_STATE_CACHE_PATH=$HOME/.cache/dxvk"
            if [ -x "$ROUTER" ]; then echo "WINELOADER=$ROUTER"; fi
        } > "$ENV_FILE"
        if command -v systemctl >/dev/null 2>&1; then
            systemctl --user unset-environment DXVK_CONFIG 2>/dev/null || true
        fi
        log "Wrote $ENV_FILE (without DXVK_CONFIG; log out/in for existing sessions)"
    fi
fi

FOCUS_HELPER="$HOME/.local/bin/fix-x-focus"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "    [dry-run] write $FOCUS_HELPER"
else
    mkdir -p "$(dirname "$FOCUS_HELPER")"
    cat > "$FOCUS_HELPER" <<'FOCUS'
#!/bin/sh
# Remove stale override-redirect helper windows that sit above the DAW and
# swallow mouse input, then reset X input focus.
python3 - <<'PY'
from Xlib import X, display
d = display.Display()
root = d.screen().root
sw = d.screen().width_in_pixels
sh = d.screen().height_in_pixels
removed = []
for w in list(root.query_tree().children):
    try:
        a = w.get_attributes()
        if a.map_state != 2 or not a.override_redirect:
            continue
        g = w.get_geometry()
        name = w.get_wm_name()
        cls = w.get_full_property(d.intern_atom('WM_CLASS'), 0)
        pid = w.get_full_property(d.intern_atom('_NET_WM_PID'), 0)
        if name or cls or pid:
            continue
        if (g.width >= sw and g.height >= sh) or (g.width <= 2 and g.height <= 2):
            w.unmap()
            removed.append(hex(w.id))
    except Exception:
        pass
root.set_input_focus(X.RevertToPointerRoot, X.CurrentTime)
d.sync()
if removed:
    print('removed input-blocking overlay(s):', ', '.join(removed))
PY
FOCUS
    chmod +x "$FOCUS_HELPER"
fi

if [ "$REAPER" -eq 1 ]; then
    WRAPPER="$HOME/.local/bin/reaper"
    DESKTOP="$HOME/.local/share/applications/cockos-reaper.desktop"

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $WRAPPER"
        echo "    [dry-run] write $DESKTOP"
    else
        [ -x "$REAPER_BIN" ] || warn "REAPER binary not found: $REAPER_BIN"
        mkdir -p "$(dirname "$WRAPPER")" "$(dirname "$DESKTOP")"

        if [ -f "$WRAPPER" ] && ! grep -q 'DXVK composition' "$WRAPPER" 2>/dev/null; then
            cp -a "$WRAPPER" "$WRAPPER.bak.$(date +%s)"
            warn "Backed up existing $WRAPPER"
        fi

        cat > "$WRAPPER" <<WRAP
#!/bin/sh
# Launch REAPER with the DXVK composition-swapchain fix for JUCE 8.x plugins.
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "\$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="\$HOME/.local/bin/wine-prefix-router"
    unset WINESERVER
fi
[ -x "$FOCUS_HELPER" ] && "$FOCUS_HELPER"
exec "$REAPER_BIN" "\$@"
WRAP
        chmod +x "$WRAPPER"

        cat > "$DESKTOP" <<DESK
[Desktop Entry]
Encoding=UTF-8
Type=Application
Name=REAPER
Comment=REAPER (with JUCE/DXVK composition fix)
Categories=Audio;Video;AudioVideo;AudioVideoEditing;Recorder;
Exec=$WRAPPER %F
Icon=cockos-reaper
MimeType=application/x-reaper-project;application/x-reaper-project-backup;application/x-reaper-theme;application/x-reaper-pkg
StartupWMClass=REAPER
DESK

        log "Created $WRAPPER and $DESKTOP"
    fi
fi

if [ "$BROWSER_SHIM" -eq 1 ]; then
    SHIM="$HOME/.local/bin/xdg-open"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $SHIM"
    else
        mkdir -p "$(dirname "$SHIM")"
        if [ -f "$SHIM" ] && ! grep -q 'Detach browser launches' "$SHIM" 2>/dev/null; then
            cp -a "$SHIM" "$SHIM.bak.$(date +%s)"
            warn "Backed up existing $SHIM"
        fi
        cat > "$SHIM" <<'SHIM'
#!/bin/sh
# Detach browser launches so Wine/yabridge plugins don't block or crash when
# an activation link calls ShellExecuteW -> winebrowser -> xdg-open.
case "$1" in
  http://*|https://*)
    log="$HOME/.local/share/juce-wine-tools/urls.log"
    mkdir -p "$(dirname "$log")"
    printf '%s %s\n' "$(date -Is)" "$1" >> "$log"
    setsid /usr/bin/xdg-open "$@" >/dev/null 2>&1 &
    exit 0
    ;;
  *)
    exec /usr/bin/xdg-open "$@"
    ;;
esac
SHIM
        chmod +x "$SHIM"
        log "Installed detached browser shim at $SHIM"
    fi

    # The reliable hook: winebrowser reads HKCU\Software\Wine\WineBrowser\Browsers.
    # Launch a Linux shell explicitly, because __wine_unix_spawnvp cannot execute
    # a shell script directly.
    URL_HANDLER="$HOME/.local/share/juce-wine-tools/open-url"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] write $URL_HANDLER"
        echo "    [dry-run] wine reg add HKCU\\Software\\Wine\\WineBrowser Browsers=/bin/sh $URL_HANDLER"
    else
        mkdir -p "$(dirname "$URL_HANDLER")"
        cat > "$URL_HANDLER" <<URL
#!/bin/sh
url="\$1"
log="$HOME/.local/share/juce-wine-tools/urls.log"
mkdir -p "\$(dirname "\$log")"
printf '%s %s\\n' "\$(date -Is)" "\$url" >> "\$log"
# Wine can launch this with a stripped environment; restore session basics.
: "\${XDG_RUNTIME_DIR:=/run/user/\$(id -u)}"
export XDG_RUNTIME_DIR
if [ -z "\${DISPLAY:-}" ]; then
    for s in /tmp/.X11-unix/X*; do
        [ -S "\$s" ] && export DISPLAY=":\${s##*X}" && break
    done
fi
if [ -z "\${WAYLAND_DISPLAY:-}" ]; then
    for s in "\$XDG_RUNTIME_DIR"/wayland-*; do
        [ -S "\$s" ] && export WAYLAND_DISPLAY="\${s##*/}" && break
    done
fi
if [ -z "\${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "\$XDG_RUNTIME_DIR/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
fi
app="\$(xdg-settings get default-web-browser 2>/dev/null)"
app="\${app%.desktop}"
if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Wine plugin" "Opening activation page" "\$url" >/dev/null 2>&1 &
fi
if [ -n "\$app" ] && flatpak info "\$app" >/dev/null 2>&1; then
    if flatpak run "\$app" --new-window "\$url" >>"\$log" 2>&1; then
        exit 0
    fi
fi
if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "\$url" >>"\$log" 2>&1 && exit 0
fi
if command -v gio >/dev/null 2>&1; then
    gio open "\$url" >>"\$log" 2>&1 && exit 0
fi
exit 1
URL
        chmod +x "$URL_HANDLER"
        WINEPREFIX="$PREFIX" WINEDEBUG=-all "$WINE_BIN" reg add \
            "HKCU\\Software\\Wine\\WineBrowser" /v Browsers /t REG_SZ \
            /d "/bin/sh $URL_HANDLER" /f >/dev/null
        log "Set WineBrowser Browsers -> /bin/sh $URL_HANDLER"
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

# --- Optional per-plugin software-renderer patch ---------------------------
for p in "${PATCH_PLUGINS[@]:-}"; do
    [ -n "$p" ] || continue
    if [ ! -f "$p" ]; then
        warn "plugin not found: $p"
        continue
    fi
    log "Applying software-renderer patch: $p"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "    [dry-run] python3 $SCRIPT_DIR/patch-juce-software.py \"$p\" --apply"
    else
        python3 "$SCRIPT_DIR/patch-juce-software.py" "$p" --apply
    fi
done

# --- Report -----------------------------------------------------------------
if [ "$DRY_RUN" -eq 0 ]; then
    echo ""
    log "Done."
    if [ -f "$PREFIX/drive_c/windows/system32/dxgi.dll" ]; then
        log "dxgi.dll present: $(stat -c '%s' "$PREFIX/drive_c/windows/system32/dxgi.dll" 2>/dev/null || echo '?') bytes"
    fi
    cat <<EOF

Next steps:
  1. Use the installed ~/.local/bin/wine wrapper, the --reaper wrapper, or a DAW
     wrapper: they set DXVK_CONFIG for JUCE prefixes while stripping it for
     Cradle/GGD. If you launch a DAW directly instead, put
       DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
     in that DAW command only (do not make it global).
  2. Rescan VST3 plugins; yabridge plugins live in ~/.vst3/yabridge.
  3. If a JUCE plugin still shows a white box, check the Wine stderr log for:
       DxgiFactory::CreateSwapChainForComposition: Not implemented
     That means DXVK_CONFIG is not reaching the yabridge host.
EOF
fi
