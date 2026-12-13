# Replicate from your own Hub installer

## One command (recommended)

```bash
./juce-wine-setup.sh --type bsa-hub \
  --installer "/path/to/BlackSaltAudioHubInstaller.exe"
```

This installs the official Hub into `~/.wine-bsa`, repacks it with software
rendering, signs it, installs the launcher/browser redirect, and registers the
VST3 folder. It offers to install the .NET 10 SDK and Java if needed.

The manual steps below are the same process if you prefer to do it yourself.

This repo contains the **scripts**, not Black Salt Audio's Hub binary. Other
people can reproduce the setup, but they must download the Hub themselves from
their own Black Salt Audio account and they must own licenses for the plugins.

The patched Wine, yabridge, and scripts are public. No BSA binaries or licenses
are redistributed here.

## Requirements

- A Black Salt Audio account with the Hub and the plugins you want
- The **official Hub installer** downloaded from BSA
- Fedora 44/45 (or adapt the package names)
- `sudo`, internet access

## 1. Base packages

```bash
sudo dnf install -y wine winetricks curl tar xz zstd python3 openssl \
  xdg-utils java-17-openjdk-headless
```

Install prebuilt yabridge:

```bash
mkdir -p ~/.local/share ~/.local/bin
curl -sSL https://github.com/robbert-vdh/yabridge/releases/download/5.1.1/yabridge-5.1.1.tar.gz \
  | tar -xz -C ~/.local/share
ln -sf ~/.local/share/yabridge/yabridgectl ~/.local/bin/yabridgectl
export PATH="$HOME/.local/bin:$PATH"
```

Install the .NET SDK (used only to build the repacked Hub) and `sfextract`:

```bash
curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
  --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path
export DOTNET_ROOT="$HOME/.dotnet-sdk"
export PATH="$DOTNET_ROOT:$PATH"
dotnet tool install --tool-path "$HOME/.dotnet-tools" sfextract
```

## 2. Patched Wine

```bash
git clone https://github.com/tylorismusic-commits/juce-wine-plugin-setup.git
cd juce-wine-plugin-setup
./install-wine-d2d.sh
```

## 3. Install the official Hub into a source prefix

```bash
export WINEPREFIX="$HOME/.wine-eloy"
WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u

# Run the BSA Hub installer you downloaded. It is a Windows GUI installer.
WINEPREFIX="$HOME/.wine-eloy" \
  "$HOME/.local/share/wine-d2d1-dcomp/bin/wine" /path/to/BlackSaltAudioHubInstaller.exe
```

Click through the installer. It installs to
`C:\users\<you>\AppData\Local\Programs\Black Salt Audio Hub`.

## 4. Build the repacked, signed Hub into ~/.wine-bsa

```bash
export WINEPREFIX="$HOME/.wine-bsa"
WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u

HUB_SRC_PREFIX="$HOME/.wine-eloy" WINEPREFIX="$HOME/.wine-bsa" \
  ./build-hub-unpacked.sh
```

`build-hub-unpacked.sh` extracts the single-file Hub, patches Avalonia to
software rendering, merges the native runtime entries, installs it into
`~/.wine-bsa`, and signs it with a local self-signed `Moonbase LLC` certificate
so the install helper accepts it.

## 5. Launchers and yabridge

Copy the launchers and register the prefix:

```bash
mkdir -p ~/.local/bin
cp run-bsa-hub.sh wine-prefix-router ~/.local/bin/
chmod +x ~/.local/bin/run-bsa-hub.sh ~/.local/bin/wine-prefix-router

cat > ~/.local/bin/reaper <<'EOF'
#!/bin/sh
export DXVK_CONFIG="dxgi.enableDummyCompositionSwapchain = True"
if [ -x "$HOME/.local/bin/wine-prefix-router" ]; then
    export WINELOADER="$HOME/.local/bin/wine-prefix-router"
    unset WINESERVER
fi
exec /opt/REAPER/reaper "$@"
EOF
chmod +x ~/.local/bin/reaper

yabridgectl add "$HOME/.wine-bsa/drive_c/Program Files/Common Files/VST3"
bsa-sync   # or: yabridgectl sync
```

`run-bsa-hub.sh` also needs the browser redirect for sign-in:

```bash
PREFIX="$HOME/.wine-bsa" ./install-browser-handler.sh
```

## 6. Install and activate

1. Launch the Hub from the desktop launcher, or `~/.local/bin/bsa-hub`.
2. Sign in through the browser.
3. Click Install for each product. The launcher starts `bsa-auto-install.sh`
   so failed JUCE 8.0.x installers are patched automatically.
4. Close the Hub. The launcher runs `bsa-sync` (or run it yourself).
5. Launch REAPER through `~/.local/bin/reaper`.

Plugins are activated through the Hub; this repo does not bypass licensing.

## Notes

- The official Hub installer may also be available as a normal Windows
  installer; it only needs to be run once to provide the single-file Hub that
  `build-hub-unpacked.sh` extracts.
- If the installer is an Avalonia app and renders badly, run it with the
  patched Wine as shown above rather than system Wine.
- Do not publish the installed Hub binary or a bundle containing it.
