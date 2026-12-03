# M4-03a open tasks — pre-existing plane/visibility defects and clamp backlog

Status: **RESOLVED IN WORKING TREE / AWAITING OWNER ACCEPTANCE (2026-12-03)**.
M4-03a was explicitly authorized by the owner and implemented without a
commit/tag/push. The four confirmed defects are fixed, the live-vs-stale clip
chronology is corrected, the E1M6 clamps are independently classified, and a
permanent 288-scenario owner sweep passes. M4-04 remains blocked until the owner
accepts and commits M4-03/M4-03a.

## 0. Outcome summary

- D1 E3M2 h0: PASS — checked offscreen logical clip domain; offscreen bands are
  suppressed/counted, not rejected or fabricated.
- D2 E4M3 h0, D3 E4M3 $20000000, D4 E4M8 $60000000: PASS — closed-door tiers are
  the only permitted source-ordered plane-over-wall overwrite; 3/4/1 pixels
  respectively. Ordinary overlaps remain fatal.
- E4M7 map load: PASS — genuine trailing garbage after a '-' sidedef sentinel is
  ignored as vanilla does.
- E1M6 default view: 40 out-of-post samples all belong to the same direct-post
  `&127` padding class; bounded clamp retained and counted. Heading 0 has 0.
- Permanent owner sweep: 36 maps x 8 headings = 288/288 successful, deterministic.
- Audited source overlaps: E4M3 h0 x87/y119-121 (3), E4M3 $20000000
  x219-220/y119-120 (4), E4M8 $60000000 x44/y109 (1); each is a closed-door
  top tier overwritten by the same span's markfloor plane via `R_DrawPlanes`.
- Sweep clip values min=-4/max=200 (633,978 observations); maxima spans 210,
  visplanes 69, drawsegs 210, opening cells 1,763, drawseg bytes 33,844.
- GUI full client-RGB vs software nearest RGBA comparison: **NOT RUN**.
- No version change, no M4-04 work, no commit/tag/push.

## 1. Confirmed pre-existing defects (historical baseline)

All four reproduced on the clean M4-02 commit `48e4ace` as well as on the
accepted M4-03 baseline HEAD `92cf057`, with the same camera, subsector/sector
and messages. Reproduction harness was the ignored local
`build/m4_audit_diag.pb`; cameras below are unchanged by the fix.

```powershell
.\build\m4_audit_diag.exe "data/DOOM.WAD" <ExMy> <heading_raw>
```

The harness derives the player-one start view, then overrides
`view\Camera\Heading` with the raw BAM value. Default heading `2147483648`
(`$80000000`) renders all three maps successfully; these failures require the
overrides below.

### D1 — E3M2 ceiling clip outside -1..200

- Map: `E3M2`
- Camera fixed X/Y/Z: `142606336 / -18874368 / 2686976`
- Heading raw: `0` (`$00000000`)
- Subsector / sector: `213 / 60`
- Reproduce: `.\build\m4_audit_diag.exe "data/DOOM.WAD" E3M2 0`
- Chain: `PlaneRenderFrame` -> `WallVisibilityBuild` (`WallVisibility.pbi`,
  span 8, seg 594) -> `PlaneFillSpan` (`PlaneFill.pbi`) ->
  `PlaneMarkCeilingBand` (`Planes.pbi`).
- Exact message:
  `PlaneRenderFrame online visibility+plane chronology failed: Plane chronology span 8 dry fill failed at seg 594: Plane fill span: ceiling band mark failed at x=54: Plane ceiling mark clip value is outside -1..200.`

### D2 — E4M3 wall coverage overlap (heading 0)

- Map: `E4M3`
- Camera fixed X/Y/Z: `20971520 / 23068672 / 14745600`
- Heading raw: `0` (`$00000000`)
- Subsector / sector: `241 / 61`
- Reproduce: `.\build\m4_audit_diag.exe "data/DOOM.WAD" E4M3 0`
- Chain: `PlaneRenderFrame` -> `PlaneDrawPlanes` (`PlaneDraw.pbi`) ->
  `PlaneDrawOneSpan` (`PlaneDraw.pbi`).
- Exact message:
  `PlaneRenderFrame plane drawing failed: PlaneDrawPlanes: MakeSpans/row draw failed at x=88: Plane span draw: explicit wall coverage overlap at x=87, y=119.`

### D3 — E4M3 wall coverage overlap (heading $20000000)

- Map: `E4M3`
- Camera fixed X/Y/Z: `20971520 / 23068672 / 14745600`
- Heading raw: `536870912` (`$20000000`)
- Subsector / sector: `241 / 61`
- Reproduce: `.\build\m4_audit_diag.exe "data/DOOM.WAD" E4M3 536870912`
- Chain: `PlaneRenderFrame` -> `PlaneDrawPlanes` -> `PlaneDrawOneSpan`.
- Exact message:
  `PlaneRenderFrame plane drawing failed: PlaneDrawPlanes: MakeSpans/row draw failed at x=221: Plane span draw: explicit wall coverage overlap at x=219, y=119.`

### D4 — E4M8 wall coverage overlap

- Map: `E4M8`
- Camera fixed X/Y/Z: `14680064 / 2097152 / 2686976`
- Heading raw: `1610612736` (`$60000000`)
- Subsector / sector: `0 / 0`
- Reproduce: `.\build\m4_audit_diag.exe "data/DOOM.WAD" E4M8 1610612736`
- Chain: `PlaneRenderFrame` -> `PlaneDrawPlanes` -> `PlaneDrawOneSpan`.
- Exact message:
  `PlaneRenderFrame plane drawing failed: PlaneDrawPlanes: MakeSpans/row draw failed at x=49: Plane span draw: explicit wall coverage overlap at x=44, y=109.`

## 2. E1M6 masked out-of-post clamp backlog

The default E1M6 `--show-masked` player-start view reports **40 out-of-post
clamp occurrences** (`out-of-post samples 40`) with:

- 3 masked records / 91 columns / 2,668 masked pixels;
- masked cache direct/fallback textures `1/0`, columns `64/0`, fallback runs `0`;
- clipped/clamped/offscreen `0/0/0`;
- base/final hashes `91E87EFAAA57F8EB` / `023A6F51F79CE722`;
- outside-overlay differences `0`.

This is a bounded safety clamp in direct raw-PATCH `&127` sampling, not a crash
or overlay leak. The DI04 heading-0 bounded view has `0` clamps; do not generalize
that value to the default player-start view.

**Resolution:** all 40 occurrences were replayed from captured drawseg columns and
independently parsed raw PATCH posts. They are one class: texture 10, post 2,
`topdelta=55`, `length=9`, `scale=40960`, `iscale=104857`, `texturemid=1507328`,
row 120, `frac=-12`, signed pre-mask `-1`, masked `&127=127`, delta 118. Pinned
`R_DrawColumn` would read 118 bytes beyond the 9-byte payload; the bounded clamp
to payload[8] is retained and counted. RR05 independently reproduces 0/40 counts
for heading 0/default. No padding/adjacent-memory behavior is claimed stable.

## 3. Completed M4-03a order

1. Reproduced D1-D4 on the accepted baseline and added deterministic synthetic
   fixtures plus owner replay RR01-RR04.
2. Traced the plane clip/coverage boundary against pinned `R_StoreWallRange`,
   `R_RenderSegLoop` and `R_DrawPlanes`; proved D1 is an offscreen clip-domain
   issue and D2-D4 are source-legal closed-door upper-tier/floor-band overwrites.
3. Corrected the checked clip domain and the closed-door coverage policy without
   removing any ordinary overlap check. Shared the live lower-tier ceiling
   chronology across dry, debug, textured and drawseg paths.
4. Classified all 40 E1M6 clamps as the same direct raw-PATCH `&127` padding
   class; retained the bounded clamp and documented the source deviation.
5. Reran the full regression, added the 288-scenario sweep, and preserved every
   frozen expected value and owner hash. No golden fixture was rebaselined.
