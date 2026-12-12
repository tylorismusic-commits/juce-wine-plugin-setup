# Wine tray icons in a Wayland/SNI bar (Noctalia, Waybar, …)

Wine apps create **XEmbed** tray icons on X11/XWayland. Wayland status bars use
**StatusNotifierItem (SNI)** over D-Bus. Without a bridge, Wine draws its own
floating "Wine System Tray" window, which is the little stray wine-glass icon.

Note the direction: `snixembed` and KDE's `xembedsniproxy` proxy **SNI → XEmbed**
(the opposite of what is needed). To put a Wine XEmbed icon in a Wayland bar you
need an **XEmbed → SNI** bridge.

## wine-sni-bridge

<https://github.com/waliori/wine-sni-bridge>

It claims `_NET_SYSTEM_TRAY_S0`, dockes the Wine icon, and republishes it as an
SNI item. Clicks are forwarded to the Wine tray icon, so the app's tray menu
still works.

### Dependencies (Arch)

```bash
sudo pacman -S python-xlib python-dbus python-gobject
```

Fedora: `python3-xlib python3-dbus python3-gobject`.

### Install

```bash
mkdir -p ~/.local/bin
curl -sSL -o ~/.local/bin/wine-sni-bridge.py \
  https://raw.githubusercontent.com/waliori/wine-sni-bridge/main/wine-sni-bridge.py
chmod +x ~/.local/bin/wine-sni-bridge.py

mkdir -p ~/.config/systemd/user
cp wine-sni-bridge.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now wine-sni-bridge
```

### Check

```bash
systemctl --user status wine-sni-bridge
journalctl --user -u wine-sni-bridge -f
busctl --user call org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
  org.freedesktop.DBus.Properties Get ss \
  org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems
```

You should see a `wine-tray-…` item.

## Notes

- If the bar does not show the icon, restart the Wine app after the bridge is
  running. Wine docks new icons when the tray selection already exists.
- The icon shown is whatever Wine exposes to X11. If the Windows app does not
  supply a tray icon, Wine supplies its generic wine-glass icon. The bridge has
  no way to know the app name in that case.
- The bridge uses a managed utility window, so it does not steal keyboard focus
  (unlike `xembedsniproxy` on wlroots compositors).


## Pinned idea: native Noctalia widget

Wine's tray window is still a floating X11 window, so an app like UA Connect can
land in the middle of a workspace until a bridge docks it. A future improvement
is a native Noctalia/QuickShell widget that owns the SNI item directly (or a
small helper that exposes one SNI item per Wine tray icon), so icons can be
pinned in the bar or placed in a gap instead of living in a floating window.

Not implemented yet; documented here so it is not lost.
