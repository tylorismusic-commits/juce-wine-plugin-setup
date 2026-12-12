# Eloy Drums on Linux/Wine

Eloy Drums is **JUCE 9**. It does **not** need the JUCE software-renderer patch
and does **not** need the BSA d2d1/dcomp-patched Wine. It runs on system Wine
with **DXVK 2.7.1**.

The prefix it uses is `~/.wine-eloy`, named after this plugin because Eloy was
the first plugin installed there. The same prefix is used for other non-BSA JUCE
plugins (AudioLoom, Eventide, Drumforge, etc.); the name is historical.

Eloy is not included in the BSA portable bundle: the Eloy installer, content
library, and license come from Bogren Digital and are not redistributed here.

## What you need

- A Linux machine with Wine 11.x and working OpenGL/Vulkan
- yabridge + `yabridgectl`
- The **Eloy Drums Windows installer/MSI** from your Bogren Digital account
- The **CasaGrande content** (about 2.5 GB)
- Your Eloy license/account

## Fedora: prepare the prefix

Clone the repo, or put `install-eloy-fedora.sh` somewhere convenient.

```bash
git clone https://github.com/tylorismusic-commits/juce-wine-plugin-setup.git
cd juce-wine-plugin-setup
```

Run the helper with the MSI path:

```bash
chmod +x install-eloy-fedora.sh
./install-eloy-fedora.sh --msi "/path/to/Eloy Drums 1.2.1 Windows.msi"
```

If you already have the content library on another machine/prefix, copy it in the
same command:

```bash
./install-eloy-fedora.sh \
  --msi "/path/to/Eloy Drums 1.2.1 Windows.msi" \
  --content "/path/to/Bogren/Eloy Drums"
```

Without `--msi` it prepares the prefix and prints the install command.

The script:

- installs `wine`, `winetricks`, `cabextract`, `p7zip` if missing
- creates `~/.wine-eloy`
- installs **DXVK 2.7.1** and the VC++ runtime
- installs the Wine browser redirect
- runs the MSI (when `--msi` is used)
- registers the VST3 directory with yabridgectl

Options:

```text
--msi PATH      run the Eloy MSI after preparing the prefix
--content PATH  copy an existing "Bogren/Eloy Drums" content folder
--no-deps       skip dnf package installation
--force         run on a non-Fedora distribution
```

## Manual MSI install

If you did not pass `--msi`:

```bash
WINEPREFIX="$HOME/.wine-eloy" \
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
wine msiexec /i "/path/to/Eloy Drums 1.2.1 Windows.msi"
```

For an EXE installer, use `wine "/path/to/Installer.exe"`.

## Content library

Eloy expects the CasaGrande content at:

```text
~/.wine-eloy/drive_c/users/Public/Documents/Bogren/Eloy Drums
```

It is about **2.5 GB** (`Kits/`, `Grooves/`, etc.).

Two ways to get it:

1. Let the Eloy installer/plugin download the content on the target machine.
2. Copy an existing `Bogren/Eloy Drums` content folder from another install to
   the same path. The helper can do this with `--content PATH`; it accepts
   either the `Bogren/Eloy Drums` folder or its parent.

   ```bash
   ./install-eloy-fedora.sh --content "/media/usb/Bogren/Eloy Drums"
   ```

Do not copy a license file blindly; activate Eloy on the new machine with your
Bogren account. Licenses can be machine-bound.

## Register with yabridge

```bash
yabridgectl add "$HOME/.wine-eloy/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

## Launch REAPER

Use the wrapper so DXVK and the prefix router are active:

```bash
~/.local/bin/reaper
```

If the wrapper does not exist, see [ARCH.md](ARCH.md) or [FEDORA.md](FEDORA.md),
or run REAPER with:

```bash
WINEPREFIX="$HOME/.wine-eloy" \
DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True" \
reaper
```

## Verify

```bash
readlink ~/.vst3/yabridge/Bogren/Eloy\ Drums.vst3/Contents/x86_64-win/Eloy\ Drums.vst3
# must point into ~/.wine-eloy
```

In the yabridge log, Eloy should report the system Wine version (for example
`11.23`), not the patched BSA Wine (`11.0-1428…`).

## Troubleshooting

- **Blank/white GUI** — confirm `DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain
  = True"` is in the DAW environment. `~/.local/bin/reaper` sets it.
- **DXVK missing** — check:
  ```bash
  WINEPREFIX=~/.wine-eloy winetricks list-installed | grep -i dxvk
  ```
  Reinstall with:
  ```bash
  WINEPREFIX=~/.wine-eloy winetricks -q dxvk2071
  ```
- **Content not found** — confirm the `Public/Documents/Bogren/Eloy Drums`
  folder contains `Kits/` and `Grooves/`.
- **License error** — sign in/activate through the Eloy UI or your Bogren
  account; do not copy another machine's license blindly.
- **Plugin missing in REAPER** — run `yabridgectl sync`, then rescan/restart.
- **Do not** apply `patch-juce-software.py` to Eloy; it is JUCE 9 and does not
  need it.

## Ubuntu / Debian

Install the packages (see [DEBIAN-UBUNTU.md](DEBIAN-UBUNTU.md)), then use the
wizard:

```bash
sh juce-wine-setup.sh --type eloy \
  --installer "/path/to/Eloy Drums 1.2.1 Windows.msi" \
  --content "/path/to/Bogren/Eloy Drums"
```

If your distro Wine is older than 10, install WineHQ Staging first; Eloy is JUCE
9 and may not run on Wine 8/9.

## Arch

The same steps apply. The generic prefix helper can create the Eloy prefix:

```bash
./setup-juce-wine-plugins.sh --prefix "$HOME/.wine-eloy" --create --reaper
WINEPREFIX="$HOME/.wine-eloy" winetricks -q dxvk2071
```

Then install the MSI and content as above.
