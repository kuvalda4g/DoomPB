#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# DoomPB - reproducible source-derived static thing visual table generator
# Copyright (C) 2026 DoomPB contributors
# SPDX-License-Identifier: GPL-2.0-only
#
# Parses the pinned Linux Doom 1.10 info.h/info.c plus p_mobj.h/p_pspr.h and
# writes a compact PureBasic table for map-placeable things.  The generator is
# intentionally a small C-initializer reader: it does not use eval(), does not
# guess entity numbers, and fails on unknown syntax or inconsistent metadata.
#
# Upstream engine code and metadata are copyright (C) 1993-1996 id Software,
# Inc., distributed under the DOOM Source Code License; this generated numeric
# table is derived metadata, not commercial WAD content.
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
    out = []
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
    parts = []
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
    # The body itself cannot contain braces; this prevents a non-greedy match
    # from crossing an earlier enum into the requested one.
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


def extract_defines(text: str, names: list[str],
                    symbols: dict[str, int] | None = None) -> dict[str, int]:
    result: dict[str, int] = {}
    for name in names:
        m = re.search(r"^\s*#\s*define\s+" + re.escape(name) + r"\s+([^\r\n]+)",
                      text, re.M)
        if m:
            raw = m.group(1).strip()
            if symbols is None:
                if re.fullmatch(r"0[xX][0-9A-Fa-f]+|\d+", raw):
                    result[name] = int(raw, 0)
                else:
                    raise GenError(f"#define {name} needs an expression context: {raw!r}")
            else:
                result[name] = eval_expr(raw, {**symbols, **result})
    return result


class Expr:
    """Tiny integer expression parser with identifiers and C operators."""

    TOKEN = re.compile(r"\s*(0[xX][0-9A-Fa-f]+|\d+|[A-Za-z_][A-Za-z0-9_]*|<<|>>|[()+\-*/|&~])")

    def __init__(self, text: str, symbols: dict[str, int]):
        self.tokens: list[str] = []
        self.pos = 0
        self.symbols = symbols
        i = 0
        while i < len(text):
            m = self.TOKEN.match(text, i)
            if not m:
                raise GenError(f"unknown expression token near {text[i:i + 24]!r}")
            tok = m.group(1)
            self.tokens.append(tok)
            i = m.end()
        while i < len(text) and text[i].isspace():
            i += 1
        if i != len(text):
            raise GenError(f"unconsumed expression text {text[i:]!r}")

    def peek(self) -> str | None:
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def take(self, expected: str | None = None) -> str:
        if self.pos >= len(self.tokens):
            raise GenError("unexpected end of expression")
        tok = self.tokens[self.pos]
        if expected is not None and tok != expected:
            raise GenError(f"expected {expected!r}, found {tok!r}")
        self.pos += 1
        return tok

    def parse(self) -> int:
        value = self.parse_or()
        if self.peek() is not None:
            raise GenError(f"trailing expression token {self.peek()!r}")
        return value

    def parse_or(self) -> int:
        v = self.parse_and()
        while self.peek() == "|":
            self.take()
            v |= self.parse_and()
        return v

    def parse_and(self) -> int:
        v = self.parse_shift()
        while self.peek() == "&":
            self.take()
            v &= self.parse_shift()
        return v

    def parse_shift(self) -> int:
        v = self.parse_add()
        while self.peek() in ("<<", ">>"):
            op = self.take()
            rhs = self.parse_add()
            v = v << rhs if op == "<<" else v >> rhs
        return v

    def parse_add(self) -> int:
        v = self.parse_mul()
        while self.peek() in ("+", "-"):
            op = self.take()
            rhs = self.parse_mul()
            v = v + rhs if op == "+" else v - rhs
        return v

    def parse_mul(self) -> int:
        v = self.parse_unary()
        while self.peek() in ("*", "/"):
            op = self.take()
            rhs = self.parse_unary()
            if op == "*":
                v *= rhs
            else:
                if rhs == 0:
                    raise GenError("division by zero in source expression")
                # C truncates toward zero.
                q = abs(v) // abs(rhs)
                v = q if (v < 0) == (rhs < 0) else -q
        return v

    def parse_unary(self) -> int:
        tok = self.peek()
        if tok in ("+", "-", "~"):
            self.take()
            v = self.parse_unary()
            if tok == "-":
                return -v
            if tok == "~":
                return ~v
            return v
        return self.parse_primary()

    def parse_primary(self) -> int:
        tok = self.take()
        if tok == "(":
            v = self.parse_or()
            self.take(")")
            return v
        if re.fullmatch(r"0[xX][0-9A-Fa-f]+|\d+", tok):
            return int(tok, 0)
        if tok in self.symbols:
            return self.symbols[tok]
        raise GenError(f"unknown identifier in source expression: {tok!r}")


def eval_expr(text: str, symbols: dict[str, int]) -> int:
    return Expr(text.strip(), symbols).parse()


@dataclass(frozen=True)
class State:
    index: int
    name: str
    sprite: int
    frame: int
    tics: int
    nextstate: int


@dataclass(frozen=True)
class Mobj:
    index: int
    name: str
    doomednum: int
    spawnstate: int
    radius: int
    height: int
    flags: int


@dataclass(frozen=True)
class Row:
    doomednum: int
    mobj_type: int
    mobj_name: str
    sprite_index: int
    sprite_name: str
    spawn_state: int
    spawn_state_name: str
    frame_raw: int
    frame_index: int
    fullbright: int
    flags: int
    height: int
    radius: int


def pack_name(name: str) -> int:
    raw = name.encode("ascii")
    if len(raw) != 4:
        raise GenError(f"sprite name {name!r} is not four ASCII characters")
    return raw[0] | (raw[1] << 8) | (raw[2] << 16) | (raw[3] << 24)


def parse_source(root: Path) -> tuple[list[Row], dict[str, int]]:
    info_h = strip_comments((root / "info.h").read_text(encoding="latin-1"))
    info_c = strip_comments((root / "info.c").read_text(encoding="latin-1"))
    p_mobj_h = strip_comments((root / "p_mobj.h").read_text(encoding="latin-1"))
    p_pspr_h = strip_comments((root / "p_pspr.h").read_text(encoding="latin-1"))
    m_fixed_h = strip_comments((root / "m_fixed.h").read_text(encoding="latin-1"))

    sprites = extract_enum(info_h, "spritenum_t")
    states_enum = extract_enum(info_h, "statenum_t")
    mobj_enum = extract_enum(info_h, "mobjtype_t")
    symbols = dict(sprites)
    symbols.update(states_enum)
    symbols.update(mobj_enum)
    symbols.update(extract_defines(m_fixed_h, ["FRACBITS"]))
    symbols.update(extract_defines(m_fixed_h, ["FRACUNIT"], symbols))
    symbols.update(extract_defines(p_pspr_h, ["FF_FULLBRIGHT", "FF_FRAMEMASK"], symbols))
    # p_mobj.h defines MF_* inside an enum.
    symbols.update(extract_enum(p_mobj_h, "mobjflag_t") if re.search(
        r"typedef\s+enum\s*\{.*?MF_SPECIAL.*?\}\s*mobjflag_t", p_mobj_h, re.S)
        else {})
    if "MF_SPECIAL" not in symbols:
        raise GenError("MF_* flag enum did not parse from p_mobj.h")
    # Some C files use plain unsigned hex constants for the same names.
    if "FF_FULLBRIGHT" not in symbols or symbols["FF_FULLBRIGHT"] != 0x8000:
        raise GenError("FF_FULLBRIGHT is not the expected 0x8000")
    if "FF_FRAMEMASK" not in symbols or symbols["FF_FRAMEMASK"] != 0x7FFF:
        raise GenError("FF_FRAMEMASK is not the expected 0x7FFF")
    fracunit = symbols["FRACUNIT"]

    # sprnames[] is the canonical sprite-id string list.
    arr = extract_initializer(info_c, r"sprnames\s*\[\s*NUMSPRITES\s*\]\s*=\s*\{(.*?)\}\s*;")
    sprnames = [s.strip().strip('"') for s in split_top(arr)]
    if len(sprnames) != sprites.get("NUMSPRITES"):
        raise GenError(f"sprnames count {len(sprnames)} != NUMSPRITES {sprites.get('NUMSPRITES')}")
    for i, name in enumerate(sprnames):
        if not re.fullmatch(r"[A-Za-z0-9_]{4}", name):
            raise GenError(f"sprnames[{i}] is not a four-character sprite id: {name!r}")

    states_body = extract_initializer(info_c, r"states\s*\[\s*NUMSTATES\s*\]\s*=\s*\{(.*?)\}\s*;")
    state_entries = []
    depth = 0
    start = None
    for i, ch in enumerate(states_body):
        if ch == "{":
            if depth == 0:
                start = i + 1
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0 and start is not None:
                state_entries.append(states_body[start:i])
                start = None
    if len(state_entries) != states_enum.get("NUMSTATES"):
        raise GenError(f"states count {len(state_entries)} != NUMSTATES {states_enum.get('NUMSTATES')}")
    names_by_state_value = {v: k for k, v in states_enum.items()}
    states: dict[int, State] = {}
    for idx, entry in enumerate(state_entries):
        fields = split_top(entry)
        if len(fields) != 7:
            raise GenError(f"state {idx} has {len(fields)} fields, expected 7")
        if fields[3].strip() != "{NULL}" and not fields[3].strip().startswith("{"):
            raise GenError(f"state {idx} action field is not a brace item: {fields[3]!r}")
        name = names_by_state_value.get(idx)
        if name is None or states_enum[name] != idx:
            raise GenError(f"state enum name for index {idx} is missing/ambiguous")
        states[idx] = State(
            index=idx,
            name=name,
            sprite=eval_expr(fields[0], symbols),
            frame=eval_expr(fields[1], symbols),
            tics=eval_expr(fields[2], symbols),
            nextstate=eval_expr(fields[4], symbols),
        )

    mobj_body = extract_initializer(info_c, r"mobjinfo\s*\[\s*NUMMOBJTYPES\s*\]\s*=\s*\{(.*?)\}\s*;")
    mobj_entries = []
    depth = 0
    start = None
    for i, ch in enumerate(mobj_body):
        if ch == "{":
            if depth == 0:
                start = i + 1
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0 and start is not None:
                mobj_entries.append(mobj_body[start:i])
                start = None
    if len(mobj_entries) != mobj_enum.get("NUMMOBJTYPES"):
        raise GenError(f"mobjinfo count {len(mobj_entries)} != NUMMOBJTYPES {mobj_enum.get('NUMMOBJTYPES')}")
    names_by_mobj = {v: k for k, v in mobj_enum.items()}
    mobjs: dict[int, Mobj] = {}
    for idx, entry in enumerate(mobj_entries):
        fields = split_top(entry)
        if len(fields) != 23:
            raise GenError(f"mobjinfo {idx} has {len(fields)} fields, expected 23")
        name = names_by_mobj.get(idx)
        if name is None:
            raise GenError(f"mobjtype enum name for index {idx} is missing")
        mobjs[idx] = Mobj(
            index=idx,
            name=name,
            doomednum=eval_expr(fields[0], symbols),
            spawnstate=eval_expr(fields[1], symbols),
            radius=eval_expr(fields[16], symbols),
            height=eval_expr(fields[17], symbols),
            flags=eval_expr(fields[21], symbols),
        )

    rows: list[Row] = []
    for idx in range(mobj_enum["NUMMOBJTYPES"]):
        info = mobjs[idx]
        if info.doomednum < 0:
            continue
        if info.doomednum > 32767:
            raise GenError(f"{info.name} doomednum {info.doomednum} is outside signed short")
        st = states.get(info.spawnstate)
        if st is None:
            raise GenError(f"{info.name} spawnstate {info.spawnstate} is missing")
        sprite_name = sprnames[st.sprite]
        if info.height <= 0 or info.height > 0x7FFFFFFF:
            raise GenError(f"{info.name} has invalid fixed height {info.height}")
        if info.radius < 0 or info.radius > 0x7FFFFFFF:
            raise GenError(f"{info.name} has invalid fixed radius {info.radius}")
        frame_raw = st.frame
        frame_index = frame_raw & symbols["FF_FRAMEMASK"]
        fullbright = 1 if (frame_raw & symbols["FF_FULLBRIGHT"]) else 0
        if frame_index < 0 or frame_index > 28:
            raise GenError(f"{info.name} spawn frame {frame_index} is outside 0..28")
        rows.append(Row(
            doomednum=info.doomednum,
            mobj_type=idx,
            mobj_name=info.name,
            sprite_index=st.sprite,
            sprite_name=sprite_name,
            spawn_state=info.spawnstate,
            spawn_state_name=st.name,
            frame_raw=frame_raw,
            frame_index=frame_index,
            fullbright=fullbright,
            flags=info.flags,
            height=info.height,
            radius=info.radius,
        ))
    if not rows:
        raise GenError("no map-placeable mobjinfo entries were found")
    return rows, symbols


def emit_pb(rows: list[Row], symbols: dict[str, int], provenance: str) -> str:
    lines: list[str] = []
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("; DoomPB - GENERATED map-placeable thing visual table")
    lines.append("; Copyright (C) 2026 DoomPB contributors")
    lines.append("; SPDX-License-Identifier: GPL-2.0-only")
    lines.append(";")
    lines.append("; Generated by scripts/gen_thing_visual_defs.py. DO NOT EDIT BY HAND.")
    lines.append("; " + provenance)
    lines.append(";")
    lines.append("; Derived metadata from id Software Linux Doom 1.10 info.c/info.h")
    lines.append("; (copyright (C) 1993-1996 by id Software, Inc., DOOM Source Code")
    lines.append("; License). This numeric table contains no WAD/sprite art bytes.")
    lines.append("; -----------------------------------------------------------------------------")
    lines.append("")
    lines.append("CompilerIf Defined(DOOMPB_THINGVISUALDEFSDATA_PBI, #PB_Constant) = 0")
    lines.append("")
    lines.append("#DOOMPB_THINGVISUALDEFSDATA_PBI = 1")
    lines.append("")
    lines.append("#THINGVIS_DefCount = " + str(len(rows)))
    lines.append("#THINGVIS_SpriteIdCount = " + str(symbols.get("NUMSPRITES", 0)))
    lines.append("#THINGVIS_FullbrightFlag = $8000")
    lines.append("#THINGVIS_FrameMask = $7FFF")
    lines.append("#THINGVIS_MF_SPAWNCEILING = $100")
    lines.append("#THINGVIS_MF_NOSECTOR = $8")
    lines.append("#THINGVIS_MF_SHADOW = $40000")
    lines.append("#THINGVIS_MF_TRANSLATION = $C000000")
    lines.append("#THINGVIS_MF_COUNTKILL = $400000")
    lines.append("#THINGVIS_MF_SPECIAL = $1")
    lines.append("#THINGVIS_MF_CORPSE = $100000")
    lines.append("")
    lines.append("; Record fields: DoomedNum, MobjType, SpriteIndex, SpriteChars,")
    lines.append("; SpawnState, FrameRaw, FrameIndex, Fullbright, Flags, HeightFixed, RadiusFixed.")
    lines.append("DataSection")
    lines.append("  ThingVisualDefData:")
    for row in rows:
        packed = pack_name(row.sprite_name)
        lines.append("  ; " + row.mobj_name + " -> " + row.spawn_state_name +
                     " sprite " + row.sprite_name +
                     " frame " + str(row.frame_index) +
                     (" FULLBRIGHT" if row.fullbright else ""))
        lines.append("  Data.l " + ", ".join(str(x) for x in [
            row.doomednum, row.mobj_type, row.sprite_index, packed,
            row.spawn_state, row.frame_raw, row.frame_index, row.fullbright,
            row.flags, row.height, row.radius,
        ]))
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    lines.append("")
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source-root", required=True)
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    root = Path(args.source_root).resolve()
    out = Path(args.output).resolve()
    if not (root / "info.c").is_file() or not (root / "info.h").is_file():
        print(f"error: pinned source root lacks info.c/info.h: {root}", file=sys.stderr)
        return 1
    try:
        rows, symbols = parse_source(root)
    except GenError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    provenance = "source-root=" + root.name + "; files=info.c,info.h,p_mobj.h,p_pspr.h,m_fixed.h"
    text = emit_pb(rows, symbols, provenance)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="ascii", newline="\n")
    digest = hashlib.sha256(text.encode("ascii")).hexdigest()
    print(f"rows={len(rows)} sha256={digest}")
    print(f"output={out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
