; -----------------------------------------------------------------------------
; DoomPB - M4-04 wholly synthetic sprite/map support (test only)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Builds original synthetic PWADs for sprite unit/integration tests. The room
; uses solid index-13 wall/flat textures and an identity COLORMAP so an
; independent fixture generator can derive the base frame without reproducing
; the wall/plane renderer. Sprite patches contain original post/hole patterns.
; No commercial bytes, extracted art or display calls.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SPRITESUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_SPRITESUPPORT_PBI = 1

XIncludeFile "wall_texture_support.pbi"
XIncludeFile "masked_support.pbi"

#SPRSUP_BasePixel = 13
#SPRSUP_SpritePixel = 21
#SPRSUP_FullbrightPixel = 29
#SPRSUP_FuzzPixel = 37

; Original synthetic sprite PATCH with a two-post hole. Reuses the accepted
; sparse-patch builder from wall_texture_support.pbi.
Procedure.i SpriteSupportMakePatch(Width.l, Height.l, Pixel.l,
                                   HoleStart.l, HoleLength.l,
                                   LeftOffset.l, TopOffset.l, *OutSize.Long)
  Protected *data.Byte
  Protected size.l

  *data = WallTexMakeSparsePatch(Width, Height, Pixel, HoleStart, HoleLength,
                                 @size)
  If *data = 0
    *OutSize\l = 0
    ProcedureReturn 0
  EndIf
  ; Signed patch offsets are part of the projection test surface.
  WallTexPut16(*data, 4, LeftOffset & $FFFF)
  WallTexPut16(*data, 6, TopOffset & $FFFF)
  *OutSize\l = size
  ProcedureReturn *data
EndProcedure

Procedure.i SpriteSupportAddResources(Variant.l, ColormapBase.l, ColormapStep.l,
                                      OmitSarga.i = #False,
                                      BrokenSprite.i = #False)
  Protected *data.Byte
  Protected size.q
  Protected patchSize.l
  Protected Dim specs.WallTexTextureSpec(2)
  Protected Dim wallPlac.WallTexPatchPlacement(1)
  Protected Dim maskPlac.WallTexPatchPlacement(1)
  Protected Dim skyPlac.WallTexPatchPlacement(1)
  Protected i.l
  Protected name.s

  *data = WallTexMakePNames("WALLPATCH|MASKPATCH|SKYPATCH", @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PNAMES", *data, size)
  FreeMemory(*data)

  specs(0)\Name = "WALLTEX" : specs(0)\Width = 64 : specs(0)\Height = 128
  specs(0)\Masked = 0 : specs(0)\PatchCount = 1
  wallPlac(0)\PNameIndex = 0 : wallPlac(0)\OriginX = 0 : wallPlac(0)\OriginY = 0
  specs(0)\Placements = @wallPlac(0)

  specs(1)\Name = "MASKTEX" : specs(1)\Width = 64 : specs(1)\Height = 128
  specs(1)\Masked = 1 : specs(1)\PatchCount = 1
  maskPlac(0)\PNameIndex = 1 : maskPlac(0)\OriginX = 0 : maskPlac(0)\OriginY = 0
  specs(1)\Placements = @maskPlac(0)

  specs(2)\Name = "SKY1" : specs(2)\Width = 512 : specs(2)\Height = 128
  specs(2)\Masked = 0 : specs(2)\PatchCount = 1
  skyPlac(0)\PNameIndex = 2 : skyPlac(0)\OriginX = 0 : skyPlac(0)\OriginY = 0
  specs(2)\Placements = @skyPlac(0)

  *data = WallTexMakeTextureLump(@specs(0), 3, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("TEXTURE1", *data, size)
  FreeMemory(*data)

  *data = WallTexMakeColormap(32, ColormapBase, ColormapStep, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("COLORMAP", *data, size)
  FreeMemory(*data)

  ; Solid wall patch and a hole pattern for masked tests.
  *data = WallTexMakeSolidPatch(64, 128, #SPRSUP_BasePixel, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("WALLPATCH", *data, patchSize)
  FreeMemory(*data)

  *data = SpriteSupportMakePatch(64, 128, 51, 32, 24, 0, 0, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("MASKPATCH", *data, patchSize)
  FreeMemory(*data)

  *data = WallTexMakeSolidPatch(512, 128, 71, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("SKYPATCH", *data, patchSize)
  FreeMemory(*data)

  WallTexWadAdd("F_START", 0, 0)
  WallTexAddFlat("FLOOR1", #SPRSUP_BasePixel)
  WallTexAddFlat("CEIL1", #SPRSUP_BasePixel)
  WallTexAddFlat("F_SKY1", 71)
  WallTexWadAdd("F_END", 0, 0)

  ; Original sprite art. POSS has a rotation-0 lump; TROO has all eight
  ; explicit rotations, with the last lump supplying two flipped slots.
  WallTexWadAdd("S_START", 0, 0)
  If BrokenSprite
    *data = WallTexNewZero(4)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexPut16(*data, 0, 8)
    WallTexWadAdd("POSSA0", *data, 4)
    FreeMemory(*data)
  Else
    *data = SpriteSupportMakePatch(8, 16, #SPRSUP_SpritePixel + Variant, 4, 3,
                                   -2, -14, @patchSize)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("POSSA0", *data, patchSize)
    FreeMemory(*data)
  EndIf
  For i = 1 To 6
    *data = SpriteSupportMakePatch(8, 16, #SPRSUP_SpritePixel + Variant + i, 3, 4,
                                   i - 4, -15, @patchSize)
    If *data = 0
      ProcedureReturn #False
    EndIf
    name = "TROOA" + Str(i)
    WallTexWadAdd(name, *data, patchSize)
    FreeMemory(*data)
  Next
  *data = SpriteSupportMakePatch(8, 16, #SPRSUP_SpritePixel + Variant + 7, 5, 2,
                                 3, -15, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("TROOA7A8", *data, patchSize)
  FreeMemory(*data)
  *data = SpriteSupportMakePatch(8, 16, #SPRSUP_FullbrightPixel + Variant, 2, 2,
                                 0, -15, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("HEADA0", *data, patchSize)
  FreeMemory(*data)
  If OmitSarga = 0
    *data = SpriteSupportMakePatch(8, 16, #SPRSUP_FuzzPixel + Variant, 2, 3,
                                   0, -15, @patchSize)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("SARGA0", *data, patchSize)
    FreeMemory(*data)
  EndIf
  *data = SpriteSupportMakePatch(8, 16, #SPRSUP_FullbrightPixel + Variant, 2, 2,
                                 0, -15, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("COLUA0", *data, patchSize)
  FreeMemory(*data)
  WallTexWadAdd("S_END", 0, 0)

  ProcedureReturn #True
EndProcedure

; Four-wall closed room, one sector/subsector, zero nodes. Every wall and flat
; is solid index 13, so the complete base frame is independent and uniform.
Procedure.i SpriteSupportBuildRoomLumps(*Things.WallTexThingSpec, ThingCount.l)
  Protected Dim sectors.WallTexSectorSpec(1)
  Protected Dim lines.WallTexLineSpec(4)
  Protected Dim sides.WallTexSideSpec(4)
  Protected Dim verts.WallTexVertexSpec(4)
  Protected Dim segs.WallTexSegSpec(4)
  Protected Dim subs.WallTexSubSpec(1)

  sectors(0)\FloorHeight = 0 : sectors(0)\CeilingHeight = 128
  sectors(0)\FloorName = "FLOOR1" : sectors(0)\CeilingName = "CEIL1"
  sectors(0)\LightLevel = 255 : sectors(0)\Special = 0 : sectors(0)\Tag = 0

  verts(0)\X = -256 : verts(0)\Y = -256
  verts(1)\X = 256 : verts(1)\Y = -256
  verts(2)\X = 256 : verts(2)\Y = 256
  verts(3)\X = -256 : verts(3)\Y = 256

  lines(0)\V1 = 0 : lines(0)\V2 = 1 : lines(0)\Side0 = 0 : lines(0)\Side1 = -1
  lines(1)\V1 = 1 : lines(1)\V2 = 2 : lines(1)\Side0 = 1 : lines(1)\Side1 = -1
  lines(2)\V1 = 2 : lines(2)\V2 = 3 : lines(2)\Side0 = 2 : lines(2)\Side1 = -1
  lines(3)\V1 = 3 : lines(3)\V2 = 0 : lines(3)\Side0 = 3 : lines(3)\Side1 = -1

  sides(0)\Sector = 0 : sides(0)\TopName = "-" : sides(0)\BottomName = "-"
  sides(0)\MidName = "WALLTEX"
  sides(1)\Sector = 0 : sides(1)\TopName = "-" : sides(1)\BottomName = "-"
  sides(1)\MidName = "WALLTEX"
  sides(2)\Sector = 0 : sides(2)\TopName = "-" : sides(2)\BottomName = "-"
  sides(2)\MidName = "WALLTEX"
  sides(3)\Sector = 0 : sides(3)\TopName = "-" : sides(3)\BottomName = "-"
  sides(3)\MidName = "WALLTEX"

  segs(0)\V1 = 0 : segs(0)\V2 = 1 : segs(0)\RawAngle = 0 : segs(0)\Line = 0 : segs(0)\Side = 0
  segs(1)\V1 = 1 : segs(1)\V2 = 2 : segs(1)\RawAngle = 16384 : segs(1)\Line = 1 : segs(1)\Side = 0
  segs(2)\V1 = 2 : segs(2)\V2 = 3 : segs(2)\RawAngle = 32768 : segs(2)\Line = 2 : segs(2)\Side = 0
  segs(3)\V1 = 3 : segs(3)\V2 = 0 : segs(3)\RawAngle = 49152 : segs(3)\Line = 3 : segs(3)\Side = 0

  subs(0)\NumSegs = 4 : subs(0)\FirstSeg = 0

  ProcedureReturn WallTexBuildMapLumps(@sectors(0), 1, @lines(0), 4,
                                       @sides(0), 4, @verts(0), 4,
                                       @segs(0), 4, @subs(0), 1, 0, 0,
                                       *Things, ThingCount)
EndProcedure

; Complete synthetic PWAD with one map E1M1. Thing array must include exactly
; one type-1 player start at (0,0), angle 0.
Procedure.i SpriteSupportBuildWad(FileName.s, *Things.WallTexThingSpec,
                                  ThingCount.l, Variant.l = 0,
                                  ColormapBase.l = 0, ColormapStep.l = 0,
                                  OmitSarga.i = #False,
                                  BrokenSprite.i = #False)
  Protected mapOk.i

  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  If SpriteSupportAddResources(Variant, ColormapBase, ColormapStep,
                               OmitSarga, BrokenSprite) = #False
    ProcedureReturn #False
  EndIf
  mapOk = SpriteSupportBuildRoomLumps(*Things, ThingCount)
  If mapOk = #False
    ProcedureReturn #False
  EndIf
  If WallTexAddMapLumpsToWad("E1M1") = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

CompilerEndIf
