# Kontakt 8 / Native Instruments

Kontakt 8 and Native Access 2 were installed with the **ni-wine** project:

<https://github.com/selimbucher/native-instruments>

That project handles the Native Access install, the `~/.wine-ni` prefix, the
NTKDaemon, and the Wine version Native Access needs. Do **not** try to install
Native Access by running `wine "Native Access.exe"` yourself.

This repository only documents the path and wires it into the one-shot wizard.
No Native Instruments installers or content are redistributed here.

## Tested state

| Item | Value |
| --- | --- |
| Prefix | `~/.wine-ni` (system Wine, managed by `ni-wine`) |
| Native Access | installed |
| Kontakt 8 | installed (`Kontakt 8.vst3`) |
| Kontakt 7 | still present (`Kontakt 7.vst3`) |
| VST2 | `Kontakt.dll` |
| yabridge | `Kontakt 8.vst3 :: VST3, legacy, 64-bit, synced` |

Kontakt shows as **legacy** in `yabridgectl status` because it is a VST3 built
with an older SDK. That is normal and it still loads.

## Fedora

```bash
sudo dnf copr enable selimbucher/ni-wine
sudo dnf install ni-wine
```

## Arch

```bash
yay -S ni-wine
```

## Ubuntu 24.04 / 26.04 and Mint 22

Follow the upstream instructions (WineHQ key + the `selimbucher/ni-wine` PPA):

```bash
sudo dpkg --add-architecture i386          # 24.04 only
wget -qO- https://dl.winehq.org/wine-builds/winehq.key |
  sudo gpg --dearmor -o /etc/apt/keyrings/winehq-archive.key
source /etc/os-release
sudo wget -NP /etc/apt/sources.list.d/ \
  https://dl.winehq.org/wine-builds/ubuntu/dists/$UBUNTU_CODENAME/winehq-$UBUNTU_CODENAME.sources
sudo add-apt-repository ppa:selimbucher/ni-wine
sudo apt update
sudo apt install ni-wine
```

## Use it

Start Native Access from the app menu, or:

```bash
native-access
```

The first start creates `~/.wine-ni` and installs Native Access there. Sign in,
then install **Kontakt 8** and your libraries from Native Access.

Do not launch Native Access with a bare `wine` command. Use `native-access` so
the ni-wine environment and prefix are set up correctly.

## yabridge

Use the **Wine 10 development build** of yabridge. The last stable release
(5.1.1) expects Wine 9.21 and will not work with ni-wine.

| Distro | Command |
| --- | --- |
| Fedora | `sudo dnf copr enable ycollet/audinux && sudo dnf install yabridge` |
| Arch | `yay -S yabridge-wine10-git yabridgectl-wine10-git` |
| Other | use the yabridge nightly build |

Then register the Native Instruments VST3 folder:

```bash
yabridgectl add "$HOME/.wine-ni/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

Rescan VST3 in REAPER or your DAW.

## Wizard shortcut

```bash
./juce-wine-setup.sh --type native
```

The wizard installs `ni-wine` with the detected package manager, runs
`ni doctor`, registers the VST3 folder, and prints the Native Access steps.

## Windows DAWs under Wine

If your DAW runs in its own Wine prefix, link that prefix with ni-wine:

```bash
ni link /path/to/daw-prefix
```

Then rescan in the DAW. `ni unlink` undoes it. Linux DAWs should use yabridge
instead of `ni link`.

## Troubleshooting

```bash
ni doctor
```

Logs:

- Native Access: `~/.wine-ni/drive_c/users/Public/Documents/Native Instruments/Logs/`
- ni-wine: `~/.local/state/ni-wine/`

If Kontakt loads but cannot find a library, check the library path in Native
Access and rescan. If the plugin does not appear at all, confirm the VST3
folder is registered and that yabridge is the Wine-10 build.
