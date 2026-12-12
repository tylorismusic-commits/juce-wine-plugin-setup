#!/usr/bin/env python3
"""Remove REAPER VST cache entries whose plugin files no longer exist.

REAPER keeps every plugin it has ever scanned in reaper-vstplugins64.ini,
including uninstalled vendors. Those stale entries still create empty company
folders in the FX browser. This removes only entries that do not match a file
or bundle directory in the configured VST paths.

Run it with REAPER closed. It backs up the cache first.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import time

RESOURCE = os.path.expanduser("~/.config/REAPER")
CACHE64 = os.path.join(RESOURCE, "reaper-vstplugins64.ini")
CACHE32 = os.path.join(RESOURCE, "reaper-vstplugins.ini")


def reaper_running() -> bool:
    try:
        return subprocess.run(["pgrep", "-x", "reaper"], capture_output=True).returncode == 0
    except FileNotFoundError:
        return False


def vst_paths() -> list[str]:
    """Read vstpath from reaper.ini; fall back to the Linux defaults."""
    ini = os.path.join(RESOURCE, "reaper.ini")
    paths: list[str] = []
    try:
        with open(ini, errors="replace") as f:
            for line in f:
                if line.startswith("vstpath="):
                    raw = line.split("=", 1)[1].strip()
                    paths.extend(p for p in raw.split(";") if p.strip())
                    break
    except OSError:
        pass
    if not paths:
        paths = ["~/.vst", "~/.vst3"]
    out = []
    for p in paths:
        p = os.path.expandvars(os.path.expanduser(p.strip()))
        if p and p not in out:
            out.append(p)
    return out


def norm(s: str) -> str:
    # REAPER replaces spaces and most punctuation with '_' but keeps dots.
    return re.sub(r"[^A-Za-z0-9_.]", "_", s)


def candidate_names() -> set[str]:
    names: set[str] = set()
    for root in vst_paths():
        if not os.path.isdir(root):
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            for n in filenames + dirnames:
                names.add(n)
                names.add(norm(n))
    return names


def vendor_of(value: str) -> str:
    m = re.search(r"\(([^()]*)\)\s*(?:!!!.*)?$", value)
    if m:
        return m.group(1).strip() or "(unknown)"
    return "(unknown)"


def clean(path: str, names: set[str], dry: bool) -> tuple[int, int, dict[str, int]]:
    if not os.path.isfile(path):
        return (0, 0, {})
    kept = []
    removed = 0
    vendors: dict[str, int] = {}
    with open(path, errors="replace") as f:
        for line in f:
            raw = line.rstrip("\n")
            if not raw or raw.startswith("[") or "=" not in raw:
                kept.append(raw)
                continue
            key, value = raw.split("=", 1)
            if key in names or norm(key) in names:
                kept.append(raw)
            else:
                removed += 1
                v = vendor_of(value)
                vendors[v] = vendors.get(v, 0) + 1
    if not dry:
        backup = f"{path}.bak.{time.strftime('%Y%m%d-%H%M%S')}"
        shutil.copy2(path, backup)
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            f.write("\n".join(kept) + "\n")
        os.replace(tmp, path)
    return (len(kept), removed, vendors)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true", help="show what would be removed")
    ap.add_argument("--force", action="store_true", help="edit even if REAPER is running (not recommended)")
    args = ap.parse_args()

    if reaper_running() and not args.force and not args.dry_run:
        print("REAPER is running. Save/close it, then rerun this command.")
        print("The cache is rewritten by REAPER on exit, so editing it now would be lost.")
        return 2

    names = candidate_names()
    print(f"VST paths: {', '.join(vst_paths())}")
    print(f"Plugin names found: {len(names)}")
    total_removed = 0
    for path in (CACHE64, CACHE32):
        kept, removed, vendors = clean(path, names, args.dry_run)
        if not os.path.isfile(path):
            continue
        total_removed += removed
        print(f"\n{os.path.basename(path)}: {kept} kept, {removed} stale")
        for v, n in sorted(vendors.items(), key=lambda kv: (-kv[1], kv[0])):
            if v != "(unknown)":
                print(f"  {n:3}  {v}")
    if args.dry_run:
        print(f"\nDry run: {total_removed} entries would be removed.")
    else:
        print(f"\nRemoved {total_removed} stale entries. Start REAPER to rebuild the FX browser.")
        print("Stale company folders disappear; installed vendors remain.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
