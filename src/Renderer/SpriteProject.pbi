; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-04 R_ProjectSprite / R_AddSprites / R_SortVisSprites equivalent for the
; static single-player preview.
;
; Source order and fixed-point semantics:
;   - sectors are visited from the actual online BSP WallPlaneTimeline visit
;     stream (R_Subsector calls R_AddSprites before R_AddLine);
;   - a sector is projected once per frame even if several subsectors reference
;     it (sec->validcount);
;   - sector thing lists are walked in reverse THINGS order because
;     P_SetThingPosition inserts at the head;
;   - R_ProjectSprite uses the source transform, MINZ=4*FRACUNIT strict near
;     rejection, strict side cull, signed PATCH offsets, width/height-derived
;     x1/x2, its own FixedDiv(FRACUNIT,xscale) inverse scale, the source
;     secondary flip slot and the exact BAM rotation expression;
;   - visible records are stable-sorted by ascending scale (far to near); ties
;     keep projection/collection order, matching the source best-scale scan with
;     a strict `<` comparison.
;
; This module performs no pixel writes. It owns numeric records, frame sets,
; selected patch requests and sorted-order indexes only. All WAD reads happen
; while the WAD is open and only for a selected PATCH header; draw loops use the
; owned SpritePatchCache built afterwards.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SPRITEPROJECT_PBI, #PB_Constant) = 0

#DOOMPB_SPRITEPROJECT_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Core/TrigTables.pbi"
XIncludeFile "../Graphics/Sprite.pbi"
XIncludeFile "../Map/MapLevel.pbi"
XIncludeFile "Geometry.pbi"
XIncludeFile "Projection.pbi"
XIncludeFile "Planes.pbi"
XIncludeFile "WallView.pbi"
XIncludeFile "WorldThings.pbi"
XIncludeFile "SpritePatchCache.pbi"

#SPRITEPROJ_Magic = $53505231
#SPRITEPROJ_MaxVisible = 65536
#SPRITEPROJ_MaxSectors = 65536
#SPRITEPROJ_MaxRequests = 65536
#SPRITEPROJ_MaxRecordBytes = 67108864
#SPRITEPROJ_MaxMetadataBytes = 67108864
#SPRITEPROJ_MaxCombinedBytes = 134217728
#SPRITEPROJ_MINZ = 4 * #FRACUNIT
#SPRITEPROJ_ViewWidth = #PROJ_VIEWWIDTH
#SPRITEPROJ_ViewHeight = #PROJ_VIEWHEIGHT
#SPRITEPROJ_LightScaleShift = 12
#SPRITEPROJ_MaxLightScale = 48
#SPRITEPROJ_LightLevels = 16
#SPRITEPROJ_LightSegShift = 4
#SPRITEPROJ_ROTATION_SHIFT = 29
#SPRITEPROJ_RotationBias = $90000000 ; 9*(ANG45/2), raw unsigned 32-bit

#SPRITEPROJ_RejectNone = 0
#SPRITEPROJ_RejectNearOrBehind = 1
#SPRITEPROJ_RejectSide = 2
#SPRITEPROJ_RejectOffRight = 3
#SPRITEPROJ_RejectOffLeft = 4
#SPRITEPROJ_RejectEmptyRange = 5
#SPRITEPROJ_RejectBadScale = 6
#SPRITEPROJ_RejectBadPatch = 7

Structure WorldSectorVisits
  Magic.l
  Ready.l
  VisitCount.l
  SectorCount.l
  UniqueSectors.l
  DuplicateVisits.l
  ZeroSpanVisits.l
  Capacity.l
  *SectorOrder.Long
  *Seen.Byte
  Allocations.l
EndStructure

Structure SpriteVisRecord
  ThingOrdinal.l
  ProjectionOrdinal.l
  Sector.l
  Subsector.l
  PatchWadIndex.l
  PatchSlot.l
  Flip.l
  X1Unclipped.l
  X2Unclipped.l
  X1.l
  X2.l
  GX.l
  GY.l
  GZ.l
  GZT.l
  Scale.l
  TextureMid.l
  StartFrac.l
  Xiscale.l
  Width.l
  Height.l
  LeftOffset.l
  TopOffset.l
  LightNum.l
  ScaleIndex.l
  MapIndex.l
  Fullbright.l
  Shadow.l
  FrameIndex.l
  Rotation.l
  Flags.l
EndStructure

Structure SpriteVisSet
  Magic.l
  Ready.l
  Projected.l
  Visible.l
  Capacity.l
  RejectedNear.l
  RejectedSide.l
  RejectedOffRight.l
  RejectedOffLeft.l
  RejectedEmpty.l
  RejectedBadScale.l
  RejectedBadPatch.l
  *Records.SpriteVisRecord
  *Order.Long
  *SortTemp.Long
  RequestCount.l
  RequestCapacity.l
  *RequestWad.Long
  *RequestHeaders.SpritePatchHeader
  FrameSetCount.l
  FrameSetCapacity.l
  *FrameSets.SpriteFrameSet
  *FrameSetBuilt.Byte
  RecordBytes.q
  OrderBytes.q
  RequestBytes.q
  FrameSetBytes.q
  TotalBytes.q
  PeakBytes.q
  Allocations.l
EndStructure

Global gSpriteProject_LastError.s = ""

Procedure SpriteProjectSetError(Message.s)
  gSpriteProject_LastError = Message
EndProcedure

Procedure.s SpriteProjectLastError()
  ProcedureReturn gSpriteProject_LastError
EndProcedure

Procedure.i SpriteSubLow(A.l, B.l)
  ProcedureReturn FixedWrap32Low(Int(A) - Int(B))
EndProcedure

Procedure.i SpriteAddLow(A.l, B.l)
  ProcedureReturn FixedWrap32Low(Int(A) + Int(B))
EndProcedure

; ---------------------------------------------------------------------------
; Timeline-derived sector visit list
; ---------------------------------------------------------------------------

Procedure.i WorldSectorVisitsIsValid(*Visits.WorldSectorVisits)
  ProcedureReturn Bool(*Visits <> 0 And *Visits\Magic = #SPRITEPROJ_Magic And
                        *Visits\Ready <> 0)
EndProcedure

Procedure.i WorldSectorVisitsReset(*Visits.WorldSectorVisits)
  If *Visits = 0
    SpriteProjectSetError("World sector-visits pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Visits\Magic = #SPRITEPROJ_Magic
    If *Visits\SectorOrder <> 0
      FreeMemory(*Visits\SectorOrder)
    EndIf
    If *Visits\Seen <> 0
      FreeMemory(*Visits\Seen)
    EndIf
  ElseIf *Visits\Magic <> 0
    SpriteProjectSetError("World sector-visits has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Visits\SectorOrder <> 0 Or *Visits\Seen <> 0
    SpriteProjectSetError("World sector-visits has unexplained owned pointers without a Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Visits, Int(SizeOf(WorldSectorVisits)), 0)
  *Visits\Magic = #SPRITEPROJ_Magic
  ProcedureReturn #True
EndProcedure

; Records the first actual sector visit in online BSP chronology. Later visits to
; the same sector are duplicate visits and never project its things again.
Procedure.i WorldSectorVisitsBuild(*World.WorldThingsResult,
                                   *Timeline.WallPlaneTimeline,
                                   *Visits.WorldSectorVisits)
  Protected visitCount.l
  Protected sectorCount.l
  Protected i.l
  Protected sub.l = 0
  Protected sector.l = 0
  Protected segCount.l = 0
  Protected emitted.l = 0
  Protected orderBytes.q
  Protected seenBytes.q

  SpriteProjectSetError("")
  If *Visits = 0
    SpriteProjectSetError("World sector-visits build: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If WorldSectorVisitsReset(*Visits) = #False
    ProcedureReturn #False
  EndIf
  If *World = 0 Or WorldThingsIsValid(*World) = #False
    SpriteProjectSetError("World sector-visits build: world things are not ready.")
    ProcedureReturn #False
  EndIf
  If *Timeline = 0 Or PlaneTimelineIsValid(*Timeline) = #False
    SpriteProjectSetError("World sector-visits build: plane timeline is not ready.")
    ProcedureReturn #False
  EndIf
  visitCount = *Timeline\VisitCount
  sectorCount = *World\SectorCount
  If visitCount < 0 Or visitCount > #SPRITEPROJ_MaxVisible
    SpriteProjectSetError("World sector-visits build: visit count is outside the object budget.")
    ProcedureReturn #False
  EndIf
  If sectorCount <= 0 Or sectorCount > #SPRITEPROJ_MaxSectors
    SpriteProjectSetError("World sector-visits build: sector count is outside the map budget.")
    ProcedureReturn #False
  EndIf
  orderBytes = Int(visitCount) * Int(SizeOf(Long))
  seenBytes = Int(sectorCount)
  If orderBytes > #SPRITEPROJ_MaxMetadataBytes
    SpriteProjectSetError("World sector-visits build: order byte budget exceeded.")
    ProcedureReturn #False
  EndIf
  If visitCount > 0
    *Visits\SectorOrder = AllocateMemory(orderBytes)
    If *Visits\SectorOrder = 0
      SpriteProjectSetError("World sector-visits build: out of memory for sector order.")
      ProcedureReturn #False
    EndIf
  EndIf
  *Visits\Seen = AllocateMemory(seenBytes)
  If *Visits\Seen = 0
    SpriteProjectSetError("World sector-visits build: out of memory for sector marks.")
    WorldSectorVisitsReset(*Visits)
    ProcedureReturn #False
  EndIf
  FillMemory(*Visits\Seen, Int(seenBytes), 0)

  *Visits\Magic = #SPRITEPROJ_Magic
  *Visits\Capacity = visitCount
  *Visits\SectorCount = sectorCount
  *Visits\VisitCount = visitCount
  *Visits\Allocations = 1 + Bool(visitCount > 0)
  For i = 0 To visitCount - 1
    If PlaneTimelineGetVisit(*Timeline, i, @sub, @sector, 0, 0, 0, 0, 0, 0,
                             @segCount, @emitted) = #False
      SpriteProjectSetError("World sector-visits build: timeline visit " + Str(i) +
                            " read failed: " + PlanesLastError())
      WorldSectorVisitsReset(*Visits)
      ProcedureReturn #False
    EndIf
    If sector < 0 Or sector >= sectorCount
      SpriteProjectSetError("World sector-visits build: timeline visit references an invalid sector.")
      WorldSectorVisitsReset(*Visits)
      ProcedureReturn #False
    EndIf
    If emitted = 0
      *Visits\ZeroSpanVisits + 1
    EndIf
    If PeekA(*Visits\Seen + Int(sector)) <> 0
      *Visits\DuplicateVisits + 1
      Continue
    EndIf
    PokeA(*Visits\Seen + Int(sector), 1)
    PokeL(*Visits\SectorOrder + Int(*Visits\UniqueSectors) * SizeOf(Long), sector)
    *Visits\UniqueSectors + 1
  Next
  *Visits\Ready = 1
  gSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i WorldSectorVisitsGet(*Visits.WorldSectorVisits, Index.l, *Sector.Long)
  If WorldSectorVisitsIsValid(*Visits) = #False
    SpriteProjectSetError("World sector-visits is not ready.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= *Visits\UniqueSectors Or *Visits\SectorOrder = 0
    SpriteProjectSetError("World sector-visits index is outside the unique range.")
    ProcedureReturn #False
  EndIf
  If *Sector <> 0
    PokeL(*Sector, PeekL(*Visits\SectorOrder + Int(Index) * SizeOf(Long)))
  EndIf
  gSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Visible sprite set
; ---------------------------------------------------------------------------

Procedure.i SpriteVisSetIsValid(*Set.SpriteVisSet)
  ProcedureReturn Bool(*Set <> 0 And *Set\Magic = #SPRITEPROJ_Magic And
                        *Set\Ready <> 0)
EndProcedure

Procedure.i SpriteFrameSetsRelease(*Set.SpriteVisSet)
  Protected i.l

  If *Set = 0 Or *Set\FrameSets = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To *Set\FrameSetCapacity - 1
    If *Set\FrameSetBuilt <> 0 And PeekA(*Set\FrameSetBuilt + i) <> 0
      SpriteFrameSetReset(*Set\FrameSets + Int(i) * SizeOf(SpriteFrameSet))
    EndIf
  Next
  FreeMemory(*Set\FrameSets)
  *Set\FrameSets = 0
  If *Set\FrameSetBuilt <> 0
    FreeMemory(*Set\FrameSetBuilt)
    *Set\FrameSetBuilt = 0
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteVisSetReset(*Set.SpriteVisSet)
  If *Set = 0
    SpriteProjectSetError("Sprite visible-set pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Set\Magic = #SPRITEPROJ_Magic
    If *Set\Records <> 0
      FreeMemory(*Set\Records)
    EndIf
    If *Set\Order <> 0
      FreeMemory(*Set\Order)
    EndIf
    If *Set\SortTemp <> 0
      FreeMemory(*Set\SortTemp)
    EndIf
    If *Set\RequestWad <> 0
      FreeMemory(*Set\RequestWad)
    EndIf
    If *Set\RequestHeaders <> 0
      FreeMemory(*Set\RequestHeaders)
    EndIf
    SpriteFrameSetsRelease(*Set)
  ElseIf *Set\Magic <> 0
    SpriteProjectSetError("Sprite visible-set has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Set\Records <> 0 Or *Set\Order <> 0 Or *Set\SortTemp <> 0 Or
         *Set\RequestWad <> 0 Or *Set\RequestHeaders <> 0 Or *Set\FrameSets <> 0
    SpriteProjectSetError("Sprite visible-set has unexplained owned pointers without a Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Set, Int(SizeOf(SpriteVisSet)), 0)
  *Set\Magic = #SPRITEPROJ_Magic
  ProcedureReturn #True
EndProcedure

Procedure.s SpriteCharsToName(Chars.l)
  Protected i.l
  Protected value.l
  Protected result.s = ""

  For i = 0 To 3
    value = (Chars >> (i * 8)) & $FF
    If value >= 32 And value <= 126
      result + Chr(value)
    Else
      result + "?"
    EndIf
  Next
  ProcedureReturn result
EndProcedure

Procedure.i SpriteEnsureFrameSet(*Set.SpriteVisSet, *Catalog.SpriteCatalog,
                                 SpriteIndex.l, SpriteChars.l)
  Protected *frameSet.SpriteFrameSet
  Protected name.s

  If SpriteIndex < 0 Or SpriteIndex >= *Set\FrameSetCapacity
    SpriteProjectSetError("Sprite index " + Str(SpriteIndex) +
                          " is outside the generated sprite-id range.")
    ProcedureReturn #False
  EndIf
  If PeekA(*Set\FrameSetBuilt + Int(SpriteIndex)) <> 0
    ProcedureReturn #True
  EndIf
  name = SpriteCharsToName(SpriteChars)
  *frameSet = *Set\FrameSets + Int(SpriteIndex) * SizeOf(SpriteFrameSet)
  If SpriteBuildFrames(*Catalog, name, *frameSet) = #False
    SpriteProjectSetError("Sprite frame-set build for " + name + " failed: " +
                          SpriteLastError())
    ProcedureReturn #False
  EndIf
  PokeA(*Set\FrameSetBuilt + Int(SpriteIndex), 1)
  *Set\FrameSetCount + 1
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteRequestAdd(*Set.SpriteVisSet, WadIndex.l,
                             *Header.SpritePatchHeader, *Slot.Long)
  Protected i.l
  Protected header.SpritePatchHeader
  Protected headerBytes.q
  Protected requestBytes.q

  For i = 0 To *Set\RequestCount - 1
    If PeekL(*Set\RequestWad + Int(i) * SizeOf(Long)) = WadIndex
      If *Slot <> 0
        PokeL(*Slot, i)
      EndIf
      ProcedureReturn #True
    EndIf
  Next
  If *Set\RequestCount >= *Set\RequestCapacity
    SpriteProjectSetError("Sprite selected-patch request budget is exceeded.")
    ProcedureReturn #False
  EndIf
  If SpritePatchReadHeader(WadIndex, @header) = #False
    SpriteProjectSetError("Sprite selected PATCH " + Str(WadIndex) +
                          " header failed: " + SpritePatchCacheLastError())
    ProcedureReturn #False
  EndIf
  headerBytes = Int(*Set\RequestCapacity) * Int(SizeOf(SpritePatchHeader))
  If headerBytes > #SPRITEPROJ_MaxMetadataBytes
    SpriteProjectSetError("Sprite patch-header metadata budget is exceeded.")
    ProcedureReturn #False
  EndIf
  PokeL(*Set\RequestWad + Int(*Set\RequestCount) * SizeOf(Long), WadIndex)
  CopyMemory(@header, *Set\RequestHeaders + Int(*Set\RequestCount) * SizeOf(SpritePatchHeader),
             Int(SizeOf(SpritePatchHeader)))
  If *Header <> 0
    CopyMemory(@header, *Header, Int(SizeOf(SpritePatchHeader)))
  EndIf
  If *Slot <> 0
    PokeL(*Slot, *Set\RequestCount)
  EndIf
  *Set\RequestCount + 1
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteRequestHeader(*Set.SpriteVisSet, Slot.l, *Header.SpritePatchHeader)
  If Slot < 0 Or Slot >= *Set\RequestCount Or *Set\RequestHeaders = 0
    SpriteProjectSetError("Sprite selected-patch header slot is outside the request list.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Set\RequestHeaders + Int(Slot) * SizeOf(SpritePatchHeader), *Header,
             Int(SizeOf(SpritePatchHeader)))
  ProcedureReturn #True
EndProcedure

; One source R_ProjectSprite call. Returns 1 when a visible record was appended,
; 0 for a normal reject (reason counter updated), -1 for malformed fatal input.
Procedure.i SpriteProjectOne(*Set.SpriteVisSet, *World.WorldThingsResult,
                             ThingIndex.l, CameraX.l, CameraY.l, ViewZ.l,
                             ViewCos.l, ViewSin.l, CenterXFixed.l,
                             ProjectionFixed.l, *Catalog.SpriteCatalog,
                             *Out.Long)
  Protected thing.WorldThing
  Protected trX.l
  Protected trY.l
  Protected gxt.l
  Protected gyt.l
  Protected tz.l
  Protected xscale.l
  Protected tx.l
  Protected txWide.q
  Protected tzWide.q
  Protected ang.BamAngleValue
  Protected rot.q
  Protected rotLow.l
  Protected rotation.l
  Protected wadIndex.l = 0
  Protected flip.l = 0
  Protected rotate.l = 0
  Protected slot.l = 0
  Protected header.SpritePatchHeader
  Protected widthFixed.l
  Protected spriteOffset.l
  Protected x1.l
  Protected x2.l
  Protected clippedX1.l
  Protected clippedX2.l
  Protected startFrac.l
  Protected xiscale.l
  Protected iscale.l
  Protected topFixed.l
  Protected gzt.l
  Protected textureMid.l
  Protected lightNum.l
  Protected scaleIndex.l
  Protected fullbright.l
  Protected shadow.l
  Protected *rec.SpriteVisRecord
  Protected delta.l

  If *Out = 0
    SpriteProjectSetError("Sprite projection output pointer is null.")
    ProcedureReturn -1
  EndIf
  If WorldThingsGet(*World, ThingIndex, @thing) = #False
    SpriteProjectSetError("Sprite projection thing read failed: " + WorldThingsLastError())
    ProcedureReturn -1
  EndIf

  trX = SpriteSubLow(thing\X, CameraX)
  trY = SpriteSubLow(thing\Y, CameraY)
  gxt = FixedMul(trX, ViewCos)
  gyt = FixedWrap32Low(-Int(FixedMul(trY, ViewSin)))
  tz = SpriteSubLow(gxt, gyt)
  If tz < #SPRITEPROJ_MINZ
    *Set\RejectedNear + 1
    *Out\l = #SPRITEPROJ_RejectNearOrBehind
    ProcedureReturn 0
  EndIf
  xscale = FixedDiv(ProjectionFixed, tz)
  If xscale <= 0
    *Set\RejectedBadScale + 1
    *Out\l = #SPRITEPROJ_RejectBadScale
    ProcedureReturn 0
  EndIf

  gxt = FixedWrap32Low(-Int(FixedMul(trX, ViewSin)))
  gyt = FixedMul(trY, ViewCos)
  tx = FixedWrap32Low(-(Int(gyt) + Int(gxt)))
  tzWide = Int(tz) * 4
  txWide = Int(tx)
  If txWide < 0
    txWide = -txWide
  EndIf
  If txWide > tzWide
    *Set\RejectedSide + 1
    *Out\l = #SPRITEPROJ_RejectSide
    ProcedureReturn 0
  EndIf

  If SpriteEnsureFrameSet(*Set, *Catalog, thing\SpriteIndex, thing\SpriteChars) = #False
    ProcedureReturn -1
  EndIf
  If SpriteFrameGetRotate(*Set\FrameSets + Int(thing\SpriteIndex) * SizeOf(SpriteFrameSet),
                          thing\FrameIndex, @rotate) = #False
    SpriteProjectSetError("Sprite rotation-mode access failed: " + SpriteLastError())
    ProcedureReturn -1
  EndIf
  If rotate <> 0
    If GeometryPointToAngleChecked(CameraX, CameraY, thing\X, thing\Y, @ang) = #False
      SpriteProjectSetError("Sprite R_PointToAngle failed: " + GeometryLastError())
      ProcedureReturn -1
    EndIf
    rot = BamWrap32(BamSubtract(ang\Raw, thing\Angle) + #SPRITEPROJ_RotationBias)
    ; Exact (raw >> 29): PeekL reads the low unsigned 32 bits as a signed Long,
    ; arithmetic shift then +8 & 7 recovers the unsigned 3-bit rotation.
    rotLow = PeekL(@rot)
    rotation = (((rotLow >> #SPRITEPROJ_ROTATION_SHIFT) + 8) & 7) + 1
    If rotation < 1 Or rotation > 8
      SpriteProjectSetError("Sprite rotation selection escaped 1..8.")
      ProcedureReturn -1
    EndIf
  Else
    rotation = 1
  EndIf
  If SpriteFrameGet(*Set\FrameSets + Int(thing\SpriteIndex) * SizeOf(SpriteFrameSet),
                    thing\FrameIndex, rotation, @wadIndex, @flip) = #False
    SpriteProjectSetError("Sprite frame selection failed: " + SpriteLastError())
    ProcedureReturn -1
  EndIf
  If wadIndex <= 0
    SpriteProjectSetError("Sprite frame resolved an invalid WAD lump index.")
    ProcedureReturn -1
  EndIf
  If SpriteRequestAdd(*Set, wadIndex, @header, @slot) = #False
    ProcedureReturn -1
  EndIf
  If SpriteRequestHeader(*Set, slot, @header) = #False
    ProcedureReturn -1
  EndIf
  If header\WadIndex <> wadIndex
    SpriteProjectSetError("Sprite selected PATCH header identity disagrees with its slot.")
    ProcedureReturn -1
  EndIf

  widthFixed = FixedWrap32Low(Int(header\Width) << #FRACBITS)
  spriteOffset = FixedWrap32Low(Int(header\LeftOffset) << #FRACBITS)
  tx = SpriteSubLow(tx, spriteOffset)
  x1 = (Int(CenterXFixed) + Int(FixedMul(tx, xscale))) >> #FRACBITS
  If x1 >= #SPRITEPROJ_ViewWidth
    *Set\RejectedOffRight + 1
    *Out\l = #SPRITEPROJ_RejectOffRight
    ProcedureReturn 0
  EndIf
  tx = SpriteAddLow(tx, widthFixed)
  x2 = ((Int(CenterXFixed) + Int(FixedMul(tx, xscale))) >> #FRACBITS) - 1
  If x2 < 0
    *Set\RejectedOffLeft + 1
    *Out\l = #SPRITEPROJ_RejectOffLeft
    ProcedureReturn 0
  EndIf
  If x1 < 0
    clippedX1 = 0
  Else
    clippedX1 = x1
  EndIf
  If x2 >= #SPRITEPROJ_ViewWidth
    clippedX2 = #SPRITEPROJ_ViewWidth - 1
  Else
    clippedX2 = x2
  EndIf
  If clippedX1 > clippedX2
    *Set\RejectedEmpty + 1
    *Out\l = #SPRITEPROJ_RejectEmptyRange
    ProcedureReturn 0
  EndIf

  iscale = FixedDiv(#FRACUNIT, xscale)
  If iscale <= 0
    *Set\RejectedBadScale + 1
    *Out\l = #SPRITEPROJ_RejectBadScale
    ProcedureReturn 0
  EndIf
  If flip <> 0
    startFrac = widthFixed - 1
    xiscale = FixedWrap32Low(-Int(iscale))
  Else
    startFrac = 0
    xiscale = iscale
  EndIf
  If clippedX1 > x1
    delta = SpriteSubLow(clippedX1, x1)
    startFrac = SpriteAddLow(startFrac, FixedWrap32Low(Int(xiscale) * Int(delta)))
  EndIf

  topFixed = FixedWrap32Low(Int(header\TopOffset) << #FRACBITS)
  gzt = SpriteAddLow(thing\Z, topFixed)
  textureMid = SpriteSubLow(gzt, ViewZ)

  fullbright = Bool((thing\Flags & #THINGVIS_MF_SHADOW) = 0 And thing\Fullbright <> 0)
  shadow = Bool((thing\Flags & #THINGVIS_MF_SHADOW) <> 0)
  If shadow <> 0
    lightNum = 0
    scaleIndex = 0
  ElseIf fullbright <> 0
    lightNum = 0
    scaleIndex = 0
  Else
    lightNum = (Int(thing\SectorLight) >> #SPRITEPROJ_LightSegShift)
    If lightNum < 0
      lightNum = 0
    ElseIf lightNum >= #SPRITEPROJ_LightLevels
      lightNum = #SPRITEPROJ_LightLevels - 1
    EndIf
    scaleIndex = Int(xscale) >> #SPRITEPROJ_LightScaleShift
    If scaleIndex < 0
      scaleIndex = 0
    ElseIf scaleIndex >= #SPRITEPROJ_MaxLightScale
      scaleIndex = #SPRITEPROJ_MaxLightScale - 1
    EndIf
  EndIf

  If *Set\Visible >= *Set\Capacity
    SpriteProjectSetError("Sprite visible-record budget is exceeded.")
    ProcedureReturn -1
  EndIf
  *rec = *Set\Records + Int(*Set\Visible) * SizeOf(SpriteVisRecord)
  *rec\ThingOrdinal = thing\Ordinal
  *rec\ProjectionOrdinal = *Set\Visible
  *rec\Sector = thing\Sector
  *rec\Subsector = thing\Subsector
  *rec\PatchWadIndex = wadIndex
  *rec\PatchSlot = slot
  *rec\Flip = flip
  *rec\X1Unclipped = x1
  *rec\X2Unclipped = x2
  *rec\X1 = clippedX1
  *rec\X2 = clippedX2
  *rec\GX = thing\X
  *rec\GY = thing\Y
  *rec\GZ = thing\Z
  *rec\GZT = gzt
  *rec\Scale = xscale
  *rec\TextureMid = textureMid
  *rec\StartFrac = startFrac
  *rec\Xiscale = xiscale
  *rec\Width = header\Width
  *rec\Height = header\Height
  *rec\LeftOffset = header\LeftOffset
  *rec\TopOffset = header\TopOffset
  *rec\LightNum = lightNum
  *rec\ScaleIndex = scaleIndex
  *rec\MapIndex = -1
  *rec\Fullbright = fullbright
  *rec\Shadow = shadow
  *rec\FrameIndex = thing\FrameIndex
  *rec\Rotation = rotation
  *rec\Flags = thing\Flags
  *Set\Visible + 1
  *Out\l = #SPRITEPROJ_RejectNone
  ProcedureReturn 1
EndProcedure

; Stable ascending-scale merge sort. Ties take the left run, preserving the
; projection/collection ordinal exactly (source strict bestscale comparison).
Procedure.i SpriteSortVisible(*Set.SpriteVisSet)
  Protected width.l = 1
  Protected i.l
  Protected left.l
  Protected mid.l
  Protected right.l
  Protected a.l
  Protected b.l
  Protected outIndex.l
  Protected *src.Long
  Protected *dst.Long
  Protected *swap.Long
  Protected leftScale.l
  Protected rightScale.l
  Protected *leftRec.SpriteVisRecord
  Protected *rightRec.SpriteVisRecord

  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite sort: visible set is not ready.")
    ProcedureReturn #False
  EndIf
  For i = 0 To *Set\Visible - 1
    PokeL(*Set\Order + Int(i) * SizeOf(Long), i)
    PokeL(*Set\SortTemp + Int(i) * SizeOf(Long), i)
  Next
  If *Set\Visible <= 1
    ProcedureReturn #True
  EndIf
  While width < *Set\Visible
    i = 0
    While i < *Set\Visible
      left = i
      mid = i + width
      If mid > *Set\Visible
        mid = *Set\Visible
      EndIf
      right = i + width * 2
      If right > *Set\Visible
        right = *Set\Visible
      EndIf
      a = left
      b = mid
      outIndex = left
      While a < mid And b < right
        *leftRec = *Set\Records +
                   Int(PeekL(*Set\Order + Int(a) * SizeOf(Long))) * SizeOf(SpriteVisRecord)
        *rightRec = *Set\Records +
                    Int(PeekL(*Set\Order + Int(b) * SizeOf(Long))) * SizeOf(SpriteVisRecord)
        leftScale = *leftRec\Scale
        rightScale = *rightRec\Scale
        If leftScale <= rightScale
          PokeL(*Set\SortTemp + Int(outIndex) * SizeOf(Long),
                PeekL(*Set\Order + Int(a) * SizeOf(Long)))
          a + 1
        Else
          PokeL(*Set\SortTemp + Int(outIndex) * SizeOf(Long),
                PeekL(*Set\Order + Int(b) * SizeOf(Long)))
          b + 1
        EndIf
        outIndex + 1
      Wend
      While a < mid
        PokeL(*Set\SortTemp + Int(outIndex) * SizeOf(Long),
              PeekL(*Set\Order + Int(a) * SizeOf(Long)))
        a + 1
        outIndex + 1
      Wend
      While b < right
        PokeL(*Set\SortTemp + Int(outIndex) * SizeOf(Long),
              PeekL(*Set\Order + Int(b) * SizeOf(Long)))
        b + 1
        outIndex + 1
      Wend
      i = right
    Wend
    *swap = *Set\Order
    *Set\Order = *Set\SortTemp
    *Set\SortTemp = *swap
    width = width * 2
  Wend
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteProjectBuild(*World.WorldThingsResult,
                               *Visits.WorldSectorVisits,
                               *View.WallView,
                               *Projection.Projection,
                               *Catalog.SpriteCatalog,
                               *Set.SpriteVisSet)
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected heading.q = 0
  Protected viewZ.l = 0
  Protected viewCos.l
  Protected viewSin.l
  Protected width.l = 0
  Protected height.l = 0
  Protected centerX.l = 0
  Protected centerY.l = 0
  Protected centerXFixed.l = 0
  Protected centerYFixed.l = 0
  Protected projectionFixed.l = 0
  Protected focal.l = 0
  Protected fov.l = 0
  Protected capacity.l
  Protected sectorCount.l
  Protected spriteIds.l
  Protected i.l
  Protected sector.l = 0
  Protected thingIndex.l
  Protected recordBytes.q
  Protected orderBytes.q
  Protected requestBytes.q
  Protected frameSetBytes.q
  Protected builtBytes.q
  Protected totalBytes.q
  Protected projectResult.i
  Protected reject.l = 0

  SpriteProjectSetError("")
  If *Set = 0
    SpriteProjectSetError("Sprite visible-set build: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If SpriteVisSetReset(*Set) = #False
    ProcedureReturn #False
  EndIf
  If *World = 0 Or WorldThingsIsValid(*World) = #False
    SpriteProjectSetError("Sprite visible-set build: world things are not ready.")
    ProcedureReturn #False
  EndIf
  If *Visits = 0 Or WorldSectorVisitsIsValid(*Visits) = #False
    SpriteProjectSetError("Sprite visible-set build: sector visits are not ready.")
    ProcedureReturn #False
  EndIf
  If *View = 0 Or WallViewIsValid(*View) = #False
    SpriteProjectSetError("Sprite visible-set build: wall view is not ready.")
    ProcedureReturn #False
  EndIf
  If *Projection = 0 Or ProjectionIsValid(*Projection) = #False
    SpriteProjectSetError("Sprite visible-set build: projection is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Catalog = 0 Or *Catalog\Magic <> #SPRITE_CatalogMagic
    SpriteProjectSetError("Sprite visible-set build: sprite catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  If WallViewGet(*View, @cameraX, @cameraY, @heading, @viewZ) = #False
    SpriteProjectSetError("Sprite visible-set build: " + WallViewLastError())
    ProcedureReturn #False
  EndIf
  If ProjectionGetConstants(*Projection, @width, @height, @centerX, @centerY,
                            @centerXFixed, @centerYFixed, @projectionFixed,
                            @focal, @fov) = #False
    SpriteProjectSetError("Sprite visible-set build: projection constants failed: " +
                          ProjectionLastError())
    ProcedureReturn #False
  EndIf
  If width <> #SPRITEPROJ_ViewWidth Or height <> #SPRITEPROJ_ViewHeight
    SpriteProjectSetError("Sprite visible-set build: projection is not canonical 320x200.")
    ProcedureReturn #False
  EndIf
  viewCos = BamCos(heading)
  viewSin = BamSin(heading)

  capacity = *World\Admitted
  sectorCount = *World\SectorCount
  spriteIds = #THINGVIS_SpriteIdCount
  If capacity < 0 Or capacity > #SPRITEPROJ_MaxVisible
    SpriteProjectSetError("Sprite visible-set build: admitted object count exceeds the budget.")
    ProcedureReturn #False
  EndIf
  If spriteIds <= 0 Or spriteIds > #WORLDTHINGS_MaxObjects
    SpriteProjectSetError("Sprite visible-set build: generated sprite-id count is invalid.")
    ProcedureReturn #False
  EndIf

  recordBytes = Int(capacity) * Int(SizeOf(SpriteVisRecord))
  orderBytes = Int(capacity) * Int(SizeOf(Long))
  requestBytes = Int(capacity) * Int(SizeOf(Long))
  frameSetBytes = Int(spriteIds) * Int(SizeOf(SpriteFrameSet))
  builtBytes = Int(spriteIds)
  totalBytes = recordBytes + orderBytes * 2 + requestBytes +
               Int(capacity) * Int(SizeOf(SpritePatchHeader)) +
               frameSetBytes + builtBytes
  If capacity > 0 And recordBytes > #SPRITEPROJ_MaxRecordBytes
    SpriteProjectSetError("Sprite visible-set build: record byte budget exceeded.")
    ProcedureReturn #False
  EndIf
  If totalBytes < 0 Or totalBytes > #SPRITEPROJ_MaxCombinedBytes
    SpriteProjectSetError("Sprite visible-set build: combined sprite-work budget exceeded.")
    ProcedureReturn #False
  EndIf

  If capacity > 0
    *Set\Records = AllocateMemory(recordBytes)
    *Set\Order = AllocateMemory(orderBytes)
    *Set\SortTemp = AllocateMemory(orderBytes)
    *Set\RequestWad = AllocateMemory(requestBytes)
    *Set\RequestHeaders = AllocateMemory(Int(capacity) * SizeOf(SpritePatchHeader))
    If *Set\Records = 0 Or *Set\Order = 0 Or *Set\SortTemp = 0 Or
       *Set\RequestWad = 0 Or *Set\RequestHeaders = 0
      SpriteProjectSetError("Sprite visible-set build: out of memory for visible records.")
      SpriteVisSetReset(*Set)
      ProcedureReturn #False
    EndIf
  EndIf
  *Set\FrameSets = AllocateMemory(frameSetBytes)
  *Set\FrameSetBuilt = AllocateMemory(builtBytes)
  If *Set\FrameSets = 0 Or *Set\FrameSetBuilt = 0
    SpriteProjectSetError("Sprite visible-set build: out of memory for frame sets.")
    SpriteVisSetReset(*Set)
    ProcedureReturn #False
  EndIf
  FillMemory(*Set\FrameSets, Int(frameSetBytes), 0)
  FillMemory(*Set\FrameSetBuilt, Int(builtBytes), 0)

  *Set\Magic = #SPRITEPROJ_Magic
  *Set\Capacity = capacity
  *Set\RequestCapacity = capacity
  *Set\FrameSetCapacity = spriteIds
  *Set\RecordBytes = recordBytes
  *Set\OrderBytes = orderBytes
  *Set\RequestBytes = requestBytes
  *Set\FrameSetBytes = frameSetBytes
  *Set\TotalBytes = totalBytes
  *Set\PeakBytes = totalBytes
  *Set\Allocations = 2 + Bool(capacity > 0) * 5

  For i = 0 To *Visits\UniqueSectors - 1
    If WorldSectorVisitsGet(*Visits, i, @sector) = #False
      SpriteVisSetReset(*Set)
      ProcedureReturn #False
    EndIf
    thingIndex = WorldThingsSectorHead(*World, sector)
    If thingIndex = -2
      SpriteProjectSetError("Sprite visible-set build: sector head read failed: " +
                            WorldThingsLastError())
      SpriteVisSetReset(*Set)
      ProcedureReturn #False
    EndIf
    While thingIndex >= 0
      *Set\Projected + 1
      projectResult = SpriteProjectOne(*Set, *World, thingIndex,
                                       cameraX, cameraY, viewZ, viewCos, viewSin,
                                       centerXFixed, projectionFixed, *Catalog,
                                       @reject)
      If projectResult < 0
        SpriteVisSetReset(*Set)
        ProcedureReturn #False
      EndIf
      thingIndex = WorldThingsNextInSector(*World, thingIndex)
      If thingIndex = -2
        SpriteProjectSetError("Sprite visible-set build: sector next read failed: " +
                              WorldThingsLastError())
        SpriteVisSetReset(*Set)
        ProcedureReturn #False
      EndIf
    Wend
  Next
  *Set\Ready = 1
  If SpriteSortVisible(*Set) = #False
    SpriteVisSetReset(*Set)
    ProcedureReturn #False
  EndIf
  gSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteVisSetCount(*Set.SpriteVisSet)
  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite visible-set is not ready.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Set\Visible
EndProcedure

Procedure.i SpriteVisSetGetSorted(*Set.SpriteVisSet, Index.l, *Out.SpriteVisRecord)
  Protected recordIndex.l

  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite visible-set is not ready.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= *Set\Visible Or *Set\Order = 0
    SpriteProjectSetError("Sprite sorted index is outside the visible range.")
    ProcedureReturn #False
  EndIf
  If *Out = 0
    SpriteProjectSetError("Sprite sorted record output pointer is null.")
    ProcedureReturn #False
  EndIf
  recordIndex = PeekL(*Set\Order + Int(Index) * SizeOf(Long))
  If recordIndex < 0 Or recordIndex >= *Set\Visible
    SpriteProjectSetError("Sprite sort order references an invalid record.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Set\Records + Int(recordIndex) * SizeOf(SpriteVisRecord), *Out,
             Int(SizeOf(SpriteVisRecord)))
  gSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteVisSetGetStats(*Set.SpriteVisSet,
                                 *Projected.Long, *Visible.Long, *Capacity.Long,
                                 *RejectedNear.Long, *RejectedSide.Long,
                                 *RejectedOffRight.Long, *RejectedOffLeft.Long,
                                 *RejectedEmpty.Long, *RejectedBadScale.Long,
                                 *RejectedBadPatch.Long,
                                 *RequestCount.Long,
                                 *FrameSetCount.Long,
                                 *RecordBytes.Quad, *TotalBytes.Quad,
                                 *PeakBytes.Quad, *Allocations.Long)
  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite visible-set is not ready.")
    ProcedureReturn #False
  EndIf
  If *Projected <> 0
    PokeL(*Projected, *Set\Projected)
  EndIf
  If *Visible <> 0
    PokeL(*Visible, *Set\Visible)
  EndIf
  If *Capacity <> 0
    PokeL(*Capacity, *Set\Capacity)
  EndIf
  If *RejectedNear <> 0
    PokeL(*RejectedNear, *Set\RejectedNear)
  EndIf
  If *RejectedSide <> 0
    PokeL(*RejectedSide, *Set\RejectedSide)
  EndIf
  If *RejectedOffRight <> 0
    PokeL(*RejectedOffRight, *Set\RejectedOffRight)
  EndIf
  If *RejectedOffLeft <> 0
    PokeL(*RejectedOffLeft, *Set\RejectedOffLeft)
  EndIf
  If *RejectedEmpty <> 0
    PokeL(*RejectedEmpty, *Set\RejectedEmpty)
  EndIf
  If *RejectedBadScale <> 0
    PokeL(*RejectedBadScale, *Set\RejectedBadScale)
  EndIf
  If *RejectedBadPatch <> 0
    PokeL(*RejectedBadPatch, *Set\RejectedBadPatch)
  EndIf
  If *RequestCount <> 0
    PokeL(*RequestCount, *Set\RequestCount)
  EndIf
  If *FrameSetCount <> 0
    PokeL(*FrameSetCount, *Set\FrameSetCount)
  EndIf
  If *RecordBytes <> 0
    PokeQ(*RecordBytes, *Set\RecordBytes)
  EndIf
  If *TotalBytes <> 0
    PokeQ(*TotalBytes, *Set\TotalBytes)
  EndIf
  If *PeakBytes <> 0
    PokeQ(*PeakBytes, *Set\PeakBytes)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Set\Allocations)
  EndIf
  gSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

; Selected-patch request list for SpritePatchCacheBuild. The pointer is borrowed
; read-only for that call and never retained by the cache. Native pointer width.
Procedure.i SpriteVisSetRequestPtr(*Set.SpriteVisSet)
  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite visible-set is not ready.")
    ProcedureReturn 0
  EndIf
  ProcedureReturn *Set\RequestWad
EndProcedure

Procedure.i SpriteVisSetRequestCount(*Set.SpriteVisSet)
  If SpriteVisSetIsValid(*Set) = #False
    SpriteProjectSetError("Sprite visible-set is not ready.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Set\RequestCount
EndProcedure

CompilerEndIf
