# Eloy Drums on Wine

Eloy Drums is **JUCE 9**, not JUCE 8. It does **not** need
`patch-juce-software.py` and it does **not** need the d2d1/dcomp-patched Wine.
It runs on system Wine with DXVK 2.7.1.

The BSA bundle deliberately does **not** include Eloy: its installer, license,
and ~2.5 GB CasaGrande content are separate and proprietary.

## Prefix layout

| Prefix | Wine | Contents |
| --- | --- | --- |
| `~/.wine-eloy` | system Wine (11.23) | Eloy Drums + content |
| `~/.wine-bsa` | patched Wine | BSA Hub/plugins |

`wine-prefix-router` sends `.wine-bsa` to patched Wine and everything else,
including `.wine-eloy`, to system Wine.

## Fedora: prepare the prefix

Get the script from GitHub:

```bash
git clone https://github.com/tylorismusic-commits/juce-wine-plugin-setup.git
cd juce-wine-plugin-setup
```

or download just the helper:

```bash
curl -O https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/install-eloy-fedora.sh
chmod +x install-eloy-fedora.sh
```

Then:

```bash
./install-eloy-fedora.sh
```

It will:

- install `winetricks`, `cabextract`, `p7zip` if needed
- create `~/.wine-eloy` with system Wine
- install **DXVK 2.7.1** and `vcrun2022`
- set up the browser redirect
- register the prefix with yabridgectl and sync

Options:

```text
--no-deps    skip dnf package installation
--force      run on a non-Fedora distro
```

## Install Eloy

1. Download the **Eloy Drums Windows installer** and your content from your
   Bogren Digital account.
2. Run it in the Eloy prefix:

```bash
WINEPREFIX="$HOME/.wine-eloy" \
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
wine /path/to/EloyDrumsInstaller.exe
```

For an MSI:

```bash
WINEPREFIX="$HOME/.wine-eloy" wine msiexec /i /path/to/EloyDrums.msi
```

3. If the installer or plugin downloads the CasaGrande content, let it finish.
   The prefix ends up around 4–5 GB.
4. Register the VST3:

```bash
yabridgectl add "$HOME/.wine-eloy/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

5. Launch REAPER through the wrapper (it sets `DXVK_CONFIG` and the
   `WINELOADER` router):

```bash
~/.local/bin/reaper
```

## Verify

```bash
readlink ~/.vst3/yabridge/Bogren/Eloy\ Drums.vst3/Contents/x86_64-win/Eloy\ Drums.vst3
# must point into ~/.wine-eloy
```

In the yabridge log, Eloy should show:

```text
wine prefix:  '/home/.../.wine-eloy'
wine version: '11.23 ...'
```

If the GUI is white/blank:

- Make sure `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"` is set
  in the DAW environment; `~/.local/bin/reaper` does this.
- Check DXVK 2.7.1 is installed:
  `WINEPREFIX=~/.wine-eloy winetricks list-installed | grep dxvk`
- Do **not** apply the JUCE software patch; Eloy is JUCE 9 and does not need it.

## Arch

On this machine Eloy is already installed in `~/.wine-eloy`. The same steps
apply; `setup-juce-wine-plugins.sh` can prepare the prefix:

```bash
./setup-juce-wine-plugins.sh --prefix ~/.wine-eloy --create --reaper
```

Then run the Eloy installer and download the content.

## Notes

- Eloy's license may be machine-bound. Activate it on the new machine rather
  than copying `AppData/Roaming/Bogren`.
- The CasaGrande content is not in this repo or the portable bundle.
- BSA and Eloy can be used together: the prefixes are separate and the router
  selects the right Wine per plugin.
