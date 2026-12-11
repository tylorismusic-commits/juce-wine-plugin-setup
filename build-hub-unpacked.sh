#!/bin/sh
# Build a runnable, unpacked copy of the Black Salt Audio Hub with Avalonia
# forced to software rendering + RedirectionSurface composition.
#
# The Hub ships as a .NET 10 single-file bundle. Under Wine its Avalonia window
# is a white box because it defaults to ANGLE/WinUIComposition. This script:
#
#   1. publishes a normal .NET 10 self-contained win-x64 runtime
#   2. unpacks the Hub's single-file bundle (sfextract)
#   3. patches Avalonia.Win32.dll defaults to Software/RedirectionSurface
#   4. merges the native runtime entries that the single-file deps.json omits
#   5. installs the result into "<prefix>/.../Programs/Black Salt Audio Hub (Wine)"
#
# Original install is left untouched. Re-run after a Hub update.
#
# Requirements: .NET SDK 10.x, python3, network access on first run.
# If you only have the runtime:
#   curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- \
#     --channel 10.0 --install-dir "$HOME/.dotnet-sdk" --no-path
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_PREFIX="${HUB_SRC_PREFIX:-$HOME/.wine-eloy}"
PREFIX="${WINEPREFIX:-$HOME/.wine-bsa}"
DOTNET="${DOTNET:-$HOME/.dotnet-sdk/dotnet}"
[ -x "$DOTNET" ] || DOTNET="$(command -v dotnet || true)"
[ -n "$DOTNET" ] || { echo "dotnet not found (set DOTNET=...)" >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }

HUB_SRC="$(find "$SRC_PREFIX/drive_c/users" -maxdepth 6 -type d -path '*Programs/Black Salt Audio Hub' 2>/dev/null | head -n1)"
[ -n "$HUB_SRC" ] || { echo "BSA Hub is not installed in $SRC_PREFIX" >&2; exit 1; }
REL="${HUB_SRC#"$SRC_PREFIX/drive_c/users/"}"
USER_DIR="${REL%%/*}"
DEST="$PREFIX/drive_c/users/$USER_DIR/AppData/Local/Programs/Black Salt Audio Hub (Wine)"
mkdir -p "$(dirname "$DEST")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

echo "==> Publishing .NET 10 self-contained runtime"
mkdir -p "$TMP/appsrc"
cat > "$TMP/appsrc/hubapp.csproj" <<'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <AssemblyName>BlackSaltAudioHub</AssemblyName>
    <RuntimeIdentifier>win-x64</RuntimeIdentifier>
    <SelfContained>true</SelfContained>
    <PublishSingleFile>false</PublishSingleFile>
  </PropertyGroup>
</Project>
EOF
cat > "$TMP/appsrc/Program.cs" <<'EOF'
public static class Program { public static void Main() { } }
EOF
"$DOTNET" publish "$TMP/appsrc" -c Release -r win-x64 --self-contained true \
    -o "$TMP/app" >/dev/null

echo "==> Extracting the Hub single-file bundle"
TOOLS="$HOME/.dotnet-tools"
mkdir -p "$TOOLS"
if [ ! -x "$TOOLS/sfextract" ]; then
    "$DOTNET" tool install --tool-path "$TOOLS" sfextract >/dev/null
fi
DOTNET_ROLL_FORWARD=Major "$TOOLS/sfextract" -o "$TMP/extract" \
    "$HUB_SRC/BlackSaltAudioHub.exe" >/dev/null

echo "==> Patching Avalonia rendering defaults"
python3 - "$TMP/extract/Avalonia.Win32.dll" <<'PY'
import struct, sys
p = sys.argv[1]
d = bytearray(open(p, 'rb').read())

# RenderingMode defaults: [AngleEgl(2), Software(1)] -> [Software(1), Software(1)]
# Find: ldarg.0; ldc.i4.2; newarr Win32RenderingMode; dup; ldc.i4.0; ldc.i4.2; stelem.i4
pat = b'\x02\x18\x8d'
hits = []
i = 0
while True:
    i = d.find(pat, i)
    if i < 0:
        break
    tail = d[i+3:i+13]
    # token (4) + 25 16 18 9e 25 17 17 9e
    if len(tail) == 10 and tail[4:6] == b'\x25\x16' and tail[6] == 0x18 and tail[7] == 0x9e \
       and tail[8] == 0x25 and tail[9] in (0x17, 0x18):
        hits.append(i)
    i += 1
if len(hits) != 1:
    raise SystemExit('unexpected RenderingMode pattern count: %d' % len(hits))
d[hits[0] + 9] = 0x17  # element 0 value: ldc.i4.1 = Software

# CompositionMode defaults are a 12-byte static blob:
# [WinUIComposition(1), DirectComposition(2), RedirectionSurface(4)]
old = b'\x01\x00\x00\x00\x02\x00\x00\x00\x04\x00\x00\x00'
new = b'\x04\x00\x00\x00\x02\x00\x00\x00\x04\x00\x00\x00'
if d.count(old) != 1:
    raise SystemExit('unexpected CompositionMode blob count: %d' % d.count(old))
d = d.replace(old, new, 1)
open(p, 'wb').write(d)
print('    patched Avalonia.Win32.dll (Software + RedirectionSurface)')
PY

echo "==> Merging native runtime entries into deps.json"
python3 - "$TMP/app/BlackSaltAudioHub.deps.json" "$TMP/extract/BlackSaltAudioHub.deps.json" <<'PY'
import json, sys
runtime_deps, hub_deps = sys.argv[1], sys.argv[2]
normal = json.load(open(runtime_deps))
hub = json.load(open(hub_deps))

native = None
for libs in normal['targets'].values():
    for lib, vals in libs.items():
        if 'Runtime.win-x64' in lib and 'native' in vals:
            native = vals['native']
if not native:
    raise SystemExit('native runtime section not found in published deps')

for libs in hub['targets'].values():
    for lib, vals in libs.items():
        if 'Runtime.win-x64' in lib:
            vals['native'] = native
json.dump(hub, open(hub_deps, 'w'), indent=2)
print('    added %d native entries' % len(native))
PY

echo "==> Assembling and installing"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a "$TMP/app/." "$DEST/"
cp -a "$TMP/extract/." "$DEST/"
for f in av_libglesv2.dll libSkiaSharp.dll libHarfBuzzSharp.dll \
         juce-module-windows-x64.exe Moonbase.Hub.Daemon.exe \
         WmiLight.Native.dll icon.ico; do
    [ -f "$HUB_SRC/$f" ] && cp -a "$HUB_SRC/$f" "$DEST/"
done
rm -f "$DEST/BlackSaltAudioHub.pdb"

# The Hub install helper only accepts a caller signed by a self-signed
# "Moonbase LLC" certificate. Sign the apphost so Hub installs work.
if [ -x "$SCRIPT_DIR/sign-hub.sh" ]; then
    "$SCRIPT_DIR/sign-hub.sh" "$DEST/BlackSaltAudioHub.exe"
else
    echo "WARNING: sign-hub.sh not found; Hub installs will be rejected." >&2
fi

echo
echo "Installed: $DEST"
echo "Run with: ./run-bsa-hub.sh"
