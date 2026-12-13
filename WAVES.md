# Waves Central on Linux

Waves Central 17.1 runs under Wine, but it has one hard requirement: it calls
PowerShell during startup to read `$PSVersionTable`. Wine's PowerShell 7 does
not execute correctly here, so Waves Central exits with **“Waves Central cannot
access PowerShell.”**

The fix is a small compatibility shim at
`C:\windows\system32\WindowsPowerShell\v1.0\powershell.exe` that reports
PowerShell 5.1 and logs any other requests. It is not a license bypass.

## Quick path

```bash
./install-waves.sh \
  --installer "/path/to/Install_Waves_Central.exe"
```

This creates `~/.wine-waves`, installs Waves Central, installs the PowerShell
shim, registers the Waves VST3 folder with yabridge, and creates a desktop
launcher.

Already have Waves Central installed in `~/.wine-waves`?

```bash
./install-waves.sh --skip-install
```

## What was tested

| Item | Result |
| --- | --- |
| Wine | system Wine 11.23 |
| Prefix | `~/.wine-waves` |
| Waves Central | 17.1.8, Electron, NSIS installer |
| Installer | `Install_Waves_Central.exe` silent `/S` worked |
| License engine | `WavesLicenseEngine` + `WavesLocalServer` |
| VST3 | `WaveShell1-VST3 17.1_x64.vst3` |
| Free pack | Magma Lil Tube, VComp, IR Live, StudioVerse |
| REAPER | Magma Lil Tube Stereo GUI opens and processes |

![Waves Magma Lil Tube in REAPER](docs/screenshots/reaper-waves-magma.png)

## Manual steps

### 1. Create an isolated prefix

```bash
export WINEPREFIX="$HOME/.wine-waves"
WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml=' wineboot -u
```

### 2. Install Waves Central

```bash
WINEPREFIX="$HOME/.wine-waves" wine "/path/to/Install_Waves_Central.exe"
```

`/S` also works for a silent install. Use the current installer; no version is
pinned.

### 3. Install the PowerShell shim

```bash
./install-waves-powershell-shim.sh --prefix "$HOME/.wine-waves"
```

It needs the .NET 10 SDK. If you do not have it:

```bash
curl -sSL https://dot.net/v1/install.sh | bash -s -- \
  --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path
```

The shim logs requests to
`C:\users\<you>\AppData\Local\Temp\waves-powershell-calls.log`.

### 4. Launch Waves Central

```bash
WINEPREFIX="$HOME/.wine-waves" \
  wine "C:\\Program Files\\Waves Central\\Waves Central.exe" --no-sandbox
```

Sign in. If the GPU process crashes, `--no-sandbox` is the important flag.

### 5. Licenses

Waves licenses are **device-based**, not iLok Cloud.

- **Old computer still works:** open Waves Central there, go to
  **Licenses → Connected Devices**, and deactivate/move the licenses. This does
  not use the yearly recovery allowance.
- **Old computer is gone:** **Licenses → Disconnected Devices**, select the old
  machine, select the licenses, choose this machine as the target, tick
  **I understand**, and click **Recover**. Waves allows recovery **once per
  year**.

Your current machine may appear as **Untitled** under Wine. That is the
hostname Wine reports; it is the right target.

### 6. Install products

Use **Install Products** in Waves Central. The free pack installs the WaveShell
and the individual plugins.

### 7. Register with yabridge

```bash
yabridgectl add "$HOME/.wine-waves/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

The desktop launcher `waves-central` runs `yabridgectl sync --prune` when
Waves Central closes, so a new WaveShell is picked up without rerunning the
wizard.

In REAPER, search for the **individual plugin names**, not just “WaveShell”:

```text
Magma Lil Tube Stereo (Waves)
VComp Mono (Waves)
IRLive Stereo (Waves)
StudioVerse Audio Effects Stereo (Waves)
```

REAPER lists WaveShell's contained plugins separately after the scan.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| “Waves Central cannot access PowerShell” | Re-run `install-waves-powershell-shim.sh` |
| PowerShell shim says command not found | Use the full path or set `WINEDLLOVERRIDES=powershell.exe=n` |
| Waves Central opens a blank/black window | Launch with `--no-sandbox` |
| Plugins open in demo mode | Licenses are not activated on this device |
| Old Mac listed but no licenses | Expand the device row; check the Disconnected Devices tab |
| VST3 not in REAPER | `yabridgectl add` the Waves VST3 folder, then `yabridgectl sync` |
| Plugin GUI opens but no audio | Check the WavesLocalServer log under `AppData/Local/Waves Audio/Logs` |

Logs:

```text
~/.wine-waves/drive_c/users/<you>/AppData/Local/Waves Audio/Logs/
```

## Uninstall

```bash
./uninstall-waves.sh --dry-run
./uninstall-waves.sh
```

This asks you to deactivate the device in Waves Central first, then removes the
prefix, yabridge links, launchers and REAPER cache entries. It moves the prefix
to `~/.local/share/plugin-disabled/` by default; add `--purge` to delete it.

See [UNINSTALL.md](UNINSTALL.md) for the general pattern.

## Notes

- Keep Waves in its own prefix; it installs its own license engine and servers.
- Do not copy the Waves license files between machines; use Waves Central.
- The repo does not include Waves installers, plugins, or licenses.
