; -----------------------------------------------------------------------------
; DoomPB - M4-07 permanent interior-camera owner sweep
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-IWAD harness. Read-only IWAD use; no commercial payload or
; pixel arrays are written to Git (only numeric CSV/JSONL under build/).
; Without a path it prints NOT RUN, 0 cases/0 assertions and exits 0.
;
; Selects two deterministic verified interior positions per Ultimate Doom map
; (camera_sweep_support.pbi) BEFORE rendering, then renders all 8 absolute BAM
; headings at explicit t=8 with sky+masked+world-sprites+pistol PSprite. Every
; selected tuple is rendered twice and compared byte-for-byte. 36 harness cases
; cover 72 selected positions x 8 headings = 576 primary configurations; these
; are sweep configurations, not unit test cases.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "camera_sweep_support.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"
XIncludeFile "../../src/Renderer/PSpriteDraw.pbi"

#CSWV_FramePixels = 64000
#CSWV_KnownIwadSize = 12408292
#CSWV_KnownIwadMd5 = "c4fe9fd920207691a9f493668e0a2083"
#CSWV_MapCount = 36
#CSWV_PositionsPerMap = 2
#CSWV_Headings = 8
#CSWV_ExpectedScenarios = 576
#CSWV_TraceCapacity = 4096

Global gScene.SweepScene
Global gCases.i = 0
Global gAssertions.i = 0
Global gFailures.i = 0
Global gScenarios.i = 0
Global gSuccess.i = 0
Global gFailedTuples.i = 0
Global gRepeatEqual.i = 0
Global gSelectedPositions.i = 0
Global gSelectionMissingMaps.i = 0
Global gOverlapTraceRecords.q = 0
Global gOverlapScenarios.i = 0
Global gMaxSpans.l = 0
Global gMaxVisplanes.l = 0
Global gMaxDrawSegs.l = 0
Global gMaxMaskedCells.l = 0
Global gMaxSpriteWrites.l = 0
Global gMaxPSpriteWrites.l = 0
Global gMaxAllocations.l = 0
Global gMaxWorkBytes.q = 0
Global gMaxProvenanceBytes.q = 0
Global gMaskedOutOfPost.q = 0
Global gSpriteOutOfPost.q = 0
Global gPSpriteOutOfPost.q = 0
Global gMaskedClamped.q = 0
Global gSpriteClamped.q = 0
Global gPSpriteClamped.q = 0
Global gFuzzPixels.q = 0
Global gProvenanceEnabledScenarios.i = 0
Global gProvenanceOverlapScenarios.i = 0
Global gSelectionRejectedTiny.q = 0
Global gSelectionRejectedNotLeaf.q = 0
Global gSelectionRejectedSector.q = 0
Global gSelectionRejectedRoom.q = 0
Global gSelectionRejectedFloorDomain.q = 0
Global gSelectionRejectedClearance.q = 0
Global gSelectionRejectedStart.q = 0
Global gSelectionRejectedNotInterior.q = 0
Global gSelectionLeavesVisited.q = 0
Global gSelectionBudgetUsed.q = 0
Global gSelectionValidCandidates.q = 0

Global gScenarioFile.i = 0
Global gJsonFile.i = 0
Global gSelectionFile.i = 0
Global gOverlapCsvFile.i = 0
Global gOverlapJsonFile.i = 0

Procedure BeginCase(Id.s, Title.s)
  gCases + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Assert(Ok.i, Desc.s)
  gAssertions + 1
  If Ok = 0
    gFailures + 1
    PrintN("  FAIL: " + Desc)
  EndIf
EndProcedure

Procedure.s CsvText(s.s)
  Protected q.s = Chr(34)
  ProcedureReturn q + ReplaceString(s, q, q + q) + q
EndProcedure

Procedure.s JsonText(s.s)
  Protected q.s = Chr(34)
  Protected bs.s = Chr(92)
  Protected r.s = ReplaceString(s, bs, bs + bs)
  r = ReplaceString(r, q, bs + q)
  r = ReplaceString(r, Chr(13), bs + "r")
  r = ReplaceString(r, Chr(10), bs + "n")
  ProcedureReturn q + r + q
EndProcedure

Procedure.i FillPattern(*Target.FrameBuffer)
  Protected i.i
  If FrameBufferReset(*Target) = #False Or FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To #CSWV_FramePixels - 1
    PokeA(*Target\Pixels + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i PatternIntact(*Target.FrameBuffer)
  Protected i.i
  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #CSWV_FramePixels - 1
    If PeekA(*Target\Pixels + i) <> ((i * 37 + (i >> 8) * 11 + $5A) & $FF)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i RenderConfigured(*S.SweepScene, FixedX.l, FixedY.l, ViewZ.l,
                             Heading.q, Tick.l, UseAnim.i, WeaponId.l,
                             FlashEnabled.i, *Trace.PlaneOverlapTrace,
                             *OutHash.Quad)
  Protected animCfg.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected *animPtr.PicAnimFrame = 0
  Protected pspriteCfg.PSpriteRenderConfig
  Protected ok.i

  If WallViewSetFixed(@*S\View, FixedX, FixedY, Heading, ViewZ) = #False
    ProcedureReturn #False
  EndIf
  If UseAnim <> 0
    If PicAnimConfigInit(@animCfg, #True, Tick) = #False
      ProcedureReturn #False
    EndIf
    If PicAnimFrameBuild(@animFrame, @animCfg, @*S\Textures, @*S\Flats) = #False
      PicAnimFrameReset(@animFrame)
      ProcedureReturn #False
    EndIf
    *animPtr = @animFrame
  EndIf
  If PSpriteConfigInit(@pspriteCfg, WeaponId, FlashEnabled, @*S\Sprites) = #False
    PicAnimFrameReset(@animFrame)
    ProcedureReturn #False
  EndIf
  ok = PlaneRenderFrame(@*S\Level, @*S\View, @*S\Projection, @*S\Flats,
                        @*S\Textures, @*S\Colormap, @*S\Frame, @*S\Result,
                        #False, 0, @*S\Sky, @*S\Masked, @*S\SpriteConfig,
                        @pspriteCfg, *animPtr, *Trace)
  If ok = 0
    PicAnimFrameReset(@animFrame)
    ProcedureReturn #False
  EndIf
  If *OutHash <> 0
    *OutHash\q = SweepHash(@*S\Frame)
  EndIf
  PicAnimFrameReset(@animFrame)
  ProcedureReturn #True
EndProcedure

Procedure.i FrameBytesEqual(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i
  If *A = 0 Or *B = 0 Or *A\Pixels = 0 Or *B\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #CSWV_FramePixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i CopyBytes(*Target.FrameBuffer, *Dest.Byte)
  If *Target = 0 Or *Target\Pixels = 0 Or *Dest = 0
    ProcedureReturn #False
  EndIf
  CopyMemory(*Target\Pixels, *Dest, #CSWV_FramePixels)
  ProcedureReturn #True
EndProcedure

Procedure.i BytesEqual(*Data.Byte, *Target.FrameBuffer)
  Protected i.i
  If *Data = 0 Or *Target = 0 Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #CSWV_FramePixels - 1
    If PeekA(*Data + i) <> PeekA(*Target\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i VerifyResultInvariants(*S.SweepScene, *Trace.PlaneOverlapTrace,
                                  Hash.q, *OutReason.Quad)
  Protected layerSum.l
  Protected wallSum.l
  Protected traceCount.l = 0
  Protected traceCap.l = 0
  Protected traceAlloc.l = 0
  If *OutReason <> 0
    *OutReason\q = 0
  EndIf
  If *S\Result\Ready = 0
    ProcedureReturn #False
  EndIf
  If *S\Result\Hash <> Hash Or SweepHash(@*S\Frame) <> Hash
    ProcedureReturn #False
  EndIf
  If *S\Frame\Width <> 320 Or *S\Frame\Height <> 200 Or
     *S\Frame\PixelCount <> #CSWV_FramePixels
    ProcedureReturn #False
  EndIf
  If *S\Result\SkyEnabled <> 0
    layerSum = *S\Result\SkyWallUnique + *S\Result\SkyRegularUnique +
               *S\Result\SkySkyUnique + *S\Result\SkyUncoveredPixels
    If layerSum <> #CSWV_FramePixels
      ProcedureReturn #False
    EndIf
  EndIf
  If *S\Result\WallSourceOverlapsVerified <> *S\Result\WallSourceOverlaps
    ProcedureReturn #False
  EndIf
  If (*S\Result\WallCoveredPixels + *S\Result\WallSourceOverlapsVerified) <> *S\Result\WallDrawnPixels
    ProcedureReturn #False
  EndIf
  If *S\Result\DrawSegCapturedColumns <> *S\Result\DrawSegMaskedCells Or
     *S\Result\DrawSegConsumedColumns <> *S\Result\DrawSegMaskedCells Or
     *S\Result\DrawSegPendingColumns <> 0
    ProcedureReturn #False
  EndIf
  If *S\Result\MaskedWrites <> *S\Result\MaskedUniquePixels + *S\Result\MaskedRepeatedWrites
    ProcedureReturn #False
  EndIf
  If *S\Result\MaskedOutsideOverlayDiff <> 0
    ProcedureReturn #False
  EndIf
  If *S\Result\SpriteWrites <> *S\Result\SpriteUniquePixels + *S\Result\SpriteRepeatedWrites
    ProcedureReturn #False
  EndIf
  If *S\Result\SpriteOutsideDiff <> 0 Or *S\Result\SpriteMaskErrors <> 0
    ProcedureReturn #False
  EndIf
  If *S\Result\PSpriteWeaponWrites <> *S\Result\PSpriteWeaponUnique + *S\Result\PSpriteWeaponRepeated
    ProcedureReturn #False
  EndIf
  If *S\Result\PSpriteTotalWrites <> *S\Result\PSpriteWeaponWrites + *S\Result\PSpriteFlashWrites
    ProcedureReturn #False
  EndIf
  If *S\Result\PSpriteOutsideDiff <> 0 Or *S\Result\PSpriteMaskErrors <> 0
    ProcedureReturn #False
  EndIf
  If *S\Result\PSpriteWeaponWrites <= 0
    ProcedureReturn #False
  EndIf
  If *S\Result\WallSourceOverlaps > 0
    If *S\Result\ProvenanceEnabled = 0 Or *S\Result\ProvenanceAllocations <> 1 Or
       *S\Result\ProvenanceBytes <> 256000
      ProcedureReturn #False
    EndIf
  EndIf
  If *Trace <> 0
    If PlaneOverlapTraceGetStats(*Trace, @traceCount, @traceCap, @traceAlloc) = #False
      ProcedureReturn #False
    EndIf
    If traceCount <> *S\Result\WallSourceOverlaps
      ProcedureReturn #False
    EndIf
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure WriteOverlapRecord(MapName.s, PosIdx.l, HeadingIdx.l, Heading.q,
                             *S.SweepScene, *Trace.PlaneOverlapTrace,
                             *Rec.PlaneOverlapRecord)
  Protected plan.WallSpanPlan
  Protected line.s

  If PlaneRenderGetPlan(*S\Result, *Rec\WallSpanIndex, @plan) = #False
    ProcedureReturn #False
  EndIf
  If plan\SpanIndex <> *Rec\WallSpanIndex Or plan\ClosedDoor = 0
    ProcedureReturn #False
  EndIf
  If *Rec\WallSpanIndex <> *Rec\PlaneBandSpan
    ProcedureReturn #False
  EndIf
  If *Rec\CoverageCode = #WALLCOVER_ClosedTop
    If *Rec\PlaneIsFloor = 0 Or plan\TopTier = 0
      ProcedureReturn #False
    EndIf
  ElseIf *Rec\CoverageCode = #WALLCOVER_ClosedBottom
    If *Rec\PlaneIsFloor <> 0 Or plan\BottomTier = 0
      ProcedureReturn #False
    EndIf
  Else
    ProcedureReturn #False
  EndIf
  If *Rec\MarkedTop > *Rec\Y Or *Rec\Y > *Rec\MarkedBottom
    ProcedureReturn #False
  EndIf
  gOverlapTraceRecords + 1
  line = MapName + "," + Str(PosIdx) + "," + Str(HeadingIdx) + "," +
         Str(*Rec\X) + "," + Str(*Rec\Y) + "," + Str(*Rec\WallSpanIndex) + "," +
         Str(plan\Seg) + "," + Str(plan\Linedef) + "," + Str(plan\Side) + "," +
         Str(plan\FrontSector) + "," + Str(plan\BackSector) + "," +
         Str(*Rec\PlaneIndex) + "," + Str(*Rec\PlaneHeight) + "," +
         Str(*Rec\PlaneFlatPic) + "," + Str(*Rec\PlaneLight) + "," +
         Str(*Rec\PlaneIsFloor) + "," + Str(*Rec\CoverageCode) + "," +
         Str(*Rec\MarkedTop) + "," + Str(*Rec\MarkedBottom) + "," +
         Str(*Rec\PlaneBandSpan) + ",plane"
  If gOverlapCsvFile <> 0
    WriteStringN(gOverlapCsvFile, line)
  EndIf
  If gOverlapJsonFile <> 0
    WriteStringN(gOverlapJsonFile,
      "{" + JsonText("map") + ":" + JsonText(MapName) + "," +
      JsonText("position") + ":" + Str(PosIdx) + "," +
      JsonText("heading_index") + ":" + Str(HeadingIdx) + "," +
      JsonText("x") + ":" + Str(*Rec\X) + "," +
      JsonText("y") + ":" + Str(*Rec\Y) + "," +
      JsonText("wall_span") + ":" + Str(*Rec\WallSpanIndex) + "," +
      JsonText("seg") + ":" + Str(plan\Seg) + "," +
      JsonText("line") + ":" + Str(plan\Linedef) + "," +
      JsonText("side") + ":" + Str(plan\Side) + "," +
      JsonText("plane_index") + ":" + Str(*Rec\PlaneIndex) + "," +
      JsonText("plane_height") + ":" + Str(*Rec\PlaneHeight) + "," +
      JsonText("plane_flat") + ":" + Str(*Rec\PlaneFlatPic) + "," +
      JsonText("plane_light") + ":" + Str(*Rec\PlaneLight) + "," +
      JsonText("plane_is_floor") + ":" + Str(*Rec\PlaneIsFloor) + "," +
      JsonText("coverage_code") + ":" + Str(*Rec\CoverageCode) + "," +
      JsonText("marked_top") + ":" + Str(*Rec\MarkedTop) + "," +
      JsonText("marked_bottom") + ":" + Str(*Rec\MarkedBottom) + "," +
      JsonText("origin_mark_span") + ":" + Str(*Rec\PlaneBandSpan) + "," +
      JsonText("final_owner") + ":" + JsonText("plane") + "}")
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure WriteSelectionRow(MapName.s, *Sel.CameraSweepSelection)
  Protected line.s
  If gSelectionFile = 0
    ProcedureReturn
  EndIf
  line = MapName + "," + Str(*Sel\Count) + "," +
         Str(*Sel\X0) + "," + Str(*Sel\Y0) + "," + Str(*Sel\FixedX0) + "," +
         Str(*Sel\FixedY0) + "," + Str(*Sel\Z0) + "," + Str(*Sel\Leaf0) + "," +
         Str(*Sel\Sector0) + "," + Str(*Sel\X1) + "," + Str(*Sel\Y1) + "," +
         Str(*Sel\FixedX1) + "," + Str(*Sel\FixedY1) + "," + Str(*Sel\Z1) + "," +
         Str(*Sel\Leaf1) + "," + Str(*Sel\Sector1) + "," +
         Str(*Sel\DistinctSector) + "," + Str(*Sel\DistinctLeaf) + "," +
         Str(*Sel\MaxLeaves) + "," + Str(*Sel\MaxCandidatesPerLeaf) + "," +
         Str(*Sel\MaxCandidateBudget) + "," + Str(*Sel\GridStep) + "," +
         Str(*Sel\MinClearance) + "," + Str(*Sel\MinRoomHeight) + "," +
         Str(*Sel\LeavesVisited) + "," + Str(*Sel\BudgetUsed) + "," +
         Str(*Sel\ValidCandidates) + "," + Str(*Sel\RejectedTiny) + "," +
         Str(*Sel\RejectedNotLeaf) + "," + Str(*Sel\RejectedSector) + "," +
         Str(*Sel\RejectedRoom) + "," + Str(*Sel\RejectedFloorDomain) + "," +
         Str(*Sel\RejectedClearance) + "," + Str(*Sel\RejectedStart) + "," +
         Str(*Sel\RejectedNotInterior)
  WriteStringN(gSelectionFile, line)
EndProcedure

Procedure WriteScenarioCsv(MapName.s, PosIdx.l, HeadingIdx.l, Heading.q,
                           FixedX.l, FixedY.l, ViewZ.l, Leaf.l, Sector.l,
                           Success.i, ErrorText.s, Hash.q, RepeatOk.i,
                           *R.PlaneRenderResult)
  Protected line.s
  If gScenarioFile = 0
    ProcedureReturn
  EndIf
  line = MapName + "," + Str(PosIdx) + "," + Str(HeadingIdx) + ",$" +
         SweepHex64(Heading) + "," + Str(FixedX) + "," + Str(FixedY) + "," +
         Str(ViewZ) + "," + Str(Leaf) + "," + Str(Sector) + "," +
         Str(Success) + "," + CsvText(ErrorText) + ",$" + SweepHex64(Hash) + "," +
         Str(RepeatOk)
  If *R <> 0
    line = line + "," + Str(*R\SpanCount) + "," + Str(*R\Visplanes) + "," +
           Str(*R\RegularVisplanes) + "," + Str(*R\SkyVisplanes) + "," +
           Str(*R\PlanePixels) + "," + Str(*R\WallDrawnPixels) + "," +
           Str(*R\WallCoveredPixels) + "," + Str(*R\WallSourceOverlaps) + "," +
           Str(*R\WallSourceOverlapsVerified) + "," + Str(*R\ProvenanceEnabled) + "," +
           Str(*R\ProvenanceAllocations) + "," + Str(*R\ProvenanceBytes) + "," +
           Str(*R\DrawSegCount) + "," + Str(*R\DrawSegMaskedRecords) + "," +
           Str(*R\DrawSegMaskedCells) + "," + Str(*R\DrawSegCapturedColumns) + "," +
           Str(*R\DrawSegConsumedColumns) + "," + Str(*R\DrawSegPendingColumns) + "," +
           Str(*R\MaskedWrites) + "," + Str(*R\MaskedUniquePixels) + "," +
           Str(*R\MaskedRepeatedWrites) + "," + Str(*R\MaskedOutOfPostSamples) + "," +
           Str(*R\MaskedClampedRows) + "," + Str(*R\SpriteWrites) + "," +
           Str(*R\SpriteUniquePixels) + "," + Str(*R\SpriteRepeatedWrites) + "," +
           Str(*R\SpriteOutOfPostSamples) + "," + Str(*R\SpriteClampedRows) + "," +
           Str(*R\SpriteFuzzPixels) + "," + Str(*R\PSpriteWeaponWrites) + "," +
           Str(*R\PSpriteWeaponUnique) + "," + Str(*R\PSpriteWeaponRepeated) + "," +
           Str(*R\PSpriteWeaponOutOfPost) + "," + Str(*R\PSpriteWeaponClamped) + "," +
           Str(*R\PSpriteFlashWrites) + "," + Str(*R\Allocations) + "," +
           Str(*R\SpriteWorkBytes) + "," + Str(*R\PSpriteWorkBytes)
  Else
    line = line + ",0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0"
  EndIf
  WriteStringN(gScenarioFile, line)
EndProcedure

Procedure WriteScenarioJson(MapName.s, PosIdx.l, HeadingIdx.l, Heading.q,
                            FixedX.l, FixedY.l, ViewZ.l, Leaf.l, Sector.l,
                            Success.i, ErrorText.s, Hash.q, RepeatOk.i,
                            *R.PlaneRenderResult)
  Protected line.s
  If gJsonFile = 0
    ProcedureReturn
  EndIf
  line = "{" + JsonText("map") + ":" + JsonText(MapName) + "," +
         JsonText("position") + ":" + Str(PosIdx) + "," +
         JsonText("heading_index") + ":" + Str(HeadingIdx) + "," +
         JsonText("heading") + ":" + JsonText("$" + SweepHex64(Heading)) + "," +
         JsonText("x_fixed") + ":" + Str(FixedX) + "," +
         JsonText("y_fixed") + ":" + Str(FixedY) + "," +
         JsonText("z_fixed") + ":" + Str(ViewZ) + "," +
         JsonText("leaf") + ":" + Str(Leaf) + "," +
         JsonText("sector") + ":" + Str(Sector) + "," +
         JsonText("success") + ":" + Str(Success) + "," +
         JsonText("error") + ":" + JsonText(ErrorText) + "," +
         JsonText("hash") + ":" + JsonText(SweepHex64(Hash)) + "," +
         JsonText("repeat_equal") + ":" + Str(RepeatOk)
  If *R <> 0
    line = line + "," + JsonText("spans") + ":" + Str(*R\SpanCount) + "," +
           JsonText("visplanes") + ":" + Str(*R\Visplanes) + "," +
           JsonText("wall_drawn") + ":" + Str(*R\WallDrawnPixels) + "," +
           JsonText("wall_covered") + ":" + Str(*R\WallCoveredPixels) + "," +
           JsonText("source_overlaps") + ":" + Str(*R\WallSourceOverlaps) + "," +
           JsonText("source_overlaps_verified") + ":" + Str(*R\WallSourceOverlapsVerified) + "," +
           JsonText("provenance_enabled") + ":" + Str(*R\ProvenanceEnabled) + "," +
           JsonText("provenance_allocations") + ":" + Str(*R\ProvenanceAllocations) + "," +
           JsonText("provenance_bytes") + ":" + Str(*R\ProvenanceBytes) + "," +
           JsonText("masked_records") + ":" + Str(*R\DrawSegMaskedRecords) + "," +
           JsonText("masked_cells") + ":" + Str(*R\DrawSegMaskedCells) + "," +
           JsonText("pending") + ":" + Str(*R\DrawSegPendingColumns) + "," +
           JsonText("masked_out_of_post") + ":" + Str(*R\MaskedOutOfPostSamples) + "," +
           JsonText("masked_clamped_rows") + ":" + Str(*R\MaskedClampedRows) + "," +
           JsonText("sprite_writes") + ":" + Str(*R\SpriteWrites) + "," +
           JsonText("sprite_out_of_post") + ":" + Str(*R\SpriteOutOfPostSamples) + "," +
           JsonText("sprite_clamped_rows") + ":" + Str(*R\SpriteClampedRows) + "," +
           JsonText("sprite_fuzz_pixels") + ":" + Str(*R\SpriteFuzzPixels) + "," +
           JsonText("psprite_weapon_writes") + ":" + Str(*R\PSpriteWeaponWrites) + "," +
           JsonText("psprite_weapon_out_of_post") + ":" + Str(*R\PSpriteWeaponOutOfPost) + "," +
           JsonText("psprite_weapon_clamped") + ":" + Str(*R\PSpriteWeaponClamped) + "," +
           JsonText("allocations") + ":" + Str(*R\Allocations) + "," +
           JsonText("sprite_work_bytes") + ":" + Str(*R\SpriteWorkBytes)
  EndIf
  line = line + "}"
  WriteStringN(gJsonFile, line)
EndProcedure

Procedure AggregateResult(*R.PlaneRenderResult)
  If *R = 0
    ProcedureReturn
  EndIf
  If *R\SpanCount > gMaxSpans : gMaxSpans = *R\SpanCount : EndIf
  If *R\Visplanes > gMaxVisplanes : gMaxVisplanes = *R\Visplanes : EndIf
  If *R\DrawSegCount > gMaxDrawSegs : gMaxDrawSegs = *R\DrawSegCount : EndIf
  If *R\DrawSegMaskedCells > gMaxMaskedCells : gMaxMaskedCells = *R\DrawSegMaskedCells : EndIf
  If *R\SpriteWrites > gMaxSpriteWrites : gMaxSpriteWrites = *R\SpriteWrites : EndIf
  If *R\PSpriteWeaponWrites > gMaxPSpriteWrites : gMaxPSpriteWrites = *R\PSpriteWeaponWrites : EndIf
  If *R\Allocations > gMaxAllocations : gMaxAllocations = *R\Allocations : EndIf
  If *R\SpriteWorkBytes > gMaxWorkBytes : gMaxWorkBytes = *R\SpriteWorkBytes : EndIf
  If *R\ProvenanceBytes > gMaxProvenanceBytes : gMaxProvenanceBytes = *R\ProvenanceBytes : EndIf
  gMaskedOutOfPost + *R\MaskedOutOfPostSamples
  gSpriteOutOfPost + *R\SpriteOutOfPostSamples
  gPSpriteOutOfPost + *R\PSpriteWeaponOutOfPost + *R\PSpriteFlashOutOfPost
  gMaskedClamped + *R\MaskedClampedRows
  gSpriteClamped + *R\SpriteClampedRows
  gPSpriteClamped + *R\PSpriteWeaponClamped + *R\PSpriteFlashClamped
  gFuzzPixels + *R\SpriteFuzzPixels + *R\PSpriteWeaponFuzz + *R\PSpriteFlashFuzz
  If *R\ProvenanceEnabled <> 0
    gProvenanceEnabledScenarios + 1
  EndIf
  If *R\WallSourceOverlaps > 0
    gProvenanceOverlapScenarios + 1
  EndIf
EndProcedure

Procedure Main()
  Protected path.s
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected episode.l
  Protected mapNum.l
  Protected mapName.s
  Protected thingIdx.l
  Protected subIdx.l
  Protected secIdx.l
  Protected startFixedX.l
  Protected startFixedY.l
  Protected sel.CameraSweepSelection
  Protected posIndex.l
  Protected headingIndex.l
  Protected heading.q
  Protected fixedX.l
  Protected fixedY.l
  Protected viewZ.l
  Protected leaf.l
  Protected sector.l
  Protected hash.q
  Protected repeatHash.q
  Protected *backup.Byte
  Protected *traceMem.PlaneOverlapTrace
  Protected *rec.PlaneOverlapRecord
  Protected traceOk.i
  Protected mapFailuresBefore.l
  Protected mapScenarios.l
  Protected mapSuccess.l
  Protected mapFailed.l
  Protected mapOverlaps.q
  Protected mapSelected.l
  Protected posOffset.l
  Protected rReady.i
  Protected repeatOk.i
  Protected errorText.s
  Protected *resultCopy.PlaneRenderResult
  Protected firstStats.PlaneRenderResult
  Protected exactHash.q = 0
  Protected i.l
  Protected selLine.s
  Protected failBefore.l
  Protected identityHash.q
  Protected t0Hash.q
  Protected recoveredHash.q
  Protected stage.i
  Protected traceCount.l = 0
  Protected traceCap.l = 0
  Protected traceAlloc.l = 0

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("Camera sweep NOT RUN: no owner IWAD path supplied.")
    PrintN("M4-07 camera sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  path = ProgramParameter(0)
  If FileSize(path) <= 0
    PrintN("Camera sweep NOT RUN: supplied path does not exist.")
    PrintN("M4-07 camera sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  beforeSize = FileSize(path)
  beforeMd5 = SweepMd5(path)
  If SweepOpen(@gScene, path) = #False
    PrintN("Camera sweep owner scene open failed: " + WADLastError())
    End 1
  EndIf

  *backup = AllocateMemory(#CSWV_FramePixels)
  *traceMem = AllocateMemory(Int(SizeOf(PlaneOverlapTrace)))
  *rec = AllocateMemory(Int(SizeOf(PlaneOverlapRecord)))
  If *backup = 0 Or *traceMem = 0 Or *rec = 0
    PrintN("Camera sweep allocation failed.")
    SweepClose(@gScene)
    End 1
  EndIf
  If PlaneOverlapTraceReset(*traceMem) = #False
    PrintN("Camera sweep overlap trace reset failed: " + PlaneDrawLastError())
    SweepClose(@gScene)
    End 1
  EndIf

  gScenarioFile = CreateFile(#PB_Any, "build/m4_camera_sweep.csv")
  If gScenarioFile <> 0
    WriteStringN(gScenarioFile, "map,position,heading_index,heading_hex,x_fixed,y_fixed,z_fixed,leaf,sector,success,error,hash,repeat_equal,spans,visplanes,regular_visplanes,sky_visplanes,plane_pixels,wall_drawn,wall_covered,source_overlaps,source_overlaps_verified,provenance_enabled,provenance_allocations,provenance_bytes,drawsegs,masked_records,masked_cells,captured,consumed,pending,masked_writes,masked_unique,masked_repeated,masked_out_of_post,masked_clamped_rows,sprite_writes,sprite_unique,sprite_repeated,sprite_out_of_post,sprite_clamped_rows,sprite_fuzz_pixels,psprite_weapon_writes,psprite_weapon_unique,psprite_weapon_repeated,psprite_weapon_out_of_post,psprite_weapon_clamped,psprite_flash_writes,allocations,sprite_work_bytes,psprite_work_bytes")
  EndIf
  gJsonFile = CreateFile(#PB_Any, "build/m4_camera_sweep.jsonl")
  gSelectionFile = CreateFile(#PB_Any, "build/m4_camera_sweep_selection.csv")
  If gSelectionFile <> 0
    WriteStringN(gSelectionFile, "map,count,x0,y0,fixed_x0,fixed_y0,z0,leaf0,sector0,x1,y1,fixed_x1,fixed_y1,z1,leaf1,sector1,distinct_sector,distinct_leaf,max_leaves,max_candidates_per_leaf,max_candidate_budget,grid_step,min_clearance,min_room_height,leaves_visited,budget_used,valid_candidates,rejected_tiny,rejected_not_leaf,rejected_sector,rejected_room,rejected_floor_domain,rejected_clearance,rejected_start,rejected_not_interior")
  EndIf
  gOverlapCsvFile = CreateFile(#PB_Any, "build/m4_camera_sweep_overlaps.csv")
  If gOverlapCsvFile <> 0
    WriteStringN(gOverlapCsvFile, "map,position,heading_index,x,y,wall_span_index,wall_seg,wall_line,wall_side,front_sector,back_sector,plane_index,plane_height,plane_flat,plane_light,plane_is_floor,coverage_code,marked_top,marked_bottom,origin_mark_span,final_owner")
  EndIf
  gOverlapJsonFile = CreateFile(#PB_Any, "build/m4_camera_sweep_overlaps.jsonl")

  For episode = 1 To 4
    For mapNum = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNum)
      BeginCase("CAMSWEEP-" + mapName, "2 deterministic interior positions x 8 headings, t=8 full pipeline")
      mapFailuresBefore = gFailures
      mapScenarios = 0
      mapSuccess = 0
      mapFailed = 0
      mapOverlaps = 0
      mapSelected = 0
      If SweepLoadMap(@gScene, mapName, 0) = #False
        Assert(#False, mapName + " load failed: " + MapLevelLastError())
        WriteSelectionRow(mapName, @sel)
        PrintN("  " + mapName + ": load failed")
        Continue
      EndIf
      startFixedX = gScene\View\Camera\X
      startFixedY = gScene\View\Camera\Y
      If CameraSweepSelectMap(@gScene\Level, startFixedX, startFixedY, @sel) = #False
        Assert(#False, mapName + " deterministic selection call failed")
        gSelectionMissingMaps + 1
        Continue
      EndIf
      WriteSelectionRow(mapName, @sel)
      gSelectionRejectedTiny + sel\RejectedTiny
      gSelectionRejectedNotLeaf + sel\RejectedNotLeaf
      gSelectionRejectedSector + sel\RejectedSector
      gSelectionRejectedRoom + sel\RejectedRoom
      gSelectionRejectedFloorDomain + sel\RejectedFloorDomain
      gSelectionRejectedClearance + sel\RejectedClearance
      gSelectionRejectedStart + sel\RejectedStart
      gSelectionRejectedNotInterior + sel\RejectedNotInterior
      gSelectionLeavesVisited + sel\LeavesVisited
      gSelectionBudgetUsed + sel\BudgetUsed
      gSelectionValidCandidates + sel\ValidCandidates
      mapSelected = sel\Count
      gSelectedPositions + sel\Count
      Assert(Bool(sel\Count = #CSWV_PositionsPerMap),
             mapName + " selected two interior positions (got " + Str(sel\Count) + ")")
      If sel\Count <> #CSWV_PositionsPerMap
        gSelectionMissingMaps + 1
        PrintN("  " + mapName + ": MISSING SLOTS selected=" + Str(sel\Count) +
               " leaves=" + Str(sel\LeavesVisited) + " budget=" + Str(sel\BudgetUsed) +
               " valid=" + Str(sel\ValidCandidates))
        Continue
      EndIf
      Assert(Bool(sel\DistinctSector <> 0 Or sel\DistinctLeaf <> 0),
             mapName + " selected positions are distinct sector/leaf")

      For posOffset = 0 To sel\Count - 1
        If posOffset = 0
          posIndex = 0
          fixedX = sel\FixedX0
          fixedY = sel\FixedY0
          viewZ = sel\Z0
          leaf = sel\Leaf0
          sector = sel\Sector0
        Else
          posIndex = 1
          fixedX = sel\FixedX1
          fixedY = sel\FixedY1
          viewZ = sel\Z1
          leaf = sel\Leaf1
          sector = sel\Sector1
        EndIf
        For headingIndex = 0 To #CSWV_Headings - 1
          heading = (Int(headingIndex) * $20000000) & $FFFFFFFF
          gScenarios + 1
          mapScenarios + 1
          errorText = ""
          repeatOk = 0
          hash = 0
          traceOk = PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity)
          If traceOk = #False
            errorText = "overlap trace begin failed: " + PlaneDrawLastError()
          ElseIf RenderConfigured(@gScene, fixedX, fixedY, viewZ, heading, 8,
                                  #True, 1, 0, *traceMem, @hash) = #False
            errorText = PlaneRenderLastError()
          EndIf
          If errorText = ""
            exactHash = SweepHash(@gScene\Frame)
            If exactHash <> hash Or gScene\Result\Hash <> hash
              errorText = "published hash disagrees with independent 64000-byte FNV"
            Else
              CopyStructure(@gScene\Result, @firstStats, PlaneRenderResult)
              If VerifyResultInvariants(@gScene, *traceMem, hash, 0) = #False
                errorText = "primary tuple invariant verification failed"
              Else
                ; Copy and validate every producer-verified overlap record.
                traceCount = 0
                traceCap = 0
                traceAlloc = 0
                If PlaneOverlapTraceGetStats(*traceMem, @traceCount, @traceCap, @traceAlloc)
                  If traceCount > 0
                    mapOverlaps + traceCount
                    gOverlapScenarios + 1
                    For i = 0 To traceCount - 1
                      If PlaneOverlapTraceGet(*traceMem, i, *rec) = #False
                        errorText = "overlap trace record read failed"
                        Break
                      EndIf
                      If WriteOverlapRecord(mapName, posIndex, headingIndex, heading,
                                            @gScene, *traceMem, *rec) = #False
                        errorText = "overlap provenance record failed independent chronology checks"
                        Break
                      EndIf
                    Next
                  EndIf
                Else
                  errorText = "overlap trace stats failed: " + PlaneDrawLastError()
                EndIf
              EndIf
            EndIf
          EndIf
          If errorText = ""
            CopyBytes(@gScene\Frame, *backup)
            repeatHash = 0
            If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False
              errorText = "repeat overlap trace begin failed: " + PlaneDrawLastError()
            ElseIf RenderConfigured(@gScene, fixedX, fixedY, viewZ, heading, 8,
                                    #True, 1, 0, *traceMem, @repeatHash) = #False
              errorText = "repeat render failed: " + PlaneRenderLastError()
            ElseIf repeatHash <> hash Or BytesEqual(*backup, @gScene\Frame) = #False
              errorText = "repeat render differed from first 64000-byte frame"
            ElseIf VerifyResultInvariants(@gScene, *traceMem, repeatHash, 0) = #False
              errorText = "repeat tuple invariant verification failed"
            Else
              repeatOk = 1
              gRepeatEqual + 1
            EndIf
          EndIf
          If errorText <> ""
            gFailedTuples + 1
            mapFailed + 1
            gFailures + 1
            Assert(#False, mapName + " pos=" + Str(posIndex) + " heading=" + Str(headingIndex) +
                   " failed: " + errorText)
            WriteScenarioCsv(mapName, posIndex, headingIndex, heading, fixedX, fixedY,
                             viewZ, leaf, sector, 0, errorText, hash, 0, 0)
            WriteScenarioJson(mapName, posIndex, headingIndex, heading, fixedX, fixedY,
                              viewZ, leaf, sector, 0, errorText, hash, 0, 0)
          Else
            gSuccess + 1
            mapSuccess + 1
            Assert(Bool(repeatOk = 1), mapName + " pos=" + Str(posIndex) +
                   " heading=" + Str(headingIndex) + " repeat equality")
            AggregateResult(@firstStats)
            WriteScenarioCsv(mapName, posIndex, headingIndex, heading, fixedX, fixedY,
                             viewZ, leaf, sector, 1, "", hash, repeatOk, @firstStats)
            WriteScenarioJson(mapName, posIndex, headingIndex, heading, fixedX, fixedY,
                              viewZ, leaf, sector, 1, "", hash, repeatOk, @firstStats)
          EndIf
        Next
      Next
      PrintN("  " + mapName + ": selected=" + Str(mapSelected) +
             " scenarios=" + Str(mapScenarios) + " success=" + Str(mapSuccess) +
             " failed=" + Str(mapFailed) + " overlaps=" + Str(mapOverlaps) +
             " leaves=" + Str(sel\LeavesVisited) + " budget=" + Str(sel\BudgetUsed) +
             " valid=" + Str(sel\ValidCandidates) +
             " distinct_sector=" + Str(sel\DistinctSector) +
             " distinct_leaf=" + Str(sel\DistinctLeaf))
      ; Stop at 36 maps naturally.
    Next
  Next

  ; Representative identity/t0 and injected-failure recovery evidence, not part
  ; of the 576 primary configurations.
  PrintN("")
  PrintN("Representative identity/t0/failure-recovery diagnostics (not primary sweep):")
  If SweepLoadMap(@gScene, "E1M1", 0) = #False
    Assert(#False, "representative E1M1 load failed")
  Else
    startFixedX = gScene\View\Camera\X
    startFixedY = gScene\View\Camera\Y
    If CameraSweepSelectMap(@gScene\Level, startFixedX, startFixedY, @sel) = #False Or
       sel\Count < 1
      Assert(#False, "representative E1M1 selection failed")
    Else
      If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False Or
         RenderConfigured(@gScene, sel\FixedX0, sel\FixedY0, sel\Z0, 0, 0,
                          #False, 1, 0, *traceMem, @identityHash) = #False
        Assert(#False, "representative identity render failed: " + PlaneRenderLastError())
      Else
        Assert(VerifyResultInvariants(@gScene, *traceMem, identityHash, 0),
               "representative identity frame invariants")
        If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False Or
           RenderConfigured(@gScene, sel\FixedX0, sel\FixedY0, sel\Z0, 0, 0,
                            #True, 1, 0, *traceMem, @t0Hash) = #False
          Assert(#False, "representative t0 render failed: " + PlaneRenderLastError())
        Else
          Assert(VerifyResultInvariants(@gScene, *traceMem, t0Hash, 0),
                 "representative t0 frame invariants")
          failBefore = gFailures
          If FillPattern(@gScene\Frame) = #False
            Assert(#False, "representative pattern target setup failed")
          Else
            gScene\SpriteConfig\TestFailureStage = 5
            If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False
              Assert(#False, "representative failure trace begin failed")
            Else
              stage = PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                                       @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                                       @gScene\Frame, @gScene\Result, #False, 0,
                                       @gScene\Sky, @gScene\Masked, @gScene\SpriteConfig,
                                       0, 0, *traceMem)
              Assert(Bool(stage = 0), "representative injected stage-5 failure reports failure")
              Assert(PatternIntact(@gScene\Frame),
                     "representative failure preserves all 64000 target bytes with valid previous frame")
              Assert(Bool(gScene\Result\Ready = 0), "representative failed result is not Ready")
            EndIf
            gScene\SpriteConfig\TestFailureStage = 0
            If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False Or
               RenderConfigured(@gScene, sel\FixedX0, sel\FixedY0, sel\Z0, 0, 8,
                                #True, 1, 0, *traceMem, @recoveredHash) = #False
              Assert(#False, "representative recovery render failed: " + PlaneRenderLastError())
            Else
              Assert(VerifyResultInvariants(@gScene, *traceMem, recoveredHash, 0),
                     "representative recovery frame invariants")
              If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False Or
                 RenderConfigured(@gScene, sel\FixedX0, sel\FixedY0, sel\Z0, 0, 0,
                                  #False, 1, 0, *traceMem, @repeatHash) = #False
                Assert(#False, "representative recovery identity rerender failed")
              Else
                Assert(Bool(repeatHash = identityHash),
                       "representative recovery identity repeats earlier frame")
              EndIf
              If PlaneOverlapTraceBegin(*traceMem, #CSWV_TraceCapacity) = #False Or
                 RenderConfigured(@gScene, sel\FixedX0, sel\FixedY0, sel\Z0, 0, 0,
                                  #True, 1, 0, *traceMem, @repeatHash) = #False
                Assert(#False, "representative recovery t0 rerender failed")
              Else
                Assert(Bool(repeatHash = t0Hash),
                       "representative recovery t0 repeats earlier frame")
              EndIf
            EndIf
            If gJsonFile <> 0
              WriteStringN(gJsonFile,
                "{" + JsonText("kind") + ":" + JsonText("representative") + "," +
                JsonText("map") + ":" + JsonText("E1M1") + "," +
                JsonText("identity_hash") + ":" + JsonText(SweepHex64(identityHash)) + "," +
                JsonText("t0_hash") + ":" + JsonText(SweepHex64(t0Hash)) + "," +
                JsonText("failure_stage") + ":5," + JsonText("recovered_hash") + ":" +
                JsonText(SweepHex64(recoveredHash)) + "}")
            EndIf
          EndIf
        EndIf
      EndIf
    EndIf
  EndIf

  afterSize = FileSize(path)
  afterMd5 = SweepMd5(path)
  Assert(Bool(beforeSize = #CSWV_KnownIwadSize And afterSize = beforeSize),
         "IWAD size matches known owner size and is unchanged (" + Str(beforeSize) + "/" + Str(afterSize) + ")")
  Assert(Bool(beforeMd5 = #CSWV_KnownIwadMd5 And afterMd5 = beforeMd5),
         "IWAD MD5 matches known owner hash and is unchanged")
  Assert(Bool(gCases = #CSWV_MapCount), "36 map harness cases (got " + Str(gCases) + ")")
  Assert(Bool(gScenarios = #CSWV_ExpectedScenarios),
         "576 primary configurations attempted (got " + Str(gScenarios) + ")")
  Assert(Bool(gSelectedPositions = #CSWV_MapCount * #CSWV_PositionsPerMap),
         "72 selected interior positions (got " + Str(gSelectedPositions) + ")")
  Assert(Bool(gSuccess = #CSWV_ExpectedScenarios),
         "576 primary configurations succeeded (got " + Str(gSuccess) + ")")
  Assert(Bool(gFailedTuples = 0), "zero failed primary configurations (got " + Str(gFailedTuples) + ")")
  Assert(Bool(gRepeatEqual = gSuccess), "all successful configurations repeated byte-identically")
  Assert(Bool(gSelectionMissingMaps = 0), "no missing selection slots")

  If gScenarioFile <> 0 : CloseFile(gScenarioFile) : EndIf
  If gJsonFile <> 0
    WriteStringN(gJsonFile,
      "{" + JsonText("kind") + ":" + JsonText("summary") + "," +
      JsonText("cases") + ":" + Str(gCases) + "," +
      JsonText("assertions") + ":" + Str(gAssertions) + "," +
      JsonText("failures") + ":" + Str(gFailures) + "," +
      JsonText("scenarios") + ":" + Str(gScenarios) + "," +
      JsonText("successful_tuples") + ":" + Str(gSuccess) + "," +
      JsonText("failed_tuples") + ":" + Str(gFailedTuples) + "," +
      JsonText("selected_positions") + ":" + Str(gSelectedPositions) + "," +
      JsonText("repeat_equal") + ":" + Str(gRepeatEqual) + "," +
      JsonText("overlap_trace_records") + ":" + Str(gOverlapTraceRecords) + "," +
      JsonText("overlap_scenarios") + ":" + Str(gOverlapScenarios) + "," +
      JsonText("provenance_enabled_scenarios") + ":" + Str(gProvenanceEnabledScenarios) + "," +
      JsonText("policy_max_leaves") + ":" + Str(#CSWEEP_MaxLeaves) + "," +
      JsonText("policy_max_candidates_per_leaf") + ":" + Str(#CSWEEP_MaxCandidatesPerLeaf) + "," +
      JsonText("policy_max_candidate_budget") + ":" + Str(#CSWEEP_MaxCandidateBudget) + "," +
      JsonText("policy_grid_step") + ":" + Str(#CSWEEP_GridStep) + "," +
      JsonText("policy_min_clearance") + ":" + Str(#CSWEEP_ClearanceMin) + "," +
      JsonText("policy_min_room_height") + ":" + Str(#CSWEEP_RoomHeightMin) + "," +
      JsonText("rejected_tiny") + ":" + Str(gSelectionRejectedTiny) + "," +
      JsonText("rejected_not_leaf") + ":" + Str(gSelectionRejectedNotLeaf) + "," +
      JsonText("rejected_sector") + ":" + Str(gSelectionRejectedSector) + "," +
      JsonText("rejected_room") + ":" + Str(gSelectionRejectedRoom) + "," +
      JsonText("rejected_floor_domain") + ":" + Str(gSelectionRejectedFloorDomain) + "," +
      JsonText("rejected_clearance") + ":" + Str(gSelectionRejectedClearance) + "," +
      JsonText("rejected_start") + ":" + Str(gSelectionRejectedStart) + "," +
      JsonText("rejected_not_interior") + ":" + Str(gSelectionRejectedNotInterior) + "," +
      JsonText("max_spans") + ":" + Str(gMaxSpans) + "," +
      JsonText("max_visplanes") + ":" + Str(gMaxVisplanes) + "," +
      JsonText("max_drawsegs") + ":" + Str(gMaxDrawSegs) + "," +
      JsonText("max_masked_cells") + ":" + Str(gMaxMaskedCells) + "," +
      JsonText("max_sprite_writes") + ":" + Str(gMaxSpriteWrites) + "," +
      JsonText("max_psprite_writes") + ":" + Str(gMaxPSpriteWrites) + "," +
      JsonText("max_allocations") + ":" + Str(gMaxAllocations) + "," +
      JsonText("max_work_bytes") + ":" + Str(gMaxWorkBytes) + "," +
      JsonText("max_provenance_bytes") + ":" + Str(gMaxProvenanceBytes) + "," +
      JsonText("masked_out_of_post") + ":" + Str(gMaskedOutOfPost) + "," +
      JsonText("sprite_out_of_post") + ":" + Str(gSpriteOutOfPost) + "," +
      JsonText("psprite_out_of_post") + ":" + Str(gPSpriteOutOfPost) + "," +
      JsonText("masked_clamped_rows") + ":" + Str(gMaskedClamped) + "," +
      JsonText("sprite_clamped_rows") + ":" + Str(gSpriteClamped) + "," +
      JsonText("psprite_clamped_rows") + ":" + Str(gPSpriteClamped) + "," +
      JsonText("fuzz_pixels") + ":" + Str(gFuzzPixels) + "}")
    CloseFile(gJsonFile)
  EndIf
  If gSelectionFile <> 0 : CloseFile(gSelectionFile) : EndIf
  If gOverlapCsvFile <> 0 : CloseFile(gOverlapCsvFile) : EndIf
  If gOverlapJsonFile <> 0 : CloseFile(gOverlapJsonFile) : EndIf

  PlaneOverlapTraceReset(*traceMem)
  FreeMemory(*rec)
  FreeMemory(*traceMem)
  FreeMemory(*backup)
  SweepClose(@gScene)

  PrintN("")
  PrintN("M4-07 interior camera sweep: cases=" + Str(gCases) +
         " assertions=" + Str(gAssertions) +
         " failures=" + Str(gFailures) +
         " scenarios=" + Str(gScenarios) +
         " success=" + Str(gSuccess) +
         " failed_tuples=" + Str(gFailedTuples) +
         " selected_positions=" + Str(gSelectedPositions) +
         " repeat_equal=" + Str(gRepeatEqual) +
         " overlap_records=" + Str(gOverlapTraceRecords) +
         " overlap_scenarios=" + Str(gOverlapScenarios) +
         " provenance_enabled_scenarios=" + Str(gProvenanceEnabledScenarios) +
         " max_spans=" + Str(gMaxSpans) +
         " max_visplanes=" + Str(gMaxVisplanes) +
         " max_drawsegs=" + Str(gMaxDrawSegs) +
         " max_masked_cells=" + Str(gMaxMaskedCells) +
         " max_allocations=" + Str(gMaxAllocations) +
         " max_work_bytes=" + Str(gMaxWorkBytes) +
         " masked_out_of_post=" + Str(gMaskedOutOfPost) +
         " sprite_out_of_post=" + Str(gSpriteOutOfPost) +
         " psprite_out_of_post=" + Str(gPSpriteOutOfPost) +
         " masked_clamped=" + Str(gMaskedClamped) +
         " sprite_clamped=" + Str(gSpriteClamped) +
         " psprite_clamped=" + Str(gPSpriteClamped) +
         " fuzz_pixels=" + Str(gFuzzPixels) +
         " rejected_tiny=" + Str(gSelectionRejectedTiny) +
         " rejected_not_leaf=" + Str(gSelectionRejectedNotLeaf) +
         " rejected_not_interior=" + Str(gSelectionRejectedNotInterior) +
         " rejected_room=" + Str(gSelectionRejectedRoom) +
         " rejected_clearance=" + Str(gSelectionRejectedClearance) +
         " rejected_start=" + Str(gSelectionRejectedStart) +
         " budget_used=" + Str(gSelectionBudgetUsed) +
         " valid_candidates=" + Str(gSelectionValidCandidates))
  If gFailures <> 0 Or gScenarios <> #CSWV_ExpectedScenarios Or
     gSuccess <> #CSWV_ExpectedScenarios Or gCases <> #CSWV_MapCount Or
     gSelectedPositions <> #CSWV_MapCount * #CSWV_PositionsPerMap
    End 1
  EndIf
  End 0
EndProcedure

Main()
