; -----------------------------------------------------------------------------
; DoomPB - M4-07 owner release regression (MRR01..MRR06)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Optional owner-IWAD harness. Read-only IWAD use; no commercial payloads or
; screenshots are written into Git (only ignored build/ diagnostics). Without
; an explicit path it prints NOT RUN, 0 cases/0 assertions and exits 0 without
; probing any default location.
;
; MRR01 D1-D4/E4M7 replays and source overlap trace; MRR02 signed-angle repro,
; selection independence and recovery; MRR03 raw out-of-post replay and fuzz
; continuity; MRR04 representative full scenes and animation mapping; MRR05
; lifecycle/stress/rollback/reload; MRR06 headless raw capture contract (actual
; Windows GUI absolute RGB evidence is an external manual harness, not claimed
; from this headless executable). Owner hashes remain NOT LOCKED.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "camera_sweep_support.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"
XIncludeFile "../../src/Renderer/PSpriteDraw.pbi"
XIncludeFile "../../src/Platform/FrameOutput.pbi"

#MRR_Pixels = 64000
#MRR_KnownSize = 12408292
#MRR_KnownMd5 = "c4fe9fd920207691a9f493668e0a2083"
#MRR_ColComposite = 0
#MRR_ColDirect = 1
#MRR_FuzzCapacity = 50

Global gMRRCases.i = 0
Global gMRRAssertions.i = 0
Global gMRRFailures.i = 0
Global gMRRPSprite.PSpriteRenderConfig
Global gMRRPSpriteStats.PSpriteRenderStats
Global gMRRSpriteStats.SpriteRenderStats

Declare.q MRRFrameHashFromBytes(*Bytes.Byte)

Procedure MRRBegin(Id.s, Title.s)
  gMRRCases + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure MRRCheckRaw(Ok.i, Desc.s)
  gMRRAssertions + 1
  If Ok = 0
    gMRRFailures + 1
    PrintN("  FAIL: " + Desc)
  Else
    PrintN("  ok: " + Desc)
  EndIf
EndProcedure

Macro MRRCheck(Expr, Desc)
  MRRCheckRaw(Bool(Expr), Desc)
EndMacro

Procedure.q MRRFrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i
  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #MRR_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i MRRBytesEqual(*A.Byte, *B.Byte, Count.l = #MRR_Pixels)
  Protected i.i
  If *A = 0 Or *B = 0 Or Count < 0
    ProcedureReturn #False
  EndIf
  For i = 0 To Count - 1
    If PeekA(*A + i) <> PeekA(*B + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MRRFillPattern(*Target.FrameBuffer)
  Protected i.i
  If FrameBufferReset(*Target) = #False Or FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To #MRR_Pixels - 1
    PokeA(*Target\Pixels + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MRRPatternIntact(*Target.FrameBuffer)
  Protected i.i
  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #MRR_Pixels - 1
    If PeekA(*Target\Pixels + i) <> ((i * 37 + (i >> 8) * 11 + $5A) & $FF)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MRRCheckInvariants(*Result.PlaneRenderResult, *Frame.FrameBuffer,
                               *Trace.PlaneOverlapTrace = 0)
  Protected traceCount.l = 0
  Protected traceCap.l = 0
  Protected traceAlloc.l = 0
  If *Result\Ready = 0
    ProcedureReturn #False
  EndIf
  If *Frame\Width <> 320 Or *Frame\Height <> 200 Or *Frame\PixelCount <> #MRR_Pixels
    ProcedureReturn #False
  EndIf
  If *Result\Hash <> MRRFrameHash(*Frame)
    ProcedureReturn #False
  EndIf
  If *Result\WallSourceOverlapsVerified <> *Result\WallSourceOverlaps
    ProcedureReturn #False
  EndIf
  If (*Result\WallCoveredPixels + *Result\WallSourceOverlapsVerified) <> *Result\WallDrawnPixels
    ProcedureReturn #False
  EndIf
  If *Result\MaskedEnabled <> 0
    If *Result\DrawSegCapturedColumns <> *Result\DrawSegMaskedCells Or
       *Result\DrawSegConsumedColumns <> *Result\DrawSegMaskedCells Or
       *Result\DrawSegPendingColumns <> 0 Or
       *Result\MaskedWrites <> *Result\MaskedUniquePixels + *Result\MaskedRepeatedWrites Or
       *Result\MaskedOutsideOverlayDiff <> 0
      ProcedureReturn #False
    EndIf
  EndIf
  If *Result\SpriteEnabled <> 0
    If *Result\SpriteWrites <> *Result\SpriteUniquePixels + *Result\SpriteRepeatedWrites Or
       *Result\SpriteOutsideDiff <> 0 Or *Result\SpriteMaskErrors <> 0
      ProcedureReturn #False
    EndIf
  EndIf
  If *Result\PSpriteEnabled <> 0
    If *Result\PSpriteWeaponWrites <> *Result\PSpriteWeaponUnique + *Result\PSpriteWeaponRepeated Or
       *Result\PSpriteTotalWrites <> *Result\PSpriteWeaponWrites + *Result\PSpriteFlashWrites Or
       *Result\PSpriteOutsideDiff <> 0 Or *Result\PSpriteMaskErrors <> 0
      ProcedureReturn #False
    EndIf
  EndIf
  If *Result\SkyEnabled <> 0
    If *Result\SkyWallUnique + *Result\SkyRegularUnique + *Result\SkySkyUnique +
       *Result\SkyUncoveredPixels <> #MRR_Pixels
      ProcedureReturn #False
    EndIf
  ElseIf *Result\WallCoveredPixels + *Result\PlanePixels <> #MRR_Pixels
    ProcedureReturn #False
  EndIf
  If *Result\WallSourceOverlaps > 0
    If *Result\ProvenanceEnabled <> 1 Or *Result\ProvenanceAllocations <> 1 Or
       *Result\ProvenanceBytes <> 256000
      ProcedureReturn #False
    EndIf
  EndIf
  If *Trace <> 0
    If PlaneOverlapTraceGetStats(*Trace, @traceCount, @traceCap, @traceAlloc) = #False
      ProcedureReturn #False
    EndIf
    If traceCount <> *Result\WallSourceOverlaps
      ProcedureReturn #False
    EndIf
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i MRRRenderLegacy(MapName.s, Heading.q, UseFixed.i,
                            FixedX.l, FixedY.l, FixedZ.l,
                            *Trace.PlaneOverlapTrace = 0)
  If SweepLoadMap(@gSweepScene, MapName, Heading) = #False
    ProcedureReturn #False
  EndIf
  If UseFixed <> 0
    If WallViewSetFixed(@gSweepScene\View, FixedX, FixedY, Heading, FixedZ) = #False
      ProcedureReturn #False
    EndIf
  EndIf
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ProcedureReturn PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                                   @gSweepScene\Projection, @gSweepScene\Flats,
                                   @gSweepScene\Textures, @gSweepScene\Colormap,
                                   @gSweepScene\Frame, @gSweepScene\Result,
                                   #False, 0, @gSweepScene\Sky,
                                   @gSweepScene\Masked, 0, 0, 0, *Trace)
EndProcedure

Procedure.i MRRVerifyOverlapTrace(*Result.PlaneRenderResult,
                                  *Trace.PlaneOverlapTrace,
                                  ExpectedCount.l,
                                  PrintRecords.i)
  Protected rec.PlaneOverlapRecord
  Protected plan.WallSpanPlan
  Protected count.l = 0
  Protected cap.l = 0
  Protected allocs.l = 0
  Protected i.l
  If PlaneOverlapTraceGetStats(*Trace, @count, @cap, @allocs) = #False
    ProcedureReturn #False
  EndIf
  If count <> ExpectedCount Or count <> *Result\WallSourceOverlaps
    ProcedureReturn #False
  EndIf
  For i = 0 To count - 1
    If PlaneOverlapTraceGet(*Trace, i, @rec) = #False
      ProcedureReturn #False
    EndIf
    If PlaneRenderGetPlan(*Result, rec\WallSpanIndex, @plan) = #False
      ProcedureReturn #False
    EndIf
    If rec\WallSpanIndex <> rec\PlaneBandSpan Or plan\ClosedDoor = 0
      ProcedureReturn #False
    EndIf
    If rec\CoverageCode = #WALLCOVER_ClosedTop
      If rec\PlaneIsFloor = 0 Or plan\TopTier = 0
        ProcedureReturn #False
      EndIf
    ElseIf rec\CoverageCode = #WALLCOVER_ClosedBottom
      If rec\PlaneIsFloor <> 0 Or plan\BottomTier = 0
        ProcedureReturn #False
      EndIf
    Else
      ProcedureReturn #False
    EndIf
    If rec\MarkedTop > rec\Y Or rec\Y > rec\MarkedBottom
      ProcedureReturn #False
    EndIf
    If PrintRecords <> 0
      PrintN("    trace x=" + Str(rec\X) + " y=" + Str(rec\Y) +
             " wallSpan=" + Str(rec\WallSpanIndex) +
             " seg=" + Str(plan\Seg) + " line=" + Str(plan\Linedef) +
             " side=" + Str(plan\Side) + " bandSpan=" + Str(rec\PlaneBandSpan) +
             " plane=" + Str(rec\PlaneIndex) + " height=" + Str(rec\PlaneHeight) +
             " flat=" + Str(rec\PlaneFlatPic) + " light=" + Str(rec\PlaneLight) +
             " floor=" + Str(rec\PlaneIsFloor) + " code=" + Str(rec\CoverageCode) +
             " bandY=" + Str(rec\MarkedTop) + ".." + Str(rec\MarkedBottom))
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; MRR01 - D1-D4, E4M7 and independent overlap trace
; ---------------------------------------------------------------------------
Procedure MRR01()
  Protected trace.PlaneOverlapTrace
  Protected expectedHash.q = 0
  Protected overlaps.i = 0
  Protected ok.i = 0
  Protected heading.q = 0
  Protected h.l = 0
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected i.l

  MRRBegin("MRR01", "D1-D4 exact replays, E4M7 legacy headings and overlap trace")
  MRRCheck(PlaneOverlapTraceReset(@trace), "overlap trace initialized")
  ; D1 E3M2.
  MRRCheck(PlaneOverlapTraceBegin(@trace, 4096), "trace ready D1")
  ok = MRRRenderLegacy("E3M2", 0, 1, 142606336, -18874368, 2686976, @trace)
  MRRCheck(ok <> 0, "D1 E3M2 h0 render succeeds")
  MRRCheck(gSweepScene\Result\Hash = $466B9729EBBE2C09 And
           MRRFrameHash(@gSweepScene\Frame) = $466B9729EBBE2C09,
           "D1 exact legacy hash 466B9729EBBE2C09 preserved")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame, @trace) And
           gSweepScene\Result\WallSourceOverlaps = 0 And
           MRRVerifyOverlapTrace(@gSweepScene\Result, @trace, 0, #False),
           "D1 invariants and zero overlaps exact")
  PlaneOverlapTraceReset(@trace)
  ; D2 E4M3 h0.
  MRRCheck(PlaneOverlapTraceBegin(@trace, 4096), "trace ready D2")
  ok = MRRRenderLegacy("E4M3", 0, 1, 20971520, 23068672, 14745600, @trace)
  MRRCheck(ok <> 0, "D2 E4M3 h0 render succeeds")
  MRRCheck(gSweepScene\Result\Hash = $D9C25DFF377662C1 And
           MRRFrameHash(@gSweepScene\Frame) = $D9C25DFF377662C1,
           "D2 exact legacy hash D9C25DFF377662C1 preserved")
  MRRCheck(gSweepScene\Result\WallSourceOverlaps = 3 And
           gSweepScene\Result\WallSourceOverlapsVerified = 3,
           "D2 three producer-verified overlaps")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame, @trace) And
           MRRVerifyOverlapTrace(@gSweepScene\Result, @trace, 3, #True),
           "D2 trace/chronology exact")
  PlaneOverlapTraceReset(@trace)
  ; D3 E4M3 h=$20000000.
  MRRCheck(PlaneOverlapTraceBegin(@trace, 4096), "trace ready D3")
  ok = MRRRenderLegacy("E4M3", $20000000, 1, 20971520, 23068672, 14745600, @trace)
  MRRCheck(ok <> 0, "D3 E4M3 h=$20000000 render succeeds")
  MRRCheck(gSweepScene\Result\Hash = $D5784B5BFA12FD46 And
           MRRFrameHash(@gSweepScene\Frame) = $D5784B5BFA12FD46,
           "D3 exact legacy hash D5784B5BFA12FD46 preserved")
  MRRCheck(gSweepScene\Result\WallSourceOverlaps = 4 And
           gSweepScene\Result\WallSourceOverlapsVerified = 4,
           "D3 four producer-verified overlaps")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame, @trace) And
           MRRVerifyOverlapTrace(@gSweepScene\Result, @trace, 4, #True),
           "D3 trace/chronology exact")
  PlaneOverlapTraceReset(@trace)
  ; D4 E4M8 h=$60000000.
  MRRCheck(PlaneOverlapTraceBegin(@trace, 4096), "trace ready D4")
  ok = MRRRenderLegacy("E4M8", $60000000, 1, 14680064, 2097152, 2686976, @trace)
  MRRCheck(ok <> 0, "D4 E4M8 h=$60000000 render succeeds")
  MRRCheck(gSweepScene\Result\Hash = $B13C89D757E4552B And
           MRRFrameHash(@gSweepScene\Frame) = $B13C89D757E4552B,
           "D4 exact legacy hash B13C89D757E4552B preserved")
  MRRCheck(gSweepScene\Result\WallSourceOverlaps = 1 And
           gSweepScene\Result\WallSourceOverlapsVerified = 1,
           "D4 one producer-verified overlap")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame, @trace) And
           MRRVerifyOverlapTrace(@gSweepScene\Result, @trace, 1, #True),
           "D4 trace/chronology exact")
  PlaneOverlapTraceReset(@trace)
  ; E4M7 trailing '-' padding map load + 8 headings legacy.
  For h = 0 To 7
    heading = (Int(h) * $20000000) & $FFFFFFFF
    MRRCheck(MRRRenderLegacy("E4M7", heading, 0, 0, 0, 0), "E4M7 heading " + Str(h) + " renders")
    hashA = gSweepScene\Result\Hash
    MRRCheck(hashA <> 0 And MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
             "E4M7 heading " + Str(h) + " invariants valid")
    MRRCheck(MRRRenderLegacy("E4M7", heading, 0, 0, 0, 0), "E4M7 heading " + Str(h) + " repeats")
    hashB = gSweepScene\Result\Hash
    MRRCheck(hashB = hashA, "E4M7 heading " + Str(h) + " deterministic hash")
    PrintN("    E4M7 h=" + Str(h) + " hash=$" + SweepHex64(hashA) +
           " overlaps=" + Str(gSweepScene\Result\WallSourceOverlaps))
  Next
EndProcedure

; ---------------------------------------------------------------------------
; MRR02 - signed-angle repro, selection independence and recovery
; ---------------------------------------------------------------------------
Procedure MRR02()
  Protected selA.CameraSweepSelection
  Protected selB.CameraSweepSelection
  Protected startX.l = 0
  Protected startY.l = 0
  Protected heading.q = 0
  Protected viewZ.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected ok.i
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected trace.PlaneOverlapTrace

  MRRBegin("MRR02", "Signed-angle repro/recovery and outcome-independent selection")
  MRRCheck(SweepLoadMap(@gSweepScene, "E1M1", 0), "E1M1 loaded for repro")
  MRRCheck(WallViewGet(@gSweepScene\View, @startX, @startY, @heading, @viewZ),
           "E1M1 player view read")
  MRRCheck(CameraSweepSelectMap(@gSweepScene\Level, startX, startY, @selA),
           "E1M1 interior selection ran before repro")
  MRRCheck(CameraSweepSelectMap(@gSweepScene\Level, startX, startY, @selB) And
           selA\Count = selB\Count And selA\X0 = selB\X0 And
           selA\Y0 = selB\Y0 And selA\FixedX0 = selB\FixedX0 And
           selA\FixedY0 = selB\FixedY0 And selA\Leaf0 = selB\Leaf0,
           "selection deterministic before render outcome")
  MRRCheck(selA\Count = 2 And selA\MinClearance = 8 And selA\MinRoomHeight = 56,
           "selected tuple policy valid")
  ; Repro 1: E1M1 fx=113246208 fy=-203421696 z=-983040 heading 0.
  MRRCheck(WallPlayerSubsectorChecked(@gSweepScene\Level, 113246208,
                                      -203421696, @sub) And
           MapLevelGetSubsectorSector(@gSweepScene\Level, sub) = 1,
           "repro1 fixed point maps to E1M1 leaf sector 1")
  MRRCheck(MRRFillPattern(@gSweepScene\Frame), "repro1 pattern target installed")
  MRRCheck(WallViewSetFixed(@gSweepScene\View, 113246208, -203421696, 0, -983040),
           "repro1 fixed view set")
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked)
  MRRCheck(ok = #False, "repro1 grazing signed-angle input rejected")
  MRRCheck(MRRPatternIntact(@gSweepScene\Frame) And gSweepScene\Result\Ready = 0,
           "repro1 target unchanged and no ready result")
  MRRCheck(FindString(PlaneRenderLastError(), "angleb sine failed") > 0 And
           FindString(PlaneRenderLastError(), "80000000") > 0,
           "repro1 diagnostic names angleb raw $80000000")
  PrintN("    REPRO1 map=E1M1 fx=113246208 fy=-203421696 z=-983040 heading=$0 leaf=" +
         Str(sub) + " sector=1 error=" + PlaneRenderLastError())
  ; Repro 2: fx=100795385 fy=-218234766 z=-2555904 heading $60000000.
  MRRCheck(WallPlayerSubsectorChecked(@gSweepScene\Level, 100795385,
                                      -218234766, @sub) And
           MapLevelGetSubsectorSector(@gSweepScene\Level, sub) = 0,
           "repro2 fixed point maps to E1M1 leaf sector 0")
  MRRCheck(MRRFillPattern(@gSweepScene\Frame), "repro2 pattern target installed")
  MRRCheck(WallViewSetFixed(@gSweepScene\View, 100795385, -218234766, $60000000,
                            -2555904), "repro2 fixed view set")
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked)
  MRRCheck(ok = #False, "repro2 grazing signed-angle input rejected")
  MRRCheck(MRRPatternIntact(@gSweepScene\Frame) And gSweepScene\Result\Ready = 0,
           "repro2 target unchanged and no ready result")
  MRRCheck(FindString(PlaneRenderLastError(), "angleb sine failed") > 0 And
           FindString(PlaneRenderLastError(), "FFFE0000") > 0,
           "repro2 diagnostic names angleb raw $FFFE0000")
  PrintN("    REPRO2 map=E1M1 fx=100795385 fy=-218234766 z=-2555904 heading=$60000000 leaf=" +
         Str(sub) + " sector=0 error=" + PlaneRenderLastError())
  MRRCheck(CameraSweepSelectMap(@gSweepScene\Level, startX, startY, @selB) And
           selB\Count = selA\Count And selB\X0 = selA\X0 And
           selB\Y0 = selA\Y0 And selB\FixedX0 = selA\FixedX0 And
           selB\FixedY0 = selA\FixedY0,
           "selection tuple unchanged after failed renders")
  ; Valid recovery using selected interior tuple, repeat deterministic.
  MRRCheck(WallViewSetFixed(@gSweepScene\View, selA\FixedX0, selA\FixedY0, 0,
                            selA\Z0), "selected interior recovery view set")
  PlaneRenderResultReset(@gSweepScene\Result)
  MRRCheck(PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                            @gSweepScene\Projection, @gSweepScene\Flats,
                            @gSweepScene\Textures, @gSweepScene\Colormap,
                            @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                            @gSweepScene\Sky, @gSweepScene\Masked),
           "selected interior tuple renders successfully after repro")
  hashA = gSweepScene\Result\Hash
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
           "recovery result invariants exact")
  PlaneRenderResultReset(@gSweepScene\Result)
  MRRCheck(PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                            @gSweepScene\Projection, @gSweepScene\Flats,
                            @gSweepScene\Textures, @gSweepScene\Colormap,
                            @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                            @gSweepScene\Sky, @gSweepScene\Masked),
           "selected interior tuple repeat renders")
  hashB = gSweepScene\Result\Hash
  MRRCheck(hashB = hashA, "recovery deterministic hash")
  MRRCheck(CameraSweepSelectMap(@gSweepScene\Level, startX, startY, @selB) And
           selB\X0 = selA\X0 And selB\Y0 = selA\Y0,
           "selection remains identical after success")
  PrintN("    selected E1M1 slot0=(" + Str(selA\X0) + "," + Str(selA\Y0) +
         ") recovery hash=$" + SweepHex64(hashA))
EndProcedure

; ---------------------------------------------------------------------------
; MRR03 raw replay helpers and fuzz continuity
; ---------------------------------------------------------------------------
Procedure.q MRRWrap32(Value.q)
  Protected low.q = Value & $FFFFFFFF
  If low >= $80000000
    low = low - $100000000
  EndIf
  ProcedureReturn low
EndProcedure

Procedure.l MRRAddLow(A.l, B.l)
  ProcedureReturn MRRWrap32(Int(A) + Int(B))
EndProcedure

Procedure.l MRRSubLow(A.l, B.l)
  ProcedureReturn MRRWrap32(Int(A) - Int(B))
EndProcedure

Procedure.l MRRFixedMul(A.l, B.l)
  Protected product.q = Int(A) * Int(B)
  ProcedureReturn MRRWrap32(product >> #FRACBITS)
EndProcedure

Procedure.l MRRReadI16(*Raw.Byte, Offset.i)
  Protected unsigned.q = EndianReadU16LE(*Raw, Offset)
  If unsigned >= 32768
    ProcedureReturn unsigned - 65536
  EndIf
  ProcedureReturn unsigned
EndProcedure

Procedure.i MRRClassifyColumn(*Catalog.TextureCatalog, TextureIndex.l, Wrapped.l,
                             *PatchLump.Long, *LocalColumn.Long,
                             *PatchWidth.Long)
  Protected width.l = 0
  Protected height.l = 0
  Protected masked.l = 0
  Protected columnDirectory.l = 0
  Protected patchCount.l = 0
  Protected sourceKind.l = 0
  Protected patchIndex.i
  Protected originX.l = 0
  Protected originY.l = 0
  Protected pnameIndex.l = 0
  Protected stepDir.l = 0
  Protected colorMap.l = 0
  Protected resolved.l
  Protected lumpSize.q
  Protected patchW.l
  Protected *head.Byte = 0
  Protected coverCount.l = 0
  Protected coverOrigin.l = 0
  Protected coverWidth.l = 0
  Protected coverLump.l = -1

  If TextureCatalogGetProperties(*Catalog, TextureIndex, @width, @height,
                                 @masked, @columnDirectory, @patchCount,
                                 @sourceKind) = #False
    ProcedureReturn #MRR_ColComposite
  EndIf
  If Wrapped < 0 Or Wrapped >= width
    ProcedureReturn #MRR_ColComposite
  EndIf
  For patchIndex = 0 To patchCount - 1
    If TextureCatalogGetPatch(*Catalog, TextureIndex, patchIndex,
                              @originX, @originY, @pnameIndex, @stepDir,
                              @colorMap) = #False
      ProcedureReturn #MRR_ColComposite
    EndIf
    resolved = TextureCatalogGetResolvedPatchLump(*Catalog, TextureIndex, patchIndex)
    If resolved < 0
      ProcedureReturn #MRR_ColComposite
    EndIf
    lumpSize.q = WADLumpSize(resolved)
    If lumpSize.q < 8
      ProcedureReturn #MRR_ColComposite
    EndIf
    *head = AllocateMemory(lumpSize.q)
    If *head = 0
      ProcedureReturn #MRR_ColComposite
    EndIf
    If WADReadLump(resolved, *head, lumpSize.q) = #False
      FreeMemory(*head)
      ProcedureReturn #MRR_ColComposite
    EndIf
    patchW = MRRReadI16(*head, 0)
    FreeMemory(*head)
    If patchW <= 0
      ProcedureReturn #MRR_ColComposite
    EndIf
    If Wrapped >= originX And Wrapped < originX + patchW
      coverCount + 1
      coverOrigin = originX
      coverWidth = patchW
      coverLump = resolved
    EndIf
  Next
  If coverCount <> 1 Or coverLump <= 0
    ProcedureReturn #MRR_ColComposite
  EndIf
  *PatchLump\l = coverLump
  *LocalColumn\l = Wrapped - coverOrigin
  *PatchWidth\l = coverWidth
  ProcedureReturn #MRR_ColDirect
EndProcedure

Procedure.i MRRCountClamps(*Record.MaskedProbeRecord,
                          *Column.MaskedProbeColumn, X.l,
                          *Catalog.TextureCatalog, *ClampRows.Long)
  Protected wrapped.l
  Protected scale.l
  Protected patchLump.l = 0
  Protected localColumn.l = 0
  Protected patchWidth.l = 0
  Protected *patch.Byte = 0
  Protected lumpSize.q
  Protected columnOffset.l
  Protected cursor.q
  Protected topDelta.l
  Protected length.l
  Protected payload.q
  Protected sprTopScreen.l
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected iScaleValue.l
  Protected iscale.q
  Protected frac.l
  Protected row.l
  Protected sample.l
  Protected clamps.l = 0

  wrapped = *Column\RawColumn & *Record\WidthMask
  If MRRClassifyColumn(*Catalog, *Record\CatalogIndex, wrapped, @patchLump,
                       @localColumn, @patchWidth) <> #MRR_ColDirect
    ProcedureReturn 0
  EndIf
  scale = MRRAddLow(*Record\Scale1,
                   MRRWrap32(Int(X - *Record\FirstX) * Int(*Record\ScaleStep)))
  If scale < 2
    ProcedureReturn 0
  EndIf
  iscale.q = $FFFFFFFF / Int(scale)
  If iscale.q <= 0 Or iscale.q > $7FFFFFFF
    ProcedureReturn 0
  EndIf
  iScaleValue = iscale.q
  lumpSize.q = WADLumpSize(patchLump)
  *patch = AllocateMemory(lumpSize.q)
  If *patch = 0
    ProcedureReturn 0
  EndIf
  If WADReadLump(patchLump, *patch, lumpSize.q) = #False
    FreeMemory(*patch)
    ProcedureReturn 0
  EndIf
  columnOffset = EndianReadI32LE(*patch, 8 + localColumn * 4)
  sprTopScreen = MRRSubLow(#PROJ_CENTERYFIXED,
                           MRRFixedMul(*Record\TextureMid, scale))
  cursor.q = columnOffset
  While cursor.q < lumpSize.q
    topDelta = PeekA(*patch + cursor.q)
    If topDelta = $FF
      Break
    EndIf
    length = PeekA(*patch + cursor.q + 1)
    payload.q = cursor.q + 3
    If length > 0
      postTop = MRRAddLow(sprTopScreen, MRRWrap32(Int(scale) * Int(topDelta)))
      postBottom = MRRAddLow(postTop, MRRWrap32(Int(scale) * Int(length)))
      yl = MRRAddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
      yh = MRRSubLow(postBottom, 1) >> #FRACBITS
      If yh >= *Column\BottomClip
        yh = *Column\BottomClip - 1
      EndIf
      If yl <= *Column\TopClip
        yl = *Column\TopClip + 1
      EndIf
      If yl < 0 : yl = 0 : EndIf
      If yh > 199 : yh = 199 : EndIf
      If yl <= yh
        dcTextureMid = MRRSubLow(*Record\TextureMid,
                                 MRRWrap32(Int(topDelta) << #FRACBITS))
        frac = MRRAddLow(dcTextureMid,
                         MRRWrap32(Int(yl - #PROJ_CENTERY) * iScaleValue))
        For row = yl To yh
          sample = (frac >> #FRACBITS) & 127
          If sample >= length
            clamps + 1
          EndIf
          frac = MRRAddLow(frac, iScaleValue)
        Next
      EndIf
    EndIf
    cursor.q = payload.q + Int(length) + 1
  Wend
  FreeMemory(*patch)
  *ClampRows\l = clamps
  ProcedureReturn clamps
EndProcedure

Procedure.i MRRCountIndependentClamps(*Probe.MaskedRenderProbe,
                                     *Catalog.TextureCatalog,
                                     *ClampRows.Long)
  Protected record.MaskedProbeRecord
  Protected column.MaskedProbeColumn
  Protected recordIndex.l
  Protected columnIndex.l
  Protected x.l
  Protected total.l = 0

  For recordIndex = 0 To *Probe\RecordCount - 1
    If MaskedRenderProbeGetRecord(*Probe, recordIndex, @record) = #False
      ProcedureReturn #False
    EndIf
    For columnIndex = 0 To record\ColumnCount - 1
      If MaskedRenderProbeGetColumn(*Probe, record\ColumnOffset + columnIndex,
                                    @column) = #False
        ProcedureReturn #False
      EndIf
      x = record\FirstX + columnIndex
      total + MRRCountClamps(@record, @column, x, *Catalog, @x)
    Next
  Next
  *ClampRows\l = total
  ProcedureReturn #True
EndProcedure

Procedure.i MRRCheckE1M6View(Heading.q, ExpectedBaseHash.q,
                             ExpectedFinalHash.q, ExpectedRecords.l,
                             ExpectedCells.l, ExpectedWrites.l,
                             ExpectedClamps.l)
  Protected probe.MaskedRenderProbe
  Protected record.MaskedProbeRecord
  Protected column.MaskedProbeColumn
  Protected clampRows.l = 0
  Protected i.l
  Protected rec.MaskedOutOfPostSample
  Protected ok.i

  If SweepLoadMap(@gSweepScene, "E1M6", Heading) = #False
    ProcedureReturn #False
  EndIf
  FillMemory(@probe, Int(SizeOf(MaskedRenderProbe)), 0)
  If MaskedRenderProbeInit(@probe) = #False
    ProcedureReturn #False
  EndIf
  gSweepScene\Masked\Probe = @probe
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked)
  If ok = #False
    PrintN("    E1M6 render error: " + PlaneRenderLastError())
    gSweepScene\Masked\Probe = 0
    MaskedRenderProbeRelease(@probe)
    ProcedureReturn #False
  EndIf
  MRRCheck(gSweepScene\Result\MaskedBaseHash = ExpectedBaseHash,
           "E1M6 h=$" + SweepHex64(Heading) + " base hash matches replay")
  MRRCheck(gSweepScene\Result\MaskedFinalHash = ExpectedFinalHash,
           "E1M6 h=$" + SweepHex64(Heading) + " final hash matches replay")
  MRRCheck(gSweepScene\Result\DrawSegMaskedRecords = ExpectedRecords And
           gSweepScene\Result\DrawSegMaskedCells = ExpectedCells And
           gSweepScene\Result\MaskedWrites = ExpectedWrites,
           "E1M6 records/cells/writes match replay")
  MRRCheck(gSweepScene\Result\MaskedOutOfPostSamples = ExpectedClamps And
           gSweepScene\Result\DrawSegPendingColumns = 0 And
           gSweepScene\Result\MaskedOutsideOverlayDiff = 0,
           "E1M6 clamp count/pending/outside contract matches")
  MRRCheck(MRRCountIndependentClamps(@probe, @gSweepScene\Textures, @clampRows),
           "E1M6 independent raw PATCH clamp replay ran")
  MRRCheck(clampRows = ExpectedClamps,
           "E1M6 independent raw clamp rows equal production tally")
  For i = 0 To gSweepScene\Result\MaskedOutOfPostRecordCount - 1
    rec = gSweepScene\Result\MaskedOutOfPostRecords[i]
    MRRCheck(((rec\Frac >> 16) & 127) = rec\Row128 Or
             rec\Frac = 0, "E1M6 record " + Str(i) + " row128 arithmetic matches")
    MRRCheck(rec\Row128 >= rec\Length And rec\Sample = rec\Length - 1,
             "E1M6 record " + Str(i) + " sample clamps to payload last byte")
    MRRCheck(PeekA(gSweepScene\Frame\Pixels + rec\Y * 320 + rec\X) = rec\MappedByte,
             "E1M6 record " + Str(i) + " final frame pixel equals mapped byte")
  Next
  gSweepScene\Masked\Probe = 0
  MaskedRenderProbeRelease(@probe)
  ProcedureReturn #True
EndProcedure

Procedure.i MRRRawPatchPostInfo(*Lump.Byte, LumpSize.q, Width.l,
                                TargetColumn.l, TargetPost.l,
                                *RawPayload.Long, *RawTopDelta.Long,
                                *RawLength.Long, *CacheDataOffset.Long)
  Protected col.l
  Protected cursor.q
  Protected payload.q
  Protected topDelta.l
  Protected length.l
  Protected postIndex.l
  Protected cacheData.l = 0
  Protected found.i = #False
  Protected colOffset.q

  If *Lump = 0 Or LumpSize < 8 Or Width <= 0 Or TargetColumn < 0 Or
     TargetColumn >= Width
    ProcedureReturn #False
  EndIf
  For col = 0 To Width - 1
    colOffset.q = EndianReadU32LE(*Lump, 8 + col * 4)
    If colOffset.q < 8 + Width * 4 Or colOffset.q >= LumpSize
      ProcedureReturn #False
    EndIf
    cursor.q = colOffset.q
    postIndex = 0
    While cursor.q < LumpSize
      topDelta = PeekA(*Lump + cursor.q)
      If topDelta = $FF
        Break
      EndIf
      length = PeekA(*Lump + cursor.q + 1)
      payload.q = cursor.q + 3
      If payload.q + length + 1 > LumpSize
        ProcedureReturn #False
      EndIf
      If col = TargetColumn And postIndex = TargetPost
        *RawPayload\l = Int(payload.q)
        *RawTopDelta\l = topDelta
        *RawLength\l = length
        *CacheDataOffset\l = cacheData
        found = #True
      EndIf
      cacheData + length
      postIndex + 1
      cursor.q = payload.q + length + 1
    Wend
  Next
  ProcedureReturn found
EndProcedure

Procedure.i MRRVerifySpriteOutOfPost(Heading.q, ExpectedSamples.l)
  Protected i.l
  Protected rec.SpriteOutOfPostSample
  Protected lumpSize.q
  Protected *lump.Byte
  Protected width.l = 0
  Protected height.l = 0
  Protected topDelta.l = 0
  Protected length.l = 0
  Protected cacheDataOff.l = 0
  Protected rawPayload.l = 0
  Protected ok.i
  Protected allOk.i = 1
  Protected *cmRaw.Byte
  Protected cmSize.q

  If SweepLoadMap(@gSweepScene, "E3M6", Heading) = #False
    ProcedureReturn #False
  EndIf
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig)
  If ok = #False
    PrintN("    E3M6 sprite render error: " + PlaneRenderLastError())
    ProcedureReturn #False
  EndIf
  MRRCheck(gSweepScene\Result\SpriteOutOfPostSamples = ExpectedSamples And
           gSweepScene\Result\SpriteOutOfPostRecordCount = ExpectedSamples And
           gSweepScene\Result\SpriteOutsideDiff = 0 And
           gSweepScene\Result\SpriteMaskErrors = 0 And
           gSweepScene\Result\DrawSegPendingColumns = 0,
           "E3M6 h=$" + SweepHex64(Heading) + " sprite out-of-post/clamp/pending exact")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
           "E3M6 sprite frame invariants exact")
  Protected cmLump.l = WADFindLump("COLORMAP")
  cmSize.q = WADLumpSize(cmLump)
  *cmRaw = AllocateMemory(cmSize.q)
  If *cmRaw <> 0 And WADReadLump(cmLump, *cmRaw, cmSize.q) = #False
    FreeMemory(*cmRaw)
    *cmRaw = 0
  EndIf
  For i = 0 To gSweepScene\Result\SpriteOutOfPostRecordCount - 1
    rec = gSweepScene\Result\SpriteOutOfPostRecords[i]
    lumpSize.q = WADLumpSize(rec\PatchWadIndex)
    If lumpSize.q < 8
      allOk = 0
      Continue
    EndIf
    *lump = AllocateMemory(lumpSize.q)
    If *lump = 0 Or WADReadLump(rec\PatchWadIndex, *lump, lumpSize.q) = #False
      If *lump <> 0 : FreeMemory(*lump) : EndIf
      allOk = 0
      Continue
    EndIf
    width = EndianReadU16LE(*lump, 0)
    height = EndianReadU16LE(*lump, 2)
    If width <> rec\Width Or height <> rec\Height
      allOk = 0
    EndIf
    If MRRRawPatchPostInfo(*lump, lumpSize.q, rec\Width, rec\TextureColumn,
                           rec\PostIndex, @rawPayload, @topDelta, @length,
                           @cacheDataOff) = #False
      allOk = 0
    EndIf
    If topDelta <> rec\TopDelta Or length <> rec\Length Or
       cacheDataOff <> rec\DataOffset
      allOk = 0
    EndIf
    If rawPayload + rec\Sample >= lumpSize.q Or
       PeekA(*lump + rawPayload + rec\Sample) <> rec\SourceByte
      allOk = 0
    EndIf
    If rec\Row128 >= rec\Length And rec\Sample = rec\Length - 1 And
       ((rec\RowFrac >> 16) & 127) = rec\Row128 And
       (rec\RowFrac >> 16) = rec\SourceFrac
      ; arithmetic exact
    Else
      allOk = 0
    EndIf
    If *cmRaw <> 0
      If rec\MapIndex * 256 + rec\SourceByte >= cmSize.q Or
         PeekA(*cmRaw + rec\MapIndex * 256 + rec\SourceByte) <> rec\MappedByte
        allOk = 0
      EndIf
    Else
      allOk = 0
    EndIf
    If rec\X < 0 Or rec\X > 319 Or rec\Y < 0 Or rec\Y > 199 Or
       PeekA(gSweepScene\Frame\Pixels + rec\Y * 320 + rec\X) <> rec\MappedByte
      allOk = 0
    EndIf
    PrintN("    E3M6 SPR x=" + Str(rec\X) + " y=" + Str(rec\Y) +
           " patch=" + Str(rec\PatchWadIndex) + " col=" + Str(rec\TextureColumn) +
           " post=" + Str(rec\PostIndex) + " len=" + Str(rec\Length) +
           " row128=" + Str(rec\Row128) + " sample=" + Str(rec\Sample) +
           " src=" + Str(rec\SourceByte) + " mapIdx=" + Str(rec\MapIndex) +
           " mapped=" + Str(rec\MappedByte))
    FreeMemory(*lump)
  Next
  MRRCheck(allOk <> 0, "E3M6 every sprite sample independently matches raw PATCH/COLORMAP/frame")
  If *cmRaw <> 0
    FreeMemory(*cmRaw)
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure MRR03()
  Protected *cmRaw.Byte = 0
  Protected i.l
  Protected heading.q
  Protected ok.i
  Protected probe.SpriteFuzzProbe
  Protected legacyHash.q = 0
  Protected baseHash.q = 0
  Protected finalHash.q = 0
  Protected *work.Byte = AllocateMemory(#MRR_Pixels)
  Protected expectedOffset.l
  Protected neighborIdx.l
  Protected neighborByte.l
  Protected writtenByte.l
  Protected phaseCheck.l
  Protected probeOK.i = 1
  Protected Dim offsets.l(49)
  Protected idx.l

  MRRBegin("MRR03", "Exact E1M6/E3M6 out-of-post raw replay and E1M5 fuzz continuity")
  MRRCheck(MRRCheckE1M6View(0, $B9CD83CE5B6ECDEA, $78E1CD73E03B2045,
                            1, 18, 495, 0),
           "E1M6 h0 replay 0 clamps matches raw PATCH count")
  MRRCheck(MRRCheckE1M6View($40000000, $91E87EFAAA57F8EB, $023A6F51F79CE722,
                            3, 91, 2668, 40),
           "E1M6 h=$40000000 replay 40 clamps matches raw PATCH count")
  MRRCheck(MRRVerifySpriteOutOfPost($40000000, 2),
           "E3M6 h=$40000000 two raw sprite samples replayed")
  ; E1M5 fuzz continuity: independent ordered replay of first 256 PSprite writes.
  MRRCheck(*work <> 0, "fuzz replay work buffer allocated")
  MRRCheck(SweepLoadMap(@gSweepScene, "E1M5", $20000000), "E1M5 fuzz map loaded")
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig)
  MRRCheck(ok <> 0, "E1M5 legacy world/sprite fuzz base renders")
  legacyHash = gSweepScene\Result\Hash
  CopyMemory(gSweepScene\Frame\Pixels, *work, #MRR_Pixels)
  MRRCheck(PlaneRenderGetSpriteStats(@gSweepScene\Result, @gMRRSpriteStats) And
           gMRRSpriteStats\FuzzPixels = 11,
           "E1M5 world Spectre fuzz has 11 writes")
  offsets(0)=320 : offsets(1)=-320 : offsets(2)=320 : offsets(3)=-320
  offsets(4)=320 : offsets(5)=320 : offsets(6)=-320 : offsets(7)=320
  offsets(8)=320 : offsets(9)=-320 : offsets(10)=320 : offsets(11)=320
  offsets(12)=320 : offsets(13)=-320 : offsets(14)=320 : offsets(15)=320
  offsets(16)=320 : offsets(17)=-320 : offsets(18)=-320 : offsets(19)=-320
  offsets(20)=-320 : offsets(21)=320 : offsets(22)=-320 : offsets(23)=-320
  offsets(24)=320 : offsets(25)=320 : offsets(26)=320 : offsets(27)=320
  offsets(28)=-320 : offsets(29)=320 : offsets(30)=-320 : offsets(31)=320
  offsets(32)=320 : offsets(33)=-320 : offsets(34)=-320 : offsets(35)=320
  offsets(36)=320 : offsets(37)=-320 : offsets(38)=-320 : offsets(39)=-320
  offsets(40)=-320 : offsets(41)=320 : offsets(42)=320 : offsets(43)=320
  offsets(44)=320 : offsets(45)=-320 : offsets(46)=320 : offsets(47)=320
  offsets(48)=-320 : offsets(49)=320
  Protected cmLump.l = WADFindLump("COLORMAP")
  Protected cmSize.q = WADLumpSize(cmLump)
  *cmRaw = AllocateMemory(cmSize.q)
  MRRCheck(*cmRaw <> 0 And WADReadLump(cmLump, *cmRaw, cmSize.q) <> 0,
           "raw owner COLORMAP loaded for fuzz oracle")
  MRRCheck(PSpriteConfigInit(@gMRRPSprite, 1, 0, @gSweepScene\Sprites) And
           PSpriteConfigSetDiagnostics(@gMRRPSprite, 0, 0, 0, 0, 0, 0, 129),
           "E1M5 pistol invisibility diagnostic config built")
  SpriteFuzzProbeInit(@probe)
  gMRRPSprite\FuzzProbe = @probe
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig, @gMRRPSprite)
  MRRCheck(ok <> 0, "E1M5 full fuzz/PSprite render succeeds")
  MRRCheck(PlaneRenderGetPSpriteStats(@gSweepScene\Result, @gMRRPSpriteStats) And
           PlaneRenderGetSpriteStats(@gSweepScene\Result, @gMRRSpriteStats),
           "E1M5 full stats readable")
  finalHash = gSweepScene\Result\Hash
  MRRCheck(gMRRSpriteStats\FuzzPixels = 11 And
           gMRRPSpriteStats\WeaponFuzz = 2037 And
           gMRRPSpriteStats\FuzzStart = 11 And
           gMRRPSpriteStats\FuzzEnd = 48,
           "E1M5 world fuzz 11, PSprite phase 11->48 with 2037 writes")
  MRRCheck(gMRRPSpriteStats\BaseHash = legacyHash,
           "E1M5 PSprite base hash equals legacy sprite/masked base")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
           "E1M5 full result invariants exact")
  MRRCheck(probe\Count = 256, "ordered fuzz probe captured bounded 256 region")
  For i = 0 To probe\Count - 1
    phaseCheck = (11 + i) % 50
    expectedOffset = offsets(phaseCheck)
    neighborIdx = probe\Entries[i]\Y * 320 + probe\Entries[i]\X + expectedOffset
    If neighborIdx < 0 Or neighborIdx >= #MRR_Pixels
      probeOK = 0
      Continue
    EndIf
    neighborByte = PeekA(*work + neighborIdx)
    writtenByte = PeekA(*cmRaw + 6 * 256 + neighborByte)
    If probe\Entries[i]\Phase <> phaseCheck Or
       probe\Entries[i]\NeighborOffset <> expectedOffset Or
       probe\Entries[i]\NeighborByte <> neighborByte Or
       probe\Entries[i]\WrittenByte <> writtenByte
      probeOK = 0
    EndIf
    PokeA(*work + probe\Entries[i]\Y * 320 + probe\Entries[i]\X, writtenByte)
  Next
  MRRCheck(probeOK <> 0, "ordered first-256 PSprite fuzz region equals independent replay")
  MRRCheck(probe\Entries[0]\Phase = 11 And probe\Entries[1]\Phase = 12 And
           probe\Entries[2]\Phase = 13,
           "fuzz ordered write sequence starts with world-phase continuation")
  PrintN("    E1M5 legacy hash=$" + SweepHex64(legacyHash) +
         " final hash=$" + SweepHex64(finalHash) +
         " fuzz_probe=" + Str(probe\Count) + " fuzz_end=" + Str(gMRRPSpriteStats\FuzzEnd))
  FreeMemory(*cmRaw)
  FreeMemory(*work)
EndProcedure

; ---------------------------------------------------------------------------
; MRR04 - representative owner scenes and animation mapping
; ---------------------------------------------------------------------------
Procedure.i MRRRenderFullMap(MapName.s, Heading.q, Time.l, Flash.i,
                             AnimEnabled.i, *OutHash.Quad)
  Protected animCfg.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected *animPtr.PicAnimFrame = 0
  Protected ok.i
  If SweepLoadMap(@gSweepScene, MapName, Heading) = #False
    ProcedureReturn #False
  EndIf
  If AnimEnabled <> 0
    If PicAnimConfigInit(@animCfg, #True, Time) = #False Or
       PicAnimFrameBuild(@animFrame, @animCfg, @gSweepScene\Textures,
                         @gSweepScene\Flats) = #False
      PicAnimFrameReset(@animFrame)
      ProcedureReturn #False
    EndIf
    *animPtr = @animFrame
  EndIf
  If PSpriteConfigInit(@gMRRPSprite, 1, Flash, @gSweepScene\Sprites) = #False
    PicAnimFrameReset(@animFrame)
    ProcedureReturn #False
  EndIf
  FrameBufferClear(@gSweepScene\Frame, 0)
  PlaneRenderResultReset(@gSweepScene\Result)
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig, @gMRRPSprite, *animPtr)
  If ok = #False
    PicAnimFrameReset(@animFrame)
    ProcedureReturn #False
  EndIf
  *OutHash\q = gSweepScene\Result\Hash
  PicAnimFrameReset(@animFrame)
  ProcedureReturn #True
EndProcedure

Procedure MRR04()
  Protected Dim mapNames.s(4)
  Protected mapIndex.l
  Protected hashT0.q = 0
  Protected hashT8.q = 0
  Protected hashRepeat.q = 0
  Protected hashIdentity.q = 0
  Protected *copyT0.Byte = AllocateMemory(#MRR_Pixels)
  Protected animCfg.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected rawIndex.l
  Protected effIdx.l
  Protected effIdx8.l
  Protected nameRaw.s
  Protected nameEff0.s
  Protected nameEff8.s

  MRRBegin("MRR04", "Representative E1M1/E1M2/E4M1/E1M6/E3M6 full owner scenes")
  MRRCheck(*copyT0 <> 0, "scene capture buffer allocated")
  mapNames(0) = "E1M1" : mapNames(1) = "E1M2" : mapNames(2) = "E4M1"
  mapNames(3) = "E1M6" : mapNames(4) = "E3M6"
  For mapIndex = 0 To 4
    MRRCheck(MRRRenderFullMap(mapNames(mapIndex), 0, 0, 0, #True, @hashT0),
             mapNames(mapIndex) + " t0 full pipeline renders")
    MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
             mapNames(mapIndex) + " t0 full invariants exact")
    MRRCheck(gSweepScene\Result\AnimEnabled = 1 And
             gSweepScene\Result\AnimLevelTime = 0,
             mapNames(mapIndex) + " t0 publishes animation t=0")
    MRRCheck(gSweepScene\Result\DrawSegPendingColumns = 0 And
             gSweepScene\Result\PSpriteWeaponWrites > 0 And
             gSweepScene\Result\PSpriteOutsideDiff = 0 And
             gSweepScene\Result\SpriteOutsideDiff = 0,
             mapNames(mapIndex) + " t0 masked/sprite/PSprite contracts exact")
    CopyMemory(gSweepScene\Frame\Pixels, *copyT0, #MRR_Pixels)
    MRRCheck(MRRRenderFullMap(mapNames(mapIndex), 0, 0, 0, #True, @hashRepeat),
             mapNames(mapIndex) + " t0 repeat renders")
    MRRCheck(hashRepeat = hashT0 And MRRBytesEqual(*copyT0, gSweepScene\Frame\Pixels),
             mapNames(mapIndex) + " t0 repeat all 64000 bytes identical")
    MRRCheck(MRRRenderFullMap(mapNames(mapIndex), 0, 8, 0, #True, @hashT8),
             mapNames(mapIndex) + " t8 full pipeline renders")
    MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame) And
             gSweepScene\Result\AnimEnabled = 1 And
             gSweepScene\Result\AnimLevelTime = 8,
             mapNames(mapIndex) + " t8 invariants/animation time exact")
    MRRCheck(MRRRenderFullMap(mapNames(mapIndex), 0, 0, 1, #False, @hashIdentity),
             mapNames(mapIndex) + " identity weapon+flash renders")
    MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame) And
             gSweepScene\Result\AnimEnabled = 0 And
             gSweepScene\Result\PSpriteFlashWrites > 0,
             mapNames(mapIndex) + " identity flash invariants exact")
    PrintN("    " + mapNames(mapIndex) + " t0=$" + SweepHex64(hashT0) +
           " t8=$" + SweepHex64(hashT8) + " identity_flash=$" + SweepHex64(hashIdentity) +
           " translated_flat_px=" + Str(gSweepScene\Result\AnimTranslatedFlatPixels) +
           " translated_mid=" + Str(gSweepScene\Result\AnimTranslatedMiddle) +
           " (observed NOT LOCKED)")
  Next
  ; E3M6 heading 0 animation material mapping check (observed NOT LOCKED).
  MRRCheck(SweepLoadMap(@gSweepScene, "E3M6", 0), "E3M6 loaded for animation mapping")
  rawIndex = FlatCatalogFindName(@gSweepScene\Flats, "LAVA4")
  MRRCheck(rawIndex >= 0, "E3M6 raw LAVA4 flat present")
  MRRCheck(PicAnimConfigInit(@animCfg, #True, 0) And
           PicAnimFrameBuild(@animFrame, @animCfg, @gSweepScene\Textures,
                             @gSweepScene\Flats) And
           PicAnimFlatIndex(@animFrame, rawIndex, @effIdx),
           "E3M6 t0 animation mapping resolves LAVA4")
  nameRaw = FlatCatalogDisplayName(@gSweepScene\Flats, rawIndex)
  nameEff0 = FlatCatalogDisplayName(@gSweepScene\Flats, effIdx)
  PicAnimFrameReset(@animFrame)
  MRRCheck(PicAnimConfigInit(@animCfg, #True, 8) And
           PicAnimFrameBuild(@animFrame, @animCfg, @gSweepScene\Textures,
                             @gSweepScene\Flats) And
           PicAnimFlatIndex(@animFrame, rawIndex, @effIdx8),
           "E3M6 t8 animation mapping resolves LAVA4")
  nameEff8 = FlatCatalogDisplayName(@gSweepScene\Flats, effIdx8)
  MRRCheck(nameRaw = "LAVA4" And nameEff0 = "LAVA1" And nameEff8 = "LAVA2",
           "E3M6 LAVA4 maps LAVA1 at t0 and LAVA2 at t8 independently")
  PrintN("    E3M6 raw=" + Str(rawIndex) + " (" + nameRaw + ") t0=" +
         Str(effIdx) + " (" + nameEff0 + ") t8=" + Str(effIdx8) + " (" + nameEff8 + ")")
  PicAnimFrameReset(@animFrame)
  FreeMemory(*copyT0)
EndProcedure

; ---------------------------------------------------------------------------
; MRR05 - owner lifecycle, 100-frame stress, rollback and reload
; ---------------------------------------------------------------------------
Procedure MRR05()
  Protected Dim mapNames.s(3)
  Protected *stateBytes.Byte = AllocateMemory(16 * #MRR_Pixels)
  Protected Dim stateHash.q(15)
  Protected stateIndex.l
  Protected mapIndex.l
  Protected timeIndex.l
  Protected flashIndex.l
  Protected i.l
  Protected hash.q = 0
  Protected ok.i
  Protected errors.l = 0
  Protected *prev.Byte = AllocateMemory(#MRR_Pixels)
  Protected *work.Byte = AllocateMemory(#MRR_Pixels)
  Protected animCfg.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected allocBaseline.l = 0

  MRRBegin("MRR05", "Owner lifecycle: 100 alternating frames, rollback and reload")
  MRRCheck(*stateBytes <> 0 And *prev <> 0 And *work <> 0,
           "stress/rollback buffers allocated")
  mapNames(0) = "E1M1" : mapNames(1) = "E1M6"
  mapNames(2) = "E3M6" : mapNames(3) = "E4M1"
  For i = 0 To 99
    mapIndex = i % 4
    timeIndex = (i / 4) % 2
    flashIndex = (i / 8) % 2
    stateIndex = mapIndex * 4 + timeIndex * 2 + flashIndex
    ok = MRRRenderFullMap(mapNames(mapIndex), 0, timeIndex * 8, flashIndex,
                          #True, @hash)
    If ok = 0 Or gSweepScene\Result\Ready = 0 Or
       MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame) = #False Or
       gSweepScene\Result\AnimLevelTime <> timeIndex * 8 Or
       gSweepScene\Result\PSpriteWeaponWrites <= 0 Or
       (flashIndex <> 0 And gSweepScene\Result\PSpriteFlashWrites <= 0)
      errors + 1
    EndIf
    If i = 0
      allocBaseline = gSweepScene\Result\Allocations
      MRRCheck(allocBaseline > 0 And allocBaseline < 1000000,
               "owner full-pipeline allocation count bounded")
    EndIf
    If i < 16
      stateHash(stateIndex) = hash
      CopyMemory(gSweepScene\Frame\Pixels,
                 *stateBytes + stateIndex * #MRR_Pixels, #MRR_Pixels)
    Else
      If hash <> stateHash(stateIndex) Or
         MRRBytesEqual(*stateBytes + stateIndex * #MRR_Pixels,
                       gSweepScene\Frame\Pixels) = #False
        errors + 1
      EndIf
    EndIf
  Next
  MRRCheck(errors = 0, "100 warm owner frames alternating 4 maps/time/flash deterministic")
  PrintN("    owner stress allocations=" + Str(allocBaseline) +
         " states=16 frames=100")
  ; Failure rollback against valid previous ready target + sentinel pattern.
  MRRCheck(MRRRenderFullMap("E1M1", 0, 0, 0, #True, @hashA),
           "baseline E1M1 full frame renders for rollback")
  CopyMemory(gSweepScene\Frame\Pixels, *prev, #MRR_Pixels)
  For i = 1 To 9
    Select i % 3
      Case 0
        gSweepScene\Masked\TestFailureStage = 1
        gSweepScene\SpriteConfig\TestFailureStage = 0
        gMRRPSprite\TestFailureStage = 0
        ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                              @gSweepScene\Projection, @gSweepScene\Flats,
                              @gSweepScene\Textures, @gSweepScene\Colormap,
                              @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                              @gSweepScene\Sky, @gSweepScene\Masked, 0, 0)
      Case 1
        gSweepScene\Masked\TestFailureStage = 0
        gSweepScene\SpriteConfig\TestFailureStage = 4
        gMRRPSprite\TestFailureStage = 0
        ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                              @gSweepScene\Projection, @gSweepScene\Flats,
                              @gSweepScene\Textures, @gSweepScene\Colormap,
                              @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                              @gSweepScene\Sky, @gSweepScene\Masked,
                              @gSweepScene\SpriteConfig, @gMRRPSprite)
      Default
        gSweepScene\Masked\TestFailureStage = 0
        gSweepScene\SpriteConfig\TestFailureStage = 0
        PSpriteConfigInit(@gMRRPSprite, 1, 1, @gSweepScene\Sprites)
        gMRRPSprite\TestFailureStage = 8
        ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                              @gSweepScene\Projection, @gSweepScene\Flats,
                              @gSweepScene\Textures, @gSweepScene\Colormap,
                              @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                              @gSweepScene\Sky, @gSweepScene\Masked,
                              @gSweepScene\SpriteConfig, @gMRRPSprite)
    EndSelect
    If ok <> 0 Or gSweepScene\Result\Ready <> 0 Or
       MRRBytesEqual(*prev, gSweepScene\Frame\Pixels) = #False
      errors + 1
    EndIf
    gSweepScene\Masked\TestFailureStage = 0
    gSweepScene\SpriteConfig\TestFailureStage = 0
    gMRRPSprite\TestFailureStage = 0
    MRRCheck(MRRRenderFullMap("E1M1", 0, 0, 0, #True, @hashB),
             "owner recovery render " + Str(i))
    If MRRBytesEqual(*prev, gSweepScene\Frame\Pixels) = #False Or hashB <> hashA
      errors + 1
    EndIf
  Next
  MRRCheck(MRRFillPattern(@gSweepScene\Frame), "owner sentinel pattern installed")
  FillMemory(@animFrame, Int(SizeOf(PicAnimFrame)), 0)
  animFrame\Magic = $12345678
  MRRCheck(PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                            @gSweepScene\Projection, @gSweepScene\Flats,
                            @gSweepScene\Textures, @gSweepScene\Colormap,
                            @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                            @gSweepScene\Sky, @gSweepScene\Masked,
                            @gSweepScene\SpriteConfig, @gMRRPSprite, @animFrame) = #False And
           MRRPatternIntact(@gSweepScene\Frame) And gSweepScene\Result\Ready = 0,
           "invalid animation snapshot fails preserving 64000 sentinel bytes")
  FillMemory(@animFrame, Int(SizeOf(PicAnimFrame)), 0)
  PicAnimFrameReset(@animFrame)
  MRRCheck(errors = 0, "owner rollback/recovery hashes/bytes exact across 9 stages")
  ; WAD close/reopen A frame hash identity.
  MRRCheck(MRRRenderFullMap("E1M1", 0, 0, 0, #True, @hashA),
           "owner A frame before reopen")
  SweepClose(@gSweepScene)
  MRRCheck(SweepOpen(@gSweepScene, ProgramParameter(0)), "owner WAD reopens")
  MRRCheck(MRRRenderFullMap("E1M1", 0, 0, 0, #True, @hashB),
           "owner A frame after reopen renders")
  MRRCheck(hashB = hashA, "owner reopen reproduces exact frame hash")
  FreeMemory(*work) : FreeMemory(*prev) : FreeMemory(*stateBytes)
EndProcedure

; ---------------------------------------------------------------------------
; MRR06 - owner headless raw capture contract
; ---------------------------------------------------------------------------
Procedure MRR06()
  Protected hash.q = 0
  Protected path.s
  Protected written.q = 0
  Protected *read.Byte = AllocateMemory(#MRR_Pixels)
  Protected file.i
  Protected readCount.i
  Protected ok.i

  MRRBegin("MRR06", "Headless raw capture contract (GUI RGB evidence external)")
  MRRCheck(*read <> 0, "capture comparison buffer allocated")
  MRRCheck(MRRRenderFullMap("E1M1", 0, 8, 0, #True, @hash),
           "E1M1 t8 frame for headless capture renders")
  MRRCheck(MRRCheckInvariants(@gSweepScene\Result, @gSweepScene\Frame),
           "capture source frame invariants exact")
  MRRCheck(gSweepScene\Result\Hash = MRRFrameHash(@gSweepScene\Frame),
           "capture source result hash equals manual FNV")
  MRRCheck(WallTexPrepareFixtureDirectory(), "ignored build capture directory ready")
  path = WallTexFixturePath("mrr06 owner frame out.bin")
  DeleteFile(path)
  MRRCheck(FrameOutputWriteExclusive(path, gSweepScene\Frame\Pixels,
                                     #MRR_Pixels, @written) And
           written = #MRR_Pixels And FileSize(path) = #MRR_Pixels,
           "owner raw frame written with exact 64000-byte size")
  file = ReadFile(#PB_Any, path)
  MRRCheck(file <> 0, "owner capture file reopens")
  If file <> 0
    readCount = ReadData(file, *read, #MRR_Pixels)
    CloseFile(file)
    MRRCheck(readCount = #MRR_Pixels And
             MRRBytesEqual(*read, gSweepScene\Frame\Pixels),
             "captured raw bytes exactly equal final indexed owner frame")
    MRRCheck(MRRFrameHashFromBytes(*read) = hash,
             "captured raw FNV equals reported indexed frame hash")
  EndIf
  MRRCheck(FrameOutputWriteExclusive(path, gSweepScene\Frame\Pixels,
                                     #MRR_Pixels, @written) = #False,
           "existing owner capture destination not overwritten")
  MRRCheck(FrameOutputWriteExclusive(WallTexFixturePath("mrr_missing\\x.bin"),
                                     gSweepScene\Frame\Pixels, #MRR_Pixels,
                                     @written) = #False,
           "missing owner capture parent rejected")
  MRRCheck(FrameOutputWriteExclusive(WallTexFixturePath("mrr_zero.bin"),
                                     gSweepScene\Frame\Pixels, 0, @written) = #False And
           FileSize(WallTexFixturePath("mrr_zero.bin")) = -1,
           "zero-byte owner capture rejected without creating file")
  DeleteFile(path)
  PrintN("    capture hash=$" + SweepHex64(hash) + " bytes=64000")
  PrintN("    GUI absolute RGB comparison is separate external evidence; not claimed by this headless executable")
  FreeMemory(*read)
EndProcedure

Procedure.q MRRFrameHashFromBytes(*Bytes.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.i
  For i = 0 To #MRR_Pixels - 1
    hash = hash ! PeekA(*Bytes + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure Main()
  OpenConsole()
  Protected path.s = ProgramParameter(0)
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s

  If path = ""
    PrintN("M4-07 owner release tests: NOT RUN (no owner IWAD path), 0 cases / 0 assertions")
    End 0
  EndIf
  beforeSize = FileSize(path)
  If beforeSize <= 0 Or SweepMd5(path) = ""
    PrintN("M4-07 owner release tests: supplied IWAD missing/unreadable")
    End 1
  EndIf
  beforeMd5 = SweepMd5(path)
  PrintN("IWAD size=" + Str(beforeSize) + " md5=" + beforeMd5)
  If beforeSize <> #MRR_KnownSize Or LCase(beforeMd5) <> #MRR_KnownMd5
    PrintN("  note: IWAD differs from the known owner fixture revision; observations are not claimed for the known fixture")
  EndIf
  If SweepOpen(@gSweepScene, path) = #False
    PrintN("M4-07 owner release tests: WAD open failed: " + WADLastError())
    End 1
  EndIf
  MRR01()
  MRR02()
  MRR03()
  MRR04()
  MRR05()
  MRR06()
  afterSize = FileSize(path)
  afterMd5 = SweepMd5(path)
  MRRCheck(afterSize = beforeSize And LCase(afterMd5) = LCase(beforeMd5),
           "owner IWAD read-only size/MD5 unchanged")
  PrintN("  final IWAD size=" + Str(afterSize) + " md5=" + afterMd5)
  SweepClose(@gSweepScene)
  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M4-07 release owner tests: cases=" + Str(gMRRCases) +
         " assertions=" + Str(gMRRAssertions) + " failures=" + Str(gMRRFailures))
  If gMRRFailures = 0 And gMRRCases = 6
    End 0
  EndIf
  End gMRRFailures + Bool(gMRRCases <> 6)
EndProcedure

Main()
