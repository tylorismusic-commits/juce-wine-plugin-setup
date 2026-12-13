# Studio setup in one day

A practical order for a new Linux studio machine. The goal is to get the common
producer stack working once, in the right prefixes, and then stop thinking about
Wine.

Run the wizard with no arguments to get the menu:

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

The wizard is safe to re-run. It never deletes a prefix.

## Order that avoids most problems

| Step | What | Wizard | Time |
| --- | --- | --- | --- |
| 0 | Check host + prefix prerequisites | `--type check` | 1 min |
| 1 | System packages, Wine, yabridge, DAW launchers | any first run | 10-20 min |
| 2 | iLok / PACE licensing | `--type ilok` | 10 min |
| 3 | UAD / UA Connect | `--type uad` | 15 min + downloads |
| 4 | Slate / JST (same prefix, one cloud session) | `--type slatehelp` / `--type smart` | 15 min |
| 5 | Kontakt 8 / Native Instruments | `--type native` | 15 min + library downloads |
| 6 | Cradle Hub / GGD browser callback | `--type cradle` | 5 min |
| 7 | BSA Hub from the official installer | `--type bsa-hub` | 10 min + build |
| 8 | Waves Central / Waves plugins | `--type waves` | 10 min + downloads |
| 9 | Other plugins (BSA, Eloy, JUCE) | menu choices | as needed |

`--type studio` runs steps 2 and 3 together. It also installs the desktop
launchers and the login warm-up, so the next boot behaves the same way.

## Desktop launchers

`--type studio`, `--type ilok`, `--type uad` and `--type desktop` install
prefix-aware launchers:

| Launcher | Prefix | Runner |
| --- | --- | --- |
| iLok License Manager | `~/.wine-slate` | patched Wine |
| iLok Cloud Session | `~/.wine-slate` | patched Wine |
| UA Connect (UAD) | `~/.wine-slate` | patched Wine |
| Black Salt Audio Hub | `~/.wine-bsa` | patched Wine |
| Cradle Hub | `~/.wine` | system Wine |
| Waves Central | `~/.wine-waves` | system Wine |

They replace the Wine-generated entries, which often point at deleted test
prefixes such as `.wine-slate-test` or `.wine-studiotest`. Run this any time the
menu has duplicates:

```bash
./juce-wine-setup.sh --type desktop
```

On Fedora KDE the installer also refreshes `kbuildsycoca6`; on other desktops it
runs `update-desktop-database`.

## Prefix map

Use one prefix per vendor line. Do not mix Wine builds.

| Prefix | Wine | Put here |
| --- | --- | --- |
| `~/.wine` | system | misc plugins, Cradle/GGD, Soundtoys local |
| `~/.wine-slate` | patched D2D | Slate/JST cloud, Eventide, UAD/UA Connect, Eiosis, ML D2D |
| `~/.wine-bsa` | patched D2D | BSA Hub and BSA plugins only |
| `~/.wine-ni` | ni-wine | Native Access, Kontakt 8, NI libraries |
| `~/.wine-eloy` | system + DXVK | Eloy, AudioLoom, Drumforge, generic JUCE |
| `~/.wine-waves` | system Wine | Waves Central, WaveShell, Waves plugins |

`wine-prefix-router` picks the Wine build from the plugin's prefix. It forces
the matching `WINEPREFIX` and never lets the patched Wine touch `~/.wine`.

## Golden rules

1. **One iLok Cloud session per machine.** Put every cloud-licensed plugin in
   the prefix that holds the session (`~/.wine-slate` here). Opening it
   elsewhere closes it for everyone.
2. **Install from the vendor's own app.** Do not copy plugin folders from a
   Windows machine. Copying breaks PACE bindings, content paths, and updates.
3. **PACE first, plugins second.** A missing license looks exactly like a Wine
   hang: the plugin scans forever and never opens a window.
4. **Keep a prefix open in one Wine build.** Mixing system and patched Wine
   across the same prefix starts duplicate PACE services.
5. **Rescan after every batch.** Close the DAW, run `yabridgectl sync`, reopen.

## After each step

```bash
# What does yabridge see?
yabridgectl status | head -40

# Is PACE healthy in the prefix that needs it?
WINEPREFIX="$HOME/.wine-slate" ./check-ilok.sh

# What is installed?
cat ~/PLUGIN-CATALOG.md
```

The catalog is generated locally from `yabridgectl status`; it is not a list of
what you are entitled to.

## Minimum viable studio

If you only install four things, install these in this order:

1. **Current PACE License Support** in `~/.wine-slate` (5.10.5 tested)
2. **UA Connect** in `~/.wine-slate`, then download the licensed UAD plugins
3. **Slate/JST** in `~/.wine-slate`, with one iLok Cloud session
4. **Kontakt 8** through `ni-wine` in `~/.wine-ni`

Everything else is additive.

## What still needs a human

- Signing in to UA Connect, iLok License Manager, Slate Connect, Native Access,
  and Cradle Hub.
- Activating entitlements that are not on the signed-in account.
- Clicking through vendor installers that do not support silent install.

The scripts automate the Wine/prefix/component work around those steps, not the
accounts.
