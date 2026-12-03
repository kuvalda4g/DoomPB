#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - independent M4-04 synthetic sprite/masked golden generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Integer-only oracle for manual synthetic sprite/drawseg scenes. It does not
# import or call production PureBasic code, does not read an IWAD and contains
# only original synthetic post/payload patterns. It emits a PureBasic fixture
# with exact 64,000-byte frames, hashes, manual vis/drawseg records and expected
# interleaving counters. The reference math follows pinned r_things.c/r_segs.c/
# r_draw.c with explicit signed-32 wraparound.
# -----------------------------------------------------------------------------

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

W, H = 320, 200
BASE = 13
FRACUNIT = 65536
CENTERY = 100
CENTERYFIXED = CENTERY * FRACUNIT
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3
FUZZ_OFFSETS = [320, -320, 320, -320, 320, 320, -320,
                320, 320, -320, 320, 320, 320, -320,
                320, 320, 320, -320, -320, -320, -320,
                320, -320, -320, 320, 320, 320, 320, -320,
                320, -320, 320, 320, -320, -320, 320,
                320, -320, -320, -320, -320, 320, 320,
                320, 320, -320, 320, 320, -320, 320]


def u32(x: int) -> int:
    return x & 0xFFFFFFFF


def s32(x: int) -> int:
    x &= 0xFFFFFFFF
    return x - 0x100000000 if x >= 0x80000000 else x


def fmul(a: int, b: int) -> int:
    return s32((a * b) >> 16)


def fdiv(a: int, b: int) -> int:
    return s32((a << 16) // b)


def fnv64(frame: bytearray) -> int:
    h = FNV_OFFSET
    for b in frame:
        h ^= b
        h = (h * FNV_PRIME) & 0xFFFFFFFFFFFFFFFF
    return h


def colormap_lookup(m: int, p: int) -> int:
    return (p + 9 * m) & 255


class Patch:
    def __init__(self, width: int, height: int, posts: list[tuple[int, int]],
                 values: list[int]):
        self.width = width
        self.height = height
        self.posts = posts
        self.values = values


class Sprite:
    def __init__(self, **kw):
        self.__dict__.update(kw)


class DrawSeg:
    def __init__(self, **kw):
        self.__dict__.update(kw)


def raster_sprite(frame: bytearray, rec: Sprite, patch: Patch,
                  top: list[int], bottom: list[int], fuzzpos: int) -> dict:
    writes = unique = repeated = fuzzwrites = 0
    scale = rec.scale
    iscale = abs(rec.xiscale)
    spr_top = s32(CENTERYFIXED - fmul(rec.texturemid, scale))
    frac = rec.startfrac
    for x in range(rec.x1, rec.x2 + 1):
        for topdelta, length in patch.posts:
            ptop = s32(spr_top + s32(scale * topdelta))
            pbot = s32(ptop + s32(scale * length))
            yl = s32(ptop + FRACUNIT - 1) >> 16
            yh = s32(pbot - 1) >> 16
            if yh >= bottom[x]:
                yh = bottom[x] - 1
            if yl <= top[x]:
                yl = top[x] + 1
            if yl < 0:
                yl = 0
            if yh > H - 1:
                yh = H - 1
            if yh < 0 or yl > H - 1 or yl > yh:
                continue
            if rec.shadow:
                if yl == 0:
                    yl = 1
                if yh == H - 1:
                    yh = H - 2
                if yl > yh:
                    continue
                for y in range(yl, yh + 1):
                    off = FUZZ_OFFSETS[fuzzpos]
                    nb = frame[(y * W + x) + off]
                    frame[y * W + x] = colormap_lookup(6, nb)
                    fuzzpos = (fuzzpos + 1) % 50
                    writes += 1
                    fuzzwrites += 1
            else:
                dctexmid = s32(rec.texturemid - (topdelta << 16))
                f = s32(dctexmid + s32((yl - CENTERY) * iscale))
                for y in range(yl, yh + 1):
                    sample = (f >> 16) & 127
                    if sample >= length:
                        sample = length - 1
                    src = patch.values[sample]
                    frame[y * W + x] = colormap_lookup(rec.mapindex, src)
                    writes += 1
                    f = s32(f + iscale)
        frac = s32(frac + rec.xiscale)
    return {"writes": writes, "fuzz": fuzzwrites, "fuzzpos": fuzzpos}


def raster_masked(frame: bytearray, ds: DrawSeg, patch: Patch,
                  x1: int, x2: int, top: list[int], bottom: list[int]) -> int:
    writes = 0
    iscale = 0xFFFFFFFF // ds.scale1
    spr_top = s32(CENTERYFIXED - fmul(ds.texturemid, ds.scale1))
    for x in range(x1, x2 + 1):
        for topdelta, length in patch.posts:
            ptop = s32(spr_top + s32(ds.scale1 * topdelta))
            pbot = s32(ptop + s32(ds.scale1 * length))
            yl = s32(ptop + FRACUNIT - 1) >> 16
            yh = s32(pbot - 1) >> 16
            if yh >= bottom[x]:
                yh = bottom[x] - 1
            if yl <= top[x]:
                yl = top[x] + 1
            if yl < 0:
                yl = 0
            if yh > H - 1:
                yh = H - 1
            if yh < 0 or yl > H - 1 or yl > yh:
                continue
            dctexmid = s32(ds.texturemid - (topdelta << 16))
            f = s32(dctexmid + s32((yl - CENTERY) * iscale))
            for y in range(yl, yh + 1):
                sample = (f >> 16) & 127
                if sample >= length:
                    sample = length - 1
                frame[y * W + x] = colormap_lookup(ds.mapindex, patch.values[sample])
                writes += 1
                f = s32(f + iscale)
    return writes


def draw_masked_rscene(sprites: list[Sprite], patches: dict[int, Patch],
                       drawsegs: list[DrawSeg], masked_patch: Patch,
                       masked_ds_index: int, scene_id: str) -> tuple[bytearray, dict]:
    frame = bytearray([BASE]) * (W * H)
    sprite_pixels: set[int] = set()
    masked_pixels: set[int] = set()
    clips_top = [[-1] * W for _ in drawsegs]
    clips_bottom = [[H] * W for _ in drawsegs]
    for i, ds in enumerate(drawsegs):
        if ds.silhouette:
            for x in range(ds.x1, ds.x2 + 1):
                clips_top[i][x] = ds.clip_top[x] if ds.clip_top else -1
                clips_bottom[i][x] = ds.clip_bottom[x] if ds.clip_bottom else H

    fuzzpos = 0
    partial_cols = final_cols = skipped = 0
    sprite_writes = fuzz_writes = 0
    for rec in sprites:
        top = [-1] * W
        bottom = [H] * W
        bottom_set = [False] * W
        top_set = [False] * W
        for i in range(len(drawsegs) - 1, -1, -1):
            ds = drawsegs[i]
            if ds.x1 > rec.x2 or ds.x2 < rec.x1:
                continue
            if ds.silhouette == 0 and not ds.masked:
                continue
            r1 = max(ds.x1, rec.x1)
            r2 = min(ds.x2, rec.x2)
            high = max(ds.scale1, ds.scale2)
            low = min(ds.scale1, ds.scale2)
            behind = high < rec.scale or (low < rec.scale and ds.side_behind)
            if behind:
                if ds.masked:
                    before = bytearray(frame)
                    raster_masked(frame, ds, masked_patch, r1, r2,
                                  ds.clip_top, ds.clip_bottom)
                    for idx in range(W * H):
                        if frame[idx] != before[idx]:
                            masked_pixels.add(idx)
                    for x in range(r1, r2 + 1):
                        if ds.pending[x]:
                            ds.pending[x] = 0
                            partial_cols += 1
                continue
            sil = ds.silhouette
            if rec.gz >= ds.bsil:
                sil &= ~1
            if rec.gzt <= ds.tsil:
                sil &= ~2
            if sil & 1:
                for x in range(r1, r2 + 1):
                    if not bottom_set[x]:
                        bottom[x] = clips_bottom[i][x]
                        bottom_set[x] = True
            if sil & 2:
                for x in range(r1, r2 + 1):
                    if not top_set[x]:
                        top[x] = clips_top[i][x]
                        top_set[x] = True
        for x in range(rec.x1, rec.x2 + 1):
            if not bottom_set[x]:
                bottom[x] = H
            if not top_set[x]:
                top[x] = -1
        before = bytearray(frame)
        stats = raster_sprite(frame, rec, patches[0], top, bottom, fuzzpos)
        fuzzpos = stats["fuzzpos"]
        sprite_writes += stats["writes"]
        fuzz_writes += stats["fuzz"]
        for idx in range(W * H):
            if frame[idx] != before[idx]:
                sprite_pixels.add(idx)

    for i in range(len(drawsegs) - 1, -1, -1):
        ds = drawsegs[i]
        if ds.masked:
            for x in range(ds.x1, ds.x2 + 1):
                if not ds.pending[x]:
                    skipped += 1
                    continue
                final_cols += 1
                before = bytearray(frame)
                raster_masked(frame, ds, masked_patch, x, x,
                              ds.clip_top, ds.clip_bottom)
                for idx in range(W * H):
                    if frame[idx] != before[idx]:
                        masked_pixels.add(idx)
                ds.pending[x] = 0

    union = sprite_pixels | masked_pixels
    changed = sum(1 for i in union if frame[i] != BASE)
    return frame, {
        "scene": scene_id,
        "partial_cols": partial_cols,
        "final_cols": final_cols,
        "skipped": skipped,
        "sprite_writes": sprite_writes,
        "fuzz": fuzz_writes,
        "sprite_pixels": sprite_pixels,
        "masked_pixels": masked_pixels,
        "union": len(union),
        "intersection": len(sprite_pixels & masked_pixels),
        "changed": changed,
    }

def emit_longs(out: list[str], name: str, values: list[int]):
    out.append(f"{name}:")
    for i in range(0, len(values), 8):
        out.append("  Data.l " + ", ".join(str(v) for v in values[i:i + 8]))


def emit_bytes(out: list[str], name: str, values: bytes):
    out.append(f"{name}:")
    for i in range(0, len(values), 32):
        out.append("  Data.b " + ", ".join(str(v) for v in values[i:i + 32]))


def emit_patch(out: list[str], name: str, p: Patch, payload: list[int]):
    out.append(f"{name}:")
    out.append(f"  Data.l {p.width}, {p.height}, {len(p.posts)}")
    for td, ln in p.posts:
        out.append(f"  Data.l {td}, {ln}")
    out.append(f"  Data.l {len(payload)}")
    emit_bytes(out, name + "_Payload", bytes(payload))


def rec_fields(r: Sprite) -> list[int]:
    return [r.ordinal, r.proj, r.sector, r.subsector, r.patch_wad, r.slot,
            r.flip, r.x1, r.x2, r.gx, r.gy, r.gz, r.gzt, r.scale, r.texturemid,
            r.startfrac, r.xiscale, r.width, r.height, r.left, r.top, r.light,
            r.scaleindex, r.mapindex, r.fullbright, r.shadow, r.frameindex,
            r.rotation, r.flags]


def build_scene1():
    patch = Patch(32, 16, [(0, 4), (8, 4)],
                  [((i * 7) + 41) & 255 for i in range(16)])
    sprites = [
        Sprite(ordinal=1, proj=0, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=100, x2=115, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=32768, texturemid=69 * FRACUNIT, startfrac=0,
               xiscale=fdiv(FRACUNIT, 32768), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=0,
               frameindex=0, rotation=1, flags=0),
        Sprite(ordinal=2, proj=1, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=140, x2=173, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=70000, texturemid=0, startfrac=0,
               xiscale=fdiv(FRACUNIT, 70000), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=0,
               frameindex=0, rotation=1, flags=0),
    ]
    frame = bytearray([BASE]) * (W * H)
    stats = {"writes": 0, "fuzz": 0}
    for rec in sprites:
        st = raster_sprite(frame, rec, patch, [-1] * W, [H] * W, 0)
        stats["writes"] += st["writes"]
    # Pixel sets for counters.
    touched = 0
    for i in range(W * H):
        if frame[i] != BASE:
            touched += 1
    return {
        "sprites": sprites, "patch": patch, "frame": frame,
        "writes": stats["writes"], "unique": touched, "repeated": 0,
        "hash": fnv64(frame),
    }


def build_scene2():
    patch = Patch(32, 16, [(0, 4), (8, 4)],
                  [((i * 11) + 67) & 255 for i in range(16)])
    masked_patch = Patch(8, 32, [(0, 8), (16, 8)],
                         [((i * 13) + 99) & 255 for i in range(32)])
    sprites = [
        Sprite(ordinal=1, proj=0, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=150, x2=165, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=32768, texturemid=69 * FRACUNIT, startfrac=0,
               xiscale=fdiv(FRACUNIT, 32768), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=0,
               frameindex=0, rotation=1, flags=0),
        Sprite(ordinal=2, proj=1, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=140, x2=173, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=70000, texturemid=0, startfrac=0,
               xiscale=fdiv(FRACUNIT, 70000), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=0,
               frameindex=0, rotation=1, flags=0),
    ]
    ds1_top = [65] * W
    ds1_bottom = [68] * W
    ds0 = DrawSeg(x1=100, x2=219, scale1=65536, scale2=65536, silhouette=0,
                  masked=True, bsil=0x7FFFFFFF, tsil=-0x80000000,
                  clip_top=[-1] * W, clip_bottom=[H] * W,
                  pending=[1] * W, texturemid=0, mapindex=0,
                  side_behind=False)
    ds1 = DrawSeg(x1=50, x2=269, scale1=65536, scale2=65536, silhouette=3,
                  masked=False, bsil=0, tsil=0,
                  clip_top=ds1_top, clip_bottom=ds1_bottom,
                  pending=[0] * W, texturemid=0, mapindex=0,
                  side_behind=False)
    frame, stats = draw_masked_rscene(sprites, {0: patch}, [ds0, ds1],
                                      masked_patch, 0, "SPI02")
    return {
        "sprites": sprites, "patch": patch, "masked_patch": masked_patch,
        "frame": frame, "ds": [ds0, ds1], "ds_clip": [(-1, H), (65, 68)],
        "stats": stats, "union": stats["union"],
        "intersection": stats["intersection"], "changed": stats["changed"],
        "sprite_unique": len(stats["sprite_pixels"]),
        "masked_unique": len(stats["masked_pixels"]),
        "hash": fnv64(frame),
    }


def build_scene3():
    patch = Patch(32, 16, [(0, 4), (8, 4)],
                  [((i * 5) + 23) & 255 for i in range(16)])
    sprites = [
        Sprite(ordinal=1, proj=0, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=150, x2=165, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=32768, texturemid=69 * FRACUNIT, startfrac=0,
               xiscale=fdiv(FRACUNIT, 32768), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=0,
               frameindex=0, rotation=1, flags=0),
        Sprite(ordinal=2, proj=1, sector=0, subsector=0, patch_wad=0, slot=0,
               flip=0, x1=150, x2=277, gx=0, gy=0, gz=0, gzt=110 * FRACUNIT,
               scale=262144, texturemid=30 * FRACUNIT, startfrac=0,
               xiscale=fdiv(FRACUNIT, 262144), width=32, height=16, left=0, top=0,
               light=0, scaleindex=0, mapindex=0, fullbright=0, shadow=1,
               frameindex=0, rotation=1, flags=0x40000),
    ]
    frame = bytearray([BASE]) * (W * H)
    stats = {"writes": 0, "fuzz": 0}
    fuzzpos = 0
    for rec in sprites:
        st = raster_sprite(frame, rec, patch, [-1] * W, [H] * W, fuzzpos)
        fuzzpos = st["fuzzpos"]
        stats["writes"] += st["writes"]
        stats["fuzz"] += st["fuzz"]
    unique = sum(1 for i in range(W * H) if frame[i] != BASE)
    return {"sprites": sprites, "patch": patch, "frame": frame,
            "stats": stats, "unique": unique, "hash": fnv64(frame)}


def build_scene4():
    frame = bytearray([BASE]) * (W * H)
    return {"frame": frame, "hash": fnv64(frame)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    s1 = build_scene1()
    s2 = build_scene2()
    s3 = build_scene3()
    s4 = build_scene4()
    out: list[str] = []
    out.append("; -----------------------------------------------------------------------------")
    out.append("; DoomPB - GENERATED independent M4-04 sprite golden fixture")
    out.append("; Copyright (C) 2026 DoomPB contributors")
    out.append("; SPDX-License-Identifier: GPL-2.0-only")
    out.append(";")
    out.append("; Generated by scripts/gen_sprite_golden.py. DO NOT EDIT BY HAND.")
    out.append("; Integer-only oracle, original synthetic data, no owner IWAD.")
    out.append("; -----------------------------------------------------------------------------")
    out.append("")
    out.append("CompilerIf Defined(DOOMPB_SPRITEGOLDEN_PBI, #PB_Constant) = 0")
    out.append("")
    out.append("#DOOMPB_SPRITEGOLDEN_PBI = 1")
    out.append("")
    out.append(f"#SPRGOLD_BasePixel = {BASE}")
    out.append(f"#SPRGOLD_S1_Writes = {s1['writes']}")
    out.append(f"#SPRGOLD_S1_Unique = {s1['unique']}")
    out.append(f"#SPRGOLD_S1_Hash = ${s1['hash']:016X}")
    out.append(f"#SPRGOLD_S2_Hash = ${s2['hash']:016X}")
    out.append(f"#SPRGOLD_S2_PartialCols = {s2['stats']['partial_cols']}")
    out.append(f"#SPRGOLD_S2_FinalCols = {s2['stats']['final_cols']}")
    out.append(f"#SPRGOLD_S2_Skipped = {s2['stats']['skipped']}")
    out.append(f"#SPRGOLD_S2_Union = {s2['union']}")
    out.append(f"#SPRGOLD_S2_Intersection = {s2['intersection']}")
    out.append(f"#SPRGOLD_S2_Changed = {s2['changed']}")
    out.append(f"#SPRGOLD_S2_SpriteWrites = {s2['stats']['sprite_writes']}")
    out.append(f"#SPRGOLD_S2_SpriteUnique = {s2['sprite_unique']}")
    out.append(f"#SPRGOLD_S2_MaskedUnique = {s2['masked_unique']}")
    out.append(f"#SPRGOLD_S2_MaskedCells = {120}")
    out.append(f"#SPRGOLD_S3_Hash = ${s3['hash']:016X}")
    out.append(f"#SPRGOLD_S3_Fuzz = {s3['stats']['fuzz']}")
    out.append(f"#SPRGOLD_S3_Writes = {s3['stats']['writes']}")
    out.append(f"#SPRGOLD_S4_Hash = ${s4['hash']:016X}")
    out.append("")
    out.append("DataSection")
    emit_longs(out, "SPRGOLD_S1_Records",
               [v for r in s1["sprites"] for v in rec_fields(r)])
    emit_patch(out, "SPRGOLD_S1_Patch", s1["patch"], s1["patch"].values)
    emit_bytes(out, "SPRGOLD_S1_Frame", s1["frame"])
    emit_longs(out, "SPRGOLD_S2_Records",
               [v for r in s2["sprites"] for v in rec_fields(r)])
    emit_patch(out, "SPRGOLD_S2_Patch", s2["patch"], s2["patch"].values)
    emit_patch(out, "SPRGOLD_S2_MaskedPatch", s2["masked_patch"],
               s2["masked_patch"].values)
    emit_longs(out, "SPRGOLD_S2_Ds0ClipTop", [-1] * W)
    emit_longs(out, "SPRGOLD_S2_Ds0ClipBottom", [H] * W)
    emit_longs(out, "SPRGOLD_S2_Ds1ClipTop", [65] * W)
    emit_longs(out, "SPRGOLD_S2_Ds1ClipBottom", [68] * W)
    emit_bytes(out, "SPRGOLD_S2_Frame", s2["frame"])
    emit_longs(out, "SPRGOLD_S3_Records",
               [v for r in s3["sprites"] for v in rec_fields(r)])
    emit_patch(out, "SPRGOLD_S3_Patch", s3["patch"], s3["patch"].values)
    emit_bytes(out, "SPRGOLD_S3_Frame", s3["frame"])
    emit_bytes(out, "SPRGOLD_S4_Frame", s4["frame"])
    out.append("EndDataSection")
    out.append("")
    out.append("CompilerEndIf")
    text = "\n".join(out) + "\n"
    p = Path(args.output)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="ascii", newline="\n")
    print(f"sha256={hashlib.sha256(text.encode('ascii')).hexdigest()}")
    print(f"scene1 writes={s1['writes']} unique={s1['unique']} hash={s1['hash']:016X}")
    print(f"scene2 union={s2['union']} inter={s2['intersection']} hash={s2['hash']:016X}")
    print(f"scene3 fuzz={s3['stats']['fuzz']} hash={s3['hash']:016X}")


if __name__ == "__main__":
    raise SystemExit(main())
