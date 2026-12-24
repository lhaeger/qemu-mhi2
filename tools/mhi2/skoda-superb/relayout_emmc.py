#!/usr/bin/env python3
"""Enlarge the app slot of an MHI2 emulator eMMC template.

The bootstrap template (VW K3342 capture) has a 972 MiB app partition; the
Skoda P4526 app.img needs more. This writes a new sparse disk where partition 1
(app, type 177) is big enough and every byte after it (boardbook, ota and the
extended chain with its formatted QNX6 data partitions) is moved by the same
whole-MiB delta. EBR entries are relative to the extended partition, so only
the three primary MBR entries after the app change. The disk is padded to a
power of two because QEMU's SD/eMMC model requires that.

Emulator input only. The source template is opened read-only.
"""
import argparse
import json
import struct
from pathlib import Path

SECTOR = 512
ALIGN = 2048          # 1 MiB in sectors
CHUNK = 1024 * 1024


def entries(table):
    result = []
    for i in range(4):
        raw = table[446 + 16 * i:462 + 16 * i]
        kind = raw[4]
        start, count = struct.unpack_from('<II', raw, 8)
        result.append((kind, start, count))
    return result


def logical_chain(src, ext_start):
    """Return (ebr_lba, data_start_abs, count) for each logical partition."""
    chain, ebr = [], ext_start
    while True:
        src.seek(ebr * SECTOR)
        table = src.read(SECTOR)
        if table[510:] != b'\x55\xaa':
            raise ValueError(f'Bad EBR signature at LBA {ebr}')
        (kind, rel, count), (next_kind, next_rel, _) = entries(table)[:2]
        chain.append((ebr, ebr + rel, count, kind))
        if next_kind != 5:
            return chain
        ebr = ext_start + next_rel


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('template', type=Path)
    ap.add_argument('app', type=Path)
    ap.add_argument('output', type=Path)
    args = ap.parse_args()

    app_size = args.app.stat().st_size
    if app_size % SECTOR:
        raise SystemExit('App image is not a whole number of sectors')
    app_sectors = app_size // SECTOR
    disk_size = args.template.stat().st_size

    with args.template.open('rb') as src:
        mbr = bytearray(src.read(SECTOR))
        if mbr[510:] != b'\x55\xaa':
            raise SystemExit('Template has no MBR signature')
        parts = entries(mbr)
        app_kind, app_start, app_count = parts[0]
        if app_kind not in (177, 178):
            raise SystemExit(f'Unexpected app partition type {app_kind}')
        old_next = parts[1][1]
        new_next = -(-(app_start + app_sectors) // ALIGN) * ALIGN
        delta = max(0, new_next - old_next)
        if delta == 0:
            raise SystemExit('App already fits; no relayout needed')
        if any(start < old_next for _, start, count in parts[1:] if count):
            raise SystemExit('A partition after the app starts before it ends')
        ext = [p for p in parts if p[0] == 5]
        chain = logical_chain(src, ext[0][1]) if ext else []

        new_size = disk_size + delta * SECTOR
        padded = 1 << (new_size - 1).bit_length()

        # New MBR: app slot spans up to the shifted boardbook; later primaries move.
        struct.pack_into('<I', mbr, 446 + 12, new_next - app_start)
        for i in range(1, 4):
            kind, start, count = parts[i]
            if count:
                struct.pack_into('<I', mbr, 446 + 16 * i + 8, start + delta)

        with args.output.open('xb') as dst:
            dst.truncate(padded)
            offset = 0
            src.seek(0)
            while chunk := src.read(CHUNK):
                if any(chunk):
                    # Chunks are 1 MiB aligned and the boundary is too, so a
                    # chunk is wholly before or wholly after it.
                    target = offset if offset < old_next * SECTOR else offset + delta * SECTOR
                    dst.seek(target)
                    dst.write(chunk)
                offset += len(chunk)
            dst.seek(0)
            dst.write(mbr)

    layout = {
        'source': str(args.template), 'app': str(args.app),
        'app_sectors': app_sectors, 'delta_sectors': delta,
        'disk_bytes': padded,
        'primary': [dict(type=k, start=s, count=c) for k, s, c in entries(mbr)],
        'logical': [dict(type=k, start=s + delta, count=c) for _, s, c, k in chain],
    }
    args.output.with_suffix('.layout.json').write_text(json.dumps(layout, indent=2) + '\n')
    print(json.dumps(layout, indent=2))


if __name__ == '__main__':
    main()
