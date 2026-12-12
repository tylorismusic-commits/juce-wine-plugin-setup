# Cradle Hub and GGD (browser sign-in)

Cradle Hub and the GetGood Drums (GGD) instruments sign in through your web
browser. The browser finishes at a custom URL:

```text
app.cradle://...
```

Linux only opens that URL if a desktop scheme handler is registered. Without
one, the browser shows nothing (or an "open with" dialog) and Cradle Hub keeps
waiting, so the download or authorization never finishes.

This repository ships a handler:

```bash
./install-cradle-handler.sh --prefix "$HOME/.wine"
```

or use the wizard:

```bash
./juce-wine-setup.sh --type cradle
```

The wizard can also install Cradle Hub in the same step:

```bash
./juce-wine-setup.sh --type cradle \
  --installer "/path/to/Cradle Hub Setup.exe"
```

## What the handler does

- writes `~/.local/bin/cradlehub-handler`
- writes `~/.local/share/applications/cradlehub-handler.desktop`
- registers `x-scheme-handler/app.cradle` and `x-scheme-handler/cradle`
- launches `C:\Program Files\Cradle\Cradle Hub.exe` with the callback URL
- logs to `~/.local/state/cradle-hub-handler.log`

It finds the browser's session even when Wine starts it with a stripped
environment, which is the usual reason a hand-written handler fails.

## Test it

```bash
xdg-mime query default x-scheme-handler/app.cradle
# should print: cradlehub-handler.desktop

xdg-open 'app.cradle://auth?test=1'
```

The test URL should open Cradle Hub (or bring the running window forward) and
append a line to the handler log:

```bash
tail -5 ~/.local/state/cradle-hub-handler.log
```

## Install Cradle Hub / GGD

Install the Windows installers under Wine as usual. The tested layout is:

| Item | Location |
| --- | --- |
| Cradle Hub | `~/.wine/drive_c/Program Files/Cradle/Cradle Hub.exe` |
| Cradle content | `C:\users\Public\Documents\Cradle` |
| GGD content | `C:\users\Public\Documents\GGD` |
| GGD program data | `C:\ProgramData\GetGood Drums` |

Tested products:

- Cradle State Machine Playtime (VST3)
- GGD Modern and Massive 2
- GGD One Kit Wonder: The Downbeat
- GGD Studio Cabs Zilla 1-5

After installing, open Cradle Hub, sign in, and authorize the products. If the
browser returns to the Hub correctly, the rest works out of the box.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| Browser says "no application" | Re-run `./install-cradle-handler.sh`; check `xdg-mime query default x-scheme-handler/app.cradle` |
| Handler runs but no window | Check `~/.local/state/cradle-hub-handler.log`; confirm `Cradle Hub.exe` exists in the prefix |
| Flatpak browser does not call the host handler | Use a native browser, or install the handler inside the Flatpak's allowed portals |
| Two Cradle Hub windows | Close the extra one; the sign-in URL goes to the running instance |
| Works once, then stops | The `.desktop` file was removed by a menu update; re-run the helper |

The scheme is `app.cradle`, not the generic `app`. We deliberately do **not**
register a handler for `app://` because that would capture every application
scheme on the system.

## Prefix note

Cradle/GGD work in normal system Wine (`~/.wine`). They do not need the patched
D2D Wine used by Slate/UAD/BSA. Keep them in the prefix where you installed
Cradle Hub.

No Cradle or GGD installers, content, or licenses are redistributed here.
