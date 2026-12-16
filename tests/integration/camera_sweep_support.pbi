; -----------------------------------------------------------------------------
; DoomPB - M4-07 deterministic interior-camera selection support
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Shared by the permanent owner interior-camera sweep and the synthetic unit
; release suite. Candidate selection is purely geometric and happens BEFORE any
; render attempt; a selected tuple is never discarded after a failed render.
; No owner IWAD, commercial data, display or gameplay state is accessed here.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_CAMERASWEEPSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_CAMERASWEEPSUPPORT_PBI = 1

XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/WallView.pbi"

#CSWEEP_MaxLeaves = 64
#CSWEEP_MaxCandidatesPerLeaf = 64
#CSWEEP_MaxCandidateBudget = 4096
#CSWEEP_GridStep = 16
#CSWEEP_ClearanceMin = 8
#CSWEEP_RoomHeightMin = 56
#CSWEEP_ClearanceEpsilon = 0.000000001

Structure CameraSweepSelection
  Magic.l
  Count.l
  X0.l
  Y0.l
  FixedX0.l
  FixedY0.l
  Z0.l
  Floor0.l
  Ceiling0.l
  Leaf0.l
  Sector0.l
  StartSubsector0.l
  X1.l
  Y1.l
  FixedX1.l
  FixedY1.l
  Z1.l
  Floor1.l
  Ceiling1.l
  Leaf1.l
  Sector1.l
  StartSubsector1.l
  DistinctSector.l
  DistinctLeaf.l
  DistinctPosition.l
  MaxLeaves.l
  MaxCandidatesPerLeaf.l
  MaxCandidateBudget.l
  GridStep.l
  MinClearance.l
  MinRoomHeight.l
  LeavesVisited.l
  BudgetUsed.l
  ValidCandidates.l
  RejectedTiny.l
  RejectedNotLeaf.l
  RejectedSector.l
  RejectedRoom.l
  RejectedFloorDomain.l
  RejectedClearance.l
  RejectedStart.l
  RejectedNotInterior.l
EndStructure

; Independent map-unit point/segment perpendicular distance for selection only
; (diagnostic clearance test, not gameplay collision code).
Procedure.d CameraSweepPointSegDistance(px.d, py.d, ax.d, ay.d, bx.d, by.d)
  Protected dx.d = bx - ax
  Protected dy.d = by - ay
  Protected l2.d = dx * dx + dy * dy
  Protected t.d
  Protected cx.d
  Protected cy.d

  If l2 <= 0.0
    ProcedureReturn Sqr((px - ax) * (px - ax) + (py - ay) * (py - ay))
  EndIf
  t = ((px - ax) * dx + (py - ay) * dy) / l2
  If t < 0.0 : t = 0.0 : EndIf
  If t > 1.0 : t = 1.0 : EndIf
  cx = ax + t * dx
  cy = ay + t * dy
  ProcedureReturn Sqr((px - cx) * (px - cx) + (py - cy) * (py - cy))
EndProcedure

; Independent integer R_PointOnSegSide equivalent on map-unit coordinates.
; Returns 0 for the front side, 1 for the back side. Map-unit products fit
; signed 64-bit arithmetic for the vanilla 16-bit map coordinate domain.
Procedure.i CameraSweepPointOnSegSideMap(px.l, py.l, x1.l, y1.l, x2.l, y2.l)
  Protected ldx.q = Int(x2) - Int(x1)
  Protected ldy.q = Int(y2) - Int(y1)
  Protected dx.q
  Protected dy.q
  Protected left.q
  Protected right.q

  If ldx = 0
    If px <= x1
      ProcedureReturn Bool(ldy > 0)
    EndIf
    ProcedureReturn Bool(ldy < 0)
  EndIf
  If ldy = 0
    If py <= y1
      ProcedureReturn Bool(ldx < 0)
    EndIf
    ProcedureReturn Bool(ldx > 0)
  EndIf
  dx = Int(px) - Int(x1)
  dy = Int(py) - Int(y1)
  left = ldy * dx
  right = dy * ldx
  If right < left
    ProcedureReturn 0
  EndIf
  ProcedureReturn 1
EndProcedure

Procedure CameraSweepSelectionReset(*Out.CameraSweepSelection)
  If *Out = 0
    ProcedureReturn
  EndIf
  FillMemory(*Out, Int(SizeOf(CameraSweepSelection)), 0)
  *Out\Magic = $43535750
  *Out\MaxLeaves = #CSWEEP_MaxLeaves
  *Out\MaxCandidatesPerLeaf = #CSWEEP_MaxCandidatesPerLeaf
  *Out\MaxCandidateBudget = #CSWEEP_MaxCandidateBudget
  *Out\GridStep = #CSWEEP_GridStep
  *Out\MinClearance = #CSWEEP_ClearanceMin
  *Out\MinRoomHeight = #CSWEEP_RoomHeightMin
EndProcedure

Procedure.i CameraSweepIsValid(*Out.CameraSweepSelection)
  ProcedureReturn Bool(*Out <> 0 And *Out\Magic = $43535750)
EndProcedure

; Deterministic bounded selection in actual subsector interiors:
;   - leaves visited in ascending subsector index, at most MaxLeaves;
;   - per leaf, candidate lattice starts at bbox min+8 with fixed 16-unit step,
;     row-major (y ascending, then x ascending), max 64 candidates/leaf and
;     4096 total candidates/map;
;   - each candidate must map through the bounded R_PointInSubsector walk back
;     to the same leaf, independently satisfy the front-side half-plane test of
;     every leaf seg, belong to a valid sector with ceiling-floor >= 56 map
;     units, have floor+41 representable as signed32 fixed_t, differ from the
;     exact player-one start fixed position, and be at least 8 map units from
;     every leaf seg (all leaf polygon boundaries/vertices);
;   - first valid point is slot 0; slot 1 prefers the first valid point in a
;     different sector, else first in a different leaf, else first distinct
;     position. Scanning stops as soon as a preferred distinct-sector slot is
;     found; otherwise all bounded leaves/candidates are examined.
Procedure.i CameraSweepSelectMap(*Level.MapLevel, StartFixedX.l, StartFixedY.l,
                                 *Out.CameraSweepSelection)
  Protected subCount.l
  Protected leaf.l
  Protected numSegs.l
  Protected firstSeg.l
  Protected i.l
  Protected seg.l
  Protected v1.l
  Protected v2.l
  Protected segAngle.l
  Protected lineIdx.l
  Protected sideIdx.l
  Protected offset.l
  Protected vx.l
  Protected vy.l
  Protected minX.l
  Protected maxX.l
  Protected minY.l
  Protected maxY.l
  Protected x.l
  Protected y.l
  Protected candPerLeaf.l
  Protected budget.l = 0
  Protected subIdx.l = 0
  Protected secIdx.l = -1
  Protected floorH.l = 0
  Protected ceilH.l = 0
  Protected lightH.l = 0
  Protected fixedX.l
  Protected fixedY.l
  Protected viewZ.l
  Protected clearanceOk.i
  Protected interiorOk.i
  Protected ax.l = 0
  Protected ay.l = 0
  Protected aFixedX.l = 0
  Protected aFixedY.l = 0
  Protected aFloor.l = 0
  Protected aCeil.l = 0
  Protected aLeaf.l = 0
  Protected aSector.l = 0
  Protected startSubA.l = 0
  Protected startSubB.l = 0
  Protected bx.l = 0
  Protected by.l = 0
  Protected bFixedX.l = 0
  Protected bFixedY.l = 0
  Protected bFloor.l = 0
  Protected bCeil.l = 0
  Protected bLeaf.l = 0
  Protected bSector.l = 0
  Protected leafBX.l = 0
  Protected leafBY.l = 0
  Protected leafBFixedX.l = 0
  Protected leafBFixedY.l = 0
  Protected leafBFloor.l = 0
  Protected leafBCeil.l = 0
  Protected leafBLeaf.l = 0
  Protected leafBSector.l = 0
  Protected posBX.l = 0
  Protected posBY.l = 0
  Protected posBFixedX.l = 0
  Protected posBFixedY.l = 0
  Protected posBFloor.l = 0
  Protected posBCeil.l = 0
  Protected posBLeaf.l = 0
  Protected posBSector.l = 0
  Protected started.i = #False
  Protected foundSec.i = #False
  Protected foundLeaf.i = #False
  Protected foundPos.i = #False
  Protected stop.i = #False
  Protected ax1.l
  Protected ay1.l
  Protected bx1.l
  Protected by1.l
  Protected dist.d
  Protected minDist.d

  If *Out = 0
    ProcedureReturn #False
  EndIf
  CameraSweepSelectionReset(*Out)
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    ProcedureReturn #False
  EndIf
  minDist = #CSWEEP_ClearanceMin
  subCount = MapSubsectorsCount(@*Level\Subsectors)
  If subCount <= 0
    ProcedureReturn #False
  EndIf

  For leaf = 0 To subCount - 1
    If leaf >= #CSWEEP_MaxLeaves Or budget >= #CSWEEP_MaxCandidateBudget Or stop <> 0
      Break
    EndIf
    *Out\LeavesVisited + 1
    If MapSubsectorsGet(@*Level\Subsectors, leaf, @numSegs, @firstSeg) = #False
      *Out\RejectedTiny + 1
      Continue
    EndIf
    If numSegs <= 0
      *Out\RejectedTiny + 1
      Continue
    EndIf
    minX = 2147483647 : maxX = -2147483647
    minY = 2147483647 : maxY = -2147483647
    For i = 0 To numSegs - 1
      seg = firstSeg + i
      If MapSegsGet(@*Level\Segs, seg, @v1, @v2, @segAngle, @lineIdx, @sideIdx, @offset) = #False
        Continue
      EndIf
      If MapVertexesGet(@*Level\Vertexes, v1, @vx, @vy) = #False
        Continue
      EndIf
      If vx < minX : minX = vx : EndIf
      If vx > maxX : maxX = vx : EndIf
      If vy < minY : minY = vy : EndIf
      If vy > maxY : maxY = vy : EndIf
    Next
    If maxX <= minX Or maxY <= minY Or
       maxX - minX < #CSWEEP_GridStep Or maxY - minY < #CSWEEP_GridStep
      *Out\RejectedTiny + 1
      Continue
    EndIf
    candPerLeaf = 0
    y = minY + #CSWEEP_ClearanceMin
    While y <= maxY - #CSWEEP_ClearanceMin And candPerLeaf < #CSWEEP_MaxCandidatesPerLeaf And
          budget < #CSWEEP_MaxCandidateBudget And stop = 0
      x = minX + #CSWEEP_ClearanceMin
      While x <= maxX - #CSWEEP_ClearanceMin And candPerLeaf < #CSWEEP_MaxCandidatesPerLeaf And
            budget < #CSWEEP_MaxCandidateBudget And stop = 0
        budget + 1
        candPerLeaf + 1
        fixedX = x << 16
        fixedY = y << 16
        If WallPlayerSubsectorChecked(*Level, fixedX, fixedY, @subIdx) = #False
          *Out\RejectedNotLeaf + 1
        ElseIf subIdx <> leaf
          *Out\RejectedNotLeaf + 1
        Else
          secIdx = MapLevelGetSubsectorSector(*Level, subIdx)
          If secIdx < 0
            *Out\RejectedSector + 1
          ElseIf MapSectorsGet(@*Level\Sectors, secIdx, @floorH, @ceilH,
                               @lightH, 0, 0) = #False
            *Out\RejectedSector + 1
          ElseIf floorH >= ceilH Or ceilH - floorH < #CSWEEP_RoomHeightMin
            *Out\RejectedRoom + 1
          ElseIf Int(floorH) + 41 < -32768 Or Int(floorH) + 41 > 32767
            *Out\RejectedFloorDomain + 1
          ElseIf fixedX = StartFixedX And fixedY = StartFixedY
            *Out\RejectedStart + 1
          Else
            interiorOk = #True
            clearanceOk = #True
            For i = 0 To numSegs - 1
              seg = firstSeg + i
              If MapSegsGet(@*Level\Segs, seg, @v1, @v2, @segAngle, @lineIdx,
                            @sideIdx, @offset) = #False
                interiorOk = #False
                Break
              EndIf
              If MapVertexesGet(@*Level\Vertexes, v1, @ax1, @ay1) = #False Or
                 MapVertexesGet(@*Level\Vertexes, v2, @bx1, @by1) = #False
                interiorOk = #False
                Break
              EndIf
              If CameraSweepPointOnSegSideMap(x, y, ax1, ay1, bx1, by1) <> 0
                interiorOk = #False
                Break
              EndIf
              dist = CameraSweepPointSegDistance(x, y, ax1, ay1, bx1, by1)
              If dist < minDist - #CSWEEP_ClearanceEpsilon
                clearanceOk = #False
              EndIf
            Next
            If interiorOk = #False
              *Out\RejectedNotInterior + 1
            ElseIf clearanceOk = #False
              *Out\RejectedClearance + 1
            Else
              viewZ = (floorH << 16) + 41 * 65536
              *Out\ValidCandidates + 1
              If started = #False
                started = #True
                ax = x : ay = y : aFixedX = fixedX : aFixedY = fixedY
                aFloor = floorH : aCeil = ceilH : aLeaf = leaf : aSector = secIdx
                startSubA = subIdx
              Else
                If foundSec = #False And secIdx <> aSector
                  foundSec = #True
                  bx = x : by = y : bFixedX = fixedX : bFixedY = fixedY
                  bFloor = floorH : bCeil = ceilH : bLeaf = leaf : bSector = secIdx
                  startSubB = subIdx
                  stop = #True
                ElseIf foundLeaf = #False And leaf <> aLeaf
                  foundLeaf = #True
                  leafBX = x : leafBY = y : leafBFixedX = fixedX : leafBFixedY = fixedY
                  leafBFloor = floorH : leafBCeil = ceilH : leafBLeaf = leaf
                  leafBSector = secIdx
                EndIf
                If foundPos = #False And (fixedX <> aFixedX Or fixedY <> aFixedY)
                  foundPos = #True
                  posBX = x : posBY = y : posBFixedX = fixedX : posBFixedY = fixedY
                  posBFloor = floorH : posBCeil = ceilH : posBLeaf = leaf
                  posBSector = secIdx
                EndIf
              EndIf
            EndIf
          EndIf
        EndIf
        x + #CSWEEP_GridStep
      Wend
      y + #CSWEEP_GridStep
    Wend
  Next

  *Out\BudgetUsed = budget
  If started = #False
    *Out\Count = 0
    ProcedureReturn #True
  EndIf
  *Out\Count = 1
  *Out\X0 = ax : *Out\Y0 = ay
  *Out\FixedX0 = aFixedX : *Out\FixedY0 = aFixedY
  *Out\Floor0 = aFloor : *Out\Ceiling0 = aCeil
  *Out\Leaf0 = aLeaf : *Out\Sector0 = aSector
  *Out\StartSubsector0 = startSubA
  *Out\Z0 = (aFloor << 16) + 41 * 65536

  If foundSec <> #False
    *Out\Count = 2
    *Out\X1 = bx : *Out\Y1 = by
    *Out\FixedX1 = bFixedX : *Out\FixedY1 = bFixedY
    *Out\Floor1 = bFloor : *Out\Ceiling1 = bCeil
    *Out\Leaf1 = bLeaf : *Out\Sector1 = bSector
    *Out\StartSubsector1 = startSubB
    *Out\Z1 = (bFloor << 16) + 41 * 65536
    *Out\DistinctSector = 1
    *Out\DistinctLeaf = Bool(bLeaf <> aLeaf)
    *Out\DistinctPosition = 1
  ElseIf foundLeaf <> #False
    *Out\Count = 2
    *Out\X1 = leafBX : *Out\Y1 = leafBY
    *Out\FixedX1 = leafBFixedX : *Out\FixedY1 = leafBFixedY
    *Out\Floor1 = leafBFloor : *Out\Ceiling1 = leafBCeil
    *Out\Leaf1 = leafBLeaf : *Out\Sector1 = leafBSector
    *Out\StartSubsector1 = 0
    *Out\Z1 = (leafBFloor << 16) + 41 * 65536
    *Out\DistinctLeaf = 1
    *Out\DistinctPosition = 1
  ElseIf foundPos <> #False
    *Out\Count = 2
    *Out\X1 = posBX : *Out\Y1 = posBY
    *Out\FixedX1 = posBFixedX : *Out\FixedY1 = posBFixedY
    *Out\Floor1 = posBFloor : *Out\Ceiling1 = posBCeil
    *Out\Leaf1 = posBLeaf : *Out\Sector1 = posBSector
    *Out\StartSubsector1 = 0
    *Out\Z1 = (posBFloor << 16) + 41 * 65536
    *Out\DistinctPosition = 1
  EndIf
  ProcedureReturn #True
EndProcedure

CompilerEndIf
