; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-03 masked middle-texture source cache. Reproduces the two valid source
; representations used by Linux Doom 1.10 r_data.c R_GenerateLookup/R_GetColumn:
;
;   - direct raw PATCH column: exactly one catalog patch covers a texture column
;     horizontally and the resolved WAD lump index is > 0. The original
;     R_GetColumn returns the raw patch column; R_RenderMaskedSegRange subtracts
;     3 and treats the bytes as a post stream. <patch originy> is deliberately
;     NOT applied to the direct posts, matching pinned source behaviour.
;   - safe composed fallback: zero-cover, multi-cover (original composite block
;     is row-major and is NOT a valid post stream), and the resolved lump index
;     0 edge case (`collump > 0` fails). The existing M2 TextureCompose pixel +
;     opacity image is converted into bounded contiguous opaque runs per column.
;     This is a documented DoomPB extension, not byte-exact vanilla post
;     semantics for unsupported composite masked textures.
;
; Direct post parsing validates patch header dimensions, the column offset table,
; every post header, payload/padding/terminator and cumulative budgets. Post
; boundaries are preserved, including zero-length posts and adjacent posts.
; Payload bytes are copied into owned memory; no WAD/patch pointer is retained.
;
; Width masks use the existing WallTextureMapping R_InitTextures helper. Masked
; posts carry explicit topdelta/length and project those absolute rows; the
; opaque wall sampler's &127/modulo-height policy is not reused.
;
; Ownership/lifetime:
;   - one entry per distinct referenced catalog texture index, built once while
;     the resolved catalog's WAD is open;
;   - Reset frees every column/post/data allocation exactly once and is
;     idempotent; failed builds leave a valid empty reusable cache;
;   - no WAD read, patch parse, compose or allocation occurs in a draw loop;
;   - borrowed entry pointers returned by MaskedTextureCacheEntryPtr are valid
;     only until Reset/frame end and must never be copied or retained.
;
; Caps (checked in 64-bit arithmetic before allocation): 4096 unique textures,
; 16 MiB column descriptors, 1,000,000 posts, 32 MiB post records, 64 MiB copied
; payload and a 128 MiB combined cache cap.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_MASKEDTEXTURECACHE_PBI, #PB_Constant) = 0

#DOOMPB_MASKEDTEXTURECACHE_PBI = 1

XIncludeFile "../Core/Endian.pbi"
XIncludeFile "../Graphics/Texture.pbi"
XIncludeFile "../WAD/WAD.pbi"
XIncludeFile "WallTextureCache.pbi"

#MASKEDCACHE_Magic = $4D544331
#MASKEDCACHE_MaxUniqueTextures = 4096
#MASKEDCACHE_MaxDimension = #WALLTEX_MaxTextureDimension
#MASKEDCACHE_MaxColumnsBytes = 16777216
#MASKEDCACHE_MaxPosts = 1000000
#MASKEDCACHE_MaxPostsBytes = 33554432
#MASKEDCACHE_MaxDataBytes = 67108864
#MASKEDCACHE_MaxTotalBytes = 134217728
#MASKEDCACHE_MaxPostsPerColumn = 4096
#MASKEDCACHE_KindDirect = 1
#MASKEDCACHE_KindFallback = 2
#MASKEDCACHE_NoTexture = -1

Structure MaskedPost
  TopDelta.l
  Length.l
  DataOffset.l
EndStructure

Structure MaskedColumnSource
  Kind.l
  PostCount.l
  FirstPost.l
  DataOffset.l
EndStructure

Structure MaskedTextureEntry
  CatalogIndex.l
  Width.l
  Height.l
  WidthMask.l
  ShortHeight.l
  DirectColumns.l
  FallbackColumns.l
  DirectPosts.l
  FallbackRuns.l
  PostCount.l
  *Columns.MaskedColumnSource
  *Posts.MaskedPost
  *Data.Byte
  DataBytes.q
  Allocations.l
EndStructure

Structure MaskedTextureCache
  Magic.l
  Ready.l
  Count.l
  Capacity.l
  *Entries.MaskedTextureEntry
  RequestedReferences.l
  DirectTextures.l
  FallbackTextures.l
  DirectColumns.l
  FallbackColumns.l
  DirectPosts.l
  FallbackRuns.l
  ColumnBytes.q
  PostBytes.q
  DataBytes.q
  PeakBytes.q
  Allocations.l
  ; M4-06: masked references whose source frame differs from the effective one.
  TranslatedReferences.l
EndStructure

Global gMaskedTextureCache_LastError.s = ""

Procedure MaskedTextureCacheSetError(Message.s)
  gMaskedTextureCache_LastError = Message
EndProcedure

Procedure.s MaskedTextureCacheLastError()
  ProcedureReturn gMaskedTextureCache_LastError
EndProcedure

Procedure.i MaskedTextureCacheIsValid(*Cache.MaskedTextureCache)
  ProcedureReturn Bool(*Cache <> 0 And *Cache\Magic = #MASKEDCACHE_Magic)
EndProcedure

Procedure.i MaskedTextureCacheEntryReset(*Entry.MaskedTextureEntry)
  If *Entry = 0
    MaskedTextureCacheSetError("Masked texture entry pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Entry\Columns <> 0
    FreeMemory(*Entry\Columns)
  EndIf
  If *Entry\Posts <> 0
    FreeMemory(*Entry\Posts)
  EndIf
  If *Entry\Data <> 0
    FreeMemory(*Entry\Data)
  EndIf
  FillMemory(*Entry, Int(SizeOf(MaskedTextureEntry)), 0)
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; Idempotent empty reusable cache. Foreign Magic or inconsistent metadata is
; rejected rather than freed. Every entry allocation is released exactly once.
Procedure.i MaskedTextureCacheReset(*Cache.MaskedTextureCache)
  Protected entryIndex.i

  If *Cache = 0
    MaskedTextureCacheSetError("Masked texture cache pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Cache\Magic = #MASKEDCACHE_Magic
    If *Cache\Entries <> 0
      If *Cache\Count < 0 Or *Cache\Capacity < 0 Or
         *Cache\Count > *Cache\Capacity Or *Cache\Capacity > #MASKEDCACHE_MaxUniqueTextures
        MaskedTextureCacheSetError("Masked texture cache count/capacity metadata is inconsistent.")
        ProcedureReturn #False
      EndIf
      For entryIndex = 0 To *Cache\Capacity - 1
        If MaskedTextureCacheEntryReset(*Cache\Entries + Int(entryIndex) * SizeOf(MaskedTextureEntry)) = #False
          ProcedureReturn #False
        EndIf
      Next
      FreeMemory(*Cache\Entries)
      *Cache\Entries = 0
    EndIf
  ElseIf *Cache\Magic <> 0
    MaskedTextureCacheSetError("Masked texture cache has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Cache\Entries <> 0
    MaskedTextureCacheSetError("Masked texture cache has an unexplained entry pointer without a Magic value.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Cache, Int(SizeOf(MaskedTextureCache)), 0)
  *Cache\Magic = #MASKEDCACHE_Magic
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Raw PATCH column post parsing
; ---------------------------------------------------------------------------

Procedure.i MaskedReadI16Signed(*Data.Byte, Offset.q, *Value.Long)
  Protected raw.q

  If *Data = 0 Or *Value = 0
    ProcedureReturn #False
  EndIf
  raw = EndianReadU16LE(*Data, Int(Offset))
  If raw >= $8000
    raw = raw - $10000
  EndIf
  *Value\l = Int(raw)
  ProcedureReturn #True
EndProcedure

; Validates one raw patch column and either counts or copies its posts. When
; Dry<>0 nothing is written; otherwise Posts/Data are filled at the supplied
; cursors. Post topdelta is the vanilla absolute unsigned byte; length is the
; unsigned byte; payload is copied verbatim; zero-length posts are retained.
Procedure.i MaskedParseRawColumn(*Raw.Byte, Size.q, PatchWidth.l, SourceX.l,
                                 Dry.i, *Posts.MaskedPost, *PostCursor.Long,
                                 *Data.Byte, *DataCursor.Quad,
                                 *PostCount.Long, *DataBytes.Quad)
  Protected tableEnd.q
  Protected columnOffset.q
  Protected cursor.q
  Protected topDelta.l
  Protected length.l
  Protected postCount.l = 0
  Protected dataBytes.q = 0
  Protected byteIndex.l
  Protected localPost.l
  Protected payloadOffset.q
  Protected *post.MaskedPost

  MaskedTextureCacheSetError("")
  If *Raw = 0 Or Size.q < 8
    MaskedTextureCacheSetError("Masked raw PATCH payload is null or shorter than its header.")
    ProcedureReturn #False
  EndIf
  If PatchWidth <= 0 Or PatchWidth > #MASKEDCACHE_MaxDimension
    MaskedTextureCacheSetError("Masked raw PATCH width is outside 1.." + Str(#MASKEDCACHE_MaxDimension) + ".")
    ProcedureReturn #False
  EndIf
  If SourceX < 0 Or SourceX >= PatchWidth
    MaskedTextureCacheSetError("Masked raw PATCH source column is outside its width.")
    ProcedureReturn #False
  EndIf
  tableEnd.q = 8 + Int(PatchWidth) * 4
  If tableEnd.q > Size.q
    MaskedTextureCacheSetError("Masked raw PATCH column table is truncated.")
    ProcedureReturn #False
  EndIf
  columnOffset.q = EndianReadU32LE(*Raw, 8 + Int(SourceX) * 4)
  If columnOffset.q < tableEnd.q Or columnOffset.q >= Size.q
    MaskedTextureCacheSetError("Masked raw PATCH column offset is outside the validated payload.")
    ProcedureReturn #False
  EndIf

  cursor.q = columnOffset.q
  While cursor.q < Size.q
    topDelta = PeekA(*Raw + cursor.q)
    If topDelta = $FF
      If *PostCount <> 0
        *PostCount\l = postCount
      EndIf
      If *DataBytes <> 0
        *DataBytes\q = dataBytes
      EndIf
      gMaskedTextureCache_LastError = ""
      ProcedureReturn #True
    EndIf
    If cursor.q + 2 > Size.q
      MaskedTextureCacheSetError("Masked raw PATCH post header is truncated.")
      ProcedureReturn #False
    EndIf
    length = PeekA(*Raw + cursor.q + 1)
    payloadOffset.q = cursor.q + 3
    If payloadOffset.q + Int(length) + 1 > Size.q
      MaskedTextureCacheSetError("Masked raw PATCH post payload/padding is truncated.")
      ProcedureReturn #False
    EndIf
    If postCount >= #MASKEDCACHE_MaxPostsPerColumn
      MaskedTextureCacheSetError("Masked raw PATCH column has more posts than the checked per-column cap.")
      ProcedureReturn #False
    EndIf

    If Dry = 0
      localPost = *PostCursor\l
      If localPost < 0
        MaskedTextureCacheSetError("Masked raw PATCH post cursor is negative.")
        ProcedureReturn #False
      EndIf
      *post = *Posts + Int(localPost) * SizeOf(MaskedPost)
      *post\TopDelta = topDelta
      *post\Length = length
      *post\DataOffset = Int(*DataCursor\q)
      For byteIndex = 0 To Int(length) - 1
        PokeA(*Data + *DataCursor\q + Int(byteIndex),
              PeekA(*Raw + payloadOffset.q + Int(byteIndex)))
      Next
      *PostCursor\l = localPost + 1
      *DataCursor\q = *DataCursor\q + Int(length)
    EndIf
    postCount + 1
    dataBytes = dataBytes + Int(length)
    cursor.q = payloadOffset.q + Int(length) + 1
  Wend

  MaskedTextureCacheSetError("Masked raw PATCH column has no 0xFF terminator within the payload.")
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Safe composed-image fallback runs
; ---------------------------------------------------------------------------

; Converts one composed texture column into contiguous opaque runs. The
; row-major M2 image is authoritative for the fallback policy: mask=1 runs are
; copied, uncovered rows remain transparent, and absolute start rows are kept.
; Run boundaries are derived from opacity, never from an invented post header.
Procedure.i MaskedParseComposedColumn(*Image.TextureImage, Column.l,
                                      Dry.i, *Posts.MaskedPost, *PostCursor.Long,
                                      *Data.Byte, *DataCursor.Quad,
                                      *PostCount.Long, *DataBytes.Quad)
  Protected width.q
  Protected height.q
  Protected planeOffset.q
  Protected row.l
  Protected runStart.l
  Protected runLength.l
  Protected runs.l = 0
  Protected dataBytes.q = 0
  Protected opaque.i
  Protected localPost.l
  Protected byteIndex.l
  Protected *post.MaskedPost

  MaskedTextureCacheSetError("")
  If *Image = 0 Or *Image\Magic <> #TEXTURE_ImageMagic Or
     *Image\Width <= 0 Or *Image\Height <= 0 Or
     *Image\Pixels = 0 Or *Image\Mask = 0
    MaskedTextureCacheSetError("Masked composed fallback image is not initialized.")
    ProcedureReturn #False
  EndIf
  If Column < 0 Or Column >= *Image\Width
    MaskedTextureCacheSetError("Masked composed fallback column is outside the image width.")
    ProcedureReturn #False
  EndIf
  width.q = Int(*Image\Width)
  height.q = Int(*Image\Height)

  row = 0
  While row < height
    planeOffset.q = Int(row) * width + Int(Column)
    opaque = PeekA(*Image\Mask + planeOffset.q)
    If opaque <> 0 And opaque <> 1
      MaskedTextureCacheSetError("Masked composed fallback mask is not 0/1.")
      ProcedureReturn #False
    EndIf
    If opaque = 0
      row + 1
      Continue
    EndIf
    runStart = row
    While row < height
      planeOffset.q = Int(row) * width + Int(Column)
      opaque = PeekA(*Image\Mask + planeOffset.q)
      If opaque <> 0 And opaque <> 1
        MaskedTextureCacheSetError("Masked composed fallback mask is not 0/1.")
        ProcedureReturn #False
      EndIf
      If opaque = 0
        Break
      EndIf
      row + 1
    Wend
    runLength = row - runStart
    If runs >= #MASKEDCACHE_MaxPostsPerColumn
      MaskedTextureCacheSetError("Masked composed fallback column has more runs than the checked cap.")
      ProcedureReturn #False
    EndIf
    If Dry = 0
      localPost = *PostCursor\l
      *post = *Posts + Int(localPost) * SizeOf(MaskedPost)
      *post\TopDelta = runStart
      *post\Length = runLength
      *post\DataOffset = Int(*DataCursor\q)
      For byteIndex = 0 To runLength - 1
        planeOffset.q = Int(runStart + byteIndex) * width + Int(Column)
        PokeA(*Data + *DataCursor\q + Int(byteIndex),
              PeekA(*Image\Pixels + planeOffset.q))
      Next
      *PostCursor\l = localPost + 1
      *DataCursor\q = *DataCursor\q + Int(runLength)
    EndIf
    runs + 1
    dataBytes = dataBytes + Int(runLength)
  Wend

  If *PostCount <> 0
    *PostCount\l = runs
  EndIf
  If *DataBytes <> 0
    *DataBytes\q = dataBytes
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Per-texture entry build
; ---------------------------------------------------------------------------

Procedure.i MaskedTextureCacheBuildEntry(*Textures.TextureCatalog,
                                         CatalogIndex.l,
                                         *Entry.MaskedTextureEntry)
  Protected width.l = 0
  Protected height.l = 0
  Protected patchCount.l = 0
  Protected widthMask.l = 0
  Protected patchIndex.l
  Protected originX.l = 0
  Protected originY.l = 0
  Protected pnameIndex.l = 0
  Protected stepDir.l = 0
  Protected colorMap.l = 0
  Protected resolvedLump.i
  Protected lumpSize.q
  Protected patchWidth.l = 0
  Protected patchHeight.l = 0
  Protected columnX.l
  Protected x1.l
  Protected x2.l
  Protected coverCount.l = 0
  Protected coverPatch.l = -1
  Protected *coverCounts.Long = 0
  Protected *coverPatches.Long = 0
  Protected *patchPtrs.Quad = 0
  Protected *patchSizes.Long = 0
  Protected *patchWidths.Long = 0
  Protected patchPtrMemory.i = 0
  Protected patchSizeMemory.i = 0
  Protected patchWidthMemory.i = 0
  Protected *raw.Byte = 0
  Protected image.TextureImage
  Protected imageStarted.i = #False
  Protected columnsBytes.q
  Protected postCountTotal.l = 0
  Protected dataBytesTotal.q = 0
  Protected postsBytes.q = 0
  Protected postCursor.l = 0
  Protected dataCursor.q = 0
  Protected expectedPostCount.l = 0
  Protected expectedDataBytes.q = 0
  Protected columnPostCount.l = 0
  Protected columnDataBytes.q = 0
  Protected source.MaskedColumnSource
  Protected directColumns.l = 0
  Protected fallbackColumns.l = 0
  Protected directPosts.l = 0
  Protected fallbackRuns.l = 0
  Protected allocated.l = 0
  Protected failureText.s = ""

  MaskedTextureCacheSetError("")
  If *Entry = 0 Or *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    MaskedTextureCacheSetError("Masked texture entry build: catalog/entry is not initialized.")
    ProcedureReturn #False
  EndIf
  If CatalogIndex < 0 Or CatalogIndex >= TextureCatalogCount(*Textures)
    MaskedTextureCacheSetError("Masked texture entry catalog index is out of range.")
    ProcedureReturn #False
  EndIf
  If MaskedTextureCacheEntryReset(*Entry) = #False
    ProcedureReturn #False
  EndIf
  If TextureCatalogGetProperties(*Textures, Int(CatalogIndex), @width, @height,
                                 0, 0, @patchCount, 0) = #False
    failureText = "Masked texture entry cannot read properties: " + TextureDefsLastError()
    Goto MaskedEntryFailure
  EndIf
  If width <= 0 Or width > #MASKEDCACHE_MaxDimension Or
     height <= 0 Or height > #MASKEDCACHE_MaxDimension
    failureText = "Masked texture entry dimensions are invalid."
    Goto MaskedEntryFailure
  EndIf
  If patchCount < 0 Or patchCount > #TEXTURE_MaxPatchesPerTexture
    failureText = "Masked texture entry patch count is invalid."
    Goto MaskedEntryFailure
  EndIf
  If WallTextureWidthMaskChecked(width, @widthMask) = #False
    failureText = "Masked texture entry width-mask generation failed: " + WallTextureMappingLastError()
    Goto MaskedEntryFailure
  EndIf

  *Entry\CatalogIndex = CatalogIndex
  *Entry\Width = width
  *Entry\Height = height
  *Entry\WidthMask = widthMask
  *Entry\ShortHeight = Bool(height < #WALLTEX_ExactSourceRows)

  columnsBytes.q = Int(width) * SizeOf(MaskedColumnSource)
  If columnsBytes.q <= 0 Or columnsBytes.q > #MASKEDCACHE_MaxColumnsBytes
    failureText = "Masked texture entry column descriptor bytes exceed the checked budget."
    Goto MaskedEntryFailure
  EndIf
  *Entry\Columns = AllocateMemory(columnsBytes.q)
  If *Entry\Columns = 0
    failureText = "Out of memory for masked texture column descriptors."
    Goto MaskedEntryFailure
  EndIf
  FillMemory(*Entry\Columns, Int(columnsBytes.q), 0)
  allocated + 1

  *coverCounts = AllocateMemory(Int(width) * SizeOf(Long))
  *coverPatches = AllocateMemory(Int(width) * SizeOf(Long))
  patchPtrMemory = AllocateMemory(Int(patchCount + 1) * SizeOf(Quad))
  patchSizeMemory = AllocateMemory(Int(patchCount + 1) * SizeOf(Long))
  patchWidthMemory = AllocateMemory(Int(patchCount + 1) * SizeOf(Long))
  If *coverCounts = 0 Or *coverPatches = 0 Or patchPtrMemory = 0 Or
     patchSizeMemory = 0 Or patchWidthMemory = 0
    failureText = "Out of memory for masked texture patch-coverage scratch arrays."
    Goto MaskedEntryFailure
  EndIf
  FillMemory(*coverCounts, Int(width) * SizeOf(Long), 0)
  FillMemory(*coverPatches, Int(width) * SizeOf(Long), 0)
  FillMemory(patchPtrMemory, Int(patchCount + 1) * SizeOf(Quad), 0)
  FillMemory(patchSizeMemory, Int(patchCount + 1) * SizeOf(Long), 0)
  FillMemory(patchWidthMemory, Int(patchCount + 1) * SizeOf(Long), 0)
  *patchPtrs = patchPtrMemory
  *patchSizes = patchSizeMemory
  *patchWidths = patchWidthMemory

  ; Read each patch once for its header width and to compute R_GenerateLookup
  ; horizontal patch coverage. Resolved index 0 is not the original direct
  ; collump>0 case and is deliberately treated as fallback.
  For patchIndex = 0 To patchCount - 1
    If TextureCatalogGetPatch(*Textures, Int(CatalogIndex), Int(patchIndex),
                              @originX, @originY, @pnameIndex, @stepDir,
                              @colorMap) = #False
      failureText = "Masked texture entry cannot read patch placement: " + TextureDefsLastError()
      Goto MaskedEntryFailure
    EndIf
    resolvedLump = TextureCatalogGetResolvedPatchLump(*Textures, Int(CatalogIndex),
                                                      Int(patchIndex))
    If resolvedLump < 0
      failureText = "Masked texture entry patch placement is not resolved: " + TextureDefsLastError()
      Goto MaskedEntryFailure
    EndIf
    lumpSize.q = WADLumpSize(resolvedLump)
    If lumpSize.q < 8
      failureText = "Masked texture entry patch lump is shorter than a patch header."
      Goto MaskedEntryFailure
    EndIf
    *raw = AllocateMemory(lumpSize.q)
    If *raw = 0
      failureText = "Out of memory for a masked texture raw patch buffer."
      Goto MaskedEntryFailure
    EndIf
    If WADReadLump(resolvedLump, *raw, lumpSize.q) = #False
      failureText = "Masked texture entry patch read failed: " + WADLastError()
      Goto MaskedEntryFailure
    EndIf
    MaskedReadI16Signed(*raw, 0, @patchWidth)
    MaskedReadI16Signed(*raw, 2, @patchHeight)
    If patchWidth <= 0 Or patchWidth > #MASKEDCACHE_MaxDimension Or
       patchHeight <= 0 Or patchHeight > #MASKEDCACHE_MaxDimension
      failureText = "Masked texture entry patch dimensions are invalid."
      Goto MaskedEntryFailure
    EndIf
    PokeQ(*patchPtrs + Int(patchIndex) * SizeOf(Quad), Int(*raw))
    PokeL(*patchSizes + Int(patchIndex) * SizeOf(Long), Int(lumpSize.q))
    PokeL(*patchWidths + Int(patchIndex) * SizeOf(Long), patchWidth)
    x1 = originX
    x2 = originX + patchWidth
    If x1 < 0
      x1 = 0
    EndIf
    If x2 > width
      x2 = width
    EndIf
    If x1 < x2
      For columnX = x1 To x2 - 1
        PokeL(*coverCounts + Int(columnX) * SizeOf(Long),
              PeekL(*coverCounts + Int(columnX) * SizeOf(Long)) + 1)
        PokeL(*coverPatches + Int(columnX) * SizeOf(Long), patchIndex)
      Next
    EndIf
  Next

  ; Decide each column's source representation and count exact posts/bytes.
  For columnX = 0 To width - 1
    coverCount = PeekL(*coverCounts + Int(columnX) * SizeOf(Long))
    coverPatch = PeekL(*coverPatches + Int(columnX) * SizeOf(Long))
    If coverCount = 1 And coverPatch >= 0 And
       TextureCatalogGetResolvedPatchLump(*Textures, Int(CatalogIndex), Int(coverPatch)) > 0
      source\Kind = #MASKEDCACHE_KindDirect
      directColumns + 1
    Else
      source\Kind = #MASKEDCACHE_KindFallback
      fallbackColumns + 1
    EndIf
  Next

  ; Compose once only if a fallback column exists; released after run extraction.
  If fallbackColumns > 0
    imageStarted = #True
    If TextureCompose(*Textures, Int(CatalogIndex), @image) = #False
      failureText = "Masked texture fallback compose failed: " + TextureLastError()
      Goto MaskedEntryFailure
    EndIf
    If image\Magic <> #TEXTURE_ImageMagic Or image\Width <> width Or
       image\Height <> height Or image\Pixels = 0 Or image\Mask = 0
      failureText = "Masked texture fallback composed image metadata is inconsistent."
      Goto MaskedEntryFailure
    EndIf
  EndIf

  ; Dry pass: exact post/run and payload counts; precompute post/data cursors.
  postCursor = 0
  dataCursor = 0
  For columnX = 0 To width - 1
    coverCount = PeekL(*coverCounts + Int(columnX) * SizeOf(Long))
    coverPatch = PeekL(*coverPatches + Int(columnX) * SizeOf(Long))
    columnPostCount = 0
    columnDataBytes = 0
    source\FirstPost = postCursor
    source\DataOffset = Int(dataCursor)
    If coverCount = 1 And coverPatch >= 0 And
       TextureCatalogGetResolvedPatchLump(*Textures, Int(CatalogIndex), Int(coverPatch)) > 0
      source\Kind = #MASKEDCACHE_KindDirect
      *raw = PeekQ(*patchPtrs + Int(coverPatch) * SizeOf(Quad))
      If TextureCatalogGetPatch(*Textures, Int(CatalogIndex), Int(coverPatch),
                                @originX, 0, 0, 0, 0) = #False
        failureText = "Masked texture entry patch origin re-read failed: " + TextureDefsLastError()
        Goto MaskedEntryFailure
      EndIf
      If MaskedParseRawColumn(*raw,
                              Int(PeekL(*patchSizes + Int(coverPatch) * SizeOf(Long))),
                              PeekL(*patchWidths + Int(coverPatch) * SizeOf(Long)),
                              columnX - originX, #True, 0, 0, 0, 0,
                              @columnPostCount, @columnDataBytes) = #False
        failureText = "Masked direct PATCH column dry parse failed: " + MaskedTextureCacheLastError()
        Goto MaskedEntryFailure
      EndIf
      directPosts = directPosts + columnPostCount
    Else
      source\Kind = #MASKEDCACHE_KindFallback
      If MaskedParseComposedColumn(@image, columnX, #True, 0, 0, 0, 0,
                                   @columnPostCount, @columnDataBytes) = #False
        failureText = "Masked composed fallback column dry parse failed: " + MaskedTextureCacheLastError()
        Goto MaskedEntryFailure
      EndIf
      fallbackRuns = fallbackRuns + columnPostCount
    EndIf
    source\PostCount = columnPostCount
    CopyMemory(@source, *Entry\Columns + Int(columnX) * SizeOf(MaskedColumnSource),
               Int(SizeOf(MaskedColumnSource)))
    postCursor + columnPostCount
    dataCursor = dataCursor + columnDataBytes
  Next
  postCountTotal = postCursor
  dataBytesTotal = dataCursor

  If postCountTotal < 0 Or postCountTotal > #MASKEDCACHE_MaxPosts
    failureText = "Masked texture entry post count exceeds the checked cap."
    Goto MaskedEntryFailure
  EndIf
  If dataBytesTotal < 0 Or dataBytesTotal > #MASKEDCACHE_MaxDataBytes
    failureText = "Masked texture entry copied payload bytes exceed the checked cap."
    Goto MaskedEntryFailure
  EndIf
  postsBytes.q = Int(postCountTotal) * SizeOf(MaskedPost)
  If postsBytes.q < 0 Or postsBytes.q > #MASKEDCACHE_MaxPostsBytes
    failureText = "Masked texture entry post record bytes exceed the checked cap."
    Goto MaskedEntryFailure
  EndIf
  If postCountTotal > 0
    *Entry\Posts = AllocateMemory(postsBytes.q)
    If *Entry\Posts = 0
      failureText = "Out of memory for masked texture post records."
      Goto MaskedEntryFailure
    EndIf
    FillMemory(*Entry\Posts, Int(postsBytes.q), 0)
    allocated + 1
  EndIf
  If dataBytesTotal > 0
    *Entry\Data = AllocateMemory(dataBytesTotal)
    If *Entry\Data = 0
      failureText = "Out of memory for masked texture copied payload."
      Goto MaskedEntryFailure
    EndIf
    allocated + 1
  EndIf

  ; Fill pass with the precomputed cursors from the dry pass.
  For columnX = 0 To width - 1
    CopyMemory(*Entry\Columns + Int(columnX) * SizeOf(MaskedColumnSource),
               @source, Int(SizeOf(MaskedColumnSource)))
    coverCount = PeekL(*coverCounts + Int(columnX) * SizeOf(Long))
    coverPatch = PeekL(*coverPatches + Int(columnX) * SizeOf(Long))
    expectedPostCount = source\PostCount
    expectedDataBytes = 0
    postCursor = source\FirstPost
    dataCursor = source\DataOffset
    If source\Kind = #MASKEDCACHE_KindDirect
      *raw = PeekQ(*patchPtrs + Int(coverPatch) * SizeOf(Quad))
      If TextureCatalogGetPatch(*Textures, Int(CatalogIndex), Int(coverPatch),
                                @originX, 0, 0, 0, 0) = #False
        failureText = "Masked texture entry patch origin re-read failed: " + TextureDefsLastError()
        Goto MaskedEntryFailure
      EndIf
      If MaskedParseRawColumn(*raw,
                              Int(PeekL(*patchSizes + Int(coverPatch) * SizeOf(Long))),
                              PeekL(*patchWidths + Int(coverPatch) * SizeOf(Long)),
                              columnX - originX, #False, *Entry\Posts,
                              @postCursor, *Entry\Data, @dataCursor,
                              @expectedPostCount, @expectedDataBytes) = #False
        failureText = "Masked direct PATCH column fill parse failed: " + MaskedTextureCacheLastError()
        Goto MaskedEntryFailure
      EndIf
    Else
      If MaskedParseComposedColumn(@image, columnX, #False, *Entry\Posts,
                                   @postCursor, *Entry\Data, @dataCursor,
                                   @expectedPostCount, @expectedDataBytes) = #False
        failureText = "Masked composed fallback column fill parse failed: " + MaskedTextureCacheLastError()
        Goto MaskedEntryFailure
      EndIf
    EndIf
    If postCursor <> source\FirstPost + source\PostCount Or
       dataCursor <> Int(source\DataOffset) + expectedDataBytes
      failureText = "Masked texture entry fill cursors disagree with the dry pass."
      Goto MaskedEntryFailure
    EndIf
  Next
  If postCursor <> postCountTotal Or dataCursor <> dataBytesTotal
    failureText = "Masked texture entry fill totals disagree with the dry pass."
    Goto MaskedEntryFailure
  EndIf

  *Entry\DirectColumns = directColumns
  *Entry\FallbackColumns = fallbackColumns
  *Entry\DirectPosts = directPosts
  *Entry\FallbackRuns = fallbackRuns
  *Entry\PostCount = postCountTotal
  *Entry\DataBytes = dataBytesTotal
  *Entry\Allocations = allocated
  If imageStarted
    TextureImageReset(@image)
  EndIf
  For patchIndex = 0 To patchCount - 1
    *raw = PeekQ(*patchPtrs + Int(patchIndex) * SizeOf(Quad))
    If *raw <> 0
      FreeMemory(*raw)
    EndIf
  Next
  If *coverCounts <> 0
    FreeMemory(*coverCounts)
  EndIf
  If *coverPatches <> 0
    FreeMemory(*coverPatches)
  EndIf
  If patchPtrMemory <> 0
    FreeMemory(patchPtrMemory)
  EndIf
  If patchSizeMemory <> 0
    FreeMemory(patchSizeMemory)
  EndIf
  If patchWidthMemory <> 0
    FreeMemory(patchWidthMemory)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True

  MaskedEntryFailure:
  If failureText = ""
    failureText = MaskedTextureCacheLastError()
  EndIf
  If imageStarted
    TextureImageReset(@image)
  EndIf
  If *patchPtrs <> 0
    For patchIndex = 0 To patchCount - 1
      *raw = PeekQ(*patchPtrs + Int(patchIndex) * SizeOf(Quad))
      If *raw <> 0
        FreeMemory(*raw)
        PokeQ(*patchPtrs + Int(patchIndex) * SizeOf(Quad), 0)
      EndIf
    Next
  EndIf
  If *coverCounts <> 0
    FreeMemory(*coverCounts)
  EndIf
  If *coverPatches <> 0
    FreeMemory(*coverPatches)
  EndIf
  If patchPtrMemory <> 0
    FreeMemory(patchPtrMemory)
  EndIf
  If patchSizeMemory <> 0
    FreeMemory(patchSizeMemory)
  EndIf
  If patchWidthMemory <> 0
    FreeMemory(patchWidthMemory)
  EndIf
  MaskedTextureCacheEntryReset(*Entry)
  MaskedTextureCacheSetError(failureText)
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Unique referenced masked material collection and build
; ---------------------------------------------------------------------------

Procedure.i MaskedTextureCacheBuild(*Level.MapLevel,
                                    *Textures.TextureCatalog,
                                    *Plans.WallSpanPlan,
                                    *TexturePlans.WallTextureSpanPlan,
                                    PlanCount.l,
                                    *Cache.MaskedTextureCache)
  Protected tempCapacity.l
  Protected tempBytes.q
  Protected tempMemory.i = 0
  Protected *uniqueIndexes.Long
  Protected entryMemory.i = 0
  Protected entryBytes.q
  Protected uniqueCount.l = 0
  Protected planIndex.i
  Protected *texturePlan.WallTextureSpanPlan
  Protected catalogIndex.l
  Protected searchIndex.i
  Protected alreadyPresent.i
  Protected entryIndex.i
  Protected *entry.MaskedTextureEntry
  Protected requestedReferences.l = 0
  Protected translatedReferences.l = 0
  Protected directTextures.l = 0
  Protected fallbackTextures.l = 0
  Protected directColumns.l = 0
  Protected fallbackColumns.l = 0
  Protected directPosts.l = 0
  Protected fallbackRuns.l = 0
  Protected columnBytes.q = 0
  Protected postBytes.q = 0
  Protected dataBytes.q = 0
  Protected allocations.l = 0
  Protected failureText.s = ""

  MaskedTextureCacheSetError("")
  If *Cache = 0
    MaskedTextureCacheSetError("MaskedTextureCacheBuild: cache pointer is null.")
    ProcedureReturn #False
  EndIf
  If MaskedTextureCacheReset(*Cache) = #False
    ProcedureReturn #False
  EndIf
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    MaskedTextureCacheSetError("Masked texture cache: map level is not ready.")
    ProcedureReturn #False
  EndIf
  If *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    MaskedTextureCacheSetError("Masked texture cache: texture catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  If PlanCount < 0 Or PlanCount > #WALLTEXCACHE_MaxPlans
    MaskedTextureCacheSetError("Masked texture cache: plan count is outside the checked range.")
    ProcedureReturn #False
  EndIf
  If PlanCount > 0 And (*Plans = 0 Or *TexturePlans = 0)
    MaskedTextureCacheSetError("Masked texture cache: plan array pointer is null for a nonzero count.")
    ProcedureReturn #False
  EndIf

  tempCapacity = TextureCatalogCount(*Textures)
  If tempCapacity < 0 Or tempCapacity > #MASKEDCACHE_MaxUniqueTextures
    MaskedTextureCacheSetError("Masked texture cache: catalog count is outside the checked range.")
    ProcedureReturn #False
  EndIf
  tempBytes.q = Int(tempCapacity + 1) * SizeOf(Long)
  *uniqueIndexes = AllocateMemory(tempBytes.q)
  If *uniqueIndexes = 0
    MaskedTextureCacheSetError("Out of memory for masked texture uniqueness scratch.")
    ProcedureReturn #False
  EndIf
  tempMemory = *uniqueIndexes
  FillMemory(tempMemory, Int(tempBytes.q), $FF)
  allocations + 1

  For planIndex = 0 To PlanCount - 1
    *texturePlan = *TexturePlans + Int(planIndex) * SizeOf(WallTextureSpanPlan)
    If WallTextureSpanPlanIsReady(*texturePlan) = #False
      failureText = "Masked texture cache plan " + Str(planIndex) + " is not ready."
      Goto MaskedBuildFailure
    EndIf
    If *texturePlan\MaskedMid = 0
      Continue
    EndIf
    requestedReferences + 1
    catalogIndex = *texturePlan\MaskedMidIndex
    If *texturePlan\MaskedSourceIndex <> catalogIndex
      translatedReferences + 1
    EndIf
    If catalogIndex < 0 Or catalogIndex >= TextureCatalogCount(*Textures)
      failureText = "Masked texture cache plan " + Str(planIndex) + " has an invalid masked catalog index."
      Goto MaskedBuildFailure
    EndIf
    alreadyPresent = #False
    For searchIndex = 0 To uniqueCount - 1
      If PeekL(tempMemory + Int(searchIndex) * SizeOf(Long)) = catalogIndex
        alreadyPresent = #True
        Break
      EndIf
    Next
    If alreadyPresent = #False
      If uniqueCount >= #MASKEDCACHE_MaxUniqueTextures
        failureText = "Masked texture cache unique count exceeds the checked cap."
        Goto MaskedBuildFailure
      EndIf
      PokeL(tempMemory + Int(uniqueCount) * SizeOf(Long), catalogIndex)
      uniqueCount + 1
    EndIf
  Next

  If uniqueCount > 0
    entryBytes.q = Int(uniqueCount) * SizeOf(MaskedTextureEntry)
    If entryBytes.q <= 0 Or entryBytes.q > #MASKEDCACHE_MaxTotalBytes
      failureText = "Masked texture cache entry array bytes exceed the checked budget."
      Goto MaskedBuildFailure
    EndIf
    entryMemory = AllocateMemory(entryBytes.q)
    If entryMemory = 0
      failureText = "Out of memory for masked texture cache entries."
      Goto MaskedBuildFailure
    EndIf
    FillMemory(entryMemory, Int(entryBytes.q), 0)
    allocations + 1
    *Cache\Entries = entryMemory
    *Cache\Capacity = uniqueCount
    *Cache\Count = 0
  EndIf

  If uniqueCount > 0 And WADIsOpen() = #False
    failureText = "Masked texture cache build requires the resolved catalog's WAD to be open."
    Goto MaskedBuildFailure
  EndIf

  For entryIndex = 0 To uniqueCount - 1
    *entry = *Cache\Entries + Int(entryIndex) * SizeOf(MaskedTextureEntry)
    catalogIndex = PeekL(tempMemory + Int(entryIndex) * SizeOf(Long))
    If MaskedTextureCacheBuildEntry(*Textures, catalogIndex, *entry) = #False
      failureText = "Masked texture cache entry build failed: " + MaskedTextureCacheLastError()
      Goto MaskedBuildFailure
    EndIf
    If *entry\FallbackColumns > 0
      fallbackTextures + 1
    Else
      directTextures + 1
    EndIf
    directColumns + *entry\DirectColumns
    fallbackColumns + *entry\FallbackColumns
    directPosts + *entry\DirectPosts
    fallbackRuns + *entry\FallbackRuns
    columnBytes = columnBytes + Int(*entry\Width) * SizeOf(MaskedColumnSource)
    postBytes = postBytes + Int(*entry\PostCount) * SizeOf(MaskedPost)
    dataBytes = dataBytes + *entry\DataBytes
    allocations + *entry\Allocations
    *Cache\Count = entryIndex + 1
  Next

  If tempMemory <> 0
    FreeMemory(tempMemory)
    tempMemory = 0
  EndIf

  *Cache\RequestedReferences = requestedReferences
  *Cache\TranslatedReferences = translatedReferences
  *Cache\DirectTextures = directTextures
  *Cache\FallbackTextures = fallbackTextures
  *Cache\DirectColumns = directColumns
  *Cache\FallbackColumns = fallbackColumns
  *Cache\DirectPosts = directPosts
  *Cache\FallbackRuns = fallbackRuns
  *Cache\ColumnBytes = columnBytes
  *Cache\PostBytes = postBytes
  *Cache\DataBytes = dataBytes
  *Cache\Allocations = allocations
  *Cache\PeakBytes = columnBytes + postBytes + dataBytes + entryBytes
  If *Cache\PeakBytes > #MASKEDCACHE_MaxTotalBytes
    failureText = "Masked texture cache combined bytes exceed the checked cap."
    Goto MaskedBuildFailure
  EndIf
  *Cache\Ready = 1
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True

  MaskedBuildFailure:
  If failureText = ""
    failureText = MaskedTextureCacheLastError()
  EndIf
  If tempMemory <> 0
    FreeMemory(tempMemory)
    tempMemory = 0
  EndIf
  MaskedTextureCacheReset(*Cache)
  MaskedTextureCacheSetError(failureText)
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Read-only accessors
; ---------------------------------------------------------------------------

Procedure.i MaskedTextureCacheCount(*Cache.MaskedTextureCache)
  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache is not initialized.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Cache\Count
EndProcedure

Procedure.i MaskedTextureCacheFindIndex(*Cache.MaskedTextureCache, CatalogIndex.l)
  Protected entryIndex.i
  Protected *entry.MaskedTextureEntry

  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache is not initialized.")
    ProcedureReturn -1
  EndIf
  If CatalogIndex < 0
    MaskedTextureCacheSetError("Masked texture cache lookup index is negative.")
    ProcedureReturn -1
  EndIf
  For entryIndex = 0 To *Cache\Count - 1
    *entry = *Cache\Entries + Int(entryIndex) * SizeOf(MaskedTextureEntry)
    If *entry\CatalogIndex = CatalogIndex
      gMaskedTextureCache_LastError = ""
      ProcedureReturn entryIndex
    EndIf
  Next
  MaskedTextureCacheSetError("Masked texture cache has no entry for catalog texture " + Str(CatalogIndex) + ".")
  ProcedureReturn -1
EndProcedure

Procedure.i MaskedTextureCacheEntryGet(*Cache.MaskedTextureCache, EntryIndex.l,
                                       *CatalogIndex.Long, *Width.Long,
                                       *Height.Long, *WidthMask.Long,
                                       *ShortHeight.Long,
                                       *DirectColumns.Long, *FallbackColumns.Long,
                                       *PostCount.Long, *DataBytes.Quad)
  Protected *entry.MaskedTextureEntry

  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If EntryIndex < 0 Or EntryIndex >= *Cache\Count Or *Cache\Entries = 0
    MaskedTextureCacheSetError("Masked texture cache entry index is out of range.")
    ProcedureReturn #False
  EndIf
  *entry = *Cache\Entries + Int(EntryIndex) * SizeOf(MaskedTextureEntry)
  If *CatalogIndex <> 0
    PokeL(*CatalogIndex, *entry\CatalogIndex)
  EndIf
  If *Width <> 0
    PokeL(*Width, *entry\Width)
  EndIf
  If *Height <> 0
    PokeL(*Height, *entry\Height)
  EndIf
  If *WidthMask <> 0
    PokeL(*WidthMask, *entry\WidthMask)
  EndIf
  If *ShortHeight <> 0
    PokeL(*ShortHeight, *entry\ShortHeight)
  EndIf
  If *DirectColumns <> 0
    PokeL(*DirectColumns, *entry\DirectColumns)
  EndIf
  If *FallbackColumns <> 0
    PokeL(*FallbackColumns, *entry\FallbackColumns)
  EndIf
  If *PostCount <> 0
    PokeL(*PostCount, *entry\PostCount)
  EndIf
  If *DataBytes <> 0
    PokeQ(*DataBytes, *entry\DataBytes)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; Borrowed read-only entry address for one draw/query pass. Never copy the
; owning structure or retain the pointer after Reset/frame end.
Procedure.i MaskedTextureCacheEntryPtr(*Cache.MaskedTextureCache, EntryIndex.l)
  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache is not initialized.")
    ProcedureReturn 0
  EndIf
  If EntryIndex < 0 Or EntryIndex >= *Cache\Count Or *Cache\Entries = 0
    MaskedTextureCacheSetError("Masked texture cache entry pointer index is out of range.")
    ProcedureReturn 0
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn *Cache\Entries + Int(EntryIndex) * SizeOf(MaskedTextureEntry)
EndProcedure

Procedure.i MaskedTextureCacheColumnGet(*Entry.MaskedTextureEntry, WrappedColumn.l,
                                        *Kind.Long, *PostCount.Long,
                                        *FirstPost.Long, *DataOffset.Long)
  Protected *source.MaskedColumnSource

  If *Entry = 0 Or *Entry\Columns = 0 Or *Entry\Width <= 0
    MaskedTextureCacheSetError("Masked texture column access: entry is not initialized.")
    ProcedureReturn #False
  EndIf
  If WrappedColumn < 0 Or WrappedColumn >= *Entry\Width
    MaskedTextureCacheSetError("Masked texture wrapped column is outside the entry width.")
    ProcedureReturn #False
  EndIf
  *source = *Entry\Columns + Int(WrappedColumn) * SizeOf(MaskedColumnSource)
  If *Kind <> 0
    PokeL(*Kind, *source\Kind)
  EndIf
  If *PostCount <> 0
    PokeL(*PostCount, *source\PostCount)
  EndIf
  If *FirstPost <> 0
    PokeL(*FirstPost, *source\FirstPost)
  EndIf
  If *DataOffset <> 0
    PokeL(*DataOffset, *source\DataOffset)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedTextureCachePostGet(*Entry.MaskedTextureEntry, PostIndex.l,
                                      *TopDelta.Long, *Length.Long,
                                      *DataOffset.Long)
  Protected *post.MaskedPost

  If *Entry = 0 Or *Entry\Posts = 0
    MaskedTextureCacheSetError("Masked texture post access: entry has no post storage.")
    ProcedureReturn #False
  EndIf
  If PostIndex < 0 Or PostIndex >= *Entry\PostCount
    MaskedTextureCacheSetError("Masked texture post index is outside the entry range.")
    ProcedureReturn #False
  EndIf
  *post = *Entry\Posts + Int(PostIndex) * SizeOf(MaskedPost)
  If *TopDelta <> 0
    PokeL(*TopDelta, *post\TopDelta)
  EndIf
  If *Length <> 0
    PokeL(*Length, *post\Length)
  EndIf
  If *DataOffset <> 0
    PokeL(*DataOffset, *post\DataOffset)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedTextureCacheDataByte(*Entry.MaskedTextureEntry, Offset.l,
                                       *Value.Long)
  If *Entry = 0 Or *Entry\Data = 0
    MaskedTextureCacheSetError("Masked texture payload access: entry has no data storage.")
    ProcedureReturn #False
  EndIf
  If Offset < 0 Or Int(Offset) >= *Entry\DataBytes
    MaskedTextureCacheSetError("Masked texture payload offset is outside the entry range.")
    ProcedureReturn #False
  EndIf
  If *Value <> 0
    PokeL(*Value, PeekA(*Entry\Data + Offset))
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedTextureCacheGetStats(*Cache.MaskedTextureCache,
                                       *Count.Long, *Capacity.Long,
                                       *RequestedReferences.Long,
                                       *DirectTextures.Long, *FallbackTextures.Long,
                                       *DirectColumns.Long, *FallbackColumns.Long,
                                       *DirectPosts.Long, *FallbackRuns.Long,
                                       *ColumnBytes.Quad, *PostBytes.Quad,
                                       *DataBytes.Quad, *PeakBytes.Quad,
                                       *Allocations.Long)
  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Count <> 0
    PokeL(*Count, *Cache\Count)
  EndIf
  If *Capacity <> 0
    PokeL(*Capacity, *Cache\Capacity)
  EndIf
  If *RequestedReferences <> 0
    PokeL(*RequestedReferences, *Cache\RequestedReferences)
  EndIf
  If *DirectTextures <> 0
    PokeL(*DirectTextures, *Cache\DirectTextures)
  EndIf
  If *FallbackTextures <> 0
    PokeL(*FallbackTextures, *Cache\FallbackTextures)
  EndIf
  If *DirectColumns <> 0
    PokeL(*DirectColumns, *Cache\DirectColumns)
  EndIf
  If *FallbackColumns <> 0
    PokeL(*FallbackColumns, *Cache\FallbackColumns)
  EndIf
  If *DirectPosts <> 0
    PokeL(*DirectPosts, *Cache\DirectPosts)
  EndIf
  If *FallbackRuns <> 0
    PokeL(*FallbackRuns, *Cache\FallbackRuns)
  EndIf
  If *ColumnBytes <> 0
    PokeQ(*ColumnBytes, *Cache\ColumnBytes)
  EndIf
  If *PostBytes <> 0
    PokeQ(*PostBytes, *Cache\PostBytes)
  EndIf
  If *DataBytes <> 0
    PokeQ(*DataBytes, *Cache\DataBytes)
  EndIf
  If *PeakBytes <> 0
    PokeQ(*PeakBytes, *Cache\PeakBytes)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Cache\Allocations)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; M4-06 masked-material animation provenance. Zero for legacy frames.
Procedure.i MaskedTextureCacheGetAnimationStats(*Cache.MaskedTextureCache,
                                                *TranslatedReferences.Long)
  If MaskedTextureCacheIsValid(*Cache) = #False
    MaskedTextureCacheSetError("Masked texture cache animation statistics: cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If *TranslatedReferences <> 0
    PokeL(*TranslatedReferences, *Cache\TranslatedReferences)
  EndIf
  gMaskedTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
