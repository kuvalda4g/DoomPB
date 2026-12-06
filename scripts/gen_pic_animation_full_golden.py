#!/usr/bin/env python3
"""Independent integer-only M4-06 full-frame oracle for the ANI scene.

Copyright (C) 2026 DoomPB contributors
SPDX-License-Identifier: GPL-2.0-only

This generator does not import, execute or read output from DoomPB production
PureBasic code. It reuses the already published independent M3-06 wall/texture,
M4-01 visplane, M4-02 sky and M4-03 masked oracles, and adds its own literal
22-row animation table and the pinned P_UpdateSpecials formula.

Scene ANI mirrors tests/integration/animation_support.pbi geometry and synthetic
resource numeric values exactly:

  sectors: 0 floor/ceiling NUKAGE1 h0/h128 light160;
           1 floor NUKAGE2 h32, ceiling F_SKY1 h96 light96
  line 0: two-sided x=100, side0 masked DBRAIN1
  line 1: two-sided x=300, side0 top WFALL1 bottom SFALL1
  line 2: one-sided mid BFALL1
  view: (0,0,heading 0,viewz=41)
  COLORMAP: synthetic base 17, step 9

Texture catalog order and flat namespace order are mirrored by
ANIM_TEXTURE_DEFS / ANIM_FLATS. Solid frame pixels are 40/80/120/160; masked
frames use the published original patch_a/patch_b post models; SKY1 uses the
published sky_texel pattern. The 22 source rows and every translation are
recomputed here, never read from production.

Generated output is synthetic numeric data only. Regeneration is byte-identical.
"""

import argparse
import hashlib
import os
import sys

FRACBITS = 16
FRACUNIT = 1 << FRACBITS
VIEWWIDTH = 320
VIEWHEIGHT = 200
FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3

# Literal pinned p_spec.c animdefs[] rows: (is_texture, start, end, speed).
ANIMDEFS = [
    (False, "NUKAGE1", "NUKAGE3", 8),
    (False, "FWATER1", "FWATER4", 8),
    (False, "SWATER1", "SWATER4", 8),
    (False, "LAVA1", "LAVA4", 8),
    (False, "BLOOD1", "BLOOD3", 8),
    (False, "RROCK05", "RROCK08", 8),
    (False, "SLIME01", "SLIME04", 8),
    (False, "SLIME05", "SLIME08", 8),
    (False, "SLIME09", "SLIME12", 8),
    (True, "BLODGR1", "BLODGR4", 8),
    (True, "SLADRIP1", "SLADRIP3", 8),
    (True, "BLODRIP1", "BLODRIP4", 8),
    (True, "FIREWALA", "FIREWALL", 8),
    (True, "GSTFONT1", "GSTFONT3", 8),
    (True, "FIRELAV3", "FIRELAVA", 8),
    (True, "FIREMAG1", "FIREMAG3", 8),
    (True, "FIREBLU1", "FIREBLU2", 8),
    (True, "ROCKRED1", "ROCKRED3", 8),
    (True, "BFALL1", "BFALL4", 8),
    (True, "SFALL1", "SFALL4", 8),
    (True, "WFALL1", "WFALL4", 8),
    (True, "DBRAIN1", "DBRAIN4", 8),
]

ANIM_TEXTURE_DEFS = [
    {"name": "NODEF", "width": 8, "height": 128, "pixel": 40},
    {"name": "TEX1", "width": 64, "height": 64, "pixel": 40},
    {"name": "TEX2", "width": 64, "height": 64, "pixel": 40},
    {"name": "TEX3", "width": 64, "height": 64, "pixel": 40},
    {"name": "TEX4", "width": 64, "height": 64, "pixel": 40},
    {"name": "BFALL1", "width": 64, "height": 64, "pixel": 40},
    {"name": "BFALL2", "width": 64, "height": 128, "pixel": 80},
    {"name": "BFALL3", "width": 32, "height": 64, "pixel": 120},
    {"name": "BFALL4", "width": 96, "height": 96, "pixel": 160},
    {"name": "SFALL1", "width": 64, "height": 64, "pixel": 40},
    {"name": "SFALL2", "width": 64, "height": 128, "pixel": 80},
    {"name": "SFALL3", "width": 32, "height": 64, "pixel": 120},
    {"name": "SFALL4", "width": 96, "height": 96, "pixel": 160},
    {"name": "WFALL1", "width": 96, "height": 72, "pixel": 40},
    {"name": "WFALL2", "width": 64, "height": 128, "pixel": 80},
    {"name": "WFALL3", "width": 128, "height": 64, "pixel": 120},
    {"name": "WFALL4", "width": 96, "height": 96, "pixel": 160},
    {"name": "DBRAIN1", "width": 32, "height": 128, "masked": "A"},
    {"name": "DBRAIN2", "width": 64, "height": 128, "masked": "B"},
    {"name": "DBRAIN3", "width": 32, "height": 96, "masked": "A"},
    {"name": "DBRAIN4", "width": 64, "height": 128, "masked": "B"},
    {"name": "SKY1", "width": 512, "height": 128, "sky": True},
]

ANIM_FLATS = {
    "FILLA": (0, 1), "FILLB": (1, 2), "FILLC": (2, 3), "FILLD": (3, 4),
    "NUKAGE1": (4, 21), "NUKAGE2": (5, 88), "NUKAGE3": (6, 199),
    "FLOOR1": (7, 45), "FLOOR2": (8, 46), "CEIL2": (9, 48),
    "F_SKY1": (10, 71),
}
SKYFLATNUM = ANIM_FLATS["F_SKY1"][0]
SKY_COLORMAP_BASE = 17

ANI_SCENE = {
    "sectors": [
        {"floor": 0, "ceiling": 128, "light": 160,
         "floorpic": "NUKAGE1", "ceilingpic": "NUKAGE1"},
        {"floor": 32, "ceiling": 96, "light": 96,
         "floorpic": "NUKAGE2", "ceilingpic": "F_SKY1"},
    ],
    "lines": [
        {"v1": 0, "v2": 1, "flags": 4, "side0": 0, "side1": 1},
        {"v1": 2, "v2": 3, "flags": 4, "side0": 2, "side1": 3},
        {"v1": 4, "v2": 5, "flags": 0, "side0": 4, "side1": -1},
    ],
    "sides": [
        {"sector": 0, "top": "-", "bottom": "-", "mid": "DBRAIN1",
         "textureoffset": 5, "rowoffset": -3},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 0, "top": "WFALL1", "bottom": "SFALL1", "mid": "DBRAIN1",
         "textureoffset": 7, "rowoffset": 2},
        {"sector": 1, "top": "-", "bottom": "-", "mid": "-",
         "textureoffset": 0, "rowoffset": 0},
        {"sector": 0, "top": "-", "bottom": "-", "mid": "BFALL1",
         "textureoffset": 3, "rowoffset": -5},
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


def load_module(filename, module_name):
    import importlib.util
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), filename)
    spec = importlib.util.spec_from_file_location(module_name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def translate(base, count, speed, ticks, index):
    if ticks < 0 or ticks > 2147483647:
        raise ValueError("leveltime outside 0..2147483647")
    step = ticks // speed
    return base + ((step + index) % count)


def build_texture_maps():
    names = [definition["name"] for definition in ANIM_TEXTURE_DEFS]
    identity = list(range(len(names)))
    result = {"identity": identity, "cycles": []}
    for is_texture, start, end, speed in ANIMDEFS:
        if not is_texture:
            continue
        if start not in names or end not in names:
            continue
        base = names.index(start)
        last = names.index(end)
        count = last - base + 1
        if count < 2:
            raise ValueError("bad texture cycle %s..%s" % (start, end))
        result["cycles"].append((base, count, speed, start, end))
    return result


def build_flat_maps():
    ordered = sorted(ANIM_FLATS.items(), key=lambda item: item[1][0])
    names = [name for name, _ in ordered]
    identity = [entry[0] for _, entry in ordered]
    result = {"identity": identity, "cycles": [], "names": names}
    for is_texture, start, end, speed in ANIMDEFS:
        if is_texture:
            continue
        if start not in names or end not in names:
            continue
        base = names.index(start)
        last = names.index(end)
        count = last - base + 1
        if count < 2:
            raise ValueError("bad flat cycle %s..%s" % (start, end))
        result["cycles"].append((base, count, speed, start, end))
    return result


def make_maps(ticks):
    textures = build_texture_maps()
    flats = build_flat_maps()
    tex_map = list(textures["identity"])
    flat_map = list(flats["identity"])
    if ticks < 0:
        return tex_map, flat_map
    for base, count, speed, _start, _end in textures["cycles"]:
        for index in range(base, base + count):
            tex_map[index] = translate(base, count, speed, ticks, index)
    for base, count, speed, _start, _end in flats["cycles"]:
        for index in range(base, base + count):
            flat_map[index] = translate(base, count, speed, ticks, index)
    return tex_map, flat_map


def texture_image_with_pixels(textured, index):
    definition = textured.TEXTURE_DEFS[index]
    width = definition["width"]
    height = definition["height"]
    if "pixel" in definition:
        pixels = [definition["pixel"]] * (width * height)
        mask = [1] * (width * height)
    elif definition.get("sky"):
        pixels = [0] * (width * height)
        for y in range(height):
            for x in range(width):
                pixels[y * width + x] = (x * 7 + y * 3 + 11) & 255
        mask = [1] * (width * height)
    else:
        raise ValueError("texture %d lacks an independent pixel model" % index)
    return {
        "index": index, "width": width, "height": height,
        "mask": textured.texture_width_mask(width),
        "short": 1 if height < 128 else 0,
        "pixels": pixels, "maskbytes": mask,
    }


def install_material_hooks(textured, plane, masked, ticks):
    tex_map, flat_map = make_maps(ticks)
    original_plan = textured.textured_plan
    original_image = textured.texture_image
    original_flat_pixel = plane.flat_pixel_by_index

    def image(index):
        return texture_image_with_pixels(textured, index)

    def plan(scene, span, base_plan):
        result = original_plan(scene, span, base_plan)
        for field, index_field, width_field, height_field, mask_field in (
                ("Mid", "MidTextureIndex", "MidWidth", "MidHeight", "MidWidthMask"),
                ("Top", "TopTextureIndex", "TopWidth", "TopHeight", "TopWidthMask"),
                ("Bottom", "BottomTextureIndex", "BottomWidth", "BottomHeight",
                 "BottomWidthMask")):
            source = result[index_field]
            if source < 0:
                continue
            effective = tex_map[source]
            result[index_field] = effective
            result[height_field] = textured.TEXTURE_DEFS[effective]["height"]
            result[width_field] = textured.TEXTURE_DEFS[effective]["width"]
            result[mask_field] = textured.texture_width_mask(result[width_field])
        source_masked = result["MaskedMidIndex"]
        if source_masked >= 0:
            result["MaskedMidIndex"] = tex_map[source_masked]
        return result

    def flat_pixel(raw_index):
        return original_flat_pixel(flat_map[raw_index])

    textured.texture_image = image
    textured.textured_plan = plan
    plane.flat_pixel_by_index = flat_pixel
    return tex_map, flat_map


def install_masked_hook(masked, tex_map):
    original = masked.masked_material

    def material(scene, plan):
        index = plan.get("MaskedMidIndex", -1)
        if index < 0:
            return None
        # textured_plan already stored the frozen effective index.
        effective = index
        definition = masked.ANIM_TEXTURE_DEFS[effective]
        if "masked" not in definition:
            return None
        if definition["masked"] == "A":
            posts = masked.patch_a_posts
            mode = "direct"
        else:
            posts = masked.patch_b_posts
            mode = "direct"
        return {"name": definition["name"], "width": definition["width"],
                "height": definition["height"],
                "mask": masked.texture_width_mask(definition["width"]),
                "mode": mode, "posts": posts}

    masked.masked_material = material
    return material


def fresh_modules(source):
    modules = {
        "base": load_module("gen_wall_projection_golden.py", "anim_wall_projection"),
        "textured": load_module("gen_wall_texture_golden.py", "anim_wall_texture"),
        "plane": load_module("gen_plane_golden.py", "anim_plane"),
        "sky": load_module("gen_sky_golden.py", "anim_sky"),
        "masked": load_module("gen_masked_golden.py", "anim_masked"),
    }
    tangent, sine, tant = modules["base"].load_tables(source)
    modules["plane"].tables_global = {"sine": sine}
    modules["sky"].tables_global = {"sine": sine}
    modules["tables"] = (tangent, sine, tant)
    return modules


def render_phase(source, ticks, with_masked=True):
    modules = fresh_modules(source)
    textured = modules["textured"]
    plane = modules["plane"]
    sky = modules["sky"]
    masked = modules["masked"]
    base = modules["base"]

    plane.SYNTH_FLATS = dict(ANIM_FLATS)
    plane.SKYFLATNUM = SKYFLATNUM
    textured.TEXTURE_DEFS = list(ANIM_TEXTURE_DEFS)
    tex_map, flat_map = install_material_hooks(textured, plane, masked, ticks)
    masked.ANIM_TEXTURE_DEFS = ANIM_TEXTURE_DEFS
    masked.texture_width_mask = textured.texture_width_mask
    install_masked_hook(masked, tex_map)

    tables = modules["tables"]
    data = plane.build_scene_data("ANI", dict(ANI_SCENE), tables, base, textured)
    data["scene"]["tangent"] = tables[0]
    data["scene"]["sine"] = tables[1]
    data["scene"]["tant"] = tables[2]
    sky_data = sky.build_sky_scene({"PI02": data})
    drawsegs = masked.capture_drawsegs(data, {"textured": textured})
    if with_masked:
        frame, overlay, counters = masked.draw_masked_overlay(
            data, sky_data, drawsegs, {"textured": textured})
    else:
        frame = list(sky_data["frame"])
        overlay = [0] * (VIEWWIDTH * VIEWHEIGHT)
        counters = {"writes": 0, "changed": 0, "columns": 0, "records": 0}
    frame = bytearray(frame)
    hash_value = FNV_OFFSET
    for byte in frame:
        hash_value = ((hash_value ^ byte) * FNV_PRIME) & 0xFFFFFFFFFFFFFFFF
    return {
        "ticks": ticks,
        "frame": frame,
        "hash": hash_value,
        "tex_map": tex_map,
        "flat_map": flat_map,
        "drawsegs": drawsegs,
        "masked": counters,
        "base_hash": sky_data["hash"],
        "spans": data["spans"],
        "plans": data["plans"],
        "projection": data["projection"],
        "wall_mask": sky_data["wall_mask"],
        "regular_mask": sky_data["regular_mask"],
        "sky_mask": sky_data["sky_mask"],
        "overlay": overlay,
    }


def emit_bytes(lines, label, values, stride=32):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        chunk = values[start:start + stride]
        lines.append("  Data.a " + ", ".join(str(value) for value in chunk))


def emit_ints(lines, label, values, stride=16):
    lines.append("  %s:" % label)
    for start in range(0, len(values), stride):
        chunk = values[start:start + stride]
        lines.append("  Data.l " + ", ".join(str(value) for value in chunk))


def write_fixture(path, phases):
    lines = [
        "; -----------------------------------------------------------------------------",
        "; DoomPB - generated M4-06 independent full-frame animation fixture",
        "; Copyright (C) 2026 DoomPB contributors",
        "; SPDX-License-Identifier: GPL-2.0-only",
        ";",
        "; GENERATED FILE - do not edit by hand.",
        "; Generator: scripts/gen_pic_animation_full_golden.py",
        "; Independent integer-only oracle: pinned wall/plane/sky/masked formulas",
        "; plus the literal 22-row P_UpdateSpecials table and formula. No DoomPB",
        "; production renderer/cache/draw helper produced these bytes.",
        "; Scene ANI mirrors tests/integration/animation_support.pbi numeric geometry",
        "; and resources; synthetic values only (no commercial pixels).",
        "; -----------------------------------------------------------------------------",
        "",
        "CompilerIf Defined(DOOMPB_M4ANIMATIONFULLGOLDEN_PBI, #PB_Constant) = 0",
        "",
        "#DOOMPB_M4ANIMATIONFULLGOLDEN_PBI = 1",
        "#ANIMFGOLD_Width = %d" % VIEWWIDTH,
        "#ANIMFGOLD_Height = %d" % VIEWHEIGHT,
        "#ANIMFGOLD_PhaseCount = %d" % len(phases),
        "#ANIMFGOLD_IdentityIndex = %d" % next(
            index for index, phase in enumerate(phases) if phase["ticks"] < 0),
        "",
        "DataSection",
    ]
    emit_ints(lines, "ANIMFGOLD_Ticks", [phase["ticks"] for phase in phases])
    lines.append("  ANIMFGOLD_Hashes:")
    lines.append("  Data.q " + ", ".join("$%016X" % phase["hash"] for phase in phases))
    for index, phase in enumerate(phases):
        emit_bytes(lines, "ANIMFGOLD_Frame%d" % index, list(phase["frame"]))
    emit_ints(lines, "ANIMFGOLD_TextureMap0", phases[-2]["tex_map"])
    emit_ints(lines, "ANIMFGOLD_FlatMap0", phases[-2]["flat_map"])
    emit_ints(lines, "ANIMFGOLD_TextureMap1", phases[-1]["tex_map"])
    emit_ints(lines, "ANIMFGOLD_FlatMap1", phases[-1]["flat_map"])
    lines.extend(["EndDataSection", "", "CompilerEndIf", ""])
    payload = "\n".join(lines).encode("ascii")
    with open(path, "wb") as handle:
        handle.write(payload)
    return payload


def main():
    parser = argparse.ArgumentParser(description="Generate M4-06 full-frame fixture")
    parser.add_argument("--source", default="", help="pinned tables.c path")
    parser.add_argument("--output", default="", help="output .pbi path")
    args = parser.parse_args()

    modules = {
        "base": load_module("gen_wall_projection_golden.py", "anim_wall_projection"),
        "textured": load_module("gen_wall_texture_golden.py", "anim_wall_texture"),
        "plane": load_module("gen_plane_golden.py", "anim_plane"),
        "sky": load_module("gen_sky_golden.py", "anim_sky"),
        "masked": load_module("gen_masked_golden.py", "anim_masked"),
    }
    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(script_dir)
    source = args.source or os.path.join(repo_root, "..", "doom-original",
                                          "linuxdoom-1.10", "tables.c")
    tangent, sine, tant = modules["base"].load_tables(source)
    modules["plane"].tables_global = {"sine": sine}
    modules["sky"].tables_global = {"sine": sine}
    modules["tables"] = (tangent, sine, tant)

    phases = []
    for ticks in (-1, 0, 8):
        phases.append(render_phase(source, ticks))
    output = args.output or os.path.join(repo_root, "tests", "fixtures",
                                          "m4_animation_full_golden.pbi")
    payload = write_fixture(output, phases)
    print("fixture: %s" % output)
    for phase in phases:
        print("ticks=%d hash=0x%016X masked_writes=%d changed=%d" %
              (phase["ticks"], phase["hash"], phase["masked"]["writes"],
               phase["masked"]["changed"]))
    print("fixture_sha256=%s" % hashlib.sha256(payload).hexdigest())
    print("generator_sha256=%s" % hashlib.sha256(
        open(os.path.abspath(__file__), "rb").read()).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main())
