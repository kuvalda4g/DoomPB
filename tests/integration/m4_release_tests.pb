; -----------------------------------------------------------------------------
; DoomPB - M4-07 synthetic release integration suite (MRI01..MRI04)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; No-IWAD suite. Compares complete synthetic frames against the accepted
; independent PI/DI/SPI/PIW/ANI fixtures, exercises provenance and signed-angle
; negative/recovery paths, runs synthetic lifecycle/rollback/ownership stress,
; and validates headless capture/scaling/upload contracts. No commercial data
; or display window is required.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "animation_support.pbi"
XIncludeFile "psprite_support.pbi"
XIncludeFile "masked_support.pbi"
XIncludeFile "sky_support.pbi"
XIncludeFile "../unit/psprite_unit_support.pbi"
XIncludeFile "../fixtures/m4_animation_full_golden.pbi"
XIncludeFile "../fixtures/m4_animation_overlay_golden.pbi"
XIncludeFile "../fixtures/m4_plane_golden.pbi"
XIncludeFile "../fixtures/m4_masked_golden.pbi"
XIncludeFile "../fixtures/m4_sky_golden.pbi"
XIncludeFile "../fixtures/m4_psprite_golden.pbi"
XIncludeFile "../fixtures/m4_renderer_correctness_golden.pbi"
XIncludeFile "../../src/Platform/FrameOutput.pbi"
XIncludeFile "../../src/Graphics/Video.pbi"

#MRI_Pixels = 64000

Global gMRICases.i = 0
Global gMRIAssertions.i = 0
Global gMRIFailures.i = 0
Global gMRIAnim.AnimScene

Procedure MRIBegin(Id.s, Title.s)
  gMRICases + 1
  PrintN("")
  PrintN("[" + Id + "] " + Title)
EndProcedure

Procedure MRICheckRaw(Ok.i, Desc.s)
  gMRIAssertions + 1
  If Ok = 0
    gMRIFailures + 1
    PrintN("  FAIL: " + Desc)
  Else
    PrintN("  ok: " + Desc)
  EndIf
EndProcedure

Macro MRICheck(Expr, Desc)
  MRICheckRaw(Bool(Expr), Desc)
EndMacro

Procedure.i MRIBytesEqual(*A.Byte, *B.Byte, Count.l = #MRI_Pixels)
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

Procedure.l MRIMismatch(*A.Byte, *B.Byte, Count.l = #MRI_Pixels)
  Protected i.i
  Protected mism.l = 0
  If *A = 0 Or *B = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To Count - 1
    If PeekA(*A + i) <> PeekA(*B + i)
      mism + 1
    EndIf
  Next
  ProcedureReturn mism
EndProcedure

Procedure.q MRIFrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i
  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #MRI_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i MRIFillPattern(*Target.FrameBuffer)
  Protected i.i
  If FrameBufferReset(*Target) = #False Or FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To #MRI_Pixels - 1
    PokeA(*Target\Pixels + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MRIPatternIntact(*Target.FrameBuffer)
  Protected i.i
  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #MRI_Pixels - 1
    If PeekA(*Target\Pixels + i) <> ((i * 37 + (i >> 8) * 11 + $5A) & $FF)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MRISelectWadBuild(FileName.s, SceneMode.i)
  Protected marker.s = ""
  Protected ok.i = #False
  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  WallTexAddStandardFlatNamespace()
  If WallTexAddStandardWallResources(37, 201, 73, 19, 17, 9)
    Select SceneMode
      Case 1
        ok = WallTexBuildT01MapLumps()
        marker = "E1M1"
      Case 2
        ok = WallTexBuildP02MapLumps()
        marker = "E2M1"
      Case 3
        ok = WallTexBuildRC01MapLumps()
        marker = "E1M1"
      Case 4
        ok = WallTexBuildRC02MapLumps()
        marker = "E1M1"
    EndSelect
    If ok
      If WallTexAddMapLumpsToWad(marker)
        ok = WallTexWadFinish()
      EndIf
    EndIf
  EndIf
  If gWallTexWadFile <> 0
    CloseFile(gWallTexWadFile)
    gWallTexWadFile = 0
  EndIf
  WallTexFreeMap()
  ProcedureReturn ok
EndProcedure

Procedure.i MRISessionOpen(FileName.s, Marker.s, *P.PNamesTable,
                           *T.TextureCatalog, *F.FlatCatalog,
                           *C.ColormapSet, *L.MapLevel, *V.WallView,
                           *Proj.Projection)
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  If WADOpen(WallTexFixturePath(FileName)) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *T) = #False Or
     WallTexDecodeWallFlats(*F) = #False Or
     WallTexDecodeWallColormap(*C) = #False Or
     MapLevelLoad(Marker, *L) = #False Or
     MapLevelValidateResources(*L, *F, *T) = #False Or
     WallRenderPlayerStartView(*L, *V, @thing, @sub, @sector) = #False Or
     ProjectionInitClassic(*Proj) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure MRISessionClose(*P.PNamesTable, *T.TextureCatalog,
                          *F.FlatCatalog, *C.ColormapSet,
                          *L.MapLevel, *V.WallView, *Proj.Projection)
  If WADIsOpen()
    WADClose()
  EndIf
  PNamesReset(*P)
  TextureCatalogReset(*T)
  FlatCatalogReset(*F)
  ColormapReset(*C)
  MapLevelReset(*L)
  WallViewReset(*V)
  ProjectionReset(*Proj)
EndProcedure

Procedure.i MRIOpenAnim(Variant.l)
  If AnimSupportOpen(@gMRIAnim, "", Variant) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@gMRIAnim\PSpriteCfg, 1, 0, @gMRIAnim\Sprites) = #False
    AnimSupportClose(@gMRIAnim)
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i MRIAnimRender(AnimEnabled.i, LevelTime.l, SkyMode.i, MaskedMode.i,
                          SpriteMode.i, WeaponMode.i, FlashMode.i,
                          *OutHash.Quad, *Frame.PicAnimFrame,
                          *Config.PicAnimConfig, UsePrebuilt.i = #False)
  Protected *sky.SkyConfig = 0
  Protected *masked.MaskedRenderConfig = 0
  Protected *sprite.SpriteRenderConfig = 0
  Protected *psprite.PSpriteRenderConfig = 0
  Protected *useAnim.PicAnimFrame = 0
  PokeQ(*OutHash, 0)
  If UsePrebuilt
    *useAnim = *Frame
  ElseIf AnimEnabled
    If AnimSupportFrame(@gMRIAnim, #True, LevelTime, *Frame, *Config) = #False
      ProcedureReturn #False
    EndIf
    *useAnim = *Frame
  Else
    FillMemory(*Frame, Int(SizeOf(PicAnimFrame)), 0)
    PicAnimFrameReset(*Frame)
  EndIf
  If SkyMode : *sky = @gMRIAnim\Sky : EndIf
  If MaskedMode : *masked = @gMRIAnim\Masked : EndIf
  If SpriteMode : *sprite = @gMRIAnim\SpriteCfg : EndIf
  If WeaponMode
    If PSpriteConfigInit(@gMRIAnim\PSpriteCfg, 1, FlashMode,
                         @gMRIAnim\Sprites) = #False
      ProcedureReturn #False
    EndIf
    *psprite = @gMRIAnim\PSpriteCfg
  EndIf
  If PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View, @gMRIAnim\Projection,
                      @gMRIAnim\F, @gMRIAnim\C, @gMRIAnim\Cm,
                      @gMRIAnim\Target, @gMRIAnim\Result, #True, 0, *sky,
                      *masked, *sprite, *psprite, *useAnim) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallFrameHash64(@gMRIAnim\Target, *OutHash)
EndProcedure

Procedure MRIBuildPI01Like(FileName.s, SceneMode.i)
  If MRISelectWadBuild(FileName, SceneMode) = #False
    MRICheckRaw(#False, "PI scene WAD build failed")
  EndIf
EndProcedure

Procedure MRIBuildPIScene()
EndProcedure

Procedure MRIBuildPISceneTrampoline()
EndProcedure

Procedure.i MRIRenderPI(FileName.s, SceneMode.i, Marker.s, *FrameBytes.Byte,
                        *OutHash.Quad, *OutResult.PlaneRenderResult,
                        UseSky.i, SkyMapName.s, *OutOk.Long)
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected l.MapLevel
  Protected v.WallView
  Protected proj.Projection
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected sky.SkyConfig
  Protected hash.q = 0
  Protected ok.i = #False

  If MRISelectWadBuild(FileName, SceneMode) = #False
    ProcedureReturn #False
  EndIf
  If MRISessionOpen(FileName, Marker, @p, @t, @f, @c, @l, @v, @proj) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@frame, 320, 200) = #False Or
     PlaneRenderResultReset(@result) = #False
    MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)
    ProcedureReturn #False
  EndIf
  If UseSky <> 0
    If SkyConfigFromMapName(SkyMapName, @sky) = #False
      MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)
      ProcedureReturn #False
    EndIf
    ok = PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @frame, @result,
                          #False, 0, @sky)
  Else
    ok = PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @frame, @result,
                          #True, 0)
  EndIf
  If ok
    If MRIFrameHash(@frame) <> result\Hash
      ok = #False
    EndIf
    If *FrameBytes <> 0
      CopyMemory(frame\Pixels, *FrameBytes, #MRI_Pixels)
    EndIf
    If *OutHash <> 0
      hash = result\Hash
      PokeQ(*OutHash, hash)
    EndIf
    If *OutResult <> 0
      *OutResult\Hash = result\Hash
      *OutResult\WallSourceOverlaps = result\WallSourceOverlaps
      *OutResult\WallSourceOverlapsVerified = result\WallSourceOverlapsVerified
      *OutResult\ProvenanceEnabled = result\ProvenanceEnabled
      *OutResult\ProvenanceAllocations = result\ProvenanceAllocations
      *OutResult\ProvenanceBytes = result\ProvenanceBytes
      *OutResult\PlanePixels = result\PlanePixels
      *OutResult\FloorPixels = result\FloorPixels
      *OutResult\CeilingPixels = result\CeilingPixels
      *OutResult\WallDrawnPixels = result\WallDrawnPixels
      *OutResult\WallCoveredPixels = result\WallCoveredPixels
    EndIf
  EndIf
  *OutOk\l = Bool(ok)
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)
  ProcedureReturn ok
EndProcedure

Declare.i MRIPIWConfigure(Flash.i)

; ---------------------------------------------------------------------------
; MRI01 - complete synthetic frames across fixtures/modes
; ---------------------------------------------------------------------------
Procedure MRI01()
  Protected *buf.Byte = AllocateMemory(#MRI_Pixels)
  Protected hash.q = 0
  Protected result.PlaneRenderResult
  Protected ok.l = 0
  Protected mism.l = 0
  Protected i.i
  Protected fileName.s
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected l.MapLevel
  Protected v.WallView
  Protected proj.Projection
  Protected base.FrameBuffer
  Protected maskedFrame.FrameBuffer
  Protected baseResult.PlaneRenderResult
  Protected maskedResult.PlaneRenderResult
  Protected skyCfg.SkyConfig
  Protected maskedCfg.MaskedRenderConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hashA.q = 0
  Protected hashB.q = 0

  MRIBegin("MRI01", "Exact synthetic frames: PI, DI, SPI, PIW and ANI independent fixtures")
  MRICheck(*buf <> 0, "synthetic frame capture buffer allocated")

  ; PI01 / PI02 legacy independent full-frame fixtures.
  MRICheck(MRISelectWadBuild("mri_pi01.wad", 1), "PI01 synthetic WAD built")
  MRICheck(MRISessionOpen("mri_pi01.wad", "E1M1", @p, @t, @f, @c, @l, @v, @proj),
           "PI01 session opened")
  MRICheck(FrameBufferCreate(@base, 320, 200) And PlaneRenderResultReset(@result),
           "PI01 frame/result ready")
  MRICheck(PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @base, @result, #True, 0),
           "PI01 combined frame renders")
  MRICheck(MRIMismatch(base\Pixels, ?PLGOLD_PI01_Frame) = 0,
           "PI01 all 64000 bytes equal accepted PI fixture")
  MRICheck(result\Hash = #PLGOLD_PI01_Hash And MRIFrameHash(@base) = #PLGOLD_PI01_Hash,
           "PI01 hash equals independent fixture hash")
  PlaneRenderResultReset(@result) : FrameBufferReset(@base)
  MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)

  MRICheck(MRISelectWadBuild("mri_pi02.wad", 2), "PI02 synthetic WAD built")
  MRICheck(MRISessionOpen("mri_pi02.wad", "E2M1", @p, @t, @f, @c, @l, @v, @proj),
           "PI02 session opened")
  MRICheck(FrameBufferCreate(@base, 320, 200) And PlaneRenderResultReset(@result),
           "PI02 frame/result ready")
  MRICheck(PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @base, @result, #True, 0),
           "PI02 combined frame renders")
  MRICheck(MRIMismatch(base\Pixels, ?PLGOLD_PI02_Frame) = 0,
           "PI02 all 64000 bytes equal accepted PI fixture")
  MRICheck(result\Hash = #PLGOLD_PI02_Hash, "PI02 hash equals independent fixture hash")
  PlaneRenderResultReset(@result) : FrameBufferReset(@base)
  MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)

  ; SPI02 sky frame fixture with nonidentity COLORMAP map.
  MRICheck(SkyBuildSceneWad("mri_spi02.wad", "E1M1", 17, 9, 512, 128, 0, 0, 0,
                            1, 1, 1, 2), "SPI02 outdoor synthetic WAD built")
  MRICheck(MRISessionOpen("mri_spi02.wad", "E1M1", @p, @t, @f, @c, @l, @v, @proj),
           "SPI02 session opened")
  MRICheck(FrameBufferCreate(@base, 320, 200) And PlaneRenderResultReset(@result),
           "SPI02 frame/result ready")
  MRICheck(SkyConfigFromMapName("E1M1", @skyCfg), "SPI02 sky config resolved")
  MRICheck(PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @base, @result, #False, 0,
                            @skyCfg), "SPI02 sky frame renders")
  MRICheck(MRIMismatch(base\Pixels, ?SKYGOLD_Pi02Frame) = 0,
           "SPI02 all 64000 bytes equal accepted sky fixture")
  MRICheck(result\Hash = #SKYGOLD_Pi02Hash And
           result\SkyWallUnique + result\SkyRegularUnique + result\SkySkyUnique +
           result\SkyUncoveredPixels = #MRI_Pixels,
           "SPI02 hash and sky layer split exact")
  PlaneRenderResultReset(@result) : FrameBufferReset(@base)
  MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)

  ; DI01 masked/overlay fixture.
  MRICheck(MaskedBuildWad("mri_di01.wad", 0, #False), "DI01 synthetic masked WAD built")
  MRICheck(MRISessionOpen("mri_di01.wad", "E1M1", @p, @t, @f, @c, @l, @v, @proj),
           "DI01 session opened")
  MRICheck(FrameBufferCreate(@base, 320, 200) And
           FrameBufferCreate(@maskedFrame, 320, 200) And
           PlaneRenderResultReset(@baseResult) And
           PlaneRenderResultReset(@maskedResult), "DI01 frames/results ready")
  MRICheck(SkyConfigFromMapName("E1M1", @skyCfg), "DI01 sky config")
  MRICheck(MaskedRenderConfigInit(@maskedCfg, #True), "DI01 masked config")
  MRICheck(PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @base, @baseResult,
                            #False, 0, @skyCfg), "DI01 base frame renders")
  MRICheck(MRIMismatch(base\Pixels, ?MASKGOLD_BaseFrame) = 0 And
           baseResult\Hash = #MASKGOLD_BaseHash,
           "DI01 base all 64000 bytes/hash equal accepted fixture")
  MRICheck(PlaneRenderFrame(@l, @v, @proj, @f, @t, @c, @maskedFrame,
                            @maskedResult, #False, 0, @skyCfg, @maskedCfg),
           "DI01 masked frame renders")
  MRICheck(MRIMismatch(maskedFrame\Pixels, ?MASKGOLD_Frame) = 0 And
           maskedResult\Hash = #MASKGOLD_FinalHash,
           "DI01 masked all 64000 bytes/hash equal accepted fixture")
  MRICheck(maskedResult\DrawSegCapturedColumns = maskedResult\DrawSegMaskedCells And
           maskedResult\DrawSegConsumedColumns = maskedResult\DrawSegMaskedCells And
           maskedResult\DrawSegPendingColumns = 0 And
           maskedResult\MaskedOutsideOverlayDiff = 0 And
           maskedResult\MaskedWrites = maskedResult\MaskedUniquePixels +
                                      maskedResult\MaskedRepeatedWrites,
           "DI01 masked capture/consumption/outside invariants exact")
  PlaneRenderResultReset(@baseResult) : PlaneRenderResultReset(@maskedResult)
  FrameBufferReset(@base) : FrameBufferReset(@maskedFrame)
  MRISessionClose(@p, @t, @f, @c, @l, @v, @proj)

  ; PIW01/PIW02 PSprite overlay fixture through full pipeline.
  MRICheck(PSpriteTestSceneOpen(0, 0, 0, 1, 0), "PIW synthetic PSprite scene opens")
  MRICheck(MRIPIWConfigure(0), "PIW pistol ready config/model built")
  MRICheck(PSpriteTestSceneDraw(), "PIW pistol ready overlay drawn")
  MRICheck(MRIMismatch(gPSpriteTestScene\Frame\Pixels, ?PSPRGOLD_WeaponFrame) = 0,
           "PIW01 all 64000 bytes equal accepted weapon fixture")
  MRICheck(PSpriteTestFrameHash() = #PSPRGOLD_WeaponHash And
           gPSpriteTestScene\Draw\OutsideDiff = 0 And
           gPSpriteTestScene\Draw\MaskErrors = 0,
           "PIW01 hash equals fixture and overlay mask audit clean")
  MRICheck(MRIPIWConfigure(1), "PIW pistol+flash config/model built")
  MRICheck(PSpriteTestSceneDraw(), "PIW pistol+flash overlay drawn")
  MRICheck(MRIMismatch(gPSpriteTestScene\Frame\Pixels, ?PSPRGOLD_TwoLayerFrame) = 0,
           "PIW02 all 64000 bytes equal accepted two-layer fixture")
  MRICheck(PSpriteTestFrameHash() = #PSPRGOLD_TwoLayerHash And
           gPSpriteTestScene\Draw\Weapon\Writes = #PSPRGOLD_WeaponWrites And
           gPSpriteTestScene\Draw\Flash\Writes = #PSPRGOLD_FlashWrites And
           gPSpriteTestScene\Draw\Intersection = #PSPRGOLD_Intersection And
           gPSpriteTestScene\Draw\UnionUnique = #PSPRGOLD_Union,
           "PIW02 hash/write/intersection/union counts equal fixture")
  PSpriteTestSceneClose()

  ; ANI01 / ANI02 animation and overlay full-frame fixtures.
  MRICheck(MRIOpenAnim(0), "ANI synthetic animation scene opens")
  MRICheck(AnimSupportFrame(@gMRIAnim, #False, 0, @frame, @cfg),
           "ANI disabled identity snapshot built")
  MRICheck(MRIAnimRender(#False, 0, #True, #True, #False, #False, #False,
                         @hashA, @frame, @cfg) And
           MRIMismatch(gMRIAnim\Target\Pixels, ?ANIMFGOLD_Frame0) = 0 And
           hashA = PeekQ(?ANIMFGOLD_Hashes),
           "ANI01 disabled identity equals independent full-frame fixture")
  MRICheck(MRIAnimRender(#True, 0, #True, #True, #False, #False, #False,
                         @hashA, @frame, @cfg) And
           MRIMismatch(gMRIAnim\Target\Pixels, ?ANIMFGOLD_Frame1) = 0 And
           hashA = PeekQ(?ANIMFGOLD_Hashes + 8),
           "ANI01 explicit t0 equals independent phase-1 fixture")
  MRICheck(MRIAnimRender(#True, 8, #True, #True, #False, #False, #False,
                         @hashB, @frame, @cfg) And
           MRIMismatch(gMRIAnim\Target\Pixels, ?ANIMFGOLD_Frame2) = 0 And
           hashB = PeekQ(?ANIMFGOLD_Hashes + 16),
           "ANI01 explicit t8 equals independent phase-2 fixture")
  MRICheck(MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                         @hashA, @frame, @cfg) And
           MRIMismatch(gMRIAnim\Target\Pixels, ?ANIMOGOLD_Frame0) = 0 And
           hashA = PeekQ(?ANIMOGOLD_Hashes),
           "ANI02 t0 full overlay equals independent masked/sprite/PSprite fixture")
  MRICheck(gMRIAnim\Result\DrawSegPendingColumns = 0 And
           gMRIAnim\Result\SpriteWrites = PeekL(?ANIMOGOLD_Meta0 + 8) And
           gMRIAnim\Result\PSpriteWeaponWrites = PeekL(?ANIMOGOLD_Meta0 + 12),
           "ANI02 t0 ordered overlay counts match fixture metadata")
  MRICheck(MRIAnimRender(#True, 8, #True, #True, #True, #True, #False,
                         @hashB, @frame, @cfg) And
           MRIMismatch(gMRIAnim\Target\Pixels, ?ANIMOGOLD_Frame1) = 0 And
           hashB = PeekQ(?ANIMOGOLD_Hashes + 8),
           "ANI02 t8 full overlay equals independent phase fixture")
  MRICheck(gMRIAnim\Result\DrawSegPendingColumns = 0 And
           gMRIAnim\Result\MaskedWrites = PeekL(?ANIMOGOLD_Meta1 + 44),
           "ANI02 t8 masked write count and pending contract match fixture")
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMRIAnim)
  FreeMemory(*buf)
EndProcedure

Procedure.i MRIPIWConfigure(Flash.i)
  If PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, 1, Flash,
                       @gPSpriteTestScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetPosition(@gPSpriteTestScene\PSpriteConfig, 65536,
                              2097152) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, 0, 0, 0,
                                 0, 0, 0, 0) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn PSpriteTestSceneBuildModel()
EndProcedure

; ---------------------------------------------------------------------------
; MRI02 - synthetic provenance and signed-angle positive/negative/recovery
; ---------------------------------------------------------------------------
Procedure.i MRIRenderSceneWithTrace(FileName.s, SceneMode.i, ExpectedHash.q,
                                    ExpectedOverlaps.l, *OutOk.Long)
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected proj.Projection
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected trace.PlaneOverlapTrace
  Protected rec.PlaneOverlapRecord
  Protected plan.WallSpanPlan
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected ok.i = #False
  Protected traceCount.l = 0
  Protected traceCap.l = 0
  Protected traceAlloc.l = 0
  Protected i.l
  Protected recordsOk.i = 1

  If MRISelectWadBuild(FileName, SceneMode) = #False
    ProcedureReturn #False
  EndIf
  If MRISessionOpen(FileName, "E1M1", @p, @t, @f, @c, @level, @view, @proj) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@frame, 320, 200) = #False Or
     PlaneRenderResultReset(@result) = #False
    MRISessionClose(@p, @t, @f, @c, @level, @view, @proj)
    ProcedureReturn #False
  EndIf
  If PlaneOverlapTraceBegin(@trace, 4096) = #False
    PlaneRenderResultReset(@result) : FrameBufferReset(@frame)
    MRISessionClose(@p, @t, @f, @c, @level, @view, @proj)
    ProcedureReturn #False
  EndIf
  ok = PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result,
                        #True, 0, 0, 0, 0, 0, 0, @trace)
  If ok = #False
    PrintN("  scene render error: " + PlaneRenderLastError())
  Else
    MRICheck(result\Hash = ExpectedHash And MRIFrameHash(@frame) = ExpectedHash,
             FileName + " exact frame hash equals independent fixture")
    MRICheck(result\WallSourceOverlaps = ExpectedOverlaps,
             FileName + " source overlap count equals fixture")
    MRICheck(result\WallSourceOverlapsVerified = result\WallSourceOverlaps,
             FileName + " every overlap producer-verified")
    MRICheck(result\ProvenanceEnabled = 1 And result\ProvenanceAllocations = 1 And
             result\ProvenanceBytes = 256000,
             FileName + " lazy bounded provenance sidecar exact")
    MRICheck(PlaneOverlapTraceGetStats(@trace, @traceCount, @traceCap, @traceAlloc) And
             traceCount = result\WallSourceOverlaps And traceCap = 4096,
             FileName + " trace holds one record per accepted overlap")
    MRICheck(result\WallCoveredPixels + result\PlanePixels = #MRI_Pixels And
             result\WallCoveredPixels + result\WallSourceOverlaps = result\WallDrawnPixels,
             FileName + " ownership disjoint and painted-wall accounting exact")
    For i = 0 To traceCount - 1
      If PlaneOverlapTraceGet(@trace, i, @rec) = #False Or
         PlaneRenderGetPlan(@result, rec\WallSpanIndex, @plan) = #False
        recordsOk = 0
        Break
      EndIf
      If rec\WallSpanIndex <> rec\PlaneBandSpan Or plan\ClosedDoor = 0
        recordsOk = 0
      EndIf
      If rec\CoverageCode = #WALLCOVER_ClosedTop
        If rec\PlaneIsFloor = 0 Or plan\TopTier = 0
          recordsOk = 0
        EndIf
      ElseIf rec\CoverageCode = #WALLCOVER_ClosedBottom
        If rec\PlaneIsFloor <> 0 Or plan\BottomTier = 0
          recordsOk = 0
        EndIf
      Else
        recordsOk = 0
      EndIf
      If rec\MarkedTop > rec\Y Or rec\Y > rec\MarkedBottom
        recordsOk = 0
      EndIf
    Next
    MRICheck(recordsOk <> 0, FileName + " every trace record matches same span/code/marked band")
  EndIf
  PlaneOverlapTraceReset(@trace)
  PlaneRenderResultReset(@result) : FrameBufferReset(@frame)
  MRISessionClose(@p, @t, @f, @c, @level, @view, @proj)
  *OutOk\l = Bool(ok)
  ProcedureReturn ok
EndProcedure

Procedure MRI02()
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected l.MapLevel
  Protected v.WallView
  Protected proj.Projection
  Protected base.FrameBuffer
  Protected triTally.PlaneDrawTally
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MRI_Pixels)
  Protected *prods.Long = AllocateMemory(#MRI_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  Protected *flatBytes.Byte = AllocateMemory(4096)
  Protected ok.l = 0
  Protected scale.l = 777
  Protected scale2.l = 888
  Protected idx.l = 0
  Protected sine.l = 0
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected i.l

  MRIBegin("MRI02", "Synthetic closed-door provenance and signed-angle replays")
  MRICheck(MRISelectWadBuild("mri_rc01.wad", 3) And
           MRIRenderSceneWithTrace("mri_rc01.wad", 3, #RCG_RI01_HashValue,
                                   #RCG_RI01_SourceOverlaps, @ok) And ok <> 0,
           "RC01 closed-door scene exact frame/overlap/provenance trace")
  MRICheck(MRISelectWadBuild("mri_rc02.wad", 4) And
           MRIRenderSceneWithTrace("mri_rc02.wad", 4, #RCG_RI02_HashValue,
                                   #RCG_RI02_SourceOverlaps, @ok) And ok <> 0,
           "RC02 occluder/closed-door scene exact frame/overlap/provenance trace")
  ; Direct negative: unrelated same-type producer rejected.
  MRICheck(FrameBufferCreate(@base, 320, 200), "provenance negative frame created")
  FrameBufferClear(@base, 0)
  FillMemory(*flatBytes, 4096, 11)
  FillMemory(@flat, Int(SizeOf(FlatImage)), 0)
  flat\Magic = #FLAT_ImageMagic
  flat\Width = 64 : flat\Height = 64 : flat\PixelCount = 4096
  flat\Pixels = *flatBytes
  FillMemory(@color, Int(SizeOf(ColormapSet)), 0)
  Protected *tables.Byte = AllocateMemory(32 * 256)
  Protected m.l, q.l
  For m = 0 To 31
    For q = 0 To 255
      PokeA(*tables + m * 256 + q, (q + 9 * m) & 255)
    Next
  Next
  color\Magic = #COLORMAP_Magic : color\MapCount = 32 : color\Tables = *tables
  PlaneDrawTallyReset(@triTally)
  FillMemory(*cov, #MRI_Pixels, 0)
  FillMemory(*prods, #MRI_Pixels * SizeOf(Long), 0)
  FillMemory(*owners, 322 * SizeOf(Long), 0)
  params\XFrac = 0 : params\YFrac = 0 : params\XStep = 65536 : params\YStep = 0
  params\MapIndex = 0
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_ClosedTop)
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  PokeL(*owners + (87 + 1) * SizeOf(Long), 7)
  MRICheck(PlaneDrawOneSpan(@base, *cov, @flat, @color, @params, 119, 87, 87,
                            @triTally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False, "unrelated same-type producer rejected")
  MRICheck(FindString(PlaneDrawLastError(), "producer mismatch") > 0,
           "unrelated producer diagnostic explicit")
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  PokeL(*owners + (87 + 1) * SizeOf(Long), 6)
  MRICheck(PlaneDrawOneSpan(@base, *cov, @flat, @color, @params, 119, 87, 87,
                            @triTally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners), "same producer accepted after correction")
  ; Signed-angle boundary and rejection semantics.
  MRICheck(WallSignedSineIndexChecked($7FFFFFFF, @idx, @sine) And idx = 4095,
           "signed fine-index upper boundary accepted")
  MRICheck(WallSignedSineIndexChecked($80000000, @idx, @sine) = #False,
           "$80000000 raw angle rejected")
  MRICheck(WallSignedSineIndexChecked($FFFFFFFF, @idx, @sine) = #False,
           "$FFFFFFFF raw angle rejected")
  MRICheck(WallScaleFromGlobalAngleChecked(0, $40000000, 0, 100 << 16,
                                           160 << 16, @scale) = #False And
           scale = 777 And FindString(WallProjectLastError(), "anglea") > 0,
           "anglea rejection preserves output and diagnostic")
  MRICheck(WallScaleFromGlobalAngleChecked(0, $20000000, $E0000000, 100 << 16,
                                           160 << 16, @scale2) = #False And
           scale2 = 888 And FindString(WallProjectLastError(), "angleb") > 0,
           "angleb rejection preserves output and diagnostic")
  ; Full-pipeline failure/recovery synthetic replay.
  MRICheck(MRIOpenAnim(0), "animation scene opens for failure/recovery")
  MRICheck(MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                         @hashA, @frame, @cfg), "baseline synthetic frame renders")
  Protected *copyA.Byte = AllocateMemory(#MRI_Pixels)
  CopyMemory(gMRIAnim\Target\Pixels, *copyA, #MRI_Pixels)
  For i = 1 To 3
    MRICheck(MRIFillPattern(@gMRIAnim\Target), "pattern target installed " + Str(i))
    gMRIAnim\SpriteCfg\TestFailureStage = 4
    MRICheck(PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View,
                              @gMRIAnim\Projection, @gMRIAnim\F,
                              @gMRIAnim\C, @gMRIAnim\Cm, @gMRIAnim\Target,
                              @gMRIAnim\Result, #True, 0, @gMRIAnim\Sky,
                              @gMRIAnim\Masked, @gMRIAnim\SpriteCfg,
                              @gMRIAnim\PSpriteCfg, @frame) = #False,
             "injected failure replay " + Str(i))
    MRICheck(MRIPatternIntact(@gMRIAnim\Target) And
             gMRIAnim\Result\Ready = 0,
             "failure preserves all 64000 bytes and publishes no result " + Str(i))
    gMRIAnim\SpriteCfg\TestFailureStage = 0
    MRICheck(MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                           @hashB, @frame, @cfg) And hashB = hashA And
             MRIBytesEqual(*copyA, gMRIAnim\Target\Pixels),
             "valid recovery reproduces baseline bytes " + Str(i))
  Next
  FreeMemory(*copyA)
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMRIAnim)
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@base) : ColormapReset(@color)
EndProcedure

; ---------------------------------------------------------------------------
; MRI03 - lifecycle stress, rollback, A->B->A and ownership ledger
; ---------------------------------------------------------------------------
Procedure MRI03()
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected *baseBytes.Byte = AllocateMemory(#MRI_Pixels)
  Protected *secondBytes.Byte = AllocateMemory(#MRI_Pixels)
  Protected *thirdBytes.Byte = AllocateMemory(#MRI_Pixels)
  Protected *fourthBytes.Byte = AllocateMemory(#MRI_Pixels)
  Protected baseAlloc.l = 0
  Protected allocState0.l = 0
  Protected allocState1.l = 0
  Protected allocState2.l = 0
  Protected allocState3.l = 0
  Protected expectedAlloc.l = 0
  Protected i.l
  Protected state.l
  Protected ok.i
  Protected *stateBytes.Byte = 0
  Protected *stateHash.Quad = 0
  Protected stateCount.l = 4
  Protected mism.l = 0
  Protected trace.PlaneSpanTrace
  Protected probe.MaskedRenderProbe

  MRIBegin("MRI03", "Synthetic lifecycle stress, injected rollback and WAD reopen")
  MRICheck(*baseBytes <> 0 And *secondBytes <> 0 And *thirdBytes <> 0 And
           *fourthBytes <> 0, "stress capture buffers allocated")
  MRICheck(MRIOpenAnim(2), "synthetic scene opens for stress")
  ; Warmup four deterministic state configurations and capture exact bytes.
  For state = 0 To 3
    ok = #False
    Select state
      Case 0
        ok = MRIAnimRender(#False, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok : CopyMemory(gMRIAnim\Target\Pixels, *baseBytes, #MRI_Pixels) : EndIf
        If ok And state = 0
          baseAlloc = gMRIAnim\Result\Allocations
          allocState0 = baseAlloc
        EndIf
      Case 1
        ok = MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok : CopyMemory(gMRIAnim\Target\Pixels, *secondBytes, #MRI_Pixels) : EndIf
        If ok : allocState1 = gMRIAnim\Result\Allocations : EndIf
      Case 2
        ok = MRIAnimRender(#True, 8, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok : CopyMemory(gMRIAnim\Target\Pixels, *thirdBytes, #MRI_Pixels) : EndIf
        If ok : allocState2 = gMRIAnim\Result\Allocations : EndIf
      Case 3
        ok = MRIAnimRender(#True, 8, #True, #True, #True, #True, #True,
                           @hashA, @frame, @cfg)
        If ok : CopyMemory(gMRIAnim\Target\Pixels, *fourthBytes, #MRI_Pixels) : EndIf
        If ok : allocState3 = gMRIAnim\Result\Allocations : EndIf
    EndSelect
    MRICheck(ok And gMRIAnim\Result\Ready = 1,
             "warmup state " + Str(state) + " full frame succeeds")
    If state = 0
      MRICheck(baseAlloc > 0 And baseAlloc < 100000,
               "warmup allocation ledger bounded")
    EndIf
  Next
  stateCount = 0
  ; 100 warm full-pipeline frames alternating identity/t0/t8 and weapon/flash.
  For i = 0 To 99
    state = i % 4
    ok = #False
    expectedAlloc = allocState0
    Select state
      Case 0
        ok = MRIAnimRender(#False, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok
          If MRIBytesEqual(gMRIAnim\Target\Pixels, *baseBytes) = #False
            mism + 1
          EndIf
        EndIf
        expectedAlloc = allocState0
      Case 1
        ok = MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok And MRIBytesEqual(gMRIAnim\Target\Pixels, *secondBytes) = #False
          mism + 1
        EndIf
        expectedAlloc = allocState1
      Case 2
        ok = MRIAnimRender(#True, 8, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok And MRIBytesEqual(gMRIAnim\Target\Pixels, *thirdBytes) = #False
          mism + 1
        EndIf
        expectedAlloc = allocState2
      Case 3
        ok = MRIAnimRender(#True, 8, #True, #True, #True, #True, #True,
                           @hashA, @frame, @cfg)
        If ok And MRIBytesEqual(gMRIAnim\Target\Pixels, *fourthBytes) = #False
          mism + 1
        EndIf
        expectedAlloc = allocState3
    EndSelect
    If ok = #False Or gMRIAnim\Result\Ready = 0 Or
       gMRIAnim\Result\Allocations <> expectedAlloc Or
       gMRIAnim\Result\DrawSegPendingColumns <> 0
      stateCount + 1
    EndIf
  Next
  MRICheck(stateCount = 0, "100 alternating full-pipeline frames deterministic")
  MRICheck(mism = 0, "all 100 frames match their captured 64000-byte state")
  MRICheck(gMRIAnim\Result\ProvenanceEnabled = 0 Or
           gMRIAnim\Result\ProvenanceBytes = 256000,
           "provenance budget bounded for synthetic scene")
  MRICheck(PicAnimFrameReset(@frame) And PicAnimFrameReset(@frame),
           "animation frame reset idempotent after stress")
  stateCount = 0
  ; 25 injected failures interleaved with recovery.
  stateCount = 0
  For i = 1 To 25
    If MRIFillPattern(@gMRIAnim\Target) = #False
      stateCount + 1
    EndIf
    If AnimSupportFrame(@gMRIAnim, #True, 8, @frame, @cfg) = #False
      stateCount + 1
    EndIf
    Select i % 3
      Case 0
        gMRIAnim\Masked\TestFailureStage = 1
        gMRIAnim\SpriteCfg\TestFailureStage = 0
        gMRIAnim\PSpriteCfg\TestFailureStage = 0
        ok = PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View,
                              @gMRIAnim\Projection, @gMRIAnim\F,
                              @gMRIAnim\C, @gMRIAnim\Cm, @gMRIAnim\Target,
                              @gMRIAnim\Result, #True, 0, @gMRIAnim\Sky,
                              @gMRIAnim\Masked, 0, 0, @frame)
      Case 1
        gMRIAnim\Masked\TestFailureStage = 0
        gMRIAnim\SpriteCfg\TestFailureStage = 4
        gMRIAnim\PSpriteCfg\TestFailureStage = 0
        ok = PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View,
                              @gMRIAnim\Projection, @gMRIAnim\F,
                              @gMRIAnim\C, @gMRIAnim\Cm, @gMRIAnim\Target,
                              @gMRIAnim\Result, #True, 0, @gMRIAnim\Sky,
                              @gMRIAnim\Masked, @gMRIAnim\SpriteCfg,
                              @gMRIAnim\PSpriteCfg, @frame)
      Default
        gMRIAnim\Masked\TestFailureStage = 0
        gMRIAnim\SpriteCfg\TestFailureStage = 0
        PSpriteConfigInit(@gMRIAnim\PSpriteCfg, 1, 1, @gMRIAnim\Sprites)
        gMRIAnim\PSpriteCfg\TestFailureStage = 8
        ok = PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View,
                              @gMRIAnim\Projection, @gMRIAnim\F,
                              @gMRIAnim\C, @gMRIAnim\Cm, @gMRIAnim\Target,
                              @gMRIAnim\Result, #True, 0, @gMRIAnim\Sky,
                              @gMRIAnim\Masked, @gMRIAnim\SpriteCfg,
                              @gMRIAnim\PSpriteCfg, @frame)
    EndSelect
    If ok <> 0 Or gMRIAnim\Result\Ready <> 0 Or
       MRIPatternIntact(@gMRIAnim\Target) = #False
      stateCount + 1
    EndIf
    gMRIAnim\Masked\TestFailureStage = 0
    gMRIAnim\SpriteCfg\TestFailureStage = 0
    gMRIAnim\PSpriteCfg\TestFailureStage = 0
    Select i % 2
      Case 0
        ok = MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok = 0 Or MRIBytesEqual(gMRIAnim\Target\Pixels, *secondBytes) = #False
          stateCount + 1
        EndIf
      Default
        ok = MRIAnimRender(#False, 0, #True, #True, #True, #True, #False,
                           @hashA, @frame, @cfg)
        If ok = 0 Or MRIBytesEqual(gMRIAnim\Target\Pixels, *baseBytes) = #False
          stateCount + 1
        EndIf
    EndSelect
    If ok = 0 Or gMRIAnim\Result\Ready = 0
      stateCount + 1
    EndIf
  Next
  MRICheck(stateCount = 0, "25 interleaved failures preserve target and recover")
  MRICheck(MRIFillPattern(@gMRIAnim\Target), "pattern target for failed-state metadata")
  AnimSupportFrame(@gMRIAnim, #True, 8, @frame, @cfg)
  gMRIAnim\Masked\TestFailureStage = 1
  MRICheck(PlaneRenderFrame(@gMRIAnim\Level, @gMRIAnim\View,
                            @gMRIAnim\Projection, @gMRIAnim\F,
                            @gMRIAnim\C, @gMRIAnim\Cm, @gMRIAnim\Target,
                            @gMRIAnim\Result, #True, 0, @gMRIAnim\Sky,
                            @gMRIAnim\Masked, 0, 0, @frame) = #False And
           gMRIAnim\Result\Ready = 0 And gMRIAnim\Result\Plans = 0 And
           gMRIAnim\Result\Allocations = 0 And MRIPatternIntact(@gMRIAnim\Target),
           "failed transaction publishes zero metadata and preserves 64000 bytes")
  gMRIAnim\Masked\TestFailureStage = 0
  ; Caller-owned trace/probe contracts and restore.
  PlaneSpanTraceReset(@trace)
  FillMemory(@probe, Int(SizeOf(MaskedRenderProbe)), 0)
  MRICheck(MaskedRenderProbeInit(@probe) And MaskedRenderProbeRelease(@probe),
           "masked probe init/release clean")
  AnimSupportClose(@gMRIAnim)
  ; WAD A -> reopen -> reopen A frame byte identity.
  MRICheck(MRIOpenAnim(2) And
           MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                         @hashA, @frame, @cfg) And
           MRIBytesEqual(gMRIAnim\Target\Pixels, *secondBytes),
           "WAD reopen A at t0 reproduces exact 64000 bytes")
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMRIAnim)
  MRICheck(MRIOpenAnim(2) And
           MRIAnimRender(#True, 0, #True, #True, #True, #True, #False,
                         @hashB, @frame, @cfg) And hashB = hashA And
           MRIBytesEqual(gMRIAnim\Target\Pixels, *secondBytes),
           "second WAD reopen reproduces hash and bytes")
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMRIAnim)
  MRICheck(WADIsOpen() = #False, "scene cleanup leaves no open WAD")
  FreeMemory(*fourthBytes) : FreeMemory(*thirdBytes) : FreeMemory(*secondBytes)
  FreeMemory(*baseBytes)
EndProcedure

; ---------------------------------------------------------------------------
; MRI04 - headless capture, independent scale and image upload
; ---------------------------------------------------------------------------
Procedure MRI04()
  Protected *palBytes.Byte = AllocateMemory(768)
  Protected pal.PaletteSet
  Protected frame.FrameBuffer
  Protected *rgba.Byte = AllocateMemory(960 * 600 * 4)
  Protected *raw.Byte = AllocateMemory(#MRI_Pixels)
  Protected *readData.Byte = AllocateMemory(#MRI_Pixels)
  Protected path.s
  Protected written.q = 0
  Protected image.i
  Protected x.i, y.i, i.i, idx.i
  Protected er.i, eg.i, eb.i
  Protected mism.i = 0
  Protected hash.q = 0
  Protected file.i
  Protected readCount.i
  Protected pitch.i, format.i
  Protected baseFormat.i
  Protected supported.i = #False
  Protected color.l
  Protected expectedHash.q = 0

  MRIBegin("MRI04", "Headless raw output, independent 3x scaling and image upload")
  MRICheck(*palBytes <> 0 And *rgba <> 0 And *raw <> 0 And *readData <> 0,
           "capture/scale/upload buffers allocated")
  For i = 0 To 255
    PokeA(*palBytes + i * 3, (i * 3 + 5) & 255)
    PokeA(*palBytes + i * 3 + 1, (i * 5 + 7) & 255)
    PokeA(*palBytes + i * 3 + 2, (i * 11 + 13) & 255)
  Next
  PokeA(*palBytes + 0, 1) : PokeA(*palBytes + 1, 2) : PokeA(*palBytes + 2, 3)
  PokeA(*palBytes + 255 * 3, 250) : PokeA(*palBytes + 255 * 3 + 1, 240)
  PokeA(*palBytes + 255 * 3 + 2, 230)
  FillMemory(@pal, Int(SizeOf(PaletteSet)), 0)
  MRICheck(PaletteDecode(*palBytes, 768, @pal), "synthetic palette decoded")
  MRICheck(FrameBufferCreate(@frame, 320, 200), "canonical frame created")
  For y = 0 To 199
    For x = 0 To 319
      idx = (x * 7 + y * 13 + (x / 3) * 29 + (y / 5) * 31) & 255
      PokeA(frame\Pixels + y * 320 + x, idx)
    Next
  Next
  PokeA(frame\Pixels + 0, 0)
  PokeA(frame\Pixels + 319, 255)
  PokeA(frame\Pixels + 199 * 320, 255)
  PokeA(frame\Pixels + 199 * 320 + 319, 0)
  MRICheck(FrameBufferScaleNearestRGBA(@frame, @pal, 0, 3, *rgba, 960 * 600 * 4),
           "production 3x scale conversion succeeds")
  For y = 0 To 599
    For x = 0 To 959
      idx = PeekA(frame\Pixels + (y / 3) * 320 + (x / 3))
      er = PeekA(*palBytes + idx * 3)
      eg = PeekA(*palBytes + idx * 3 + 1)
      eb = PeekA(*palBytes + idx * 3 + 2)
      i = (y * 960 + x) * 4
      If PeekA(*rgba + i) <> er Or PeekA(*rgba + i + 1) <> eg Or
         PeekA(*rgba + i + 2) <> eb Or PeekA(*rgba + i + 3) <> 255
        mism + 1
      EndIf
    Next
  Next
  MRICheck(mism = 0, "all 576000 scaled pixels equal independent palette formula")
  MRICheck(PeekA(*rgba + 0) = 1 And PeekA(*rgba + 1) = 2 And PeekA(*rgba + 2) = 3,
           "index 0 opaque RGB exact")
  MRICheck(PeekA(*rgba + (599 * 960 + 959) * 4) = 1 And
           PeekA(*rgba + (599 * 960 + 959) * 4 + 2) = 3,
           "opposite corner index 0 exact")
  ; Raw capture contract.
  MRICheck(WallTexPrepareFixtureDirectory(), "fixture capture directory ready")
  path = WallTexFixturePath("mri frame out 04.bin")
  DeleteFile(path)
  For i = 0 To #MRI_Pixels - 1
    PokeA(*raw + i, PeekA(frame\Pixels + i))
  Next
  expectedHash = -3750763034362895579
  For i = 0 To #MRI_Pixels - 1
    expectedHash = expectedHash ! PeekA(*raw + i)
    expectedHash = expectedHash * 1099511628211
  Next
  MRICheck(FrameOutputWriteExclusive(path, *raw, #MRI_Pixels, @written) And
           written = #MRI_Pixels And FileSize(path) = #MRI_Pixels,
           "raw capture written with exact 64000-byte size and path spaces")
  file = ReadFile(#PB_Any, path)
  MRICheck(file <> 0, "capture file reopens")
  If file <> 0
    readCount = ReadData(file, *readData, #MRI_Pixels)
    CloseFile(file)
    MRICheck(readCount = #MRI_Pixels And MRIBytesEqual(*readData, *raw),
             "capture bytes exactly equal indexed frame (no header/banner)")
    hash = -3750763034362895579
    For i = 0 To #MRI_Pixels - 1
      hash = hash ! PeekA(*readData + i)
      hash = hash * 1099511628211
    Next
    MRICheck(hash = expectedHash, "captured raw hash equals independent frame hash")
  EndIf
  MRICheck(FrameOutputWriteExclusive(path, *raw, #MRI_Pixels, @written) = #False,
           "existing capture destination cannot be overwritten")
  MRICheck(FrameOutputWriteExclusive(WallTexFixturePath("mri_missing\\x.bin"),
                                     *raw, #MRI_Pixels, @written) = #False,
           "missing parent rejected without creating file")
  MRICheck(FrameOutputWriteExclusive(WallTexFixturePath("mri_zero.bin"), *raw, 0,
                                     @written) = #False, "zero byte count rejected")
  MRICheck(FileSize(WallTexFixturePath("mri_zero.bin")) = -1,
           "rejected capture leaves no output file")
  DeleteFile(path)
  ; Image upload synthetic comparison using PB image readback.
  image = CreateImage(#PB_Any, 64, 32, 32)
  MRICheck(image <> 0, "headless PB image created")
  If image <> 0
    Protected *up.Byte = AllocateMemory(64 * 32 * 4)
    Protected *exp.Byte = AllocateMemory(64 * 32 * 4)
    For y = 0 To 31
      For x = 0 To 63
        i = (y * 64 + x) * 4
        PokeA(*up + i, (x * 5 + y * 3 + 1) & 255)
        PokeA(*up + i + 1, (x * 7 + y * 11 + 2) & 255)
        PokeA(*up + i + 2, (x * 13 + y * 17 + 3) & 255)
        PokeA(*up + i + 3, 255)
        PokeA(*exp + i, PeekA(*up + i))
        PokeA(*exp + i + 1, PeekA(*up + i + 1))
        PokeA(*exp + i + 2, PeekA(*up + i + 2))
      Next
    Next
    MRICheck(VideoUploadRGBA(*up, 64, 32, image), "VideoUploadRGBA succeeds")
    If StartDrawing(ImageOutput(image)) <> 0
      format = DrawingBufferPixelFormat()
      pitch = DrawingBufferPitch()
      baseFormat = format & ~#PB_PixelFormat_ReversedY
      supported = Bool(baseFormat = #PB_PixelFormat_32Bits_RGB Or baseFormat = #PB_PixelFormat_32Bits_BGR Or baseFormat = #PB_PixelFormat_24Bits_RGB Or baseFormat = #PB_PixelFormat_24Bits_BGR)
      MRICheck(pitch >= 64 * 3 And supported, "upload buffer pitch/format supported")
      mism = 0
      For y = 0 To 31
        For x = 0 To 63
          i = (y * 64 + x) * 4
          color = Point(x, y)
          If Red(color) <> PeekA(*exp + i) Or Green(color) <> PeekA(*exp + i + 1) Or
             Blue(color) <> PeekA(*exp + i + 2)
            mism + 1
          EndIf
        Next
      Next
      StopDrawing()
      MRICheck(mism = 0, "all 2048 uploaded pixels equal independent RGB readback")
      PrintN("  upload format=" + Str(format) + " pitch=" + Str(pitch))
    EndIf
    FreeMemory(*exp) : FreeMemory(*up)
    FreeImage(image)
  EndIf
  FrameBufferReset(@frame) : PaletteReset(@pal)
  FreeMemory(*readData) : FreeMemory(*raw) : FreeMemory(*rgba) : FreeMemory(*palBytes)
EndProcedure

Procedure Main()
  OpenConsole()
  If WallTexPrepareFixtureDirectory() = #False
    PrintN("M4-07 release integration suite: fixture directory unavailable")
    End 1
  EndIf
  MRI01()
  MRI02()
  MRI03()
  MRI04()
  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("Cases: " + Str(gMRICases) + ", assertions: " + Str(gMRIAssertions) +
         ", failures: " + Str(gMRIFailures))
  If gMRIFailures = 0 And gMRICases = 4
    PrintN("RESULT: PASS")
    End 0
  EndIf
  PrintN("RESULT: FAIL")
  End gMRIFailures + Bool(gMRICases <> 4)
EndProcedure

Main()
