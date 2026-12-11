#!/usr/bin/env python3
"""Point a JUCE 8.0.x Windows plugin's Direct2D renderer at the software renderer.

JUCE 8.0.12 and earlier hard-code the Direct2D renderer in Component::createNewPeer.
Under Wine that can render but swallow mouse input (or glitch on D2D layers).
JUCE 8.0.13+ added a Wine check that selects the software renderer; this script
applies the equivalent data-only change to an existing 8.0.x binary.

It locates JUCE's contextDescriptors table:
    { { "Software Renderer", constructGDI }, { "Direct2D", constructD2D } }
and rewrites the second construct pointer to the first one.

Usage:
    ./patch-juce-software.py /path/to/Plugin.vst3            # inspect only
    ./patch-juce-software.py /path/to/Plugin.vst3 --apply    # backup + patch
    ./patch-juce-software.py /path/to/Plugin.vst3 --revert
"""
import argparse
import os
import shutil
import struct
import sys


def parse_pe(data):
    if data[:2] != b"MZ":
        raise ValueError("not a PE file")
    e = struct.unpack_from("<I", data, 0x3C)[0]
    if data[e:e + 4] != b"PE\0\0":
        raise ValueError("bad PE signature")
    coff = e + 4
    nsec = struct.unpack_from("<H", data, coff + 2)[0]
    optsz = struct.unpack_from("<H", data, coff + 16)[0]
    opt = coff + 20
    magic = struct.unpack_from("<H", data, opt)[0]
    pe32p = magic == 0x20B
    imagebase = struct.unpack_from("<Q" if pe32p else "<I", data, opt + 24)[0]
    sec = opt + optsz
    sections = []
    for i in range(nsec):
        o = sec + i * 40
        name = data[o:o + 8].rstrip(b"\0").decode(errors="replace")
        vsz, va, rsz, raw = struct.unpack_from("<IIII", data, o + 8)
        sections.append((name, va, vsz, raw, rsz))
    return imagebase, sections


def off_to_rva(off, sections):
    for _, va, vsz, raw, rsz in sections:
        if raw <= off < raw + rsz:
            return va + (off - raw)
    return None


def find_all(data, needle):
    out, start = [], 0
    while True:
        i = data.find(needle, start)
        if i < 0:
            return out
        out.append(i)
        start = i + 1


def find_table(data, imagebase, sections):
    text_ranges = [(va, va + max(vsz, rsz))
                   for name, va, vsz, raw, rsz in sections if name == ".text"]

    def in_text(va):
        return any(imagebase + start <= va < imagebase + end
                   for start, end in text_ranges)

    sw_name = b"Software Renderer\0"
    d2d_name = b"Direct2D\0"
    sw_offs = find_all(data, sw_name)
    d2d_offs = find_all(data, d2d_name)
    if len(sw_offs) != 1 or len(d2d_offs) != 1:
        raise ValueError(
            f"expected one each of the renderer name strings, found "
            f"{len(sw_offs)} / {len(d2d_offs)}")
    sw_va = imagebase + off_to_rva(sw_offs[0], sections)
    d2d_va = imagebase + off_to_rva(d2d_offs[0], sections)

    candidates = []
    for i in find_all(data, struct.pack("<Q", sw_va)):
        # entry 0 name, entry 0 construct, entry 1 name, entry 1 construct
        if i + 32 > len(data):
            continue
        name1 = struct.unpack_from("<Q", data, i + 16)[0]
        c0 = struct.unpack_from("<Q", data, i + 8)[0]
        c1 = struct.unpack_from("<Q", data, i + 24)[0]
        if name1 != d2d_va:
            continue
        if not in_text(c0) or not in_text(c1):
            continue
        candidates.append((i, c0, c1))
    if len(candidates) != 1:
        raise ValueError(f"expected one descriptor table, found {len(candidates)}")
    return candidates[0]


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("plugin", help="path to the Windows .vst3/.dll binary")
    ap.add_argument("--apply", action="store_true", help="back up and patch")
    ap.add_argument("--revert", action="store_true", help="restore from .orig")
    args = ap.parse_args()

    path = os.path.abspath(args.plugin)
    if args.revert:
        backup = path + ".orig"
        if not os.path.exists(backup):
            sys.exit(f"no backup at {backup}")
        shutil.copy2(backup, path)
        print(f"restored {path} from {backup}")
        return

    data = bytearray(open(path, "rb").read())
    imagebase, sections = parse_pe(data)
    name_off, gdi_ctor, d2d_ctor = find_table(data, imagebase, sections)
    print(f"file:        {path}")
    print(f"image base:  {imagebase:#x}")
    print(f"table file:  {name_off:#x}")
    print(f"GDI ctor:    {gdi_ctor:#x}")
    print(f"D2D ctor:    {d2d_ctor:#x}")

    if d2d_ctor == gdi_ctor:
        print("\nalready uses the software renderer.")
        return

    if not args.apply:
        print("\nDry run. Re-run with --apply to back up and patch.")
        return

    backup = path + ".orig"
    if not os.path.exists(backup):
        shutil.copy2(path, backup)
        print(f"backup:      {backup}")
    struct.pack_into("<Q", data, name_off + 24, gdi_ctor)
    open(path, "wb").write(data)
    print(f"patched D2D renderer -> GDI software renderer")


if __name__ == "__main__":
    main()
