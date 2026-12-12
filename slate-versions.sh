#!/bin/sh
# slate-versions.sh [filter] — show current Slate Digital / Kilohearts plugin
# versions and the direct-download URL for Complete Access.
#
# The catalog endpoint is public; the download itself requires a signed-in
# browser session on app.completeaccess.audio.
set -eu

FILTER="${1:-}"
URL="https://installers.slatedigital.com/api/installers-page/deployables"
TMP="$(mktemp "${TMPDIR:-/tmp}/slate-deployables.XXXXXX")"
trap 'rm -f "$TMP"' EXIT

if ! curl -fsSL "$URL" -o "$TMP"; then
    echo "Could not fetch $URL" >&2
    exit 1
fi

python3 - "$TMP" "$FILTER" <<'PY'
import json, sys, urllib.parse
path, flt = sys.argv[1], sys.argv[2].lower()
items = json.load(open(path))
rows = []
for it in items:
    pub = (it.get("publisherName") or "")
    if pub not in ("Slate Digital", "Kilohearts"):
        continue
    name = it.get("name") or ""
    did = it.get("id") or ""
    ver = it.get("latestWindowsVersion")
    if not ver:
        continue
    if flt and flt not in f"{name} {did} {pub}".lower():
        continue
    rows.append((pub, name, did, ver))

rows.sort()
for pub, name, did, ver in rows:
    q = urllib.parse.urlencode({"deployableId": did, "platform": "WIN", "version": ver})
    print(f"{name}  [{did}]  ({pub})")
    print(f"  latest Windows: {ver}")
    print(f"  https://app.completeaccess.audio/installers/direct-download?{q}")
    print()

if not rows:
    print("No matching plugins.")
PY
