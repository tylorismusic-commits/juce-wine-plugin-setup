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

# Keep the 1x1 XEmbed host hidden and open menus at the bar icon.
python3 patch-wine-sni-bridge.py

mkdir -p ~/.config/systemd/user
cp wine-sni-bridge.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now wine-sni-bridge
```

### Noctalia / HiDPI

Noctalia shows SNI items in its **tray drawer**. Click the tray icon in the bar
and the Wine entries appear in the pop-out. The bridge sets `IconName="wine"` so
Noctalia also draws a themed icon for pixmap-only items.

On a 2× scaled desktop Wine can report coordinates twice as large as XWayland,
which puts the tray menu off-screen. The patch divides by `WINE_SNI_SCALE`
(default `2`). Use `WINE_SNI_SCALE=1` in the service if your desktop is 1×:

```ini
[Service]
Environment=WINE_SNI_SCALE=1
```

After restarting the bridge, restart the Wine apps (or the prefix) once so they
dock into the new tray selection. Existing icons do not re-dock by themselves.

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


## Fixed: floating wine glass

The upstream bridge creates a managed 64×32 X11 window. KWin clamps it back
onto the desktop, so it looks like a wine glass floating in a workspace. The
patch in this repo makes that host `override_redirect`, keeps it 1×1, and moves
it to the pointer only while opening a menu. The bar's tray drawer is now the
only visible representation.

The old floating window can be left over after a bridge restart. Restart the
affected Wine prefix once (`WINEPREFIX=... wineserver -k`) and relaunch the app;
it will dock into the hidden host.

## Pinned idea: native Noctalia widget

A native Noctalia/QuickShell widget that owns the SNI item directly is still a
future improvement, but the tray drawer already gives a working pop-out.
