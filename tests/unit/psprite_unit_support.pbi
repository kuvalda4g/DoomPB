; -----------------------------------------------------------------------------
; DoomPB - M4-05 PSprite unit/integration test scene support
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic-only owner of one WAD/resource/map/projection/view/lighting/model
; scene. No owner IWAD, commercial art or display window.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PSPRITEUNITSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_PSPRITEUNITSUPPORT_PBI = 1

XIncludeFile "../integration/psprite_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Renderer/PSpriteDraw.pbi"

#PSPRUNIT_Pixels = 320 * 200

Structure PSpriteTestScene
  PNames.PNamesTable
  Textures.TextureCatalog
  Flats.FlatCatalog
  Colormap.ColormapSet
  Level.MapLevel
  Projection.Projection
  View.WallView
  Sky.SkyConfig
  Masked.MaskedRenderConfig
  Sprites.SpriteCatalog
  SpriteConfig.SpriteRenderConfig
  PSpriteConfig.PSpriteRenderConfig
  Table.WallScalelightTable
  Model.PSpriteRenderResult
  Draw.PSpriteDrawResult
  Frame.FrameBuffer
  Target.FrameBuffer
  Result.PlaneRenderResult
  Thing.l
  Sub.l
  Sector.l
  *WeaponMask.Byte
  *FlashMask.Byte
  *UnionMask.Byte
  *BaseCopy.Byte
  MaskMemory.i
  BaseMemory.i
  Open.i
  ModelReady.i
  DrawReady.i
  FlipPistol.i
  ColormapBase.l
  ColormapStep.l
EndStructure

Global gPSpriteTestScene.PSpriteTestScene

Procedure.i PSpriteTestSceneOpen(FlipPistol.i = #False, ColormapBase.l = 0,
                                 ColormapStep.l = 0, WeaponId.l = 1,
                                 FlashEnabled.i = #False,
                                 BrokenPistol.i = #False,
                                 WeaponVariant.l = 0)
  Protected fileName.s

  If WallTexPrepareFixtureDirectory() = #False
    PrintN("  scene open: fixture directory")
    ProcedureReturn #False
  EndIf
  fileName = "psprite_" + Str(FlipPistol) + "_" + Str(ColormapBase) + "_" +
             Str(ColormapStep) + "_" + Str(BrokenPistol) + "_" +
             Str(WeaponVariant) + ".wad"
  If PSpriteSupportBuildWad(fileName, FlipPistol, ColormapBase, ColormapStep,
                            BrokenPistol, WeaponVariant) = #False
    PrintN("  scene open: WAD build")
    ProcedureReturn #False
  EndIf
  If WADOpen(WallTexFixturePath(fileName)) = #False
    PrintN("  scene open: WAD open: " + WADLastError())
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@gPSpriteTestScene\PNames,
                              @gPSpriteTestScene\Textures) = #False Or
     WallTexDecodeWallFlats(@gPSpriteTestScene\Flats) = #False Or
     WallTexDecodeWallColormap(@gPSpriteTestScene\Colormap) = #False
    PrintN("  scene open: decode resources")
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", @gPSpriteTestScene\Level) = #False
    PrintN("  scene open: map load: " + MapLevelLastError())
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(@gPSpriteTestScene\Level, @gPSpriteTestScene\Flats,
                               @gPSpriteTestScene\Textures) = #False
    PrintN("  scene open: resource validate")
    ProcedureReturn #False
  EndIf
  If ProjectionInitClassic(@gPSpriteTestScene\Projection) = #False
    PrintN("  scene open: projection")
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(@gPSpriteTestScene\Level, @gPSpriteTestScene\View,
                               @gPSpriteTestScene\Thing, @gPSpriteTestScene\Sub,
                               @gPSpriteTestScene\Sector) = #False
    PrintN("  scene open: player view")
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName("E1M1", @gPSpriteTestScene\Sky) = #False
    PrintN("  scene open: sky")
    ProcedureReturn #False
  EndIf
  If MaskedRenderConfigInit(@gPSpriteTestScene\Masked, #True) = #False
    PrintN("  scene open: masked")
    ProcedureReturn #False
  EndIf
  If SpriteCatalogBuild(@gPSpriteTestScene\Sprites) = #False
    PrintN("  scene open: sprite catalog: " + SpriteLastError())
    ProcedureReturn #False
  EndIf
  If SpriteRenderConfigInit(@gPSpriteTestScene\SpriteConfig, #True,
                            @gPSpriteTestScene\Sprites) = #False
    PrintN("  scene open: sprite config")
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, WeaponId, FlashEnabled,
                       @gPSpriteTestScene\Sprites) = #False
    PrintN("  scene open: psprite config: " + PSpriteProjectLastError())
    ProcedureReturn #False
  EndIf
  If WallScalelightTableBuild(@gPSpriteTestScene\Table,
                              @gPSpriteTestScene\Colormap) = #False
    PrintN("  scene open: light table")
    ProcedureReturn #False
  EndIf
  gPSpriteTestScene\FlipPistol = FlipPistol
  gPSpriteTestScene\ColormapBase = ColormapBase
  gPSpriteTestScene\ColormapStep = ColormapStep
  gPSpriteTestScene\Open = 1
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteTestSceneBuildModel()
  If gPSpriteTestScene\Open = 0
    ProcedureReturn #False
  EndIf
  If PSpriteRenderBuild(@gPSpriteTestScene\PSpriteConfig,
                        @gPSpriteTestScene\Level, @gPSpriteTestScene\View,
                        @gPSpriteTestScene\Table, @gPSpriteTestScene\Colormap,
                        @gPSpriteTestScene\Model) = #False
    PrintN("  model build: " + PSpriteProjectLastError())
    ProcedureReturn #False
  EndIf
  gPSpriteTestScene\ModelReady = 1
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteTestScenePrepareDraw()
  If gPSpriteTestScene\ModelReady = 0
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@gPSpriteTestScene\Frame, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferClear(@gPSpriteTestScene\Frame, #PSPRSUP_BasePixel) = #False
    ProcedureReturn #False
  EndIf
  If gPSpriteTestScene\MaskMemory = 0
    gPSpriteTestScene\MaskMemory = AllocateMemory(#PSPRUNIT_Pixels * 3)
    gPSpriteTestScene\BaseMemory = AllocateMemory(#PSPRUNIT_Pixels)
  EndIf
  If gPSpriteTestScene\MaskMemory = 0 Or gPSpriteTestScene\BaseMemory = 0
    ProcedureReturn #False
  EndIf
  gPSpriteTestScene\WeaponMask = gPSpriteTestScene\MaskMemory
  gPSpriteTestScene\FlashMask = gPSpriteTestScene\MaskMemory + #PSPRUNIT_Pixels
  gPSpriteTestScene\UnionMask = gPSpriteTestScene\MaskMemory + #PSPRUNIT_Pixels * 2
  gPSpriteTestScene\BaseCopy = gPSpriteTestScene\BaseMemory
  FillMemory(gPSpriteTestScene\WeaponMask, #PSPRUNIT_Pixels, 0)
  FillMemory(gPSpriteTestScene\FlashMask, #PSPRUNIT_Pixels, 0)
  FillMemory(gPSpriteTestScene\UnionMask, #PSPRUNIT_Pixels, 0)
  CopyMemory(gPSpriteTestScene\Frame\Pixels, gPSpriteTestScene\BaseCopy,
             #PSPRUNIT_Pixels)
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteTestSceneDraw(WorldFuzzPos.l = 0, TestStage.l = 0)
  If PSpriteTestScenePrepareDraw() = #False
    ProcedureReturn #False
  EndIf
  If PSpriteOverlayDraw(@gPSpriteTestScene\Model,
                        @gPSpriteTestScene\PSpriteConfig,
                        @gPSpriteTestScene\Table,
                        @gPSpriteTestScene\Colormap,
                        @gPSpriteTestScene\Frame,
                        gPSpriteTestScene\WeaponMask,
                        gPSpriteTestScene\FlashMask,
                        WorldFuzzPos, TestStage,
                        @gPSpriteTestScene\Draw) = #False
    PrintN("  overlay draw: " + PSpriteDrawLastError())
    ProcedureReturn #False
  EndIf
  If PSpriteOverlayAudit(@gPSpriteTestScene\Frame, gPSpriteTestScene\BaseCopy,
                         gPSpriteTestScene\WeaponMask,
                         gPSpriteTestScene\FlashMask,
                         gPSpriteTestScene\UnionMask,
                         @gPSpriteTestScene\Draw) = #False
    PrintN("  overlay audit: " + PSpriteDrawLastError())
    ProcedureReturn #False
  EndIf
  gPSpriteTestScene\DrawReady = 1
  ProcedureReturn #True
EndProcedure

Procedure.q PSpriteTestFrameHash()
  Protected hash.q = -3750763034362895579
  Protected i.l

  For i = 0 To #PSPRUNIT_Pixels - 1
    hash = hash ! PeekA(gPSpriteTestScene\Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i PSpriteTestFrameEquals(*Expected.Byte)
  Protected i.l

  If *Expected = 0 Or gPSpriteTestScene\Frame\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #PSPRUNIT_Pixels - 1
    If PeekA(gPSpriteTestScene\Frame\Pixels + i) <> PeekA(*Expected + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteTestCountMask(*Mask.Byte)
  Protected i.l
  Protected count.l = 0

  For i = 0 To #PSPRUNIT_Pixels - 1
    If PeekA(*Mask + i) <> 0
      count + 1
    EndIf
  Next
  ProcedureReturn count
EndProcedure

Procedure PSpriteTestSceneClose()
  If gPSpriteTestScene\Open = 0
    ProcedureReturn
  EndIf
  If gPSpriteTestScene\ModelReady <> 0
    PSpriteResultReset(@gPSpriteTestScene\Model)
    gPSpriteTestScene\ModelReady = 0
  EndIf
  PSpriteDrawResultReset(@gPSpriteTestScene\Draw)
  PlaneRenderResultReset(@gPSpriteTestScene\Result)
  FrameBufferReset(@gPSpriteTestScene\Target)
  If gPSpriteTestScene\MaskMemory <> 0
    FreeMemory(gPSpriteTestScene\MaskMemory)
    gPSpriteTestScene\MaskMemory = 0
  EndIf
  If gPSpriteTestScene\BaseMemory <> 0
    FreeMemory(gPSpriteTestScene\BaseMemory)
    gPSpriteTestScene\BaseMemory = 0
  EndIf
  FrameBufferReset(@gPSpriteTestScene\Frame)
  WallScalelightTableReset(@gPSpriteTestScene\Table)
  SpriteCatalogReset(@gPSpriteTestScene\Sprites)
  WallViewReset(@gPSpriteTestScene\View)
  ProjectionReset(@gPSpriteTestScene\Projection)
  MapLevelReset(@gPSpriteTestScene\Level)
  FlatCatalogReset(@gPSpriteTestScene\Flats)
  TextureCatalogReset(@gPSpriteTestScene\Textures)
  PNamesReset(@gPSpriteTestScene\PNames)
  ColormapReset(@gPSpriteTestScene\Colormap)
  WADClose()
  gPSpriteTestScene\Open = 0
  gPSpriteTestScene\DrawReady = 0
EndProcedure

CompilerEndIf
