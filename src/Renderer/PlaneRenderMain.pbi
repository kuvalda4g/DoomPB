; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-01 combined wall + floor/ceiling frame orchestrator. Extends the existing
; online M3-04 BSP/seg pass with the exact plane chronology and reuses the M3-06
; textured wall-column pipeline plus the new M3-05/M3-06-preserving plane modules.
;
; Single online producer, no replay:
;   1. WallVisibilityBuild is invoked with an optional caller-owned PlaneFrame
;      and WallPlaneTimeline. Inside its original near-to-far walk, each visited
;      subsector entry performs R_Subsector eligibility + R_FindPlane in order,
;      and each emitted ClipSpan immediately performs R_StoreWallRange's
;      R_CheckPlane plus the per-column R_RenderSegLoop plane marks BEFORE that
;      span's ceilingclip/floorclip tier mutations (PlaneFillSpan). No plane is
;      ever inferred from final pixels or from an unordered span collection.
;   2. Published WallSpan chronology is projected once into M3-05 WallSpanPlan
;      and then into M3-06 WallTextureSpanPlan exactly as in the textured
;      wall-only frame; used-texture cache, wall scalelight and plane zlight are
;      prebuilt before any pixel loop.
;   3. A fresh vertical clip and a private canonical 320x200 background frame
;      plus an explicit 64,000-byte wall-coverage plane are created. The kept
;      WallSpanPlan/ClipSpan order paints textured wall tiers into the private
;      frame; every painted pixel sets coverage=1. The wall pass finishes first.
;   4. While the WAD is still open, PlaneFlatCacheBuild loads only unique
;      non-sky flats actually referenced by non-empty marked visplanes.
;   5. PlaneDrawPlanes runs AFTER the complete wall pass, turning visplane bands
;      into R_MakeSpans horizontal spans, sampling R_DrawSpan 64x64 flats and
;      remapping through zlight[16][128]/COLORMAP. Sky visplanes are counted and
;      deferred with no flat load or pixel write. Any plane pixel whose coverage
;      bit is nonzero is an explicit overlap failure; planes never silently
;      overwrite a painted wall pixel.
;   6. A P->V string keeps the timer-style cleanup: a canonical FNV-1a64 over
;      exactly the row-major 64,000 palette bytes, zero/nonzero byte audit and a
;      coverage audit; the target frame is replaced only after full success.
;
; Transaction/ownership:
;   - caller target is byte-for-byte untouched until whole-frame success; all
;     drawing occurs in a private FrameBuffer and private coverage plane, and
;     every failure path frees/discards them before returning the prior target;
;   - result owns only deep-copied numeric plan metadata arrays (WallSpanPlan /
;     WallTextureSpanPlan) and copied counters/hash. It retains no MapLevel, WAD,
;     catalog, camera, plane frame, timeline, cache, light table, colormap,
;     frame, coverage, flat image or temporary pointer;
;   - caller-owned PlaneFrame and WallPlaneTimeline are used for the online
;     chronology, then reset and released after counters are copied. On any
;     failure they are reset to reusable empty state by the cleanup path;
;   - caller-owned optional PlaneSpanTrace remains caller-owned; production CLI
;     omits it. A supplied trace receives bounded row/span records; it is not
;     retained by the result and may be partial on failure (caller resets);
;   - no heap allocation, WAD read, FlatLoad, texture compose or COLORMAP decode
;     happens inside per-column/per-pixel loops; only bounded flat/cache/table/
;     frame/coverage allocations happen before drawing starts.
;
; Caps: span/plan metadata 200,000 spans and 64 MiB; visplanes 1,024 and record
; bytes 65,536; plane frame boards 2,637,056; timeline 65,536 visits/events;
; flat cache 1,024 entries/unique flats; trace 262,144 span records.
;
; Accepted M3-05/M3-06 boundary: the plane dry capture uses the same pre-column
; ceiling/floor clip snapshot as the frozen wall rasterizer for the lower-tier
; clamp (documented difference from a C live re-read after top-tier mutation),
; keeping plane bands disjoint from painted wall columns. Bottom row pads are 0
; (source has stale/uninitialized bottoms that cannot emit drawable rows;
; documented safe deviation). zlight negative signed distance adopts the source
; unsigned clamp-127 behavior. Palette index 0 and 255 are ordinary values.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PLANERENDERMAIN_PBI, #PB_Constant) = 0

#DOOMPB_PLANERENDERMAIN_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Core/TrigTables.pbi"
XIncludeFile "../Map/MapLevel.pbi"
XIncludeFile "../Graphics/FrameBuffer.pbi"
XIncludeFile "../Graphics/Flat.pbi"
XIncludeFile "../Graphics/TextureDefs.pbi"
XIncludeFile "../Graphics/Colormap.pbi"
XIncludeFile "Projection.pbi"
XIncludeFile "WallVisibility.pbi"
XIncludeFile "WallView.pbi"
XIncludeFile "WallProject.pbi"
XIncludeFile "WallDraw.pbi"
XIncludeFile "WallTextureMapping.pbi"
XIncludeFile "WallTextureCache.pbi"
XIncludeFile "WallLighting.pbi"
XIncludeFile "TexturedWallDraw.pbi"
XIncludeFile "Planes.pbi"
XIncludeFile "PlaneMapping.pbi"
XIncludeFile "PlaneFlatCache.pbi"
XIncludeFile "PlaneDraw.pbi"
XIncludeFile "../Graphics/PicAnimation.pbi"
XIncludeFile "SkyMapping.pbi"
XIncludeFile "SkyTextureCache.pbi"
XIncludeFile "SkyDraw.pbi"
XIncludeFile "MaskedTextureCache.pbi"
XIncludeFile "DrawSegs.pbi"
XIncludeFile "MaskedDraw.pbi"
XIncludeFile "SpriteDraw.pbi"
XIncludeFile "PSpriteDraw.pbi"

#PLANERENDER_Magic = $504C4D31
#PLANERENDER_MaxSpans = 200000
#PLANERENDER_MaxMetadataBytes = 67108864
#PLANERENDER_FrameWidth = #PROJ_VIEWWIDTH
#PLANERENDER_FrameHeight = #PROJ_VIEWHEIGHT
#PLANERENDER_FramePixelCount = #PLANERENDER_FrameWidth * #PLANERENDER_FrameHeight
#PLANERENDER_BackgroundIndex = 0
#PLANERENDER_FNV_Offset = -3750763034362895579
#PLANERENDER_FNV_Prime = 1099511628211
#PLANERENDER_CoverageBytes = #PLANERENDER_FramePixelCount

Structure PlaneRenderResult
  Magic.l
  Ready.l
  SpanCount.l
  SegmentCount.l
  SegmentCapacity.l
  TexturePlanCount.l
  TexturePlanCapacity.l
  *Plans.WallSpanPlan
  *TexturePlans.WallTextureSpanPlan
  Visplanes.l
  RegularVisplanes.l
  SkyVisplanes.l
  EmptyVisplanes.l
  PopulatedVisplanes.l
  SkyDeferredBands.l
  SkyDeferredPixels.l
  PlaneSpans.l
  PlanePixels.l
  PlaneOpenedRows.l
  PlaneClosedRows.l
  PlaneRowCacheHits.l
  PlaneRowCacheMisses.l
  PlaneColormapTexels.l
  FloorVisplanes.l
  CeilingVisplanes.l
  FloorPixels.l
  CeilingPixels.l
  FindCalls.l
  FindReuse.l
  FindCreate.l
  CheckCalls.l
  CheckMerges.l
  CheckSplits.l
  MarkCeilingCalls.l
  MarkFloorCalls.l
  MarkCeilingBands.l
  MarkFloorBands.l
  ClipMinValue.l
  ClipMaxValue.l
  ClipValueCount.l
  TimelineVisits.l
  TimelineEvents.l
  ZeroSpanVisits.l
  SkyFindVisits.l
  RegularFindVisits.l
  TimelineMarkedCeilingColumns.l
  TimelineMarkedFloorColumns.l
  TimelineStoredCeilingBands.l
  TimelineStoredFloorBands.l
  WallProcessedColumns.l
  WallTextureColumnsComputed.l
  WallMiddlePixels.l
  WallUpperPixels.l
  WallLowerPixels.l
  WallDrawnPixels.l
  WallMiddleRanges.l
  WallUpperRanges.l
  WallLowerRanges.l
  WallDrawRanges.l
  WallEmptyColumns.l
  WallClippedColumns.l
  WallOutOfFrameColumns.l
  WallTextureSamples.l
  WallUncoveredTexels.l
  WallShortHeightFallbacks.l
  WallCoveredPixels.l
  WallSourceOverlaps.l
  WallSourceOverlapsVerified.l
  ProvenanceEnabled.l
  ProvenanceAllocations.l
  ProvenanceBytes.q
  NonZeroBytes.l
  ZeroBytes.l
  ComposedTextures.l
  RequestedReferences.l
  ReusedReferences.l
  MaskedMidSpans.l
  ShortTextures.l
  TextureCacheAllocations.l
  FlatCacheCount.l
  FlatCacheCapacity.l
  FlatCacheRequestedReferences.l
  FlatCacheUniqueFlats.l
  FlatCacheLoadedFlats.l
  FlatCacheAllocations.l
  PlaneFrameAllocations.l
  TimelineAllocations.l
  ZLightAllocations.l
  WallTableAllocations.l
  VisibilityAllocations.l
  ClipAllocations.l
  FrameAllocations.l
  CoverageAllocations.l
  MetadataAllocations.l
  Allocations.l
  VisitedNodes.l
  VisitedSubsectors.l
  ProcessedSegs.l
  EmittedFragments.l
  SolidCandidates.l
  PassCandidates.l
  BboxTests.l
  BboxOccluded.l
  OcclusionSkips.l
  Hash.q
  FrameWidth.l
  FrameHeight.l
  ; M4-02 sky extension; all zero in legacy --show-planes mode.
  SkyEnabled.l
  SkyEpisode.l
  SkyTextureIndex.l
  SkyTextureWidth.l
  SkyTextureHeight.l
  SkyWidthMask.l
  SkyComposed.l
  SkyTextureAllocations.l
  SkyMaskAllocations.l
  SkyNonEmptyVisplanes.l
  SkyEmptyVisplanes.l
  SkyMarkedBands.l
  SkyMarkedPixels.l
  SkyDrawnBands.l
  SkyDrawnPixels.l
  SkySampledTexels.l
  SkyShortHeightFallbacks.l
  SkyUncoveredTexels.l
  SkyOverlapAttempts.l
  SkyOutOfBoundsAttempts.l
  SkyWallUnique.l
  SkyRegularUnique.l
  SkySkyUnique.l
  SkyUncoveredPixels.l
  SkyMaskBytes.q
  ; M4-03 masked drawseg overlay; all zero in legacy modes.
  MaskedEnabled.l
  DrawSegCount.l
  DrawSegMaskedRecords.l
  DrawSegMaskedCells.l
  DrawSegCapturedColumns.l
  DrawSegConsumedColumns.l
  DrawSegPendingColumns.l
  DrawSegSilNone.l
  DrawSegSilTop.l
  DrawSegSilBottom.l
  DrawSegSilBoth.l
  DrawSegTopSnapshots.l
  DrawSegBottomSnapshots.l
  DrawSegConstantTop.l
  DrawSegConstantBottom.l
  DrawSegRecordBytes.q
  DrawSegClipBytes.q
  DrawSegPendingBytes.q
  DrawSegTotalBytes.q
  DrawSegAllocations.l
  MaskedCacheCount.l
  MaskedCacheDirectTextures.l
  MaskedCacheFallbackTextures.l
  MaskedCacheDirectColumns.l
  MaskedCacheFallbackColumns.l
  MaskedCacheDirectPosts.l
  MaskedCacheFallbackRuns.l
  MaskedCacheDataBytes.q
  MaskedCachePeakBytes.q
  MaskedCacheAllocations.l
  MaskedProcessedRecords.l
  MaskedProcessedColumns.l
  MaskedSkippedConsumed.l
  MaskedEmptyColumns.l
  MaskedPosts.l
  MaskedPostRows.l
  MaskedWrites.l
  MaskedUniquePixels.l
  MaskedRepeatedWrites.l
  MaskedOutOfPostSamples.l
  MaskedOutOfPostRecordCount.l
  MaskedOutOfPostRecords.MaskedOutOfPostSample[#MASKEDDRAW_OutOfPostCapacity]
  MaskedClippedPosts.l
  MaskedClampedRows.l
  MaskedOffscreenRows.l
  MaskedBaseWall.l
  MaskedBaseRegular.l
  MaskedBaseSky.l
  MaskedBaseUncovered.l
  MaskedChangedBytes.l
  MaskedOutsideOverlayDiff.l
  MaskedOverlayBytes.q
  MaskedBaseCopyBytes.q
  MaskedBaseHash.q
  MaskedFinalHash.q
  MaskedOverlayAllocations.l
  ; M4-04 sprite overlay extension; all zero in legacy modes.
  SpriteEnabled.l
  SpriteThings.l
  SpriteAdmitted.l
  SpriteListed.l
  SpriteFilteredStart.l
  SpriteFilteredDeathmatch.l
  SpriteFilteredMultiplayer.l
  SpriteFilteredSkill.l
  SpriteFilteredNoSector.l
  SpriteRejectedNonpositive.l
  SpriteRejectedCommercialOnly.l
  SpriteSectorVisits.l
  SpriteUniqueSectors.l
  SpriteDuplicateVisits.l
  SpriteZeroSpanVisits.l
  SpriteProjected.l
  SpriteVisible.l
  SpriteRejectedNear.l
  SpriteRejectedSide.l
  SpriteRejectedOffRight.l
  SpriteRejectedOffLeft.l
  SpriteRejectedEmpty.l
  SpriteRejectedBadScale.l
  SpriteRequestCount.l
  SpriteFrameSetCount.l
  SpriteCacheCount.l
  SpriteCachePosts.l
  SpriteCacheColumnBytes.q
  SpriteCachePostBytes.q
  SpriteCacheDataBytes.q
  SpriteCachePeakBytes.q
  SpriteCacheAllocations.l
  SpriteDrawn.l
  SpriteEmpty.l
  SpriteProcessedColumns.l
  SpritePosts.l
  SpritePostRows.l
  SpriteWrites.l
  SpriteUniquePixels.l
  SpriteRepeatedWrites.l
  SpriteFullbrightPixels.l
  SpriteFuzzPixels.l
  SpriteClippedPosts.l
  SpriteEmptyPosts.l
  SpriteOffscreenRows.l
  SpriteClampedRows.l
  SpriteOutOfPostSamples.l
  SpriteOutOfPostRecordCount.l
  SpriteOutOfPostRecords.SpriteOutOfPostSample[#SPRITEDRAW_OutOfPostCapacity]
  SpriteDrawsegsScanned.l
  SpriteTopAssigned.l
  SpriteBottomAssigned.l
  SpriteTieSideChecks.l
  SpriteTieSideTrue.l
  SpriteTieSideFalse.l
  SpriteMaskedPartialCalls.l
  SpriteMaskedPartialColumns.l
  SpriteMaskedPartialConsumed.l
  SpriteMaskedFinalCalls.l
  SpriteMaskedFinalColumns.l
  SpriteMaskedFinalConsumed.l
  SpriteMaskedSkippedConsumed.l
  SpriteOverlayBytes.q
  SpriteUnionUnique.l
  SpriteMaskedIntersection.l
  SpriteOutsideDiff.l
  SpriteMaskErrors.l
  SpriteChangedBytes.l
  SpriteUnionAllocations.l
  SpriteWorkBytes.q
  SpriteAllocations.l
  ; M4-05 static player-weapon PSprites; all zero in legacy modes.
  PSpriteEnabled.l
  PSpriteSuppressed.l
  PSpriteWeaponId.l
  PSpriteFlashEnabled.l
  PSpriteActiveSlots.l
  PSpriteSector.l
  PSpriteSectorLight.l
  PSpriteLightNum.l
  PSpriteExtraLight.l
  PSpriteInvisibility.l
  PSpriteFuzzActive.l
  PSpriteWeaponState.l
  PSpriteFlashState.l
  PSpriteWeaponPatch.l
  PSpriteFlashPatch.l
  PSpriteWeaponFrame.l
  PSpriteFlashFrame.l
  PSpriteWeaponFlip.l
  PSpriteFlashFlip.l
  PSpriteWeaponSX.l
  PSpriteFlashSX.l
  PSpriteWeaponSY.l
  PSpriteFlashSY.l
  PSpriteWeaponX1Raw.l
  PSpriteWeaponX2Raw.l
  PSpriteFlashX1Raw.l
  PSpriteFlashX2Raw.l
  PSpriteWeaponX1.l
  PSpriteWeaponX2.l
  PSpriteFlashX1.l
  PSpriteFlashX2.l
  PSpriteWeaponScale.l
  PSpriteFlashScale.l
  PSpriteWeaponXiscale.l
  PSpriteFlashXiscale.l
  PSpriteWeaponStartFrac.l
  PSpriteFlashStartFrac.l
  PSpriteWeaponTextureMid.l
  PSpriteFlashTextureMid.l
  PSpriteWeaponLightMap.l
  PSpriteFlashLightMap.l
  PSpriteWeaponVisible.l
  PSpriteFlashVisible.l
  PSpriteWeaponDrawn.l
  PSpriteFlashDrawn.l
  PSpriteCacheCount.l
  PSpriteCachePosts.l
  PSpriteCacheColumnBytes.q
  PSpriteCachePostBytes.q
  PSpriteCacheDataBytes.q
  PSpriteCachePeakBytes.q
  PSpriteCacheAllocations.l
  PSpriteWeaponWrites.l
  PSpriteWeaponUnique.l
  PSpriteWeaponRepeated.l
  PSpriteWeaponFullbright.l
  PSpriteWeaponFuzz.l
  PSpriteWeaponClipped.l
  PSpriteWeaponEmpty.l
  PSpriteWeaponOffscreen.l
  PSpriteWeaponClamped.l
  PSpriteWeaponOutOfPost.l
  PSpriteFlashWrites.l
  PSpriteFlashUnique.l
  PSpriteFlashRepeated.l
  PSpriteFlashFullbright.l
  PSpriteFlashFuzz.l
  PSpriteFlashClipped.l
  PSpriteFlashEmpty.l
  PSpriteFlashOffscreen.l
  PSpriteFlashClamped.l
  PSpriteFlashOutOfPost.l
  PSpriteWeaponColumns.l
  PSpriteFlashColumns.l
  PSpriteWeaponPosts.l
  PSpriteFlashPosts.l
  PSpriteWeaponPostRows.l
  PSpriteFlashPostRows.l
  PSpriteIntersection.l
  PSpriteUnionUnique.l
  PSpriteTotalWrites.l
  PSpriteTotalRepeated.l
  PSpriteOutsideDiff.l
  PSpriteMaskErrors.l
  PSpriteChangedBytes.l
  PSpriteOverlayBytes.q
  PSpriteBaseHash.q
  PSpriteFinalHash.q
  PSpriteWorkBytes.q
  PSpriteAllocations.l
  PSpriteFuzzStart.l
  PSpriteFuzzEnd.l
  ; M4-06 frozen animation snapshot provenance. Legacy frames publish zeros.
  AnimEnabled.l
  AnimLevelTime.l
  AnimTextureCycles.l
  AnimFlatCycles.l
  AnimTextureMapped.l
  AnimTextureChanged.l
  AnimFlatMapped.l
  AnimFlatChanged.l
  AnimOverlapEntries.l
  AnimTranslatedWallRefs.l
  AnimTranslatedMiddle.l
  AnimTranslatedTop.l
  AnimTranslatedBottom.l
  AnimTranslatedFlatRefs.l
  AnimTranslatedFlatPixels.l
  AnimTranslatedFloorPixels.l
  AnimTranslatedCeilingPixels.l
  AnimTranslatedMaskedRefs.l
  AnimAllocations.l
  AnimTableBytes.q
  AnimTableHash.q
EndStructure

Global gPlaneRenderMain_LastError.s = ""

Procedure PlaneRenderSetError(Message.s)
  gPlaneRenderMain_LastError = Message
EndProcedure

Procedure.s PlaneRenderLastError()
  ProcedureReturn gPlaneRenderMain_LastError
EndProcedure

Declare.i PlaneRenderFailureFinalize(*Result.PlaneRenderResult, FailureText.s)

Procedure.i PlaneRenderResultIsValid(*Result.PlaneRenderResult)
  ProcedureReturn Bool(*Result <> 0 And *Result\Magic = #PLANERENDER_Magic)
EndProcedure

; Idempotent empty reusable result: frees only the recognized numeric plan arrays
; (never pointers inside the numeric records). Foreign Magic or unexplained
; pointers are rejected, not freed.
Procedure.i PlaneRenderResultReset(*Result.PlaneRenderResult)
  If *Result = 0
    PlaneRenderSetError("Plane render result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Result\Magic = #PLANERENDER_Magic
    If *Result\Plans <> 0
      FreeMemory(*Result\Plans)
    EndIf
    If *Result\TexturePlans <> 0
      FreeMemory(*Result\TexturePlans)
    EndIf
  ElseIf *Result\Magic <> 0
    PlaneRenderSetError("Plane render result has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Result\Plans <> 0 Or *Result\TexturePlans <> 0
    PlaneRenderSetError("Plane render result has an unexplained metadata pointer without a Magic value.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Result, Int(SizeOf(PlaneRenderResult)), 0)
  *Result\Magic = #PLANERENDER_Magic
  *Result\Ready = 0
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Independent canonical frame byte audit (verification/statistics only)
; ---------------------------------------------------------------------------

Procedure.i PlaneRenderFrameByteAudit(*FrameBuffer.FrameBuffer,
                                      *NonZeroBytes.Long, *ZeroBytes.Long)
  Protected byteIndex.i
  Protected value.i
  Protected nonzero.l = 0

  PlaneRenderSetError("")
  If *FrameBuffer = 0 Or *FrameBuffer\Magic <> #FRAMEBUFFER_Magic Or
     *FrameBuffer\Width <> #PLANERENDER_FrameWidth Or
     *FrameBuffer\Height <> #PLANERENDER_FrameHeight Or
     *FrameBuffer\PixelCount <> #PLANERENDER_FramePixelCount Or *FrameBuffer\Pixels = 0
    PlaneRenderSetError("Plane render byte audit: framebuffer is not the exact 320x200 plane.")
    ProcedureReturn #False
  EndIf

  For byteIndex = 0 To #PLANERENDER_FramePixelCount - 1
    value = PeekA(*FrameBuffer\Pixels + byteIndex)
    If value <> 0
      nonzero + 1
    EndIf
  Next
  If *NonZeroBytes <> 0
    PokeL(*NonZeroBytes, nonzero)
  EndIf
  If *ZeroBytes <> 0
    PokeL(*ZeroBytes, Int(#PLANERENDER_FramePixelCount) - nonzero)
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; Explicit 64,000-byte wall-coverage audit: every byte must be 0 or 1; the count
; of nonzero cells is the number of distinct wall-painted pixels. A plane draw
; pixel with a nonzero coverage cell aborts inside PlaneDrawOneSpan, so success
; proves no plane overwrote a wall column.
Procedure.i PlaneRenderCoverageAudit(*Coverage.Byte, *CoveredPixels.Long)
  Protected cellIndex.i
  Protected value.i
  Protected covered.l = 0

  PlaneRenderSetError("")
  If *Coverage = 0 Or *CoveredPixels = 0
    PlaneRenderSetError("Plane coverage audit: coverage/result pointer is null.")
    ProcedureReturn #False
  EndIf
  For cellIndex = 0 To Int(#PLANERENDER_CoverageBytes) - 1
    value = PeekA(*Coverage + cellIndex)
    If value <> #WALLCOVER_None And value <> #WALLCOVER_Wall And
       value <> #WALLCOVER_ClosedTop And value <> #WALLCOVER_ClosedBottom
      PlaneRenderSetError("Plane coverage audit: coverage byte is not a recognized wall code at cell " +
                          Str(cellIndex) + ": " + Str(value) + ".")
      ProcedureReturn #False
    EndIf
    If value <> #WALLCOVER_None
      covered + 1
    EndIf
  Next
  *CoveredPixels\l = covered
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; Independent masked-overlay audit. The overlay mask must be 0/1; every unique
; overlay pixel is classified against the immutable base wall/regular/sky masks,
; intersections must sum to the unique count, bytes outside the overlay must be
; unchanged against the pre-overlay copy, and changed bytes are inside it.
Procedure.i PlaneRenderMaskedOverlayAudit(*Frame.FrameBuffer, *BaseCopy.Byte,
                                          *Overlay.Byte,
                                          *WallMask.Byte, *PlaneMask.Byte,
                                          *SkyMask.Byte,
                                          *Unique.Long, *BaseWall.Long,
                                          *BaseRegular.Long, *BaseSky.Long,
                                          *BaseUncovered.Long, *Changed.Long,
                                          *OutsideDiff.Long, *MaskErrors.Long)
  Protected cell.i
  Protected overlayValue.i
  Protected wallValue.i
  Protected planeValue.i
  Protected skyValue.i
  Protected unique.l = 0
  Protected baseWall.l = 0
  Protected baseRegular.l = 0
  Protected baseSky.l = 0
  Protected baseUncovered.l = 0
  Protected changed.l = 0
  Protected outsideDiff.l = 0
  Protected maskErrors.l = 0

  PlaneRenderSetError("")
  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> #PLANERENDER_FrameWidth Or *Frame\Height <> #PLANERENDER_FrameHeight Or
     *Frame\PixelCount <> #PLANERENDER_FramePixelCount Or *Frame\Pixels = 0 Or
     *BaseCopy = 0 Or *Overlay = 0 Or *WallMask = 0
    PlaneRenderSetError("Masked overlay audit: frame/base/overlay/mask is not initialized.")
    ProcedureReturn #False
  EndIf
  For cell = 0 To Int(#PLANERENDER_FramePixelCount) - 1
    overlayValue = PeekA(*Overlay + cell)
    If overlayValue <> 0 And overlayValue <> 1
      maskErrors + 1
      overlayValue = 0
    EndIf
    If overlayValue = 1
      If PeekA(*Frame\Pixels + cell) <> PeekA(*BaseCopy + cell)
        changed + 1
      EndIf
      unique + 1
      wallValue = PeekA(*WallMask + cell)
      planeValue = 0
      skyValue = 0
      If *PlaneMask <> 0
        planeValue = PeekA(*PlaneMask + cell)
      EndIf
      If *SkyMask <> 0
        skyValue = PeekA(*SkyMask + cell)
      EndIf
      If wallValue <> #WALLCOVER_None And wallValue <> #WALLCOVER_Wall And
         wallValue <> #WALLCOVER_ClosedTop And wallValue <> #WALLCOVER_ClosedBottom
        maskErrors + 1
        wallValue = 0
      EndIf
      If planeValue <> 0 And planeValue <> 1
        maskErrors + 1
        planeValue = 0
      EndIf
      If skyValue <> 0 And skyValue <> 1
        maskErrors + 1
        skyValue = 0
      EndIf
      If wallValue <> 0
        baseWall + 1
      ElseIf planeValue <> 0
        baseRegular + 1
      ElseIf skyValue <> 0
        baseSky + 1
      Else
        baseUncovered + 1
      EndIf
    Else
      If PeekA(*Frame\Pixels + cell) <> PeekA(*BaseCopy + cell)
        outsideDiff + 1
      EndIf
    EndIf
  Next
  If baseWall + baseRegular + baseSky + baseUncovered <> unique
    PlaneRenderSetError("Masked overlay audit: base intersections do not sum to the unique overlay pixels.")
    ProcedureReturn #False
  EndIf
  If *Unique <> 0
    PokeL(*Unique, unique)
  EndIf
  If *BaseWall <> 0
    PokeL(*BaseWall, baseWall)
  EndIf
  If *BaseRegular <> 0
    PokeL(*BaseRegular, baseRegular)
  EndIf
  If *BaseSky <> 0
    PokeL(*BaseSky, baseSky)
  EndIf
  If *BaseUncovered <> 0
    PokeL(*BaseUncovered, baseUncovered)
  EndIf
  If *Changed <> 0
    PokeL(*Changed, changed)
  EndIf
  If *OutsideDiff <> 0
    PokeL(*OutsideDiff, outsideDiff)
  EndIf
  If *MaskErrors <> 0
    PokeL(*MaskErrors, maskErrors)
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Transactional combined wall + plane frame build
; ---------------------------------------------------------------------------

; One complete combined frame. *Target remains byte-for-byte unchanged on every
; failure; success replaces it by a newly owned canonical index plane. Result
; publishes only copied numeric metadata/counters/hash. The caller-owned
; PlaneFrame/Timeline are used internally and reset before return.
Procedure.i PlaneRenderFrame(*Level.MapLevel, *View.WallView,
                             *Projection.Projection,
                             *Flats.FlatCatalog,
                             *Textures.TextureCatalog,
                             *Colormap.ColormapSet,
                             *Target.FrameBuffer,
                             *Result.PlaneRenderResult,
                             RequirePlanePixels.i = #False,
                             *Trace.PlaneSpanTrace = 0,
                             *Sky.SkyConfig = 0,
                             *Masked.MaskedRenderConfig = 0,
                             *Sprite.SpriteRenderConfig = 0,
                             *PSprite.PSpriteRenderConfig = 0,
                             *Anim.PicAnimFrame = 0,
                             *OverlapTrace.PlaneOverlapTrace = 0)
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected cameraHeading.q = 0
  Protected cameraViewZ.l = 0
  Protected spanCount.l = 0
  Protected segmentCount.l = 0
  Protected legacyBytes.q
  Protected textureBytes.q
  Protected legacyMemory.i = 0
  Protected textureMemory.i = 0
  Protected visibility.WallVisibilityResult
  Protected planeFrame.PlaneFrame
  Protected timeline.WallPlaneTimeline
  Protected visibleSpan.WallSpan
  Protected spanSub.l = 0
  Protected spanSeg.l = 0
  Protected spanLine.l = 0
  Protected spanSide.l = 0
  Protected spanFront.l = 0
  Protected spanBack.l = 0
  Protected spanFirst.l = 0
  Protected spanLast.l = 0
  Protected spanKind.l = 0
  Protected *plan.WallSpanPlan
  Protected *texturePlan.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected table.WallScalelightTable
  Protected zlight.PlaneZLightTable
  Protected cache.WallTextureCache
  Protected flatsCache.PlaneFlatCache
  Protected wallTally.WallTextureDrawTally
  Protected planeTally.PlaneDrawTally
  Protected frame.FrameBuffer
  Protected *coverage.Byte = 0
  Protected coverageMemory.i = 0
  Protected clipStarted.i = #False
  Protected tableStarted.i = #False
  Protected zlightStarted.i = #False
  Protected cacheStarted.i = #False
  Protected flatCacheStarted.i = #False
  Protected wallClipStarted.i = #False
  Protected frameStarted.i = #False
  Protected coverageStarted.i = #False
  Protected visibilityStarted.i = #False
  Protected planCount.l = 0
  Protected texturePlanCount.l = 0
  Protected spanHash.q = 0
  Protected explicitAllocations.l = 0
  Protected allocationTotal.l = 0
  Protected visibilityAllocations.l = 0
  Protected clipAllocations.l = 0
  Protected tableAllocCount.l = 0
  Protected zlightAllocCount.l = 0
  Protected frameAllocCount.l = 0
  Protected coverageAllocCount.l = 0
  Protected metadataAllocations.l = 0
  Protected cacheCount.l = 0
  Protected cacheCapacity.l = 0
  Protected cacheRequestedReferences.l = 0
  Protected cacheReusedReferences.l = 0
  Protected cacheMaskedMidSpans.l = 0
  Protected cacheShortTextures.l = 0
  Protected cacheAllocations.l = 0
  Protected cacheTempBytes.q = 0
  Protected cachePlaneBytes.q = 0
  Protected cachePeakBytes.q = 0
  Protected flatCacheCount.l = 0
  Protected flatCacheCapacity.l = 0
  Protected flatCacheRequested.l = 0
  Protected flatCacheUnique.l = 0
  Protected flatCacheLoaded.l = 0
  Protected flatCacheAllocCount.l = 0
  Protected planeFrameAllocCount.l = 0
  Protected timelineAllocCount.l = 0
  Protected wallCoveredPixels.l = 0
  Protected wallSourceOverlaps.l = 0
  Protected wallSourceOverlapsVerified.l = 0
  Protected producerSpan.l = 0
  Protected provenanceNeeded.i = #False
  Protected *wallProducers.Long = 0
  Protected wallProducersMemory.i = 0
  Protected wallProducersAllocCount.l = 0
  Protected wallProducersBytes.q = 0
  Protected nonzeroBytes.l = 0
  Protected zeroBytes.l = 0
  ; M4-02 sky locals.
  Protected skyRequested.i = #False
  Protected skyDrawEnabled.i = #False
  Protected localSkyConfig.SkyConfig
  Protected skyCache.SkyTextureCache
  Protected skyCacheStarted.i = #False
  Protected skyTally.SkyDrawTally
  Protected skyContext.SkyDrawContext
  Protected skyCoverageMemory.i = 0
  Protected planeCoverageMemory.i = 0
  Protected skyMaskAllocCount.l = 0
  Protected skyBandsScan.l = 0
  Protected skyPixelsScan.l = 0
  Protected skyNonEmpty.l = 0
  Protected skyEmpty.l = 0
  Protected skyMarkedBands.l = 0
  Protected skyMarkedPixels.l = 0
  Protected skyDrawnBands.l = 0
  Protected skyDrawnPixels.l = 0
  Protected skySampledTexels.l = 0
  Protected skyShortFallbacks.l = 0
  Protected skyUncoveredTexels.l = 0
  Protected skyOverlapAttempts.l = 0
  Protected skyOutOfBounds.l = 0
  Protected skyWallUnique.l = 0
  Protected skyRegularUnique.l = 0
  Protected skySkyUnique.l = 0
  Protected skyUncoveredPixels.l = 0
  Protected skyMaskOverlaps.l = 0
  Protected skyMaskBytes.q = 0
  Protected *skyContextPtr.SkyDrawContext = 0
  Protected *planeCoveragePtr.Byte = 0
  ; M4-03 masked drawseg overlay locals.
  Protected maskedRequested.i = #False
  Protected testFailureStage.l = 0
  Protected probeRequested.i = #False
  Protected *probe.MaskedRenderProbe = 0
  Protected maskedEnabled.i = #False
  Protected drawSegs.DrawSegFrame
  Protected maskedCache.MaskedTextureCache
  Protected maskedTally.MaskedDrawTally
  Protected drawSegStarted.i = #False
  Protected maskedCacheStarted.i = #False
  Protected maskedTallyStarted.i = #False
  Protected *overlay.Byte = 0
  Protected overlayMemory.i = 0
  Protected *baseCopy.Byte = 0
  Protected baseCopyMemory.i = 0
  Protected overlayAllocCount.l = 0
  Protected planeCoverageForMasked.i = #False
  Protected drawSegCount.l = 0
  Protected drawSegMaskedRecords.l = 0
  Protected drawSegMaskedCells.l = 0
  Protected drawSegCaptured.l = 0
  Protected drawSegConsumed.l = 0
  Protected drawSegPending.l = 0
  Protected drawSegSilNone.l = 0
  Protected drawSegSilTop.l = 0
  Protected drawSegSilBottom.l = 0
  Protected drawSegSilBoth.l = 0
  Protected drawSegTopSnapshots.l = 0
  Protected drawSegBottomSnapshots.l = 0
  Protected drawSegConstantTop.l = 0
  Protected drawSegConstantBottom.l = 0
  Protected drawSegRecordBytes.q = 0
  Protected drawSegClipBytes.q = 0
  Protected drawSegPendingBytes.q = 0
  Protected drawSegTotalBytes.q = 0
  Protected drawSegAllocCount.l = 0
  Protected maskedCacheCount.l = 0
  Protected maskedCacheDirectTextures.l = 0
  Protected maskedCacheFallbackTextures.l = 0
  Protected maskedCacheDirectColumns.l = 0
  Protected maskedCacheFallbackColumns.l = 0
  Protected maskedCacheDirectPosts.l = 0
  Protected maskedCacheFallbackRuns.l = 0
  Protected maskedCacheDataBytes.q = 0
  Protected maskedCachePeakBytes.q = 0
  Protected maskedCacheAllocCount.l = 0
  Protected maskedProcessedRecords.l = 0
  Protected maskedProcessedColumns.l = 0
  Protected maskedSkippedConsumed.l = 0
  Protected maskedEmptyColumns.l = 0
  Protected maskedPosts.l = 0
  Protected maskedPostRows.l = 0
  Protected maskedWrites.l = 0
  Protected maskedUniquePixels.l = 0
  Protected maskedRepeatedWrites.l = 0
  Protected maskedOutOfPostSamples.l = 0
  Protected maskedClippedPosts.l = 0
  Protected maskedClampedRows.l = 0
  Protected maskedOffscreenRows.l = 0
  Protected maskedBaseWall.l = 0
  Protected maskedBaseRegular.l = 0
  Protected maskedBaseSky.l = 0
  Protected maskedBaseUncovered.l = 0
  Protected maskedChangedBytes.l = 0
  Protected maskedOutsideDiff.l = 0
  Protected maskedMaskErrors.l = 0
  Protected maskedBaseHash.q = 0
  Protected maskedFinalHash.q = 0
  Protected drawSegIndex.l
  Protected drawSegRecord.DrawSegRecord
  ; M4-04 sprite overlay locals.
  Protected spriteRequested.i = #False
  Protected spriteTestStage.l = 0
  Protected *spriteConfigPtr.SpriteRenderConfig = 0
  Protected spriteResult.SpriteRenderResult
  Protected spriteStarted.i = #False
  Protected spriteReqCount.l = 0
  Protected *spriteReqPtr.Long = 0
  Protected spriteMaskMemory.i = 0
  Protected spriteUnionMemory.i = 0
  Protected spriteMaskAllocCount.l = 0
  Protected spriteUnionUnique.l = 0
  Protected spriteMaskedIntersection.l = 0
  Protected spriteOutsideDiff.l = 0
  Protected spriteMaskErrors.l = 0
  Protected spriteChangedBytes.l = 0
  Protected spriteBaseWall.l = 0
  Protected spriteBaseRegular.l = 0
  Protected spriteBaseSky.l = 0
  Protected spriteBaseUncovered.l = 0
  Protected spriteThings.l = 0
  Protected spriteAdmitted.l = 0
  Protected spriteListed.l = 0
  Protected spriteFilteredStart.l = 0
  Protected spriteFilteredDeathmatch.l = 0
  Protected spriteFilteredMultiplayer.l = 0
  Protected spriteFilteredSkill.l = 0
  Protected spriteFilteredNoSector.l = 0
  Protected spriteRejectedNonpositive.l = 0
  Protected spriteRejectedCommercial.l = 0
  Protected spriteSectorVisits.l = 0
  Protected spriteUniqueSectors.l = 0
  Protected spriteDuplicateVisits.l = 0
  Protected spriteZeroSpanVisits.l = 0
  Protected spriteProjected.l = 0
  Protected spriteVisible.l = 0
  Protected spriteRejectedNear.l = 0
  Protected spriteRejectedSide.l = 0
  Protected spriteRejectedOffRight.l = 0
  Protected spriteRejectedOffLeft.l = 0
  Protected spriteRejectedEmpty.l = 0
  Protected spriteRejectedBadScale.l = 0
  Protected spriteRequestCount.l = 0
  Protected spriteFrameSetCount.l = 0
  Protected spriteCacheCount.l = 0
  Protected spriteCacheCapacity.l = 0
  Protected spriteCacheRequested.l = 0
  Protected spriteCacheReused.l = 0
  Protected spriteCacheColumns.l = 0
  Protected spriteCachePosts.l = 0
  Protected spriteCacheColumnBytes.q = 0
  Protected spriteCachePostBytes.q = 0
  Protected spriteCacheDataBytes.q = 0
  Protected spriteCachePeakBytes.q = 0
  Protected spriteCacheAllocCount.l = 0
  Protected spriteWorkBytes.q = 0
  Protected spriteAllocCount.l = 0
  Protected spriteVisAllocCount.l = 0
  Protected spriteCacheAllocTotal.l = 0
  Protected spriteMaskBytes.q = 0
  Protected spriteUnionBytes.q = 0
  Protected spriteBaseHash.q = 0
  Protected spriteFinalHash.q = 0
  Protected spriteMaskCount.l = 0
  Protected maskedMaskCount.l = 0
  Protected cell.i
  Protected spriteBit.i
  Protected maskedBit.i
  Protected unionBit.i
  ; M4-05 PSprite overlay locals.
  Protected pspriteRequested.i = #False
  Protected pspriteTestStage.l = 0
  Protected *pspriteConfigPtr.PSpriteRenderConfig = 0
  Protected pspriteModel.PSpriteRenderResult
  Protected pspriteDrawResult.PSpriteDrawResult
  Protected pspriteStarted.i = #False
  Protected pspriteBaseMemory.i = 0
  Protected pspriteWeaponMemory.i = 0
  Protected pspriteFlashMemory.i = 0
  Protected pspriteUnionMemory.i = 0
  Protected *pspriteBase.Byte = 0
  Protected pspriteBaseHash.q = 0
  Protected pspriteFinalHash.q = 0
  Protected pspriteFuzzStart.l = 0
  Protected pspriteWorkBytes.q = 0
  Protected pspriteAllocCount.l = 0
  ; M4-06 animation snapshot locals.
  Protected animEnabled.l = 0
  Protected animLevelTime.l = 0
  Protected animTextureCycles.l = 0
  Protected animFlatCycles.l = 0
  Protected animTextureMapped.l = 0
  Protected animTextureChanged.l = 0
  Protected animFlatMapped.l = 0
  Protected animFlatChanged.l = 0
  Protected animOverlapEntries.l = 0
  Protected animTranslatedWallRefs.l = 0
  Protected animTranslatedMiddle.l = 0
  Protected animTranslatedTop.l = 0
  Protected animTranslatedBottom.l = 0
  Protected maskedTranslatedRefs.l = 0
  Protected animAllocations.l = 0
  Protected animTableBytes.q = 0
  Protected animTableHash.q = 0

  ; Counters copied from the caller-owned plane/timeline frames before reset.
  Protected visplanes.l = 0
  Protected drawScanned.l = 0
  Protected regularVisplanes.l = 0
  Protected skyVisplanes.l = 0
  Protected emptyVisplanes.l = 0
  Protected populatedVisplanes.l = 0
  Protected skyDeferredBands.l = 0
  Protected skyDeferredPixels.l = 0
  Protected planeSpans.l = 0
  Protected planePixels.l = 0
  Protected planeOpenedRows.l = 0
  Protected planeClosedRows.l = 0
  Protected planeRowCacheHits.l = 0
  Protected planeRowCacheMisses.l = 0
  Protected planeColormapTexels.l = 0
  Protected floorVisplanes.l = 0
  Protected ceilingVisplanes.l = 0
  Protected floorPixels.l = 0
  Protected ceilingPixels.l = 0
  Protected findCalls.l = 0
  Protected findReuse.l = 0
  Protected findCreate.l = 0
  Protected checkCalls.l = 0
  Protected checkMerges.l = 0
  Protected checkSplits.l = 0
  Protected markCeilingCalls.l = 0
  Protected markFloorCalls.l = 0
  Protected markCeilingBands.l = 0
  Protected markFloorBands.l = 0
  Protected clipMinValue.l = 0
  Protected clipMaxValue.l = 0
  Protected clipValueCount.l = 0
  Protected timelineVisits.l = 0
  Protected timelineEvents.l = 0
  Protected zeroSpanVisits.l = 0
  Protected skyFindVisits.l = 0
  Protected regularFindVisits.l = 0
  Protected timelineMarkCeilingColumns.l = 0
  Protected timelineMarkFloorColumns.l = 0
  Protected timelineStoredCeilingBands.l = 0
  Protected timelineStoredFloorBands.l = 0
  Protected visitedNodes.l = 0
  Protected visitedSubsectors.l = 0
  Protected processedSegs.l = 0
  Protected emittedFragments.l = 0
  Protected solidCandidates.l = 0
  Protected passCandidates.l = 0
  Protected bboxTests.l = 0
  Protected bboxOccluded.l = 0
  Protected occlusionSkips.l = 0

  Protected failureText.s = ""
  Protected savedFailureText.s = ""

  PlaneRenderSetError("")
  If *Result = 0
    PlaneRenderSetError("PlaneRenderFrame: result pointer is null.")
    ProcedureReturn #False
  EndIf
  If PlaneRenderResultReset(*Result) = #False
    ProcedureReturn #False
  EndIf
  If *Target = 0
    PlaneRenderSetError("PlaneRenderFrame: target framebuffer pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Target\Magic <> 0 And *Target\Magic <> #FRAMEBUFFER_Magic
    PlaneRenderSetError("PlaneRenderFrame: target framebuffer has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If *Target\Magic = 0 And *Target\Pixels <> 0
    PlaneRenderSetError("PlaneRenderFrame: target framebuffer has an unexplained pixel pointer without a Magic value.")
    ProcedureReturn #False
  EndIf
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    PlaneRenderSetError("PlaneRenderFrame: map level is not ready.")
    ProcedureReturn #False
  EndIf
  If *View = 0 Or WallViewIsValid(*View) = #False
    PlaneRenderSetError("PlaneRenderFrame: wall view is not ready.")
    ProcedureReturn #False
  EndIf
  If *Projection = 0 Or ProjectionIsValid(*Projection) = #False
    PlaneRenderSetError("PlaneRenderFrame: projection is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Projection\Width <> #PLANERENDER_FrameWidth Or
     *Projection\ViewHeight <> #PLANERENDER_FrameHeight
    PlaneRenderSetError("PlaneRenderFrame: non-canonical 320x200 full-detail projection.")
    ProcedureReturn #False
  EndIf
  If *Flats = 0 Or *Flats\Magic <> #FLAT_CatalogMagic
    PlaneRenderSetError("PlaneRenderFrame: flat catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    PlaneRenderSetError("PlaneRenderFrame: texture catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Colormap = 0 Or *Colormap\Magic <> #COLORMAP_Magic
    PlaneRenderSetError("PlaneRenderFrame: COLORMAP is not initialized.")
    ProcedureReturn #False
  EndIf
  If PlaneColormapValidate(*Colormap, 0) = #False
    PlaneRenderSetError("PlaneRenderFrame: COLORMAP lacks classic plane/wall lighting tables: " +
                        PlaneMappingLastError())
    ProcedureReturn #False
  EndIf
  If *Trace <> 0 And PlaneSpanTraceIsValid(*Trace) = #False
    PlaneRenderSetError("PlaneRenderFrame: supplied plane span trace is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Sky <> 0
    If SkyConfigIsValid(*Sky) = #False
      PlaneRenderSetError("PlaneRenderFrame: supplied sky config is not ready.")
      ProcedureReturn #False
    EndIf
    If *Sky\Episode < 1 Or *Sky\Episode > 4 Or
       *Sky\Name <> SkyTextureNameForEpisode(*Sky\Episode)
      PlaneRenderSetError("PlaneRenderFrame: sky config episode/name is not a supported Ultimate Doom sky.")
      ProcedureReturn #False
    EndIf
    skyRequested = #True
  EndIf
  If *Masked <> 0
    If MaskedRenderConfigIsValid(*Masked) = #False
      PlaneRenderSetError("PlaneRenderFrame: supplied masked config is not ready: " + MaskedDrawLastError())
      ProcedureReturn #False
    EndIf
    maskedRequested = Bool(*Masked\Enabled <> 0)
    testFailureStage = *Masked\TestFailureStage
    If testFailureStage < 0 Or testFailureStage > 2
      PlaneRenderSetError("PlaneRenderFrame: masked test-failure stage is outside 0..2.")
      ProcedureReturn #False
    EndIf
    If *Masked\Probe <> 0
      If MaskedRenderProbeIsValid(*Masked\Probe) = #False
        PlaneRenderSetError("PlaneRenderFrame: supplied masked probe is not initialized.")
        ProcedureReturn #False
      EndIf
      probeRequested = Bool(maskedRequested)
      *probe = *Masked\Probe
    EndIf
  EndIf
  If *Sprite <> 0
    If SpriteRenderConfigIsValid(*Sprite) = #False
      PlaneRenderSetError("PlaneRenderFrame: supplied sprite config is not ready: " +
                          SpriteRenderLastError())
      ProcedureReturn #False
    EndIf
    spriteRequested = Bool(*Sprite\Enabled <> 0)
    spriteTestStage = *Sprite\TestFailureStage
    If spriteTestStage < 0 Or spriteTestStage > 5
      PlaneRenderSetError("PlaneRenderFrame: sprite test-failure stage is outside 0..5.")
      ProcedureReturn #False
    EndIf
    If spriteRequested <> 0
      If maskedRequested = 0
        PlaneRenderSetError("PlaneRenderFrame: sprite mode requires the masked-middle pass.")
        ProcedureReturn #False
      EndIf
      If skyRequested = 0
        PlaneRenderSetError("PlaneRenderFrame: sprite mode requires the episode sky pass.")
        ProcedureReturn #False
      EndIf
      If WADIsOpen() = #False
        PlaneRenderSetError("PlaneRenderFrame: sprite mode requires an open WAD.")
        ProcedureReturn #False
      EndIf
      If *Sprite\Catalog = 0 Or *Sprite\Catalog\Magic <> #SPRITE_CatalogMagic
        PlaneRenderSetError("PlaneRenderFrame: sprite catalog is not initialized.")
        ProcedureReturn #False
      EndIf
      If probeRequested <> 0
        PlaneRenderSetError("PlaneRenderFrame: legacy masked probe is not valid in sprite mode.")
        ProcedureReturn #False
      EndIf
      *spriteConfigPtr = *Sprite
    EndIf
  EndIf
  If *PSprite <> 0
    If PSpriteConfigIsValid(*PSprite) = #False
      PlaneRenderSetError("PlaneRenderFrame: supplied PSprite config is not ready: " +
                          PSpriteProjectLastError())
      ProcedureReturn #False
    EndIf
    pspriteRequested = Bool(*PSprite\Enabled <> 0)
    pspriteTestStage = *PSprite\TestFailureStage
    If pspriteTestStage < 0 Or pspriteTestStage > 9
      PlaneRenderSetError("PlaneRenderFrame: PSprite test-failure stage is outside 0..9.")
      ProcedureReturn #False
    EndIf
    If pspriteRequested <> 0
      If spriteRequested = 0
        PlaneRenderSetError("PlaneRenderFrame: PSprite mode requires the world sprite/masked pipeline.")
        ProcedureReturn #False
      EndIf
      If WADIsOpen() = #False
        PlaneRenderSetError("PlaneRenderFrame: PSprite mode requires an open WAD.")
        ProcedureReturn #False
      EndIf
      If *PSprite\Catalog = 0 Or *PSprite\Catalog\Magic <> #SPRITE_CatalogMagic
        PlaneRenderSetError("PlaneRenderFrame: PSprite sprite catalog is not initialized.")
        ProcedureReturn #False
      EndIf
      *pspriteConfigPtr = *PSprite
    EndIf
  EndIf
  If *Anim <> 0
    If PicAnimFrameIsValid(*Anim) = #False
      PlaneRenderSetError("PlaneRenderFrame: supplied picture animation frame is not ready.")
      ProcedureReturn #False
    EndIf
    If PicAnimGetStats(*Anim, @animEnabled, @animLevelTime, @animTextureCycles,
                       @animFlatCycles, 0, @animOverlapEntries,
                       @animTextureMapped, @animTextureChanged,
                       @animFlatMapped, @animFlatChanged, @animAllocations,
                       @animTableBytes, 0, @animTableHash) = #False
      PlaneRenderSetError("PlaneRenderFrame: animation statistics read failed: " + PicAnimLastError())
      ProcedureReturn #False
    EndIf
  EndIf

  If WallViewGet(*View, @cameraX, @cameraY, @cameraHeading, @cameraViewZ) = #False
    PlaneRenderSetError("PlaneRenderFrame: cannot read wall view: " + WallViewLastError())
    ProcedureReturn #False
  EndIf

  ; Exact online producer: camera and ViewZFixed flow into the unchanged M3-04
  ; near-to-far walker, with the optional plane frame/timeline chronology hooks.
  visibilityStarted = #True
  If WallVisibilityBuild(*Level, *View\Camera, *Projection, *Flats, *Textures,
                         @visibility, cameraViewZ, @planeFrame, @timeline) = #False
    failureText = "PlaneRenderFrame online visibility+plane chronology failed: " +
                  WallVisibilityLastError()
    Goto PlaneRenderFailure
  EndIf
  provenanceNeeded = Bool(@planeFrame\ProvenanceEnabled <> 0)
  spanCount = WallVisibilityCount(@visibility)
  If spanCount < 0
    failureText = "PlaneRenderFrame cannot read visibility span count: " + WallVisibilityLastError()
    Goto PlaneRenderFailure
  EndIf
  If spanCount > #PLANERENDER_MaxSpans
    failureText = "PlaneRenderFrame visibility span count " + Str(spanCount) +
                  " exceeds the renderer budget " + Str(#PLANERENDER_MaxSpans) + "."
    Goto PlaneRenderFailure
  EndIf

  If WallVisibilityGetStats(@visibility, @visitedNodes, @visitedSubsectors,
                            @processedSegs, @emittedFragments, 0, 0, 0, 0, 0, 0,
                            @solidCandidates, @passCandidates, @bboxTests, 0,
                            @bboxOccluded, 0, @occlusionSkips, 0, 0, 0,
                            @visibilityAllocations) = #False
    failureText = "PlaneRenderFrame cannot read visibility counters: " + WallVisibilityLastError()
    Goto PlaneRenderFailure
  EndIf

  ; M4-04: build static THINGS, actual-timeline sector visits, fixed projection,
  ; stable order, raw selected-PATCH cache and seg-side geometry before any pixel
  ; draw. Every owned object is local and released on success/failure.
  If spriteRequested
    spriteStarted = #True
    If SpriteRenderResultReset(@spriteResult) = #False
      failureText = "PlaneRenderFrame sprite result initialization failed: " +
                    SpriteRenderLastError()
      Goto PlaneRenderFailure
    EndIf
    spriteResult\Enabled = 1
    If WorldThingsBuild(*Level, @spriteResult\World) = #False
      failureText = "PlaneRenderFrame world THINGS build failed: " +
                    WorldThingsLastError()
      Goto PlaneRenderFailure
    EndIf
    If WorldSectorVisitsBuild(@spriteResult\World, @timeline,
                              @spriteResult\Visits) = #False
      failureText = "PlaneRenderFrame sprite sector-visit build failed: " +
                    SpriteProjectLastError()
      Goto PlaneRenderFailure
    EndIf
    If SpriteProjectBuild(@spriteResult\World, @spriteResult\Visits,
                          *View, *Projection, *spriteConfigPtr\Catalog,
                          @spriteResult\Visible) = #False
      failureText = "PlaneRenderFrame sprite projection/sort failed: " +
                    SpriteProjectLastError()
      Goto PlaneRenderFailure
    EndIf
    spriteReqCount = SpriteVisSetRequestCount(@spriteResult\Visible)
    *spriteReqPtr = SpriteVisSetRequestPtr(@spriteResult\Visible)
    If spriteReqCount < 0 Or (spriteReqCount > 0 And *spriteReqPtr = 0)
      failureText = "PlaneRenderFrame selected sprite-PATCH request list is unavailable."
      Goto PlaneRenderFailure
    EndIf
    If SpritePatchCacheBuild(@spriteResult\Cache, *spriteReqPtr,
                             spriteReqCount) = #False
      failureText = "PlaneRenderFrame sprite PATCH cache build failed: " +
                    SpritePatchCacheLastError()
      Goto PlaneRenderFailure
    EndIf
    If SpriteDrawPrepare(*Level, @spriteResult\Context) = #False
      failureText = "PlaneRenderFrame sprite seg-geometry preparation failed: " +
                    SpriteDrawLastError()
      Goto PlaneRenderFailure
    EndIf

    If WorldThingsGetStats(@spriteResult\World, @spriteThings, @spriteAdmitted,
                            @spriteListed, 0, @spriteFilteredStart,
                            @spriteFilteredDeathmatch, @spriteFilteredMultiplayer,
                            @spriteFilteredSkill, @spriteFilteredNoSector,
                            @spriteRejectedNonpositive,
                            @spriteRejectedCommercial, 0, 0, @spriteWorkBytes,
                            0, @spriteAllocCount) = #False
      failureText = "PlaneRenderFrame world THINGS statistics failed: " +
                    WorldThingsLastError()
      Goto PlaneRenderFailure
    EndIf
    spriteSectorVisits = spriteResult\Visits\VisitCount
    spriteUniqueSectors = spriteResult\Visits\UniqueSectors
    spriteDuplicateVisits = spriteResult\Visits\DuplicateVisits
    spriteZeroSpanVisits = spriteResult\Visits\ZeroSpanVisits
    If SpriteVisSetGetStats(@spriteResult\Visible, @spriteProjected,
                             @spriteVisible, 0, @spriteRejectedNear,
                             @spriteRejectedSide, @spriteRejectedOffRight,
                             @spriteRejectedOffLeft, @spriteRejectedEmpty,
                             @spriteRejectedBadScale, 0,
                             @spriteRequestCount, @spriteFrameSetCount,
                             0, 0, 0, @spriteVisAllocCount) = #False
      failureText = "PlaneRenderFrame sprite visible-set statistics failed: " +
                    SpriteProjectLastError()
      Goto PlaneRenderFailure
    EndIf
    If SpritePatchCacheGetStats(@spriteResult\Cache, @spriteCacheCount,
                                 @spriteCacheCapacity, @spriteCacheRequested,
                                 @spriteCacheReused, @spriteCacheColumns,
                                 @spriteCachePosts, @spriteCacheColumnBytes,
                                 @spriteCachePostBytes, @spriteCacheDataBytes,
                                 @spriteCachePeakBytes,
                                 @spriteCacheAllocCount) = #False
      failureText = "PlaneRenderFrame sprite PATCH cache statistics failed: " +
                    SpritePatchCacheLastError()
      Goto PlaneRenderFailure
    EndIf
    If spriteRequestCount <> spriteCacheCount
      failureText = "PlaneRenderFrame sprite request/cache entry accounting disagrees."
      Goto PlaneRenderFailure
    EndIf
    spriteCacheAllocTotal = spriteCacheAllocCount + spriteResult\Context\Allocations
    spriteAllocCount = spriteAllocCount + spriteResult\Visits\Allocations +
                       spriteVisAllocCount + spriteCacheAllocTotal
    spriteWorkBytes = spriteWorkBytes + spriteResult\Visible\TotalBytes +
                      spriteCachePeakBytes
    If spriteWorkBytes > #SPRITEPROJ_MaxCombinedBytes
      failureText = "PlaneRenderFrame sprite work bytes exceed the checked combined budget."
      Goto PlaneRenderFailure
    EndIf
    If spriteTestStage = 1
      failureText = "PlaneRenderFrame test-only injected failure after sprite preparation."
      Goto PlaneRenderFailure
    EndIf
  EndIf

  ; M4-02: scan the already-marked sky visplanes. The episode texture is
  ; resolved/composed only when at least one nonempty marked band exists; an
  ; indoor frame needs no sky resource and returns a byte-identical legacy frame.
  If skyRequested
    If SkyFrameScanBands(@planeFrame, @skyBandsScan, @skyPixelsScan,
                         @skyNonEmpty, @skyEmpty) = #False
      failureText = "PlaneRenderFrame sky band scan failed: " + SkyDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If skyBandsScan > 0
      localSkyConfig\Magic = *Sky\Magic
      localSkyConfig\Ready = *Sky\Ready
      localSkyConfig\Episode = *Sky\Episode
      localSkyConfig\MapNumber = *Sky\MapNumber
      localSkyConfig\TextureIndex = *Sky\TextureIndex
      localSkyConfig\TextureWidth = *Sky\TextureWidth
      localSkyConfig\TextureHeight = *Sky\TextureHeight
      localSkyConfig\WidthMask = *Sky\WidthMask
      localSkyConfig\Name = *Sky\Name
      If SkyConfigResolveTexture(@localSkyConfig, *Textures) = #False
        failureText = "PlaneRenderFrame sky texture resolution failed: " + SkyMappingLastError()
        Goto PlaneRenderFailure
      EndIf
      skyCacheStarted = #True
      If SkyTextureCacheReset(@skyCache) = #False
        failureText = "PlaneRenderFrame sky cache initialization failed: " + SkyTextureCacheLastError()
        Goto PlaneRenderFailure
      EndIf
      If SkyTextureCacheBuild(@skyCache, *Textures, @localSkyConfig) = #False
        failureText = "PlaneRenderFrame sky texture composition failed: " + SkyTextureCacheLastError()
        Goto PlaneRenderFailure
      EndIf
      If SkyDrawTallyReset(@skyTally) = #False
        failureText = "PlaneRenderFrame sky tally initialization failed: " + SkyDrawLastError()
        Goto PlaneRenderFailure
      EndIf
      skyDrawEnabled = #True
    EndIf
  EndIf

  ; One owned legacy plan array for the whole frame, one textured-plan array.
  If spanCount > 0
    legacyBytes = Int(spanCount) * Int(SizeOf(WallSpanPlan))
    textureBytes = Int(spanCount) * Int(SizeOf(WallTextureSpanPlan))
    If legacyBytes <= 0 Or legacyBytes > #PLANERENDER_MaxMetadataBytes Or
       textureBytes <= 0 Or textureBytes > #PLANERENDER_MaxMetadataBytes
      failureText = "PlaneRenderFrame wall/plane metadata byte budgets are exceeded."
      Goto PlaneRenderFailure
    EndIf
    legacyMemory = AllocateMemory(legacyBytes)
    If legacyMemory = 0
      failureText = "PlaneRenderFrame: out of memory for M3-05 wall plan metadata."
      Goto PlaneRenderFailure
    EndIf
    FillMemory(legacyMemory, Int(legacyBytes), 0)
    explicitAllocations + 1
    metadataAllocations + 1
    *Result\SegmentCapacity = spanCount
    *Result\Plans = legacyMemory

    textureMemory = AllocateMemory(textureBytes)
    If textureMemory = 0
      failureText = "PlaneRenderFrame: out of memory for textured plan metadata."
      Goto PlaneRenderFailure
    EndIf
    FillMemory(textureMemory, Int(textureBytes), 0)
    explicitAllocations + 1
    metadataAllocations + 1
    *Result\TexturePlanCapacity = spanCount
    *Result\TexturePlans = textureMemory
  EndIf

  ; Build every legacy plan in published visibility chronology (same accepted
  ; M3-05 geometry used by the dry plane capture during the online walk).
  For segmentCount = 0 To spanCount - 1
    ; Read the complete span identity through the published accessor with local
    ; output cells so no numeric record field is assumed for missing fields.
    If WallVisibilityGetSpan(@visibility, segmentCount, @spanSub, @spanSeg,
                             @spanLine, @spanSide, @spanFront, @spanBack,
                             @spanFirst, @spanLast, @spanKind) = #False
      failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                    " full access failed: " + WallVisibilityLastError()
      Goto PlaneRenderFailure
    EndIf
    visibleSpan\Subsector = spanSub
    visibleSpan\Seg = spanSeg
    visibleSpan\Linedef = spanLine
    visibleSpan\Side = spanSide
    visibleSpan\FrontSector = spanFront
    visibleSpan\BackSector = spanBack
    visibleSpan\FirstX = spanFirst
    visibleSpan\LastX = spanLast
    visibleSpan\Kind = spanKind
    *plan = *Result\Plans + segmentCount * SizeOf(WallSpanPlan)
    If WallProjectSpanChecked(*Level, *Flats, *Textures, *Projection,
                              cameraX, cameraY, cameraHeading, cameraViewZ,
                              segmentCount, @visibleSpan, *plan) = #False
      failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                    " projection failed: " + WallProjectLastError()
      Goto PlaneRenderFailure
    EndIf
    planCount + 1
  Next
  If planCount <> spanCount
    failureText = "PlaneRenderFrame legacy plan accounting disagrees with the visibility count."
    Goto PlaneRenderFailure
  EndIf

  ; Used-texture cache built from the already-decided M3-05 tier flags, while WAD open.
  cacheStarted = #True
  If WallTextureCacheBuild(*Level, *Textures, *Result\Plans, spanCount, @cache, *Anim) = #False
    failureText = "PlaneRenderFrame texture cache build failed: " + WallTextureCacheLastError()
    Goto PlaneRenderFailure
  EndIf
  If WallTextureCacheGetStats(@cache, @cacheCount, @cacheCapacity,
                              @cacheRequestedReferences, @cacheReusedReferences,
                              @cacheMaskedMidSpans, @cacheShortTextures,
                              @cacheAllocations, @cacheTempBytes, @cachePlaneBytes,
                              @cachePeakBytes) = #False
    failureText = "PlaneRenderFrame texture-cache statistics read failed: " + WallTextureCacheLastError()
    Goto PlaneRenderFailure
  EndIf
  If WallTextureCacheGetAnimationStats(@cache, @animTranslatedWallRefs,
                                       @animTranslatedMiddle, @animTranslatedTop,
                                       @animTranslatedBottom) = #False
    failureText = "PlaneRenderFrame texture-cache animation statistics read failed: " + WallTextureCacheLastError()
    Goto PlaneRenderFailure
  EndIf

  ; Vanilla 320-column wall scalelight table from the >=32-table COLORMAP.
  tableStarted = #True
  If WallScalelightTableBuild(@table, *Colormap) = #False
    failureText = "PlaneRenderFrame wall scalelight table build failed: " + WallLightingLastError()
    Goto PlaneRenderFailure
  EndIf
  tableAllocCount = table\Allocations

  ; Classic plane zlight[16][128] from the same decoded COLORMAP; independent
  ; numeric map-index storage, never a wall scalelight pointer.
  zlightStarted = #True
  If PlaneZLightTableBuild(@zlight, *Colormap) = #False
    failureText = "PlaneRenderFrame plane zlight table build failed: " + PlaneMappingLastError()
    Goto PlaneRenderFailure
  EndIf
  zlightAllocCount = zlight\Allocations

  ; One textured material/pegging/light plan per legacy plan.
  For texturePlanCount = 0 To spanCount - 1
    *plan = *Result\Plans + texturePlanCount * SizeOf(WallSpanPlan)
    *texturePlan = *Result\TexturePlans + texturePlanCount * SizeOf(WallTextureSpanPlan)
    If WallTextureSpanPrepareChecked(*Level, *Textures, @cache, *plan,
                                     cameraViewZ, *texturePlan, *Anim) = #False
      failureText = "PlaneRenderFrame span " + Str(texturePlanCount) +
                    " texture plan preparation failed: " + WallTextureCacheLastError()
      Goto PlaneRenderFailure
    EndIf
  Next

  ; M4-03: build only referenced masked post sources and the owned drawseg
  ; openings/records after all numeric plans are known, before any pixel loop.
  If maskedRequested
    maskedCacheStarted = #True
    If MaskedTextureCacheBuild(*Level, *Textures, *Result\Plans,
                               *Result\TexturePlans, spanCount, @maskedCache) = #False
      failureText = "PlaneRenderFrame masked texture cache build failed: " +
                    MaskedTextureCacheLastError()
      Goto PlaneRenderFailure
    EndIf
    drawSegStarted = #True
    If DrawSegFramePrepare(@drawSegs, *Result\Plans, *Result\TexturePlans,
                           spanCount, cameraViewZ, @maskedCache) = #False
      failureText = "PlaneRenderFrame drawseg preparation failed: " + DrawSegsLastError()
      Goto PlaneRenderFailure
    EndIf
    If MaskedTextureCacheGetStats(@maskedCache, @maskedCacheCount, 0, 0,
                                  @maskedCacheDirectTextures,
                                  @maskedCacheFallbackTextures,
                                  @maskedCacheDirectColumns,
                                  @maskedCacheFallbackColumns,
                                  @maskedCacheDirectPosts,
                                  @maskedCacheFallbackRuns, 0, 0,
                                  @maskedCacheDataBytes,
                                  @maskedCachePeakBytes,
                                  @maskedCacheAllocCount) = #False
      failureText = "PlaneRenderFrame masked cache statistics read failed: " +
                    MaskedTextureCacheLastError()
      Goto PlaneRenderFailure
    EndIf
    If MaskedTextureCacheGetAnimationStats(@maskedCache, @maskedTranslatedRefs) = #False
      failureText = "PlaneRenderFrame masked cache animation statistics read failed: " +
                    MaskedTextureCacheLastError()
      Goto PlaneRenderFailure
    EndIf
    If MaskedDrawTallyReset(@maskedTally) = #False
      failureText = "PlaneRenderFrame masked tally initialization failed: " + MaskedDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    maskedTallyStarted = #True
  EndIf

  ; Owned per-frame vertical clip arrays, exactly -1/200 initialization.
  wallClipStarted = #True
  If WallVerticalClipBegin(@clip) = #False
    failureText = "PlaneRenderFrame: vertical clip array allocation failed: " + WallDrawLastError()
    Goto PlaneRenderFailure
  EndIf
  clipAllocations = 1
  If WallTextureDrawTallyReset(@wallTally) = #False
    failureText = "PlaneRenderFrame: wall tally initialization failed: " + TexturedWallDrawLastError()
    Goto PlaneRenderFailure
  EndIf

  ; Private canonical frame cleared before any pixel write.
  frameStarted = #True
  If FrameBufferCreate(@frame, #PLANERENDER_FrameWidth, #PLANERENDER_FrameHeight) = #False
    failureText = "PlaneRenderFrame: private framebuffer creation failed: " + FrameBufferLastError()
    Goto PlaneRenderFailure
  EndIf
  frameAllocCount = 1
  If FrameBufferClear(@frame, #PLANERENDER_BackgroundIndex) = #False
    failureText = "PlaneRenderFrame: private framebuffer clear failed: " + FrameBufferLastError()
    Goto PlaneRenderFailure
  EndIf

  ; Private explicit wall-coverage plane: zeroed before the wall pass.
  coverageStarted = #True
  coverageMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
  If coverageMemory = 0
    failureText = "PlaneRenderFrame: out of memory for the explicit wall-coverage plane."
    Goto PlaneRenderFailure
  EndIf
  coverageAllocCount = 1
  *coverage = coverageMemory
  FillMemory(*coverage, Int(#PLANERENDER_CoverageBytes), 0)

  ; Optional closed-door same-producer sidecar: one 32-bit chronological span
  ; id per pixel (stored id+1, 0 unset), allocated only when the map contains
  ; closed-door geometry (256,000 bytes max, bounded constant).
  If provenanceNeeded
    wallProducersBytes = Int(#PLANERENDER_FramePixelCount) * SizeOf(Long)
    wallProducersMemory = AllocateMemory(wallProducersBytes)
    If wallProducersMemory = 0
      failureText = "PlaneRenderFrame: out of memory for closed-door producer provenance."
      Goto PlaneRenderFailure
    EndIf
    wallProducersAllocCount = 1
    *wallProducers = wallProducersMemory
    FillMemory(*wallProducers, Int(wallProducersBytes), 0)
  EndIf

  ; M4-02 mask/context setup happens only after the private frame and wall
  ; coverage exist. Allocation stays outside every band/column/pixel loop.
  If skyDrawEnabled
    skyCoverageMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    planeCoverageMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    If skyCoverageMemory = 0 Or planeCoverageMemory = 0
      failureText = "PlaneRenderFrame: out of memory for sky/plane coverage masks."
      Goto PlaneRenderFailure
    EndIf
    FillMemory(skyCoverageMemory, Int(#PLANERENDER_CoverageBytes), 0)
    FillMemory(planeCoverageMemory, Int(#PLANERENDER_CoverageBytes), 0)
    skyMaskAllocCount = 2
    skyMaskBytes = Int(#PLANERENDER_CoverageBytes) * 2
    skyContext\Magic = #SKY_DrawContextMagic
    skyContext\Config = @localSkyConfig
    skyContext\Cache = @skyCache
    skyContext\Colormap = *Colormap
    skyContext\Target = @frame
    skyContext\WallCoverage = *coverage
    skyContext\SkyCoverage = skyCoverageMemory
    skyContext\PlaneCoverage = planeCoverageMemory
    skyContext\Tally = @skyTally
  ElseIf maskedRequested
    ; Masked overlay classification needs the base regular-plane mask even when
    ; no sky band is drawn; this allocation is opt-in and absent in legacy modes.
    planeCoverageMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    If planeCoverageMemory = 0
      failureText = "PlaneRenderFrame: out of memory for the masked-mode plane coverage mask."
      Goto PlaneRenderFailure
    EndIf
    FillMemory(planeCoverageMemory, Int(#PLANERENDER_CoverageBytes), 0)
    skyMaskAllocCount = 1
    skyMaskBytes = Int(#PLANERENDER_CoverageBytes)
    planeCoverageForMasked = #True
  EndIf

  ; Chronological textured wall pass into the private frame: no sort/dedupe/BSP
  ; rewalk; coverage=1 for each painted pixel via the optional mask.
  For segmentCount = 0 To spanCount - 1
    *plan = *Result\Plans + segmentCount * SizeOf(WallSpanPlan)
    *texturePlan = *Result\TexturePlans + segmentCount * SizeOf(WallTextureSpanPlan)
    producerSpan = *plan\SpanIndex
    If producerSpan <> segmentCount
      failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                    " plan SpanIndex mismatch: " + Str(producerSpan) + "."
      Goto PlaneRenderFailure
    EndIf
    If maskedRequested
      If DrawSegCaptureBegin(@drawSegs, segmentCount, *plan, *texturePlan) = #False
        failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                      " drawseg capture begin failed: " + DrawSegsLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
    If maskedRequested
      If TexturedWallDrawSpan(@frame, *plan, *texturePlan, @cache, *Projection,
                              @table, *Colormap, @clip, @wallTally, *coverage,
                              @drawSegs, segmentCount, *wallProducers,
                              producerSpan) = #False
        failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                      " textured wall drawing failed: " + TexturedWallDrawLastError()
        Goto PlaneRenderFailure
      EndIf
    Else
      If TexturedWallDrawSpan(@frame, *plan, *texturePlan, @cache, *Projection,
                              @table, *Colormap, @clip, @wallTally, *coverage,
                              0, -1, *wallProducers, producerSpan) = #False
        failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                      " textured wall drawing failed: " + TexturedWallDrawLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
    If maskedRequested
      If DrawSegCaptureFinalize(@drawSegs, segmentCount, @clip) = #False
        failureText = "PlaneRenderFrame span " + Str(segmentCount) +
                      " drawseg capture finalize failed: " + DrawSegsLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
  Next
  If wallTally\ProcessedSpans <> spanCount Or wallTally\ProcessedColumns < 0 Or
     wallTally\DrawnPixels < 0
    failureText = "Plane wall pass span/pixel accounting disagrees with the visibility count."
    Goto PlaneRenderFailure
  EndIf
  ; Load only unique, actually used, non-sky flats while the resolved WAD is open.
  flatCacheStarted = #True
  If PlaneFlatCacheBuild(@flatsCache, *Flats, @planeFrame, *Anim) = #False
    failureText = "PlaneRenderFrame flat cache build failed: " + PlaneFlatCacheLastError()
    Goto PlaneRenderFailure
  EndIf
  If PlaneFlatCacheGetStats(@flatsCache, @flatCacheCount, @flatCacheCapacity,
                            @flatCacheRequested, @flatCacheUnique, @flatCacheLoaded,
                            @flatCacheAllocCount) = #False
    failureText = "PlaneRenderFrame flat-cache statistics read failed: " + PlaneFlatCacheLastError()
    Goto PlaneRenderFailure
  EndIf

  ; A single plane pass requires the caller-owned tally to be reset-empty at entry;
  ; PlaneDrawPlanes publishes only on full success. The frame's vertical clip for
  ; plane drawing is the private PlaneFrame's cached tables and spanstart, not the
  ; wall clip. Draw after the complete wall pass.
  If skyDrawEnabled
    *skyContextPtr = @skyContext
  EndIf
  If planeCoverageMemory <> 0
    *planeCoveragePtr = planeCoverageMemory
  EndIf
  If PlaneDrawPlanes(@planeFrame, @flatsCache, *Colormap, @zlight,
                     @frame, *coverage, @planeTally, *Trace,
                     *skyContextPtr, *planeCoveragePtr, *Anim,
                     *wallProducers, *OverlapTrace) = #False
    failureText = "PlaneRenderFrame plane drawing failed: " + PlaneDrawLastError()
    Goto PlaneRenderFailure
  EndIf
  wallSourceOverlaps = planeTally\SourceWallOverlaps
  wallSourceOverlapsVerified = planeTally\SourceWallOverlapsVerified
  If wallSourceOverlapsVerified <> wallSourceOverlaps
    failureText = "PlaneRenderFrame closed-door source overlaps were not all producer-verified."
    Goto PlaneRenderFailure
  EndIf

  ; Copy and validate frame/timeline/plane counters before their release.
  If PlaneFrameGetStats(@planeFrame, @visplanes, @findCalls, @findReuse,
                        @findCreate, @checkCalls, @checkMerges, @checkSplits,
                        @markCeilingCalls, @markFloorCalls, @markCeilingBands,
                        @markFloorBands, @skyVisplanes, @planeFrameAllocCount) = #False
    failureText = "PlaneRenderFrame plane-frame statistics read failed: " + PlanesLastError()
    Goto PlaneRenderFailure
  EndIf
  If PlaneFrameGetClipStats(@planeFrame, @clipMinValue, @clipMaxValue,
                               @clipValueCount) = #False
    failureText = "PlaneRenderFrame clip statistics read failed: " + PlanesLastError()
    Goto PlaneRenderFailure
  EndIf
  If PlaneTimelineGetStats(@timeline, @timelineVisits, @timelineEvents,
                           @zeroSpanVisits, @skyFindVisits, @regularFindVisits,
                           @timelineMarkCeilingColumns, @timelineMarkFloorColumns,
                           @timelineStoredCeilingBands, @timelineStoredFloorBands,
                           @timelineAllocCount) = #False
    failureText = "PlaneRenderFrame plane-timeline statistics read failed: " + PlanesLastError()
    Goto PlaneRenderFailure
  EndIf
  If PlaneDrawGetStats(@planeTally, @drawScanned, @regularVisplanes, @skyVisplanes,
                       @emptyVisplanes, @populatedVisplanes, @skyDeferredBands,
                       @skyDeferredPixels, @planeSpans, @planePixels,
                       @planeOpenedRows, @planeClosedRows, @planeRowCacheHits,
                       @planeRowCacheMisses, @planeColormapTexels,
                       @floorVisplanes, @ceilingVisplanes, @floorPixels,
                       @ceilingPixels, @skyMarkedBands, @skyMarkedPixels,
                       @skyDrawnBands, @skyDrawnPixels, @skySampledTexels,
                       @skyShortFallbacks, @skyUncoveredTexels,
                       @skyOverlapAttempts, @skyOutOfBounds) = #False
    failureText = "PlaneRenderFrame plane-draw statistics read failed: " + PlaneDrawLastError()
    Goto PlaneRenderFailure
  EndIf

  ; The plane draw scanned exactly the frame's created visplane count.
  If visplanes < 0 Or visplanes > planeFrame\Capacity Or drawScanned <> visplanes
    failureText = "PlaneRenderFrame plane draw scan/creation accounting disagrees."
    Goto PlaneRenderFailure
  EndIf
  If RequirePlanePixels <> 0 And planePixels = 0
    failureText = "PlaneRenderFrame produced zero regular flat pixels for an expected-visible floor/ceiling frame."
    Goto PlaneRenderFailure
  EndIf

  ; Explicit wall/plane coverage audit: wall coverage cells are 0/1, the covered
  ; count must equal the wall writes, and successful plane drawing proves it
  ; never wrote a covered wall pixel. Compare coverage marks, not palette bytes.
  If PlaneRenderCoverageAudit(*coverage, @wallCoveredPixels) = #False
    failureText = "PlaneRenderFrame coverage audit failed: " + PlaneRenderLastError()
    Goto PlaneRenderFailure
  EndIf
  If wallCoveredPixels + wallSourceOverlaps <> wallTally\DrawnPixels
    failureText = "PlaneRenderFrame wall coverage count " + Str(wallCoveredPixels) +
                  " plus closed-door source overlaps " + Str(wallSourceOverlaps) +
                  " disagrees with painted wall pixels " + Str(wallTally\DrawnPixels) + "."
    Goto PlaneRenderFailure
  EndIf
  If skyRequested And skyDrawEnabled = 0
    ; No marked sky band: the frame is legacy-identical. Publish the diagnostic
    ; layer split without allocating sky masks; sky contributes zero pixels.
    skyWallUnique = wallCoveredPixels
    skyRegularUnique = planePixels
    skySkyUnique = 0
    skyUncoveredPixels = Int(#PLANERENDER_FramePixelCount) - wallCoveredPixels - planePixels
    If skyUncoveredPixels < 0
      failureText = "PlaneRenderFrame no-sky layer split exceeds the 64,000-pixel frame."
      Goto PlaneRenderFailure
    EndIf
  EndIf

  ; M4-02 three-layer audit: wall, regular plane and sky marks are 0/1, disjoint,
  ; and wall+plane+sky+uncovered must cover exactly 64,000 pixels.
  If skyDrawEnabled
    If SkyDrawAuditMasks(*coverage, skyCoverageMemory, planeCoverageMemory,
                         @skyWallUnique, @skyRegularUnique, @skySkyUnique,
                         @skyUncoveredPixels, @skyMaskOverlaps) = #False
      failureText = "PlaneRenderFrame sky coverage audit failed: " + SkyDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If skyWallUnique <> wallCoveredPixels Or
       skyRegularUnique <> planePixels Or skySkyUnique <> skyDrawnPixels
      failureText = "PlaneRenderFrame layer counts disagree with painted wall/plane/sky pixels."
      Goto PlaneRenderFailure
    EndIf
    If skyMarkedBands <> skyDrawnBands Or skyMarkedPixels <> skyDrawnPixels Or
       skyBandsScan <> skyMarkedBands Or skyPixelsScan <> skyMarkedPixels
      failureText = "PlaneRenderFrame marked/drawn sky band accounting disagrees."
      Goto PlaneRenderFailure
    EndIf
    If skyDrawnPixels <= 0
      failureText = "PlaneRenderFrame found marked sky bands but drew zero sky pixels."
      Goto PlaneRenderFailure
    EndIf
  EndIf

  ; M4-03 deferred masked middle overlay: only after walls, flats and sky. The
  ; drawsegs are swept in reverse creation order (far to near for this pass),
  ; with each record's own immutable clip snapshots. No sort/distance heuristic.
  If spriteRequested
    maskedEnabled = #True
    If WallFrameHash64(@frame, @maskedBaseHash) = #False
      failureText = "PlaneRenderFrame sprite base hash failed: " + WallDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If spriteTestStage = 2
      failureText = "PlaneRenderFrame test-only injected failure after the base pass before sprite overlay."
      Goto PlaneRenderFailure
    EndIf
    baseCopyMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    overlayMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    spriteMaskMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    spriteUnionMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    If baseCopyMemory = 0 Or overlayMemory = 0 Or spriteMaskMemory = 0 Or
       spriteUnionMemory = 0
      failureText = "PlaneRenderFrame: out of memory for sprite/masked base and overlay masks."
      Goto PlaneRenderFailure
    EndIf
    *baseCopy = baseCopyMemory
    *overlay = overlayMemory
    overlayAllocCount = 4
    CopyMemory(frame\Pixels, *baseCopy, Int(#PLANERENDER_CoverageBytes))
    FillMemory(*overlay, Int(#PLANERENDER_CoverageBytes), 0)
    FillMemory(spriteMaskMemory, Int(#PLANERENDER_CoverageBytes), 0)
    FillMemory(spriteUnionMemory, Int(#PLANERENDER_CoverageBytes), 0)

    If SpriteRenderMaskedFrame(@spriteResult\Visible, @drawSegs,
                               @spriteResult\Cache, @maskedCache, @table,
                               *Colormap, @frame, spriteMaskMemory, *overlay,
                               @spriteResult\DrawTally, @maskedTally,
                               @spriteResult\Context, spriteTestStage,
                               *spriteConfigPtr\FuzzProbe) = #False
      failureText = "PlaneRenderFrame sprite/masked interleaved draw failed: " +
                    SpriteDrawLastError()
      Goto PlaneRenderFailure
    EndIf

    If MaskedDrawGetStats(@maskedTally, @maskedProcessedRecords,
                          @maskedProcessedColumns, @maskedSkippedConsumed,
                          @maskedEmptyColumns, @maskedPosts, @maskedPostRows,
                          @maskedWrites, @maskedUniquePixels,
                          @maskedRepeatedWrites, @maskedOutOfPostSamples,
                          @maskedClippedPosts, @maskedClampedRows,
                          @maskedOffscreenRows) = #False
      failureText = "PlaneRenderFrame sprite masked tally read failed: " + MaskedDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If DrawSegFrameGetStats(@drawSegs, @drawSegCount, 0,
                            @drawSegMaskedRecords, @drawSegMaskedCells,
                            @drawSegCaptured, @drawSegConsumed,
                            @drawSegPending, @drawSegSilNone, @drawSegSilTop,
                            @drawSegSilBottom, @drawSegSilBoth,
                            @drawSegTopSnapshots, @drawSegBottomSnapshots,
                            @drawSegConstantTop, @drawSegConstantBottom,
                            @drawSegRecordBytes, @drawSegClipBytes,
                            @drawSegPendingBytes, @drawSegTotalBytes, 0,
                            @drawSegAllocCount) = #False
      failureText = "PlaneRenderFrame sprite drawseg statistics read failed: " + DrawSegsLastError()
      Goto PlaneRenderFailure
    EndIf
    If drawSegCaptured <> drawSegMaskedCells Or
       drawSegConsumed <> drawSegMaskedCells Or drawSegPending <> 0
      failureText = "PlaneRenderFrame sprite masked capture/consumption accounting disagrees."
      Goto PlaneRenderFailure
    EndIf
    If spriteResult\DrawTally\UniquePixels <> (spriteResult\DrawTally\Writes - spriteResult\DrawTally\RepeatedWrites)
      failureText = "PlaneRenderFrame sprite unique/write/repeat accounting disagrees."
      Goto PlaneRenderFailure
    EndIf
    If maskedUniquePixels <> maskedTally\UniquePixels
      failureText = "PlaneRenderFrame sprite masked unique pixels disagree with its tally."
      Goto PlaneRenderFailure
    EndIf

    ; Independent sprite/masked masks, union mask and bit-domain audit.
    spriteUnionUnique = 0
    spriteMaskedIntersection = 0
    spriteMaskErrors = 0
    spriteMaskCount = 0
    maskedMaskCount = 0
    For cell = 0 To Int(#PLANERENDER_FramePixelCount) - 1
      spriteBit = PeekA(spriteMaskMemory + cell)
      maskedBit = PeekA(*overlay + cell)
      If spriteBit <> 0 And spriteBit <> 1
        spriteMaskErrors + 1
        spriteBit = 0
      EndIf
      If maskedBit <> 0 And maskedBit <> 1
        spriteMaskErrors + 1
        maskedBit = 0
      EndIf
      If spriteBit <> 0
        spriteMaskCount + 1
      EndIf
      If maskedBit <> 0
        maskedMaskCount + 1
      EndIf
      If spriteBit <> 0 And maskedBit <> 0
        spriteMaskedIntersection + 1
      EndIf
      unionBit = Bool(spriteBit <> 0 Or maskedBit <> 0)
      PokeA(spriteUnionMemory + cell, unionBit)
      If unionBit <> 0
        spriteUnionUnique + 1
      EndIf
    Next
    If spriteMaskCount <> spriteResult\DrawTally\UniquePixels
      failureText = "PlaneRenderFrame sprite overlay mask count disagrees with sprite writes."
      Goto PlaneRenderFailure
    EndIf
    If maskedMaskCount <> maskedUniquePixels
      failureText = "PlaneRenderFrame masked overlay mask count disagrees with masked writes."
      Goto PlaneRenderFailure
    EndIf
    If spriteUnionUnique > Int(#PLANERENDER_FramePixelCount)
      failureText = "PlaneRenderFrame sprite/masked union mask exceeds 64000 pixels."
      Goto PlaneRenderFailure
    EndIf
    If PlaneRenderMaskedOverlayAudit(@frame, *baseCopy, spriteUnionMemory,
                                     *coverage, *planeCoveragePtr,
                                     skyCoverageMemory, @spriteUnionUnique,
                                     @spriteBaseWall, @spriteBaseRegular,
                                     @spriteBaseSky, @spriteBaseUncovered,
                                     @spriteChangedBytes, @spriteOutsideDiff,
                                     @spriteMaskErrors) = #False
      failureText = "PlaneRenderFrame sprite union overlay audit failed: " +
                    PlaneRenderLastError()
      Goto PlaneRenderFailure
    EndIf
    If spriteOutsideDiff <> 0 Or spriteMaskErrors <> 0
      failureText = "PlaneRenderFrame sprite union audit changed bytes outside the union or found bad mask bits."
      Goto PlaneRenderFailure
    EndIf
    If WallFrameHash64(@frame, @maskedFinalHash) = #False
      failureText = "PlaneRenderFrame sprite final hash failed: " + WallDrawLastError()
      Goto PlaneRenderFailure
    EndIf

    ; M4-05: PSprites are drawn strictly after the sorted world sprites, every
    ; remaining masked range and the non-overlay audit. They are screen-space
    ; only: no world projection, sorting, drawsegs or sector distance lighting.
    If pspriteRequested
      pspriteStarted = #True
      If PSpriteRenderBuild(*pspriteConfigPtr, *Level, *View, @table, *Colormap,
                            @pspriteModel) = #False
        failureText = "PlaneRenderFrame PSprite model/cache build failed: " +
                      PSpriteProjectLastError()
        Goto PlaneRenderFailure
      EndIf
      pspriteWorkBytes = pspriteModel\CachePeakBytes +
                         Int(#PLANERENDER_CoverageBytes) * 4
      If pspriteTestStage = 6
        failureText = "PlaneRenderFrame test-only injected failure before the PSprite overlay."
        Goto PlaneRenderFailure
      EndIf
      If WallFrameHash64(@frame, @pspriteBaseHash) = #False
        failureText = "PlaneRenderFrame PSprite pre-weapon hash failed: " + WallDrawLastError()
        Goto PlaneRenderFailure
      EndIf
      pspriteBaseMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
      pspriteWeaponMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
      pspriteFlashMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
      pspriteUnionMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
      If pspriteBaseMemory = 0 Or pspriteWeaponMemory = 0 Or
         pspriteFlashMemory = 0 Or pspriteUnionMemory = 0
        failureText = "PlaneRenderFrame: out of memory for PSprite base/masks."
        Goto PlaneRenderFailure
      EndIf
      *pspriteBase = pspriteBaseMemory
      CopyMemory(frame\Pixels, *pspriteBase, Int(#PLANERENDER_CoverageBytes))
      FillMemory(pspriteWeaponMemory, Int(#PLANERENDER_CoverageBytes), 0)
      FillMemory(pspriteFlashMemory, Int(#PLANERENDER_CoverageBytes), 0)
      FillMemory(pspriteUnionMemory, Int(#PLANERENDER_CoverageBytes), 0)
      pspriteAllocCount = 4
      pspriteFuzzStart = spriteResult\DrawTally\FuzzPos
      If PSpriteOverlayDraw(@pspriteModel, *pspriteConfigPtr, @table, *Colormap,
                            @frame, pspriteWeaponMemory, pspriteFlashMemory,
                            pspriteFuzzStart, pspriteTestStage,
                            @pspriteDrawResult,
                            *pspriteConfigPtr\FuzzProbe) = #False
        failureText = "PlaneRenderFrame PSprite overlay draw failed: " +
                      PSpriteDrawLastError()
        Goto PlaneRenderFailure
      EndIf
      If PSpriteOverlayAudit(@frame, *pspriteBase, pspriteWeaponMemory,
                             pspriteFlashMemory, pspriteUnionMemory,
                             @pspriteDrawResult) = #False
        failureText = "PlaneRenderFrame PSprite overlay audit failed: " +
                      PSpriteDrawLastError()
        Goto PlaneRenderFailure
      EndIf
      If pspriteDrawResult\MaskErrors <> 0 Or pspriteDrawResult\OutsideDiff <> 0
        failureText = "PlaneRenderFrame PSprite audit found bad masks or bytes outside the overlay union."
        Goto PlaneRenderFailure
      EndIf
      If pspriteDrawResult\WeaponMaskCount <> pspriteDrawResult\Weapon\Unique Or
         pspriteDrawResult\FlashMaskCount <> pspriteDrawResult\Flash\Unique
        failureText = "PlaneRenderFrame PSprite mask counts disagree with layer writes."
        Goto PlaneRenderFailure
      EndIf
      If pspriteDrawResult\Weapon\Writes <> (pspriteDrawResult\Weapon\Unique + pspriteDrawResult\Weapon\Repeated) Or pspriteDrawResult\Flash\Writes <> (pspriteDrawResult\Flash\Unique + pspriteDrawResult\Flash\Repeated)
        failureText = "PlaneRenderFrame PSprite layer write/unique/repeat accounting disagrees."
        Goto PlaneRenderFailure
      EndIf
      If pspriteModel\ActiveSlotCount <> (Bool(pspriteDrawResult\Weapon\Active <> 0) + Bool(pspriteDrawResult\Flash\Active <> 0))
        failureText = "PlaneRenderFrame PSprite active-slot accounting disagrees."
        Goto PlaneRenderFailure
      EndIf
      If pspriteTestStage = 9
        failureText = "PlaneRenderFrame test-only injected failure after the PSprite audit."
        Goto PlaneRenderFailure
      EndIf
      If WallFrameHash64(@frame, @pspriteFinalHash) = #False
        failureText = "PlaneRenderFrame PSprite final hash failed: " + WallDrawLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
  ElseIf maskedRequested
    maskedEnabled = #True
    If WallFrameHash64(@frame, @maskedBaseHash) = #False
      failureText = "PlaneRenderFrame masked base hash failed: " + WallDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If probeRequested
      If MaskedRenderProbeBegin(*probe, drawSegs\MaskedRecords,
                                drawSegs\MaskedCells) = #False
        failureText = "PlaneRenderFrame masked probe begin failed: " + MaskedDrawLastError()
        Goto PlaneRenderFailure
      EndIf
      For drawSegIndex = 0 To drawSegs\Count - 1
        If DrawSegFrameGetRecord(@drawSegs, drawSegIndex, @drawSegRecord) = #False
          failureText = "PlaneRenderFrame masked probe record read failed: " + DrawSegsLastError()
          Goto PlaneRenderFailure
        EndIf
        If drawSegRecord\Masked <> 0
          If MaskedRenderProbeCapture(*probe, @drawSegs, drawSegIndex) = #False
            failureText = "PlaneRenderFrame masked probe capture failed: " + MaskedDrawLastError()
            Goto PlaneRenderFailure
          EndIf
        EndIf
      Next
      If *probe\RecordCount <> drawSegs\MaskedRecords
        failureText = "PlaneRenderFrame masked probe record accounting disagrees."
        Goto PlaneRenderFailure
      EndIf
      If MaskedRenderProbeSetHashes(*probe, maskedBaseHash, 0) = #False
        failureText = "PlaneRenderFrame masked probe base hash failed: " + MaskedDrawLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
    baseCopyMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    overlayMemory = AllocateMemory(#PLANERENDER_CoverageBytes)
    If baseCopyMemory = 0 Or overlayMemory = 0
      failureText = "PlaneRenderFrame: out of memory for masked base copy/overlay mask."
      Goto PlaneRenderFailure
    EndIf
    *baseCopy = baseCopyMemory
    *overlay = overlayMemory
    overlayAllocCount = 2
    CopyMemory(frame\Pixels, *baseCopy, Int(#PLANERENDER_CoverageBytes))
    FillMemory(*overlay, Int(#PLANERENDER_CoverageBytes), 0)

    If testFailureStage = 1
      failureText = "PlaneRenderFrame test-only injected failure after the base wall/plane/sky pass."
      Goto PlaneRenderFailure
    EndIf

    For drawSegIndex = drawSegs\Count - 1 To 0 Step -1
      If DrawSegFrameGetRecord(@drawSegs, drawSegIndex, @drawSegRecord) = #False
        failureText = "PlaneRenderFrame masked reverse sweep record read failed: " + DrawSegsLastError()
        Goto PlaneRenderFailure
      EndIf
      If drawSegRecord\Masked <> 0
        If MaskedRenderSegRange(@drawSegs, drawSegIndex,
                                drawSegRecord\FirstX, drawSegRecord\LastX,
                                @frame, @maskedCache, @table, *Colormap,
                                *overlay, @maskedTally) = #False
          failureText = "PlaneRenderFrame masked reverse sweep failed: " + MaskedDrawLastError()
          Goto PlaneRenderFailure
        EndIf
        If testFailureStage = 2
          failureText = "PlaneRenderFrame test-only injected failure after the first masked overlay record."
          Goto PlaneRenderFailure
        EndIf
      EndIf
    Next

    If MaskedDrawGetStats(@maskedTally, @maskedProcessedRecords,
                          @maskedProcessedColumns, @maskedSkippedConsumed,
                          @maskedEmptyColumns, @maskedPosts, @maskedPostRows,
                          @maskedWrites, @maskedUniquePixels,
                          @maskedRepeatedWrites, @maskedOutOfPostSamples,
                          @maskedClippedPosts, @maskedClampedRows,
                          @maskedOffscreenRows) = #False
      failureText = "PlaneRenderFrame masked tally read failed: " + MaskedDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If DrawSegFrameGetStats(@drawSegs, @drawSegCount, 0,
                            @drawSegMaskedRecords, @drawSegMaskedCells,
                            @drawSegCaptured, @drawSegConsumed,
                            @drawSegPending, @drawSegSilNone, @drawSegSilTop,
                            @drawSegSilBottom, @drawSegSilBoth,
                            @drawSegTopSnapshots, @drawSegBottomSnapshots,
                            @drawSegConstantTop, @drawSegConstantBottom,
                            @drawSegRecordBytes, @drawSegClipBytes,
                            @drawSegPendingBytes, @drawSegTotalBytes, 0,
                            @drawSegAllocCount) = #False
      failureText = "PlaneRenderFrame drawseg statistics read failed: " + DrawSegsLastError()
      Goto PlaneRenderFailure
    EndIf
    If drawSegCaptured <> drawSegMaskedCells Or
       drawSegConsumed <> drawSegMaskedCells Or drawSegPending <> 0
      failureText = "PlaneRenderFrame masked capture/consumption accounting disagrees."
      Goto PlaneRenderFailure
    EndIf
    If maskedUniquePixels <> maskedTally\UniquePixels
      failureText = "PlaneRenderFrame mask tally unique pixels disagree with overlay marks."
      Goto PlaneRenderFailure
    EndIf
    If PlaneRenderMaskedOverlayAudit(@frame, *baseCopy, *overlay,
                                     *coverage, *planeCoveragePtr,
                                     skyCoverageMemory, @maskedUniquePixels,
                                     @maskedBaseWall, @maskedBaseRegular,
                                     @maskedBaseSky, @maskedBaseUncovered,
                                     @maskedChangedBytes, @maskedOutsideDiff,
                                     @maskedMaskErrors) = #False
      failureText = "PlaneRenderFrame masked overlay audit failed: " + PlaneRenderLastError()
      Goto PlaneRenderFailure
    EndIf
    If maskedOutsideDiff <> 0 Or maskedMaskErrors <> 0
      failureText = "PlaneRenderFrame masked overlay changed bytes outside its coverage mask."
      Goto PlaneRenderFailure
    EndIf
    If maskedUniquePixels <> maskedTally\UniquePixels
      failureText = "PlaneRenderFrame overlay audit unique pixels disagree with the mask tally."
      Goto PlaneRenderFailure
    EndIf
    If WallFrameHash64(@frame, @maskedFinalHash) = #False
      failureText = "PlaneRenderFrame masked final hash failed: " + WallDrawLastError()
      Goto PlaneRenderFailure
    EndIf
    If probeRequested
      If MaskedRenderProbeSetHashes(*probe, maskedBaseHash, maskedFinalHash) = #False
        failureText = "PlaneRenderFrame masked probe final hash failed: " + MaskedDrawLastError()
        Goto PlaneRenderFailure
      EndIf
    EndIf
  EndIf

  ; Authoritative hash exactly over the private frame's 64,000 palette bytes.
  If WallFrameHash64(@frame, @spanHash) = #False
    failureText = "PlaneRenderFrame frame hash failed: " + WallDrawLastError()
    Goto PlaneRenderFailure
  EndIf
  If PlaneRenderFrameByteAudit(@frame, @nonzeroBytes, @zeroBytes) = #False
    failureText = "PlaneRenderFrame byte audit failed: " + PlaneRenderLastError()
    Goto PlaneRenderFailure
  EndIf

  ; Success: sole point of target release/replacement.
  If FrameBufferReset(*Target) = #False
    failureText = "PlaneRenderFrame target framebuffer reset failed: " + FrameBufferLastError()
    Goto PlaneRenderFailure
  EndIf
  *Target\Magic = #FRAMEBUFFER_Magic
  *Target\Width = frame\Width
  *Target\Height = frame\Height
  *Target\PixelCount = frame\PixelCount
  *Target\Pixels = frame\Pixels
  frame\Magic = 0
  frame\Width = 0
  frame\Height = 0
  frame\PixelCount = 0
  frame\Pixels = 0
  FrameBufferReset(@frame)

  ; Copied numeric statistics publication. Local owning objects are released.
  allocationTotal = explicitAllocations + visibilityAllocations + clipAllocations +
                    tableAllocCount + zlightAllocCount + frameAllocCount +
                    coverageAllocCount + wallProducersAllocCount +
                    planeFrameAllocCount + timelineAllocCount +
                    cacheAllocations + flatCacheAllocCount +
                    skyCache\Allocations + skyMaskAllocCount +
                    drawSegAllocCount + maskedCacheAllocCount + overlayAllocCount +
                    spriteAllocCount + pspriteModel\Allocations + pspriteAllocCount
  *Result\SpanCount = spanCount
  *Result\SegmentCount = planCount
  *Result\TexturePlanCount = spanCount
  *Result\Visplanes = visplanes
  *Result\RegularVisplanes = regularVisplanes
  *Result\SkyVisplanes = skyVisplanes
  *Result\EmptyVisplanes = emptyVisplanes
  *Result\PopulatedVisplanes = populatedVisplanes
  *Result\SkyDeferredBands = skyDeferredBands
  *Result\SkyDeferredPixels = skyDeferredPixels
  *Result\PlaneSpans = planeSpans
  *Result\PlanePixels = planePixels
  *Result\PlaneOpenedRows = planeOpenedRows
  *Result\PlaneClosedRows = planeClosedRows
  *Result\PlaneRowCacheHits = planeRowCacheHits
  *Result\PlaneRowCacheMisses = planeRowCacheMisses
  *Result\PlaneColormapTexels = planeColormapTexels
  *Result\FloorVisplanes = floorVisplanes
  *Result\CeilingVisplanes = ceilingVisplanes
  *Result\FloorPixels = floorPixels
  *Result\CeilingPixels = ceilingPixels
  *Result\FindCalls = findCalls
  *Result\FindReuse = findReuse
  *Result\FindCreate = findCreate
  *Result\CheckCalls = checkCalls
  *Result\CheckMerges = checkMerges
  *Result\CheckSplits = checkSplits
  *Result\MarkCeilingCalls = markCeilingCalls
  *Result\MarkFloorCalls = markFloorCalls
  *Result\MarkCeilingBands = markCeilingBands
  *Result\MarkFloorBands = markFloorBands
  *Result\ClipMinValue = clipMinValue
  *Result\ClipMaxValue = clipMaxValue
  *Result\ClipValueCount = clipValueCount
  *Result\TimelineVisits = timelineVisits
  *Result\TimelineEvents = timelineEvents
  *Result\ZeroSpanVisits = zeroSpanVisits
  *Result\SkyFindVisits = skyFindVisits
  *Result\RegularFindVisits = regularFindVisits
  *Result\TimelineMarkedCeilingColumns = timelineMarkCeilingColumns
  *Result\TimelineMarkedFloorColumns = timelineMarkFloorColumns
  *Result\TimelineStoredCeilingBands = timelineStoredCeilingBands
  *Result\TimelineStoredFloorBands = timelineStoredFloorBands
  *Result\WallProcessedColumns = wallTally\ProcessedColumns
  *Result\WallTextureColumnsComputed = wallTally\TextureColumnsComputed
  *Result\WallMiddlePixels = wallTally\MiddlePixels
  *Result\WallUpperPixels = wallTally\UpperPixels
  *Result\WallLowerPixels = wallTally\LowerPixels
  *Result\WallDrawnPixels = wallTally\DrawnPixels
  *Result\WallMiddleRanges = wallTally\MiddleRanges
  *Result\WallUpperRanges = wallTally\UpperRanges
  *Result\WallLowerRanges = wallTally\LowerRanges
  *Result\WallDrawRanges = wallTally\DrawRanges
  *Result\WallEmptyColumns = wallTally\EmptyColumns
  *Result\WallClippedColumns = wallTally\ClippedColumns
  *Result\WallOutOfFrameColumns = wallTally\OutOfFrameColumns
  *Result\WallTextureSamples = wallTally\TextureSamples
  *Result\WallUncoveredTexels = wallTally\UncoveredTexels
  *Result\WallShortHeightFallbacks = wallTally\ShortHeightFallbacks
  *Result\WallCoveredPixels = wallCoveredPixels
  *Result\WallSourceOverlaps = wallSourceOverlaps
  *Result\WallSourceOverlapsVerified = wallSourceOverlapsVerified
  *Result\ProvenanceEnabled = Bool(provenanceNeeded)
  *Result\ProvenanceAllocations = wallProducersAllocCount
  *Result\ProvenanceBytes = wallProducersBytes
  *Result\NonZeroBytes = nonzeroBytes
  *Result\ZeroBytes = zeroBytes
  *Result\ComposedTextures = cacheCount
  *Result\RequestedReferences = cacheRequestedReferences
  *Result\ReusedReferences = cacheReusedReferences
  *Result\MaskedMidSpans = cacheMaskedMidSpans
  *Result\ShortTextures = cacheShortTextures
  *Result\TextureCacheAllocations = cacheAllocations
  *Result\FlatCacheCount = flatCacheCount
  *Result\FlatCacheCapacity = flatCacheCapacity
  *Result\FlatCacheRequestedReferences = flatCacheRequested
  *Result\FlatCacheUniqueFlats = flatCacheUnique
  *Result\FlatCacheLoadedFlats = flatCacheLoaded
  *Result\FlatCacheAllocations = flatCacheAllocCount
  *Result\PlaneFrameAllocations = planeFrameAllocCount
  *Result\TimelineAllocations = timelineAllocCount
  *Result\ZLightAllocations = zlightAllocCount
  *Result\WallTableAllocations = tableAllocCount
  *Result\VisibilityAllocations = visibilityAllocations
  *Result\ClipAllocations = clipAllocations
  *Result\FrameAllocations = frameAllocCount
  *Result\CoverageAllocations = coverageAllocCount
  *Result\MetadataAllocations = metadataAllocations
  *Result\Allocations = allocationTotal
  *Result\VisitedNodes = visitedNodes
  *Result\VisitedSubsectors = visitedSubsectors
  *Result\ProcessedSegs = processedSegs
  *Result\EmittedFragments = emittedFragments
  *Result\SolidCandidates = solidCandidates
  *Result\PassCandidates = passCandidates
  *Result\BboxTests = bboxTests
  *Result\BboxOccluded = bboxOccluded
  *Result\OcclusionSkips = occlusionSkips
  *Result\Hash = spanHash
  If maskedRequested
    If pspriteRequested
      ; Preserve the world/masked stage hash (pre-weapon) while Hash is the
      ; new final frame including the PSprite overlay.
      *Result\MaskedFinalHash = maskedFinalHash
    Else
      *Result\MaskedFinalHash = spanHash
    EndIf
  EndIf
  *Result\FrameWidth = #PLANERENDER_FrameWidth
  *Result\FrameHeight = #PLANERENDER_FrameHeight
  If skyRequested
    *Result\SkyEnabled = 1
    *Result\SkyEpisode = *Sky\Episode
    *Result\SkyTextureIndex = -1
    *Result\SkyNonEmptyVisplanes = skyNonEmpty
    *Result\SkyEmptyVisplanes = skyEmpty
    *Result\SkyMarkedBands = skyMarkedBands
    *Result\SkyMarkedPixels = skyMarkedPixels
    *Result\SkyDrawnBands = skyDrawnBands
    *Result\SkyDrawnPixels = skyDrawnPixels
    *Result\SkySampledTexels = skySampledTexels
    *Result\SkyShortHeightFallbacks = skyShortFallbacks
    *Result\SkyUncoveredTexels = skyUncoveredTexels
    *Result\SkyOverlapAttempts = skyOverlapAttempts
    *Result\SkyOutOfBoundsAttempts = skyOutOfBounds
    *Result\SkyWallUnique = skyWallUnique
    *Result\SkyRegularUnique = skyRegularUnique
    *Result\SkySkyUnique = skySkyUnique
    *Result\SkyUncoveredPixels = skyUncoveredPixels
    *Result\SkyMaskBytes = skyMaskBytes
    If skyDrawEnabled
      *Result\SkyTextureIndex = localSkyConfig\TextureIndex
      *Result\SkyTextureWidth = localSkyConfig\TextureWidth
      *Result\SkyTextureHeight = localSkyConfig\TextureHeight
      *Result\SkyWidthMask = localSkyConfig\WidthMask
      *Result\SkyComposed = skyCache\Composed
      *Result\SkyTextureAllocations = skyCache\Allocations
      *Result\SkyMaskAllocations = skyMaskAllocCount
    EndIf
  EndIf
  *Result\MaskedEnabled = Bool(maskedEnabled)
  If maskedRequested
    *Result\DrawSegCount = drawSegCount
    *Result\DrawSegMaskedRecords = drawSegMaskedRecords
    *Result\DrawSegMaskedCells = drawSegMaskedCells
    *Result\DrawSegCapturedColumns = drawSegCaptured
    *Result\DrawSegConsumedColumns = drawSegConsumed
    *Result\DrawSegPendingColumns = drawSegPending
    *Result\DrawSegSilNone = drawSegSilNone
    *Result\DrawSegSilTop = drawSegSilTop
    *Result\DrawSegSilBottom = drawSegSilBottom
    *Result\DrawSegSilBoth = drawSegSilBoth
    *Result\DrawSegTopSnapshots = drawSegTopSnapshots
    *Result\DrawSegBottomSnapshots = drawSegBottomSnapshots
    *Result\DrawSegConstantTop = drawSegConstantTop
    *Result\DrawSegConstantBottom = drawSegConstantBottom
    *Result\DrawSegRecordBytes = drawSegRecordBytes
    *Result\DrawSegClipBytes = drawSegClipBytes
    *Result\DrawSegPendingBytes = drawSegPendingBytes
    *Result\DrawSegTotalBytes = drawSegTotalBytes
    *Result\DrawSegAllocations = drawSegAllocCount
    *Result\MaskedCacheCount = maskedCacheCount
    *Result\MaskedCacheDirectTextures = maskedCacheDirectTextures
    *Result\MaskedCacheFallbackTextures = maskedCacheFallbackTextures
    *Result\MaskedCacheDirectColumns = maskedCacheDirectColumns
    *Result\MaskedCacheFallbackColumns = maskedCacheFallbackColumns
    *Result\MaskedCacheDirectPosts = maskedCacheDirectPosts
    *Result\MaskedCacheFallbackRuns = maskedCacheFallbackRuns
    *Result\MaskedCacheDataBytes = maskedCacheDataBytes
    *Result\MaskedCachePeakBytes = maskedCachePeakBytes
    *Result\MaskedCacheAllocations = maskedCacheAllocCount
    *Result\MaskedProcessedRecords = maskedProcessedRecords
    *Result\MaskedProcessedColumns = maskedProcessedColumns
    *Result\MaskedSkippedConsumed = maskedSkippedConsumed
    *Result\MaskedEmptyColumns = maskedEmptyColumns
    *Result\MaskedPosts = maskedPosts
    *Result\MaskedPostRows = maskedPostRows
    *Result\MaskedWrites = maskedWrites
    *Result\MaskedUniquePixels = maskedUniquePixels
    *Result\MaskedRepeatedWrites = maskedRepeatedWrites
    *Result\MaskedOutOfPostSamples = maskedOutOfPostSamples
  *Result\MaskedOutOfPostRecordCount = maskedTally\OutOfPostRecordCount
  If maskedTally\OutOfPostRecordCount > 0
    CopyMemory(@maskedTally\OutOfPostRecords[0], @*Result\MaskedOutOfPostRecords[0],
               Int(SizeOf(MaskedOutOfPostSample)) * Int(maskedTally\OutOfPostRecordCount))
  EndIf
    *Result\MaskedClippedPosts = maskedClippedPosts
    *Result\MaskedClampedRows = maskedClampedRows
    *Result\MaskedOffscreenRows = maskedOffscreenRows
    *Result\MaskedBaseWall = maskedBaseWall
    *Result\MaskedBaseRegular = maskedBaseRegular
    *Result\MaskedBaseSky = maskedBaseSky
    *Result\MaskedBaseUncovered = maskedBaseUncovered
    *Result\MaskedChangedBytes = maskedChangedBytes
    *Result\MaskedOutsideOverlayDiff = maskedOutsideDiff
    *Result\MaskedOverlayBytes = Int(#PLANERENDER_CoverageBytes)
    *Result\MaskedBaseCopyBytes = Int(#PLANERENDER_CoverageBytes)
    *Result\MaskedBaseHash = maskedBaseHash
    *Result\MaskedOverlayAllocations = overlayAllocCount
    If spriteRequested
      *Result\SpriteEnabled = 1
      *Result\SpriteThings = spriteThings
      *Result\SpriteAdmitted = spriteAdmitted
      *Result\SpriteListed = spriteListed
      *Result\SpriteFilteredStart = spriteFilteredStart
      *Result\SpriteFilteredDeathmatch = spriteFilteredDeathmatch
      *Result\SpriteFilteredMultiplayer = spriteFilteredMultiplayer
      *Result\SpriteFilteredSkill = spriteFilteredSkill
      *Result\SpriteFilteredNoSector = spriteFilteredNoSector
      *Result\SpriteRejectedNonpositive = spriteRejectedNonpositive
      *Result\SpriteRejectedCommercialOnly = spriteRejectedCommercial
      *Result\SpriteSectorVisits = spriteSectorVisits
      *Result\SpriteUniqueSectors = spriteUniqueSectors
      *Result\SpriteDuplicateVisits = spriteDuplicateVisits
      *Result\SpriteZeroSpanVisits = spriteZeroSpanVisits
      *Result\SpriteProjected = spriteProjected
      *Result\SpriteVisible = spriteVisible
      *Result\SpriteRejectedNear = spriteRejectedNear
      *Result\SpriteRejectedSide = spriteRejectedSide
      *Result\SpriteRejectedOffRight = spriteRejectedOffRight
      *Result\SpriteRejectedOffLeft = spriteRejectedOffLeft
      *Result\SpriteRejectedEmpty = spriteRejectedEmpty
      *Result\SpriteRejectedBadScale = spriteRejectedBadScale
      *Result\SpriteRequestCount = spriteRequestCount
      *Result\SpriteFrameSetCount = spriteFrameSetCount
      *Result\SpriteCacheCount = spriteCacheCount
      *Result\SpriteCachePosts = spriteCachePosts
      *Result\SpriteCacheColumnBytes = spriteCacheColumnBytes
      *Result\SpriteCachePostBytes = spriteCachePostBytes
      *Result\SpriteCacheDataBytes = spriteCacheDataBytes
      *Result\SpriteCachePeakBytes = spriteCachePeakBytes
      *Result\SpriteCacheAllocations = spriteCacheAllocCount
      *Result\SpriteDrawn = spriteResult\DrawTally\SpritesDrawn
      *Result\SpriteEmpty = spriteResult\DrawTally\SpritesEmpty
      *Result\SpriteProcessedColumns = spriteResult\DrawTally\ProcessedColumns
      *Result\SpritePosts = spriteResult\DrawTally\Posts
      *Result\SpritePostRows = spriteResult\DrawTally\PostRows
      *Result\SpriteWrites = spriteResult\DrawTally\Writes
      *Result\SpriteUniquePixels = spriteResult\DrawTally\UniquePixels
      *Result\SpriteRepeatedWrites = spriteResult\DrawTally\RepeatedWrites
      *Result\SpriteFullbrightPixels = spriteResult\DrawTally\FullbrightPixels
      *Result\SpriteFuzzPixels = spriteResult\DrawTally\FuzzPixels
      *Result\SpriteClippedPosts = spriteResult\DrawTally\ClippedPosts
      *Result\SpriteEmptyPosts = spriteResult\DrawTally\EmptyPosts
      *Result\SpriteOffscreenRows = spriteResult\DrawTally\OffscreenRows
      *Result\SpriteClampedRows = spriteResult\DrawTally\ClampedRows
      *Result\SpriteOutOfPostSamples = spriteResult\DrawTally\OutOfPostSamples
      *Result\SpriteOutOfPostRecordCount = spriteResult\DrawTally\OutOfPostRecordCount
      If spriteResult\DrawTally\OutOfPostRecordCount > 0
        CopyMemory(@spriteResult\DrawTally\OutOfPostRecords[0],
                   @*Result\SpriteOutOfPostRecords[0],
                   Int(SizeOf(SpriteOutOfPostSample)) * Int(spriteResult\DrawTally\OutOfPostRecordCount))
      EndIf
      *Result\SpriteDrawsegsScanned = spriteResult\DrawTally\DrawsegsScanned
      *Result\SpriteTopAssigned = spriteResult\DrawTally\TopAssigned
      *Result\SpriteBottomAssigned = spriteResult\DrawTally\BottomAssigned
      *Result\SpriteTieSideChecks = spriteResult\DrawTally\TieSideChecks
      *Result\SpriteTieSideTrue = spriteResult\DrawTally\TieSideTrue
      *Result\SpriteTieSideFalse = spriteResult\DrawTally\TieSideFalse
      *Result\SpriteMaskedPartialCalls = spriteResult\DrawTally\MaskedPartialCalls
      *Result\SpriteMaskedPartialColumns = spriteResult\DrawTally\MaskedPartialColumns
      *Result\SpriteMaskedPartialConsumed = spriteResult\DrawTally\MaskedPartialConsumed
      *Result\SpriteMaskedFinalCalls = spriteResult\DrawTally\MaskedFinalCalls
      *Result\SpriteMaskedFinalColumns = spriteResult\DrawTally\MaskedFinalColumns
      *Result\SpriteMaskedFinalConsumed = spriteResult\DrawTally\MaskedFinalConsumed
      *Result\SpriteMaskedSkippedConsumed = spriteResult\DrawTally\MaskedSkippedConsumed
      *Result\SpriteOverlayBytes = Int(#PLANERENDER_CoverageBytes) * 2
      *Result\SpriteUnionUnique = spriteUnionUnique
      *Result\SpriteMaskedIntersection = spriteMaskedIntersection
      *Result\SpriteOutsideDiff = spriteOutsideDiff
      *Result\SpriteMaskErrors = spriteMaskErrors
      *Result\SpriteChangedBytes = spriteChangedBytes
      *Result\SpriteUnionAllocations = 2
      *Result\SpriteWorkBytes = spriteWorkBytes
      *Result\SpriteAllocations = spriteAllocCount
      If pspriteRequested
        *Result\PSpriteEnabled = 1
        *Result\PSpriteSuppressed = pspriteModel\Suppressed
        *Result\PSpriteWeaponId = pspriteModel\WeaponId
        *Result\PSpriteFlashEnabled = pspriteModel\FlashEnabled
        *Result\PSpriteActiveSlots = pspriteModel\ActiveSlotCount
        *Result\PSpriteSector = pspriteModel\Sector
        *Result\PSpriteSectorLight = pspriteModel\SectorLight
        *Result\PSpriteLightNum = pspriteModel\LightNum
        *Result\PSpriteExtraLight = pspriteModel\ExtraLight
        *Result\PSpriteInvisibility = pspriteModel\Invisibility
        *Result\PSpriteFuzzActive = pspriteModel\FuzzActive
        *Result\PSpriteWeaponState = pspriteModel\Weapon\StateId
        *Result\PSpriteFlashState = pspriteModel\Flash\StateId
        *Result\PSpriteWeaponPatch = pspriteModel\Weapon\PatchWadIndex
        *Result\PSpriteFlashPatch = pspriteModel\Flash\PatchWadIndex
        *Result\PSpriteWeaponFrame = pspriteModel\Weapon\FrameIndex
        *Result\PSpriteFlashFrame = pspriteModel\Flash\FrameIndex
        *Result\PSpriteWeaponFlip = pspriteModel\Weapon\Flip
        *Result\PSpriteFlashFlip = pspriteModel\Flash\Flip
        *Result\PSpriteWeaponSX = pspriteModel\Weapon\SX
        *Result\PSpriteFlashSX = pspriteModel\Flash\SX
        *Result\PSpriteWeaponSY = pspriteModel\Weapon\SY
        *Result\PSpriteFlashSY = pspriteModel\Flash\SY
        *Result\PSpriteWeaponX1Raw = pspriteModel\Weapon\X1Raw
        *Result\PSpriteWeaponX2Raw = pspriteModel\Weapon\X2Raw
        *Result\PSpriteFlashX1Raw = pspriteModel\Flash\X1Raw
        *Result\PSpriteFlashX2Raw = pspriteModel\Flash\X2Raw
        *Result\PSpriteWeaponX1 = pspriteModel\Weapon\X1
        *Result\PSpriteWeaponX2 = pspriteModel\Weapon\X2
        *Result\PSpriteFlashX1 = pspriteModel\Flash\X1
        *Result\PSpriteFlashX2 = pspriteModel\Flash\X2
        *Result\PSpriteWeaponScale = pspriteModel\Weapon\Scale
        *Result\PSpriteFlashScale = pspriteModel\Flash\Scale
        *Result\PSpriteWeaponXiscale = pspriteModel\Weapon\Xiscale
        *Result\PSpriteFlashXiscale = pspriteModel\Flash\Xiscale
        *Result\PSpriteWeaponStartFrac = pspriteModel\Weapon\StartFrac
        *Result\PSpriteFlashStartFrac = pspriteModel\Flash\StartFrac
        *Result\PSpriteWeaponTextureMid = pspriteModel\Weapon\TextureMid
        *Result\PSpriteFlashTextureMid = pspriteModel\Flash\TextureMid
        *Result\PSpriteWeaponLightMap = pspriteModel\Weapon\LightMap
        *Result\PSpriteFlashLightMap = pspriteModel\Flash\LightMap
        *Result\PSpriteWeaponVisible = pspriteModel\Weapon\Visible
        *Result\PSpriteFlashVisible = pspriteModel\Flash\Visible
        *Result\PSpriteWeaponDrawn = pspriteDrawResult\Weapon\Drawn
        *Result\PSpriteFlashDrawn = pspriteDrawResult\Flash\Drawn
        *Result\PSpriteCacheCount = pspriteModel\CacheCount
        *Result\PSpriteCachePosts = pspriteModel\CachePosts
        *Result\PSpriteCacheColumnBytes = pspriteModel\CacheColumnBytes
        *Result\PSpriteCachePostBytes = pspriteModel\CachePostBytes
        *Result\PSpriteCacheDataBytes = pspriteModel\CacheDataBytes
        *Result\PSpriteCachePeakBytes = pspriteModel\CachePeakBytes
        *Result\PSpriteCacheAllocations = pspriteModel\CacheAllocations
        *Result\PSpriteWeaponWrites = pspriteDrawResult\Weapon\Writes
        *Result\PSpriteWeaponUnique = pspriteDrawResult\Weapon\Unique
        *Result\PSpriteWeaponRepeated = pspriteDrawResult\Weapon\Repeated
        *Result\PSpriteWeaponFullbright = pspriteDrawResult\Weapon\FullbrightPixels
        *Result\PSpriteWeaponFuzz = pspriteDrawResult\Weapon\FuzzPixels
        *Result\PSpriteWeaponClipped = pspriteDrawResult\Weapon\ClippedPosts
        *Result\PSpriteWeaponEmpty = pspriteDrawResult\Weapon\EmptyPosts
        *Result\PSpriteWeaponOffscreen = pspriteDrawResult\Weapon\OffscreenRows
        *Result\PSpriteWeaponClamped = pspriteDrawResult\Weapon\ClampedRows
        *Result\PSpriteWeaponOutOfPost = pspriteDrawResult\Weapon\OutOfPostSamples
        *Result\PSpriteFlashWrites = pspriteDrawResult\Flash\Writes
        *Result\PSpriteFlashUnique = pspriteDrawResult\Flash\Unique
        *Result\PSpriteFlashRepeated = pspriteDrawResult\Flash\Repeated
        *Result\PSpriteFlashFullbright = pspriteDrawResult\Flash\FullbrightPixels
        *Result\PSpriteFlashFuzz = pspriteDrawResult\Flash\FuzzPixels
        *Result\PSpriteFlashClipped = pspriteDrawResult\Flash\ClippedPosts
        *Result\PSpriteFlashEmpty = pspriteDrawResult\Flash\EmptyPosts
        *Result\PSpriteFlashOffscreen = pspriteDrawResult\Flash\OffscreenRows
        *Result\PSpriteFlashClamped = pspriteDrawResult\Flash\ClampedRows
        *Result\PSpriteFlashOutOfPost = pspriteDrawResult\Flash\OutOfPostSamples
        *Result\PSpriteWeaponColumns = pspriteDrawResult\Weapon\ProcessedColumns
        *Result\PSpriteFlashColumns = pspriteDrawResult\Flash\ProcessedColumns
        *Result\PSpriteWeaponPosts = pspriteDrawResult\Weapon\Posts
        *Result\PSpriteFlashPosts = pspriteDrawResult\Flash\Posts
        *Result\PSpriteWeaponPostRows = pspriteDrawResult\Weapon\PostRows
        *Result\PSpriteFlashPostRows = pspriteDrawResult\Flash\PostRows
        *Result\PSpriteIntersection = pspriteDrawResult\Intersection
        *Result\PSpriteUnionUnique = pspriteDrawResult\UnionUnique
        *Result\PSpriteTotalWrites = pspriteDrawResult\Weapon\Writes + pspriteDrawResult\Flash\Writes
        *Result\PSpriteTotalRepeated = *Result\PSpriteTotalWrites - pspriteDrawResult\UnionUnique
        *Result\PSpriteOutsideDiff = pspriteDrawResult\OutsideDiff
        *Result\PSpriteMaskErrors = pspriteDrawResult\MaskErrors
        *Result\PSpriteChangedBytes = pspriteDrawResult\ChangedBytes
        *Result\PSpriteOverlayBytes = Int(#PLANERENDER_CoverageBytes) * 4
        *Result\PSpriteBaseHash = pspriteBaseHash
        *Result\PSpriteFinalHash = pspriteFinalHash
        *Result\PSpriteWorkBytes = pspriteWorkBytes
        *Result\PSpriteAllocations = pspriteModel\Allocations + pspriteAllocCount
        *Result\PSpriteFuzzStart = pspriteFuzzStart
        *Result\PSpriteFuzzEnd = pspriteDrawResult\FuzzEnd
      EndIf
      *Result\MaskedBaseWall = spriteBaseWall
      *Result\MaskedBaseRegular = spriteBaseRegular
      *Result\MaskedBaseSky = spriteBaseSky
      *Result\MaskedBaseUncovered = spriteBaseUncovered
      *Result\MaskedChangedBytes = spriteChangedBytes
      *Result\MaskedOutsideOverlayDiff = spriteOutsideDiff
    EndIf
  EndIf
  *Result\Ready = 1
  *Result\AnimEnabled = animEnabled
  *Result\AnimLevelTime = animLevelTime
  *Result\AnimTextureCycles = animTextureCycles
  *Result\AnimFlatCycles = animFlatCycles
  *Result\AnimTextureMapped = animTextureMapped
  *Result\AnimTextureChanged = animTextureChanged
  *Result\AnimFlatMapped = animFlatMapped
  *Result\AnimFlatChanged = animFlatChanged
  *Result\AnimOverlapEntries = animOverlapEntries
  *Result\AnimTranslatedWallRefs = animTranslatedWallRefs
  *Result\AnimTranslatedMiddle = animTranslatedMiddle
  *Result\AnimTranslatedTop = animTranslatedTop
  *Result\AnimTranslatedBottom = animTranslatedBottom
  *Result\AnimTranslatedFlatRefs = planeTally\TranslatedFlatReferences
  *Result\AnimTranslatedFlatPixels = planeTally\TranslatedFlatPixels
  *Result\AnimTranslatedFloorPixels = planeTally\TranslatedFloorPixels
  *Result\AnimTranslatedCeilingPixels = planeTally\TranslatedCeilingPixels
  *Result\AnimTranslatedMaskedRefs = maskedTranslatedRefs
  *Result\AnimAllocations = animAllocations
  *Result\AnimTableBytes = animTableBytes
  *Result\AnimTableHash = animTableHash

  ; Release local owning objects after publication; caller plane/timeline and
  ; visibility result are reset exactly once. Coverage is private bytes.
  If *coverage <> 0
    FreeMemory(*coverage)
    *coverage = 0
  EndIf
  If wallProducersMemory <> 0
    FreeMemory(wallProducersMemory)
    wallProducersMemory = 0
    *wallProducers = 0
  EndIf
  If baseCopyMemory <> 0
    FreeMemory(baseCopyMemory)
    baseCopyMemory = 0
    *baseCopy = 0
  EndIf
  If overlayMemory <> 0
    FreeMemory(overlayMemory)
    overlayMemory = 0
    *overlay = 0
  EndIf
  If spriteMaskMemory <> 0
    FreeMemory(spriteMaskMemory)
    spriteMaskMemory = 0
  EndIf
  If spriteUnionMemory <> 0
    FreeMemory(spriteUnionMemory)
    spriteUnionMemory = 0
  EndIf
  If pspriteBaseMemory <> 0
    FreeMemory(pspriteBaseMemory)
    pspriteBaseMemory = 0
  EndIf
  If pspriteWeaponMemory <> 0
    FreeMemory(pspriteWeaponMemory)
    pspriteWeaponMemory = 0
  EndIf
  If pspriteFlashMemory <> 0
    FreeMemory(pspriteFlashMemory)
    pspriteFlashMemory = 0
  EndIf
  If pspriteUnionMemory <> 0
    FreeMemory(pspriteUnionMemory)
    pspriteUnionMemory = 0
  EndIf
  If pspriteStarted <> 0
    PSpriteResultReset(@pspriteModel)
  EndIf
  PSpriteDrawResultReset(@pspriteDrawResult)
  If spriteStarted <> 0
    SpriteRenderResultReset(@spriteResult)
  EndIf
  If skyCoverageMemory <> 0
    FreeMemory(skyCoverageMemory)
    skyCoverageMemory = 0
  EndIf
  If planeCoverageMemory <> 0
    FreeMemory(planeCoverageMemory)
    planeCoverageMemory = 0
  EndIf
  If skyCacheStarted
    SkyTextureCacheReset(@skyCache)
  EndIf
  WallVerticalClipReset(@clip)
  WallScalelightTableReset(@table)
  PlaneZLightTableReset(@zlight)
  WallTextureCacheReset(@cache)
  PlaneFlatCacheReset(@flatsCache)
  If maskedCacheStarted
    MaskedTextureCacheReset(@maskedCache)
  EndIf
  If drawSegStarted
    DrawSegFrameReset(@drawSegs)
  EndIf
  PlaneFrameReset(@planeFrame)
  PlaneTimelineReset(@timeline)
  WallVisibilityReset(@visibility)
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True

  PlaneRenderFailure:
  If coverageMemory <> 0
    FreeMemory(coverageMemory)
  EndIf
  If wallProducersMemory <> 0
    FreeMemory(wallProducersMemory)
  EndIf
  If baseCopyMemory <> 0
    FreeMemory(baseCopyMemory)
  EndIf
  If overlayMemory <> 0
    FreeMemory(overlayMemory)
  EndIf
  If spriteMaskMemory <> 0
    FreeMemory(spriteMaskMemory)
  EndIf
  If spriteUnionMemory <> 0
    FreeMemory(spriteUnionMemory)
  EndIf
  If pspriteBaseMemory <> 0
    FreeMemory(pspriteBaseMemory)
  EndIf
  If pspriteWeaponMemory <> 0
    FreeMemory(pspriteWeaponMemory)
  EndIf
  If pspriteFlashMemory <> 0
    FreeMemory(pspriteFlashMemory)
  EndIf
  If pspriteUnionMemory <> 0
    FreeMemory(pspriteUnionMemory)
  EndIf
  If pspriteStarted <> 0
    PSpriteResultReset(@pspriteModel)
  EndIf
  PSpriteDrawResultReset(@pspriteDrawResult)
  If spriteStarted <> 0
    SpriteRenderResultReset(@spriteResult)
  EndIf
  If skyCoverageMemory <> 0
    FreeMemory(skyCoverageMemory)
    skyCoverageMemory = 0
  EndIf
  If planeCoverageMemory <> 0
    FreeMemory(planeCoverageMemory)
    planeCoverageMemory = 0
  EndIf
  If skyCacheStarted
    SkyTextureCacheReset(@skyCache)
  EndIf
  If frameStarted
    FrameBufferReset(@frame)
  EndIf
  If wallClipStarted
    WallVerticalClipReset(@clip)
  EndIf
  If tableStarted
    WallScalelightTableReset(@table)
  EndIf
  If zlightStarted
    PlaneZLightTableReset(@zlight)
  EndIf
  If cacheStarted
    WallTextureCacheReset(@cache)
  EndIf
  If flatCacheStarted
    PlaneFlatCacheReset(@flatsCache)
  EndIf
  If maskedCacheStarted
    MaskedTextureCacheReset(@maskedCache)
  EndIf
  If drawSegStarted
    DrawSegFrameReset(@drawSegs)
  EndIf
  If visibilityStarted
    WallVisibilityReset(@visibility)
  EndIf
  ; The online Build either published or already reset the caller-owned plane
  ; frame/timeline; the cleanup reset is idempotent and leaves reusable empties.
  PlaneFrameReset(@planeFrame)
  PlaneTimelineReset(@timeline)
  If failureText = ""
    failureText = gPlaneRenderMain_LastError
  EndIf
  savedFailureText = failureText
  If savedFailureText = ""
    If PlaneRenderLastError() <> ""
      savedFailureText = PlaneRenderLastError()
    ElseIf WallVisibilityLastError() <> ""
      savedFailureText = WallVisibilityLastError()
    ElseIf PlaneDrawLastError() <> ""
      savedFailureText = PlaneDrawLastError()
    Else
      savedFailureText = "Combined plane frame failed without a specific diagnostic."
    EndIf
  EndIf
  PlaneRenderFailureFinalize(*Result, savedFailureText)
  ProcedureReturn #False
EndProcedure

; Transaction failure finalizer: release result-owned plan arrays and preserve
; the deepest failure text. Target was never touched.
Procedure.i PlaneRenderFailureFinalize(*Result.PlaneRenderResult, FailureText.s)
  Protected saved.s = FailureText
  If saved = ""
    saved = gPlaneRenderMain_LastError
    If saved = ""
      saved = "Combined plane frame failed without a specific diagnostic."
    EndIf
  EndIf
  If PlaneRenderResultReset(*Result) = #False
    ; Preserve the transaction failure text over reset metadata diagnostics.
    If saved = ""
      saved = gPlaneRenderMain_LastError
    EndIf
  EndIf
  PlaneRenderSetError(saved)
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Read-only accessors
; ---------------------------------------------------------------------------

; All output pointers may be null; accesses bounded and never partial writes.
Procedure.i PlaneRenderGetStats(*Result.PlaneRenderResult,
                                *SpanCount.Long, *SegmentCount.Long,
                                *SegmentCapacity.Long,
                                *TexturePlanCount.Long, *TexturePlanCapacity.Long,
                                *Visplanes.Long, *RegularVisplanes.Long,
                                *SkyVisplanes.Long, *EmptyVisplanes.Long,
                                *PopulatedVisplanes.Long,
                                *SkyDeferredBands.Long, *SkyDeferredPixels.Long,
                                *PlaneSpans.Long, *PlanePixels.Long,
                                *PlaneOpenedRows.Long, *PlaneClosedRows.Long,
                                *PlaneRowCacheHits.Long, *PlaneRowCacheMisses.Long,
                                *PlaneColormapTexels.Long,
                                *FloorVisplanes.Long, *CeilingVisplanes.Long,
                                *FloorPixels.Long, *CeilingPixels.Long,
                                *FindCalls.Long, *FindReuse.Long, *FindCreate.Long,
                                *CheckCalls.Long, *CheckMerges.Long, *CheckSplits.Long,
                                *MarkCeilingCalls.Long, *MarkFloorCalls.Long,
                                *MarkCeilingBands.Long, *MarkFloorBands.Long,
                                *TimelineVisits.Long, *TimelineEvents.Long,
                                *ZeroSpanVisits.Long, *SkyFindVisits.Long,
                                *RegularFindVisits.Long,
                                *TimelineMarkedCeilingColumns.Long,
                                *TimelineMarkedFloorColumns.Long,
                                *TimelineStoredCeilingBands.Long,
                                *TimelineStoredFloorBands.Long,
                                *WallProcessedColumns.Long,
                                *WallTextureColumnsComputed.Long,
                                *WallMiddlePixels.Long, *WallUpperPixels.Long,
                                *WallLowerPixels.Long, *WallDrawnPixels.Long,
                                *WallMiddleRanges.Long, *WallUpperRanges.Long,
                                *WallLowerRanges.Long, *WallDrawRanges.Long,
                                *WallEmptyColumns.Long, *WallClippedColumns.Long,
                                *WallOutOfFrameColumns.Long,
                                *WallTextureSamples.Long,
                                *WallUncoveredTexels.Long,
                                *WallShortHeightFallbacks.Long,
                                *WallCoveredPixels.Long,
                                *NonZeroBytes.Long, *ZeroBytes.Long,
                                *ComposedTextures.Long,
                                *RequestedReferences.Long,
                                *ReusedReferences.Long,
                                *MaskedMidSpans.Long, *ShortTextures.Long,
                                *TextureCacheAllocations.Long,
                                *FlatCacheCount.Long, *FlatCacheCapacity.Long,
                                *FlatCacheRequestedReferences.Long,
                                *FlatCacheUniqueFlats.Long,
                                *FlatCacheLoadedFlats.Long,
                                *FlatCacheAllocations.Long,
                                *PlaneFrameAllocations.Long,
                                *TimelineAllocations.Long,
                                *ZLightAllocations.Long,
                                *WallTableAllocations.Long,
                                *VisibilityAllocations.Long,
                                *ClipAllocations.Long, *FrameAllocations.Long,
                                *CoverageAllocations.Long,
                                *MetadataAllocations.Long,
                                *Allocations.Long,
                                *VisitedNodes.Long, *VisitedSubsectors.Long,
                                *ProcessedSegs.Long, *EmittedFragments.Long,
                                *SolidCandidates.Long, *PassCandidates.Long,
                                *BboxTests.Long, *BboxOccluded.Long,
                                *OcclusionSkips.Long,
                                *Hash.Quad)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *SpanCount <> 0
    PokeL(*SpanCount, *Result\SpanCount)
  EndIf
  If *SegmentCount <> 0
    PokeL(*SegmentCount, *Result\SegmentCount)
  EndIf
  If *SegmentCapacity <> 0
    PokeL(*SegmentCapacity, *Result\SegmentCapacity)
  EndIf
  If *TexturePlanCount <> 0
    PokeL(*TexturePlanCount, *Result\TexturePlanCount)
  EndIf
  If *TexturePlanCapacity <> 0
    PokeL(*TexturePlanCapacity, *Result\TexturePlanCapacity)
  EndIf
  If *Visplanes <> 0
    PokeL(*Visplanes, *Result\Visplanes)
  EndIf
  If *RegularVisplanes <> 0
    PokeL(*RegularVisplanes, *Result\RegularVisplanes)
  EndIf
  If *SkyVisplanes <> 0
    PokeL(*SkyVisplanes, *Result\SkyVisplanes)
  EndIf
  If *EmptyVisplanes <> 0
    PokeL(*EmptyVisplanes, *Result\EmptyVisplanes)
  EndIf
  If *PopulatedVisplanes <> 0
    PokeL(*PopulatedVisplanes, *Result\PopulatedVisplanes)
  EndIf
  If *SkyDeferredBands <> 0
    PokeL(*SkyDeferredBands, *Result\SkyDeferredBands)
  EndIf
  If *SkyDeferredPixels <> 0
    PokeL(*SkyDeferredPixels, *Result\SkyDeferredPixels)
  EndIf
  If *PlaneSpans <> 0
    PokeL(*PlaneSpans, *Result\PlaneSpans)
  EndIf
  If *PlanePixels <> 0
    PokeL(*PlanePixels, *Result\PlanePixels)
  EndIf
  If *PlaneOpenedRows <> 0
    PokeL(*PlaneOpenedRows, *Result\PlaneOpenedRows)
  EndIf
  If *PlaneClosedRows <> 0
    PokeL(*PlaneClosedRows, *Result\PlaneClosedRows)
  EndIf
  If *PlaneRowCacheHits <> 0
    PokeL(*PlaneRowCacheHits, *Result\PlaneRowCacheHits)
  EndIf
  If *PlaneRowCacheMisses <> 0
    PokeL(*PlaneRowCacheMisses, *Result\PlaneRowCacheMisses)
  EndIf
  If *PlaneColormapTexels <> 0
    PokeL(*PlaneColormapTexels, *Result\PlaneColormapTexels)
  EndIf
  If *FloorVisplanes <> 0
    PokeL(*FloorVisplanes, *Result\FloorVisplanes)
  EndIf
  If *CeilingVisplanes <> 0
    PokeL(*CeilingVisplanes, *Result\CeilingVisplanes)
  EndIf
  If *FloorPixels <> 0
    PokeL(*FloorPixels, *Result\FloorPixels)
  EndIf
  If *CeilingPixels <> 0
    PokeL(*CeilingPixels, *Result\CeilingPixels)
  EndIf
  If *FindCalls <> 0
    PokeL(*FindCalls, *Result\FindCalls)
  EndIf
  If *FindReuse <> 0
    PokeL(*FindReuse, *Result\FindReuse)
  EndIf
  If *FindCreate <> 0
    PokeL(*FindCreate, *Result\FindCreate)
  EndIf
  If *CheckCalls <> 0
    PokeL(*CheckCalls, *Result\CheckCalls)
  EndIf
  If *CheckMerges <> 0
    PokeL(*CheckMerges, *Result\CheckMerges)
  EndIf
  If *CheckSplits <> 0
    PokeL(*CheckSplits, *Result\CheckSplits)
  EndIf
  If *MarkCeilingCalls <> 0
    PokeL(*MarkCeilingCalls, *Result\MarkCeilingCalls)
  EndIf
  If *MarkFloorCalls <> 0
    PokeL(*MarkFloorCalls, *Result\MarkFloorCalls)
  EndIf
  If *MarkCeilingBands <> 0
    PokeL(*MarkCeilingBands, *Result\MarkCeilingBands)
  EndIf
  If *MarkFloorBands <> 0
    PokeL(*MarkFloorBands, *Result\MarkFloorBands)
  EndIf
  If *TimelineVisits <> 0
    PokeL(*TimelineVisits, *Result\TimelineVisits)
  EndIf
  If *TimelineEvents <> 0
    PokeL(*TimelineEvents, *Result\TimelineEvents)
  EndIf
  If *ZeroSpanVisits <> 0
    PokeL(*ZeroSpanVisits, *Result\ZeroSpanVisits)
  EndIf
  If *SkyFindVisits <> 0
    PokeL(*SkyFindVisits, *Result\SkyFindVisits)
  EndIf
  If *RegularFindVisits <> 0
    PokeL(*RegularFindVisits, *Result\RegularFindVisits)
  EndIf
  If *TimelineMarkedCeilingColumns <> 0
    PokeL(*TimelineMarkedCeilingColumns, *Result\TimelineMarkedCeilingColumns)
  EndIf
  If *TimelineMarkedFloorColumns <> 0
    PokeL(*TimelineMarkedFloorColumns, *Result\TimelineMarkedFloorColumns)
  EndIf
  If *TimelineStoredCeilingBands <> 0
    PokeL(*TimelineStoredCeilingBands, *Result\TimelineStoredCeilingBands)
  EndIf
  If *TimelineStoredFloorBands <> 0
    PokeL(*TimelineStoredFloorBands, *Result\TimelineStoredFloorBands)
  EndIf
  If *WallProcessedColumns <> 0
    PokeL(*WallProcessedColumns, *Result\WallProcessedColumns)
  EndIf
  If *WallTextureColumnsComputed <> 0
    PokeL(*WallTextureColumnsComputed, *Result\WallTextureColumnsComputed)
  EndIf
  If *WallMiddlePixels <> 0
    PokeL(*WallMiddlePixels, *Result\WallMiddlePixels)
  EndIf
  If *WallUpperPixels <> 0
    PokeL(*WallUpperPixels, *Result\WallUpperPixels)
  EndIf
  If *WallLowerPixels <> 0
    PokeL(*WallLowerPixels, *Result\WallLowerPixels)
  EndIf
  If *WallDrawnPixels <> 0
    PokeL(*WallDrawnPixels, *Result\WallDrawnPixels)
  EndIf
  If *WallMiddleRanges <> 0
    PokeL(*WallMiddleRanges, *Result\WallMiddleRanges)
  EndIf
  If *WallUpperRanges <> 0
    PokeL(*WallUpperRanges, *Result\WallUpperRanges)
  EndIf
  If *WallLowerRanges <> 0
    PokeL(*WallLowerRanges, *Result\WallLowerRanges)
  EndIf
  If *WallDrawRanges <> 0
    PokeL(*WallDrawRanges, *Result\WallDrawRanges)
  EndIf
  If *WallEmptyColumns <> 0
    PokeL(*WallEmptyColumns, *Result\WallEmptyColumns)
  EndIf
  If *WallClippedColumns <> 0
    PokeL(*WallClippedColumns, *Result\WallClippedColumns)
  EndIf
  If *WallOutOfFrameColumns <> 0
    PokeL(*WallOutOfFrameColumns, *Result\WallOutOfFrameColumns)
  EndIf
  If *WallTextureSamples <> 0
    PokeL(*WallTextureSamples, *Result\WallTextureSamples)
  EndIf
  If *WallUncoveredTexels <> 0
    PokeL(*WallUncoveredTexels, *Result\WallUncoveredTexels)
  EndIf
  If *WallShortHeightFallbacks <> 0
    PokeL(*WallShortHeightFallbacks, *Result\WallShortHeightFallbacks)
  EndIf
  If *WallCoveredPixels <> 0
    PokeL(*WallCoveredPixels, *Result\WallCoveredPixels)
  EndIf
  If *NonZeroBytes <> 0
    PokeL(*NonZeroBytes, *Result\NonZeroBytes)
  EndIf
  If *ZeroBytes <> 0
    PokeL(*ZeroBytes, *Result\ZeroBytes)
  EndIf
  If *ComposedTextures <> 0
    PokeL(*ComposedTextures, *Result\ComposedTextures)
  EndIf
  If *RequestedReferences <> 0
    PokeL(*RequestedReferences, *Result\RequestedReferences)
  EndIf
  If *ReusedReferences <> 0
    PokeL(*ReusedReferences, *Result\ReusedReferences)
  EndIf
  If *MaskedMidSpans <> 0
    PokeL(*MaskedMidSpans, *Result\MaskedMidSpans)
  EndIf
  If *ShortTextures <> 0
    PokeL(*ShortTextures, *Result\ShortTextures)
  EndIf
  If *TextureCacheAllocations <> 0
    PokeL(*TextureCacheAllocations, *Result\TextureCacheAllocations)
  EndIf
  If *FlatCacheCount <> 0
    PokeL(*FlatCacheCount, *Result\FlatCacheCount)
  EndIf
  If *FlatCacheCapacity <> 0
    PokeL(*FlatCacheCapacity, *Result\FlatCacheCapacity)
  EndIf
  If *FlatCacheRequestedReferences <> 0
    PokeL(*FlatCacheRequestedReferences, *Result\FlatCacheRequestedReferences)
  EndIf
  If *FlatCacheUniqueFlats <> 0
    PokeL(*FlatCacheUniqueFlats, *Result\FlatCacheUniqueFlats)
  EndIf
  If *FlatCacheLoadedFlats <> 0
    PokeL(*FlatCacheLoadedFlats, *Result\FlatCacheLoadedFlats)
  EndIf
  If *FlatCacheAllocations <> 0
    PokeL(*FlatCacheAllocations, *Result\FlatCacheAllocations)
  EndIf
  If *PlaneFrameAllocations <> 0
    PokeL(*PlaneFrameAllocations, *Result\PlaneFrameAllocations)
  EndIf
  If *TimelineAllocations <> 0
    PokeL(*TimelineAllocations, *Result\TimelineAllocations)
  EndIf
  If *ZLightAllocations <> 0
    PokeL(*ZLightAllocations, *Result\ZLightAllocations)
  EndIf
  If *WallTableAllocations <> 0
    PokeL(*WallTableAllocations, *Result\WallTableAllocations)
  EndIf
  If *VisibilityAllocations <> 0
    PokeL(*VisibilityAllocations, *Result\VisibilityAllocations)
  EndIf
  If *ClipAllocations <> 0
    PokeL(*ClipAllocations, *Result\ClipAllocations)
  EndIf
  If *FrameAllocations <> 0
    PokeL(*FrameAllocations, *Result\FrameAllocations)
  EndIf
  If *CoverageAllocations <> 0
    PokeL(*CoverageAllocations, *Result\CoverageAllocations)
  EndIf
  If *MetadataAllocations <> 0
    PokeL(*MetadataAllocations, *Result\MetadataAllocations)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Result\Allocations)
  EndIf
  If *VisitedNodes <> 0
    PokeL(*VisitedNodes, *Result\VisitedNodes)
  EndIf
  If *VisitedSubsectors <> 0
    PokeL(*VisitedSubsectors, *Result\VisitedSubsectors)
  EndIf
  If *ProcessedSegs <> 0
    PokeL(*ProcessedSegs, *Result\ProcessedSegs)
  EndIf
  If *EmittedFragments <> 0
    PokeL(*EmittedFragments, *Result\EmittedFragments)
  EndIf
  If *SolidCandidates <> 0
    PokeL(*SolidCandidates, *Result\SolidCandidates)
  EndIf
  If *PassCandidates <> 0
    PokeL(*PassCandidates, *Result\PassCandidates)
  EndIf
  If *BboxTests <> 0
    PokeL(*BboxTests, *Result\BboxTests)
  EndIf
  If *BboxOccluded <> 0
    PokeL(*BboxOccluded, *Result\BboxOccluded)
  EndIf
  If *OcclusionSkips <> 0
    PokeL(*OcclusionSkips, *Result\OcclusionSkips)
  EndIf
  If *Hash <> 0
    PokeQ(*Hash, *Result\Hash)
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.s PlaneRenderGetHashText(*Result.PlaneRenderResult)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render result is not initialized.")
    ProcedureReturn ""
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn WallFrameHashHex64(*Result\Hash)
EndProcedure

; M4-02 sky statistics. Only explicit numeric fields are copied; the result owns
; no sky texture, mask, config, WAD or catalog pointer.
Procedure.i PlaneRenderGetSkyStats(*Result.PlaneRenderResult,
                                   *SkyEnabled.Long, *SkyEpisode.Long,
                                   *SkyTextureIndex.Long,
                                   *SkyTextureWidth.Long, *SkyTextureHeight.Long,
                                   *SkyWidthMask.Long, *SkyComposed.Long,
                                   *SkyTextureAllocations.Long,
                                   *SkyMaskAllocations.Long,
                                   *SkyNonEmptyVisplanes.Long,
                                   *SkyEmptyVisplanes.Long,
                                   *SkyMarkedBands.Long, *SkyMarkedPixels.Long,
                                   *SkyDrawnBands.Long, *SkyDrawnPixels.Long,
                                   *SkySampledTexels.Long,
                                   *SkyShortHeightFallbacks.Long,
                                   *SkyUncoveredTexels.Long,
                                   *SkyOverlapAttempts.Long,
                                   *SkyOutOfBoundsAttempts.Long,
                                   *SkyWallUnique.Long, *SkyRegularUnique.Long,
                                   *SkySkyUnique.Long, *SkyUncoveredPixels.Long,
                                   *SkyMaskBytes.Quad)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render sky statistics: result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *SkyEnabled <> 0
    PokeL(*SkyEnabled, *Result\SkyEnabled)
  EndIf
  If *SkyEpisode <> 0
    PokeL(*SkyEpisode, *Result\SkyEpisode)
  EndIf
  If *SkyTextureIndex <> 0
    PokeL(*SkyTextureIndex, *Result\SkyTextureIndex)
  EndIf
  If *SkyTextureWidth <> 0
    PokeL(*SkyTextureWidth, *Result\SkyTextureWidth)
  EndIf
  If *SkyTextureHeight <> 0
    PokeL(*SkyTextureHeight, *Result\SkyTextureHeight)
  EndIf
  If *SkyWidthMask <> 0
    PokeL(*SkyWidthMask, *Result\SkyWidthMask)
  EndIf
  If *SkyComposed <> 0
    PokeL(*SkyComposed, *Result\SkyComposed)
  EndIf
  If *SkyTextureAllocations <> 0
    PokeL(*SkyTextureAllocations, *Result\SkyTextureAllocations)
  EndIf
  If *SkyMaskAllocations <> 0
    PokeL(*SkyMaskAllocations, *Result\SkyMaskAllocations)
  EndIf
  If *SkyNonEmptyVisplanes <> 0
    PokeL(*SkyNonEmptyVisplanes, *Result\SkyNonEmptyVisplanes)
  EndIf
  If *SkyEmptyVisplanes <> 0
    PokeL(*SkyEmptyVisplanes, *Result\SkyEmptyVisplanes)
  EndIf
  If *SkyMarkedBands <> 0
    PokeL(*SkyMarkedBands, *Result\SkyMarkedBands)
  EndIf
  If *SkyMarkedPixels <> 0
    PokeL(*SkyMarkedPixels, *Result\SkyMarkedPixels)
  EndIf
  If *SkyDrawnBands <> 0
    PokeL(*SkyDrawnBands, *Result\SkyDrawnBands)
  EndIf
  If *SkyDrawnPixels <> 0
    PokeL(*SkyDrawnPixels, *Result\SkyDrawnPixels)
  EndIf
  If *SkySampledTexels <> 0
    PokeL(*SkySampledTexels, *Result\SkySampledTexels)
  EndIf
  If *SkyShortHeightFallbacks <> 0
    PokeL(*SkyShortHeightFallbacks, *Result\SkyShortHeightFallbacks)
  EndIf
  If *SkyUncoveredTexels <> 0
    PokeL(*SkyUncoveredTexels, *Result\SkyUncoveredTexels)
  EndIf
  If *SkyOverlapAttempts <> 0
    PokeL(*SkyOverlapAttempts, *Result\SkyOverlapAttempts)
  EndIf
  If *SkyOutOfBoundsAttempts <> 0
    PokeL(*SkyOutOfBoundsAttempts, *Result\SkyOutOfBoundsAttempts)
  EndIf
  If *SkyWallUnique <> 0
    PokeL(*SkyWallUnique, *Result\SkyWallUnique)
  EndIf
  If *SkyRegularUnique <> 0
    PokeL(*SkyRegularUnique, *Result\SkyRegularUnique)
  EndIf
  If *SkySkyUnique <> 0
    PokeL(*SkySkyUnique, *Result\SkySkyUnique)
  EndIf
  If *SkyUncoveredPixels <> 0
    PokeL(*SkyUncoveredPixels, *Result\SkyUncoveredPixels)
  EndIf
  If *SkyMaskBytes <> 0
    PokeQ(*SkyMaskBytes, *Result\SkyMaskBytes)
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; Deep numeric copy of the M3-05 wall plan stored for a processed span.
Procedure.i PlaneRenderGetPlan(*Result.PlaneRenderResult, PlanIndex.l,
                               *Out.WallSpanPlan)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    PlaneRenderSetError("PlaneRenderGetPlan: output plan pointer is null.")
    ProcedureReturn #False
  EndIf
  If PlanIndex < 0 Or PlanIndex >= *Result\SegmentCount Or *Result\Plans = 0
    PlaneRenderSetError("PlaneRenderGetPlan: plan index is outside the processed range.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Result\Plans + Int(PlanIndex) * SizeOf(WallSpanPlan), *Out,
             Int(SizeOf(WallSpanPlan)))
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; Deep numeric copy of the textured material/pegging/light plan. No pointer.
Procedure.i PlaneRenderGetTexturePlan(*Result.PlaneRenderResult, PlanIndex.l,
                                      *Out.WallTextureSpanPlan)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    PlaneRenderSetError("PlaneRenderGetTexturePlan: output plan pointer is null.")
    ProcedureReturn #False
  EndIf
  If PlanIndex < 0 Or PlanIndex >= *Result\TexturePlanCount Or *Result\TexturePlans = 0
    PlaneRenderSetError("PlaneRenderGetTexturePlan: plan index is outside the processed range.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Result\TexturePlans + Int(PlanIndex) * SizeOf(WallTextureSpanPlan), *Out,
             Int(SizeOf(WallTextureSpanPlan)))
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; M4-03 masked overlay statistics. Numeric copies only; no drawseg/cache pointer
; or raw WAD payload is published.
Procedure.i PlaneRenderGetMaskedStats(*Result.PlaneRenderResult,
                                      *MaskedEnabled.Long,
                                      *DrawSegCount.Long,
                                      *DrawSegMaskedRecords.Long,
                                      *DrawSegMaskedCells.Long,
                                      *DrawSegCapturedColumns.Long,
                                      *DrawSegConsumedColumns.Long,
                                      *DrawSegPendingColumns.Long,
                                      *DrawSegSilNone.Long,
                                      *DrawSegSilTop.Long,
                                      *DrawSegSilBottom.Long,
                                      *DrawSegSilBoth.Long,
                                      *DrawSegTopSnapshots.Long,
                                      *DrawSegBottomSnapshots.Long,
                                      *DrawSegConstantTop.Long,
                                      *DrawSegConstantBottom.Long,
                                      *DrawSegRecordBytes.Quad,
                                      *DrawSegClipBytes.Quad,
                                      *DrawSegPendingBytes.Quad,
                                      *DrawSegTotalBytes.Quad,
                                      *DrawSegAllocations.Long,
                                      *MaskedCacheCount.Long,
                                      *MaskedCacheDirectTextures.Long,
                                      *MaskedCacheFallbackTextures.Long,
                                      *MaskedCacheDirectColumns.Long,
                                      *MaskedCacheFallbackColumns.Long,
                                      *MaskedCacheDirectPosts.Long,
                                      *MaskedCacheFallbackRuns.Long,
                                      *MaskedCacheDataBytes.Quad,
                                      *MaskedCachePeakBytes.Quad,
                                      *MaskedCacheAllocations.Long,
                                      *MaskedProcessedRecords.Long,
                                      *MaskedProcessedColumns.Long,
                                      *MaskedSkippedConsumed.Long,
                                      *MaskedEmptyColumns.Long,
                                      *MaskedPosts.Long,
                                      *MaskedPostRows.Long,
                                      *MaskedWrites.Long,
                                      *MaskedUniquePixels.Long,
                                      *MaskedRepeatedWrites.Long,
                                      *MaskedOutOfPostSamples.Long,
                                      *MaskedClippedPosts.Long,
                                      *MaskedClampedRows.Long,
                                      *MaskedOffscreenRows.Long,
                                      *MaskedBaseWall.Long,
                                      *MaskedBaseRegular.Long,
                                      *MaskedBaseSky.Long,
                                      *MaskedBaseUncovered.Long,
                                      *MaskedChangedBytes.Long,
                                      *MaskedOutsideOverlayDiff.Long,
                                      *MaskedOverlayBytes.Quad,
                                      *MaskedBaseCopyBytes.Quad,
                                      *MaskedBaseHash.Quad,
                                      *MaskedFinalHash.Quad,
                                      *MaskedOverlayAllocations.Long)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render masked statistics: result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *MaskedEnabled <> 0
    PokeL(*MaskedEnabled, *Result\MaskedEnabled)
  EndIf
  If *DrawSegCount <> 0
    PokeL(*DrawSegCount, *Result\DrawSegCount)
  EndIf
  If *DrawSegMaskedRecords <> 0
    PokeL(*DrawSegMaskedRecords, *Result\DrawSegMaskedRecords)
  EndIf
  If *DrawSegMaskedCells <> 0
    PokeL(*DrawSegMaskedCells, *Result\DrawSegMaskedCells)
  EndIf
  If *DrawSegCapturedColumns <> 0
    PokeL(*DrawSegCapturedColumns, *Result\DrawSegCapturedColumns)
  EndIf
  If *DrawSegConsumedColumns <> 0
    PokeL(*DrawSegConsumedColumns, *Result\DrawSegConsumedColumns)
  EndIf
  If *DrawSegPendingColumns <> 0
    PokeL(*DrawSegPendingColumns, *Result\DrawSegPendingColumns)
  EndIf
  If *DrawSegSilNone <> 0
    PokeL(*DrawSegSilNone, *Result\DrawSegSilNone)
  EndIf
  If *DrawSegSilTop <> 0
    PokeL(*DrawSegSilTop, *Result\DrawSegSilTop)
  EndIf
  If *DrawSegSilBottom <> 0
    PokeL(*DrawSegSilBottom, *Result\DrawSegSilBottom)
  EndIf
  If *DrawSegSilBoth <> 0
    PokeL(*DrawSegSilBoth, *Result\DrawSegSilBoth)
  EndIf
  If *DrawSegTopSnapshots <> 0
    PokeL(*DrawSegTopSnapshots, *Result\DrawSegTopSnapshots)
  EndIf
  If *DrawSegBottomSnapshots <> 0
    PokeL(*DrawSegBottomSnapshots, *Result\DrawSegBottomSnapshots)
  EndIf
  If *DrawSegConstantTop <> 0
    PokeL(*DrawSegConstantTop, *Result\DrawSegConstantTop)
  EndIf
  If *DrawSegConstantBottom <> 0
    PokeL(*DrawSegConstantBottom, *Result\DrawSegConstantBottom)
  EndIf
  If *DrawSegRecordBytes <> 0
    PokeQ(*DrawSegRecordBytes, *Result\DrawSegRecordBytes)
  EndIf
  If *DrawSegClipBytes <> 0
    PokeQ(*DrawSegClipBytes, *Result\DrawSegClipBytes)
  EndIf
  If *DrawSegPendingBytes <> 0
    PokeQ(*DrawSegPendingBytes, *Result\DrawSegPendingBytes)
  EndIf
  If *DrawSegTotalBytes <> 0
    PokeQ(*DrawSegTotalBytes, *Result\DrawSegTotalBytes)
  EndIf
  If *DrawSegAllocations <> 0
    PokeL(*DrawSegAllocations, *Result\DrawSegAllocations)
  EndIf
  If *MaskedCacheCount <> 0
    PokeL(*MaskedCacheCount, *Result\MaskedCacheCount)
  EndIf
  If *MaskedCacheDirectTextures <> 0
    PokeL(*MaskedCacheDirectTextures, *Result\MaskedCacheDirectTextures)
  EndIf
  If *MaskedCacheFallbackTextures <> 0
    PokeL(*MaskedCacheFallbackTextures, *Result\MaskedCacheFallbackTextures)
  EndIf
  If *MaskedCacheDirectColumns <> 0
    PokeL(*MaskedCacheDirectColumns, *Result\MaskedCacheDirectColumns)
  EndIf
  If *MaskedCacheFallbackColumns <> 0
    PokeL(*MaskedCacheFallbackColumns, *Result\MaskedCacheFallbackColumns)
  EndIf
  If *MaskedCacheDirectPosts <> 0
    PokeL(*MaskedCacheDirectPosts, *Result\MaskedCacheDirectPosts)
  EndIf
  If *MaskedCacheFallbackRuns <> 0
    PokeL(*MaskedCacheFallbackRuns, *Result\MaskedCacheFallbackRuns)
  EndIf
  If *MaskedCacheDataBytes <> 0
    PokeQ(*MaskedCacheDataBytes, *Result\MaskedCacheDataBytes)
  EndIf
  If *MaskedCachePeakBytes <> 0
    PokeQ(*MaskedCachePeakBytes, *Result\MaskedCachePeakBytes)
  EndIf
  If *MaskedCacheAllocations <> 0
    PokeL(*MaskedCacheAllocations, *Result\MaskedCacheAllocations)
  EndIf
  If *MaskedProcessedRecords <> 0
    PokeL(*MaskedProcessedRecords, *Result\MaskedProcessedRecords)
  EndIf
  If *MaskedProcessedColumns <> 0
    PokeL(*MaskedProcessedColumns, *Result\MaskedProcessedColumns)
  EndIf
  If *MaskedSkippedConsumed <> 0
    PokeL(*MaskedSkippedConsumed, *Result\MaskedSkippedConsumed)
  EndIf
  If *MaskedEmptyColumns <> 0
    PokeL(*MaskedEmptyColumns, *Result\MaskedEmptyColumns)
  EndIf
  If *MaskedPosts <> 0
    PokeL(*MaskedPosts, *Result\MaskedPosts)
  EndIf
  If *MaskedPostRows <> 0
    PokeL(*MaskedPostRows, *Result\MaskedPostRows)
  EndIf
  If *MaskedWrites <> 0
    PokeL(*MaskedWrites, *Result\MaskedWrites)
  EndIf
  If *MaskedUniquePixels <> 0
    PokeL(*MaskedUniquePixels, *Result\MaskedUniquePixels)
  EndIf
  If *MaskedRepeatedWrites <> 0
    PokeL(*MaskedRepeatedWrites, *Result\MaskedRepeatedWrites)
  EndIf
  If *MaskedOutOfPostSamples <> 0
    PokeL(*MaskedOutOfPostSamples, *Result\MaskedOutOfPostSamples)
  EndIf
  If *MaskedClippedPosts <> 0
    PokeL(*MaskedClippedPosts, *Result\MaskedClippedPosts)
  EndIf
  If *MaskedClampedRows <> 0
    PokeL(*MaskedClampedRows, *Result\MaskedClampedRows)
  EndIf
  If *MaskedOffscreenRows <> 0
    PokeL(*MaskedOffscreenRows, *Result\MaskedOffscreenRows)
  EndIf
  If *MaskedBaseWall <> 0
    PokeL(*MaskedBaseWall, *Result\MaskedBaseWall)
  EndIf
  If *MaskedBaseRegular <> 0
    PokeL(*MaskedBaseRegular, *Result\MaskedBaseRegular)
  EndIf
  If *MaskedBaseSky <> 0
    PokeL(*MaskedBaseSky, *Result\MaskedBaseSky)
  EndIf
  If *MaskedBaseUncovered <> 0
    PokeL(*MaskedBaseUncovered, *Result\MaskedBaseUncovered)
  EndIf
  If *MaskedChangedBytes <> 0
    PokeL(*MaskedChangedBytes, *Result\MaskedChangedBytes)
  EndIf
  If *MaskedOutsideOverlayDiff <> 0
    PokeL(*MaskedOutsideOverlayDiff, *Result\MaskedOutsideOverlayDiff)
  EndIf
  If *MaskedOverlayBytes <> 0
    PokeQ(*MaskedOverlayBytes, *Result\MaskedOverlayBytes)
  EndIf
  If *MaskedBaseCopyBytes <> 0
    PokeQ(*MaskedBaseCopyBytes, *Result\MaskedBaseCopyBytes)
  EndIf
  If *MaskedBaseHash <> 0
    PokeQ(*MaskedBaseHash, *Result\MaskedBaseHash)
  EndIf
  If *MaskedFinalHash <> 0
    PokeQ(*MaskedFinalHash, *Result\MaskedFinalHash)
  EndIf
  If *MaskedOverlayAllocations <> 0
    PokeL(*MaskedOverlayAllocations, *Result\MaskedOverlayAllocations)
  EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

 ; M4-04 sprite statistics. Numeric copy only; no WAD/catalog/frame/cache pointer
; is published by this getter.
Procedure.i PlaneRenderGetSpriteStats(*Result.PlaneRenderResult,
                                      *Out.SpriteRenderStats)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render sprite statistics: result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    PlaneRenderSetError("Plane render sprite statistics: output pointer is null.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Out, Int(SizeOf(SpriteRenderStats)), 0)
  *Out\Magic = #SPRITEDRAW_StatsMagic
  *Out\Ready = 1
  *Out\Enabled = *Result\SpriteEnabled
  *Out\Things = *Result\SpriteThings
  *Out\Admitted = *Result\SpriteAdmitted
  *Out\Listed = *Result\SpriteListed
  *Out\FilteredStart = *Result\SpriteFilteredStart
  *Out\FilteredDeathmatch = *Result\SpriteFilteredDeathmatch
  *Out\FilteredMultiplayer = *Result\SpriteFilteredMultiplayer
  *Out\FilteredSkill = *Result\SpriteFilteredSkill
  *Out\FilteredNoSector = *Result\SpriteFilteredNoSector
  *Out\RejectedNonpositive = *Result\SpriteRejectedNonpositive
  *Out\RejectedCommercialOnly = *Result\SpriteRejectedCommercialOnly
  *Out\SectorVisits = *Result\SpriteSectorVisits
  *Out\UniqueSectors = *Result\SpriteUniqueSectors
  *Out\DuplicateVisits = *Result\SpriteDuplicateVisits
  *Out\ZeroSpanVisits = *Result\SpriteZeroSpanVisits
  *Out\Projected = *Result\SpriteProjected
  *Out\Visible = *Result\SpriteVisible
  *Out\RejectedNear = *Result\SpriteRejectedNear
  *Out\RejectedSide = *Result\SpriteRejectedSide
  *Out\RejectedOffRight = *Result\SpriteRejectedOffRight
  *Out\RejectedOffLeft = *Result\SpriteRejectedOffLeft
  *Out\RejectedEmpty = *Result\SpriteRejectedEmpty
  *Out\RejectedBadScale = *Result\SpriteRejectedBadScale
  *Out\RequestCount = *Result\SpriteRequestCount
  *Out\FrameSetCount = *Result\SpriteFrameSetCount
  *Out\CacheCount = *Result\SpriteCacheCount
  *Out\CachePosts = *Result\SpriteCachePosts
  *Out\CacheColumnBytes = *Result\SpriteCacheColumnBytes
  *Out\CachePostBytes = *Result\SpriteCachePostBytes
  *Out\CacheDataBytes = *Result\SpriteCacheDataBytes
  *Out\CachePeakBytes = *Result\SpriteCachePeakBytes
  *Out\CacheAllocations = *Result\SpriteCacheAllocations
  *Out\Drawn = *Result\SpriteDrawn
  *Out\Empty = *Result\SpriteEmpty
  *Out\ProcessedColumns = *Result\SpriteProcessedColumns
  *Out\Posts = *Result\SpritePosts
  *Out\PostRows = *Result\SpritePostRows
  *Out\Writes = *Result\SpriteWrites
  *Out\UniquePixels = *Result\SpriteUniquePixels
  *Out\RepeatedWrites = *Result\SpriteRepeatedWrites
  *Out\FullbrightPixels = *Result\SpriteFullbrightPixels
  *Out\FuzzPixels = *Result\SpriteFuzzPixels
  *Out\ClippedPosts = *Result\SpriteClippedPosts
  *Out\EmptyPosts = *Result\SpriteEmptyPosts
  *Out\OffscreenRows = *Result\SpriteOffscreenRows
  *Out\ClampedRows = *Result\SpriteClampedRows
  *Out\OutOfPostSamples = *Result\SpriteOutOfPostSamples
  *Out\DrawsegsScanned = *Result\SpriteDrawsegsScanned
  *Out\TopAssigned = *Result\SpriteTopAssigned
  *Out\BottomAssigned = *Result\SpriteBottomAssigned
  *Out\TieSideChecks = *Result\SpriteTieSideChecks
  *Out\TieSideTrue = *Result\SpriteTieSideTrue
  *Out\TieSideFalse = *Result\SpriteTieSideFalse
  *Out\MaskedPartialCalls = *Result\SpriteMaskedPartialCalls
  *Out\MaskedPartialColumns = *Result\SpriteMaskedPartialColumns
  *Out\MaskedPartialConsumed = *Result\SpriteMaskedPartialConsumed
  *Out\MaskedFinalCalls = *Result\SpriteMaskedFinalCalls
  *Out\MaskedFinalColumns = *Result\SpriteMaskedFinalColumns
  *Out\MaskedFinalConsumed = *Result\SpriteMaskedFinalConsumed
  *Out\MaskedSkippedConsumed = *Result\SpriteMaskedSkippedConsumed
  *Out\OverlayBytes = *Result\SpriteOverlayBytes
  *Out\UnionUnique = *Result\SpriteUnionUnique
  *Out\MaskedIntersection = *Result\SpriteMaskedIntersection
  *Out\OutsideDiff = *Result\SpriteOutsideDiff
  *Out\MaskErrors = *Result\SpriteMaskErrors
  *Out\ChangedBytes = *Result\SpriteChangedBytes
  *Out\UnionAllocations = *Result\SpriteUnionAllocations
  *Out\WorkBytes = *Result\SpriteWorkBytes
  *Out\Allocations = *Result\SpriteAllocations
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

#PSPRITE_StatsMagic = $50535331

Structure PSpriteRenderStats
  Magic.l
  Ready.l
  Enabled.l
  Suppressed.l
  WeaponId.l
  FlashEnabled.l
  ActiveSlots.l
  Sector.l
  SectorLight.l
  LightNum.l
  ExtraLight.l
  Invisibility.l
  FuzzActive.l
  WeaponState.l
  FlashState.l
  WeaponPatch.l
  FlashPatch.l
  WeaponFrame.l
  FlashFrame.l
  WeaponFlip.l
  FlashFlip.l
  WeaponSX.l
  FlashSX.l
  WeaponSY.l
  FlashSY.l
  WeaponX1Raw.l
  WeaponX2Raw.l
  FlashX1Raw.l
  FlashX2Raw.l
  WeaponX1.l
  WeaponX2.l
  FlashX1.l
  FlashX2.l
  WeaponScale.l
  FlashScale.l
  WeaponXiscale.l
  FlashXiscale.l
  WeaponStartFrac.l
  FlashStartFrac.l
  WeaponTextureMid.l
  FlashTextureMid.l
  WeaponLightMap.l
  FlashLightMap.l
  WeaponVisible.l
  FlashVisible.l
  WeaponDrawn.l
  FlashDrawn.l
  CacheCount.l
  CachePosts.l
  CacheColumnBytes.q
  CachePostBytes.q
  CacheDataBytes.q
  CachePeakBytes.q
  CacheAllocations.l
  WeaponWrites.l
  WeaponUnique.l
  WeaponRepeated.l
  WeaponFullbright.l
  WeaponFuzz.l
  WeaponClipped.l
  WeaponEmpty.l
  WeaponOffscreen.l
  WeaponClamped.l
  WeaponOutOfPost.l
  FlashWrites.l
  FlashUnique.l
  FlashRepeated.l
  FlashFullbright.l
  FlashFuzz.l
  FlashClipped.l
  FlashEmpty.l
  FlashOffscreen.l
  FlashClamped.l
  FlashOutOfPost.l
  WeaponColumns.l
  FlashColumns.l
  WeaponPosts.l
  FlashPosts.l
  WeaponPostRows.l
  FlashPostRows.l
  Intersection.l
  UnionUnique.l
  TotalWrites.l
  TotalRepeated.l
  OutsideDiff.l
  MaskErrors.l
  ChangedBytes.l
  OverlayBytes.q
  BaseHash.q
  FinalHash.q
  WorkBytes.q
  Allocations.l
  FuzzStart.l
  FuzzEnd.l
EndStructure

; M4-06 animation snapshot provenance published by PlaneRenderFrame. Legacy
; frames report Enabled=0 and zero tables; numeric copy only.
Procedure.i PlaneRenderGetAnimationStats(*Result.PlaneRenderResult,
                                         *Enabled.Long, *LevelTime.Long,
                                         *TextureCycles.Long, *FlatCycles.Long,
                                         *TextureMapped.Long, *TextureChanged.Long,
                                         *FlatMapped.Long, *FlatChanged.Long,
                                         *OverlapEntries.Long,
                                         *TranslatedFlatRefs.Long,
                                         *Allocations.Long,
                                         *TableBytes.Quad, *TableHash.Quad,
                                         *TranslatedWallRefs.Long = 0,
                                         *TranslatedMiddle.Long = 0,
                                         *TranslatedTop.Long = 0,
                                         *TranslatedBottom.Long = 0,
                                         *TranslatedFlatPixels.Long = 0,
                                         *TranslatedFloorPixels.Long = 0,
                                         *TranslatedCeilingPixels.Long = 0,
                                         *TranslatedMaskedRefs.Long = 0)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render animation statistics: result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Enabled <> 0 : PokeL(*Enabled, *Result\AnimEnabled) : EndIf
  If *LevelTime <> 0 : PokeL(*LevelTime, *Result\AnimLevelTime) : EndIf
  If *TextureCycles <> 0 : PokeL(*TextureCycles, *Result\AnimTextureCycles) : EndIf
  If *FlatCycles <> 0 : PokeL(*FlatCycles, *Result\AnimFlatCycles) : EndIf
  If *TextureMapped <> 0 : PokeL(*TextureMapped, *Result\AnimTextureMapped) : EndIf
  If *TextureChanged <> 0 : PokeL(*TextureChanged, *Result\AnimTextureChanged) : EndIf
  If *FlatMapped <> 0 : PokeL(*FlatMapped, *Result\AnimFlatMapped) : EndIf
  If *FlatChanged <> 0 : PokeL(*FlatChanged, *Result\AnimFlatChanged) : EndIf
  If *OverlapEntries <> 0 : PokeL(*OverlapEntries, *Result\AnimOverlapEntries) : EndIf
  If *TranslatedFlatRefs <> 0 : PokeL(*TranslatedFlatRefs, *Result\AnimTranslatedFlatRefs) : EndIf
  If *Allocations <> 0 : PokeL(*Allocations, *Result\AnimAllocations) : EndIf
  If *TableBytes <> 0 : PokeQ(*TableBytes, *Result\AnimTableBytes) : EndIf
  If *TableHash <> 0 : PokeQ(*TableHash, *Result\AnimTableHash) : EndIf
  If *TranslatedWallRefs <> 0 : PokeL(*TranslatedWallRefs, *Result\AnimTranslatedWallRefs) : EndIf
  If *TranslatedMiddle <> 0 : PokeL(*TranslatedMiddle, *Result\AnimTranslatedMiddle) : EndIf
  If *TranslatedTop <> 0 : PokeL(*TranslatedTop, *Result\AnimTranslatedTop) : EndIf
  If *TranslatedBottom <> 0 : PokeL(*TranslatedBottom, *Result\AnimTranslatedBottom) : EndIf
  If *TranslatedFlatPixels <> 0 : PokeL(*TranslatedFlatPixels, *Result\AnimTranslatedFlatPixels) : EndIf
  If *TranslatedFloorPixels <> 0 : PokeL(*TranslatedFloorPixels, *Result\AnimTranslatedFloorPixels) : EndIf
  If *TranslatedCeilingPixels <> 0 : PokeL(*TranslatedCeilingPixels, *Result\AnimTranslatedCeilingPixels) : EndIf
  If *TranslatedMaskedRefs <> 0 : PokeL(*TranslatedMaskedRefs, *Result\AnimTranslatedMaskedRefs) : EndIf
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

; M4-05 PSprite statistics. Numeric copy only; no WAD/catalog/frame/cache
; pointer is published by this getter.
Procedure.i PlaneRenderGetPSpriteStats(*Result.PlaneRenderResult,
                                       *Out.PSpriteRenderStats)
  If PlaneRenderResultIsValid(*Result) = #False
    PlaneRenderSetError("Plane render PSprite statistics: result is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    PlaneRenderSetError("Plane render PSprite statistics: output pointer is null.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Out, Int(SizeOf(PSpriteRenderStats)), 0)
  *Out\Magic = #PSPRITE_StatsMagic
  *Out\Ready = 1
  *Out\Enabled = *Result\PSpriteEnabled
  *Out\Suppressed = *Result\PSpriteSuppressed
  *Out\WeaponId = *Result\PSpriteWeaponId
  *Out\FlashEnabled = *Result\PSpriteFlashEnabled
  *Out\ActiveSlots = *Result\PSpriteActiveSlots
  *Out\Sector = *Result\PSpriteSector
  *Out\SectorLight = *Result\PSpriteSectorLight
  *Out\LightNum = *Result\PSpriteLightNum
  *Out\ExtraLight = *Result\PSpriteExtraLight
  *Out\Invisibility = *Result\PSpriteInvisibility
  *Out\FuzzActive = *Result\PSpriteFuzzActive
  *Out\WeaponState = *Result\PSpriteWeaponState
  *Out\FlashState = *Result\PSpriteFlashState
  *Out\WeaponPatch = *Result\PSpriteWeaponPatch
  *Out\FlashPatch = *Result\PSpriteFlashPatch
  *Out\WeaponFrame = *Result\PSpriteWeaponFrame
  *Out\FlashFrame = *Result\PSpriteFlashFrame
  *Out\WeaponFlip = *Result\PSpriteWeaponFlip
  *Out\FlashFlip = *Result\PSpriteFlashFlip
  *Out\WeaponSX = *Result\PSpriteWeaponSX
  *Out\FlashSX = *Result\PSpriteFlashSX
  *Out\WeaponSY = *Result\PSpriteWeaponSY
  *Out\FlashSY = *Result\PSpriteFlashSY
  *Out\WeaponX1Raw = *Result\PSpriteWeaponX1Raw
  *Out\WeaponX2Raw = *Result\PSpriteWeaponX2Raw
  *Out\FlashX1Raw = *Result\PSpriteFlashX1Raw
  *Out\FlashX2Raw = *Result\PSpriteFlashX2Raw
  *Out\WeaponX1 = *Result\PSpriteWeaponX1
  *Out\WeaponX2 = *Result\PSpriteWeaponX2
  *Out\FlashX1 = *Result\PSpriteFlashX1
  *Out\FlashX2 = *Result\PSpriteFlashX2
  *Out\WeaponScale = *Result\PSpriteWeaponScale
  *Out\FlashScale = *Result\PSpriteFlashScale
  *Out\WeaponXiscale = *Result\PSpriteWeaponXiscale
  *Out\FlashXiscale = *Result\PSpriteFlashXiscale
  *Out\WeaponStartFrac = *Result\PSpriteWeaponStartFrac
  *Out\FlashStartFrac = *Result\PSpriteFlashStartFrac
  *Out\WeaponTextureMid = *Result\PSpriteWeaponTextureMid
  *Out\FlashTextureMid = *Result\PSpriteFlashTextureMid
  *Out\WeaponLightMap = *Result\PSpriteWeaponLightMap
  *Out\FlashLightMap = *Result\PSpriteFlashLightMap
  *Out\WeaponVisible = *Result\PSpriteWeaponVisible
  *Out\FlashVisible = *Result\PSpriteFlashVisible
  *Out\WeaponDrawn = *Result\PSpriteWeaponDrawn
  *Out\FlashDrawn = *Result\PSpriteFlashDrawn
  *Out\CacheCount = *Result\PSpriteCacheCount
  *Out\CachePosts = *Result\PSpriteCachePosts
  *Out\CacheColumnBytes = *Result\PSpriteCacheColumnBytes
  *Out\CachePostBytes = *Result\PSpriteCachePostBytes
  *Out\CacheDataBytes = *Result\PSpriteCacheDataBytes
  *Out\CachePeakBytes = *Result\PSpriteCachePeakBytes
  *Out\CacheAllocations = *Result\PSpriteCacheAllocations
  *Out\WeaponWrites = *Result\PSpriteWeaponWrites
  *Out\WeaponUnique = *Result\PSpriteWeaponUnique
  *Out\WeaponRepeated = *Result\PSpriteWeaponRepeated
  *Out\WeaponFullbright = *Result\PSpriteWeaponFullbright
  *Out\WeaponFuzz = *Result\PSpriteWeaponFuzz
  *Out\WeaponClipped = *Result\PSpriteWeaponClipped
  *Out\WeaponEmpty = *Result\PSpriteWeaponEmpty
  *Out\WeaponOffscreen = *Result\PSpriteWeaponOffscreen
  *Out\WeaponClamped = *Result\PSpriteWeaponClamped
  *Out\WeaponOutOfPost = *Result\PSpriteWeaponOutOfPost
  *Out\FlashWrites = *Result\PSpriteFlashWrites
  *Out\FlashUnique = *Result\PSpriteFlashUnique
  *Out\FlashRepeated = *Result\PSpriteFlashRepeated
  *Out\FlashFullbright = *Result\PSpriteFlashFullbright
  *Out\FlashFuzz = *Result\PSpriteFlashFuzz
  *Out\FlashClipped = *Result\PSpriteFlashClipped
  *Out\FlashEmpty = *Result\PSpriteFlashEmpty
  *Out\FlashOffscreen = *Result\PSpriteFlashOffscreen
  *Out\FlashClamped = *Result\PSpriteFlashClamped
  *Out\FlashOutOfPost = *Result\PSpriteFlashOutOfPost
  *Out\WeaponColumns = *Result\PSpriteWeaponColumns
  *Out\FlashColumns = *Result\PSpriteFlashColumns
  *Out\WeaponPosts = *Result\PSpriteWeaponPosts
  *Out\FlashPosts = *Result\PSpriteFlashPosts
  *Out\WeaponPostRows = *Result\PSpriteWeaponPostRows
  *Out\FlashPostRows = *Result\PSpriteFlashPostRows
  *Out\Intersection = *Result\PSpriteIntersection
  *Out\UnionUnique = *Result\PSpriteUnionUnique
  *Out\TotalWrites = *Result\PSpriteTotalWrites
  *Out\TotalRepeated = *Result\PSpriteTotalRepeated
  *Out\OutsideDiff = *Result\PSpriteOutsideDiff
  *Out\MaskErrors = *Result\PSpriteMaskErrors
  *Out\ChangedBytes = *Result\PSpriteChangedBytes
  *Out\OverlayBytes = *Result\PSpriteOverlayBytes
  *Out\BaseHash = *Result\PSpriteBaseHash
  *Out\FinalHash = *Result\PSpriteFinalHash
  *Out\WorkBytes = *Result\PSpriteWorkBytes
  *Out\Allocations = *Result\PSpriteAllocations
  *Out\FuzzStart = *Result\PSpriteFuzzStart
  *Out\FuzzEnd = *Result\PSpriteFuzzEnd
  gPlaneRenderMain_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
