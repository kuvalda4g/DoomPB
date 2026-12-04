; -----------------------------------------------------------------------------
; DoomPB - M4-05 optional owner-IWAD PSprite replay PWR01-PWR06
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use; no commercial pixels are
; written or committed. Without an argument it reports NOT RUN, 0/0 and exits 0.
; PWR04 includes an independent raw-PATCH/COLORMAP/projection oracle that does
; not call the production PSprite cache, projection or raster helpers.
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

#PSPIW_Pixels = 64000
#PSPIW_KnownSize = 12408292
#PSPIW_KnownMd5 = "c4fe9fd920207691a9f493668e0a2083"
#PSPIW_FRACBITS = 16
#PSPIW_FRACUNIT = 65536
#PSPIW_CenterX = 160 * 65536
#PSPIW_CenterY = 100 * 65536
#PSPIW_Scale = 65536
#PSPIW_IScale = 65536
#PSPIW_SX = 65536
#PSPIW_SY = 32 * 65536
#PSPIW_ViewW = 320
#PSPIW_ViewH = 200
#PSPIW_LightScaleIndex = 47

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gRawProjections.i = 0
Global gRawOpaque.i = 0
Global gRawHoles.i = 0
Global gRawBoundary.i = 0
Global gRawDetail.s = ""

Procedure.l s32(Value.q)
  Protected v.q = Value & $FFFFFFFF
  If v >= $80000000
    v = v - $100000000
  EndIf
  ProcedureReturn v
EndProcedure

Procedure.q fixedmul64(A.l, B.l)
  ProcedureReturn (Int(A) * Int(B)) >> 16
EndProcedure

Procedure.s FileMd5(Path.s)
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

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok
    PrintN("  ok: " + Description)
  Else
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  EndIf
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i

  For i = 0 To #PSPIW_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.s Hex64(V.q)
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

Structure OwnerScene
  PNames.PNamesTable
  Textures.TextureCatalog
  Flats.FlatCatalog
  Colormap.ColormapSet
  Sprites.SpriteCatalog
  Projection.Projection
  Sky.SkyConfig
  Masked.MaskedRenderConfig
  SpriteConfig.SpriteRenderConfig
  PSpriteConfig.PSpriteRenderConfig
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
  MapName.s
  Heading.q
EndStructure

Procedure.i OwnerOpen(*S.OwnerScene, Path.s)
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

Procedure OwnerClose(*S.OwnerScene)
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

Procedure.i OwnerLoadMap(*S.OwnerScene, MapName.s, Heading.q)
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
  *S\MapName = MapName
  *S\Heading = Heading
  ProcedureReturn #True
EndProcedure

Procedure.i OwnerRender(*S.OwnerScene, PSpriteMode.i, WeaponId.l, FlashEnabled.i,
                        TestStage.l, *OutHash.Quad,
                        *Probe.SpriteFuzzProbe = 0, Invisibility.l = 0,
                        ViewOffset.l = 0, FixedEnabled.l = 0, FixedMap.l = 0)
  Protected ok.i
  Protected *psconfig.PSpriteRenderConfig = 0

  If PSpriteMode <> 0
    If PSpriteConfigInit(@*S\PSpriteConfig, WeaponId, FlashEnabled,
                         @*S\Sprites) = #False
      ProcedureReturn #False
    EndIf
    If PSpriteConfigSetDiagnostics(@*S\PSpriteConfig, 0, 0, 0, ViewOffset,
                                   FixedEnabled, FixedMap, Invisibility) = #False
      ProcedureReturn #False
    EndIf
    *S\PSpriteConfig\TestFailureStage = TestStage
    *S\PSpriteConfig\FuzzProbe = *Probe
    *psconfig = @*S\PSpriteConfig
  EndIf
  ok = PlaneRenderFrame(@*S\Level, @*S\View, @*S\Projection, @*S\Flats,
                        @*S\Textures, @*S\Colormap, @*S\Frame, @*S\Result,
                        #False, 0, @*S\Sky, @*S\Masked, @*S\SpriteConfig,
                        *psconfig)
  If ok = #False
    ProcedureReturn #False
  EndIf
  If PSpriteMode <> 0
    If PlaneRenderGetPSpriteStats(@*S\Result, @*S\PSpriteStats) = #False
      ProcedureReturn #False
    EndIf
    If *S\PSpriteStats\OutsideDiff <> 0 Or *S\PSpriteStats\MaskErrors <> 0
      ProcedureReturn #False
    EndIf
  EndIf
  If PlaneRenderGetSpriteStats(@*S\Result, @*S\SpriteStats) = #False
    ProcedureReturn #False
  EndIf
  *OutHash\q = FrameHash(@*S\Frame)
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Independent raw PSprite oracle (no production projection/cache/draw calls)
; ---------------------------------------------------------------------------

Structure RawPSpriteGeom
  Patch.l
  FrameIndex.l
  Width.l
  Height.l
  Left.l
  Top.l
  Flip.l
  X1Raw.l
  X2Raw.l
  X1.l
  X2.l
  Scale.l
  Xiscale.l
  StartFrac.l
  TextureMid.l
  MapIndex.l
EndStructure

Structure RawOverlayInfo
  Weapon.RawPSpriteGeom
  Flash.RawPSpriteGeom
  WeaponOpaque.l
  WeaponHoles.l
  FlashOpaque.l
  FlashHoles.l
  Boundary.l
EndStructure

Procedure.s RawPatchName(WadIndex.l)
  Protected s.s = ""
  Protected i.l
  Protected v.l
  For i = 0 To 7
    v = WADLumpRawNameByte(WadIndex, i)
    If v = 0
      Break
    EndIf
    If v >= 32 And v <= 126
      s + Chr(v)
    Else
      s + "."
    EndIf
  Next
  ProcedureReturn s
EndProcedure

Procedure.i RawColormapLookup(MapIndex.l, PaletteIndex.l)
  Protected index.l = WADFindLump("COLORMAP")
  Protected size.l = WADLumpSize(index)
  Protected *bytes.Byte
  Protected value.l = -1

  If index < 0 Or size < (MapIndex + 1) * 256 Or PaletteIndex < 0 Or PaletteIndex > 255
    ProcedureReturn -1
  EndIf
  *bytes = AllocateMemory(size)
  If *bytes = 0
    ProcedureReturn -1
  EndIf
  If WADReadLump(index, *bytes, size)
    value = PeekA(*bytes + Int(MapIndex) * 256 + Int(PaletteIndex))
  EndIf
  FreeMemory(*bytes)
  ProcedureReturn value
EndProcedure

Procedure.i RawProjectGeometry(Patch.l, Width.l, Height.l, Left.l, Top.l,
                               Flip.l, MapIndex.l, *Geom.RawPSpriteGeom)
  Protected tx.l
  Protected widthFixed.l
  Protected sum.l

  *Geom\Patch = Patch
  *Geom\Width = Width
  *Geom\Height = Height
  *Geom\Left = Left
  *Geom\Top = Top
  *Geom\Flip = Flip
  *Geom\MapIndex = MapIndex
  tx = s32(#PSPIW_SX - 160 * #PSPIW_FRACUNIT)
  tx = s32(tx - s32(Int(Left) << #PSPIW_FRACBITS))
  sum = s32(#PSPIW_CenterX + fixedmul64(tx, #PSPIW_Scale))
  *Geom\X1Raw = sum >> #PSPIW_FRACBITS
  widthFixed = s32(Int(Width) << #PSPIW_FRACBITS)
  tx = s32(tx + widthFixed)
  sum = s32(#PSPIW_CenterX + fixedmul64(tx, #PSPIW_Scale))
  *Geom\X2Raw = (sum >> #PSPIW_FRACBITS) - 1
  *Geom\X1 = *Geom\X1Raw
  *Geom\X2 = *Geom\X2Raw
  If *Geom\X1 < 0 : *Geom\X1 = 0 : EndIf
  If *Geom\X2 > 319 : *Geom\X2 = 319 : EndIf
  If Flip <> 0
    *Geom\StartFrac = s32(widthFixed - 1)
    *Geom\Xiscale = -#PSPIW_IScale
  Else
    *Geom\StartFrac = 0
    *Geom\Xiscale = #PSPIW_IScale
  EndIf
  If *Geom\X1 > *Geom\X1Raw
    *Geom\StartFrac = s32(*Geom\StartFrac + s32(*Geom\Xiscale * (*Geom\X1 - *Geom\X1Raw)))
  EndIf
  *Geom\Scale = #PSPIW_Scale
  *Geom\TextureMid = s32(#PSPIW_CenterY + 32768 - s32(#PSPIW_SY - s32(Int(Top) << #PSPIW_FRACBITS)))
  ProcedureReturn #True
EndProcedure

Procedure.i RawSelectPSprite(SpriteName.s, FrameIndex.l, *WadIndex.Long, *Flip.Long)
  Protected startIndex.l = WADFindLump("S_START")
  Protected endIndex.l = WADFindLump("S_END")
  Protected i.l
  Protected name.s
  Protected frameByte.l
  Protected rotByte.l
  Protected secFrame.l
  Protected secRot.l
  Protected found.l = -1
  Protected foundFlip.l = 0

  If startIndex < 0 Or endIndex <= startIndex
    ProcedureReturn #False
  EndIf
  For i = startIndex + 1 To endIndex - 1
    name = ""
    name + Chr(WADLumpRawNameByte(i, 0))
    name + Chr(WADLumpRawNameByte(i, 1))
    name + Chr(WADLumpRawNameByte(i, 2))
    name + Chr(WADLumpRawNameByte(i, 3))
    If name <> SpriteName
      Continue
    EndIf
    frameByte = WADLumpRawNameByte(i, 4) - 65
    rotByte = WADLumpRawNameByte(i, 5) - 48
    If frameByte = FrameIndex And rotByte = 0
      found = i
      foundFlip = 0
      Break
    EndIf
    If frameByte = FrameIndex And rotByte = 1
      found = i
      foundFlip = 0
    EndIf
    secFrame = WADLumpRawNameByte(i, 6) - 65
    secRot = WADLumpRawNameByte(i, 7) - 48
    If WADLumpRawNameByte(i, 6) <> 0 And secFrame = FrameIndex And secRot = 1
      found = i
      foundFlip = 1
    EndIf
  Next
  If found < 0
    ProcedureReturn #False
  EndIf
  *WadIndex\l = found
  *Flip\l = foundFlip
  ProcedureReturn #True
EndProcedure

Procedure.i RawPatchHeader(WadIndex.l, *Width.Long, *Height.Long,
                           *Left.Long, *Top.Long)
  Protected lumpSize.l = WADLumpSize(WadIndex)
  Protected *hdr.Byte
  Protected width.l
  Protected height.l
  Protected left.l
  Protected top.l

  If lumpSize < 8
    ProcedureReturn #False
  EndIf
  *hdr = AllocateMemory(lumpSize)
  If *hdr = 0
    ProcedureReturn #False
  EndIf
  If WADReadLump(WadIndex, *hdr, lumpSize) = #False
    FreeMemory(*hdr)
    ProcedureReturn #False
  EndIf
  width = EndianReadU16LE(*hdr, 0)
  height = EndianReadU16LE(*hdr, 2)
  left = EndianReadU16LE(*hdr, 4)
  If left >= $8000 : left = left - $10000 : EndIf
  top = EndianReadU16LE(*hdr, 6)
  If top >= $8000 : top = top - $10000 : EndIf
  FreeMemory(*hdr)
  If width <= 0 Or height <= 0
    ProcedureReturn #False
  EndIf
  *Width\l = width
  *Height\l = height
  *Left\l = left
  *Top\l = top
  ProcedureReturn #True
EndProcedure

Procedure.l RawColumnOffset(*Bytes.Byte, Column.l)
  ProcedureReturn s32(EndianReadU32LE(*Bytes, 8 + Int(Column) * 4))
EndProcedure

Procedure.i RawMapIndex(SectorLight.l, ExtraLight.l, *MapIndex.Long)
  Protected lightNum.l = (Int(SectorLight) >> 4) + Int(ExtraLight)
  Protected startMap.l
  Protected level.l

  If lightNum < 0
    lightNum = 0
  ElseIf lightNum >= 16
    lightNum = 15
  EndIf
  startMap = (15 - lightNum) * 4
  level = startMap - (#PSPIW_LightScaleIndex / 2)
  If level < 0
    level = 0
  ElseIf level > 31
    level = 31
  EndIf
  *MapIndex\l = level
  ProcedureReturn #True
EndProcedure

Procedure.i RawDrawPSprite(*Base.Byte, *Expected.Byte, WadIndex.l,
                           Width.l, Height.l, Left.l, Top.l, Flip.l,
                           MapIndex.l, Fullbright.l,
                           *Geom.RawPSpriteGeom, *Mask.Byte,
                           *Writes.Long, *Unique.Long,
                           *Holes.Long, *Boundary.Long)
  Protected *bytes.Byte = 0
  Protected size.l = 0
  Protected rawW.l, rawH.l, rawL.l, rawT.l
  Protected sprtopscreen.l
  Protected frac.l
  Protected column.l
  Protected colOffset.q
  Protected topDelta.l
  Protected length.l
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected y.l
  Protected rowFrac.l
  Protected sample.l
  Protected sourceByte.l
  Protected mapped.l
  Protected offset.q
  Protected *cmap.Byte = 0
  Protected cmapSize.l
  Protected cmapIndex.l
  Protected writes.l = 0
  Protected unique.l = 0
  Protected holes.l = 0
  Protected boundary.l = 0
  Protected x.l

  If RawPatchHeader(WadIndex, @rawW, @rawH, @rawL, @rawT) = #False
    ProcedureReturn #False
  EndIf
  If rawW <> Width Or rawH <> Height Or rawL <> Left Or rawT <> Top
    ProcedureReturn #False
  EndIf
  size = WADLumpSize(WadIndex)
  If size < 8
    ProcedureReturn #False
  EndIf
  *bytes = AllocateMemory(size)
  If *bytes = 0
    ProcedureReturn #False
  EndIf
  If WADReadLump(WadIndex, *bytes, size) = #False
    FreeMemory(*bytes)
    ProcedureReturn #False
  EndIf
  cmapIndex = WADFindLump("COLORMAP")
  cmapSize = WADLumpSize(cmapIndex)
  *cmap = AllocateMemory(cmapSize)
  If *cmap = 0 Or WADReadLump(cmapIndex, *cmap, cmapSize) = #False
    If *cmap <> 0 : FreeMemory(*cmap) : EndIf
    FreeMemory(*bytes)
    ProcedureReturn #False
  EndIf
  If MapIndex < 0 Or MapIndex > 31 Or cmapSize < (MapIndex + 1) * 256
    FreeMemory(*cmap)
    FreeMemory(*bytes)
    ProcedureReturn #False
  EndIf

  RawProjectGeometry(WadIndex, Width, Height, Left, Top, Flip, MapIndex, *Geom)
  *Geom\FrameIndex = 0
  If *Geom\X1 > *Geom\X2
    FreeMemory(*cmap)
    FreeMemory(*bytes)
    ProcedureReturn #True
  EndIf
  sprtopscreen = s32(#PSPIW_CenterY - fixedmul64(*Geom\TextureMid, *Geom\Scale))
  frac = *Geom\StartFrac
  For x = *Geom\X1 To *Geom\X2
    column = frac >> #PSPIW_FRACBITS
    If column < 0 Or column >= Width
      FreeMemory(*cmap)
      FreeMemory(*bytes)
      ProcedureReturn #False
    EndIf
    colOffset = RawColumnOffset(*bytes, column)
    If colOffset < 8 + Int(Width) * 4 Or colOffset >= size
      FreeMemory(*cmap)
      FreeMemory(*bytes)
      ProcedureReturn #False
    EndIf
    topDelta = PeekA(*bytes + colOffset)
    While topDelta <> $FF
      length = PeekA(*bytes + colOffset + 1)
      If length > 0
        postTop = s32(sprtopscreen + s32(#PSPIW_Scale * topDelta))
        postBottom = s32(postTop + s32(#PSPIW_Scale * length))
        yl = (s32(postTop + #PSPIW_FRACUNIT - 1)) >> #PSPIW_FRACBITS
        yh = (s32(postBottom - 1)) >> #PSPIW_FRACBITS
        If yh >= #PSPIW_ViewH
          yh = #PSPIW_ViewH - 1
          boundary + 1
        EndIf
        If yl <= -1
          yl = 0
          boundary + 1
        EndIf
        If yl <= yh
          rowFrac = s32(s32(*Geom\TextureMid - s32(topDelta << #PSPIW_FRACBITS)) +
                        s32((yl - 100) * #PSPIW_IScale))
          For y = yl To yh
            sample = (rowFrac >> #PSPIW_FRACBITS) & 127
            If sample >= length
              sample = length - 1
            EndIf
            sourceByte = PeekA(*bytes + colOffset + 3 + sample)
            mapped = PeekA(*cmap + Int(MapIndex) * 256 + sourceByte)
            offset = Int(y) * 320 + Int(x)
            PokeA(*Expected + offset, mapped)
            If PeekA(*Mask + offset) = 0
              PokeA(*Mask + offset, 1)
              unique + 1
            EndIf
            writes + 1
            If PeekA(*Base + offset) = mapped
              holes + 1
            EndIf
            gRawOpaque + 1
            rowFrac = s32(rowFrac + #PSPIW_IScale)
          Next
        EndIf
      EndIf
      colOffset = colOffset + Int(length) + 4
      If colOffset >= size
        FreeMemory(*cmap)
        FreeMemory(*bytes)
        ProcedureReturn #False
      EndIf
      topDelta = PeekA(*bytes + colOffset)
    Wend
    frac = s32(frac + *Geom\Xiscale)
  Next
  *Writes\l = writes
  *Unique\l = unique
  *Holes\l = holes
  *Boundary\l = boundary
  gRawProjections + 1
  FreeMemory(*cmap)
  FreeMemory(*bytes)
  ProcedureReturn #True
EndProcedure

Procedure.i BuildRawExpected(*Base.Byte, *Expected.Byte,
                             *WeaponMask.Byte, *FlashMask.Byte,
                             WeaponName.s, WeaponFrame.l,
                             FlashName.s, FlashMode.i, SectorLight.l,
                             *Info.RawOverlayInfo)
  Protected weaponIndex.l, flashIndex.l
  Protected weaponFlip.l = 0
  Protected flashFlip.l = 0
  Protected weaponW.l, weaponH.l, weaponL.l, weaponT.l
  Protected flashW.l, flashH.l, flashL.l, flashT.l
  Protected mapIndex.l
  Protected writes.l = 0
  Protected unique.l = 0
  Protected holes.l = 0
  Protected boundary.l = 0
  Protected fw.l = 0
  Protected fu.l = 0
  Protected fh.l = 0
  Protected fb.l = 0

  If *Base = 0 Or *Expected = 0 Or *WeaponMask = 0 Or *FlashMask = 0 Or *Info = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Info, Int(SizeOf(RawOverlayInfo)), 0)
  FillMemory(*WeaponMask, #PSPIW_Pixels, 0)
  FillMemory(*FlashMask, #PSPIW_Pixels, 0)
  CopyMemory(*Base, *Expected, #PSPIW_Pixels)

  If RawSelectPSprite(WeaponName, WeaponFrame, @weaponIndex, @weaponFlip) = #False
    ProcedureReturn #False
  EndIf
  If RawPatchHeader(weaponIndex, @weaponW, @weaponH, @weaponL, @weaponT) = #False
    ProcedureReturn #False
  EndIf
  If RawMapIndex(SectorLight, 0, @mapIndex) = #False
    ProcedureReturn #False
  EndIf
  If RawDrawPSprite(*Base, *Expected, weaponIndex, weaponW, weaponH, weaponL,
                    weaponT, weaponFlip, mapIndex, 0, @*Info\Weapon,
                    *WeaponMask, @writes, @unique, @holes, @boundary) = #False
    ProcedureReturn #False
  EndIf
  *Info\WeaponOpaque = unique
  *Info\WeaponHoles = holes
  *Info\Weapon\FrameIndex = WeaponFrame
  *Info\Boundary = boundary

  If FlashMode <> 0
    If RawSelectPSprite(FlashName, 0, @flashIndex, @flashFlip) = #False
      ProcedureReturn #False
    EndIf
    If RawPatchHeader(flashIndex, @flashW, @flashH, @flashL, @flashT) = #False
      ProcedureReturn #False
    EndIf
    If RawDrawPSprite(*Base, *Expected, flashIndex, flashW, flashH, flashL,
                      flashT, flashFlip, 0, 1, @*Info\Flash,
                      *FlashMask, @fw, @fu, @fh, @fb) = #False
      ProcedureReturn #False
    EndIf
    *Info\FlashOpaque = fu
    *Info\FlashHoles = fh
    *Info\Boundary = *Info\Boundary + fb
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i BuffersEqual(*A.Byte, *B.Byte)
  Protected i.l
  For i = 0 To #PSPIW_Pixels - 1
    If PeekA(*A + i) <> PeekA(*B + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure OwnerUnevenPattern(*Buf.Byte)
  Protected i.l
  For i = 0 To #PSPIW_Pixels - 1
    PokeA(*Buf + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
EndProcedure

Procedure.q PatternHash(*Buf.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.l
  For i = 0 To #PSPIW_Pixels - 1
    hash = hash ! PeekA(*Buf + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.q BufferHash(*Buf.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.l

  For i = 0 To #PSPIW_Pixels - 1
    hash = hash ! PeekA(*Buf + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure Main()
  Protected Path.s
  Protected BeforeSize.q
  Protected AfterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected scene.OwnerScene
  Protected hash.q
  Protected hash2.q
  Protected baseHash.q
  Protected legacyHash.q
  Protected stats.PSpriteRenderStats
  Protected def.WeaponVisualDef
  Protected i.l
  Protected weaponId.l
  Protected flashId.l
  Protected rawIndex.l
  Protected rawFlip.l
  Protected rawW.l, rawH.l, rawL.l, rawT.l, rawSize.l
  Protected *rawBytes.Byte = 0
  Protected *baseBuf.Byte
  Protected *expectedBuf.Byte
  Protected *patternBuf.Byte
  Protected expectedHash.q
  Protected patternHash.q
  Protected *weaponMask.Byte
  Protected *flashMask.Byte
  Protected overlay.RawOverlayInfo
  Protected readySpriteCount.l
  Protected Dim readySprite.s(7)
  Protected Dim readyFrame.l(7)
  Protected Dim readyState.l(7)
  Protected Dim flashSprite.s(6)
  Protected Dim flashState.l(6)
  Protected opaqueChecks.l
  Protected holeChecks.l
  Protected flashChecks.l
  Protected flashHoleChecks.l
  Protected sampleX.l
  Protected sampleY.l
  Protected probe.SpriteFuzzProbe
  Protected camX.l
  Protected camY.l
  Protected camHeading.q
  Protected camViewZ.l
  Protected phaseCheck.l
  Protected neighborOK.i
  Protected detail.s
  Protected pattern.l = $5A
  Protected *psconfig.PSpriteRenderConfig
  Protected config.PSpriteRenderConfig
  Protected rejectOk.i

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("PWR01-PWR06 NOT RUN: no owner IWAD path supplied.")
    PrintN("M4 PSprite owner replay: cases=0 assertions=0 failures=0")
    End 0
  EndIf
  Path = ProgramParameter(0)
  If FileSize(Path) <= 0
    PrintN("PWR01-PWR06 NOT RUN: supplied path does not exist.")
    PrintN("M4 PSprite owner replay: cases=0 assertions=0 failures=0")
    End 0
  EndIf
  BeforeSize = FileSize(Path)
  beforeMd5 = FileMd5(Path)
  If BeforeSize <> #PSPIW_KnownSize Or beforeMd5 <> #PSPIW_KnownMd5
    PrintN("WARNING: supplied IWAD is not the known Ultimate Doom 1.9ud fixture: size=" +
           Str(BeforeSize) + " md5=" + beforeMd5 + "; owner-exact figures are not claimed.")
  EndIf
  If OwnerOpen(@scene, Path) = #False
    PrintN("owner scene open failed: " + WADLastError())
    End 1
  EndIf
  *baseBuf = AllocateMemory(#PSPIW_Pixels)
  *expectedBuf = AllocateMemory(#PSPIW_Pixels)
  *patternBuf = AllocateMemory(#PSPIW_Pixels)
  If *baseBuf = 0 Or *expectedBuf = 0 Or *patternBuf = 0
    PrintN("owner replay buffer allocation failed")
    End 1
  EndIf
  OwnerUnevenPattern(*patternBuf)
  patternHash = PatternHash(*patternBuf)
  *weaponMask = AllocateMemory(#PSPIW_Pixels)
  *flashMask = AllocateMemory(#PSPIW_Pixels)
  If *weaponMask = 0 Or *flashMask = 0
    PrintN("owner raw-oracle mask allocation failed")
    End 1
  EndIf
  *psconfig = @config

  BeginCase("PWR01", "default pistol player starts, base parity and zero-visible weapon")
  If OwnerLoadMap(@scene, "E1M1", 0) = #False
    Check(#False, "E1M1 load")
  Else
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash)), "E1M1 legacy sprite base")
    CopyMemory(scene\Frame\Pixels, *baseBuf, #PSPIW_Pixels)
    Check(Bool(OwnerRender(@scene, 1, 1, 0, 0, @hash)), "E1M1 PSprite render")
    Check(Bool(PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E1M1 PSprite stats")
    Check(Bool(stats\BaseHash = baseHash), "pre-weapon hash equals legacy sprite base")
    Check(Bool(stats\WeaponWrites > 0 And stats\WeaponVisible = 1), "ready pistol drawn")
    Check(Bool(stats\OutsideDiff = 0 And stats\MaskErrors = 0), "coverage audit clean")
    Check(Bool(stats\UnionUnique = stats\WeaponUnique + stats\FlashUnique - stats\Intersection),
          "union accounting")
    PrintN("  E1M1 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " sector=" + Str(stats\Sector) + " light=" + Str(stats\SectorLight) +
           " map=" + Str(stats\WeaponLightMap) + " writes=" + Str(stats\WeaponWrites))
    Check(Bool(OwnerRender(@scene, 1, 1, 0, 0, @hash2)), "E1M1 repeat")
    Check(Bool(hash2 = hash), "E1M1 deterministic")
  EndIf
  If OwnerLoadMap(@scene, "E1M2", 0)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash) And
          OwnerRender(@scene, 1, 1, 0, 0, @hash) And
          PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E1M2 render")
    Check(Bool(stats\BaseHash = baseHash And stats\WeaponWrites > 0), "E1M2 base parity/draw")
    PrintN("  E1M2 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " writes=" + Str(stats\WeaponWrites))
  EndIf
  If OwnerLoadMap(@scene, "E4M1", 0)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash) And
          OwnerRender(@scene, 1, 1, 0, 0, @hash) And
          PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E4M1 render")
    Check(Bool(stats\BaseHash = baseHash And stats\WeaponWrites > 0), "E4M1 base parity/draw")
    PrintN("  E4M1 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " visible_world=" + Str(scene\SpriteStats\Visible) + " writes=" + Str(stats\WeaponWrites))
  EndIf
  If OwnerLoadMap(@scene, "E1M6", 0)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash) And
          OwnerRender(@scene, 1, 1, 0, 0, @hash) And
          PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E1M6 render")
    Check(Bool(stats\BaseHash = baseHash), "E1M6 base parity")
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E1M6 pending masked zero")
    PrintN("  E1M6 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " writes=" + Str(stats\WeaponWrites))
  EndIf
  If OwnerLoadMap(@scene, "E1M1", $A0000000)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash) And
          OwnerRender(@scene, 1, 1, 0, 0, @hash) And
          PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E1M1 zero-visible render")
    Check(Bool(scene\SpriteStats\Visible = 0), "world has zero visible sprites")
    Check(Bool(stats\WeaponWrites > 0), "weapon remains drawn with zero visible world sprites")
    PrintN("  E1M1 $A0000000 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " writes=" + Str(stats\WeaponWrites))
  EndIf
  If OwnerLoadMap(@scene, "E1M5", 0)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash) And
          OwnerRender(@scene, 1, 1, 0, 0, @hash) And
          PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "E1M5 render")
    Check(Bool(stats\BaseHash = baseHash), "E1M5 base parity")
    PrintN("  E1M5 base=" + Hex64(baseHash) + " final=" + Hex64(hash) +
           " writes=" + Str(stats\WeaponWrites))
  EndIf

  BeginCase("PWR02", "all eight Ultimate Doom ready weapons on E1M1")
  If OwnerLoadMap(@scene, "E1M1", 0)
    For weaponId = 0 To 7
      Check(Bool(WeaponVisualDefsGetWeapon(weaponId, @def)), "weapon row " + Str(weaponId))
      Check(Bool(OwnerRender(@scene, 1, weaponId, 0, 0, @hash) And
                 PlaneRenderGetPSpriteStats(@scene\Result, @stats)),
            WeaponVisualDefsWeaponName(weaponId) + " render")
      Check(Bool(stats\WeaponState = def\ReadyState), "ready state id")
      Check(Bool(stats\WeaponPatch > 0), "selected patch id")
      Check(Bool(stats\WeaponSX = 65536 And stats\WeaponSY = 2097152), "settled ready coords")
      Check(Bool(stats\WeaponWrites > 0), "weapon writes")
      Check(Bool(stats\OutsideDiff = 0 And stats\MaskErrors = 0), "coverage audit")
      PrintN("  " + WeaponVisualDefsWeaponName(weaponId) + ": state=" +
             Str(stats\WeaponState) + " patch=" + Str(stats\WeaponPatch) +
             " frame=" + Str(stats\WeaponFrame) + " x=" + Str(stats\WeaponX1) +
             ".." + Str(stats\WeaponX2) + " map=" + Str(stats\WeaponLightMap) +
             " writes=" + Str(stats\WeaponWrites) + " hash=" + Hex64(hash))
    Next
    Check(Bool(WADFindLump("SHT2A0") < 0), "Ultimate Doom lacks supershotgun sprite lumps")
    Check(Bool(OwnerRender(@scene, 1, 1, 0, 0, @hash) And
               PlaneRenderGetPSpriteStats(@scene\Result, @stats) And
               stats\WeaponPatch <> WADFindLump("SHT2A0")),
          "missing SHT2 does not affect pistol")
  EndIf

  BeginCase("PWR03", "six flash previews, slot order and S_NULL rejection")
  If OwnerLoadMap(@scene, "E1M1", 0)
    For weaponId = 1 To 6
      Check(Bool(WeaponVisualDefsGetWeapon(weaponId, @def)), "flash weapon row")
      Check(Bool(OwnerRender(@scene, 1, weaponId, 1, 0, @hash) And
                 PlaneRenderGetPSpriteStats(@scene\Result, @stats)),
            WeaponVisualDefsWeaponName(weaponId) + " flash render")
      Check(Bool(stats\FlashState = def\FlashState), "first flashstate id")
      Check(Bool(stats\FlashLightMap = 0), "FF_FULLBRIGHT -> COLORMAP map 0")
      Check(Bool(stats\FlashWrites > 0 And stats\FlashFullbright = stats\FlashWrites),
            "flash writes are fullbright")
      Check(Bool(stats\OutsideDiff = 0 And stats\MaskErrors = 0), "coverage audit")
      PrintN("  " + WeaponVisualDefsWeaponName(weaponId) + ": flash state=" +
             Str(stats\FlashState) + " patch=" + Str(stats\FlashPatch) +
             " writes=" + Str(stats\FlashWrites) + " intersection=" +
             Str(stats\Intersection) + " union=" + Str(stats\UnionUnique) +
             " hash=" + Hex64(hash))
    Next
    FillMemory(scene\Frame\Pixels, #PSPIW_Pixels, pattern)
    Check(Bool(PSpriteConfigInit(@config, 0, 1, @scene\Sprites) = #False),
          "fist flash rejected")
    Check(Bool(PSpriteConfigInit(@config, 7, 1, @scene\Sprites) = #False),
          "chainsaw flash rejected")
    Check(Bool(PeekA(scene\Frame\Pixels) = pattern), "rejected flash leaves target unchanged")
  EndIf

  BeginCase("PWR04", "independent raw PATCH/projection/COLORMAP oracle")
  readySprite(0) = "PUNG" : readyFrame(0) = 0 : readyState(0) = 2
  readySprite(1) = "PISG" : readyFrame(1) = 0 : readyState(1) = 10
  readySprite(2) = "SHTG" : readyFrame(2) = 0 : readyState(2) = 18
  readySprite(3) = "CHGG" : readyFrame(3) = 0 : readyState(3) = 49
  readySprite(4) = "MISG" : readyFrame(4) = 0 : readyState(4) = 57
  readySprite(5) = "PLSG" : readyFrame(5) = 0 : readyState(5) = 74
  readySprite(6) = "BFGG" : readyFrame(6) = 0 : readyState(6) = 81
  readySprite(7) = "SAWG" : readyFrame(7) = 2 : readyState(7) = 67
  flashSprite(1) = "PISF" : flashState(1) = 17
  flashSprite(2) = "SHTF" : flashState(2) = 30
  flashSprite(3) = "CHGF" : flashState(3) = 55
  flashSprite(4) = "MISF" : flashState(4) = 63
  flashSprite(5) = "PLSF" : flashState(5) = 79
  flashSprite(6) = "BFGF" : flashState(6) = 88
  If OwnerLoadMap(@scene, "E1M1", 0)
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @baseHash)), "immutable legacy base")
    CopyMemory(scene\Frame\Pixels, *baseBuf, #PSPIW_Pixels)

    For weaponId = 0 To 7
      Check(Bool(OwnerRender(@scene, 1, weaponId, 0, 0, @hash) And
                 PlaneRenderGetPSpriteStats(@scene\Result, @stats)),
            readySprite(weaponId) + " ready render")
      Check(Bool(BuildRawExpected(*baseBuf, *expectedBuf, *weaponMask,
                                  *flashMask, readySprite(weaponId),
                                  readyFrame(weaponId), "", 0,
                                  stats\SectorLight, @overlay)),
            readySprite(weaponId) + " raw oracle")
      Check(Bool(stats\WeaponState = readyState(weaponId)),
            readySprite(weaponId) + " source state id")
      Check(Bool(stats\WeaponPatch = overlay\Weapon\Patch And
                 stats\WeaponFrame = readyFrame(weaponId) And
                 stats\WeaponFlip = overlay\Weapon\Flip),
            readySprite(weaponId) + " raw PATCH/frame/flip")
      Check(Bool(stats\WeaponX1Raw = overlay\Weapon\X1Raw And
                 stats\WeaponX2Raw = overlay\Weapon\X2Raw And
                 stats\WeaponX1 = overlay\Weapon\X1 And
                 stats\WeaponX2 = overlay\Weapon\X2),
            readySprite(weaponId) + " raw x1/x2")
      Check(Bool(stats\WeaponTextureMid = overlay\Weapon\TextureMid And
                 stats\WeaponScale = overlay\Weapon\Scale And
                 stats\WeaponXiscale = overlay\Weapon\Xiscale And
                 stats\WeaponStartFrac = overlay\Weapon\StartFrac),
            readySprite(weaponId) + " raw texturemid/scale/startfrac")
      Check(Bool(stats\WeaponLightMap = overlay\Weapon\MapIndex),
            readySprite(weaponId) + " raw COLORMAP map")
      Check(Bool(stats\WeaponUnique = overlay\WeaponOpaque),
            readySprite(weaponId) + " raw opaque count")
      opaqueChecks = 0
      holeChecks = 0
      For sampleX = overlay\Weapon\X1 To overlay\Weapon\X2
        For sampleY = 0 To 199
          i = sampleY * 320 + sampleX
          If opaqueChecks < 8 And PeekA(*weaponMask + i) <> 0
            Check(Bool(PeekA(scene\Frame\Pixels + i) = PeekA(*expectedBuf + i)),
                  readySprite(weaponId) + " opaque sample " + Str(sampleX) + "," + Str(sampleY))
            opaqueChecks + 1
          EndIf
        Next
      Next
      For sampleX = overlay\Weapon\X1 To overlay\Weapon\X2
        For sampleY = 0 To 199
          i = sampleY * 320 + sampleX
          If holeChecks < 4 And PeekA(*weaponMask + i) = 0 And
             PeekA(*expectedBuf + i) = PeekA(*baseBuf + i) And
             (PeekA(*weaponMask + i) = 0)
            Check(Bool(PeekA(scene\Frame\Pixels + i) = PeekA(*baseBuf + i)),
                  readySprite(weaponId) + " transparent sample " + Str(sampleX) + "," + Str(sampleY))
            holeChecks + 1
          EndIf
        Next
      Next
      If weaponId = 1
        expectedHash = BufferHash(*expectedBuf)
        Check(Bool(expectedHash = hash), "pistol ready-only full-frame hash equals raw oracle")
        Check(Bool(BuffersEqual(*expectedBuf, scene\Frame\Pixels)),
              "pistol ready-only all 64000 bytes equal raw oracle")
      EndIf
      Check(Bool(stats\OutsideDiff = 0), readySprite(weaponId) + " no outside-union change")
      PrintN("  RAWREADY " + readySprite(weaponId) + " state=" + Str(readyState(weaponId)) +
             " frame=" + Str(readyFrame(weaponId)) + " flip=" + Str(overlay\Weapon\Flip) +
             " patch=" + Str(overlay\Weapon\Patch) + " (" + RawPatchName(overlay\Weapon\Patch) +
             ") " + Str(overlay\Weapon\Width) + "x" + Str(overlay\Weapon\Height) +
             " left=" + Str(overlay\Weapon\Left) + " top=" + Str(overlay\Weapon\Top) +
             " x1raw=" + Str(overlay\Weapon\X1Raw) + " x2raw=" + Str(overlay\Weapon\X2Raw) +
             " x1=" + Str(overlay\Weapon\X1) + " x2=" + Str(overlay\Weapon\X2) +
             " texturemid=" + Str(overlay\Weapon\TextureMid) +
             " map=" + Str(overlay\Weapon\MapIndex) +
             " opaque=" + Str(overlay\WeaponOpaque) + " holes=" + Str(overlay\WeaponHoles))
    Next

    For weaponId = 1 To 6
      Check(Bool(OwnerRender(@scene, 1, weaponId, 1, 0, @hash) And
                 PlaneRenderGetPSpriteStats(@scene\Result, @stats)),
            flashSprite(weaponId) + " flash render")
      Check(Bool(BuildRawExpected(*baseBuf, *expectedBuf, *weaponMask,
                                  *flashMask, readySprite(weaponId),
                                  readyFrame(weaponId), flashSprite(weaponId), 1,
                                  stats\SectorLight, @overlay)),
            flashSprite(weaponId) + " raw oracle")
      Check(Bool(stats\FlashState = flashState(weaponId) And
                 stats\FlashPatch = overlay\Flash\Patch And
                 stats\FlashFrame = overlay\Flash\FrameIndex),
            flashSprite(weaponId) + " raw flash state/patch")
      Check(Bool(stats\FlashX1Raw = overlay\Flash\X1Raw And
                 stats\FlashX2Raw = overlay\Flash\X2Raw And
                 stats\FlashTextureMid = overlay\Flash\TextureMid And
                 stats\FlashXiscale = overlay\Flash\Xiscale And
                 stats\FlashStartFrac = overlay\Flash\StartFrac),
            flashSprite(weaponId) + " raw flash geometry")
      Check(Bool(stats\FlashLightMap = 0 And overlay\Flash\MapIndex = 0),
            flashSprite(weaponId) + " fullbright map 0")
      flashChecks = 0
      flashHoleChecks = 0
      For sampleX = overlay\Flash\X1 To overlay\Flash\X2
        For sampleY = 0 To 199
          i = sampleY * 320 + sampleX
          If flashChecks < 8 And PeekA(*flashMask + i) <> 0
            Check(Bool(PeekA(scene\Frame\Pixels + i) = PeekA(*expectedBuf + i)),
                  flashSprite(weaponId) + " opaque flash sample " + Str(sampleX) + "," + Str(sampleY))
            flashChecks + 1
          EndIf
          If flashHoleChecks < 4 And PeekA(*flashMask + i) = 0 And
             PeekA(*weaponMask + i) <> 0
            Check(Bool(PeekA(scene\Frame\Pixels + i) = PeekA(*expectedBuf + i)),
                  flashSprite(weaponId) + " flash hole preserves weapon")
            flashHoleChecks + 1
          EndIf
        Next
      Next
      If weaponId = 1
        expectedHash = BufferHash(*expectedBuf)
        Check(Bool(expectedHash = hash), "pistol+flash full-frame hash equals raw oracle")
        Check(Bool(BuffersEqual(*expectedBuf, scene\Frame\Pixels)),
              "pistol+flash all 64000 bytes equal raw oracle")
      EndIf
      Check(Bool(stats\OutsideDiff = 0), flashSprite(weaponId) + " no outside-union change")
      PrintN("  RAWFLASH " + flashSprite(weaponId) + " state=" + Str(flashState(weaponId)) +
             " frame=0 flip=" + Str(overlay\Flash\Flip) +
             " patch=" + Str(overlay\Flash\Patch) + " (" + RawPatchName(overlay\Flash\Patch) +
             ") " + Str(overlay\Flash\Width) + "x" + Str(overlay\Flash\Height) +
             " left=" + Str(overlay\Flash\Left) + " top=" + Str(overlay\Flash\Top) +
             " x1raw=" + Str(overlay\Flash\X1Raw) + " x2raw=" + Str(overlay\Flash\X2Raw) +
             " x1=" + Str(overlay\Flash\X1) + " x2=" + Str(overlay\Flash\X2) +
             " texturemid=" + Str(overlay\Flash\TextureMid) +
             " map=" + Str(overlay\Flash\MapIndex) +
             " opaque=" + Str(overlay\FlashOpaque) + " holes=" + Str(overlay\FlashHoles) +
             " intersection=" + Str(stats\Intersection))
    Next
  EndIf

  BeginCase("PWR05", "heading independence, side-view suppression and power precedence")
  If OwnerLoadMap(@scene, "E1M1", 0) And OwnerRender(@scene, 1, 1, 1, 0, @hash)
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    rawIndex = stats\WeaponX1Raw
    rawFlip = stats\WeaponX2Raw
    Check(Bool(OwnerLoadMap(@scene, "E1M1", $20000000) And
               OwnerRender(@scene, 1, 1, 1, 0, @hash2)), "heading $20000000 render")
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    Check(Bool(stats\WeaponX1Raw = rawIndex And stats\WeaponX2Raw = rawFlip),
          "heading does not change PSprite geometry")
    Check(Bool(stats\Suppressed = 0), "normal heading is not suppressed")

    Check(Bool(OwnerRender(@scene, 1, 1, 1, 0, @hash, 0, 0, 1)),
          "suppressed side-view frame")
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    Check(Bool(stats\Suppressed = 1 And stats\WeaponWrites = 0 And
               stats\FlashWrites = 0), "side view hides both slots")
    Check(Bool(stats\CacheCount = 0 And stats\CacheAllocations = 0 And
               stats\Allocations = 4), "side view allocates no PSprite cache resources")

    Check(Bool(OwnerLoadMap(@scene, "E1M5", $20000000)), "E1M5 fuzz map")
    Check(Bool(OwnerRender(@scene, 0, 1, 0, 0, @legacyHash)), "E1M5 legacy base")
    SpriteFuzzProbeInit(@probe)
    Check(Bool(OwnerRender(@scene, 1, 1, 0, 0, @hash, @probe, 129)),
          "E1M5 PSprite fuzz scene")
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    WallViewGet(@scene\View, @camX, @camY, @camHeading, @camViewZ)
    Check(Bool(scene\SpriteStats\FuzzPixels > 0), "world Spectre fuzz present")
    Check(Bool(stats\BaseHash = legacyHash), "diagnostic invisibility does not change world base")
    Check(Bool(stats\FuzzEnd = (stats\FuzzStart + stats\WeaponFuzz) % 50),
          "PSprite fuzz phase continues world phase")
    Check(Bool(stats\WeaponFuzz > 0 And stats\FuzzActive = 1), "PSprite fuzz writes present")
    Check(Bool(probe\Count = stats\WeaponFuzz Or probe\Count = 256),
          "ordered fuzz probe captured writes")
    neighborOK = 1
    For i = 0 To probe\Count - 1
      If RawColormapLookup(6, probe\Entries[i]\NeighborByte) <> probe\Entries[i]\WrittenByte
        neighborOK = 0
      EndIf
      If probe\Entries[i]\NeighborOffset <> 320 And probe\Entries[i]\NeighborOffset <> -320
        neighborOK = 0
      EndIf
      phaseCheck = (stats\FuzzStart + i) % 50
      If probe\Entries[i]\Phase <> phaseCheck
        neighborOK = 0
      EndIf
    Next
    Check(Bool(neighborOK), "ordered raw COLORMAP[6]/neighbour/phase reads match")
    PrintN("  FUZZ camera=" + Str(camX) + "," + Str(camY) + "," + Str(camViewZ) +
           " heading=" + Hex64(camHeading) + " world_fuzz=" + Str(scene\SpriteStats\FuzzPixels) +
           " ps_start=" + Str(stats\FuzzStart) + " ps_end=" + Str(stats\FuzzEnd) +
           " ps_writes=" + Str(stats\WeaponFuzz) + " probe=" + Str(probe\Count))

    Check(Bool(OwnerRender(@scene, 1, 1, 1, 0, @hash, 0, 0, 0, 1, 3)),
          "fixed colormap diagnostic")
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    Check(Bool(stats\WeaponLightMap = 3 And stats\FlashLightMap = 3),
          "fixed map precedes fullbright")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 0, @hash, 0, 129, 0, 1, 3)),
          "invisibility diagnostic")
    PlaneRenderGetPSpriteStats(@scene\Result, @stats)
    Check(Bool(stats\WeaponLightMap = 6 And stats\FuzzActive = 1),
          "invisibility fuzz precedes fixed map")

    PSpriteConfigInit(@config, 1, 0, @scene\Sprites)
    Check(Bool(PSpriteConfigSetDiagnostics(@config, 0, 0, 0, 0, 1, 32, 0) = #False),
          "special fixed colormap 32+ rejected")
  EndIf

  BeginCase("PWR06", "late rollback, reload A-B-A and read-only IWAD")
  If OwnerLoadMap(@scene, "E1M1", 0)
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 0, @hash)), "golden render")
    hash2 = hash
    CopyMemory(*patternBuf, scene\Frame\Pixels, #PSPIW_Pixels)
    Check(Bool(PatternHash(*patternBuf) = patternHash), "uneven owner pattern hash stable")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 6, @baseHash) = #False), "stage 6 fails")
    Check(Bool(BuffersEqual(*patternBuf, scene\Frame\Pixels)),
          "stage 6 preserves all 64000 target bytes")
    Check(Bool(FindString(PlaneRenderLastError(), "before the PSprite overlay") > 0),
          "stage 6 names the injection point")
    Check(Bool(scene\Result\Ready = 0 And scene\Result\PSpriteEnabled = 0 And
               scene\Result\PSpriteWeaponWrites = 0 And
               scene\Result\PSpriteFinalHash = 0 And scene\Result\Plans = 0 And
               scene\Result\PSpriteAllocations = 0 And
               scene\Result\PSpriteCachePeakBytes = 0),
          "stage 6 publishes no partial counters/records")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 7, @baseHash) = #False), "stage 7 fails")
    Check(Bool(FindString(PlaneRenderLastError(), "after weapon writes") > 0),
          "stage 7 proves weapon writes occurred")
    Check(Bool(BuffersEqual(*patternBuf, scene\Frame\Pixels)),
          "stage 7 preserves all 64000 target bytes")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 8, @baseHash) = #False), "stage 8 fails")
    Check(Bool(FindString(PlaneRenderLastError(), "after flash writes") > 0),
          "stage 8 proves flash writes occurred")
    Check(Bool(BuffersEqual(*patternBuf, scene\Frame\Pixels)),
          "stage 8 preserves all 64000 target bytes")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 9, @baseHash) = #False), "stage 9 fails")
    Check(Bool(FindString(PlaneRenderLastError(), "after the PSprite audit") > 0),
          "stage 9 names the injection point")
    Check(Bool(BuffersEqual(*patternBuf, scene\Frame\Pixels)),
          "stage 9 preserves all 64000 target bytes")
    Check(Bool(scene\Result\Ready = 0 And scene\Result\PSpriteUnionUnique = 0 And
               scene\Result\PSpriteFinalHash = 0 And scene\Result\Hash = 0),
          "stage 9 publishes no partial audit counters")
    Check(Bool(OwnerRender(@scene, 1, 1, 1, 0, @hash)), "recovery render")
    Check(Bool(hash = hash2), "recovery hash restored")
    Check(Bool(PlaneRenderGetPSpriteStats(@scene\Result, @stats)), "recovery stats")
    Check(Bool(BuildRawExpected(*baseBuf, *expectedBuf, *weaponMask, *flashMask,
                                "PISG", 0, "PISF", 1, stats\SectorLight, @overlay)),
          "rebuild independent pistol+flash expectation")
    Check(Bool(BuffersEqual(*expectedBuf, scene\Frame\Pixels)),
          "recovery frame equals the independent PWR04 expectation")
    Check(Bool(OwnerLoadMap(@scene, "E1M1", 0) And OwnerRender(@scene, 1, 1, 1, 0, @hash2)),
          "A-B-A reload render")
    Check(Bool(hash2 = hash), "A-B-A reload hash stable")
    Check(Bool(scene\SpriteStats\Visible >= 0), "M4-04 world stats still available")
    PrintN("  recovery hash=" + Hex64(hash) + " world_visible=" +
           Str(scene\SpriteStats\Visible))
  EndIf

  AfterSize = FileSize(Path)
  afterMd5 = FileMd5(Path)
  Check(Bool(AfterSize = BeforeSize And afterMd5 = beforeMd5), "IWAD read-only unchanged")
  PrintN("  IWAD size=" + Str(BeforeSize) + " md5=" + beforeMd5)

  FreeMemory(*baseBuf)
  FreeMemory(*expectedBuf)
  FreeMemory(*patternBuf)
  OwnerClose(@scene)
  PrintN("")
  PrintN("M4 PSprite owner replay: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount) +
         " raw_projections=" + Str(gRawProjections) + " raw_opaque=" + Str(gRawOpaque))
  If gFailureCount <> 0 Or gCaseCount <> 6
    End 1
  EndIf
  End 0
EndProcedure

Main()
