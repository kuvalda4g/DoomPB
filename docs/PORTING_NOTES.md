# Porting notes

This document records **verified facts** about the DoomPB port. It must not
contain guesses, invented upstream commit hashes or copied game data.

## Milestone status

| Milestone | State | Notes |
|---|---|---|
| M0 — repository and reproducible build | complete | first commit `9f84d5d5a3dcbf66be9596fe5299a1209715735b`; CLI, build/test scripts, license and documentation |
| M1 - WAD loader and `TITLEPIC` | complete in working tree | M1-01 committed as `1e5f7d5`, M1-02 as `e5aad2b`, M1-03 as `b7067f6`; M1-04 and version `0.1.0` are in the working tree pending owner commit/tag; TITLEPIC visually verified on Windows x64; Linux x64 NOT RUN |
| M2 - Resources and map loading | complete on Windows x64; `v0.2.0` prepared | M2-01 committed as `53ca2db`, M2-02 as `96c793a`, M2-03 as `117708d`, M2-04 as `4020984`, M2-05 as `2fb2481`, M2-06 as `2f170c1`; M2-07 integration/version changes are in the working tree pending owner commit/tag; renderer pending; Linux x64 NOT RUN |
| M3 - Geometry and first walls | Windows x64 integration prepared; `v0.3.0` prepared for owner decision | M3-01 signed 16.16 math, M3-02 BAM/tables/geometry primitives, M3-03 deterministic fixed-camera BSP traversal/trace, M3-04 exact 320-column projection + headless solid/pass clipping + `R_AddLine` + full `R_CheckBBox` online occlusion, M3-05 static viewz + `R_StoreWallRange`/`R_ScaleFromGlobalAngle`/12-bit plans + solid-debug-tier frame/preview, M3-06 textured wall columns/width masks/pegged texturemids/`COLORMAP` lighting, and M3-07 synthetic MR01-MR36 + RI01-RI03 release matrix, optional owner RI04 and BEN01 timing are implemented/tested in the working tree; the prepared scope is a **wall-only textured preview**, not a playable engine or complete C-frame equivalence; planes/floors/sky/sprites/masked back-to-front overlay/gameplay/audio remain later; the full same-camera original-C wall-only image comparison is **REFERENCE UNAVAILABLE** and owner textured hashes remain **NOT LOCKED**; owner commit/annotated tag pending; Linux x64 NOT RUN |
| M4 - full static software renderer | owner-accepted `v0.4.0` baseline | M4-01..M4-07 committed as `85b3c7c36c061dfd7f5d0a689143e5c8549ef815` with annotated tag `v0.4.0` peeled to that commit; static walls/flats/sky/masked/sprites/PSprite/picture animation/frame-out/GUI absolute-RGB gate/interior sweep accepted; not a playable runtime, Linux x64 NOT RUN, owner frame hashes NOT LOCKED |
| M5-01 - clock-only loop, monotonic timer, deterministic tics | implemented/tested in working tree on Windows x64; version stays `0.4.0` | bounded diagnostic only: QPC timer, exact rational 35 Hz scheduler cap8/drop, GameClock pause/leveltime/picture handoff, injectable GameLoop, optional 480x240 diagnostic window, `--run-tics <1..3500> [--tic-window]`; no input/ticcmd/player/physics/thinkers/doors/HUD/audio/world render; M5-02+ untouched; no commit/tag/staging/push; Linux x64 NOT RUN |

Release status for `0.1.0`: Windows x64 build and runtime are verified. Linux
x64 compilation/runtime remains **NOT RUN**. The `v0.1.0` commit and annotated
tag are owner-controlled and have not been created.

`src/DoomPB.pb`, `src/Core/Endian.pbi` and `src/WAD/WAD.pbi` are original
PureBasic code written for DoomPB. The WAD container parsing reproduces the
fields and semantics of the original C structures/functions listed below; no C
source text was copied.

## Upstream reference

- Repository: <https://github.com/id-Software/DOOM>
- Reference tree: `linuxdoom-1.10/`
- Commit SHA: `a77dfb96cb91780ca334d0d4cfd86957558007e0` (branch `master`,
  commit date 2024-01-16, subject "Add GPL information").
- Local clone: `../doom-original/` (sibling of this repository, not part of it).
  Verified with `git -C ../doom-original rev-parse HEAD`; `linuxdoom-1.10/` is
  present in that checkout.

Secondary reference (behaviour/portability clarification only):
<https://github.com/chocolate-doom/chocolate-doom>

## Verified build environment (M0)

- Compiler: PureBasic 6.41 (Windows — x64), located through the standard
  `Program Files\PureBasic\Compilers\pbcompiler.exe` installation path.
- `pbcompiler --version` prints
  `PureBasic 6.41 (Windows - x64) - (c) 2026 Fantaisie Software`.
- Observed compiler behaviour: `pbcompiler --version` and `pbcompiler --help`
  exit with status `1` even though they succeed. The build scripts therefore
  treat the version banner as informational only, and use the exit status of
  `--check` (0 on success) and of a real build to decide success.
- Console output from a PureBasic program requires `OpenConsole()`; without it
  `PrintN()` produced no output in testing. Console executables are built with
  `--console`.

Linux compilation has **not** been executed in this cycle; the equivalent Bash
scripts exist but remain unverified until a host with a Linux PureBasic 6.41
installation is available.

## Intentional differences from original Doom (M0)

- **Command line interface.** DoomPB uses its own minimal CLI (`--version`,
  `--help`, `--iwad <path> --dump-info`). Original Doom used positional
  arguments (`-iwad`, `-file`, …) plus a response-file mechanism; those are
  planned for later milestones and are not implemented.
- **Console bootstrap.** The executable is a console program that prints status
  text. Original Doom is a fullscreen game application. This remains a scaffold
  until the renderer and game loop exist.
- No lump payload loading, `PLAYPAL`, `TITLEPIC`, renderer or game loop exist
  yet. Do not treat this build as a playable port.

## M1-01 — WAD header and directory parser

Original C symbols consulted (Linux Doom 1.10, commit
`a77dfb96cb91780ca334d0d4cfd86957558007e0`):

- `wadinfo_t` (`w_wad.h`): `identification[4]`, `numlumps`, `infotableofs`
  — 12-byte header.
- `filelump_t` (`w_wad.h`): `filepos`, `size`, `name[8]` — 16-byte directory
  entry.
- `lumpinfo_t` (`w_wad.h`): `name[8]`, `handle`, `position`, `size`.
- `W_AddFile` (`w_wad.c`): opens the file, reads the header, accepts `IWAD` or
  `PWAD`, applies `LONG()` byte-order conversion, reads the directory, copies
  names with `strncpy`.
- `W_InitMultipleFiles`, `numlumps`, `lumpinfo` (`w_wad.c`): global directory
  storage and lifetime.

Port mapping:

- `wadinfo_t` / `filelump_t` field decoding → `WADOpen()` in
  `src/WAD/WAD.pbi`, using explicit little-endian helpers from
  `src/Core/Endian.pbi`. No PureBasic structure is cast over file bytes.
- `lumpinfo_t` → `WADLump`: raw signed `Position`, raw signed `Size`, eight raw
  `NameBytes`, plus a sanitized `DisplayName` for diagnostics.
- Directory lifetime → indexed `gWAD_Lumps` array, released by `WADClose()` and
  by every failed `WADOpen()`.

Safety hardening — differences from the original C code (all stricter):

- Header and directory reads are checked for short reads; the original ignored
  `read()` return values.
- Header length, exact case-sensitive magic, nonnegative count/offset and
  directory bounds are validated **before** seeking or allocating. The original
  performed no validation at all.
- `directory_size = Int64(count) * 16` and `directory_end = Int64(offset) + size`
  are computed in 64-bit arithmetic before allocation.
- Nonempty entries must satisfy `position >= 0` and
  `Int64(position) + Int64(size) <= file_size`.
- Negative entry sizes or (for nonempty entries) negative positions are
  rejected instead of being trusted as `int`.
- A safety cap of 1,000,000 directory entries prevents enormous allocations; no
  known Doom WAD is anywhere near it.
- Zero-length markers (`F_START`, `F_END`, …) are accepted with any recorded
  position, including negative or past EOF. The raw position is preserved but
  never used to seek or read.
- The directory is read through a single reusable 16-byte buffer, so memory use
  is proportional to the directory, not to the WAD file.
- The WAD file handle is closed before `WADOpen()` returns; payload loading
  (M1-02) will reopen by path or keep a handle under a later ownership model.
- For `numlumps = 0`, any nonnegative `infotableofs` is accepted and ignored
  (the field is unused); negative values are still rejected.
- The container format is never validated by hashing the file.

Verified behaviour:

- Local Ultimate Doom 1.9ud (`data/DOOM.WAD`, MD5
  `c4fe9fd920207691a9f493668e0a2083`, 12,408,292 bytes) is accepted as `IWAD`
  with 2,306 lumps and directory offset 12,371,396.
- Synthetic tests `T01`–`T16` plus endian checks pass in a real compiled
  executable (`tests/unit/wad_header_tests.pb`).

## M1-02 — lump lookup and payload reading

Original C symbols consulted (same pinned revision):

- `W_CheckNumForName` (`w_wad.c`): copies up to eight bytes with `strncpy`,
  forces a terminator, uppercases the query, compares two 32-bit words and scans
  the directory backwards.
- `W_GetNumForName` (`w_wad.c`): calls the check and terminates with `I_Error`
  when the name is absent.
- `W_LumpLength` (`w_wad.c`): returns the directory size.
- `W_ReadLump` (`w_wad.c`): reopens the reloadable file by `reloadname`, seeks,
  reads the whole lump and reports a short read. `lumpinfo_t` stores the
  position, size and optional handle.

Port mapping:

- `W_CheckNumForName` → `WADFindLump()` in `src/WAD/WAD.pbi`.
- `W_GetNumForName` fatal exit → not ported: DoomPB returns `-1` with an
  actionable `WADLastError()` message instead of terminating the process.
- `W_LumpLength` → existing `WADLumpSize()`.
- `W_ReadLump` → `WADReadLump()`; the zone cache (`W_CacheLumpNum`) is not
  ported in this milestone.

Lookup semantics:

- The query is normalized with ASCII `a`–`z` → `A`–`Z` only. Empty queries and
  characters outside printable ASCII (32–126) are rejected with `-1` and an
  error message; this is stricter than `strupr()` on arbitrary locale bytes.
- Exactly eight bytes are compared. Shorter queries are NUL-padded; queries
  longer than eight bytes use their first eight bytes, as `strncpy` does.
- The directory is scanned from the last entry to the first, so the later
  duplicate wins, including zero-length markers.
- Stored name bytes are never modified. A malformed directory that stores a
  lowercase name does not match an uppercased query, matching the raw-byte
  comparison of the reference; the raw bytes remain available through
  `WADLumpRawNameHex()`.
- Lookup performs no I/O and does not read payload bytes.

Payload-read semantics:

- `WADReadLump(Index, Destination, Capacity)` uses a caller-owned buffer.
  `Capacity` must be nonnegative and at least the lump size; only the lump size
  is written. The function never allocates a substitute buffer.
- Capacity is not used for allocation, so very large capacity values are
  harmless. Bytes are copied verbatim, without string conversion or a
  terminator.
- Zero-length markers succeed without opening or seeking the file and accept a
  null destination.
- Every nonempty read reopens the WAD read-only by the saved path, checks that
  `Lof()` still equals the size captured by `WADOpen()`, revalidates
  `Int64(position) + Int64(size)` against the current length, verifies
  `Loc()` after `FileSeek()`, reads in 16 MB chunks and verifies every
  `ReadData()` count. The temporary handle is closed on every success and
  failure path.
- Validation failures are detected before the first payload byte is written.
  A short read after transfer has begun may leave the destination partially
  modified; this is documented and reported as an error.
- A file replaced with different bytes of exactly the same size cannot be
  detected by these checks.

Safety hardening compared with the original:

- Invalid indices, null destinations, negative capacity and undersized buffers
  are controlled errors instead of calls that would abort the process.
- A changed file length after parsing is rejected before any seek or read.
- Payload reads are chunked, so the single `ReadData()` 2 GB limit is never
  approached and no size is truncated silently.

Verified behaviour:

- `tests/unit/wad_lump_tests.pb` covers L01–L20 plus the lowercase-stored-name
  compatibility case (X01) with synthetic fixtures and canary bytes.
- The M1-01 suite remains unchanged and continues to pass.

## M1-03 — PLAYPAL and Doom patch decoding

Original C symbols consulted (same pinned revision):

- `patch_t` (`r_defs.h`): signed 16-bit width, height, leftoffset, topoffset and
  a 32-bit `columnofs[width]` table relative to the patch start.
- `post_t` / `column_t` (`r_defs.h`): `topdelta`, `length`, optional pad bytes and
  a `0xFF` topdelta terminator.
- `V_DrawPatch` (`v_video.c`): applies `leftoffset`/`topoffset` at draw time,
  walks each column, copies `length` pixels from `column + 3`, and advances by
  `length + 4`; a `0xFF` topdelta ends the column.
- `D_PageDrawer` (`d_main.c`): draws a full page with `V_DrawPatch(0, 0, ...)`.
- `PLAYPAL` use (`d_main.c` / `I_SetPalette`): raw 768-byte RGB palettes. No
  palette conversion is performed by DoomPB at decode time.

Port mapping:

- `src/Graphics/Palette.pbi` decodes in-memory `PLAYPAL` bytes into a
  caller-owned `PaletteSet` (count plus owned RGB block).
- `src/Graphics/Patch.pbi` decodes in-memory Doom pictures into a caller-owned
  `PatchImage` with separate row-major pixel-index and opacity planes.

Palette semantics and ownership:

- `PLAYPAL` must be a nonzero multiple of 768 bytes; up to 256 palettes are
  accepted (the cap is 196,608 bytes) and the known IWAD contains 14.
- Channels are copied exactly: no VGA 0–63 scaling, gamma, clipping, BGR swap
  or palette blending.
- `PaletteDecode` resets the result first, owns the RGB allocation and leaves
  the structure empty on failure. `PaletteReset` frees the allocation and keeps
  the structure reusable.
- Palette and color indices are validated; rejected access does not write to
  the caller's channel destinations.

Patch semantics:

- Input is never overlaid with a native structure; header fields are decoded
  explicitly as little-endian 16/32-bit values.
- Decoded pixels are row-major; transparency is stored only in the separate
  mask plane (0 transparent, 1 opaque). Transparent pixel bytes are zero. Pixel
  value 255 is an ordinary opaque palette index.
- `leftoffset`/`topoffset` are decoded as signed 16-bit values and preserved;
  they are not applied during decoding. Only vanilla absolute `topdelta`
  semantics are implemented; tall-patch relative offsets are out of scope.
- Posts are applied in source order, so later overlapping posts overwrite
  earlier values. Zero-length posts are accepted when the cursor advances.
- Validation limits: dimensions 1–4096, decoded pixels at most 16,777,216,
  non-null input, 64-bit offset/size arithmetic, column offsets outside the
  header table and inside the input, complete post headers and bodies,
  terminator presence, and `topdelta + length <= height` before any write.
- Allocation failure and any malformed input release both partial planes and
  clear the decoded metadata. `PatchReset` releases both planes; the decoded
  image never borrows the source buffer, so the input may be freed immediately.

Intentional differences from the original renderer:

- The original trusts WAD data and performs unchecked reads/seeks. DoomPB
  validates every offset, post and destination write and reports errors.
- Column offsets pointing inside the patch header/table are rejected. Known
  vanilla pictures point after the table; this is stricter than the original.
- Zero-initializing transparent pixel bytes is a decoder choice; the mask is
  authoritative for transparency.

Verified behaviour:

- `tests/unit/wad_graphics_tests.pb` covers P01–P10 and G01–G24: 34 cases,
  197 assertions, real compiled executable.
- Local Ultimate Doom 1.9ud (`data/DOOM.WAD`, MD5
  `c4fe9fd920207691a9f493668e0a2083`): `PLAYPAL` raw FNV-1a64
  `0872FFC746616E5A`, decoded count 14; `TITLEPIC` raw FNV-1a64
  `5F1254C1156A681E`, decoded 320×200 with offsets 0/0, 64,000 opaque pixels,
  pixel FNV-1a64 `19C7668B2DF19A1A` and mask FNV-1a64 `C68BF664EFA3E525`.
- A separate PowerShell decoder (different implementation) produced the same
  dimensions, opaque count, corner pixels and pixel checksum; its mask value is
  identical modulo a leading-zero formatting artefact. This is a structural and
  checksum cross-check, not proof of pixel-perfect equivalence with a renderer.

## M1-04 — framebuffer and TITLEPIC presentation

Original C behavior consulted (same pinned revision):

- `V_DrawPatch` (`v_video.c`): post `topdelta` is an absolute row, pixels start
  at `column + 3`, the next post is `length + 4` bytes later, and `leftoffset` /
  `topoffset` are applied only at draw time.
- `D_PageDrawer` (`d_main.c`): draws a page with `V_DrawPatch(0, 0, ...)`.
- Palette usage (`d_main.c` / `I_SetPalette`): palette 0 is the normal display
  palette and channels are raw 0–255 RGB.
- No original C code exists for window creation in this port; `Video.pbi` is a
  modern PureBasic presentation adapter, not an engine algorithm.

Framebuffer (`src/Graphics/FrameBuffer.pbi`):

- Authoritative data is a contiguous row-major plane of 8-bit palette indices,
  classic size 320x200. The module has no window, image or OS dependency.
- `FrameBuffer` is caller-owned and zero-initialized once. `FrameBufferCreate`
  owns the plane, `FrameBufferReset` frees it and is idempotent; failed creation
  leaves an empty framebuffer.
- `FrameBufferBlitPatch` composites a decoded patch through its opacity mask:
  mask 0 leaves the destination unchanged, mask 1 copies the index verbatim
  (including 255). Coordinates are clipped at all four edges; fully offscreen
  blits are successful no-ops. `LeftOffset`/`TopOffset` are not applied here.
- Caps: dimensions 1–4096, at most 16,777,216 pixels. Indices are validated to
  0–255; all writes are bounds-checked.
- Conversion emits canonical RGBA (`R, G, B, 255`) and accepts a palette index
  plus caller-owned destination/capacity. No VGA scaling, gamma or BGR swap is
  applied. `FrameBufferScaleNearestRGBA` maps each source pixel to an exact
  `Scale x Scale` block; it is CPU-side and testable without a GUI.

Presentation (`src/Graphics/Video.pbi`):

- A centered window with an inner client area of 960x600 displays a 320x200
  source at exact 3x nearest-neighbour. `ImageGadget()` owns the visible image.
- RGBA upload respects `DrawingBufferPitch()`, the reported pixel format and
  `#PB_PixelFormat_ReversedY`; unsupported formats fall back to `Plot()`.
- `WaitWindowEvent()` blocks until `#PB_Event_CloseWindow`; there is no busy
  loop and no upload on idle events. Image, window and RGBA resources are
  released on normal close and every failure path.
- The process remains a console application, so `--show-title` also leaves the
  console attached. This is intentional for the diagnostic messages.

CLI:

- `DoomPB --iwad <path> --show-title` loads only `PLAYPAL` and `TITLEPIC` via
  the existing WAD APIs, decodes into `PaletteSet`/`PatchImage`, composites into
  the framebuffer, presents the window and exits 0 after it closes.
- Missing/empty/corrupt resources or graphics failures exit 1 with a diagnostic.
  Bad syntax, duplicate options or conflicting actions exit 2. No other option
  opens a window.

Intentional differences and limitations:

- The 960x600 display is square-pixel 8:5, not the historical CRT 4:3 stretch.
  No aspect-ratio correction is implemented in M1-04.
- Presentation is static (one upload per window). It is not yet a
  high-performance gameplay renderer.
- No Win32 window handles, SDL, OpenGL, DLL wrapper or image library is used.
- No screenshot, image export or commercial asset is produced by the code or
  tests.

Verified behaviour:

- `tests/unit/wad_display_tests.pb` covers F01–F24: 24 cases, 199 assertions.
- Local Ultimate Doom integration (read-only): `PLAYPAL` decodes to 14 palettes;
  `TITLEPIC` is 320x200 with 64,000 opaque pixels, pixel FNV-1a64
  `19C7668B2DF19A1A` and mask FNV-1a64 `C68BF664EFA3E525`.
- Programmatic Windows check: the window titled `DoomPB - TITLEPIC (M1-04)`
  reports a 960x600 client area, closes through WM_CLOSE with exit code 0, and
  a second launch behaves identically.
- Visible-window review: **PASS**. A client-area capture showed the correct
  Ultimate Doom title screen, correct RGB colours, no artifacts, exact 3x
  nearest-neighbour blocks and no cropping. The local capture is kept only in
  the ignored `build/` directory and must not be committed or published.

## M2-01 — COLORMAP and PNAMES resource tables

Original C symbols consulted (same pinned revision):

- `R_InitColormaps` (`r_data.c`): reads the whole `COLORMAP` lump and
  256-byte-aligns the buffer for the light-table lookups.
- `R_InitTextures` (`r_data.c`): reads the signed count from `PNAMES`, copies
  each eight-byte name with `strncpy`, resolves it through
  `W_CheckNumForName`, and uses the numeric position as the patch lookup index.
- `W_LumpLength` / `W_ReadLump`: source of the raw payload bytes.

Port mapping:

- `src/Graphics/Colormap.pbi` → `ColormapSet`, `ColormapDecode`,
  `ColormapCount`, `ColormapLookup`, `ColormapReset`, `ColormapLastError`.
- `src/Graphics/PNames.pbi` → `PNamesTable`, `PNamesDecode`, `PNamesCount`,
  `PNamesRawNameByte`, `PNamesDisplayName`, `PNamesReset`, `PNamesLastError`.

COLORMAP semantics:

- The payload is a sequence of 256-byte tables of palette indices. Every byte
  is copied unchanged; entries are never recalculated from `PLAYPAL`.
- Length must be positive and exactly divisible by 256; up to 256 tables
  (65,536 bytes) are accepted. Map and palette indices are bounds-checked.
- Map 32 (grayscale) and map 33 (extra dark) are ordinary tables from the
  decoder's point of view; no lighting formula is applied.

PNAMES semantics:

- The signed little-endian count is followed by that many eight-byte raw names.
  Order, duplicates, NUL padding, embedded NULs, lowercase bytes and high bytes
  are preserved.
- Counts above 65,536, negative counts, short headers and tables whose declared
  bytes do not fit are rejected. Trailing bytes after the declared names are
  accepted and ignored for compatibility.
- Name resolution against the WAD is deliberately deferred to M2-02; no
  `PatchDecode` or texture assembly happens here.
- Display strings stop at NUL and replace bytes outside 32–126 with `.`; raw
  access is limited to byte offsets 0..7.

Ownership and failure policy:

- Both result structures are caller-owned and zero-initialized once. The
  decoder owns a private copy of the bytes; it never borrows the input buffer.
- `Reset` frees the copy, is idempotent and leaves the structure reusable.
- A failed replacement clears the previous decoded data. Both modules report
  actionable text through their `LastError` functions.

Intentional differences from the original:

- The C code trusts the lump size/count and performs little validation. DoomPB
  rejects null pointers, negative/zero lengths, partial tables, negative counts,
  oversized counts and truncated name arrays.
- The original 256-byte alignment of `colormaps` is an engine rendering detail;
  this decoder stores the same bytes in a normal PureBasic allocation. No
  alignment-dependent consumer exists yet.
- PNAMES entries are not resolved eagerly, avoiding cross-module coupling and
  repeated WAD lookups.

Verified behaviour:

- `tests/unit/wad_resource_tests.pb` covers C01–C13 and N01–N15 (28 synthetic
  cases) plus synthetic WAD integration I01–I03.
- Local Ultimate Doom 1.9ud integration: `COLORMAP` is 8,704 bytes / 34 maps
  (raw/decoded FNV-1a64 `01377C69B4BFFA05`); `PNAMES` is 2,812 bytes with 351
  names, `4 + 351*8 = 2,812` and no trailing bytes (FNV-1a64
  `A928B2617C343C48`). No payload tables or name lists are printed.
- `--show-title` still opens the 960x600 TITLEPIC window and exits 0.

## M2-02 — TEXTURE1/TEXTURE2 definitions and PNAMES resolution

Original C symbols consulted (same pinned revision):

- `mappatch_t` / `maptexture_t` (`r_data.c`): on-disk name, masked, width,
  height, obsolete columndirectory, patchcount and 10-byte placements.
- `R_InitTextures`: reads TEXTURE1 first and TEXTURE2 afterwards, preserves
  definition order and patch order, and resolves each referenced PNAMES entry
  through `W_CheckNumForName`.
- `R_CheckTextureNumForName`: case-insensitive `strncasecmp` over eight bytes,
  scanning from the first definition. This is the opposite precedence from
  `WADFindLump`, which returns the last matching directory entry.

Port mapping:

- `src/Graphics/TextureDefs.pbi`:
  - `TextureDefsDecode/Reset/Count/GetNameByte/DisplayName/GetProperties/GetPatch`
    for one TEXTURE1 or TEXTURE2 lump.
  - `TextureCatalogDecode/Reset/Count/GetProperties/GetPatch/FindName/Resolve/
    InvalidateResolved/GetResolvedPatchLump` for TEXTURE1 plus optional TEXTURE2.

Format and validation:

- The 4-byte signed count and 32-bit offsets are read explicitly; definitions
  are never overlaid with native structures.
- Every definition preserves eight raw name bytes, raw masked and obsolete
  columndirectory values, signed width/height, patch count and all five signed
  16-bit placement fields. The obsolete field is never dereferenced.
- Directory order is preserved; offsets need not be sorted and may legally
  overlap or repeat. Patch placements remain back-to-front source order.
- Limits: 65,536 definitions per lump, width/height 1..4096, 1,024 patches per
  texture, 65,536 total patches. Negative counts/offsets/dimensions/patch counts,
  truncated tables or headers, offsets inside the directory table, patch data
  past EOF and non-positive dimensions are rejected with contextual errors.
- Empty definition sets (count 0) are valid. `TEXTURE2` is optional; when present
  it must decode successfully or the whole catalog is cleared.

Resolution:

- Only PNAMES entries actually referenced by a placement are resolved. Unused
  missing entries do not fail resolution.
- A negative or out-of-range PNAMES index, an empty/nonprintable/embedded-NUL
  name, a missing WAD lump or a zero-length patch is an explicit error.
- Canonical names are passed to the existing `WADFindLump`, so duplicate patch
  lumps follow last-match precedence. No PNAMES bytes are modified.
- Resolution is atomic: failure clears every resolved index. A successful call
  stores WAD directory indices only (no payload pointers).
- Resolved indices belong to the current WAD session. `WADClose()`/`WADOpen()`
  invalidates them logically; callers use `TextureCatalogInvalidateResolved()`
  or resolve again.
- Texture-name lookup is first-match and ASCII case-insensitive across
  TEXTURE1 then TEXTURE2, matching `R_CheckTextureNumForName`. The `"-"`
  no-texture sentinel is not interpreted by this API.

Intentional differences from the original:

- The original trusts offsets, counts and dimensions; DoomPB validates all of
  them and caps resource usage.
- PNAMES resolution is explicit and atomic instead of deferred fatal errors in
  the renderer path.
- No texture composition, column lookup generation, caching or rendering is
  performed in this module.

Verified behaviour:

- `tests/unit/wad_texture_defs_tests.pb` covers D01–D20 (20 synthetic binary
  cases), R01–R10 (10 resolution cases) and I01–I03 (3 synthetic WAD
  integration cases).
- Local Ultimate Doom 1.9ud: `TEXTURE1` 9,234 bytes and `TEXTURE2` 8,036 bytes
  are both present; 287 definitions total, 980 patch placements, all 980
  resolved; first texture is 24x72 with 2 patches; metadata FNV-1a64
  `FF132795FFDEA1DB`.
- The M1 suites, `--show-title` and the `0.1.0` version remain unchanged.

## M2-03 — composite wall textures

Original C symbols consulted (same pinned revision):

- `R_GenerateComposite`: walks texture patches in definition order, clips
  placement columns to the texture and composites cached columns.
- `R_DrawColumnInCache`: clips a patch column against the texture height using
  the placement origin and post topdelta.
- `R_GenerateLookup` / `R_GetColumn`: original column-oriented lookup/caching
  representation, consulted only to keep semantics clear.
- `texpatch_t` / `texture_t`: placement origin, PNAMES index and ordered patch
  list from M2-02.

Port mapping:

- `src/Graphics/Texture.pbi`: `TextureImage`, `TextureCompose`,
  `TextureImageReset`, `TextureImageGetPixel`, `TextureImageIsOpaque`,
  `TextureImageOpaqueCount`, `TextureLastError`.

Composition semantics:

- Output is a row-major 8-bit palette-index plane plus a separate opacity mask,
  owned by the caller-facing `TextureImage`.
- Placements are processed in definition order. Opaque source pixels overwrite
  destination pixels and set mask=1; transparent pixels leave both untouched.
- Signed placement origins are clipped on all four edges. A placement entirely
  outside the texture is a successful no-op.
- `PatchImage.LeftOffset/TopOffset` are internal patch alignment and are never
  applied again to a texture placement.
- Uncovered pixels are index 0 with mask 0. Palette index 255 is an ordinary
  opaque index. No COLORMAP, RGB, alpha, filtering or scaling is applied.
- Source patch lumps are read with `WADReadLump`, decoded with `PatchDecode`,
  and released immediately. The output does not alias WAD or patch buffers.

Validation and failure policy:

- Requires a valid catalog, a valid texture index and an open WAD.
- Rechecks width/height and the 16,777,216-pixel budget before allocating two
  planes. Catalog dimension/patch caps still apply from M2-02.
- Unresolved patches, zero-length lumps, malformed patch payloads and allocation
  failures are controlled errors. Partial output is freed and the result is
  left empty. Repeated compose/reset is safe.
- Resolved WAD indices are valid for the current WAD session only. After
  `WADClose()`/`WADOpen()`, callers must invalidate and re-resolve.

Intentional differences from the original:

- The original builds column lookup tables and a cached-column composite; DoomPB
  builds a straightforward row-major plane+mask for this milestone. This is a
  logical per-pixel equivalent, not a claim of bitwise equivalence with
  `R_GetColumn` or of pixel-perfect future rendering.
- The original trusts texture/patch data; DoomPB validates indices, sizes,
  decoded patch data and pixel budgets.
- No persistent texture/patch cache is introduced. Patches are decoded per
  placement for correctness and simplicity.

Verified behaviour:

- `tests/unit/wad_composite_tests.pb` covers X01–X30: 30 cases, 141
  assertions.
- Local Ultimate Doom 1.9ud: all 287 resolved textures compose successfully
  (0 failures) across 980 placements; total opaque pixels 3,595,870.
- Samples: single-patch texture index 2, 128x128, 1 patch, 16,384 opaque,
  FNV-1a64 `19B3B7BBB6ABA081`; multi-patch index 0, 24x72, 2 patches, 1,728
  opaque, `4B883C3FBD63C982`; sparse index 4, 128x128, 1 patch, 11,838 opaque,
  `35F45DEFF60309BA`. Repeated composition of index 0 produced an identical
  checksum.
- The test suite asserts hand-computed exact pixel layouts for single, clipped,
  overlapping, sparse and offset cases, providing an independent expected
  reference rather than relying only on self-derived hashes.

## M2-04 — flat and sprite namespaces, sprite frame metadata

Original C symbols consulted (same pinned revision):

- `R_InitFlats` / `R_FlatNumForName` (`r_data.c`): `firstflat = F_START + 1`,
  `lastflat = F_END - 1`, inclusive index range, markers excluded.
- `R_InitSpriteLumps` (`r_data.c`): `S_START + 1 .. S_END - 1`; patch width and
  signed offsets are read for metadata.
- `R_InstallSpriteLump` / `R_InitSpriteDefs` (`r_things.c`): frame bytes
  `'A'..'A'+28`, rotations `0..8`, `rot=0` versus explicit-rotation conflicts,
  duplicate-slot rejection, paired frame/rotation with horizontal flip, and
  contiguous-frame/complete-rotation validation.
- `spriteframe_t` / `spritedef_t` (`r_defs.h`).

Port mapping:

- `src/Graphics/Flat.pbi`: `FlatCatalog`, `FlatCatalogBuild/Reset/Count/
  GetEntry/NameByte/DisplayName/FindName`, `FlatDecode`, `FlatLoad`,
  `FlatImage`, `FlatImageReset/GetPixel`, `FlatLastError`.
- `src/Graphics/Sprite.pbi`: `SpriteCatalog`, `SpriteCatalogBuild/Reset/Count/
  GetEntry/NameByte/DisplayName/GetPatchInfo`, `SpriteBuildFrames`,
  `SpriteFrameSet`, `SpriteFrameGet/Reset`, `SpriteLastError`.

Flat semantics:

- Markers are found with `WADFindLump` (last duplicate marker wins) and excluded
  from the catalog; interior entries retain physical directory order and
  absolute WAD indices.
- Nested zero-length markers inside the outer range (for example `F1_START` /
  `F1_END` in Ultimate Doom) remain catalog metadata, matching vanilla's
  inclusive flat index space. Only outer `F_START`/`F_END` delimit the range.
- A flat must be exactly 4,096 bytes. Decoding copies the payload into private
  64x64 row-major storage. Palette index 255 is valid.
- Empty ranges are valid. Missing or reversed markers fail discovery. Wrong-size
  interior entries stay inspectable and fail at decode.
- Catalog lookup is namespace-constrained and returns the last matching flat in
  the range. Vanilla `R_FlatNumForName` performs a global WAD lookup and
  subtracts `firstflat`; this differs only for unusual cross-namespace name
  collisions.

Sprite semantics:

- Markers are excluded and all interior lumps keep raw eight-byte names,
  absolute WAD directory indices and sizes. No name re-resolution occurs, so a
  duplicate name elsewhere cannot redirect a catalog entry.
- Frame byte range is 0..28 (`'A'..'A'+28`); rotation is 0..8 (byte `'0'..'8'`).
  Noncanonical names are exposed as metadata but fail strict assembly only when
  their four-byte ID is requested.
- Rotation 0 fills all eight views and conflicts with explicit rotations.
  Explicit rotations require all eight slots; duplicate slots are rejected.
- A nonzero byte 6 requests a secondary frame/rotation pair in bytes 6/7 using
  the same WAD lump with flip=1. A nonzero byte 7 with zero byte 6 is an
  incomplete pair and is rejected.
- Frames from 0 through the highest frame must be contiguous. Missing frames or
  rotations fail only the requested frame set; the catalog remains usable.
- Frame sets own absolute WAD indices/flip bytes and never point into WAD data.
  Rebuild catalogs and frame sets after `WADClose()`/`WADOpen()`.

Intentional differences from the original:

- The original calls `I_Error` for incomplete groups; DoomPB returns structured
  errors and leaves the catalog intact.
- The original stores sprite lump offsets relative to `firstspritelump`; DoomPB
  stores absolute WAD directory indices.
- Multi-WAD `modifiedgame` patching is out of scope; only the single open WAD is
  consulted.
- `F_SKY1` remains ordinary flat metadata; sky semantics belong to the renderer.

Verified behaviour:

- `tests/unit/wad_flat_sprite_tests.pb` covers F01–F16, S01–S20 and I01–I03:
  39 cases, 300 assertions.
- Local Ultimate Doom: `F_START`=2193, `F_END`=2305, 111 interior entries
  (107 valid 4096-byte flats plus nested zero-length markers). Sample decoded
  flat checksums: `914C601BD4AD6095`, `FFCB6128B1528C61`, `2AB2327A75132B68`.
- `S_START`=1068, `S_END`=1833, 764 interior sprite entries. Twenty inspected
  headers were valid; 40/40 sampled IDs built strict frame sets; one decoded
  sprite measured 114x83 with 9,462 pixels.
- `--show-title` and the `0.1.0` CLI remain unchanged.

## M2-05 — vanilla map binary structures

Original C symbols consulted (same pinned revision):

- `doomdata.h`: `ML_*`, `mapvertex_t`, `mapthing_t`, `maplinedef_t`,
  `mapsidedef_t`, `mapseg_t`, `mapsubsector_t`, `mapnode_t`, `mapsector_t`,
  `NF_SUBSECTOR`.
- `p_setup.c`: `P_LoadThings`, `P_LoadLineDefs`, `P_LoadSideDefs`,
  `P_LoadVertexes`, `P_LoadSegs`, `P_LoadSubsectors`, `P_LoadNodes`,
  `P_LoadSectors`, `P_LoadBlockMap`, `P_SetupLevel` REJECT assignment.
- `p_maputl.c` / `p_sight.c` used only to confirm BLOCKMAP/REJECT meaning.

Port mapping:

- `src/Map/MapTypes.pbi`: native record structures and format constants.
  Native layouts are intentionally not packed on-disk copies.
- `src/Map/MapDecode.pbi`: THINGS/LINEDEFS/SIDEDEFS/VERTEXES/SEGS/SSECTORS/
  NODES/SECTORS decoders plus REJECT.
- `src/Map/Blockmap.pbi`: BLOCKMAP header, unsigned word offsets and checked
  blocklist accessors.

Fixed-record semantics:

- Exact disk strides: 10, 14, 30, 4, 12, 4, 28, 26 bytes. A payload must be a
  nonnegative exact multiple; partial trailing bytes are rejected. Empty tables
  (length 0) are valid and getters reject indexes.
- 16-bit fields are decoded explicitly. Signed fields are sign-extended;
  LINEDEF flags, vertex/sector/seg indexes, SEGS.angle, SSECTORS counts, and NODE
  children remain unsigned. LINEDEF `sidenum[1] = -1` remains signed.
- SIDEDEF top/bottom/middle names and SECTOR floor/ceiling pics are independent
  raw eight-byte arrays. No NUL assumption, uppercasing or text resolution.
- NODE bboxes keep top/bottom/left/right order. Raw children are preserved;
  helpers expose `NF_SUBSECTOR` and `raw & 0x7FFF`. `0x8000` is subsector 0 and
  `0xFFFF` is flagged subsector 32767. No BSP traversal occurs here.
- Records are stored as native arrays; results are independent of the input
  buffer and WAD lifetime. Caps: 65,536 records per type.
- Cross-lump references (vertex/side/sector ranges, BSP child ranges, blockmap
  line numbers, REJECT size vs sector count) are deliberately deferred to M2-06
  and implemented there.

REJECT:

- Raw bytes are copied into owned storage; an empty lump is valid.
- `MapRejectGetBit` takes the sector count explicitly, requires 0 < N <= 65536,
  validates both sector indexes and reads bit `from*N + to`, LSB-first.
- Missing/truncated matrix bytes are explicit errors; a clear 0 bit is distinct
  from a failed lookup.

BLOCKMAP:

- Header is originX/originY signed 16-bit and width/height unsigned 16-bit.
  Offsets are **word offsets** from the lump start, never sign-extended.
- Decode validates: even length, header size, positive dimensions, cell cap
  (1,048,576), offset table bounds, every referenced list starting at/after the
  table, a zero dummy word, a 0xFFFF terminator within the lump, and a 16,000,000
  word scan budget. Shared/out-of-order offsets are allowed; trailing
  unreferenced whole words are ignored.
- The original `P_LoadBlockMap` merely byte-swaps and trusts the data. DoomPB is
  deliberately stricter for malformed offsets/lists.
- No line-index validation against LINEDEFS is performed here.

Verified behaviour:

- `tests/unit/wad_map_types_tests.pb` covers M01–M48 plus I01–I03: 51 cases,
  190 assertions.
- Local Ultimate Doom maps decode read-only (lump order verified by index):
  - E1M1 (marker 7): THINGS 1430/143, LINEDEFS 6804/486, SIDEDEFS 19980/666,
    VERTEXES 1880/470, SEGS 8964/747, SSECTORS 956/239, NODES 6664/238,
    SECTORS 2288/88, REJECT 968 bytes (minimum 968), BLOCKMAP 36x23/828 cells.
  - E1M2 (marker 18): THINGS 262, LINEDEFS 1033, SIDEDEFS 1323, VERTEXES 942,
    SEGS 1463, SSECTORS 448, NODES 447, SECTORS 200, REJECT 5000 (minimum 5000),
    BLOCKMAP 42x31/1302 cells.
  - E4M1 (marker 304): THINGS 141, LINEDEFS 471, SIDEDEFS 642, VERTEXES 439,
    SEGS 695, SSECTORS 196, NODES 195, SECTORS 81, REJECT 821 (minimum 821),
    BLOCKMAP 18x9/162 cells.
- All three real BLOCKMAPs pass the strict list validation.
- The application remains version 0.1.0; TITLEPIC and CLI are unchanged.

## M2-06 — map loader, cross-reference validation and BSP integrity

Original C symbols consulted (same pinned revision):

- `p_setup.c`: `P_SetupLevel`, `P_LoadThings`, `P_LoadLineDefs`,
  `P_LoadSideDefs`, `P_LoadVertexes`, `P_LoadSegs`, `P_LoadSubsectors`,
  `P_LoadNodes`, `P_LoadSectors`, `P_LoadBlockMap`, `P_GroupLines`, and the
  REJECT length rule `(numSectors*numSectors+7)>>3`.
- `doomdata.h`: record layouts and `NF_SUBSECTOR`.
- `r_defs.h`: `line_t`, `seg_t`, `subsector_t`, `node_t`, `sector_t` fields used
  by the original grouping pass (frontsector/backsector, numlines/lines).

Port mapping:

- `src/Map/MapLoader.pbi`: `MapCanonicalName`, `MapLevelLoad`.
- `src/Map/MapValidate.pbi`: `MapValidateLevel`, `MapLevelValidateResources`.
- `src/Map/MapLevel.pbi`: owned level object, reset/readiness and derived-link
  accessors.

Loading semantics:

- The loader uses the currently open WAD. `MapCanonicalName` accepts only four
  ASCII characters in `E#M#` form and returns uppercase; `MAPxx` is outside the
  M2-06 scope. The marker is located with `WADFindLump` (last duplicate wins),
  must be zero-length, and the following ten directory entries must match the
  canonical names byte-for-byte in order.
- Each payload is read into a temporary buffer through the M2-05 decoders and
  released immediately. The level owns only decoded records and integer arrays;
  it remains valid after the WAD is closed.
- Load is transactional. Every failure path (open, name, marker, order, decode,
  validation) calls `MapLevelReset`, so a failed load never leaves a partially
  ready level. Reset is idempotent and reuses the same object.

Validation and derived data:

- SIDEDEF sectors must be in `0..NumSectors-1`. LINEDEF vertex and side indices
  are checked; a back side of `-1` stays a sentinel; `ML_TWOSIDED` requires a
  real back side. SEGS vertices, linedefs and sides (0/1) are checked, with the
  front sector taken from the selected side and the back sector from the other
  side of a two-sided line. Subsector ranges must be nonempty and inside SEGS;
  the subsector sector comes from its first seg (as in the original grouping).
- Sector membership follows `P_GroupLines`: a two-pass prefix build followed by
  a flat fill. A back sector equal to the front sector is not added twice. The
  original `sector->lines[]` front/back restriction is preserved.
- BSP children are range-checked first (`NF_SUBSECTOR` leaf index against
  `NumSubsectors`, otherwise node index against `NumNodes`). Reachability is an
  iterative DFS from node `NumNodes-1` with explicit node/slot stacks and
  three-state coloring. Cycles are hard errors; unreachable nodes/subsectors
  are diagnostics only. A zero-node map is accepted only with exactly one
  subsector and is reported as a subsector root.
- REJECT must have at least `(N*N+7)/8` bytes; extra padding is preserved.
  BLOCKMAP width/height are read from the validated decoder and every referenced
  line index must be inside LINEDEFS.
- `MapLevelValidateResources` is a separate optional step. It checks flats and
  wall texture names against already decoded catalogs, skipping the `-`/all-NUL
  wall sentinels and rejecting embedded NUL or nonprintable names. It does not
  retain catalog pointers.

Intentional differences and limits:

- Link derivation is explicit rather than storing raw C pointers. Index arrays
  preserve the same front/back ordering used by the original grouping. Only the
  fields required for validation and later rendering are derived.
- The original loader trusts indices and can crash on corrupt maps. DoomPB
  rejects the map before publishing a level. The validator also rejects BSP
  cycles, which the original traversal would loop on (or overflow the stack).
- The loader does not build the renderer's `sector_t` bounding boxes, sound
  chains, or thing spawn state; those belong to later milestones.
- `MAPxx` maps and PWAD overrides are not claimed by M2-06.

Verified behaviour:

- `tests/unit/wad_map_loader_tests.pb` covers L01–L52 plus I01–I03: 55 cases,
  167 assertions, 0 failures.
- Real Ultimate Doom integration (read-only, `--map-info`):
  - E1M1 (marker 7): 143/486/666/470/747/239/238/88 records; REJECT 968/968;
    BLOCKMAP 36x23, 828 cells; root node 237; 238/238 nodes and 239/239
    subsectors reachable.
  - E1M2 (marker 18): 262/1033/1323/942/1463/448/447/200; REJECT 5000/5000;
    BLOCKMAP 42x31, 1302 cells; root node 446; full reachability.
  - E4M1 (marker 304): 141/471/642/439/695/196/195/81; REJECT 821/821;
    BLOCKMAP 18x9, 162 cells; root node 194; full reachability.
- `scripts/test.ps1`: 60/60 checks pass on Windows x64 with PureBasic 6.41.
- At M2-06 acceptance the application version remained 0.1.0; Linux x64 is
  NOT RUN.

## M2-07 — integration, acceptance and v0.2.0 preparation

Original C symbols consulted (same pinned revision):

- `r_data.c`: `R_InitTextures`, `R_InitFlats`, `R_InitColormaps`,
  `R_GenerateComposite` (composite composition and namespace rules).
- `r_things.c`: sprite naming/frame conventions used only to validate metadata.
- `p_setup.c`: `P_SetupLevel`, `P_GroupLines` (already ported; re-checked for
  resource binding and sector membership semantics).
- `doomdata.h`: eight-byte names and map record layouts.

Integration model:

- `tests/integration/m2_release_tests.pb` uses only existing public APIs:
  `WADOpen`/lookup/read, `PNamesDecode`, `TextureCatalogDecode`/`Resolve`/
  `InvalidateResolved`, `TextureCompose`, `FlatCatalogBuild`/`FlatLoad`,
  `SpriteCatalogBuild`/`BuildFrames`, `MapLevelLoad`, `MapLevelValidateResources`
  and the M2-06 accessors. No second parser or duplicated decoder exists.
- Resource binding is a distinct post-load step. The validator now reports the
  map name, sector/sidedef index and field (`floor`/`ceiling`, `upper`/`lower`/
  `middle`), and rejects the `-`/empty sentinels only when they are canonical
  (NUL/space padding). Embedded NUL followed by printable text is an error.
- A `MapLevel` records its canonical name for diagnostics and keeps owning all
  decoded records and derived indices; it does not retain WAD or catalog
  pointers.
- Catalog resolution remains explicit and caller-controlled. After `WADClose`
  or a reopen, a composed image and a loaded level stay valid, but
  `TextureCompose` requires an open WAD and any old resolved WAD indices must be
  invalidated with `TextureCatalogInvalidateResolved` before `Resolve` is run
  again. This is documented caller responsibility, not automatic detection.
- Canonical metadata checksums are FNV-1a64 over explicit little-endian fields
  (counts, REJECT/BLOCKMAP sizes, BSP root/reachability, selected links and
  sector membership). Pointers, native structure bytes and padding never enter
  the hash.

Verified behaviour (Windows x64, PureBasic 6.41):

- `tests/integration/m2_release_tests.pb` without a WAD argument: 35 cases,
  221 assertions, 0 failures (E01-E32, I01-I03).
- With the local Ultimate Doom 1.9ud IWAD (read-only): 36 cases, 240
  assertions, 0 failures.
- Real resources: 287/287 wall textures composed, 3,595,870 opaque pixels; 111
  interior flats; 764 sprite entries; sample `TROO` frame metadata and a patch
  decode pass.
- `MapLevelValidateResources` with both catalogs:
  - E1M1: 176 flat references, 22 distinct; 633 wall references, 34 distinct.
  - E1M2: 400 flat references, 28 distinct; 1,341 wall references, 59 distinct.
  - E4M1: 162 flat references, 13 distinct; 538 wall references, 17 distinct.
- Stable metadata hashes: E1M1 `8FE25C30E64E2F6A`, E1M2 `631D1179C1497612`,
  E4M1 `3798753D4323FB3D`. Synthetic E1M1 two-load hash:
  `8132798E3BE20DD4`.
- Full `scripts/test.ps1`: 64/64 checks; all M1/M2 regression suites green
  (96/694, 31/191, 33/165, 30/141, 39/300, 51/190, 55/167, 35/221 plus I04).
- `--version` prints `DoomPB 0.2.0`; `--help`, `--dump-info`, `--lump-info`,
  `--map-info E1M1/E1M2/E4M1` and `--show-title` (960x600, close exits 0) pass.

Intentional differences and limits at 0.2.0:

- Single WAD only; no PWAD overlay or multi-WAD directory.
- `LumpCache.pbi` is deferred. The original renderer column cache and sector
  bounding boxes are not required for M2 acceptance and remain M3/M4 work.
- Texture composition uses row-major pixel and mask planes rather than the
  original column-cache structures; visible results are equivalent for M2's
  resource validation.
- `F_SKY1` is treated as a normal flat name for binding; sky rendering is M4.
- Linux x64 build/runtime is **NOT RUN**. `bash -n` is not treated as Linux
  validation.

## M3-01 — fixed-point 16.16 arithmetic

Original C symbols consulted (same pinned revision):

- `m_fixed.h`: `FRACBITS 16`, `FRACUNIT (1 << FRACBITS)`, `typedef int fixed_t`
  (signed 32-bit, 16.16 interpretation), declarations of `FixedMul`, `FixedDiv`
  and `FixedDiv2`.
- `m_fixed.c`:
  - `FixedMul`: `return ((long long)a * (long long)b) >> FRACBITS;`
  - `FixedDiv`: early guard `if ((abs(a)>>14) >= abs(b)) return (a^b)<0 ?
    MININT : MAXINT; return FixedDiv2(a, b);`
  - `FixedDiv2`: active implementation is the `double` form
    `c = ((double)a)/((double)b)*FRACUNIT;` with `I_Error` when
    `c >= 2147483648.0 || c < -2147483648.0`, then a `fixed_t` cast. The `#if 0`
    integer shift form is inactive.
- Consumers inspected only as context: `p_maputl.c` (`FixedDiv(num,den)`,
  `FixedMul` slope/intercept, `abs`), `r_main.c`
  (`FixedDiv(dy,dx)>>DBITS`, `scale = FixedDiv(projection,z)`) and `r_segs.c`
  (`FixedDiv`, `FixedMul` projections).
- Map-unit conversions in `p_setup.c`: `vertex->x = SHORT(..)<<FRACBITS`,
  `sector floorheight/ceilingheight = SHORT(..)<<FRACBITS`, node bbox and seg
  angle/offset `<<16`. The M2 decoders store those C SHORT fields as signed
  `.l` map-unit integers; conversion is M3-01 work.

Port mapping (`src/Core/Fixed.pbi`):

- `fixed_t` → `.l` signed 32-bit; `#FRACBITS/#FRACUNIT/#FIXED_MIN/#FIXED_MAX`.
- `FixedMul` → `FixedMul(A.l, B.l)`.
- `FixedDiv` → `FixedDiv(A.l, B.l)`.
- `FixedDiv2` → **checked** `FixedDiv2Checked(A.l, B.l, *Result.Long)`; no
  unchecked fatal API exists.
- `SHORT(..)<<FRACBITS` integer conversion → `FixedFromIntChecked(Value.q,
  *Result.Long)`.
- Renderer integer extraction → `FixedToIntFloor(Value.l)` (arithmetic `>>16`).
- Optional diagnostic → `FixedToIntTrunc(Value.l)`, explicitly truncation toward
  zero, never a substitute for the original shift.
- Explicit narrow policy → `FixedWrap32Low(Value.q)`.
- Diagnostics → `FixedLastError()`.

Verified PureBasic 6.41 integer semantics from disposable compiler probes:

- Assigning a `.l` pair product to a `.q` destination evaluates the product in
  64-bit exactly; production still widens each operand explicitly.
- `>>` on signed `.q`/`.l` is an **arithmetic** shift: the sign bit is preserved,
  `-1 >>16 = -1`, `-65537 >>16 = -2`.
- `/` truncates toward zero: `-65537 / 65536 = -1`, `65536 / -3 = -21845`.
- `%` returns a remainder with the dividend's sign: `-65537 % 65536 = -1`.
- Assignment of an out-of-range `.q` to `.l` truncates the low 32 bits
  (`$100000000 → 0`, `-140737488355328 → 0`), but production does not rely on
  this: `FixedWrap32Low` masks `$FFFFFFFF` and reinterprets `$80000000..` with
  two's-complement sign semantics.
- Assignment of a `double` to `.l` **rounds** (`-65535.99997 → -65536`);
  `Int()` truncates toward zero (`-65535.99997 → -65535`, `-123.75 → -123`).
  `Int()` is used only in the test-only double oracle, never in production.

Semantics implemented:

- `FixedMul`: both operands widened to signed `.q`; product exact; arithmetic
  `>> FRACBITS` reproduces C flooring of a negative quotient (not truncation);
  out-of-range 32-bit floor is explicit low-32 two's-complement wrap. Golden:
  `1×-1=-1`, `-1×-1=0`, `32768×-32768=-16384`, `65536×65536=65536`,
  `INT32_MAX×INT32_MAX=-65536`, `INT32_MIN×INT32_MIN=0`,
  `INT32_MIN×FRACUNIT=INT32_MIN`, `INT32_MAX×65537=-2147450882` (low bits
  `80007FFE`), `INT32_MIN×65537=2147450880` (low bits `7FFF8000`).
- `FixedDiv`: magnitudes made nonnegative using widened `.q` negation, avoiding
  C's undefined `abs(INT_MIN)`; guard `(magnitudeA >> 14) >= magnitudeB`
  evaluated before any quotient; sign mismatch exactly
  `(A ! B) < 0` chooses `#FIXED_MIN`, otherwise `#FIXED_MAX`. Zero denominator
  is always guard-true. Outside the guard, the exact integer quotient
  `(A*FRACUNIT)/B` truncates toward zero and stays inside signed32.
  Golden: `65536/65536=65536`, `65536/32768=131072`, `1/3=21845`, `1/-3=-21845`,
  `16383/1=1073676288`, `16384/1=2147483647` (early conservative saturation
  although the true quotient 1073741824 fits), `-16384/1=INT32_MIN`,
  `0/0=INT32_MAX`, `123/0=INT32_MAX`, `-123/0=INT32_MIN`,
  `INT32_MIN/1=INT32_MIN`, `INT32_MIN/INT32_MIN=65536`.
- `FixedDiv2Checked`: b=0 → `#False`; null output → `#False`; quotient
  `> #FIXED_MAX` or `< #FIXED_MIN` → `#False` (the original calls `I_Error` in the
  corresponding active-double condition). On failure `*Result` is untouched; on
  success the result is written and `FixedLastError()` is cleared. The exact
  signed32 minimum `-2147483648` is **valid** (`-32768/1` accepted). Parity of
  the integer quotient/predicate with the active `double` formula and `Int()`
  truncation is checked over explicit boundaries and 10,000 deterministic
  inputs; no mismatch was observed.
- FixedDiv non-guard versus active `double`: the guard restricts the quotient
  magnitude below ~2^30, and the minimum distance of a rational result to an
  integer boundary (`1/|b|` in quotient units) is larger than the double ULP at
  that magnitude (`~2^-6/|b|`); truncation cannot change the integer result, so
  the exact integer path matches the original for all in-range pairs. Differential
  tests confirm this empirically.
- `FixedFromIntChecked`: bounded input `[-32768, 32767]` before multiplying, so
  huge Quad inputs cannot overflow the `.q` product; `Value*65536` in `.q` then
  post-checked `#FIXED_MIN.. #FIXED_MAX`; `-32768` succeeds to `-2147483648`,
  `+32767` succeeds to `2147418112`, `+32768`/`-32769` fail with result intact.
- `FixedToIntFloor` uses arithmetic `>>16`: `-1→-1`, `-65537→-2`.
  `FixedToIntTrunc` uses `/`: `-1→0`, `-65537→-1`, `-32768→0`.

Intentional differences from original Doom (all safety choices):

- C `abs(INT_MIN)` UB and the signed-left-shift UB in the inactive `FixedDiv2`
  form are never used. Widened magnitudes and multiplication are defined.
- C's implementation-defined narrowing of an out-of-range `long long` to `int`
  in `FixedMul` is replaced by the explicit low-32 two's-complement wrap needed by
  the target Doom implementation. `FixedMul` still does not saturate.
- The active C `FixedDiv2` uses `double` and `I_Error`; DoomPB exports only a
  checked integer-equivalent helper that reports failure safely and leaves the
  caller's result unchanged. The integer path was verified against the double
  predicate/truncation, including parity reasoning above.
- The C code divides with zero denominators only after the FixedDiv guard; the
  checked helper explicitly rejects direct b=0 before division.
- Conversion validates the wide input before the 64-bit multiply; the C loader
  only ever receives signed SHORT fields.
- This module adds no trigonometry, angle tables, geometry, BSP, renderer,
  gameplay or platform dependency. Those remain M3-02/M3 onward.

Verified behaviour (Windows x64, PureBasic 6.41):

- `tests/unit/fixed_math_tests.pb`: 43 cases, 318 assertions, 0 failures
  (FM01–FM40 plus FI01–FI03). Includes the exhaustive pair set `[-32,32]` (4,225
  operations) against a division/remainder floor oracle, and 10,000 deterministic
  division inputs with documented seed `0x12345678` plus mandatory boundary,
  threshold, sign-crossing and zero-denominator vectors against an independent
  guarded oracle and the active double predicate/truncation.
- `tests/integration/m3_fixed_iwad_tests.pb` without a path: FI04 **NOT RUN**,
  exit 0. With the owner's local Ultimate Doom 1.9ud (read-only `data/DOOM.WAD`):
  1 case, 32 assertions, 0 failures; all vertex/sector fields of E1M1, E1M2 and
  E4M1 converted successfully and repeated identically. Measured canonical
  converted-value FNV-1a64 checksums: E1M1 `2F223DE65E071C67`, E1M2
  `9EAE6406696A7858`, E4M1 `BF869A8E7D528B9A`. Counts printed were
  E1M1 470 vertexes / 88 sectors / 1,116 converted fields; E1M2 942 / 200 / 2,284;
  E4M1 439 / 81 / 1,040. No coordinate lists, level tables or payload bytes are
  printed, stored or committed.
- `src/Core/Fixed.pbi` compiles standalone (`pbcompiler --check` exit 0) and in
  `src/DoomPB.pb`; the application remains version `0.2.0`.
- `scripts/test.ps1` on Windows x64, PureBasic 6.41: 73/73 checks passed.
  Without a WAD argument, all previous M0/M1/M2 suites remain green at their
  existing totals (M1 header/lump/graphics/display 17/146, 21/152, 34/197,
  24/199; M2 resources/texture-def/composite/flat-sprite/map-types/map-loader/
  integration 31/191, 33/165, 30/141, 39/300, 51/190, 55/167, 35/221; M2 I04
  NOT RUN), plus the new M3 suite 43/318 and the optional M3 FI04 harness 0/0
  (NOT RUN). That is 413 synthetic cases / 2,387 assertions with 0 failures.
  Separate read-only owner-IWAD runs: M2 integration 36/240 (0 failures) and
  M3 FI04 1/32 (0 failures); with those optional cases the combined observed
  figures are 415 cases / 2,438 assertions.
- CLI regression: `--version` prints `DoomPB 0.2.0`; `--map-info` for E1M1,
  E1M2 and E4M1 exits 0 with the existing metadata; `--show-title` was opened
  programmatically against the local IWAD: window title
  `DoomPB - TITLEPIC (M1-04)`, 960x600 client area, WM_CLOSE exit 0.

Milestone status note: M3-01 implements the math foundation only. M3 as a whole
(angles/tables, geometry, BSP, wall rendering, v0.3.0) is **not** complete and no
`v0.3.0` tag/release exists.

## M3-02 — BAM angles, exact trig tables and geometry primitives

Original C symbols consulted (same pinned revision
`a77dfb96cb91780ca334d0d4cfd86957558007e0`):

- `tables.h`: `FINEANGLES 8192`, `FINEMASK (FINEANGLES-1)`,
  `ANGLETOFINESHIFT 19`, `finesine[5*FINEANGLES/4]` (10240 effective),
  `finecosine` pointer = `&finesine[FINEANGLES/4]` (offset 2048),
  `finetangent[FINEANGLES/2]` (4096), `ANG45/ANG90/ANG180/ANG270`,
  `SLOPERANGE 2048`, `SLOPEBITS 11`, `DBITS = FRACBITS-SLOPEBITS` (5),
  `typedef unsigned angle_t`, `tantoangle[SLOPERANGE+1]` (2049) and the
  `SlopeDiv(unsigned num, unsigned den)` declaration.
- `tables.c`: the complete literal `finetangent`, `finesine` and `tantoangle`
  arrays and `SlopeDiv`: `if (den < 512) return SLOPERANGE;`
  `ans = (num<<3)/(den>>8); return ans <= SLOPERANGE ? ans : SLOPERANGE;`.
- `r_main.c`: `R_PointOnSide`, `R_PointOnSegSide`, `R_PointToAngle`,
  `R_PointToAngle2`, `R_PointToDist`; view state `viewx`/`viewy` was declared in
  `r_state.h` and `R_PointToAngle2` mutates those globals.
- `r_defs.h`: `vertex_t` fixed `x/y`, `node_t` fixed `x/y/dx/dy`, and `seg_t`
  vertex pointers plus derived `offset`. `r_bsp.c` consumers: wall-angle calls
  `R_PointToAngle(line->v1->x, line->v1->y)` and `R_PointOnSide(viewx,viewy,bsp)`
  at node traversal; `p_maputl.c` game-side helpers were inspected only to
  confirm they are a distinct function family and were not ported.
- `r_main.h`: declarations of all five consulted renderer-side functions.

Port mapping:

- `src/Core/Angle.pbi`:
  - `BamWrap32`, `BamAdd`, `BamSubtract`, `BamNegate` preserve exact low-32
    unsigned BAM arithmetic, including `0xFFFFFFFF + 1 -> 0` and unsigned
    negation of a half-turn.
  - `BamFineIndex` computes `(raw >> 19) & 8191` only after low-32 normalization;
    `ANG90 -> 2048`, `ANG180 -> 4096`, `ANG270 -> 6144`, `0xFFFFFFFF -> 8191`.
  - `BamRawInUnsignedDomain` is informational only; any negative or oversized
    Quad raw input is documented as low-32 normalized rather than rejected.
  - `BamAngleValue.Raw.q` is the checked output carrier so `ANG180`/`ANG270` are
    not ambiguous signed-positive `.l` values and zero remains a valid result.
- `src/Core/TrigTables.pbi` and generated `src/Core/TrigTablesData.pbi`:
  - Exact pinned values in an immutable DataSection, read through
    bounds-checked `TrigTangentChecked`, `TrigSineChecked`, `TrigCosineChecked`,
    `TrigTanToAngleChecked`; `BamSin`/`BamCos` are infallible index-mapped helpers.
  - Cosine is only the original sine offset `FINEANGLES/4`; no fourth table is
    generated. Sine index range 0..10239, cosine/fine index 0..8191, tangent
    0..4095 and tantoangle 0..2048 are all enforced.
  - `DoomSlopeDivChecked(num.q,den.q,*Result.Long)` accepts exactly the original
    **unsigned 32-bit** argument domain 0..4294967295; negative or above-2^32
    Quad inputs are rejected with an untouched output. `den < 512` returns 2048
    first. `num << 3` deliberately masks the low 32 bits (C unsigned shift
    wraparound), `den >> 8` is unsigned, the division is unsigned64 exact, and
    the result is capped at `SLOPERANGE`.
- `src/Renderer/Geometry.pbi`:
  - `GeometryPointToAngleChecked(viewX,viewY,x,y,*BamAngleValue)` uses the exact
    eight-octant `x>=0/y>=0/x>y` branches, `ANG90-1`, `ANG180-1`, `ANG270-1`,
    unsigned `-tantoangle` and modulo-2^32 sums.
  - `GeometryPointToAngle2Checked(x1,y1,x2,y2)` is the same computation with an
    explicit origin; unlike C `R_PointToAngle2` it does not mutate global
    `viewx/viewy` state. Numerically it equals the C wrapper for all tested
    vectors, including nonzero origins.
  - `GeometryPointToDistChecked` retains `dx/dy = abs(x-viewx/y-viewy)`, larger-
    first swap, guarded `FixedDiv(dy,dx) >> DBITS` (5), unsigned
    `(tantoangle + ANG90) >> 19`, and `FixedDiv(dx, finesine[index])`. For the
    valid fixed domain the index lies 0..2048 and the cosine lies in
    sine[2048..3072]; no floating `sqrt`, `Sin()` or `ATan2()` is used.
  - `GeometryPointOnNodeSideChecked` and `GeometryPointOnSegSideChecked` share
    the original node/seg fast-path body: vertical/horizontal `<=` boundaries,
    direction-sign answers, XOR sign-bit shortcut, `FixedMul(lineDY>>16, dx)` /
    `FixedMul(dy, lineDX>>16)` and back side 1 on an exact `right == left` tie.
    The seg form derives `ldx=v2x-v1x`, `ldy=v2y-v1y` first, then uses v1 as the
    origin, preserving endpoint order.
- Provenance/generation:
  - `scripts/gen_trig_tables.py` is a one-time developer-only generator, not a
    build/test dependency. It reads the local pinned `tables.c` (no absolute
    repository path), validates count/first/last and hashes against the pinned
    reference, and emits only numeric `Data.l` values plus license/provenance
    text into tracked `TrigTablesData.pbi`.
  - `scripts/gen_geometry_golden.py` uses a separate Python integer oracle over
    that pinned source and emits only numeric expectations into tracked
    `tests/fixtures/m3_geometry_golden.pbi`. Both generated files build from an
    ordinary checkout without the original C tree.

Independent verification of the pinned tables (computed locally from the actual
checkout, not copied from an agent assumption):

| Array | Count | First | Last | Full LE32 FNV-1a64 |
|---|---|---|---|---|
| `finetangent` | 4096 | -170910304 | 170910304 | `6E300CFD277525E1` |
| `finesine` | 10240 | 25 | 65535 | `ADD266F0CB7B06B6` |
| `tantoangle` | 2049 | 0 | 536870912 | `56213612F87A0F4A` |

The three generated table hashes match exactly. The PureBasic runtime recomputes
all three whole-array hashes from the DataSection values (tests AG12-AG14), and
the separate Python extraction/oracle produced the same counts, endpoints and
hashes. `finesine[0]` is historically 25 and `finesine[4096]` -25; these rounding
oddities are preserved rather than "corrected" to 0.

Verified PureBasic 6.41 semantics from disposable compile-only probes before
production code:

- Hex constants `$80000000`, `$C0000000`, `$FFFFFFFF` are Quad literals in this
  context: raw values 2147483648, 3221225472, 4294967295 and nonnegative.
- `Data.l` stores 32-bit signed values; `Data.q`/`PeekQ` stores/reads 64-bit
  values; a `DataSection` label address via `?Label` is usable as a plain pointer
  (`Global *p = ?Label`); native-type suffixes on pointer parameters are rejected
  (`.Quad` invalid), so raw-Quad output uses `BamAngleValue` structure access.
- Bitwise `!` is XOR on Quads; `& $80000000` tests bit 31; `>>` on a nonnegative
  Quad is the required logical shift for unsigned angle indexing.
- Assigning an expression to an existing variable via a type suffix creates a
  "different type" declaration error; all rare `.q -> .l` narrowing is written
  as its own `.l` protected variable only after a proven in-domain check.

Numerical results cross-checked against the independent oracle:

- `SlopeDiv`: den 0/511 -> 2048 guard; 0/512 -> 0; 256/512 -> 1024;
  511/512 -> 2044 and 512/512 -> 2048 cap boundary; 65535/65536 -> 2047 and
  65536/65536 -> 2048; 100000/512 -> 2048; 1000/12345 -> 166 (the alternative
  `(num*2048)/den` formula would incorrectly give 165); 0xFFFFFFFF/0xFFFFFFFF
  -> exact unsigned 256; `1073741824<<3` and `0xFFFFFFFF<<3` reproduce C's
  low-32 shift wrap (0 and 4294967288 respectively). 100 documented-seed pairs
  match a separate test-only division oracle and repeat their checksum.
- `R_PointToAngle*`: coincident -> 0; +X -> 0; +Y -> `0x3FFFFFFF` (ANG90-1);
  -X -> `0x7FFFFFFF` (ANG180-1); -Y -> `0xC0000000` (ANG270);
  +/+ tie -> `0x1FFFFFFF` (ANG45-1); +/- -> `0xE0000000`; -/+ -> `0x60000000`;
  -/- -> `0x9FFFFFFF`; one-LSB perturbations move exactly between those branch
  boundaries; nonzero view vectors match the pure four-coordinate wrapper.
- `R_PointToDist`: +X/+Y/-X/-Y axis at 65536 -> 65537 (the historical cosine
  65535 vs numerator quotient); four 45-degree diagonals -> 92717; 65536/32768
  and swapped -> 73271; fractional 1/1 -> 1, 3/1 ->3 and 1/3 ->3; negative
  quadrant -> 679962; nonzero views -> 400006/185435; large vectors under the
  conservative guard -> 2147483647 (saturation), reproduces exactly.
- Point-on-side: vertical +dy boundary -> back 1, vertical -dy boundary -> front
  0 because of the direction sign; horizontal positive/negative dx orientations
  match the original sign answers; non-axis exact-on-line tie -> back 1;
  one-LSB above/below lines -> front/back as the fixed products dictate;
  30 fixture vectors evaluated through both node and seg wrappers.

Safety differences from the original (documented, not silent approximations):

- C `x - viewx`/`y - viewy` signed overflow, `-x` of INT32_MIN, `abs(INT32_MIN)`,
  and signed left shifts are C undefined behavior. DoomPB computes deltas in
  widened `.q`, **rejects** deltas outside `[-2147483648,2147483647]` with a
  diagnostic and an untouched output. A delta exactly INT32_MIN is supported by
  using its nonnegative unsigned magnitude 2147483648 for octant comparison and
  `SlopeDiv`; for distance that magnitude uses an explicit widened replica of
  FixedDiv's guard/formula (signs are necessarily nonnegative there). This is a
  defined policy where C has no defined reference; ordinary fixed-domain vectors
  still call the accepted M3-01 `FixedDiv` unchanged.
- Identical point in `R_PointToDist` would read a hugely out-of-domain
  `tantoangle` index after `FixedDiv(0,0) -> MAX` and `>>5`. DoomPB returns fixed
  distance **0** with success and no table access. AG38/I01 lock this policy.
- `SlopeDiv` never receives signed values in Doom's legitimate callers; the
  checked API rejects negative/oversized Quad input instead of performing C
  unsigned conversion silently, while exact unsigned values remain accepted.
- Every table index is checked before `Peek`; invalid accesses return `#False`
  with an unchanged output and `TrigLastError()`. The original trusts indexes.
- `R_PointToAngle2`'s global `viewx/viewy` mutation is intentionally not ported;
  see the explicit-origin wrapper above. No renderer-global angle state exists.
- The tables are immutable generated DataSection data, not a runtime floating
  generator, a DLL, downloaded JSON, or mutable heap arrays. No table setup
  occurs per call; generator scripts are not executed at build/runtime.

Intentional limits of M3-02: no BSP tree traversal (`R_RenderBSPNode`),
`R_CheckBBox`, wall/texture projection, `R_InitTextureMapping`, viewangletox,
xtoviewangle, FOV/lighting tables, visible columns, camera, gameplay or
collision port. These remain M3-03 onward.

Verified behaviour (Windows x64, PureBasic 6.41):

- `tests/unit/angle_geometry_tests.pb`: AG01-AG48, 48 cases / 277 assertions,
  0 failures; full table hashes, table samples, cosine alias, SlopeDiv, octant
  vectors, distances, node/seg sides, synthetic map bridge and error/repeat
  cases all pass.
- `tests/integration/m3_geometry_tests.pb`: I01-I03, 3 cases / 40 assertions,
  0 failures; module composition without WAD/map/video, stable DataSection
  tables, synthetic map conversion and a 15-operation snapshot hash
  `4CFC5269DCED92AB` that repeats after intentional failures and clears errors.
- `tests/integration/m3_geometry_iwad_tests.pb` without a path: I04 **NOT RUN**,
  exit 0. With the owner's local Ultimate Doom 1.9ud (`data/DOOM.WAD`,
  read-only): 1 case / 29 assertions / 0 failures; E1M1/E1M2/E4M1 load through
  the existing M2 API. Sampled counts and canonical geometry checksums:
  - E1M1: 470 vertexes / 238 nodes; sampled 32 vertexes / 17 nodes; 132 converted
    fields; 51 side calls (31 front/20 back) / 4 angles / 4 distances; failures 0;
    FNV-1a64 `0DCDBF94926A3A32` (printed `Hex()` omits the leading zero).
  - E1M2: 942 / 447; sampled 61 / 30; 242 converted; 90 sides (50/40), 4 angles,
    4 distances; failures 0; `A0CE3E0A0142A80E`.
  - E4M1: 439 / 195; sampled 30 / 15; 120 converted; 45 sides (15/30), 4 angles,
    4 distances; failures 0; `B7D9E25BCA4CF7B5`.
  Repeated loads produce identical hashes and counts. No coordinates, raw arrays,
  full maps, graphics or WAD bytes are printed or stored.
- `scripts/test.ps1`: observed 86/86 checks pass. All prior M0/M1/M2/M3-01
  regression executables rerun green: observed synthetic totals 464 cases /
  2,704 assertions / 0 failures (prior 413/2,387 plus M3-02 48/277 and 3/40).
  Separate optional read-only owner-IWAD runs add M2 integration 36/240,
  M3-01 FI04 1/32 and M3-02 I04 1/29 (combined observed 467 cases / 2,784
  assertions).
- M3-01 original conversion checksums remain identical (E1M1
  `2F223DE65E071C67`, E1M2 `9EAE6406696A7858`, E4M1 `BF869A8E7D528B9A`).
- CLI regression `DoomPB 0.2.0`: `--version`, `--help`, `--dump-info`,
  `--lump-info PLAYPAL`, `--map-info E1M1/E1M2/E4M1` all exit 0 with existing
  metadata; `--show-title` against the local IWAD opens
  `DoomPB - TITLEPIC (M1-04)`, 960x600 client area, closes through WM_CLOSE and
  exits 0.
- Windows compiler: `PureBasic 6.41 (Windows - x64) - (c)2026 Fantaisie
  Software`. Linux compiler/runtime: **NOT RUN**. `bash -n` for `build.sh` and
  `test.sh` passed in Git Bash as shell syntax only, not Linux validation.
- Documentation lookup: Context7 was attempted. Resolved PureBasic entry
  `/websites/purebasic`; a focused query returned official-doc-derived snippets
  for signed `>>` (arithmetic, sign-preserving) and `DataSection`/`Data.l` type
  declarations. PureBasic 6.41 help/local compiler probes verified the more
  unusual `?label`, `Data.q`, XOR and Quad pointer constraints. C `tables.c`/
  `r_main.c` remain authoritative for Doom numbers; Context7 was not used to
  override engine semantics.

## M3-03 — deterministic fixed-camera BSP traversal and trace

Original C symbols consulted (same pinned revision
`a77dfb96cb91780ca334d0d4cfd86957558007e0`, local `../doom-original/linuxdoom-1.10`):

- `r_bsp.c`: `R_RenderBSPNode(int bspnum)`, `R_Subsector(int num)`,
  `R_CheckBBox(fixed_t *bspcoord)`, `R_AddLine(seg_t *line)`,
  `R_ClearClipSegs(void)`, `R_ClipSolidWallSegment`, `cliprange_t solidsegs[]`.
- `r_main.c`: `R_PointOnSide`, `R_PointInSubsector` root convention
  (`numnodes - 1`, zero-node `subsectors[0]`), `R_RenderPlayerView` calls
  `R_RenderBSPNode (numnodes-1)`, and fixed `viewx/viewy` renderer globals.
- `r_defs.h`: `node_t` fixed `x/y/dx/dy`, bbox order, children; `subsector_t`
  `sector`, `numlines`, `firstline`; `seg_t` `v1/v2`, `angle`, `offset`,
  `sidedef`, `linedef`, `frontsector`, `backsector`.
- `doomdata.h`: `mapsubsector_t`, `mapsubsector_t.firstseg`, `mapnode_t`
  unsigned `children[2]`, `NF_SUBSECTOR 0x8000`.
- `tables.h`: `BAM` representation reused through the existing `Angle.pbi`.
- `p_maputl.c`/`p_sight.c` `REJECT`/`BLOCKMAP` were inspected only to confirm they
  are separate visibility/collision mechanisms and were not consulted by this
  traversal.

Port mapping:

- `src/Renderer/Camera.pbi`:
  - caller-owned `BspCamera` (`Magic`, `Ready`, `.l` fixed X/Y, `.q` raw Heading);
  - `BspCameraSetMapUnits` converts signed C-SHORT map units through
    `FixedFromIntChecked`; `BspCameraSetFixed` accepts signed32 fixed_t directly;
  - `BspCameraReset/Get/LastError`; the header stores canonical raw unsigned BAM
    `0..$FFFFFFFF` for `ANG180`/`ANG270`; setters are transactional.
- `src/Renderer/BSP.pbi`:
  - `R_RenderBSPNode` recursion replaced by an explicit LIFO stack of raw 16-bit
    child values; push far child first then near child, so near subtree completes
    first exactly like C recursion. Root comes from validated `MapLevelGetBspRoot`.
  - `R_PointOnSide(viewx,viewy,node)` side selection reuses the already tested
    `GeometryPointOnNodeSideChecked`, including vertical/horizontal `<=` ties,
    XOR sign shortcut and `right == left` back-side tie.
  - `R_Subsector` leaf work emits one `SUBSECTOR` event with the derived sector,
    then one `SEG` event per canonical increasing
    `firstseg..firstseg+numsegs-1`; resolved linedef, side, front and back sector
    links come from the M2 validated accessors. Planes/sprites from `R_Subsector`
    are deferred to M4.
- `src/DoomPB.pb` includes Camera/BSP only for compile-time coverage; startup does
  not load a map, create a camera or start graphics/traversal.

Event schema and ownership:

- `BspTrace` owns a deep-copied array of `BspEvent` records; it never retains a
  `MapLevel`, stack or WAD pointer and remains readable after `MapLevelReset()` or
  `WADClose()`.
- `BSP_EventSubsector` (0): `Subsector`, `Sector` derived; `Seg`, `Linedef`, `Side`,
  `FrontSector`, `BackSector` = documented `-1` sentinels.
- `BSP_EventSeg` (1): `Subsector` owner leaf, absolute `Seg`, **`Sector` = owning
  leaf's derived sector**, `Linedef`, `Side` (0/1), actual `FrontSector`, actual
  `BackSector` (one-sided = `-1`). M3-04 consumers can fetch vertex/direction and
  texture fields from the unchanged owned MapLevel using these stable indices.
- `BspTraceBuild` resets the target trace first. Any null/unready input, root/child/
  seg corruption, record-range failure, `FixedFromIntChecked`/geometry error,
  stack/work/event budget exhaustion or OOM calls `BspTraceReset` and preserves
  the failure text; no partial event list is exposed. Camera and MapLevel are
  never mutated.
- `BspTraceReset` is idempotent, accepts a zero-initialized caller structure, makes
  a valid empty trace (Count 0, Magic valid, no owned storage), frees ownership on
  a recognized object, and rejects an unrecognized Magic or unexplained pointer
  rather than freeing arbitrary memory.
- `BspTraceCount` returns 0 for a valid empty trace and -1 for an unrecognized
  object; reading a valid count does not erase a build failure diagnostic.
  Successful `Build`/`Reset` clear stale error state. `BspTraceGet` validates the
  index, copies any non-null requested field and rejects negative/count-boundary
  indexes without partial writes.

Determinism, safety and limits:

- No `R_CheckBBox` or screen-space culling occurs. `viewangletox`, FOV
  `clipangle`, `R_ClearClipSegs` evolving `solidsegs` and `R_AddLine` clipping do
  not exist yet, so a naive `R_CheckBBox` would be incomplete and could hide valid
  geometry. **The far child is always traversed**; `OcclusionSkips` counter is
  therefore always zero in M3-03. The trace is a chronological BSP walk, **not** a
  visible-surface list. `R_CheckBBox` remains deferred to M3-04 or a later
  explicitly assigned projection/occlusion step.
- Explicit stack capacity is node count + 2 (or 1 for a subsector root); a valid
  acyclic graph's current path cannot exceed node count and LIFO pending siblings
  fit that bound (deep 300-node synthetic chain tested). Every push/pop/item index
  is checked; no recursive call, no infinite loop.
- Work cap is 4,000,000 push/pop items and event cap is 1,000,000 records; initial
  event allocation is bounded to `subCount+segCount` (at least 2), growth doubles
  up to the cap only on capacity exhaustion with checked 64-bit byte arithmetic.
  A 20-node cycle-free doubling DAG accepted by M2 terminates at its event budget
  with an empty trace (no hang/OOM).
- On-disk child encoding: `NF_SUBSECTOR ($8000)` leaf high bit and `$7FFF` index
  mask; nonleaf node references must stay below `$8000` in canonical vanilla
  encoding. Defensive checks reject a node root at/above `$8000`, a subsector root
  on a node map, a subsector root without exactly one subsector, and invalid
  root/leaf/node child indices. M2 already validated ordinary vanilla maps; these
  traversal-side checks cover externally corrupted ready memory.
- Shared-child DAG policy: M2 rejects cycles but permits non-cyclic sharing.
  M3-03 **reproduces repeated node/leaf occurrences deterministically** like the
  original recursion, under the hard visit budgets, instead of silently
  deduplicating. This is documented and tested (B47 deterministic repetition;
  B48 budget exhaustion).
- Counters: visited nodes/subsectors, emitted segs/events, work items,
  occlusion skips. No global sorting/deduplication, no REJECT/BLOCKMAP visibility
  classification, no emission of every sector linedef; only the subsector SEGS
  range is authoritative.

Verified behaviour (Windows x64, PureBasic 6.41):
`PureBasic 6.41 (Windows - x64) - (c) 2026 Fantaisie Software`.

- `tests/unit/bsp_traversal_tests.pb`: B01–B48, **48 cases / 669 assertions / 0
  failures**. Test-only original tiny map records built through the M2 decoders and
  `MapValidateLevel`; no WAD/video dependency. B32 compares the production iterative
  trace against a separate test-only recursive reference interpreter. B31 traverses
  a 300-node/301-subsector deep chain with 602 events and explicit work counters;
  B40/B47/B48 prove repeatability, deterministic DAG repetition and controlled
  exponential-DAG budget failure.
- `tests/integration/m3_bsp_tests.pb`: I01–I03, **3 cases / 87 assertions / 0
  failures**. Self-created ten-lump PWADs through the real WAD/MapLevel APIs; I01
  nested-tree full order and links; I02 WADClose/level-reset/reload/reopen/repeat
  reset and failed-build cleanup; I03 malformed node rejection by the real loader,
  late geometry overflow and doubling-DAG trace-budget failure, unchanged
  camera/level and successful recovery.
- `tests/integration/m3_bsp_iwad_tests.pb`: without path I04 **NOT RUN** exit 0.
  With owner Ultimate Doom 1.9ud (`data/DOOM.WAD`, read-only): **1 case / 45
  assertions / 0 failures**, file size 12,408,292 and MD5
  `c4fe9fd920207691a9f493668e0a2083` unchanged before/after. Camera from the first
  validated player-one THING start (`P_SpawnPlayer` heading `ANG45*(angle/45)`);
  culling disabled:
  - E1M1: 239 subsector events / 747 seg events / 986 total; 238 nodes visited;
    239/747 leaf/seg counters; duplicate/missing subs 0/0, segs 0/0, occlusion
    skips 0; FNV-1a64 canonical trace `E45EF6B5D6BF7660`.
  - E1M2: 448 / 1,463 / 1,911; 447 nodes; 448/1,463; 0 duplicates/missing;
    `33F4DA57BA294E8A`.
  - E4M1: 196 / 695 / 891; 195 nodes; 196/695; 0 duplicates/missing;
    `251409E7266F6A9`.
  Repeated loads produce identical hashes/counts. Only coarse totals and
  non-reconstructable hashes are printed; no coordinates, WAD payloads, graphics,
  textures, sprites or screenshots are stored.
- Full regression rerun after M3-03 (observed, not predicted):
  - synthetic/non-IWAD: previous 464 cases / 2,704 assertions remain green; adding
    B01–B48 (48/669) and I01–I03 (3/87) gives **515 cases / 3,460 assertions**, 0
    failures.
  - owner-IWAD optional runs: M2 integration 36/240, M3-01 FI04 1/32, M3-02 I04
    1/29 and M3-03 I04 1/45; combined all synthetic plus optional observed total
    **519 cases / 3,585 assertions**, 0 failures.
  - `scripts/test.ps1`: without an owner path **101/101 checks pass**; with
    `-IwadPath <legal IWAD>` (read-only optional I04 and `--map-info`
    E1M1/E1M2/E4M1 CLI checks) **117/117 checks pass**.
  - CLI regression `DoomPB 0.2.0`: `--version`, `--help`, startup, usage errors,
    `--dump-info` (2,306 lumps / 12,408,292 bytes), `--lump-info PLAYPAL` (index 0,
    offset 12, size 10,752), `--map-info E1M1/E1M2/E4M1` all exit 0;
    `--show-title` against the local legal IWAD opened window title
    `DoomPB - TITLEPIC (M1-04)` at 960x600, accepted WM_CLOSE and exited 0 with
    `TITLEPIC: 320x200 -> 960x600 (3x nearest-neighbour)`.
- `build.sh`/`test.sh` additions mirror the Windows flags; Git Bash `bash -n`
  returned 0 for both. Linux x64 compilation/runtime remains **NOT RUN**; Bash
  syntax is not treated as Linux validation.
- Documentation lookup: **Context7 USED**. Resolved `/websites/purebasic` and used
  focused official-documentation-derived queries for `Dim`/local arrays,
  `AllocateMemory`/`FreeMemory`/`ReAllocateMemory`/`CopyMemory`, `PokeL`/`PeekL`/
  `PokeQ`, `SizeOf`, structure pointer fields, procedure syntax/scoping,
  `DeleteDirectory` return/pattern and `Fingerprint`/`UseMD5Fingerprint`.
  The pinned C source remained authoritative for Doom semantics; the real
  PureBasic 6.41 compiler rejected invented `Int64()` and helped verify
  `Protected Dim`, pointer-array element access and typed pointer syntax. Official
  local `PureBasic.chm` and real compiler probes were fallbacks for behavior not
  returned by Context7.

Intentional differences from original Doom (all safety/diagnostic choices):

- C recursion is replaced by an explicit bounded stack; the observed leaf/seg
  order is deliberately identical to recursive `R_RenderBSPNode` (proven by B32).
- `R_CheckBBox` is **not ported or approximated** at M3-03; no speculative FOV/
  bbox culling is substituted. This is a scope deferral, not a final visibility
  algorithm claim.
- Original C signed `x-node->x`/`y-node->y` overflow is undefined; DoomPB rejects
  the overflow via the already documented `GeometryPointOnNodeSideChecked` policy
  before publishing a trace. Node map-unit conversion is checked and exact.
- Original root `-1` is represented by M2's explicit zero-node/subssector-0 root
  convention; node maps use `nodeCount-1` from `MapLevelGetBspRoot`, never node 0.
- The original uses global renderer `viewx/viewy`/`viewangle`; DoomPB carries them
  in a caller-owned camera and never mutates renderer/simulation globals.
- M3-03 deliberately does not emit `drawsegs`, wall ranges, plane/sprite work,
  screen columns or occlusion state; it is a non-rendering developer trace.
- A valid acyclic shared-child DAG is traversed with repeated occurrences under
  hard budgets instead of being silently collapsed; cycles remain M2-hard errors.
- All index/budget/geometry/OOM failures are diagnostics with transactional empty
  output; original C would trust malformed data and could recurse unboundedly.

Milestone/limits note: M3-03 implements BSP traversal only. Screen projection,
`R_InitTextureMapping`/viewangletox, solid wall clipping, drawsegs, textured
columns, `R_CheckBBox` occlusion and `v0.3.0` are **not** complete. Application
version remains `0.2.0`; no tag/commit was created by this task.

## M3-04 — screen projection, wall clipping and online occlusion

Original C symbols consulted (same pinned revision
`a77dfb96cb91780ca334d0d4cfd86957558007e0`, local `../doom-original/linuxdoom-1.10`):

- `r_main.c`: `R_InitTextureMapping` (`focallength`, `viewangletox[4096]`,
  `xtoviewangle[viewwidth+1]`, `clipangle`), `FIELDOFVIEW 2048`/`FINEANGLES 8192`/
  `ANGLETOFINESHIFT 19`, `R_ExecuteSetViewSize` full-view defaults
  (`viewwidth=320`, `viewheight=200`, `centerx=160`, `centery=100`,
  `centerxfrac=160*FRACUNIT`, `projection=centerxfrac`), tangents/FixedMul/
  FixedDiv and the xtoviewangle bounded scan.
- `r_bsp.c`: `R_ClearClipSegs`, `R_ClipSolidWallSegment`, `R_ClipPassWallSegment`,
  `R_AddLine`, `R_CheckBBox` (including `checkcoord[12][4]`), `R_Subsector`,
  `R_RenderBSPNode`; `solidsegs`/`newend`, `MAXSEGS 32` sentinels and crunches.
- `r_state.h`: `viewangletox`, `xtoviewangle`, `clipangle`, `solidsegs`.
- `r_defs.h`: `cliprange_t {first,last}`, `node_t` fixed origin/direction and
  `bbox[2][4] {TOP,BOTTOM,LEFT,RIGHT}`, `seg_t` `v1/v2`, `sidedef`, `linedef`,
  `frontsector`, `backsector`, `subsector_t` sector/numlines/firstline.
- `r_main.h`/`tables.c`: `FINEANGLES`, `FINEMASK`, `ANGLETOFINESHIFT`, exact
  `finetangent` source data reused by the existing `TrigTables.pbi`.
- `p_mobj.c`: `P_SpawnPlayer` heading rule
  `ANG45*(mthing->angle/45)` reused only by the optional I04 camera selection.
  No gameplay/movement/input was ported.
- `doomdata.h`: unsigned node child encoding `NF_SUBSECTOR $8000`, `$7FFF` leaf
  mask and SHORT bbox/seg/sector map fields, already reused by M2/M3.

Port mapping:

- `src/Renderer/Projection.pbi`:
  - `ProjectionInitClassic` reproduces the original operation order: focal
    `FixedDiv(centerxfrac, finetangent[3072])`, 4096 tangent fenceposts with
    strict `>2*FRACUNIT`/`<-2*FRACUNIT` sentinel values and
    `(centerxfrac-t+FRACUNIT-1)>>FRACBITS` ceil/clamp, bounded normalized scan,
    then `clipangle=xtoviewangle[0]` as a raw `.q` unsigned BAM value.
  - Owned normalized 4096 table plus retained pre-fencepost 4096 table and 321
    inverse entries; immutable for reuse, idempotent reset, transactional Init.
  - Public checked accessors `ProjectionGetViewAngleToX/PreViewAngleToX/
    XToViewAngle/ClipAngle/Constants/TableCounts`; no global renderer arrays.
- `src/Renderer/ClipSegs.pbi`:
  - `ClipStateBeginFrame` reproduces `R_ClearClipSegs` inclusive posts
    `[-0x7FFFFFFF,-1]`, `[viewwidth,+0x7FFFFFFF]` and drawable domain
    `0..viewwidth-1`.
  - `ClipSolidSegment` reproduces the original scan/order: uncovered left-to-right
    subspans are published before the solid interval expands/merges posts; later
    walls cannot re-emit covered pixels. `ClipPassSegment` publishes uncovered
    subspans without modifying occlusion.
  - Owned checked ranges/spans instead of C fixed `solidsegs` and pointers:
    initial capacity 4/64, doubling growth, 1024 range / 1,000,000 span caps;
    every index, capacity, byte budget and inclusive domain is checked.
- `src/Renderer/WallVisibility.pbi`:
  - `R_AddLine` order preserved exactly: `angle1=R_PointToAngle(v1)`,
    `angle2=R_PointToAngle(v2)`, unsigned `span=angle1-angle2`, strong backface
    `span>=ANG180`, `rw_angle1` only as consumed context, unsigned
    `angle -= viewangle`; strong left `tspan=angle1+clipangle > 2*clipangle` then
    adjusted `tspan>=span` reject else `angle1=clipangle`; strong right
    `tspan=clipangle-angle2 > 2*clipangle` then same reject else
    `angle2=-clipangle`; fine indexes `(angle+ANG90)>>19`; x1/x2
    `viewangletox` access; `x1==x2` no-op; inclusive `[x1,x2-1]`.
  - Left/right branches and exact tie boundaries are factored public checked
    helpers `WallApplyLeftClip`/`WallApplyRightClip`, tested independently.
  - Classification order: missing back sector -> SOLID; back ceiling <= front
    floor or back floor >= front ceiling -> SOLID closed door; unequal planes ->
    PASS; equal planes+light with catalog-aware/resolved identical flats and
    `midtexture==0` -> original non-publishing empty trigger skip; otherwise PASS.
    Heights use signed map-unit LONG comparisons exactly (original values are
    FRACUNIT multiples; no invented fixed arithmetic).
  - Optional decoded `FlatCatalog`/`TextureCatalog` route reproduces the original
    resolved index equality including first-texture-index-0 absence quirk. On a
    structurally validated map without catalogs, a narrow canonical raw 8-byte
    comparison is used; malformed flat slot -> not identical (conservative PASS)
    and malformed middle slot -> present (conservative PASS), so no false
    transparency or invented catalog index.
  - `R_CheckBBox`: `boxx <=left / <right / else`, `boxy >=top / >bottom / else`,
    `boxpos=(boxy<<2)+boxx`, boxpos 5 visible; exact corner indexes per row;
    camera-relative BAM angles; `span>=ANG180` conservative visible; same
    clipangle strict branches; `viewangletox` columns; `sx2--`, live post scan.
    Exact checkcoord bytes for all 12 rows; unreachable placeholder/trailing rows
    return UNKNOWN/VISIBLE rather than the original degenerate zero-corner cull.
  - Online walk: bounded explicit LIFO stack; node far `R_CheckBBox` is scheduled
    beneath the near child and runs only after all near segs updated live posts;
    OCCLUDED prunes the far visit, VISIBLE/UNKNOWN pushes it. Result owns deep-
    copied ordered `WallSpan` records and distinct counters.
- `src/DoomPB.pb`: compile-only includes Projection/ClipSegs/WallVisibility.
  Ordinary CLI/startup still does not load a map or run this traverse.

Deviations from original C (intentional safety/diagnostic, all documented):

- The original `viewangletox` ends normalized in place and has no separate
  pre-fencepost copy. DoomPB keeps both owned tables: the public one is normalized
  byte-for-byte, the pre copy is diagnostic-only; no observable lookup changes.
- Original `solidsegs` sentinel extension/deletion and `goto crunch` pointer
  compaction are replaced by checked real-post insertion/consolidation between
  two fixed sentinels. Emitted subspans/order and screen-domain union coverage are
  identical; only private container representation differs. Tiny widths 1..320
  are support/test scope for the interval module; the production shim requires
  320.
- Original C trusts `viewangletox` indexes, malformed bboxes, textures/flats and
  pointers. DoomPB validates every index/range and returns explicit diagnostics.
  Fixed conversion/table/camera-relative uncertainty in `R_CheckBBox` falls back
  conservatively to VISIBLE/UNKNOWN and is counted, never silently culls geometry.
- Catalog-aware identity is the preferred original route; canonical raw fallback
  is conservative and cannot infer any texture/flat number. This is a documented
  resource-availability adaptation, not approximate physics/render math.
- C recursion is replaced by an explicit stack; the observed online leaf/seg
  chronology, near-before-far and occlusion timing are published in this order
  and independently oracle-tested. M3-03's separate cull-free `BspTraceBuild` is
  unchanged.
- M3-04 does not `R_StoreWallRange`, emit `drawsegs`, compute vertical wall
  projection, step textured columns, build visplanes, render sky/sprites/COLORMAP
  pixels or write a framebuffer. It is headless numeric screen-column visibility.

Verified behaviour (Windows x64, PureBasic 6.41):
`PureBasic 6.41 (Windows - x64) - (c) 2026 Fantaisie Software`.

- Projection fixture oracle (`scripts/gen_projection_golden.py`, pinned
  `tables.c`): all 4096 normalized `viewangletox`, all 4096 pre-fencepost and all
  321 `xtoviewangle` entries verified; focal length `10477766` (`0x9FE0C6`),
  clipangle `0x20080000`; FNV-1a64 normalized `F45B52285F25D5DF`, pre
  `EAE596370F96286A`, inverse `4EC83D702DA4CD32`. Operation reuses the canonical
  projection once and does not mutate tables per frame.
- `tests/unit/wall_clipping_tests.pb`: WC01-WC52, **52 cases / 474 assertions / 0
  failures**. Independent reference `R_AddLine`, clip bitmap/interval oracle and
  recursive online walker oracles; strict left/right ties, all checkcoord bytes/
  reachable boxpos, 16 disjoint-column growth, 70 PASS emissions, deterministic
  150-op frame, catalog-aware/fallback identity, zero-node root, corrupt edge/DAG/
  budget failures, result lifetime/reset/recovery and counter reconciliation.
  No commercial data or pixels are involved.
- `tests/integration/m3_wall_clip_tests.pb`: I01-I03, **3 cases / 115 assertions /
  0 failures**. Fresh synthetic ten-lump PWADs through real WAD/MapLevel APIs.
  I01 two-leaf SOLID `[0,319]` fingerprint `60A24EC7D48916B4`; I02 unchanged
  cull-free quad chronology versus M3-04 SOLID occlusion `5EEDC66C4BB96932` and
  four PASS `[0,319]` fragments in 3,2,1,0 order `6CD6B90817A62A89`; I03 A->B->A
  reload/direction change (ANG180 wrapped left candidate `[177,319]`
  `874812E8D8EFE267`)/Reset/repeat and corrupted-root-edge transactional failure
  then restored-edge original fingerprint.
- `tests/integration/m3_wall_clip_iwad_tests.pb`: without path I04 **NOT RUN**
  exit 0. With owner Ultimate Doom 1.9ud (`data/DOOM.WAD`, read-only):
  **1 case / 117 assertions / 0 failures**, file size 12,408,292 and MD5
  `c4fe9fd920207691a9f493668e0a2083` unchanged before/after. Decoded PNAMES 351,
  textures 287 (resolved), flats 111; one 320x200 center 160,100 projection.
  Player-one THING cameras; cull-free cross-check totals reused (E1M1 238 nodes/
  239 leaves/747 segs; E1M2 447/448/1,463; E4M1 195/196/695) with zero trace
  occlusion. Online catalog-aware:
  - E1M1: 35 spans / 49 nodes / 32 leaves / 103 segs; candidates 23/15; backface
    41, FOV left/right 24/0, zero-width 0, empty 0; bboxes 31/18/0; growth 1/0,
    allocations 5, work 260; span FNV `74B485154CE29B0B`; counters
    `7ADB45DBF2611B77`.
  - E1M2: 54 / 69 / 42 / 151; candidates 42/33; backface 62, FOV 9/0,
    zero-width 5; bboxes 41/28/0; growth 1/0, allocations 5, work 360; span FNV
    `8AC0627513C4B619`; counters `83CAB0E1049B850A`.
  - E4M1: 69 / 49 / 40 / 159; candidates 26/55; backface 65, FOV 2/0,
    zero-width 10, empty 1; bboxes 39/10/0; growth 1/1, allocations 6, work 276;
    span FNV `9FD0B15A0F33197E`; counters `CCAA2442EB270717`.
  Every span matched decoded seg/line/side/front sector and recomputed
  catalog-aware SOLID/PASS kind; all online passes reported positive live
  occlusion and fewer leaves than cull-free; duplicate/Reset Builds identical;
  no coordinates, WAD payloads, textures, graphics or screenshots printed/stored.
- Counter semantics: `SolidCandidates`/`PassCandidates` count each processed
  seg's R_AddLine SOLID/PASS classification outcomes, **not** `WallSpan` records.
  Depending on live occlusion a candidate emits 0..n uncovered inclusive
  fragments, following original ClipSolid/PASS order. `EmittedFragments` equals
  the published span count; candidates plus every reject outcome class
  (empty/backface/FOV/zero-width) reconcile `ProcessedSegs`. Owner counters do
  not equate candidates with spans: E1M1 23/15 -> 35 spans; E1M2 42/33 -> 54;
  E4M1 26/55 -> 69 (fully covered candidates emit no fragment).
- Full regression rerun after M3-04 (observed, not predicted):
  - the ten individual M1/M2 WAD executable outputs re-measured 17/146, 21/152,
    34/197, 24/199, 31/191, 33/165, 30/141, 39/300, 51/190 and 55/167; their
    column sum is **335 cases / 1,848 assertions / 0 failures**, matching the
    M2-07 task baseline. The earlier M3-04 final report's 375/1,668 aggregate was
    a manual transcription/arithmetic error in the report only (not in any suite
    output, expected total or saved docs); it is corrected here without changing
    suite expectations or production code.
  - the actual rerun before adding the new suites reproduced the M3-03 baseline
    exactly: prior synthetic/non-IWAD suites at **515 cases / 3,460 assertions /
    0 failures**, and prior suites including optional owner-IWAD runs at **519
    cases / 3,585 assertions**. All prior suite executables ran green; no old
    expected suite count/assertion or trace hash was weakened or rewritten.
  - adding M3-04 WC01-WC52 (52/474) and synthetic I01-I03 (3/115) gives **570
    cases / 4,049 assertions / 0 failures**.
  - optional owner-IWAD runs: M2 I04 1/19, M3-01 FI04 1/32, M3-02 I04 1/29,
    M3-03 I04 1/45 and M3-04 I04 1/117; combined observed **575 cases / 4,291
    assertions / 0 failures**.
  - `scripts/test.ps1`: without an owner path **116/116 checks pass**; with
    `-IwadPath <legal IWAD>` (read-only M3-03/M3-04 I04 and `--map-info`
    E1M1/E1M2/E4M1 CLI checks) **138/138 checks pass**.
  - `build.sh`/`test.sh` mirror the new targets/optional I04; Git Bash `bash -n`
    returned 0 for both. Linux x64 compilation/runtime remains **NOT RUN**.
  - Main `src/DoomPB.pb --check` and build exit 0; `--version` remains
    `DoomPB 0.2.0`; existing smoke diagnostics/exit codes unchanged.
- Documentation lookup: **Context7 USED**. Real MCP calls resolved
  `/websites/purebasic` and returned official-doc-derived snippets for structure
  pointer fields, `SizeOf`, `PokeL`/`PokeQ` and memory allocation/free behavior.
  Official local `PureBasic.chm` plus disposable real compiler probes were
  fallbacks for comparisons in `Check(...)`, typed pointer alignment of the
  21-output stats call and unsigned `.q` angle transport. The pinned C source
  remained authoritative for Doom algorithms; Context7 was not used to override
  engine semantics.

Milestone/limits note: M3-04 completes only headless projection/clipping/visibility
integration; `R_StoreWallRange`, `drawsegs`, vertical wall projection, textured/
single-color column drawing, planes, sky/sprites, a framebuffer frame hash and
`v0.3.0` are **not** complete. Application version remains `0.2.0`; no tag/commit
was created by this task.

## M3-05 — vertical wall projection and solid debug-tier frame

Original upstream: Linux Doom 1.10 at pinned commit
`a77dfb96cb91780ca334d0d4cfd86957558007e0`. Consulted algorithms: `r_segs.c`
`R_StoreWallRange`, `R_ScaleFromGlobalAngle`, `R_RenderSegLoop`; `r_main.c`
`R_SetupFrame` view fields, `R_PointInSubsector`, `R_ClearPlanes`
ceilingclip/floorclip and `R_RenderPlayerView` orchestration; `r_bsp.c`
`R_Subsector`/`R_AddLine`/`R_CheckBBox` through unchanged M3-04 output;
`p_mobj.c` `P_SpawnPlayer` heading; `p_local.h` `VIEWHEIGHT`.

- Correspondence added in the working tree:
  - `src/Renderer/WallView.pbi` — caller-owned `BspCamera` plus checked signed
    16.16 `ViewZ` derived from a map-unit floor as `floor<<16 + 41*FRACUNIT`;
    transactional explicit fixed/map-unit setters and idempotent reset.
  - `src/Renderer/WallProject.pbi` — `WallSegRawAngleToBamChecked`,
    `WallSegNormalAngleChecked`, `WallAngleOffsetChecked`,
    `WallDistanceAngleChecked`, `WallSegPointDistanceChecked`,
    `WallSignedSineIndexChecked`, `WallScaleFromSinesChecked`,
    `WallScaleFromGlobalAngleChecked`, `WallScaleStepChecked`,
    `WallProjectSpanChecked`; per-span `WallSpanPlan` owns numeric copies only.
  - `src/Renderer/WallDraw.pbi` — checked 320+320 `ceilingclip`/`floorclip`
    arrays (`WallVerticalClipBegin`), caller-owned tally, `WallDrawSolidColumn`,
    `WallDrawSpan`, exact 64,000-byte `WallFrameHash64` and canonical
    `WallFrameHashHex64`.
  - `src/Renderer/RenderMain.pbi` — `WallPlayerSubsectorChecked`,
    `WallRenderPlayerStartView`, transactional `WallRenderFrame`, read-only
    `WallRenderGetStats`/`WallRenderGetHashText`/`WallRenderGetPlan`; consumes the
    M3-04 span list as sole authority and never re-runs BSP/clipping/sorting.
  - `src/Graphics/Video.pbi` — presentation helper accepts optional
    `Title.s`; the existing default `#VIDEO_WindowTitle`/TITLEPIC route is
    unchanged, and `--show-walls` supplies its own canonical window title.
  - `src/DoomPB.pb` — opt-in `--iwad <path> --show-walls <ExMy>` loads catalogs,
    the validated map, one static player-start view, M3-04 visibility and one
    complete frame, prints coarse counters/hash then presents it at 3x. Existing
    `--show-title`, `--map-info`, `--lump-info`, `--dump-info`, `--version`,
    `--help` and no-argument bootstrap remain unchanged; conflict/usage messages
    are extended to name the new exclusive option while the old exit codes stay;
    version `0.2.0`.
- Fixed-point derivation preserved:
  - `rw_normalangle = seg.angle + ANG90` with unsigned BAM wrap; vanilla SEGS
    raw angle `SHORT << 16`; the original unclipped v1 point angle is
    `rw_angle1`; `offsetangle = abs(normalangle-angle1)`, clamp `> ANG90`,
    `distangle = ANG90-offsetangle`; `hyp` is `R_PointToDist`, `distance` uses
    `finesine[distangle>>ANGLETOFINESHIFT]`;
  - `R_ScaleFromGlobalAngle` uses exact `FixedDiv`,
    `den > num>>16` strict source comparison, `256`/`64*FRACUNIT` clamp and
    `anglea/angleb` signed-low32 table-domain checks; `scale1` at
    `viewangle+xtoviewangle[FirstX]`, `scale2` at `LastX`, `step` division and
    the documented single-column `scale2=scale1/step=0` policy;
  - ordinary signed 16.16 arithmetic stays continuous. The C signed-overflow
    sites (`ceilingheight-viewz`, `topfrac+HEIGHTUNIT-1`, C unary minus,
    incremental height additions) use documented widened/low32 helpers
    `WallFixedAddLow`/`WallFixedSubLow`/`WallFixedNegateLow`/`FixedWrap32Low`.
    The exact `abs(INT32_MIN)` input is rejected rather than masked; negative
    signed scale indexes and overflowing scale endpoint differences are
    explicit failures; coincident seg-v1/camera distance is
    diagnosed rather than entering texture scale; ordinary `offset=ANG90` ->
    `distangle=0`/`sineval=0` follows the source denominator-zero scale branch.
  - height interpolation uses original `HEIGHTBITS=12`, `HEIGHTUNIT=4096`,
    `>>4` shifted-domain arithmetic, `yl=(topfrac+HEIGHTUNIT-1)>>12`,
    `yh=bottomfrac>>12`, inclusive pixel contracts and source pixhigh/pixlow
    increment sites only inside their active two-sided tier branches.
- Geometry/identity policy:
  - front `worldtop/worldbottom` offsets, back `worldhigh/worldlow` when
    present; closed-door solid override; front-plane wrong-side mark overrides;
  - F_SKY1 hack changes `worldtop` only when a real back sector exists and both
    ceiling flats resolve to `F_SKY1`; mismatch/one-sided never triggers it; the
    same front-sky state drives the source wrong-side ceiling-mark override;
  - catalog-aware flat/middle identity retains original numeric-index-0
    NoTexture quirk, canonical `-`/all-NUL absence, missing/malformed name
    diagnostics; fallback malformed names conservatively select debug tiers,
    never invented texture pixels;
  - canonical 16-bit map heights and checked conversions preserve original
    `<=`/`>=`/`<>` comparisons. Vanilla `drawseg_t`, texture columns,
    COLORMAP/lighting, masked midtextures, planes/sky/sprites are absent.
- Frame orchestration/ownership:
  - M3-04 ordered, occlusion-clipped `WallSpan` records are read in their
    chronology; one plan slot per published span; no BSP re-walk, clip re-write,
    sorting, dedupe or skipped span;
  - target `FrameBuffer` byte state is untouched until the whole frame succeeds;
    drawing goes into a fresh background-cleared private plane; failure frees
    private frame/clip/metadata and leaves the previous target unchanged;
    success alone releases/replaces the caller target. One metadata allocation
    sized from visibility count, one 2,560-byte clip allocation, one 64,000-byte
    private frame allocation — observed **Allocations = 3** for real maps, no
    allocation inside the per-column loop. Result owns numeric metadata only,
    never map/catalog/view/visibility/target pointers; Reset frees metadata and
    leaves reusable zero counters.
  - player-one start: exactly one THING `type=1`; absent/duplicate explicit
    failure, no vertex fallback; signed map x/y -> checked fixed; the original
    `ANG45 * (thing.angle/45)` truncation/unsigned wrap; bounded checked node-side
    `R_PointInSubsector` including zero-node root; floor sector through
    subsector; `viewz = floor<<16 + 41*FRACUNIT`, no bob/viewheight transition/
    ceiling clamp. The owner-WI04 test independently re-derives the same THING,
    leaf, floor and viewz before reusing M3-04 fingerprints.
  - debug palette contract: background `0`, middle `176`, upper `252`, lower
    `96`; one-sided middle closes column to ceilingclip=200/floorclip=-1; absent
    middle/two-sided upper/lower follow source mark-only clip branches; painted
    bytes are indices (no lighting/texturable content). Presentation may use the
    user's PLAYPAL; no source pixels are copied into the frame or tracked files.
  - hash: canonical row-major FNV-1a64 over **exactly 64,000** palette bytes,
    offset `-3750763034362895579`, prime `1099511628211`, fixed 16 uppercase hex
    including leading zeros (`WallFrameHashHex64`). No pointer, RGBA, padding,
    window or screenshot bytes feed it.
- M3-04 consumption edge: M3-04 publishes every raw `R_AddLine` candidate
  interval in order, so overlapping portal spans can process the same physical
  column more than once. M3-05 `ProcessedColumns` is bounded by `SpanCount*320`
  candidate operations rather than a unique-column count; observed real values
  are E1M1 1,080, E1M2 1,422, E4M1 836. Clipped/empty counters stay within that
  processed count; every mapped vector row stays y=0..199 with observed
  **OutOfFrameColumns = 0**. Tier range totals
  `MiddleRanges+UpperRanges+LowerRanges = DrawRanges`; painted tier/background
  counts reconcile to 64,000 exactly.
- Independent fixture/oracle:
  - `scripts/gen_wall_projection_golden.py` (pinned numeric tables only;
    independent integer formulas; no PB renderer output consumed) generates
    tracked synthetic-only `tests/fixtures/m3_wall_projection_golden.pbi` with
    spans/plans/sample rows/hashes for A/B/E/T/C. Deterministic double
    regeneration: SHA256
    `CE4607EC1D93D734875EE48C5602AB75FD499FC80AA622607DB9E62093F53198`
    twice and unchanged. Scene frame goldens: A `2090BE09430C7B25`, B
    `72685823901A3A25`, E `B226A1443E08AB25`, T `D758954693568DA5`, C
    `4D32B97402CD3925`. Generator kept source `R_Subsector` forward
    firstSeg..lastSeg chronology; a production `MapSubsectorsGet` output-order
    bug (`firstSeg,numSegs` swapped) was root-caused and fixed, not absorbed into
    fixture expectations. `.Quad` is a PB structure type; missing-source edge
    `.q` locals (e.g. `clampedOffset.q`, `distAngle.q`) replaced invalid
    structure assignments.
  - `tests/unit/wall_projection_tests.pb`: WP01–WP56 **56 cases / 738
    assertions / 0 failures**, covering exact projection constants/distance/
    height/12-bit steps, single-column policy, scale bounds, signed/unsigned
    wrap edges, sky hack/closed doors/wrong-side/flats/absent middle, five
    independent scenes' spans/plans/sample columns/hashes, heading/viewz
    alternations, transactional failures/reset/lifetime/custom 200,000 span and
    67,108,864-byte metadata budget controls, canonical zero-padded text and
    repeat identity.
  - `tests/integration/m3_wall_render_tests.pb`: WI01–WI03 **3 cases / 147
    assertions / 0 failures**, real ten-lump synthetic `MapLevel` APIs through
    A/B/E/C visibility→projection→transactional frames and independent exact
    64,000 FNV; tier/background audit, boundaries y=0/199, occlusion crossing,
    portal background gaps, malformed seg/coincident division/invalid viewz/
    per-span budget/invalid pixel/transaction recovery, A↔B caller-target
    lifetime, heading hash noncommutativity and canonical text.
  - `tests/integration/m3_wall_render_iwad_tests.pb`: WI04 optional **1 case /
    288 assertions / 0 failures**. E1M1/E1M2/E4M1 decoded PNAMES 351/textures
    287/flats 111; map resource validation; exact player-one view plus
    independent equivalent leaf/floor/viewz/camera checks; unchanged M3-04
    span/counter fingerprints; three repeated compiled frames agree; exact
    independent 64,000-byte FNV, canonical text, tier/background audit,
    allocations/boundary counters; before/after owner IWAD size `12,408,292`
    bytes/MD5 `c4fe9fd920207691a9f493668e0a2083` unchanged; no payload bytes,
    coordinates or assets printed.
  - Locked observed WI04 frame hashes (independently full-plane re-hashed,
    repeated three frames in-harness and two separate executable invocations,
    source/M3-04 fingerprints preserved, owner visual inspection):
    E1M1 `4A923E4D357C7BD1`, E1M2 `0C9627E5C2FD8D35`, E4M1
    `9AEB8BDD16834359`. Tier/background painted counts: E1M1 middle 9,234 /
    upper 2,071 / lower 1,063 / background 51,632 (12,368 painted); E1M2
    12,311 / 400 / 1,647 / background 49,642 (14,358 painted); E4M1 26,349 /
    2,047 / 253 / background 35,351 (28,649 painted). Span counts 35/54/69,
    processed candidate columns 1,080/1,422/836, draw ranges 748/883/584,
    clipped/empty 625/481, 916/539, 198/291.
  - M3-04 preserved owner fingerprints: E1M1 span `74B485154CE29B0B`/
    counters `7ADB45DBF2611B77`; E1M2 `8AC0627513C4B619`/
    `83CAB0E1049B850A`; E4M1 `9FD0B15A0F33197E`/`CCAA2442EB270717`.
    Camera equivalence (fixed X/Y/raw heading + independently derived THING/
    leaf/floor/viewz) was asserted before those goldens were reused.
- GUI preview/visual status, Windows x64 only: rebuilt main entered
  `--iwad data/DOOM.WAD --show-walls E1M1/E1M2/E4M1`, waited for the titled
  windows, captured the 960x600 3x client via PrintWindow (occlusion-safe),
  inspected, sent `WM_CLOSE`, each process exited 0. Observed coherent wall-only
  solid-color fields: black index-0 background above/below and in portal gaps;
  red middle index-176 faces, magenta upper index-252 strips, grey lower index-96
  bands/wedges in valid upper-over-middle-over-lower order and perspective; no
  texturing/lighting/sky/flats/sprites and no inverted/wrong-side artifacts
  beyond documented omissions; crisp 3x nearest-neighbour blocks. Captures live
  ignored in `build/` and were not copied, committed or printed as WAD payloads.
  Window smoke is distinct from this visual observation.
- Regression/observed totals (actual executable lines and script checks):
  - no owner IWAD: actual all-suite aggregation **629 cases / 4,934 assertions /
    0 failures** (includes first ten M1/M2 335/1,848, fixed 43/318, geometry
    48/277+3/40, BSP 48/669+3/87, wall clipping 52/474+3/115, M2 synthetic
    35/221, M3-05 WP56/738 and WI3/147; optional I04 NOT RUN contributes 0).
    `scripts/test.ps1` **131/131 checks / exit 0**; browser-free smoke unchanged.
  - with owner IWAD (replace, not double-count M2 synthetic run): actual M2 owner
    mode **36/240** replaces synthetic 35/221; M3-01/M3-02/M3-03/M3-04/M3-05 I04
    actual 1/32, 1/29, 1/45, 1/117, 1/288; aggregate **635 cases / 5,464
    assertions / 0 failures**. `scripts/test.ps1 -IwadPath data/DOOM.WAD`
    **165/165 checks / exit 0**. M2 owner mode is now wired once into both scripts
    when a path is supplied; M3-05 build/test targets/sections are appended after
    all existing suites. Bash scripts add the same `--wall-projection-test`,
    `--wall-render-integration-test`, `--wall-render-iwad-test` targets and WI04
    optional branch.
  - Git Bash 5.2.37 `bash -n scripts/build.sh scripts/test.sh` returned **0/0**
    (Git Bash syntax only, not Linux compilation). Linux x64 executable/runtime
    **NOT RUN**; no Linux PB compiler/runtime host was verified.
  - Main `pbcompiler src/DoomPB.pb --check` and build exit 0; frames/CLI smoke
    remain green; `--version` `DoomPB 0.2.0` unchanged. No per-column heap
    growth/crash occurred in any observed M3-05 run.
- Documentation lookup: **Context7 USED** — real MCP `resolve-library-id`
  resolved `/websites/purebasic` (5,085 snippets, high reputation, benchmark
  78.42) and `query-docs` returned the official `Hex(Value.q [, Type])`/`RSet`
  leading-zero contract. The entry is not an exact pinned 6.41 version; installed
  `PureBasic 6.41` compiler syntax checks/probes and official local docs remained
  authoritative fallback. The pinned C source remained authoritative for Doom
  algorithms; Context7 was not used to override engine semantics. Unsupported
  guessed PB API `FrameBufferIsValid` was rejected by real compiler and replaced
  with field/Magic checks; uncertain `.Quad`/arithmetic assignments were resolved
  by compiler probes and the real build.
- Milestone/limits note: M3-05 completes the debug-color wall-only vertical
  projection/frame slice, not M3's textured-wall Definition of Done. Missing:
  texture columns/patches, COLORMAP/lights, masked midtextures, complete vanilla
  `drawseg_t`/segment records, visplanes/flats, sky, sprites, full world renderer,
  gameplay, UI/audio, saves/demos and Linux runtime. `v0.3.0` not prepared;
  version remains `0.2.0`; no tag/commit/push was created by this task.

## M3-06 — textured wall columns and vanilla COLORMAP lighting

Original upstream: Linux Doom 1.10 at pinned commit
`a77dfb96cb91780ca334d0d4cfd86957558007e0`. Consulted algorithms: `r_segs.c`
`R_StoreWallRange` (`rw_normalangle`, unclipped `rw_angle1`, `rw_distance`,
`rw_offset`, `rw_centerangle`, `textureoffset`, `curline->offset`, texturemid and
`ML_DONTPEGTOP`/`ML_DONTPEGBOTTOM`), `R_RenderSegLoop` (one texturecolumn per
screen X, independent middle/top/bottom clip/stepping, deferred
`maskedtexturecol`, `walllights` selection); `r_draw.c` `R_DrawColumn` (`frac`,
`fracstep`, inclusive `dc_yl..dc_yh`, `&127`, `dc_colormap` remap);
`r_data.c` `R_InitTextures`, `R_GetColumn`, `R_GenerateComposite` (mask/pixels,
`texturewidthmask`); `r_main.c` `R_ExecuteSetViewSize` `scalelight` table and
`R_SetupFrame` light fields; `r_main.h` `LIGHTLEVELS=16`,
`LIGHTSEGSHIFT=4`, `MAXLIGHTSCALE=48`, `LIGHTSCALESHIFT=12`, `NUMCOLORMAPS=32`,
`DISTMAP=2`; unchanged M3-04/M3-05 geometry stored in `WallSpanPlan`.

- Correspondence added in the working tree:
  - `src/Renderer/WallTextureMapping.pbi` — pure checked helpers
    `WallTextureWidthMaskChecked`, `WallTextureOffsetChecked`,
    `WallTextureColumnChecked`/`WallTextureColumnWrapChecked`,
    `WallTextureIscaleChecked`, `WallTextureFracChecked`/`WallTextureFracAdvance`,
    `WallTextureSourceRow128`/`WallTextureSourceRowBounded`,
    `WallTextureSampleChecked`, `WallTextureHeightFixedChecked`,
    `WallTextureMidOneSidedChecked`/`MidUpperChecked`/`MidLowerChecked`; no frame
    writes, cache ownership, lighting or WAD decoding.
  - `src/Renderer/WallTextureCache.pbi` — used-texture cache with unique entry per
    distinct visible painted-tier catalog index, embedded owned
    `TextureImage.TextureImage`, `WallTextureSpanPlan` numeric slots/heights/masks/
    pegging mids/raw offsets/center/light row, `WallTexturePlanSidedefChecked`,
    `WallTextureResolvedFieldChecked`, `WallTextureSpanPrepareChecked`, stats/reset.
  - `src/Renderer/WallLighting.pbi` — `WallScalelightTable` numeric 16×48 map-index
    table, `WallLightingValidateColormap`/`WallScalelightTableBuild`,
    `WallLightingLightNumChecked`, `WallLightingScaleIndexChecked`,
    `WallLightingTableMapIndexChecked`, `WallLightingWallTexelChecked`.
  - `src/Renderer/TexturedWallDraw.pbi` — `WallTextureDrawTally`,
    `WallTextureDrawColumn`/`TexturedWallDrawSpan` mirroring accepted M3-05
    `R_RenderSegLoop` clip/tier ordering but mapping composed texels through the
    light table.
  - `src/Renderer/TexturedRenderMain.pbi` — transactional
    `TexturedWallRenderFrame`, `TexturedWallRenderGetStats`/`GetHashText`/`GetPlan`/
    `GetTexturePlan`, `TexturedWallFrameByteAudit`, result reset/validation.
  - `src/DoomPB.pb` — opt-in `--iwad <path> --show-textured-walls <ExMy>` pipeline
    loads `COLORMAP`, composes used textures while WAD indices are valid, renders
    one static player-start frame and presents it at 3x; `--show-walls`,
    `--show-title`, map/lump/dump modes and exit codes remain unchanged; version
    `0.2.0`.
- Horizontal column mapping, widths and arithmetic:
  - `rw_offset` uses the original source branch, not M3-05's distance `abs` clamp:
    raw unsigned `rw_normalangle-rw_angle1`, `>ANG180 -> unsigned negate`,
    `>ANG90 -> ANG90`, `finesine[offsetangle>>ANGLETOFINESHIFT]`, signed 16.16
    `FixedMul(hyp,sineval)`, strict unsigned `<ANG180` negate, then separate
    signed-32 `SIDEDEFS.textureoffset` and `SEGS.offset` additions. Exact raw delta
    `$80000000` equals ANG180, clamps and takes the source negative-sign result
    (no `abs(INT32_MIN)` specialisation).
  - `rw_centerangle = ANG90 + viewangle - rw_normalangle` unsigned wrap;
    `texturecolumn = rw_offset - FixedMul(finetangent[(centerangle+xToView[x])>>
    ANGLETOFINESHIFT],rw_distance)`, then arithmetic `>>FRACBITS`.
  - vanilla `texturewidthmask = highest power of two not exceeding width − 1`
    (e.g. 64→64, 96→64, 128→128, 256→256), no generic `% Width`; raw signed
    texturecolumn wrapped with unsigned `&`, validated 0..Width−1; negative/out-of-
    domain raw columns and nonstandard dimensions checked.
  - signed-low32 helpers `WallFixedAddLow`/`WallFixedSubLow`/
    `WallFixedNegateLow`/`FixedWrap32Low` document C overflow sites; ordinary
    admitted values remain bit-for-bit source-exact. Scale 2 exact
    `dc_iscale=2,147,483,647` accepted as boundary; scale ≤1 (C would low-wrap
    `0xFFFFFFFF` to -1) rejected; production scale ≥256 makes quotient ≤
    16,777,215.
- Vertical mapping/pegging (re-checked against pinned `r_segs.c` before commit):
  - `dc_iscale = 0xFFFFFFFF / unsigned(rw_scale)` exact truncation;
    `frac = dc_texturemid + (dc_yl-centery)*dc_iscale` 16.16 low32 start and one
    advance per inclusive painted row.
  - one-sided middle (`WallTextureMidOneSidedChecked`):
    - with `ML_DONTPEGBOTTOM`: `vtop = frontSector.floorheight + textureheight`;
      `dc_texturemid = vtop - viewz` (bottom of texture at bottom);
    - without `ML_DONTPEGBOTTOM`: `dc_texturemid = worldtop =
      frontSector.ceilingheight - viewz` (top of texture at top; M3-05
      `WorldTopRaw`), never `floorheight + textureheight`;
    - both branches then `dc_texturemid += signed sidedef.rowoffset`.
  - two-sided upper (`WallTextureMidUpperChecked`):
    - with `ML_DONTPEGTOP`: `dc_texturemid = worldtop` (front ceiling offset,
      sky-hack-adjusted when both ceilings are `F_SKY1`);
    - without `ML_DONTPEGTOP`: `vtop = backSector.ceilingheight +
      textureheight`; `dc_texturemid = vtop - viewz` (bottom of texture at
      least back ceiling);
    - both branches then `dc_texturemid += signed sidedef.rowoffset`.
  - two-sided lower (`WallTextureMidLowerChecked`):
    - with `ML_DONTPEGBOTTOM`: `dc_texturemid = worldtop` (top of texture at
      top, same sky-hack-adjusted front worldtop);
    - without `ML_DONTPEGBOTTOM`: `dc_texturemid = worldlow =
      backSector.floorheight - viewz`;
    - both branches then `dc_texturemid += signed sidedef.rowoffset`.
  - `WorldTopRaw/WorldLowRaw` are the exact signed fixed `front ceiling-viewz`/
    `back floor-viewz` fields from M3-05; `BackCeilingFixed`/`FrontFloorFixed`
    are checked map-unit `<<16` conversions. WT31–WT33 exercise the one-sided
    default/`ML_DONTPEGBOTTOM` branches with distinct front ceiling/worldtop,
    floorheight, textureheight and nonzero positive/negative rowoffsets;
    WT34–WT35 exercise upper default/`ML_DONTPEGTOP` and lower default/
    `ML_DONTPEGBOTTOM` with distinct ceilings/floors and rowoffsets, all against
    independently derived `r_segs.c` formulas.
  - shared 320+320 `ceilingclip`/`floorclip` chronological across spans; exact
    `(topfrac+HEIGHTUNIT-1)>>12`, `bottomfrac>>12`, pixhigh/pixlow increments only
    in active two-sided branches; one-sided middle closes column to
    200/-1; mark-only branches keep portal background `0`; no planes/markfloor/
    markceiling/sky/sprites writes.
- Vanilla lighting:
  - `COLORMAP` gate at least 32×256 tables; more accepted, only map indexes 0..31
    referenced.
  - classic full-detail 320-column table: `startmap = ((15-i)*2)*32/16 =
    (15-i)*4`; `level = startmap - j*320/(320<<0)/2 = j/2` integer truncation,
    clamp 0..31; 16×48 numeric map indexes.
  - light row `lightnum=(frontlight>>4)+0`, source `v1.y==v2.y -> --` and
    `v1.x==v2.x -> ++`, clamp 0..15; scale index `rw_scale>>12`, `>=48 -> 47`;
    composed texel → `colormap[map][texel]`; palette index 255 remains opaque.
  - static `extralight=0`; nonzero argument rejected; dynamic sector flashes,
    `fixedcolormap`, gamma and RGB/bilinear shading deferred; no palette/texture
    mutation.
- Non-128 heights, transparency/mask holes and malformed resources:
  - ≥128 heights use exact source `(frac>>16)&127` (0..127); 128 exact vanilla,
    256/other taller read first 128 rows exactly as C's hard-coded `&127`.
  - <128 heights use deterministic bounded `row128 % Height` (0..Height−1).
    This is an explicit divergence: original single-patch/short-column
    `R_GetColumn` would read adjacent-column bytes (post header/pad or
    uninitialized composite) past the short column; DoomPB instead wraps and
    counts every such sampled row as `ShortHeightFallbacks`.
  - uncovered composed texels are reported mask=0/UncoveredTexel; opaque tiers use
    M2 composition's documented index-0/mask-0 policy routed through COLORMAP and
    counted; palette 0 remains an ordinary color; no silent palette replacement
    outside that policy; true translucent/masked overlays deferred.
  - malformed/noncanonical slot names, invalid embedded NUL, missing catalog or
    patch resources, mismatched masks/pixels, invalid dimensions/indexes fail
    with contextual diagnostics and transactional rollback, never OOB reads.
- Cache/resource lifetime:
  - only unique catalog textures referenced by visible supported tiers compose;
    repeated tier references reuse the entry and increment `ReusedReferences`.
  - side 0/1 of the span selects the matching SIDEDEF; fields 0=top, 1=bottom,
    2=middle; canonical `-`/all-NUL absent and original resolved catalog index-0
    NoTexture both absent; top/bottom requested only when M3-05 tier flag true and
    field present nonzero; one-sided middle only `MiddleTier`; any two-sided middle
    slot resolving nonzero is masked and detected/counted, never composed/painted.
  - composition only while WAD open and catalog resolved; each entry embeds and
    owns its `TextureImage`; `WallTextureCacheEntryReset` calls
    `TextureImageReset` exactly once; no shallow-copied owning structure or
    double-free; Build failure leaves empty reusable cache; no WAD/map/catalog
    pointer retained after composition.
  - caller must invalidate/re-resolve/rebuild cache across `WADClose`/reopen; no
    automatic stale-lump detection. Tests A→B→A and stale patch injection.
  - unique collection uses one bounded temp Long array; entries exact-sized;
    pixel+mask byte budget checked before compose; allocations counted; no WAD
    I/O, compose, allocation or retained raw pointer inside column/pixel loops;
    cache image pointer borrowed only at span start.
- Orchestration/ownership/hashes/modes:
  - M3-04 ordered occlusion-clipped `WallSpan` records remain sole authority; one
    legacy M3-05 plan and one textured plan per published span; no BSP re-walk,
    clip rewrite, sort/dedupe/skip.
  - private 64,000-byte background-cleared plane + one 16×48 light table + one
    2,560-byte clip; caller target byte-for-byte untouched until whole-frame
    success; failure frees private/cache/plans/light/clip and leaves target
    unchanged; success transfers plane and releases target like M3-05.
  - result owns numeric deep-copied plans/counters/hash only; no map/WAD/catalog/
    view/cache/table/texture/frame pointer retained; idempotent reset/repeat/reopen
    deterministic; no per-column heap growth.
  - hash canonical row-major FNV-1a64 over exactly 64,000 palette bytes, offset
    `-3750763034362895579`, prime `1099511628211`, 16 uppercase hex leading zeros;
    no GUI/RGBA/window bytes.
  - `--show-walls` M3-05 debug mode and fingerprints untouched; new
    `--show-textured-walls` exclusive with other inspection modes, distinct title,
    exit codes 0/1/2 preserved; no CLI conflict regression.
- Independent fixture/oracle:
  - `scripts/gen_wall_texture_golden.py` imports only the published independent
    geometry oracle and adds separate integer material/rw_offset/width-mask/
    iscale/frac/&127-safe-row/scalelight/COLORMAP formulas over entirely synthetic
    PARTA/PARTB/PARTUP/PARTLO/32-table resources; emits tracked
    `tests/fixtures/m3_wall_texture_golden.pbi` with TI01/TI02 full 64,000-byte
    frames, hashes, sample rows, independent M3-04 span fingerprints, span/62-field
    plan vectors, cache/type/counters.
    No commercial bytes, production renderer output or copyrighted pixels feed it.
    Actual double run byte-identical SHA256
    `5A8B9E76622BB828DD42EF1E789FB315E6AF1D4D1560FE9877C85D3137445CE3`, equal to
    the tracked fixture.
  - synthetic full-pipeline goldens: TI01 `119A71B79384D465`, TI02
    `F05D55B8FE8C07EB`; independent M3-04 span fingerprints TI01
    `3EE9969A4FF10052`, TI02 `2FAA660491199243`, asserted unchanged in order;
    TI01 cache composed 1/requested 1/reused 0/masked 0/short
    0/allocs 4, processed 205/texture columns 205/middle pixels 34,030; TI02
    composed 3/requested 7/reused 4/masked 2/short 2/allocs 8, processed 353/
    columns 353/middle 34,030/upper 2,073/lower 2,070/total 38,173, draw ranges 438
    /empty 30/clipped 238. Production exact fixture matches are asserted in TI01/
    TI02 including full frames.
  - `tests/unit/wall_texture_tests.pb` WT01–WT60 **60 cases / 545 assertions / 0
    failures**; `tests/integration/m3_wall_texture_tests.pb` TI01–TI03 **3 cases /
    116 assertions / 0 failures**; optional owner
    `m3_wall_texture_iwad_tests.pb` TI04 **1 case / 128 assertions / 0 failures**
    for E1M1/E1M2/E4M1. Support fixture
    `tests/integration/wall_texture_support.pbi` has optional
    `IncludeTextures`/`IncludeColormap` flags and default callers unchanged.
  - mask/uncovered/height-based counters are actual, not fabricated: owner E1M1
    spans 35/columns 1,080/middle 9,234/upper 2,071/lower 1,063/masked 0/short 2/
    fallbacks 1,932/uncovered 0/allocations 21/nonzero 12,275; E1M2
    54/1,422/12,311/400/1,647/0/1/218/0/29/14,305; E4M1
    69/836/26,349/2,047/253/0/0/0/0/15/27,987. OutOfFrameColumns=0 all maps.
- Owner TI04 hash/visual status:
  - full-plane new textured hashes repeat byte-identical and independently
    re-FNV'd in-harness and separate runs: E1M1 `183BA53FCECECBC8`, E1M2
    `835A0339A38B190E`, E4M1 `03B5C8CFA517FC7E`. They are **stable**, not frozen
    golden constants: harness prints `NOT LOCKED pending independent
    C-equivalent sampling`. Actual GUI PrintWindow visual review at 960×600
    observed credible texture bands/perspective/pegging and deferred black
    floors/sky; that satisfies visual/repeat evidence but not independent source
    sampling, so no hash lock was performed. Earlier stale pre-offset-fix visual
    hashes were discarded, never reported as goldens.
  - frozen M3-05 debug hashes preserved actual by legacy executable:
    E1M1 `4A923E4D357C7BD1`, E1M2 `0C9627E5C2FD8D35`, E4M1
    `9AEB8BDD16834359`; M3-04 pairs E1M1 `74B485154CE29B0B`/
    `7ADB45DBF2611B77`, E1M2 `8AC0627513C4B619`/`83CAB0E1049B850A`, E4M1
    `9FD0B15A0F33197E`/`CCAA2442EB270717` preserved. Owner IWAD size/MD5 unchanged.
- Regression/observed totals and gates (actual):
  - without owner IWAD **692 cases / 5,595 assertions / 0 failures**;
    `scripts/test.ps1` **148/148 checks / exit 0**.
  - with owner IWAD (M2 synthetic replaced once by owner 36/240; existing I04 plus
    TI04 added) **699 cases / 6,253 assertions / 0 failures**;
    `scripts/test.ps1 -IwadPath data/DOOM.WAD` **193/193 checks / exit 0**. Old
    baseline totals 629/4,934 and 635/5,464 remain documented references, not new
    totals.
  - main `pbcompiler src/DoomPB.pb --check` and build exit 0; each new harness
    check/build exit 0; actual CLI `--version` `DoomPB 0.2.0`, `--help`, missing
    WAD exit 1, bare `--show-textured-walls` exit 2, mode conflicts exit 2,
    `--map-info`/legacy preview checks green in scripts. GUI windows opened
    960×600, `WM_CLOSE` accepted, exit 0.
  - `scripts/build.sh`/`test.sh` actual Git Bash 5.2.37 `bash -n` **0/0**; Linux
    x64 compiler/runtime **NOT RUN**. CPU per-frame timing was not measured.
  - `git diff --check`/`--cached --check` clean; new tests/fixtures synthetic only;
    no commercial WAD/pixels/captures tracked; captures in ignored `build/`.
    Batches/tags/commits were not created; staged state disclosed separately.
- Documentation lookup: **Context7 USED** — real `resolve-library-id` for
  `PureBasic` returned `/websites/purebasic` (5,085 snippets, High reputation,
  benchmark 77.84) and real `query-docs` topic `AllocateMemory FreeMemory PeekA
  PokeA CopyMemory pointer memory access` returned official allocation/zero-fill,
  address-or-zero failure, `FreeMemory` ownership, `CopyMemory` non-overlap and
  byte-access contracts. The entry is not a pinned 6.41 version; installed
  `PureBasic 6.41` compiler `--check`/builds, official local documentation and
  disposable probes remained the API fallback. Earlier PB 6.41 probes rejected
  guessed nested-shift `Int()` syntax and untyped `<<=`/typed constants, resolved
  `.q` arithmetic temporaries and `CreateDirectory` numeric-success through
  `ExamineDirectory`. Pinned C remained authoritative for Doom semantics;
  Context7 did not override them. No WAD/pixels/private paths were sent.
- Milestone/limits note: M3-06 adds textured upper/lower/middle wall columns with
  vanilla static lighting in the wall-only frame, not M3 completion or M4. Still
  absent: two-sided masked midtexture back-to-front drawing (`maskedtexturecol`,
  drawseg order), planes/flats/ceilings/floors, sky, sprites, animations/translate/
  fuzz column variants, full vanilla `drawseg_t`, dynamic lighting/fixedcolormap,
  gameplay/UI/audio/saves/demos, Linux runtime and CPU timing. `v0.3.0` not
  prepared; version remains `0.2.0`; no tag/commit/push created.

## M3-07 - Windows end-to-end integration, acceptance and v0.3.0 preparation

- Scope and production changes:
  - No production renderer/decoder algorithm was rewritten or replaced. M3-07
    adds release test harnesses, script wiring, version expectations and scoped
    release documentation over the existing accepted M3 modules. The existing
    `--show-walls` M3-05 debug preview remains separate from
    `--show-textured-walls` M3-06 textured/COLORMAP preview.
  - Every WAD-backed read/composition occurs while the owning WAD directory is
    open. Frame publication happens only after full plan/cache/lighting/private-
    frame validation; any failure preserves the caller target bytes and leaves a
    reusable empty `TexturedWallRenderResult`/cache. A->B->A re-resolves patch WAD
    indexes rather than reusing stale catalog/cache entries.
- Original pinned source consulted (upstream `a77dfb96cb91780ca334d0d4cfd86957558007e0`):
  - `r_segs.c` `R_StoreWallRange`/`R_RenderSegLoop` for `rw_scale`/`dc_iscale`/
    texturecolumn/frac/pixhigh/pixlow and tier pegging assumptions;
  - `r_draw.c` `R_DrawColumn` for inclusive y/`frac` advance/source row/COLORMAP;
  - `r_data.c` `R_InitTextures`/`R_GetColumn`/`R_GenerateComposite`/`R_InitColormaps`
    for texture width mask, raw PATCH post composition and COLORMAP lifetime;
  - `r_main.c` `R_ScaleFromGlobalAngle` and classic view constants already under
    M3-05; `r_bsp.c` online occlusion assumptions already under M3-04.
  - No original C file/function name was invented; production signs/widths wrap/
    rounding orders preserved from prior M3 fixtures.
- Test-only independent owner oracles:
  - raw resolved `PATCH` composition follows vanilla 8-byte header/column table/
    posts (`topdelta`,`length`,`unused`,`pixels`,`unused`,`0xFF` terminator),
    placement order, transparency/clipping and `R_InitTextures` highest-power-of-
    two-not-exceeding-width minus-one mask. E1M1/E1M2 compare six bounded composed
    textures and E4M1 four: **0 pixel, mask, opaque-count and width-mask mismatch**.
  - raw owner `COLORMAP` bytes are compared table/texel exhaustively with the
    decoded `ColormapLookup` domain; actual tables and texels: **0 mismatch** for
    all three maps.
  - a safe first chronological one-sided middle span independently rebuilds
    scale/step interpolation, `xToViewAngle`, BAM centerangle fine tangent,
    signed/unsigned `rw_offset` -> texturecolumn/width mask, unsigned QPC-style
    `dc_iscale`, texturemid + centered y frac step, `(frac>>16)&127`, bounded
    <128 row fallback, original horizontal/vertical light correction and
    `scalelight` table index -> raw COLORMAP palette byte. E1M2/E4M1 matched one
    bounded sample with **0 mismatch**; E1M1 frame-pixel oracle is **NOT RUN**
    because the first span lacks a safe one-sided middle (reason 3).
  - This sampler does not reconstruct whole clipped-span chronology or a complete
    same-camera original-C wall-only image. That is explicitly **REFERENCE
    UNAVAILABLE**, not a PASS. Owner textured FNV observations
    E1M1/E1M2/E4M1 `183BA53FCECECBC8`/`835A0339A38B190E`/`03B5C8CFA517FC7E`
    stay **NOT LOCKED**; repeated PB builds, independent fresh-plane FNV and
    synthetic/Python fixtures are useful regression evidence only.
- Version/prepared release:
  - `#DoomPB_Version` was raised to `0.3.0` only after syntax/build, old full
    regressions, MR01-MR36/RI01-RI03, owner RI04, benchmark, CLI and Windows GUI
    gates passed. `#M3REL_ExpectedVersion`, MR02/MR36 expectations, M2 legacy CLI
    and scripts smoke expectations were updated together to `0.3.0`.
  - Post-bump build/test rerun after the version/script/doc edits passed in both
    modes: owner **239/239 script checks, 740/6,913/0 executable aggregate**;
    synthetic-only **175/175 script checks, 732/6,106/0 executable aggregate**;
    actual CLI `--version` then printed `DoomPB 0.3.0`, and GUI smoke/map-info/
    dump-info/lump-info/textured/debug modes remained green.
  - The prepared scope is a wall-only textured preview, not a playable engine or
    complete M3/M4 claim. Missing intentionally: planes/floors/ceilings/sky,
    sprites/weapons, two-sided masked midtexture back-to-front overlay,
    animation/translate/fuzz, gameplay/physics/thinkers, audio/MUS/saves/demos,
    PWAD overlays and verified Linux x64.
  - Historical M1/M2/M3 sections above remain accurate for their own release
    dates/working-tree states; they are not rewritten. Owner staging, commit and
    annotated `v0.3.0` tag were not performed by this agent.
- Actual Windows verification (PureBasic banner
  `PureBasic 6.41 (Windows - x64)`):
  - synthetic MR01-MR36 + RI01-RI03: **39/444/0, exit 0**; owner RI04:
    **1/149/0, exit 0**; no owner path: **0/0, NOT RUN, exit 0**; BEN01:
    **1/67/0, exit 0**.
  - owner IWAD 12,408,292 bytes/MD5 `c4fe9fd920207691a9f493668e0a2083` unchanged
    before/after; no payload/pixels/private resources committed or printed.
  - Windows GUI: TITLEPIC + debug/textured windows for E1M1/E1M2/E4M1 had exact
    960x600 client areas, nonblank `PrintWindow`-captured content, normal
    `WM_CLOSE` and exit 0. Captures ignored in `build/`; raw 320x200 indexed bytes
    vs 3x RGBA remain distinct test layers, so capture presence is not pixel
    identity.
  - BEN01 methodology and observed host timings:
    - verified Windows `kernel32.lib` `QueryPerformanceCounter`/
      `QueryPerformanceFrequency`, 10,000,000 ticks/s, reported resolution 1 us;
    - cold end-to-end synthetic TI02 preview 2 warmup + 11 measured, warm
      textured frame-only 20 + 100 measured, warm legacy debug 10 + 100 measured;
    - representative direct post-bump observed min/median/p95/mean us: cold
      `7910/8136/8297/8126` and `8461/8528/8682/8547`, warm textured
      `5899/6103/6287/6168` and `6422/6628/6758/6634`, warm debug
      `369/390/399/389` and `370/389/405/390`; timings vary per host/run and are
      not a Doom FPS claim beyond the wall-only synthetic preview;
    - allocations 13 = cache 8 + five frame resources, composed 3 unique textures,
      `CacheTempBytes`/plane/peak checked; per-column `TexturedWallDraw.pbi` source
      audit counts zero `AllocateMemory(`/`TextureCompose(`/`WADReadLump(`.
  - `scripts/build.ps1` `-Check`/main build/new M3-07 target builds all exit 0;
    post-bump owner `scripts/test.ps1` rerun **239/239 checks / exit 0**; synthetic-
    only rerun **175/175 checks / exit 0** after version/script/doc edits.
    `scripts/build.sh`/`test.sh` updated in parity but Linux did not run.
  - post-bump executable-level aggregate actual: synthetic **732 cases /
    6,106 assertions / 0 failures**; owner mode **740 cases / 6,913 assertions /
    0 failures** (M2 owner 36/240 replaces synthetic 35/221; optional harnesses
    count only when actually executed; no double count). All exits 0.
  - Linux x64: **NOT RUN**. The default Windows `bash.exe` resolved to a WSL stub
    that failed launching `/bin/bash` (`execvpe /bin/bash failed`). Actual Git
    Bash `5.2.37(1)-release (x86_64-pc-msys)` was used afterwards, and
    `bash -n scripts/build.sh`/`test.sh` both exited 0 — a syntax-only check, not
    Linux validation. No Linux PB 6.41 build/runtime was genuinely executed.
- Documentation lookup:
  - Context7 **USED** for `/websites/purebasic`; no pinned/local 6.41 version
    entry. Focused `query-docs` topics: `ElapsedMilliseconds()` and
    `Import`/`EndImport`; official PureBasic docs/installed 6.41 help and a
    disposable compiler probe were then used. Windows QPC `Import "kernel32.lib"`
    + `QueryPerformanceFrequency(*Frequency)`/`QueryPerformanceCounter(*Count)`/
    `EndImport` and `@value.q`/PokeQ/PeekQ syntax were verified by real compile
    and run, not inferred from another language. No WAD/pixels/private paths were
    sent to Context7. Pinned C remained authoritative for Doom formulas.

## M4-01 - online visplanes, real flats and deferred sky (partial M4)

- Scope and production architecture:
  - The existing M3-04 online near-to-far `WallVisibilityBuild` remains the sole
    BSP/seg producer. It now performs `R_Subsector`-style plane eligibility at
    subsector entry (`PlaneSubsectorPrepare` -> `R_FindPlane` per legal floor/
    ceiling), then for each emitted `ClipSpan` applies `R_CheckPlane` to merge a
    disjoint interval or split an overlapping used column into a copied plane,
    fills columns/bands via the pre-column clip snapshot, and records one
    caller-owned timeline visit. The legacy 6-argument build path and its frozen
    outputs remain intact; plane/timeline hooks are optional trailing arguments.
  - `WallTextureDraw` receives an optional coverage mask (0/1 per wall-painted
    pixel). Without it, old M3-06 bytes/hashes are unchanged; with it, plane
    drawing aborts on any attempted covered-wall pixel, and the combined
    orchestrator audits all 64,000 coverage bytes plus nonzero/zero totals.
  - Chronology is strictly: subsector -> `R_FindPlane`; emitted ClipSpan ->
    `R_CheckPlane`; inline `R_RenderSegLoop` markceiling/markfloor bands before clip mutation;
    complete textured wall pass; load only used non-sky flats while WAD open;
    then one post-wall `R_DrawPlanes` (`R_MakeSpans`, `R_MapPlane`, `R_DrawSpan`).
    A plane draw pixel that overlaps a coverage=1 wall cell is an explicit fatal
    failure, never a silent overwrite.
- Original pinned source consulted (upstream `a77dfb96cb91780ca334d0d4cfd86957558007e0`):
  - `r_plane.c`: `R_FindPlane` exact height/picnum/lightlevel scan and sky
    `height=0`/`lightlevel=0` normalization, `MAXVISPLANES` cap; `R_CheckPlane`
    old/new bound interpolation and split-start-first policy; inline `R_RenderSegLoop`
    `ceilingclip[x]+1`/`yl-1` and `yh+1`/`floorclip[x]-1` mark blocks; `R_DrawPlanes`
    sky skip, planeheight `abs(height-viewz)`, light row, `MAXLIGHTZ` clamp,
    span open/close calls; `R_DrawSpan` inclusive `[x1,x2]` stepping; plane
    basex/basey from finecosine/finesine and centerxfrac; `P_MapPlane`/yslope
    formula.
  - `r_draw.c`: `R_MakeSpans` column-adjacent top/bottom open/close branch order
    and `x-1`/`minx-1`/`maxx+1` sentinels; `R_MapPlane` row cache by planeheight,
    `FixedMul(planeheight, yslope[row])`, `distscale[x1]`, unsigned
    `(viewangle+xtoviewangle[x1])>>ANGLETOFINESHIFT`, cos/sine length products,
    x/y frac sign wrapping, `bspfake` viewx/viewy, `(distance>>LIGHTZSHIFT)`
    clamp 127, `zlight[lightnum][bin]`; `R_DrawSpan` spot
    `((yfrac>>10)&4032)+((xfrac>>16)&63)` and COLORMAP lookup;
    `R_ExecuteSetViewSize` distscale `FixedDiv(FRACUNIT, abs(finecosine[raw>>19]))`.
  - `r_sky.h`: `SKYFLATNAME "F_SKY1"`; `r_plane.c R_DrawPlanes` sky skip;
    `r_data.c R_FlatNumForName` namespace resolution underlying the existing M2
    flats API.
  - No C file/function/constant name was invented. `FRACBITS=16`,
    `FRACUNIT=65536`, `MAXVISPLANES=1024`, `LIGHTLEVELS=16`, `LIGHTZSHIFT=20`,
    `MAXLIGHTZ=128`, `SKYFLATNAME` are pinned from source/headers.
- Intentional differences from source Doom (documented, not approximate algorithm
  swaps):
  - Plane top/bottom boards are padded to 322 logical cells; top remains the
    source sentinel `0xFF`, but all bottom pad cells are pre-zeroed. Source
    `pl->bottom` span cells are uninitialized except where written; the zero pad
    is a safe deterministic test surface that never participates in a drawable
    band because every drawable top/bottom is finite (0..199) and sentinel/empty
    bands are rejected.
  - Historical M4-01 note, superseded by M4-03a: the first slice reused the
    pre-column `ceilingclip` snapshot for the lower-tier clamp. M4-03a now
    re-reads the live clip in dry/debug/textured paths, matching
    `R_RenderSegLoop`; frozen M4-01 frames were unchanged because their geometry
    does not exercise the crossed/closed-door clamp difference. Band
    top/bottom formulas otherwise follow the inline `R_RenderSegLoop` mark blocks exactly.
  - Signed negative `distance>>LIGHTZSHIFT` values adopt source unsigned
    clamp-127 behavior through explicit low-32 transport, instead of a native
    negative shift. The trace's start `XFrac`/`YFrac` fields record the
    `R_MapPlane` row coordinates before per-pixel stepping (corrected independent
    oracle semantics), while the frame still advances x/y per inclusive pixel.
  - `PlaneFlatCache` owns exactly one private 4,096-byte `FlatImage` per unique
    actually-used non-sky flat. Reset frees images once; an old image pointer is
    invalid after reset. No WAD read, `FlatLoad`, colormap decode or heap
    allocation occurs inside x/pixel loops. Failure paths release private plane/
    timeline/zlight/cache/frame/coverage owners and preserve caller target bytes.
  - A resolved flat index `0` is an ordinary flat key (never treated as sky);
    sky identity comes only from resolved `F_SKY1` index, `skyflatnum`. Visplane
    identity key remains `(height,picnum,lightlevel)`, sky normalized; splits copy
    the same key with start..stop bounds and zeroed row boards.
- Deterministic synthetic fixture/oracle:
  - `scripts/gen_plane_golden.py` is an integer-only independent oracle over
    pinned trig data, the M3-06 synthetic wall oracle and its own Find/Check/
    MakeSpans/MapPlane/zlight/spot formulas. It emits only original synthetic
    resources/frames: PI01 (T01 closed room) full 64,000 bytes/hash
    `59E2505D8A6CAD85`, PI02 (P02 portals/deferred sky) full bytes/hash
    `CE2C4D994F5EDF3A`, 64x64 flat spot cases, yslope 200 rows, distscale 320
    columns, 2,048 zlight levels, ten MapPlane samples, 14-field span records,
    sample rows and counters. Regeneration twice is byte-identical; tracked
    fixture SHA256 `7A6F111FDC45D5D4DBF2B08353992A8D873C0BEC37B6130E42E032492187791D`.
  - The oracle correction from two generator bugs was source-backed: finecosine
    is the sine table second-quarter alias without `FINEMASK` wrap
    (`sine[index+2048]`), and spot x/y shifts use `FRACBITS=16`, not `FRACUNIT`;
    a third correction records span-start x/y frac in the trace. PI frame hashes
    and every sample/counter stayed unchanged; production full-frame byte/hash
    comparisons confirm the corrected fixture.
- Actual Windows verification (PureBasic 6.41 Windows x64):
  - PL01-PL60: **60 cases / 211 assertions / 0 failures**, exit 0. PI01-PI03:
    **3 cases / 76 assertions / 0 failures**, exit 0; PI01/PI02 cover every
    64,000 frame byte, sample column x 200 rows, counters, coverage and all 14
    plane-span fields against the independent fixture; PI03 covers A->B->A flat
    lifecycle, repeat byte-stability, late 4,095-byte used-FLOOR1 rollback (target
    64,000 bytes preserved), short 16-table COLORMAP entry rejection, capacity-2
    span-trace late rollback, zero emitted WallSpans with valid subsector/plane
    context, and frozen synthetic M3-04/M3-06 hashes.
  - Optional PI04 owner: **1 case / 150 assertions / 0 failures**, exit 0; no
    path: **0 cases / 0 assertions / NOT RUN**, exit 0. Owner IWAD
    12,408,292 bytes/MD5 `c4fe9fd920207691a9f493668e0a2083` unchanged before/after.
    Per-map combined counters (NOT LOCKED hashes):
    E1M1 hash `B6C3BD9880758292`, spans 35, visplanes 22 (regular/sky/empty/
    populated 21/1/8/13), Find reuse/create/split 47/15/7, floor/ceiling
    vis/pixels 10/3/25695/25937, sky deferred 0/0, plane spans/pixels/opened/closed
    282/51632/282/282, row-cache 54/228, flat unique/loaded/count/alloc 4/4/4/5, wall px/coverage
    12368/12368, nonzero/zero 63907/93, allocations 38.
    E1M2 hash `D32BD22FF01A9BBB`, spans 54, visplanes 37 (37/0/19/18), Find 58/
    25/12, floor/ceiling 13/5/24660/24982, sky 0/0, plane spans/pixels/opened/closed
    418/49642/418/418, row-cache 208/210, flat 3/3/3/4, wall 14358/14358,
    nonzero/zero 63947/53,
    allocations 45.
    E4M1 hash `0AFA2E970F9C08C8`, spans 69, visplanes 28 (27/1/17/10), Find 62/
    17/11, floor/ceiling 7/3/22644/11516, sky deferred 71 bands/1191 pixels,
    plane spans/pixels/opened/closed 146/34160/146/146, row-cache 4/142,
    flat 4/4/4/5, wall 28649/28649,
    nonzero/zero 62147/1853, allocations 33.
    Frozen M3-04 span/counter and M3-05 debug fingerprints reproduced for all
    maps; historical M3-06 textured hashes
    `183BA53FCECECBC8`/`835A0339A38B190E`/`03B5C8CFA517FC7E` unchanged and
    reported NOT LOCKED. New owner combined hashes are NOT LOCKED pending an
    independent same-camera source image comparison (**REFERENCE UNAVAILABLE**).
  - All prior M1/M2/M3 tests and executable modes were rerun in the full scripts
    with and without owner IWAD; version remains `0.3.0`. Full Windows script
    totals: no-IWAD **211/211 checks**, owner-IWAD **291/291 checks**, both exit
    0; seven `--show-planes` CLI smoke cases (13 assertions) are included.
  - Real GUI `--show-planes` E1M1/E1M2/E4M1 windows were opened at a verified
    960x600 client area, captured with `PrintWindow` client-only into ignored
    temp PNGs, closed via WM_CLOSE and exited 0. Visual inspection shows real
    textured floor/ceiling flats, intact wall tiers and deferred black F_SKY1
    background through openings, without observed overwrite or stripe artifacts.
- Memory/performance and gaps:
  - Plane frame owns 3 bounded arrays (1,024 records <= 65,536 bytes, 2 x 322 x
    1,024 `.l` boards, private row-cache/tables); timeline owns visits/events;
    zlight owns one 16 x 128 numeric `.l` allocation; flat cache owns entries plus
    unique 4,096-byte images under 1,024-entry cap; span trace <= 262,144 records;
    combined metadata <= 67,108,864 bytes. No per-pixel allocations/WAD I/O.
  - Cold/warm plane timing was **NOT MEASURED** with an extended BEN01 QPC
    method; only allocation/ownership counters are reported. This is not a
    Doom FPS claim.
  - No sky pixel texture, sprites, masked midtexture back-to-front, animation,
    extralight/light animation, gameplay, saves/audio or Linux x64 runtime.
    Linux is **NOT RUN**; Git Bash `bash -n` only syntax-checks. Human plane/sky
    window visual inspection was RUN via the real 960x600 GUI capture below;
    no original-C full-image comparison was available (**REFERENCE UNAVAILABLE**).
  - Documentation lookup: Context7 **NOT NEEDED** for this slice (no new external
    library/CLI API); official PureBasic 6.41 compiler/direct probes and pinned C
    were used. No Context7 query is claimed, and no WAD/private data was sent.

## M4-02 - episode sky rendering (partial M4)

- Pinned source: `../doom-original/linuxdoom-1.10` at commit
  `a77dfb96cb91780ca334d0d4cfd86957558007e0`. Primary symbols consulted:
  - `r_sky.c`/`r_sky.h`: `R_InitSkyMap` sets `skytexturemid = 100*FRACUNIT`;
    `r_sky.h` defines `SKYFLATNAME "F_SKY1"` and `ANGLETOSKYSHIFT 22`. The
    pinned 1.10 source has no `R_DrawSkyBox` and no `SKYSTRETCH_HEIGHT`.
  - `r_plane.c`: `R_DrawPlanes` sky branch (`pl->picnum == skyflatnum`,
    `dc_iscale = pspriteiscale >> detailshift`, `dc_colormap = colormaps`,
    `dc_texturemid = skytexturemid`, `angle = (viewangle +
    xtoviewangle[x]) >> ANGLETOSKYSHIFT`, `dc_source = R_GetColumn(skytexture,
    angle)`); `R_DrawColumn` itself is in `r_draw.c`.
  - `g_game.c`/`r_data.c`: episode `skytexture` selection from `E1M1`-`E4M9`;
    `R_CheckTextureNumForName` skips the `"-"` marker and returns the first
    matching texture in TEXTURE1-then-TEXTURE2 order.
  - `w_wad.c`: 8-byte case-insensitive lump names; `W_CheckNumForName` scans
    backward from `numlumps`, so later lumps win (last-match). This applies to
    `SKY1`-`SKY4`, `TEXTURE1`/`TEXTURE2`, `PNAMES`, `COLORMAP` and patch lumps.
- Port mapping:
  - `src/Renderer/SkyMapping.pbi`: canonical episode/map parsing, `SKY1`-`SKY4`
    identity, unsigned 32-bit BAM addition, raw column `>> 22`, `sourceX =
    rawColumn & widthMask`, `skytexturemid + (y-100)*FRACUNIT`, `row128 =
    (frac >> 16) & 127`, width masks 255/511/63/0, and a bounded modulo fallback
    only for textures shorter than 128 rows. Invalid map/episode names never
    fall back to `SKY1`.
  - `src/Renderer/SkyTextureCache.pbi`: one owning composed `TextureImage` built
    through the existing `TextureCompose` path; reset/build-once ownership, no
    catalog or WAD pointer retained after load, allocation/composition counters.
  - `src/Renderer/SkyDraw.pbi`: marked-band scan and `SkyDrawPlane`; only
    non-sentinel columns inside each sky visplane's `MinX..MaxX` are drawn, with
    exact inclusive `top..bottom`, `COLORMAP[0]` regardless of sector light, and
    explicit wall/regular/sky coverage checks. Invalid bands fail; overlap/OOB
    attempts are counted and rejected.
  - `PlaneDraw.pbi`/`PlaneRenderMain.pbi`: the sky is drawn inside the unchanged
    creation-order `R_DrawPlanes` loop. Optional trailing `*Sky`/mask parameters
    keep all legacy callers/default output source-compatible. The episode texture
    is resolved/composed lazily only when `SkyFrameScanBands` finds a nonempty
    marked band, so indoor frames allocate no sky resource and stay byte-
    identical. The result exposes sky counters through `PlaneRenderGetSkyStats`
    and resets all owned masks/cache on success and failure.
- Deliberate differences / limits:
  - There is no sprite, masked midtexture, animation or gameplay layer; only the
    marked `F_SKY1` backdrop is rendered.
  - The pinned 1.10 source has no `R_DrawSkyBox` and no `SKYSTRETCH` option.
    This port implements the classic static 320x200 `R_DrawPlanes` sky formula
    with `R_InitSkyMap`'s `skytexturemid = 100*FRACUNIT`.
  - Sky pixels are selected by marked visplane bands, never by scanning for
    black palette pixels.
  - Textures shorter than 128 rows use a documented bounded modulo fallback and
    increment a per-sample counter instead of reading out of bounds. Normal
    Doom skies are at least 128 rows; this is a synthetic/malformed defense.
  - Mask-0 sky texels follow the existing composed-image policy (index 0 is
    sampled, never an automatic black/transparent cutout) and are counted as
    uncovered texels.
- Independent synthetic oracle:
  - `scripts/gen_sky_golden.py` reuses the published M4-01 scene/visibility/plane
    oracle and pinned trig, then applies its own exact `r_sky` formulas and a
    wholly original 512x128 sky texture `(x*7 + y*3 + 11) & 255` with synthetic
    `COLORMAP[0](p) = (p + 17) & 255`. It emits PI02 sky bands/pixels/masks,
    full-frame hash, all-sky frame/hash, 24 rotation samples and 12 band samples.
  - Tracked fixture `tests/fixtures/m4_sky_golden.pbi`: PI02 115 marked bands /
    5,980 sky pixels, layers wall/regular/sky/uncovered 38,173/15,825/5,980/4,022,
    frame hash `2F02C0C62419BD8E`, full-sky hash `4181FD4AA48052D5`; SHA256
    `6F3760A12A2EA97296C087DA0D9C7637555B8C0973CBF7A0C5038E21B9FC2FC8`,
    regeneration twice byte-identical.
- Actual Windows verification (PureBasic 6.41 Windows x64):
  - SK01-SK48: **48 cases / 349 assertions / 0 failures**, exit 0. Covers episode
    identity/rejection, BAM/raw-column boundaries, 256/512/96/1 width masks,
    every row's `row128`, height 128/256/short fallback, catalog index 0,
    duplicate first-match, missing visible texture, sparse/mask0 texels, map 0,
    coverage collision, split records, cache reset/idempotence, malformed patch
    rollback, A->B->A lifecycle, counters/budgets, all-sky oracle and legacy
    default preservation.
  - SI01-SI03: **3 cases / 140 assertions / 0 failures**, exit 0. SI01 indoor
    frame byte-identical with zero composition; SI02 every 64,000 byte, layer
    count, band/pixel/texel, rotation sample and palette-0 case against the
    independent fixture; SI03 A/B/A lifecycle, repeat determinism, malformed
    visible sky rollback preserving all target bytes, invalid band and explicit
    coverage diagnostics.
  - Optional SI04 owner: **1 case / 85 assertions / 0 failures**, exit 0; no path:
    0 cases / NOT RUN, exit 0. Owner IWAD 12,408,292 bytes/MD5
    `c4fe9fd920207691a9f493668e0a2083` unchanged before/after. E1M1/E1M2 have no
    visible marked bands: frames byte-identical to legacy `B6C3BD9880758292` /
    `D32BD22FF01A9BBB`, no composition. E4M1 selects SKY4 catalog index 242,
    256x128 mask 255, 71 marked/drawn bands, 1,191 marked/drawn pixels, layers
    wall/regular/sky/uncovered 28,649/34,160/1,191/0, 37 allocations; legacy
    `0AFA2E970F9C08C8`, sky `DF874858F45C8DCA` printed **NOT LOCKED**. Six
    independent raw `TEXTURE1`/`TEXTURE2`/`PNAMES`/patch-post/`COLORMAP[0]` texel
    samples match the rendered frame.
  - All prior M1/M2/M3/M4-01 tests and CLI modes were rerun with and without the
    owner IWAD; version remains `0.3.0`. Aggregate harness totals are **846 cases
    / 6,882 assertions / 0 failures** without an IWAD and **856 / 7,924 / 0** with
    the owner IWAD. Full Windows script totals: no-IWAD **247/247 checks**,
    owner-IWAD **334/334 checks**, both exit 0; CLI smoke includes seven
    `--show-sky` cases plus help coverage, and `--show-planes` output stayed
    unchanged.
  - Real GUI `--show-sky` E1M1/E1M2/E4M1 windows opened at a verified 960x600
    client area, captured with `PrintWindow` client-only into ignored build PNGs,
    closed via WM_CLOSE and exited 0. E1M1/E1M2 sky captures were pixel-identical
    to their legacy captures; E4M1 differed by exactly 10,719 scaled RGBA samples
    (1,191 frame pixels x 3x3) inside the marked sky band.
- Memory/performance and gaps:
  - Sky mode allocates one composed image pair (pixels + opacity mask), two
    64,000-byte coverage masks and no per-pixel/per-column heap block. Sky
    counters are plain result fields; WAD reads and composition happen before
    the draw loop.
  - No sky animation, sprites, masked midtexture, gameplay, audio or Linux x64
    runtime. Linux is **NOT RUN**; genuine Git Bash `bash -n scripts/build.sh
    scripts/test.sh` syntax checks passed on Windows, but that is not Linux
    compilation or runtime validation.
  - Documentation lookup: Context7 **USED** (`/websites/purebasic`; query on
    `PeekQ`/`PokeQ`/`FillMemory`/`Hex` and 6.41 availability). No 6.41-specific
    Context7 index was available, so official PureBasic 6.41 documentation,
    the installed compiler and disposable compile probes were used as fallback.
    No WAD/private data was sent.

## Compatibility conventions adopted so far

- WAD and other binary data will be read field by field with explicit
  little-endian helpers; PureBasic structures are never overlaid on untrusted
  file bytes.
- 32-bit game-format integers use `.l`; 64-bit bounds/intermediate calculations
  use `.q`; native addresses use `.i` or typed pointers.
- Fixed-point arithmetic stays 16.16 (`FRACBITS = 16`, `FRACUNIT = 65536`); it
  will not be replaced with floating point in gameplay code.
- Duplicate lump names keep the original ordering and last-match lookup rule;
  zero-length marker lumps are valid.

## M4-03a - renderer correctness and regression fixes

- Scope: corrective work on the existing M3/M4 pipeline. No new renderer feature,
  version bump, tag, sprite/PSprite/gameplay work or M4-04 start.
- Four confirmed defects (reproduced on the accepted M4-03 HEAD `92cf057` before
  edits):
  - **D1 E3M2 h0**: `PlaneFillSpan`/`PlaneMarkCeilingBand` rejected a
    source-legal offscreen `floorclip=-4`; `R_RenderSegLoop` computes
    `yh=bottomfrac>>12` without a lower bound, and `ceilingclip`/`floorclip` can
    be negative or >viewheight. Fix: a checked logical clip domain
    `-1048576..1048575` with all values outside drawable 0..199 treated as closed
    boundaries; source-legal offscreen ceiling/floor bands are suppressed and
    counted instead of fabricated or rejected. C `short` truncation is not
    emulated for out-of-domain inputs; visible row intersections are equivalent.
  - **D2/D3 E4M3 h0/$20000000 and D4 E4M8 $60000000**: closed-door spans have
    `markfloor=markceiling=true` and a source upper tier that can extend across
    the span's own marked opposite plane band. `R_DrawPlanes` runs after walls
    and owns those pixels. Fix: coverage codes 1 (ordinary wall), 2 (closed-door
    upper tier, may be overwritten only by a floor plane) and 3 (closed-door
    lower tier, only by a ceiling plane). Any other plane-over-wall overlap or
    cross-type overwrite remains fatal. Overwrites are counted in
    `WallSourceOverlaps`, clear wall ownership, and reconcile
    `wall-owned + source-overlaps = painted wall pixels`. No blanket allowance.
  - **E4M7 map load**: real Ultimate Doom sidedef 2 upper slot contains
    `'-', NUL, NUL, NUL, '?', 0x04, NUL, NUL`. Vanilla `R_TextureNumForName`
    treats a leading '-' as unused and ignores the remaining bytes. The validator
    now does the same; used-name validation is unchanged.
- Candidate A live-vs-stale clip chronology: `R_RenderSegLoop` reads the live
  `ceilingclip[rw_x]` for the lower-tier clamp after the upper/mark-only branch.
  `PlaneFillSpan`, `WallDrawSpan` and `TexturedWallDrawSpan` now re-read the live
  value after the top branch. Plane marks still use the pre-tier clip snapshot
  (source inline markceiling/markfloor blocks), and drawseg snapshots still copy the
  post-span clip. Frozen M3-05/M3-06/M4-01/M4-02/M4-03 fixtures and E1M1/E1M2/
  E4M1 owner hashes were reproduced unchanged; the change affects only scenes
  with crossed/closed-door tier geometry that the frozen fixtures do not contain.
- E1M6 masked clamp investigation: the default player-start heading
  (`0x40000000`) has 3 records/91 columns/2668 writes and 40 out-of-post samples.
  All 40 are the same class: texture 10, direct post 2, `topdelta=55`,
  `length=9`, `scale=40960`, `iscale=104857`, `texturemid=1507328`, row 120,
  `frac=-12`, signed pre-mask `-1`, masked `&127=127`, delta 118. The source
  `R_DrawColumn` would read 118 bytes beyond the 9-byte post (padding/subsequent
  header/payload). DoomPB retains the bounded clamp to the last payload byte and
  counts it; no padding/adjacent-memory behavior is claimed stable. Heading 0 has
  0 clamps. Independent raw PATCH replay reproduces 0/40 counts.
- Synthetic independent oracle: `scripts/gen_renderer_correctness_golden.py`
  imports the existing independent numeric generators, adds closed-door coverage
  codes and a source-ordered plane-overwrite model (default off for frozen
  fixtures), and emits RI01/RI02 full 64,000-byte hashes/counters plus RC column
  constants. Tracked fixture SHA256
  `DB9704A00BB2B16C91EC629DB1A7A65AC14C44FF996BE83AB7C62D2A0C937DF2`.
  RI01 `64DDA193ABCCBF25` with 1600 overlaps; RI02 `BAAD35488CBAB6FD` with 575
  overlaps; production matches the oracle with zero byte differences.
- Permanent sweep: `tests/integration/m4_renderer_sweep_iwad_tests.pb` renders
  E1M1..E4M9 x eight raw BAM headings (`0x00000000..0xE0000000`), sky and masked
  enabled, all 288 scenarios successful and deterministic. Local CSV/JSONL are
  written only under ignored `build/`; no pixels/payload are exported.
- Audit result: 8 accepted source overlaps = E4M3 h0 x87/y119-121
  (ds21/seg301/line692, front1/back35, closed-top, floor plane2 h64 flat46
  light144); E4M3 $20000000 x219-220/y119-120 (ds71/seg301/line692, front1/
  back35, plane5 h64 flat46 light144); E4M8 $60000000 x44/y109
  (ds40/seg185/line103, front28/back29, plane18 h16 flat24 light144).
  Each band is produced by the same span and overwritten later by
  `R_DrawPlanes`; ordinary/cross-type/unrelated cases remain rejected.
- Sweep clip stats: min=-4, max=200, 633,978 observations; maxima spans=210,
  visplanes=69, drawsegs=210, opening cells=1,763, drawseg bytes=33,844,
  masked cells=200, allocations=58; budgets 200,000 records, 64 MiB per
  records/openings/pending and 128 MiB combined are respected.
- GUI method: real Win32 `PrintWindow` capture of 960x600 client windows;
  full client-RGB vs software nearest-neighbour RGBA comparison **NOT RUN**.
- D1 root cause is the too-strict runtime clip-domain validation; PL24 merely
  froze the same wrong contract and was not the runtime cause.
  `R_MarkCeiling`/`R_MarkFloor` are conceptual inline blocks in
  `R_RenderSegLoop`, not separate pinned functions.
- Actual Windows x64 PureBasic 6.41: RC01-RC18 18/152/0; RI01-RI03 3/73/0;
  RR01-RR05 6/119/0; sweep 36 harness cases/293 assertions/288 scenarios.
  Executable aggregate 934/7,413/0 without IWAD and 987/8,986/0 with owner IWAD;
  scripts 298/298 and 404/404, both exit 0. Frozen fixtures and owner hashes
  preserved. Real GUI override views E3M2/E4M3/E4M8 and default E1M6 opened at
  960x600 and closed with exit 0.

## M4-03 - masked midtextures and drawsegs (partial M4)

Source correspondence (`linuxdoom-1.10` commit
`a77dfb96cb91780ca334d0d4cfd86957558007e0`):

- `r_defs.h drawseg_t` -> owned `DrawSegRecord` in `src/Renderer/DrawSegs.pbi`.
  One record is emitted per chronological `WallSpan` in inclusive `[FirstX,LastX]`
  order, never per linedef/subsector. Records store seg/linedef/side/sector
  identity, `scale1`/`scale2`/`scalestep`, `sIL_NONE/SIL_TOP/SIL_BOTTOM/SIL_BOTH`,
  `bsilheight`/`tsilheight` with the `MAXINT`/`MININT` sentinels, constant
  `screenheightarray`/`negonearray` clips versus exact post-wall
  `ceilingclip`/`floorclip` snapshots, and per-column masked `texturecolumn`.
- `r_segs.c R_StoreWallRange` -> `DrawSegFramePrepare`/`DrawSegCaptureBegin`/
  `DrawSegCaptureMaskedColumn`/`DrawSegCaptureFinalize`. Silhouette decisions use
  the same strict `>`/`<` comparisons and the independent closed-interval
  `backceiling <= frontfloor` / `backfloor >= frontceiling` overrides. Snapshots
  are copied after the complete span mutates the shared clip arrays. Masked spans
  force both silhouette bits in both tiers exactly as the source.
- `r_segs.c R_RenderSegLoop` masked column -> `TexturedWallDrawSpan` capture hook.
  Only masked records require a raw `texturecolumn`; non-masked spans remain
  byte-identical to M3-06.
- `r_segs.c R_RenderMaskedSegRange` -> `MaskedRenderSegRange`. Scale starts at
  `scale1 + (x1-ds.x1)*scalestep` and advances once per x even for consumed/empty
  columns; a captured column is drawn and consumed exactly once.
- `r_things.c R_DrawMaskedColumn` -> `MaskedDrawColumn`: `sprtopscreen =
  centeryfixed - FixedMul(texturemid,scale)`, per-post
  `topscreen = sprtopscreen + scale*topdelta`, `bottomscreen = topscreen +
  scale*length`, `dc_yl = (topscreen+FRACUNIT-1)>>FRACBITS`, `dc_yh =
  (bottomscreen-1)>>FRACBITS`, clip to `mfloorclip-1`/`mceilingclip+1`, then
  post-relative sampling. `COLORMAP[scalelight[lightnum][scaleindex]]` is reused.
- `r_main.c R_RenderPlayerView` order -> the masked overlay runs only after walls,
  flats and sky, sweeping drawsegs in reverse creation order. No distance sort or
  BSP rewalk is introduced.

Deliberate/safe differences:

- Overflow policy differs from pinned Linux Doom 1.10
  (`a77dfb96cb91780ca334d0d4cfd86957558007e0`): `MAXDRAWSEGS` is defined in
  `r_defs.h`, and `R_StoreWallRange` (`r_segs.c`) has an unconditional early
  `return` at `&drawsegs[MAXDRAWSEGS]`, skipping the remaining wall silently.
  `MAXOPENINGS` is defined in `r_plane.c`; it has no equivalent safe skip path -
  `R_DrawPlanes` only diagnoses an overflow via `I_Error` when `RANGECHECK` is
  enabled. DoomPB instead uses explicit, checked per-frame caps and rejects the
  whole frame transactionally; openings are owned arena offsets rather than
  pointers biased by `-x1`.
- Direct raw PATCH columns are used only when exactly one catalog patch covers a
  column and its resolved WAD lump index is nonzero. Multi-cover or zero-cover
  columns use safe `TextureCompose`-derived opaque runs; this is the documented
  fallback, not an approximation of the direct algorithm.
- Direct columns keep vanilla post-relative `&127` sampling with a bounded
  length clamp (the original could read padding/adjacent memory). Composed
  fallback runs use a documented linear run-relative row so long runs are not
  limited to 128 rows.
- Raw `texturecolumn` is stored as a full `Long` with a separate pending-state
  byte, so low16 `32767` does not collide with a consumed sentinel. Palette 0/255
  are ordinary opaque values; holes never read COLORMAP or write a substitute.
- Masked clip snapshots are copied into owned openings; they are never mutated by
  later walls. Fully clipped/empty columns are consumed without writes.

Verification evidence (Windows x64, PureBasic 6.41):

- DM01-DM64 64 cases/199 assertions/0 failures; DI01-DI03 3/104/0; owner DI04
  1/119/0. Synthetic M01 base/masked frames match the independent oracle
  byte-for-byte (`A367119377B8CED4`/`04DDDF91492F44A7`; fixture SHA256
  `FF5F8B01C6B0014D1B87B2BC35A333FBDA6075F2E5833BE5F53C733B29894DB5`).
- DI04 owner IWAD 12,408,292 bytes/MD5
  `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. E1M1/E1M2/E4M1 player
  starts see no masked pixels and equal their sky base hashes; bounded E1M6
  heading-0 view writes 18 cells/495 pixels, base wall/regular `440/55`, changed
  477, hash `78E1CD73E03B2045` **NOT LOCKED**. Real GUI `--show-masked` E1M6
  player start draws 3 records/91 columns/2,668 pixels, final hash
  `023A6F51F79CE722` **NOT LOCKED**.
- DI04 independent raw audit: the internal test-only probe captures all masked
  records/columns before the overlay sweep. E1M6 heading-0 has 18/18 direct
  columns (0 composite), and a from-scratch raw TEXTURE1/TEXTURE2/PATCH-post +
  raw COLORMAP replay matched 495 opaque texels, 189 transparent-hole bytes and
  36 clip-boundary texels with 0 mismatches. Out-of-post clamps 0, composite
  fallback columns/runs 0/0 for this bounded view. Probe snapshots have no CLI
  entry point.
- Executable harness aggregate: **913 cases / 7,185 assertions / 0 failures**
  without an IWAD and **924 cases / 8,346 assertions / 0 failures** with the
  owner IWAD; M2 owner `36/240` replaces synthetic `35/221` exactly once.
  `scripts/test.ps1`: **271/271** checks without an IWAD and **369/369** with it,
  both exit 0. New owner frame hashes stay **NOT LOCKED** pending an independent
  same-camera source comparison. Linux x64 remains **NOT RUN**. No commercial
  payload, pixels, coordinates or captures are stored.
- Documentation lookup for this increment: Context7 **NOT NEEDED**; no new
  external library/API was introduced, and uncertain PureBasic 6.41 constructs
  were adjudicated with the installed compiler and official help.

## M4-04 - static sprite rendering and occlusion (partial M4)

Pinned upstream `a77dfb96cb91780ca334d0d4cfd86957558007e0`; consulted
`r_things.c`, `r_defs.h`, `r_bsp.c`, `r_main.c`, `r_draw.c`, `r_segs.c`,
`p_mobj.c`, `p_maputl.c`, `p_setup.c`, `info.c`, `info.h`, `p_mobj.h`,
`p_pspr.h`, `m_fixed.c` and `tables.c`.

- `scripts/gen_thing_visual_defs.py` parses pinned info metadata without `eval`
  and emits 118 map-placeable rows (SHA256
  `62ed7b968f7ea6085f27f42e579ce02e39320ecb44ed1d1a9081786f400a4829`).
  Doomed-number lookup is source first-match; spawnstate/sprite/frame,
  FF_FULLBRIGHT, MF_SPAWNCEILING/NOSECTOR/SHADOW/TRANSLATION and fixed height are
  retained per row.
- Static policy: single-player Ultra-Violence (skill bit 4), multiplayer bit 16
  filtered, types 1..4/11 are starts, nonpositive types rejected, Doom II
  commercial-only types explicitly rejected, unknown eligible types are fatal.
  MF_NOSECTOR objects are admitted but never enter sector render lists.
  Subsector/sector resolution is a bounded `R_PointInSubsector`; floor Z is
  `floorheight`, ceiling spawn Z is `ceilingheight - mobjinfo.height`.
  Heading is `wrap32(ANG45 * C-trunc(angle/45))`.
- P_SetThingPosition head insertion means sector lists are traversed in reverse
  THINGS order. Sector visits come from the actual `WallPlaneTimeline` stream;
  sectors are deduplicated, including zero-wallspan visits.
- `R_ProjectSprite` keeps MINZ strict rejection, strict side cull, signed PATCH
  left/top offsets, width/height-derived x1/x2, rotation expression
  `(ang-thing.angle+9*(ANG45/2))>>29`, and the secondary flip slot. Sprite
  inverse scale is `FixedDiv(FRACUNIT,xscale)`, deliberately not wall inverse
  scale. Visible records are stable ascending-scale (far-to-near) with ties
  preserving projection order.
- Raw PATCH cache preserves original posts, ordering, zero-length posts and
  0xFF terminators. Column sampling has no width mask; an out-of-width texture
  column is a fatal diagnostic. Transparency is absent-post only; indices 0/255
  are opaque.
- `R_DrawSprite` uses independent top/bottom assigned bits rather than the C -2
  sentinel, because M4-03a admits logical clip row -2. First-writer reverse
  drawseg assignment is preserved. Missing active silhouette halves fail rather
  than being synthesized.
- Masked interleaving follows `R_DrawMasked`: sorted sprites first, immediate
  partial masked ranges behind sprites, then the remaining pending columns in
  reverse drawseg order. M4-03 pending consumption is reused; captured equals
  consumed and pending is zero. No z-buffer or global coverage skip exists.
- Lighting: sector row `clamp(lightlevel>>4,0,15)` with extralight 0; scale index
  `clamp(xscale>>12,0,47)`; FF_FULLBRIGHT selects COLORMAP map 0. MF_SHADOW takes
  precedence and uses the exact 50-entry `r_draw.c` offset table. Offsets are
  vertical ±320 rows, not horizontal. `fuzzpos` resets to 0 per static frame
  (documented preview divergence from the runtime global).
- Known deviations: sprite mode requires sky+masked; no PSprites, animation,
  translation tables, dynamic powers, gameplay, AI or collision. Synthetic
  scenes are test-only. Real owner hashes remain **NOT LOCKED** absent an
  independent same-camera original-C comparison. The legacy masked probe is not
  valid in sprite mode (rejected explicitly).
- Preserved M4-03a limitation: the closed-door plane-over-wall allowance is
  type-based (coverage codes 2/3) and does **not** universally prove that the
  plane and wall were produced by the same BSP/seg producer. The allowance is
  unchanged and not broadened; every other overlap remains fatal.

Verification evidence (Windows x64, PureBasic 6.41):

- SP01-SP64 64/145/0; SPI01-SPI04 4/43/0 with exact synthetic frames
  `DAA9296C4BC9900D`, `453E02792BD3AB25`, `B12F48BBCE2F7CF5`; SPI04 proves
  A-B-A lifecycle and transactional rollback at stages 1/2/4 (PlaneRenderFrame)
  and 3/5 (manual interleaved draw injection).
- SPR-I01-I05 5/231/0. E1M1 h0 `4DCEF7D4D43FA6D9`, E1M2 h0
  `C2EF9C98943B64AD`, E4M1 h0 `806703D9CC065C13`, E1M6 h0
  `D21BA719161143E1`, E1M6 default `CF4F8F77CE53618C`, E1M5 `$20000000`
  fuzz `A63D05744278A0F5`. The independent raw audit parses raw THINGS, the
  source-derived spawn state, raw `S_START` rotation/flip lumps, signed PATCH
  headers/posts and raw COLORMAP bytes, and recomputes camera projection from
  `viewx/viewy/viewz/viewangle`, `projection`, `centerx` and the raw thing
  coordinates. It checked 36 projections (E4M1 `$C0000000` 16, E1M1 `$60000000`
  17, E1M6 0 3) with five assertions each (scale, x1/x2, clip range, texturemid,
  rotation/flip/lump), and classified opaque 1,186, transparent PATCH holes 4,739,
  wall/drawseg-occluded 5,521, normal lighting 1,099, fullbright 87 and flipped 4
  texels. Example: E1M1 `$60000000` thing 102 type 9 `SPOS` rot 6/flip 1
  (`SPOSA4A6`), scale 14,039, x1..x2 68..76, texturemid 458,744; col 40 post 38
  row 162 src 32 COLORMAP[27] expected/actual 2/2; col 21 post 0 row 130 src 5
  expected/actual 8/8. E4M1 masked records 0 with 79 clipped posts separates wall
  clipping from PATCH holes; E1M6 has masked records 1 and 250 occluded texels.
- Spectre fuzz E1M5 `$20000000`: camera `-14,680,064,-40,894,464,2,686,976`,
  heading `$20000000`, 14 visible records, 2 Spectres, 11 fuzz writes, hash
  `A63D05744278A0F5`. Ordered writes start `(45,100,phase 0,+320,nb 7,map6 7)`,
  `(45,103,phase 1,-320,nb 6,map6 6)`, `(45,104,phase 2,+320,nb 5,map6 6)`,
  `(46,100,phase 3,-320,nb 6,map6 6)`; phase, ordered neighbour bytes and raw
  COLORMAP[6] all match an independent replay, and a repeat frame restarts at
  phase 0. The replay differs from the final frame only at 179 non-fuzz pixels
  written by other sprite/masked columns.
- E1M6 interleaving: heading 0 has 1 partial call/4 pending columns, 14 final
  columns, 4 skipped consumed columns, union 726, intersection 0, outside 0,
  changed 700; default (`$40000000`) has 1/10, 81 final, 10 skipped, union 2,758,
  intersection 0, outside 0, changed 2,715. All 13 sweep interleaving scenarios
  report `interleave_zero_columns=0`, i.e. real pending-column consumption.
- Full `PlaneRenderFrame` rollback on E1M6: injected stages 3 (after a partial
  masked draw) and 5 (after the final masked sweep) leave all 64,000 target bytes
  unchanged, `Result.Ready=0`, the probe/trace unpublished, all private sprite/
  masked/frame resources reset, and a following normal render reproduces the
  golden hash. Zero-visible E1M1 `$A0000000` sprite output equals the legacy
  `--show-masked` frame byte-for-byte.
- Separate sprite-enabled sweep: 288/288 unique scenarios, 36 cases/294
  assertions, 172 sprite, 42 fullbright, 4 fuzz, 15 masked, 13 interleaving,
  116 zero-visible and 2 clamp scenarios (sprite 2 samples at E3M6 `$40000000`;
  masked 40 samples at E1M6 default); maxima observed 439 objects, 74 visible,
  31 selected patches, 2,197 posts, 4,488 writes/union, 200 masked cells,
  158,237 work bytes, 107 allocations. These are observations, not caps.
- Aggregate executable results 1,002/7,601/0 without IWAD and 1,096/9,699/0 with
  it; `scripts/test.ps1` 329/329 and 455/455. Existing 288-scenario M4-03a sweep
  remains unchanged and passing. Owner IWAD size/MD5 unchanged. Real Windows
  `--show-sprites` GUI previews E1M1/E1M2/E4M1/E1M6/E1M5 opened at 960x600,
  were captured to ignored build PNGs, and closed with exit 0; GUI client RGB
  comparison and Linux x64 runtime remain NOT RUN.
- Provenance SHA256 (both generators and generated files regenerate
  byte-identically): `gen_thing_visual_defs.py`
  `E528286402A308DD456A87ACF072C6B2AFDD273C48346C5B98E9301C17C711EF`;
  `ThingVisualDefsData.pbi`
  `62ED7B968F7EA6085F27F42E579CE02E39320ECB44ED1D1A9081786F400A4829`;
  `gen_sprite_golden.py`
  `A6D2445305F9BCEE7BBDCF8772AE126979006BF5CA65705F095620551C209612`;
  `m4_sprite_golden.pbi`
  `1CEB47CA10E267392F6E15A80B68872B78CC43494D94DDC861AD8762326C9C12`.
- Documentation lookup: Context7 **NO MATCH** for PureBasic 6.41; official
  PureBasic 6.41 documentation, installed compiler probes, and the pinned C
  sources were used. No owner WAD or private data was sent externally.

## M4-05 - static player weapon PSprites (partial M4)

Pinned upstream `a77dfb96cb91780ca334d0d4cfd86957558007e0`; consulted
`p_pspr.h`, `p_pspr.c`, `d_items.c`, `d_items.h`, `doomdef.h`, `info.c`, `info.h`,
`r_things.c` (`R_DrawPSprite`, `R_DrawPlayerSprites`, `R_DrawMasked`,
`R_DrawVisSprite`, `R_DrawMaskedColumn`), `r_main.c` (`R_ExecuteSetViewSize`,
`R_SetupFrame`), `r_draw.c` and `m_fixed.c`.

- `scripts/gen_weapon_visual_defs.py` parses the actual C enums/initializers
  without `eval` and emits 9 weapon rows and 43 referenced non-null weapon states
  (967 source states are inspected for validation). Weapon ids follow
  `weapontype_t` order 0..8: fist, pistol, shotgun, chaingun, missile, plasma,
  bfg, chainsaw, supershotgun. `weaponinfo_t` ammo/up/down/ready/attack/flash
  state ids are retained; source `S_NULL=0` remains the C sentinel, while the
  internal DoomPB inactive sentinel is `-1`, so it cannot alias `SPR_TROO`.
  Non-null `statenum_t` ids are copied unchanged (e.g. S_PISTOL=10,
  S_PISTOLFLASH=17); no source state is renumbered. State rows
  retain numeric id, sprite enum/sprite four-byte name, raw frame
  (FF_FULLBRIGHT 0x8000 kept), masked frame index, tics and misc1/misc2.
  Row 8 is marked Doom II-only and is rejected before any catalog/PATCH/lookup in
  Ultimate Doom mode.
- Two ordered slots implement `ps_weapon=0`, `ps_flash=1`, `NUMPSPRITES=2`.
  Default public state is the settled pistol ready state with zero bob:
  `sx=FRACUNIT`, `sy=32*FRACUNIT`. `P_SetPsprite`, actions, tics, raise/lower,
  firing, ammo, inventory, switching and chase-zero-tic chains are not run.
- `R_DrawPSprite` correspondence: slot zero is selected regardless of camera
  angle; in the repository sprite API this is rotation 1. Flip uses
  `startfrac=width*FRACUNIT-1`, `xiscale=-pspriteiscale`, and the left-clip
  adjustment `xiscale*(x1-x1raw)`. Signed PATCH left/top offsets are applied with
  low-32 wrapping; `texturemid=(BASEYCENTER<<16)+FRACUNIT/2-(sy-topoffset<<16)`.
  `pspritescale=FRACUNIT*viewwidth/SCREENWIDTH` and
  `pspriteiscale=FRACUNIT*SCREENWIDTH/viewwidth` are set in
  `R_ExecuteSetViewSize` and are 65,536 for the canonical 320x200/detailshift=0
  view. `centerxfrac`/`centeryfrac` are also initialized there from
  `centerx=viewwidth/2` and `centery=viewheight/2`; `BASEYCENTER=100` is defined
  in `r_things.c`. No world `tz`, wall inverse scale, distance sort,
  sector filtering or drawseg clipping participates.
- Screen clipping is `mfloorclip=screenheightarray` (200) and
  `mceilingclip=negonearray` (-1), shared by both slots. Posts use the accepted
  M4-04 raw PATCH cache and `R_DrawMaskedColumn`/`R_DrawVisSprite` sampler:
  `(top+FRACUNIT-1)>>16`, `(bottom-1)>>16`, inclusive rows, `abs(xiscale)` row
  step, source `&127` sampling with the counted last-payload clamp, indices 0 and
  255 opaque, transparent holes preserve the lower layer.
- Lighting follows source precedence: invisibility `>4*32` or `&8` -> fuzz
  (COLORMAP map 6, exact 50-entry table, border rows 1..198, phase continued from
  the world sprite pass); else fixedcolormap (internal diagnostic maps 0..31,
  special inverse map 32+ deferred/rejected); else state FF_FULLBRIGHT -> map 0;
  else `clamp((camera_sector_light>>4)+extralight,0,15)` at scale index
  `MAXLIGHTSCALE-1=47`, independent of heading/wall orientation.
- Draw order is ps_weapon then ps_flash strictly after the sorted world sprites,
  all remaining masked ranges and their audit. World sprite/masked statistics and
  the pre-weapon hash are unchanged. Separate 0/1 weapon/flash masks, union,
  intersection, per-layer writes/unique/repeated, outside-union mismatches,
  changed bytes and base/final hashes are audited. Failure stages 6 (before
  overlay), 7 (after weapon writes), 8 (after flash writes) and 9 (after audit)
  leave the caller target untouched and reset private resources.
- Public CLI: `--show-weapon <ExMy> [--weapon <name>] [--weapon-flash]`.
  `--show-sprites` remains world-only. `missile`/`rocket` are aliases; unknown,
  empty, duplicate, supershotgun and fist/chainsaw flash requests are usage
  errors. The flash preview overlays the first source `flashstate` on the ready
  weapon as a clearly labeled diagnostic composite; it is not a firing tic and
  does not change extralight, ammo or actions.
- Deviations: no weapon animation, firing, actions, ammo, inventory, switching,
  HUD, sound or game loop. PSprites are static; real owner slot-zero sprites are
  unflipped, so real flip is NOT RUN while synthetic raw/striped patches cover it.
  The fixed-colormap and invisibility/fuzz branches are renderer-only diagnostic
  inputs, not in-game powers. The fuzz phase resets once per static frame and then
  continues through both slots. Owner PSprite hashes are observed **NOT LOCKED**
  because no independent same-camera original-C PSprite image was executed; the
  independent raw oracle in PWR04 uses raw WAD/PATCH/COLORMAP/projection code and
  a production world/masked base, not an original-C frame.

Verification evidence (Windows x64, PureBasic 6.41):

- PW01-PW56 56/260/0. Synthetic golden frames:
  weapon `6D2B15AF5CEBC595`, weapon+flash `B53067DB823CA809`, flipped
  `BC14B9C415EA9AAD`; weapon writes/unique 1,332; flash writes 1,225;
  intersection 1,085; union 1,472; total writes 2,557. The oracle also covers
  signed offsets, half-unit texturemid, width-1 inclusive x=160, x=319 right clip,
  x1raw=320 empty, off-left, fractional sx/sy, map 31/5/1/0 light rows, fixed/fuzz
  precedence, index 0/255 opacity, empty posts, side-view suppression and
  64,000-byte rollback/reuse.
- PIW01-PIW04 4/96/0. Exact independent overlays on production legacy
  world/masked frames, including all 64,000 bytes for one and two layers; flash
  after weapon; legacy/suppressed/offscreen parity; A-B-A with changed patch bytes
  and left offset at the same numeric PISGA0 lump index; stages 6-9 preserve the
  64,000-byte target pattern and leave `Result.Ready=0`.
- PWR01-PWR06 6/440/0 on owner IWAD 12,408,292 bytes/MD5
  `c4fe9fd920207691a9f493668e0a2083` read-only unchanged. E1M1 h0 base
  `4DCEF7D4D43FA6D9`, final `95115DE49A22EFE8`; E1M2 base
  `C2EF9C98943B64AD`, final `7044BCE0DF2515CE`; E4M1 base
  `806703D9CC065C13`, final `1D0C829948D841D2`; E1M6 base
  `D21BA719161143E1`, final `2EBABE3FA6C63836`; E1M1 `$A0000000` base
  `85A0106272895CA0`, final `9CD7B092A85A28E2`; E1M5 base
  `D75EB6D01D7FA5C0`, final `D5D418B77A7D1890`. All eight ready weapons and six
  flash previews were measured. E1M1 pistol ready state 10/S_PISTOL patch 1077,
  flash state 17/S_PISTOLFLASH patch 1082; pistol x1..x2 127..183, flash
  141..181, texturemid -2,457,600/163,840, map 1/0, sector 29 light 144. The raw
  oracle used 22 projections and 61,362 opaque samples across all eight ready
  weapons and six flash previews; pistol ready-only and pistol+flash matched all
  64,000 bytes, and bounded opaque/transparent and flash-hole samples were checked
  independently.
- PSprite-enabled owner sweep 36 harness cases/2,592 assertions over 288/288
  unique map/heading scenarios; base parity, repeated final hashes,
  heading-invariant geometry, camera sector/light, zero pending masked columns and
  union accounting all passed. 116 zero-visible-world scenarios still drew the
  pistol; per-scenario weapon writes min/max 2,084/2,084, aggregate 600,192
  writes across 288 scenarios (not a per-frame maximum), maximum selected PATCH
  count 1, 63 cache posts, 259,752 work bytes, 9 allocations, no overlay
  outside-union/mask errors.
- Aggregate executable results 1,062/7,957/0 without IWAD and 1,198/13,087/0 with
  it; `scripts/test.ps1` 352/352 and 486/486, both exit 0. Previous M1-M4-04
  fixtures/hashes and both earlier 288-scenario sweeps remain unchanged. Real
  Windows GUI E1M1/E1M2/E4M1/E1M6 and pistol/shotgun/plasma/rocket/flash views
  opened at 960x600, PrintWindow client captures were confined to the expected
  lower weapon/flash regions and closed by WM_CLOSE with exit 0. Full client RGB
  against an independently software-scaled frame and Linux x64 remain NOT RUN.
- Provenance SHA256 (all regenerate byte-identically):
  `gen_weapon_visual_defs.py`
  `3646B0DB0252E268CC340EE58A4C5CE4B618E05BDA6E538BF3C174E196D76E28`;
  `WeaponVisualDefsData.pbi`
  `89E731C7BF49BFBCC82421C77EA5CEA1A0D583D2792EF474480452BFCC16C0C6`;
  `gen_psprite_golden.py`
  `4BF1F68A413DEF4F783DCD47048BAF5D3AB6B12B474090893D54D2E0BCDF12C0`;
  `m4_psprite_golden.pbi`
  `40A7439D0448F04DD94885D54B2008485AC154D207A2EC3E6F9C38D7808E7143`.
- Documentation lookup: Context7 **USED** (`/websites/purebasic`) for Structure
  static-array and DataSection semantics; no 6.41-specific API uncertainty
  remained. Official PureBasic 6.41 documentation, the installed compiler and the
  pinned C sources were used for verification. No owner WAD or private data was
  sent externally.

## M4-06 - texture and flat picture animation (partial M4)

- Implemented only the global picture translation of pinned
  `p_spec.c` `P_InitPicAnims`/`P_UpdateSpecials`: `animdef_t animdefs[]` rows
  0..21, `MAXANIMS` 32, `anims[]`/`lastanim`, `texturetranslation[]`,
  `flattranslation[]`. Scrolling, linedef special 48, switches/buttons, dynamic
  lighting, sprite/PSprite animation and gameplay remain absent.
- Source order is preserved exactly: 9 flats (`NUKAGE1..3`, `FWATER1..4`,
  `SWATER1..4`, `LAVA1..4`, `BLOOD1..3`, `RROCK05..08`, `SLIME01..04`,
  `SLIME05..08`, `SLIME09..12`) then 13 textures (`BLODGR1..4`,
  `SLADRIP1..3`, `BLODRIP1..4`, `FIREWALA/FIREWALL`, `GSTFONT1..3`,
  `FIRELAV3/FIRELAVA`, `FIREMAG1..3`, `FIREBLU1..2`, `ROCKRED1..3`,
  `BFALL1..4`, `SFALL1..4`, `WFALL1..4`, `DBRAIN1..4`), all speed 8. The table is
  a checked literal with provenance in `src/Graphics/PicAnimDefs.pbi`; no
  generator is required for this finite list.
- Resolution follows the original: absent start means skip (even if the end
  exists); present start with a missing end is a diagnostic failure; a
  present-but-malformed start is never treated as skip; `numpics` must be at
  least 2. Active cycles are resolved once; every included catalog index is
  range-checked without decoding all images.
- Flat endpoint lookup reproduces vanilla `W_CheckNumForName` (global last match)
  followed by `R_FlatNumForName` subtraction of `firstflat`. The port additionally
  requires the absolute index to equal the current `F_START`/`F_END` catalog
  entry and the payload to be exactly 4096 bytes. A global match outside the flat
  namespace, a zero-length marker hole or a wrong-sized flat in an active cycle
  fails deterministically; it is never silently rebased to a local duplicate.
- Texture endpoints use the existing `TextureCatalogFindName` semantics (first
  definition in `TEXTURE1` then `TEXTURE2`, source order, no dedup/reorder) and
  may cross the set boundary. The NoTexture rule is preserved: catalog index 0 is
  treated as absent by wall resolution, so an active texture cycle containing
  index 0 is rejected instead of letting animation create/remove a wall tier.
  Flat index 0 is a valid flat and is not used as absence.
- Update formula is exactly the original, with the absolute index `i` and 64-bit
  `step+i`:
  `pic = basepic + ((leveltime / speed + i) % numpics)`.
  `i` is never replaced by `i-basepic`. At base 5/count 3/speed 8, explicit t=0
  maps 5->7, 6->5, 7->6; t=8/15 is 5->5, 6->6, 7->7; t=16/23 is 5->6, 6->7, 7->5;
  t=24 repeats t=0. At base 10/count 4, t=0 maps 10->12, 11->13, 12->10, 13->11.
  The period is `numpics*speed`; the owner global LCM is 96 for the 13 active
  cycles.
- `leveltime` is an explicit Doom tic value in 0..2147483647. There is no clock,
  no accumulation, no interpolation and no dependence on the previous frame.
  Every build constructs a fresh identity table and applies all active cycles in
  source order; overlapping ranges use last write and no recursive/chained
  translation. Disabled or absent config allocates nothing and does not scan
  animdefs. An enabled zero-active-cycle frame still builds identity tables.
- Renderer integration is material-only: raw map/sidedef/plane IDs, BSP
  visibility, clipping, silhouette heights, drawseg capture order, plane creation
  order, sky/sprite/PSprite resources and Spectre fuzz state are untouched.
  Wall and flat caches deduplicate by effective ID and compose only effective
  frames. Flats are translated immediately before the existing cache lookup, so
  `F_SKY1`/episode sky never goes through the regular flat translation.
- Pegging asymmetry is preserved explicitly. Opaque middle uses
  `textureheight[sidedef->midtexture]` and upper default uses
  `textureheight[sidedef->toptexture]` from the SOURCE definition even when the
  painted frame is translated; `ML_DONTPEGTOP`, lower default and lower
  `ML_DONTPEGBOTTOM` are unchanged. Masked middle follows
  `R_RenderMaskedSegRange` and uses the EFFECTIVE frame height for
  `ML_DONTPEGBOTTOM`, while default masked pegging is ceiling-based. Effective
  width/mask and short-height fallback are used for sampling; source height is
  retained only for the two opaque peg formulas and diagnostics.
- Masked partial/final interleaving keeps the accepted reverse drawseg order,
  pending-column consumption exactly once, frozen clip snapshots and effective
  material metadata. World sprites and PSprites are drawn after that interleaving
  exactly as before; their geometry, sorting, lighting and fuzz phase do not
  depend on animation time. A fuzz scenario may legitimately change final bytes
  outside the animated-material region because fuzz reads the previously built
  framebuffer; this is stated rather than claimed as a restricted diff.
- Transactionality: cycle resolution, effective cache composition, selected
  patch/flat load or late overlay failure leaves the caller target's 64,000 bytes
  unchanged, publishes `Ready=0`, and releases all private tables/caches. Reset is
  idempotent and a subsequent frame is byte-identical to the same phase rendered
  before the failure.
- CLI `--leveltime` is strict decimal (no sign, fraction, hex, whitespace, empty,
  junk or overflow), duplicate use is a usage error, and it is accepted only with
  `--show-textured-walls`, `--show-planes`, `--show-sky`, `--show-masked`,
  `--show-sprites` or `--show-weapon`. Omission preserves the exact legacy
  behaviour; explicit 0 evaluates the source formula.
- Independent synthetic evidence: AN01-AN56 (56/168/0) and ANI01-ANI04
  (4/224/0). Mapping goldens are generated by integer-only
  `scripts/gen_pic_animation_golden.py` (`fixture_sha256`
  `459436ab0b75b8cc2aec051b75aa51539898547d106e2520944551c28e7e3301`,
  `generator_sha256`
  `5ae086da8b62d13d1158d746ca4b2bafb7a00ff3095bc1cfb435b866c7a54688`).
  A second independent full-frame oracle,
  `scripts/gen_pic_animation_full_golden.py`, reuses only the published
  M3-06 wall, M4-01 plane, M4-02 sky and M4-03 masked reference formulas and
  adds its own literal 22-row table/formula. It generates exact 64,000-byte
  frames for identity, explicit t0 and t8 (hashes `170D4D7B546D4BB0`,
  `A848BD73DB415CC7`, `A9DBB2F15E06FC2C`; fixture SHA256
  `b0c0e1d713be4fcb9201e6b2af99156185572a40047e9754db4fe608a53d61cb`,
  generator SHA256
  `b98e36e90f6cd567489348def1997705bb94f103821d7ae088e842a54fbcfa98`);
  all 64,000 bytes match production for identity/t0/t8 and the t88 identity
  phase. The scene mirrors `animation_support.pbi`, so the dependency is the
  previously validated synthetic ANI geometry/resources, not DUT output.
  ANI02 has its own independent overlay oracle,
  `scripts/gen_pic_animation_overlay_golden.py` (fixture SHA256
  `466b3302f7c5475258abe941158bfb2ddf3ae1679cf31a859a133aee793e6c05`,
  generator SHA256
  `ee98c032470f7355c61168191f3e56397f1a2aeb3d0b1a0e5d7a5b90ebd03599`).
  It reuses the published wall/plane/sky/masked/sprite/PSprite Python formulas
  and the independent pre-masked base, then composes partial masked columns
  behind the world sprite, the sprite with drawseg clipping, the remaining
  masked columns in reverse drawseg order, and the pistol PSprite. Exact t0/t8
  hashes are `FA1E9E2C390BEEEF` / `E758AD772055DE51`; both 64,000-byte frames
  match production. Independent t0 facts: source DBRAIN1 17 -> effective
  DBRAIN2 18 (width 64/mask 63), t8 effective DBRAIN3 19 (height 96, width
  32/mask 31, source DBRAIN1 height 128). Both ANI02 masked linedefs have
  flags `$0004` (two-sided only), so **neither uses ML_DONTPEGBOTTOM (16)**;
  their `dc_texturemid` is ceiling-based and therefore independent of effective
  height: `min(front ceiling 128, back ceiling 96)*FRACUNIT - viewz
  41*FRACUNIT + rowoffset*FRACUNIT`. Near span 0 (rowoffset -3) has production
  and independently expected texturemid 3,407,872 in both phases; far span 1
  (rowoffset +2) has 3,735,552 in both phases. `MaskedShortHeight=1` at t8 is a
  diagnostic only, not a DONTPEGBOTTOM branch. The independent masked oracle's
  `masked_texturemid()` does use the effective `material["height"]` in its
  DONTPEGBOTTOM branch, but that branch is not taken by this scene. PATCH
  posts/holes are preserved; 170 world-sprite rows, 3,000 PSprite writes,
  10 partial and 515 final masked consumption columns, 40 sprite/masked
  intersection pixels at t0, 17,880 preserved non-sprite pixels, captured =
  consumed = 525, pending 0, and byte-identical repeats.
- Owner replay ANR01-ANR06 (6/675/0): independent raw directory/
  `TEXTURE1`/`TEXTURE2` audit resolved 13 cycles (9 texture, 4 flat, 9 skipped,
  LCM 96); every member matched at times 0,7,8,15,16,23,24,32,88 and
  2147483647. Positive visible animated floor was found over the 36x8 grid at
  E3M6 heading 0: raw LAVA4 index 76 maps to LAVA1 73 at t0 and LAVA2 74 at t8;
  plane 2 row 107, 13 independent raw flat+COLORMAP samples per phase all match.
  Positive visible animated wall at the same scene: lower tier, seg 810, linedef
  229, side 0, x=13, raw FIREBLU2 162 -> effective FIREBLU1 161 / FIREBLU2 162,
  128x128 mask 127, raw column 231/wrapped 103, row128 11, COLORMAP map level 11,
  independent raw PATCH composition expected/actual 183/183 and 188/188.
  No real animated masked middle was found in the audited E1M6/E3M6 views
  (BRNSMAL2 raw=effective), so owner animated masked materials are NOT RUN and
  synthetic ANI02 covers them. E1M6 masked interleaving, E1M1 pistol and E1M5
  fuzz views rendered with pending columns 0 and deterministic repeats.
  Owner frame hashes remain **NOT LOCKED** absent an independent same-camera
  original-C comparison.
- Animation-enabled owner sweep: 36 harness cases / 2,880 assertions over
  576/576 map/heading/tick tuples, 576 repeated renders byte-identical.
  Measured 64,000-byte frame comparison: table_changed_pairs 288,
  frame_changed_pairs 22, frame_identical_pairs 266, changed pixel
  min/max/total 1/11,536/56,350, no_visible_material_pairs 263,
  visible_no_diff_pairs 3, selected_no_diff_pairs 3 (the categories partition:
  263 + 22 + 3 = 288), visible flat pairs 22 (110,181 translated floor pixels
  summed over t0 and t8), visible middle/top/bottom/masked pairs 7/2/6/0,
  pending_bad 0. The earlier lower-tier 0 came from sampling visibility only at
  t8: E3M6 heading 0 has two translated lower tiers at t0 (FIREBLU2 -> FIREBLU1)
  and none at t8, so tier visibility is now taken over both phases. Cycle maxima
  are texture=9, flat=4, total=13; table 2,360 bytes, snapshot allocations 3,
  full-pipeline max allocations 170, masked+sprite/PSprite cache bytes 95,609.
  Clamped rows and out-of-post samples are published separately: masked 0/80,
  sprite 0/4, PSprite 0/0. The three previous sweeps remain untouched at
  288/288 each (864 legacy combinations; 1,440 total configurations).
- Known deviations/limits: explicit signed-32 tic domain; texture index 0 cycle
  rejection; strict flat size/namespace validation; bounded post clamp and
  closed-door overlap producer rules are inherited unchanged; **duplicate-name,
  producer-identity and type-based closed-door limitations are not broadened**.
  No real
  animated owner masked middle was found in the audited views; synthetic ANI02
  now independently and byte-exactly covers the world-sprite/PSprite overlay
  over an animated masked base. Full client RGB comparison, Linux x64 runtime
  and independent original-C animation frames remain NOT RUN. Owner frame
  hashes are observed regression anchors, not LOCKED. Synthetic ANI01/ANI02
  frames are independently generated and byte-exact. A bounded arbitrary
  camera-position search (sector centroid, floor+41, absolute headings) can hit
  the accepted signed-`$80000000` `R_ScaleFromGlobalAngle` rejection domain;
  such candidate views are rejected instead of rendered and remain an M4-07
  investigation item. Owner floor/wall positives use the normal player-start
  camera and are unaffected. Version stays `0.3.0`; no commit/tag added.
- Documentation lookup: Context7 **USED** (library id `/websites/purebasic`,
  current docs served because 6.41 is not separately indexed) for `Protected Dim`
  arrays, integer `%`/division and procedure-local declarations. Official
  PureBasic 6.41 documentation, installed local help and real `pbcompiler`
  probes confirmed `.q` division/modulo and the `Bool()` comparison requirement
  for procedure arguments. No WAD or private data was sent externally.

## M4-07 - renderer integration, correctness audit and prepared v0.4.0

- Scope: final static 320x200 software renderer preview (walls, planes/flats,
  episode sky, masked midtextures, world sprites/Spectre fuzz, settled PSprite
  weapon/flash and explicit picture translation). No M5 loop, runtime
  sprite/PSprite animation, gameplay, HUD, audio, fullscreen, Doom II or new
  WAD formats; M5 remains untouched.
- Signed-angle: original `R_ScaleFromGlobalAngle` assigns
  `ANG90 + (visangle-viewangle)` and `ANG90 + (visangle-rw_normalangle)` to
  signed `int` and indexes `finesine[angle >> ANGLETOFINESHIFT]`; a raw low32
  value `>= $80000000` yields a negative signed index, an out-of-table read in
  unmodified C. DoomPB keeps the explicit checked rejection in
  `WallSignedSineIndexChecked`/`WallScaleFromGlobalAngleChecked`, distinguishes
  anglea vs angleb diagnostics and leaves caller outputs unchanged; no masking,
  clamping or absolute-sine relaxation was added.
- Reproduction tuples (owner IWAD read-only; identical results reproduced on
  an isolated accepted M4-06 HEAD snapshot compiled from `git archive HEAD`):
  both cameras pass BSP leaf/sector verification (`WallPlayerSubsectorChecked`)
  and the room-height gate, are on the front side of every leaf SEG, and fail
  only the >=8 map-unit clearance policy as sub-unit grazing points beside
  two-sided portals. They fail transactionally (`Ready=0`, all 64,000 target
  bytes unchanged) with the raw angle and angleb named.
  - Case 1: E1M1 heading `$0`, fixed `(113246208,-203421696,-983040)`, map
    `(1728,-3103.96875)`, leaf 8 sector 1, floor -56/ceiling 216/height 272,
    `floor+41` viewZ -983040; span 1 kind=PASS `x1=160,x2=319`, seg 23 linedef
    161 segSide 1 frontSector 1/backSector 0, flags `$1C`
    (`ML_TWOSIDED`+`ML_DONTPEGTOP`+`ML_DONTPEGBOTTOM`, two-sided portal), v1=134
    `(1896,-3104)` v2=133 `(1672,-3104)`, raw seg angle 32768 ->
    segBam `$80000000`, normal `$C0000000`, reference v1 `$0`; angular offset
    mag `$40000000` clamped ANG90, distAngle `$0`, sine index 0 value 25,
    hyp 11010216 (`$A800A8`), wallDistance 4200 (`$1068`); point front of all 6
    leaf segs, min clearance 0.0312500000 map units to seg 23. Offending
    FirstX=160: xtoview `$0`, vis `$0`, anglea `$40000000`, angleb `$80000000`
    -> signed low32 -2147483648, arithmetic `>>19` index -4096. LastX=319 is
    safe (vis `$E0200000`, angleb `$60200000`, index 3076).
  - Case 2: E1M1 heading `$60000000`, fixed `(100795385,-218234766,-2555904)`,
    map `(1538.01551819,-3329.99826050)`, leaf 0 sector 0, floor -80/ceiling
    216/height 296, `floor+41` viewZ -2555904; span 1 kind=PASS `x1=0,x2=288`,
    seg 7 linedef 167 segSide 0 frontSector 0/backSector 1, flags `$1C`
    (two-sided portal), v1=139 `(1544,-3384)` v2=132 `(1520,-3168)`, raw seg
    angle 17538 -> segBam `$44820000`, normal `$84820000`, reference v1
    `$C47A5EC8`; mag `$3FF85EC8`, offset clamped `$3FF85EC8`, distAngle
    `$7A138`, sine index 0 value 25, hyp 3560627 (`$3654B3`), wallDistance 1358
    (`$54E`); point front of all 8 leaf segs, min clearance 0.0156153710 map
    units to seg 7. Offending LastX=288: xtoview `$E4800000`, vis `$44800000`,
    anglea `$24800000`, angleb `$FFFE0000` -> signed low32 -131072, index -1.
    FirstX=0 is safe (angleb `$3B860000`, index 1904).
  - Cause distinction: sub-unit clearance beside a two-sided portal plus
    fixed/BAM endpoint quantization places the endpoint ray's angleb on the
    signed-negative boundary (exactly `$80000000` or 1/4096-turn below 180
    degrees); original C would reference `finesine[-4096]` / `finesine[-1]`
    (undefined memory access), while the guarded port rejects before lookup.
    This is not proven solely from proximity: the exact totals above and the
    unchanged M4-06 baseline rejection establish the domain classification.
    Earlier bounded search found 3 grazing failures across tested positions; no
    masking, clamping or guard weakening was applied.
- Interior selection/sweep: `CameraSweepSelectMap` visits at most 64 leaves and
  64 lattice points per leaf (grid 16, max 4096 budget), requires BSP leaf
  verification, strictly front of every leaf SEG, >=8 map-unit clearance, >=56
  room height, checked `floor+41` fixed view Z, and prefers distinct
  sector/leaf/position. 36 maps selected 72 positions (every map obtained two
  slots; totals `budget_used=3967`, `valid_candidates=3170`,
  `rejected_tiny=65`, `rejected_not_leaf=518`, `rejected_not_interior=156`,
  `rejected_room=57`, `rejected_clearance=66`, `rejected_start=0`). 72x8
  headings (0..`$E0000000`) at explicit t=8 with sky+masked+sprites+pistol
  PSprite gave 576/576 successful renders, 576 byte-identical repeats, 747
  producer-verified overlaps across 3 scenarios (provenance enabled on all 576
  due to visible closed-door spans; 256,000-byte wall producer sidecar,
  bounded lazy 1,318,912-byte owner board), max spans/visplanes/drawsegs/masked
  cells 236/102/236/331, max allocations 218, max `SpriteWorkBytes` 172,792.
  Selection is performed entirely before rendering: each map's selection row is
  written to `m4_camera_sweep_selection.csv` before the heading loop, missing
  slots skip rendering rather than substituting camera data, and MRR02 plus
  MR4-07..12 verify identical selection tuples before/after failed and
  successful renders. The sweep is separate from the four legacy sweeps;
  combined 2016 successful configurations.
- Memory accounting scope (do not treat partial counters as total renderer
  memory): the 256,000-byte wall producer sidecar is `64,000 pixels * 4` bytes
  allocated per `PlaneRenderFrame`, published as `Result\ProvenanceBytes` with
  `ProvenanceAllocations=1`; the 1,318,912-byte owner board is the lazy
  `1024 visplanes * 322 padded columns * 4` bytes in `PlaneFrame\OwnerBytes`.
  The sweep's 172,792 is only the maximum per-scenario `Result\SpriteWorkBytes`
  (E4M3 pos0 h6), defined in source as THINGS work bytes + visible-set
  `TotalBytes` + sprite PATCH cache peak bytes; it excludes `PSpriteWorkBytes`,
  masked cache, drawsegs, plane tables/boards/owner board, overlays, provenance
  and process heap. Benchmark `WorkBytes` adds `SpriteWorkBytes` +
  `PSpriteWorkBytes` + `MaskedCachePeakBytes` + `SpriteCachePeakBytes` (about
  269,754 synthetic; 295,986-386,625 owner) but is still a partial component
  sum. Caller-owned `PlaneOverlapTrace` capacity 4096 allocates
  `4096*48=196,608` record bytes per `Begin` plus the structure; test-only
  `MaskedRenderProbe` allocates `MaskedRecords*SizeOf(MaskedProbeRecord)` and
  `MaskedCells*SizeOf(MaskedProbeColumn)` and is released by
  `MaskedRenderProbeRelease`; neither is part of `Result\WorkBytes`. No single
  production field tracks peak simultaneous live bytes; cumulative
  `Result\Allocations` and per-component peak counters are separate.
  Configured caps include owner bytes 1,318,912, masked cache 134,217,728,
  drawseg combined 134,217,728, sprite combined 134,217,728, renderer metadata
  67,108,864, overlap trace hard cap 262,144 records, and frame-out max
  67,108,864 bytes. Windows `GetProcessMemoryInfo` process-level evidence is
  separate: private bytes plateau about 38.7-38.75 MB across 15x100 frames,
  cleanup ~37.57 MB, peak private ~49.1 MB.
- Provenance cleanup/negative coverage: success frees `wallProducersMemory`
  and resets the plane frame/owner board; every failure path frees
  `wallProducersMemory` and calls idempotent `PlaneFrameReset` (owner board
  freed and `Owners/OwnerBytes/ProvenanceEnabled` cleared); MR4-18/19 verify
  reset twice and owner bytes zero. Negative tests cover unrelated same-type
  producer rejection (MR4-15/MRI02), merged visplane distinct per-column band
  ownership (MR4-17), split plane fragment ordinal overwrite and per-column
  retention (MR4-18), and per-emitted-fragment producer span identity rather
  than SEG id alone (MR4-18/MRR01 trace `WallSpanIndex == PlaneBandSpan`).
- Closed-door provenance: the M4-03a type-only allowance was replaced with
  producer identity. Each painted wall pixel records its chronological
  `WallSpan` index+1 in the 64,000-entry wall-producer sidecar; each plane band
  column records the pre-tier marking span index+1 in the lazily allocated
  owner board (`1024*322*4 = 1,318,912` bytes). A closed-door upper/floor
  (`ClosedTop` + floor) or lower/ceiling (`ClosedBottom` + ceiling) overlap is
  accepted only when both nonnegative producer ids match; ordinary wall, wrong
  tier, missing provenance or different producer fail closed with
  target/coverage/counters untouched. The diagnostic `PlaneOverlapTrace` is
  caller-owned, bounded (default test capacity 4096, hard cap 100,000), records
  x/y/span/plane/code/band and is checked against final wall plans. D1-D4
  legacy hashes are preserved: E3M2 h0 `466B9729EBBE2C09` (0 overlaps), E4M3 h0
  `D9C25DFF377662C1` (3), E4M3 `$20000000` `D5784B5BFA12FD46` (4), E4M8
  `$60000000` `B13C89D757E4552B` (1); every accepted record has wall span ==
  band owner span and the matching tier code. E4M7 continues to accept trailing
  `-`/unmaintained sidedef padding for 8 headings.
- Bounded out-of-post diagnostics: masked and world-sprite sampling keep the
  safe payload clamp (`min(row128,length-1)`) but now record up to 16 inline
  bounded samples per tally (no heap allocation) with x/y, material/vertex ids,
  row128/sample, frac, scale, COLORMAP indices, source/mapped byte and thing
  ordinal for sprites. Known E1M6 default 40 masked samples (h0 0) and E3M6
  `$40000000` 2 world-sprite samples retain exact counts with
  `ClampedRows`/`OutOfPostSamples` separate. The 16-record inline cap does not
  truncate the count: `OutOfPostSamples` increments for every clamp (E1M6
  default total 40, inline records 16), while MRR03 independently replays every
  masked column in a `MaskedRenderProbe` snapshot (all records/columns, capacity
  from the drawseg frame) with the accepted M4-03a raw PATCH post math and
  matches the total 40; MRR03 checks the retained 0..15 records and final
  pixels, accepted M4-03a RR05b performs the same full probe clamp count for
  heading `$40000000`, and accepted M4-03a DI04 independently replays raw
  direct columns at E1M6 heading 0. E1M6 default clamped rows are: y=120, post2 topDelta55 len9
  scale40960 iscale104857 texmid1507328 dcMid -2097152 frac -12 row128127
  payload index 8, source/mapped byte 2, mapIdx0/light14 (first 16 at x=229..239,
  249,267..270; total across all columns 40). E3M6 `$40000000` raw samples:
  patchWad 1784 `TRE1A0` 51x70, thingOrdinal 134, rot1/flip0/frame0,
  scale54615, xiscale=dcIscale=78640, texMid24, dcMid -786408,
  rowFrac -8, sourceFrac -1, row128127. Sample 0 x165/y110 col15 post0
  topDelta12 len3 cacheDataOff67 raw PATCH payload offset 373, bounded payload
  index2, srcByte6, COLORMAP[6][6]=6, expected=actual pixel 6. Sample 1
  x184/y110 col38 post0 topDelta12 len13 cacheDataOff1218 raw PATCH payload
  offset 1707, bounded payload index12, srcByte5, COLORMAP[6][5]=6,
  expected=actual pixel 6. The new interior sweep produced 3
  masked samples (E4M3 pos1 h0 x152 y42, h2 x288 y109, h6 x27 y115) and 8
  world-sprite samples (E1M8 pos0 h4 six, E1M9 pos1 h7 two), PSprite 0;
  ClampedRows remain 0. An independent raw-PATCH/COLORMAP audit parsed the
  lump/post streams and rebuilt initial row frac/row128/clamp/source/mapped
  byte and final pixel for all 11 samples with 0 failures (ignored build-only
  evidence). No out-of-payload read occurs.
- Fuzz/animation: 50-entry vertical-neighbour fuzz order, rows 1..198,
  COLORMAP[6], world phase 0 per static frame, and PSprite continuation from
  world fuzz count remain unchanged (E1M5 `$20000000`: 11 world writes, PSprite
  2037 writes phase 11->48; independent ordered replay verified the first 256
  PSprite writes with actual prior-frame neighbours). M4-06 animation semantics
  and fixtures remain unchanged; explicit t0 differs from identity; ANI02
  masked ceiling formula and separate effective-height DONTPEGBOTTOM delta
  -2097152 are covered by MR4-29.
- Headless `--frame-out <path>`: opt-in with any of the seven map renderer modes
  (`--show-walls`, `--show-textured-walls`, `--show-planes`, `--show-sky`,
  `--show-masked`, `--show-sprites`, `--show-weapon`), preserves
  `--weapon`/`--weapon-flash`/`--leveltime` eligibility, rejects metadata-only
  commands, `--show-title`, duplicates, empty/missing path and mode conflicts
  with exit 2. Destination is validated before rendering; on Windows the file
  is created directly with `CreateFileW(CREATE_NEW)` (no check-then-truncate
  race on the tested platform), writes exactly 64,000 raw row-major
  palette-index bytes with no header/palette/RGB/console text, prints the
  indexed FNV-1a64, never overwrites any existing file/directory/alias, never
  creates parent directories, and removes only its own file on partial write
  failure. It exits without opening a GUI. Non-Windows builds fail closed in
  both destination validation and writing with a clear diagnostic and never
  create/touch a file, because the portable PB file API lacks verified
  exclusive-create semantics and a check-then-create gate could race and
  overwrite; no Linux atomic/no-overwrite guarantee is claimed until native
  Linux exclusive-create verification. On Windows all seven modes were
  additionally verified on the final binary (exact 64,000 bytes and FNV match,
  path with spaces, existing-file/directory preservation, missing-parent/
  file-parent/unwritable-directory rejection, invalid render/option no-output,
  duplicate/missing/conflict options); OS-level partial-write fault injection
  was not triggered, but the Windows failure branches delete only the file
  created by this invocation.
- Presentation / absolute RGB: no change to `src/Graphics/Video.pbi` was
  needed. A real Windows GUI harness (ignored build helper) opened production
  `VideoShowFramebuffer` at 960x600 client and captured with both
  `PrintWindow(PW_CLIENTONLY)` and `BitBlt` client DC; expected RGB was
  computed independently in Python from the raw 64,000-byte indexed frame and
  raw `PLAYPAL` palette0 with exact 3x replication, never through production
  conversion. Seven cases (canonical asymmetric synthetic frame, E1M1 default
  weapon, E4M1 sky/weapon, E1M6 masked/sprite/weapon, E3M6 t=0, E3M6 t=8, E4M1
  pistol+flash) all matched with 0/576,000 RGB mismatches, 0 PrintWindow-vs-
  BitBlt pixel disagreements, 576,000 nonzero pixels, client 960x600,
  window/system DPI 96, awareness enum 0 (unaware), monitor scale 150%, PB
  image probe 960x600 format=32832 pitch=3840 reversedY=1 bytesPerPixel=4;
  closed via WM_CLOSE with exit 0. Expected RGB FNV hashes were
  `73208C78623E5DD0`, `672CD56200AF0B67`, `68646E0D8A405CC4`,
  `F8CD601D1F63D4C7`, `A98B18FBDEDC20E5`, `B8A8DCE9F4416CAD`,
  `C526C5E34264A4D5`. This resolves the earlier M3-05 GUI capture anomaly as a
  capture-path issue; indexed renderer bytes were unchanged.
- Lifetime/rollback: fixed a real success-path leak in `PlaneRenderFrame`
  where `spriteResult` was not reset when world sprites started
  (`SpriteRenderResultReset(@spriteResult)` added beside PSprite cleanup); a
  Windows private-bytes probe on the synthetic animation-support Variant 0
  scene (explicit t=8 full pipeline with sky+masked+sprites+PSprite, 20 warmups
  + 15x100 warm frames) now plateaus at ~38.75 MB private bytes during batches
  and drops to ~37.57 MB after cleanup (previous build grew ~730 KB/100
  frames), with 0 failed frames, 66 result allocations and 266,014 logical
  work bytes. MRI03 runs 100 alternating synthetic frames (identity/t0/t8/
  weapon/flash, Variant 2 with diagnostic flash patch) and 25 injected failures
  interleaved with recovery using the nonuniform pattern plus captured 64,000
  byte state checks; MRR05 runs 100 alternating owner frames over 4 maps/time/
  flash states and 9 failure injections against both a valid previous ready
  target and the nonuniform sentinel, with deterministic recovery. Forced
  stages 1..2 masked, 1..5 sprite, 6..9 PSprite (11 stages) and invalid
  animation snapshots preserve all 64,000 target bytes, publish no partial
  result, recover byte-identically, and caller trace/probe reset is idempotent.
  Different-data WAD A->B->A with same numeric IDs is exercised by the accepted
  M4 suites (e.g. ANI03, DI03, SI03, SPI04, PIW04, RI03, MR30); MRI03 reopens
  synthetic Variant 2 twice and MRR05 checkpoints the same owner IWAD
  close/reopen hash (only one legal owner IWAD supplied, so no owner A/B data
  swap was performed).
- Benchmark: native PB `BEN4-01` uses Windows QueryPerformanceCounter (verified
  10 MHz / 1 us), synthetic cold (2+11), warm (20+100) and separate 3x
  conversion (20+100), plus optional owner E1M1/E1M6/E3M6/E4M1 (3+20 each).
  Post-bump observed synthetic cold min/median/p95/mean
  15279/15685/16105/15678 us, warm 12908/13185/13716/13233 us, convert3x
  4113/4170/4231/4173 us; owner E1M1/E1M6/E3M6/E4M1 medians
  15041/15499/16384/15669 us (an earlier pre-bump run gave similar 15055/13110/
  4317 us and 14948/15416/16887/15418 us; host AMD64 Family 23 Model 113,
  Windows x64, PB 6.41); allocations 66 synthetic / 51..73 owner, work bytes
  ~269,754 synthetic / 295,986..386,625 owner. These are static render-only
  timings, not gameplay FPS or 35 Hz logic.
- Tests: MR4-01..MR4-40 (40 cases/504 assertions), MRI01..MRI04 synthetic
  integration (4/125), MRR01..MRR06 optional owner (6/245, no-arg NOT RUN 0/0
  exit 0), new 576-configuration interior sweep (36 harness cases/665
  assertions, optional owner no-arg NOT RUN exit 0), BEN4-01 (synthetic 1/14;
  owner 1/24). Script wiring added to both PowerShell and Bash build/test
  selectors and verified with Git Bash `-n` syntax checks (Git Bash is not
  Linux execution). Old four sweeps remain 288+288+288+576=1440 successful
  configurations; total 2016.
- Conditional reference/Linux: an isolated test-only original-C arithmetic
  harness compiled pinned `r_main.c`/`m_fixed.c`/`tables.c` with MinGW32 gcc
  13.2.0 using an ignored `values.h` shim and link stubs;
  `R_ScaleFromGlobalAngle` valid tuple produced `C_SCALE_VALID=113514
  HEX=0001BB6A`, matching the PB probe `PB_SCALE_VALID=113514 HEX=1BB6A`;
  FixedMul/FixedDiv probes matched (393216, saturation 2147483647, ordinary
  3276800). Full same-camera original-C owner frames remain **REFERENCE
  UNAVAILABLE** (`i_video.c` fails at `sys/ipc.h`; no X11/historical Linux
  ABI), so all owner frame hashes remain observed **NOT LOCKED**. Linux x64
  native runtime is **NOT RUN**: only the WSL docker-desktop host is present,
  no `pbcompiler` in PATH/containers, no packages or compiler downloads were
  performed.
- Documentation lookup: Context7 **USED** (library id `/websites/purebasic`;
  no 6.41-specific entry indexed, current docs served) for 2D drawing buffer
  APIs `CreateImage`, `ImageOutput`, `StartDrawing`, `DrawingBufferPixelFormat`,
  `DrawingBufferPitch`, `DrawingBuffer`, `Point`; uncertain behavior was
  verified with disposable PB 6.41 compiler probes. No WAD or private data was
  sent externally.

## M5-01 - clock-only loop, monotonic timer and deterministic tics

Baseline verified on `dev`: HEAD `85b3c7c36c061dfd7f5d0a689143e5c8549ef815`
matches peeled annotated tag `v0.4.0`; prior tag `v0.3.0^{commit}` remains
`da0a42b6fa0fb641b887070d8621ba94e0367ce5`; working tree/index had only the
preserved untracked task file before this slice; application version remains
`0.4.0`; no `git add`/commit/push/tag was performed. Pinned upstream
`../doom-original/linuxdoom-1.10` commit
`a77dfb96cb91780ca334d0d4cfd86957558007e0` verified locally. Owner IWAD used
read-only: 12,408,292 bytes MD5 `c4fe9fd920207691a9f493668e0a2083`.

Original C symbols consulted (pinned Linux Doom 1.10):

- `doomdef.h`: `TICRATE = 35` (the stale "1/70th second" comment near
  `i_system.c` is not the constant; no 70 Hz logic was implemented).
- `i_system.c`: `I_GetTime()` monotonic-style accumulation
  `(sec-basetime)*TICRATE + usec*TICRATE/1000000`. M5-01 intentionally replaces
  `gettimeofday` absolute phase with a modern monotonic QPC counter adapter.
- `d_main.c`: `D_DoomLoop`, `D_ProcessEvents`, `singletics` debug path
  (`I_StartTic`/`G_BuildTiccmd`/`M_Ticker`/`G_Ticker`/`gametic++`/`maketic++`)
  informs ordering only; no singletics loop or command producer is implemented.
- `d_net.c`: `NetUpdate`/`TryRunTics` time sampling, command availability and
  `gametic++` after `G_Ticker`. No networking, `ticdup`, backup ring or command
  producer; `maketic` deliberately deferred to M5-02.
- `d_ticcmd.h`: signed-intent `char forward/sidemove`, `short
  angleturn/consistancy`, `byte chatchar/buttons` documented for M5-02 only; no
  partial misleading `ticcmd_t` ABI added.
- `g_game.c`: `G_Ticker` pause/special toggle in `GS_LEVEL`, `paused`,
  `gametic`, `levelstarttic`, `G_InitNew`/level start resets.
- `p_tick.c`: `P_Ticker` returns immediately while `paused`; active path runs
  players/thinkers/specials/respawn conceptually then `leveltime++`. M5-01 runs
  no player/thinker/special/respawn work; only the clock/picture handoff and
  numeric increment are actually executed. Thinker sentinel/lazy deletion is
  deferred to M5-06.
- `p_setup.c`: `P_SetupLevel` initializes thinkers and resets `leveltime = 0`
  (M5-01 `GameClockLevelReset` models the numeric reset only).
- `p_spec.c`: `P_UpdateSpecials` global picture translation uses the current
  **pre-increment** `leveltime`:
  `pic = anim->basepic + ((leveltime/anim->speed + i) % anim->numpics)`.
  M5-01 records `PictureUpdateValid/Time = old leveltime` before incrementing;
  first active tic requests update at `t=0`, after 8 active tics latest update
  is `7`, after 9 it is `8`, paused outer tics freeze it. Explicit time zero is
  not identity (accepted M4-06 semantics); fresh/never-updated or reset level
  maps to disabled identity.

Implementation and intentional differences:

- `src/Platform/Timer.pbi` (Windows): `QueryPerformanceFrequency` once and
  `QueryPerformanceCounter` per sample through `kernel32.lib` `Import`; checked
  API success, frequency domain 1..10^12, nonnegative signed64 sample; no
  `GetTickCount`/`ElapsedMilliseconds` rollover wall clock, no float seconds and
  no hardcoded 10 MHz. Observed frequency on host 10,000,000 ticks/s; separate
  `TimerMeasureGranularity` measured observed positive spacing with bounded
  1 ms yields (~1.5-2.0 ms on observed host), not claimed as QPC resolution.
  Non-Windows: compile-safe fail-closed adapter with clear diagnostic; native
  `clock_gettime` linking was not verified and is **NOT RUN** (no wall-clock
  fallback, no native Linux claim).
- `src/Core/TickScheduler.pbi`: exact integer rational scheduler for arbitrary
  legal `R/F` (`1<=R<=1000`, `R<=F<=10^12`; production R=35 logic and separate
  R=60 presentation). Formula uses quotient/remainder decomposition:
  `whole=delta/F; rem=delta%F; u=phase+rem*R; rawDue=whole*R+u/F;
  newPhase=u%F`. Every multiply/add and cumulative counter
  raw/admitted/dropped/drop-events/pump is checked signed64 before the
  transactional commit; invalid/negative/backward samples and invalid
  rate/frequency/magic/null are rejected with state untouched. First sample
  sets baseline and zero due; zero delta emits nothing and preserves phase;
  exact boundary emits a tic. Logic catch-up cap is exactly 8 admitted tics per
  pump; `dropped = rawDue - admitted`, new phase retained only, no deferred
  whole-tic backlog; terminal target uses separate
  `TickPlanLimitPlan` `terminalUnused = admitted - executed`; normal/limited
  invariant `rawDue = executed + dropped + terminalUnused` (partial failure
  additionally tracks `unexecuted`, never retried or silently merged into
  drops). Explicit `TickSchedulerRebase` discards fractional phase/loading time
  and preserves cumulative accounting; backward samples do not auto-rebase.
  `TickSchedulerNextDueDelay` computes `ceil((F-phase)/R)` positive units;
  `TickSchedulerWaitMilliseconds` computes checked ceil ms clamped to a caller
  cap. Reset/reinit is idempotent.
- `src/Game/GameClock.pbi`: caller-owned validated `GameClock` with Magic/Ready,
  `GameTic.q`, `LevelTime.l`, `Paused.l`, `PictureUpdateValid.l`,
  `PictureUpdateTime.l`, `PausePendingParity.l`, `QuitPending.l`, separate
  lifetime active/paused and current-level active/paused counters, session and
  level identities. `GameClockStep` validates all invariants/overflows before
  commit; invalid request leaves every field including pending controls
  untouched. Pause requests flip pending parity; at an admitted outer tic the
  parity applies once before deciding active/paused. Paused outer tic increments
  `GameTic`/paused counters only; active tic sets picture valid/time to old
  `leveltime`, increments signed32 `leveltime` (rejects overflow past
  `2147483647` transactionally), active counters and `GameTic`. Quit pending
  returns `GAMECLOCK_StepQuit` with no mutation. Level reset clears `leveltime`,
  picture handoff, paused/pending parity and level counters, advances level
  identity and preserves `GameTic`/lifetime counters/session identity; full
  session reset clears all and advances session identity. `GameClockStateHash`
  hashes explicit little-endian 32/64-bit fields (never raw struct memory/
  padding/pointers/endian).
- `src/Game/PicAnimBridge.pbi`: `PicAnimBridgeConfigFromClock` /
  `PicAnimBridgeBuildFrame` call accepted M4-06 `PicAnimConfigInit` /
  `PicAnimFrameBuild`. Invalid picture state builds disabled identity with null
  catalogs (allocation-free); enabled uses pre-increment `PictureUpdateTime`.
  No texture/flat cache work or allocation happens in the production clock loop;
  synthetic TLI02 and owner TLR01-TLR02 exercise the handoff separately.
- `src/Game/GameLoop.pbi`: production orchestrator with injectable clock read,
  presentation observer, bounded event-pump and optional tick-trace procedure
  pointers; fake sources in tests use the same production seam. Per pump:
  bounded event pump (pause toggles/quit observed before tic admission) ->
  clock sample -> deterministic logic plan -> target-limited admitted tics ->
  independent 60 Hz presentation plan/at most one observer update per pump with
  coalesced opportunities -> bounded wait/yield. Headless production uses
  `Delay(1)` (<=1 ms request); GUI uses bounded `WaitWindowEvent(timeout)` via
  the pump; actual clock is always sampled after waiting (never estimates
  elapsed from `Delay`). Stop reasons are `TICK_LIMIT`, `USER_QUIT`, `ERROR`;
  failure reports stage, committed prefix, `unexecuted` and never claims
  whole-batch atomicity. Observer failure is terminal after committed tics and
  retains simulation state. Normal path has no heap allocation, string
  formatting, WAD read, floating point, threads or busy-spin.
- `src/Core/RunTicsParse.pbi` / `DoomPB.pb`: strict `--run-tics <1..3500>`
  decimal parser (unsigned digits only, leading zeros accepted, guard before
  multiply, rejects empty/sign/space/fraction/junk/zero/overflow/above max/
  duplicate/missing); optional `--tic-window` accepted once and only with
  `--run-tics`. Incompatible with `--iwad`, metadata/renderer modes,
  `--leveltime`, `--frame-out`, `--weapon`, `--weapon-flash`. Headless does not
  open GUI/WAD/framebuffer/world rendering and prints detailed fields plus one
  stable `Summary: mode=clock-only ...` line; version remains `DoomPB 0.4.0`.
- `src/Platform/TicWindow.pbi`: separate native 480x240 client diagnostic window,
  exact title `DoomPB 0.4.0 - M5-01 tic loop diagnostic`, TextGadget counters
  and Pause/Resume/Close ButtonGadgets. Pause/Resume are gated by effective
  paused state and become pending toggle requests applied at next admitted outer
  tic; Close/#PB_Event_CloseWindow stops before further tic admission. Event
  pump drains at most 64 events per pump and uses bounded timeout wait; observer
  updates at presentation cadence only (not per tic). Window closes
  automatically on target completion; idempotent cleanup on every path. Existing
  `src/Graphics/Video.pbi` and static renderer modules were not changed.

Verification (Windows x64, PureBasic 6.41, actual tools):

- Independent Python generator `scripts/gen_tic_scheduler_golden.py` (no
  production import, arbitrary-precision integer `divmod`, no float) emitted
  `tests/fixtures/m5_tic_scheduler_golden.pbi` 11 scenarios / 218 rows; two
  consecutive regenerations were byte-identical with fixture SHA256
  `00E5424981A6898A303F072603D1AC3EAF1D67CF5E7FB3DC2BF46056F8538B5C` and
  generator SHA256
  `D75B421B19DD7DAE6E5537C62305D11E0D9D73BDEF6AB0A307CE3B49870BD0D4`.
- TIC01-TIC48 unit suite: 48 cases / 379 assertions / 0 failures (all required
  behaviors including checked failures, fixture rows, schedules/trace and
  parser strictness). TLI01-TLI04 synthetic integration: 4 cases / 161
  assertions / 0 failures (real GameLoop schedules 30/60/144/240Hz and irregular
  10s, pause/resume oracle, M4 PicAnim bridge golden all phases/pause/reset/
  reopen, failure seams and 25-cycle recovery, fixture stall/drop/terminal/
  coalescing/large counters). Owner TLR01-TLR02: 2 cases / 44 assertions / 0
  failures (independent raw owner catalog audit 13 active cycles = 9 texture/4
  flat, 9 skipped, LCM 96; all active/nonactive mapping entries at
  0/7/8/15/16/23/24/95/96; pause hold/resume; 30/144Hz cadence equality; level
  reset/rebase identity; close/reopen; IWAD unchanged).
- Real headless QPC runs 35/35/70/70 repeats: exit 0, `TICK_LIMIT`, frequency
  10,000,000 ticks/s, exact `35/35/34` and `70/70/69`, `dropped=0`,
  `max_batch=1`, `terminal_unused=0`, `unexecuted=0`, elapsed >=
  `ceil(N*F/35)`, no WAD/GUI/file side effect. Strict CLI parser matrix exit 2;
  `--run-tics 0001` accepted 1/1/1/0.
- Real Windows diagnostic window automation (`Start-Process`, `MainWindowHandle`,
  `GetWindowText`/`GetClientRect`, `PostMessage BM_CLICK`/`WM_CLOSE`):
  480x240 client, exact title, visible changing counters; `--run-tics 70
  --tic-window` auto-completed exit 0 `TICK_LIMIT`; 350-tic Pause/Resume froze
  leveltime/picture for 15 paused outer tics while outer advanced, resumed and
  Close yielded exit 0 `USER_QUIT` active5/paused17/leveltime5/picture4; separate
  close-during-pause exit 0 `USER_QUIT` executed11/active3/paused8/picture2 with
  no forced tick jump. Evidence kept only under ignored `build/`.
- Full `scripts/test.ps1`: **531/531** checks without IWAD and **693/693** with
  owner IWAD, both exit 0. Aggregate executable results **1,219 cases / 9,532
  assertions / 0 failures** without IWAD and **1,441 / 19,181 / 0** with owner
  IWAD; 64 script-referenced executables, 21 optional owner-only modes. Prior
  five sweeps 288+288+288+576+576 = 2,016 configurations, frozen M1-M4 fixtures
  and hashes, signed-angle guards, bounded clamp counts, rollback/leak fix and
  static GUI smoke (`--show-weapon E1M1` and `--show-planes E1M1` at 960x600,
  WM_CLOSE exit 0) remained passing. `--version` stays `DoomPB 0.4.0`.
- `bash -n scripts/build.sh` and `bash -n scripts/test.sh` pass with Git Bash
  5.2; native Linux x64 compile/runtime remains **NOT RUN** (Git Bash is not a
  Linux runtime). Owner hashes remain NOT LOCKED as previously documented.
- Documentation lookup: Context7 **USED** (`/websites/purebasic`, current docs
  served because 6.41 is not separately indexed) for `WaitWindowEvent(timeout)`,
  window events/gadgets; official local PB 6.41 `APIFunctionListing.txt`, help
  installation and disposable PB 6.41 compiler probes (`QueryPerformance*`,
  `WaitWindowEvent`, prototypes/`CallFunctionFast`, `.q` division/modulo,
  `Data.q` hex literals) verified uncertain behavior. No WAD/private data sent.

## Handling of game data

No commercial IWAD/PWAD content, extracted graphics, sounds or music is stored in
this repository. `*.wad`, `*.WAD`, `local-data/` and `data/` are excluded by
`.gitignore`.
