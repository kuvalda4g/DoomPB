#!/usr/bin/env python3
"""Independent integer-only generator for the M4-06 animation fixture.

Copyright (C) 2026 DoomPB contributors
SPDX-License-Identifier: GPL-2.0-only

No DoomPB production module is imported and no renderer is called. Expected
translation values are computed from the pinned Linux Doom 1.10 P_UpdateSpecials
formula and the synthetic catalog layout used by tests/integration
/animation_support.pbi:

  texture cycles: base 5, 9, 13, 17, four frames each, speed 8
  flat cycle:     base 4, three frames, speed 8

The same finite 22-row animdef table is repeated literally so the fixture is
independent of src/Graphics/PicAnimDefs.pbi.
"""

import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXTURE = ROOT / "tests" / "fixtures" / "m4_animation_golden.pbi"

TIMES = [0, 7, 8, 15, 16, 23, 24, 32, 88]
SPEED = 8

# (is_texture, start, end, speed) in pinned source order.
ROWS = [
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

TEXTURE_BASES = [5, 9, 13, 17]
TEXTURE_COUNT = 4
FLAT_BASE = 4
FLAT_COUNT = 3


def translate(base: int, count: int, ticks: int, index: int) -> int:
    if ticks < 0 or ticks > 2147483647:
        raise ValueError("leveltime out of range")
    ticks_step = ticks // SPEED          # exact integer division
    return base + ((ticks_step + index) % count)


def emit_values(name: str, values: list[int]) -> str:
    body = ", ".join(str(v) for v in values)
    return f"ANIMGOLD_{name}:\n  Data.l {body}\n"


def main() -> int:
    if len(ROWS) != 22:
        raise AssertionError("table must have 22 rows")
    if [r[0] for r in ROWS].count(False) != 9:
        raise AssertionError("nine flat rows")
    if [r[0] for r in ROWS].count(True) != 13:
        raise AssertionError("thirteen texture rows")

    texture_values = []
    for base in TEXTURE_BASES:
        for ticks in TIMES:
            for i in range(base, base + TEXTURE_COUNT):
                texture_values.append(translate(base, TEXTURE_COUNT, ticks, i))

    flat_values = []
    for ticks in TIMES:
        for i in range(FLAT_BASE, FLAT_BASE + FLAT_COUNT):
            flat_values.append(translate(FLAT_BASE, FLAT_COUNT, ticks, i))

    lines = [
        "; -----------------------------------------------------------------------------",
        "; DoomPB - generated M4-06 picture-animation golden mapping fixture",
        "; Copyright (C) 2026 DoomPB contributors",
        "; SPDX-License-Identifier: GPL-2.0-only",
        ";",
        "; GENERATED FILE - do not edit by hand.",
        "; Generator: scripts/gen_pic_animation_golden.py",
        "; Integer-only independent reference: pinned P_UpdateSpecials formula",
        "; pic = base + ((leveltime/speed + i) % numpics), with the absolute",
        "; catalog index i. Synthetic layout: texture bases 5/9/13/17 count 4,",
        "; flat base 4 count 3, speed 8. Times are explicit Doom tics.",
        "; These are numeric mapping expectations, not commercial pixels.",
        "; -----------------------------------------------------------------------------",
        "",
        "CompilerIf Defined(DOOMPB_M4ANIMATIONGOLDEN_PBI, #PB_Constant) = 0",
        "",
        "#DOOMPB_M4ANIMATIONGOLDEN_PBI = 1",
        "",
        f"#ANIMGOLD_TimeCount = {len(TIMES)}",
        f"#ANIMGOLD_TextureBaseCount = {len(TEXTURE_BASES)}",
        f"#ANIMGOLD_TextureCount = {TEXTURE_COUNT}",
        f"#ANIMGOLD_FlatBase = {FLAT_BASE}",
        f"#ANIMGOLD_FlatCount = {FLAT_COUNT}",
        f"#ANIMGOLD_RowCount = {len(ROWS)}",
        "",
        "DataSection",
        emit_values("Times", TIMES),
        emit_values("TextureBases", TEXTURE_BASES),
        emit_values("TextureValues", texture_values),
        emit_values("FlatValues", flat_values),
        "EndDataSection",
        "",
        "CompilerEndIf",
        "",
    ]

    payload = "\n".join(lines).encode("ascii")
    FIXTURE.parent.mkdir(parents=True, exist_ok=True)
    FIXTURE.write_bytes(payload)
    digest = hashlib.sha256(payload).hexdigest()
    gen_digest = hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest()
    print(f"fixture={FIXTURE.relative_to(ROOT).as_posix()}")
    print(f"fixture_sha256={digest}")
    print(f"generator_sha256={gen_digest}")
    print(f"bytes={len(payload)} times={len(TIMES)} texture_values={len(texture_values)} flat_values={len(flat_values)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
