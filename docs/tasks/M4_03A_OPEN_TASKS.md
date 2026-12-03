# M4-03a open tasks — pre-existing plane/visibility defects and clamp backlog

Status: **OPEN / NOT STARTED**. This file records evidence and a proposed order
only. No production algorithm was changed for this backlog, and M4-03a/M4-04
must not start without explicit owner authorization.

## 1. Confirmed pre-existing defects

All four reproduce on the clean M4-02 commit `48e4ace` as well as on the current
M4-03 working tree, with the same camera, subsector/sector and messages.
Reproduction harness: `build/m4_audit_diag.pb` (ignored local tool), built in
both trees; command form:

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
or overlay leak. It must be evaluated against pinned source padding/adjacent
memory behavior before any policy change. The DI04 heading-0 bounded view has
`0` clamps; do not generalize that value to the default player-start view.

## 3. Proposed M4-03a order (owner authorization required)

1. Reproduce D1-D4 with an added deterministic regression fixture per camera.
2. Instrument the plane clip/coverage boundary and compare the update order with
   pinned `R_StoreWallRange`/`R_RenderSegLoop`/`R_DrawPlanes`.
3. Fix one defect at a time in `PlaneFill`/`Planes`/`PlaneDraw`; no masked/drawseg
   algorithm rewrite unless the evidence proves M4-03 involvement.
4. Evaluate the 40 E1M6 clamps against raw PATCH post padding; keep the bounded
   behavior unless a source-exact, safe replacement is proven.
5. Rerun the full regression and update totals; keep all frozen expected values
   unless a genuine pre-existing defect is deliberately accepted by the owner.
