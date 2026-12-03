#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - independent M4-03 masked midtexture fixture generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Developer-only integer oracle. Reuses the already published independent
# gen_wall_texture_golden.py wall/plan oracle, gen_plane_golden.py plane oracle
# and gen_sky_golden.py sky oracle, then applies its own r_segs.c
# R_RenderMaskedSegRange + r_things.c R_DrawMaskedColumn formulas and an own
# synthetic PATCH post model for one wholly original scene:
#
#   M01: two sectors and GRATEX/COMPMASK/TEXUP/TEXLO walls; front floor
#        FLOOR1/h0/l160, sky ceiling F_SKY1/h128/l160; back floor FLOOR2/h32/l96,
#        CEIL2/h96/l96; a near masked portal, a far masked portal with upper/lower
#        tiers, and one one-sided TEXLO wall. View (0,0,angle0,viewz=41 units).
#
# GRATEX is a direct single-patch sparse PATCH with separated and adjacent posts,
# palette values 0 and 255, holes. COMPMASK is a 64x128 texture with patch A at
# origin 0 and patch B at origin 16; columns 16..31 are multi-cover and columns
# 48..63 zero-cover, so the production safe composed fallback is exercised.
#
# No production PureBasic output, commercial WAD bytes or extracted graphics feed
# this script. Generated output is synthetic numeric data only. Regeneration twice
# is byte-identical.
# -----------------------------------------------------------------------------

import argparse
import importlib.util
import os
import sys

FRACUNIT = 65536
VIEWWIDTH = 320
VIEWHEIGHT = 200
CENTERY = 100
CENTERYFIXED = CENTERY * FRACUNIT
FRACBITS = 16
HEIGHTBITS = 12
HEIGHTUNIT = 1 << HEIGHTBITS
LIGHTSCALESHIFT = 12
MAXLIGHTSCALE = 48
LIGHTLEVELS = 16
ML_DONTPEGBOTTOM = 16
SIL_TOP = 2
SIL_BOTTOM = 1
MAXINT = 2147483647
MININT = -2147483648
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3
MASK32 = 0xFFFFFFFF
SIGN32 = 0x80000000


def unsigned32(value):
    return value & MASK32


def signed32(value):
    low = value & MASK32
    if low >= SIGN32:
        return low - (1 << 32)
    return low


def lowadd(a, b):
    return signed32(unsigned32(a) + unsigned32(b))


def lowsub(a, b):
    return signed32(unsigned32(a) - unsigned32(b))


def fixed_mul(a, b):
    return signed32(signed32(a) * signed32(b) >> FRACBITS)


def fnv64(frame):
    value = FNV_OFFSET
    for byte in frame:
        value = ((value ^ (byte & 255)) * FNV_PRIME) & 0xFFFFFFFFFFFFFFFF
    return value


def load_module(filename, module_name):
    script_dir = os.path.dirname(os.path.abspath(__file__))
    module_path = os.path.join(script_dir, filename)
    spec = importlib.util.spec_from_file_location(module_name, module_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# -----------------------------------------------------------------------------
# Synthetic PATCH posts / composite model
# -----------------------------------------------------------------------------

def patch_a_posts(x):
    return [
        (0, 16, [((x * 7 + y * 3 + 11) & 255) for y in range(16)]),
        (32, 16, [((x * 5 + y * 11 + 101) & 255) for y in range(16)]),
        (48, 8, [((x * 3 + y * 13 + 47) & 255) for y in range(8)]),
    ]


def patch_b_posts(x):
    return [
        (8, 24, [((x * 9 + y * 5 + 77) & 255) for y in range(24)]),
        (64, 16, [((x * 2 + y * 7 + 23) & 255) for y in range(16)]),
    ]


def composite_mask_column(x):
    """Independent column model of COMPMASK = A@0 then B@16 over 64 columns."""
    pixels = [0] * 128
    mask = [0] * 128
    if 0 <= x < 32:
        for top, length, payload in patch_a_posts(x):
            for row in range(length):
                pixels[top + row] = payload[row]
                mask[top + row] = 1
    if 16 <= x < 48:
        source_x = x - 16
        for top, length, payload in patch_b_posts(source_x):
            for row in range(length):
                pixels[top + row] = payload[row]
                mask[top + row] = 1
    runs = []
    row = 0
    while row < 128:
        if mask[row] == 0:
            row += 1
            continue
        start = row
        while row < 128 and mask[row] == 1:
            row += 1
        runs.append((start, row - start, pixels[start:row]))
    return runs


def compmask_column_source(x):
    """Production policy: single cover direct, multi/zero cover composed runs."""
    if x < 16:
        return "direct", patch_a_posts(x)
    if x < 32:
        return "fallback", composite_mask_column(x)
    if x < 48:
        return "direct", patch_b_posts(x - 16)
    return "fallback", []


M01_SCENE = {
    "sectors": [
        {"floor": 0, "ceiling": 128, "light": 160,
         "floorpic": "FLOOR1", "ceilingpic": "F_SKY1"},
        {"floor": 32, "ceiling": 96, "light": 96,
         "floorpic": "FLOOR2", "ceilingpic": "CEIL2"},
    ],
    "lines": [
        {"v1": 0, "v2": 1, "flags": 4, "side0": 0, "side1": 1},
        {"v1": 2, "v2": 3, "flags": 4, "side0": 2, "side1": 3},
        {"v1": 4, "v2": 5, "flags": 0, "side0": 4, "side1": -1},
    ],
    "sides": [
        {"sector": 0, "top": "-", "bottom": "-", "mid": "GRATEX",
         "textureoffset": 11, "rowoffset": -8},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 0, "top": "TEXUP", "bottom": "TEXLO", "mid": "COMPMASK",
         "textureoffset": 3, "rowoffset": 5},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 0, "top": "-", "bottom": "-", "mid": "TEXLO",
         "textureoffset": 2, "rowoffset": -3},
    ],
    "verts": [(100, 64), (100, -64), (300, 32767), (300, -32767),
              (200, 240), (300, 240)],
    "segs": [
        {"v1": 0, "v2": 1, "raw16": 49152, "line": 0, "side": 0, "offset": 0},
        {"v1": 2, "v2": 3, "raw16": 49152, "line": 1, "side": 0, "offset": 4},
        {"v1": 4, "v2": 5, "raw16": 0, "line": 2, "side": 0, "offset": 2},
    ],
    "subs": [{"first": 0, "num": 3}],
    "nodes": [],
    "view": (0, 0, 0, 41 << FRACBITS),
    "samples": [0, 58, 120, 160, 200, 240, 300, 319],
}


# -----------------------------------------------------------------------------
# Drawseg capture
# -----------------------------------------------------------------------------

def sector_height_fixed(sector, field):
    return signed32(sector[field] << FRACBITS)


def drawseg_silhouette(scene, plan, viewz, masked):
    front = scene["sectors"][plan["FrontSector"]]
    back_index = plan["BackSector"]
    if back_index < 0:
        return SIL_TOP | SIL_BOTTOM, MAXINT, MININT, "constant", "constant"
    back = scene["sectors"][back_index]
    front_floor = sector_height_fixed(front, "floor")
    front_ceil = sector_height_fixed(front, "ceiling")
    back_floor = sector_height_fixed(back, "floor")
    back_ceil = sector_height_fixed(back, "ceiling")
    silhouette = 0
    bsil = 0
    tsil = 0
    if front_floor > back_floor:
        silhouette |= SIL_BOTTOM
        bsil = front_floor
    elif back_floor > viewz:
        silhouette |= SIL_BOTTOM
        bsil = MAXINT
    if front_ceil < back_ceil:
        silhouette |= SIL_TOP
        tsil = front_ceil
    elif back_ceil < viewz:
        silhouette |= SIL_TOP
        tsil = MININT
    top_kind = "none"
    bottom_kind = "none"
    if back_ceil <= front_floor:
        bottom_kind = "constant"
        bsil = MAXINT
        silhouette |= SIL_BOTTOM
    if back_floor >= front_ceil:
        top_kind = "constant"
        tsil = MININT
        silhouette |= SIL_TOP
    if masked:
        if not (silhouette & SIL_TOP):
            silhouette |= SIL_TOP
            tsil = MININT
        if not (silhouette & SIL_BOTTOM):
            silhouette |= SIL_BOTTOM
            bsil = MAXINT
    if top_kind != "constant" and ((silhouette & SIL_TOP) or masked):
        top_kind = "snapshot"
    if bottom_kind != "constant" and ((silhouette & SIL_BOTTOM) or masked):
        bottom_kind = "snapshot"
    return silhouette, bsil, tsil, top_kind, bottom_kind


def masked_material(scene, plan):
    line = scene["lines"][plan["Linedef"]]
    if plan["BackSector"] < 0:
        return None
    side_index = line["side0"] if plan["Side"] == 0 else line["side1"]
    side = scene["sides"][side_index]
    if side["mid"] in ("", "-"):
        return None
    if side["mid"] == "GRATEX":
        return {"name": "GRATEX", "width": 32, "height": 128, "mask": 31,
                "mode": "direct", "posts": patch_a_posts}
    if side["mid"] == "COMPMASK":
        return {"name": "COMPMASK", "width": 64, "height": 128, "mask": 63,
                "mode": "per-column", "posts": compmask_column_source}
    raise ValueError("unknown masked texture %s" % side["mid"])


def masked_texturemid(scene, plan, material):
    front = scene["sectors"][plan["FrontSector"]]
    back = scene["sectors"][plan["BackSector"]]
    line = scene["lines"][plan["Linedef"]]
    side_index = line["side0"] if plan["Side"] == 0 else line["side1"]
    side = scene["sides"][side_index]
    viewz = signed32(scene["view"][3])
    height_fixed = material["height"] << FRACBITS
    if line["flags"] & ML_DONTPEGBOTTOM:
        mid = max(front["floor"], back["floor"]) << FRACBITS
        mid = signed32(mid + height_fixed)
        mid = lowsub(mid, viewz)
    else:
        mid = min(front["ceiling"], back["ceiling"]) << FRACBITS
        mid = lowsub(signed32(mid), viewz)
    return lowadd(mid, side["rowoffset"] << FRACBITS)


def capture_drawsegs(data, masked_oracle):
    scene = data["scene"]
    plans = data["plans"]
    inverse = data["projection"]["inverse"]
    viewangle = unsigned32(scene["view"][2])
    viewz = signed32(scene["view"][3])
    ceilingclip = [-1] * VIEWWIDTH
    floorclip = [VIEWHEIGHT] * VIEWWIDTH
    drawsegs = []
    for plan in plans:
        material = masked_material(scene, plan)
        masked = material is not None
        silhouette, bsil, tsil, top_kind, bottom_kind = drawseg_silhouette(
            scene, plan, viewz, masked)
        first = plan["FirstX"]
        last = plan["LastX"]
        raw_columns = []
        pixhigh = plan["PixHigh"]
        pixlow = plan["PixLow"]
        for column in range(first, last + 1):
            raw = masked_oracle["textured"].texture_column(plan, column, data["projection"], scene)
            raw_columns.append(raw)
            ceilclip = ceilingclip[column]
            floorclip_current = floorclip[column]
            yl = lowadd(plan["TopFrac"], HEIGHTUNIT - 1) >> HEIGHTBITS
            if yl < ceilclip + 1:
                yl = ceilclip + 1
            yh = plan["BottomFrac"] >> HEIGHTBITS
            if yh >= floorclip_current:
                yh = floorclip_current - 1
            if plan["MiddleTier"]:
                ceilingclip[column] = VIEWHEIGHT
                floorclip[column] = -1
            else:
                if plan["TopTier"]:
                    mid = pixhigh >> HEIGHTBITS
                    pixhigh = lowadd(pixhigh, plan["PixHighStep"])
                    if mid >= floorclip_current:
                        mid = floorclip_current - 1
                    if mid >= yl:
                        ceilingclip[column] = mid
                    else:
                        ceilingclip[column] = yl - 1
                elif plan["MarkCeiling"]:
                    ceilingclip[column] = yl - 1
                if plan["BottomTier"]:
                    mid = lowadd(pixlow, HEIGHTUNIT - 1) >> HEIGHTBITS
                    pixlow = lowadd(pixlow, plan["PixLowStep"])
                    if mid <= ceilclip:
                        mid = ceilclip + 1
                    if mid <= yh:
                        floorclip[column] = mid
                    else:
                        floorclip[column] = yh + 1
                elif plan["MarkFloor"]:
                    floorclip[column] = yh + 1
        top_values = []
        bottom_values = []
        if top_kind == "snapshot":
            top_values = [ceilingclip[x] for x in range(first, last + 1)]
        else:
            top_values = [VIEWHEIGHT if top_kind == "constant" else -999 for _ in range(last - first + 1)]
        if bottom_kind == "snapshot":
            bottom_values = [floorclip[x] for x in range(first, last + 1)]
        else:
            bottom_values = [-1 if bottom_kind == "constant" else -999 for _ in range(last - first + 1)]
        record = {
            "x1": first, "x2": last,
            "scale1": plan["Scale1"], "scale2": plan["Scale2"],
            "scalestep": plan["ScaleStep"],
            "silhouette": silhouette, "bsil": bsil, "tsil": tsil,
            "top_kind": top_kind, "bottom_kind": bottom_kind,
            "masked": masked, "material": material,
            "raw": raw_columns, "top": top_values, "bottom": bottom_values,
        }
        if masked:
            record["texturemid"] = masked_texturemid(scene, plan, material)
            side_index = scene["lines"][plan["Linedef"]]["side0"] if plan["Side"] == 0 else \
                scene["lines"][plan["Linedef"]]["side1"]
            side = scene["sides"][side_index]
            seg = scene["segs"][plan["Seg"]]
            v1 = scene["verts"][seg["v1"]]
            v2 = scene["verts"][seg["v2"]]
            record["lightnum"] = masked_oracle["textured"].light_row(
                scene["sectors"][plan["FrontSector"]]["light"], v1[0], v1[1], v2[0], v2[1])
        drawsegs.append(record)
    return drawsegs


# -----------------------------------------------------------------------------
# Masked overlay
# -----------------------------------------------------------------------------

def draw_masked_overlay(data, sky, drawsegs, masked_oracle):
    scene = data["scene"]
    inverse = data["projection"]["inverse"]
    frame = list(sky["frame"])
    overlay = [0] * (VIEWWIDTH * VIEWHEIGHT)
    counters = {
        "records": 0, "columns": 0, "skipped": 0, "empty": 0,
        "posts": 0, "post_rows": 0, "writes": 0, "unique": 0,
        "repeated": 0, "out_of_post": 0, "clipped_posts": 0,
        "clamped_rows": 0, "offscreen_rows": 0,
        "base_wall": 0, "base_regular": 0, "base_sky": 0,
        "base_uncovered": 0, "changed": 0,
    }
    colormap = masked_oracle["textured"].COLORMAP_TABLES
    scalelight = masked_oracle["textured"].SCALELIGHT
    rows_per_column = {}
    for record in reversed(drawsegs):
        if not record["masked"]:
            continue
        records = record["material"]
        if records["mode"] == "per-column":
            column_source = lambda wrapped: records["posts"](wrapped)
        else:
            column_source = lambda wrapped: ("direct", records["posts"](wrapped))
        scale = record["scale1"]
        counters["records"] += 1
        for x in range(record["x1"], record["x2"] + 1):
            cell = x - record["x1"]
            raw = record["raw"][cell]
            wrapped = raw & records["mask"]
            if wrapped < 0 or wrapped >= records["width"]:
                raise ValueError("wrapped masked column outside texture")
            top_clip = record["top"][cell]
            bottom_clip = record["bottom"][cell]
            scale_index = scale >> LIGHTSCALESHIFT
            if scale_index >= MAXLIGHTSCALE:
                scale_index = MAXLIGHTSCALE - 1
            iscale = 0xFFFFFFFF // unsigned32(scale)
            sprtopscreen = lowsub(CENTERYFIXED, fixed_mul(record["texturemid"], scale))
            column_mode, posts = column_source(wrapped)
            if not posts:
                counters["empty"] += 1
            for topdelta, length, payload in posts:
                counters["posts"] += 1
                if length <= 0:
                    continue
                post_top = lowadd(sprtopscreen, signed32(scale * topdelta))
                post_bottom = lowadd(post_top, signed32(scale * length))
                yl = lowadd(post_top, FRACUNIT - 1) >> FRACBITS
                yh = lowsub(post_bottom, 1) >> FRACBITS
                clipped = False
                if yh >= bottom_clip:
                    yh = bottom_clip - 1
                    clipped = True
                if yl <= top_clip:
                    yl = top_clip + 1
                    clipped = True
                if clipped:
                    counters["clipped_posts"] += 1
                clamped = False
                if yl < 0:
                    yl = 0
                    clamped = True
                if yh > VIEWHEIGHT - 1:
                    yh = VIEWHEIGHT - 1
                    clamped = True
                if clamped:
                    counters["clamped_rows"] += 1
                if yh < 0 or yl > VIEWHEIGHT - 1 or yl > yh:
                    counters["offscreen_rows"] += 1
                    continue
                texture_mid = lowsub(record["texturemid"], signed32(topdelta << FRACBITS))
                frac = lowadd(texture_mid, signed32((yl - CENTERY) * iscale))
                for row in range(yl, yh + 1):
                    if column_mode == "direct":
                        sample = (frac >> FRACBITS) & 127
                        if sample >= length:
                            sample = length - 1
                            counters["out_of_post"] += 1
                    else:
                        sample = frac >> FRACBITS
                        if sample < 0:
                            sample = 0
                            counters["out_of_post"] += 1
                        elif sample >= length:
                            sample = length - 1
                            counters["out_of_post"] += 1
                    texel = payload[sample]
                    map_index = scalelight[record["lightnum"]][scale_index]
                    value = colormap[map_index][texel]
                    offset = row * VIEWWIDTH + x
                    if overlay[offset]:
                        counters["repeated"] += 1
                    else:
                        if sky["wall_mask"][offset]:
                            counters["base_wall"] += 1
                        elif sky["regular_mask"][offset]:
                            counters["base_regular"] += 1
                        elif sky["sky_mask"][offset]:
                            counters["base_sky"] += 1
                        else:
                            counters["base_uncovered"] += 1
                        overlay[offset] = 1
                        counters["unique"] += 1
                    if frame[offset] != value:
                        counters["changed"] += 1
                    frame[offset] = value
                    counters["writes"] += 1
                    counters["post_rows"] += 1
                    frac = lowadd(frac, iscale)
            counters["columns"] += 1
            scale = lowadd(scale, record["scalestep"])
    if counters["base_wall"] + counters["base_regular"] + counters["base_sky"] + \
            counters["base_uncovered"] != counters["unique"]:
        raise ValueError("base intersections do not sum to unique overlay pixels")
    return frame, overlay, counters


def emit_ints(lines, label, values, stride=16):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.l " + ",".join(str(value) for value in values[start:start + stride]))


def emit_quads(lines, label, values, stride=8):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.q " + ",".join(str(value) for value in values[start:start + stride]))


def emit_bytes(lines, label, values, stride=32):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.a " + ",".join(str(value) for value in values[start:start + stride]))


def write_fixture(output_path, result):
    lines = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - generated independent M4-03 masked midtexture fixture")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append(";")
    lines.append("; Generated by scripts/gen_masked_golden.py from pinned numeric trig data,")
    lines.append("; the published independent M3/M4 wall/plane/sky oracles and this script's")
    lines.append("; own synthetic PATCH/composite post model. Wholly original synthetic")
    lines.append("; resources/frames only. Do not hand-edit. No commercial payload.")
    lines.append("; Regeneration twice is byte-identical.")
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_MASKEDGOLD_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_MASKEDGOLD_PBI = 1")
    lines.append("")
    for name, value in result["constants"].items():
        lines.append("#MASKGOLD_%s = %s" % (name, value))
    lines.append("")
    lines.append("DataSection")
    emit_bytes(lines, "MASKGOLD_BaseFrame", result["base_frame"])
    emit_bytes(lines, "MASKGOLD_Frame", result["frame"])
    emit_bytes(lines, "MASKGOLD_Overlay", result["overlay"])
    emit_ints(lines, "MASKGOLD_DrawsegSummary", result["drawseg_summary"])
    emit_ints(lines, "MASKGOLD_DrawsegRaw", result["drawseg_raw"])
    emit_ints(lines, "MASKGOLD_DrawsegTop", result["drawseg_top"])
    emit_ints(lines, "MASKGOLD_DrawsegBottom", result["drawseg_bottom"])
    emit_ints(lines, "MASKGOLD_Samples", result["samples"])
    lines.append("")
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    with open(output_path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(description="Generate DoomPB M4-03 masked fixture")
    parser.add_argument("--source", default="", help="path to pinned tables.c")
    parser.add_argument("--output", default="", help="output .pbi path")
    args = parser.parse_args()

    base = load_module("gen_wall_projection_golden.py", "wall_projection_oracle")
    textured = load_module("gen_wall_texture_golden.py", "wall_texture_oracle")
    plane = load_module("gen_plane_golden.py", "plane_oracle")
    sky = load_module("gen_sky_golden.py", "sky_oracle")

    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(script_dir)
    source = args.source or os.path.join(repo_root, "..", "doom-original",
                                          "linuxdoom-1.10", "tables.c")
    tangent, sine, tant = base.load_tables(source)
    plane.tables_global = {"sine": sine}
    sky.tables_global = {"sine": sine}

    textured.TEXTURE_DEFS = [
        {"name": "NODEF", "width": 8, "height": 128, "kind": "A"},
        {"name": "GRATEX", "width": 32, "height": 128, "kind": "A"},
        {"name": "COMPMASK", "width": 64, "height": 128, "kind": "A"},
        {"name": "TEXUP", "width": 96, "height": 72, "kind": "UP"},
        {"name": "TEXLO", "width": 64, "height": 64, "kind": "LO"},
    ]

    data = plane.build_scene_data("M01", M01_SCENE, (tangent, sine, tant), base, textured)
    data["scene"]["tangent"] = tangent
    data["scene"]["sine"] = sine
    data["scene"]["tant"] = tant
    sky_data = sky.build_sky_scene({"PI02": data})
    drawsegs = capture_drawsegs(data, {"textured": textured})
    frame, overlay, counters = draw_masked_overlay(data, sky_data, drawsegs,
                                                   {"textured": textured})
    base_hash = sky_data["hash"]
    final_hash = fnv64(frame)

    summary = []
    raw_values = []
    top_values = []
    bottom_values = []
    for record in drawsegs:
        summary.extend([
            record["x1"], record["x2"], record["scale1"], record["scale2"],
            record["scalestep"], record["silhouette"], record["bsil"], record["tsil"],
            1 if record["top_kind"] == "constant" else (3 if record["top_kind"] == "snapshot" else 0),
            1 if record["bottom_kind"] == "constant" else (3 if record["bottom_kind"] == "snapshot" else 0),
            1 if record["masked"] else 0,
            record.get("texturemid", 0), record.get("lightnum", 0),
            record["material"]["width"] if record["masked"] else 0,
            record["material"]["mask"] if record["masked"] else 0,
            record["x2"] - record["x1"] + 1,
        ])
        raw_values.extend(record["raw"])
        top_values.extend(record["top"])
        bottom_values.extend(record["bottom"])
    samples = []
    for x, y in ((0, 100), (58, 100), (120, 60), (160, 100), (200, 120),
                 (240, 80), (300, 100), (319, 100)):
        samples.extend([x, y, frame[y * VIEWWIDTH + x], overlay[y * VIEWWIDTH + x]])

    constants = {
        "ViewWidth": VIEWWIDTH,
        "ViewHeight": VIEWHEIGHT,
        "DrawsegCount": len(drawsegs),
        "MaskedRecords": sum(1 for record in drawsegs if record["masked"]),
        "BaseHash": "$%016X" % (base_hash & 0xFFFFFFFFFFFFFFFF),
        "FinalHash": "$%016X" % final_hash,
        "OverlayWrites": counters["writes"],
        "OverlayUnique": counters["unique"],
        "OverlayRepeated": counters["repeated"],
        "BaseWall": counters["base_wall"],
        "BaseRegular": counters["base_regular"],
        "BaseSky": counters["base_sky"],
        "BaseUncovered": counters["base_uncovered"],
        "Changed": counters["changed"],
        "Posts": counters["posts"],
        "PostRows": counters["post_rows"],
        "OutOfPostSamples": counters["out_of_post"],
        "ClippedPosts": counters["clipped_posts"],
        "ClampedRows": counters["clamped_rows"],
        "OffscreenRows": counters["offscreen_rows"],
        "SummaryStride": 16,
        "SummaryCount": len(drawsegs),
        "RawCount": len(raw_values),
        "SampleCount": len(samples) // 4,
    }
    result = {
        "constants": constants,
        "frame": frame,
        "base_frame": sky_data["frame"],
        "overlay": overlay,
        "drawseg_summary": summary,
        "drawseg_raw": raw_values,
        "drawseg_top": top_values,
        "drawseg_bottom": bottom_values,
        "samples": samples,
    }
    output = args.output or os.path.join(repo_root, "tests", "fixtures",
                                          "m4_masked_golden.pbi")
    write_fixture(output, result)
    print("fixture: %s" % output)
    print("M01: drawsegs=%d masked=%d base_hash=0x%016X final_hash=0x%016X"
          " overlay writes/unique/repeated=%d/%d/%d base w/r/s/u=%d/%d/%d/%d" %
          (len(drawsegs), constants["MaskedRecords"], base_hash, final_hash,
           counters["writes"], counters["unique"], counters["repeated"],
           counters["base_wall"], counters["base_regular"],
           counters["base_sky"], counters["base_uncovered"]))


if __name__ == "__main__":
    main()
