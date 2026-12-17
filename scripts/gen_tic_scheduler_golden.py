#!/usr/bin/env python3
"""Independent integer-only generator for the M5-01 tic scheduler fixture.

Copyright (C) 2026 DoomPB contributors
SPDX-License-Identifier: GPL-2.0-only

No DoomPB production module is imported and no DUT output is read. Only Python
arbitrary-precision integers and an explicit independent event sequence are
used. The rational scheduler oracle uses divmod(phase + delta * rate, F), which
is a different decomposition from the production quotient/remainder formula.
State fields follow the documented GameClock contract independently.
"""

import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXTURE = ROOT / "tests" / "fixtures" / "m5_tic_scheduler_golden.pbi"

MAX_I64 = 9223372036854775807
MAX_LEVELTIME = 2147483647
MAX_BATCH = 8
FNV_OFFSET = 14695981039346656037
FNV_PRIME = 1099511628211
MASK64 = (1 << 64) - 1

CONTROL_PAUSE_BEFORE = 1
CONTROL_LEVEL_RESET_AFTER = 2
CONTROL_REBASE_AFTER = 4


class ClockState:
    def __init__(self):
        self.game_tic = 0
        self.level_time = 0
        self.paused = 0
        self.picture_valid = 0
        self.picture_time = 0
        self.pending_parity = 0
        self.quit_pending = 0
        self.active = 0
        self.paused_total = 0
        self.level_active = 0
        self.level_paused = 0
        self.session_id = 1
        self.level_id = 1

    def request_pause(self):
        self.pending_parity ^= 1

    def step(self):
        assert self.quit_pending == 0
        new_paused = self.paused ^ self.pending_parity
        if new_paused:
            self.game_tic += 1
            self.paused_total += 1
            self.level_paused += 1
            self.paused = 1
            self.pending_parity = 0
            return
        if self.level_time >= MAX_LEVELTIME:
            raise AssertionError("fixture would overflow leveltime")
        old_level = self.level_time
        self.game_tic += 1
        self.active += 1
        self.level_active += 1
        self.paused = 0
        self.pending_parity = 0
        self.picture_valid = 1
        self.picture_time = old_level
        self.level_time = old_level + 1

    def level_reset(self):
        self.level_time = 0
        self.picture_valid = 0
        self.picture_time = 0
        self.paused = 0
        self.pending_parity = 0
        self.level_active = 0
        self.level_paused = 0
        self.level_id += 1

    def canonical_hash(self):
        hash_value = FNV_OFFSET
        fields = [
            (self.game_tic, 8),
            (self.level_time, 4),
            (self.paused, 4),
            (self.picture_valid, 4),
            (self.picture_time, 4),
            (self.pending_parity, 4),
            (self.quit_pending, 4),
            (self.active, 8),
            (self.paused_total, 8),
            (self.level_active, 8),
            (self.level_paused, 8),
            (self.session_id, 8),
            (self.level_id, 8),
        ]
        for value, width in fields:
            unsigned = value & MASK64
            for i in range(width):
                byte = (unsigned >> (i * 8)) & 0xFF
                hash_value ^= byte
                hash_value = (hash_value * FNV_PRIME) & MASK64
        if hash_value >= (1 << 63):
            hash_value -= 1 << 64
        return hash_value


class ScenarioResult:
    def __init__(self, name, rate, frequency, start_counter, target):
        self.name = name
        self.rate = rate
        self.frequency = frequency
        self.start_counter = start_counter
        self.target = target
        self.rows = []


def run_scenario(name, rate, frequency, start_counter, target, deltas, controls=None):
    """deltas[0] is the baseline (must be 0); subsequent deltas are sample gaps.

    controls maps row index -> dict with pause_before, reset_after, rebase_delta.
    """
    assert deltas[0] == 0
    assert 1 <= rate <= 1000
    assert rate <= frequency <= 10**12
    controls = controls or {}
    clock = ClockState()
    has_baseline = False
    last_counter = 0
    phase = 0
    raw_total = 0
    admitted_total = 0
    dropped_total = 0
    pump_count = 0
    drop_events = 0
    max_admitted = 0
    rebase_count = 0
    result = ScenarioResult(name, rate, frequency, start_counter, target)

    counter = start_counter
    for row_index, delta in enumerate(deltas):
        if row_index > 0:
            counter += delta
        control = controls.get(row_index, {})
        control_bits = 0
        if control.get("pause_before", 0):
            control_bits |= CONTROL_PAUSE_BEFORE
        if control.get("reset_after", 0):
            control_bits |= CONTROL_LEVEL_RESET_AFTER
        rebase_counter = 0
        if "rebase_delta" in control:
            control_bits |= CONTROL_REBASE_AFTER
            rebase_counter = counter + control["rebase_delta"]

        assert counter >= 0 and counter <= MAX_I64
        if not has_baseline:
            has_baseline = True
            last_counter = counter
            phase_before = 0
            phase_after = 0
            due = 0
            admitted = 0
            dropped = 0
            baseline = 1
            pump_count += 1
        else:
            assert counter >= last_counter
            gap = counter - last_counter
            phase_before = phase
            u = phase + gap * rate
            raw_due, new_phase = divmod(u, frequency)
            due = raw_due
            admitted = min(raw_due, MAX_BATCH)
            dropped = raw_due - admitted
            phase = new_phase
            phase_after = phase
            raw_total += raw_due
            admitted_total += admitted
            dropped_total += dropped
            pump_count += 1
            if dropped > 0:
                drop_events += 1
            if admitted > max_admitted:
                max_admitted = admitted
            last_counter = counter
            baseline = 0
        assert 0 <= phase < frequency

        if control_bits & CONTROL_PAUSE_BEFORE:
            clock.request_pause()

        remaining = target - clock.game_tic
        if remaining < 0:
            remaining = 0
        executed = min(admitted, remaining)
        terminal_unused = admitted - executed
        for _ in range(executed):
            clock.step()

        if control_bits & CONTROL_LEVEL_RESET_AFTER:
            clock.level_reset()
        if control_bits & CONTROL_REBASE_AFTER:
            assert rebase_counter >= 0 and rebase_counter <= MAX_I64
            last_counter = rebase_counter
            phase = 0
            phase_after = 0
            rebase_count += 1

        result.rows.append(
            {
                "counter": counter,
                "due": due,
                "admitted": admitted,
                "dropped": dropped,
                "phase": phase_after,
                "executed": executed,
                "terminal_unused": terminal_unused,
                "game_tic": clock.game_tic,
                "level_time": clock.level_time,
                "paused": clock.paused,
                "picture_valid": clock.picture_valid,
                "picture_time": clock.picture_time,
                "control": control_bits,
                "rebase_counter": rebase_counter,
                "state_hash": clock.canonical_hash(),
                "raw_total": raw_total,
                "admitted_total": admitted_total,
                "dropped_total": dropped_total,
                "drop_events": drop_events,
                "pump_count": pump_count,
                "max_admitted": max_admitted,
                "rebase_count": rebase_count,
                "baseline": baseline,
                "phase_before": phase_before,
            }
        )
        # Continue subsequent samples from the rebased counter if requested.
        if control_bits & CONTROL_REBASE_AFTER:
            counter = rebase_counter
    return result


def emit_q(name, values, per_line=8):
    # Emit unsigned two's-complement 64-bit hex bit patterns. Decimal 64-bit
    # literals with certain digit sequences hit a PureBasic 6.41 Data.q parser
    # overflow diagnostic; hex expresses the exact bit pattern unambiguously.
    parts = [f"{name}:"]
    for start in range(0, len(values), per_line):
        chunk = values[start : start + per_line]
        encoded = [f"${v & MASK64:016X}" for v in chunk]
        parts.append("  Data.q " + ", ".join(encoded))
    return "\n".join(parts) + "\n"


def emit_l(name, values, per_line=16):
    parts = [f"{name}:"]
    for start in range(0, len(values), per_line):
        chunk = values[start : start + per_line]
        parts.append("  Data.l " + ", ".join(str(v) for v in chunk))
    return "\n".join(parts) + "\n"


def main():
    scenarios = []

    # S0: first-boundary -1/0/+1 and nonintegral carry at 10 MHz.
    scenarios.append(
        run_scenario(
            "boundary_10mhz",
            35,
            10_000_000,
            123_456_789,
            10,
            [0, 285_714, 1, 1, 285_714, 1, 0, 285_715, 10_000_000],
        )
    )

    # S1/S2/S3: identical 1 second total duration, three pump partitions.
    scenarios.append(
        run_scenario(
            "partition_30hz",
            35,
            36_000_000,
            1_000_000_000,
            35,
            [0] + [1_200_000] * 30,
        )
    )
    scenarios.append(
        run_scenario(
            "partition_60hz",
            35,
            36_000_000,
            1_000_000_000,
            35,
            [0] + [600_000] * 60,
        )
    )
    irregular_cycle = [
        100_000,
        250_000,
        750_000,
        1_500_000,
        500_000,
        300_000,
        200_000,
        900_000,
        400_000,
        1_200_000,
        600_000,
        5_300_000,
    ]
    assert sum(irregular_cycle) == 12_000_000
    irregular_deltas = [0] + irregular_cycle * 3
    assert sum(irregular_deltas) == 36_000_000
    scenarios.append(
        run_scenario(
            "partition_irregular",
            35,
            36_000_000,
            1_000_000_000,
            35,
            irregular_deltas,
        )
    )

    # S4: large epoch near INT64_MAX with small deltas.
    start_large = MAX_I64 - 1_000_000
    scenarios.append(
        run_scenario(
            "large_epoch",
            35,
            10_000_000,
            start_large,
            6,
            [0, 285_714, 285_715, 1, 100, 0, 285_715],
        )
    )

    # S5: 1 s stall (35 due -> 8 admitted + 27 dropped), no backlog, phase kept.
    scenarios.append(
        run_scenario(
            "stall_drop",
            35,
            10_000_000,
            1000,
            11,
            [0, 10_000_000, 285_715, 285_714, 285_715],
        )
    )

    # S6: raw cap + terminal limit in the same pump (35 = 3 + 27 + 5).
    scenarios.append(
        run_scenario(
            "terminal_and_drop",
            35,
            10_000_000,
            5000,
            3,
            [0, 10_000_000],
        )
    )

    # S7: pause/resume + level reset + explicit scheduler rebase.
    controls = {
        2: {"pause_before": 1},
        4: {"pause_before": 1},
        6: {"reset_after": 1},
        8: {"rebase_delta": 5_000_000},
        10: {"pause_before": 1},
        11: {"pause_before": 1},
    }
    scenarios.append(
        run_scenario(
            "pause_reset_rebase",
            35,
            10_000_000,
            2000,
            12,
            [0] + [285_715] * 12,
            controls=controls,
        )
    )

    # S8: small legal frequency F=35 exact second.
    scenarios.append(
        run_scenario(
            "small_frequency",
            35,
            35,
            50,
            12,
            [0, 34, 1, 1, 35],
        )
    )

    # S9: nonintegral frequency F=1,000,003 with arbitrary epoch.
    scenarios.append(
        run_scenario(
            "nonintegral_frequency",
            35,
            1_000_003,
            5_000_000,
            40,
            [0] + [28_572 if i % 3 else 28_571 for i in range(40)],
        )
    )

    # S10: zero deltas preserve phase and emit no tics.
    scenarios.append(
        run_scenario(
            "zero_delta",
            35,
            10_000_000,
            777,
            3,
            [0, 285_715, 0, 0, 0, 1, 0],
        )
    )

    total_rows = sum(len(s.rows) for s in scenarios)
    lines = [
        "; -----------------------------------------------------------------------------",
        "; DoomPB - generated M5-01 tic scheduler golden fixture",
        "; Copyright (C) 2026 DoomPB contributors",
        "; SPDX-License-Identifier: GPL-2.0-only",
        ";",
        "; GENERATED FILE - do not edit by hand.",
        "; Generator: scripts/gen_tic_scheduler_golden.py",
        "; Integer-only independent oracle: divmod(phase + delta*rate, frequency),",
        "; max batch 8, exact pre-increment picture handoff, pause parity, level reset",
        "; and explicit rebase. Numeric fixture only; no commercial data.",
        "; -----------------------------------------------------------------------------",
        "",
        "CompilerIf Defined(DOOMPB_M5TICSGOLD_PBI, #PB_Constant) = 0",
        "",
        "#DOOMPB_M5TICSGOLD_PBI = 1",
        "",
        f"#TICGOLD_ScenarioCount = {len(scenarios)}",
        f"#TICGOLD_RowCount = {total_rows}",
        "",
        "DataSection",
        emit_l("TICGOLD_ScenarioRate", [s.rate for s in scenarios]),
        emit_q("TICGOLD_ScenarioFrequency", [s.frequency for s in scenarios]),
        emit_q("TICGOLD_ScenarioStartCounter", [s.start_counter for s in scenarios]),
        emit_q("TICGOLD_ScenarioTarget", [s.target for s in scenarios]),
    ]
    row_start = 0
    starts = []
    counts = []
    for s in scenarios:
        starts.append(row_start)
        counts.append(len(s.rows))
        row_start += len(s.rows)
    lines.append(emit_l("TICGOLD_ScenarioRowStart", starts))
    lines.append(emit_l("TICGOLD_ScenarioRowCount", counts))

    flat_rows = [row for s in scenarios for row in s.rows]
    lines.append(emit_q("TICGOLD_Counter", [r["counter"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_Due", [r["due"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_Admitted", [r["admitted"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_Dropped", [r["dropped"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_Phase", [r["phase"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_Executed", [r["executed"] for r in flat_rows]))
    lines.append(
        emit_q("TICGOLD_TerminalUnused", [r["terminal_unused"] for r in flat_rows])
    )
    lines.append(emit_l("TICGOLD_GameTic", [r["game_tic"] for r in flat_rows]))
    lines.append(emit_l("TICGOLD_LevelTime", [r["level_time"] for r in flat_rows]))
    lines.append(emit_l("TICGOLD_Paused", [r["paused"] for r in flat_rows]))
    lines.append(emit_l("TICGOLD_PictureValid", [r["picture_valid"] for r in flat_rows]))
    lines.append(emit_l("TICGOLD_PictureTime", [r["picture_time"] for r in flat_rows]))
    lines.append(emit_l("TICGOLD_Control", [r["control"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_RebaseCounter", [r["rebase_counter"] for r in flat_rows]))
    lines.append(emit_q("TICGOLD_StateHash", [r["state_hash"] for r in flat_rows]))
    lines.append("EndDataSection")
    lines.append("")
    lines.append("CompilerEndIf")
    text = "\n".join(lines) + "\n"
    FIXTURE.write_bytes(text.encode("ascii"))
    digest = hashlib.sha256(text.encode("ascii")).hexdigest()
    print(
        f"wrote {FIXTURE.relative_to(ROOT)}: scenarios={len(scenarios)} "
        f"rows={total_rows} sha256={digest}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
