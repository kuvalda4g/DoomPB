#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - independent M4-02 sky mapping/frame fixture generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Developer-only, integer-only oracle. It reuses the already published M4-01
# independent scene/visibility/plane oracle (scripts/gen_plane_golden.py) and the
# pinned numeric trigonometry to obtain the synthetic P02 sky visplane bands and
# the legacy wall+flat frame, then applies its own exact r_sky/r_draw formulas:
#
#   angle = (viewangle + xtoviewangle[x]) mod 2^32
#   rawColumn = angle >> 22; sourceX = rawColumn & widthMask
#   frac = 100*FRACUNIT + (y-100)*FRACUNIT; row128 = (frac>>16)&127
#   texel = skyTexture[sourceY*width + sourceX]; output = COLORMAP[0][texel]
#
# The sky texture is wholly original synthetic data, 512x128 full-opaque:
#   texel(x,y) = (x*7 + y*3 + 11) & 255
# and the synthetic COLORMAP map 0 is deliberately non-identity:
#   map0(p) = (p + 17) & 255
#
# No commercial WAD bytes, extracted graphics or production PureBasic renderer
# output feed this script. Generated output is numeric-only.
# -----------------------------------------------------------------------------

import argparse
import os
import sys

FRACUNIT = 65536
VIEWWIDTH = 320
VIEWHEIGHT = 200
CENTERY = 100
ANGLETOSKYSHIFT = 22
ANG90 = 0x40000000
ANG180 = 0x80000000
ANG270 = 0xC0000000
SKY_WIDTH = 512
SKY_HEIGHT = 128
SKY_MASK = 511
SKY_TEXMID = 100 * FRACUNIT
SKY_COLORMAP_BASE = 17
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3


def unsigned32(value):
    return value & 0xFFFFFFFF


def sky_texel(x, y):
    return (x * 7 + y * 3 + 11) & 255


def sky_map0(texel):
    return (texel + SKY_COLORMAP_BASE) & 255


def sky_row128(y):
    frac = SKY_TEXMID + (y - CENTERY) * FRACUNIT
    return (frac >> 16) & 127


def sky_column(viewangle, xtoviewangle):
    raw = unsigned32(viewangle + xtoviewangle) >> ANGLETOSKYSHIFT
    return raw, raw & SKY_MASK


def fnv64(frame):
    value = FNV_OFFSET
    for byte in frame:
        value = ((value ^ (byte & 255)) * FNV_PRIME) & 0xFFFFFFFFFFFFFFFF
    return value


def emit_ints(lines, label, values, stride=16):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.l " +
                     ",".join(str(value) for value in values[start:start + stride]))
    lines.append("")


def emit_bytes(lines, label, values, stride=32):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        lines.append("  Data.b " +
                     ",".join(str(value) for value in values[start:start + stride]))
    lines.append("")


def load_module(filename, module_name):
    import importlib.util
    script_dir = os.path.dirname(os.path.abspath(__file__))
    spec = importlib.util.spec_from_file_location(
        module_name, os.path.join(script_dir, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sky_capture(captured):
    """Independent marked sky bands in the same record order as R_DrawPlanes."""
    bands = []
    for record in captured["state"].records:
        if not record.get("Sky"):
            continue
        minx = record["MinX"]
        maxx = record["MaxX"]
        if minx > maxx:
            continue
        for x in range(minx, maxx + 1):
            top = record["Top"][x + 1]
            bottom = record["Bottom"][x + 1]
            if top == 0xFF:
                continue
            bands.append((x, top, bottom))
    return bands


def build_sky_scene(built):
    data = built["PI02"]
    scene = data["scene"]
    inverse = data["projection"]["inverse"]
    viewangle = scene["view"][2]
    frame = list(data["frame"])
    sky_mask = [0] * (VIEWWIDTH * VIEWHEIGHT)
    wall_mask = list(data["coverage"])
    regular_mask = [0] * (VIEWWIDTH * VIEWHEIGHT)
    for span in data["plane"]["spans"]:
        for x in range(span["FirstX"], span["LastX"] + 1):
            regular_mask[span["Row"] * VIEWWIDTH + x] = 1

    bands = sky_capture(data["captured"])
    overlaps = 0
    for x, top, bottom in bands:
        raw, source_x = sky_column(viewangle, inverse[x])
        for y in range(top, bottom + 1):
            row = sky_row128(y)
            texel = sky_texel(source_x, row)
            offset = y * VIEWWIDTH + x
            if wall_mask[offset] or regular_mask[offset] or sky_mask[offset]:
                overlaps += 1
                continue
            frame[offset] = sky_map0(texel)
            sky_mask[offset] = 1
    if overlaps:
        raise ValueError("oracle sky overlaps wall/plane/sky at %d pixels" % overlaps)

    walls = sum(1 for value in wall_mask if value)
    regulars = sum(1 for value in regular_mask if value)
    skies = sum(1 for value in sky_mask if value)
    uncovered = VIEWWIDTH * VIEWHEIGHT - walls - regulars - skies
    if uncovered < 0:
        raise ValueError("negative uncovered layer count")

    samples = []
    for x, top, bottom in bands:
        raw, source_x = sky_column(viewangle, inverse[x])
        for y in (top, (top + bottom) // 2, bottom):
            row = sky_row128(y)
            texel = sky_texel(source_x, row)
            samples.append((x, y, raw, source_x, row, texel, sky_map0(texel)))
            if len(samples) >= 12:
                break
        if len(samples) >= 12:
            break

    return {
        "frame": frame,
        "hash": fnv64(frame),
        "sky_mask": sky_mask,
        "wall_mask": wall_mask,
        "regular_mask": regular_mask,
        "bands": bands,
        "marked_bands": len(bands),
        "marked_pixels": sum(bottom - top + 1 for _, top, bottom in bands),
        "walls": walls,
        "regulars": regulars,
        "skies": skies,
        "uncovered": uncovered,
        "samples": samples,
    }


def build_full_sky_frame(inverse, heading):
    frame = []
    for y in range(VIEWHEIGHT):
        row = sky_row128(y)
        for x in range(VIEWWIDTH):
            raw, source_x = sky_column(heading, inverse[x])
            frame.append(sky_map0(sky_texel(source_x, row)))
    return frame


def rotation_values(inverse):
    values = []
    for heading in (0, ANG90 // 2, ANG90):
        for x, y in ((0, 0), (100, 0), (100, 64), (160, 127),
                     (259, 0), (319, 127), (0, 199), (319, 199)):
            raw, source_x = sky_column(heading, inverse[x])
            row = sky_row128(y)
            texel = sky_texel(source_x, row)
            values.extend([heading, x, y, raw, source_x, row, texel,
                           sky_map0(texel)])
    return values


def write_fixture(output_path, built, full_sky, rotation, inverse):
    lines = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - generated independent M4-02 sky mapping/frame fixture")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append(";")
    lines.append("; Generated by scripts/gen_sky_golden.py from pinned numeric trig data")
    lines.append("; (tables.c commit a77dfb96cb91780ca334d0d4cfd86957558007e0), the")
    lines.append("; published independent M4-01 plane/visibility oracle and this script's")
    lines.append("; own exact r_sky/r_draw integer formulas. Wholly original synthetic")
    lines.append("; 512x128 sky texture/COLORMAP and frames only. Do not hand-edit.")
    lines.append("; Regeneration twice is byte-identical. No commercial payload.")
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_SKYGOLD_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_SKYGOLD_PBI = 1")
    lines.append("")
    lines.append("#SKYGOLD_AngleToSkyShift = 22")
    lines.append("#SKYGOLD_TextureMid = %d" % SKY_TEXMID)
    lines.append("#SKYGOLD_DcIscale = %d" % FRACUNIT)
    lines.append("#SKYGOLD_CenterY = %d" % CENTERY)
    lines.append("#SKYGOLD_SkyWidth = %d" % SKY_WIDTH)
    lines.append("#SKYGOLD_SkyHeight = %d" % SKY_HEIGHT)
    lines.append("#SKYGOLD_WidthMask = %d" % SKY_MASK)
    lines.append("#SKYGOLD_ColormapBase = %d" % SKY_COLORMAP_BASE)
    lines.append("#SKYGOLD_Pi02SkyBands = %d" % len(built["bands"]))
    lines.append("#SKYGOLD_Pi02SkyPixels = %d" % built["marked_pixels"])
    lines.append("#SKYGOLD_Pi02WallPixels = %d" % built["walls"])
    lines.append("#SKYGOLD_Pi02RegularPixels = %d" % built["regulars"])
    lines.append("#SKYGOLD_Pi02SkyUnique = %d" % built["skies"])
    lines.append("#SKYGOLD_Pi02UncoveredPixels = %d" % built["uncovered"])
    lines.append("#SKYGOLD_Pi02Hash = $%016X" % built["hash"])
    lines.append("#SKYGOLD_FullSkyHash = $%016X" % fnv64(full_sky))
    lines.append("#SKYGOLD_RotationSampleCount = %d" % (len(rotation) // 8))
    lines.append("#SKYGOLD_Pi02SampleCount = %d" % len(built["samples"]))
    lines.append("")
    lines.append("DataSection")
    emit_ints(lines, "SKYGOLD_Row128", [sky_row128(y) for y in range(VIEWHEIGHT)])
    mask_cases = [256, 255, 512, 511, 96, 63, 1, 0]
    emit_ints(lines, "SKYGOLD_WidthMasks", mask_cases)
    raw_cases = [
        (0, 0, 0), (ANG90, 0, 256), (ANG180, 0, 512), (ANG270, 0, 768),
        (0xFFFFFFFF, 0, 1023), (0xFFFFFFFF, 1, 0),
        (0x80000000, 0x80000000, 0), (0x3FFFFF, 1, 1),
        (0x3FFFFF, 0, 0), (0, 0x3FFFFF, 0),
    ]
    emit_ints(lines, "SKYGOLD_RawColumnCases",
              [value for view, inverse_angle, expected in raw_cases
               for value in (view, inverse_angle, expected)])
    emit_ints(lines, "SKYGOLD_Repeat256",
              [raw & 255 for raw in (0, 256, 512, 768, 1023)])
    emit_ints(lines, "SKYGOLD_Repeat512",
              [raw & 511 for raw in (0, 128, 256, 384, 512, 1023)])
    emit_ints(lines, "SKYGOLD_Repeat96", [64 & 63, 95 & 63, 96 & 63, 127 & 63])
    lines.append("")
    emit_bytes(lines, "SKYGOLD_Pi02Frame", built["frame"])
    lines.append("  SKYGOLD_Pi02HashValue:")
    lines.append("  Data.q $%016X" % built["hash"])
    emit_bytes(lines, "SKYGOLD_Pi02SkyMask", built["sky_mask"])
    emit_bytes(lines, "SKYGOLD_Pi02WallMask", built["wall_mask"])
    emit_bytes(lines, "SKYGOLD_Pi02RegularMask", built["regular_mask"])
    emit_bytes(lines, "SKYGOLD_FullSkyFrame", full_sky)
    emit_ints(lines, "SKYGOLD_RotationValues", rotation)
    emit_ints(lines, "SKYGOLD_Pi02SampleValues",
              [value for sample in built["samples"] for value in sample])
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    with open(output_path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(
        description="Generate DoomPB M4-02 independent sky fixture")
    parser.add_argument("--source", default="",
                        help="path to pinned tables.c")
    parser.add_argument("--output", default="",
                        help="output .pbi path (default: tests/fixtures)")
    args = parser.parse_args()
    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(script_dir)
    if script_dir not in sys.path:
        sys.path.insert(0, script_dir)
    plane = load_module("gen_plane_golden.py", "plane_golden_oracle")
    base = load_module("gen_wall_projection_golden.py", "wall_projection_oracle")
    textured = load_module("gen_wall_texture_golden.py", "wall_texture_oracle")
    source = args.source or os.path.join(repo_root, "..", "doom-original",
                                          "linuxdoom-1.10", "tables.c")
    tangent, sine, tant = base.load_tables(source)
    plane.tables_global = {"sine": sine}
    built = {
        "PI02": plane.build_scene_data("PI02", plane.PI02_SCENE,
                                        (tangent, sine, tant), base, textured),
    }
    sky = build_sky_scene(built)
    inverse = built["PI02"]["projection"]["inverse"]
    full_sky = build_full_sky_frame(inverse, 0)
    rotation = rotation_values(inverse)
    output = args.output or os.path.join(repo_root, "tests", "fixtures",
                                          "m4_sky_golden.pbi")
    write_fixture(output, sky, full_sky, rotation, inverse)
    print("fixture: %s" % output)
    print("PI02: sky bands=%d pixels=%d layers wall/regular/sky/uncovered=%d/%d/%d/%d"
          " hash=0x%016X" % (len(sky["bands"]), sky["marked_pixels"],
                             sky["walls"], sky["regulars"], sky["skies"],
                             sky["uncovered"], sky["hash"]))
    print("full-sky hash=0x%016X rotation samples=%d" %
          (fnv64(full_sky), len(rotation) // 8))


if __name__ == "__main__":
    main()
