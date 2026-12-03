; -----------------------------------------------------------------------------
; DoomPB - M4-03a owner replay RR01-RR05
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Optional owner-IWAD harness. Replays the four confirmed defect cameras
; (E3M2/E4M3/E4M8) and the two bounded E1M6 masked views. RR01-RR04 verify the
; corrected renders, exact source-overlap counts, deterministic repeats and
; layer accounting. RR05 classifies the E1M6 default-view out-of-post samples
; with an independent raw PATCH/probe replay; no commercial pixels are stored.
; Without an argument: NOT RUN, 0 cases/0 assertions, exit 0.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../../src/Core/Endian.pbi"
XIncludeFile "../../src/Core/Fixed.pbi"
XIncludeFile "../../src/Core/Angle.pbi"
XIncludeFile "../../src/Core/TrigTables.pbi"
XIncludeFile "../../src/Renderer/Geometry.pbi"
XIncludeFile "../../src/Renderer/Camera.pbi"
XIncludeFile "../../src/Renderer/BSP.pbi"
XIncludeFile "../../src/Renderer/Projection.pbi"
XIncludeFile "../../src/Renderer/ClipSegs.pbi"
XIncludeFile "../../src/Renderer/WallVisibility.pbi"
XIncludeFile "../../src/Renderer/WallView.pbi"
XIncludeFile "../../src/Renderer/WallProject.pbi"
XIncludeFile "../../src/Renderer/WallDraw.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/WallTextureMapping.pbi"
XIncludeFile "../../src/Renderer/WallTextureCache.pbi"
XIncludeFile "../../src/Renderer/WallLighting.pbi"
XIncludeFile "../../src/Renderer/TexturedWallDraw.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/WAD/WAD.pbi"
XIncludeFile "../../src/Graphics/FrameBuffer.pbi"
XIncludeFile "../../src/Graphics/PNames.pbi"
XIncludeFile "../../src/Graphics/TextureDefs.pbi"
XIncludeFile "../../src/Graphics/Flat.pbi"
XIncludeFile "../../src/Graphics/Colormap.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "wall_texture_support.pbi"

#RR_FramePixels = 64000
#RR_ColComposite = 0
#RR_ColDirect = 1

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("[" + Id + "] " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok
    PrintN("  PASS: " + Description)
  Else
    PrintN("  FAIL: " + Description)
    gFailureCount + 1
  EndIf
EndProcedure

Procedure.s Hex64(Value.q)
  Protected result.s = ""
  Protected shift.i
  Protected nibble.i
  Protected digit.i

  For shift = 15 To 0 Step -1
    nibble = (Value >> (shift * 4)) & $F
    If nibble < 10
      digit = nibble + 48
    Else
      digit = nibble + 55
    EndIf
    result = result + Chr(digit)
  Next
  ProcedureReturn result
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i

  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #RR_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameEquals(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i

  For i = 0 To #RR_FramePixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

; Independent raw masked-sample counting (no production draw/cache calls).
Procedure.q RrWrap32(Value.q)
  Protected low.q = Value & $FFFFFFFF

  If low >= $80000000
    low = low - $100000000
  EndIf
  ProcedureReturn low
EndProcedure

Procedure.l RrAddLow(A.l, B.l)
  ProcedureReturn RrWrap32(Int(A) + Int(B))
EndProcedure

Procedure.l RrSubLow(A.l, B.l)
  ProcedureReturn RrWrap32(Int(A) - Int(B))
EndProcedure

Procedure.l RrFixedMul(A.l, B.l)
  Protected product.q = Int(A) * Int(B)
  ProcedureReturn RrWrap32(product >> #FRACBITS)
EndProcedure

Procedure.l RrReadI16(*Raw.Byte, Offset.i)
  Protected unsigned.q = EndianReadU16LE(*Raw, Offset)

  If unsigned >= 32768
    ProcedureReturn unsigned - 65536
  EndIf
  ProcedureReturn unsigned
EndProcedure

Procedure.i RrClassifyColumn(*Catalog.TextureCatalog, TextureIndex.l, Wrapped.l,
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
    ProcedureReturn #RR_ColComposite
  EndIf
  If Wrapped < 0 Or Wrapped >= width
    ProcedureReturn #RR_ColComposite
  EndIf
  For patchIndex = 0 To patchCount - 1
    If TextureCatalogGetPatch(*Catalog, TextureIndex, patchIndex,
                              @originX, @originY, @pnameIndex, @stepDir,
                              @colorMap) = #False
      ProcedureReturn #RR_ColComposite
    EndIf
    resolved = TextureCatalogGetResolvedPatchLump(*Catalog, TextureIndex, patchIndex)
    If resolved < 0
      ProcedureReturn #RR_ColComposite
    EndIf
    lumpSize.q = WADLumpSize(resolved)
    If lumpSize.q < 8
      ProcedureReturn #RR_ColComposite
    EndIf
    *head = AllocateMemory(lumpSize.q)
    If *head = 0
      ProcedureReturn #RR_ColComposite
    EndIf
    If WADReadLump(resolved, *head, lumpSize.q) = #False
      FreeMemory(*head)
      ProcedureReturn #RR_ColComposite
    EndIf
    patchW = RrReadI16(*head, 0)
    FreeMemory(*head)
    If patchW <= 0
      ProcedureReturn #RR_ColComposite
    EndIf
    If Wrapped >= originX And Wrapped < originX + patchW
      coverCount + 1
      coverOrigin = originX
      coverWidth = patchW
      coverLump = resolved
    EndIf
  Next
  If coverCount <> 1 Or coverLump <= 0
    ProcedureReturn #RR_ColComposite
  EndIf
  *PatchLump\l = coverLump
  *LocalColumn\l = Wrapped - coverOrigin
  *PatchWidth\l = coverWidth
  ProcedureReturn #RR_ColDirect
EndProcedure

Procedure.i RrCountClamps(*Probe.MaskedRenderProbe, RecordIndex.l,
                          *Record.MaskedProbeRecord,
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
  If RrClassifyColumn(*Catalog, *Record\CatalogIndex, wrapped, @patchLump,
                      @localColumn, @patchWidth) <> #RR_ColDirect
    ProcedureReturn 0
  EndIf
  scale = RrAddLow(*Record\Scale1,
                   RrWrap32(Int(X - *Record\FirstX) * Int(*Record\ScaleStep)))
  If scale < 2
    ProcedureReturn 0
  EndIf
  iscale.q = $FFFFFFFF / Int(scale)
  If iscale.q <= 0 Or iscale.q > $7FFFFFFF
    FreeMemory(*patch)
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
  sprTopScreen = RrSubLow(#PROJ_CENTERYFIXED,
                          RrFixedMul(*Record\TextureMid, scale))
  cursor.q = columnOffset
  While cursor.q < lumpSize.q
    topDelta = PeekA(*patch + cursor.q)
    If topDelta = $FF
      Break
    EndIf
    length = PeekA(*patch + cursor.q + 1)
    payload.q = cursor.q + 3
    If length > 0
      postTop = RrAddLow(sprTopScreen, RrWrap32(Int(scale) * Int(topDelta)))
      postBottom = RrAddLow(postTop, RrWrap32(Int(scale) * Int(length)))
      yl = RrAddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
      yh = RrSubLow(postBottom, 1) >> #FRACBITS
      If yh >= *Column\BottomClip
        yh = *Column\BottomClip - 1
      EndIf
      If yl <= *Column\TopClip
        yl = *Column\TopClip + 1
      EndIf
      If yl < 0
        yl = 0
      EndIf
      If yh > 199
        yh = 199
      EndIf
      If yl <= yh
        dcTextureMid = RrSubLow(*Record\TextureMid,
                                RrWrap32(Int(topDelta) << #FRACBITS))
        frac = RrAddLow(dcTextureMid,
                        RrWrap32(Int(yl - #PROJ_CENTERY) * iScaleValue))
        For row = yl To yh
          sample = (frac >> #FRACBITS) & 127
          If sample >= length
            clamps + 1
          EndIf
          frac = RrAddLow(frac, iScaleValue)
        Next
      EndIf
    EndIf
    cursor.q = payload.q + Int(length) + 1
  Wend
  FreeMemory(*patch)
  *ClampRows\l = clamps
  ProcedureReturn clamps
EndProcedure

Procedure.i CountIndependentClamps(*Probe.MaskedRenderProbe,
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
      total + RrCountClamps(*Probe, recordIndex, @record, @column, x,
                            *Catalog, @x)
    Next
  Next
  *ClampRows\l = total
  ProcedureReturn #True
EndProcedure

Procedure.i CheckScenario(Id.s, MapName.s, Heading.q, ExpectedHash.q,
                          ExpectedOverlap.l, ExpectedRecords.l,
                          ExpectedCells.l, ExpectedWrites.l,
                          *P.PNamesTable, *T.TextureCatalog, *F.FlatCatalog,
                          *C.ColormapSet, *Proj.Projection)
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected frame2.FrameBuffer
  Protected result.PlaneRenderResult
  Protected result2.PlaneRenderResult
  Protected sky.SkyConfig
  Protected masked.MaskedRenderConfig
  Protected thing.l, sub.l, sector.l
  Protected ok.i
  Protected repeatOk.i

  BeginCase(Id, MapName + " $" + Hex64(Heading) + " owner replay")
  Check(Bool(MapLevelLoad(MapName, @level)), MapName + " loads and validates")
  Check(Bool(MapLevelValidateResources(@level, *F, *T)), MapName + " resources validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        MapName + " player-one view derived")
  view\Camera\Heading = Heading
  Check(Bool(SkyConfigFromMapName(MapName, @sky)), MapName + " sky identity configured")
  Check(Bool(MaskedRenderConfigInit(@masked, #True)), MapName + " masked config initialized")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), MapName + " first frame created")
  Check(Bool(FrameBufferCreate(@frame2, 320, 200)), MapName + " repeat frame created")
  FrameBufferClear(@frame, 0)
  FrameBufferClear(@frame2, 0)
  PlaneRenderResultReset(@result)
  PlaneRenderResultReset(@result2)
  ok = PlaneRenderFrame(@level, @view, *Proj, *F, *T, *C, @frame, @result,
                        #False, 0, @sky, @masked)
  Check(Bool(ok), MapName + " corrected render succeeds: " + PlaneRenderLastError())
  If ok
    Check(Bool(result\Hash = ExpectedHash), MapName + " full-frame hash matches replay expectation")
    Check(Bool(FrameHash(@frame) = ExpectedHash), MapName + " independent 64,000-byte FNV matches")
    Check(Bool(result\WallSourceOverlaps = ExpectedOverlap),
          MapName + " closed-door source overlaps match expectation")
    If result\SkyEnabled <> 0
      Check(Bool(result\SkyWallUnique + result\SkyRegularUnique +
                 result\SkySkyUnique + result\SkyUncoveredPixels = #RR_FramePixels),
            MapName + " sky base layers cover the frame exactly once")
    Else
      Check(Bool(result\WallCoveredPixels + result\PlanePixels = #RR_FramePixels),
            MapName + " wall/plane base layers cover the frame exactly once")
    EndIf
    Check(Bool(result\DrawSegMaskedRecords = ExpectedRecords),
          MapName + " masked record count matches")
    Check(Bool(result\DrawSegMaskedCells = ExpectedCells),
          MapName + " masked captured-cell count matches")
    Check(Bool(result\MaskedWrites = ExpectedWrites),
          MapName + " masked write count matches")
    Check(Bool(result\DrawSegPendingColumns = 0), MapName + " pending masked columns exhausted")
    Check(Bool(result\MaskedOutsideOverlayDiff = 0), MapName + " no outside-overlay changes")
    repeatOk = PlaneRenderFrame(@level, @view, *Proj, *F, *T, *C, @frame2, @result2,
                                #False, 0, @sky, @masked)
    Check(Bool(repeatOk), MapName + " deterministic repeat succeeds")
    If repeatOk
      Check(Bool(result2\Hash = result\Hash), MapName + " repeat hash identical")
      Check(Bool(FrameEquals(@frame, @frame2)), MapName + " repeat 64,000 bytes identical")
      PlaneRenderResultReset(@result2)
    EndIf
  EndIf
  PlaneRenderResultReset(@result)
  PlaneRenderResultReset(@result2)
  FrameBufferReset(@frame)
  FrameBufferReset(@frame2)
  WallViewReset(@view)
  MapLevelReset(@level)
EndProcedure

Procedure.i CheckE1M6View(Id.s, Heading.q, ExpectedBaseHash.q, ExpectedFinalHash.q,
                          ExpectedRecords.l, ExpectedCells.l, ExpectedWrites.l,
                          ExpectedClamps.l, *P.PNamesTable, *T.TextureCatalog,
                          *F.FlatCatalog, *C.ColormapSet, *Proj.Projection)
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected sky.SkyConfig
  Protected masked.MaskedRenderConfig
  Protected probe.MaskedRenderProbe
  Protected thing.l, sub.l, sector.l
  Protected ok.i
  Protected independent.l = 0
  Protected clampRows.l = 0

  BeginCase(Id, "E1M6 $" + Hex64(Heading) + " bounded masked replay")
  Check(Bool(MapLevelLoad("E1M6", @level)), "E1M6 loads and validates")
  Check(Bool(MapLevelValidateResources(@level, *F, *T)), "E1M6 resources validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "E1M6 player-one view derived")
  view\Camera\Heading = Heading
  Check(Bool(SkyConfigFromMapName("E1M6", @sky)), "E1M6 sky identity configured")
  Check(Bool(MaskedRenderConfigInit(@masked, #True)), "E1M6 masked config initialized")
  FillMemory(@probe, Int(SizeOf(MaskedRenderProbe)), 0)
  Check(Bool(MaskedRenderProbeInit(@probe)), "E1M6 raw probe initialized")
  masked\Probe = @probe
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "E1M6 frame created")
  FrameBufferClear(@frame, 0)
  PlaneRenderResultReset(@result)
  ok = PlaneRenderFrame(@level, @view, *Proj, *F, *T, *C, @frame, @result,
                        #False, 0, @sky, @masked)
  Check(Bool(ok), "E1M6 masked render succeeds: " + PlaneRenderLastError())
  If ok
    Check(Bool(result\MaskedBaseHash = ExpectedBaseHash), "E1M6 base hash matches replay expectation")
    Check(Bool(result\MaskedFinalHash = ExpectedFinalHash), "E1M6 final hash matches replay expectation")
    Check(Bool(result\DrawSegMaskedRecords = ExpectedRecords), "E1M6 masked records match")
    Check(Bool(result\DrawSegMaskedCells = ExpectedCells), "E1M6 masked cells match")
    Check(Bool(result\MaskedWrites = ExpectedWrites), "E1M6 masked writes match")
    Check(Bool(result\MaskedOutOfPostSamples = ExpectedClamps), "E1M6 out-of-post clamp count matches")
    Check(Bool(result\DrawSegPendingColumns = 0), "E1M6 pending columns exhausted")
    Check(Bool(result\MaskedOutsideOverlayDiff = 0), "E1M6 no outside-overlay changes")
    Check(Bool(CountIndependentClamps(@probe, *T, @clampRows)),
          "E1M6 independent raw PATCH clamp replay succeeds")
    PrintN("  independent clamp rows=" + Str(clampRows) + " expected=" + Str(ExpectedClamps) + " probe records/cols=" + Str(probe\RecordCount) + "/" + Str(probe\ColumnCount))
    Check(Bool(clampRows = ExpectedClamps),
          "E1M6 independent clamp class/count equals production tally")
    Check(Bool((result\MaskedBaseWall + result\MaskedBaseRegular + result\MaskedBaseSky + result\MaskedBaseUncovered) = result\MaskedUniquePixels),
          "E1M6 overlay intersections sum to unique pixels")
  EndIf
  masked\Probe = 0
  MaskedRenderProbeRelease(@probe)
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
EndProcedure

Procedure Main()
  OpenConsole()
  Protected iwadPath.s = ProgramParameter(0)
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected proj.Projection
  Protected beforeSize.q
  Protected afterSize.q

  If iwadPath = ""
    PrintN("M4 renderer replay: NOT RUN (no owner IWAD path), 0 cases / 0 assertions")
    End 0
  EndIf
  beforeSize = FileSize(iwadPath)
  If beforeSize <= 0 Or WADOpen(iwadPath) = #False
    PrintN("M4 renderer replay: supplied IWAD missing/unreadable: " + WADLastError())
    End 1
  EndIf
  If WallTexDecodeWallCatalog(@p, @t) = #False Or
     WallTexDecodeWallFlats(@f) = #False Or
     WallTexDecodeWallColormap(@c) = #False Or
     ProjectionInitClassic(@proj) = #False
    PrintN("M4 renderer replay: resource/projection initialization failed")
    WADClose()
    End 1
  EndIf

  CheckScenario("RR01", "E3M2", 0, $466B9729EBBE2C09, 0, 0, 0, 0,
                @p, @t, @f, @c, @proj)
  CheckScenario("RR02", "E4M3", 0, $D9C25DFF377662C1, 3, 0, 0, 0,
                @p, @t, @f, @c, @proj)
  CheckScenario("RR03", "E4M3", $20000000, $D5784B5BFA12FD46, 4, 3, 126, 3018,
                @p, @t, @f, @c, @proj)
  CheckScenario("RR04", "E4M8", $60000000, $B13C89D757E4552B, 1, 0, 0, 0,
                @p, @t, @f, @c, @proj)
  CheckE1M6View("RR05a", 0, $B9CD83CE5B6ECDEA, $78E1CD73E03B2045,
                1, 18, 495, 0, @p, @t, @f, @c, @proj)
  CheckE1M6View("RR05b", $40000000, $91E87EFAAA57F8EB, $023A6F51F79CE722,
                3, 91, 2668, 40, @p, @t, @f, @c, @proj)

  afterSize = FileSize(iwadPath)
  Check(Bool(afterSize = beforeSize), "owner IWAD size unchanged after read-only replay")
  WADClose()
  ProjectionReset(@proj)
  ColormapReset(@c)
  FlatCatalogReset(@f)
  TextureCatalogReset(@t)
  PNamesReset(@p)

  PrintN("")
  PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
         ", failures: " + Str(gFailureCount))
  If gFailureCount = 0
    PrintN("RESULT: PASS")
    End 0
  EndIf
  PrintN("RESULT: FAIL")
  End gFailureCount
EndProcedure

Main()
