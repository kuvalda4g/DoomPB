; -----------------------------------------------------------------------------
; DoomPB - M4-05 owner sweep scene support (test only)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Shared read-only owner scene setup for the PSprite-enabled 36x8 sweep.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PSPRITESWEEPSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_PSPRITESWEEPSUPPORT_PBI = 1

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
XIncludeFile "../../src/Renderer/PSpriteDraw.pbi"
XIncludeFile "../../src/WAD/WAD.pbi"
XIncludeFile "../../src/Graphics/FrameBuffer.pbi"
XIncludeFile "../../src/Graphics/PNames.pbi"
XIncludeFile "../../src/Graphics/TextureDefs.pbi"
XIncludeFile "../../src/Graphics/Flat.pbi"
XIncludeFile "../../src/Graphics/Colormap.pbi"
XIncludeFile "../../src/Graphics/Sprite.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Renderer/WorldThings.pbi"
XIncludeFile "../../src/Renderer/SpriteProject.pbi"
XIncludeFile "../../src/Renderer/SpritePatchCache.pbi"
XIncludeFile "../../src/Game/WeaponVisualDefs.pbi"
XIncludeFile "wall_texture_support.pbi"

#PSPIWSW_Pixels = 64000
#PSPIWSW_KnownSize = 12408292
#PSPIWSW_KnownMd5 = "c4fe9fd920207691a9f493668e0a2083"

Structure SweepScene
  PNames.PNamesTable
  Textures.TextureCatalog
  Flats.FlatCatalog
  Colormap.ColormapSet
  Sprites.SpriteCatalog
  Projection.Projection
  Sky.SkyConfig
  Masked.MaskedRenderConfig
  SpriteConfig.SpriteRenderConfig
  Level.MapLevel
  View.WallView
  Frame.FrameBuffer
  Legacy.FrameBuffer
  Result.PlaneRenderResult
  PSpriteStats.PSpriteRenderStats
  SpriteStats.SpriteRenderStats
  Thing.l
  Sub.l
  Sector.l
EndStructure

Global gSweepScene.SweepScene

Procedure.s SweepMd5(Path.s)
  Protected fileSize.q = FileSize(Path)
  Protected *bytes.Byte
  Protected file.i
  Protected readCount.i
  Protected fingerprint.s

  If fileSize <= 0 Or fileSize > 268435456
    ProcedureReturn ""
  EndIf
  *bytes = AllocateMemory(fileSize)
  If *bytes = 0
    ProcedureReturn ""
  EndIf
  file = ReadFile(#PB_Any, Path)
  If file = 0
    FreeMemory(*bytes)
    ProcedureReturn ""
  EndIf
  readCount = ReadData(file, *bytes, fileSize)
  CloseFile(file)
  If readCount <> fileSize
    FreeMemory(*bytes)
    ProcedureReturn ""
  EndIf
  UseMD5Fingerprint()
  fingerprint = Fingerprint(*bytes, fileSize, #PB_Cipher_MD5)
  FreeMemory(*bytes)
  ProcedureReturn fingerprint
EndProcedure

Procedure.q SweepHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.l

  For i = 0 To #PSPIWSW_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.s SweepHex64(V.q)
  Protected s.s = ""
  Protected i.i
  Protected n.i
  Protected d.i
  For i = 15 To 0 Step -1
    n = (V >> (i * 4)) & $F
    If n < 10 : d = n + 48 : Else : d = n + 55 : EndIf
    s + Chr(d)
  Next
  ProcedureReturn s
EndProcedure

Procedure.i SweepOpen(*S.SweepScene, Path.s)
  If WADOpen(Path) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@*S\PNames, @*S\Textures) = #False Or
     WallTexDecodeWallFlats(@*S\Flats) = #False Or
     WallTexDecodeWallColormap(@*S\Colormap) = #False Or
     SpriteCatalogBuild(@*S\Sprites) = #False Or
     ProjectionInitClassic(@*S\Projection) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@*S\Frame, 320, 200) = #False Or
     FrameBufferCreate(@*S\Legacy, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  If MaskedRenderConfigInit(@*S\Masked, #True) = #False Or
     SpriteRenderConfigInit(@*S\SpriteConfig, #True, @*S\Sprites) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure SweepClose(*S.SweepScene)
  FrameBufferReset(@*S\Frame)
  FrameBufferReset(@*S\Legacy)
  PlaneRenderResultReset(@*S\Result)
  SpriteCatalogReset(@*S\Sprites)
  WallViewReset(@*S\View)
  ProjectionReset(@*S\Projection)
  MapLevelReset(@*S\Level)
  FlatCatalogReset(@*S\Flats)
  TextureCatalogReset(@*S\Textures)
  PNamesReset(@*S\PNames)
  ColormapReset(@*S\Colormap)
  WADClose()
EndProcedure

Procedure.i SweepLoadMap(*S.SweepScene, MapName.s, Heading.q)
  If MapLevelLoad(MapName, @*S\Level) = #False Or
     MapLevelValidateResources(@*S\Level, @*S\Flats, @*S\Textures) = #False
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(@*S\Level, @*S\View, @*S\Thing, @*S\Sub,
                               @*S\Sector) = #False
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName(MapName, @*S\Sky) = #False
    ProcedureReturn #False
  EndIf
  *S\View\Camera\Heading = Heading
  ProcedureReturn #True
EndProcedure

CompilerEndIf
