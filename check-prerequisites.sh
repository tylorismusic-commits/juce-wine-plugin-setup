#!/bin/sh
# check-prerequisites.sh — explain and check the Linux/Wine prerequisites.
#
# Run it on a new machine before the wizard:
#   ./check-prerequisites.sh
#   ./check-prerequisites.sh --fix        # install missing distro packages/verbs
#   ./check-prerequisites.sh --fix --yes  # no prompts (for scripts)
#
# It checks the host tools and each Wine prefix separately, because they do not
# all use the same Wine build or the same winetricks packages.
set -u

PATCHED="${PATCHED_WINE_ROOT:-$HOME/.local/share/wine-d2d1-dcomp}"
FIX=0
YES=0
DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --fix) FIX=1 ;;
        --yes|-y) YES=1 ;;
        --dry-run) DRY=1 ;;
        -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

say()  { printf '%s\n' "$*"; }
hr()   { say "------------------------------------------------------------"; }
ok()   { printf '  OK    %s\n' "$*"; }
warn() { printf '  WARN  %s\n' "$*"; }
bad()  { printf '  MISS  %s\n' "$*"; }

PM=""
command -v pacman >/dev/null 2>&1 && PM=pacman
[ -z "$PM" ] && command -v dnf >/dev/null 2>&1 && PM=dnf
[ -z "$PM" ] && command -v apt-get >/dev/null 2>&1 && PM=apt

pkgs() {
    case "$PM" in
        pacman) echo "wine-staging winetricks cabextract p7zip curl tar xz zstd python python-xlib python-dbus python-gobject openssl xdg-utils fontconfig desktop-file-utils" ;;
        dnf)    echo "wine winetricks cabextract p7zip curl tar xz zstd python3 python3-xlib python3-dbus python3-gobject openssl xdg-utils fontconfig desktop-file-utils" ;;
        apt)    echo "wine winetricks cabextract p7zip-full curl tar xz-utils zstd python3 python3-xlib python3-dbus python3-gi openssl xdg-utils fontconfig desktop-file-utils" ;;
        *)      echo "" ;;
    esac
}

ask_yes() {
    [ "$YES" -eq 1 ] && return 0
    [ -t 0 ] || return 1
    printf '%s [y/N]: ' "$1"
    IFS= read -r a
    case "${a:-}" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

install_pkgs() {
    p="$(pkgs)"
    [ -n "$p" ] || { warn "no supported package manager; install manually"; return 0; }
    [ "$DRY" -eq 1 ] && { say "would install: $p"; return 0; }
    say "Installing system packages with $PM"
    say "Waiting for the package manager (sudo may ask for your password)..."
    case "$PM" in
        pacman) sudo pacman -S --needed --noconfirm $p ;;
        dnf) sudo dnf install -y $p ;;
        apt)
            command -v dpkg >/dev/null 2>&1 && ! dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386 && \
                sudo dpkg --add-architecture i386
            sudo apt-get update
            sudo apt-get install -y $p
            ;;
    esac
}

wine_version() {
    command -v wine >/dev/null 2>&1 || return 0
    wine --version 2>/dev/null | sed -E 's/.*wine-([0-9]+).*/\1/'
}

has_cmd() { command -v "$1" >/dev/null 2>&1; }

say "== Host tools =="
MISSING_PKGS=0
for c in wine winetricks yabridgectl cabextract 7z curl tar zstd python3 fc-list xdg-open; do
    if has_cmd "$c"; then ok "$c"; else bad "$c"; MISSING_PKGS=1; fi
done
for c in notify-send; do
    has_cmd "$c" && ok "$c (optional)" || warn "$c (optional; desktop notifications)"
done
for c in dotnet java; do
    has_cmd "$c" && ok "$c (optional; BSA Hub repack)" || warn "$c (optional; BSA Hub repack)"
done

WV="$(wine_version)"
if [ -n "$WV" ] && [ "$WV" -ge 10 ] 2>/dev/null; then
    ok "system Wine $WV (10+ required for most plugins)"
elif [ -n "$WV" ]; then
    warn "system Wine $WV is old; use Wine 10/11 (WineHQ/COPR)"
else
    bad "system Wine"
fi

if [ -x "$PATCHED/bin/wine" ]; then
    ok "patched Wine: $("$PATCHED/bin/wine" --version 2>/dev/null | head -n1)"
else
    warn "patched Wine not installed: $PATCHED (needed for BSA/Slate/UAD/Eventide)"
fi

if has_cmd yabridgectl; then
    ok "yabridgectl: $(yabridgectl --version 2>/dev/null | head -n1)"
else
    bad "yabridgectl/yabridge"
fi

say
say "== Prefixes =="
prefix_report() {
    p="$1"; label="$2"; build="$3"; need="$4"
    [ -d "$p/drive_c" ] || { warn "$label: not created ($p)"; return; }
    ok "$label: $p"
    [ -n "$build" ] && say "        Wine: $build"
    [ -f "$p/winetricks.log" ] && say "        winetricks: $(tr '\n' ' ' < "$p/winetricks.log" | cut -c1-180)" || say "        winetricks: none"
    [ -n "$need" ] && say "        expected: $need"
}

prefix_report "$HOME/.wine" "~/.wine (system Wine: misc, Cradle/GGD, Soundtoys)" "system" "corefonts, vcrun2022, dotnet48 (some apps)"
prefix_report "$HOME/.wine-slate" "~/.wine-slate (patched: Slate/JST/UAD/Eventide)" "patched" "current PACE License Support (5.10.5 tested), WebView2, VC++ runtime"
prefix_report "$HOME/.wine-bsa" "~/.wine-bsa (patched: BSA Hub/plugins)" "patched" "BSA Hub, VC++ runtime, fonts"
prefix_report "$HOME/.wine-eloy" "~/.wine-eloy (system + DXVK: Eloy/AudioLoom/Drumforge)" "system" "DXVK 2.7.1, vcrun2022"
prefix_report "$HOME/.wine-ni" "~/.wine-ni (ni-wine: Kontakt 8)" "ni-wine" "ni-wine, vcrun2022"
prefix_report "$HOME/.wine-waves" "~/.wine-waves (system: Waves Central)" "system" "PowerShell shim, .NET 10 SDK for the shim"

say
say "== Key components =="
for p in "$HOME/.wine" "$HOME/.wine-slate" "$HOME/.wine-bsa" "$HOME/.wine-eloy"; do
    [ -d "$p/drive_c" ] || continue
    printf '%s\n' "$(basename "$p")"
    base="$(basename "$p")"
    [ -f "$p/drive_c/windows/system32/vcruntime140.dll" ] && ok "  VC++ runtime" || warn "  VC++ runtime missing"
    case "$base" in
        .wine-slate)
            if [ -f "$p/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application/msedgewebview2.exe" ] || \
               find "$p/drive_c/Program Files (x86)/Microsoft/EdgeWebView" -name msedgewebview2.exe 2>/dev/null | grep -q .; then
                ok "  WebView2 runtime"
            else
                warn "  WebView2 runtime (required by UAD/UA Connect)"
            fi
            ;;
        .wine)
            [ -f "$p/drive_c/windows/Fonts/arial.ttf" ] && ok "  core fonts" || warn "  core fonts (winetricks corefonts)"
            ;;
        .wine-eloy)
            d3="$p/drive_c/windows/system32/d3d11.dll"
            if [ -f "$d3" ] && [ "$(stat -c %s "$d3" 2>/dev/null || echo 0)" -gt 1000000 ]; then
                ok "  DXVK d3d11.dll"
            else
                warn "  DXVK 2.7.1 missing (winetricks dxvk2071)"
            fi
            ;;
        .wine-ni)
            [ -f "$p/drive_c/Program Files/Native Instruments/Kontakt 8/Kontakt 8.exe" ] && ok "  Kontakt 8" || warn "  Kontakt 8 (install from Native Access)"
            ;;
        .wine-waves)
            find "$p/drive_c/Program Files" -maxdepth 4 -iname 'Waves Central.exe' 2>/dev/null | grep -q . && ok "  Waves Central" || warn "  Waves Central"
            [ -f "$p/drive_c/windows/system32/WindowsPowerShell/v1.0/powershell.exe" ] && ok "  PowerShell shim" || warn "  PowerShell shim"
            ;;
    esac
    case "$base" in
        .wine|.wine-slate)
            [ -f "$p/drive_c/Program Files (x86)/iLok License Manager/iloktool.exe" ] && ok "  PACE/iLok"
            [ -f "$p/drive_c/Program Files/UA Connect/UA Connect.exe" ] && ok "  UA Connect"
            ;;
        .wine-bsa)
            HUB="$(find "$p/drive_c/users" -maxdepth 8 -type f -path '*Black Salt Audio Hub (Wine)/BlackSaltAudioHub.exe' 2>/dev/null | head -n1)"
            [ -n "$HUB" ] && ok "  BSA Hub" || warn "  BSA Hub"
            ;;
    esac
done

say
say "== Suggested fixes =="
if [ "$MISSING_PKGS" -eq 1 ]; then
    if [ "$FIX" -eq 1 ]; then
        if ask_yes "Install missing distro packages?"; then install_pkgs; fi
    else
        say "  Run with --fix to install the distro packages."
    fi
fi
if ! has_cmd yabridgectl; then
    say "  yabridge: install from your distro, or let juce-wine-setup.sh download 5.1.1."
    say "  Fedora/Kontakt 8: dnf copr enable ycollet/audinux && dnf install yabridge"
fi
if [ -d "$HOME/.wine" ] && [ -f "$HOME/.wine/winetricks.log" ]; then
    for v in corefonts vcrun2022; do
        grep -qx "$v" "$HOME/.wine/winetricks.log" 2>/dev/null || say "  ~/.wine: winetricks -q $v (recommended)"
    done
fi
if [ -d "$HOME/.wine-eloy" ]; then
    grep -qx 'dxvk2071' "$HOME/.wine-eloy/winetricks.log" 2>/dev/null || \
        say "  ~/.wine-eloy: winetricks -q dxvk2071 (required for DXVK plugins)"
    grep -qx 'vcrun2022' "$HOME/.wine-eloy/winetricks.log" 2>/dev/null || \
        say "  ~/.wine-eloy: winetricks -q vcrun2022"
fi
if [ "$FIX" -eq 1 ]; then
    if [ -d "$HOME/.wine" ] && ask_yes "Install corefonts + vcrun2022 in ~/.wine?"; then
        say "Waiting for winetricks in ~/.wine..."
        [ "$DRY" -eq 1 ] || WINEPREFIX="$HOME/.wine" winetricks -q corefonts vcrun2022 || true
    fi
    if [ -d "$HOME/.wine-eloy" ] && ! grep -qx 'dxvk2071' "$HOME/.wine-eloy/winetricks.log" 2>/dev/null; then
        if ask_yes "Install DXVK 2.7.1 in ~/.wine-eloy?"; then
            say "Waiting for winetricks (DXVK) in ~/.wine-eloy..."
            [ "$DRY" -eq 1 ] || WINEPREFIX="$HOME/.wine-eloy" winetricks -q dxvk2071 || true
        fi
    fi
    if [ -d "$HOME/.wine-eloy" ] && ask_yes "Install vcrun2022 in ~/.wine-eloy?"; then
        say "Waiting for winetricks (VC++) in ~/.wine-eloy..."
        [ "$DRY" -eq 1 ] || WINEPREFIX="$HOME/.wine-eloy" winetricks -q vcrun2022 || true
    fi
fi

say
say "For the full guided setup: ./juce-wine-setup.sh --type studio"
say "See PREREQUISITES.md for the per-prefix explanation."
