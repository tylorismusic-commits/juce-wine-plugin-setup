# Ubuntu / Debian setup

The guided wizard supports Debian-style systems. The BSA path is largely
independent of the distro because it uses the bundled patched Wine; the
non-BSA path uses system Wine + DXVK.

## Supported baseline

- **Ubuntu 22.04 or newer**
- **Debian 12 (bookworm) or newer**

The patched Wine tarball requires glibc **2.34+**, which those releases provide.
Older releases (Ubuntu 20.04, Debian 11) are not supported by that binary.

## Packages

```bash
sudo dpkg --add-architecture i386
sudo apt update
sudo apt install -y \
  wine winetricks cabextract p7zip-full curl tar xz-utils zstd \
  python3 python3-xlib python3-dbus python3-gi openssl xdg-utils
```

`python3-gi` is the Debian/Ubuntu name for PyGObject (not
`python3-gobject`).

## Wine version

- **BSA:** the wizard installs the patched Wine and creates `~/.wine-bsa` with
  it. Distro Wine version does not matter for BSA.
- **AudioLoom / Eventide / Drumforge / Eloy:** these use system Wine. Ubuntu
  24.04 ships Wine 9.x and Debian 12 ships 8.x; both are older than the Wine
  10/11 builds used for testing. If those plugins fail, install WineHQ Staging:

  <https://wiki.winehq.org/Ubuntu>

  Follow the WineHQ instructions for your release, then run the wizard again.
  The wizard prints a warning when it detects Wine older than 10.

The wizard also installs a current `winetricks` if the distro version lacks the
`dxvk2071` verb.

## Run the wizard

```bash
curl -fsSL https://raw.githubusercontent.com/tylorismusic-commits/juce-wine-plugin-setup/main/juce-wine-setup.sh \
  -o /tmp/juce-wine-setup.sh
sh /tmp/juce-wine-setup.sh
```

Choose the plugin class and give it the vendor installer. Examples:

```bash
sh /tmp/juce-wine-setup.sh --type bsa \
  --installer "/path/to/Silencer-1.1.4.exe"

sh /tmp/juce-wine-setup.sh --type audioloom \
  --installer "/path/to/Canvas Audio - Honeycomb Bass OD Installer.exe"

sh /tmp/juce-wine-setup.sh --type eloy \
  --installer "/path/to/Eloy Drums 1.2.1 Windows.msi" \
  --content "/path/to/Bogren/Eloy Drums"
```

## BSA Hub

The wizard installs BSA **plugin** installers, not the Hub. On Debian/Ubuntu:

- use a portable bundle if someone built one for you, or
- follow [FROM-SCRATCH.md](FROM-SCRATCH.md) with the packages above.

The Hub runs in `~/.wine-bsa` under patched Wine; its install helper needs the
locally signed Hub apphost.

## Notes / current status

- The Debian/Ubuntu path uses the same scripts as Arch/Fedora and is intended to
  work, but has not been tested on physical Debian/Ubuntu hardware here.
- 64-bit VST3 plugins only; the patched Wine build is x86_64.
- If a plugin fails, include the wizard output, `wine --version`, and the
  yabridge log. See [README.md](README.md) for log commands.
- Vendor installers, content, and licenses are still required from your own
  accounts.
