# Changelog

All notable changes to DoomPB are recorded here. The project is licensed under
GPL-2.0-only; commercial Doom game data is never included.

## [Unreleased] - M5-01 clock-only loop, monotonic timer & deterministic tics (working tree, version unchanged 0.4.0)

M5-01 adds a bounded, single-threaded, single-player **clock/loop diagnostic**
and reusable deterministic tic core on top of the owner-accepted v0.4.0 static
renderer baseline. It is not a playable game, not M5-02+, and adds no player,
mobj, thinkers, `ticcmd_t`/`G_BuildTiccmd`, `maketic`, input, movement,
collision, doors, HUD, audio or continuous world rendering. Application version
remains `0.4.0`; no existing tag is moved; no commit/tag/staging/push was
performed by the implementation agent.

### Added

- `src/Core/TickScheduler.pbi`: pure integer-only exact rational fixed-timestep
  scheduler (35 Hz logic / 60 Hz independent presentation reuse). Formula
  `whole=delta/F`, `u=phase+(delta%F)*R`, `rawDue=whole*R+u/F`, `newPhase=u%F`;
  checked signed-64 domain `1<=rate<=1000`, `rate<=F<=10^12`, nonnegative
  counters/samples; checked cumulative due/admitted/dropped/pump/drop-event and
  wait-conversion arithmetic; transactional rejection leaves state untouched;
  first sample establishes baseline with zero tics; cap 8 admitted logic tics
  per pump with `dropped` excess and no deferred whole-tic backlog; fractional
  remainder retained; `TickSchedulerLimitPlan` separates `terminalUnused` from
  dropped; `TickSchedulerRebase` discards phase/loading time while preserving
  cumulative accounting; idempotent reset/reinit; `NextDueDelay` ceil and
  bounded positive `WaitMilliseconds`.
- `src/Platform/Timer.pbi`: real Windows monotonic backend through
  `QueryPerformanceFrequency` once and `QueryPerformanceCounter` per sample
  (checked success/nonnegative signed64 output, no hardcoded frequency, no
  wall-clock/float); `TimerMeasureGranularity` reports observed positive sample
  spacing separately; non-Windows fail-closed compile-safe adapter with clear
  diagnostic; idempotent reset.
- `src/Game/GameClock.pbi`: validated numeric outer-tic clock state separating
  `GameTic.q` from signed32 `LevelTime.l`; pause pending parity applied once at
  the next admitted outer tic; paused outer tics advance gametic only; quit
  before admission returns without mutation; pre-increment picture update
  valid/time handoff matching `P_Ticker`/`P_UpdateSpecials` ordering; level
  reset preserving gametic/lifetime/session identity and clearing level/picture/
  paused/pending controls; full session reset; canonical explicit little-endian
  FNV-1a64 `GameClockStateHash` (no raw struct hash).
- `src/Game/PicAnimBridge.pbi`: allocation-free config bridge from
  `PictureUpdateValid/Time` to accepted M4-06 `PicAnimConfigInit`/
  `PicAnimFrameBuild`; invalid/not-yet-updated level -> disabled identity,
  first active tic -> enabled t=0; no texture/cache work in the clock loop.
- `src/Game/GameLoop.pbi`: reusable production loop orchestrator with injectable
  monotonic clock read, presentation observer, bounded event pump and optional
  tick-trace callbacks for deterministic tests; per-pump event pump -> clock
  sample -> rational plan -> target-limited admitted tics -> independent 60 Hz
  observer at most one update/pump -> bounded wait/yield; honest `TICK_LIMIT`/
  `USER_QUIT`/`ERROR` stop reasons, failure stage and committed-prefix/
  `unexecuted` accounting; no per-tic heap allocation/string formatting/busy
  spin in normal path.
- `src/Core/RunTicsParse.pbi`: strict unsigned decimal `--run-tics` parser for
  1..3500 (leading zeros accepted, guarded accumulation before multiply, rejects
  empty/sign/space/fraction/junk/zero/overflow/above max).
- `src/Platform/TicWindow.pbi`: separate native 480x240 client diagnostic window
  titled `DoomPB 0.4.0 - M5-01 tic loop diagnostic` using PB TextGadget/
  ButtonGadget with Pause/Resume/Close; max 64 events drained per pump, bounded
  `WaitWindowEvent(timeout)` GUI wait, pending pause toggles, close honored
  before further tic admission, automatic target close and idempotent cleanup.
  `Video.pbi` and all static renderer modules are unchanged.
- `DoomPB --run-tics <count> [--tic-window]` standalone CLI mode (no IWAD/GUI/
  framebuffer/world rendering in headless; rejects `--iwad`, metadata/renderer
  modes, `--leveltime`, `--frame-out`, weapon options) with stable detailed
  counters and machine-readable `Summary:` line, stop reason, clock backend,
  frequency, observed granularity and canonical state hash.
- `scripts/gen_tic_scheduler_golden.py` independent integer-only Python oracle
  (arbitrary-precision `divmod(phase+delta*rate, frequency)`, no production
  import/float) and generated tracked numeric fixture
  `tests/fixtures/m5_tic_scheduler_golden.pbi` (11 scenarios / 218 rows;
  regeneration twice byte-identical; fixture SHA256
  `00E5424981A6898A303F072603D1AC3EAF1D67CF5E7FB3DC2BF46056F8538B5C`,
  generator SHA256
  `D75B421B19DD7DAE6E5537C62305D11E0D9D73BDEF6AB0A307CE3B49870BD0D4`).
- `tests/unit/tic_scheduler_tests.pb` TIC01-TIC48 (48 cases / 379 assertions /
  0 failures); `tests/integration/m5_tic_integration_tests.pb` TLI01-TLI04
  (4 cases / 161 assertions / 0 failures); optional
  `tests/integration/m5_tic_iwad_tests.pb` TLR01-TLR02 (owner 2 cases / 44
  assertions / 0 failures; no-arg NOT RUN 0/0 exit 0; invalid path exit 1).
- Build/test selectors `-TicTest`, `-TicIntegrationTest`, `-TicIwadTest` and
  Bash `--tic-test`, `--tic-integration-test`, `--tic-iwad-test`.

### Verified (Windows x64, PureBasic 6.41)

- TIC01-TIC48: 48 cases / 379 assertions / 0 failures, including constants,
  arbitrary epoch/boundary ±1 units, F=35 small frequency, F=1,000,003
  nonintegral phase/carry, 30/60/144/240 Hz partitions, irregular partition,
  60-second 2100-tic virtual run, 1-hour virtual accounting, cap8/drop27/phase
  retention, terminal-unused vs dropped, all invalid/magic/overflow transactional
  rejections, near-INT64_MAX epoch, wait ceil/bound, independent presentation
  coalescing, pause parity/before-first/after-active/resume/quit, level reset,
  signed32 leveltime max, outer counter overflow, 48/48 ID coverage, fixture
  per-row replay, identical per-tic trace across schedules, parser strictness
  and repeated A-B-A session/reset idempotence.
- TLI01-TLI04: 4 cases / 161 assertions / 0 failures. Real GameLoop fake-clock
  schedules at 30/60/144/240 Hz and irregular partitions for 10 virtual seconds
  all execute 350 outer tics with identical per-tic canonical state trace and
  digest; pause/resume controls at tic boundaries match an independent oracle
  (active 245 / paused 105 after three pause intervals, leveltime 245, picture
  244); nonzero epoch F=1,000,003 reaches 40 tics with exact phase; observer
  on/off has no effect on logic state; real M4 PicAnim bridge matches all
  independently generated golden arrays at t0/7/8/15/16/23/24, disabled identity
  at paused-before-first, t8 hold during pause, t17 after resume with first
  resumed picture time 9, level-reset identity, 30/144 Hz equivalence, variant0/
  variant2 reopen with reset release; failure seams keep committed prefix,
  25-cycle success/failure/reset determinism; fixture replay for stall_drop
  (raw38 = executed11 + dropped27 + unused0), terminal_and_drop (raw35 = 3 + 27
  + 5), presentation coalescing 60 opportunities -> 1 update + 59 coalesced,
  near-INT64_MAX success and backward-sample rejection.
- Owner TLR01-TLR02: 2 cases / 44 assertions / 0 failures; independent raw
  `TEXTURE1`/`TEXTURE2`/flat namespace audit and literal 22-row table resolved
  owner 13 active cycles (9 texture / 4 flat), 9 skipped, global LCM 96; all
  active/nonactive catalog entries match raw formula at times
  0/7/8/15/16/23/24/95/96 and 96-period table hash; paused-before-first identity,
  pause holds t8 for 5 outer tics, resume reaches t17 without catch-up; 30/144 Hz
  controlled cadences produce identical state/table hash; level reset and
  explicit rebase identity/accounting; close/reopen owner IWAD reproduces table
  hash; IWAD 12,408,292 bytes MD5 `c4fe9fd920207691a9f493668e0a2083` read-only
  unchanged; no map lump loaded/mutated.
- Real Windows headless QPC runs: frequency 10,000,000 ticks/s; observed minimum
  positive sample spacing ~1.5-2.0 ms (reported separately from frequency);
  35/35 repeats and 70/70 repeats exited 0 with exact active/level/picture
  `35/35/34` and `70/70/69`, `dropped=0`, `max_batch=1`, `terminal_unused=0`,
  `unexecuted=0`, `raw_due=executed`, elapsed >= ceil(N*F/35). Strict CLI parser
  matrix (missing/empty/zero/sign/space/fraction/junk/overflow/above max/duplicate
  and all incompatible legacy options) exits 2; `--run-tics 0001` exits 0 with
  1/1/1/0; rejected `--frame-out` creates no file; headless opens no WAD/GUI.
- Real Windows diagnostic window automation (message-driven native buttons and
  titlebar/client checks): title exact `DoomPB 0.4.0 - M5-01 tic loop diagnostic`,
  client 480x240, counters visibly change, `--run-tics 70 --tic-window`
  auto-completes TICK_LIMIT exit 0; 350-tic window Pause button produced
  `paused=[6/4]`, `after=[21/4]`, `pic=[valid, time=3]` unchanged over 15 paused
  outer tics, Resume advanced to `[22/5]`, Close exited 0 USER_QUIT active5
  paused17 leveltime5 picture4; separate close-during-pause exited 0 USER_QUIT
  executed11 active3 paused8 picture2 with no forced tick jump. Evidence log
  stored only in ignored `build/`.
- Full regression: `scripts/test.ps1` **531/531** checks without IWAD and
  **693/693** with owner IWAD, both exit 0. Existing M1-M4 suites, frozen
  fixtures/hashes, five sweeps 288+288+288+576+576 = 2016 configurations, signed
  angle rejection, bounded out-of-post counts, rollback/leak fix and static GUI
  smoke (`--show-weapon E1M1`, `--show-planes E1M1`, 960x600, WM_CLOSE exit 0)
  remain passing. Aggregate executable results **1,219 cases / 9,532 assertions
  / 0 failures** without IWAD and **1,441 / 19,181 / 0** with owner IWAD (64
  script-referenced executables, 21 optional owner-only modes; M2 owner 36/240
  replaces synthetic 35/221 once; BEN4 synthetic 1/14 vs owner 1/24 once).
- `--version` remains `DoomPB 0.4.0`. Linux x64 native runtime **NOT RUN**;
  `bash -n scripts/build.sh` and `bash -n scripts/test.sh` pass under Git Bash
  (syntax only, not Linux runtime verification). Context7 WAS USED
  (`/websites/purebasic`) for `WaitWindowEvent(timeout)`/window API lookup and
  verified with PB 6.41 compiler probes; official local PB 6.41 API listing/help
  and real compiler/GUI were the fallback/verification.

### Primary sources and deviations

- Pinned `linuxdoom-1.10`, commit `a77dfb96cb91780ca334d0d4cfd86957558007e0`:
  `doomdef.h` `TICRATE=35`; `i_system.c` `I_GetTime`; `d_main.c`
  `D_DoomLoop`/`D_ProcessEvents`/`singletics`; `d_net.c` `NetUpdate`/
  `TryRunTics`; `g_game.c` `G_Ticker` pause toggle/paused/gametic/
  `levelstarttic`; `p_tick.c` `P_Ticker` early paused return and pre-increment
  `P_UpdateSpecials` then `leveltime++`; `p_setup.c` `P_SetupLevel` resets
  `leveltime=0`; `p_spec.c` `P_UpdateSpecials` uses current `leveltime`;
  `d_ticcmd.h` signed-intent `forward`/`sidemove`, short
  `angleturn`/`consistancy`, byte `chatchar`/`buttons` documented for M5-02 only.
- Intentional M5-01 adaptations: modern monotonic Windows QPC clock instead of
  `gettimeofday`; exact integer rational scheduler with cap 8/drop policy
  instead of vanilla networking backup/timing code; no `maketic`, `ticdup`,
  network, input/ticcmd generation, menu/demo/player/thinkers; pause parity is a
  bounded pending toggle applied once at next admitted outer tic; picture
  handoff records a timestamp only (no renderer tables in production clock
  loop); Linux timer fails closed pending a verified native backend; diagnostic
  window is separate from unchanged `Video.pbi`. Owner static renderer hashes
  remain NOT LOCKED and original-C same-camera full frames remain REFERENCE
  UNAVAILABLE as previously documented.

## [0.4.0] - prepared Windows x64 static renderer preview (owner commit/tag pending)

Prepared static 320x200 indexed software renderer preview. This entry summarizes
the M4-01 + M4-02 + M4-03 + M4-03a + M4-04 + M4-05 + M4-06 slices and the M4-07
integration/correctness audit/release work now present in the working tree. It
is not a published release, not a playable game, not a runtime 35 Hz loop, and
not Linux-verified; M5 remains untouched. No commit, tag, staging or push was
performed by the implementation agent.

### Added

- M4-01..M4-06 static renderer layers: online visplane/real-flat floors and
  ceilings with `zlight`; episode sky; deferred masked midtextures with owned
  drawsegs; static Ultra-Violence world sprites/Spectre fuzz/masked
  interleaving; settled ready-state pistol/flash PSprites; deterministic static
  picture animation (`--leveltime`, 22-row `animdefs[]`). See the detailed
  Unreleased M4-06..M4-01 sections below for full feature and fixture history.
- M4-07 `--frame-out <path>` headless raw indexed control-frame capture for all
  seven map renderer modes: exactly 64,000 row-major palette-index bytes, no
  header/palette/RGB/banner, exclusive Windows `CreateFileW(CREATE_NEW)`
  no-overwrite adapter in `src/Platform/FrameOutput.pbi`, validation before
  render, no automatic parent creation, partial-file cleanup, no GUI opened.
- M4-07 closed-door producer provenance: 64,000-entry wall-producer sidecar and
  lazily allocated `1024*322` plane-band owner board; accepted upper/floor and
  lower/ceiling closed-door overlaps require matching producing span and tier
  code. Ordinary/wrong-tier/missing/different-producer overlaps fail closed.
  Caller-owned bounded `PlaneOverlapTrace` diagnostics.
- M4-07 bounded inline out-of-post diagnostic records for masked middles and
  world sprites (capacity 16, no heap allocation) plus independent raw-PATCH
  audit evidence.
- M4-07 permanent deterministic interior camera sweep
  (`tests/integration/m4_camera_sweep_iwad_tests.pb`,
  `camera_sweep_support.pbi`): 36 maps x 2 BSP-interior positions x 8 headings
  at explicit t=8 = 576/576 configurations, 72 selected positions, 747
  producer-verified overlaps across 3 scenarios. Selection runs before
  rendering; max `SpriteWorkBytes` 172,792 is a partial work counter, not total
  memory.
- M4-07 test suites: MR4-01..MR4-40 unit
  (`tests/unit/renderer_release_tests.pb`), MRI01..MRI04 synthetic integration
  (`tests/integration/m4_release_tests.pb`), MRR01..MRR06 optional owner replay
  (`tests/integration/m4_release_iwad_tests.pb`) and BEN4-01 full renderer
  benchmark (`tests/integration/m4_release_benchmark.pb`).
- Build/test selectors in PowerShell and Bash: `-ReleaseTest`,
  `-ReleaseIntegrationTest`, `-ReleaseIwadTest`, `-CameraSweepIwadTest`,
  `-ReleaseBenchmark` and matching `--release-*`/`--camera-sweep-iwad-test`
  options.
- `docs/releases/v0.4.0.md` prepared release evidence and commands.

### Fixed

- Replaced the M4-03a type-only closed-door plane-overwrite allowance with
  enforced same-producer/same-tier provenance; preserved D1-D4 historical
  hashes `466B9729EBBE2C09`, `D9C25DFF377662C1`, `D5784B5BFA12FD46`,
  `B13C89D757E4552B` with 0/3/4/1 verified overlaps and E4M7 padding behavior.
- Fixed a confirmed success-path memory leak in `PlaneRenderFrame`: world
  sprite result state is now reset with `SpriteRenderResultReset` after
  successful frames. Windows private-bytes probe plateaus ~38.75 MB during
  repeat batches and drops to ~37.57 MB after cleanup (0 failed frames).
- Resolved the M3-05 GUI capture anomaly with a real Windows absolute RGB
  comparison: seven cases (synthetic, E1M1, E4M1, E1M6, E3M6 t0/t8, E4M1
  pistol+flash) matched the independently computed 960x600 RGB with 0/576,000
  mismatches and 0 PrintWindow-vs-BitBlt disagreements. No `Video.pbi` change
  was needed; indexed renderer output was unchanged.
- Confirmed signed-angle `$80000000+` grazing rejections as a checked
  out-of-domain guard, not a selected-camera failure: two exact repro tuples
  documented; all 576 selected interior configurations render successfully.

### Testing

- MR4-01..MR4-40: 40 cases / 504 assertions / 0 failures.
  MRI01..MRI04: 4 / 125 / 0. MRR01..MRR06 owner: 6 / 245 / 0 (no-arg NOT RUN
  0/0 exit 0). Interior sweep: 36 harness cases / 665 assertions, 576/576
  configurations, 576 repeat-identical, 747 overlaps, independent raw audit of
  3 masked + 8 sprite new out-of-post samples with 0 failures. BEN4-01:
  synthetic 1/14/0 and owner 1/24/0; observed synthetic warm median ~13.1 ms
  and owner medians ~14.9-16.9 ms on the host (render-only, not gameplay FPS).
- Legacy four sweeps unchanged: 288 + 288 + 288 + 576 = 1440 configurations;
  with the new 576-configuration interior sweep total 2016.
- Executable aggregate: 1,167 cases / 8,992 assertions / 0 failures without an
  IWAD; 1,387 / 18,597 / 0 with the owner IWAD (known size 12,408,292, MD5
  `c4fe9fd920207691a9f493668e0a2083`, read-only). Script regression:
  423/423 checks without an IWAD and 582/582 with it, both exit 0.
- `--frame-out` contract tested for all seven renderer modes, exact 64,000
  bytes and independent FNV equality, spaces in path, existing-file/directory
  preservation, invalid render/option combinations, missing/file-parent and
  real unwritable-directory rejection with no output; partial-write OS fault
  not injected. Non-Windows builds fail closed without creating output (no
  Linux atomic/no-overwrite guarantee). CLI `--version` reports `DoomPB 0.4.0`.
- Documentation lookup: Context7 USED (`/websites/purebasic`, current docs
  served because 6.41 is not separately indexed) for drawing-buffer/readback
  APIs; verified with PB 6.41 compiler probes.
- Conditional limits retained honestly: Linux x64 native runtime NOT RUN;
  original-C full same-camera owner frames REFERENCE UNAVAILABLE (isolated
  r_main/m_fixed/tables probes matched `113514` scale, FixedMul/FixedDiv
  values), owner hashes NOT LOCKED; real animated masked/ceiling and
  per-material owner outside-mask proof accepted NOT RUN (synthetic coverage).

### Deferred

- M5 game loop (35 Hz), input, movement/physics, collision, doors/lifts,
  switches, dynamic lights, AI/weapons in gameplay, HUD, audio, saves/demos,
  runtime sprite/PSprite animation, fullscreen, multiplayer, Doom II and new
  WAD formats remain out of scope.

## [Unreleased] - M4-06 texture and flat animation

M4-06 adds deterministic static picture translation, the global animation part of
pinned `P_InitPicAnims`/`P_UpdateSpecials`. All 22 source `animdefs[]` rows are
kept in source order (9 flats then 13 textures, speed 8, sentinel excluded) and
resolved once against the current catalogs. A row whose start is absent is
skipped; a present start with a missing/malformed end or a bad range is a
deterministic build failure. Flat endpoints use the vanilla global last-match
WAD lookup and must fall inside `F_START`/`F_END` with a 4096-byte payload; texture
endpoints use the first `TEXTURE1`/`TEXTURE2` definition and may cross the set
boundary. Active texture cycles containing catalog index 0 are rejected to keep
the accepted NoTexture quirk from creating/removing wall tiers; flat index 0 stays
a valid flat.

Each frame builds a fresh immutable snapshot: identity for every catalog entry,
then ordered cycles apply exactly

    pic = basepic + ((leveltime/speed + i) % numpics)

with the absolute catalog index `i` and 64-bit `step+i`. Explicit time zero is
therefore not an identity phase (base 5/count 3 maps 5->7, 6->5, 7->6); disabled
and not-yet-updated states remain a separate identity. Overlapping cycles use
source-order last write without chaining. `--leveltime <ticks>` accepts a strict
decimal 0..2147483647 and is valid only with the six existing textured previews;
omitting it preserves legacy identity and allocation-free behaviour.

The renderer translates only material selection. Raw map/sidedef/plane identity,
BSP visibility, clipping, silhouette heights, plane creation order and sky/ sprite
/ PSprite resources are unchanged. Wall and flat caches deduplicate by effective
ID and compose only selected frames. Opaque middle/upper pegging keeps the SOURCE
texture height (`textureheight[sidedef->midtexture]`/`toptexture`) while sampling
uses effective width/height/mask; masked middles intentionally use the effective
frame height for `ML_DONTPEGBOTTOM`, matching `R_RenderMaskedSegRange`. Flats are
mapped immediately before the existing cache lookup, so sky keeps its own path.
All passes share one frozen snapshot; partial and final masked consumption still
uses the accepted pending-column model and the Spectre fuzz dependency on prior
framebuffer bytes is untouched. Frame builds are transactional: cycle, compose,
cache or selected-material failures leave all 64,000 caller target bytes unchanged.

### Added

- `src/Graphics/PicAnimDefs.pbi` (checked 22-row table with pinned provenance) and
  `src/Graphics/PicAnimation.pbi` (`PicAnimConfig`, immutable `PicAnimFrame`,
  checked cycle/range helpers, texture/flat lookups, cycle/table statistics and
  FNV-1a64 table hash).
- Optional animation arguments on `WallTextureCacheBuild`,
  `WallTextureSpanPrepareChecked`, `PlaneFlatCacheBuild`, `PlaneDrawPlanes`,
  `TexturedWallRenderFrame` and `PlaneRenderFrame`; new read-only provenance fields
  (effective vs source IDs, source peg heights, translated plane/wall/tier
  references) and `PlaneRenderGetAnimationStats`/`TexturedWallRenderGetAnimationStats`.
- `--leveltime <ticks>` parsing/help/title/diagnostics with strict range and mode
  validation; no animation in legacy invocations.
- `painted-tier` translated-reference tracking in `WallTextureCache` and effective
  flat dedup/translation counters in `PlaneFlatCache`.
- `scripts/gen_pic_animation_golden.py` and generated integer-only
  `tests/fixtures/m4_animation_golden.pbi` (independent mapping arrays), plus
  `scripts/gen_pic_animation_full_golden.py` and
  `tests/fixtures/m4_animation_full_golden.pbi` (independent exact 64,000-byte
  ANI frames for identity/t0/t8), and
  `scripts/gen_pic_animation_overlay_golden.py` with
  `tests/fixtures/m4_animation_overlay_golden.pbi` (independent exact
  partial-masked/sprite/final-masked/PSprite overlay frames at t0/t8).
- `tests/unit/pic_animation_tests.pb` AN01-AN56;
  `tests/integration/animation_support.pbi`;
  `tests/integration/m4_animation_tests.pb` ANI01-ANI04;
  `tests/integration/m4_animation_iwad_tests.pb` ANR01-ANR06;
  `tests/integration/m4_animation_sweep_iwad_tests.pb` (36 maps x 8 headings x
  explicit ticks 0 and 8 = 576 tuples).
- `-AnimationTest`, `-AnimationIntegrationTest`, `-AnimationIwadTest`,
  `-AnimationSweepIwadTest` build selectors and matching Bash selectors.

### Testing

- AN01-AN56: 56 cases / 168 assertions / 0 failures. ANI01-ANI04: 4 / 224 / 0,
  including two independent integer-only 64,000-byte full-frame oracles.
  The masked-only base (`gen_pic_animation_full_golden.py`, fixture SHA256
  `b0c0e1d713be4fcb9201e6b2af99156185572a40047e9754db4fe608a53d61cb`,
  generator SHA256
  `b98e36e90f6cd567489348def1997705bb94f103821d7ae088e842a54fbcfa98`) matches
  identity/t0/t8 (`170D4D7B546D4BB0`, `A848BD73DB415CC7`,
  `A9DBB2F15E06FC2C`). The ANI02 overlay oracle
  (`gen_pic_animation_overlay_golden.py`, fixture SHA256
  `466b3302f7c5475258abe941158bfb2ddf3ae1679cf31a859a133aee793e6c05`,
  generator SHA256
  `ee98c032470f7355c61168191f3e56397f1a2aeb3d0b1a0e5d7a5b90ebd03599`) composes
  partial masked behind a world sprite, sprite drawseg clipping, remaining
  masked and the pistol PSprite; t0/t8 hashes `FA1E9E2C390BEEEF` /
  `E758AD772055DE51`, 170 sprite writes, 3,000 PSprite writes, 10 partial plus
  515 final masked columns, and 40 sprite/masked intersection pixels at t0.
- ANR01-ANR06 owner replay: 6 / 675 / 0 with the independent raw directory/
  `TEXTURE1`/`TEXTURE2` audit resolving 13 active cycles (9 texture, 4 flat,
  9 skipped, global LCM 96), positive visible animated floor at E3M6 h0
  (LAVA4 76 -> LAVA1 73 / LAVA2 74, 13 independent raw flat+COLORMAP samples
  per phase all matching) and an independent raw PATCH/COLORMAP wall sample at
  E3M6 h0 (FIREBLU2 162 -> FIREBLU1 161 / FIREBLU2 162, 183/183 and 188/188).
- Animation-enabled owner sweep: 36 harness cases / 2,880 assertions over
  576/576 tuples, 576 repeated renders byte-identical. Measured 64,000-byte
  frame comparison: table_changed_pairs 288, frame_changed_pairs 22,
  frame_identical_pairs 266, changed pixels min/max/total 1/11,536/56,350,
  no_visible_material_pairs 263, visible_no_diff_pairs 3 (263 + 22 + 3 = 288),
  selected_no_diff_pairs 3, visible flat pairs 22 (110,181 translated floor
  pixels across both phases), visible middle/top/bottom/masked pairs 7/2/6/0,
  pending_bad 0. Lower-tier visibility is taken over both phases: E3M6 h0 has
  two translated lower tiers at t0 and none at t8. Cycle maxima texture=9,
  flat=4, total=13; table 2,360 bytes, snapshot allocations 3, pipeline max
  allocations 170, cache bytes 95,609. Clamp rows/out-of-post samples are
  published separately: masked 0/80, sprite 0/4, PSprite 0/0.
- `scripts/test.ps1` passes **381/381** checks without an IWAD and **523/523**
  with the owner IWAD, both exit 0. Aggregate executable results are
  **1,122 cases / 8,349 assertions / 0 failures** without an IWAD and
  **1,300 / 17,034 / 0** with it (old accepted suites unchanged; the four new
  executables are script-referenced; two are optional owner-only).
- Real Windows GUI: E1M1 `--show-planes` at ticks 0 and 8 (same frame hash,
  no visible animated plane at that start) and E3M6 `--show-sprites` at ticks 0
  and 8 (frame hashes `2E3FB75733EB4121` and `BDE18F1882E3A414`, positive visible
  animated walls) opened at a 960x600 client area, PrintWindow client-only
  captures were saved under ignored `build/`, and WM_CLOSE exited normally.
  Full client RGB comparison against an independently scaled frame remains
  **NOT RUN**. Linux x64 remains **NOT RUN**.

### Primary sources and deviations

- Pinned `p_spec.c` `animdef_t`/`anim_t`/`animdefs[]`/`MAXANIMS`/
  `P_InitPicAnims`/`P_UpdateSpecials`; `r_data.c` `R_InitTextures`/
  `R_InitFlats`/`R_FlatNumForName`/`R_CheckTextureNumForName`; `r_segs.c`
  `R_StoreWallRange`/`R_RenderMaskedSegRange`; `r_plane.c` `R_FindPlane`/
  `R_CheckPlane`/`R_DrawPlanes`; `r_sky.c`; `w_wad.c`
  `W_CheckNumForName`; `p_tick.c` `P_Ticker`; `p_setup.c` leveltime.
- Documented bounded adaptations: explicit nonnegative signed-32 tic domain;
  rejection of texture cycles containing index 0; strict flat namespace/size
  validation; snapshot-local identity tables (no global mutable arrays).
- Not implemented: scrolling, switches/buttons, linedef special 48, dynamic
  lights, sprite/PSprite animation, gameplay, HUD, sound, Boom/ZDoom ANIMATED or
  ANIMDEFS, PWAD merging. Version remains `0.3.0`; no commit/tag added.
- Owner frame hashes are observed regression anchors and remain **NOT LOCKED**
  without an independent same-camera original-C image. Positive visible owner
  animated floor and wall samples were found at E3M6 heading 0 (LAVA/Lava and
  FIREBLU cycles); owner frame hashes remain observed, not locked. No real
  animated owner masked middle was found in the audited E1M6/E3M6 views
  (BRNSMAL2 stayed raw=effective), so that category is **NOT RUN**; the
  synthetic ANI02 overlay oracle now covers the exact world-sprite/PSprite
  composition over an independently generated animated masked base.

## [Unreleased] - M4-05 static player weapon PSprites

M4-05 adds an opt-in static first-person weapon overlay. A reproducible generator
derives all nine `d_items.c` weapon rows and the 43 referenced weapon states from
pinned `doomdef.h`/`d_items.c`/`d_items.h`/`info.c`/`info.h`. The port owns exactly
two ordered slots (`ps_weapon`, `ps_flash`), copies numeric state/frame/flag data,
uses the settled `A_WeaponReady` zero-bob position `sx=FRACUNIT`, `sy=32*FRACUNIT`,
selects source slot zero (rotation 1 in the PB sprite API) with flip, and
reproduces `R_DrawPSprite` signed PATCH offsets, the mandatory half-unit
`texturemid`, `pspritescale`/`pspriteiscale`, screen-only `top=-1/bottom=200`
clipping, sector light at `MAXLIGHTSCALE-1`, FF_FULLBRIGHT and the fuzz and fixed-
colormap precedence. Drawing reuses the accepted M4-04 raw PATCH cache and
`R_DrawVisSprite` post rasterizer after the world sprite/masked interleaving; no
world projection, distance sort, drawseg clipping or depth occlusion is applied.
Weapon then flash layer masks, intersection/union accounting, pre-weapon/final
hashes, budget counters and transactional rollback are published numerically.
`--show-weapon`, `--weapon <name>` and diagnostic `--weapon-flash` are added;
`--show-sprites` remains world-only. The preview has no weapon actions, tics,
firing, ammo, inventory, switching, animation, HUD or sound, and version stays
`0.3.0`.

### Added

- `scripts/gen_weapon_visual_defs.py`, generated
  `src/Game/WeaponVisualDefsData.pbi` and `src/Game/WeaponVisualDefs.pbi`.
- `src/Renderer/PSpriteProject.pbi`, `src/Renderer/PSpriteDraw.pbi`; optional
  `PSpriteRenderConfig` integrated into `PlaneRenderMain.pbi`.
- `--show-weapon <ExMy>`, `--weapon`, `--weapon-flash` CLI parsing/help/title/
  diagnostics.
- `scripts/gen_psprite_golden.py`, independent integer-only
  `tests/fixtures/m4_psprite_golden.pbi`, `tests/integration/psprite_support.pbi`
  and `tests/integration/psprite_sweep_support.pbi`.
- `tests/unit/psprite_render_tests.pb` PW01-PW56;
  `tests/integration/m4_psprite_tests.pb` PIW01-PIW04;
  `tests/integration/m4_psprite_iwad_tests.pb` PWR01-PWR06;
  `tests/integration/m4_psprite_sweep_iwad_tests.pb` (36 maps x 8 headings).
- Wired `-PSpriteTest`, `-PSpriteIntegrationTest`, `-PSpriteIwadTest`,
  `-PSpriteSweepIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- PW01-PW56: 56 cases / 260 assertions / 0 failures, including exact 64,000-byte
  synthetic weapon/two-layer/flip frames and hashes, signed offsets, left/right/
  top/bottom clipping, width-1 inclusive edges, index 0/255 opacity, empty posts,
  zero-length holes, nonidentity COLORMAP maps, fullbright/fixed/fuzz precedence,
  side-view suppression, camera-sector lookup, fuzz-phase continuity, coverage
  union accounting and rollback/reuse.
- PIW01-PIW04: 4 cases / 73 assertions / 0 failures; exact independent overlay on
  a production world/masked base, two-layer overlap and holes, legacy base parity,
  suppressed/offscreen parity, failure stages 6-9 preserving all 64,000 target
  bytes with `Result.Ready=0`, missing selected PATCH, disabled-mode parity and
  A-B-A changed-art restoration.
- PWR01-PWR06: 6 cases / 149 assertions / 0 failures; owner IWAD 12,408,292 bytes
  and MD5 `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. Default pistol on
  E1M1/E1M2/E4M1/E1M6/E1M5; E1M1 h0 base `4DCEF7D4D43FA6D9`, final
  `95115DE49A22EFE8`; E1M2 h0 base `C2EF9C98943B64AD`, final
  `7044BCE0DF2515CE`; E4M1 h0 base `806703D9CC065C13`, final
  `1D0C829948D841D2`; E1M6 h0 base `D21BA719161143E1`, final
  `2EBABE3FA6C63836`; E1M1 `$A0000000` base `85A0106272895CA0`, final
  `9CD7B092A85A28E2`; E1M5 h0 base `D75EB6D01D7FA5C0`, final
  `D5D418B77A7D1890`. All eight ready weapons and six flash previews were measured;
  the independent raw oracle matched pistol ready-only and pistol+flash
  byte-for-byte, and checked all eight ready weapons and all six flash previews
  with bounded opaque/transparent samples (22 raw projections, 61,362 raw opaque
  samples). Owner PSprite hashes remain **NOT LOCKED** pending an
  independent same-camera original-C image.
- PSprite-enabled owner sweep: 36 harness cases / 2,592 assertions over 288/288
  unique map/heading scenarios; base parity, repeated final hashes, heading-
  invariant geometry and camera-sector lighting all passed; 116 zero-visible-world
  scenarios still drew the pistol; per-scenario weapon writes min/max 2,084/2,084
  (aggregate 600,192 across 288 scenarios, not a per-frame maximum), maximum
  selected PATCH count 1, 63 cache posts, 259,752 work bytes, 9 allocations; zero
  overlay outside/mask errors.
- Full scripts: 352/352 checks without an IWAD and 486/486 with the owner IWAD,
  both exit 0. Aggregate **1,062 cases / 7,957 assertions / 0 failures** without
  an IWAD and **1,198 / 13,087 / 0** with it. Frozen M1-M4-04 fixtures/hashes and
  both previous 288-scenario sweeps remained unchanged.
- Real GUI: E1M1 default pistol, E1M2 shotgun, E4M1 plasma, E1M1 rocket, E1M6
  pistol-flash and E1M6 shotgun-flash opened at a 960x600 client area, were
  captured with Win32 `PrintWindow` (PW_CLIENTONLY) into ignored `build/`, and
  closed by WM_CLOSE with exit 0. Client diffs against `--show-sprites` E1M1 were
  confined to the lower weapon region (x381..551, y414..599); flash differed above
  the weapon (x423..545, y294..407). Full client RGB versus an independently
  software-scaled frame remains **NOT RUN**.

### Primary sources and deviations

- Pinned `p_pspr.h` `psprnum_t`/`pspdef_t`/`FF_FULLBRIGHT`/`FF_FRAMEMASK`,
  `d_items.c` `weaponinfo[]`, `d_items.h` `weaponinfo_t`, `doomdef.h`
  `weapontype_t`/`ammotype_t`, `info.c` `states[]`/`sprnames[]`, `info.h`
  `statenum_t`/`spritenum_t`, `r_things.c` `R_DrawPSprite`/
  `R_DrawPlayerSprites`/`R_DrawMasked`, `r_main.c` psprite scales/centers,
  `r_draw.c` column/fuzz and `p_pspr.c` `A_WeaponReady`/`P_MovePsprites`.
- The preview deliberately shows a settled ready state, not the initial raise
  state or a firing tic. Flash is the first `flashstate` overlaid on the ready
  weapon, labeled diagnostic, with no extralight, ammo or action change.
- Fixed colormap 0..31 is implemented as a renderer-only diagnostic; the vanilla
  special inverse map 32+ is deferred with an explicit rejection, not clamped.
  Invisibility/fuzz is an internal renderer-only branch; no in-game power effect is
  claimed. PSprites are unflipped in real Doom slot-zero data; synthetic tests
  cover flip, and real flip is reported NOT RUN.
- Surface/pixel expectations use production legacy world/masked frames plus an
  independently generated PSprite overlay; a complete original-C same-camera
  PSprite frame remains unavailable.

## [Unreleased] - M4-04 static sprite rendering and occlusion

M4-04 adds an opt-in static world-sprite preview. THINGS are filtered for
single-player Ultra-Violence, placed through a bounded `R_PointInSubsector`
equivalent, linked in reverse THINGS order per sector, and collected through the
actual `R_Subsector`/`R_AddSprites` BSP timeline with sector deduplication. A
reproducible generator derives map-placeable `mobjinfo`/spawnstate metadata from
pinned `info.c`/`info.h`. `R_ProjectSprite` fixed-point projection, rotations,
secondary flip slots and signed PATCH offsets are reproduced, with a private
`sprite` inverse scale rather than the wall inverse. Visible sprites are stable
sorted far-to-near. Raw PATCH columns preserve original post boundaries; drawing
uses `R_DrawSprite` reverse drawseg clipping with independent top/bottom assigned
bits, `R_DrawVisSprite`, sector COLORMAP lighting, FF_FULLBRIGHT and the exact
deterministic 50-entry Spectre fuzz table. Masked middles are interleaved through
the accepted M4-03 pending-column model; no z-buffer or coverage-skip shortcut
is used. Application version remains `0.3.0`; existing modes and fixtures are
unchanged.

### Added

- `scripts/gen_thing_visual_defs.py` and generated `src/Game/ThingVisualDefsData.pbi`
  plus `src/Game/ThingVisualDefs.pbi`.
- `src/Renderer/WorldThings.pbi`, `SpriteProject.pbi`, `SpritePatchCache.pbi`,
  `SpriteDraw.pbi`; optional sprite config integrated into `PlaneRenderMain.pbi`.
- `--show-sprites <ExMy>` CLI mode preserving all prior modes.
- `scripts/gen_sprite_golden.py` and `tests/fixtures/m4_sprite_golden.pbi`.
- `tests/unit/sprite_render_tests.pb` SP01-SP64;
  `tests/integration/m4_sprite_tests.pb` SPI01-SPI04;
  `tests/integration/m4_sprite_iwad_tests.pb` SPR-I01-I05;
  `tests/integration/m4_sprite_sweep_iwad_tests.pb` separate sprite-enabled
  36-map x 8-heading owner sweep with ignored CSV/JSONL diagnostics.
- Wired `-SpriteRenderTest`, `-SpriteIntegrationTest`, `-SpriteIwadTest`,
  `-SpriteSweepIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- SP01-SP64: 64 cases / 145 assertions / 0 failures.
- SPI01-SPI04: 4 / 43 / 0; exact synthetic frames `DAA9296C4BC9900D`,
  `453E02792BD3AB25`, `B12F48BBCE2F7CF5`, with partial masked consumption,
  independent clip halves, fuzz and A-B-A lifecycle.
- SPR-I01-I05: 5 / 231 / 0; independent raw THINGS/projection/header/COLORMAP
  audit with 36 projection checks (five assertions each) and 1,186 opaque, 4,739
  PATCH-hole, 5,521 wall/drawseg-occluded, 1,099 normal-lit, 87 fullbright and 4
  flipped texels, real fuzz in E1M5 heading `$20000000` (2 Spectres/11 ordered
  fuzz writes, phase and raw COLORMAP[6] independently replayed, repeat resets
  `fuzzpos`), and legacy M4-03a replay scenes still pending-zero. Full-frame
  rollback stages 3/5 leave 64,000 target bytes unchanged with `Result.Ready=0`;
  a zero-visible sprite frame equals the legacy masked frame.
- Sprite-enabled owner sweep: 288/288 scenarios, 36 harness cases / 294
  assertions; 172 sprite, 42 fullbright, 4 fuzz, 15 masked, 13 interleaving and
  2 clamp scenarios (sprite 2 samples at E3M6 `$40000000`; masked 40 samples at
  E1M6 default). The original M4-03a 288-scenario sweep remains
  unchanged and passing.
- Aggregate: 1,002 cases / 7,601 assertions / 0 failures without an IWAD and
  1,096 / 9,699 / 0 with it. `scripts/test.ps1`: 329/329 and 455/455 checks.
- Owner frame hashes are observed **NOT LOCKED** pending independent same-camera
  original-C comparison.

## [Unreleased] - M4-03a renderer correctness and regression fixes

M4-03a stabilizes the partial M4 renderer before sprites. It fixes the four
confirmed pre-existing failures without disabling overlap checks: E3M2 heading 0
now accepts source-legal offscreen clip boundaries in a checked logical domain,
and E4M3/E4M8 closed-door upper tiers may overwrite only their own marked opposite
plane band in source order (3/4/1 pixels respectively). Ordinary wall/plane
overlaps remain fatal. The dry plane pass, debug wall renderer, textured wall
renderer and drawseg snapshots now share the live `ceilingclip[x]` lower-tier
chronology from `R_RenderSegLoop`. Real E4M7 unmaintained sidedef trailing bytes
after a '-' sentinel are accepted as vanilla does. Application version remains
`0.3.0`; prior APIs, previews, frozen fixtures and hashes are unchanged unless a
scene previously aborted.

### Added

- `src/Renderer/Planes.pbi`: checked logical clip domain, source-legal offscreen
  band suppression counters, and live ceiling boundary for mark consumers.
- `src/Renderer/WallSpanDefs.pbi`: explicit base-coverage codes (ordinary wall,
  closed-door top/bottom tier) shared by wall, plane and masked audits.
- `src/Renderer/PlaneDraw.pbi`: source-ordered closed-door plane-over-wall
  overwrite allowance with explicit `SourceWallOverlaps` accounting; all other
  coverage conflicts still abort.
- `src/Renderer/PlaneRenderMain.pbi`: wall-owned + source-overlap reconciliation,
  result `WallSourceOverlaps`, and coverage-code validation.
- `src/Map/MapValidate.pbi`: vanilla-compatible '-'/NUL unused wall slot policy.
- `scripts/gen_renderer_correctness_golden.py` and tracked synthetic
  `tests/fixtures/m4_renderer_correctness_golden.pbi`: independent closed-door
  plane oracle and RC column/sampler constants.
- `tests/unit/renderer_correctness_tests.pb` RC01-RC18;
  `tests/integration/m4_renderer_correctness_tests.pb` RI01-RI03 and synthetic
  RC01/RC02 map builders; `tests/integration/m4_renderer_replay_iwad_tests.pb`
  RR01-RR05; `tests/integration/m4_renderer_sweep_iwad_tests.pb` permanent
  headless 36-map x 8-heading owner sweep with ignored CSV/JSONL diagnostics.
- Wired `-RendererCorrectnessTest`, `-RendererCorrectnessIntegrationTest`,
  `-RendererReplayIwadTest`, `-RendererSweepIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- RC01-RC18: 18 cases / 152 assertions / 0 failures.
- RI01-RI03: 3 / 73 / 0. RI01 hash `64DDA193ABCCBF25`, 1600 source overlaps;
  RI02 hash `BAAD35488CBAB6FD`, 575 overlaps, 42,195 wall-owned + 21,805 plane
  pixels; both match the independent oracle byte-for-byte. RI03 preserves the
  frozen PI01/T01 hash and proves 64,000-byte rollback plus A->A repeat.
- RR01-RR05: 6 / 119 / 0. E3M2 h0 `466B9729EBBE2C09`; E4M3 h0
  `D9C25DFF377662C1` (3 overlaps); E4M3 $20000000 `D5784B5BFA12FD46`
  (4 overlaps); E4M8 $60000000 `B13C89D757E4552B` (1 overlap); E1M6 h0
  `B9CD83CE5B6ECDEA`/`78E1CD73E03B2045`; E1M6 default
  `91E87EFAAA57F8EB`/`023A6F51F79CE722` with 40 independently classified
  direct-post `&127` out-of-post samples. Owner hashes remain NOT LOCKED.
- Permanent sweep: 288 unique scenarios (36 maps x 8 headings), 288/288
  successful and deterministic; harness totals 36 cases / 293 assertions.
- Audit evidence: the 8 accepted source overlaps are exactly:
  E4M3 h0 x=87 y=119..121 (3; ds21/seg301/line692/front sector 1/back 35,
  closed-door top tier, floor plane 2 h=64 flat=46 light=144);
  E4M3 $20000000 x=219..220 y=119..120 (4; ds71/seg301/line692, front 1/
  back 35, closed-door top tier, floor plane 5 h=64 flat=46 light=144);
  E4M8 $60000000 x=44 y=109 (1; ds40/seg185/line103, front 28/back 29,
  closed-door top tier, floor plane 18 h=16 flat=24 light=144). Each plane
  band is marked by the same span (`R_RenderSegLoop` markfloor) and drawn by
  the later `R_DrawPlanes`; no unrelated/cross-type/ordinary wall is allowed.
- Sweep observed logical clip values min=-4/max=200 over 633,978 observations
  (D1 is the -4 floorclip case); max spans 210, visplanes 69, drawsegs 210,
  opening cells 1,763, drawseg bytes 33,844, masked cells 200, allocations 58,
  all within the existing 200,000-record/64 MiB/128 MiB budgets.
- GUI capture used Win32 `PrintWindow` on real 960x600 windows; full client RGB
  versus software nearest-neighbour RGBA pixel comparison was **NOT RUN** (not
  claimed).
- D1 was caused by the runtime clip-domain check rejecting a source-legal
  offscreen boundary. PL24 had codified that wrong -1..200 contract; the unit
  test was not the runtime cause. `R_MarkCeiling`/`R_MarkFloor` are not
  separate Linux Doom 1.10 functions; those blocks are inline in
  `R_RenderSegLoop`.
- Updated executable aggregate: **934 cases / 7,413 assertions / 0 failures**
  without an IWAD and **987 / 8,986 / 0** with the owner IWAD. `scripts/test.ps1`:
  **298/298** checks without an IWAD and **404/404** with it, both exit 0.
  Frozen M3-04/M3-05/M3-06/M4-01/M4-02/M4-03 owner fingerprints and synthetic
  PI01/PI02, SK, DM fixtures remain reproduced. `gen_renderer_correctness_golden.py`
  regeneration twice is byte-identical (SHA256
  `DB9704A00BB2B16C91EC629DB1A7A65AC14C44FF996BE83AB7C62D2A0C937DF2`).
- Real Windows GUI override harness rendered the repaired E3M2/E4M3/E4M8 views at
  exact 960x600 client and closed with exit 0; default E3M2/E4M3/E4M8/E1M6
  `--show-masked` windows also exited 0. Screenshots stayed in ignored build/.

### Primary sources and deviations

- Pinned `r_segs.c` `R_StoreWallRange`/`R_RenderSegLoop` (live ceilingclip and
  offscreen yl/yh; markceiling/markfloor blocks are inline, not separate
  functions), `r_plane.c` `R_MakeSpans`/`R_DrawPlanes`, `r_draw.c`
  `R_DrawSpan`/`R_DrawColumn` (`&127`), `r_things.c`
  `R_DrawMaskedColumn`, `r_main.c` clip-array setup.
- DoomPB keeps Long clip cells in a checked logical domain rather than emulating
  C `short` truncation; values outside drawable 0..199 are closed boundaries and
  source-legal visible intersections are identical. C byte-board offscreen
  writes are suppressed and counted, not fabricated into visible bands.
- Closed-door plane-over-wall overwrite is the only permitted base overlap. It is
  source-ordered (walls first, planes later), counted, and excluded from the
  disjoint wall-owned base count.
- E1M6 direct-post samples that the source would read into padding/adjacent bytes
  remain clamped to the last payload byte and counted; this safe deviation is not
  claimed byte-exact for those 40 rows. No WAD payload is committed.

## [Unreleased] - M4-03 masked midtextures and drawsegs (partial M4)

M4-03 adds the deferred back-to-front masked-middle pass. The wall loop captures
each masked span's raw `texturecolumn` into owned `drawseg_t`-equivalent records
with exact silhouette/openings snapshots, then `R_RenderMaskedSegRange`/
`R_DrawMaskedColumn` post drawing runs after walls, flats and sky in reverse
drawseg order. Only opaque PATCH post bytes are written; holes preserve the
underlying pixel. Single-patch columns use vanilla `&127` sampling; multi-cover
or absent-patch columns use a documented safe composed-run fallback. The opt-in
`--show-masked <ExMy>` preview combines walls, flats, sky and masked middles at
3x. Application version remains `0.3.0`; prior APIs, outputs, golden hashes and
CLI modes are unchanged.

### Added

- `src/Renderer/DrawSegs.pbi`: owned drawseg records, checked openings/pending
  arenas, SIL_NONE/TOP/BOTTOM/BOTH, `bsilheight`/`tsilheight` sentinels, exact
  post-wall top/bottom clip snapshots, one-time masked column capture/consumption
  and numeric statistics.
- `src/Renderer/MaskedTextureCache.pbi`: referenced masked texture cache with
  direct raw-PATCH columns and safe `TextureCompose`-derived fallback runs.
- `src/Renderer/MaskedDraw.pbi`: `R_DrawMaskedColumn` post primitive,
  `MaskedRenderSegRange`, coverage/tally and partial-range consumption.
- `WallTextureMapping.pbi`/`WallTextureCache.pbi`: masked middle pegging
  (`min` ceiling, `DONTPEGBOTTOM`) and masked material plan fields.
- `TexturedWallDraw.pbi`: optional drawseg capture hook; non-masked spans remain
  byte-identical.
- `PlaneRenderMain.pbi`/`PlaneDraw.pbi`: opt-in masked overlay after walls/flats/
  sky, reverse sweep, base/final hashes, overlay audit and `PlaneRenderGetMaskedStats`.
- `--show-masked` CLI parsing/help/title/diagnostics.
- `scripts/gen_masked_golden.py` independent masked oracle and tracked synthetic
  fixture `tests/fixtures/m4_masked_golden.pbi`.
- `tests/unit/masked_render_tests.pb` DM01-DM64, `tests/integration/m4_masked_tests.pb`
  DI01-DI03, `tests/integration/masked_support.pbi`, optional
  `tests/integration/m4_masked_iwad_tests.pb` DI04; wired `-MaskedTest`,
  `-MaskedIntegrationTest`, `-MaskedIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- DM01-DM64: 64 cases, 199 assertions, 0 failures.
- DI01-DI03: 3 cases, 104 assertions, 0 failures; synthetic M01 full base and
  masked frames match the independent oracle byte-for-byte; base hash
  `A367119377B8CED4`, final hash `04DDDF91492F44A7`; overlay
  writes/unique/repeated `18229/15869/2360`; base wall/regular/sky/uncovered
  `2566/0/5330/7973`; fixture SHA256
  `FF5F8B01C6B0014D1B87B2BC35A333FBDA6075F2E5833BE5F53C733B29894DB5`.
- DI04 owner: 1 case, 119 assertions, 0 failures; IWAD 12,408,292 bytes/MD5
  `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. E1M1/E1M2/E4M1 masked
  frames equal their sky-enabled base hashes (`B6C3BD9880758292`,
  `D32BD22FF01A9BBB`, `DF874858F45C8DCA`) because those player starts write no
  masked pixels. E1M6 at heading 0 writes 18 masked cells/495 pixels over base
  wall/regular `440/55`, changed 477, hash `78E1CD73E03B2045` **NOT LOCKED**.
- Executable harness aggregate: **913 cases / 7,185 assertions / 0 failures**
  without an IWAD and **924 cases / 8,346 assertions / 0 failures** with the
  owner IWAD; M2 owner `36/240` replaces synthetic `35/221` exactly once.
  `scripts/test.ps1`: **271/271** checks without an IWAD and **369/369** with it,
  both exit 0.
- Real GUI `--show-masked`: E1M1/E1M2/E4M1 player starts equal their sky base
  frames; E1M6 draws 3 masked records/91 columns/2,668 pixels over base
  wall/regular `2151/517`, final hash `023A6F51F79CE722` **NOT LOCKED**.

## [Unreleased] - M4-02 episode sky rendering (partial M4)

M4-02 adds episode sky rendering inside the unchanged creation-order
`R_DrawPlanes` pass. `E1My` selects `SKY1`-`SKY4`; only marked `F_SKY1` visplane
bands are drawn through the composed sky texture with vanilla BAM column mapping,
`skytexturemid` vertical sampling and `COLORMAP[0]`. The sky texture is resolved
and composed lazily only when a nonempty marked band exists, so indoor frames
remain byte-identical to the M4-01 preview and allocate no sky resource. The
opt-in `--show-sky <ExMy>` preview combines walls, flats and sky at 3x.
Application version remains `0.3.0`; prior APIs, outputs and CLI modes are
unchanged.

### Added

- `src/Renderer/SkyMapping.pbi`: episode identity (`SKY1`-`SKY4`), unsigned BAM
  wrapping, raw column `>> 22`, width masks, `skytexturemid`/`row128` policy and
  bounded short-texture fallback.
- `src/Renderer/SkyTextureCache.pbi`: one owning composed sky `TextureImage`
  through `TextureCompose`, reset/build-once lifecycle and allocation counters.
- `src/Renderer/SkyDraw.pbi`: marked-band scan, exact inclusive band drawing,
  `COLORMAP[0]`, wall/regular/sky coverage rejection and band/pixel/texel tallies.
- `PlaneDraw.pbi`/`PlaneRenderMain.pbi`: optional trailing sky context/masks;
  legacy calls stay source-compatible; lazy compose, three-layer 64,000-pixel
  audit, `PlaneRenderGetSkyStats`, transactional cleanup on every path.
- `--show-sky` CLI parsing/help/bootstrap/dispatch, `DoomPB - Textured Walls +
  Flats + Sky` title, and sky metadata printing. `--show-planes` output is
  unchanged.
- `scripts/gen_sky_golden.py` independent integer sky oracle and tracked synthetic
  fixture `tests/fixtures/m4_sky_golden.pbi`.
- `tests/unit/sky_render_tests.pb` SK01-SK48, `tests/integration/m4_sky_tests.pb`
  SI01-SI03, `tests/integration/sky_support.pbi`, optional
  `tests/integration/m4_sky_iwad_tests.pb` SI04; wired `-SkyTest`,
  `-SkyIntegrationTest`, `-SkyIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- SK01-SK48: 48 cases, 349 assertions, 0 failures.
- SI01-SI03: 3 cases, 140 assertions, 0 failures; PI02 synthetic sky frame hash
  `2F02C0C62419BD8E` and all-sky hash `4181FD4AA48052D5` match the independent
  oracle byte-for-byte; layers wall/regular/sky/uncovered
  `38173/15825/5980/4022`; fixture SHA256
  `6F3760A12A2EA97296C087DA0D9C7637555B8C0973CBF7A0C5038E21B9FC2FC8`.
- SI04 owner: 1 case, 85 assertions, 0 failures; IWAD 12,408,292 bytes/MD5
  `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. E1M1/E1M2 no-sky frames
  byte-identical to legacy `B6C3BD9880758292`/`D32BD22FF01A9BBB`. E4M1 selects
  SKY4 catalog index 242, 256x128 mask 255, 71 bands/1,191 pixels, layers
  `28649/34160/1191/0`, sky hash `DF874858F45C8DCA` **NOT LOCKED**; six raw
  patch/COLORMAP texel samples match.
- Full Windows regression: aggregate harness totals **846 cases/6,882 assertions**
  without an IWAD and **856 cases/7,924 assertions** with the owner IWAD, all
  failures 0; script totals **247/247** and **334/334** checks, both exit 0;
  legacy regression suites unchanged.
- Real GUI `--show-sky` E1M1/E1M2/E4M1: 960x600 client, WM_CLOSE exit 0;
  E1M1/E1M2 captures pixel-identical to legacy; E4M1 differs only in the 1,191
  sky pixels.

### Known gaps / deviations

- No sprites, masked midtexture back-to-front overlay, texture/flat animation,
  gameplay, audio or Linux x64 runtime (Linux **NOT RUN**).
- Owner sky frame hash is observed **NOT LOCKED**; no independent same-camera
  original-C image comparison (**REFERENCE UNAVAILABLE**).
- Textures shorter than 128 rows use a documented bounded modulo fallback; mask-0
  texels follow the composed index0/mask0 policy and are counted.

## [Unreleased] - M4-01 visplanes + real flats (partial M4)

M4-01 adds the first M4 slice in the existing online M3 pipeline while application
version `0.3.0` and prior M1/M2/M3 APIs/outputs stay intact. It collects online
visplanes at subsector entry (`R_FindPlane`), checks/widens/splits emitted spans
(`R_CheckPlane`), marks floor/ceiling bands before clip mutation, builds spans and
draws real 64x64 `FlatLoad` floors/ceilings after the textured wall pass using
source-formula `R_MapPlane`/`R_DrawSpan`, `zlight[16][128]` and `COLORMAP`.
`F_SKY1` is recognized/normalized/deferred with band/pixel counts and never loaded
or drawn as a flat. The opt-in `--show-planes <ExMy>` preview combines walls,
floors/ceilings and deferred sky background at 3x for E1M1/E1M2/E4M1.

### Added

- `src/Renderer/Planes.pbi`: visplane frame, source-order Find/CheckPlane, 322-
  column top/bottom boards, pre-clip MarkCeiling/MarkFloor, subsector eligibility,
  sky resolution, timeline visits.
- `src/Renderer/PlaneFill.pbi`, `PlaneDraw.pbi`: exact MakeSpans open/close order
  with sentinels, bounded row-span trace, 16.16 row cache and inclusive span draw.
- `src/Renderer/PlaneMapping.pbi`, `PlaneFlatCache.pbi`: yslope/distscale/base
  scales, checked planeheight/light row, 16x128 zlight map indexes, used-only
  owning flat image cache.
- `src/Renderer/PlaneRenderMain.pbi`: transactional combined wall+flat frame,
  explicit 0/1 64,000-byte coverage audit, owned private frame discarded on error,
  optional span trace, counters and FNV result.
- `--show-planes` CLI wiring plus `DoomPB - Textured Walls + Flats` window title.
- `scripts/gen_plane_golden.py` independent integer oracle → tracked synthetic
  fixture `tests/fixtures/m4_plane_golden.pbi`; P02 synthetic map builder.
- `tests/unit/plane_render_tests.pb` PL01–PL60, `tests/integration/m4_plane_tests.pb`
  PI01–PI03, optional `tests/integration/m4_plane_iwad_tests.pb` PI04; wired
  `-PlaneTest`/`-PlaneIntegrationTest`/`-PlaneIwadTest` and Bash equivalents.

### Verified (Windows x64, PureBasic 6.41)

- PL01–PL60: 60 cases, 211 assertions, 0 failures.
- PI01–PI03: 3 cases, 76 assertions, 0 failures; full synthetic frame hashes
  `59E2505D8A6CAD85` (PI01) and `CE2C4D994F5EDF3A` (PI02) match the independent
  oracle byte-for-byte; legacy M3-06 synthetic hash preserved.
- PI04 owner: 1 case, 150 assertions, 0 failures; IWAD 12,408,292 bytes/MD5
  `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. Combined floor/ceiling/
  sky counters: E1M1 floor 25695/ceiling 25937/sky 0, E1M2 24660/24982/0, E4M1
  22644/11516/1191 deferred sky pixels. New combined raw hashes
  `B6C3BD9880758292`, `D32BD22FF01A9BBB`, `0AFA2E970F9C08C8` are **NOT LOCKED**.
  Frozen M3-04 span/counter and M3-05 debug hashes preserved; historical M3-06
  textured hashes unchanged (NOT LOCKED).
- Full Windows regression scripts run **211/211 checks** without an IWAD and
  **291/291 checks** with the owner IWAD, both exit 0; seven `--show-planes`
  CLI smoke cases (13 assertions) pass alongside every prior suite.
- Real GUI M4-01 previews E1M1/E1M2/E4M1: verified 960x600 client area, clean
  window close exit 0, and `PrintWindow` client captures visually show real
  textured floors/ceilings and deferred black `F_SKY1` background with no
  observed wall overwrite/striping. Screenshots live only in ignored temp
  storage and are never tracked.

### Known gaps / deviations

- No M4-02 sky pixel texture, sprites, masked-midtexture back-to-front overlay or
  gameplay; combined preview is a partial M4 development slice.
- Plane bottom padding cells are `0` (top sentinel `0xFF` unchanged) instead of
  source-uninitialized values; documented safe test surface.
- Lower-tier fill clamp uses the pre-column clip snapshot consistent with the
  frozen M3 wall rasterizer; documented difference from source ordering.
- Linux x64 runtime **NOT RUN**; Bash scripts are syntax-only under Git Bash.
- New owner combined hashes are not accepted goldens without independent
  same-camera source comparison.

## [0.3.0] - 2026-11-27 (prepared; owner commit/tag pending)

M3-07 closes Windows x64 integration of M3-01 through M3-06 as a truthful
**wall-only textured preview** release scope. Application version `0.3.0` was
prepared only after mandatory smoke/regression/resource/GUI gates; owner staging,
commit and annotated tag remain pending. M3-01, M3-02, M3-03, M3-04, M3-05, M3-06
and M3-07 modules/tests are in the working tree. M3-04 produces headless, owned
numeric screen-column visibility intervals and counters. M3-05 adds checked static
viewz, exact `R_StoreWallRange`/`R_ScaleFromGlobalAngle` vertical projection and
12-bit interpolation, a transactional 320x200 wall-only frame with one-color
middle/upper/lower tiers and an opt-in player-start preview. M3-06 turns those
tiers into composed wall-texture columns with exact horizontal coordinates/width
masks, `dc_iscale` vertical stepping, pegging texturemids and vanilla
`scalelight[16][48]` `COLORMAP` lighting. M3-07 adds the synthetic MR01-MR36 +
RI01-RI03 release matrix, optional real-IWAD RI04, BEN01 timing and wired build/
test targets, preserving the older debug/textured fixture layers. Complete vanilla
`drawseg_t`, masked midtexture back-to-front drawing, visplanes/flats/sky, sprites,
gameplay/audio/saves/demos and verified Linux x64 remain later or unverified work.


### Added

- `src/Core/Fixed.pbi`: dependency-free signed 16.16 arithmetic (`FixedMul`,
  early-saturating `FixedDiv`, checked `FixedDiv2Checked`, checked integer/map
  conversions, arithmetic floor extraction and explicit low-32 wrap) reproducing
  Linux Doom 1.10 `m_fixed.c` observable behaviour without `I_Error` or C UB.
- `tests/unit/fixed_math_tests.pb`: FM01–FM40 plus FI01–FI03 synthetic cases with
  independent floor/guarded/double oracles, a fixed LCG seed and deterministic
  repeatability (43 cases, 318 assertions).
- `tests/integration/m3_fixed_iwad_tests.pb`: optional read-only FI04 bridge that
  converts signed E1M1/E1M2/E4M1 vertex coordinates and sector heights to 16.16
  and verifies reproducibility (REPORT ONLY / NOT RUN without a WAD path).
- `-FixedTest` / `--fixed-test` build targets; optional `-FixedIwadTest` /
  `--fixed-iwad-test`; both test runners execute the new suites.
- `DoomPB.pb` includes the math module without changing CLI or gameplay logic.

- `src/Core/Angle.pbi`: raw unsigned 32-bit BAM constants, modulo-2^32
  add/subtract/negate, fine-index `(raw>>19)&8191`, signed-bit transport
  documentation and a Quad angle result carrier for `ANG180`/`ANG270`.
- `src/Core/TrigTables.pbi` + generated `TrigTablesData.pbi`: exact pinned
  `finetangent` (4096), `finesine` (10240) and `tantoangle` (2049) values in an
  immutable DataSection, validated indexes, the original cosine sine-offset
  alias and checked `DoomSlopeDivChecked` with unsigned shift-before-division
  semantics.
- `src/Renderer/Geometry.pbi`: checked equivalent primitives for
  `R_PointToAngle`/`R_PointToAngle2`, `R_PointToDist`, `R_PointOnSide` and
  `R_PointOnSegSide`; explicit origins, unsigned BAM branches, original fixed
  products/sign shortcut/tie rules and documented overflow/coincident policies.
- Developer-only generators `scripts/gen_trig_tables.py` and
  `scripts/gen_geometry_golden.py`; tracked numeric table data and generated
  golden fixture, buildable without the local C tree at build/runtime.
- `tests/unit/angle_geometry_tests.pb`: AG01-AG48 (48 cases, 277 assertions)
  covering BAM constants/wrap/indexing, whole-table shape/samples/full hashes,
  cosine alias, SlopeDiv edge/oracle cases, all eight angle octants, distances,
  node/seg sides, synthetic map bridge and error/repeat stability.
- `tests/integration/m3_geometry_tests.pb`: I01-I03 (3 cases, 40 assertions)
  covering dependency-free composition, stable immutable tables, synthetic map
  conversions and a 15-operation deterministic snapshot.
- `tests/integration/m3_geometry_iwad_tests.pb`: optional read-only I04 for
  E1M1/E1M2/E4M1 sample counts and non-reconstructable canonical geometry
  checksums.
- `-GeometryTest`, `-GeometryIntegrationTest`, `-GeometryIwadTest` PowerShell
  targets and `--geometry-test`, `--geometry-integration-test`,
  `--geometry-iwad-test` Bash targets; both test runners execute the new suites.

- `src/Renderer/Camera.pbi`: caller-owned fixed `BspCamera` with signed 16.16 X/Y,
  raw unsigned BAM heading in `.q`, checked map-unit/fixed creation, transactional
  setters, idempotent empty reset and read-only accessors. No simulation/renderer
  globals are mutated.
- `src/Renderer/BSP.pbi`: deterministic, iterative `R_RenderBSPNode`-equivalent
  traversal from a ready validated `MapLevel`; original near-before-far order via
  the existing exact point-on-node geometry; owned chronological
  `SUBSECTOR`/`SEG` trace with stable leaf/seg/sector/linedef/side links; explicit
  bounded LIFO stack, 1,000,000-event and 4,000,000-work caps, checked growing
  storage, transactional reset and deterministic shared-DAG repetition.
- Deliberately deferred `R_CheckBBox`/viewangletox/clipangle/solidsegs occlusion:
  the far child is always traversed, occlusion-skip counter stays zero, and the
  trace is documented as a chronological BSP walk rather than a visible-surface
  list. No wall projection, drawsegs, textured columns, planes or sprites.
- `tests/unit/bsp_traversal_tests.pb`: B01-B48 (48 cases, 669 assertions) covering
  null/unready/corrupt roots, zero-node root, side ties/signed/diagonal partitions,
  nested order, last-node roots, child encoding, absolute seg ranges/interleaving,
  links/sentinels, rejected invalid ranges/cycles, a 300-node deep iterative chain,
  an independent recursive LIFO oracle, heading neutrality, camera exactness/raw
  BAM/overflow, geometry failure cleanup, repeatability/lifetime/reset/accessors,
  deterministic DAG repetition and controlled exponential-DAG budget exhaustion.
- `tests/integration/m3_bsp_tests.pb`: I01-I03 (3 cases, 87 assertions) through the
  real synthetic WAD/MapLevel APIs: full nested trace/order/links; WADClose,
  level-reset, distinct map load/reload, reopen, repeat reset, failed-build
  cleanup; malformed node rejection, late geometry and DAG budget failures with
  unchanged camera/level and valid recovery.
- `tests/integration/m3_bsp_iwad_tests.pb`: optional read-only I04 for a legal
  owner IWAD; player-one THING fixed camera, complete E1M1/E1M2/E4M1 cull-free
  traces, duplicate/missing checks, repeat hashes and before/after size+MD5
  unchanged verification.
- `-BspTest`, `-BspIntegrationTest`, `-BspIwadTest` PowerShell targets;
  `--bsp-test`, `--bsp-integration-test`, `--bsp-iwad-test` Bash targets.
  `scripts/test.ps1` gains optional `-IwadPath`; `scripts/test.sh` gains optional
  `IWAD_PATH`. With a path they run read-only M3-03 I04 and `--map-info`
  E1M1/E1M2/E4M1 CLI checks; without one I04 reports NOT RUN.
- `src/DoomPB.pb` includes Camera/BSP for compile coverage only; CLI, version and
  ordinary startup remain unchanged.
- README/PORTING_NOTES/DEVELOPMENT_PLAN/CHANGELOG document the M3-03 trace as a
  non-rendering capability, its deferred occlusion boundary, ownership/budget/DAG
  policy and observed results.

- `src/Renderer/Projection.pbi`: immutable owned equivalent of
  `R_InitTextureMapping` for the canonical 320-column logical view; normalized
  4096 `viewangletox`, retained 4096 pre-fencepost entries for diagnostics, 321
  `xtoviewangle`, original focal `10477766`/constants and raw unsigned
  `clipangle` `0x20080000`; explicit checked table indexes and idempotent reset.
- `src/Renderer/ClipSegs.pbi`: owned equivalent of `R_ClearClipSegs`,
  `R_ClipSolidWallSegment`, `R_ClipPassWallSegment`; inclusive column posts,
  original left-to-right emission order, fixed two sentinels, checked real-post
  insertion/consolidation, pre-reserved transactional growth and caps; supports
  independently tested widths 1..320.
- `src/Renderer/WallVisibility.pbi`: source-faithful `R_AddLine` with exact raw
  unsigned angle wrap, strict backface/FOV/zero-pixel reject order, catalog-aware
  or canonical-raw SOLID/PASS/empty-trigger classification, and owned ordered
  `WallSpan` records; full `R_CheckBBox`/`WallBoxPosition`; online near-first
  iterative BSP walk where far boxes run only after real occlusion exists, with
  distinct bbox/occlusion counters and transactional result reset/failure.
- Deterministic fixture generators `scripts/gen_projection_golden.py` and
  tracked `tests/fixtures/m3_projection_golden.pbi`; an independent Python oracle
  for all 4096 normalized/4096 pre/inverse 321 entries and canonical FNV hashes.
- `tests/unit/wall_clipping_tests.pb`: WC01-WC52 covering projection constants/
  whole tables/pre/inverse/manual tangent fenceposts, sentinel clipping in tiny
  frames, solid/pass emission, adjacent/overlap/repeat growth, independent
  reference `R_AddLine`, stricter left/right tie helpers, classification/identity
  fallback/catalog routes, all 48 checkcoord bytes plus reachable boxpos,
  occluded/visible/behind/vs-cardinal bboxes, online walk order/pruning/zero-leaf/
  failure/recovery and deterministic lifetime counters.
- `tests/integration/m3_wall_clip_tests.pb`: I01-I03 fresh synthetic ten-lump
  PWADs through real WAD/MapLevel APIs; near SOLID occludes far leaf; unchanged
  M3-03 cull-free chronologies/hashes versus M3-04 SOLID occlusion and PASS
  control; A->B->A reload/direction-change/Reset/repeat and corrupt-edge
  transactional failure/recovery with identical restored fingerprint.
- `tests/integration/m3_wall_clip_iwad_tests.pb`: optional read-only I04 builds
  decoded PNAMES/TEXTURE1/TEXTURE2 and F_START/F_END catalogs, reuses one classic
  projection, loads E1M1/E1M2/E4M1 with player-one THING cameras, cross-checks
  cull-free reachable totals, audits every span against decoded seg/line/side/
  sector identity and recomputes catalog-aware SOLID/PASS kind, then verifies
  counters/bbox breakdown/live occlusion/repeat+Reset fingerprints and
  unchanged size/MD5.
- `-WallClippingTest`, `-WallClippingIntegrationTest`, `-WallClippingIwadTest`
  PowerShell targets and `--wall-clipping-test`,
  `--wall-clipping-integration-test`, `--wall-clipping-iwad-test` Bash targets;
  `scripts/test.ps1` and `scripts/test.sh` run WC01-WC52, synthetic I01-I03 and
  optional real-IWAD I04, with `-IwadPath`/`IWAD_PATH` adding the read-only pass.
- `src/DoomPB.pb` compile-only includes Projection/ClipSegs/WallVisibility; CLI,
  version `0.2.0` and ordinary startup remain unchanged.
- README/PORTING_NOTES/DEVELOPMENT_PLAN/CHANGELOG document M3-04 as headless
  screen-column visibility, source/safety deviations, deferred drawseg/pixel/
  vertical/textured work and observed results.

- `src/Renderer/WallView.pbi`: caller-owned M3-03 `BspCamera` plus checked signed
  16.16 static `ViewZ`; floor map units are converted to fixed and
  `VIEWHEIGHT=41*FRACUNIT` added with signed64 bounds before any publish;
  transactional fixed/map-unit setters, idempotent reset, read-only accessors.
- `src/Renderer/WallProject.pbi`: dependency-checked equivalent of `r_segs.c`
  `R_StoreWallRange`/`r_main.c` `R_ScaleFromGlobalAngle`: seg raw `SHORT<<16`
  BAM conversion, normal/offset/dist angles, `R_PointToDist`/finesine distance,
  scale1/scale2/step clamp, front/back heights, closed-door/SKY1/wrong-side
  overrides, catalog-aware flat/middle tier presence, original 12-bit
  `topfrac`/`bottomfrac`/pix edges and numeric per-span `WallSpanPlan`. Ordinary
  signed 16.16 arithmetic stays source-exact; C signed-overflow sites use
  documented low32 helpers; `abs(INT32_MIN)`, negative scale indexes, endpoint
  scale-step overflow and coincident seg-v1/camera are diagnosed; single-column
  scale2=scale1/step=0 policy preserved. No texture/flat/sky/light/sprite pixels.
- `src/Renderer/WallDraw.pbi`: M3-05 bounded rasterizer of `R_RenderSegLoop` into
  the existing 320x200 indexed `FrameBuffer`: 320 ceilingclip/floorclip arrays
  initialized -1/200, exact `(topfrac+HEIGHTUNIT-1)>>12` / `bottomfrac>>12`
  inclusive contracts, source tier clip/mark branches, pixhigh/pixlow increments
  only in active two-sided tiers; one-sided middle closes column to 200/-1.
  Solid debug palette indices background `0`/middle `176`/upper `252`/lower `96`;
  one contiguous clip allocation, no allocation in the column loop; canonical
  FNV-1a64 over exact 64,000 row-major bytes with fixed 16 uppercase hex text.
- `src/Renderer/RenderMain.pbi`: `WallPlayerSubsectorChecked` bounded original
  `R_PointInSubsector` equivalent incl zero-node root; `WallRenderPlayerStartView`
  exact-one player `type=1`, signed16 x/y checked fixed, original
  `ANG45*(angle/45)` unsigned wrap, derived floor sector and static
  `floor+41` viewz; transactional `WallRenderFrame` reads M3-04 ordered spans as
  sole authority, builds one plan per span, draws into a private plane and only
  publishes/releases the caller target after whole-frame success; failure leaves
  target byte state unchanged and frees clip/plans/frame; one metadata + one
  clip + one frame allocation (Allocations=3 on owner maps), no target/map/
  catalog/view retention, idempotent result Reset and read-only stats/hash/plan
  accessors.
- `src/Graphics/Video.pbi`: `VideoShowFramebuffer` accepts an optional custom
  `Title.s` for the preview window; the existing default TITLEPIC window title,
  size, 3x nearest-neighbour client and close/release path remain unchanged.
- `src/DoomPB.pb`: opt-in `--iwad <path> --show-walls <ExMy>` static player-start
  wall-only preview at 3x with coarse counters and canonical hash; existing
  `--show-title`/`--map-info`/`--lump-info`/`--dump-info`/`--version`/`--help`/
  no-argument paths and exit codes unchanged (conflict diagnostics name the new
  exclusive option); version `0.2.0`.
- Independent generator `scripts/gen_wall_projection_golden.py` and tracked
  synthetic-only numeric fixture `tests/fixtures/m3_wall_projection_golden.pbi`
  (A/B/E/T/C spans, plans, sample palette rows, frame hashes); generator consumes
  only pinned numeric tables and separate integer formulas, never production
  output. Deterministic double regeneration SHA256
  `CE4607EC1D93D734875EE48C5602AB75FD499FC80AA622607DB9E62093F53198`.
- `tests/unit/wall_projection_tests.pb`: WP01-WP56 **56 cases / 738 assertions**,
  unit fixture support with explicit SEGS raw angle, exact projection/distance/
  scale/heights/tiers/sky/closed-door/wrong-side/flats/absent-middle, five
  scalar scene oracles, sample rows/hashes, headed/viewz alternations, all
  documented arithmetic edges, transactional budgets/reset/lifetime/canonical
  zero-padded text/repeat identity.
- `tests/integration/m3_wall_render_tests.pb`: WI01-WI03 **3 cases / 147
  assertions**, real synthetic ten-lump `MapLevel` path through M3-04 visibility,
  M3-05 plans and transactional frames; independent 64,000-byte FNV, palette
  audit, tier reconciliation, occlusion crossing, portal gaps, y=0/199 bounds,
  malformed seg/coincident divide/invalid viewz/budget/invalid pixels/recovery,
  A-B-A caller target lifetime, ANG45 noncommutative hash and canonical text.
- `tests/integration/m3_wall_render_iwad_tests.pb`: optional WI04 **1 case / 288
  assertions**, E1M1/E1M2/E4M1 catalogs/validation/player-start camera with
  independent equivalent THING/leaf/floor/viewz, unchanged M3-04 span/counter
  fingerprints, three repeated compiled frames, exact independent FNV and
  palette-indices audit, allocations/boundaries, before/after MD5/size unchanged.
- `-WallProjectionTest`, `-WallRenderIntegrationTest`, `-WallRenderIwadTest`
  PowerShell targets; `--wall-projection-test`, `--wall-render-integration-test`,
  `--wall-render-iwad-test` Bash targets. `scripts/test.ps1`/`test.sh` run
  WP01-WP56, WI01-WI03 and optional WI04 after all prior suites; `-IwadPath`/
  `IWAD_PATH` runs WI04 read-only and now wires the pre-existing M2 owner-I04
  mode once rather than both synthetic+owner modes.
- README/PORTING_NOTES/DEVELOPMENT_PLAN/CHANGELOG document M3-05 module/C
  correspondence, fixed/edge derivation, sky/missing-texture policy, ownership/
  lifetime, actual frame hashes/counters, GUI visual status, cumulative totals
  and remaining textured/plane/sprite/gameplay gaps.

M3-06 textured wall columns and vanilla lighting:

- `src/Renderer/WallTextureMapping.pbi`: checked source helpers for exact
  `rw_offset` (`offsetangle` unsigned comparisons/clamp/sign, `finesine` lookup,
  signed fixed product and separate `SIDEDEFS.textureoffset`/`SEGS.offset`
  additions), `rw_centerangle`, per-X `finetangent` texturecolumn, vanilla width
  mask (highest power of two ≤ width − 1), unsigned `&` wrap, `dc_iscale =
  0xFFFFFFFF / unsigned(scale)`, 16.16 `frac` start/advance, exact `&127` rows for
  ≥128 heights and bounded modulo-height source rows for <128 heights, one-sided/
  upper/lower pegged `dc_texturemid` helpers and uncovered-mask reporting.
- `src/Renderer/WallTextureCache.pbi`: one entry per distinct visible painted-tier
  TextureCatalog index, each owning an embedded M2-composed `TextureImage`
  pixel+mask plane through existing `TextureCompose`; first/duplicate-name
  catalog resolution, side 0/1 top/bottom-then-middle field selection, canonical
  absent `-`/all-NUL and original index-0 NoTexture handling, tier-flag gating,
  masked two-sided middles detected/counted but not composed/painted, checked
  width-mask/height metadata, exact unique-count entries and budgeted allocation,
  transactional reset/failure cleanup, no borrowed WAD/map/catalog pointer after
  build, explicit reopen invalidation contract (no stale lump index reuse).
- `src/Renderer/WallLighting.pbi`: pinned `LIGHTLEVELS=16`, `LIGHTSEGSHIFT=4`,
  `MAXLIGHTSCALE=48`, `LIGHTSCALESHIFT=12`, `NUMCOLORMAPS=32`, `DISTMAP=2`;
  classic full-detail 320-column `startmap=(15-i)*4` / `level=startmap-j/2`
  truncation/clamp table, front-sector light row with source horizontal (`--`)/
  vertical (`++`) corrections and 0..15 clamp, `scale>>12` 0..47 column index,
  `colormap[map][texel]` mapping; ≥32-table `COLORMAP` gate; numeric map indexes
  not borrowed table pointers; `extralight=0`; dynamic/fixedcolormap deferred.
- `src/Renderer/TexturedWallDraw.pbi`: M3-05 tier/clip ordering byte-for-byte,
  replacing solid palette indices with composed texels mapped through
  `scalelight`; inclusive `dc_yl..dc_yh`, shared ceiling/floor clip, per-X scale/
  topfrac/bottomfrac steps, one-sided middle closes 200/-1, upper pixhigh / lower
  pixlow steps, only clip side effects for deferred planes/markfloor/sky/sprites;
  bounded source column/row/palette/screen checks; mask=0 uncovered texels use the
  M2 composed index-0/mask-0 policy routed through COLORMAP and counted; 255 stays
  opaque; no per-column/per-pixel allocation; atomic tally publication per span.
- `src/Renderer/TexturedRenderMain.pbi`: transactional textured frame orchestration
  using M3-04 spans as sole authority and one M3-05 `WallSpanPlan` per span; builds
  used-texture cache and 16×48 light table, creates one `WallTextureSpanPlan`
  per span carrying numeric texture slots/heights/masks/pegging mids/raw offset/
  center/light row, one 2,560-byte clip and one private 64,000-byte background frame;
  target publication only on whole-frame success, failure frees every private/cache/
  metadata resource and leaves caller target bytes unchanged; result owns numeric
  copied plans/counters/hash only; no MapLevel/WAD/catalog/cache/frame/table/texture
  pointer retained; canonical FNV-1a64/16 uppercase hex over exact palette bytes.
- `src/DoomPB.pb`: opt-in `--iwad <path> --show-textured-walls <ExMy>` loads the
  existing WAD→PLAYPAL/PNAMES/TEXTURE1/2/flat catalog→validated map→projection→
  player-one view→M3-04 visibility→M3-05 plans pipeline plus `COLORMAP` and cache,
  renders one textured 320x200 frame at 3x, prints detailed counters/hash; old
  `--show-walls` debug mode remains pixel/hash identical; conflicts, help, usage and
  exit codes extended while old behavior/version `0.2.0` stay unchanged.
- Independent generator `scripts/gen_wall_texture_golden.py` and tracked
  synthetic-only `tests/fixtures/m3_wall_texture_golden.pbi`: published geometry
  oracle plus separate integer/material/scalelight/COLORMAP formulas compute
  TI01/TI02 full 64,000-byte frames, hashes, independent M3-04 span fingerprints,
  samples, span/62-field plan vectors, cache/types/counters; no commercial bytes or
  production renderer output.
- `tests/unit/wall_texture_tests.pb`: WT01-WT60 **60 cases / 545 assertions**, all
  required catalog/side selection/null/malformed/duplicate/reopen/cache ownership/
  mask/offset/column/iscale/frac/row/peg/tier/portal/closed-door/clip/COLORMAP/
  scalelight/lights/scale-index/mapping/masked-ordering/frame-rollback/FNV/legacy
  and nearest-neighbour categories with synthetic oracles.
- `tests/integration/m3_wall_texture_tests.pb`: TI01-TI03 **3 cases / 116
  assertions** through real self-authored WAD/texture/COLORMAP/map APIs; full
  synthetic frames/hashes/samples/plans/counters equal independent fixtures, A-B-A
  reopened cache invalidation, stale-patch rejection, repeats/reset, late failure
  rollback, missing TEXTURE1/PNAMES/COLORMAP recovery.
- `tests/integration/m3_wall_texture_iwad_tests.pb`: optional TI04 **1 case / 128
  assertions** E1M1/E1M2/E4M1 read-only, real texture pixels/counters, repeat full
  plane byte equality, M3-04/M3-05 fingerprints preserved; stable new hashes are
  printed `NOT LOCKED` pending independent C-equivalent sampling (visual/repeat
  evidence only).
- `tests/integration/wall_texture_support.pbi`: synthetic PWAD/texture/patch/
  COLORMAP/map builders with optional `IncludeTextures`/`IncludeColormap` flags for
  malformed tests; existing callers default unchanged.
- `-WallTextureTest`, `-WallTextureIntegrationTest`, `-WallTextureIwadTest`
  PowerShell targets; `--wall-texture-test`, `--wall-texture-integration-test`,
  `--wall-texture-iwad-test` Bash targets appended after all existing M3-05 suites,
  preserving prior selectors. `-IwadPath`/`IWAD_PATH` adds TI04 read-only.
- README/PORTING_NOTES/DEVELOPMENT_PLAN/CHANGELOG document M3-06 C correspondence,
  mapping/mask/short-height/masked-deferral/lighting limits, cache lifetime/reopen,
  actual tests/hashes/counters and Windows PASS/Linux NOT RUN.

### Verified

- Windows x64, PureBasic 6.41: fixed math suite 43 cases / 318 assertions / 0
  failures; optional FI04 with the owner's local IWAD 1 case / 32 assertions / 0
  failures.
- M3-02 angle/geometry suite 48 cases / 277 assertions / 0 failures; synthetic
  integration I01-I03 3 cases / 40 assertions / 0 failures; optional owner-IWAD
  I04 1 case / 29 assertions / 0 failures for E1M1/E1M2/E4M1.
- Pinned table verification: `finetangent` 4096 / `6E300CFD277525E1`,
  `finesine` 10240 / `ADD266F0CB7B06B6`, `tantoangle` 2049 /
  `56213612F87A0F4A`; runtime DataSection whole-array hashes match, and a separate
  Python oracle over the pinned source confirms table samples and algorithm
  vectors.
- Owner IWAD canonical geometry checksums: E1M1 `0DCDBF94926A3A32`, E1M2
  `A0CE3E0A0142A80E`, E4M1 `B7D9E25BCA4CF7B5`; repeated loads identical.
- `scripts/test.ps1`: observed 86/86 checks at the M3-02 increment; all prior
  M0/M1/M2/M3-01 suites rerun green (464 synthetic cases / 2,704 assertions);
  owner-IWAD runs M2 integration 36/240, M3-01 FI04 1/32 and M3-02 I04 1/29.
  `--version` prints `DoomPB 0.2.0`, `--help`, `--dump-info`, `--lump-info`,
  `--map-info` and `--show-title` remain available. Linux x64 NOT RUN.

- M3-03, Windows x64 PureBasic 6.41: B01-B48 **48 cases / 669 assertions / 0
  failures**; synthetic I01-I03 **3 cases / 87 assertions / 0 failures**; optional
  owner-IWAD I04 **1 case / 45 assertions / 0 failures**. The owner Ultimate Doom
  1.9ud `DOOM.WAD` (12,408,292 bytes, MD5 `c4fe9fd920207691a9f493668e0a2083`)
  stayed unchanged before/after read-only runs.
- M3-03 real cull-free traces (player-start camera): E1M1 239 subsectors / 747
  segs / 986 events / 238 nodes / FNV-1a64 `E45EF6B5D6BF7660`; E1M2 448 / 1,463 /
  1,911 / 447 / `33F4DA57BA294E8A`; E4M1 196 / 695 / 891 / 195 /
  `251409E7266F6A9`. Duplicate/missing subsector and seg occurrences are 0/0 in
  every map; occlusion skips 0; repeated traces identical.
- Full regression rerun: prior synthetic totals remain green at 464/2,704; new
  BSP unit/integration totals make the synthetic/non-IWAD observed total **515
  cases / 3,460 assertions / 0 failures**. Optional owner-IWAD runs add M2
  integration 36/240, M3-01 FI04 1/32, M3-02 I04 1/29 and M3-03 I04 1/45: combined
  observed **519 cases / 3,585 assertions / 0 failures**.
- `scripts/test.ps1`: without an IWAD path **101/101 checks pass**; with
  `-IwadPath` for the legal local IWAD **117/117 checks pass**, including read-only
  I04 and `--map-info E1M1/E1M2/E4M1`. `build.sh`/`test.sh` mirror the flags and
  Git Bash `bash -n` passes; Linux x64 runtime remains NOT RUN.
- CLI regression: `--version` = `DoomPB 0.2.0` exit 0; `--dump-info` prints a
  12,408,292-byte IWAD with 2,306 lumps; `--lump-info PLAYPAL` index 0/offset 12/
  size 10,752;
  `--map-info` E1M1/E1M2/E4M1 exit 0; `--show-title` opened
  `DoomPB - TITLEPIC (M1-04)` at 960x600, accepted WM_CLOSE and exited 0.

- M3-04, Windows x64 PureBasic 6.41: WC01-WC52 **52 cases / 474 assertions / 0
  failures**; synthetic WAD/level/camera/visibility I01-I03 **3 cases / 115
  assertions / 0 failures**; optional owner-IWAD catalog-aware I04 **1 case / 117
  assertions / 0 failures**. The owner Ultimate Doom 1.9ud `DOOM.WAD`
  (12,408,292 bytes, MD5 `c4fe9fd920207691a9f493668e0a2083`) stayed unchanged
  before/after read-only runs; PNAMES 351, textures 287, flats 111 decoded and
  resolved.
- Projection oracle verified all 4096 normalized `viewangletox`, 4096 retained
  pre-fencepost and 321 `xtoviewangle` entries; focal length `10477766`
  (`0x9FE0C6`), clipangle `0x20080000`; canonical FNV-1a64 hashes normalized
  `F45B52285F25D5DF`, pre `EAE596370F96286A`, inverse `4EC83D702DA4CD32`.
- Synthetic integration fingerprints (measured equality with explicit expected
  tuples): I01 two-leaf SOLID `60A24EC7D48916B4`; I02 quad SOLID
  `5EEDC66C4BB96932`, PASS control `6CD6B90817A62A89`; I03 ANG180 visible
  `874812E8D8EFE267`. The unchanged M3-03 cull-free quad traces remain distinct
  from the M3-04 visibility fingerprints.
- M3-04 real online visibility (player-start camera, catalog-aware):
  - E1M1: 35 spans / 49 online nodes / 32 leaves / 103 segs; solid/pass
    candidates 23/15; backface 41, FOV left/right 24/0, zero-width 0, empty 0;
    bboxes 49 = visible/occluded/unknown 31/18/0; clip growth ranges/spans 1/0,
    allocations 5, work items 260; span FNV `74B485154CE29B0B`; counters FNV
    `7ADB45DBF2611B77`.
  - E1M2: 54 spans / 69 nodes / 42 leaves / 151 segs; candidates 42/33;
    backface 62, FOV 9/0, zero-width 5; bboxes 41/28/0; growth 1/0, allocations
    5, work 360; span FNV `8AC0627513C4B619`; counters FNV `83CAB0E1049B850A`.
  - E4M1: 69 spans / 49 nodes / 40 leaves / 159 segs; candidates 26/55;
    backface 65, FOV 2/0, zero-width 10, empty 1; bboxes 39/10/0; growth 1/1,
    allocations 6, work 276; span FNV `9FD0B15A0F33197E`; counters FNV
    `CCAA2442EB270717`.
  All three cull-free cross-checks retain E1M1 238/239/747, E1M2 447/448/1,463,
  E4M1 195/196/695 node/leaf/seg totals with zero trace occlusion; each online
  pass reports positive live occlusion and fewer leaf visits, every span passes
  decoded source-identity/kind audit, and repeat/explicit-Reset Builds reproduce
  identical span+counter fingerprints.
- Full regression rerun after M3-04 (observed): the ten individual M1/M2 WAD
  executables re-measured 17/146, 21/152, 34/197, 24/199, 31/191, 33/165, 30/141,
  39/300, 51/190 and 55/167; their sum is **335 cases / 1,848 assertions**. The
  earlier report's 375/1,668 aggregate was a manual report arithmetic error only;
  no suite expectation/production code changed. Before adding the new suites the
  rerun reproduced the M3-03 baseline exactly: prior synthetic/non-IWAD suites
  **515 cases / 3,460 assertions / 0 failures** and prior suites including
  optional owner-IWAD runs **519 cases / 3,585 assertions**. Adding M3-04
  WC01-WC52 (52/474) and synthetic I01-I03 (3/115) gives the synthetic observed
  total **570 cases / 4,049 assertions / 0 failures**. Optional owner-IWAD runs
  add M2 I04 1/19, M3-01 FI04 1/32, M3-02 I04 1/29, M3-03 I04 1/45 and M3-04 I04
  1/117: combined observed all suites **575 cases / 4,291 assertions / 0
  failures**. No old suite count/assertion expectation or M3-03 hash was changed.
- `scripts/test.ps1`: without an IWAD path **116/116 checks pass**; with
  `-IwadPath` for the legal local IWAD **138/138 checks pass**, including read-only
  M3-03/M3-04 I04 and `--map-info E1M1/E1M2/E4M1`. `build.sh`/`test.sh` mirror
  the new flags and Git Bash `bash -n` passes; Linux x64 compilation/runtime
  remains NOT RUN.
- Main `src/DoomPB.pb --check` and build exit 0; CLI `--version` still
  `DoomPB 0.2.0`; unknown option exit 2, missing WAD exit 1 and
  `--show-title`/`--dump-info` conflict exit 2 behaved unchanged in smoke tests.

- M3-05, Windows x64 PureBasic 6.41: WP01-WP56 **56 cases / 738 assertions / 0
  failures**; synthetic WI01-WI03 **3 cases / 147 assertions / 0 failures**;
  optional owner-IWAD WI04 **1 case / 288 assertions / 0 failures**. The owner
  Ultimate Doom 1.9ud `DOOM.WAD` (12,408,292 bytes, MD5
  `c4fe9fd920207691a9f493668e0a2083`) remained unchanged before/after read-only
  runs; PNAMES 351, textures 287, flats 111.
- Independent fixture generator double run byte-identical SHA256
  `CE4607EC1D93D734875EE48C5602AB75FD499FC80AA622607DB9E62093F53198`;
  synthetic frame goldens A `2090BE09430C7B25`, B `72685823901A3A25`, E
  `B226A1443E08AB25`, T `D758954693568DA5`, C `4D32B97402CD3925`; sample
  columns/rows/plans all independently generated. A production subsector
  output-order bug was root-caused/fixed without changing fixture expectations.
- Locked WI04 owner frame hashes: E1M1 `4A923E4D357C7BD1`, E1M2
  `0C9627E5C2FD8D35`, E4M1 `9AEB8BDD16834359`; each independently full-plane
  re-hashed, reproduced by three in-harness frames and two separate executable
  invocations, and source/M3-04 preconditioned. Preserved M3-04 owner
  fingerprints: E1M1 span/counters `74B485154CE29B0B`/`7ADB45DBF2611B77`; E1M2
  `8AC0627513C4B619`/`83CAB0E1049B850A`; E4M1
  `9FD0B15A0F33197E`/`CCAA2442EB270717`. Camera/view equivalence was asserted.
- M3-05 owner map frame counters: E1M1 35 spans/1,080 processed/748 draw ranges,
  12,368 painted = middle 9,234 + upper 2,071 + lower 1,063, background 51,632,
  clipped/empty 625/481; E1M2 54/1,422/883, 14,358 = 12,311+400+1,647,
  background 49,642, clipped/empty 916/539; E4M1 69/836/584, 28,649 =
  26,349+2,047+253, background 35,351, clipped/empty 198/291; every frame
  Allocations=3, OutOfFrameColumns=0, all four palette kinds nonzero, tier and
  background bytes reconcile to 64,000.
- Full regression rerun (actual executable outputs): no owner IWAD **629 cases /
  4,934 assertions / 0 failures**, `scripts/test.ps1` **131/131 checks exit 0**.
  With owner IWAD, replacing the M2 synthetic run by its one owner-I04 mode
  36/240 and adding actual M3-01/M3-02/M3-03/M3-04/M3-05 I04 counts
  1/32, 1/29, 1/45, 1/117, 1/288 gives **635 cases / 5,464 assertions / 0
  failures**, `scripts/test.ps1 -IwadPath data/DOOM.WAD` **165/165 checks exit
  0**. Existing M1/M2/M3-01..04 expectations/hashes were not weakened.
- GUI visual inspection (Windows, owner IWAD): rebuilt `--show-walls
  E1M1/E1M2/E4M1`, 960x600 3x client captured via occlusion-safe PrintWindow,
  inspected, `WM_CLOSE` accepted, each exit 0. Observed coherent debug-color
  wall fields: black background (index 0) above/below/portal gaps, red middle
  faces (176), magenta upper strips (252), grey lower bands/wedges (96) in
  correct tier order/perspective, crisp nearest-neighbour columns, no texturing/
  lighting/sky/flats/sprites, no unexpected inverted/wrong-side artifacts. Captures
  stayed ignored in `build/` and no commercial pixels were committed/published.
- `scripts/test.sh` mirrors new targets/optional WI04 and M2 owner-I04 single-run
  mode; Git Bash 5.2.37 `bash -n` returned **0/0** (syntax only). Linux x64
  compilation/runtime remains **NOT RUN**; Windows-only evidence reported.
- No per-column heap growth or crash was observed; per-frame allocation count
  stayed 3; explicit failure paths preserved target bytes in unit/integration
  probes; no temporary DBG instrumentation remained in production/test sources.

- M3-06, Windows x64 PureBasic 6.41: WT01-WT60 **60 cases / 545 assertions / 0
  failures**; synthetic TI01-TI03 **3 cases / 116 assertions / 0 failures**;
  optional owner-IWAD TI04 **1 case / 128 assertions / 0 failures**. Owner Ultimate
  Doom 1.9ud `DOOM.WAD` (12,408,292 bytes, MD5
  `c4fe9fd920207691a9f493668e0a2083`) stayed unchanged before/after read-only runs.
- Independent generator `gen_wall_texture_golden.py` double run produced identical
  SHA256 `5A8B9E76622BB828DD42EF1E789FB315E6AF1D4D1560FE9877C85D3137445CE3`
  and matched the tracked fixture byte-for-byte. Synthetic full-pipeline frames
  match the fixture: TI01 hash `119A71B79384D465`, TI02 `F05D55B8FE8C07EB`;
  independent M3-04 span fingerprints TI01 `3EE9969A4FF10052`, TI02
  `2FAA660491199243` are asserted unchanged by the integration harness.
- Owner stable textured full-plane hashes (repeated byte-identical, independent
  full-plane re-FNV, frozen M3-04/M3-05 preconditions preserved): E1M1
  `183BA53FCECECBC8`, E1M2 `835A0339A38B190E`, E4M1 `03B5C8CFA517FC7E`. These
  remain printed **NOT LOCKED** pending independent C-equivalent sampling; GUI
  visual and repeat evidence are not sufficient for locking by themselves.
- M3-06 owner counters: E1M1 spans 35 / columns 1,080 / middle/upper/lower
  9,234/2,071/1,063 / masked middles 0 / short textures 2 / bounded short-row
  fallbacks 1,932 / uncovered 0 / allocations 21 / nonzero bytes 12,275; E1M2
  54/1,422, 12,311/400/1,647, masked 0, short 1, fallbacks 218, uncovered 0,
  allocations 29, nonzero 14,305; E4M1 69/836, 26,349/2,047/253, masked 0, short 0,
  fallbacks 0, uncovered 0, allocations 15, nonzero 27,987. All three report
  OutOfFrameColumns=0.
- Legacy preservation on the rebuilt main executable: `--show-walls` E1M1
  `4A923E4D357C7BD1`, E1M2 `0C9627E5C2FD8D35`, E4M1 `9AEB8BDD16834359` (each
  independently re-hashed by the 64,000-byte frame audit); frozen M3-04 pairs
  E1M1 `74B485154CE29B0B`/`7ADB45DBF2611B77`, E1M2
  `8AC0627513C4B619`/`83CAB0E1049B850A`, E4M1
  `9FD0B15A0F33197E`/`CCAA2442EB270717` all preserved.
- Full regression rerun actual executable/script outputs: without owner IWAD
  **692 cases / 5,595 assertions / 0 failures**, `scripts/test.ps1` **148/148
  checks exit 0**; with owner IWAD (M2 synthetic replaced once by 36/240, plus
  existing I04 and TI04) **699 cases / 6,253 assertions / 0 failures**,
  `scripts/test.ps1 -IwadPath data/DOOM.WAD` **193/193 checks exit 0**. New totals
  were not hardcoded; old suite expectations/hashes were not weakened.
- Actual build/CLI evidence: `pbcompiler --check` and console build exit 0;
  each new harness syntax-check/build exit 0; `--version` `DoomPB 0.2.0` exit 0;
  `--help` exit 0; missing `--show-textured-walls` WAD exit 1; bare mode exit 2;
  mode conflicts exit 2 naming both wall options; legacy and textured preview
  windows opened 960x600 via 3x nearest-neighbour and accepted WM_CLOSE exit 0.
- GUI visual inspection (Windows, owner IWAD): textured captures for
  E1M1/E1M2/E4M1 were reviewed; coherent textured wall bands, perspective,
  seams/pegging and correct tier order observed, deferred black floors/sky/portal
  interiors remained, raw-text frame hash matched harness stability, stderr empty.
  Captures stayed ignored in `build/`; no commercial pixels were committed or
  printed. WT60 covers converter 320→960 equality; no pixel-level raw-vs-screen
  capture sampling was performed.
- `scripts/build.sh`/`test.sh` add the three new selectors and TI04 branch; Git
  Bash 5.2.37 `bash -n` actual **0/0** (syntax only). Linux x64 compiler/runtime
  remains **NOT RUN**; Windows-only evidence reported. CPU timing was not measured.
- No per-column/per-pixel allocation, WAD read or texture compose was observed in
  the textured path; total allocations reconcile to pre-loop frame/plan/table/
  clip/cache budgets. Explicit failure paths preserved target bytes. Temporary
  `DBG` instrumentation was replaced by failure-only `diagnostic:` messages.

- M3-07 synthetic release integration, Windows x64 PureBasic 6.41:
  MR01-MR36 + RI01-RI03 **39 cases / 444 assertions / 0 failures / exit 0**.
  Optional owner-IWAD RI04 **1 case / 149 assertions / 0 failures / exit 0**;
  no-argument mode reports **0 cases / 0 assertions / NOT RUN / exit 0**.
  BEN01 wall-only frame benchmark **1 case / 67 assertions / 0 failures /
  exit 0** under verified Windows QPC 10 MHz / 1 us resolution.
- Owner Ultimate Doom 1.9ud fixture (12,408,292 bytes, MD5
  `c4fe9fd920207691a9f493668e0a2083`) remained byte-for-byte unchanged across
  the M3-07 RI04 read-only run; only numerics/hashes/counters were printed.
- Frozen M3-04 span/counter fingerprints and M3-05 debug frame hashes remained
  reproduced for E1M1/E1M2/E4M1; synthetic TI01/TI02 fixture hashes remained
  `119A71B79384D465`/`F05D55B8FE8C07EB`.
- Owner textured FNV observations after full-plane independent recompute and
  byte-for-byte repeats stayed E1M1 `183BA53FCECECBC8`, E1M2
  `835A0339A38B190E`, E4M1 `03B5C8CFA517FC7E`; status remains **NOT LOCKED**.
  Independent raw-PATCH composition compared E1M1/E1M2 six and E4M1 four bounded
  textures with zero pixel/mask/opaque/width-mask mismatches; raw owner COLORMAP
  was exhaustively identical table-by-table for all three maps; E1M2/E4M1 bounded
  first-span column/row/lighting samples matched exactly, while E1M1 reports
  **NOT RUN** (reason 3: no safe one-sided first-span middle). A complete
  same-camera original-C wall-only image comparison remains **REFERENCE
  UNAVAILABLE**, so owner hashes are not claimed C-verified.
- Windows GUI smoke: TITLEPIC, M3-05 debug and M3-06 textured windows for
  E1M1/E1M2/E4M1 opened with exact **960x600 client area**, nonblank
  `PrintWindow`-captured content, normal `WM_CLOSE`, all exit 0. These are
  window/visual-presence checks; raw 320x200 indexed-byte identity is tested
  separately in synthetic conversion/frame checks. Captures stayed ignored.
- BEN01 separates cold end-to-end and warmed frame-only cost: cold 2 warmup +
  11 measured; warm textured 20 + 100 measured; warm debug 10 + 100 measured.
  Per-frame microseconds (min/median/p95/mean) vary per host/run; representative
  direct post-bump runs observed cold `7910/8136/8297/8126` and
  `8461/8528/8682/8547`, warm textured `5899/6103/6287/6168` and
  `6422/6628/6758/6634`, warm debug `369/390/399/389` and `370/389/405/390`. No
  FPS claim beyond a wall-only synthetic preview. Pre-column allocations observed 13 = cache 8 +
  five frame resources; composed unique textures 3, not per column/pixel.
- `scripts/build.ps1`/`build.sh` gain `-M3ReleaseTest` / `--m3-release-test`,
  `-M3ReleaseIwadTest` / `--m3-release-iwad-test` and `-M3ReleaseBenchmark` /
  `--m3-release-benchmark`; `scripts/test.ps1`/`test.sh` run those harnesses and
  owner RI04. Actual post-bump owner-path full script rerun: **239/239 checks
  pass, exit 0**; synthetic-only rerun **175/175 checks pass, exit 0** (with the
  new gates; historical 148/193 was not preserved artificially).
- Post-bump executable-level aggregate after the version/script/doc edits:
  synthetic **732 cases / 6,106 assertions / 0 failures**; owner mode
  **740 cases / 6,913 assertions / 0 failures** (M2 owner `36/240` replaces its
  synthetic `35/221`; optional harnesses counted only when actually executed;
  no double count). All per-executable exits were 0.
- Linux Bash syntax/runtime: the default Windows `bash.exe` is a WSL stub that
  failed launching `/bin/bash` (`execvpe /bin/bash failed`); Git Bash
  `5.2.37(1)-release (x86_64-pc-msys)` was then used and actual
  `bash -n scripts/build.sh`/`test.sh` both exited 0, which is a syntax-only
  check. No Linux PureBasic 6.41 build or Linux executable/test run occurred, so
  Linux x64 runtime remains **NOT RUN**, not a PASS.

## [0.2.0] - 2026-11-16

Milestone M2 is complete for the Windows x64 single-IWAD goal. The application
reports `0.2.0`; no Git tag exists until the owner creates it.

### Added

- `COLORMAP` decoder with raw 256-byte light/effect tables, indexed lookups,
  bounds checks and caller-owned storage (`src/Graphics/Colormap.pbi`).
- `PNAMES` decoder with signed count handling, raw eight-byte patch names,
  order/duplicate preservation and safe display helpers
  (`src/Graphics/PNames.pbi`).
- Synthetic C01-C13/N01-N15 test suite plus WAD integration I01-I03.
- `-ResourceTest` / `--resource-test` build target.
- `TEXTURE1`/`TEXTURE2` definition decoder preserving names, dimensions,
  flags and ordered patch placements (`src/Graphics/TextureDefs.pbi`).
- Explicit, atomic PNAMES-to-WAD resolution for referenced patches only, with
  first-match texture-name lookup and stale-index invalidation.
- Synthetic D01-D20/R01-R10 test suite plus integration I01-I03.
- `-TextureDefTest` / `--texture-def-test` build target.
- Composite wall-texture builder producing row-major palette indices plus a
  separate opacity mask, with signed clipping and ordered patch overwrites
  (`src/Graphics/Texture.pbi`).
- Synthetic X01-X30 test suite and `-CompositeTest` / `--composite-test`
  build target.
- Flat namespace catalog and exact 4096-byte 64x64 indexed decoder
  (`src/Graphics/Flat.pbi`).
- Sprite namespace catalog with raw names, absolute WAD indices, patch header
  metadata and strict frame/rotation/flip assembly (`src/Graphics/Sprite.pbi`).
- Synthetic F01-F16/S01-S20 test suite, I01-I03 integration and
  `-FlatSpriteTest` / `--flat-sprite-test` build target.
- Bounds-checked decoders for THINGS, LINEDEFS, SIDEDEFS, VERTEXES, SEGS,
  SSECTORS, NODES, SECTORS, REJECT and BLOCKMAP, with native record types
  (`src/Map/MapTypes.pbi`, `MapDecode.pbi`, `Blockmap.pbi`).
- Synthetic M01-M48 map tests plus I01-I03 and `-MapTypesTest` /
  `--map-types-test` build target.
- Transactional vanilla map loader that locates the zero-length `E#M#` marker,
  verifies the adjacent ten-lump order and assembles an owned, validated level
  (`src/Map/MapLoader.pbi`, `src/Map/MapLevel.pbi`).
- Cross-reference validation for vertices, lines, sides, sectors, segs and
  subsectors, derived front/back links, per-sector line membership, iterative
  BSP reachability/cycle detection, REJECT size and BLOCKMAP line checks
  (`src/Map/MapValidate.pbi`).
- Optional flat/texture catalog binding and `--map-info <ExMy>` diagnostics.
- Synthetic L01-L52 map loader tests plus I01-I03 and `-MapLoaderTest` /
  `--map-loader-test` build target.
- Map/field-aware diagnostics for missing or malformed flat and wall-texture
  names (`E1M1 sector N floor flat ...`, `sidedef N upper texture ...`).
- M2 end-to-end integration suite (`tests/integration/m2_release_tests.pb`)
  with 32 synthetic scenarios (E01-E32), three lifecycle integration cases
  (I01-I03), optional real-IWAD I04, explicit reopen/invalidation checks and
  canonical FNV-1a64 metadata checksums.
- `-IntegrationTest` / `--integration-test` build target.

### Verified

- Windows x64, PureBasic 6.41: complete suite passes with 64/64 script checks.
- New M2 integration tests: 32 synthetic scenarios plus 3 lifecycle cases
  (35 cases, 221 assertions); optional I04 adds 1 case and 19 assertions.
- Real Ultimate Doom 1.9ud read-only integration: 287/287 wall textures
  composed (3,595,870 opaque pixels), 111 flats, 764 sprite entries,
  `MapLevelValidateResources` passed for E1M1, E1M2 and E4M1.
- New map loader tests: 52 format/validation cases plus 3 integration cases
  (167 assertions).
- Local Ultimate Doom maps load and validate read-only: E1M1, E1M2 and E4M1
  pass cross-reference, BSP reachability, REJECT-size and BLOCKMAP-line checks.
- New resource tests: 28 synthetic cases plus 3 integration cases.
- New texture-definition tests: 20 binary cases, 10 resolution cases and
  3 integration cases (165 assertions).
- New composite tests: 30 cases, 141 assertions.
- New flat/sprite tests: 16 flat cases, 20 sprite cases and 3 integration
  cases (300 assertions).
- New map binary tests: 48 format cases plus 3 integration cases (190
  assertions).
- Local Ultimate Doom `COLORMAP`: 8,704 bytes, 34 maps.
- Local `PNAMES`: 2,812 bytes, 351 names, no trailing bytes.
- Local textures: `TEXTURE1` 9,234 bytes, `TEXTURE2` 8,036 bytes, 287
  definitions, 980 placements, all resolved.
- All 287 resolved textures compose successfully with 0 failures and
  3,595,870 opaque pixels in total.
- Local flats: 111 interior entries (107 valid 4096-byte flats).
- Local sprites: 764 interior entries; 40/40 sampled frame sets built and one
  sprite decoded through `PatchDecode`.
- Local maps E1M1/E1M2/E4M1: all ten lumps decode in order; strict BLOCKMAP
  validation passes; REJECT sizes match the sector-count minimum.
- M1 regressions and `--show-title` remain green.
- Linux x64 runtime: **NOT RUN**.

## [0.1.0] - 2026-11-15

Milestone M1: WAD loader and TITLEPIC. This is the first milestone build; it is
not yet a playable game.

### Added

- Little-endian decoding helpers for 16/32-bit binary fields.
- Memory-safe WAD header and lump-directory parsing with 64-bit bounds checks,
  short-read detection, duplicate-name preservation and zero-length markers.
- Case-insensitive lump lookup with exact eight-byte semantics and
  last-duplicate-wins precedence.
- Caller-owned lump payload reads with a reopened file, size/range
  revalidation, bounded chunked I/O and cleanup on every path.
- `PLAYPAL` decoder: up to 256 palettes of 256 raw RGB triples, with indexed
  access and explicit failure states.
- Classic Doom picture/patch decoder producing row-major palette indices and a
  separate opacity mask, with strict validation of headers, columns, posts,
  terminators and dimensions.
- Platform-independent indexed software framebuffer with masked patch
  compositing, clipped blits, canonical RGBA conversion and CPU nearest-neighbour
  scaling.
- PureBasic window presentation via `ImageGadget`, respecting drawing-buffer
  pitch, pixel format and reversed rows, with a normal close/repaint event loop.
- CLI diagnostics: `--dump-info`, `--lump-info` and the interactive
  `--show-title`.
- Synthetic regression suites for WAD parsing, lookup/reads, PLAYPAL/patch
  decoding and framebuffer/presentation.

### Verified

- Windows x64, PureBasic 6.41: complete syntax/build/test suite passes.
- Script checks: 36/36.
- M1-01: 17/17 cases, 146/146 assertions.
- M1-02: 21/21 cases, 152/152 assertions.
- M1-03: 34/34 cases (P01-P10, G01-G24), 197/197 assertions.
- M1-04: 24/24 cases (F01-F24), 199/199 assertions.
- Ultimate Doom 1.9ud `data/DOOM.WAD` (MD5
  `c4fe9fd920207691a9f493668e0a2083`, 12,408,292 bytes): 2,306 lumps;
  `PLAYPAL` decodes to 14 palettes; `TITLEPIC` is 320x200 and displays at
  960x600 with palette 0.
- TITLEPIC visible-window review: PASS (correct image, colors, 3x scaling and
  framing; window closes with exit code 0).
- Linux x64 runtime: **NOT RUN** (no Linux PureBasic/display verification).

### Known limitations

- One WAD open at a time; PWAD overlays and multi-WAD merging are not
  implemented.
- No MD5/size-based IWAD recognition; the parser never rejects a legal IWAD just
  because its hash differs.
- The 960x600 display is exact square-pixel 8:5, not the historical CRT 4:3
  stretch.
- Static one-frame presentation only; no world renderer, game loop, input,
  audio, maps or gameplay.
- Windows x64 is verified; Linux x64 remains unverified.

## [0.0.1] - M0 bootstrap

Initial repository and build skeleton:

- GPL-2.0-only license, README and development documentation.
- PureBasic 6.41 console entry point with `--version` and `--help`.
- Reproducible Windows PowerShell and Linux Bash build/test scripts.
- Repository hygiene for commercial WADs, generated binaries and local data.
