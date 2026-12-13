#!/bin/sh
# install-waves-powershell-shim.sh — Waves Central requires PowerShell.
#
# Wine's PowerShell 7 does not run correctly under Wine 11, and Waves Central
# refuses to start when it cannot read $PSVersionTable. This installs a tiny
# Windows .NET shim at WindowsPowerShell\v1.0\powershell.exe that:
#   - reports PowerShell 5.1 for the version probe
#   - returns success for other probes
#   - logs every request to %TEMP%\waves-powershell-calls.log
#
# This is a compatibility shim, not a license bypass.
#
# Usage:
#   ./install-waves-powershell-shim.sh [--prefix ~/.wine-waves]
set -eu

PREFIX="${WINEPREFIX:-$HOME/.wine-waves}"
DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a path}"; shift ;;
        --dry-run) DRY=1 ;;
        -h|--help) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

DOTNET="${DOTNET:-}"
if [ -z "$DOTNET" ] || [ ! -x "$DOTNET" ]; then
    if [ -x "$HOME/.dotnet-sdk/dotnet" ]; then
        DOTNET="$HOME/.dotnet-sdk/dotnet"
    else
        DOTNET="$(command -v dotnet || true)"
    fi
fi
[ -n "$DOTNET" ] && [ -x "$DOTNET" ] || {
    echo "A .NET SDK is required. Install .NET 10 SDK, or set DOTNET=/path/to/dotnet" >&2
    exit 1
}
"$DOTNET" --list-sdks 2>/dev/null | grep -qE '^10\.' || {
    echo "The .NET 10 SDK is required (found: $("$DOTNET" --list-sdks 2>/dev/null | head -n1))" >&2
    exit 1
}
[ -d "$PREFIX/drive_c" ] || { echo "Wine prefix not found: $PREFIX" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
mkdir -p "$TMP/shim"
cat > "$TMP/shim/shim.csproj" <<'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <AssemblyName>powershell</AssemblyName>
    <RuntimeIdentifier>win-x64</RuntimeIdentifier>
    <SelfContained>true</SelfContained>
    <PublishSingleFile>true</PublishSingleFile>
    <InvariantGlobalization>true</InvariantGlobalization>
  </PropertyGroup>
</Project>
EOF
cat > "$TMP/shim/Program.cs" <<'EOF'
using System;
using System.IO;
using System.Linq;

class Program {
    static int Main(string[] args) {
        try {
            var log = Path.Combine(Path.GetTempPath(), "waves-powershell-calls.log");
            File.AppendAllText(log, DateTime.Now.ToString("s") + " | " + string.Join(" ", args) + "\n");
        } catch { }

        if (args.Any(a => a.IndexOf("PSVersionTable", StringComparison.OrdinalIgnoreCase) >= 0)) {
            Console.WriteLine("5.1");
        }
        return 0;
    }
}
EOF

echo "==> Publishing the PowerShell compatibility shim"
if [ "$DRY" -eq 1 ]; then
    echo "would publish $TMP/shim and install into $PREFIX"
    exit 0
fi
DOTNET_ROOT="${DOTNET_ROOT:-$(dirname "$DOTNET")}" \
    "$DOTNET" publish "$TMP/shim" -c Release -r win-x64 --self-contained true \
    -p:PublishSingleFile=true -o "$TMP/out" >/dev/null

DEST="$PREFIX/drive_c/windows/system32/WindowsPowerShell/v1.0/powershell.exe"
mkdir -p "$(dirname "$DEST")"
[ -f "$DEST" ] && cp -a "$DEST" "$DEST.bak.$(date +%s)"
cp -a "$TMP/out/powershell.exe" "$DEST"

WINEPREFIX="$PREFIX" WINEDEBUG=-all wine reg add \
    'HKCU\Software\Wine\DllOverrides' /v powershell.exe /d native /f >/dev/null 2>&1 || true

echo "Installed PowerShell shim: $DEST"
echo "Call log: %TEMP%\\waves-powershell-calls.log"
