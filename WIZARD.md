# Guided setup wizard

`juce-wine-setup.sh` is the one-script front-end for installing Windows JUCE
plugins on Linux. It checks the machine, asks what you are installing and where
the installer is, then chooses the right Wine prefix, Wine build, DXVK, renderer
patch, and yabridge settings.

It is safe to run repeatedly; it does not delete existing prefixes.

## Run it

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

The script needs a terminal for its questions. It downloads its helper scripts
on first use if you did not clone the repo.

## What it asks

1. **What are you installing?**
   - Black Salt Audio plugin
   - AudioLoom / Moonbase JUCE 8
   - Eventide JUCE 8
   - Drumforge JUCE 8
   - Eloy Drums
   - Another JUCE 8 plugin
   - Another newer JUCE plugin
   - BSA Hub setup (guide only)
2. **Where is the installer?** `.exe`, `.msi`, or a folder containing one.

It then shows a plan before doing anything.

## What it does

| Choice | Prefix | Wine | Extra |
| --- | --- | --- | --- |
| BSA plugin | `~/.wine-bsa` | patched d2d1/dcomp | patches JUCE 8.0.x installers |
| AudioLoom / Eventide / Drumforge / JUCE 8 | `~/.wine-eloy` | system Wine + DXVK 2.7.1 | patches newly installed JUCE 8 plugins |
| Eloy Drums / newer JUCE | `~/.wine-eloy` | system Wine + DXVK 2.7.1 | no renderer patch |

`~/.wine-eloy` is named after Eloy Drums because it was the first plugin put
there. It is the shared prefix for all non-BSA plugins; the name is historical.

It also:

- installs missing distro packages if needed (Arch/Fedora/Debian package names)
- installs a current winetricks if the distro version lacks `dxvk2071`
- skips the full prefix setup when the target prefix already exists
  (`WIZARD_SETUP_PREFIX=1` forces a refresh)
- refuses to run the patched Wine against `~/.wine`; BSA stays in `~/.wine-bsa`
- leaves existing prefixes (`~/.wine`, `~/.wine-ni`, `~/.wine-eloy`) untouched
- warns about iLok/PACE prefixes and points at `check-ilok.sh`
- warns when system Wine is older than 10 (common on Ubuntu/Debian)
- installs prebuilt yabridge if `yabridgectl` is missing
- creates the prefix if needed
- sets the Wine browser redirect
- writes `~/.local/bin/reaper` with the right environment
- configures other DAWs via `setup-daw-compat.sh` (session env + launchers)
- registers the VST3 directory and runs `yabridgectl sync`

## Examples

**Honeycomb / AudioLoom:**

```bash
sh /tmp/juce-wine-setup.sh \
  --type audioloom \
  --installer "/path/to/Canvas Audio - Honeycomb Bass OD Installer.exe"
```

**BSA Silencer / Low Control / Instinct:**

```bash
sh /tmp/juce-wine-setup.sh \
  --type bsa \
  --installer "/path/to/Silencer-1.1.4.exe"
```

The BSA Hub must exist for licensing/activation. After the install, restart the
Hub and run `bsa-sync`.

**Eloy Drums:**

```bash
sh /tmp/juce-wine-setup.sh \
  --type eloy \
  --installer "/path/to/Eloy Drums 1.2.1 Windows.msi" \
  --content "/path/to/Bogren/Eloy Drums"
```

`--content` is optional; omit it to let the plugin download the CasaGrande kit.
See [ELOY.md](ELOY.md) for the content path and licensing.

## Non-interactive options

```text
--type NAME        bsa | audioloom | eventide | drumforge | eloy | juce8 | juce9
--installer PATH   .exe, .msi, or a folder containing one
--content PATH     Eloy content folder (optional)
--prefix PATH      override the prefix
--no-patch         do not apply the JUCE software-renderer patch
--no-deps          do not install system packages
--dry-run          show the plan and commands only
```

## Activation notes

- Keep the plugin window open while activating. The vendor page waits for the
  plugin to poll back.
- The browser must open the **current** activation URL. If a page says
  "Activating plugin.." forever, close it, click **Activate** again, and use the
  new browser window.
- The wizard patches newly installed JUCE 8 plugins to the software renderer.
  This is required for stable activation UI in AudioLoom/Eventide/Drumforge
  plugins such as Honeycomb and Zenbox.
- If the browser does not open, check
  `~/.local/share/juce-wine-tools/urls.log` and launch the last URL manually.

## After it finishes

- **BSA:** restart the Hub so it detects and activates the product; run
  `bsa-sync`.
- **Everything else:** launch REAPER with `~/.local/bin/reaper`.
- If a GUI is blank or ignores clicks, see [HOW-IT-WORKS.md](HOW-IT-WORKS.md).
- If an installer exits with `-1073741819`, see
  [BSA-INSTALLERS.md](BSA-INSTALLERS.md).

## Verified with the wizard

- Canvas Audio Honeycomb 1.0.9 (JUCE 8.0.12): installed, patched, activated
- Canvas Audio 8K 1.0.12 (JUCE 8.0.12): installed, patched, activated
- BSA CR-1, Silencer, Low Control: install/activation paths tested separately

## Limitations

- Vendor installers, content, and licenses are not included.
- The wizard cannot sign in to a vendor account for you.
- The BSA Hub is not installed by the wizard; use [FEDORA.md](FEDORA.md),
  [ARCH.md](ARCH.md), or [FROM-SCRATCH.md](FROM-SCRATCH.md).
- Automatic renderer patching applies to JUCE 8.0.x only; newer plugins are
  left untouched.
