; -----------------------------------------------------------------------------
; DoomPB - M4-03 synthetic masked-midtexture integration tests DI01-DI03
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Standalone no-IWAD suite. Builds wholly original synthetic PWADs through
; masked_support.pbi, runs the actual M4 plane/sky/masked pipeline, and compares
; full 64,000-byte frames, the overlay mask, drawseg chronology and counters
; against the independent generated fixture. No owner IWAD, commercial pixels
; or display window is used. Exit code: 0 when every assertion passed.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "masked_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../fixtures/m4_masked_golden.pbi"

#MASKTEST_FrameWidth = 320
#MASKTEST_FrameHeight = 200
#MASKTEST_FramePixels = 64000
#MASKTEST_FNV_Offset = -3750763034362895579
#MASKTEST_FNV_Prime = 1099511628211

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Global *gGoldBase.Byte = ?MASKGOLD_BaseFrame
Global *gGoldFrame.Byte = ?MASKGOLD_Frame
Global *gGoldOverlay.Byte = ?MASKGOLD_Overlay
Global *gGoldSummary.Long = ?MASKGOLD_DrawsegSummary
Global *gGoldRaw.Long = ?MASKGOLD_DrawsegRaw
Global *gGoldTop.Long = ?MASKGOLD_DrawsegTop
Global *gGoldBottom.Long = ?MASKGOLD_DrawsegBottom

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok = 0
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #MASKTEST_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> #MASKTEST_FrameWidth Or *Frame\Height <> #MASKTEST_FrameHeight Or
     *Frame\PixelCount <> #MASKTEST_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #MASKTEST_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #MASKTEST_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameMismatch(*Frame.FrameBuffer, *Fixture.Byte)
  Protected i.i
  Protected mismatch.l = 0

  If *Frame = 0 Or *Frame\Pixels = 0 Or *Fixture = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #MASKTEST_FramePixels - 1
    If PeekA(*Frame\Pixels + i) <> PeekA(*Fixture + i)
      mismatch + 1
    EndIf
  Next
  ProcedureReturn mismatch
EndProcedure

Procedure.i OpenMaskedScene(FileName.s, *P.PNamesTable, *C.TextureCatalog,
                            *F.FlatCatalog, *Cm.ColormapSet,
                            *Level.MapLevel)
  If WADOpen(WallTexFixturePath(FileName)) = #False
    PrintN("  scene open error: " + WADLastError())
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *C) = #False
    PrintN("  scene catalog error: " + TextureDefsLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(*F) = #False
    PrintN("  scene flat error: " + FlatLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallColormap(*Cm) = #False
    PrintN("  scene colormap error: " + ColormapLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", *Level) = #False
    PrintN("  scene map error: " + MapLevelLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(*Level, *F, *C) = #False
    PrintN("  scene resource validate error: " + MapLevelLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedStats(*Result.PlaneRenderResult, *Enabled.Long,
                        *DrawSegs.Long, *MaskedRecords.Long,
                        *MaskedCells.Long, *Captured.Long, *Consumed.Long,
                        *Pending.Long, *SilNone.Long, *SilTop.Long,
                        *SilBottom.Long, *SilBoth.Long,
                        *TopSnapshots.Long, *BottomSnapshots.Long,
                        *ConstantTop.Long, *ConstantBottom.Long,
                        *RecordBytes.Quad, *ClipBytes.Quad,
                        *PendingBytes.Quad, *TotalBytes.Quad,
                        *DrawSegAlloc.Long,
                        *CacheCount.Long, *DirectTextures.Long,
                        *FallbackTextures.Long, *DirectColumns.Long,
                        *FallbackColumns.Long, *DirectPosts.Long,
                        *FallbackRuns.Long, *CacheDataBytes.Quad,
                        *CachePeakBytes.Quad, *CacheAlloc.Long,
                        *ProcessedRecords.Long, *ProcessedColumns.Long,
                        *SkippedConsumed.Long, *EmptyColumns.Long,
                        *Posts.Long, *PostRows.Long, *Writes.Long,
                        *Unique.Long, *Repeated.Long, *OutOfPost.Long,
                        *ClippedPosts.Long, *ClampedRows.Long,
                        *OffscreenRows.Long, *BaseWall.Long,
                        *BaseRegular.Long, *BaseSky.Long,
                        *BaseUncovered.Long, *Changed.Long,
                        *OutsideDiff.Long, *OverlayBytes.Quad,
                        *BaseCopyBytes.Quad, *BaseHash.Quad,
                        *FinalHash.Quad, *OverlayAlloc.Long)
  ProcedureReturn PlaneRenderGetMaskedStats(*Result, *Enabled, *DrawSegs,
    *MaskedRecords, *MaskedCells, *Captured, *Consumed, *Pending,
    *SilNone, *SilTop, *SilBottom, *SilBoth, *TopSnapshots, *BottomSnapshots,
    *ConstantTop, *ConstantBottom, *RecordBytes, *ClipBytes, *PendingBytes,
    *TotalBytes, *DrawSegAlloc, *CacheCount, *DirectTextures,
    *FallbackTextures, *DirectColumns, *FallbackColumns, *DirectPosts,
    *FallbackRuns, *CacheDataBytes, *CachePeakBytes, *CacheAlloc,
    *ProcessedRecords, *ProcessedColumns, *SkippedConsumed, *EmptyColumns,
    *Posts, *PostRows, *Writes, *Unique, *Repeated, *OutOfPost,
    *ClippedPosts, *ClampedRows, *OffscreenRows, *BaseWall, *BaseRegular,
    *BaseSky, *BaseUncovered, *Changed, *OutsideDiff, *OverlayBytes,
    *BaseCopyBytes, *BaseHash, *FinalHash, *OverlayAlloc)
EndProcedure

; Small selected-output helper used by DI02 to keep the call site readable.
Procedure.i MaskedSelected(*Result.PlaneRenderResult, *Drawsegs.Long,
                           *MaskedRecords.Long, *Writes.Long,
                           *Unique.Long, *Repeated.Long, *OutsideDiff.Long)
  ProcedureReturn PlaneRenderGetMaskedStats(*Result, 0, *Drawsegs,
    *MaskedRecords, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, *Writes, *Unique,
    *Repeated, 0, 0, 0, 0, 0, 0, 0, 0, 0, *OutsideDiff, 0, 0, 0, 0, 0)
EndProcedure

; ---------------------------------------------------------------------------
; DI01 - synthetic M01 scene against the independent fixture
; ---------------------------------------------------------------------------

Procedure TestDI01(*Projection.Projection)
  Protected fileName.s = "m4masked_di01.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected base.FrameBuffer
  Protected masked.FrameBuffer
  Protected baseResult.PlaneRenderResult
  Protected maskedResult.PlaneRenderResult
  Protected skyConfig.SkyConfig
  Protected maskedConfig.MaskedRenderConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected enabled.l = 0
  Protected drawsegs.l = 0
  Protected maskedRecords.l = 0
  Protected maskedCells.l = 0
  Protected captured.l = 0
  Protected consumed.l = 0
  Protected pending.l = 0
  Protected silNone.l = 0
  Protected silTop.l = 0
  Protected silBottom.l = 0
  Protected silBoth.l = 0
  Protected topSnap.l = 0
  Protected bottomSnap.l = 0
  Protected constTop.l = 0
  Protected constBottom.l = 0
  Protected recordBytes.q = 0
  Protected clipBytes.q = 0
  Protected pendingBytes.q = 0
  Protected totalBytes.q = 0
  Protected drawSegAlloc.l = 0
  Protected cacheCount.l = 0
  Protected directTextures.l = 0
  Protected fallbackTextures.l = 0
  Protected directColumns.l = 0
  Protected fallbackColumns.l = 0
  Protected directPosts.l = 0
  Protected fallbackRuns.l = 0
  Protected cacheDataBytes.q = 0
  Protected cachePeakBytes.q = 0
  Protected cacheAlloc.l = 0
  Protected processedRecords.l = 0
  Protected processedColumns.l = 0
  Protected skipped.l = 0
  Protected emptyColumns.l = 0
  Protected posts.l = 0
  Protected postRows.l = 0
  Protected writes.l = 0
  Protected unique.l = 0
  Protected repeated.l = 0
  Protected outOfPost.l = 0
  Protected clippedPosts.l = 0
  Protected clampedRows.l = 0
  Protected offscreenRows.l = 0
  Protected baseWall.l = 0
  Protected baseRegular.l = 0
  Protected baseSky.l = 0
  Protected baseUncovered.l = 0
  Protected changed.l = 0
  Protected outsideDiff.l = 0
  Protected overlayBytes.q = 0
  Protected baseCopyBytes.q = 0
  Protected baseHash.q = 0
  Protected finalHash.q = 0
  Protected overlayAlloc.l = 0
  Protected mismatch.l = 0
  Protected i.i
  Protected baseOk.i = #False
  Protected maskedOk.i = #False

  BeginCase("DI01", "M01 synthetic scene: full frame/overlay/drawsegs vs independent oracle")
  Check(Bool(MaskedBuildWad(fileName, 0, #False)), "M01 synthetic PWAD built")
  Check(Bool(OpenMaskedScene(fileName, @p, @catalog, @flats, @colormap, @level)),
        "M01 resources decode/load/validate")
  Check(Bool(ProjectionIsValid(*Projection)), "classic projection initialized")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "player-one start view derived")
  Check(Bool(FrameBufferCreate(@base, 320, 200)), "base frame allocated")
  Check(Bool(FrameBufferCreate(@masked, 320, 200)), "masked frame allocated")
  Check(Bool(PlaneRenderResultReset(@baseResult)), "base result reset")
  Check(Bool(PlaneRenderResultReset(@maskedResult)), "masked result reset")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "episode sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "masked config initialized")
  baseOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                            @colormap, @base, @baseResult, #False, 0, @skyConfig)
  Check(Bool(baseOk), "base wall+flat+sky frame succeeds")
  If baseOk = #False
    PrintN("  base error: " + PlaneRenderLastError())
  EndIf
  maskedOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @masked, @maskedResult, #False, 0,
                              @skyConfig, @maskedConfig)
  Check(Bool(maskedOk), "masked wall+flat+sky frame succeeds")
  If maskedOk = #False
    PrintN("  masked error: " + PlaneRenderLastError())
  EndIf
  If baseOk And maskedOk
    mismatch = FrameMismatch(@base, *gGoldBase)
    Check(Bool(mismatch = 0), "base frame matches independent fixture byte-for-byte (mismatch " + Str(mismatch) + ")")
    mismatch = FrameMismatch(@masked, *gGoldFrame)
    Check(Bool(mismatch = 0), "masked frame matches independent fixture byte-for-byte (mismatch " + Str(mismatch) + ")")
    Check(Bool(FrameHash(@base) = #MASKGOLD_BaseHash), "base FNV hash matches fixture")
    Check(Bool(FrameHash(@masked) = #MASKGOLD_FinalHash), "masked FNV hash matches fixture")
    Check(Bool(MaskedStats(@maskedResult, @enabled, @drawsegs, @maskedRecords,
                           @maskedCells, @captured, @consumed, @pending,
                           @silNone, @silTop, @silBottom, @silBoth,
                           @topSnap, @bottomSnap, @constTop, @constBottom,
                           @recordBytes, @clipBytes, @pendingBytes, @totalBytes,
                           @drawSegAlloc, @cacheCount, @directTextures,
                           @fallbackTextures, @directColumns, @fallbackColumns,
                           @directPosts, @fallbackRuns, @cacheDataBytes,
                           @cachePeakBytes, @cacheAlloc, @processedRecords,
                           @processedColumns, @skipped, @emptyColumns, @posts,
                           @postRows, @writes, @unique, @repeated, @outOfPost,
                           @clippedPosts, @clampedRows, @offscreenRows,
                           @baseWall, @baseRegular, @baseSky, @baseUncovered,
                           @changed, @outsideDiff, @overlayBytes, @baseCopyBytes,
                           @baseHash, @finalHash, @overlayAlloc)),
          "masked statistics accessible")
    Check(Bool(enabled = 1), "masked result reports enabled mode")
    Check(Bool(drawsegs = #MASKGOLD_DrawsegCount), "drawseg count matches fixture")
    Check(Bool(maskedRecords = #MASKGOLD_MaskedRecords), "masked record count matches fixture")
    Check(Bool(captured = maskedCells And consumed = maskedCells And pending = 0),
          "all masked cells captured and consumed exactly once")
    Check(Bool(unique = #MASKGOLD_OverlayUnique), "unique overlay pixels match fixture")
    Check(Bool(writes = #MASKGOLD_OverlayWrites), "overlay writes match fixture")
    Check(Bool(repeated = #MASKGOLD_OverlayRepeated), "repeated overlay writes match fixture")
    Check(Bool(baseWall = #MASKGOLD_BaseWall And baseRegular = #MASKGOLD_BaseRegular And
               baseSky = #MASKGOLD_BaseSky And baseUncovered = #MASKGOLD_BaseUncovered),
          "base layer intersections match fixture")
    Check(Bool(outsideDiff = 0), "no bytes changed outside the overlay coverage mask")
    Check(Bool(baseHash = #MASKGOLD_BaseHash And finalHash = #MASKGOLD_FinalHash),
          "reported base/final hashes match fixture")
    Check(Bool(overlayBytes = 64000 And baseCopyBytes = 64000),
          "overlay/base-copy byte accounting")
  EndIf

  PlaneRenderResultReset(@maskedResult)
  PlaneRenderResultReset(@baseResult)
  FrameBufferReset(@masked)
  FrameBufferReset(@base)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
EndProcedure

; ---------------------------------------------------------------------------
; DI02 - overlapping drawseg order, reverse overlay and deterministic repeat
; ---------------------------------------------------------------------------

Procedure TestDI02(*Projection.Projection)
  Protected fileName.s = "m4masked_di02.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected first.FrameBuffer
  Protected second.FrameBuffer
  Protected firstResult.PlaneRenderResult
  Protected secondResult.PlaneRenderResult
  Protected skyConfig.SkyConfig
  Protected maskedConfig.MaskedRenderConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected enabled.l = 0
  Protected drawsegs.l = 0
  Protected maskedRecords.l = 0
  Protected maskedCells.l = 0
  Protected captured.l = 0
  Protected consumed.l = 0
  Protected pending.l = 0
  Protected writes.l = 0
  Protected unique.l = 0
  Protected repeated.l = 0
  Protected outsideDiff.l = 0
  Protected x1.l = 0
  Protected x2.l = 0
  Protected mismatch.l = 0
  Protected ok1.i = #False
  Protected ok2.i = #False

  BeginCase("DI02", "Two overlapping masked drawsegs: reverse order, holes, repeatability")
  Check(Bool(MaskedBuildWad(fileName, 0, #False)), "M01 synthetic PWAD built")
  Check(Bool(OpenMaskedScene(fileName, @p, @catalog, @flats, @colormap, @level)),
        "resources decode/load/validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "player-one start view derived")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "episode sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "masked config initialized")
  Check(Bool(FrameBufferCreate(@first, 320, 200)), "first frame allocated")
  Check(Bool(FrameBufferCreate(@second, 320, 200)), "second frame allocated")
  Check(Bool(PlaneRenderResultReset(@firstResult)), "first result reset")
  Check(Bool(PlaneRenderResultReset(@secondResult)), "second result reset")
  ok1 = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                         @colormap, @first, @firstResult, #False, 0,
                         @skyConfig, @maskedConfig)
  ok2 = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                         @colormap, @second, @secondResult, #False, 0,
                         @skyConfig, @maskedConfig)
  Check(Bool(ok1 And ok2), "two masked frames succeed")
  If ok1 And ok2
    mismatch = Bool(FrameHash(@first) <> FrameHash(@second))
    Check(Bool(mismatch = 0), "repeated frame hash is identical")
    Check(Bool(FrameHash(@first) = #MASKGOLD_FinalHash), "repeated frame hash matches fixture")
    Check(Bool(firstResult\MaskedEnabled = 1), "masked statistics accessible")
    drawsegs = firstResult\DrawSegCount
    maskedRecords = firstResult\DrawSegMaskedRecords
    writes = firstResult\MaskedWrites
    unique = firstResult\MaskedUniquePixels
    repeated = firstResult\MaskedRepeatedWrites
    outsideDiff = firstResult\MaskedOutsideOverlayDiff
    Check(Bool(drawsegs = 3 And maskedRecords = 2), "chronology has three drawsegs, two masked")
    Check(Bool(writes = unique + repeated), "writes equal unique plus repeated overlay pixels")
    Check(Bool(repeated > 0), "near/far masked surfaces legally overlap")
    Check(Bool(outsideDiff = 0), "holes preserve bytes outside the overlay")
    Check(Bool(PeekL(*gGoldSummary + 0 * SizeOf(Long)) = 58 And
               PeekL(*gGoldSummary + 1 * SizeOf(Long)) = 262),
          "near portal fixture drawseg range")
    Check(Bool(PeekL(*gGoldSummary + 16 * SizeOf(Long)) = 0 And
               PeekL(*gGoldSummary + 17 * SizeOf(Long)) = 319),
          "far portal fixture drawseg range")
    Check(Bool(PeekL(*gGoldSummary + 10 * SizeOf(Long)) = 1 And
               PeekL(*gGoldSummary + 26 * SizeOf(Long)) = 1),
          "both portals are masked drawsegs in fixture")
  EndIf

  PlaneRenderResultReset(@secondResult)
  PlaneRenderResultReset(@firstResult)
  FrameBufferReset(@second)
  FrameBufferReset(@first)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
EndProcedure

; ---------------------------------------------------------------------------
; DI03 - A->B->A, transactional failure, reset and legacy hashes
; ---------------------------------------------------------------------------

Procedure TestDI03(*Projection.Projection)
  Protected fileA.s = "m4masked_di03_a.wad"
  Protected fileB.s = "m4masked_di03_b.wad"
  Protected fileBad.s = "m4masked_di03_bad.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected target.FrameBuffer
  Protected result.PlaneRenderResult
  Protected skyConfig.SkyConfig
  Protected maskedConfig.MaskedRenderConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected hashA.q = 0
  Protected hashA2.q = 0
  Protected hashB.q = 0
  Protected mismatch.l = 0
  Protected i.i
  Protected ok.i
  Protected failedOk.i

  BeginCase("DI03", "A->B->A lifecycle, malformed rollback, repeated reset")
  Check(Bool(MaskedBuildWad(fileA, 0, #False)), "A WAD built")
  Check(Bool(MaskedBuildWad(fileB, 37, #False)), "B WAD built (different synthetic payloads)")
  Check(Bool(MaskedBuildWad(fileBad, 0, #True)), "malformed-patch WAD built")

  Check(Bool(OpenMaskedScene(fileA, @p, @catalog, @flats, @colormap, @level)),
        "A resources loaded")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "A player view")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "A sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "A masked config")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "A frame allocated")
  Check(Bool(PlaneRenderResultReset(@result)), "A result reset")
  ok = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                        @frame, @result, #False, 0, @skyConfig, @maskedConfig)
  Check(Bool(ok), "A masked frame succeeds")
  If ok = #False
    PrintN("  A error: " + PlaneRenderLastError())
  EndIf
  If ok
    hashA = FrameHash(@frame)
    Check(Bool(hashA = #MASKGOLD_FinalHash), "A hash matches fixture")
  EndIf
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()

  Check(Bool(OpenMaskedScene(fileB, @p, @catalog, @flats, @colormap, @level)),
        "B resources loaded")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "B player view")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "B sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "B masked config")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "B frame allocated")
  Check(Bool(PlaneRenderResultReset(@result)), "B result reset")
  ok = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                        @frame, @result, #False, 0, @skyConfig, @maskedConfig)
  Check(Bool(ok), "B masked frame succeeds")
  If ok
    hashB = FrameHash(@frame)
    Check(Bool(hashB <> hashA), "B frame differs from A with different synthetic payloads")
  EndIf
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()

  Check(Bool(OpenMaskedScene(fileA, @p, @catalog, @flats, @colormap, @level)),
        "A reopened")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "A reopened player view")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "A reopened sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "A reopened masked config")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "A reopened frame allocated")
  Check(Bool(PlaneRenderResultReset(@result)), "A reopened result reset")
  ok = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                        @frame, @result, #False, 0, @skyConfig, @maskedConfig)
  Check(Bool(ok), "A reopened frame succeeds")
  If ok
    hashA2 = FrameHash(@frame)
    Check(Bool(hashA2 = hashA), "A->B->A returns the original hash")
  EndIf
  PlaneRenderResultReset(@result)
  PlaneRenderResultReset(@result)
  Check(Bool(PlaneRenderResultReset(@result) And PlaneRenderResultIsValid(@result)),
        "result reset is idempotent and reusable")
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()

  ; Transactional malformed source: public target must stay byte-for-byte intact.
  Check(Bool(OpenMaskedScene(fileBad, @p, @catalog, @flats, @colormap, @level)),
        "malformed WAD map/resources still load")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "malformed WAD player view")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "malformed WAD sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "malformed WAD masked config")
  Check(Bool(FrameBufferCreate(@target, 320, 200)), "transaction target allocated")
  Check(Bool(FrameBufferClear(@target, 193)), "transaction target prefilled")
  Check(Bool(PlaneRenderResultReset(@result)), "transaction result reset")
  failedOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @target, @result, #False, 0,
                              @skyConfig, @maskedConfig)
  Check(Bool(failedOk = #False), "malformed masked source is rejected")
  mismatch = 0
  For i = 0 To #MASKTEST_FramePixels - 1
    If PeekA(target\Pixels + i) <> 193
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "all 64,000 target bytes preserved on late malformed-source failure")
  Check(Bool(PlaneRenderResultIsValid(@result) And result\Ready = 0),
        "failed result is a reusable empty object")
  PlaneRenderResultReset(@result)
  FrameBufferReset(@target)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()

  ; Test-only late failure injection (no public CLI mode). Stage 1 fails after
  ; the complete base wall/plane/sky pass; stage 2 fails after the first masked
  ; overlay record. Both must leave the previous target bytes untouched and
  ; publish no partial result, then a normal rerender must succeed.
  Check(Bool(OpenMaskedScene(fileA, @p, @catalog, @flats, @colormap, @level)),
        "late-failure A resources loaded")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "late-failure A player view")
  Check(Bool(SkyConfigFromMapName("E1M1", @skyConfig)), "late-failure A sky config")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), "late-failure A masked config")
  Check(Bool(FrameBufferCreate(@target, 320, 200)), "late-failure target allocated")
  Check(Bool(FrameBufferClear(@target, 211)), "late-failure target prefilled 211")
  Check(Bool(PlaneRenderResultReset(@result)), "late-failure result reset")
  maskedConfig\TestFailureStage = 1
  failedOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @target, @result, #False, 0,
                              @skyConfig, @maskedConfig)
  Check(Bool(failedOk = #False), "injected post-base failure is rejected")
  mismatch = 0
  For i = 0 To #MASKTEST_FramePixels - 1
    If PeekA(target\Pixels + i) <> 211
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "all 64,000 target bytes preserved after post-base failure")
  Check(Bool(PlaneRenderResultIsValid(@result) And result\Ready = 0),
        "post-base failure publishes no partial result")
  maskedConfig\TestFailureStage = 0
  ok = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                        @target, @result, #False, 0, @skyConfig, @maskedConfig)
  Check(Bool(ok), "normal rerender succeeds after post-base failure")
  Check(Bool(FrameHash(@target) = #MASKGOLD_FinalHash),
        "post-base recovery frame matches the fixture hash")

  Check(Bool(FrameBufferClear(@target, 205)), "late-overlay target prefilled 205")
  Check(Bool(PlaneRenderResultReset(@result)), "late-overlay result reset")
  maskedConfig\TestFailureStage = 2
  failedOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @target, @result, #False, 0,
                              @skyConfig, @maskedConfig)
  Check(Bool(failedOk = #False), "injected first-overlay-record failure is rejected")
  mismatch = 0
  For i = 0 To #MASKTEST_FramePixels - 1
    If PeekA(target\Pixels + i) <> 205
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "all 64,000 target bytes preserved after overlay-start failure")
  Check(Bool(PlaneRenderResultIsValid(@result) And result\Ready = 0),
        "overlay-start failure publishes no partial result")
  maskedConfig\TestFailureStage = 0
  ok = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                        @target, @result, #False, 0, @skyConfig, @maskedConfig)
  Check(Bool(ok And FrameHash(@target) = #MASKGOLD_FinalHash),
        "normal rerender matches the fixture after overlay-start failure")

  PlaneRenderResultReset(@result)
  FrameBufferReset(@target)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
EndProcedure

; ---------------------------------------------------------------------------
; main
; ---------------------------------------------------------------------------

Define projection.Projection

OpenConsole()
If ProjectionInitClassic(@projection) = #False
  PrintN("projection init failed: " + ProjectionLastError())
  End 1
EndIf

TestDI01(@projection)
TestDI02(@projection)
TestDI03(@projection)

ProjectionReset(@projection)

PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
