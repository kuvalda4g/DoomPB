#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - reproducible source-derived player-weapon visual table generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Parses the pinned Linux Doom 1.10 doomdef.h/d_items.c/d_items.h/info.c/info.h
# and writes a compact numeric PureBasic table for the first-person weapon
# overlay (PSprites).  This is a small C-initializer reader: it does not use
# eval() on source text, does not guess ids, and fails on unknown or
# inconsistent syntax.
#
# Upstream engine code and metadata are copyright (C) 1993-1996 id Software,
# Inc., distributed under the DOOM Source Code License; the generated numeric
# table is derived metadata, not commercial WAD content or sprite art.
# -----------------------------------------------------------------------------

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from dataclasses import dataclass
from pathlib import Path


class GenError(Exception):
    pass


def strip_comments(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '"':
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == '"':
                    j += 1
                    break
                j += 1
            out.append(text[i:j])
            i = j
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] not in "\r\n":
                i += 1
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def split_top(text: str, sep: str = ",") -> list[str]:
    parts: list[str] = []
    start = 0
    depth = 0
    in_string = False
    i = 0
    while i < len(text):
        ch = text[i]
        if in_string:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                in_string = False
        elif ch == '"':
            in_string = True
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth < 0:
                raise GenError("unbalanced initializer delimiter")
        elif ch == sep and depth == 0:
            parts.append(text[start:i].strip())
            start = i + 1
        i += 1
    parts.append(text[start:].strip())
    return parts


def extract_initializer(text: str, pattern: str) -> str:
    """Return the interior of the first balanced brace list after a declaration."""
    m = re.search(pattern, text, re.S)
    if not m:
        raise GenError(f"initializer not found for pattern {pattern!r}")
    open_at = text.find("{", m.start())
    if open_at < 0:
        raise GenError("initializer opening brace not found")
    depth = 0
    in_string = False
    i = open_at
    while i < len(text):
        ch = text[i]
        if in_string:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                in_string = False
        elif ch == '"':
            in_string = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[open_at + 1:i]
        i += 1
    raise GenError("unterminated balanced initializer")


def extract_enum(text: str, name: str) -> dict[str, int]:
    m = re.search(r"typedef\s+enum\s*\{([^{}]*)\}\s*" + re.escape(name) + r"\s*;",
                  text, re.S)
    if not m:
        raise GenError(f"enum {name} not found")
    body = m.group(1)
    values: dict[str, int] = {}
    current = -1
    for raw in split_top(body):
        item = raw.strip()
        if not item:
            continue
        if "=" in item:
            key, expr = item.split("=", 1)
            key = key.strip()
            current = int(expr.strip(), 0)
        else:
            key = item
            current += 1
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key):
            raise GenError(f"unexpected enum entry {key!r}")
        values[key] = current
    return values


@dataclass(frozen=True)
class WeaponRow:
    weapon_id: int
    weapon_name: str
    ammo_name: str
    up_name: str
    down_name: str
    ready_name: str
    attack_name: str
    flash_name: str


@dataclass(frozen=True)
class StateRow:
    state_id: int
    state_name: str
    sprite_name: str
    frame_raw: int
    tics: int
    misc1: int
    misc2: int


@dataclass(frozen=True)
class Parsed:
    weapons: list[WeaponRow]
    states: list[StateRow]
    sprite_enum: dict[str, int]
    ammo_enum: dict[str, int]
    spr_names: list[str]


WEAPON_NAMES = [
    "fist",
    "pistol",
    "shotgun",
    "chaingun",
    "missile",
    "plasma",
    "bfg",
    "chainsaw",
    "supershotgun",
]


def parse_sprnames(info_c: str) -> list[str]:
    body = extract_initializer(info_c, r"char\s*\*\s*sprnames\s*\[")
    names: list[str] = []
    for item in split_top(body):
        item = item.strip()
        m = re.fullmatch(r'"([A-Za-z0-9_]{4})"', item)
        if not m:
            raise GenError(f"unexpected sprnames entry {item!r}")
        names.append(m.group(1))
    if not names:
        raise GenError("sprnames table is empty")
    return names


def parse_states(info_c: str, state_enum: dict[str, int]) -> list[StateRow]:
    body = extract_initializer(info_c, r"state_t\s+states\s*\[")
    rows: list[StateRow] = []
    for raw in split_top(body):
        item = raw.strip()
        if not item:
            continue
        m = re.fullmatch(
            r"\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,"
            r"\s*\{[^{}]*\}\s*,\s*([A-Za-z_][A-Za-z0-9_]*)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*\}",
            item)
        if not m:
            raise GenError(f"unexpected states initializer row: {item!r}")
        sprite_name, frame_raw, tics, _next_name, misc1, misc2 = m.groups()
        rows.append(StateRow(
            state_id=-1,
            state_name="",
            sprite_name=sprite_name,
            frame_raw=int(frame_raw, 0),
            tics=int(tics, 0),
            misc1=int(misc1, 0),
            misc2=int(misc2, 0),
        ))
    if "NUMSTATES" not in state_enum:
        raise GenError("NUMSTATES missing from statenum_t")
    if len(rows) != state_enum["NUMSTATES"]:
        raise GenError(f"states rows {len(rows)} != NUMSTATES {state_enum['NUMSTATES']}")
    result: list[StateRow] = []
    for name, idx in state_enum.items():
        if name == "NUMSTATES":
            continue
        row = rows[idx]
        result.append(StateRow(
            state_id=idx,
            state_name=name,
            sprite_name=row.sprite_name,
            frame_raw=row.frame_raw,
            tics=row.tics,
            misc1=row.misc1,
            misc2=row.misc2,
        ))
    return result


def parse_weaponinfo(d_items_c: str, weapon_enum: dict[str, int]) -> list[WeaponRow]:
    body = extract_initializer(d_items_c, r"weaponinfo_t\s+weaponinfo\s*\[")
    rows: list[WeaponRow] = []
    for raw in split_top(body):
        item = raw.strip()
        if not item:
            continue
        m = re.fullmatch(
            r"\{\s*(am_[A-Za-z0-9_]+)\s*,\s*(S_[A-Za-z0-9_]+)\s*,"
            r"\s*(S_[A-Za-z0-9_]+)\s*,\s*(S_[A-Za-z0-9_]+)\s*,"
            r"\s*(S_[A-Za-z0-9_]+)\s*,\s*(S_[A-Za-z0-9_]+)\s*\}",
            item)
        if not m:
            raise GenError(f"unexpected weaponinfo initializer row: {item!r}")
        ammo, up, down, ready, attack, flash = m.groups()
        rows.append(WeaponRow(
            weapon_id=len(rows),
            weapon_name=WEAPON_NAMES[len(rows)],
            ammo_name=ammo,
            up_name=up,
            down_name=down,
            ready_name=ready,
            attack_name=attack,
            flash_name=flash,
        ))
    expected = weapon_enum.get("NUMWEAPONS")
    if expected is None:
        raise GenError("NUMWEAPONS not found in weapontype_t")
    if len(rows) != expected:
        raise GenError(f"weaponinfo rows {len(rows)} != NUMWEAPONS {expected}")
    return rows


def pack_name(name: str, width: int) -> int:
    raw = name.encode("ascii")
    if len(raw) > width:
        raise GenError(f"name {name!r} does not fit {width} bytes")
    value = 0
    for i, byte in enumerate(raw):
        value |= byte << (i * 8)
    return value


def emit_pb(parsed: Parsed, provenance: str) -> str:
    sprite_index = parsed.sprite_enum
    referenced: dict[str, StateRow] = {}
    for weapon in parsed.weapons:
        for state_name in (weapon.up_name, weapon.down_name, weapon.ready_name,
                           weapon.attack_name, weapon.flash_name):
            if state_name == "S_NULL":
                continue
            for state in parsed.states:
                if state.state_name == state_name:
                    referenced[state_name] = state
                    break
            else:
                raise GenError(f"weapon state {state_name} is absent from states[]")
    states = sorted(referenced.values(), key=lambda s: s.state_id)

    lines: list[str] = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - GENERATED player-weapon visual table")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append(";")
    lines.append("; Derived from pinned Linux Doom 1.10 doomdef.h/d_items.c/d_items.h/")
    lines.append("; info.c/info.h. Upstream engine metadata is copyright (C) 1993-1996 by")
    lines.append("; id Software, Inc. under the DOOM Source Code License. This numeric table")
    lines.append("; contains no WAD payload, sprite art or action-function pointers.")
    lines.append("; " + provenance)
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_WEAPONVISUALDEFSDATA_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_WEAPONVISUALDEFSDATA_PBI = 1")
    lines.append("")
    lines.append(f"#WEAPONVIS_WeaponCount = {len(parsed.weapons)}")
    lines.append(f"#WEAPONVIS_StateCount = {len(states)}")
    lines.append("#WEAPONVIS_SourceStateCount = " + str(len(parsed.states)))
    lines.append("#WEAPONVIS_WeaponNameBytes = 16")
    lines.append("#WEAPONVIS_StateNameBytes = 24")
    lines.append("")
    lines.append("DataSection")
    lines.append("  WeaponVisualWeaponData:")
    for weapon in parsed.weapons:
        up = -1 if weapon.up_name == "S_NULL" else _state_id(parsed, weapon.up_name)
        down = -1 if weapon.down_name == "S_NULL" else _state_id(parsed, weapon.down_name)
        ready = -1 if weapon.ready_name == "S_NULL" else _state_id(parsed, weapon.ready_name)
        attack = -1 if weapon.attack_name == "S_NULL" else _state_id(parsed, weapon.attack_name)
        flash = -1 if weapon.flash_name == "S_NULL" else _state_id(parsed, weapon.flash_name)
        ultimate = 0 if weapon.weapon_id == 8 else 1
        lines.append("  ; " + str(weapon.weapon_id) + " " + weapon.weapon_name +
                     " ammo=" + weapon.ammo_name + " up=" + weapon.up_name +
                     " down=" + weapon.down_name + " ready=" + weapon.ready_name +
                     " attack=" + weapon.attack_name + " flash=" + weapon.flash_name)
        lines.append("  Data.l " + ",".join(str(v) for v in (
            weapon.weapon_id, parsed.ammo_enum[weapon.ammo_name], up, down, ready,
            attack, flash, ultimate)))
    lines.append("  WeaponVisualStateData:")
    for state in states:
        frame_index = state.frame_raw & 0x7FFF
        fullbright = 1 if (state.frame_raw & 0x8000) else 0
        lines.append("  ; " + str(state.state_id) + " " + state.state_name +
                     " sprite=" + state.sprite_name + " frame=" + str(state.frame_raw) +
                     " tics=" + str(state.tics))
        lines.append("  Data.l " + ",".join(str(v) for v in (
            state.state_id,
            sprite_index[state.sprite_name],
            pack_name(parsed.spr_names[sprite_index[state.sprite_name]], 4),
            state.frame_raw,
            frame_index,
            fullbright,
            state.tics,
            state.misc1,
            state.misc2)))
    lines.append("  WeaponVisualWeaponNames:")
    for weapon in parsed.weapons:
        values = [ord(c) for c in weapon.weapon_name]
        values += [0] * (16 - len(values))
        lines.append("  Data.b " + ",".join(str(v) for v in values))
    lines.append("  WeaponVisualStateNames:")
    for state in states:
        values = [ord(c) for c in state.state_name]
        values += [0] * (24 - len(values))
        lines.append("  Data.b " + ",".join(str(v) for v in values))
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    lines.append("")
    return "\n".join(lines)


def _state_id(parsed: Parsed, name: str) -> int:
    for state in parsed.states:
        if state.state_name == name:
            return state.state_id
    raise GenError(f"state {name} absent from statenum_t")


def parse_source(root: Path) -> Parsed:
    doomdef_h = strip_comments((root / "doomdef.h").read_text(encoding="latin-1"))
    d_items_h = strip_comments((root / "d_items.h").read_text(encoding="latin-1"))
    d_items_c = strip_comments((root / "d_items.c").read_text(encoding="latin-1"))
    info_h = strip_comments((root / "info.h").read_text(encoding="latin-1"))
    info_c = strip_comments((root / "info.c").read_text(encoding="latin-1"))

    weapon_enum = extract_enum(doomdef_h, "weapontype_t")
    ammo_enum = extract_enum(doomdef_h, "ammotype_t")
    state_enum = extract_enum(info_h, "statenum_t")
    sprite_enum = extract_enum(info_h, "spritenum_t")
    if len(sprite_enum) == 0:
        raise GenError("spritenum_t is empty")
    sprnames = parse_sprnames(info_c)
    if "NUMSPRITES" not in sprite_enum:
        raise GenError("NUMSPRITES missing from spritenum_t")
    if len(sprnames) != sprite_enum["NUMSPRITES"]:
        raise GenError(f"sprnames {len(sprnames)} != NUMSPRITES {sprite_enum['NUMSPRITES']}")

    if "NUMWEAPONS" not in weapon_enum:
        raise GenError("NUMWEAPONS missing from weapontype_t")
    if "am_noammo" not in ammo_enum:
        raise GenError("am_noammo missing from ammotype_t")

    if "weaponinfo" not in d_items_h:
        raise GenError("d_items.h lacks weaponinfo declaration")

    weapons = parse_weaponinfo(d_items_c, weapon_enum)
    states = parse_states(info_c, state_enum)

    # Validate the six source fields against the parsed enums and state table.
    for weapon in weapons:
        if weapon.ammo_name not in ammo_enum:
            raise GenError(f"weapon {weapon.weapon_name} has unknown ammo {weapon.ammo_name}")
        for state_name in (weapon.up_name, weapon.down_name, weapon.ready_name,
                           weapon.attack_name, weapon.flash_name):
            if state_name != "S_NULL" and state_name not in state_enum:
                raise GenError(f"weapon {weapon.weapon_name} references unknown state {state_name}")
    for state in states:
        if state.sprite_name not in sprite_enum:
            raise GenError(f"state {state.state_name} uses unknown sprite {state.sprite_name}")
        if state.frame_raw < 0 or state.frame_raw > 0xFFFF:
            raise GenError(f"state {state.state_name} frame is outside the 16-bit source mask")
    return Parsed(weapons=weapons, states=states, sprite_enum=sprite_enum,
                  ammo_enum=ammo_enum, spr_names=sprnames)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source-root", required=True)
    ap.add_argument("--output", required=True)
    args = ap.parse_args(argv)

    root = Path(args.source_root).resolve()
    out = Path(args.output).resolve()
    required = ("doomdef.h", "d_items.c", "d_items.h", "info.c", "info.h")
    missing = [name for name in required if not (root / name).is_file()]
    if missing:
        print(f"error: pinned source root lacks {', '.join(missing)}: {root}", file=sys.stderr)
        return 1
    try:
        parsed = parse_source(root)
    except GenError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    source_hashes = []
    for name in required:
        source_hashes.append(name + "=" +
                             hashlib.sha256((root / name).read_bytes()).hexdigest())
    provenance = "source-root=" + root.name + "; files=" + ",".join(required) + \
                 "; source-sha256=" + ";".join(source_hashes)
    text = emit_pb(parsed, provenance)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="ascii", newline="\n")
    digest = hashlib.sha256(text.encode("ascii")).hexdigest()
    referenced = set()
    for weapon in parsed.weapons:
        for state_name in (weapon.up_name, weapon.down_name, weapon.ready_name,
                           weapon.attack_name, weapon.flash_name):
            if state_name != "S_NULL":
                referenced.add(state_name)
    print(f"weapons={len(parsed.weapons)} referenced_states={len(referenced)} "
          f"source_states={len(parsed.states)} sha256={digest}")
    print(f"output={out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
