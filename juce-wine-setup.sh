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
PREFIX=""
DRY=0
NO_DEPS=0
PATCH=1
TARGET=""
NO_ASK=0
NEEDS_D2D=0
USES_ILOK=0
ILOK_CLOUD=0
WINE_BIN=""
WINE_PATH=""
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

say()  { printf '\n== %s ==\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
ask()  { printf '%s' "$1"; shift; printf ' '; IFS= read -r "$1"; }
cmd()  { printf '  $ %s\n' "$*"; [ "$DRY" -eq 1 ] || "$@"; }

usage() {
    cat <<'EOF'
Usage: juce-wine-setup.sh [options]

Guided setup for Windows JUCE plugins under Wine. With no options it asks
questions. Non-interactive options:

  --type NAME        bsa | audioloom | eventide | drumforge | eloy | juce8 | juce9 | smart | uad
  --installer PATH   vendor .exe/.msi installer (or a folder containing one)
  --content PATH     Eloy content folder (optional; copies into the prefix)
  --prefix PATH      override the Wine prefix
  --license-installer PATH  UAD: PACE License Support installer (if not installed)
  --target NAME      smart only: system | d2d | cloud | slate
  --no-ask           smart only: use detection, do not prompt
  --no-patch         do not apply the JUCE software-renderer patch
  --no-deps          do not install system packages
  --dry-run          print what would happen
  -h, --help         this help

Types:
  bsa        Black Salt Audio plugin installer (patched Wine, ~/.wine-bsa)
  audioloom  AudioLoom/Moonbase JUCE 8 (system Wine, software patch)
  eventide   Eventide JUCE 8 (system Wine, software patch)
  drumforge  Drumforge JUCE 8 (system Wine, software patch)
  eloy       Eloy Drums JUCE 9 (system Wine + DXVK 2.7.1)
  juce8      other JUCE 8 (system Wine, software patch)
  juce9      other newer JUCE (system Wine, no patch)
  smart      detect/ask D2D + iLok Cloud, then pick ~/.wine or ~/.wine-slate
  uad        UA Connect + PACE setup in ~/.wine, with component capture helpers

Docs: README.md, WINE-D2D.md, BSA-INSTALLERS.md, ELOY.md.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --type) TYPE="${2:?--type needs a value}"; shift ;;
        --installer) INSTALLER="${2:?--installer needs a path}"; shift ;;
        --content) CONTENT="${2:?--content needs a path}"; shift ;;
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --license-installer) LICENSE_INSTALLER="${2:?--license-installer needs a path}"; shift ;;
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
        pacman) echo "wine-staging winetricks cabextract p7zip curl tar xz zstd python python-xlib python-dbus python-gobject openssl xdg-utils" ;;
        dnf)    echo "wine winetricks cabextract p7zip curl tar xz zstd python3 openssl xdg-utils" ;;
        apt)    echo "wine winetricks cabextract p7zip-full curl tar xz-utils zstd python3 python3-xlib python3-dbus python3-gi openssl xdg-utils" ;;
        *)      echo "" ;;
    esac
}

install_packages() {
    pkgs="$(pkgs_for_pm)"
    [ -n "$pkgs" ] || return 0
    say "Installing system packages"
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
    base="curl tar zstd python3 openssl"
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
ensure_tools() {
    SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo /tmp)"
    if [ -f "$SCRIPT_DIR/patch-juce-software.py" ]; then
        TOOLS="$SCRIPT_DIR"
        return
    fi
    if [ -f "$TOOLS/patch-juce-software.py" ]; then
        return
    fi
    say "Downloading helper scripts"
    mkdir -p "$TOOLS"
    if [ "$DRY" -eq 1 ]; then
        echo "  would download $REPO/archive/refs/heads/main.tar.gz into $TOOLS"
        return
    fi
    curl -fsSL -o "$TMP/repo.tar.gz" "$REPO/archive/refs/heads/main.tar.gz" ||
        die "could not download helpers from $REPO"
    tar -xzf "$TMP/repo.tar.gz" -C "$TOOLS" --strip-components=1 ||
        die "could not extract helpers"
    [ -f "$TOOLS/patch-juce-software.py" ] || die "helper download incomplete"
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
    [ -f "$HOME/.local/bin/wine-prefix-router" ] && return
    mkdir -p "$HOME/.local/bin"
    [ "$DRY" -eq 1 ] && { echo "  would install ~/.local/bin/wine-prefix-router"; return; }
    cp -a "$TOOLS/wine-prefix-router" "$HOME/.local/bin/wine-prefix-router"
    chmod +x "$HOME/.local/bin/wine-prefix-router"
}

ensure_reaper_wrapper() {
    mkdir -p "$HOME/.local/bin"
    [ "$DRY" -eq 1 ] && { echo "  would write ~/.local/bin/reaper"; return; }
    [ -f "$HOME/.local/bin/reaper" ] && cp -a "$HOME/.local/bin/reaper" "$HOME/.local/bin/reaper.bak.$(date +%s)" 2>/dev/null || true
    cat > "$HOME/.local/bin/reaper" <<'EOF'
#!/bin/sh
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="$HOME/.local/bin/wine-prefix-router"
fi
for c in /opt/REAPER/reaper /usr/lib/REAPER/reaper /usr/local/bin/reaper /usr/bin/reaper; do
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
            cmd env WINEPREFIX="$prefix" DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
                "$winebin" msiexec /i "$win"
            ;;
        *)
            say "Running installer: $(basename "$inst")"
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
    if [ "$TYPE" != smart ] && [ "$TYPE" != uad ]; then return 0; fi
    if [ "$TYPE" = smart ] && [ "$TARGET" != slate ]; then return 0; fi
    if [ ! -d "$PREFIX/drive_c" ]; then
        say "Creating $PREFIX with patched Wine"
        cmd env WINEPREFIX="$PREFIX" WINEDEBUG=-all "$PATCHED_WINE_ROOT/bin/wineboot" -u
    fi
    if [ "$ILOK_CLOUD" -eq 1 ] && [ ! -x "$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ]; then
        echo "WARNING: iLok Cloud selected, but License Support is not installed in $PREFIX." >&2
        echo "Install License Support 5.10.5 there and open the cloud session (SLATE.md)." >&2
    fi
}

# ------------------------------------------------------------------- values
category_name() {
    case "$1" in
        bsa) echo "Black Salt Audio plugin" ;;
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
What are you installing?

  1) Black Salt Audio plugin (Mix Bus, Clipper, CR-1, Silencer, ...)
  2) AudioLoom / Moonbase JUCE 8 (Zenbox, Temperance, ...)
  3) Eventide JUCE 8
  4) Drumforge JUCE 8
  5) Eloy Drums (JUCE 9)
  6) Another JUCE 8 plugin
  7) Another newer JUCE plugin
  8) Black Salt Audio Hub setup (guide only)
  9) Smart install (D2D / iLok-aware prefix choice)
 10) UAD / UA Connect + PACE install path
EOF
    ask "Choice [1-8]:" choice
    case "$choice" in
        1) TYPE=bsa ;;
        2) TYPE=audioloom ;;
        3) TYPE=eventide ;;
        4) TYPE=drumforge ;;
        5) TYPE=eloy ;;
        6) TYPE=juce8 ;;
        7) TYPE=juce9 ;;
        9) TYPE=smart ;;
        10) TYPE=uad ;;
        8)
            cat <<'EOF'
The Hub is not installed by this wizard. Use:
  - FEDORA.md / ARCH.md for a portable bundle, or
  - FROM-SCRATCH.md to build it from your own BSA Hub installer.
EOF
            exit 0 ;;
        *) die "invalid choice" ;;
    esac
fi

case "$TYPE" in
    bsa|audioloom|eventide|drumforge|eloy|juce8|juce9|smart|uad) ;;
    *) die "unknown --type '$TYPE' (try --help)" ;;
esac

if [ -z "$INSTALLER" ]; then
    ask "Path to the Windows installer (.exe/.msi):" INSTALLER
fi
# strip quotes pasted into the prompt
case "$INSTALLER" in
    \"*\") INSTALLER="${INSTALLER#\"}"; INSTALLER="${INSTALLER%\"}" ;;
    \'*\') INSTALLER="${INSTALLER#\'}"; INSTALLER="${INSTALLER%\'}" ;;
esac

if [ -d "$INSTALLER" ]; then
    found="$(find_installer_in "$INSTALLER")"
    [ -n "$found" ] || die "no .exe or .msi found in $INSTALLER"
    echo "Using installer inside folder: $found"
    INSTALLER="$found"
fi
[ -f "$INSTALLER" ] || die "installer not found: $INSTALLER"

choose_target
if [ "$TYPE" = uad ]; then
    PATCH=0
    [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
fi

say "Setup plan"
echo "  category:  $(category_name "$TYPE")"
echo "  installer: $INSTALLER"
case "$TYPE" in
    bsa) echo "  prefix:    $BSA_PREFIX (patched Wine)" ;;
    smart|eventide) echo "  prefix:    $PREFIX ($([ "$TARGET" = slate ] && echo patched || echo system) Wine)" ;;
    uad) echo "  prefix:    ${PREFIX:-$SLATE_PREFIX} (patched Wine)" ;;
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
    if [ "$TYPE" = bsa ]; then
        if [ -n "${WINEPREFIX:-}" ] && [ "${WINEPREFIX%/}" != "${BSA_PREFIX%/}" ]; then
            die "WINEPREFIX=$WINEPREFIX but BSA must use $BSA_PREFIX"
        fi
        target="$BSA_PREFIX"
        echo "  target:   $target (patched Wine only)"
    else
        target="${PREFIX:-$ELOY_PREFIX}"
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
if [ "$TYPE" != bsa ] && command -v wine >/dev/null 2>&1; then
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
if [ "$TARGET" = slate ]; then
    : # patched D2D Wine; no winetricks step
else
    ensure_current_winetricks
fi
ensure_tools
ensure_yabridge

case "$TYPE" in
    bsa)
        [ -z "$PREFIX" ] && PREFIX="$BSA_PREFIX"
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
    uad)
        [ -z "$PREFIX" ] && PREFIX="$SLATE_PREFIX"
        TARGET=slate
        ensure_slate_prefix
        ensure_router
        ensure_reaper_wrapper
        setup_daw_compat
        if [ -n "$LICENSE_INSTALLER" ]; then
            run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
                "$PATCHED_WINE_ROOT/bin/winepath" "$LICENSE_INSTALLER"
        elif [ ! -f "$PREFIX/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ]; then
            echo "WARNING: PACE License Support is not installed in $PREFIX." >&2
            echo "Install it with --license-installer or from iLok.com." >&2
        fi
        run_installer "$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" \
            "$PATCHED_WINE_ROOT/bin/winepath" "$INSTALLER"
        cmd env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" sc start PaceLicenseDServices >/dev/null 2>&1 || true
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
                setsid sh "$HOME/.local/bin/uad-watch-install.sh" >"$HOME/.uad-watch.log" 2>&1 &
                echo "Auto-installer started; log: ~/.uad-watch.log"
            fi
            if [ -f "$PREFIX/drive_c/Program Files/UA Connect/UA Connect.exe" ]; then
                setsid env WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" "C:\\Program Files\\UA Connect\\UA Connect.exe" >/tmp/uad-uaconnect.log 2>&1 &
                echo "UA Connect launched."
            fi
        else
            echo "  would start uad-watch-install.sh and UA Connect"
        fi
        cat <<EOF

UAD setup complete in $PREFIX.

Next:
  1. Launch UA Connect and sign in:
       WINEPREFIX="$PREFIX" "$PATCHED_WINE_ROOT/bin/wine" "C:\\Program Files\\UA Connect\\UA Connect.exe"
  2. Wait until PACE and UA Connect are both running.
  3. In UA Connect click Download / Download All for a plugin.
     The background auto-installer installs the components as they arrive.
  4. If auto-install did not start, run:
       uad-watch-install.sh
  5. Rescan VST3 in the DAW.

Only plugins shown as licensed/activatable in UA Connect can load. "License
Missing" needs the corresponding UA/iLok entitlement.

See UAD.md. Only install plugins shown as licensed/activatable in UA Connect.
EOF
        ;;
    smart|eventide)
        ensure_slate_prefix
        if [ "$TARGET" = slate ]; then
            say "Installing into $PREFIX with patched Wine"
            run_installer "$PREFIX" "$WINE_BIN" "$WINE_PATH" "$INSTALLER"
            ensure_router
            ensure_reaper_wrapper
            setup_daw_compat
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
