# Guided setup wizard

`juce-wine-setup.sh` is the one-script front-end for installing a Windows
plugin studio on Linux. It checks the machine, asks what you want to do, then
chooses the right Wine prefix, Wine build, DXVK/renderer patch, licensing step,
and yabridge settings.

It is safe to run repeatedly. It does not delete existing prefixes. Installer
prompts accept the **current vendor build**; no version or filename is assumed.
If you point at a folder with several `.exe` files, it lists them and asks which
one to use.

## Run it

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

The script needs a terminal for its questions. It downloads its helper scripts
on first use if you did not clone the repo. Each path handles its own prefix,
installer, yabridge registration, desktop launchers and warm-up where relevant.
Only vendor account sign-ins are manual; those steps say **WAITING**.

## Main menu

```text
FIRST-TIME SETUP
 0) Check prerequisites / doctor (start here)
 1) Studio setup: iLok/PACE, then UAD/UA Connect (recommended)
 2) iLok/PACE licensing only
 3) Slate / JST / cloud iLok help
 4) Kontakt 8 / Native Instruments (ni-wine)
 5) Cradle Hub / GGD browser redirect

INSTALL A PLUGIN
 6) Smart install (D2D / iLok-aware prefix choice)
 7) UAD / UA Connect only (assumes iLok is set up)
 8) Black Salt Audio plugin
 9) Eloy Drums
10) Another JUCE 8 plugin
11) Another newer JUCE plugin
12) AudioLoom / Moonbase JUCE 8
13) Eventide JUCE 8
14) Drumforge JUCE 8
15) Black Salt Audio Hub (install + patch official installer)

FIX / CHECK
16) Diagnose my existing setup
17) Optimize plugin load times + clean REAPER list
18) Repair desktop launchers (iLok, UA Connect, BSA Hub, Cradle)
19) Waves Central (new prefix + PowerShell shim)
20) Repair an existing install (wrong fix, GUI, prefix, cache)
```

## What each path does

| Path | Prefix | Wine | What happens |
| --- | --- | --- | --- |
| `check` | all | — | host tools + every prefix; can install missing packages |
| `studio` | `~/.wine-slate` | patched d2d1/dcomp | iLok/PACE, then UA Connect + UAD watcher |
| `ilok` | `~/.wine-slate` | patched d2d1/dcomp | installs the current PACE License Support, starts PACE, checks licenses, opens ILM |
| `uad` | `~/.wine-slate` | patched d2d1/dcomp | installs PACE if provided, UA Connect, component watcher, launchers |
| `native` | `~/.wine-ni` | ni-wine | installs the ni-wine package, runs `ni doctor`, registers VST3 |
| `cradle` | `~/.wine` | system | installs the `app.cradle://` handler; optionally installs Cradle Hub |
| `slatehelp` | `~/.wine-slate` | patched d2d1/dcomp | prints the Slate/JST/cloud checklist |
| `diagnose` | all | — | prints prefixes, PACE, yabridge, and license summaries |
| `optimize` | all | — | warm-up service, yabridge groups, font slimming, REAPER cache cleanup |
| `desktop` | all | — | writes prefix-aware iLok, UA Connect, BSA Hub, Cradle and Waves launchers; removes Wine-generated duplicates |
| `waves` | `~/.wine-waves` | system Wine | Waves Central, PowerShell shim, launcher, yabridgectl |
| `repair` | all | — | patches an installed plugin, repairs a prefix, or refreshes links/cache |
| `smart` | varies | system or patched | detects D2D/iLok and asks where to install |
| `bsa-hub` | `~/.wine-bsa` | patched d2d1/dcomp | installs the official Hub, then repacks/software-renders/signs it |
| `bsa` | `~/.wine-bsa` | patched d2d1/dcomp | offers Hub setup if missing, then patches the plugin installer |
| `audioloom` / `eventide` / `drumforge` / `juce8` | `~/.wine-eloy` | system + DXVK | patches newly installed JUCE 8 plugins |
| `eloy` / `juce9` | `~/.wine-eloy` | system + DXVK | no renderer patch |

`~/.wine-eloy` is named after Eloy Drums because it was the first plugin put
there. It is the shared prefix for non-BSA JUCE plugins; the name is historical.

## Examples

**Check a new machine first:**

```bash
sh /tmp/juce-wine-setup.sh --type check
```

**First-time studio (iLok → UAD):**

```bash
sh /tmp/juce-wine-setup.sh --type studio \
  --installer "/path/to/UA Connect Installer.exe" \
  --license-installer "/path/to/License Support Installer.exe"
```

**iLok only:**

```bash
sh /tmp/juce-wine-setup.sh --type ilok \
  --license-installer "/path/to/License Support Win64.exe"
```

**UAD only (PACE already set up):**

```bash
sh /tmp/juce-wine-setup.sh --type uad \
  --installer "/path/to/UA Connect Installer.exe"
```

**Kontakt 8:**

```bash
sh /tmp/juce-wine-setup.sh --type native
```

**Cradle / GGD:**

```bash
sh /tmp/juce-wine-setup.sh --type cradle
```

**Repair an installed plugin / prefix:**

```bash
sh /tmp/juce-wine-setup.sh --type repair
```

**Waves Central / Waves plugins:**

```bash
sh /tmp/juce-wine-setup.sh --type waves \
  --installer "/path/to/Install_Waves_Central.exe"
```

**Faster loading + clean REAPER FX browser:**

```bash
sh /tmp/juce-wine-setup.sh --type optimize
```

**Repair desktop launchers:**

```bash
sh /tmp/juce-wine-setup.sh --type desktop
```

**BSA Hub from the official installer:**

```bash
sh /tmp/juce-wine-setup.sh --type bsa-hub \
  --installer "/path/to/Black Salt Audio Hub Installer.exe"
```

The wizard installs the Hub into `~/.wine-bsa`, then repacks it with software
rendering and the local Moonbase LLC signature. It offers to install the .NET 10
SDK and Java if they are missing.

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
--type NAME        check | studio | ilok | uad | native | cradle | optimize |
                   desktop | bsa | bsa-hub | waves | audioloom | eventide |
                   drumforge | eloy | juce8 | juce9 | smart | diagnose
--installer PATH   .exe, .msi, or a folder containing one
--content PATH     Eloy content folder (optional)
--prefix PATH      override the prefix
--license-installer PATH  PACE License Support installer (iLok/UAD)
--ilok-account ID  iLok account for automatic cloud reopen
--repair KIND      gui | prefix | bsa-move | slate | reaper | ilok | uad |
                   waves | desktop | diagnose
--plugin PATH      plugin .vst3 for --repair gui
--fix              with check/studio: install missing packages/verbs
--ilok-cloud-open  after iLok setup, offer to open the iLok Cloud session
--no-patch         do not apply the JUCE software-renderer patch
--no-deps          do not install system packages
--dry-run          show the plan and commands only
```

## What it changes on the system

- installs missing distro packages when needed (Arch/Fedora/Debian names)
- installs a current winetricks when a system-Wine path needs `dxvk2071`
- installs the patched d2d1/dcomp Wine when a path needs it
- installs prebuilt yabridge if `yabridgectl` is missing
- creates the target prefix if needed
- sets the Wine browser redirect for login pages
- writes `~/.local/bin/reaper` with the right environment
- configures other DAWs via `setup-daw-compat.sh`
- registers the VST3 directory and runs `yabridgectl sync`
- copies the UAD helpers to `~/.local/bin`
- writes the Cradle URL handler when you choose that path

It refuses to run the patched Wine against `~/.wine`, and leaves existing
prefixes untouched unless one is the target. The optimize path makes reversible
changes only; see [OPTIMIZE.md](OPTIMIZE.md).

## Activation notes

- Keep the plugin window open while activating. The vendor page waits for the
  plugin to poll back.
- The browser must open the **current** activation URL. If a page says
  "Activating plugin.." forever, close it, click **Activate** again, and use the
  new browser window.
- For Cradle/GGD, the browser must be able to open `app.cradle://`. Run
  `--type cradle` once; see [CRADLE-GGD.md](CRADLE-GGD.md).
- PACE plugins with no license look like a hang. Run `check-ilok.sh` before
  blaming yabridge.
- UAD "License Missing" means the account does not own the product. The
  component watcher cannot create an entitlement.

## If it fails

The wizard writes a support report and prints a polite request to open a bug
report with the file attached:

```text
~/.local/state/juce-wine-setup/reports/latest-report.txt
```

The report contains the distro, Wine/yabridge versions, prefixes, services and
recent logs, but no passwords or license data.

## Logs

| What | Where |
| --- | --- |
| Wizard / UAD watcher | `~/.uad-watch.log` |
| UA Connect | `~/.wine-slate/drive_c/users/*/AppData/Local/Universal Audio/Logs/` |
| Cradle callback | `~/.local/state/cradle-hub-handler.log` |
| Wine browser URLs | `~/.local/share/juce-wine-tools/urls.log` |
| ni-wine | `~/.local/state/ni-wine/` |
| Native Access | `~/.wine-ni/drive_c/users/Public/Documents/Native Instruments/Logs/` |

See [STUDIO-SETUP.md](STUDIO-SETUP.md) for the recommended order.
