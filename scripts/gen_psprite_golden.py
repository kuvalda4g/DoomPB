#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - independent integer-only M4-05 PSprite golden generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Generates original synthetic PATCH data and independently computed expected
# 320x200 overlay frames, masks, counts and hashes. It does not import, execute
# or read output from the PureBasic production modules. All arithmetic mirrors
# the pinned C source formulas with explicit signed low-32 wrapping, arithmetic
# shifts, 16.16 fixed multiplication and inclusive post sampling.
# -----------------------------------------------------------------------------

from __future__ import annotations

import argparse
import hashlib
from dataclasses import dataclass
from pathlib import Path

BASE_PIXEL = 13
SX = 65536
SY = 2097152
SCALE = 65536
ISCALE = 65536
FRACBITS = 16
FRACUNIT = 65536
CENTER_X_FIXED = 160 * FRACUNIT
CENTER_Y_FIXED = 100 * FRACUNIT
VIEW_W = 320
VIEW_H = 200
LIGHT_SCALE_INDEX = 47


def low32(value: int) -> int:
    value &= 0xFFFFFFFF
    if value >= 0x80000000:
        value -= 0x100000000
    return value


def fixed_mul(a: int, b: int) -> int:
    return low32((a * b) >> FRACBITS)


def wrap_add(a: int, b: int) -> int:
    return low32(a + b)


def wrap_sub(a: int, b: int) -> int:
    return low32(a - b)


def floor_div_shift(value: int, shift: int = FRACBITS) -> int:
    return value >> shift


@dataclass(frozen=True)
class PatchSpec:
    name: str
    width: int
    height: int
    pixel: int
    hole_start: int
    hole_length: int
    left: int
    top: int


WEAPON = PatchSpec("PISG", 40, 40, 40, 6, 4, 4, -30)
FLASH = PatchSpec("PISF", 40, 40, 90, 10, 5, 6, -30)


def put16(buf: bytearray, offset: int, value: int) -> None:
    value &= 0xFFFF
    buf[offset] = value & 0xFF
    buf[offset + 1] = (value >> 8) & 0xFF


def put32(buf: bytearray, offset: int, value: int) -> None:
    value &= 0xFFFFFFFF
    for i in range(4):
        buf[offset + i] = (value >> (i * 8)) & 0xFF


def make_sparse_patch(spec: PatchSpec) -> bytes:
    """Mirror tests/integration/wall_texture_support.pbi sparse-patch layout."""
    width, height = spec.width, spec.height
    total_column_bytes = height + 10
    size = 8 + width * 4 + width * total_column_bytes
    buf = bytearray(size)
    put16(buf, 0, width)
    put16(buf, 2, height)
    put16(buf, 4, spec.left & 0xFFFF)
    put16(buf, 6, spec.top & 0xFFFF)
    cursor = 8 + width * 4
    for x in range(width):
        pixel = (spec.pixel + x) & 0xFF
        put32(buf, 8 + x * 4, cursor + x * total_column_bytes)
        column = cursor + x * total_column_bytes
        buf[column] = 0
        buf[column + 1] = spec.hole_start & 0xFF
        buf[column + 2] = 0
        for y in range(spec.hole_start):
            buf[column + 3 + y] = pixel
        buf[column + 3 + spec.hole_start] = 0
        post_start = spec.hole_start + spec.hole_length
        second_base = spec.hole_start + 4
        buf[column + second_base] = post_start & 0xFF
        buf[column + second_base + 1] = (height - post_start) & 0xFF
        buf[column + second_base + 2] = 0
        for y in range(post_start, height):
            buf[column + second_base + 3 + (y - post_start)] = pixel
        buf[column + second_base + 3 + (height - post_start)] = 0
        buf[column + second_base + 4 + (height - post_start)] = 0xFF
    return bytes(buf)


def posts_for(spec: PatchSpec) -> list[tuple[int, int]]:
    second_start = spec.hole_start + spec.hole_length
    return [(0, spec.hole_start), (second_start, spec.height - second_start)]


def project(spec: PatchSpec, sx: int = SX, sy: int = SY) -> dict[str, int]:
    tx = wrap_sub(sx, 160 * FRACUNIT)
    tx = wrap_sub(tx, low32(spec.left << FRACBITS))
    x1raw = floor_div_shift(wrap_add(CENTER_X_FIXED, fixed_mul(tx, SCALE)))
    width_fixed = low32(spec.width << FRACBITS)
    tx = wrap_add(tx, width_fixed)
    x2raw = floor_div_shift(wrap_add(CENTER_X_FIXED, fixed_mul(tx, SCALE))) - 1
    x1 = max(0, x1raw)
    x2 = min(VIEW_W - 1, x2raw)
    flip = 0
    if flip:
        start_frac = wrap_sub(width_fixed, 1)
        xiscale = wrap_sub(0, ISCALE)
    else:
        start_frac = 0
        xiscale = ISCALE
    if x1 > x1raw:
        start_frac = wrap_add(start_frac, low32(xiscale * (x1 - x1raw)))
    top_fixed = low32(spec.top << FRACBITS)
    texture_mid = wrap_add(CENTER_Y_FIXED, FRACUNIT // 2)
    texture_mid = wrap_sub(texture_mid, wrap_sub(sy, top_fixed))
    return {
        "x1raw": x1raw, "x2raw": x2raw, "x1": x1, "x2": x2,
        "startfrac": start_frac, "xiscale": xiscale,
        "texturemid": texture_mid, "scale": SCALE, "iscale": ISCALE,
        "visible": 1 if x1 <= x2 else 0,
    }


def project_flip(spec: PatchSpec, sx: int = SX, sy: int = SY) -> dict[str, int]:
    tx = wrap_sub(sx, 160 * FRACUNIT)
    tx = wrap_sub(tx, low32(spec.left << FRACBITS))
    x1raw = floor_div_shift(wrap_add(CENTER_X_FIXED, fixed_mul(tx, SCALE)))
    width_fixed = low32(spec.width << FRACBITS)
    tx = wrap_add(tx, width_fixed)
    x2raw = floor_div_shift(wrap_add(CENTER_X_FIXED, fixed_mul(tx, SCALE))) - 1
    x1 = max(0, x1raw)
    x2 = min(VIEW_W - 1, x2raw)
    start_frac = wrap_sub(width_fixed, 1)
    xiscale = wrap_sub(0, ISCALE)
    if x1 > x1raw:
        start_frac = wrap_add(start_frac, low32(xiscale * (x1 - x1raw)))
    top_fixed = low32(spec.top << FRACBITS)
    texture_mid = wrap_add(CENTER_Y_FIXED, FRACUNIT // 2)
    texture_mid = wrap_sub(texture_mid, wrap_sub(sy, top_fixed))
    return {
        "x1raw": x1raw, "x2raw": x2raw, "x1": x1, "x2": x2,
        "startfrac": start_frac, "xiscale": xiscale,
        "texturemid": texture_mid, "scale": SCALE, "iscale": ISCALE,
        "visible": 1 if x1 <= x2 else 0,
    }


def draw_patch(frame: bytearray, mask: bytearray, spec: PatchSpec,
               geometry: dict[str, int], colormap: bytes, map_index: int
               ) -> tuple[int, int, int]:
    writes = 0
    unique = 0
    repeated = 0
    sprtopscreen = wrap_sub(CENTER_Y_FIXED,
                            fixed_mul(geometry["texturemid"], geometry["scale"]))
    frac = geometry["startfrac"]
    xiscale = geometry["xiscale"]
    dc_iscale = abs(xiscale)
    posts = posts_for(spec)
    for x in range(geometry["x1"], geometry["x2"] + 1):
        column = floor_div_shift(frac)
        if column < 0 or column >= spec.width:
            raise RuntimeError(f"texture column {column} escaped width {spec.width}")
        for top_delta, length in posts:
            if length <= 0:
                continue
            post_top = wrap_add(sprtopscreen, low32(geometry["scale"] * top_delta))
            post_bottom = wrap_add(post_top, low32(geometry["scale"] * length))
            yl = floor_div_shift(wrap_add(post_top, FRACUNIT - 1))
            yh = floor_div_shift(wrap_sub(post_bottom, 1))
            if yh >= VIEW_H:
                yh = VIEW_H - 1
            if yl <= -1:
                yl = 0
            if yl > yh or yh < 0 or yl >= VIEW_H:
                continue
            dc_texturemid = wrap_sub(geometry["texturemid"],
                                     low32(top_delta << FRACBITS))
            row_frac = wrap_add(dc_texturemid,
                                low32((yl - 100) * dc_iscale))
            for row in range(yl, yh + 1):
                source_frac = floor_div_shift(row_frac)
                sample = source_frac & 127
                if sample >= length:
                    sample = length - 1
                source_byte = (spec.pixel + column) & 0xFF
                mapped = colormap[map_index * 256 + source_byte]
                offset = row * VIEW_W + x
                frame[offset] = mapped
                if mask[offset] == 0:
                    mask[offset] = 1
                    unique += 1
                else:
                    repeated += 1
                writes += 1
                row_frac = wrap_add(row_frac, dc_iscale)
        frac = wrap_add(frac, xiscale)
    return writes, unique, repeated


def fnv1a64(data: bytes) -> int:
    value = 0xCBF29CE484222325
    for byte in data:
        value ^= byte
        value = (value * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return value


def identity_colormap() -> bytes:
    return bytes((m * 256 + i) & 0xFF for m in range(32) for i in range(256))


def emit_bytes(label: str, data: bytes) -> list[str]:
    lines = [f"{label}:"]
    row = []
    for i, byte in enumerate(data):
        row.append(str(byte))
        if len(row) == 40:
            lines.append("  Data.b " + ", ".join(row))
            row = []
        elif i == len(data) - 1:
            lines.append("  Data.b " + ", ".join(row))
    if not row and data:
        pass
    return lines


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--output", required=True)
    args = ap.parse_args(argv)

    weapon_bytes = make_sparse_patch(WEAPON)
    flash_bytes = make_sparse_patch(FLASH)
    weapon_geo = project(WEAPON)
    flash_geo = project(FLASH)
    flip_geo = project_flip(WEAPON)
    cmap = identity_colormap()

    weapon_frame = bytearray([BASE_PIXEL] * (VIEW_W * VIEW_H))
    weapon_mask = bytearray(VIEW_W * VIEW_H)
    ww, wu, wr = draw_patch(weapon_frame, weapon_mask, WEAPON, weapon_geo, cmap, 1)

    two_frame = bytearray(weapon_frame)
    two_mask_w = bytearray(weapon_mask)
    two_mask_f = bytearray(VIEW_W * VIEW_H)
    fw, fu, fr = draw_patch(two_frame, two_mask_f, FLASH, flash_geo, cmap, 0)
    intersection = sum(1 for i in range(VIEW_W * VIEW_H)
                       if two_mask_w[i] and two_mask_f[i])
    union = sum(1 for i in range(VIEW_W * VIEW_H)
                if two_mask_w[i] or two_mask_f[i])
    changed_two = sum(1 for i in range(VIEW_W * VIEW_H)
                      if two_frame[i] != BASE_PIXEL)

    flip_frame = bytearray([BASE_PIXEL] * (VIEW_W * VIEW_H))
    flip_mask = bytearray(VIEW_W * VIEW_H)
    fww, fwu, fwr = draw_patch(flip_frame, flip_mask, WEAPON, flip_geo, cmap, 1)
    changed_flip = sum(1 for i in range(VIEW_W * VIEW_H)
                       if flip_frame[i] != BASE_PIXEL)

    nonidentity = bytes(((i + 3 + m * 5) & 255) for m in range(32) for i in range(256))

    lines: list[str] = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - GENERATED independent M4-05 PSprite golden fixture")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append(";")
    lines.append("; Generated by scripts/gen_psprite_golden.py. DO NOT EDIT BY HAND.")
    lines.append("; Integer-only oracle, original synthetic data, no owner IWAD.")
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_PSPRITEGOLDEN_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_PSPRITEGOLDEN_PBI = 1")
    lines.append("")
    lines.append(f"#PSPRGOLD_BasePixel = {BASE_PIXEL}")
    lines.append(f"#PSPRGOLD_BaseHash = ${fnv1a64(bytes([BASE_PIXEL]) * (VIEW_W * VIEW_H)):016X}")
    lines.append(f"#PSPRGOLD_WeaponWidth = {WEAPON.width}")
    lines.append(f"#PSPRGOLD_WeaponHeight = {WEAPON.height}")
    lines.append(f"#PSPRGOLD_WeaponLeft = {WEAPON.left}")
    lines.append(f"#PSPRGOLD_WeaponTop = {WEAPON.top}")
    lines.append(f"#PSPRGOLD_WeaponHoleStart = {WEAPON.hole_start}")
    lines.append(f"#PSPRGOLD_WeaponHoleLength = {WEAPON.hole_length}")
    lines.append(f"#PSPRGOLD_WeaponPixel = {WEAPON.pixel}")
    lines.append(f"#PSPRGOLD_FlashWidth = {FLASH.width}")
    lines.append(f"#PSPRGOLD_FlashHeight = {FLASH.height}")
    lines.append(f"#PSPRGOLD_FlashLeft = {FLASH.left}")
    lines.append(f"#PSPRGOLD_FlashTop = {FLASH.top}")
    lines.append(f"#PSPRGOLD_FlashHoleStart = {FLASH.hole_start}")
    lines.append(f"#PSPRGOLD_FlashHoleLength = {FLASH.hole_length}")
    lines.append(f"#PSPRGOLD_FlashPixel = {FLASH.pixel}")
    for name, geo in (("Weapon", weapon_geo), ("Flash", flash_geo),
                      ("Flip", flip_geo)):
        for field in ("x1raw", "x2raw", "x1", "x2", "startfrac",
                      "xiscale", "texturemid", "scale", "iscale", "visible"):
            lines.append(f"#PSPRGOLD_{name}_{field} = {geo[field]}")
    lines.append(f"#PSPRGOLD_WeaponWrites = {ww}")
    lines.append(f"#PSPRGOLD_WeaponUnique = {wu}")
    lines.append(f"#PSPRGOLD_WeaponRepeated = {wr}")
    lines.append(f"#PSPRGOLD_WeaponHash = ${fnv1a64(bytes(weapon_frame)):016X}")
    lines.append(f"#PSPRGOLD_FlashWrites = {fw}")
    lines.append(f"#PSPRGOLD_FlashUnique = {fu}")
    lines.append(f"#PSPRGOLD_FlashRepeated = {fr}")
    lines.append(f"#PSPRGOLD_Intersection = {intersection}")
    lines.append(f"#PSPRGOLD_Union = {union}")
    lines.append(f"#PSPRGOLD_TotalWrites = {ww + fw}")
    lines.append(f"#PSPRGOLD_TotalRepeated = {ww + fw - union}")
    lines.append(f"#PSPRGOLD_ChangedTwoLayer = {changed_two}")
    lines.append(f"#PSPRGOLD_TwoLayerHash = ${fnv1a64(bytes(two_frame)):016X}")
    lines.append(f"#PSPRGOLD_FlipWrites = {fww}")
    lines.append(f"#PSPRGOLD_FlipUnique = {fwu}")
    lines.append(f"#PSPRGOLD_FlipRepeated = {fwr}")
    lines.append(f"#PSPRGOLD_FlipChanged = {changed_flip}")
    lines.append(f"#PSPRGOLD_FlipHash = ${fnv1a64(bytes(flip_frame)):016X}")
    lines.append(f"#PSPRGOLD_NonIdentityMap0 = {nonidentity[0 * 256 + WEAPON.pixel]}")
    lines.append(f"#PSPRGOLD_NonIdentityMap1 = {nonidentity[1 * 256 + WEAPON.pixel]}")
    lines.append(f"#PSPRGOLD_NonIdentityMap6 = {nonidentity[6 * 256 + WEAPON.pixel]}")
    lines.append(f"#PSPRGOLD_Light144Num = {144 >> 4}")
    lines.append(f"#PSPRGOLD_Light144Map = {(15 - (144 >> 4)) * 4 - (LIGHT_SCALE_INDEX // 2)}")
    lines.append(f"#PSPRGOLD_Light0Map = {31}")
    lines.append(f"#PSPRGOLD_Light128Map = {5}")
    lines.append(f"#PSPRGOLD_Light144MapExact = {1}")
    lines.append("")
    lines.append("DataSection")
    lines.extend(emit_bytes("PSPRGOLD_WeaponPatch", weapon_bytes))
    lines.extend(emit_bytes("PSPRGOLD_FlashPatch", flash_bytes))
    lines.extend(emit_bytes("PSPRGOLD_WeaponFrame", bytes(weapon_frame)))
    lines.extend(emit_bytes("PSPRGOLD_TwoLayerFrame", bytes(two_frame)))
    lines.extend(emit_bytes("PSPRGOLD_FlipFrame", bytes(flip_frame)))
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    lines.append("")
    text = "\n".join(lines)
    out = Path(args.output).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="ascii", newline="\n")
    print(f"weapon_hash={fnv1a64(bytes(weapon_frame)):016X}")
    print(f"two_layer_hash={fnv1a64(bytes(two_frame)):016X}")
    print(f"flip_hash={fnv1a64(bytes(flip_frame)):016X}")
    print(f"sha256={hashlib.sha256(text.encode('ascii')).hexdigest()}")
    print(f"output={out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(__import__("sys").argv[1:]))
