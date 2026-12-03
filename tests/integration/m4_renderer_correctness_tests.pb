; -----------------------------------------------------------------------------
; DoomPB - M4-03a synthetic renderer-correctness integration (RI01-RI03)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; No-IWAD suite. Builds wholly original synthetic PWADs for the closed-door
; source-overlap correction and compares the production frame/counters with the
; independent integer oracle fixture. Also covers legacy preservation, rollback
; and A->B->A resource lifetime.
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
XIncludeFile "../integration/wall_texture_support.pbi"
XIncludeFile "../fixtures/m4_renderer_correctness_golden.pbi"

#RIC_FramePixels = 64000
#RIC_FrozenPI01Hash = $59E2505D8A6CAD85
#RIC_FrozenTI01Hash = $119A71B79384D465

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

Procedure.i BuildSceneWad(Filename.s, SceneMode.l)
  If WallTexWadBegin(Filename) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  WallTexAddStandardFlatNamespace()
  If WallTexAddStandardWallResources(37, 201, 73, 19, 17, 9) = #False
    CloseFile(gWallTexWadFile)
    gWallTexWadFile = 0
    ProcedureReturn #False
  EndIf
  Select SceneMode
    Case 1
      If WallTexBuildRC01MapLumps() = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
      If WallTexAddMapLumpsToWad("E1M1") = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
    Case 2
      If WallTexBuildRC02MapLumps() = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
      If WallTexAddMapLumpsToWad("E1M1") = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
    Default
      If WallTexBuildT01MapLumps() = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
      If WallTexAddMapLumpsToWad("E1M1") = #False
        CloseFile(gWallTexWadFile)
        gWallTexWadFile = 0
        ProcedureReturn #False
      EndIf
  EndSelect
  ProcedureReturn WallTexWadFinish()
EndProcedure

Procedure.i OpenResources(*P.PNamesTable, *T.TextureCatalog, *F.FlatCatalog,
                          *C.ColormapSet, *Proj.Projection)
  If WADOpen("m4rc_scene.wad") = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *T) = #False Or
     WallTexDecodeWallFlats(*F) = #False Or
     WallTexDecodeWallColormap(*C) = #False Or
     ProjectionInitClassic(*Proj) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure CloseResources(*P.PNamesTable, *T.TextureCatalog, *F.FlatCatalog,
                         *C.ColormapSet, *Proj.Projection)
  WADClose()
  ProjectionReset(*Proj)
  ColormapReset(*C)
  FlatCatalogReset(*F)
  TextureCatalogReset(*T)
  PNamesReset(*P)
EndProcedure

Procedure.i RunScene(*Level.MapLevel, *View.WallView, *Proj.Projection,
                     *F.FlatCatalog, *T.TextureCatalog, *C.ColormapSet,
                     *Frame.FrameBuffer, *Result.PlaneRenderResult,
                     *Masked.MaskedRenderConfig = 0)
  FrameBufferClear(*Frame, 0)
  PlaneRenderResultReset(*Result)
  If *Masked <> 0
    ProcedureReturn PlaneRenderFrame(*Level, *View, *Proj, *F, *T, *C,
                                     *Frame, *Result, #False, 0, 0, *Masked)
  EndIf
  ProcedureReturn PlaneRenderFrame(*Level, *View, *Proj, *F, *T, *C,
                                   *Frame, *Result, #False, 0)
EndProcedure

Procedure.i FrameHashManual(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i

  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #RIC_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure TestRI01()
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected proj.Projection
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected thing.l, sub.l, sector.l
  Protected ok.i

  BeginCase("RI01", "synthetic closed-door upper tier/floor-plane source overlap")
  Check(Bool(BuildSceneWad("m4rc_scene.wad", 1)), "RI01 synthetic closed-door PWAD built")
  Check(Bool(OpenResources(@p, @t, @f, @c, @proj)), "RI01 WAD/resources/projection opened")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI01 map loads and validates: " + MapLevelLastError())
  Check(Bool(MapLevelValidateResources(@level, @f, @t)), "RI01 resource references validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI01 player-one static view derived")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RI01 target frame created")
  ok = RunScene(@level, @view, @proj, @f, @t, @c, @frame, @result)
  Check(Bool(ok), "RI01 corrected render succeeds: " + PlaneRenderLastError())
  Check(Bool(result\Hash = #RCG_RI01_HashValue),
        "RI01 full-frame hash equals independent oracle")
  Check(Bool(FrameHashManual(@frame) = #RCG_RI01_HashValue),
        "RI01 independent full 64,000-byte FNV matches oracle")
  Check(Bool(result\WallSourceOverlaps = #RCG_RI01_SourceOverlaps),
        "RI01 closed-door source-overlap count equals oracle")
  Check(Bool(result\WallCoveredPixels = #RCG_RI01_WallOwned),
        "RI01 final wall-owned pixels equal oracle")
  Check(Bool(result\WallDrawnPixels = #RCG_RI01_WallDrawn),
        "RI01 painted wall pixels equal oracle")
  Check(Bool(result\PlanePixels = #RCG_RI01_PlanePixels),
        "RI01 regular plane pixels equal oracle")
  Check(Bool(result\FloorPixels = #RCG_RI01_FloorPixels),
        "RI01 floor pixels equal oracle")
  Check(Bool(result\CeilingPixels = #RCG_RI01_CeilingPixels),
        "RI01 ceiling pixels equal oracle")
  Check(Bool(result\PlaneSpans = #RCG_RI01_PlaneSpans),
        "RI01 plane row spans equal oracle")
  Check(Bool((result\WallUpperRanges + result\WallMiddleRanges + result\WallLowerRanges) = #RCG_RI01_WallRanges),
        "RI01 wall tier ranges equal oracle")
  Check(Bool(result\WallCoveredPixels + result\PlanePixels = #RIC_FramePixels),
        "RI01 wall-owned plus plane pixels cover the frame exactly once")
  Check(Bool(result\WallSourceOverlaps > 0),
        "RI01 source-legal closed-door overlap was actually exercised")
  Check(Bool(result\WallCoveredPixels + result\WallSourceOverlaps = result\WallDrawnPixels),
        "RI01 wall-owned plus source overlaps equal all painted wall pixels")
  Check(Bool(result\DrawSegPendingColumns = 0), "RI01 no pending masked columns")
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseResources(@p, @t, @f, @c, @proj)
EndProcedure

Procedure TestRI02()
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected proj.Projection
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected thing.l, sub.l, sector.l

  BeginCase("RI02", "near solid occluder + far closed-door source overlap")
  Check(Bool(BuildSceneWad("m4rc_scene.wad", 2)), "RI02 two-wall synthetic PWAD built")
  Check(Bool(OpenResources(@p, @t, @f, @c, @proj)), "RI02 WAD/resources/projection opened")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI02 map loads and validates")
  Check(Bool(MapLevelValidateResources(@level, @f, @t)), "RI02 resource references validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI02 player-one static view derived")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RI02 target frame created")
  Check(Bool(RunScene(@level, @view, @proj, @f, @t, @c, @frame, @result)),
        "RI02 corrected render succeeds: " + PlaneRenderLastError())
  Check(Bool(result\Hash = #RCG_RI02_HashValue),
        "RI02 full-frame hash equals independent oracle")
  Check(Bool(FrameHashManual(@frame) = #RCG_RI02_HashValue),
        "RI02 independent full 64,000-byte FNV matches oracle")
  Check(Bool(result\WallSourceOverlaps = #RCG_RI02_SourceOverlaps),
        "RI02 closed-door source-overlap count equals oracle")
  Check(Bool(result\WallCoveredPixels = #RCG_RI02_WallOwned),
        "RI02 final wall-owned pixels equal oracle")
  Check(Bool(result\WallDrawnPixels = #RCG_RI02_WallDrawn),
        "RI02 painted wall pixels equal oracle")
  Check(Bool(result\PlanePixels = #RCG_RI02_PlanePixels),
        "RI02 regular plane pixels equal oracle")
  Check(Bool(result\PlaneSpans = #RCG_RI02_PlaneSpans),
        "RI02 plane row spans equal oracle")
  Check(Bool((result\WallUpperRanges + result\WallMiddleRanges + result\WallLowerRanges) = #RCG_RI02_WallRanges),
        "RI02 wall tier ranges equal oracle")
  Check(Bool(result\WallCoveredPixels + result\PlanePixels = #RIC_FramePixels),
        "RI02 wall-owned plus plane pixels cover the frame exactly once")
  Check(Bool(result\WallCoveredPixels + result\WallSourceOverlaps = result\WallDrawnPixels),
        "RI02 wall-owned plus source overlaps equal all painted wall pixels")
  Check(Bool(result\WallSourceOverlaps > 0 And result\WallSourceOverlaps < result\WallDrawnPixels),
        "RI02 overlap is a bounded subset of painted wall pixels")
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseResources(@p, @t, @f, @c, @proj)
EndProcedure

Procedure TestRI03()
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected proj.Projection
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected masked.MaskedRenderConfig
  Protected thing.l, sub.l, sector.l
  Protected i.i
  Protected *backup.Byte = 0
  Protected preserved.i = 1
  Protected hashA.q, hashB.q, hashA2.q

  BeginCase("RI03", "legacy preservation, transactional rollback and A->B->A lifetime")
  Check(Bool(BuildSceneWad("m4rc_scene.wad", 1)), "RI03 RC01 scene built for lifetime checks")
  Check(Bool(OpenResources(@p, @t, @f, @c, @proj)), "RI03 WAD/resources opened")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI03 RC01 map loads")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI03 player view derived")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RI03 target frame created")
  Check(Bool(RunScene(@level, @view, @proj, @f, @t, @c, @frame, @result)),
        "RI03 first corrected render succeeds")
  hashA = result\Hash
  Check(Bool(hashA = #RCG_RI01_HashValue), "RI03 first A hash equals oracle")
  PlaneRenderResultReset(@result)

  ; Legacy T01 one-sided scene still matches its frozen synthetic combined hash.
  Check(Bool(BuildSceneWad("m4rc_legacy.wad", 0)), "RI03 legacy T01 scene built")
  CloseResources(@p, @t, @f, @c, @proj)
  Check(Bool(WADOpen("m4rc_legacy.wad")), "RI03 legacy WAD reopened")
  Check(Bool(WallTexDecodeWallCatalog(@p, @t) And WallTexDecodeWallFlats(@f) And
             WallTexDecodeWallColormap(@c) And ProjectionInitClassic(@proj)),
        "RI03 legacy resources decoded")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI03 legacy map loads")
  Check(Bool(MapLevelValidateResources(@level, @f, @t)), "RI03 legacy map validates")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI03 legacy player view derived")
  Check(Bool(RunScene(@level, @view, @proj, @f, @t, @c, @frame, @result)),
        "RI03 legacy render succeeds")
  Check(Bool(result\Hash = #RIC_FrozenPI01Hash),
        "RI03 frozen PI01/T01 combined hash preserved")
  Check(Bool(result\WallSourceOverlaps = 0), "RI03 legacy scene has no source overlaps")
  PlaneRenderResultReset(@result)
  MapLevelReset(@level)
  CloseResources(@p, @t, @f, @c, @proj)

  ; Transactional late-failure rollback on the corrected RC01 scene.
  Check(Bool(BuildSceneWad("m4rc_scene.wad", 1)), "RI03 RC01 scene rebuilt for rollback")
  Check(Bool(OpenResources(@p, @t, @f, @c, @proj)), "RI03 RC01 resources reopened")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI03 RC01 map reloaded")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI03 RC01 view rederived")
  Check(Bool(FrameBufferClear(@frame, 0)), "RI03 target cleared")
  *backup = AllocateMemory(#RIC_FramePixels)
  Check(Bool(*backup <> 0), "RI03 rollback snapshot allocated")
  If *backup <> 0
    FillMemory(frame\Pixels, #RIC_FramePixels, 163)
    CopyMemory(*backup, frame\Pixels, #RIC_FramePixels)
    Check(Bool(MaskedRenderConfigInit(@masked, #True)), "RI03 masked config initialized")
    masked\TestFailureStage = 1
    PlaneRenderResultReset(@result)
    Check(Bool(PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result,
                                #False, 0, 0, @masked) = #False),
          "RI03 injected late failure reports failure")
    preserved = 1
    For i = 0 To #RIC_FramePixels - 1
      If PeekA(*backup + i) <> PeekA(frame\Pixels + i)
        preserved = 0
        Break
      EndIf
    Next
    Check(Bool(preserved), "RI03 all 64,000 target bytes preserved on failure")
    Check(Bool(result\Ready = 0), "RI03 failed result is not published ready")
    masked\TestFailureStage = 0
    Check(Bool(PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result,
                                #False, 0, 0, @masked)),
          "RI03 successful retry after failure")
    Check(Bool(result\Hash = #RCG_RI01_HashValue), "RI03 retry hash equals oracle")
    FreeMemory(*backup)
  EndIf

  ; A -> B -> A with a fresh reopened WAD must reproduce the exact source scene.
  PlaneRenderResultReset(@result)
  MapLevelReset(@level)
  CloseResources(@p, @t, @f, @c, @proj)
  Check(Bool(BuildSceneWad("m4rc_scene.wad", 1)), "RI03 A scene rebuilt after lifecycle")
  Check(Bool(OpenResources(@p, @t, @f, @c, @proj)), "RI03 A resources reopened")
  Check(Bool(MapLevelLoad("E1M1", @level)), "RI03 A map reloaded")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "RI03 A view rederived")
  Check(Bool(RunScene(@level, @view, @proj, @f, @t, @c, @frame, @result)),
        "RI03 A second render succeeds")
  hashA2 = result\Hash
  Check(Bool(hashA2 = hashA), "RI03 A->A repeat hash identical")
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseResources(@p, @t, @f, @c, @proj)
EndProcedure

Procedure Main()
  OpenConsole()
  TestRI01()
  TestRI02()
  TestRI03()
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
