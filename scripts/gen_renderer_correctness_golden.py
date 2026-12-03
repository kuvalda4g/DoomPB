#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - independent M4-03a renderer-correctness fixture generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
# Original algorithms copyright (C) 1993-1996 by id Software, Inc.
#
"""Independent integer oracle for the M4-03a clipping/coverage corrections.

The wall-only frame half is produced by the already independent
gen_wall_texture_golden.py oracle. This script adds a separate integer-only
closed-door plane oracle on top of the existing gen_plane_golden.py model, with
explicit source-ordered R_DrawPlanes overwrite of a closed-door upper tier by its
own marked floor band. It also emits small independent numeric expectations for
the R_RenderSegLoop column chronology and the masked post-relative &127 sampler.

Scenes are wholly original synthetic geometry/resources. No owner WAD bytes,
commercial pixels, extracted assets or production renderer output are used.
Never call production helpers. Regeneration twice is byte-identical.
"""
import argparse
import importlib.util
import os

VIEWWIDTH = 320
VIEWHEIGHT = 200
FRACBITS = 16
FRACUNIT = 1 << FRACBITS
HEIGHTBITS = 12
HEIGHTUNIT = 1 << HEIGHTBITS
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3
MASK64 = 0xFFFFFFFFFFFFFFFF


def load_module(filename, module_name, script_dir):
    path = os.path.join(script_dir, filename)
    spec = importlib.util.spec_from_file_location(module_name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def lowadd(a, b):
    value = (a + b) & 0xFFFFFFFF
    return value - 0x100000000 if value >= 0x80000000 else value


def frame_hash(frame):
    value = FNV_OFFSET
    for byte in frame:
        value = ((value ^ (byte & 255)) * FNV_PRIME) & MASK64
    return value


def build_closed_door(scene, tables, base, textured, plane):
    tangent, sine, tant = tables
    data = textured.build_scene(scene, tables, base)
    focal, pre, post, inverse, kind, clip = base.build_projection(tangent)
    projection = {"focal": focal, "pre": pre, "post": post, "inverse": inverse,
                  "kind": kind, "clip": clip}
    yslope = plane.yslope_table()
    distscale = plane.distscale_table(projection["inverse"], sine)
    zlight = plane.zlight_table()
    coverage, wall_ranges, wall_ceil, wall_floor = plane.wall_clip_coverage(
        scene, data["plans"], closed_door_codes=True)
    captured = plane.plane_capture(scene, data["plans"])
    frame = list(data["frame"])
    plane_result = plane.plane_draw(
        scene, data["plans"], projection, sine, yslope, distscale, zlight,
        coverage, captured, frame, closed_door_overlaps=True)
    wall_drawn = data["counters"]["drawn_pixels"]
    wall_owned = sum(1 for code in coverage if code != 0)
    overlaps = plane_result["source_overlaps"]
    if wall_owned + overlaps != wall_drawn:
        raise ValueError("closed-door coverage/overlap accounting mismatch")
    if wall_owned + plane_result["plane_pixels"] > VIEWWIDTH * VIEWHEIGHT:
        raise ValueError("base layer accounting overflow")
    return {
        "hash": frame_hash(frame),
        "frame": frame,
        "spans": data["spans"],
        "plans": data["plans"],
        "wall_drawn": wall_drawn,
        "wall_owned": wall_owned,
        "source_overlaps": overlaps,
        "plane_pixels": plane_result["plane_pixels"],
        "floor_pixels": plane_result["floor_pixels"],
        "ceiling_pixels": plane_result["ceiling_pixels"],
        "plane_spans": len(plane_result["spans"]),
        "wall_ranges": len(wall_ranges),
    }


# RI01: one closed-door two-sided wall, no nearer occluder. Front sector floor 0,
# ceiling 128; back sector floor -16, ceiling -8; player (0,0,angle0,viewz 41).
RI01_SCENE = {
    "sectors": [
        {"floor": 0, "ceiling": 128, "light": 160,
         "floorpic": "FLOOR1", "ceilingpic": "CEIL1"},
        {"floor": -16, "ceiling": -8, "light": 96,
         "floorpic": "FLOOR2", "ceilingpic": "CEIL2"},
    ],
    "lines": [
        {"v1": 0, "v2": 1, "flags": 4, "side0": 0, "side1": 1},
    ],
    "sides": [
        {"sector": 0, "top": "TEXUP", "bottom": "-", "mid": "-",
         "textureoffset": 3, "rowoffset": 0},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
    ],
    "verts": [(300, 32767), (300, -32767)],
    "segs": [
        {"v1": 0, "v2": 1, "raw16": 49152, "line": 0, "side": 0, "offset": 0},
    ],
    "subs": [{"first": 0, "num": 1}],
    "nodes": [],
    "view": (0, 0, 0, 41 << FRACBITS),
    "samples": [0, 64, 128, 192, 255, 319],
    "closed_door_two_sided": True,
}

# RI02: same closed door but behind a nearer solid wall, producing multiple
# spans and more than one visplane identity.
RI02_SCENE = {
    "sectors": RI01_SCENE["sectors"],
    "lines": [
        {"v1": 0, "v2": 1, "flags": 0, "side0": 0, "side1": -1},
        {"v1": 2, "v2": 3, "flags": 4, "side0": 1, "side1": 2},
    ],
    "sides": [
        {"sector": 0, "top": "-", "bottom": "-", "mid": "TEXMID",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 0, "top": "TEXUP", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
    ],
    "verts": [(100, 64), (100, -64), (300, 32767), (300, -32767)],
    "segs": [
        {"v1": 0, "v2": 1, "raw16": 49152, "line": 0, "side": 0, "offset": 0},
        {"v1": 2, "v2": 3, "raw16": 49152, "line": 1, "side": 0, "offset": 0},
    ],
    "subs": [{"first": 0, "num": 2}],
    "nodes": [],
    "view": (0, 0, 0, 41 << FRACBITS),
    "samples": [0, 64, 128, 192, 255, 319],
    "closed_door_two_sided": True,
}


def emit_int(lines, name, value):
    lines.append("#RCG_%s = %d" % (name, value))


def emit_hex(lines, name, value):
    lines.append("#RCG_%s = $%016X" % (name, value))


def main():
    parser = argparse.ArgumentParser(
        description="Generate DoomPB M4-03a renderer-correctness fixture")
    parser.add_argument("--source", default="", help="path to pinned tables.c")
    parser.add_argument("--output", default="", help="output .pbi path")
    args = parser.parse_args()

    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(script_dir)
    source = args.source or os.path.join(repo_root, "..", "doom-original",
                                         "linuxdoom-1.10", "tables.c")
    base = load_module("gen_wall_projection_golden.py",
                       "rc_wall_projection_oracle", script_dir)
    textured = load_module("gen_wall_texture_golden.py",
                           "rc_wall_texture_oracle", script_dir)
    plane = load_module("gen_plane_golden.py", "rc_plane_oracle", script_dir)
    tables = base.load_tables(source)

    ri01 = build_closed_door(RI01_SCENE, tables, base, textured, plane)
    ri02 = build_closed_door(RI02_SCENE, tables, base, textured, plane)

    lines = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - generated M4-03a renderer-correctness fixture (synthetic only)")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append("; Original algorithms copyright (C) 1993-1996 by id Software, Inc.")
    lines.append(";")
    lines.append("; Generated by scripts/gen_renderer_correctness_golden.py from pinned numeric")
    lines.append("; trig data and a wholly independent integer closed-door plane oracle.")
    lines.append("; Never generated from production output. Do not edit by hand.")
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_RC_GOLDEN_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_RC_GOLDEN_PBI = 1")
    lines.append("")
    for name, data in (("RI01", ri01), ("RI02", ri02)):
        emit_hex(lines, name + "_HashValue", data["hash"])
        emit_int(lines, name + "_SourceOverlaps", data["source_overlaps"])
        emit_int(lines, name + "_WallDrawn", data["wall_drawn"])
        emit_int(lines, name + "_WallOwned", data["wall_owned"])
        emit_int(lines, name + "_PlanePixels", data["plane_pixels"])
        emit_int(lines, name + "_FloorPixels", data["floor_pixels"])
        emit_int(lines, name + "_CeilingPixels", data["ceiling_pixels"])
        emit_int(lines, name + "_PlaneSpans", data["plane_spans"])
        emit_int(lines, name + "_WallRanges", data["wall_ranges"])
    lines.append("")
    # RC01 pre-tier mark bands with old clip state.
    emit_int(lines, "RC01_CeilTop", 21)
    emit_int(lines, "RC01_CeilBottom", 39)
    emit_int(lines, "RC01_FloorTop", 61)
    emit_int(lines, "RC01_FloorBottom", 79)
    # RC02 live vs stale lower-tier start.
    emit_int(lines, "RC02_UpperMid", 50)
    emit_int(lines, "RC02_PixLowMid", 40)
    emit_int(lines, "RC02_StaleLowerStart", 40)
    emit_int(lines, "RC02_LiveLowerStart", 51)
    emit_int(lines, "RC02_LiveFloorClip", 51)
    # RC05/RC06 offscreen boundary acceptance.
    emit_int(lines, "RC05_OffscreenClip", 201)
    emit_int(lines, "RC05_NegativeClip", -5)
    emit_int(lines, "RC06_NegativeFloorClip", -15)
    emit_int(lines, "RC06_NegativeFloorTop", -9)
    emit_int(lines, "RC06_NegativeFloorBottom", -10)
    # RC07 exact HEIGHTBITS rounding boundaries.
    emit_int(lines, "RC07_Yl0", 0)
    emit_int(lines, "RC07_Yl4095", 1)
    emit_int(lines, "RC07_Yl4096", 1)
    emit_int(lines, "RC07_Yl4097", 2)
    emit_int(lines, "RC07_YhNeg1", -1)
    emit_int(lines, "RC07_YhNeg4096", -1)
    # RC15 direct post-relative &127 sampler classes.
    emit_int(lines, "RC15_NormalSigned", 0)
    emit_int(lines, "RC15_NormalMasked", 0)
    emit_int(lines, "RC15_NegativeSigned", -1)
    emit_int(lines, "RC15_NegativeMasked", 127)
    emit_int(lines, "RC15_NegativeDelta", 118)
    emit_int(lines, "RC15_Length", 9)
    emit_int(lines, "RC15_ClampedSample", 8)
    emit_int(lines, "RC15_EqualLengthSigned", 9)
    emit_int(lines, "RC15_EqualLengthMasked", 9)
    emit_int(lines, "RC15_OverLengthSigned", 10)
    emit_int(lines, "RC15_OverLengthMasked", 10)
    emit_int(lines, "RC15_127Signed", 127)
    emit_int(lines, "RC15_127Masked", 127)
    emit_int(lines, "RC15_128Signed", 128)
    emit_int(lines, "RC15_128Masked", 0)
    lines.append("")
    lines.append("CompilerEndIf")

    os.makedirs(os.path.join(repo_root, "build"), exist_ok=True)
    for tag, data in (("ri01", ri01), ("ri02", ri02)):
        with open(os.path.join(repo_root, "build", "rc_%s_frame.bin" % tag), "wb") as raw:
            raw.write(bytes(data["frame"]))
    output = args.output or os.path.join(repo_root, "tests", "fixtures",
                                         "m4_renderer_correctness_golden.pbi")
    with open(output, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")
    print("fixture: %s" % output)
    for name, data in (("RI01", ri01), ("RI02", ri02)):
        print("%s hash=%016X overlaps=%d wall=%d owned=%d plane=%d floor=%d "
              "ceiling=%d spans=%d ranges=%d" % (
                  name, data["hash"], data["source_overlaps"], data["wall_drawn"],
                  data["wall_owned"], data["plane_pixels"], data["floor_pixels"],
                  data["ceiling_pixels"], data["plane_spans"], data["wall_ranges"]))


if __name__ == "__main__":
    main()
