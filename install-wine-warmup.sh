#!/bin/sh
# install-wine-warmup.sh — install and enable the login warm-up service.
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SCRIPT_DIR/wine-plugin-warmup.sh"
BIN="$HOME/.local/bin/wine-plugin-warmup.sh"
UNIT_DIR="$HOME/.config/systemd/user"
UNIT="$UNIT_DIR/wine-plugin-warmup.service"
DRY=0

if [ "${1:-}" = "--dry-run" ]; then DRY=1; fi

[ -f "$SRC" ] || { echo "Missing $SRC" >&2; exit 1; }

if [ "$DRY" -eq 1 ]; then
    echo "would install $BIN"
    echo "would write $UNIT and enable it"
    exit 0
fi

mkdir -p "$HOME/.local/bin" "$UNIT_DIR"
cp -a "$SRC" "$BIN"
chmod +x "$BIN"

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
