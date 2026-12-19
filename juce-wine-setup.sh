#!/bin/sh
# juce-wine-setup.sh — guided installer for Windows JUCE VST3 plugins on Linux.
#
# It checks the system, asks what you are installing, runs the vendor installer
# in the right Wine prefix, applies the right renderer/DXVK fix, and registers
# the VST3 folder with yabridge.
#
# Download and run:
#   curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
#     -o /tmp/juce-wine-setup.sh
#   sh /tmp/juce-wine-setup.sh
set -eu

REPO="${JUCE_WINE_REPO:-https://github.com/tylorismusic-commits/juce-wine-plugin-setup}"
TOOLS="${XDG_DATA_HOME:-$HOME/.local/share}/juce-wine-setup"
BSA_PREFIX="${BSA_PREFIX:-$HOME/.wine-bsa}"
ELOY_PREFIX="${ELOY_PREFIX:-$HOME/.wine-eloy}"
SLATE_PREFIX="${SLATE_PREFIX:-$HOME/.wine-slate}"
PATCHED_WINE_ROOT="${PATCHED_WINE_ROOT:-$HOME/.local/share/wine-d2d1-dcomp}"
TYPE=""
INSTALLER=""
CONTENT=""
LICENSE_INSTALLER=""
ILOK_ACCOUNT=""
PLUGIN_PATH=""
REPAIR_KIND=""
PREFIX=""
DRY=0
NO_DEPS=0
PATCH=1
TARGET=""
NO_ASK=0
CLOUD_OPEN=0
FIX_DEPS=0
NEEDS_D2D=0
USES_ILOK=0
ILOK_CLOUD=0
WINE_BIN=""
WINE_PATH=""
TMP="$(mktemp -d)"
REPORT_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/juce-wine-setup/reports"
REPORTED=0
CURRENT_STEP="startup"

# Write a support report without leaking passwords or license data.
make_report() (
    set +e
    note="$*"
    mkdir -p "$REPORT_DIR"
    f="$REPORT_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
    {
        echo "JUCE/Wine setup report"
        date -Is
        echo "note: $note"
        echo "step: $CURRENT_STEP"
        echo "type: $TYPE"
        echo "prefix: ${PREFIX:-<unset>}"
        echo "installer: ${INSTALLER:-<none>}"
        echo "license installer: ${LICENSE_INSTALLER:-<none>}"
        echo
        echo "== system =="
        uname -a
        cat /etc/os-release 2>/dev/null
        echo "session: ${XDG_SESSION_TYPE:-?} ${XDG_CURRENT_DESKTOP:-?} DISPLAY=${DISPLAY:-?} WAYLAND=${WAYLAND_DISPLAY:-?}"
        echo
        echo "== tools =="
        for c in wine winetricks yabridgectl cabextract 7z curl tar zstd python3; do
            printf '%-12s %s\n' "$c" "$(command -v "$c" 2>/dev/null || echo MISSING)"
        done
        echo "system wine: $(wine --version 2>&1 | head -n1)"
        echo "patched wine: $([ -x "$PATCHED_WINE_ROOT/bin/wine" ] && "$PATCHED_WINE_ROOT/bin/wine" --version 2>&1 | head -n1 || echo MISSING)"
        echo "yabridge: $(yabridgectl --version 2>&1 | head -n1)"
        echo
        echo "== prefixes =="
        for p in "$HOME"/.wine*; do
            [ -d "$p/drive_c" ] || continue
            echo "-- $p ($(du -sh "$p" 2>/dev/null | cut -f1))"
            echo "   winetricks: $(tr '\n' ' ' < "$p/winetricks.log" 2>/dev/null | cut -c1-220)"
            [ -f "$p/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ] && echo "   PACE/iLok: yes"
            [ -f "$p/drive_c/Program Files/UA Connect/UA Connect.exe" ] && echo "   UA Connect: yes"
            [ -f "$p/drive_c/windows/system32/vcruntime140.dll" ] && echo "   VC++ runtime: yes"
            find "$p/drive_c/Program Files (x86)/Microsoft/EdgeWebView" -name msedgewebview2.exe 2>/dev/null | grep -q . && echo "   WebView2: yes"
        done
        echo
        echo "== services =="
        systemctl --user status --no-pager wine-plugin-warmup.service 2>&1 | head -n8
        systemctl --user status --no-pager wine-sni-bridge.service 2>&1 | head -n8
        echo
        echo "== logs =="
        for l in "$HOME/.uad-watch.log" "$HOME/.local/state/wine-plugin-warmup.log" \
                 "$HOME/.local/state/cradle-hub-handler.log"; do
            [ -f "$l" ] || continue
            echo "-- $l"
            tail -n 40 "$l"
        done
        ua_logs="$HOME/.wine-slate/drive_c/users/$USER/AppData/Local/Universal Audio/Logs"
        [ -d "$ua_logs" ] && { echo "-- latest UA log"; ls -t "$ua_logs"/*.txt 2>/dev/null | head -n1 | xargs -r tail -n 30; }
        echo
        echo "== relevant processes =="
        pgrep -af 'wineserver|PaceLicense|LDSvc|UA Connect|uahelperservice|yabridge-host|wine-sni-bridge' 2>/dev/null | head -n30
    } >"$f" 2>&1
    ln -sf "$(basename "$f")" "$REPORT_DIR/latest-report.txt" 2>/dev/null || true
    echo "Report written: $f" >&2
)

bug_report_message() {
    printf '\n' >&2
    printf '%s\n' "------------------------------------------------------------" >&2
    printf '%s\n' "Sorry, the setup stopped. If the error above is not a simple" >&2
    printf '%s\n' "path/typo problem, this may be a setup bug." >&2
    printf '%s\n' "Please open a bug report and attach the report file:" >&2
    printf '  %s\n' "$REPORT_DIR/latest-report.txt" >&2
    printf '  %s/issues/new\n' "$REPO" >&2
    printf '%s\n' "" >&2
    printf '%s\n' "The report includes your distro, Wine/yabridge versions, prefixes," >&2
    printf '%s\n' "services and recent logs. It does not contain passwords or license data." >&2
    printf '%s\n' "If you cannot attach a file, paste the last 40 lines and the report path." >&2
    printf '%s\n' "------------------------------------------------------------" >&2
}

on_exit() {
    rc=$?
    if [ "$rc" -ne 0 ] && [ "$REPORTED" -eq 0 ]; then
        make_report "unexpected failure (exit $rc)"
        bug_report_message
    fi
    rm -rf "$TMP"
}
trap on_exit EXIT INT TERM

say()  { CURRENT_STEP="$*"; printf '\n== %s ==\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; make_report "$*"; REPORTED=1; bug_report_message; exit 1; }
ask()  { printf '%s' "$1" >&2; shift; printf ' ' >&2; IFS= read -r "$1"; }
cmd()  { printf '  $ %s\n' "$*"; [ "$DRY" -eq 1 ] || "$@"; }

usage() {
    cat <<'EOF'
Usage: juce-wine-setup.sh [options]

Guided setup for Windows JUCE plugins under Wine. With no options it asks
questions. Non-interactive options:

  --type NAME        check | studio | ilok | uad | native | cradle | optimize |
                     desktop | bsa | bsa-hub | waves | repair | audioloom |
                     eventide | drumforge | eloy | juce8 | juce9 | smart | diagnose
  --installer PATH   vendor .exe/.msi installer (or a folder containing one)
  --content PATH     Eloy content folder (optional; copies into the prefix)
  --prefix PATH      override the Wine prefix
  --license-installer PATH  PACE License Support installer (iLok/UAD)
  --ilok-account ID  iLok account for automatic cloud reopen (studio/ilok)
  --repair KIND      gui | prefix | bsa-move | slate | reaper | ilok | uad |
                     waves | desktop | diagnose
  --plugin PATH      plugin .vst3 for --repair gui
  --ilok-cloud-open  after iLok setup, offer to open the iLok Cloud session
  --fix              with check/studio: install missing packages/verbs
  --target NAME      smart only: system | d2d | cloud | slate
  --no-ask           smart only: use detection, do not prompt
  --no-patch         do not apply the JUCE software-renderer patch
  --no-deps          do not install system packages
  --dry-run          print what would happen
  -h, --help         this help

Types:
  check      explain/check host tools and every Wine prefix (doctor)
  studio     first-time studio setup: iLok/PACE, then UAD/UA Connect
  ilok       PACE License Support + iLok license checks in ~/.wine-slate
  uad        UA Connect + PACE + component auto-installer in ~/.wine-slate
  native     Native Instruments / Kontakt 8 via the ni-wine package
  cradle     Cradle Hub / GGD browser redirect (app.cradle://)
  optimize   warm up Wine, group heavy plugins, slim fonts, clean REAPER cache
  desktop    install/replace iLok, UA Connect, BSA Hub and Cradle launchers
  diagnose   print prefix, PACE, yabridge and license status
  bsa        Black Salt Audio plugin installer (patched Wine, ~/.wine-bsa)
  bsa-hub    install + patch the official BSA Hub installer
  waves      Waves Central + PowerShell compatibility shim in ~/.wine-waves
  repair     fix an installed plugin/prefix without reinstalling
  audioloom  AudioLoom/Moonbase JUCE 8 (system Wine, software patch)
  eventide   Eventide JUCE 8 (system Wine, software patch)
  drumforge  Drumforge JUCE 8 (system Wine, software patch)
  eloy       Eloy Drums JUCE 9 (system Wine + DXVK 2.7.1)
  juce8      other JUCE 8 (system Wine, software patch)
  juce9      other newer JUCE (system Wine, no patch)
  smart      detect/ask D2D + iLok Cloud, then pick ~/.wine or ~/.wine-slate

Docs: README.md, STUDIO-SETUP.md, WIZARD.md, UAD.md, KONTAKT.md,
      CRADLE-GGD.md, PACE-ILOK.md, WINE-D2D.md, BSA-INSTALLERS.md, ELOY.md.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --type) TYPE="${2:?--type needs a value}"; shift ;;
        --installer) INSTALLER="${2:?--installer needs a path}"; shift ;;
        --content) CONTENT="${2:?--content needs a path}"; shift ;;
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --license-installer) LICENSE_INSTALLER="${2:?--license-installer needs a path}"; shift ;;
        --ilok-account) ILOK_ACCOUNT="${2:?--ilok-account needs a value}"; shift ;;
        --ilok-cloud-open|--cloud-open) CLOUD_OPEN=1 ;;
        --fix) FIX_DEPS=1 ;;
        --repair) REPAIR_KIND="${2:?--repair needs a value}"; shift ;;
        --plugin) PLUGIN_PATH="${2:?--plugin needs a path}"; shift ;;
        --target) TARGET="${2:?--target needs a value}"; shift ;;
        --smart|--auto) TYPE=smart ;;
        --no-ask) NO_ASK=1 ;;
        --no-patch) PATCH=0 ;;
        --no-deps) NO_DEPS=1 ;;
        --dry-run) DRY=1 ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
done

# ---------------------------------------------------------------- distro/pkgs
PM=""
command -v pacman >/dev/null 2>&1 && PM=pacman
[ -z "$PM" ] && command -v dnf >/dev/null 2>&1 && PM=dnf
[ -z "$PM" ] && command -v apt-get >/dev/null 2>&1 && PM=apt

pkgs_for_pm() {
    case "$PM" in
        pacman) echo "wine-staging winetricks cabextract p7zip curl tar xz zstd python python-xlib python-dbus python-gobject openssl xdg-utils fontconfig desktop-file-utils" ;;
        dnf)    echo "wine winetricks cabextract p7zip curl tar xz zstd python3 python3-xlib python3-dbus python3-gobject openssl xdg-utils fontconfig desktop-file-utils" ;;
        apt)    echo "wine winetricks cabextract p7zip-full curl tar xz-utils zstd python3 python3-xlib python3-dbus python3-gi openssl xdg-utils fontconfig desktop-file-utils" ;;
        *)      echo "" ;;
    esac
}

install_packages() {
    pkgs="$(pkgs_for_pm)"
    [ -n "$pkgs" ] || return 0
    say "Installing system packages"
    echo "Waiting for the package manager; sudo may ask for your password..."
    case "$PM" in
        pacman) cmd sudo pacman -S --needed --noconfirm $pkgs ;;
        dnf)    cmd sudo dnf install -y $pkgs ;;
        apt)
            if command -v dpkg >/dev/null 2>&1 && \
               ! dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386; then
                cmd sudo dpkg --add-architecture i386
            fi
            cmd sudo apt-get update
            cmd sudo apt-get install -y $pkgs
            ;;
    esac
}

check_base() {
    missing=""
    base="curl tar zstd python3 openssl cabextract 7z"
    case "$TYPE" in
        bsa) need="" ;;  # patched Wine is installed separately
        *)   need="wine winetricks" ;;
    esac
    for c in $need $base; do
        command -v "$c" >/dev/null 2>&1 || missing="$missing $c"
    done
    [ -z "$missing" ] && return 0
    if [ "$NO_DEPS" -eq 1 ]; then
        die "missing commands:$missing. Install them or rerun without --no-deps."
    fi
    install_packages
    for c in $need $base; do
        command -v "$c" >/dev/null 2>&1 || die "still missing '$c'. See README.md requirements."
    done
}

ensure_current_winetricks() {
    [ "$TYPE" = bsa ] && return 0
    command -v winetricks >/dev/null 2>&1 || return 0
    if winetricks list-all 2>/dev/null | grep -q '^dxvk2071'; then
        return 0
    fi
    say "Installing current winetricks (distro version lacks dxvk2071)"
    mkdir -p "$HOME/.local/bin"
    if [ "$DRY" -eq 1 ]; then
        echo "  would download current winetricks to ~/.local/bin/winetricks"
        return 0
    fi
    curl -fsSL -o "$HOME/.local/bin/winetricks" \
        "https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks" ||
        die "could not download winetricks; install a newer winetricks manually"
    chmod +x "$HOME/.local/bin/winetricks"
    export PATH="$HOME/.local/bin:$PATH"
}

# ------------------------------------------------------------------- helpers
helper_complete() {
    d="$1"
    [ -f "$d/patch-juce-software.py" ] || return 1
    [ -f "$d/check-prerequisites.sh" ] || return 1
    [ -f "$d/install-desktop-entries.sh" ] || return 1
    [ -f "$d/install-waves.sh" ] || return 1
    [ -f "$d/build-hub-unpacked.sh" ] || return 1
    return 0
}

ensure_tools() {
    SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo /tmp)"
    if helper_complete "$SCRIPT_DIR"; then
        TOOLS="$SCRIPT_DIR"
        chmod +x "$TOOLS"/*.sh "$TOOLS"/*.py 2>/dev/null || true
        return
    fi
    if helper_complete "$TOOLS"; then
        chmod +x "$TOOLS"/*.sh "$TOOLS"/*.py 2>/dev/null || true
        return
    fi
    say "Downloading/updating helper scripts"
    echo "The helper cache is incomplete; fetching the current scripts."
    mkdir -p "$TOOLS"
    if [ "$DRY" -eq 1 ]; then
        echo "  would download $REPO/archive/refs/heads/main.tar.gz into $TOOLS"
        return
    fi
    curl -fsSL -o "$TMP/repo.tar.gz" "$REPO/archive/refs/heads/main.tar.gz" ||
        die "could not download helpers from $REPO"
    tar -xzf "$TMP/repo.tar.gz" -C "$TOOLS" --strip-components=1 ||
        die "could not extract helpers"
    if [ ! -f "$TOOLS/check-prerequisites.sh" ]; then
        # Fallback if an old archive was cached or extraction was partial.
        curl -fsSL -o "$TOOLS/check-prerequisites.sh" \
            "$REPO/raw/main/check-prerequisites.sh" ||
            die "could not fetch check-prerequisites.sh"
    fi
    chmod +x "$TOOLS"/*.sh "$TOOLS"/*.py 2>/dev/null || true
    helper_complete "$TOOLS" || \
        die "helper download incomplete in $TOOLS; remove that folder and rerun"
}

ensure_yabridge() {
    command -v yabridgectl >/dev/null 2>&1 && return 0
    say "Installing prebuilt yabridge 5.1.1"
    mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
    if [ "$DRY" -eq 1 ]; then
        echo "  would install yabridge into ~/.local/share/yabridge"
        return 0
    fi
    curl -fsSL -o "$TMP/yabridge.tar.gz" \
        "https://github.com/robbert-vdh/yabridge/releases/download/5.1.1/yabridge-5.1.1.tar.gz"
    tar -xzf "$TMP/yabridge.tar.gz" -C "$HOME/.local/share"
    chmod +x "$HOME/.local/share/yabridge/yabridgectl" \
             "$HOME/.local/share/yabridge/"*.exe \
             "$HOME/.local/share/yabridge/"*.exe.so 2>/dev/null || true
    ln -sf "$HOME/.local/share/yabridge/yabridgectl" "$HOME/.local/bin/yabridgectl"
    export PATH="$HOME/.local/bin:$PATH"
    command -v yabridgectl >/dev/null 2>&1 || die "yabridge install failed"
}

new_prefix() {
    p="$1"
    if [ -d "$p/drive_c" ]; then
        return
    fi
    say "Creating $p"
    cmd env WINEPREFIX="$p" WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml=' wineboot -u
}

ensure_router() {
    [ -f "$TOOLS/wine-prefix-router" ] || return 0
    mkdir -p "$HOME/.local/bin"
    [ "$DRY" -eq 1 ] && { echo "  would install ~/.local/bin/wine-prefix-router"; return; }
    if [ -f "$HOME/.local/bin/wine-prefix-router" ] &&
       ! cmp -s "$TOOLS/wine-prefix-router" "$HOME/.local/bin/wine-prefix-router"; then
        cp -a "$HOME/.local/bin/wine-prefix-router" \
            "$HOME/.local/bin/wine-prefix-router.bak.$(date +%s)" 2>/dev/null || true
    fi
    cp -a "$TOOLS/wine-prefix-router" "$HOME/.local/bin/wine-prefix-router"
    chmod +x "$HOME/.local/bin/wine-prefix-router"
}

ensure_reaper_wrapper() {
    mkdir -p "$HOME/.local/bin"
    [ "$DRY" -eq 1 ] && { echo "  would write ~/.local/bin/reaper"; return; }
    [ -f "$HOME/.local/bin/reaper" ] && cp -a "$HOME/.local/bin/reaper" "$HOME/.local/bin/reaper.bak.$(date +%s)" 2>/dev/null || true
    cat > "$HOME/.local/bin/reaper" <<'EOF'
#!/bin/sh
export DXVK_CONFIG="${DXVK_CONFIG:-dxgi.enableDummyCompositionSwapchain = True}"
export WINEDEBUG="${WINEDEBUG:--all}"
export YABRIDGE_DEBUG_LEVEL="${YABRIDGE_DEBUG_LEVEL:-0}"
export DXVK_STATE_CACHE="${DXVK_STATE_CACHE:-1}"
export DXVK_STATE_CACHE_PATH="${DXVK_STATE_CACHE_PATH:-$HOME/.cache/dxvk}"
if [ -x "$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="$HOME/.local/bin/wine-prefix-router"
fi
# Prefer a distro package if one is installed, then fall back to a manual
# install. REAPER_BIN overrides detection for a custom location.
if [ -n "${REAPER_BIN:-}" ] && [ -x "$REAPER_BIN" ]; then
    resolved="$(readlink -f "$REAPER_BIN" 2>/dev/null || printf '%s' "$REAPER_BIN")"
    [ "$resolved" = "$HOME/.local/bin/reaper" ] || exec "$REAPER_BIN" "$@"
fi
for c in /usr/lib/REAPER/reaper /usr/bin/reaper /usr/local/bin/reaper \
         /usr/local/REAPER/reaper /opt/REAPER/reaper \
         "$HOME/REAPER/reaper" "$HOME/reaper/reaper" \
         "$HOME/.local/REAPER/reaper" "$HOME/opt/REAPER/reaper"; do
    [ -n "$c" ] || continue
    [ -x "$c" ] || continue
    resolved="$(readlink -f "$c" 2>/dev/null || printf '%s' "$c")"
    [ "$resolved" = "$HOME/.local/bin/reaper" ] && continue
    exec "$c" "$@"
done
echo "REAPER binary not found" >&2
exit 1
EOF
    chmod +x "$HOME/.local/bin/reaper"
}

setup_daw_compat() {
    [ -x "$TOOLS/setup-daw-compat.sh" ] || return 0
    say "Configuring DAW compatibility"
    if [ "$DRY" -eq 1 ]; then
        "$TOOLS/setup-daw-compat.sh" --dry-run --quiet || true
    else
        "$TOOLS/setup-daw-compat.sh" --quiet || true
    fi
}

setup_eloy_prefix() {
    ELOY_PREFIX="${PREFIX:-$ELOY_PREFIX}"
    if [ ! -d "$ELOY_PREFIX/drive_c" ]; then
        say "Preparing Eloy prefix (system Wine + DXVK 2.7.1)"
        if [ "$DRY" -eq 1 ]; then
            echo "  would run setup-juce-wine-plugins.sh --prefix $ELOY_PREFIX --create --reaper"
            return
        fi
        "$TOOLS/setup-juce-wine-plugins.sh" --prefix "$ELOY_PREFIX" --create --reaper
    else
        say "Using existing prefix $ELOY_PREFIX"
        if [ "${WIZARD_SETUP_PREFIX:-0}" = 1 ]; then
            say "Refreshing prefix setup (WIZARD_SETUP_PREFIX=1)"
            if [ "$DRY" -eq 0 ]; then
                "$TOOLS/setup-juce-wine-plugins.sh" --prefix "$ELOY_PREFIX" --reaper
            fi
        else
            say "Skipping full prefix setup (existing prefix; set WIZARD_SETUP_PREFIX=1 to force)"
        fi
    fi
    ensure_router
    ensure_reaper_wrapper
    setup_daw_compat
}

setup_bsa_prefix() {
    BSA_PREFIX="${PREFIX:-$BSA_PREFIX}"
    say "Preparing BSA prefix (patched Wine)"
    if [ ! -x "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" ]; then
        if [ "$DRY" -eq 1 ]; then
            echo "  would run install-wine-d2d.sh"
        else
            "$TOOLS/install-wine-d2d.sh"
        fi
    fi
    if [ ! -d "$BSA_PREFIX/drive_c" ]; then
        say "Creating $BSA_PREFIX with the patched Wine"
        cmd env WINEPREFIX="$BSA_PREFIX" WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml=' \
            "$HOME/.local/share/wine-d2d1-dcomp/bin/wineboot" -u
    fi
    ensure_router
    if [ -x "$TOOLS/install-browser-handler.sh" ] && [ "$DRY" -eq 0 ]; then
        PREFIX="$BSA_PREFIX" "$TOOLS/install-browser-handler.sh" >/dev/null 2>&1 || true
    fi
    ensure_reaper_wrapper
    setup_daw_compat
}

# ---------------------------------------------------------------- installer
find_installer_in() {
    p="$1"
    [ -d "$p" ] || return 0
    find "$p" -maxdepth 2 -type f \( -iname '*.exe' -o -iname '*.msi' \) 2>/dev/null | head -n1
}

installer_label() {
    case "$TYPE" in
        studio|uad) echo "UA Connect" ;;
        ilok) echo "PACE License Support" ;;
        bsa) echo "Black Salt Audio plugin" ;;
        bsa-hub) echo "Black Salt Audio Hub" ;;
        waves) echo "Waves Central" ;;
        repair) echo "repair an existing install" ;;
        eloy) echo "Eloy Drums" ;;
        audioloom) echo "AudioLoom/Moonbase" ;;
        eventide) echo "Eventide" ;;
        drumforge) echo "Drumforge" ;;
        cradle) echo "Cradle Hub" ;;
        smart|juce8|juce9) echo "plugin" ;;
        *) echo "Windows" ;;
    esac
}

# If the user points at a folder, show the installers in it and let them choose.
# No vendor/version filename is assumed.
choose_installer_in() {
    dir="$1"; label="$2"
    list="$TMP/installers.$$"
    find "$dir" -maxdepth 2 -type f \( -iname '*.exe' -o -iname '*.msi' \) 2>/dev/null | sort > "$list"
    n="$(wc -l < "$list" | tr -d ' ')"
    [ "${n:-0}" -gt 0 ] || return 0
    if [ "$n" -eq 1 ] || [ "$NO_ASK" -eq 1 ]; then
        if [ "$n" -gt 1 ]; then
            pref="$(grep -viE 'drivers only|installer cleanup|diagnostic|uninstall|readme' "$list" |                 grep -iE 'setup|install|license.?support|ua.?connect|hub|drum|plugin' | head -n1)"
            [ -n "$pref" ] && { printf '%s\n' "$pref"; return; }
        fi
        head -n1 "$list"
        return
    fi
    echo "Found multiple installers in $dir:" >&2
    nl -ba "$list" | sed 's/^/  /' >&2
    ask "Choose the $label installer [1-$n]:" choice
    case "${choice:-}" in ''|*[!0-9]*) die "invalid installer choice" ;; esac
    [ "$choice" -ge 1 ] && [ "$choice" -le "$n" ] || die "invalid installer choice"
    sed -n "${choice}p" "$list"
}

run_installer() {
    prefix="$1"; winebin="$2"; winepath="$3"; inst="$4"
    if [ "$DRY" -eq 1 ]; then
        win="Z:\\path\\$(basename "$inst")"
    else
        win="$(WINEPREFIX="$prefix" WINEDEBUG=-all "$winepath" -w "$inst")"
    fi
    case "$inst" in
        *.msi|*.MSI)
            say "Running MSI installer"
            echo "Waiting for the vendor installer to finish; click through its windows."
            CURRENT_STEP="installer: $(basename "$inst")"
            cmd env WINEPREFIX="$prefix" DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
                "$winebin" msiexec /i "$win"
            ;;
        *)
            say "Running installer: $(basename "$inst")"
            echo "Waiting for the vendor installer to finish; click through its windows."
            CURRENT_STEP="installer: $(basename "$inst")"
            cmd env WINEPREFIX="$prefix" DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
                "$winebin" "$win"
            ;;
    esac
}

PATCHED_INSTALLER=""
patch_bsa_installer() {
    inst="$1"
    PATCHED_INSTALLER="$inst"
    case "$inst" in *.msi|*.MSI) return ;; esac
    if grep -aq 'JUCE v8\.' "$inst" 2>/dev/null; then
        printf 'Installer is JUCE 8; patching it to software rendering\n' >&2
        cp -a "$inst" "$TMP/patched-installer.exe"
        if [ "$DRY" -eq 1 ]; then
            printf '  would patch %s\n' "$TMP/patched-installer.exe" >&2
        else
            if ! python3 "$TOOLS/patch-juce-software.py" "$TMP/patched-installer.exe" --apply >/dev/null 2>&1; then
                printf 'Patch failed; using original installer\n' >&2
                return
            fi
        fi
        PATCHED_INSTALLER="$TMP/patched-installer.exe"
    fi
}

patch_new_plugins() {
    prefix="$1"; since="$2"
    vst="$prefix/drive_c/Program Files/Common Files/VST3"
    [ -d "$vst" ] || return 0
    say "Checking newly installed JUCE plugins for the software renderer patch"
    find "$vst" -type f -cnewer "$since" \( -iname '*.vst3' -o -iname '*.dll' \) 2>/dev/null |
    while IFS= read -r f; do
        [ -e "$f.orig" ] && continue
        out="$(python3 "$TOOLS/patch-juce-software.py" "$f" 2>&1 || true)"
        case "$out" in
            *"table file:"*)
                echo "  patching $(basename "$f")"
                [ "$DRY" -eq 1 ] || python3 "$TOOLS/patch-juce-software.py" "$f" --apply >/dev/null 2>&1 || true
                ;;
        esac
    done
}

sync_prefix() {
    prefix="$1"
    command -v yabridgectl >/dev/null 2>&1 || { echo "yabridgectl missing; run yabridgectl sync later." >&2; return; }
    dir="$prefix/drive_c/Program Files/Common Files/VST3"
    [ -d "$dir" ] || return 0
    say "Registering plugins with yabridge"
    cmd yabridgectl add "$dir" 2>/dev/null || true
    cmd yabridgectl sync || true
}

# ------------------------------------------------------- smart prefix chooser
is_patched_prefix() {
    case "${1%/}" in
        "$HOME/.wine-bsa"|"$SLATE_PREFIX") return 0 ;;
    esac
    return 1
}

detect_features() {
    inst="$1"
    base="$(basename "$inst" | tr 'A-Z' 'a-z')"
    case "$base" in
        *amped*omni*|*wavebreaker*) NEEDS_D2D=1 ;;
        *mldrums*|*amped*roots*) NEEDS_D2D=0 ;;
        *eiosis*|*e2deesser*) USES_ILOK=1; ILOK_CLOUD=1 ;;
        *eventide*) NEEDS_D2D=1 ;;
    esac
    if grep -aqiE 'd2d1\.dll|D2D1CreateFactory|Direct2D' "$inst" 2>/dev/null; then
        NEEDS_D2D=1
    fi
    if grep -aqiE 'iLok|PACE' "$inst" 2>/dev/null; then
        USES_ILOK=1
    fi
}

choose_target() {
    [ "$TYPE" = smart ] || [ "$TYPE" = eventide ] || return 0
    [ "$TYPE" = eventide ] && NEEDS_D2D=1
    detect_features "$INSTALLER"
    case "$TARGET" in
        d2d) TARGET=slate; NEEDS_D2D=1 ;;
        cloud) TARGET=slate; USES_ILOK=1; ILOK_CLOUD=1 ;;
        system|slate) ;;
        "") ;;
        *) die "unknown --target '$TARGET' (system|d2d|cloud|slate)" ;;
    esac
    if [ -z "$TARGET" ]; then
        if [ "$NO_ASK" -eq 0 ]; then
            if [ "$NEEDS_D2D" -eq 1 ]; then
                ask "Does the GUI need Direct2D/patched Wine? [Y/n]:" ans
            else
                ask "Does the GUI need Direct2D/patched Wine? [y/N]:" ans
            fi
            case "${ans:-}" in
                "") ;;
                y|Y|yes|YES) NEEDS_D2D=1 ;;
                n|N|no|NO) NEEDS_D2D=0 ;;
                *) die "answer yes or no" ;;
            esac
            if [ "$USES_ILOK" -eq 1 ]; then
                ask "Does it use iLok/PACE? [Y/n]:" ans
            else
                ask "Does it use iLok/PACE? [y/N]:" ans
            fi
            case "${ans:-}" in
                "") ;;
                y|Y|yes|YES) USES_ILOK=1 ;;
                n|N|no|NO) USES_ILOK=0 ;;
                *) die "answer yes or no" ;;
            esac
            if [ "$USES_ILOK" -eq 1 ]; then
                ask "Is it iLok Cloud (not local/machine)? [y/N]:" ans
                case "${ans:-}" in
                    y|Y|yes|YES) ILOK_CLOUD=1 ;;
                    *) ILOK_CLOUD=0 ;;
                esac
            fi
        fi
        if [ "$NEEDS_D2D" -eq 1 ] || [ "$ILOK_CLOUD" -eq 1 ]; then
            TARGET=slate
        else
            TARGET=system
        fi
    fi
    if [ "$TARGET" = slate ]; then
        [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
        PATCH=0
        WINE_BIN="$PATCHED_WINE_ROOT/bin/wine"
        WINE_PATH="$PATCHED_WINE_ROOT/bin/winepath"
    else
        [ -z "$PREFIX" ] && PREFIX="$HOME/.wine"
        WINE_BIN=wine
        WINE_PATH=winepath
        [ "$NEEDS_D2D" -eq 1 ] && PATCH=1
    fi
    echo "  renderer: $([ "$NEEDS_D2D" -eq 1 ] && echo 'Direct2D / patched Wine' || echo 'system Wine')"
    if [ "$USES_ILOK" -eq 1 ]; then
        echo "  iLok:     $([ "$ILOK_CLOUD" -eq 1 ] && echo 'Cloud (needs ~/.wine-slate)' || echo 'local/machine')"
    fi
    return 0
}

ensure_slate_prefix() {
    case "$TYPE" in
        smart|uad|ilok|studio) ;;
        *) return 0 ;;
    esac
    if [ "$TYPE" = smart ] && [ "$TARGET" != slate ]; then return 0; fi
    if [ ! -d "$PREFIX/drive_c" ]; then
        say "Creating $PREFIX with patched Wine"
        cmd env WINEPREFIX="$PREFIX" WINEDEBUG=-all "$PATCHED_WINE_ROOT/bin/wineboot" -u
    fi
    if [ "$ILOK_CLOUD" -eq 1 ] && [ ! -x "$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ]; then
        echo "WARNING: iLok Cloud selected, but License Support is not installed in $PREFIX." >&2
        echo "Install the current PACE License Support there and open the cloud session (SLATE.md)." >&2
    fi
}

# ------------------------------------------------------------------- values
category_name() {
    case "$1" in
        studio) echo "first-time studio setup (iLok/PACE + UAD)" ;;
        check) echo "prerequisites / doctor" ;;
        ilok) echo "iLok / PACE licensing" ;;
        native) echo "Native Instruments / Kontakt 8 (ni-wine)" ;;
        cradle) echo "Cradle Hub / GGD browser redirect" ;;
        optimize) echo "optimize plugin startup + REAPER list" ;;
        desktop) echo "install/repair desktop launchers" ;;
        diagnose) echo "diagnose existing setup" ;;
        slatehelp) echo "Slate / JST / iLok Cloud help" ;;
        bsa) echo "Black Salt Audio plugin" ;;
        bsa-hub) echo "Black Salt Audio Hub (install + patch)" ;;
        waves) echo "Waves Central" ;;
        repair) echo "repair an existing install" ;;
        audioloom) echo "AudioLoom/Moonbase JUCE 8" ;;
        eventide) echo "Eventide JUCE 8" ;;
        drumforge) echo "Drumforge JUCE 8" ;;
        eloy) echo "Eloy Drums (JUCE 9)" ;;
        juce8) echo "other JUCE 8" ;;
        juce9) echo "other newer JUCE" ;;
        smart) echo "smart install (D2D / iLok-aware)" ;;
        uad) echo "UAD / UA Connect + PACE" ;;
        *) echo "" ;;
    esac
}

if [ -z "$TYPE" ]; then
    cat <<'EOF'
What do you want to do?

  FIRST-TIME SETUP
   0) Check prerequisites / doctor (start here)
   1) Studio setup: iLok/PACE, then UAD/UA Connect (recommended)
   2) iLok/PACE licensing only
   3) Slate / JST / cloud iLok help
   4) Kontakt 8 / Native Instruments (ni-wine)
   5) Cradle Hub / GGD browser redirect

  INSTALL A PLUGIN
   6) Smart install (D2D / iLok-aware prefix choice)
   7) UAD / UA Connect only (assumes iLok is set up)
   8) Black Salt Audio plugin (Mix Bus, Clipper, CR-1, Silencer, ...)
   9) Eloy Drums (JUCE 9)
  10) Another JUCE 8 plugin
  11) Another newer JUCE plugin
  12) AudioLoom / Moonbase JUCE 8
  13) Eventide JUCE 8
  14) Drumforge JUCE 8
  15) Black Salt Audio Hub (install + patch official installer)

  FIX / CHECK
  16) Diagnose my existing setup
  17) Optimize plugin load times + clean REAPER list
  18) Repair desktop launchers (iLok, UA Connect, BSA Hub, Cradle)
  19) Waves Central (new prefix + PowerShell shim)
  20) Repair an existing install (wrong fix, GUI, prefix, cache)
EOF
    ask "Choice [0-20]:" choice
    case "$choice" in
        0) TYPE=check ;;
        1) TYPE=studio ;;
        2) TYPE=ilok ;;
        3) TYPE=slatehelp ;;
        4) TYPE=native ;;
        5) TYPE=cradle ;;
        6) TYPE=smart ;;
        7) TYPE=uad ;;
        8) TYPE=bsa ;;
        9) TYPE=eloy ;;
        10) TYPE=juce8 ;;
        11) TYPE=juce9 ;;
        12) TYPE=audioloom ;;
        13) TYPE=eventide ;;
        14) TYPE=drumforge ;;
        15) TYPE=bsa-hub ;;
        16) TYPE=diagnose ;;
        17) TYPE=optimize ;;
        18) TYPE=desktop ;;
        19) TYPE=waves ;;
        20) TYPE=repair ;;
        *) die "invalid choice" ;;
    esac
fi

case "$TYPE" in
    check|studio|ilok|uad|native|cradle|slatehelp|diagnose|optimize|desktop|bsa|bsa-hub|waves|repair|audioloom|eventide|drumforge|eloy|juce8|juce9|smart) ;;
    *) die "unknown --type '$TYPE' (try --help)" ;;
esac

# Default prefix before the installer prompt so detection sees the right one.
case "$TYPE" in
    studio|ilok|uad) [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX" ;;
    native)          [ -z "$PREFIX" ] && PREFIX="$HOME/.wine-ni" ;;
    cradle)          [ -z "$PREFIX" ] && PREFIX="$HOME/.wine" ;;
    bsa-hub)         [ -z "$PREFIX" ] && PREFIX="$BSA_PREFIX" ;;
    waves)           [ -z "$PREFIX" ] && PREFIX="$HOME/.wine-waves" ;;
esac

needs_installer() {
    case "$TYPE" in
        bsa|bsa-hub|waves|audioloom|eventide|drumforge|eloy|juce8|juce9|smart) return 0 ;;
        uad|studio)
            [ -f "$PREFIX/drive_c/Program Files/UA Connect/UA Connect.exe" ] && return 1
            return 0 ;;
        cradle) [ -n "$INSTALLER" ] && return 0; return 1 ;;
        *) return 1 ;;
    esac
}

if needs_installer && [ -z "$INSTALLER" ]; then
    ask "Provide the location of the $(installer_label) installer (.exe/.msi or folder):" INSTALLER
elif [ "$TYPE" = uad ] && [ -z "$INSTALLER" ]; then
    echo "UA Connect is already installed in $PREFIX; skipping installer prompt."
elif [ "$TYPE" = cradle ] && [ -z "$INSTALLER" ]; then
    echo "Cradle Hub is not being installed now (pass --installer to add it)."
fi

if [ -n "$INSTALLER" ]; then
    # strip quotes pasted into the prompt
    case "$INSTALLER" in
        \"*\") INSTALLER="${INSTALLER#\"}"; INSTALLER="${INSTALLER%\"}" ;;
        \'*\') INSTALLER="${INSTALLER#\'}"; INSTALLER="${INSTALLER%\'}" ;;
    esac

    if [ -d "$INSTALLER" ]; then
        found="$(choose_installer_in "$INSTALLER" "$(installer_label)")"
        [ -n "$found" ] || die "no .exe or .msi found in $INSTALLER"
        echo "Using installer inside folder: $found"
        INSTALLER="$found"
    fi
    [ -f "$INSTALLER" ] || die "installer not found: $INSTALLER"
fi

# PACE is required for iLok/UAD. Ask once, but allow "already installed".
case "$TYPE" in
    ilok|uad|studio)
        if [ -z "$LICENSE_INSTALLER" ] && \
           [ ! -f "$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ]; then
            ask "Provide the location of the PACE License Support installer (.exe or folder, blank to skip):" LICENSE_INSTALLER
        fi
        if [ -n "$LICENSE_INSTALLER" ]; then
            case "$LICENSE_INSTALLER" in
                \"*\") LICENSE_INSTALLER="${LICENSE_INSTALLER#\"}"; LICENSE_INSTALLER="${LICENSE_INSTALLER%\"}" ;;
                \'*\') LICENSE_INSTALLER="${LICENSE_INSTALLER#\'}"; LICENSE_INSTALLER="${LICENSE_INSTALLER%\'}" ;;
            esac
            if [ -d "$LICENSE_INSTALLER" ]; then
                found="$(choose_installer_in "$LICENSE_INSTALLER" "PACE License Support")"
                [ -n "$found" ] && LICENSE_INSTALLER="$found"
            fi
            [ -f "$LICENSE_INSTALLER" ] || die "PACE installer not found: $LICENSE_INSTALLER"
        fi
        ;;
esac

case "$TYPE" in
    studio|ilok)
        if [ -z "$ILOK_ACCOUNT" ] && [ "$NO_ASK" -eq 0 ] && [ -t 0 ]; then
            ask "iLok account ID for automatic cloud reopen (blank to skip):" ILOK_ACCOUNT
        fi
        ;;
esac

choose_target
case "$TYPE" in
    studio|ilok|uad) PATCH=0; [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX" ;;
    check|native|cradle|diagnose|slatehelp|optimize|desktop|bsa-hub|waves|repair|eloy|juce9) PATCH=0 ;;
esac

say "Setup plan"
echo "  category:  $(category_name "$TYPE")"
echo "  installer: ${INSTALLER:-<none>}"
[ -n "$LICENSE_INSTALLER" ] && echo "  PACE:      $LICENSE_INSTALLER"
install_wine_warmup() {
    if [ ! -x "$TOOLS/install-wine-warmup.sh" ]; then
        echo "WARNING: install-wine-warmup.sh not found" >&2
        return 0
    fi
    if [ "$DRY" -eq 1 ]; then
        if [ -n "$ILOK_ACCOUNT" ]; then
            "$TOOLS/install-wine-warmup.sh" --dry-run --ilok-account "$ILOK_ACCOUNT"
        else
            "$TOOLS/install-wine-warmup.sh" --dry-run
        fi
    else
        if [ -n "$ILOK_ACCOUNT" ]; then
            "$TOOLS/install-wine-warmup.sh" --ilok-account "$ILOK_ACCOUNT" || true
        else
            "$TOOLS/install-wine-warmup.sh" || true
        fi
    fi
}

install_desktop_entries() {
    if [ ! -x "$TOOLS/install-desktop-entries.sh" ]; then
        echo "WARNING: install-desktop-entries.sh not found" >&2
        return 0
    fi
    if [ "$DRY" -eq 1 ]; then
        "$TOOLS/install-desktop-entries.sh" --dry-run
    else
        "$TOOLS/install-desktop-entries.sh" || true
    fi
}

check_setup() {
    CHECK="$TOOLS/check-prerequisites.sh"
    if [ ! -f "$CHECK" ]; then
        if [ "$DRY" -eq 1 ]; then
            echo "  helper cache is incomplete; a real run will download check-prerequisites.sh"
            return 0
        fi
        ensure_tools
    fi
    if [ ! -f "$CHECK" ]; then
        die "check-prerequisites.sh is missing from $TOOLS. Remove that folder and rerun."
    fi
    chmod +x "$CHECK" 2>/dev/null || true
    if [ "$DRY" -eq 1 ]; then
        sh "$CHECK" --dry-run
    elif [ "$FIX_DEPS" -eq 1 ] || [ "$NO_ASK" -eq 0 ]; then
        if [ "$NO_ASK" -eq 1 ]; then
            sh "$CHECK" --fix --yes
        else
            sh "$CHECK" --fix
        fi
    else
        sh "$CHECK"
    fi
}

repair_setup() {
    if [ -z "$REPAIR_KIND" ] && [ "$NO_ASK" -eq 1 ]; then
        REPAIR_KIND=diagnose
    fi
    if [ -z "$REPAIR_KIND" ]; then
        say "What needs fixing?"
        cat <<'EOF'
  1) Blank/white GUI or mouse clicks ignored
  2) Prefix needs DXVK/browser/focus/yabridge repair
  3) BSA plugin is in the wrong prefix
  4) Slate GUI/GPU rendering
  5) Plugin is missing from REAPER
  6) iLok/PACE plugin hangs before its window
  7) UAD components are missing
  8) Waves PowerShell/launcher problem
  9) Desktop launchers/duplicates
 10) Full prerequisite/prefix diagnosis
EOF
        ask "Choice [1-10]:" rchoice
        case "$rchoice" in
            1) REPAIR_KIND=gui ;;
            2) REPAIR_KIND=prefix ;;
            3) REPAIR_KIND=bsa-move ;;
            4) REPAIR_KIND=slate ;;
            5) REPAIR_KIND=reaper ;;
            6) REPAIR_KIND=ilok ;;
            7) REPAIR_KIND=uad ;;
            8) REPAIR_KIND=waves ;;
            9) REPAIR_KIND=desktop ;;
            10) REPAIR_KIND=diagnose ;;
            *) die "invalid repair choice" ;;
        esac
    fi

    case "$REPAIR_KIND" in
        gui)
            [ -n "$PLUGIN_PATH" ] || ask "Path to the plugin .vst3:" PLUGIN_PATH
            BIN="$PLUGIN_PATH"
            if [ -d "$BIN" ]; then
                BIN="$(find "$BIN/Contents" -type f -name '*.vst3' 2>/dev/null | head -n1)"
            fi
            [ -n "$BIN" ] && [ -f "$BIN" ] || die "plugin binary not found: $PLUGIN_PATH"
            say "Patching installed plugin: $BIN"
            if [ "$DRY" -eq 1 ]; then
                echo "  would run patch-juce-software.py --apply"
            else
                python3 "$TOOLS/patch-juce-software.py" "$BIN" --apply || true
                command -v yabridgectl >/dev/null 2>&1 && yabridgectl sync --prune || true
            fi
            echo "Reopen the plugin in the DAW. Revert with:"
            echo "  python3 $TOOLS/patch-juce-software.py '$BIN' --revert"
            ;;
        prefix)
            if [ -z "${PREFIX:-}" ]; then ask "Wine prefix to repair:" PREFIX; fi
            [ -d "$PREFIX/drive_c" ] || die "prefix not found: $PREFIX"
            say "Repairing prefix: $PREFIX"
            if [ "$DRY" -eq 1 ]; then
                "$TOOLS/setup-juce-wine-plugins.sh" --prefix "$PREFIX" --reaper --dry-run
            else
                "$TOOLS/setup-juce-wine-plugins.sh" --prefix "$PREFIX" --reaper
            fi
            ;;
        bsa-move)
            say "Moving BSA to ~/.wine-bsa"
            if [ "$DRY" -eq 1 ]; then echo "  would run setup-bsa-prefix.sh"; else "$TOOLS/setup-bsa-prefix.sh"; fi
            ;;
        slate)
            say "Switching Slate plugins to CPU rendering"
            if [ "$DRY" -eq 1 ]; then echo "  would run slate-cpu-render.sh"; else "$TOOLS/slate-cpu-render.sh"; fi
            ;;
        reaper)
            say "Refreshing yabridge links and REAPER cache"
            if [ "$DRY" -eq 0 ]; then
                yabridgectl sync --prune || true
                if pgrep -x reaper >/dev/null 2>&1; then
                    echo "Close REAPER, then run:"
                    echo "  python3 $TOOLS/clean-reaper-plugin-cache.py"
                else
                    python3 "$TOOLS/clean-reaper-plugin-cache.py" || true
                fi
            else
                echo "  would sync yabridge and clean REAPER cache"
            fi
            ;;
        ilok)
            say "Checking iLok/PACE"
            if [ "$DRY" -eq 1 ]; then echo "  would run check-ilok.sh"; else
                WINEPREFIX="${PREFIX:-$SLATE_PREFIX}" "$TOOLS/check-ilok.sh" || true
            fi
            ;;
        uad)
            say "Starting the UAD component watcher"
            if [ "$DRY" -eq 1 ]; then echo "  would start uad-watch-install.sh"; else
                if [ -x "$HOME/.local/bin/uad-watch-install.sh" ]; then
                    setsid env WINEPREFIX="$SLATE_PREFIX" sh "$HOME/.local/bin/uad-watch-install.sh" >"$HOME/.uad-watch.log" 2>&1 </dev/null &
                    echo "Watcher started: ~/.uad-watch.log"
                else
                    echo "uad-watch-install.sh is not installed. Run --type uad first."
                fi
            fi
            ;;
        waves)
            say "Repairing the Waves PowerShell shim"
            if [ "$DRY" -eq 1 ]; then echo "  would install shim and refresh launchers"; else
                "$TOOLS/install-waves-powershell-shim.sh" --prefix "$HOME/.wine-waves" || true
                install_desktop_entries
            fi
            ;;
        desktop)
            say "Repairing desktop launchers"
            if [ "$DRY" -eq 1 ]; then echo "  would rebuild launchers"; else
                ensure_reaper_wrapper
                install_desktop_entries
            fi
            ;;
        diagnose)
            check_setup
            ;;
        *)
            die "unknown repair kind: $REPAIR_KIND"
            ;;
    esac
}

optimize_setup() {
    say "Optimizing Wine plugin startup"
    ensure_reaper_wrapper
    setup_daw_compat

    install_wine_warmup
    install_desktop_entries

    if [ -x "$TOOLS/slim-wine-fonts.sh" ] && [ -d "$HOME/.wine-eloy/drive_c" ]; then
        if [ "$DRY" -eq 1 ]; then
            "$TOOLS/slim-wine-fonts.sh" --prefix "$HOME/.wine-eloy" --dry-run | tail -5
        else
            "$TOOLS/slim-wine-fonts.sh" --prefix "$HOME/.wine-eloy" | tail -5
        fi
    fi

    if [ -x "$TOOLS/install-yabridge-groups.sh" ]; then
        if [ "$DRY" -eq 1 ]; then
            "$TOOLS/install-yabridge-groups.sh" --dry-run
        else
            "$TOOLS/install-yabridge-groups.sh" || true
        fi
    fi

    if pgrep -x reaper >/dev/null 2>&1; then
        echo
        echo "REAPER is open. The stale VST-cache cleanup needs REAPER closed."
        echo "Run this after closing it:"
        echo "  python3 \"$TOOLS/clean-reaper-plugin-cache.py\""
    elif [ -x "$TOOLS/clean-reaper-plugin-cache.py" ] || [ -f "$TOOLS/clean-reaper-plugin-cache.py" ]; then
        say "Cleaning stale REAPER VST cache entries"
        if [ "$DRY" -eq 1 ]; then
            python3 "$TOOLS/clean-reaper-plugin-cache.py" --dry-run | tail -12
        else
            python3 "$TOOLS/clean-reaper-plugin-cache.py" | tail -12
        fi
    fi

    cat <<EOF

Optimization applied:
  - Wine servers/services start at login (no GUI)
  - UAD, BSA and Canvas plugins share one host per family
  - large unused CJK fonts moved out of ~/.wine-eloy
  - REAPER gets WINEDEBUG=-all and YABRIDGE_DEBUG_LEVEL=0
  - stale VST cache entries are removed when REAPER is closed

Restart REAPER to pick up the grouped hosts and the cleaner list.
Undo groups with: $TOOLS/install-yabridge-groups.sh --remove
Restore fonts with: $TOOLS/slim-wine-fonts.sh --prefix ~/.wine-eloy --restore
EOF
}

case "$TYPE" in
    bsa|bsa-hub) echo "  prefix:    $BSA_PREFIX (patched Wine)" ;;
    waves) echo "  prefix:    ${PREFIX:-$HOME/.wine-waves} (system Wine)" ;;
    smart|eventide) echo "  prefix:    $PREFIX ($([ "$TARGET" = slate ] && echo patched || echo system) Wine)" ;;
    studio|ilok|uad) echo "  prefix:    ${PREFIX:-$SLATE_PREFIX} (patched Wine)" ;;
    native) echo "  prefix:    ${PREFIX:-$HOME/.wine-ni} (ni-wine)" ;;
    cradle) echo "  prefix:    ${PREFIX:-$HOME/.wine} (system Wine)" ;;
    check|diagnose|slatehelp|optimize|desktop|repair) echo "  prefix:    all known prefixes" ;;
    *)   echo "  prefix:    ${PREFIX:-$ELOY_PREFIX} (system Wine)" ;;
esac
echo "  patch:     $([ "$PATCH" -eq 1 ] && echo yes || echo no)"

if [ "$DRY" -eq 1 ]; then
    echo "  (dry run; no changes)"
fi

# ------------------------------------------------------------- prefix safety
# The wizard may create or update its target prefix. It must never run the
# patched Wine against ~/.wine or any existing vendor prefix.
preflight_safety() {
    say "Prefix safety"
    for pfx in "$HOME/.wine" "$HOME/.wine-ni" "$HOME/.wine-eloy" "$HOME/.wine-bsa" "$HOME/.wine-slate"; do
        [ -d "$pfx" ] && echo "  existing: $pfx (left untouched unless it is the target)"
    done
    if [ "$TYPE" = bsa ] || [ "$TYPE" = bsa-hub ]; then
        if [ -n "${WINEPREFIX:-}" ] && [ "${WINEPREFIX%/}" != "${BSA_PREFIX%/}" ]; then
            die "WINEPREFIX=$WINEPREFIX but BSA must use $BSA_PREFIX"
        fi
        target="$BSA_PREFIX"
        echo "  target:   $target (patched Wine only)"
    else
        target="${PREFIX:-$ELOY_PREFIX}"
        case "$TYPE" in
            check|diagnose|slatehelp|optimize|desktop|repair)
                echo "  target:   all known prefixes (safe changes)"
                return 0 ;;
        esac
        case "${target%/}" in
            "$HOME/.wine-bsa") die "non-BSA plugins must not be installed into .wine-bsa" ;;
        esac
        if is_patched_prefix "$target"; then
            echo "  target:   $target (patched Wine)"
        else
            echo "  target:   $target (system Wine)"
        fi
        if [ -f "$target/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ]; then
            echo "  note:     iLok/PACE detected. Run ./check-ilok.sh after install;"
            echo "            an unlicensed PACE plugin hangs at load by design."
        fi
    fi
    if command -v lsattr >/dev/null 2>&1; then
        wuser="$target/drive_c/users/$USER"
        [ -d "$wuser" ] || wuser="$(find "$target/drive_c/users" -maxdepth 1 -mindepth 1 -type d \
            ! -name Public ! -name Default ! -name 'All Users' 2>/dev/null | head -n1)"
        for d in "$wuser/AppData/Local" "$target/drive_c/ProgramData"; do
            [ -d "$d" ] || continue
            a="$(lsattr -d "$d" 2>/dev/null | awk '{print $1}')"
            case "$a" in
                *[ai]*)
                    msg="filesystem attribute '$a' on $d blocks installs and renames.
       Fix it, then rerun: sudo chattr -a \"$d\"  (use -i for immutable)"
                    if [ "$DRY" -eq 1 ]; then
                        echo "WARNING: $msg" >&2
                    else
                        die "$msg"
                    fi
                    ;;
            esac
        done
    fi
    if command -v pgrep >/dev/null 2>&1; then
        for pid in $(pgrep -f 'services\.exe' 2>/dev/null); do
            [ "$pid" = "$$" ] && continue
            exe="$(readlink "/proc/$pid/exe" 2>/dev/null)"
            case "$exe" in
                "$HOME/.local/share/wine-d2d1-dcomp"/*)
                    pre="$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^WINEPREFIX=//p')"
                    if [ "${pre:-}" != "$BSA_PREFIX" ] && [ "${pre:-}" != "$SLATE_PREFIX" ]; then
                        echo "WARNING: patched Wine started services.exe outside .wine-bsa" >&2
                        echo "         pid $pid prefix ${pre:-<default ~/.wine>}; run ./check-ilok.sh" >&2
                    fi
                    ;;
            esac
        done
    fi
}

# -------------------------------------------------------------------- checks
if [ "$TYPE" != bsa ] && [ "$TYPE" != uad ] && [ "$TYPE" != ilok ] && [ "$TYPE" != studio ] && [ "$TYPE" != native ] && command -v wine >/dev/null 2>&1; then
    wv="$(wine --version 2>/dev/null | sed -E 's/.*wine-([0-9]+).*/\1/' || echo 0)"
    case "$wv" in ''|*[!0-9]*) wv=0 ;; esac
    if [ "$wv" -lt 10 ]; then
        echo "WARNING: system Wine is $(wine --version 2>/dev/null)." >&2
        echo "AudioLoom/Eventide/Drumforge/Eloy usually need Wine 10/11." >&2
        echo "See DEBIAN-UBUNTU.md for WineHQ instructions." >&2
    fi
fi
preflight_safety
check_base
case "$TYPE" in
    check|bsa-hub|waves|uad|ilok|studio|native|cradle|diagnose|slatehelp|optimize|desktop|repair) : ;;  # no winetricks step
    *) if [ "$TARGET" = slate ]; then :; else ensure_current_winetricks; fi ;;
esac
ensure_tools

ensure_patched_wine() {
    [ -x "$PATCHED_WINE_ROOT/bin/wine" ] && return 0
    say "Installing the patched D2D Wine"
    if [ "$DRY" -eq 1 ]; then
        echo "  would run install-wine-d2d.sh"
        return 0
    fi
    [ -x "$TOOLS/install-wine-d2d.sh" ] || die "install-wine-d2d.sh missing from $TOOLS"
    "$TOOLS/install-wine-d2d.sh"
}

start_pace() {
    [ -x "$PATCHED_WINE_ROOT/bin/wine" ] || return 0
    env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
        sc start PaceLicenseDServices >/dev/null 2>&1 || true
}

open_ilok_cloud() {
    ILOKTOOL="$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe"
    [ -f "$ILOKTOOL" ] || return 0
    if [ "$DRY" -eq 1 ]; then
        echo "  would offer to open the iLok Cloud session"
        return 0
    fi
    ask "Open an iLok Cloud session now? [y/N]:" ans
    case "${ans:-}" in
        y|Y|yes|YES) ;;
        *) return 0 ;;
    esac
    ask "iLok account (email):" acct
    [ -n "${acct:-}" ] || { echo "No account entered."; return 0; }
    printf 'iLok password (not echoed): '
    if [ -t 0 ]; then stty -echo; fi
    IFS= read -r pass
    if [ -t 0 ]; then stty echo; fi
    printf '\n'
    env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" "$ILOKTOOL" \
        cloud --open --account "$acct" --password "$pass" || true
    unset pass
    echo
    echo "WAITING: iLok Cloud session..."
    echo "Cloud status:"
    env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" "$ILOKTOOL" \
        cloud --status 2>/dev/null | tail -n 3 || true
}

install_ilok() {
    [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
    TARGET=slate
    ensure_patched_wine
    ensure_slate_prefix
    ensure_router
    ensure_reaper_wrapper
    setup_daw_compat

    ILOKTOOL="$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe"
    if [ -n "$LICENSE_INSTALLER" ]; then
        # Some current PACE installers fail under Wine (seen: exit 67 on
        # Fedora). Continue so we can check whether iloktool actually landed,
        # then point at the tested 5.10.5 build if it did not.
        run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
            "$PATCHED_WINE_ROOT/bin/winepath" "$LICENSE_INSTALLER" || true
        if [ "$DRY" -eq 0 ] && [ ! -f "$ILOKTOOL" ]; then
            echo "PACE installer did not install iloktool.exe in $PREFIX." >&2
            echo "The current installer can fail under Wine. Try the tested" >&2
            echo "PACE License Support 5.10.5 package and choose" >&2
            echo "'License Support Win64.exe' (not the MSI or LicenseSupport.exe):" >&2
            echo "  $0 --type ilok --license-installer '/path/to/License Support Win64.exe'" >&2
            exit 1
        fi
    elif [ ! -f "$ILOKTOOL" ]; then
        echo "WARNING: PACE License Support is not installed in $PREFIX." >&2
        echo "Download the current PACE License Support from iLok.com and rerun:" >&2
        echo "  $0 --type ilok --license-installer '/path/to/installer.exe'" >&2
    else
        say "PACE License Support is already installed"
    fi
    start_pace

    if [ -x "$TOOLS/check-ilok.sh" ]; then
        say "Checking iLok/PACE"
        if [ "$DRY" -eq 1 ]; then
            echo "  would run check-ilok.sh with WINEPREFIX=$PREFIX"
        else
            WINEPREFIX="$PREFIX" "$TOOLS/check-ilok.sh" || true
        fi
    fi

    ILM="$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iLok License Manager.exe"
    if [ -f "$ILM" ] && [ "$DRY" -eq 0 ]; then
        setsid env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" "$ILM" \
            >/tmp/ilok-manager.log 2>&1 </dev/null &
        echo "iLok License Manager launched."
        echo "WAITING: sign in to iLok and let the database repair finish."
    fi
    if [ "$DRY" -eq 0 ] && [ "$NO_ASK" -eq 0 ] && [ -t 0 ]; then
        printf 'Press Enter when iLok sign-in and the database repair are finished... '
        IFS= read -r _
    fi
    if [ "$CLOUD_OPEN" -eq 1 ]; then
        open_ilok_cloud
    fi
    install_wine_warmup
    install_desktop_entries

    cat <<EOF

iLok setup location: $PREFIX

Next:
  1. Sign in to iLok License Manager with the account that owns your licenses.
  2. Wait for "Operation in progress" to finish (it rebuilds machine bindings).
  3. Activate local licenses, or open one iLok Cloud session.
  4. Run this to confirm:
       WINEPREFIX="$PREFIX" "$TOOLS/check-ilok.sh"
  5. Then set up UAD:
       $0 --type uad --installer '/path/to/UA_Connect.exe'

Only one iLok Cloud session can be open per machine. Keep cloud-licensed
plugins (Slate/JST/UAD) in $PREFIX.
EOF
}

install_uad() {
    [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
    TARGET=slate
    ensure_patched_wine
    ensure_slate_prefix
    ensure_router
    ensure_reaper_wrapper
    setup_daw_compat

    ILOKTOOL="$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe"
    if [ ! -f "$ILOKTOOL" ] && [ -n "$LICENSE_INSTALLER" ]; then
        say "Installing PACE first"
        run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
            "$PATCHED_WINE_ROOT/bin/winepath" "$LICENSE_INSTALLER" || true
        if [ "$DRY" -eq 0 ] && [ ! -f "$ILOKTOOL" ]; then
            echo "PACE installer did not install iloktool.exe." >&2
            echo "Use the tested PACE 5.10.5 'License Support Win64.exe' installer." >&2
            exit 1
        fi
    fi
    if [ ! -f "$ILOKTOOL" ]; then
        echo "WARNING: PACE is not installed in $PREFIX." >&2
        echo "Install it first (recommended): $0 --type ilok" >&2
        echo "UA Connect can still be installed, but plugins will not license." >&2
    fi

    UA_EXE="$PREFIX/drive_c/Program Files/UA Connect/UA Connect.exe"
    if [ -n "$INSTALLER" ]; then
        run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
            "$PATCHED_WINE_ROOT/bin/winepath" "$INSTALLER"
    elif [ -f "$UA_EXE" ]; then
        say "Using the existing UA Connect install"
    else
        die "UA Connect is not installed in $PREFIX; pass --installer"
    fi
    start_pace

    if [ "$DRY" -eq 0 ]; then
        mkdir -p "$HOME/.local/bin"
        for helper in uad-capture.sh uad-install-captured.sh uad-watch-install.sh; do
            if [ -x "$TOOLS/$helper" ]; then
                cp "$TOOLS/$helper" "$HOME/.local/bin/$helper"
                chmod +x "$HOME/.local/bin/$helper"
            fi
        done
    else
        echo "  would install uad-capture.sh, uad-install-captured.sh and uad-watch-install.sh to ~/.local/bin"
    fi

    if [ "$DRY" -eq 0 ]; then
        if [ -x "$HOME/.local/bin/uad-watch-install.sh" ]; then
            # The watcher must use the same prefix as UA Connect, not ~/.wine.
            setsid env WINEPREFIX="$PREFIX" sh "$HOME/.local/bin/uad-watch-install.sh" \
                >"$HOME/.uad-watch.log" 2>&1 &
            echo "Auto-installer started; log: ~/.uad-watch.log"
        fi
        if [ -f "$UA_EXE" ]; then
            setsid env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
                "C:\\Program Files\\UA Connect\\UA Connect.exe" \
                >/tmp/uad-uaconnect.log 2>&1 </dev/null &
            echo "UA Connect launched."
            echo "WAITING: sign in to UA Connect, then click Download / Download All."
        fi
    else
        echo "  would start uad-watch-install.sh and UA Connect"
    fi

    install_wine_warmup
    install_desktop_entries

    cat <<EOF

UAD setup complete in $PREFIX.

Next:
  1. Sign in to UA Connect if needed.
  2. Click Download / Download All for a licensed plugin.
     The background auto-installer installs the components as they arrive.
  3. If auto-install did not start, run:
       WINEPREFIX="$PREFIX" uad-watch-install.sh
  4. Rescan VST3 in the DAW.

Only plugins shown as licensed/activatable in UA Connect can load. "License
Missing" needs the corresponding UA/iLok entitlement. See UAD.md.
EOF
}

ensure_dotnet() {
    DOTNET_BIN=""
    if command -v dotnet >/dev/null 2>&1 && dotnet --list-sdks 2>/dev/null | grep -qE '^10\.'; then
        DOTNET_BIN="$(command -v dotnet)"
    elif [ -x "$HOME/.dotnet-sdk/dotnet" ] && \
         "$HOME/.dotnet-sdk/dotnet" --list-sdks 2>/dev/null | grep -qE '^10\.'; then
        DOTNET_BIN="$HOME/.dotnet-sdk/dotnet"
    else
        say "The Hub repack needs the .NET 10 SDK"
        if [ "$DRY" -eq 1 ]; then
            echo "  would install .NET 10 SDK into ~/.dotnet-sdk"
            DOTNET_BIN="$HOME/.dotnet-sdk/dotnet"
        else
            if [ "$NO_ASK" -eq 0 ] && [ -t 0 ]; then
                ask "Install .NET 10 SDK into ~/.dotnet-sdk now? [Y/n]:" ans
                case "${ans:-}" in n|N|no|NO) die "A .NET 10 SDK is required for the Hub repack." ;; esac
            fi
            say "Waiting for the .NET SDK download and install..."
            curl -fsSL https://dot.net/v1/dotnet-install.sh -o "$TMP/dotnet-install.sh" ||
                die "could not download dotnet-install.sh"
            sh "$TMP/dotnet-install.sh" --channel 10.0 \
                --install-dir "$HOME/.dotnet-sdk" --no-path ||
                die "could not install the .NET 10 SDK"
            DOTNET_BIN="$HOME/.dotnet-sdk/dotnet"
        fi
    fi
    export DOTNET="$DOTNET_BIN"
    case "$DOTNET_BIN" in
        "$HOME/.dotnet-sdk/dotnet") export DOTNET_ROOT="$HOME/.dotnet-sdk" ;;
    esac
}

ensure_java() {
    command -v java >/dev/null 2>&1 && return 0
    say "Java is needed to sign the repacked Hub"
    if [ "$DRY" -eq 1 ]; then
        echo "  would install a headless Java runtime"
        return 0
    fi
    if [ "$NO_ASK" -eq 0 ] && [ -t 0 ]; then
        ask "Install a headless Java runtime now? [Y/n]:" ans
        case "${ans:-}" in n|N|no|NO) die "Java is required for sign-hub.sh." ;; esac
    fi
    say "Waiting for the Java package install..."
    case "$PM" in
        pacman) cmd sudo pacman -S --needed --noconfirm jre-openjdk-headless ;;
        dnf)    cmd sudo dnf install -y java-17-openjdk-headless ;;
        apt)    cmd sudo apt-get install -y default-jre-headless ;;
        *)      die "Install Java manually, then rerun." ;;
    esac
}

install_waves() {
    [ -z "$PREFIX" ] && PREFIX="$HOME/.wine-waves"
    ensure_dotnet
    if [ ! -x "$TOOLS/install-waves.sh" ]; then
        die "install-waves.sh not found in $TOOLS"
    fi
    if [ "$DRY" -eq 1 ]; then
        echo "  would run install-waves.sh --installer $INSTALLER --prefix $PREFIX"
        return 0
    fi
    if [ "$NO_ASK" -eq 1 ]; then
        "$TOOLS/install-waves.sh" --installer "$INSTALLER" --prefix "$PREFIX" --silent
    else
        "$TOOLS/install-waves.sh" --installer "$INSTALLER" --prefix "$PREFIX"
    fi
}

install_bsa_hub() {
    PREFIX="$BSA_PREFIX"
    ensure_patched_wine
    setup_bsa_prefix

    say "Installing the official Black Salt Audio Hub"
    echo "WAITING: click through the Hub installer."
    run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
        "$PATCHED_WINE_ROOT/bin/winepath" "$INSTALLER"

    if [ "$DRY" -eq 0 ]; then
        HUB_SRC="$(find "$PREFIX/drive_c/users" -maxdepth 8 -type d \
            -path '*Programs/Black Salt Audio Hub' 2>/dev/null | head -n1)"
        [ -n "$HUB_SRC" ] || die "Hub installer finished, but 'Black Salt Audio Hub' was not found in $PREFIX"
    fi

    ensure_dotnet
    ensure_java

    say "Repacking the Hub with software rendering and signing it"
    echo "Waiting for the .NET publish and Hub patch..."
    CURRENT_STEP="repack BSA Hub"
    if [ "$DRY" -eq 1 ]; then
        echo "  would run build-hub-unpacked.sh"
    else
        HUB_SRC_PREFIX="$PREFIX" WINEPREFIX="$PREFIX" DOTNET="${DOTNET_BIN:-dotnet}" \
            "$TOOLS/build-hub-unpacked.sh" || die "Hub repack failed"
    fi

    if [ "$DRY" -eq 0 ]; then
        mkdir -p "$HOME/.local/bin"
        cp -a "$TOOLS/run-bsa-hub.sh" "$HOME/.local/bin/run-bsa-hub.sh"
        chmod +x "$HOME/.local/bin/run-bsa-hub.sh"
        if [ -x "$TOOLS/install-browser-handler.sh" ]; then
            PREFIX="$PREFIX" "$TOOLS/install-browser-handler.sh" >/dev/null 2>&1 || true
        fi
    fi
    install_desktop_entries
    sync_prefix "$PREFIX"

    cat <<EOF

Black Salt Audio Hub is installed in $PREFIX.

Next:
  1. Launch the Hub:
       ~/.local/bin/run-bsa-hub.sh
  2. WAITING: sign in through the browser.
  3. Click Install for each BSA product you own.
  4. Run:
       bsa-sync
  5. Open REAPER and rescan VST3.

The official Hub was installed first; the repacked copy adds software rendering
and the local Moonbase LLC signature so Hub installs work under Wine.
See FROM-SCRATCH.md and HUB.md.
EOF
}

install_native() {
    say "Native Instruments / Kontakt 8 (ni-wine)"
    case "$PM" in
        dnf)
            cmd sudo dnf copr enable -y selimbucher/ni-wine
            cmd sudo dnf install -y ni-wine
            ;;
        pacman)
            if command -v yay >/dev/null 2>&1; then
                cmd yay -S --needed --noconfirm ni-wine
            else
                cat <<'EOM'
Install the AUR package ni-wine with your AUR helper, for example:
  yay -S ni-wine
EOM
            fi
            ;;
        apt)
            cat <<'EOM'
On Ubuntu 24.04/26.04 or Mint 22:
  sudo dpkg --add-architecture i386          # 24.04 only
  wget -qO- https://dl.winehq.org/wine-builds/winehq.key |
    sudo gpg --dearmor -o /etc/apt/keyrings/winehq-archive.key
  source /etc/os-release
  sudo wget -NP /etc/apt/sources.list.d/ \
    https://dl.winehq.org/wine-builds/ubuntu/dists/$UBUNTU_CODENAME/winehq-$UBUNTU_CODENAME.sources
  sudo add-apt-repository ppa:selimbucher/ni-wine
  sudo apt update
  sudo apt install ni-wine
EOM
            ;;
        *)
            echo "No supported package manager found. See KONTAKT.md."
            ;;
    esac

    if command -v ni >/dev/null 2>&1; then
        if [ "$DRY" -eq 0 ]; then
            ni doctor || true
            if command -v yabridgectl >/dev/null 2>&1; then
                yabridgectl add "$HOME/.wine-ni/drive_c/Program Files/Common Files/VST3" 2>/dev/null || true
                yabridgectl sync || true
            fi
        else
            echo "  would run: ni doctor; yabridgectl add ...; yabridgectl sync"
        fi
    fi

    cat <<EOF

Next:
  1. Start Native Access from your app menu, or run:
       native-access
  2. WAITING: sign in to Native Access, then install Kontakt 8 and your libraries.
  3. Use yabridge's Wine-10 development build for Kontakt 8.
  4. Rescan VST3 in the DAW.

The prefix is ~/.wine-ni. Diagnostics: ni doctor
See KONTAKT.md.
EOF
}

install_cradle() {
    [ -z "$PREFIX" ] && PREFIX="$HOME/.wine"
    if [ -n "$INSTALLER" ]; then
        run_installer "$PREFIX" wine winepath "$INSTALLER"
    fi
    if [ -x "$TOOLS/install-cradle-handler.sh" ]; then
        if [ "$DRY" -eq 1 ]; then
            "$TOOLS/install-cradle-handler.sh" --dry-run --prefix "$PREFIX"
        else
            "$TOOLS/install-cradle-handler.sh" --prefix "$PREFIX"
        fi
    else
        echo "WARNING: install-cradle-handler.sh not found in $TOOLS" >&2
    fi
    install_desktop_entries

    cat <<EOF

Cradle / GGD:
  1. Open Cradle Hub and sign in.
     WAITING: complete the browser sign-in so Cradle/GGD can authorize.
  2. Install/authorize your Cradle or GGD products.
  3. If the browser does not return to the Hub, test the handler:
       xdg-open 'app.cradle://auth?test=1'
  4. Handler log: ~/.local/state/cradle-hub-handler.log

See CRADLE-GGD.md.
EOF
}

show_slate_help() {
    [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
    cat <<EOF
Slate / JST / cloud iLok checklist

Prefix: $PREFIX (patched D2D Wine)

  1. Install the current PACE License Support there:
       $0 --type ilok --license-installer '/path/to/installer.exe'
  2. Open one iLok Cloud session (one per machine):
       WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \\
         "C:\\Program Files (x86)\\iLok License Manager\\iloktool.exe" cloud --status
  3. Keep Slate/JST, Eiosis and UAD in this same prefix.
  4. Install Slate/JST from Complete Access or the offline installers.
  5. Run:
       WINEPREFIX="$PREFIX" "$TOOLS/check-ilok.sh"

See SLATE.md and PACE-ILOK.md.
EOF
}

diagnose_setup() {
    say "Prefixes"
    for p in "$HOME/.wine" "$HOME/.wine-slate" "$HOME/.wine-ni" "$HOME/.wine-eloy" "$HOME/.wine-bsa"; do
        [ -d "$p" ] || continue
        size="$(du -sh "$p" 2>/dev/null | awk '{print $1}')"
        pace=no
        [ -f "$p/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ] && pace=yes
        printf '  %-28s %6s  PACE:%s\n' "$p" "${size:-?}" "$pace"
    done
    say "yabridge"
    if command -v yabridgectl >/dev/null 2>&1; then
        yabridgectl status 2>/dev/null | sed -n '1,12p'
    else
        echo "  yabridgectl not installed"
    fi
    for p in "$HOME/.wine-slate" "$HOME/.wine"; do
        [ -f "$p/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ] || continue
        say "Licenses in $p"
        if [ "$DRY" -eq 1 ]; then
            echo "  would run check-ilok.sh"
        else
            WINEPREFIX="$p" "$TOOLS/check-ilok.sh" 2>/dev/null | sed -n '/Licenses visible/,$p' | head -30 || true
        fi
    done
}

case "$TYPE" in
    bsa-hub)
        install_bsa_hub
        ;;
    bsa)
        [ -z "$PREFIX" ] && PREFIX="$BSA_PREFIX"
        HUB_EXE="$(find "$BSA_PREFIX/drive_c/users" -maxdepth 8 -type f \
            -path '*Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe' 2>/dev/null | head -n1)"
        if [ -z "$HUB_EXE" ]; then
            HUB_INSTALLER=""
            if [ "$NO_ASK" -eq 0 ]; then
                ask "BSA Hub is not installed. Provide the Hub installer path (blank to cancel):" HUB_INSTALLER
            fi
            [ -n "$HUB_INSTALLER" ] || die "BSA Hub is required. Run: $0 --type bsa-hub --installer /path/to/HubInstaller.exe"
            SAVE_INSTALLER="$INSTALLER"
            INSTALLER="$HUB_INSTALLER"
            install_bsa_hub
            INSTALLER="$SAVE_INSTALLER"
        fi
        setup_bsa_prefix
        patch_bsa_installer "$INSTALLER"
        run_installer "$PREFIX" "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" \
            "$HOME/.local/share/wine-d2d1-dcomp/bin/winepath" "$PATCHED_INSTALLER"
        sync_prefix "$PREFIX"
        cat <<EOF

Done. If the BSA Hub is installed, restart it so it detects and activates
the product, then run:

  ~/.local/bin/run-bsa-hub.sh
  bsa-sync

If the installer failed with -1073741819, see BSA-INSTALLERS.md.
EOF
        ;;
    studio)
        say "Checking prerequisites first (app components marked MISS are installed below)"
        check_setup
        install_ilok
        say "iLok step finished; continuing to UAD"
        install_uad
        ;;
    ilok)
        install_ilok
        ;;
    uad)
        install_uad
        ;;
    native)
        install_native
        ;;
    cradle)
        install_cradle
        ;;
    slatehelp)
        show_slate_help
        ;;
    diagnose)
        diagnose_setup
        ;;
    check)
        check_setup
        ;;
    optimize)
        optimize_setup
        ;;
    desktop)
        ensure_reaper_wrapper
        install_desktop_entries
        ;;
    waves)
        install_waves
        ;;
    repair)
        repair_setup
        ;;
    smart|eventide)
        ensure_slate_prefix
        if [ "$TARGET" = slate ]; then
            say "Installing into $PREFIX with patched Wine"
            run_installer "$PREFIX" "$WINE_BIN" "$WINE_PATH" "$INSTALLER"
            ensure_router
            ensure_reaper_wrapper
            setup_daw_compat
            install_wine_warmup
            install_desktop_entries
        else
            setup_eloy_prefix
            MARK="$TMP/install.marker"
            touch "$MARK"
            run_installer "$PREFIX" wine winepath "$INSTALLER"
            if [ "$PATCH" -eq 1 ]; then
                patch_new_plugins "$PREFIX" "$MARK"
            fi
        fi
        sync_prefix "$PREFIX"
        cat <<EOF

Done. Prefix: $PREFIX
Renderer: $([ "$NEEDS_D2D" -eq 1 ] && echo 'Direct2D / patched Wine' || echo 'system Wine')
iLok:     $([ "$USES_ILOK" -eq 1 ] && { [ "$ILOK_CLOUD" -eq 1 ] && echo 'Cloud' || echo 'local/machine'; } || echo 'none detected')

Launch REAPER with ~/.local/bin/reaper and rescan VST3.
EOF
        ;;
    eloy)
        [ -z "$PREFIX" ] && PREFIX="$ELOY_PREFIX"
        setup_eloy_prefix
        run_installer "$PREFIX" wine winepath "$INSTALLER"
        if [ -n "$CONTENT" ]; then
            if [ ! -d "$CONTENT" ]; then
                echo "WARNING: content folder not found: $CONTENT" >&2
            else
                SRC_CONTENT="$CONTENT"
                for candidate in "$CONTENT/Eloy Drums" "$CONTENT/Bogren/Eloy Drums"; do
                    [ -d "$candidate" ] && SRC_CONTENT="$candidate" && break
                done
                DEST_CONTENT="$PREFIX/drive_c/users/Public/Documents/Bogren/Eloy Drums"
                say "Copying Eloy content"
                mkdir -p "$DEST_CONTENT"
                if [ "$DRY" -eq 1 ]; then
                    echo "  would copy $SRC_CONTENT -> $DEST_CONTENT"
                else
                    cp -a "$SRC_CONTENT/." "$DEST_CONTENT/"
                fi
            fi
        fi
        sync_prefix "$PREFIX"
        cat <<EOF

Done. Eloy content belongs here:

  $PREFIX/drive_c/users/Public/Documents/Bogren/Eloy Drums

Let the installer/downloader fetch the CasaGrande content, or copy an existing
content folder there. Activate with your Bogren account, then launch REAPER
with ~/.local/bin/reaper. See ELOY.md.
EOF
        ;;
    *)
        [ -z "$PREFIX" ] && PREFIX="$ELOY_PREFIX"
        setup_eloy_prefix
        MARK="$TMP/install.marker"
        touch "$MARK"
        run_installer "$PREFIX" wine winepath "$INSTALLER"
        if [ "$PATCH" -eq 1 ]; then
            patch_new_plugins "$PREFIX" "$MARK"
        fi
        sync_prefix "$PREFIX"
        cat <<EOF

Done. Launch REAPER with ~/.local/bin/reaper.
If the plugin GUI is still blank or ignores clicks, see HOW-IT-WORKS.md.
EOF
        ;;
esac

echo
echo "Logs and next steps: README.md"
