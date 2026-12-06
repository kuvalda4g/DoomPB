#!/usr/bin/env python3
"""Independent M4-06 ANI02 sprite/masked/PSprite overlay oracle.

Copyright (C) 2026 DoomPB contributors
SPDX-License-Identifier: GPL-2.0-only

Uses only published independent Python oracles (wall/plane/sky/masked/sprite/
PSprite) plus the independent ANI full-frame base. It never imports or executes
DoomPB production PureBasic code and never reads a saved DUT frame.

Order reproduced:
  1. opaque walls, flats, sky                       (independent ANI base)
  2. partial masked columns behind the world sprite
  3. world sprite with drawseg clipping
  4. remaining masked columns (reverse drawseg order)
  5. pistol PSprite overlay

The scene mirrors animation_support.pbi with a second masked middle on the far
two-sided portal so the world sprite at (200,0) is genuinely in front of a
masked drawseg (partial) and behind the near portal (final). The synthetic
THINGS entry type 3004 resolves to the POSSA0 12x24 PATCH (posts (0,4) and
(8,16), pixel 91, left -6, top -10) in the single synthetic subsector
(sector 0, floor 0, light 160). The -10 top offset places the sprite's lower
post across the near portal's final masked post at t0, producing a real
nonzero sprite/masked opaque-pixel intersection.
"""

import argparse
import hashlib
import os
import sys

FRACUNIT = 65536
VIEWW = 320
VIEWH = 200
CENTER_X = 160 * FRACUNIT
CENTER_Y = 100 * FRACUNIT
MAX_LIGHT_SCALE = 48
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3


def fnv64(frame):
    value = FNV_OFFSET
    for byte in frame:
        value = ((value ^ byte) * FNV_PRIME) & 0xFFFFFFFFFFFFFFFF
    return value


def load_module(filename, module_name):
    import importlib.util
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), filename)
    spec = importlib.util.spec_from_file_location(module_name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[module_name] = module
    spec.loader.exec_module(module)
    return module


def fixed_div(a, b):
    numerator = a << 16
    if numerator >= 0 and b > 0:
        return numerator // b
    return -((-numerator) // b)


def fixed_mul(textured, a, b):
    return textured.fixed_mul(a, b)


def lowadd(textured, a, b):
    return textured.lowadd(a, b)




def sprite_record(textured, phase, sine):
    focal = CENTER_X
    tz = 200 * FRACUNIT
    # Camera heading 0: finesine[FINEANGLES/4] and finesine[0].
    viewcos = sine[2048]
    viewsin = sine[0]
    tz = textured.signed32(fixed_mul(textured, tz, viewcos))
    scale = fixed_div(focal, tz)
    # Thing at (200,0) is in sector 0 (floor 0, light 160).
    left = -6
    top = -10
    width = 12
    tx = 0 - (left << 16)
    x1 = (CENTER_X + fixed_mul(textured, tx, scale)) >> 16
    tx2 = tx + (width << 16)
    x2 = ((CENTER_X + fixed_mul(textured, tx2, scale)) >> 16) - 1
    x1 = max(0, x1)
    x2 = min(VIEWW - 1, x2)
    texturemid = (0 + (top << 16)) - (41 * FRACUNIT)
    texturemid = textured.signed32(texturemid)
    iscale = fixed_div(FRACUNIT, scale)
    scale_index = (scale >> 12) & 0xFFFF
    if scale_index >= MAX_LIGHT_SCALE:
        scale_index = MAX_LIGHT_SCALE - 1
    lightnum = 160 >> 4
    startmap = ((15 - lightnum) * 2) * 32 // 16
    map_index = startmap - scale_index // 2
    map_index = max(0, min(31, map_index))
    return {
        "x1": x1, "x2": x2, "scale": scale, "texturemid": texturemid,
        "startfrac": 0, "xiscale": iscale, "mapindex": map_index,
        "gz": 0, "gzt": textured.signed32(0 + (top << 16)),
        "lightnum": lightnum, "scaleindex": scale_index,
    }


def make_sprite_patch(sprite):
    posts = [(0, 4), (8, 16)]
    values = [91] * 128
    return sprite.Patch(12, 24, posts, values)


def masked_column(textured, frame, ds, x, material, raw, counters):
    scale = textured.signed32(ds["scale1"] + (x - ds["x1"]) * ds["scalestep"])
    iscale = 0xFFFFFFFF // (scale & 0xFFFFFFFF)
    spr_top = textured.signed32(CENTER_Y - fixed_mul(textured, ds["texturemid"], scale))
    top_clip = ds["top"][x - ds["x1"]]
    bottom_clip = ds["bottom"][x - ds["x1"]]
    wrapped = raw & material["mask"]
    posts = material["posts"](wrapped)
    changed = set()
    scale_index = scale >> 12
    if scale_index >= MAX_LIGHT_SCALE:
        scale_index = MAX_LIGHT_SCALE - 1
    map_index = textured.SCALELIGHT[ds["lightnum"]][scale_index]
    for topdelta, length, payload in posts:
        counters["posts"] += 1
        if length <= 0:
            continue
        post_top = textured.signed32(spr_top + textured.signed32(scale * topdelta))
        post_bottom = textured.signed32(post_top + textured.signed32(scale * length))
        yl = textured.signed32(post_top + FRACUNIT - 1) >> 16
        yh = textured.signed32(post_bottom - 1) >> 16
        if yh >= bottom_clip:
            yh = bottom_clip - 1
        if yl <= top_clip:
            yl = top_clip + 1
        if yl < 0:
            yl = 0
        if yh > VIEWH - 1:
            yh = VIEWH - 1
        if yh < 0 or yl > VIEWH - 1 or yl > yh:
            continue
        dctexmid = textured.signed32(ds["texturemid"] - (topdelta << 16))
        frac = textured.signed32(dctexmid + textured.signed32((yl - 100) * iscale))
        for row in range(yl, yh + 1):
            sample = (frac >> 16) & 127
            if sample >= length:
                sample = length - 1
            value = textured.COLORMAP_TABLES[map_index][payload[sample]]
            offset = row * VIEWW + x
            frame[offset] = value
            changed.add(offset)
            counters["writes"] += 1
            frac = textured.signed32(frac + iscale)
    counters["columns"] += 1
    return changed


def draw_masked_full(textured, frame, ds, x, counters):
    raw = ds["raw"][x - ds["x1"]]
    return masked_column(textured, frame, ds, x, ds["material"], raw, counters)


def sprite_clips(drawsegs, rec):
    top = [-1] * VIEWW
    bottom = [VIEWH] * VIEWW
    top_set = [False] * VIEWW
    bottom_set = [False] * VIEWW
    for ds in reversed(drawsegs):
        if ds["x1"] > rec["x2"] or ds["x2"] < rec["x1"]:
            continue
        if ds["silhouette"] == 0 and not ds["masked"]:
            continue
        r1 = max(ds["x1"], rec["x1"])
        r2 = min(ds["x2"], rec["x2"])
        high = max(ds["scale1"], ds["scale2"])
        low = min(ds["scale1"], ds["scale2"])
        behind = high < rec["scale"] or (low < rec["scale"] and False)
        if behind:
            continue
        sil = ds["silhouette"]
        if rec["gz"] >= ds["bsil"]:
            sil &= ~1
        if rec["gzt"] <= ds["tsil"]:
            sil &= ~2
        if sil & 1:
            for x in range(r1, r2 + 1):
                if not bottom_set[x]:
                    bottom[x] = ds["bottom"][x - ds["x1"]]
                    bottom_set[x] = True
        if sil & 2:
            for x in range(r1, r2 + 1):
                if not top_set[x]:
                    top[x] = ds["top"][x - ds["x1"]]
                    top_set[x] = True
    return top, bottom


def draw_world_sprite(frame, drawsegs, rec, patch):
    top, bottom = sprite_clips(drawsegs, rec)
    sprite = load_module("gen_sprite_golden.py", "ani_overlay_sprite")
    # Use the synthetic WAD COLORMAP tables (the published sprite oracle carries
    # its own identity-like synthetic map for its standalone fixture).
    textured_module = load_module("gen_wall_texture_golden.py", "ani_overlay_textured_colors")
    sprite.colormap_lookup = lambda m, p: textured_module.COLORMAP_TABLES[m][p]
    class Rec:
        pass
    r = Rec()
    for key in ("x1", "x2", "scale", "texturemid", "startfrac", "xiscale",
                "mapindex", "gz", "gzt"):
        setattr(r, key, rec[key])
    r.flip = 0
    r.shadow = 0
    before = bytearray(frame)
    stats = sprite.raster_sprite(frame, r, patch, top, bottom, 0)
    changed = {i for i in range(VIEWW * VIEWH) if frame[i] != before[i]}
    return changed, stats["writes"]


def draw_psprite(frame, textured, psprite):
    spec = psprite.PatchSpec("PISG", 50, 60, 123, 0, 0, 0, 0)
    geom = psprite.project(spec)
    if not geom["visible"]:
        return set(), 0
    map_index = textured.SCALELIGHT[160 >> 4][MAX_LIGHT_SCALE - 1]
    changed = set()
    sprtop = psprite.wrap_sub(psprite.CENTER_Y_FIXED,
                              psprite.fixed_mul(geom["texturemid"], geom["scale"]))
    frac = geom["startfrac"]
    dc_iscale = abs(geom["xiscale"])
    for x in range(geom["x1"], geom["x2"] + 1):
        column = psprite.floor_div_shift(frac)
        if column < 0 or column >= spec.width:
            raise ValueError("PSprite column escaped width")
        top = 0
        length = spec.height
        post_top = psprite.wrap_add(sprtop, psprite.low32(geom["scale"] * top))
        post_bottom = psprite.wrap_add(post_top, psprite.low32(geom["scale"] * length))
        yl = psprite.floor_div_shift(psprite.wrap_add(post_top, FRACUNIT - 1))
        yh = psprite.floor_div_shift(psprite.wrap_sub(post_bottom, 1))
        if yh >= VIEWH:
            yh = VIEWH - 1
        if yl <= -1:
            yl = 0
        if yl > yh:
            continue
        dctexmid = psprite.wrap_sub(geom["texturemid"], psprite.low32(top << 16))
        row_frac = psprite.wrap_add(dctexmid, psprite.low32((yl - 100) * dc_iscale))
        for row in range(yl, yh + 1):
            sample = psprite.floor_div_shift(row_frac) & 127
            if sample >= length:
                sample = length - 1
            value = textured.COLORMAP_TABLES[map_index][123]
            frame[row * VIEWW + x] = value
            changed.add(row * VIEWW + x)
            row_frac = psprite.wrap_add(row_frac, dc_iscale)
        frac = psprite.wrap_add(frac, geom["xiscale"])
    return changed, len(changed)


def build_overlay(ticks, source):
    full = load_module("gen_pic_animation_full_golden.py", "ani_full")
    phase = full.render_phase(source, ticks, with_masked=False)
    textured = load_module("gen_wall_texture_golden.py", "ani_overlay_textured")
    sprite = load_module("gen_sprite_golden.py", "ani_overlay_sprite")
    psprite = load_module("gen_psprite_golden.py", "ani_overlay_psprite")
    base = load_module("gen_wall_projection_golden.py", "ani_overlay_base")
    tangent, sine, tant = base.load_tables(source)
    frame = bytearray(phase["frame"])
    rec = sprite_record(textured, phase, sine)
    patch = make_sprite_patch(sprite)
    drawsegs = phase["drawsegs"]
    pending = {}
    for ds in drawsegs:
        if ds["masked"]:
            pending[id(ds)] = {x: 1 for x in range(ds["x1"], ds["x2"] + 1)}

    counters = {"records": 0, "columns": 0, "posts": 0, "writes": 0}
    partial_pixels = set()
    partial_columns = 0
    # 2. Masked columns on drawsegs behind the sprite, before the sprite.
    for ds in reversed(drawsegs):
        if not ds["masked"]:
            continue
        high = max(ds["scale1"], ds["scale2"])
        low = min(ds["scale1"], ds["scale2"])
        if not (high < rec["scale"]):
            continue
        r1 = max(ds["x1"], rec["x1"])
        r2 = min(ds["x2"], rec["x2"])
        for x in range(r1, r2 + 1):
            if not pending[id(ds)].get(x, 0):
                continue
            partial_pixels |= draw_masked_full(textured, frame, ds, x, counters)
            pending[id(ds)][x] = 0
            partial_columns += 1

    # 3. World sprite with drawseg clipping.
    sprite_pixels, sprite_writes = draw_world_sprite(frame, drawsegs, rec, patch)

    # 4. Remaining masked columns in reverse drawseg order.
    final_pixels = set()
    final_columns = 0
    for ds in reversed(drawsegs):
        if not ds["masked"]:
            continue
        for x in range(ds["x1"], ds["x2"] + 1):
            if not pending[id(ds)].get(x, 0):
                continue
            final_pixels |= draw_masked_full(textured, frame, ds, x, counters)
            pending[id(ds)][x] = 0
            final_columns += 1

    # 5. PSprite weapon overlay after the complete world scene.
    psprite_pixels, psprite_writes = draw_psprite(frame, textured, psprite)

    intersection = len((partial_pixels | final_pixels) & sprite_pixels)
    holes_preserved = len((partial_pixels | final_pixels) - sprite_pixels)
    return {
        "ticks": ticks,
        "frame": frame,
        "hash": fnv64(frame),
        "sprite": rec,
        "sprite_x1": rec["x1"], "sprite_x2": rec["x2"],
        "sprite_writes": sprite_writes,
        "psprite_writes": psprite_writes,
        "partial_columns": partial_columns,
        "final_columns": final_columns,
        "partial_pixels": len(partial_pixels),
        "final_pixels": len(final_pixels),
        "sprite_pixels": len(sprite_pixels),
        "intersection": intersection,
        "holes_preserved": holes_preserved,
        "masked_writes": counters["writes"],
    }


def emit_bytes(lines, label, values, stride=32):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.a " + ", ".join(str(v) for v in values[start:start + stride]))


def main():
    parser = argparse.ArgumentParser(description="Generate M4-06 ANI02 overlay fixture")
    parser.add_argument("--source", default="", help="pinned tables.c")
    parser.add_argument("--output", default="", help="output .pbi")
    args = parser.parse_args()
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    source = args.source or os.path.join(repo, "..", "doom-original",
                                          "linuxdoom-1.10", "tables.c")
    phases = [build_overlay(0, source), build_overlay(8, source)]
    lines = [
        "; -----------------------------------------------------------------------------",
        "; DoomPB - generated M4-06 independent ANI02 overlay fixture",
        "; Copyright (C) 2026 DoomPB contributors",
        "; SPDX-License-Identifier: GPL-2.0-only",
        ";",
        "; GENERATED FILE - do not edit by hand.",
        "; Generator: scripts/gen_pic_animation_overlay_golden.py",
        "; Independent overlay: published wall/plane/sky/masked/sprite/PSprite",
        "; formulas + literal animation table. No DoomPB production output.",
        "; Two phases (t=0, t=8) with partial masked -> sprite -> final masked ->",
        "; pistol PSprite order. Synthetic data only.",
        "; -----------------------------------------------------------------------------",
        "",
        "CompilerIf Defined(DOOMPB_M4ANIMATIONOVERLAYGOLDEN_PBI, #PB_Constant) = 0",
        "",
        "#DOOMPB_M4ANIMATIONOVERLAYGOLDEN_PBI = 1",
        "#ANIMOGOLD_Width = 320",
        "#ANIMOGOLD_Height = 200",
        "#ANIMOGOLD_PhaseCount = 2",
        "DataSection",
    ]
    lines.append("  ANIMOGOLD_Ticks:")
    lines.append("  Data.l 0, 8")
    lines.append("  ANIMOGOLD_Hashes:")
    lines.append("  Data.q " + ", ".join("$%016X" % p["hash"] for p in phases))
    for index, phase in enumerate(phases):
        emit_bytes(lines, "ANIMOGOLD_Frame%d" % index, list(phase["frame"]))
        lines.append("  ANIMOGOLD_Meta%d:" % index)
        lines.append("  Data.l " + ", ".join(str(phase[key]) for key in (
            "sprite_x1", "sprite_x2", "sprite_writes", "psprite_writes",
            "partial_columns", "final_columns", "partial_pixels",
            "final_pixels", "sprite_pixels", "intersection",
            "holes_preserved", "masked_writes")))
    lines.extend(["EndDataSection", "", "CompilerEndIf", ""])
    payload = ("\n".join(lines)).encode("ascii")
    output = args.output or os.path.join(repo, "tests", "fixtures",
                                          "m4_animation_overlay_golden.pbi")
    open(output, "wb").write(payload)
    print("fixture:", output)
    for phase in phases:
        print("t=%d hash=0x%016X sprite=%d..%d sprite_writes=%d psprite=%d "
              "partial_cols=%d final_cols=%d partial_px=%d final_px=%d "
              "sprite_px=%d intersection=%d holes=%d masked_writes=%d" % (
                  phase["ticks"], phase["hash"], phase["sprite_x1"],
                  phase["sprite_x2"], phase["sprite_writes"],
                  phase["psprite_writes"], phase["partial_columns"],
                  phase["final_columns"], phase["partial_pixels"],
                  phase["final_pixels"], phase["sprite_pixels"],
                  phase["intersection"], phase["holes_preserved"],
                  phase["masked_writes"]))
    print("fixture_sha256=%s" % hashlib.sha256(payload).hexdigest())
    print("generator_sha256=%s" % hashlib.sha256(
        open(os.path.abspath(__file__), "rb").read()).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main())
