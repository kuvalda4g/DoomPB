# DoomPB — M4-02: Sky Rendering

> **Task:** `M4-02` · **Milestone:** M4 — Full Software Renderer (`v0.4.0`, not released yet)
> **Agent:** OpenCode Desktop · DeepSeek V4.1 Flash 1017 · Reasoning High
> **Platform:** native PureBasic **6.41**, Windows x64; Linux x64 is **NOT RUN** unless actually compiled and executed
> **Project:** DoomPB, GPL-2.0-only; one local legally owned IWAD; no commercial resources in Git
> **Upstream:** `../doom-original/linuxdoom-1.10`, pinned revision `a77dfb96cb91780ca334d0d4cfd86957558007e0`
> **Prerequisite:** M4-01 accepted and committed on `dev`; verify actual HEAD, index, worktree and tag `v0.3.0`
> **Meaning:** implementation assignment, not a test report or a claim that implementation has already been completed

## 1. Objective

Render the episode-specific panoramic sky texture into the **already marked sky visplanes** of M4-01. Use the original Doom sky-column mapping, fixed-point stepping and full-bright COLORMAP behavior in the canonical 320x200 indexed framebuffer. Preserve the existing textured walls and regular flat pixels. Do not treat sky as a horizontal 64x64 flat, a screen-sized background image or a wall at finite distance.

The new preview must depict the same static player-one view as M4-01, with actual sky pixels only in the bands belonging to resolved `F_SKY1`. E1M1 and E1M2 at the existing spawn have no marked sky pixels; E4M1 is the mandatory positive owner-IWAD case. Synthetic tests must include nonempty skies, occlusion, multiple sky planes, rotation, episode changes and malformed inputs. Additional owner maps with visible sky are useful when available; do not make unsupported claims about which maps show sky from their start.

### Scope and non-goals

- Implement static sky rendering only; no masked middle textures, `drawseg_t` completion, sprite clipping, world sprites, weapon sprites, texture/flat animation, game simulation, movement, UI, sound, saves or demos.
- Keep the existing `--show-planes`, `--show-textured-walls`, `--show-walls`, `--show-title` and metadata modes. Add an explicit sky-enabled mode `--show-sky <ExMy>` (combined walls + floors + ceilings + sky, not a sky-only viewer).
- Keep `#DoomPB_Version = "0.3.0"`; no M4-07 release bump, no new tag and no modification of existing tags.
- No skybox/cubemap, perspective pitch, parallax, floating-point raycasting, GPU rendering, filtering, true-color lighting or new graphics backend.
- Do not silently fix the known lower-tier clipping difference in M4-01/M3. Preserve legacy wall/plane outputs. Record any newly discovered compatibility issue and isolate it for owner review.
- No Doom II/MAPxx/commercial mission-pack sky selection, PWAD overlays or arbitrary custom-sky CLI unless already supported by the validated map contract. Ultimate Doom ExMy episodes 1–4 are the target.

## 2. Initial inspection and workflow

Read `AGENTS.md`, `docs/DEVELOPMENT_PLAN.md`, `docs/PORTING_NOTES.md`, `README.md`, `CHANGELOG.md` and `docs/tasks/M4_01_OPENCODE_TASK.md`. Inspect actual current source and test runner; names below reflect the reviewed `dev` branch but verify local signatures before coding. Do not assume a new commit SHA.

```powershell
git status --short --branch
git log -6 --oneline
git tag --list
git show -s --format=%h v0.3.0^{commit}
Get-ChildItem src/Renderer, src/Graphics, tests/unit, tests/integration
```

Record the actual compiler banner, branch, HEAD, initial staged/unstaged/untracked state and tag. Preserve owner changes and the task document. Do not reset, clean, checkout over user edits, stage, commit, push or tag. If an unrelated concurrent change makes a file unsafe to edit, report it and work only within the unambiguous scope.

Run the existing main build and regression before changes when possible; record any pre-existing failures separately. Use the committed M4-01 results as the reference baseline, not an earlier draft or stale executable. Present a short implementation plan and actual APIs used before making changes.

### Documentation lookup

Follow the Context7 policy in `AGENTS.md`: for unfamiliar/version-sensitive PureBasic or external API lookups, use configured Context7 resolve/query tools when available. `/websites/purebasic` may be returned but is not proof of an exact 6.41 index. Consult official installed documentation/CHM and disposable real compiler probes where needed. Report actual `USED` / `NO MATCH` / `UNAVAILABLE` / `NOT NEEDED` with topic/version and fallback. Never invent tool calls, send commercial data/private paths/credentials, or substitute another BASIC dialect. Pinned upstream C is the authority on Doom algorithms.

## 3. Source correspondence and current integration points

| Pinned C source | Relevant symbol or behavior |
|---|---|
| `r_sky.h` | `SKYFLATNAME = "F_SKY1"`; `ANGLETOSKYSHIFT = 22` |
| `r_sky.c:R_InitSkyMap` | `skytexturemid = 100*FRACUNIT` (the flat lookup in this function is commented out in this revision) |
| `g_game.c:G_InitNew` | Episode 1→SKY1, 2→SKY2, 3→SKY3, 4→SKY4; separate commercial-mode branch is out of scope |
| `r_plane.c:R_FindPlane`, `R_CheckPlane` | Sky key normalizes height/light to zero; same merging and splitting as existing M4-01 |
| `r_plane.c:R_DrawPlanes` | Sky branch uses marked inclusive column bands, `pspriteiscale>>detailshift`, COLORMAP map 0, view-angle column; no regular `R_MapPlane` call |
| `r_main.c:R_ExecuteSetViewSize` | `pspriteiscale=FRACUNIT*SCREENWIDTH/viewwidth`, centery, detailshift; canonical full-size high-detail values below |
| `r_data.c:R_InitTextures`, `R_GetColumn`, `R_TextureNumForName` | Named wall-texture lookup, width mask highest power of two <= width minus 1, column wrapping and texture composition |
| `r_draw.c:R_DrawColumn` | Inclusive Y range, `dc_texturemid + (dc_yl-centery)*dc_iscale`, `(frac>>FRACBITS)&127`, COLORMAP byte lookup |
| `r_segs.c:R_StoreWallRange`, `r_bsp.c:R_Subsector` | Existing sky-ceiling hack/plane eligibility and band capture; do not reimplement or alter this geometry |

Read at least these project files:

- `src/Renderer/Planes.pbi`: `PlaneRecord`, `PlaneFrame`, `PlaneResolveSkyFlat`, `PlaneRecordGet`, `PlaneColumnValue`, `PlaneRecordHasBands`, `PlaneFindPlane`, `PlaneCheckPlane`, `PlaneSubsectorPrepare`, timeline ownership.
- `src/Renderer/PlaneFill.pbi`, `WallVisibility.pbi`, `WallProject.pbi`, `TexturedWallDraw.pbi`: existing online visibility and dry plane-band capture/clip history. M4-01 uses a dry pass then the wall pass; do not add a competing BSP walk.
- `src/Renderer/PlaneDraw.pbi`: `PlaneDrawPlanes` currently scans sky records and increments `SkyDeferredBands`/`SkyDeferredPixels`, then skips them; regular planes run through `PlaneDrawOneSpan`, `PlaneMakeSpans` and zlight. `PlaneColumnValue` has padded logical columns, top sentinel 255, bottom 0..199.
- `src/Renderer/PlaneRenderMain.pbi`: `PlaneRenderFrame` constructs its private `PlaneFrame`, wall coverage, flat cache, zlight, private framebuffer and publishes only after hashes and audits. PlaneFrame is reset before return; sky integration must occur **inside** this frame lifetime, before publication/reset. Do not render sky from dangling pointers or reconstruct bands from black pixels.
- `src/Graphics/{TextureDefs,Texture,Flat,Colormap,FrameBuffer,Video}.pbi`; `src/Renderer/WallTextureMapping.pbi`, `WallTextureCache.pbi`, `Projection.pbi`, `WallView.pbi`, `src/Core/{Fixed,Angle,TrigTables}.pbi`.
- `src/DoomPB.pb`: `ShowPlanes`, exclusive CLI flags and help/bootstrap; four build/test scripts; existing PL/PI test suites and fixture generator, synthetic support modules and M3 release test/benchmark targets.

## 4. Architecture and API contract

Suggested modules (adapt names to existing conventions):

| File | Responsibility |
|---|---|
| `src/Renderer/SkyMapping.pbi` | Episode mapping, checked BAM addition, width mask, exact vertical fixed-point coordinates |
| `src/Renderer/SkyTextureCache.pbi` | One frame-owned episode sky composite; named catalog lookup, bounds/ownership, reset |
| `src/Renderer/SkyDraw.pbi` | Checked sky-band drawing, sky mask/coverage and numeric counters |
| `src/Renderer/PlaneDraw.pbi` / `PlaneRenderMain.pbi` | Opt-in integration in existing visplane loop and private frame transaction |

A separate public sky-enabled wrapper is preferred if it keeps legacy signatures stable; an optional final configuration/result parameter is acceptable when all old callers remain source-compatible and default behavior is identical. Avoid copying the 1,400-line orchestrator or maintaining two parallel implementations of the same plane rasterizer. If using a shared core, make old entry points thin wrappers and test them unchanged. Do not change numeric meanings of existing result fields, counters or frozen fixture expectations. New sky counters belong to an explicit new result or extension that is zero/absent in legacy mode.

The sky configuration is explicit and caller-owned (map/episode, resolved sky identity/texture index, canonical projection). Resource lookup is allowed only with the appropriate open WAD and resolved texture catalog. Do not introduce global mutable sky selection that leaks across level changes. The numeric result must not retain WAD, catalog, texture image, PlaneFrame or private framebuffer addresses. Use the established magic/ready/reset/error contracts and checked fixed-width values. All successful calls clear stale errors according to local conventions.

Use the sky branch of the plane draw loop in creation order, matching `R_DrawPlanes`, unless a separate pass is demonstrated pixel-disjoint and explicitly documented. A separate sky-only pass must use the exact same marked records and must not overwrite normal-plane or wall-covered pixels. No second visibility traversal, no raster scan of index 0, no heuristic fill by screen half or sector name. Respect M4-01's existing sky merge/split and lower-tier compatibility policy.

## 5. Sky identity, episode selection and resource lifetime

1. `F_SKY1` is a flat **identity**, not the image to draw. Reuse the resolved `PlaneFrame\SkyFlatIndex`/`Sky` flag. Validate consistency with the resolved catalog index. Sky normalized height=0 and lightlevel=0 must remain unchanged, including sky ceilings below the camera and sky floors admitted by the original eligibility rules.
2. Select texture from validated canonical map identity, not from `F_SKY1` bytes or the map number within the episode:

| Valid episode | Texture name |
|---|---|
| E1 | SKY1 |
| E2 | SKY2 |
| E3 | SKY3 |
| E4 | SKY4 |

Use the existing map-name validation/normalization, not unvalidated character slicing. Reject unsupported/invalid episode/map rather than silently defaulting to SKY1. If no visible sky exists, return a valid unchanged combined frame and report `SkyBands=0`, `SkyPixels=0`, `SkyComposed=0`. Resolve/load the episode texture lazily only when a marked band exists; document that this resource policy differs from vanilla's eager selection/precache but does not change successful visible sky pixels. Missing `F_SKY1` with no sky context is valid under the current flat catalog policy; malformed sky identity or unknown map must fail rather than guess.

3. Use `TextureCatalogFindName` (existing first-match semantics) and `TextureCompose` with the resolved catalog. **A named sky texture at numeric catalog index 0 is legal for direct `R_GetColumn` use**: do not inherit the wall slot's index-0 NoTexture quirk. `SKY1` is not a flat and must not be loaded using `FlatLoad`; no raw patch-name guesses or texture translation animation.
4. A single owning `TextureImage` (`Pixels` and `Mask`, row-major) for the selected episode is sufficient. Compose at most once per sky-enabled frame, even for many sky visplanes; use `TextureImageReset` once on cleanup, not shallow copies. Reuse the existing width mask helper where appropriate, verify its contract; no repeated reads or composition in band/column/pixel loops. Respect existing texture dimension/pixel budgets, use checked `.q` allocation math and a documented bound for combined sky cache bytes (e.g. maximum existing `TextureCompose` pixel count times two planes). Missing/unresolved/corrupt required sky texture, failed composition or invalid metadata returns a diagnostic and fails the whole private-frame transaction. Test A→B→A WAD/catalog reset/reopen; no stale lump pointers/indices from old WAD. No persistent cross-WAD cache needed.

## 6. Exact sky mapping (canonical 320x200 high detail)

Use 16.16 fixed-point and raw unsigned 32-bit BAM arithmetic, not degrees or floating-point approximations. Existing `ProjectionGetXToViewAngle` is the authoritative per-column input. `PlaneFrame\ViewAngle`/`XToViewAngle` are valid for the frame. Use a checked existing angle helper and unsigned transport `.q` in the range 0..0xFFFFFFFF. No signed shift of a negative heading to compute texture X.

```text
FRACUNIT = 65536; FRACBITS = 16
ANGLETOSKYSHIFT = 22
SCREENWIDTH = viewwidth = 320; viewheight = 200; centery = 100
detailshift = 0
pspriteiscale = FRACUNIT * SCREENWIDTH / viewwidth = 65536
dc_iscale = pspriteiscale >> detailshift = 65536
skytexturemid = 100 * FRACUNIT = 6553600
angle = (viewangle + xtoviewangle[x]) mod 2^32
rawColumn = angle >> 22               # unsigned; 0..1023
widthMask = highest_power_of_two_leq(textureWidth) - 1
sourceX = rawColumn & widthMask
frac = skytexturemid + (yl-centery)*dc_iscale
for y in [yl..yh] inclusive:
    row128 = (frac >> FRACBITS) & 127
    texel = skyTexture[sourceY*width + sourceX]
    framebuffer[y*320+x] = COLORMAP[0][texel]
    frac += dc_iscale
```

For this canonical view, `row128 == y & 127` (prove in tests for all 200 rows). Keep the source formula/semantic constants explicit so future view-size support can be implemented without accidental assumptions. For 256x128 sky, 1024 raw columns across 360 degrees repeat the texture four times; an exact 90-degree BAM turn shifts 256 raw columns (wrapped sky image unchanged for 256-wide textures). For a 512-wide synthetic texture, a 90-degree turn shifts half its width; 180 degrees repeats it. Validate rotation with synthetic distinguishable source columns; do not test sky rotation by assuming a 90-degree change must alter a 256-wide image. Translation of camera X/Y/Z, sector light, wall distance or floor/ceiling heights must not affect **sampling at the same marked screen coordinate and heading**; geometry/bands may of course differ when the camera moves.

Vertical source policy: use the same safe 128-row semantics as M3-06. Height >=128 samples rows 0..127; height <128 uses `row128 % actualHeight`, counted per sampled pixel, an explicit bounded deviation from potentially unsafe original short-column reads. Width not a power of two uses vanilla's mask (e.g. width 96→63, not modulo 96). Width/height must be positive and valid; verify mask/pixel count before reading. Treat palette values 0 and 255 as ordinary opaque colors. For uncovered mask-0 texels in a sky band, choose the existing documented opaque-composite index-0/mask-0 policy with explicit `SkyUncoveredTexels` and COLORMAP[0] mapping, not transparency or an arbitrary background fill. Owner canonical sky should have no uncovered samples; if observed, report them, investigate source and do not claim exact visual equivalence. Malformed mask bytes outside {0,1} are errors; distinguish malformed data from supported uncovered texels.

Sky full-bright means **map zero**, not bypassing COLORMAP or forcing white. In a synthetic COLORMAP make map 0 non-identity so tests catch bypassing it; vary other maps and light levels independently. No `zlight`, `scalelight`, wall orientation adjustment, extra-light effect, fixedcolormap/invulnerability effect or fog in sky sampling. Keep ordinary wall/flat lighting unchanged. Canonical 32-table minimum remains required for the combined renderer; no new light table needed solely for sky.

## 7. Coverage, clipping and failure policy

Use `PlaneRecordGet`/`PlaneColumnValue` and current marked records, including records with empty bounds and columns with top sentinel 255. Inspect logical x in 0..319 only; padded -1 and 320 are sentinels, never framebuffer columns. `minx>maxx` or top=255 means empty (bottom ignored for sentinel); validate nonempty band top/bottom in 0..199 and top<=bottom. Draw inclusive exactly, including one-pixel bands and y=0/199. Do not clip malformed valid-looking records silently; fail with plane/column/range diagnostic. Sky coverage can be noncontiguous by column, can include multiple split records, and need not be above centery. Use the established sky eligibility for floors as well as ceilings.

Keep the wall coverage mask intact. Add a bounded coverage audit for regular planes and sky (for example one byte per framebuffer pixel with layer bits, or separate 64,000-byte masks); ensure regular draw never overlaps wall or sky, sky never overlaps wall/regular, and repeated/overlapping marked sky pixels are counted/detected rather than painted silently. Preserve M4-01 legacy overlap behavior; stricter diagnostics in sky mode must be explicit, not change old counters/hashes. If synthetic overlap is injected, fail the private frame; for any genuine owner overlap report the exact case and investigate rather than forcing a success by overwriting pixels. Include allocation counts and preflight memory budgets. Do not interpret nonzero pixel values as coverage: a valid wall, flat or sky palette byte may be 0.

The orchestrator keeps the caller's prior framebuffer unchanged on any late failure (including sky lookup, compose, invalid band, OOB, coverage collision or hash/audit failure). Follow existing result-reset behavior (empty/unready on failure, no stale success statistics), save diagnostics before cleanup, free all temporary owned buffers exactly once. If using a trace, reset or publish according to existing trace contract; no dangling borrowed references. No new allocations or WAD reads in hot loops; one sky image and coverage storage allocated outside those loops. Legacy modes should not acquire sky resources or new mandatory allocations.

### Required statistics (numeric only)

- `SkyEnabled`, selected episode/texture catalog index and name in CLI metadata, `SkyVisplanes` (created/scanned) and nonempty sky visplanes.
- Marked bands/pixels; drawn bands/pixels; sky deferred bands/pixels (0 in successful sky-enabled draw; legacy remains unchanged); empty/invalid-band diagnostics.
- Sky unique compositions (0 or 1), texture dimensions/width mask, sampled texels, short-height fallbacks, uncovered texels, overlap/OOB attempts, allocation count/bytes. Distinguish frame allocations from internal texture compositor allocations if not measured.
- Wall and regular-plane pixel coverage counts, sky-covered pixels, remaining uncovered pixels, framebuffer zero/nonzero count separately; check `wallUnique + regularUnique + skyUnique + uncovered == 64000` on successful sky mode. Do not assume total writes equal unique coverage without checking. All counts bounded and not mislabeled.
- Canonical FNV-1a64 over exactly 64,000 raw palette bytes with 16 uppercase hex digits; no RGB/window/capture bytes in hash. Sky-band/coverage checksum may be added as numeric diagnostic; no commercial pixels in tracked fixtures or reports.

## 8. CLI and presentation

```powershell
.\build\DoomPB.exe --iwad data\DOOM.WAD --show-sky E4M1
.\build\DoomPB.exe --iwad data\DOOM.WAD --show-sky E1M1
.\build\DoomPB.exe --iwad data\DOOM.WAD --show-sky E1M2
```

`--show-sky <ExMy>` uses the existing player-start view, resource loading, 320x200 raw framebuffer and `VideoShowFramebuffer` with `#VIDEO_DefaultScale` (3x, 960x600 client). Prefer reusing `ShowPlanes` resource-loading path via an explicit mode, not a copy of the complete procedure. Title clearly distinguishes sky-enabled preview; help and startup text remain truthful. Only sky pixels change relative to `--show-planes`; no dynamic movement or pitch. Do not call it a full-world renderer.

Maintain exit codes: 0 success/normal close; 1 WAD/resource/render failure; 2 usage errors including missing map/iwad argument, duplicate/conflicting modes and unknown option. Keep metadata modes, old help/version and existing CLI semantic contracts; update only tests that legitimately enumerate new mode options. Test headless API separately so CI does not require a display or owner WAD. GUI capture is optional local evidence, not a reference hash; if PrintWindow is used, state that it is not raw framebuffer equality. Confirm actual window size and normal close. Never commit captured commercial pixels.

## 9. Test implementation and independent oracle

Recommended files: `tests/unit/sky_render_tests.pb`, `tests/integration/m4_sky_tests.pb`, `tests/integration/m4_sky_iwad_tests.pb`, `tests/fixtures/m4_sky_golden.pbi`, `scripts/gen_sky_golden.py`. Reuse original synthetic WAD builders and `wall_texture_support.pbi` when practical, adding optional inputs without breaking older fixtures. Use entirely self-authored deterministic synthetic pixels, patches, maps and COLORMAP. Independent Python integer oracle or small standalone C-equivalent reference must compute texture coordinates, sky-band writes and whole synthetic frames **without importing the production PB renderer or using production pixels as the expected result**. Pin input fixture data; generate twice, check byte-identical result and SHA256, report actual values. A generator may reuse verified pinned numeric trigonometry/projection fixture tables; do not derive expected sky mapping from the new PB function under test. Explicit 32-bit wrap and inclusive coordinate arithmetic, independent mask/coverage logic. Compare whole synthetic raw planes and representative samples, not just an FNV computed twice over the same output.

### Unit matrix SK01–SK48 (48 distinct cases; multiple assertions per case)

| ID | Required behavior |
|---|---|
| SK01–SK04 | Valid E1/E2/E3/E4 choose SKY1/SKY2/SKY3/SKY4; map number within episode irrelevant |
| SK05 | Canonical map normalization matching existing map loader |
| SK06 | Reject invalid map/episode/unsupported MAPxx with no default sky |
| SK07 | Resolve F_SKY1 identity; distinct regular flat at index 0 |
| SK08 | Sky texture named at catalog index 0 is directly usable |
| SK09 | Duplicate named sky texture uses first catalog match |
| SK10 | Missing sky texture with visible bands fails; no bands permits lazy skip |
| SK11 | Empty visplane record and sentinel columns skipped |
| SK12 | Multiple same-key sky records/splits; one compose, separate bands |
| SK13 | Sky key height/light normalized, unchanged M4-01 behavior |
| SK14 | Sky floor/ceiling eligibility (including below-view sky ceiling) |
| SK15 | BAM addition wrapping at 0/0xFFFFFFFF |
| SK16 | Raw columns at BAM 0, ANG90, ANG180, ANG270 and max raw angle |
| SK17 | Canonical xtoviewangle left/center/right; no reading x=320 as a pixel |
| SK18 | Negative relative angle transported as raw unsigned bits |
| SK19 | Fine adjacent raw-angle boundary at `1<<22` and just below |
| SK20 | Width mask 256 and four repeats over full turn |
| SK21 | 512-wide sky rotation distinguishes 90-degree shift |
| SK22 | Width 96 mask 63, not modulo 96 |
| SK23 | Width 1 / invalid zero and out-of-budget dimensions |
| SK24 | Canonical `skytexturemid`/iscale constants; row128 oracle all 200 rows |
| SK25 | Row wrap y=127/128, y=0/199 and centery=100 |
| SK26 | Height 128 exact vertical samples |
| SK27 | Height 256 only rows 0..127 under source semantics |
| SK28 | Height <128 bounded fallback and exact sample counter |
| SK29 | Non-identity COLORMAP map 0; palette values 0/255 remain legitimate |
| SK30 | Changes to other colormaps/sector light do not change sky samples |
| SK31 | Fixed heading same coordinate invariant to camera translation/viewz |
| SK32 | Mask-0 counted and mapped through map 0; invalid mask byte rejected |
| SK33 | One-pixel sky band and inclusive y endpoints |
| SK34 | Disjoint horizontal gaps and disconnected bands remain untouched |
| SK35 | Invalid y range/top>bottom fails, sentinel bottom ignored |
| SK36 | Invalid x/padded boundary not drawable, no OOB |
| SK37 | Sky over wall-coverage mark fails even if wall palette index 0 |
| SK38 | Sky over regular-plane coverage fails even if regular palette index 0 |
| SK39 | Overlapping sky records diagnosed; distinct sky records render safely |
| SK40 | Cache ownership, reset twice, compose once; no stale resource references |
| SK41 | Bad image dimensions/count/mask/pointer or malformed required texture fails |
| SK42 | Missing/short COLORMAP fails; >=32 tables accepted, only map 0 for sky |
| SK43 | All-sky synthetic band pattern independent whole-frame hash |
| SK44 | No-visible-sky mode raw frame exactly equals legacy frame |
| SK45 | Late failure preserves every target byte and resets unpublished stats |
| SK46 | A→B→A episode/WAD cache lifecycle and independent sample results |
| SK47 | Counters, budgets, no hot-loop allocations/reads and FNV formatting |
| SK48 | Old draw mode defaults, nearest-neighbour conversion and regression fixture preservation |

Do not reduce assertions/skip hard cases to reach a nominal count. Actual case and assertion counts must be reported; add extra cases if warranted. Treat negative tests as passed only when the expected failure and cleanup actually occur.

### Synthetic integration SI01–SI03

- **SI01 — indoor/no visible sky:** use an independent synthetic scene and existing PI01 golden if applicable. Sky-enabled output equals legacy raw frame byte-for-byte; regular/wall coverage and counts match; no sky resource loaded even when selected episode texture is absent; verify version and pipeline metadata.
- **SI02 — outdoor and portal geometry:** synthetic WAD with real `F_SKY1`, several marked sky bands and non-sky flats, walls (including upper/lower tiers), disjoint/split sky visplanes, distinctive sky patch pixels and non-identity COLORMAP[0]. Include sky-ceiling adjacency at different heights (existing sky hack), sentinel columns, wrapped angles, and at least one palette-0 sky pixel. Compare complete frames and exact masks/samples with independent oracle. Legacy PI02 sky deferral if reusing the fixture must still match its historical hash. Test rotated view (at least a non-repeat angle such as 45 degrees) and a 512-wide synthetic resource where 90-degree movement is observable. For comparisons of mapping, fix band coordinates independently of view-dependent geometry.
- **SI03 — lifecycle and rollback:** A→B→A with distinct episode textures/catalogs and WAD close/reopen; repeated fresh/reused frame identical; corrupt/missing visible sky texture, malformed band, missing colormap and forced late coverage/budget error preserve previous target's 64,000 bytes. Verify all releases/reset, diagnostics and no stale cache indices. Include valid no-sky case with missing selected sky texture. Do not modify real IWAD.

### Optional owner-IWAD SI04

No argument: `NOT RUN`, zero cases/assertions, exit 0. With explicit legal path: run E1M1, E1M2, E4M1 from identical M4-01 player-start camera, compare actual raw frames against current legacy mode and masks. Confirm expected IWAD identity when it is the known owner Ultimate Doom 1.9ud: size 12,408,292, MD5 `c4fe9fd920207691a9f493668e0a2083`. For a different legal IWAD, report identity and avoid imposing owner-specific frozen observations. No data bytes/pixels in Git or remote services.

| Map | Old M4-01 combined observed hash (NOT LOCKED) | Wall unique | Regular flat pixels | Deferred sky pixels |
|---|---|---:|---:|---:|
| E1M1 | `B6C3BD9880758292` | 12368 | 51632 | 0 |
| E1M2 | `D32BD22FF01A9BBB` | 14358 | 49642 | 0 |
| E4M1 | `0AFA2E970F9C08C8` | 28649 | 34160 | 1191 |

For the identical known IWAD and baseline camera, expect legacy hashes/counters preserved, sky-enabled E1M1/E1M2 byte-identical to legacy, no sky composition; E4M1 sky marked bands=71, unique sky pixels=1191, composition once using SKY4, no deferred sky bands/pixels in sky mode, no overlap/OOB/uncovered *screen* pixels. Distinguish uncovered texture-mask texels from uncovered framebuffer coverage. For every coordinate outside sky mask compare old and new indexed pixels byte-for-byte; do not use nonzero-count differences or assume every sky pixel changes from zero. Independently validate a selection of actual sky texels, width mask, episode and map-0 mapping using raw WAD PATCH posts/definitions and COLORMAP or a test-only source-equivalent sampler where possible. If full C reference is unavailable, state that explicitly; do not lock owner hashes solely because repeated output is stable. Report the new actual hashes and counts, never invent a value. Include at least three repeated frames and a reset/reload path. Optional additional maps or fixed-camera API views in E1/E2/E3 can provide positive sky evidence; report camera details locally and whether actual visible sky exists. Do not change existing fixed player-start mode to force sky visibility.

## 10. Legacy regression gates and build integration

The accepted M4-01 executable totals are **795 cases / 6393 assertions without IWAD**, **804 / 7350 with owner IWAD**, all failures 0. Script checks reported **211/211** and **291/291** respectively. These are historical observations, not the new expected total. Preserve all M1/M2/M3/M4-01 tests and fixtures, including M3 release BEN01. M2 synthetic 35/221 is replaced by owner 36/240 only once when an owner path is supplied; optional owner harnesses count only when actually executed. Recalculate totals from actual executable output; script check totals are a different metric.

| Existing invariant | Values |
|---|---|
| M3-04 spans, E1M1/E1M2/E4M1 | `74B485154CE29B0B` / `8AC0627513C4B619` / `9FD0B15A0F33197E` |
| M3-04 counter hashes | `7ADB45DBF2611B77` / `83CAB0E1049B850A` / `CCAA2442EB270717` |
| M3-05 debug frames | `4A923E4D357C7BD1` / `0C9627E5C2FD8D35` / `9AEB8BDD16834359` |
| M3-06 observed textured frames (NOT LOCKED) | `183BA53FCECECBC8` / `835A0339A38B190E` / `03B5C8CFA517FC7E` |
| M3-06 synthetic fixtures | `119A71B79384D465` / `F05D55B8FE8C07EB` |
| M4-01 synthetic PI01/PI02 | `59E2505D8A6CAD85` / `CE2C4D994F5EDF3A` |
| M4-01 observed combined frames (NOT LOCKED) | `B6C3BD9880758292` / `D32BD22FF01A9BBB` / `0AFA2E970F9C08C8` |

Do not regenerate older goldens to fit regressions. Distinguish locked independent synthetic fixtures from stable owner observations. The same-camera full original-C comparison remains an open historical M3/M4 item (`REFERENCE UNAVAILABLE` unless actually performed). Preserve known lower-tier clipping and short texture/mask deviations in docs; no claim of bit-exact vanilla world rendering.

Add symmetric PowerShell/Bash selectors `-SkyTest`, `-SkyIntegrationTest`, `-SkyIwadTest` / `--sky-test`, `--sky-integration-test`, `--sky-iwad-test` (names may follow established script conventions). Wire real source paths, mutually exclusive selectors, test executable outputs, forwarding in `Invoke-BuildStep`, syntax/build/run/exit-code checks and optional owner path. Do not remove any legacy target. Add positive and negative CLI tests without blocking headless CI on GUI. Check version still `DoomPB 0.3.0` and no version expectations changed gratuitously.

```powershell
.\scripts\build.ps1 -Check
.\scripts\build.ps1
.\scripts\build.ps1 -Check -SkyTest
.\scripts\build.ps1 -SkyTest
.\scripts\build.ps1 -Check -SkyIntegrationTest
.\scripts\build.ps1 -SkyIntegrationTest
.\scripts\build.ps1 -Check -SkyIwadTest
.\scripts\build.ps1 -SkyIwadTest
.\scripts\test.ps1
.\scripts\test.ps1 -IwadPath data\DOOM.WAD
.\build\DoomPB.exe --version
```

Use `-CompilerPath`/`PB_COMPILER` when necessary, do not hardcode the local installation path into tracked files. Run actual direct new harnesses as appropriate and record exits. Use genuine Git Bash `bash -n scripts/build.sh scripts/test.sh` on Windows if available; state syntax-only. WSL stub failure is not Linux compilation. If a genuine Linux x64 PB 6.41 environment exists, compile and run there; otherwise report `Linux x64 NOT RUN`. No claim of Linux validation from Windows shell syntax.

## 11. Visual and performance evidence

Open sky-enabled preview for E1M1/E1M2/E4M1 and close normally, client 960x600. Compare E4M1 with previous sky-deferred mode; verify sky appears only through the marked region, has coherent orientation and is not sector-darkened, regular surfaces unchanged. E1M1/E1M2 should not change if no sky bands. Inspect actual image when tools allow, disclose capture method and any limitations. Screenshots remain local/ignored; share only numeric observations in report by default. A successful GUI capture is not independent pixel equivalence. If available, do reference same-camera C comparison with exact viewport and isolate actual sky regions; do not declare PASS from arbitrary online screenshots or a different camera.

Report explicit allocation/compose/read counts and maximum bytes. No new allocation/compose/read in sky inner loops. Optional separately measured sky-pass and combined-frame timing (warm/cold clearly defined); no invented timing or FPS claim; if not measured, say `NOT MEASURED`. M4-01 plane timing was not measured; BEN01 remains wall-only. Do not introduce platform-specific timer dependencies to production just for this task.

## 12. Documentation, Git safety and acceptance

Update README usage/current capabilities, `docs/DEVELOPMENT_PLAN.md` M4-02 status, `docs/PORTING_NOTES.md` (source mapping, episode policy, sky formula, cache ownership, short-height/mask behavior, coverage, known deviations, actual platform/test/hash evidence), CHANGELOG **Unreleased** section. Do not rewrite historical release contents or version of tagged v0.3.0. If current documentation incorrectly says the existing v0.3.0 tag is pending, clarify observed current state without altering history or tags. Include correct original C symbols; `R_MarkCeiling`/`R_MarkFloor` are not standalone functions in this pinned C source, and `R_MapPlane`, not `P_MapPlane`, is the source symbol. No M4-03 implementation or future scope as completed.

GPL-2.0-only headers and upstream attribution on new code, independent fixtures and generator. No commercial WADs, extracted sky/flat/patch graphics, output PNGs, binaries, dumps, logs, local paths, private credentials, third-party source tree or generated build artifacts staged/tracked. Keep files UTF-8/LF, no trailing whitespace, BOM or mixed endings for new files. Review both tracked and untracked changes; `git diff --check` alone does not inspect untracked files. Run `git diff --cached --check`, `git status --short`, `git diff --stat`, `git ls-files` asset audit and review actual changed paths. Do not auto-stage; owner alone decides commit/tag/push.

### Acceptance gates

- PASS actual PB 6.41 Windows x64 main/harness builds, SK01–SK48, SI01–SI03, full previous regression; optional SI04 real owner run when supplied, with positive E4M1 sky case, independent synthetic oracle and unchanged legacy hashes.
- Sky mode draws only marked sky bands with episode-correct texture and source-faithful angles/rows/map-0 lighting, no geometry regression, OOB or overlap, proper no-sky behavior, deterministic full raw frame and rollback/lifecycle evidence.
- All known owner non-sky pixels match M4-01 byte-for-byte for identical camera; actual GUI preview observed or state exact reason not possible. New hash values reported as observed/NOT LOCKED unless independently validated.
- No hidden weakening of tests, no production algorithm change outside scope, no unrelated Git mutations, version remains 0.3.0. Honest Linux/reference/timing limitations documented. `READY FOR OWNER ACCEPTANCE` refers only to M4-02 Windows slice; full M4 remains partial. If a mandatory gate fails, report `BLOCKED` with actual evidence; do not fabricate pass or start M4-03. Missing optional owner path is NOT RUN, not PASS; full original-C reference unavailable remains a disclosed gap, not proof of equivalence.

## 13. Required final technical report

Use the project's normal detailed report format. Provide:

1. Task/status, branch/HEAD/tag, initial/final staged/worktree state, exact compiler banner and platform, documentation lookup status.
2. Pinned original source SHA, inspected symbols, production/test/doc files created/changed, architecture and actual APIs/signatures chosen; explain any deviations from suggested names or implementation.
3. Episode and sky identity policy, direct index 0, source mapping constants/formulas, width/height/mask/lighting, merge/split/sky hack preservation, cache budgets/ownership/rollback, coverage semantics.
4. Actual SK unit, SI synthetic and optional owner counts/assertions/failures/exits; independent generator hash and repeat generation; actual aggregate with/without IWAD without double count, script check counts, old fixture preservation.
5. For each owner map: IWAD identity, sky texture name/index/dimensions/mask, sky visplanes/marked/drawn/deferred bands and pixels, wall/flat/sky/uncovered unique coverage, outside-sky pixel mismatch count, map-0 sampled checks, fallback/uncovered texels, allocations, old/new hashes and lock status. Report no-owner or no-sky cases explicitly.
6. Actual CLI/GUI commands/exits, window size/capture method and visual observations, reference-comparison status, timing or NOT MEASURED, Linux runtime or NOT RUN.
7. Git whitespace/license/resource audit including untracked files, remaining risks and owner decision required. No claim that M4 is finished; next task after acceptance is M4-03 Masked Midtextures & Drawsegs.

**Stop after M4-02. Do not stage, commit, push, tag or start M4-03.**
