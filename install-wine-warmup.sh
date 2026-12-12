#!/bin/sh
# install-wine-warmup.sh — install and enable the login warm-up service.
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SCRIPT_DIR/wine-plugin-warmup.sh"
BIN="$HOME/.local/bin/wine-plugin-warmup.sh"
UNIT_DIR="$HOME/.config/systemd/user"
UNIT="$UNIT_DIR/wine-plugin-warmup.service"
DRY=0
ILOK_ACCOUNT=""
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY=1 ;;
        --ilok-account) ILOK_ACCOUNT="${2:?--ilok-account needs a value}"; shift ;;
        -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

[ -f "$SRC" ] || { echo "Missing $SRC" >&2; exit 1; }

if [ "$DRY" -eq 1 ]; then
    echo "would install $BIN"
    echo "would write $UNIT and enable it"
    [ -n "$ILOK_ACCOUNT" ] && echo "would save iLok account: $ILOK_ACCOUNT"
    exit 0
fi

mkdir -p "$HOME/.local/bin" "$UNIT_DIR"
cp -a "$SRC" "$BIN"
chmod +x "$BIN"

if [ -n "$ILOK_ACCOUNT" ]; then
    mkdir -p "$HOME/.config/wine-plugin-setup"
    printf '%s\n' "$ILOK_ACCOUNT" > "$HOME/.config/wine-plugin-setup/ilok-cloud-account"
    echo "Saved iLok account for automatic cloud open: $ILOK_ACCOUNT"
fi

cat > "$UNIT" <<'EOF'
[Unit]
Description=Warm Wine plugin servers and WebView2 runtime
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=oneshot
ExecStart=%h/.local/bin/wine-plugin-warmup.sh
RemainAfterExit=yes
Nice=10
IOSchedulingClass=idle

[Install]
WantedBy=graphical-session.target
EOF

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user enable --now wine-plugin-warmup.service 2>/dev/null || \
        echo "Could not enable the user service now; it will start at next login."
fi

echo "Installed $BIN"
echo "Installed $UNIT"
echo "Log: ${XDG_STATE_HOME:-$HOME/.local/state}/wine-plugin-warmup.log"
