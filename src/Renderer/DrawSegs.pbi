; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-03 owned drawseg_t-equivalent frame store and openings storage, ported from
; Linux Doom 1.10 r_defs.h drawseg_t and r_segs.c R_StoreWallRange:
;
;   - one immutable record per chronological emitted WallSpan, inclusive
;     [FirstX, LastX], never per linedef/subsector;
;   - seg/linedef/selected-side identity, fixed scale1/scale2/scalestep;
;   - SIL_NONE/SIL_BOTTOM/SIL_TOP/SIL_BOTH, bsilheight/tsilheight with the
;     source MAXINT/MININT sentinels;
;   - constant screenheightarray/negonearray clips versus exact post-wall
;     ceilingclip/floorclip snapshots copied into an owned openings arena;
;   - per-column masked texturecolumn values plus a separate pending state byte
;     (0 uninitialized, 1 pending, 2 consumed);
;   - masked material cache slot, masked pegging texturemid and light row.
;
; The C records use pointers biased by -x1 and a global MAXDRAWSEGS/MAXOPENINGS
; pair. DoomPB instead stores explicit checked arena offsets and never retains a
; map/WAD/catalog/clip pointer; accessors take an absolute x and use x-FirstX.
; MAXDRAWSEGS/MAXOPENINGS overflow silently dropped walls in the source; this
; store uses explicit caps and rejects a frame transactionally.
;
; Masks/columns are reserved before the wall pass from the already prepared
; WallSpanPlan/WallTextureSpanPlan. Scale2 is stored as the endpoint; it is not
; recomputed from a truncated scalestep. A single-column span keeps scale2=scale1
; and scalestep=0 (the accepted M3-05 policy).
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_DRAWSEGS_PBI, #PB_Constant) = 0

#DOOMPB_DRAWSEGS_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "WallProject.pbi"
XIncludeFile "WallDraw.pbi"
XIncludeFile "WallTextureCache.pbi"
XIncludeFile "MaskedTextureCache.pbi"

#DRAWSEGS_Magic = $44534731
#DRAWSEGS_MaxRecords = 200000
#DRAWSEGS_MaxRecordsBytes = 67108864
#DRAWSEGS_MaxOpeningsBytes = 67108864
#DRAWSEGS_MaxPendingBytes = 67108864
#DRAWSEGS_MaxCombinedBytes = 134217728
#DRAWSEGS_SIL_NONE = 0
#DRAWSEGS_SIL_BOTTOM = 1
#DRAWSEGS_SIL_TOP = 2
#DRAWSEGS_SIL_BOTH = 3
#DRAWSEGS_ClipNone = 0
#DRAWSEGS_ClipTopConstant = 1
#DRAWSEGS_ClipBottomConstant = 2
#DRAWSEGS_ClipSnapshot = 3
#DRAWSEGS_ScreenHeight = 200
#DRAWSEGS_NoClip = -1
#DRAWSEGS_MAXINT = 2147483647
#DRAWSEGS_MININT = -2147483648
#DRAWSEGS_PendingUninitialized = 0
#DRAWSEGS_PendingColumn = 1
#DRAWSEGS_PendingConsumed = 2
#DRAWSEGS_NoSector = -1

Structure DrawSegRecord
  SpanIndex.l
  Subsector.l
  Seg.l
  Linedef.l
  Side.l
  Sidedef.l
  FrontSector.l
  BackSector.l
  FirstX.l
  LastX.l
  Scale1.l
  Scale2.l
  ScaleStep.l
  Silhouette.l
  BsilHeight.l
  TsilHeight.l
  TopClipKind.l
  TopClipOffset.l
  BottomClipKind.l
  BottomClipOffset.l
  Masked.l
  MaskedCacheSlot.l
  MaskedCatalogIndex.l
  MaskedColumnOffset.l
  MaskedPendingOffset.l
  MaskedColumnCount.l
  MaskedTextureMid.l
  LightNum.l
  MaskedWidth.l
  MaskedWidthMask.l
  MaskedHeight.l
  MaskedShortHeight.l
  CapturedColumns.l
  Complete.l
EndStructure

Structure DrawSegFrame
  Magic.l
  Ready.l
  Count.l
  Capacity.l
  *Records.DrawSegRecord
  *ClipCells.Long
  ClipCapacity.l
  ClipUsed.l
  *Pending.Byte
  PendingCapacity.l
  PendingUsed.l
  RecordBytes.q
  ClipBytes.q
  PendingBytes.q
  TotalBytes.q
  PeakBytes.q
  Allocations.l
  MaskedRecords.l
  MaskedCells.l
  CapturedColumns.l
  ConsumedColumns.l
  PendingColumns.l
  SilNone.l
  SilTop.l
  SilBottom.l
  SilBoth.l
  TopSnapshots.l
  BottomSnapshots.l
  ConstantTop.l
  ConstantBottom.l
EndStructure

Global gDrawSegs_LastError.s = ""

Procedure DrawSegsSetError(Message.s)
  gDrawSegs_LastError = Message
EndProcedure

Procedure.s DrawSegsLastError()
  ProcedureReturn gDrawSegs_LastError
EndProcedure

Procedure.i DrawSegFrameIsValid(*Frame.DrawSegFrame)
  ProcedureReturn Bool(*Frame <> 0 And *Frame\Magic = #DRAWSEGS_Magic And
                        *Frame\Ready <> 0)
EndProcedure

Procedure.i DrawSegFrameReset(*Frame.DrawSegFrame)
  If *Frame = 0
    DrawSegsSetError("Drawseg frame pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Frame\Magic = #DRAWSEGS_Magic
    If *Frame\Records <> 0
      FreeMemory(*Frame\Records)
    EndIf
    If *Frame\ClipCells <> 0
      FreeMemory(*Frame\ClipCells)
    EndIf
    If *Frame\Pending <> 0
      FreeMemory(*Frame\Pending)
    EndIf
  ElseIf *Frame\Magic <> 0
    DrawSegsSetError("Drawseg frame has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Frame\Records <> 0 Or *Frame\ClipCells <> 0 Or *Frame\Pending <> 0
    DrawSegsSetError("Drawseg frame has unexplained owned pointers without a Magic value.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Frame, Int(SizeOf(DrawSegFrame)), 0)
  *Frame\Magic = #DRAWSEGS_Magic
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Silhouette / clip-source decision
; ---------------------------------------------------------------------------

; Independent source-order silhouette comparison used by tests and prepare.
; Heights are signed fixed values; comparisons are strict and the two closed-
; interval overrides are independent of the earlier floor/ceiling else-if pairs.
Procedure.i DrawSegSilhouetteForFixed(FrontFloor.l, FrontCeiling.l,
                                      BackFloor.l, BackCeiling.l,
                                      ViewZ.l, TwoSided.i,
                                      *Silhouette.Long, *BsilHeight.Long,
                                      *TsilHeight.Long)
  Protected sil.l = #DRAWSEGS_SIL_NONE
  Protected bsil.l = 0
  Protected tsil.l = 0

  DrawSegsSetError("")
  If *Silhouette = 0 Or *BsilHeight = 0 Or *TsilHeight = 0
    DrawSegsSetError("Drawseg silhouette: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If TwoSided = 0
    *Silhouette\l = #DRAWSEGS_SIL_BOTH
    *BsilHeight\l = #DRAWSEGS_MAXINT
    *TsilHeight\l = #DRAWSEGS_MININT
    ProcedureReturn #True
  EndIf

  If FrontFloor > BackFloor
    sil = #DRAWSEGS_SIL_BOTTOM
    bsil = FrontFloor
  ElseIf BackFloor > ViewZ
    sil = #DRAWSEGS_SIL_BOTTOM
    bsil = #DRAWSEGS_MAXINT
  EndIf

  If FrontCeiling < BackCeiling
    sil = sil | #DRAWSEGS_SIL_TOP
    tsil = FrontCeiling
  ElseIf BackCeiling < ViewZ
    sil = sil | #DRAWSEGS_SIL_TOP
    tsil = #DRAWSEGS_MININT
  EndIf

  If BackCeiling <= FrontFloor
    bsil = #DRAWSEGS_MAXINT
    sil = sil | #DRAWSEGS_SIL_BOTTOM
  EndIf
  If BackFloor >= FrontCeiling
    tsil = #DRAWSEGS_MININT
    sil = sil | #DRAWSEGS_SIL_TOP
  EndIf

  *Silhouette\l = sil
  *BsilHeight\l = bsil
  *TsilHeight\l = tsil
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Preparation / allocation
; ---------------------------------------------------------------------------

Procedure.i DrawSegFramePrepare(*Frame.DrawSegFrame,
                                *Plans.WallSpanPlan,
                                *TexturePlans.WallTextureSpanPlan,
                                PlanCount.l,
                                ViewZ.l,
                                *MaskedCache.MaskedTextureCache)
  Protected planIndex.i
  Protected *plan.WallSpanPlan
  Protected *texturePlan.WallTextureSpanPlan
  Protected *record.DrawSegRecord
  Protected recordBytes.q
  Protected clipCells.q = 0
  Protected pendingCells.q = 0
  Protected clipBytes.q
  Protected pendingBytes.q
  Protected clipCursor.l = 0
  Protected pendingCursor.l = 0
  Protected maskedSlot.i
  Protected silhouette.l
  Protected bsil.l
  Protected tsil.l
  Protected topKind.l
  Protected bottomKind.l
  Protected masked.i
  Protected width.l
  Protected cell.l
  Protected combined.q
  Protected failureText.s = ""

  DrawSegsSetError("")
  If *Frame = 0
    DrawSegsSetError("DrawSegFramePrepare: frame pointer is null.")
    ProcedureReturn #False
  EndIf
  If DrawSegFrameReset(*Frame) = #False
    ProcedureReturn #False
  EndIf
  If PlanCount < 0 Or PlanCount > #DRAWSEGS_MaxRecords
    DrawSegsSetError("Drawseg frame plan count is outside 0.." + Str(#DRAWSEGS_MaxRecords) + ".")
    ProcedureReturn #False
  EndIf
  If PlanCount > 0 And (*Plans = 0 Or *TexturePlans = 0)
    DrawSegsSetError("Drawseg frame plan array pointer is null for a nonzero count.")
    ProcedureReturn #False
  EndIf
  If *MaskedCache = 0 Or MaskedTextureCacheIsValid(*MaskedCache) = #False
    DrawSegsSetError("Drawseg frame masked texture cache is not initialized.")
    ProcedureReturn #False
  EndIf

  ; First pass: exact clip/pending cell counts and silhouette decisions.
  For planIndex = 0 To PlanCount - 1
    *plan = *Plans + Int(planIndex) * SizeOf(WallSpanPlan)
    *texturePlan = *TexturePlans + Int(planIndex) * SizeOf(WallTextureSpanPlan)
    If WallSpanPlanIsReady(*plan) = #False Or WallTextureSpanPlanIsReady(*texturePlan) = #False
      failureText = "Drawseg frame plan " + Str(planIndex) + " is not ready."
      Goto DrawSegPrepareFailure
    EndIf
    If *plan\FirstX < 0 Or *plan\LastX < 0 Or *plan\FirstX > 319 Or
       *plan\LastX > 319 Or *plan\FirstX > *plan\LastX
      failureText = "Drawseg frame plan " + Str(planIndex) + " has invalid columns."
      Goto DrawSegPrepareFailure
    EndIf
    If *texturePlan\Seg <> *plan\Seg Or *texturePlan\Linedef <> *plan\Linedef Or
       *texturePlan\Side <> *plan\Side Or *texturePlan\FirstX <> *plan\FirstX Or
       *texturePlan\LastX <> *plan\LastX Or *texturePlan\Kind <> *plan\Kind
      failureText = "Drawseg frame plan " + Str(planIndex) + " identity disagrees with its texture plan."
      Goto DrawSegPrepareFailure
    EndIf
    masked = Bool(*plan\TwoSided <> 0 And *texturePlan\MaskedMid <> 0)
    width = *plan\LastX - *plan\FirstX + 1
    If masked
      If *texturePlan\MaskedMidIndex < 0 Or *texturePlan\MaskedWidth <= 0 Or
         *texturePlan\MaskedHeight <= 0 Or *texturePlan\MaskedWidthMask < 0
        failureText = "Drawseg frame masked plan " + Str(planIndex) + " has incomplete material metadata."
        Goto DrawSegPrepareFailure
      EndIf
      maskedSlot = MaskedTextureCacheFindIndex(*MaskedCache, *texturePlan\MaskedMidIndex)
      If maskedSlot < 0
        failureText = "Drawseg frame masked material " + Str(*texturePlan\MaskedMidIndex) +
                      " is absent from the masked cache."
        Goto DrawSegPrepareFailure
      EndIf
    EndIf

    If *plan\TwoSided = 0
      silhouette = #DRAWSEGS_SIL_BOTH
      bsil = #DRAWSEGS_MAXINT
      tsil = #DRAWSEGS_MININT
      topKind = #DRAWSEGS_ClipTopConstant
      bottomKind = #DRAWSEGS_ClipBottomConstant
    Else
      If DrawSegSilhouetteForFixed(*plan\FrontFloorFixed, *plan\FrontCeilingFixed,
                                   *plan\BackFloorFixed, *plan\BackCeilingFixed,
                                   ViewZ, 1, @silhouette, @bsil, @tsil) = #False
        failureText = "Drawseg frame silhouette failed: " + DrawSegsLastError()
        Goto DrawSegPrepareFailure
      EndIf
      topKind = #DRAWSEGS_ClipNone
      bottomKind = #DRAWSEGS_ClipNone
      ; Independent closed-interval constant clip overrides.
      If *plan\BackCeilingFixed <= *plan\FrontFloorFixed
        bottomKind = #DRAWSEGS_ClipBottomConstant
        bsil = #DRAWSEGS_MAXINT
        silhouette = silhouette | #DRAWSEGS_SIL_BOTTOM
      EndIf
      If *plan\BackFloorFixed >= *plan\FrontCeilingFixed
        topKind = #DRAWSEGS_ClipTopConstant
        tsil = #DRAWSEGS_MININT
        silhouette = silhouette | #DRAWSEGS_SIL_TOP
      EndIf
      If masked
        If (silhouette & #DRAWSEGS_SIL_TOP) = 0
          silhouette = silhouette | #DRAWSEGS_SIL_TOP
          tsil = #DRAWSEGS_MININT
        EndIf
        If (silhouette & #DRAWSEGS_SIL_BOTTOM) = 0
          silhouette = silhouette | #DRAWSEGS_SIL_BOTTOM
          bsil = #DRAWSEGS_MAXINT
        EndIf
      EndIf
      If topKind <> #DRAWSEGS_ClipTopConstant And
         ((silhouette & #DRAWSEGS_SIL_TOP) <> 0 Or masked)
        topKind = #DRAWSEGS_ClipSnapshot
        clipCells = clipCells + Int(width)
      EndIf
      If bottomKind <> #DRAWSEGS_ClipBottomConstant And
         ((silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0 Or masked)
        bottomKind = #DRAWSEGS_ClipSnapshot
        clipCells = clipCells + Int(width)
      EndIf
    EndIf
    If masked
      clipCells = clipCells + Int(width)
      pendingCells = pendingCells + Int(width)
    EndIf
  Next

  recordBytes.q = Int(PlanCount) * SizeOf(DrawSegRecord)
  If recordBytes.q > #DRAWSEGS_MaxRecordsBytes
    failureText = "Drawseg record bytes " + Str(recordBytes.q) + " exceed the checked cap."
    Goto DrawSegPrepareFailure
  EndIf
  clipBytes.q = clipCells * SizeOf(Long)
  pendingBytes.q = pendingCells
  If clipBytes.q > #DRAWSEGS_MaxOpeningsBytes
    failureText = "Drawseg openings bytes " + Str(clipBytes.q) + " exceed the checked cap."
    Goto DrawSegPrepareFailure
  EndIf
  If pendingBytes.q > #DRAWSEGS_MaxPendingBytes
    failureText = "Drawseg masked pending bytes " + Str(pendingBytes.q) + " exceed the checked cap."
    Goto DrawSegPrepareFailure
  EndIf
  combined.q = recordBytes.q + clipBytes.q + pendingBytes.q
  If combined.q > #DRAWSEGS_MaxCombinedBytes
    failureText = "Drawseg combined bytes " + Str(combined.q) + " exceed the checked cap."
    Goto DrawSegPrepareFailure
  EndIf

  If PlanCount > 0
    *Frame\Records = AllocateMemory(recordBytes.q)
    If *Frame\Records = 0
      failureText = "Out of memory for drawseg records."
      Goto DrawSegPrepareFailure
    EndIf
    FillMemory(*Frame\Records, Int(recordBytes.q), 0)
    *Frame\Allocations + 1
  EndIf
  If clipCells > 0
    *Frame\ClipCells = AllocateMemory(clipBytes.q)
    If *Frame\ClipCells = 0
      failureText = "Out of memory for drawseg openings cells."
      Goto DrawSegPrepareFailure
    EndIf
    FillMemory(*Frame\ClipCells, Int(clipBytes.q), 0)
    *Frame\Allocations + 1
  EndIf
  If pendingCells > 0
    *Frame\Pending = AllocateMemory(pendingBytes.q)
    If *Frame\Pending = 0
      failureText = "Out of memory for drawseg masked pending cells."
      Goto DrawSegPrepareFailure
    EndIf
    FillMemory(*Frame\Pending, Int(pendingBytes.q), 0)
    *Frame\Allocations + 1
  EndIf
  *Frame\Capacity = PlanCount
  *Frame\ClipCapacity = clipCells
  *Frame\PendingCapacity = pendingCells

  ; Second pass: write immutable records and reserve exact arena slices.
  For planIndex = 0 To PlanCount - 1
    *plan = *Plans + Int(planIndex) * SizeOf(WallSpanPlan)
    *texturePlan = *TexturePlans + Int(planIndex) * SizeOf(WallTextureSpanPlan)
    *record = *Frame\Records + Int(planIndex) * SizeOf(DrawSegRecord)
    masked = Bool(*plan\TwoSided <> 0 And *texturePlan\MaskedMid <> 0)
    width = *plan\LastX - *plan\FirstX + 1

    *record\SpanIndex = *plan\SpanIndex
    *record\Subsector = *plan\Subsector
    *record\Seg = *plan\Seg
    *record\Linedef = *plan\Linedef
    *record\Side = *plan\Side
    *record\FrontSector = *plan\FrontSector
    *record\BackSector = *plan\BackSector
    *record\FirstX = *plan\FirstX
    *record\LastX = *plan\LastX
    *record\Scale1 = *plan\Scale1
    *record\Scale2 = *plan\Scale2
    *record\ScaleStep = *plan\ScaleStep
    *record\Masked = masked
    *record\Complete = 0
    *record\CapturedColumns = 0

    If *plan\TwoSided = 0
      *record\Silhouette = #DRAWSEGS_SIL_BOTH
      *record\BsilHeight = #DRAWSEGS_MAXINT
      *record\TsilHeight = #DRAWSEGS_MININT
      *record\TopClipKind = #DRAWSEGS_ClipTopConstant
      *record\BottomClipKind = #DRAWSEGS_ClipBottomConstant
      *Frame\SilBoth + 1
      *Frame\ConstantTop + 1
      *Frame\ConstantBottom + 1
    Else
      If DrawSegSilhouetteForFixed(*plan\FrontFloorFixed, *plan\FrontCeilingFixed,
                                   *plan\BackFloorFixed, *plan\BackCeilingFixed,
                                   ViewZ, 1, @silhouette, @bsil, @tsil) = #False
        failureText = "Drawseg record silhouette failed: " + DrawSegsLastError()
        Goto DrawSegPrepareFailure
      EndIf
      topKind = #DRAWSEGS_ClipNone
      bottomKind = #DRAWSEGS_ClipNone
      If *plan\BackCeilingFixed <= *plan\FrontFloorFixed
        bottomKind = #DRAWSEGS_ClipBottomConstant
        bsil = #DRAWSEGS_MAXINT
        silhouette = silhouette | #DRAWSEGS_SIL_BOTTOM
      EndIf
      If *plan\BackFloorFixed >= *plan\FrontCeilingFixed
        topKind = #DRAWSEGS_ClipTopConstant
        tsil = #DRAWSEGS_MININT
        silhouette = silhouette | #DRAWSEGS_SIL_TOP
      EndIf
      If masked
        If (silhouette & #DRAWSEGS_SIL_TOP) = 0
          silhouette = silhouette | #DRAWSEGS_SIL_TOP
          tsil = #DRAWSEGS_MININT
        EndIf
        If (silhouette & #DRAWSEGS_SIL_BOTTOM) = 0
          silhouette = silhouette | #DRAWSEGS_SIL_BOTTOM
          bsil = #DRAWSEGS_MAXINT
        EndIf
      EndIf
      If topKind <> #DRAWSEGS_ClipTopConstant And
         ((silhouette & #DRAWSEGS_SIL_TOP) <> 0 Or masked)
        topKind = #DRAWSEGS_ClipSnapshot
        *record\TopClipOffset = clipCursor
        clipCursor + width
        *Frame\TopSnapshots + 1
      EndIf
      If bottomKind <> #DRAWSEGS_ClipBottomConstant And
         ((silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0 Or masked)
        bottomKind = #DRAWSEGS_ClipSnapshot
        *record\BottomClipOffset = clipCursor
        clipCursor + width
        *Frame\BottomSnapshots + 1
      EndIf
      If topKind = #DRAWSEGS_ClipTopConstant
        *Frame\ConstantTop + 1
      EndIf
      If bottomKind = #DRAWSEGS_ClipBottomConstant
        *Frame\ConstantBottom + 1
      EndIf
      *record\Silhouette = silhouette
      *record\BsilHeight = bsil
      *record\TsilHeight = tsil
      *record\TopClipKind = topKind
      *record\BottomClipKind = bottomKind
      Select silhouette
        Case #DRAWSEGS_SIL_NONE
          *Frame\SilNone + 1
        Case #DRAWSEGS_SIL_TOP
          *Frame\SilTop + 1
        Case #DRAWSEGS_SIL_BOTTOM
          *Frame\SilBottom + 1
        Case #DRAWSEGS_SIL_BOTH
          *Frame\SilBoth + 1
      EndSelect
    EndIf

    If masked
      maskedSlot = MaskedTextureCacheFindIndex(*MaskedCache, *texturePlan\MaskedMidIndex)
      If maskedSlot < 0
        failureText = "Drawseg record masked cache slot disappeared during preparation."
        Goto DrawSegPrepareFailure
      EndIf
      *record\MaskedCacheSlot = maskedSlot
      *record\MaskedCatalogIndex = *texturePlan\MaskedMidIndex
      *record\MaskedColumnOffset = clipCursor
      *record\MaskedPendingOffset = pendingCursor
      *record\MaskedColumnCount = width
      *record\MaskedTextureMid = *texturePlan\MaskedTextureMid
      *record\LightNum = *texturePlan\LightNum
      *record\MaskedWidth = *texturePlan\MaskedWidth
      *record\MaskedWidthMask = *texturePlan\MaskedWidthMask
      *record\MaskedHeight = *texturePlan\MaskedHeight
      *record\MaskedShortHeight = *texturePlan\MaskedShortHeight
      For cell = 0 To width - 1
        PokeL(*Frame\ClipCells + Int(clipCursor + cell) * SizeOf(Long), 0)
        PokeA(*Frame\Pending + Int(pendingCursor + cell), #DRAWSEGS_PendingUninitialized)
      Next
      clipCursor + width
      pendingCursor + width
      *Frame\MaskedRecords + 1
      *Frame\MaskedCells + width
    EndIf
  Next

  If clipCursor <> *Frame\ClipCapacity
    failureText = "Drawseg openings cursor disagrees with the checked capacity."
    Goto DrawSegPrepareFailure
  EndIf
  If pendingCursor <> *Frame\PendingCapacity
    failureText = "Drawseg pending cursor disagrees with the checked capacity."
    Goto DrawSegPrepareFailure
  EndIf

  *Frame\Count = PlanCount
  *Frame\ClipUsed = clipCursor
  *Frame\PendingUsed = pendingCursor
  *Frame\RecordBytes = recordBytes.q
  *Frame\ClipBytes = clipBytes.q
  *Frame\PendingBytes = pendingBytes.q
  *Frame\TotalBytes = combined.q
  *Frame\PeakBytes = combined.q
  *Frame\Ready = 1
  gDrawSegs_LastError = ""
  ProcedureReturn #True

  DrawSegPrepareFailure:
  If failureText = ""
    failureText = DrawSegsLastError()
  EndIf
  DrawSegFrameReset(*Frame)
  DrawSegsSetError(failureText)
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Capture during the actual wall span
; ---------------------------------------------------------------------------

; Validates that the prepared record still matches its plans before the span.
Procedure.i DrawSegCaptureBegin(*Frame.DrawSegFrame, DsIndex.l,
                                *Plan.WallSpanPlan,
                                *TexturePlan.WallTextureSpanPlan)
  Protected *record.DrawSegRecord

  DrawSegsSetError("")
  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg capture begin: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg capture begin: record index is outside the frame.")
    ProcedureReturn #False
  EndIf
  If *Plan = 0 Or *TexturePlan = 0
    DrawSegsSetError("Drawseg capture begin: plan pointer is null.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If *record\Complete <> 0 Or *record\CapturedColumns <> 0
    DrawSegsSetError("Drawseg capture begin: record is already complete or captured.")
    ProcedureReturn #False
  EndIf
  If *record\Seg <> *Plan\Seg Or *record\Linedef <> *Plan\Linedef Or
     *record\Side <> *Plan\Side Or *record\FirstX <> *Plan\FirstX Or
     *record\LastX <> *Plan\LastX Or *record\Masked <> Bool(*Plan\TwoSided <> 0 And *TexturePlan\MaskedMid <> 0)
    DrawSegsSetError("Drawseg capture begin: record identity disagrees with the span.")
    ProcedureReturn #False
  EndIf
  *record\CapturedColumns = 0
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Stores the source raw texturecolumn for one masked record column exactly once.
Procedure.i DrawSegCaptureMaskedColumn(*Frame.DrawSegFrame, DsIndex.l,
                                       X.l, RawColumn.l)
  Protected *record.DrawSegRecord
  Protected cell.l

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg masked capture: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg masked capture: record index is outside the frame.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If *record\Masked = 0
    gDrawSegs_LastError = ""
    ProcedureReturn #True
  EndIf
  If X < *record\FirstX Or X > *record\LastX
    DrawSegsSetError("Drawseg masked capture column is outside the record range.")
    ProcedureReturn #False
  EndIf
  cell = X - *record\FirstX
  If cell < 0 Or cell >= *record\MaskedColumnCount
    DrawSegsSetError("Drawseg masked capture cell offset is outside the reserved slice.")
    ProcedureReturn #False
  EndIf
  If PeekA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell)) <> #DRAWSEGS_PendingUninitialized
    DrawSegsSetError("Drawseg masked column was captured more than once.")
    ProcedureReturn #False
  EndIf
  PokeL(*Frame\ClipCells + Int(*record\MaskedColumnOffset + cell) * SizeOf(Long), RawColumn)
  PokeA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell), #DRAWSEGS_PendingColumn)
  *record\CapturedColumns + 1
  *Frame\CapturedColumns + 1
  *Frame\PendingColumns + 1
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Copies post-wall clip snapshots and completes one record. Snapshots are taken
; after the complete span has mutated the shared ceilingclip/floorclip arrays,
; exactly as R_StoreWallRange does after R_RenderSegLoop.
Procedure.i DrawSegCaptureFinalize(*Frame.DrawSegFrame, DsIndex.l,
                                   *Clip.WallVerticalClip)
  Protected *record.DrawSegRecord
  Protected cell.l
  Protected state.i
  Protected topValue.l
  Protected bottomValue.l

  DrawSegsSetError("")
  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg capture finalize: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg capture finalize: record index is outside the frame.")
    ProcedureReturn #False
  EndIf
  If *Clip = 0 Or *Clip\Magic <> #WALLDRAW_ClipMagic Or
     *Clip\Width <> 320 Or *Clip\Ceiling = 0 Or *Clip\Floor = 0
    DrawSegsSetError("Drawseg capture finalize: vertical clip arrays are not initialized.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If *record\Complete <> 0
    DrawSegsSetError("Drawseg capture finalize: record is already complete.")
    ProcedureReturn #False
  EndIf

  If *record\Masked <> 0
    If *record\CapturedColumns <> *record\MaskedColumnCount
      DrawSegsSetError("Drawseg capture finalize: not every masked column was captured.")
      ProcedureReturn #False
    EndIf
    For cell = 0 To *record\MaskedColumnCount - 1
      state = PeekA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell))
      If state <> #DRAWSEGS_PendingColumn
        DrawSegsSetError("Drawseg capture finalize: masked pending state is not captured.")
        ProcedureReturn #False
      EndIf
    Next
  EndIf

  If *record\TopClipKind = #DRAWSEGS_ClipSnapshot
    For cell = 0 To *record\LastX - *record\FirstX
      topValue = PeekL(*Clip\Ceiling + Int(*record\FirstX + cell) * SizeOf(Long))
      PokeL(*Frame\ClipCells + Int(*record\TopClipOffset + cell) * SizeOf(Long), topValue)
    Next
  EndIf
  If *record\BottomClipKind = #DRAWSEGS_ClipSnapshot
    For cell = 0 To *record\LastX - *record\FirstX
      bottomValue = PeekL(*Clip\Floor + Int(*record\FirstX + cell) * SizeOf(Long))
      PokeL(*Frame\ClipCells + Int(*record\BottomClipOffset + cell) * SizeOf(Long), bottomValue)
    Next
  EndIf
  *record\Complete = 1
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Records / clips / pending-state accessors
; ---------------------------------------------------------------------------

Procedure.i DrawSegFrameCount(*Frame.DrawSegFrame)
  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg frame is not ready.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Frame\Count
EndProcedure

Procedure.i DrawSegFrameGetRecord(*Frame.DrawSegFrame, DsIndex.l,
                                  *Out.DrawSegRecord)
  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg record access: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    DrawSegsSetError("Drawseg record access: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg record access: index is outside the frame.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord), *Out,
             Int(SizeOf(DrawSegRecord)))
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Returns the stored sprite clip for an absolute x. Constant source arrays are
; represented numerically (screenheightarray=200, negonearray=-1); snapshots use
; their exact owned slice. No pointer into the shared live clip is returned.
Procedure.i DrawSegFrameGetClipColumn(*Frame.DrawSegFrame, DsIndex.l, X.l,
                                      *Top.Long, *Bottom.Long)
  Protected *record.DrawSegRecord
  Protected cell.l

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg clip access: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg clip access: index is outside the frame.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If X < *record\FirstX Or X > *record\LastX
    DrawSegsSetError("Drawseg clip access: x is outside the record range.")
    ProcedureReturn #False
  EndIf
  cell = X - *record\FirstX

  Select *record\TopClipKind
    Case #DRAWSEGS_ClipTopConstant
      If *Top <> 0
        PokeL(*Top, #DRAWSEGS_ScreenHeight)
      EndIf
    Case #DRAWSEGS_ClipSnapshot
      If *Top <> 0
        PokeL(*Top, PeekL(*Frame\ClipCells + Int(*record\TopClipOffset + cell) * SizeOf(Long)))
      EndIf
    Default
      DrawSegsSetError("Drawseg clip access: record has no top clip source.")
      ProcedureReturn #False
  EndSelect

  Select *record\BottomClipKind
    Case #DRAWSEGS_ClipBottomConstant
      If *Bottom <> 0
        PokeL(*Bottom, #DRAWSEGS_NoClip)
      EndIf
    Case #DRAWSEGS_ClipSnapshot
      If *Bottom <> 0
        PokeL(*Bottom, PeekL(*Frame\ClipCells + Int(*record\BottomClipOffset + cell) * SizeOf(Long)))
      EndIf
    Default
      DrawSegsSetError("Drawseg clip access: record has no bottom clip source.")
      ProcedureReturn #False
  EndSelect
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Independent checked accessor for one sprite-clip half. `Half` is 0 for top
; (sprtopclip / negonearray) and 1 for bottom (sprbottomclip / screenheightarray).
; Unlike the combined accessor this never inspects or requires the other half, so
; a valid silhouette with only one saved array can be consumed exactly.
Procedure.i DrawSegFrameGetClipHalf(*Frame.DrawSegFrame, DsIndex.l, X.l,
                                    Half.l, *Value.Long)
  Protected *record.DrawSegRecord
  Protected cell.l
  Protected kind.l

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg clip-half access: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg clip-half access: index is outside the frame.")
    ProcedureReturn #False
  EndIf
  If Half <> 0 And Half <> 1
    DrawSegsSetError("Drawseg clip-half access: half selector must be 0 (top) or 1 (bottom).")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If X < *record\FirstX Or X > *record\LastX
    DrawSegsSetError("Drawseg clip-half access: x is outside the record range.")
    ProcedureReturn #False
  EndIf
  cell = X - *record\FirstX

  If Half = 0
    kind = *record\TopClipKind
    Select kind
      Case #DRAWSEGS_ClipTopConstant
        PokeL(*Value, #DRAWSEGS_ScreenHeight)
      Case #DRAWSEGS_ClipSnapshot
        PokeL(*Value, PeekL(*Frame\ClipCells + Int(*record\TopClipOffset + cell) * SizeOf(Long)))
      Default
        DrawSegsSetError("Drawseg clip-half access: record has no top clip source.")
        ProcedureReturn #False
    EndSelect
  Else
    kind = *record\BottomClipKind
    Select kind
      Case #DRAWSEGS_ClipBottomConstant
        PokeL(*Value, #DRAWSEGS_NoClip)
      Case #DRAWSEGS_ClipSnapshot
        PokeL(*Value, PeekL(*Frame\ClipCells + Int(*record\BottomClipOffset + cell) * SizeOf(Long)))
      Default
        DrawSegsSetError("Drawseg clip-half access: record has no bottom clip source.")
        ProcedureReturn #False
    EndSelect
  EndIf
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Returns 1/0 for a valid record's masked-middle flag, or -1 on diagnostics.
Procedure.i DrawSegFrameRecordIsMasked(*Frame.DrawSegFrame, DsIndex.l)
  Protected *record.DrawSegRecord

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg masked flag: frame is not ready.")
    ProcedureReturn -1
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg masked flag: index is outside the frame.")
    ProcedureReturn -1
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  gDrawSegs_LastError = ""
  ProcedureReturn *record\Masked
EndProcedure

Procedure.i DrawSegFrameGetMaskedColumn(*Frame.DrawSegFrame, DsIndex.l, X.l,
                                        *RawColumn.Long, *State.Long)
  Protected *record.DrawSegRecord
  Protected cell.l

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg masked column access: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg masked column access: index is outside the frame.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If *record\Masked = 0
    DrawSegsSetError("Drawseg masked column access: record has no masked middle.")
    ProcedureReturn #False
  EndIf
  If X < *record\FirstX Or X > *record\LastX
    DrawSegsSetError("Drawseg masked column access: x is outside the record range.")
    ProcedureReturn #False
  EndIf
  cell = X - *record\FirstX
  If cell < 0 Or cell >= *record\MaskedColumnCount
    DrawSegsSetError("Drawseg masked column access: cell is outside the reserved slice.")
    ProcedureReturn #False
  EndIf
  If *RawColumn <> 0
    PokeL(*RawColumn, PeekL(*Frame\ClipCells + Int(*record\MaskedColumnOffset + cell) * SizeOf(Long)))
  EndIf
  If *State <> 0
    PokeL(*State, PeekA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell)))
  EndIf
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Marks a captured column consumed exactly once and updates pending counters.
Procedure.i DrawSegFrameMarkConsumed(*Frame.DrawSegFrame, DsIndex.l, X.l)
  Protected *record.DrawSegRecord
  Protected cell.l
  Protected state.i

  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg consume: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *Frame\Count Or *Frame\Records = 0
    DrawSegsSetError("Drawseg consume: index is outside the frame.")
    ProcedureReturn #False
  EndIf
  *record = *Frame\Records + Int(DsIndex) * SizeOf(DrawSegRecord)
  If *record\Masked = 0
    DrawSegsSetError("Drawseg consume: record has no masked middle.")
    ProcedureReturn #False
  EndIf
  If X < *record\FirstX Or X > *record\LastX
    DrawSegsSetError("Drawseg consume: x is outside the record range.")
    ProcedureReturn #False
  EndIf
  cell = X - *record\FirstX
  state = PeekA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell))
  If state <> #DRAWSEGS_PendingColumn
    DrawSegsSetError("Drawseg consume: column was not in the captured pending state.")
    ProcedureReturn #False
  EndIf
  PokeA(*Frame\Pending + Int(*record\MaskedPendingOffset + cell), #DRAWSEGS_PendingConsumed)
  *Frame\ConsumedColumns + 1
  *Frame\PendingColumns - 1
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i DrawSegFrameGetStats(*Frame.DrawSegFrame,
                                 *Count.Long, *Capacity.Long,
                                 *MaskedRecords.Long, *MaskedCells.Long,
                                 *CapturedColumns.Long, *ConsumedColumns.Long,
                                 *PendingColumns.Long,
                                 *SilNone.Long, *SilTop.Long,
                                 *SilBottom.Long, *SilBoth.Long,
                                 *TopSnapshots.Long, *BottomSnapshots.Long,
                                 *ConstantTop.Long, *ConstantBottom.Long,
                                 *RecordBytes.Quad, *ClipBytes.Quad,
                                 *PendingBytes.Quad, *TotalBytes.Quad,
                                 *PeakBytes.Quad, *Allocations.Long)
  If DrawSegFrameIsValid(*Frame) = #False
    DrawSegsSetError("Drawseg frame statistics: frame is not ready.")
    ProcedureReturn #False
  EndIf
  If *Count <> 0
    PokeL(*Count, *Frame\Count)
  EndIf
  If *Capacity <> 0
    PokeL(*Capacity, *Frame\Capacity)
  EndIf
  If *MaskedRecords <> 0
    PokeL(*MaskedRecords, *Frame\MaskedRecords)
  EndIf
  If *MaskedCells <> 0
    PokeL(*MaskedCells, *Frame\MaskedCells)
  EndIf
  If *CapturedColumns <> 0
    PokeL(*CapturedColumns, *Frame\CapturedColumns)
  EndIf
  If *ConsumedColumns <> 0
    PokeL(*ConsumedColumns, *Frame\ConsumedColumns)
  EndIf
  If *PendingColumns <> 0
    PokeL(*PendingColumns, *Frame\PendingColumns)
  EndIf
  If *SilNone <> 0
    PokeL(*SilNone, *Frame\SilNone)
  EndIf
  If *SilTop <> 0
    PokeL(*SilTop, *Frame\SilTop)
  EndIf
  If *SilBottom <> 0
    PokeL(*SilBottom, *Frame\SilBottom)
  EndIf
  If *SilBoth <> 0
    PokeL(*SilBoth, *Frame\SilBoth)
  EndIf
  If *TopSnapshots <> 0
    PokeL(*TopSnapshots, *Frame\TopSnapshots)
  EndIf
  If *BottomSnapshots <> 0
    PokeL(*BottomSnapshots, *Frame\BottomSnapshots)
  EndIf
  If *ConstantTop <> 0
    PokeL(*ConstantTop, *Frame\ConstantTop)
  EndIf
  If *ConstantBottom <> 0
    PokeL(*ConstantBottom, *Frame\ConstantBottom)
  EndIf
  If *RecordBytes <> 0
    PokeQ(*RecordBytes, *Frame\RecordBytes)
  EndIf
  If *ClipBytes <> 0
    PokeQ(*ClipBytes, *Frame\ClipBytes)
  EndIf
  If *PendingBytes <> 0
    PokeQ(*PendingBytes, *Frame\PendingBytes)
  EndIf
  If *TotalBytes <> 0
    PokeQ(*TotalBytes, *Frame\TotalBytes)
  EndIf
  If *PeakBytes <> 0
    PokeQ(*PeakBytes, *Frame\PeakBytes)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Frame\Allocations)
  EndIf
  gDrawSegs_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
