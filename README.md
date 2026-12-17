# DoomPB

DoomPB is an independent, native source port of the original Doom engine written
in **PureBasic**. The goal is to reproduce the behaviour of id Software's
**Linux Doom 1.10** — software renderer, fixed-point arithmetic, 35 Hz game
ticks and WAD compatibility — rather than to reimagine it.

> **Status: `0.4.0` - owner-accepted v0.4.0 Windows x64 static renderer preview baseline (HEAD `85b3c7c36c061dfd7f5d0a689143e5c8549ef815`, annotated tag `v0.4.0` peeled to that commit); the M5-01 clock-only loop/timer diagnostic slice is present in the working tree with application version unchanged at `0.4.0` and no new commit, tag, staging or push added by the implementation agent.**
> This release scope is a **static 320x200 software renderer preview** plus the
> M5-01 bounded **clock-only diagnostic**, not a playable Doom engine or runtime
> game loop. The executable validates a WAD read-only, decodes `PLAYPAL`,
> `COLORMAP`, `PNAMES`, `TEXTURE1`/`TEXTURE2`, composes wall textures and flat/
> sprite metadata, loads and validates the ten vanilla map lumps, derives the
> player-one static camera, runs the online near-to-far BSP visibility, projects
> and clips wall spans, composes only visible used textures, applies static
> vanilla `scalelight[16][48]` `COLORMAP` lighting, and renders middle/upper/lower
> textured wall tiers into a transactional 320x200 indexed framebuffer. It
> presents TITLEPIC, legacy M3-05 debug-color walls and M3-06 textured walls at
> 3x nearest-neighbour (960x600 client); raw 320x200 indexed bytes and 3x RGBA
> are distinct layers.
>
> The M3-01 signed 16.16 fixed-point math, M3-02 BAM/exact tables/geometry, M3-03
> deterministic cull-free BSP trace, M3-04 projection/clipping/source-faithful
> `R_AddLine` plus full `R_CheckBBox` online occlusion, M3-05 vertical projection/
> debug tiers and M3-06 texture mapping/width masks/pegged texturemids/COLORMAP
> lighting are preserved. M3-07 adds the synthetic MR01-MR36 + RI01-RI03 release
> matrix, optional real-IWAD RI04 integration for E1M1/E1M2/E4M1, a BEN01 Windows
> wall-only frame benchmark, and wired build/test targets.
>
> M4-01 adds online visplane collection in the unchanged M3 BSP/wall pass,
> source-order `R_FindPlane`/`R_CheckPlane`, pre-clip markfloor/markceiling
> bands inside `R_RenderSegLoop`, and post-wall `R_DrawPlanes` with real 64x64 `FlatLoad`
> data remapped by `zlight[16][128]`/`COLORMAP`. `F_SKY1` is recognized,
> normalized and deferred with counts, never loaded or drawn as an ordinary flat.
> The opt-in `--show-planes <ExMy>` preview presents combined walls+floors+
> ceilings for E1M1/E1M2/E4M1 at 3x nearest-neighbour.
>
> M4-02 adds the episode sky pass inside the same creation-order `R_DrawPlanes`
> loop: `E1My` selects `SKY1`-`SKY4`, and only marked `F_SKY1` visplane bands are
> drawn through the composed sky texture with the vanilla `ANGLETOSKYSHIFT`
> column mapping, `skytexturemid` vertical policy and `COLORMAP[0]` regardless of
> sector light. Indoor frames without visible marked bands stay byte-identical to
> `--show-planes` and compose no sky resource. The opt-in `--show-sky <ExMy>`
> preview presents the combined walls+flats+sky frame at 3x.
>
> M4-03 adds the deferred masked-middle pass: owned `drawseg_t`-equivalent
> records/openings with exact silhouette clips, raw `texturecolumn` capture during
> the wall loop, and `R_RenderMaskedSegRange`/`R_DrawMaskedColumn` post drawing in
> reverse drawseg order after walls, flats and sky. Only opaque PATCH post bytes
> are written; holes preserve the underlying wall/flat/sky pixel. Direct single-
> patch columns use vanilla `&127` sampling, while multi-cover/absent-patch
> columns use a documented safe composed-run fallback. The opt-in
> `--show-masked <ExMy>` preview presents the combined walls+flats+sky+masked
> frame at 3x.
>
> M4-03a stabilizes that renderer without adding features. The four confirmed
> pre-existing failures are fixed: E3M2 heading 0 accepts source-legal offscreen
> clip rows in a checked logical domain, and E4M3/E4M8 closed-door upper tiers
> are allowed to overwrite their own marked opposite plane band in source order
> (E4M3 h0 x87/y119..121, E4M3 $20000000 x219..220/y119..120, E4M8
> $60000000 x44/y109: 3/4/1 pixels) while every ordinary, cross-type or
> unrelated plane overlap remains fatal. The dry plane pass, debug renderer and
> textured renderer now all read the **live** `ceilingclip[x]` for the lower-tier
> clamp, matching `R_RenderSegLoop`; drawseg snapshots inherit the same clip
> chronology. E4M7's real unmaintained sidedef bytes after a '-' sentinel are
> accepted as vanilla does. A permanent headless owner sweep renders all 36
> Ultimate Doom maps at eight headings (**288/288 scenarios**), and the E1M6
> default-view **40** out-of-post samples are independently classified as the
> same source `&127` padding class and retained behind the counted bounded clamp.

>
> Actual Windows results: synthetic release suite 39 cases/444 assertions/0
> failures; owner RI04 1 case/149 assertions/0 failures; M4-01 unit PL01-PL60
> 60 cases/214 assertions/0 failures; synthetic PI01-PI03 3 cases/76 assertions/
> 0 failures; owner PI04 1 case/150 assertions/0 failures; M4-02 unit SK01-SK48
> 48 cases/349 assertions/0 failures; synthetic SI01-SI03 3 cases/140 assertions/
> 0 failures; owner SI04 1 case/85 assertions/0 failures; M4-03 unit DM01-DM64
> 64 cases/199 assertions/0 failures; synthetic DI01-DI03 3 cases/104 assertions/
> 0 failures; owner DI04 1 case/119 assertions/0 failures. Executable harness
> aggregate before the M4-03a suites: **913 cases / 7,185 assertions / 0 failures** without an IWAD and
> **924 cases / 8,346 assertions / 0 failures** with the owner IWAD; M2 owner
> `36/240` replaces synthetic `35/221` exactly once. Full `scripts/test.ps1`:
> **298/298** checks without an IWAD and **404/404** with it, both exit 0. Frozen
> M3-04 values and
> M3-05 debug frame hashes (`4A923E4D357C7BD1`, `0C9627E5C2FD8D35`,
> `9AEB8BDD16834359`) remain reproduced. Owner textured frame observations
> `183BA53FCECECBC8` (E1M1), `835A0339A38B190E` (E1M2) and
> `03B5C8CFA517FC7E` (E4M1) repeat byte-identically and are **NOT LOCKED**:
> independent raw-PATCH composition, exhaustive raw COLORMAP and bounded
> first-span column/row samples agree, but a complete same-camera C wall-only
> image comparison is **REFERENCE UNAVAILABLE**. Owner combined wall+flat frame
> hashes `B6C3BD9880758292` (E1M1), `D32BD22FF01A9BBB` (E1M2) and
> `0AFA2E970F9C08C8` (E4M1) remain **NOT LOCKED**. The owner sky frame hash
> `DF874858F45C8DCA` (E4M1, SKY4, 71 bands/1191 pixels) and masked E1M6 frame
> hash `023A6F51F79CE722` (3 masked records/91 columns/2668 pixels) are likewise
> observed **NOT LOCKED** pending an independent same-camera source comparison.
> Full Windows regression script runs **404/404 checks** with the owner IWAD and
> exits 0; seven `--show-sky` and the new `--show-masked` CLI smoke/help cases pass
> alongside all prior suites. Real GUI previews E1M1/E1M2/E4M1/E1M6 open at a
> 960x600 client area, close with exit 0; E1M1/E1M2/E4M1 player-start masked
> frames are pixel-identical to the sky-enabled base because those starts see no
> masked middle pixels, while E1M6 draws 2,668 masked pixels over the wall/flat
> base. Screenshots are kept only in ignored build storage, not committed.
>
> M4-04 adds an opt-in static world-sprite overlay: a reproducible table generated
> from pinned `info.c`/`info.h`, single-player Ultra-Violence THINGS filtering,
> bounded per-thing subsector/sector placement, reverse THINGS list order, actual
> BSP-timeline sector visits, exact `R_ProjectSprite` fixed-point projection/
> rotations/flip/signed PATCH offsets, stable far-to-near sorting, an owned raw
> PATCH post cache, `R_DrawSprite` clip snapshots with independent top/bottom
> halves, `R_DrawVisSprite`, COLORMAP lighting/FF_FULLBRIGHT, the exact
> deterministic 50-entry `R_DrawFuzzColumn` Spectre path, and masked interleaving
> through the accepted M4-03 pending-column model. The opt-in
> `--show-sprites <ExMy>` preview adds this overlay to the same walls/flats/sky/
> masked frame. Synthetic SPI01/SPI02/SPI03 exact 64,000-byte golden frames are
> independently generated by integer-only Python (`DAA9296C4BC9900D`,
> `453E02792BD3AB25`, `B12F48BBCE2F7CF5`). Real owner sprite frames are observed
> **NOT LOCKED**: E1M1 h0 `4DCEF7D4D43FA6D9`, E1M2 h0 `C2EF9C98943B64AD`,
> E4M1 h0 `806703D9CC065C13`, E1M6 h0 `D21BA719161143E1`, E1M6 default
> `CF4F8F77CE53618C`, E1M5 fuzz view `A63D05744278A0F5`; a same-camera original-C
> sprite comparison remains unavailable.
>
> M4-03a actual Windows results: new RC01-RC18 unit 18 cases/152 assertions/0
> failures; RI01-RI03 synthetic 3/73/0; RR01-RR05 owner replay 6/119/0; the
> permanent sweep harness executes 36 map cases/293 assertions over 288 unique
> map/heading scenarios, 288/288 successful with deterministic repeats. Updated
> executable aggregate is **934 cases / 7,413 assertions / 0 failures** without
> an IWAD and **987 / 8,986 / 0** with the owner IWAD (new replay and sweep
> harnesses are optional owner-only; the sweep's 288 scenarios are not counted
> as 288 harness cases). `scripts/test.ps1` passes **298/298** checks without an
> IWAD and **404/404** with it, both exit 0. Frozen E1M1/E1M2/E4M1 M3-04 through
> M4-03 hashes, M3-07/PL/SK/DM fixtures and PI01/PI02 hashes are preserved.
> Repaired override views were rendered in real 960x600 GUI windows and closed
> with exit 0; screenshots remain only in ignored build storage.
>
> M4-04 actual Windows results: real `--show-sprites` GUI previews E1M1/E1M2/
> E4M1/E1M6/E1M5 opened at a 960x600 client area, were captured to ignored
> `build/` PNGs and closed with exit 0; client RGB comparison against an
> independently software-scaled frame remains **NOT RUN**. Linux x64 remains
> **NOT RUN**. SP01-SP64 unit 64 cases/145 assertions/0 failures;
> SPI01-SPI04 synthetic integration 4/43/0; SPR-I01-I05 owner replay 5/231/0;
> separate sprite-enabled owner sweep 36 harness cases/294 assertions over
> 288/288 unique map/heading scenarios (172 with visible sprites, 42 fullbright,
> 4 fuzz, 15 masked, 13 interleaving, and 2 clamp scenarios: 1 sprite clamp
> scenario/2 samples at E3M6 `$40000000` and 1 masked clamp scenario/40 samples
> at E1M6 default). The raw owner audit independently recomputed 36 projections
> from raw THINGS/source state/header/camera fixed-point values and classified
> 1,186 opaque, 4,739 PATCH-hole, 5,521 wall/drawseg-occluded, 1,099 normal-lit,
> 87 fullbright and 4 flipped texels. Full-frame rollback after partial masked
> and final-sweep failures leaves all 64,000 target bytes unchanged; a
> zero-visible sprite frame equals the legacy `--show-masked` frame.
>
> M4-05 adds the static first-person weapon overlay. A reproducible table is
> generated from pinned `d_items.c`/`doomdef.h`/`info.c` (all nine source weapon
> rows and 43 referenced states); two ordered slots (`ps_weapon`, `ps_flash`) use
> the settled ready position `sx=FRACUNIT`/`sy=32*FRACUNIT`, source slot zero with
> flip, signed PATCH offsets, half-unit `texturemid`, `pspritescale`/
> `pspriteiscale`, screen-only clipping and the original sector-light/fullbright/
> fixed-colormap/fuzz precedence. It reuses the M4-04 raw PATCH cache and post
> rasterizer, draws weapon then flash strictly after the world sprite/masked
> interleaving, and publishes separate layer masks, intersection/union audit,
> pre-weapon/final hashes and budgets. `--show-weapon <ExMy>`,
> `--weapon <name>` and diagnostic `--weapon-flash` are opt-in; animation, firing,
> ammo, inventory, switching, HUD and sound are still absent.
>
> M4-05 actual Windows results: PW01-PW56 56 cases/260 assertions/0 failures;
> PIW01-PIW04 4/96/0; owner PWR01-PWR06 6/440/0 with an independent raw PATCH/
> projection/COLORMAP full-frame oracle; a separate PSprite-enabled owner sweep
> 36 harness cases/2,592 assertions over 288/288 map/heading scenarios. Aggregate
> executable results are **1,062 cases / 7,957 assertions / 0 failures** without an
> IWAD and **1,198 / 13,087 / 0** with it. `scripts/test.ps1` passes **352/352**
> checks without an IWAD and **486/486** with it, both exit 0. The sweep observed
> per-scenario weapon writes min/max 2,084/2,084 (aggregate 600,192 across 288
> scenarios, not a per-frame maximum), maximum selected PATCH count 1, 63 cache
> posts, 259,752 work bytes and 9 allocations. Real 960x600 GUI
> captures of E1M1/E1M2/E4M1/E1M6 and pistol/shotgun/plasma/rocket/flash views
> closed by WM_CLOSE with exit 0; client diffs against `--show-sprites` E1M1 were
> confined to the lower weapon region (x381..551, y414..599), and flash differed
> above the weapon (x423..545, y294..407). Owner PSprite hashes are observed
> **NOT LOCKED**; full client RGB comparison remains **NOT RUN**.
>
> M4-06 adds deterministic static picture animation: the complete 22-row pinned
> `animdefs[]` list is resolved once (9 flat + 13 texture cycles, source order,
> speed 8), and a fresh immutable per-frame snapshot applies the exact
> `pic = basepic + ((leveltime/speed + i) % numpics)` formula with the absolute
> catalog index and 64-bit intermediates. Explicit tick zero is intentionally not
> an identity phase; omitting `--leveltime` preserves the legacy identity,
> allocation-free path. Flat endpoints use the vanilla global lookup constrained
> to the current `F_START`/`F_END` namespace and 4096-byte payloads; texture
> endpoints keep first-definition `TEXTURE1`/`TEXTURE2` order; texture cycles
> containing the NoTexture index 0 are rejected. Walls and flats compose and
> deduplicate only effective frames while raw map/plane identity, BSP, clipping,
> silhouette heights, sky, sprite and PSprite resources stay untouched. Opaque
> middle/upper pegging deliberately keeps the SOURCE texture height, while the
> masked `ML_DONTPEGBOTTOM` path uses the effective frame height, matching
> `R_RenderMaskedSegRange`. Masked pending-column consumption, sprite interleaving
> and Spectre fuzz ordering are unchanged. Failures leave all 64,000 target bytes
> unchanged. `--leveltime <ticks>` (strict 0..2147483647) is opt-in for the six
> existing textured previews only.
>
> M4-06 actual Windows results: AN01-AN56 56 cases/168 assertions/0 failures;
> ANI01-ANI04 4/224/0 with **two independently generated exact 64,000-byte
> full-frame oracles** for the synthetic ANI scene: the masked-only base
> (identity/t0/t8 hashes `170D4D7B546D4BB0`, `A848BD73DB415CC7`,
> `A9DBB2F15E06FC2C`) and the ANI02 partial-masked -> world sprite -> final
> masked -> pistol PSprite overlay (t0/t8 hashes `FA1E9E2C390BEEEF`,
> `E758AD772055DE51`; 170 sprite writes, 3,000 PSprite writes, 10 partial and
> 515 final masked columns, 40 sprite/masked intersection pixels at t0; all
> 64,000 bytes equal at both phases); owner ANR01-ANR06 6/675/0 with an
> independent raw directory/`TEXTURE1`/`TEXTURE2` audit (13 active cycles,
> 9 skipped, LCM 96), independent raw flat/COLORMAP samples at E3M6 h0
> (LAVA4 raw76 -> LAVA1 73 at t0 / LAVA2 74 at t8, 13/13 samples per phase)
> and an independent raw PATCH/COLORMAP wall sample at E3M6 h0 (FIREBLU2 raw162
> -> FIREBLU1 161 / FIREBLU2 162, seg810 line229 side0 lower tier, 128x128
> mask127, rawcol231/wrapped103, row128=11, maplevel11; expected/actual
> 183/183 and 188/188). The animation-enabled owner sweep is 36 harness cases /
> 2,880 assertions over 576/576 map/heading/tick tuples with 576 repeated
> renders byte-identical: **table_changed_pairs=288, frame_changed_pairs=22,
> frame_identical_pairs=266, changed_pixels min/max/total=1/11,536/56,350,
> no_visible_material_pairs=263, visible_no_diff_pairs=3,
> selected_no_diff_pairs=3, visible_flat_pairs=22 (110,181 translated floor
> pixels over both phases), visible_middle/top/bottom/masked
> pairs=7/2/6/0**. Categories partition exactly: 263 + 22 + 3 = 288; the
> earlier lower-tier 0 was a t8-only sampling artifact (E3M6 h0 translates
> two lower tiers at t0 only). Cycle maxima are **texture=9, flat=4,
> total=13**; snapshot bytes/allocations=2,360/3, full-pipeline max
> allocations=170 and max masked+sprite/PSprite cache bytes=95,609. Clamp
> diagnostics are separate: masked rows/out-of-post 0/80, sprite 0/4,
> PSprite 0/0.
> Aggregate executable results are **1,122 cases / 8,349 assertions / 0 failures**
> without an IWAD and **1,300 / 17,034 / 0** with it. `scripts/test.ps1` passes
> **381/381** checks without an IWAD and **523/523** with it, both exit 0. Real
> 960x600 GUI frames at ticks 0 and 8 opened and closed with WM_CLOSE for E1M1
> `--show-planes` (no visible animated plane, identical frame hash) and E3M6
> `--show-sprites` (positive visible animated walls/floors; hashes
> `2E3FB75733EB4121`/`BDE18F1882E3A414`). Owner frame hashes remain observed
> **NOT LOCKED**; no real animated masked middle was found in the audited owner
> views (E1M6/E3M6 masked texture BRNSMAL2 stayed raw=effective), so that owner
> category is **NOT RUN** and remained covered synthetically at M4-06. At that
> slice full client RGB comparison and Linux x64 runtime were **NOT RUN**;
> M4-07 below supplies the Windows GUI absolute-RGB gate while Linux x64
> runtime remains **NOT RUN**. A bounded arbitrary camera-position search can
> still hit the accepted signed `$80000000` `R_ScaleFromGlobalAngle` rejection
> domain; M4-07 audited those grazing repros and retained the checked rejection,
> while its 576-configuration interior sweep renders without rejection.
> Scrolling,
> switches/buttons, dynamic lights, sprite/PSprite animation, gameplay and sound
> remain out of scope.
>
> M4-07 integrates and audits the static renderer for the prepared v0.4.0
> Windows x64 preview. Closed-door plane overwrites now require the exact
> chronological wall producer span to equal the plane band's recorded pre-tier
> producer span and the matching `ClosedTop`/`ClosedBottom` tier code; ordinary,
> wrong-tier, missing or unrelated-producer overlaps fail closed. D1-D4 legacy
> hashes are preserved (`466B9729EBBE2C09`, `D9C25DFF377662C1`,
> `D5784B5BFA12FD46`, `B13C89D757E4552B`) with 0/3/4/1 verified overlaps, and
> E4M7 padding behavior is unchanged. Masked and world-sprite out-of-post
> samples retain the bounded safe clamp and now publish up to 16 inline
> diagnostic samples; known E1M6 40 masked and E3M6 2 sprite samples remain
> exact, and the new interior sweep produced 3 masked + 8 sprite samples (0
> PSprite, separate ClampedRows 0), all independently audited against raw PATCH
> bytes and COLORMAP with 0 failures. Signed `$80000000+` grazing inputs remain
> an explicit checked rejection (two exact E1M1 repro tuples documented in
> `docs/PORTING_NOTES.md`, target unchanged, Ready=0); no masking/clamping was
> added. A permanent deterministic interior camera sweep selects 36 maps x 2
> BSP-interior positions with >=8 clearance/>=56 room height/leaf verification
> (72 positions; budget_used=3967, valid=3170, rejected tiny/not_leaf/not_interior/
> room/clearance/start 65/518/156/57/66/0) and renders all 576/576 heading
> configurations at explicit t=8 with byte-identical repeats, 747 verified
> overlaps across 3 scenarios and max allocations 218/max `SpriteWorkBytes`
> 172,792 (a partial work counter, not total renderer memory; see
> `docs/PORTING_NOTES.md`). Four
> legacy sweeps stay 288+288+288+576=1440; total 2016 configurations.
>
> M4-07 also adds opt-in `--frame-out <path>` for all seven map renderer modes:
> headless exclusive raw output of exactly 64,000 indexed bytes (Windows
> `CreateFileW(CREATE_NEW)`), no overwrite, no automatic directories, no GUI,
> partial-file cleanup and FNV-1a64 reporting. A real Windows GUI absolute-RGB
> gate compared seven cases (canonical synthetic frame, E1M1 default weapon,
> E4M1 sky/weapon, E1M6 masked/sprite/weapon, E3M6 t=0/t=8, E4M1 pistol+flash)
> against independently computed palette0 3x RGB: 0/576,000 mismatches, 0
> PrintWindow-vs-BitBlt disagreements, 960x600 client, DPI 96/unaware, monitor
> scale 150%, image probe format=32832 pitch=3840 reversedY=1; no `Video.pbi`
> change was required. A confirmed successful-frame sprite-result leak was
> fixed; private bytes now plateau (~38.75 MB) and drop to ~37.57 MB after
> cleanup with 0 failed frames. M4-07 actual Windows results: MR4-01..MR4-40
> 40 cases/504 assertions/0 failures; MRI01..MRI04 4/125/0; owner MRR01..MRR06
> 6/245/0; interior sweep 36 harness cases/665 assertions over 576/576
> configurations; BEN4-01 synthetic 1/14/0 and optional owner 1/24/0 (Windows
> QPC 10 MHz/1 us; observed synthetic warm median ~13.1 ms, owner medians
> ~14.9-16.9 ms; static render-only, not gameplay FPS). Aggregate executable
> results are **1,167 cases / 8,992 assertions / 0 failures** without an IWAD
> and **1,387 / 18,597 / 0** with it. `scripts/test.ps1` passes **423/423**
> checks without an IWAD and **582/582** with it, both exit 0.
> `--version` prints `DoomPB 0.4.0`. Owner frame hashes remain observed
> **NOT LOCKED**: isolated original-C `r_main.c`/`m_fixed.c`/`tables.c` probes
> matched `R_ScaleFromGlobalAngle` 113514 (`1BB6A`) and FixedMul/FixedDiv
> values, but full same-camera original-C frames are **REFERENCE UNAVAILABLE**
> (`sys/ipc.h`/X11 dependency), so no owner hash is locked. Linux x64 runtime
> remains **NOT RUN**. Context7 lookup was USED (`/websites/purebasic`, current
> docs served because 6.41 is not separately indexed) for drawing-buffer
> readback APIs and verified with PB 6.41 probes. M5 remains untouched.
>
> M5-01 adds a genuinely running, bounded, single-threaded **clock-only
> diagnostic** and reusable deterministic tic core without adding gameplay.
> `src/Platform/Timer.pbi` uses verified Windows `QueryPerformanceFrequency`/
> `QueryPerformanceCounter` (frequency queried once, no hardcoded 10 MHz); non-
> Windows builds fail closed with a diagnostic until a native backend is
> verified. `src/Core/TickScheduler.pbi` is an integer-only exact rational
> scheduler: `whole=delta/F`, `u=phase+rem*R`, `rawDue=whole*R+u/F`,
> `newPhase=u%F`, with checked signed-64 overflow protection, cap 8 admitted
> logic tics per pump, dropped wall-time opportunities, preserved fractional
> phase and explicit rebase/reset. `src/Game/GameClock.pbi` separates outer
> `gametic` from signed32 `leveltime`, applies pause parity once on the next
> admitted outer tic (paused outer tics advance `gametic` but not `leveltime` or
> picture time), implements quit-before-admission, pre-increment picture update
> time handoff, level reset preserving gametic/lifetime counters and full
> session reset. `src/Game/PicAnimBridge.pbi` bridges `PictureUpdateValid/Time`
> to the accepted M4-06 `PicAnimConfigInit`/`PicAnimFrameBuild` APIs; fresh or
> reset levels remain disabled identity, the first active tic requests picture
> time 0, and the handoff is a timestamp (no texture table work in the clock
> loop). `src/Game/GameLoop.pbi` is a reusable orchestrator with injectable
> clock, observer, event-pump and tick-trace procedure pointers, independent
> 60 Hz presentation cadence, terminal-unused vs dropped accounting, bounded
> wait (no busy spin, no per-tic heap allocation/string formatting) and
> transactional failure reporting with committed prefix. `src/Platform/TicWindow.pbi`
> adds an opt-in native 480x240 diagnostic window titled `DoomPB 0.4.0 - M5-01
> tic loop diagnostic` with Pause/Resume/Close controls; Pause/Resume requests
> are pending toggles and Close is honored before further tick admission.
> `DoomPB --run-tics <1..3500> [--tic-window]` is standalone (requires no IWAD,
> rejects `--iwad`, metadata/renderer, `--leveltime`, `--frame-out` and weapon
> options), uses the real clock in headless mode with no GUI/WAD/framebuffer,
> and prints a stable machine-readable `Summary:` plus detailed counters.
> `Video.pbi` and the static renderer are unchanged. Actual Windows results:
> TIC01-TIC48 48 cases/379 assertions/0 failures; TLI01-TLI04 4/161/0; owner
> TLR01-TLR02 2/44/0 (independent raw 13-cycle/96-LCM audit); full
> `scripts/test.ps1` **531/531** checks without IWAD and **693/693** with owner
> IWAD, both exit 0; executable aggregate **1,219 cases / 9,532 assertions / 0
> failures** without IWAD and **1,441 / 19,181 / 0** with owner IWAD (64
> script-referenced executables, 21 optional owner-only modes). Real headless
> QPC runs for 35/70 outer tics (and repeats) observed 10 MHz, zero drops,
> exact active/level/picture `35/35/34` and `70/70/69`, max batch 1, observed
> minimum positive sample spacing ~1.5-2.0 ms; real diagnostic-window tests
> verified 480x240 client/title, automatic completion at 70 tics, Pause/Resume
> freeze/advance invariants and Close-before-limit/during-pause `USER_QUIT`
> exit 0. Context7 lookup was USED (`/websites/purebasic`) for
> `WaitWindowEvent(timeout)` and window event APIs, verified with PB 6.41
> compiler probes and real GUI runs. Linux x64 native runtime remains **NOT
> RUN**.
>
> Missing intentionally: runtime sprite/PSprite animation, gameplay loop,
> input/movement/physics, doors/lifts/switches, dynamic lights, audio/saves/demos
> and verified Linux x64. The M4-05 weapon preview is a static settled ready
> state and diagnostic flash composite, not a firing or action tic. M5-01 is a
> clock/loop diagnostic only: no player, mobj, thinkers, ticcmd generation,
> `maketic`, input, movement, collision, doors, HUD, audio or continuous map
> rendering; `d_ticcmd.h` signed-intent widths are documented for M5-02 only.
> `<128`-height texture rows use the documented bounded

> fallback; uncovered mask0 texels follow the composed index0/mask0 policy. CPU
> timing is a static preview metric, not a Doom FPS or 35 Hz gameplay claim.
> Linux x64 runtime is **NOT RUN**. The prior owner release already has release
> tags v0.0.1-v0.3.0 (all annotated; v0.3.0 dated 2026-11-27, peeled commit
> da0a42b6fa0fb641b887070d8621ba94e0367ce5); the M4-01..M4-07 working-tree
> slices add no commit, tag, staging or push.

## Legal notice

DoomPB is not affiliated with or endorsed by id Software or ZeniMax Media.
No Doom game data is included or distributed with this project. Playing the
game will require a **legally obtained** copy of *The Ultimate Doom* (`DOOM.WAD`,
version 1.9ud) or another compatible IWAD that you own. Commercial WAD files
must never be committed to this repository.

## Requirements

- **PureBasic 6.41** (full edition) with its command line compiler
  (`pbcompiler`).
- **Windows x64** is the primary development and verification target for
  this v0.4.0 static renderer preview. **Linux x64** is a required target for 1.0; the Bash scripts exist
  but Linux runtime remains **NOT RUN** in this release.
- No third-party libraries, SDL, C/C++ engine or external game runtime.

## Building

The build scripts locate the compiler through, in order: an explicit argument,
the `PB_COMPILER` environment variable, `PATH`, then standard PureBasic
installation directories. No developer-specific absolute paths are stored in the
repository.

### Windows (PowerShell)

```powershell
# Syntax check only
./scripts/build.ps1 -Check

# Full build -> build/DoomPB.exe
./scripts/build.ps1

# Build the synthetic WAD unit tests -> build/DoomPB-WadTests.exe
./scripts/build.ps1 -Test

# Build the lookup/payload tests -> build/DoomPB-WadLumpTests.exe
./scripts/build.ps1 -LumpTest

# Build the palette/patch decoder tests -> build/DoomPB-WadGraphicsTests.exe
./scripts/build.ps1 -GraphicsTest

# Build the framebuffer/presentation tests -> build/DoomPB-WadDisplayTests.exe
./scripts/build.ps1 -DisplayTest

# Build the COLORMAP/PNAMES tests -> build/DoomPB-WadResourceTests.exe
./scripts/build.ps1 -ResourceTest

# Build the TEXTURE1/TEXTURE2 tests -> build/DoomPB-WadTextureDefsTests.exe
./scripts/build.ps1 -TextureDefTest

# Build the composite texture tests -> build/DoomPB-WadCompositeTests.exe
./scripts/build.ps1 -CompositeTest

# Build the flat/sprite tests -> build/DoomPB-WadFlatSpriteTests.exe
./scripts/build.ps1 -FlatSpriteTest

# Build the vanilla map binary tests -> build/DoomPB-WadMapTypesTests.exe
./scripts/build.ps1 -MapTypesTest

# Build the map loader/validation tests -> build/DoomPB-WadMapLoaderTests.exe
./scripts/build.ps1 -MapLoaderTest

# Build the M2 end-to-end integration tests -> build/DoomPB-M2IntegrationTests.exe
./scripts/build.ps1 -IntegrationTest

# Build the M3-01 fixed-point math tests -> build/DoomPB-FixedMathTests.exe
./scripts/build.ps1 -FixedTest

# Build the optional M3-01 fixed-point IWAD tests -> build/DoomPB-M3FixedIwadTests.exe
./scripts/build.ps1 -FixedIwadTest

# Build the M3-02 angle/geometry tests -> build/DoomPB-AngleGeometryTests.exe
./scripts/build.ps1 -GeometryTest

# Build the M3-02 synthetic geometry integration tests -> build/DoomPB-M3GeometryTests.exe
./scripts/build.ps1 -GeometryIntegrationTest

# Build the optional M3-02 geometry IWAD tests -> build/DoomPB-M3GeometryIwadTests.exe
./scripts/build.ps1 -GeometryIwadTest

# Build the M3-03 BSP traversal tests -> build/DoomPB-BspTraversalTests.exe
./scripts/build.ps1 -BspTest

# Build the M3-03 synthetic WAD/level/camera/trace integration tests -> build/DoomPB-M3BspTests.exe
./scripts/build.ps1 -BspIntegrationTest

# Build the optional M3-03 real-IWAD BSP tests -> build/DoomPB-M3BspIwadTests.exe
./scripts/build.ps1 -BspIwadTest

# Build the M3-04 projection/wall-clipping unit tests -> build/DoomPB-WallClippingTests.exe
./scripts/build.ps1 -WallClippingTest

# Build the M3-04 synthetic WAD/level/camera/visibility integration tests -> build/DoomPB-M3WallClipTests.exe
./scripts/build.ps1 -WallClippingIntegrationTest

# Build the optional M3-04 catalog-aware real-IWAD tests -> build/DoomPB-M3WallClipIwadTests.exe
./scripts/build.ps1 -WallClippingIwadTest

# Build the M3-05 wall projection/height/tier tests -> build/DoomPB-WallProjectionTests.exe
./scripts/build.ps1 -WallProjectionTest

# Build the M3-05 synthetic WAD/level/camera/frame tests -> build/DoomPB-M3WallRenderTests.exe
./scripts/build.ps1 -WallRenderIntegrationTest

# Build the optional M3-05 real-IWAD frame tests -> build/DoomPB-M3WallRenderIwadTests.exe
./scripts/build.ps1 -WallRenderIwadTest

# Build the M3-06 textured wall-column/COLORMAP tests -> build/DoomPB-WallTextureTests.exe
./scripts/build.ps1 -WallTextureTest

# Build the M3-06 synthetic texture/lighting frame tests -> build/DoomPB-M3WallTextureTests.exe
./scripts/build.ps1 -WallTextureIntegrationTest

# Build the optional M3-06 real-IWAD textured frame tests -> build/DoomPB-M3WallTextureIwadTests.exe
./scripts/build.ps1 -WallTextureIwadTest

# Build the M3-07 synthetic release integration tests (MR01-MR36, RI01-RI03)
./scripts/build.ps1 -M3ReleaseTest

# Build the optional M3-07 real-IWAD release integration tests (RI04)
./scripts/build.ps1 -M3ReleaseIwadTest

# Build the M3-07 BEN01 wall-only frame benchmark
./scripts/build.ps1 -M3ReleaseBenchmark

# Build the M4-01 visplane/flat/zlight unit tests (PL01-PL60)
./scripts/build.ps1 -PlaneTest

# Build the M4-01 synthetic combined wall+flat integration tests (PI01-PI03)
./scripts/build.ps1 -PlaneIntegrationTest

# Build the optional M4-01 real-IWAD combined walls+flats tests (PI04)
./scripts/build.ps1 -PlaneIwadTest

# Build the M4-02 sky mapping/frame/cache unit tests (SK01-SK48)
./scripts/build.ps1 -SkyTest

# Build the M4-02 synthetic sky integration tests (SI01-SI03)
./scripts/build.ps1 -SkyIntegrationTest

# Build the optional M4-02 real-IWAD sky/source-sampling tests (SI04)
./scripts/build.ps1 -SkyIwadTest

# Build the M4-03 masked midtexture/drawseg unit tests (DM01-DM64)
./scripts/build.ps1 -MaskedTest

# Build the M4-03 synthetic masked overlay integration tests (DI01-DI03)
./scripts/build.ps1 -MaskedIntegrationTest

# Build the optional M4-03 real-IWAD masked overlay tests (DI04)
./scripts/build.ps1 -MaskedIwadTest

# Build the M4-03a renderer-correctness unit tests (RC01-RC18)
./scripts/build.ps1 -RendererCorrectnessTest

# Build the M4-03a synthetic closed-door/rollback integration tests (RI01-RI03)
./scripts/build.ps1 -RendererCorrectnessIntegrationTest

# Build the optional M4-03a owner replay tests (RR01-RR05)
./scripts/build.ps1 -RendererReplayIwadTest

# Build the optional 36-map x 8-heading headless owner sweep
./scripts/build.ps1 -RendererSweepIwadTest

# Build the M4-04 static sprite rendering unit tests (SP01-SP64)
./scripts/build.ps1 -SpriteRenderTest

# Build the M4-04 synthetic sprite/masked integration tests (SPI01-SPI04)
./scripts/build.ps1 -SpriteIntegrationTest

# Build the optional M4-04 owner sprite replay tests (SPR-I01-I05)
./scripts/build.ps1 -SpriteIwadTest

# Build the optional sprite-enabled 36-map x 8-heading owner sweep
./scripts/build.ps1 -SpriteSweepIwadTest

# Build the M4-05 PSprite unit tests (PW01-PW56)
./scripts/build.ps1 -PSpriteTest

# Build the M4-05 synthetic PSprite integration tests (PIW01-PIW04)
./scripts/build.ps1 -PSpriteIntegrationTest

# Build the optional M4-05 owner PSprite replay tests (PWR01-PWR06)
./scripts/build.ps1 -PSpriteIwadTest

# Build the optional PSprite-enabled 36-map x 8-heading owner sweep
./scripts/build.ps1 -PSpriteSweepIwadTest

# Build the M4-06 picture animation unit tests (AN01-AN56)
./scripts/build.ps1 -AnimationTest

# Build the M4-06 synthetic animation integration tests (ANI01-ANI04)
./scripts/build.ps1 -AnimationIntegrationTest

# Build the optional M4-06 owner animation replay tests (ANR01-ANR06)
./scripts/build.ps1 -AnimationIwadTest

# Build the optional animation-enabled 36x8x2 owner sweep
./scripts/build.ps1 -AnimationSweepIwadTest

# Build the M4-07 renderer release unit tests (MR4-01..MR4-40)
./scripts/build.ps1 -ReleaseTest

# Build the M4-07 synthetic release integration tests (MRI01..MRI04)
./scripts/build.ps1 -ReleaseIntegrationTest

# Build the optional M4-07 owner release replay tests (MRR01..MRR06)
./scripts/build.ps1 -ReleaseIwadTest

# Build the optional M4-07 36-map interior camera sweep (576 configurations)
./scripts/build.ps1 -CameraSweepIwadTest

# Build the M4-07 BEN4-01 full static renderer benchmark
./scripts/build.ps1 -ReleaseBenchmark

# Build the M5-01 tic scheduler/GameClock unit tests (TIC01-TIC48)
./scripts/build.ps1 -TicTest

# Build the M5-01 synthetic tic loop/PicAnim bridge integration tests (TLI01-TLI04)
./scripts/build.ps1 -TicIntegrationTest

# Build the optional M5-01 owner IWAD animation-bridge tests (TLR01-TLR02)
./scripts/build.ps1 -TicIwadTest

# Explicit compiler selection
./scripts/build.ps1 -CompilerPath 'C:\Program Files\PureBasic\Compilers\pbcompiler.exe'
```

### Linux (Bash)

```bash
# Syntax check only
./scripts/build.sh --check

# Full build -> build/DoomPB
./scripts/build.sh

# Build the synthetic WAD unit tests -> build/DoomPB-WadTests
./scripts/build.sh --test

# Build the lookup/payload tests -> build/DoomPB-WadLumpTests
./scripts/build.sh --lump-test

# Build the palette/patch decoder tests -> build/DoomPB-WadGraphicsTests
./scripts/build.sh --graphics-test

# Build the framebuffer/presentation tests -> build/DoomPB-WadDisplayTests
./scripts/build.sh --display-test

# Build the COLORMAP/PNAMES tests -> build/DoomPB-WadResourceTests
./scripts/build.sh --resource-test

# Build the TEXTURE1/TEXTURE2 tests -> build/DoomPB-WadTextureDefsTests
./scripts/build.sh --texture-def-test

# Build the composite texture tests -> build/DoomPB-WadCompositeTests
./scripts/build.sh --composite-test

# Build the flat/sprite tests -> build/DoomPB-WadFlatSpriteTests
./scripts/build.sh --flat-sprite-test

# Build the vanilla map binary tests -> build/DoomPB-WadMapTypesTests
./scripts/build.sh --map-types-test

# Build the map loader/validation tests -> build/DoomPB-WadMapLoaderTests
./scripts/build.sh --map-loader-test

# Build the M2 end-to-end integration tests -> build/DoomPB-M2IntegrationTests
./scripts/build.sh --integration-test

# Build the M3-01 fixed-point math tests -> build/DoomPB-FixedMathTests
./scripts/build.sh --fixed-test

# Build the optional M3-01 fixed-point IWAD tests -> build/DoomPB-M3FixedIwadTests
./scripts/build.sh --fixed-iwad-test

# Build the M3-02 angle/geometry tests -> build/DoomPB-AngleGeometryTests
./scripts/build.sh --geometry-test

# Build the M3-02 synthetic geometry integration tests -> build/DoomPB-M3GeometryTests
./scripts/build.sh --geometry-integration-test

# Build the optional M3-02 geometry IWAD tests -> build/DoomPB-M3GeometryIwadTests
./scripts/build.sh --geometry-iwad-test

# Build the M3-03 BSP traversal tests -> build/DoomPB-BspTraversalTests
./scripts/build.sh --bsp-test

# Build the M3-03 synthetic WAD/level/camera/trace integration tests -> build/DoomPB-M3BspTests
./scripts/build.sh --bsp-integration-test

# Build the optional M3-03 real-IWAD BSP tests -> build/DoomPB-M3BspIwadTests
./scripts/build.sh --bsp-iwad-test

# Build the M3-04 projection/wall-clipping unit tests -> build/DoomPB-WallClippingTests
./scripts/build.sh --wall-clipping-test

# Build the M3-04 synthetic WAD/level/camera/visibility integration tests -> build/DoomPB-M3WallClipTests
./scripts/build.sh --wall-clipping-integration-test

# Build the optional M3-04 catalog-aware real-IWAD tests -> build/DoomPB-M3WallClipIwadTests
./scripts/build.sh --wall-clipping-iwad-test

# Build the M3-05 wall projection/height/tier tests -> build/DoomPB-WallProjectionTests
./scripts/build.sh --wall-projection-test

# Build the M3-05 synthetic WAD/level/camera/frame tests -> build/DoomPB-M3WallRenderTests
./scripts/build.sh --wall-render-integration-test

# Build the optional M3-05 real-IWAD frame tests -> build/DoomPB-M3WallRenderIwadTests
./scripts/build.sh --wall-render-iwad-test

# Build the M3-06 textured wall-column/COLORMAP tests -> build/DoomPB-WallTextureTests
./scripts/build.sh --wall-texture-test

# Build the M3-06 synthetic texture/lighting frame tests -> build/DoomPB-M3WallTextureTests
./scripts/build.sh --wall-texture-integration-test

# Build the optional M3-06 real-IWAD textured frame tests -> build/DoomPB-M3WallTextureIwadTests
./scripts/build.sh --wall-texture-iwad-test

# Build the M3-07 synthetic release integration tests (MR01-MR36, RI01-RI03)
./scripts/build.sh --m3-release-test

# Build the optional M3-07 real-IWAD release integration tests (RI04)
./scripts/build.sh --m3-release-iwad-test

# Build the M3-07 BEN01 wall-only frame benchmark
./scripts/build.sh --m3-release-benchmark

# Build the M4-01 visplane/flat/zlight unit tests (PL01-PL60)
./scripts/build.sh --plane-test

# Build the M4-01 synthetic combined wall+flat integration tests (PI01-PI03)
./scripts/build.sh --plane-integration-test

# Build the optional M4-01 real-IWAD combined walls+flats tests (PI04)
./scripts/build.sh --plane-iwad-test

# Build the M4-02 sky mapping/frame/cache unit tests (SK01-SK48)
./scripts/build.sh --sky-test

# Build the M4-02 synthetic sky integration tests (SI01-SI03)
./scripts/build.sh --sky-integration-test

# Build the optional M4-02 real-IWAD sky/source-sampling tests (SI04)
./scripts/build.sh --sky-iwad-test

# Build the M4-03 masked midtexture/drawseg unit tests (DM01-DM64)
./scripts/build.sh --masked-test

# Build the M4-03 synthetic masked overlay integration tests (DI01-DI03)
./scripts/build.sh --masked-integration-test

# Build the optional M4-03 real-IWAD masked overlay tests (DI04)
./scripts/build.sh --masked-iwad-test

# Build the M4-03a renderer-correctness unit tests (RC01-RC18)
./scripts/build.sh --renderer-correctness-test

# Build the M4-03a synthetic closed-door/rollback integration tests (RI01-RI03)
./scripts/build.sh --renderer-correctness-integration-test

# Build the optional M4-03a owner replay tests (RR01-RR05)
./scripts/build.sh --renderer-replay-iwad-test

# Build the optional 36-map x 8-heading headless owner sweep
./scripts/build.sh --renderer-sweep-iwad-test

# Build the M4-04 static sprite rendering unit tests (SP01-SP64)
./scripts/build.sh --sprite-render-test

# Build the M4-04 synthetic sprite/masked integration tests (SPI01-SPI04)
./scripts/build.sh --sprite-integration-test

# Build the optional M4-04 owner sprite replay tests (SPR-I01-I05)
./scripts/build.sh --sprite-iwad-test

# Build the optional sprite-enabled 36-map x 8-heading owner sweep
./scripts/build.sh --sprite-sweep-iwad-test

# Build the M4-05 PSprite unit tests (PW01-PW56)
./scripts/build.sh --psprite-test

# Build the M4-05 synthetic PSprite integration tests (PIW01-PIW04)
./scripts/build.sh --psprite-integration-test

# Build the optional M4-05 owner PSprite replay tests (PWR01-PWR06)
./scripts/build.sh --psprite-iwad-test

# Build the optional PSprite-enabled 36-map x 8-heading owner sweep
./scripts/build.sh --psprite-sweep-iwad-test

# Build the M4-06 picture animation unit tests (AN01-AN56)
./scripts/build.sh --animation-test

# Build the M4-06 synthetic animation integration tests (ANI01-ANI04)
./scripts/build.sh --animation-integration-test

# Build the optional M4-06 owner animation replay tests (ANR01-ANR06)
./scripts/build.sh --animation-iwad-test

# Build the optional animation-enabled 36x8x2 owner sweep
./scripts/build.sh --animation-sweep-iwad-test

# Build the M4-07 renderer release unit tests (MR4-01..MR4-40)
./scripts/build.sh --release-test

# Build the M4-07 synthetic release integration tests (MRI01..MRI04)
./scripts/build.sh --release-integration-test

# Build the optional M4-07 owner release replay tests (MRR01..MRR06)
./scripts/build.sh --release-iwad-test

# Build the optional M4-07 36-map interior camera sweep (576 configurations)
./scripts/build.sh --camera-sweep-iwad-test

# Build the M4-07 BEN4-01 full static renderer benchmark
./scripts/build.sh --release-benchmark

# Build the M5-01 TIC01-TIC48 tic scheduler unit tests
./scripts/build.sh --tic-test

# Build the M5-01 TLI01-TLI04 synthetic tic loop/PicAnim bridge tests
./scripts/build.sh --tic-integration-test

# Build the optional M5-01 TLR01-TLR02 owner IWAD mapping replay
./scripts/build.sh --tic-iwad-test

# Explicit compiler selection
PB_COMPILER=/opt/purebasic/compilers/pbcompiler ./scripts/build.sh
```

## Testing

The test scripts run a real syntax check, a real build, the synthetic WAD/map
suites (header/directory, lump lookup/payload, PLAYPAL/patch decoding,
framebuffer/presentation, COLORMAP/PNAMES, TEXTURE1/TEXTURE2 definitions,
composite wall textures, flat/sprite namespaces, vanilla map binaries, map
loader/cross-reference validation and M2 end-to-end resource/map integration),
the M3-01 fixed-point suite, the M3-02 BAM angle/exact-table/geometry suite,
the M3-02 synthetic geometry integration suite, the M3-03 BSP traversal suite
(B01-B48), its synthetic WAD/level/camera/trace integration (I01-I03), the M3-04
screen-projection/wall-clipping/occlusion suite (WC01-WC52), its synthetic
WAD/level/camera/online-visibility integration (I01-I03), the M3-05 vertical wall
projection/tier suite (WP01-WP56), its synthetic WAD/level/camera/frame
integration (WI01-WI03), the M3-06 textured wall-column/`COLORMAP` lighting suite
(WT01-WT60), its synthetic texture/frame integration (TI01-TI03), the M3-07
release integration matrix (MR01-MR36 + RI01-RI03), BEN01 wall-only frame timing,
the M4-01 visplane/real-flat/`zlight` suite (PL01-PL60), its synthetic combined
wall+flat integration (PI01-PI03), the M4-02 sky mapping/frame/cache suite
(SK01-SK48), its synthetic sky integration (SI01-SI03), the M4-03 masked
midtexture/drawseg suite (DM01-DM64), its synthetic masked overlay integration
(DI01-DI03), the M4-03a renderer-correctness unit suite (RC01-RC18), its
synthetic closed-door/rollback integration (RI01-RI03), the M4-04 sprite unit
suite (SP01-SP64), its synthetic exact-frame integration (SPI01-SPI04), the M4-05
PSprite unit suite (PW01-PW56), its synthetic overlay/rollback integration
(PIW01-PIW04), the M4-06 picture animation unit suite (AN01-AN56), its synthetic
full-pipeline integration (ANI01-ANI04), the M4-07 renderer release unit suite
(MR4-01-MR4-40), its synthetic release integration (MRI01-MRI04), the BEN4-01
full static renderer benchmark, the M5-01 tic scheduler/GameClock unit suite
(TIC01-TIC48), its synthetic loop/PicAnim bridge integration suite
(TLI01-TLI04), optional owner mapping replay (TLR01-TLR02), the real headless
QPC `--run-tics` timing/CLI matrix and actual Windows diagnostic-window
Pause/Resume/Close automation checks, and all
optional IWAD harnesses (NOT RUN without a supplied path; M4-01 PI04, M4-02 SI04,
M4-03 DI04, M4-03a RR01-RR05 and the 288-scenario sweep, M4-04 SPR-I01-I05 and
the separate sprite-enabled 288-scenario sweep, M4-05 PWR01-PWR06 and the separate
PSprite-enabled 288-scenario sweep included, plus M4-06 ANR01-ANR06 and the
separate 576-tuple animation-enabled sweep, and M4-07 MRR01-MRR06 plus the
separate 576-configuration interior camera sweep with raw `--frame-out` CLI checks),
plus smoke tests against the produced executable. They need no game data and no graphical
display for the synthetic suite; no window is opened by the automated suite
without an explicit IWAD path. `--show-title`, `--show-walls` and
`--show-textured-walls` remain owner/GUI interactive checks; Windows GUI smoke is
reported separately when a display is actually available.

```powershell
./scripts/test.ps1     # Windows; synthetic only, optional IWAD I04 NOT RUN

./scripts/test.ps1 -IwadPath 'D:\path\to\legally-owned\DOOM.WAD'
# Windows; adds read-only M3-03/M3-04 I04, M3-05 WI04, M3-06 TI04, M3-07 RI04,
# M4-01 PI04, M4-02 SI04, M4-03 DI04, M4-05 PWR01-PWR06, the PSprite-enabled
# 288-scenario sweep, all M4-07 optional suites (MRR01-MRR06, interior camera
# sweep, owner BEN4-01), frame-out CLI checks and --map-info CLI checks
```

```bash
./scripts/test.sh      # Linux; synthetic only, optional IWAD I04 NOT RUN

IWAD_PATH=/path/to/legally-owned/DOOM.WAD ./scripts/test.sh
# Linux; adds read-only M3-03/M3-04 I04, M3-05 WI04, M3-06 TI04, M3-07 RI04,
# M4-01 PI04, M4-02 SI04, M4-03 DI04, M4-05 PWR01-PWR06, the PSprite-enabled
# 288-scenario sweep, all M4-07 optional suites (MRR01-MRR06, interior camera
# sweep, owner BEN4-01), frame-out CLI checks and --map-info CLI checks
```

A test run fails with a non-zero exit code if any check fails.

## Command line

```text
DoomPB --version                         Print the version and exit.
DoomPB --help                            Print usage information and exit.
DoomPB --iwad <path> --dump-info         Print WAD header/directory metadata.
DoomPB --iwad <path> --lump-info <name>  Print one lump's index, offset and size.
DoomPB --iwad <path> --show-title        Show TITLEPIC in a 3x window.
DoomPB --iwad <path> --map-info <ExMy>   Load and validate a vanilla map.
DoomPB --iwad <path> --show-walls <ExMy> Render an M3-05 wall-only debug-color
                                        320x200 frame from the player-one start at 3x.
DoomPB --iwad <path> --show-textured-walls <ExMy>
                                        Render an M3-06 textured wall-only
                                        COLORMAP-lit 320x200 frame at 3x.
DoomPB --iwad <path> --show-planes <ExMy>
                                        Render the M4-01 combined walls+
                                        floors+ceilings frame at 3x; F_SKY1
                                        stays deferred background.
DoomPB --iwad <path> --show-sky <ExMy>
                                        Render the M4-02 combined walls+
                                        flats+episode-sky frame at 3x.
DoomPB --iwad <path> --show-masked <ExMy>
                                        Render the M4-03 combined walls+
                                        flats+sky+masked-middle frame at 3x.
DoomPB --iwad <path> --show-sprites <ExMy>
                                        Render the M4-04 static single-player
                                        Ultra-Violence world sprites plus masked
                                        interleaving at 3x.
DoomPB --iwad <path> --show-weapon <ExMy> [--weapon <name>] [--weapon-flash]
                                        Render the M4-05 static ready-state
                                        ps_weapon and diagnostic ps_flash over
                                        the world sprite/masked frame at 3x.
DoomPB --iwad <path> --show-<mode> <ExMy> --leveltime <ticks>
                                        Optional M4-06 static picture animation
                                        update time (strict decimal tics,
                                        0..2147483647) for the six textured
                                        previews; omitted = legacy identity.
DoomPB --iwad <path> --show-<mode> <ExMy> --frame-out <path>
                                        Optional M4-07 headless raw indexed
                                        capture for any of the seven map renderer
                                        modes: exactly 64,000 palette-index bytes,
                                        exclusive no-overwrite write, no GUI.
DoomPB --run-tics <count> [--tic-window]
                                        M5-01 standalone clock-only diagnostic:
                                        run exactly 1..3500 outer tics on the real
                                        monotonic clock at 35 Hz, print summary
                                        and exit; optional native 480x240
                                        Pause/Resume/Close diagnostic window.
DoomPB                                   Print the bootstrap status and exit.
```

`--dump-info` prints only container metadata (type, file size, lump count,
directory offset). `--lump-info` performs the same case-insensitive,
last-duplicate-wins name lookup as the WAD API and prints metadata only.
`--show-title` loads `PLAYPAL` and `TITLEPIC`, decodes them, composites into the
indexed framebuffer and opens a native window with a 960x600 client area
(320x200 at exact 3x nearest-neighbour). The window blocks until it is closed;
closing it exits with code 0. `--map-info <ExMy>` loads the marker plus the ten
canonical map lumps through the M2-06 loader, runs cross-reference/BSP/REJECT/
BLOCKMAP validation and prints counts and diagnostics only. None of these
options prints lump contents. A missing or malformed WAD, a missing lump, an
invalid map or a graphics failure is reported with a non-zero exit code.
`--show-planes <ExMy>` builds the same online M3 visibility/plane chronology as
the headless M4-01 frame, loads only used non-sky 64x64 flats, draws floors and
ceilings after the textured walls with `zlight[16][128]`/`COLORMAP` remapping,
and leaves `F_SKY1` regions deferred rather than substituting a flat texture.
`--show-sky <ExMy>` reuses the same wall+flat frame but draws only marked
`F_SKY1` visplane bands through the episode texture (`SKY1`-`SKY4`), with exact
vanilla angle/vertical/width-mask sampling and `COLORMAP[0]`. A frame with no
visible marked band is byte-identical to `--show-planes` and composes no sky
texture. `--show-masked <ExMy>` additionally renders the deferred masked-middle
overlay after walls, flats and sky, in reverse drawseg order with owned clip
snapshots; transparent PATCH holes preserve the underlying frame.
`--show-sprites <ExMy>` adds the static single-player Ultra-Violence THINGS
overlay with exact fixed-point projection, rotations/flip, stable far-to-near
order, drawseg clipping and masked interleaving. `--show-weapon <ExMy>` adds the
static settled ready weapon PSprites over that frame; `--weapon` selects one of
fist, pistol, shotgun, chaingun, rocket/missile, plasma, bfg or chainsaw, and
`--weapon-flash` overlays the first `flashstate` as a clearly labeled diagnostic
composite, not a firing tic. `--leveltime <ticks>` opts into M4-06 static picture
animation at an explicit evaluated Doom tic (0..2147483647); it is valid only
with the six textured previews and its omission preserves the legacy identity
frame exactly. `--frame-out <path>` is opt-in for any of the seven map renderer
modes (`--show-walls`, `--show-textured-walls`, `--show-planes`, `--show-sky`,
`--show-masked`, `--show-sprites`, `--show-weapon`), preserves `--weapon`,
`--weapon-flash` and `--leveltime` eligibility, and writes exactly the final
64,000 raw row-major palette-index bytes with no header, palette, RGB or console
text; it never overwrites an existing path, creates no parent directories, opens
no GUI, reports the indexed FNV-1a64 hash and exits. Viewing the raw file requires
the owner's WAD/PLAYPAL; keep captures in ignored build/ and never commit frames.
It is rejected with metadata-only commands and `--show-title`. Non-Windows builds fail closed in validation/writing without creating output until native exclusive-create verification; no Linux atomic/no-overwrite guarantee is claimed. None of these
previews has gameplay, runtime animation looping, firing, ammo, inventory, HUD,
sound or a game loop.

`--run-tics <count>` is the M5-01 standalone clock-only mode. `<count>` is a
strict unsigned decimal integer in `1..3500` (leading zeros accepted; empty,
signed, whitespace, fractional, junk, duplicate, zero, out-of-range and
overflow values exit `2`). It requires no IWAD and rejects `--iwad`,
`--leveltime`, `--frame-out`, `--weapon`, `--weapon-flash`, metadata and all
renderer options. Headless execution opens no window, reads no WAD, allocates no
framebuffer and uses the real Windows QPC timer with a bounded 1 ms wait. The
first sample establishes the epoch without a forced tic; the scheduler admits at
most 8 logic tics per pump (excess wall-time opportunities are reported as
`dropped`), retains the exact fractional phase, and stops at exactly the target
count (`terminal_unused` counts admitted tics not executed at the limit).
`--tic-window` is an optional single modifier that opens the native 480x240
client diagnostic window titled `DoomPB 0.4.0 - M5-01 tic loop diagnostic`
(not a map/gameplay window) with Pause/Resume/Close controls and at most 60
observer text updates/s; it closes automatically at `TICK_LIMIT`. Normal
completion or explicit window close exits `0`; timer/window/loop failure exits
`1`. The final output includes detailed fields and one stable
`Summary: mode=clock-only rate=35 requested=... executed=... gametic=...
active=... paused=... leveltime=... picture_valid=... picture_time=...
raw_due=... admitted=... dropped=... max_batch=... terminal_unused=...
unexecuted=... pumps=... presentation_updates=... coalesced=...
elapsed_units=... frequency=... stop_reason=...` line. Paused outer tics increment
`gametic` and `paused` but never `leveltime` or `picture_time`; first active tic
requests picture update time `0` (pre-increment `leveltime`), and level reset
restores disabled identity while preserving session/gametic counters.

| Exit code | Meaning |
|---|---|
| `0` | Success (including `--run-tics` `TICK_LIMIT`/`USER_QUIT`) |
| `1` | WAD could not be opened or is invalid, the lump was not found, or a timer/window/loop diagnostic failed |
| `2` | Usage error (unknown option, missing value, conflicting actions) |

## WAD API

`src/WAD/WAD.pbi` exposes the container readers used by later milestones:

```text
WADFindLump(Name)                     -> zero-based index, or -1
WADReadLump(Index, Destination, Cap)  -> #True / #False
```

- Lookup compares exactly eight raw name bytes. The query is ASCII-uppercased
  (`a`–`z` only), shorter names are NUL-padded, longer queries use their first
  eight bytes, and the last matching directory entry wins. Stored name bytes are
  never rewritten.
- Reads use a caller-owned destination buffer (`AllocateMemory`/`FreeMemory`).
  The caller guarantees `Capacity`, which must be nonnegative and at least the
  lump size. Only the lump size is written, including arbitrary binary bytes.
- Zero-length markers succeed without I/O and accept a null destination.
- Each nonempty read reopens the WAD read-only, rejects a changed file size,
  revalidates 64-bit bounds and closes the handle on every path. A short read
  may leave the destination partially modified and is reported as an error.

## Graphics API

The decoders operate on caller-loaded byte buffers and do not depend on WAD
globals, so they can be reused by a future lump cache.

```text
PaletteDecode(Bytes, Length, *PaletteSet)  -> #True / #False
PaletteReset(*PaletteSet)
PaletteCount(*PaletteSet)                  -> palette count
PaletteGetRGB(*PaletteSet, Palette, Color, *R, *G, *B)

PatchDecode(Bytes, Length, *PatchImage)    -> #True / #False
PatchReset(*PatchImage)
PatchPixelAt(*PatchImage, X, Y)            -> index, or -1
PatchOpaqueAt(*PatchImage, X, Y)           -> 0/1, or -1
```

- `PaletteSet` and `PatchImage` are caller-owned structures; zero-initialize
  them once (`ClearStructure`). `PaletteDecode`/`PatchDecode` own their internal
  buffers and replace previous data. `Reset` frees the buffers and leaves the
  structure reusable. A failed decode leaves the result empty.
- `PLAYPAL` is a sequence of 768-byte palettes (256 RGB triples). Channels are
  returned as stored, without VGA scaling or gamma. The decoder accepts up to
  256 palettes and rejects zero, negative or non-multiple-of-768 lengths.
- A patch becomes a row-major 8-bit palette-index plane plus a separate opaque
  mask (`0` transparent, `1` opaque). Pixel value 255 is an ordinary index.
  Signed `leftoffset`/`topoffset` are preserved but not applied during decoding.
  Vanilla absolute `topdelta` semantics are used; tall-patch relative offsets
  are out of scope. Dimensions are limited to 4096 and 16,777,216 pixels.
- Malformed offsets, posts, dimensions and truncations are rejected with an
  actionable error; partial output is released. `PatchLastError()` and
  `PaletteLastError()` report the last failure.

## Resource tables (M2-01)

`src/Graphics/Colormap.pbi` decodes lighting/effect translation tables:

```text
ColormapDecode(*Bytes, Length, *ColormapSet)  -> #True / #False
ColormapReset(*ColormapSet)
ColormapCount(*ColormapSet)
ColormapLookup(*ColormapSet, Map, PaletteIndex) -> 0..255 or -1
```

- The lump is a sequence of 256-byte tables of palette indices, not RGB.
  Bytes are copied verbatim; no table is synthesized or modified.
- Length must be a nonzero multiple of 256; up to 256 tables are accepted.
- Both map and palette indices are bounds-checked. The known Ultimate Doom
  `COLORMAP` has 34 tables (8,704 bytes).

`src/Graphics/PNames.pbi` decodes the ordered wall-patch name table:

```text
PNamesDecode(*Bytes, Length, *PNamesTable)    -> #True / #False
PNamesReset(*PNamesTable)
PNamesCount(*PNamesTable)
PNamesRawNameByte(*PNamesTable, NameIndex, ByteOffset)
PNamesDisplayName(*PNamesTable, NameIndex)
```

- A signed 32-bit count is followed by that many eight-byte raw names.
- Order and duplicates are preserved; bytes are never uppercased or Unicode
  converted. NUL padding and embedded NUL bytes are kept.
- Counts above 65,536 and tables whose declared bytes do not fit are rejected.
  Trailing bytes after the declared names are accepted and ignored.
- Raw access is limited to offsets 0..7; display strings stop at NUL and
  sanitize nonprintable bytes.

Both result structures are caller-owned and zero-initialized once; the decoder
owns a private copy, `Reset` frees it, and a failed decode leaves the result
empty. Neither decoder reopens a WAD or borrows the caller's input buffer.

## Texture definitions (M2-02)

`src/Graphics/TextureDefs.pbi` decodes `TEXTURE1` and optional `TEXTURE2`
definitions and resolves referenced patch names:

```text
TextureDefsDecode(*Bytes, Length, *TextureDefs)
TextureDefsReset(*TextureDefs) / TextureDefsCount / TextureDefsDisplayName
TextureDefsGetProperties(*Defs, Index, *Width, *Height, *Masked,
                         *ColumnDir, *PatchCount)
TextureDefsGetPatch(*Defs, TextureIndex, PatchIndex, *OriginX, *OriginY,
                    *PNameIndex, *StepDir, *ColorMap)

TextureCatalogDecode(*T1, T1Length, *T2, T2Length, HasT2, *Catalog)
TextureCatalogReset / Count / GetProperties / GetPatch / DisplayName
TextureCatalogFindName(*Catalog, Name)
TextureCatalogResolve(*Catalog, *PNamesTable)
TextureCatalogInvalidateResolved(*Catalog)
TextureCatalogGetResolvedPatchLump(*Catalog, TextureIndex, PatchIndex)
```

- Definitions preserve eight raw name bytes, signed width/height, raw
  `masked`, obsolete `columndirectory`, patch count and every signed 10-byte
  placement (origin, PNAMES index, stepdir, colormap). `columndirectory` is
  never dereferenced.
- `TEXTURE2` is optional: absent is success, present but malformed is failure.
  Definitions are concatenated in source order, TEXTURE1 first.
- Limits: 65,536 definitions per lump, dimensions 1..4096, 1,024 patches per
  texture and 65,536 patches total. Negative counts, truncated directories,
  offsets inside the directory, invalid dimensions and truncated placements are
  rejected.
- Texture-name lookup is eight-byte ASCII case-insensitive and scans from the
  first definition, matching `R_CheckTextureNumForName()`.
- Only referenced PNAMES entries are resolved. Resolution checks each index,
  builds the canonical patch name, calls `WADFindLump()` (last duplicate lump
  wins), rejects zero-length patches and stores only a WAD index. It is atomic:
  a failure clears all resolved indices.
- Resolved indices are tied to the currently open WAD. After `WADClose()` or
  `WADOpen()`, call `TextureCatalogInvalidateResolved()` or resolve again.
- Result structures are caller-owned and zero-initialized once; all metadata is
  privately copied. `Reset` frees it, is idempotent and is safe after failures.

## Composite wall textures (M2-03)

`src/Graphics/Texture.pbi` assembles a resolved texture definition into an owned
indexed image:

```text
TextureCompose(*Catalog, TextureIndex, *Output)
TextureImageReset(*Output)
TextureImageGetPixel(*Output, X, Y)
TextureImageIsOpaque(*Output, X, Y)
TextureImageOpaqueCount(*Output)
TextureLastError()
```

- Output is a row-major 8-bit palette-index plane plus a separate opacity mask.
  Uncovered pixels are index 0 with mask 0. Palette index 255 remains opaque.
- Patch placements are applied in definition order. Later opaque pixels
  overwrite earlier pixels; transparent source pixels leave the destination and
  mask unchanged.
- Signed `originx`/`originy` place the patch; negative and overflowing positions
  are clipped safely on all four sides. Patch internal `LeftOffset`/`TopOffset`
  are never applied again.
- The source patch is read through the existing WAD API, decoded with
  `PatchDecode`, and released immediately. The output never aliases WAD
  payloads or decoded patch buffers.
- A failed compose frees partial allocations and leaves the output empty.
  Repeated compose/reset is safe.
- The catalog must be resolved against the currently open WAD. After
  `WADClose()`/`WADOpen()`, invalidate and re-resolve the catalog.
- This is a logical row-major composition. It does not port the original
  column-cache representation or `R_GetColumn`; M3/M4 may add renderer-specific
  column access separately.

## Flats and sprites (M2-04)

`src/Graphics/Flat.pbi` discovers the vanilla flat namespace and decodes
64x64 indexed flats:

```text
FlatCatalogBuild / Reset / Count / GetEntry / NameByte / DisplayName / FindName
FlatDecode(*Bytes, Length, *FlatImage)
FlatLoad(*Catalog, RelativeIndex, *FlatImage)
FlatImageGetPixel(*FlatImage, X, Y)
FlatImageReset / FlatLastError
```

- `F_START`/`F_END` are found with the existing last-match WAD lookup and
  excluded from the catalog. The interior range is preserved in directory
  order; nested zero-length markers inside the range remain visible as metadata,
  matching vanilla's inclusive index space.
- A flat payload must be exactly 4,096 bytes. It is copied into owned storage,
  row-major 64x64, with no header, mask, RGB conversion or scaling. Index 255 is
  valid.
- Flat name lookup is namespace-constrained and the last matching flat in the
  range wins. Vanilla `R_FlatNumForName` uses a global WAD lookup minus
  `firstflat`; the two differ only for unusual cross-namespace name collisions.
- Empty ranges are valid (count 0). Missing or reversed markers fail clearly.
  Wrong-size interior entries are rejected at decode.

`src/Graphics/Sprite.pbi` discovers the vanilla sprite namespace and assembles
strict frame/rotation tables:

```text
SpriteCatalogBuild / Reset / Count / GetEntry / NameByte / DisplayName
SpriteCatalogGetPatchInfo(*Catalog, Index, *Width, *Height, *Left, *Top)
SpriteBuildFrames(*Catalog, SpriteID, *FrameSet)
SpriteFrameGet(*FrameSet, FrameIndex, Rotation1To8, *WadIndex, *Flip)
SpriteFrameSetReset / SpriteLastError
```

- `S_START`/`S_END` markers are excluded; every interior lump retains its raw
  eight-byte name, absolute WAD directory index and size in physical order.
  Catalog lookup never re-resolves names through `WADFindLump`, so duplicate
  names elsewhere cannot redirect an entry.
- Names follow vanilla `R_InstallSpriteLump`: bytes 0..3 are the sprite ID,
  byte 4 is frame `A`..`A`+28 (0..28), byte 5 is rotation `0`..`8`; a nonzero
  byte 6 starts a second frame/rotation pair in bytes 6/7 using the same lump
  with horizontal flip.
- Rotation 0 fills all eight views and conflicts with explicit rotations.
  Explicit rotations require all eight slots. Duplicate slots, mixed rot=0,
  incomplete rotations and missing intermediate frames fail strict frame
  assembly for the requested ID, without invalidating the catalog.
- Patch header metadata (`width`, `height`, signed `leftoffset`/`topoffset`) is
  read only after a size check; full post decoding remains the job of the
  existing `PatchDecode`.
- Frame sets store absolute WAD indices and flip flags, not payload pointers.
  Catalog indices are tied to the current WAD and require an explicit rebuild
  after `WADClose()`/`WADOpen()`.

## Vanilla map binary decoders (M2-05)

`src/Map/MapTypes.pbi` defines exact-sized native records (not packed overlays),
magnitudes and constants (`NF_SUBSECTOR`, `ML_*`). `src/Map/MapDecode.pbi`
decodes the eight fixed-record lumps plus REJECT; `src/Map/Blockmap.pbi` handles
BLOCKMAP.

```text
MapThingsDecode/Reset/Count/Get
MapLinedefsDecode/Reset/Count/Get
MapSidedefsDecode/Reset/Count/Get/NameByte/DisplayName
MapVertexesDecode/Reset/Count/Get
MapSegsDecode/Reset/Count/Get
MapSubsectorsDecode/Reset/Count/Get
MapNodesDecode/Reset/Count/Get/ChildIsSubsector/ChildIndex
MapSectorsDecode/Reset/Count/Get/NameByte/DisplayName
MapRejectDecode/Reset/Size/RawByte/GetBit
MapBlockmapDecode/Reset/Header/GetCell/GetLine
```

- Record strides: THINGS 10, LINEDEFS 14, SIDEDEFS 30, VERTEXES 4, SEGS 12,
  SSECTORS 4, NODES 28, SECTORS 26. Lengths must be exact multiples; partial
  trailing bytes are rejected. Zero-length tables are valid empties.
- Signed fields are sign-extended, unsigned fields (flags, vertex/sector words,
  seg angle, node children, subsector counts) keep all 16 bits. LINEDEF
  `sidenum[1] = -1` stays signed. All three SIDEDEF names and both SECTOR pic
  names keep raw eight-byte arrays.
- NODES preserve raw children and bbox order top/bottom/left/right. Helpers
  expose `NF_SUBSECTOR` and the masked child index without graph traversal.
- `REJECT` keeps an owned raw copy. `MapRejectGetBit` takes the sector count
  explicitly, validates indices and returns LSB-first matrix bits.
- `BLOCKMAP` uses unsigned 16-bit **word** offsets. Decode validates the header,
  every referenced list (zero dummy, 0xFFFF terminator), bounds and a work
  budget. Cells may share or reorder list offsets; trailing unreferenced words
  are allowed.
- Cross-lump reference validation (vertex/sector indices, BSP child ranges,
  REJECT size vs sectors, BLOCKMAP line ranges) is performed by the M2-06
  loader/validator described below.
- Result objects are caller-owned and zero-initialized once; decode owns private
  copies, Reset is idempotent, and failures clear previous output.
- Caps: 65,536 records/type, 1,048,576 blockmap cells and 16,000,000 scanned
  list words. These are project safety limits, not Doom format limits.

## Map loading and validation (M2-06)

`src/Map/MapLoader.pbi` assembles a level from the currently open WAD;
`src/Map/MapValidate.pbi` derives links and validates them;
`src/Map/MapLevel.pbi` owns the resulting object.

```text
MapCanonicalName(Name) -> "E#M#" or ""
MapLevelLoad(Name, *Level)              ; requires an open WAD
MapLevelReset(*Level)
MapLevelIsReady(*Level)
MapLevelGetLinedefLinks(*Level, Line, *Front, *Back)
MapLevelGetSegLinks(*Level, Seg, *Line, *Side, *Front, *Back)
MapLevelGetSubsectorSector(*Level, Subsector)
MapLevelGetBspRoot(*Level, *RootIsSubsector, *RootIndex)
MapLevelGetSectorLineCount(*Level, Sector)
MapLevelGetSectorLine(*Level, Sector, Ordinal, *LineIndex)
MapLevelValidateResources(*Level, *Flats, *Textures)   ; optional binding
```

- The map marker is found with the normal last-duplicate-wins lookup and must be
  zero-length. The next ten directory entries must be THINGS, LINEDEFS,
  SIDEDEFS, VERTEXES, SEGS, SSECTORS, NODES, SECTORS, REJECT, BLOCKMAP in that
  order, compared as raw eight-byte names.
- Only the `E#M#` form (four ASCII characters, case-insensitive) is accepted;
  `MAPxx` is outside M2-06. Load is transactional: any decode or validation
  failure resets the whole target level, and a successful load has no pointers
  into WAD buffers or resource catalogs.
- Reference checks cover linedef vertices and sidedefs, sidedef sectors,
  two-sided lines without a back side, seg vertices/linedefs/sides, nonempty
  subsector ranges, and BSP child/leaf indices. Zero nodes are allowed only with
  exactly one subsector; otherwise the root is the last node.
- BSP reachability is an iterative DFS with explicit node/slot stacks and
  three-state coloring, so deep trees cannot overflow the call stack and cycles
  are rejected. Unreachable nodes/subsectors are reported as diagnostics.
- `REJECT` must contain at least `ceil(sectors^2 / 8)` bytes. Every BLOCKMAP
  referenced linedef must be below `NumLinedefs`; the cell count is derived from
  the validated header.
- Derived links are caller-owned integer arrays: front/back sector per linedef,
  front/back sector per seg, sector per subsector and per-sector linedef
  membership (prefix offsets plus a flat list, deduplicating a back side that
  names the same sector). `MapLevelValidateResources` is optional and looks up
  flats and `-`/NUL-free wall texture names in already decoded catalogs.
- `--map-info <ExMy>` prints marker index, record counts, REJECT requirement,
  BLOCKMAP dimensions, BSP root and reachability, or exits 1 with a diagnostic.

## M2 integration and release acceptance (M2-07)

`tests/integration/m2_release_tests.pb` orchestrates the existing M1/M2 APIs
without duplicating parsers. It covers 32 synthetic scenarios (E01-E32) plus
three lifecycle integration cases (I01-I03):

- WAD directory -> `PNAMES`/`TEXTURE1`/`TEXTURE2` -> resolved patches ->
  composed wall textures; flat namespaces and `FlatLoad`; sprite frame metadata
  and paired-flip handling.
- Ten-lump map load, cross-reference/BSP/REJECT/BLOCKMAP validation, and the
  actual `MapLevelValidateResources` call with both catalogs.
- `TEXTURE1` first-definition precedence, last-match patch lumps, namespace
  isolation, malformed patch/flat/PNAMES/TEXTURE failure paths.
- Ownership after `WADClose`, explicit `TextureCatalogInvalidateResolved` after
  reopen, fresh resolution on WAD B, and deterministic A -> B -> A results.
- Canonical FNV-1a64 metadata checksums built only from explicit
  little-endian fields (never pointers, padding or structure bytes).
- Legacy CLI smoke checks (`--version`, `--help`, `--dump-info`, `--lump-info`)
  and documented failure exit codes.

Passing an optional WAD path runs I04 against a legal local IWAD read-only:

```text
DoomPB-M2IntegrationTests.exe <path-to-DOOM.WAD>
```

I04 decodes `PLAYPAL`/`COLORMAP`, resolves all 287 wall textures, composes them
(3,595,870 opaque pixels on the known 1.9ud fixture), builds 111 interior flats
and 764 sprite entries, then loads E1M1/E1M2/E4M1 and calls
`MapLevelValidateResources` with both catalogs. It reports reference/distinct
counts and stable metadata checksums. The IWAD is never modified, and no game
content or reconstructed images are written.

Known limitations in the current partial-M4 working-tree scope: single-IWAD
operation, no PWAD overlay support, no generic `LumpCache`, static world sprites
and static settled PSprites only (no sprite/weapon animation, actions or firing),
no gameplay/audio/saves/demos, no
verified Linux runtime and no independent same-camera C full-frame comparison.
The M4 slices draw textured
walls, flats, episode sky, deferred masked middles, static world sprites and the
two ordered player-weapon slots; `--show-walls` and
`--show-textured-walls` remain wall-only previews. Closed-door source-legal
wall/plane overlaps are explicitly counted and are the only permitted
plane-over-wall overwrite. Owner hashes remain observed **NOT LOCKED** until an
independent same-camera C comparison is available.

## Fixed camera and deterministic BSP traversal (M3-03)

`src/Renderer/Camera.pbi` carries the original renderer's fixed position and raw
BAM heading in a caller-owned structure without mutating game/renderer globals:

```text
BspCameraSetMapUnits(*Camera, X.q, Y.q, HeadingRaw.q)
BspCameraSetFixed(*Camera, X.l, Y.l, HeadingRaw.q)
BspCameraReset(*Camera)
BspCameraGet(*Camera, *X.Long, *Y.Long, *Heading.Quad)
BspCameraLastError()
```

- X/Y are signed 16.16 fixed-point `.l` values. Map-unit creation uses checked
  `FixedFromIntChecked` (signed C-SHORT domain) and is transactional.
- Heading is a canonical raw **unsigned** 32-bit BAM `.q` value in
  `0..$FFFFFFFF`, so `ANG180`/`ANG270` are stored as 2147483648/3221225472, not
  negative signed integers. M3-03 cull-free traversal depends only on X/Y; the
  heading is retained for later projection work.
- The camera owns no heap memory; `Reset` makes a reusable empty (not ready)
  object and is idempotent. It is not a player actor: no input, `viewz` or 35 Hz
  simulation state.

`src/Renderer/BSP.pbi` walks a **ready validated `MapLevel`** from that camera:

```text
BspTraceBuild(*Level.MapLevel, *Camera.BspCamera, *Trace.BspTrace)
BspTraceReset(*Trace.BspTrace)
BspTraceCount(*Trace.BspTrace)
BspTraceGet(*Trace, EventIndex, *Kind, *Subsector, *Seg, *Sector,
            *Linedef, *Side, *FrontSector, *BackSector)
BspTraceLastError()
```

- Root comes from `MapLevelGetBspRoot`: node maps use the last node index,
  zero-node/one-subsector maps use subsector 0 (the safe equivalent of original
  `R_RenderBSPNode(-1)`). Node 0 is never assumed.
- At each node the near child is chosen by the existing exact
  `GeometryPointOnNodeSideChecked`; near subtree is processed first, then the far
  subtree **always** in this phase. C recursion is replaced by an explicit bounded
  LIFO stack (`nodeCount+2` capacity); no recursive call or unbounded allocation.
- One chronological event stream: `SUBSECTOR` entry (derived sector, irrelevant
  fields `-1`) followed by one `SEG` event per canonical increasing
  `firstseg..firstseg+numsegs-1`, carrying absolute seg, owning leaf, derived
  sector, linedef, side and front/back sectors (`BackSector=-1` one-sided).
- The trace deep-copies every numeric event and never retains MapLevel/stack/WAD
  pointers; it survives `MapLevelReset`/`WADClose`. Builds are transactional: a
  null/unready/corrupt input, geometry overflow, stack/work/event budget
  exhaustion or OOM leaves a valid empty trace with diagnostics; camera/level are
  unchanged. Initial event storage is bounded by conventions `subCount+segCount`,
  with caps of 1,000,000 events and 4,000,000 stack push/pop work items.
- Non-cyclic shared-child DAG nodes are followed repeatedly under those budgets,
  matching original recursion's occurrences instead of silent deduplication;
  M2 still rejects cycles.
- **No `R_CheckBBox`/FOV/solidsegs occlusion**: `viewangletox`, `clipangle` and
  evolving `solidsegs` do not exist yet, so this trace is a chronological BSP walk
  rather than a visible-surface list and the counter reports zero occlusion skips.
  Absolute screen-space visibility must not be inferred from it. Wall projection,
  clipping, drawsegs and a faithful `R_CheckBBox` belong to later M3-04 work.
- `DoomPB.pb` includes the modules for compile coverage only; ordinary startup
  does not load a map, create a camera or start rendering traversal.

## Screen projection and visible wall intervals (M3-04)

`src/Renderer/Projection.pbi` computes the original `R_InitTextureMapping`
tables once from the pinned `finetangent` data for the canonical 320-column
logical view:

```text
ProjectionInitClassic(*Projection)
ProjectionReset(*Projection)
ProjectionIsValid(*Projection)
ProjectionGetConstants(*Projection, *Width, *Height, *CenterX, *CenterY,
                       *CenterXFixed, *CenterYFixed, *ProjectionFixed,
                       *FocalLength, *FieldOfView)
ProjectionGetViewAngleToX(*Projection, FineIndex, *X)
ProjectionGetPreViewAngleToX(*Projection, FineIndex, *X)
ProjectionGetXToViewAngle(*Projection, ScreenX, *RawAngle.Quad)
ProjectionGetClipAngle(*Projection, *RawAngle.Quad)
ProjectionGetTableCounts(*Projection, *ForwardCount, *InverseCount, *PreCount)
ProjectionLastError()
```

- Immutable owned tables: 4096 normalized `viewangletox`, 4096 retained
  pre-fencepost entries for diagnostics and 321 `xtoviewangle`; explicit checked
  4096/321 indexes and the original 320/200/160/100/centerfocal constants.
- `clipangle` is `xtoviewangle[0]` as a raw unsigned BAM `.q` value; no floating
  tangent/degrees projection, no renderer globals and no per-frame table rebuild.

`src/Renderer/ClipSegs.pbi` owns bounded solid/pass screen interval state:

```text
ClipStateBeginFrame(*ClipState, Width)
ClipStateReset(*ClipState)
ClipSolidSegment(*ClipState, First, Last, Subsector, Seg, Linedef, Side,
                 FrontSector, BackSector)
ClipPassSegment(...same...)
ClipStateGetRange / ClipStateGetSpan / ClipStateGetStats / ClipStateIsValid
```

- Inclusive columns and the original emission order are reproduced.
- Two fixed sentinels never move; the original sentinel extension/deletion is
  replaced by checked real-post insertion and compaction between them. The
  screen-domain emitted subspans/coverage are identical; only private storage
  representation differs. Tiny widths 1..320 are independently tested.
- Every operation pre-reserves growth/caps and is transactional: a bad range or
  allocation leaves ranges/spans unchanged. Caps: width 320, 1024 real posts and
  1,000,000 published spans.

`src/Renderer/WallVisibility.pbi` connects projection, clipping, source identity
and the online BSP walk:

```text
WallVisibilityBuild(*Level.MapLevel, *Camera.BspCamera, *Projection.Projection,
                    *Flats.FlatCatalog, *Textures.TextureCatalog,
                    *Result.WallVisibilityResult)
WallVisibilityAddLine(...same ownership..., *ClipState, Subsector, Seg,
                      *Outcome, *Emitted)
WallCheckBBoxCore(*Level, *Projection, *Clip, NodeIndex, BoxIndex, X, Y,
                  HeadingRaw, *Verdict)
WallBoxPosition(CameraX, CameraY, Top, Bottom, Left, Right,
                *BoxX, *BoxY, *BoxPos)
WallVisibilityGetSpan(...),
WallVisibilityGetStats(21 aggregate counters),
WallVisibilityCount/IsValid/Reset/LastError
```

- `R_AddLine` source order and EXACT unsigned 32-bit angles/wrap are preserved:
  strong backface `span>=ANG180`; strong left/right two-clipangle checks; exact
  `viewangletox` columns; inclusive `[x1,x2-1]`; backface/FOV/zero-width/empty
  rejects classified before SOLID/PASS clipping.
- One-sided and closed-door walls are SOLID; unequal floor/ceiling planes or
  other two-sided differences are PASS; identical planes+light and an absent
  middle texture are the original non-publishing empty trigger line. Heights use
  signed map units exactly as original monotonic comparisons.
- Identity: with decoded catalogs the original resolved flat/texture equality and
  `midtexture==0` semantics are reproduced (including the first-texture-index-0
  quirk). Without catalogs only an already validated map's canonical raw
  eight-byte comparison is used; malformed/flat/middle slots cannot falsely make
  an opaque wall transparent or invent a catalog index.
- Full `R_CheckBBox`: `boxpos=(boxy<<2)+boxx`, box-inside/tie/checkcoord corner
  selection, camera-relative angles, live solidsegs range scan. The unreachable
  C placeholder/trailing rows are encoded for test coverage but if ever requested
  return conservative VISIBLE/UNKNOWN, never a degenerate hidden verdict.
- Online near-first walk: explicit checked stack; a node's far bbox is tested only
  after the complete near subtree updates occlusion. OCCLUDED prunes only the far
  visit; `OcclusionSkips` counts far subtree pruning distinctly from M3-03's
  always-zero cull-free counter. Caps: 4,000,000 work items, 1,000,000 spans.
- `WallVisibilityResult` deep-copies ordered `WallSpan` records
  (`Subsector/Seg/Linedef/Side/Front/Back/FirstX/LastX/Solid|Pass`) and every
  counter; it never retains map/catalog/camera/clip pointers and survives
  `MapLevelReset`/`WADClose`. Failure leaves a valid empty result and diagnostics;
  map/camera/projection owners remain intact.
- Counter semantics: `SolidCandidates`/`PassCandidates` are each processed seg's
  `R_AddLine` SOLID/PASS **classification outcomes**, not visible span records.
  A candidate can emit zero fragments when its interval is already fully covered,
  or multiple uncovered fragments when live occlusion clips it. `EmittedFragments`
  always equals the `WallSpan` count; candidates plus all reject outcome classes
  (empty/backface/FOV/zero-width) reconcile `ProcessedSegs`. Owner M3-04 examples:
  E1M1 23/15 candidates -> 35 spans; E1M2 42/33 -> 54; E4M1 26/55 -> 69 (candidate
  totals exceed spans because fully covered candidates emit nothing).

M3-04 **does not draw**: it publishes headless numeric screen-column intervals
and visibility counters, not a framebuffer, `drawsegs`, vertical wall projection,
column stepping/textures, planes, sky, sprites or screenshots. Ordinary startup
does not load a map or run this traverse (`DoomPB.pb` includes modules for compile
coverage only).

Test/owner evidence at this increment (Windows x64, PureBasic 6.41): WC01-WC52
52 cases / 474 assertions / 0 failures; synthetic I01-I03 3/115/0; optional
owner-IWAD I04 1/117/0. Owner E1M1: online 49 nodes / 32 leaves / 103 segs / 35
spans, 18 occlusion skips, span FNV `74B485154CE29B0B`; E1M2: 69/42/151/54, 28
skips, `8AC0627513C4B619`; E4M1: 49/40/159/69, 10 skips, `9FD0B15A0F33197E`.
All three maps live-pruned a far subtree and every span matched decoded source
identity/kind; repeated/Reset builds were identical; the IWAD stayed unchanged
(12,408,292 bytes, MD5 `c4fe9fd920207691a9f493668e0a2083`).

## Framebuffer and presentation

`src/Graphics/FrameBuffer.pbi` is platform-independent and owns a row-major
8-bit palette-index plane:

```text
FrameBufferCreate(*Fb, Width, Height)
FrameBufferReset(*Fb)
FrameBufferClear(*Fb, PaletteIndex)
FrameBufferSetPixel(*Fb, X, Y, PaletteIndex)
FrameBufferGetPixel(*Fb, X, Y)
FrameBufferBlitPatch(*Fb, *PatchImage, X, Y)
FrameBufferConvertRGBA(*Fb, *PaletteSet, PaletteIndex, *Destination, Capacity)
FrameBufferScaleNearestRGBA(*Fb, *PaletteSet, PaletteIndex, Scale, *Destination, Capacity)
```

- `FrameBuffer` is caller-owned and zero-initialized once; `Create` owns the
  index plane, `Reset` frees it and is idempotent. Failed creation leaves an
  empty framebuffer.
- Patch blits honor the opaque mask: masked pixels never overwrite the
  destination. Clipping is safe at all four edges; a fully offscreen blit is a
  successful no-op. Patch origin offsets are metadata, not applied implicitly.
- Conversion emits canonical row-major RGBA bytes (`R, G, B, 255`) from palette
  0..255 values with no scaling, gamma or colour-space changes.
- `FrameBufferScaleNearestRGBA` maps every source pixel to an exact
  `Scale x Scale` block. The window uses scale 3, so 320x200 becomes 960x600.
  That is square-pixel 8:5, **not** the historical CRT 4:3 stretch.

`src/Graphics/Video.pbi` is the only module that touches window/image APIs. It
creates a centered native window, uploads the RGBA buffer respecting
`DrawingBufferPitch()`, `DrawingBufferPixelFormat()` and
`#PB_PixelFormat_ReversedY`, displays the image through `ImageGadget()` and
waits for `#PB_Event_CloseWindow` without a busy loop. All window, image and
RGBA resources are released on close and on every failure path. Automated tests
do not open a window; visual acceptance of the title screen remains an owner
check.

## M3-07 integration and prepared v0.3.0 release scope

`tests/integration/m3_release_tests.pb` reuses the existing verified pipeline and
adds 36 focused synthetic acceptance cases MR01-MR36 plus the three full-pipeline
cases RI01-RI03. `m3_release_iwad_tests.pb` is optional RI04 for the owner's legal
IWAD (E1M1/E1M2/E4M1, read-only, `NOT RUN` cleanly without a path).
`m3_release_benchmark.pb` is BEN01 cold end-to-end and warmed textured/debug
wall-frame timing under a verified 10 MHz/1 us Windows QPC clock.

Actual Windows results with the known local Ultimate Doom 1.9ud fixture:

- Synthetic release: 39 cases/444 assertions/0 failures, exit 0. Owner RI04:
  1 case/149 assertions/0 failures, exit 0.
- Frozen M3-04 visibility/counter fingerprints and M3-05 debug frame hashes are
  preserved; synthetic TI01/TI02 fixture hashes remain unchanged.
- Owner textured FNV observations remain `183BA53FCECECBC8`, `835A0339A38B190E`
  and `03B5C8CFA517FC7E` after byte-for-byte repeat checks. Status is **NOT
  LOCKED**: independent raw-patch composition, exhaustive raw COLORMAP and
  bounded first-span samples agree, but no complete same-camera original-C
  wall-only image comparison is available; E1M1 lacks a safe one-sided
  first-span middle for the bounded pixel oracle.
- GUI smoke opened/closed TITLEPIC, M3-05 debug and M3-06 textured windows at an
  exact 960x600 client area for all three maps; captures remain ignored. This is
  visual/window evidence, not raw-pixel identity.
- Benchmark: separate cold (2 warmup + 11 measured) and warm textured (20 +
  100 measured) / warm debug (10 + 100 measured) runs; timings are host-specific
  and not a Doom FPS claim. Pre-column allocations stay fixed (cache 8 + five
  frame resources for the synthetic TI02 scene) and compose only three unique
  textures; no per-column allocation/compose/WAD read exists in the draw source.

Actual post-bump regression after the version/script/doc edits: owner-path
`scripts/test.ps1` **239/239 checks, exit 0**; synthetic-only
`scripts/test.ps1` **175/175 checks, exit 0**. Executable-level aggregate was
**732 cases / 6,106 assertions / 0 failures** synthetic and **740 cases /
6,913 assertions / 0 failures** owner mode (M2 owner `36/240` replaces its
synthetic `35/221`; optional owner harnesses counted only when executed). Frozen
and new fixtures stayed unchanged. BEN01 timings vary per host/run; representative
post-bump runs observed cold (min/median/p95/mean us) `7910/8136/8297/8126` and
`8461/8528/8682/8547`, warm textured `5899/6103/6287/6168` and
`6422/6628/6758/6634`, warm debug `369/390/399/389` and `370/389/405/390`; these
are host-specific wall-only preview metrics, not a game FPS claim.

CHANGELOG/DEVELOPMENT_PLAN/PORTING_NOTES record the same scoped results. The
version was raised from `0.2.0` to `0.3.0` only after the mandatory gates, and
the full regression/CLI/GUI checks were rerun after the version change. Linux
x64 runtime remains **NOT RUN**. The owner decides whether to stage, commit and
tag.

## M5-01 monotonic timer, scheduler and clock-only loop

The M5-01 core is split into platform-independent and platform adapters:

- `src/Core/TickScheduler.pbi`: `TickSchedulerInit`, `TickSchedulerReset`,
  `TickSchedulerRebase`, `TickSchedulerPlan`, `TickSchedulerLimitPlan`,
  `TickSchedulerNextDueDelay`, `TickSchedulerWaitMilliseconds`. Domain:
  `1 <= rate <= 1000`, `rate <= frequency <= 10^12`, nonnegative signed-64
  counter/counters; every multiplication, phase accumulation, raw/admitted/
  dropped/pump/drop-event cumulative counter and wait conversion is checked
  before the sample transaction commits. First sample sets baseline/phase 0
  with zero due; zero delta emits zero tics and preserves phase; a delta exactly
  on a rational boundary emits a tic; partitions of the same total elapsed time
  produce identical admitted/phase results without drops. Cap is exactly 8
  admitted logic tics per pump, with `rawDue = admitted + dropped` and
  `admitted = executed + terminalUnused` on normal/limited pumps. Explicit
  rebase discards phase/loading time while preserving cumulative accounting; a
  backward or invalid sample never implicitly rebases.
- `src/Platform/Timer.pbi`: `TimerInit`, `TimerReadSample`,
  `TimerMeasureGranularity`, `TimerReset`. Windows uses
  `QueryPerformanceFrequency` once and `QueryPerformanceCounter` per sample
  through `kernel32.lib`; returns checked nonnegative signed-64 counter plus
  exact frequency. Non-Windows compiles a fail-closed adapter with a clear
  diagnostic (no wall-clock or unverified fallback). Granularity reports
  observed positive sample spacing separately from the counter frequency.
- `src/Game/GameClock.pbi`: caller-owned validated state (`GameTic.q`,
  `LevelTime.l`, `Paused.l`, `PictureUpdateValid.l`, `PictureUpdateTime.l`,
  `PausePendingParity.l`, `QuitPending.l`, active/paused lifetime and level
  counters, session/level identities). `GameClockInit`,
  `GameClockRequestPauseToggle`, `GameClockRequestQuit`,
  `GameClockLevelReset`, `GameClockResetSession`, `GameClockStep` and
  `GameClockStateHash` (explicit little-endian canonical FNV-1a64 fields, no
  raw struct memory). Pause requests are parity toggles applied once before the
  next admitted outer tic, not repeatedly across a catch-up batch. Active tics
  set picture valid/time = old `leveltime` then increment `leveltime` and
  `gametic`; paused tics increment `gametic` only. `leveltime` is signed32
  nonnegative and active overflow beyond `2147483647` is rejected transactionally
  leaving all fields/pending controls untouched; quit returns
  `GAMECLOCK_StepQuit` without mutation.
- `src/Game/PicAnimBridge.pbi`: `PicAnimBridgeConfigFromClock` and
  `PicAnimBridgeBuildFrame` call the accepted M4-06 APIs only when a snapshot is
  needed; disabled/invalid picture state builds allocation-free identity, and
  enabled state uses `PictureUpdateTime`. No table work runs inside
  `GameClockStep`/`GameLoopRun`.
- `src/Game/GameLoop.pbi`: `GameLoopInit`, `GameLoopReset`, `GameLoopRun` with
  injectable clock read, observer, event pump and test/tick-trace procedure
  pointers. Per pump: bounded event pump (at most 64 events in the window
  adapter), clock sample, scheduler plan, target-limited admitted outer tics,
  independent 60 Hz presentation observer (at most one update/pump with
  `coalesced` opportunities), bounded wait/yield. Reports stop reason
  `TICK_LIMIT`/`USER_QUIT`/`ERROR`, failure stage, committed prefix and separate
  `unexecuted` plan count. No per-tic heap allocation, string formatting or
  busy-spin in the normal path.
- `src/Core/RunTicsParse.pbi`: strict `ParseRunTicsCount` parser used by the
  application CLI.
- `src/Platform/TicWindow.pbi`: separate diagnostic text window (480x240 client,
  native PB `TextGadget`/`ButtonGadget`); `Video.pbi` and the static renderer
  are unchanged. Pause/Resume buttons are gated by effective paused state and
  become pending toggles; Close/#PB_Event_CloseWindow stops before further tick
  admission. All resources close on normal/error paths and reset is idempotent.
- `scripts/gen_tic_scheduler_golden.py` independently generates
  `tests/fixtures/m5_tic_scheduler_golden.pbi` using Python arbitrary-precision
  integers only (`divmod(phase+delta*rate, F)`, no production import/float),
  11 scenarios / 218 rows, including boundaries, 30/60/144/240-like
  partitions, irregular partition, large epoch near INT64_MAX, stall drop,
  terminal limit, pause/reset/rebase, zero delta, small and nonintegral
  frequency; regeneration is byte-identical (fixture SHA256
  `00E5424981A6898A303F072603D1AC3EAF1D67CF5E7FB3DC2BF46056F8538B5C`,
  generator SHA256
  `D75B421B19DD7DAE6E5537C62305D11E0D9D73BDEF6AB0A307CE3B49870BD0D4`).

M5-02+ (keyboard/mouse input, `ticcmd_t`/`G_BuildTiccmd`, `maketic`,
player/mobj, physics, collision, thinkers, doors/specials, HUD/audio, runtime
world rendering) remain unimplemented. Linux x64 native runtime remains
**NOT RUN**; the Bash scripts are syntax-checked only under Git Bash.

## Repository layout

```text
src/        PureBasic sources (DoomPB.pb is the entry point)
src/Core/   shared primitives (little-endian decoding, later fixed-point math)
src/WAD/    WAD container reader, name lookup and payload reads
src/Graphics/ decoders, indexed framebuffer and window presentation
tests/unit/ self-contained tests with synthetic, generated fixtures
scripts/    build/test scripts for Windows (PowerShell) and Linux (Bash)
docs/       development plan, porting notes and task descriptions
build/      generated executables (ignored by Git)
local-data/ game data you own, e.g. DOOM.WAD (ignored by Git)
```

## License

DoomPB is licensed under the **GNU General Public License version 2 only**
(`GPL-2.0-only`). See [LICENSE](LICENSE). Ported engine code will retain the
original id Software copyright and license notices.
