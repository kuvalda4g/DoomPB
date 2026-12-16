; -----------------------------------------------------------------------------
; DoomPB - M4-06 synthetic animation scene support
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; One wholly synthetic PWAD with nonaligned animation bases, four-frame opaque
; texture cycles (BFALL/SFALL/WFALL), a four-frame masked cycle (DBRAIN), a
; three-frame flat cycle (NUKAGE), independent noncycle materials (FLOOR1,
; FLOOR2, CEIL2, F_SKY1), episode SKY1, one world sprite and a pistol PSprite
; patch. No commercial bytes. Variant 1 truncates the BFALL2 patch that the t=0
; mapping selects, giving a late material failure after a successful cycle build.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_ANIMATIONSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_ANIMATIONSUPPORT_PBI = 1

XIncludeFile "sprite_support.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/Renderer/TexturedRenderMain.pbi"
XIncludeFile "../../src/Renderer/PSpriteDraw.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"
XIncludeFile "../../src/Game/WeaponVisualDefs.pbi"

#ANIMS_FramePixels = 64000
#ANIMS_MapName = "E1M1"

Structure AnimScene
  WADOpen.i
  P.PNamesTable
  C.TextureCatalog
  F.FlatCatalog
  Cm.ColormapSet
  Sprites.SpriteCatalog
  Level.MapLevel
  Projection.Projection
  View.WallView
  Sky.SkyConfig
  SkyCache.SkyTextureCache
  Masked.MaskedRenderConfig
  SpriteCfg.SpriteRenderConfig
  PSpriteCfg.PSpriteRenderConfig
  Target.FrameBuffer
  Result.PlaneRenderResult
  TexTarget.FrameBuffer
  TexResult.TexturedWallRenderResult
  TexVisibility.WallVisibilityResult
  TexOpened.i
EndStructure

; Solid index-varied patch big enough for every clipped frame definition.
Procedure.i AnimSupportSolid(Width.l, Height.l, Pixel.l, *OutSize.Long)
  ProcedureReturn WallTexMakeSolidPatch(Width, Height, Pixel, *OutSize)
EndProcedure

; Independent texture definitions for all cycle members.
Procedure.i AnimSupportTextures(*OutSize.Long)
  Protected Dim specs.WallTexTextureSpec(21)
  Protected Dim plac.WallTexPatchPlacement(21)
  Protected i.i

  For i = 0 To 21
    specs(i)\Masked = 0
    specs(i)\PatchCount = 1
    specs(i)\Placements = @plac(i)
    plac(i)\OriginX = 0
    plac(i)\OriginY = 0
  Next
  specs(0)\Name = "NODEF" : specs(0)\Width = 8   : specs(0)\Height = 128 : plac(0)\PNameIndex = 0
  specs(1)\Name = "TEX1"  : specs(1)\Width = 64  : specs(1)\Height = 64  : plac(1)\PNameIndex = 0
  specs(2)\Name = "TEX2"  : specs(2)\Width = 64  : specs(2)\Height = 64  : plac(2)\PNameIndex = 0
  specs(3)\Name = "TEX3"  : specs(3)\Width = 64  : specs(3)\Height = 64  : plac(3)\PNameIndex = 0
  specs(4)\Name = "TEX4"  : specs(4)\Width = 64  : specs(4)\Height = 64  : plac(4)\PNameIndex = 0

  specs(5)\Name = "BFALL1" : specs(5)\Width = 64  : specs(5)\Height = 64  : plac(5)\PNameIndex = 0
  specs(6)\Name = "BFALL2" : specs(6)\Width = 64  : specs(6)\Height = 128 : plac(6)\PNameIndex = 1
  specs(7)\Name = "BFALL3" : specs(7)\Width = 32  : specs(7)\Height = 64  : plac(7)\PNameIndex = 2
  specs(8)\Name = "BFALL4" : specs(8)\Width = 96  : specs(8)\Height = 96  : plac(8)\PNameIndex = 3

  specs(9)\Name = "SFALL1" : specs(9)\Width = 64  : specs(9)\Height = 64  : plac(9)\PNameIndex = 0
  specs(10)\Name = "SFALL2" : specs(10)\Width = 64 : specs(10)\Height = 128 : plac(10)\PNameIndex = 1
  specs(11)\Name = "SFALL3" : specs(11)\Width = 32 : specs(11)\Height = 64 : plac(11)\PNameIndex = 2
  specs(12)\Name = "SFALL4" : specs(12)\Width = 96 : specs(12)\Height = 96 : plac(12)\PNameIndex = 3

  specs(13)\Name = "WFALL1" : specs(13)\Width = 96 : specs(13)\Height = 72 : plac(13)\PNameIndex = 0
  specs(14)\Name = "WFALL2" : specs(14)\Width = 64 : specs(14)\Height = 128 : plac(14)\PNameIndex = 1
  specs(15)\Name = "WFALL3" : specs(15)\Width = 128 : specs(15)\Height = 64 : plac(15)\PNameIndex = 2
  specs(16)\Name = "WFALL4" : specs(16)\Width = 96 : specs(16)\Height = 96 : plac(16)\PNameIndex = 3

  specs(17)\Name = "DBRAIN1" : specs(17)\Width = 32 : specs(17)\Height = 128 : specs(17)\Masked = 1 : plac(17)\PNameIndex = 4
  specs(18)\Name = "DBRAIN2" : specs(18)\Width = 64 : specs(18)\Height = 128 : specs(18)\Masked = 1 : plac(18)\PNameIndex = 5
  specs(19)\Name = "DBRAIN3" : specs(19)\Width = 32 : specs(19)\Height = 96  : specs(19)\Masked = 1 : plac(19)\PNameIndex = 4
  specs(20)\Name = "DBRAIN4" : specs(20)\Width = 64 : specs(20)\Height = 128 : specs(20)\Masked = 1 : plac(20)\PNameIndex = 5

  specs(21)\Name = "SKY1" : specs(21)\Width = 512 : specs(21)\Height = 128 : plac(21)\PNameIndex = 6

  *OutSize\l = 0
  Protected *data.Byte = WallTexMakeTextureLump(@specs(0), 22, *OutSize)
  ProcedureReturn *data
EndProcedure

; Adds all resources. Variant 1 corrupts BFALL2 (selected at explicit t=0).
Procedure.i AnimSupportAddResources(Variant.l)
  Protected *data.Byte = 0
  Protected size.q = 0
  Protected patchSize.l = 0

  *data = WallTexMakePNames("WP0|WP1|WP2|WP3|MP0|MP1|SKYP", @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PNAMES", *data, size)
  FreeMemory(*data)

  *data = AnimSupportSolid(128, 128, 40, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("WP0", *data, patchSize)
  FreeMemory(*data)
  *data = AnimSupportSolid(128, 128, 80, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("WP1", *data, patchSize)
  FreeMemory(*data)
  *data = AnimSupportSolid(128, 128, 120, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("WP2", *data, patchSize)
  FreeMemory(*data)
  *data = AnimSupportSolid(128, 128, 160, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("WP3", *data, patchSize)
  FreeMemory(*data)

  *data = MaskedMakeStructuredPatch(32, 128, 0, Variant, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("MP0", *data, patchSize)
  FreeMemory(*data)
  *data = MaskedMakeStructuredPatch(64, 128, 1, Variant, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("MP1", *data, patchSize)
  FreeMemory(*data)
  *data = SkyMakePatternPatch(512, 128, 0, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("SKYP", *data, patchSize)
  FreeMemory(*data)

  *data = AnimSupportTextures(@patchSize)
  If *data = 0 Or patchSize <= 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("TEXTURE1", *data, patchSize)
  FreeMemory(*data)

  If Variant = 1
    ; Valid texture header with a truncated patch: cycle build accepts the
    ; definition, composition of the selected BFALL2 fails later.
    *data = WallTexNewZero(12)
    If *data = 0 : ProcedureReturn #False : EndIf
    WallTexPut16(*data, 0, 64)
    WallTexPut16(*data, 2, 128)
    WallTexWadAdd("WP1", *data, 12)
    FreeMemory(*data)
  EndIf

  *data = WallTexMakeColormap(32, 17, 9, @size)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("COLORMAP", *data, size)
  FreeMemory(*data)

  WallTexWadAdd("F_START", 0, 0)
  WallTexAddFlat("FILLA", 1)
  WallTexAddFlat("FILLB", 2)
  WallTexAddFlat("FILLC", 3)
  WallTexAddFlat("FILLD", 4)
  WallTexAddFlat("NUKAGE1", 21)
  WallTexAddFlat("NUKAGE2", 88)
  WallTexAddFlat("NUKAGE3", 199)
  WallTexAddFlat("FLOOR1", 45)
  WallTexAddFlat("FLOOR2", 46)
  WallTexAddFlat("CEIL2", 48)
  WallTexAddFlat("F_SKY1", 71)
  WallTexWadAdd("F_END", 0, 0)

  WallTexWadAdd("S_START", 0, 0)
  *data = SpriteSupportMakePatch(16, 16, 90, 6, 5, -8, -30, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("TROOA0", *data, patchSize)
  FreeMemory(*data)
  *data = SpriteSupportMakePatch(12, 24, 91, 4, 4, -6, -10, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("POSSA0", *data, patchSize)
  FreeMemory(*data)
  ; Pistol ready frame patch for the independent PSprite overlay.
  *data = AnimSupportSolid(50, 60, 123, @patchSize)
  If *data = 0 : ProcedureReturn #False : EndIf
  WallTexWadAdd("PISGA0", *data, patchSize)
  FreeMemory(*data)
  ; Variant 2 adds the diagnostic pistol flash patch for full weapon/flash
  ; stress frames; variants 0 and 1 keep their original resource bytes.
  If Variant = 2
    *data = AnimSupportSolid(50, 60, 124, @patchSize)
    If *data = 0 : ProcedureReturn #False : EndIf
    WallTexWadAdd("PISFA0", *data, patchSize)
    FreeMemory(*data)
  EndIf
  WallTexWadAdd("S_END", 0, 0)

  ProcedureReturn #True
EndProcedure

; Map with all three opaque tier branches, one masked two-sided middle, animated
; floor+ceiling in the front sector, a nonanimated sky ceiling behind the opening,
; one world sprite and the player start.
Procedure.i AnimSupportMapLumps()
  Protected Dim sectors.WallTexSectorSpec(1)
  Protected Dim lines.WallTexLineSpec(2)
  Protected Dim sides.WallTexSideSpec(4)
  Protected Dim verts.WallTexVertexSpec(5)
  Protected Dim segs.WallTexSegSpec(2)
  Protected Dim subs.WallTexSubSpec(0)
  Protected Dim things.WallTexThingSpec(1)

  sectors(0)\FloorHeight = 0 : sectors(0)\CeilingHeight = 128
  sectors(0)\FloorName = "NUKAGE1" : sectors(0)\CeilingName = "NUKAGE1"
  sectors(0)\LightLevel = 160
  sectors(1)\FloorHeight = 32 : sectors(1)\CeilingHeight = 96
  sectors(1)\FloorName = "NUKAGE2" : sectors(1)\CeilingName = "F_SKY1"
  sectors(1)\LightLevel = 96

  lines(0)\V1 = 0 : lines(0)\V2 = 1 : lines(0)\Flags = 4
  lines(0)\Side0 = 0 : lines(0)\Side1 = 1
  lines(1)\V1 = 2 : lines(1)\V2 = 3 : lines(1)\Flags = 4
  lines(1)\Side0 = 2 : lines(1)\Side1 = 3
  lines(2)\V1 = 4 : lines(2)\V2 = 5 : lines(2)\Flags = 0
  lines(2)\Side0 = 4 : lines(2)\Side1 = -1

  sides(0)\TextureOffset = 5 : sides(0)\RowOffset = -3 : sides(0)\Sector = 0
  sides(0)\TopName = "-" : sides(0)\BottomName = "-" : sides(0)\MidName = "DBRAIN1"
  sides(1)\TextureOffset = 0 : sides(1)\RowOffset = 0 : sides(1)\Sector = 1
  sides(1)\TopName = "-" : sides(1)\BottomName = "-" : sides(1)\MidName = "-"
  sides(2)\TextureOffset = 7 : sides(2)\RowOffset = 2 : sides(2)\Sector = 0
  sides(2)\TopName = "WFALL1" : sides(2)\BottomName = "SFALL1" : sides(2)\MidName = "DBRAIN1"
  sides(3)\TextureOffset = 0 : sides(3)\RowOffset = 0 : sides(3)\Sector = 1
  sides(3)\TopName = "-" : sides(3)\BottomName = "-" : sides(3)\MidName = "-"
  sides(4)\TextureOffset = 3 : sides(4)\RowOffset = -5 : sides(4)\Sector = 0
  sides(4)\TopName = "-" : sides(4)\BottomName = "-" : sides(4)\MidName = "BFALL1"

  verts(0)\X = 100 : verts(0)\Y = 64
  verts(1)\X = 100 : verts(1)\Y = -64
  verts(2)\X = 300 : verts(2)\Y = 32767
  verts(3)\X = 300 : verts(3)\Y = -32767
  verts(4)\X = 200 : verts(4)\Y = 240
  verts(5)\X = 300 : verts(5)\Y = 240

  segs(0)\V1 = 0 : segs(0)\V2 = 1 : segs(0)\RawAngle = 49152
  segs(0)\Line = 0 : segs(0)\Side = 0 : segs(0)\Offset = 0
  segs(1)\V1 = 2 : segs(1)\V2 = 3 : segs(1)\RawAngle = 49152
  segs(1)\Line = 1 : segs(1)\Side = 0 : segs(1)\Offset = 4
  segs(2)\V1 = 4 : segs(2)\V2 = 5 : segs(2)\RawAngle = 0
  segs(2)\Line = 2 : segs(2)\Side = 0 : segs(2)\Offset = 2

  subs(0)\NumSegs = 3 : subs(0)\FirstSeg = 0

  things(0)\X = 0 : things(0)\Y = 0 : things(0)\Angle = 0
  things(0)\Type = 1 : things(0)\Options = 7
  things(1)\X = 200 : things(1)\Y = 0 : things(1)\Angle = 0
  things(1)\Type = 3004 : things(1)\Options = 7

  ProcedureReturn WallTexBuildMapLumps(@sectors(0), 2, @lines(0), 3,
                                       @sides(0), 5, @verts(0), 6,
                                       @segs(0), 3, @subs(0), 1, 0, 0,
                                       @things(0), 2)
EndProcedure

Procedure.i AnimSupportBuildWad(FileName.s, Variant.l)
  If WallTexWadBegin(FileName) = #False
    PrintN("ANIMSUP: wad begin failed")
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  If AnimSupportAddResources(Variant) = #False
    PrintN("ANIMSUP: resources failed")
    ProcedureReturn #False
  EndIf
  If AnimSupportMapLumps() = #False
    PrintN("ANIMSUP: map lumps failed")
    ProcedureReturn #False
  EndIf
  If WallTexAddMapLumpsToWad(#ANIMS_MapName) = #False
    PrintN("ANIMSUP: map add failed: " + MapLevelLastError())
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

Procedure AnimSupportClose(*S.AnimScene)
  FrameBufferReset(@*S\Target)
  FrameBufferReset(@*S\TexTarget)
  PlaneRenderResultReset(@*S\Result)
  TexturedWallRenderResultReset(@*S\TexResult)
  If *S\TexOpened
    WallVisibilityReset(@*S\TexVisibility)
  EndIf
  SkyConfigReset(@*S\Sky)
  SkyTextureCacheReset(@*S\SkyCache)
  MapLevelReset(@*S\Level)
  SpriteCatalogReset(@*S\Sprites)
  FlatCatalogReset(@*S\F)
  TextureCatalogReset(@*S\C)
  PNamesReset(@*S\P)
  ColormapReset(@*S\Cm)
  If *S\WADOpen
    WADClose()
  EndIf
  FillMemory(*S, SizeOf(AnimScene), 0)
EndProcedure

Procedure.i AnimSupportOpen(*S.AnimScene, Path.s, Variant.l)
  Protected *size.Long
  Protected *bytes.Byte
  Protected lumpSize.q
  Protected mapName.s = #ANIMS_MapName
  Protected thingIndex.l = 0
  Protected subsectorIndex.l = 0
  Protected sectorIndex.l = 0

  FillMemory(*S, SizeOf(AnimScene), 0)
  If AnimSupportBuildWad("m4_animation_scene.wad", Variant) = #False
    ProcedureReturn #False
  EndIf
  If WADOpen(WallTexFixturePath("m4_animation_scene.wad")) = #False
    ProcedureReturn #False
  EndIf
  *S\WADOpen = 1
  If WallTexDecodeWallCatalog(@*S\P, @*S\C) = #False
    PrintN("ANIMSUP: catalog decode failed: " + TextureDefsLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(@*S\F) = #False
    PrintN("ANIMSUP: flat decode failed: " + FlatLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallColormap(@*S\Cm) = #False
    PrintN("ANIMSUP: colormap decode failed")
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If SpriteCatalogBuild(@*S\Sprites) = #False
    PrintN("ANIMSUP: sprite catalog failed: " + SpriteLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If MapLevelLoad(mapName, @*S\Level) = #False
    PrintN("ANIMSUP: map load failed: " + MapLevelLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(@*S\Level, @*S\F, @*S\C) = #False
    PrintN("ANIMSUP: resource validation failed: " + MapLevelLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If ProjectionInitClassic(@*S\Projection) = #False
    PrintN("ANIMSUP: projection failed")
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(@*S\Level, @*S\View, @thingIndex, @subsectorIndex,
                               @sectorIndex) = #False
    PrintN("ANIMSUP: player view failed: " + WallRenderLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName(mapName, @*S\Sky) = #False
    PrintN("ANIMSUP: sky config failed")
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If SkyConfigResolveTexture(@*S\Sky, @*S\C) = #False
    PrintN("ANIMSUP: sky texture failed: " + SkyMappingLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If MaskedRenderConfigInit(@*S\Masked, #True) = #False
    PrintN("ANIMSUP: masked config failed")
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  If SpriteRenderConfigInit(@*S\SpriteCfg, #True, @*S\Sprites) = #False
    PrintN("ANIMSUP: sprite config failed: " + SpriteRenderLastError())
    AnimSupportClose(*S)
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

; Builds one animation snapshot while the WAD is open. Caller owns it.
Procedure.i AnimSupportFrame(*S.AnimScene, Enabled.i, LevelTime.l,
                             *Frame.PicAnimFrame, *Config.PicAnimConfig)
  If PicAnimConfigInit(*Config, Enabled, LevelTime) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn PicAnimFrameBuild(*Frame, *Config, @*S\C, @*S\F)
EndProcedure

; Full production pipeline: sky + masked + world sprite + ready pistol PSprite.
Procedure.i AnimSupportRender(*S.AnimScene, *Frame.PicAnimFrame,
                              *OutHash.Quad, *Result.PlaneRenderResult)
  If PlaneRenderFrame(@*S\Level, @*S\View, @*S\Projection, @*S\F, @*S\C,
                      @*S\Cm, @*S\Target, *Result, #True, 0, @*S\Sky,
                      @*S\Masked, @*S\SpriteCfg, @*S\PSpriteCfg,
                      *Frame) = #False
    ProcedureReturn #False
  EndIf
  If WallFrameHash64(@*S\Target, *OutHash) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

CompilerEndIf
