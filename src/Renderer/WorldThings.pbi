; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-04 static world-thing preparation from Linux Doom 1.10:
;   p_setup.c:P_LoadThings, p_mobj.c:P_SpawnMapThing/P_SpawnMobj,
;   p_maputl.c:P_SetThingPosition, r_bsp.c:R_AddSprites,
;   r_main.c:R_PointInSubsector, info.c/info.h.
;
; Scope: single-player Ultra-Violence static preview. Only THINGS with the
; source skill bit 4 and without the multiplayer bit are admitted. Types 1..4
; (player starts) and 11 (deathmatch start) are not world objects. Commercial-
; only Doom II types are rejected explicitly instead of emulating P_LoadThings'
; accidental early break on non-commercial games. Unknown map-placeable types are
; a hard diagnostic, matching the source I_Error path.
;
; Source linkage order is preserved: P_SetThingPosition inserts each admitted
; mobj at the head of sec->thinglist, so walking the owned head/next list yields
; reverse THINGS order inside a sector. Distinct things at identical coordinates
; remain distinct.
;
; All arithmetic is checked before publication; no WAD pointer or WAD read is
; retained. The result owns two bounded arrays (things and sector heads).
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_WORLDTHINGS_PBI, #PB_Constant) = 0

#DOOMPB_WORLDTHINGS_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Game/ThingVisualDefs.pbi"
XIncludeFile "../Map/MapLevel.pbi"
XIncludeFile "Geometry.pbi"

#WORLDTHINGS_Magic = $57544831
#WORLDTHINGS_MaxObjects = 65536
#WORLDTHINGS_MaxSectors = 65536
#WORLDTHINGS_MaxSectorListBytes = 67108864
#WORLDTHINGS_MaxObjectBytes = 67108864
#WORLDTHINGS_MaxCombinedBytes = 134217728
#WORLDTHINGS_MaxNodeSteps = 65536

; Filter/rejection classes. Counters are per build; no silent skip exists.
#WORLDTHINGS_FilterStart = 1
#WORLDTHINGS_FilterDeathmatchStart = 2
#WORLDTHINGS_FilterMultiplayer = 3
#WORLDTHINGS_FilterSkill = 4
#WORLDTHINGS_FilterNoSector = 5
#WORLDTHINGS_RejectNonpositive = 6
#WORLDTHINGS_RejectCommercialOnly = 7

Structure WorldThing
  Ordinal.l
  Type.l
  DefIndex.l
  SpriteIndex.l
  SpriteChars.l
  SpawnState.l
  FrameIndex.l
  Fullbright.l
  Flags.l
  HeightFixed.l
  RadiusFixed.l
  X.l
  Y.l
  Z.l
  Angle.q
  Subsector.l
  Sector.l
  SectorLight.l
  Listed.l
  NextInSector.l
EndStructure

Structure WorldThingsResult
  Magic.l
  Ready.l
  ThingCount.l
  Admitted.l
  Listed.l
  SectorCount.l
  Capacity.l
  FilteredStart.l
  FilteredDeathmatchStart.l
  FilteredMultiplayer.l
  FilteredSkill.l
  FilteredNoSector.l
  RejectedNonpositive.l
  RejectedCommercialOnly.l
  *Things.WorldThing
  *SectorHeads.Long
  *SectorCounts.Long
  ObjectBytes.q
  SectorBytes.q
  TotalBytes.q
  PeakBytes.q
  Allocations.l
EndStructure

Global gWorldThings_LastError.s = ""

Procedure WorldThingsSetError(Message.s)
  gWorldThings_LastError = Message
EndProcedure

Procedure.s WorldThingsLastError()
  ProcedureReturn gWorldThings_LastError
EndProcedure

Procedure.i WorldThingsIsValid(*Result.WorldThingsResult)
  ProcedureReturn Bool(*Result <> 0 And *Result\Magic = #WORLDTHINGS_Magic And
                        *Result\Ready <> 0)
EndProcedure

Procedure.i WorldThingsReset(*Result.WorldThingsResult)
  If *Result = 0
    WorldThingsSetError("World-things result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Result\Magic = #WORLDTHINGS_Magic
    If *Result\Things <> 0
      FreeMemory(*Result\Things)
    EndIf
    If *Result\SectorHeads <> 0
      FreeMemory(*Result\SectorHeads)
    EndIf
    If *Result\SectorCounts <> 0
      FreeMemory(*Result\SectorCounts)
    EndIf
  ElseIf *Result\Magic <> 0
    WorldThingsSetError("World-things result has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Result\Things <> 0 Or *Result\SectorHeads <> 0 Or *Result\SectorCounts <> 0
    WorldThingsSetError("World-things result has unexplained owned pointers without a Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Result, Int(SizeOf(WorldThingsResult)), 0)
  *Result\Magic = #WORLDTHINGS_Magic
  ProcedureReturn #True
EndProcedure

; C truncation toward zero for mthing->angle / 45 without floating point.
Procedure.l WorldThingsTruncDiv45(Angle.l)
  Protected negative.i = Bool(Angle < 0)
  Protected magnitude.q = Angle
  Protected quotient.l = 0

  If negative
    magnitude = -magnitude
  EndIf
  While magnitude >= 45
    magnitude - 45
    quotient + 1
  Wend
  If negative
    quotient = -quotient
  EndIf
  ProcedureReturn quotient
EndProcedure

; Bounded R_PointInSubsector equivalent. See RenderMain.pbi for the same source
; algorithm; this copy keeps WorldThings independent of the wall orchestrator.
Procedure.i WorldPointInSubsectorChecked(*Level.MapLevel, X.l, Y.l,
                                         *SubsectorIndex.Long)
  Protected rootIsSubsector.l = 0
  Protected rootIndex.l = 0
  Protected nodeCount.l
  Protected subCount.l
  Protected currentNode.l
  Protected nodeSteps.l = 0
  Protected nodeX.l = 0
  Protected nodeY.l = 0
  Protected nodeDX.l = 0
  Protected nodeDY.l = 0
  Protected child0.l = 0
  Protected child1.l = 0
  Protected rawChild.l
  Protected leafIndex.l
  Protected side.l = 0
  Protected fixedOriginX.l = 0
  Protected fixedOriginY.l = 0
  Protected fixedDX.l = 0
  Protected fixedDY.l = 0

  WorldThingsSetError("")
  If *SubsectorIndex = 0
    WorldThingsSetError("World subsector lookup: result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    WorldThingsSetError("World subsector lookup: map level is not ready.")
    ProcedureReturn #False
  EndIf
  nodeCount = MapNodesCount(@*Level\Nodes)
  subCount = MapSubsectorsCount(@*Level\Subsectors)
  If nodeCount < 0 Or subCount <= 0
    WorldThingsSetError("World subsector lookup: NODES/SSECTORS sets are not initialized.")
    ProcedureReturn #False
  EndIf
  If MapLevelGetBspRoot(*Level, @rootIsSubsector, @rootIndex) = #False
    WorldThingsSetError("World subsector lookup: BSP root read failed: " + MapLevelLastError())
    ProcedureReturn #False
  EndIf
  If rootIsSubsector <> 0
    If rootIndex < 0 Or rootIndex >= subCount
      WorldThingsSetError("World subsector lookup: root leaf is outside SSECTORS.")
      ProcedureReturn #False
    EndIf
    *SubsectorIndex\l = rootIndex
    ProcedureReturn #True
  EndIf
  If nodeCount = 0
    WorldThingsSetError("World subsector lookup: zero-node map has no leaf root.")
    ProcedureReturn #False
  EndIf
  currentNode = rootIndex
  If currentNode < 0 Or currentNode >= nodeCount
    WorldThingsSetError("World subsector lookup: node root is outside NODES.")
    ProcedureReturn #False
  EndIf

  While nodeSteps <= nodeCount And nodeSteps <= #WORLDTHINGS_MaxNodeSteps
    If MapNodesGet(@*Level\Nodes, currentNode, @nodeX, @nodeY, @nodeDX, @nodeDY,
                   0, 0, 0, 0, 0, 0, 0, 0, @child0, @child1) = #False
      WorldThingsSetError("World subsector lookup cannot read node " + Str(currentNode) +
                          ": " + MapDecodeLastError())
      ProcedureReturn #False
    EndIf
    If FixedFromIntChecked(nodeX, @fixedOriginX) = #False Or
       FixedFromIntChecked(nodeY, @fixedOriginY) = #False Or
       FixedFromIntChecked(nodeDX, @fixedDX) = #False Or
       FixedFromIntChecked(nodeDY, @fixedDY) = #False
      WorldThingsSetError("World subsector lookup node fixed conversion failed: " +
                          FixedLastError())
      ProcedureReturn #False
    EndIf
    If GeometryPointOnNodeSideChecked(X, Y, fixedOriginX, fixedOriginY,
                                      fixedDX, fixedDY, @side) = #False
      WorldThingsSetError("World subsector lookup node-side primitive failed: " +
                          GeometryLastError())
      ProcedureReturn #False
    EndIf
    If side = 0
      rawChild = child0
    Else
      rawChild = child1
    EndIf
    If (rawChild & #MAP_NF_SUBSECTOR) <> 0
      leafIndex = rawChild & $7FFF
      If leafIndex < 0 Or leafIndex >= subCount
        WorldThingsSetError("World subsector lookup child leaf is outside SSECTORS.")
        ProcedureReturn #False
      EndIf
      *SubsectorIndex\l = leafIndex
      ProcedureReturn #True
    EndIf
    If rawChild < 0 Or rawChild >= nodeCount
      WorldThingsSetError("World subsector lookup child is outside NODES.")
      ProcedureReturn #False
    EndIf
    currentNode = rawChild
    nodeSteps + 1
  Wend
  WorldThingsSetError("World subsector lookup exceeded the node budget (cycle or corrupt target).")
  ProcedureReturn #False
EndProcedure

; Doom II commercial-only types from P_LoadThings' non-commercial switch.
Procedure.i WorldThingsIsCommercialOnly(Type.l)
  Select Type
    Case 68, 64, 88, 89, 69, 67, 71, 65, 66, 84
      ProcedureReturn #True
  EndSelect
  ProcedureReturn #False
EndProcedure

Procedure.i WorldThingsBuild(*Level.MapLevel, *Result.WorldThingsResult)
  Protected thingCount.l
  Protected sectorCount.l
  Protected i.l
  Protected ordinal.l
  Protected x.l = 0
  Protected y.l = 0
  Protected mapAngle.l = 0
  Protected thingType.l = 0
  Protected options.l = 0
  Protected def.ThingVisualDef
  Protected defIndex.l
  Protected subsector.l = 0
  Protected sector.l = 0
  Protected floorHeight.l = 0
  Protected ceilingHeight.l = 0
  Protected lightLevel.l = 0
  Protected fixedX.l = 0
  Protected fixedY.l = 0
  Protected z.q
  Protected angleQuotient.l
  Protected *things.WorldThing
  Protected *head.Long
  Protected *counts.Long
  Protected objectBytes.q
  Protected sectorBytes.q
  Protected totalBytes.q
  Protected admitted.l = 0
  Protected listed.l = 0
  Protected filteredStart.l = 0
  Protected filteredDeathmatch.l = 0
  Protected filteredMultiplayer.l = 0
  Protected filteredSkill.l = 0
  Protected filteredNoSector.l = 0
  Protected rejectedNonpositive.l = 0
  Protected rejectedCommercial.l = 0
  Protected listIndex.l

  WorldThingsSetError("")
  If *Result = 0
    WorldThingsSetError("World-things result pointer is null.")
    ProcedureReturn #False
  EndIf
  If WorldThingsReset(*Result) = #False
    ProcedureReturn #False
  EndIf
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    WorldThingsSetError("World-things build: map level is not ready.")
    ProcedureReturn #False
  EndIf
  thingCount = MapThingsCount(@*Level\Things)
  If thingCount < 0
    WorldThingsSetError("World-things build: THINGS set is not initialized.")
    ProcedureReturn #False
  EndIf
  If thingCount > #WORLDTHINGS_MaxObjects
    WorldThingsSetError("World-things build: THINGS count " + Str(thingCount) +
                        " exceeds the " + Str(#WORLDTHINGS_MaxObjects) + " object budget.")
    ProcedureReturn #False
  EndIf
  sectorCount = MapSectorsCount(@*Level\Sectors)
  If sectorCount <= 0 Or sectorCount > #WORLDTHINGS_MaxSectors
    WorldThingsSetError("World-things build: SECTORS count is outside 1.." +
                        Str(#WORLDTHINGS_MaxSectors) + ".")
    ProcedureReturn #False
  EndIf

  objectBytes = Int(thingCount) * Int(SizeOf(WorldThing))
  sectorBytes = Int(sectorCount) * Int(SizeOf(Long)) * 2
  totalBytes = objectBytes + sectorBytes
  If thingCount > 0 And (objectBytes <= 0 Or objectBytes > #WORLDTHINGS_MaxObjectBytes)
    WorldThingsSetError("World-things build: object metadata byte budget is exceeded.")
    ProcedureReturn #False
  EndIf
  If sectorBytes <= 0 Or sectorBytes > #WORLDTHINGS_MaxSectorListBytes Or
     totalBytes > #WORLDTHINGS_MaxCombinedBytes
    WorldThingsSetError("World-things build: sector-list/combined byte budget is exceeded.")
    ProcedureReturn #False
  EndIf

  If thingCount > 0
    *Result\Things = AllocateMemory(objectBytes)
    If *Result\Things = 0
      WorldThingsSetError("World-things build: out of memory for object metadata.")
      ProcedureReturn #False
    EndIf
    FillMemory(*Result\Things, Int(objectBytes), 0)
  EndIf
  *Result\SectorHeads = AllocateMemory(sectorBytes / 2)
  *Result\SectorCounts = AllocateMemory(sectorBytes / 2)
  If *Result\SectorHeads = 0 Or *Result\SectorCounts = 0
    WorldThingsSetError("World-things build: out of memory for sector lists.")
    WorldThingsReset(*Result)
    ProcedureReturn #False
  EndIf
  FillMemory(*Result\SectorHeads, Int(sectorBytes / 2), $FF)
  FillMemory(*Result\SectorCounts, Int(sectorBytes / 2), 0)

  *Result\Magic = #WORLDTHINGS_Magic
  *Result\ThingCount = thingCount
  *Result\SectorCount = sectorCount
  *Result\Capacity = thingCount
  *Result\ObjectBytes = objectBytes
  *Result\SectorBytes = sectorBytes
  *Result\TotalBytes = totalBytes
  *Result\PeakBytes = totalBytes
  *Result\Allocations = 2 + Bool(thingCount > 0)

  For ordinal = 0 To thingCount - 1
    If MapThingsGet(@*Level\Things, ordinal, @x, @y, @mapAngle, @thingType,
                    @options) = #False
      WorldThingsSetError("World-things build: THINGS ordinal " + Str(ordinal) +
                          " cannot be read: " + MapDecodeLastError())
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf

    ; P_LoadThings excludes these before P_SpawnMapThing, but the original also
    ; stops the whole loop. We reject the one item explicitly and continue.
    If WorldThingsIsCommercialOnly(thingType)
      rejectedCommercial + 1
      Continue
    EndIf

    ; Type 11 deathmatch starts are recorded by the source and never spawned.
    If thingType = 11
      filteredDeathmatch + 1
      Continue
    EndIf

    ; Types 1..4 are player starts, not world sprites. Nonpositive types have no
    ; valid playerstarts[] slot; reject them explicitly rather than emulate the
    ; source's out-of-bounds player array access.
    If thingType >= 1 And thingType <= 4
      filteredStart + 1
      Continue
    EndIf
    If thingType <= 0
      rejectedNonpositive + 1
      Continue
    EndIf

    ; Single-player means !netgame; bit 16 is the multiplayer-only option.
    If (options & 16) <> 0
      filteredMultiplayer + 1
      Continue
    EndIf

    ; Ultra-Violence = skill bit 1<<(sk_hard-1) = 4.
    If (options & 4) = 0
      filteredSkill + 1
      Continue
    EndIf

    defIndex = ThingVisualDefsFindDoomedNum(thingType, @def)
    If defIndex < 0
      WorldThingsSetError("World-things build: unknown map-placeable THINGS type " +
                          Str(thingType) + " at (" + Str(x) + ", " + Str(y) +
                          "), ordinal " + Str(ordinal) + ".")
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf

    If FixedFromIntChecked(x, @fixedX) = #False Or
       FixedFromIntChecked(y, @fixedY) = #False
      WorldThingsSetError("World-things build: THINGS " + Str(ordinal) +
                          " fixed conversion failed: " + FixedLastError())
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf

    If WorldPointInSubsectorChecked(*Level, fixedX, fixedY, @subsector) = #False
      WorldThingsSetError("World-things build: THINGS " + Str(ordinal) +
                          " subsector lookup failed: " + WorldThingsLastError())
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf
    sector = MapLevelGetSubsectorSector(*Level, subsector)
    If sector < 0 Or sector >= sectorCount
      WorldThingsSetError("World-things build: THINGS " + Str(ordinal) +
                          " resolved an invalid sector.")
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf
    If MapSectorsGet(@*Level\Sectors, sector, @floorHeight, @ceilingHeight,
                     @lightLevel, 0, 0) = #False
      WorldThingsSetError("World-things build: sector " + Str(sector) +
                          " cannot be read: " + MapDecodeLastError())
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf

    ; ONFLOORZ -> floorheight; ONCEILINGZ -> ceilingheight - info.height. This is
    ; the mobjinfo fixed height, never the PATCH top/bottom extent.
    If (def\Flags & #THINGVIS_MF_SPAWNCEILING) <> 0
      z = Int(ceilingHeight) - Int(def\HeightFixed)
    Else
      z = Int(floorHeight)
    EndIf
    If z < #FIXED_MIN Or z > #FIXED_MAX
      WorldThingsSetError("World-things build: THINGS " + Str(ordinal) +
                          " spawn Z overflows signed 32-bit fixed_t.")
      WorldThingsReset(*Result)
      ProcedureReturn #False
    EndIf

    angleQuotient = WorldThingsTruncDiv45(mapAngle)
    *things = *Result\Things + Int(admitted) * SizeOf(WorldThing)
    *things\Ordinal = ordinal
    *things\Type = thingType
    *things\DefIndex = defIndex
    *things\SpriteIndex = def\SpriteIndex
    *things\SpriteChars = def\SpriteChars
    *things\SpawnState = def\SpawnState
    *things\FrameIndex = def\FrameIndex
    *things\Fullbright = def\Fullbright
    *things\Flags = def\Flags
    *things\HeightFixed = def\HeightFixed
    *things\RadiusFixed = def\RadiusFixed
    *things\X = fixedX
    *things\Y = fixedY
    *things\Z = Int(z)
    *things\Angle = BamWrap32(Int(#BAM_ANG45) * Int(angleQuotient))
    *things\Subsector = subsector
    *things\Sector = sector
    *things\SectorLight = lightLevel
    *things\NextInSector = -1

    ; P_SetThingPosition links normal objects at the head of the sector list.
    If (def\Flags & #THINGVIS_MF_NOSECTOR) = 0
      *things\Listed = 1
      listIndex = admitted
      *head = *Result\SectorHeads + Int(sector) * SizeOf(Long)
      *things\NextInSector = PeekL(*head)
      PokeL(*head, listIndex)
      *counts = *Result\SectorCounts + Int(sector) * SizeOf(Long)
      PokeL(*counts, PeekL(*counts) + 1)
      listed + 1
    Else
      *things\Listed = 0
      filteredNoSector + 1
    EndIf
    admitted + 1
  Next

  *Result\Admitted = admitted
  *Result\Listed = listed
  *Result\FilteredStart = filteredStart
  *Result\FilteredDeathmatchStart = filteredDeathmatch
  *Result\FilteredMultiplayer = filteredMultiplayer
  *Result\FilteredSkill = filteredSkill
  *Result\FilteredNoSector = filteredNoSector
  *Result\RejectedNonpositive = rejectedNonpositive
  *Result\RejectedCommercialOnly = rejectedCommercial
  *Result\Ready = 1
  gWorldThings_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i WorldThingsCount(*Result.WorldThingsResult)
  If WorldThingsIsValid(*Result) = #False
    WorldThingsSetError("World-things result is not ready.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Result\Admitted
EndProcedure

Procedure.i WorldThingsGet(*Result.WorldThingsResult, Index.l, *Out.WorldThing)
  If WorldThingsIsValid(*Result) = #False
    WorldThingsSetError("World-things result is not ready.")
    ProcedureReturn #False
  EndIf
  If *Out = 0 Or Index < 0 Or Index >= *Result\Admitted Or *Result\Things = 0
    WorldThingsSetError("World-things object index is outside the admitted range.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Result\Things + Int(Index) * SizeOf(WorldThing), *Out,
             Int(SizeOf(WorldThing)))
  gWorldThings_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i WorldThingsSectorHead(*Result.WorldThingsResult, Sector.l)
  If WorldThingsIsValid(*Result) = #False
    WorldThingsSetError("World-things result is not ready.")
    ProcedureReturn -1
  EndIf
  If Sector < 0 Or Sector >= *Result\SectorCount Or *Result\SectorHeads = 0
    WorldThingsSetError("World-things sector index is outside the map.")
    ProcedureReturn -2
  EndIf
  ProcedureReturn PeekL(*Result\SectorHeads + Int(Sector) * SizeOf(Long))
EndProcedure

Procedure.i WorldThingsNextInSector(*Result.WorldThingsResult, Index.l)
  Protected *row.WorldThing

  If WorldThingsIsValid(*Result) = #False
    WorldThingsSetError("World-things result is not ready.")
    ProcedureReturn -1
  EndIf
  If Index < 0 Or Index >= *Result\Admitted Or *Result\Things = 0
    WorldThingsSetError("World-things list index is outside the admitted range.")
    ProcedureReturn -2
  EndIf
  *row = *Result\Things + Int(Index) * SizeOf(WorldThing)
  ProcedureReturn *row\NextInSector
EndProcedure

Procedure.i WorldThingsGetStats(*Result.WorldThingsResult,
                                *ThingCount.Long, *Admitted.Long, *Listed.Long,
                                *SectorCount.Long, *FilteredStart.Long,
                                *FilteredDeathmatch.Long,
                                *FilteredMultiplayer.Long, *FilteredSkill.Long,
                                *FilteredNoSector.Long,
                                *RejectedNonpositive.Long,
                                *RejectedCommercial.Long,
                                *ObjectBytes.Quad, *SectorBytes.Quad,
                                *TotalBytes.Quad, *PeakBytes.Quad,
                                *Allocations.Long)
  If WorldThingsIsValid(*Result) = #False
    WorldThingsSetError("World-things result is not ready.")
    ProcedureReturn #False
  EndIf
  If *ThingCount <> 0
    PokeL(*ThingCount, *Result\ThingCount)
  EndIf
  If *Admitted <> 0
    PokeL(*Admitted, *Result\Admitted)
  EndIf
  If *Listed <> 0
    PokeL(*Listed, *Result\Listed)
  EndIf
  If *SectorCount <> 0
    PokeL(*SectorCount, *Result\SectorCount)
  EndIf
  If *FilteredStart <> 0
    PokeL(*FilteredStart, *Result\FilteredStart)
  EndIf
  If *FilteredDeathmatch <> 0
    PokeL(*FilteredDeathmatch, *Result\FilteredDeathmatchStart)
  EndIf
  If *FilteredMultiplayer <> 0
    PokeL(*FilteredMultiplayer, *Result\FilteredMultiplayer)
  EndIf
  If *FilteredSkill <> 0
    PokeL(*FilteredSkill, *Result\FilteredSkill)
  EndIf
  If *FilteredNoSector <> 0
    PokeL(*FilteredNoSector, *Result\FilteredNoSector)
  EndIf
  If *RejectedNonpositive <> 0
    PokeL(*RejectedNonpositive, *Result\RejectedNonpositive)
  EndIf
  If *RejectedCommercial <> 0
    PokeL(*RejectedCommercial, *Result\RejectedCommercialOnly)
  EndIf
  If *ObjectBytes <> 0
    PokeQ(*ObjectBytes, *Result\ObjectBytes)
  EndIf
  If *SectorBytes <> 0
    PokeQ(*SectorBytes, *Result\SectorBytes)
  EndIf
  If *TotalBytes <> 0
    PokeQ(*TotalBytes, *Result\TotalBytes)
  EndIf
  If *PeakBytes <> 0
    PokeQ(*PeakBytes, *Result\PeakBytes)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Result\Allocations)
  EndIf
  gWorldThings_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
