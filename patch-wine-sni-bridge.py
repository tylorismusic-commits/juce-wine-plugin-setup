#!/usr/bin/env python3
"""Patch wine-sni-bridge.py so its XEmbed host stays hidden.

Upstream's bridge creates a managed 64x32 (or wider) X11 tray window. KWin can
clamp that window back onto the desktop, which looks like a wine glass floating
in the middle of a workspace. This patch:

  * makes the host override-redirect and 1x1
  * keeps it clipped while icons are docked
  * moves it to the tray click position when the SNI item is activated
  * divides pointer coordinates by WINE_SNI_SCALE (default 2) because Wine can
    report 2x the XWayland coordinates on HiDPI desktops
  * sets IconName="wine" so hosts that ignore pixmap-only items still draw it
  * uses the icon's WM_CLASS as the item title

Usage:
  python3 patch-wine-sni-bridge.py [/path/to/wine-sni-bridge.py]
  systemctl --user restart wine-sni-bridge
"""
import os
import sys
import time
import shutil

DEFAULT = os.path.expanduser("~/.local/bin/wine-sni-bridge.py")

PATCHES = [
    (
        """            event_mask=(X.StructureNotifyMask | X.SubstructureNotifyMask |
                       X.PropertyChangeMask | X.ExposureMask),
            override_redirect=False
        )""",
        """            event_mask=(X.StructureNotifyMask | X.SubstructureNotifyMask |
                       X.PropertyChangeMask | X.ExposureMask),
            override_redirect=True
        )""",
    ),
    (
        """        self._tray_window.configure(x=-9999, y=-9999)""",
        """        # Keep the XEmbed host off-screen. A normal managed window gets
        # clamped back onto the desktop by KWin, which is the floating icon.
        sw = self._root.get_geometry().width
        self._tray_window.configure(x=max(0, sw - 1), y=0, width=1, height=1)""",
    ),
    (
        """            # Resize tray window
            n = len(self._active_icons) + 1
            self._tray_window.configure(width=max(1, n * 32), height=32)""",
        """            # Keep the host 1x1 so the docked icons are clipped/invisible.
            # The SNI item in the bar is the visible representation.
            self._tray_window.configure(width=1, height=1)""",
    ),
    (
        """        try:
            geom = icon_win.get_geometry()
            cx, cy = geom.width // 2, geom.height // 2
            for EvType in [protocol.event.ButtonPress, protocol.event.ButtonRelease]:
                mask = X.ButtonPressMask if EvType == protocol.event.ButtonPress else X.ButtonReleaseMask
                state = 0 if EvType == protocol.event.ButtonPress else (1 << (7 + button))
                icon_win.send_event(EvType(
                    time=X.CurrentTime, root=self._root, window=icon_win,
                    child=X.NONE, root_x=0, root_y=0, event_x=cx, event_y=cy,
                    state=state, detail=button, same_screen=True), event_mask=mask)""",
        """        try:
            geom = icon_win.get_geometry()
            cx, cy = geom.width // 2, geom.height // 2
            # Move the hidden host to the user's pointer so the Windows app
            # opens its tray menu at the bar icon rather than in a corner.
            ptr = self._root.query_pointer()
            # Wine reports its own virtual screen coordinates. On a HiDPI
            # desktop those can be 2x the XWayland root coordinates, which
            # puts the tray menu off-screen. WINE_SNI_SCALE overrides this.
            try:
                scale = float(os.environ.get("WINE_SNI_SCALE", "2") or "1")
            except ValueError:
                scale = 1.0
            if scale <= 0:
                scale = 1.0
            rx = int(ptr.root_x / scale)
            ry = int(ptr.root_y / scale)
            self._tray_window.configure(x=rx, y=ry, width=1, height=1)
            self._display.sync()
            for EvType in [protocol.event.ButtonPress, protocol.event.ButtonRelease]:
                mask = X.ButtonPressMask if EvType == protocol.event.ButtonPress else X.ButtonReleaseMask
                state = 0 if EvType == protocol.event.ButtonPress else (1 << (7 + button))
                icon_win.send_event(EvType(
                    time=X.CurrentTime, root=self._root, window=icon_win,
                    child=X.NONE, root_x=rx, root_y=ry, event_x=cx, event_y=cy,
                    state=state, detail=button, same_screen=True), event_mask=mask)""",
    ),
    (
        """            "IconName": "",""",
        """            # Some hosts (including Noctalia) ignore pixmap-only items. Keep a
            # themed fallback so the tray entry is always visible.
            "IconName": "wine",""",
    ),
    (
        """            slot["icon_key"] = self._get_icon_key(icon_win)
            slot["sni"].bind(icon_xid)""",
        """            slot["icon_key"] = self._get_icon_key(icon_win)
            slot["sni"].bind(icon_xid)
            if slot["icon_key"] and slot["icon_key"] != "unknown":
                slot["sni"]._title = slot["icon_key"]
                slot["sni"].NewTitle()""",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    if not os.path.isfile(path):
        print(f"not found: {path}", file=sys.stderr)
        print("Install wine-sni-bridge first (see TRAY.md).", file=sys.stderr)
        return 1
    s = open(path).read()
    changed = 0
    for old, new in PATCHES:
        if new in s:
            continue
        if old not in s:
            print("warning: a patch hunk did not match; upstream may have changed")
            continue
        s = s.replace(old, new, 1)
        changed += 1
    if not changed:
        print("already patched")
        return 0
    backup = f"{path}.bak.{int(time.time())}"
    shutil.copy2(path, backup)
    open(path, "w").write(s)
    print(f"patched {path}")
    print(f"backup  {backup}")
    print("Restart the service, then restart Wine apps so they re-dock:")
    print("  systemctl --user restart wine-sni-bridge")
    return 0


if __name__ == "__main__":
    sys.exit(main())
