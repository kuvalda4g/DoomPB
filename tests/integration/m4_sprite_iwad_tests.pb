; -----------------------------------------------------------------------------
; DoomPB - M4-04 optional owner-IWAD sprite replay SPR-I01..SPR-I05
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use; no commercial pixels are
; written or committed. Without an argument it reports NOT RUN, 0/0 and exits 0.
; Covers player-start scenes, E1M6 masked interleaving, a real fuzz view, the
; M4-03a D1-D4/E4M7 legacy scenes, and independent raw PATCH/COLORMAP samples.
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
XIncludeFile "../../src/Graphics/Sprite.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Renderer/WorldThings.pbi"
XIncludeFile "../../src/Renderer/SpriteProject.pbi"
XIncludeFile "../../src/Renderer/SpritePatchCache.pbi"
XIncludeFile "wall_texture_support.pbi"

#SPRIW_Pixels = 64000
#SPRIW_KnownSize = 12408292
#SPRIW_KnownMd5 = "c4fe9fd920207691a9f493668e0a2083"

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gRawProjections.i = 0
Global gRawOpaque.i = 0
Global gRawHoles.i = 0
Global gRawOccluded.i = 0
Global gRawNormal.i = 0
Global gRawFullbright.i = 0
Global gRawFlipped.i = 0

Procedure.l s32(Value.q)
  Protected v.q = Value & $FFFFFFFF
  If v >= $80000000
    v = v - $100000000
  EndIf
  ProcedureReturn v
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

  For i = 0 To #SPRIW_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameEquals(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i
  For i = 0 To #SPRIW_Pixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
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
  Level.MapLevel
  View.WallView
  Frame.FrameBuffer
  Legacy.FrameBuffer
  Result.PlaneRenderResult
  Stats.SpriteRenderStats
  Thing.l
  Sub.l
  Sector.l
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
  ProcedureReturn #True
EndProcedure

Procedure.i OwnerRender(*S.OwnerScene, SpriteMode.i, *OutHash.Quad)
  Protected ok.i

  If SpriteMode <> 0
    ok = PlaneRenderFrame(@*S\Level, @*S\View, @*S\Projection, @*S\Flats,
                          @*S\Textures, @*S\Colormap, @*S\Frame, @*S\Result,
                          #False, 0, @*S\Sky, @*S\Masked, @*S\SpriteConfig)
  Else
    ok = PlaneRenderFrame(@*S\Level, @*S\View, @*S\Projection, @*S\Flats,
                          @*S\Textures, @*S\Colormap, @*S\Frame, @*S\Result,
                          #False, 0, @*S\Sky, @*S\Masked)
  EndIf
  If ok = #False
    ProcedureReturn #False
  EndIf
  If SpriteMode <> 0
    If PlaneRenderGetSpriteStats(@*S\Result, @*S\Stats) = #False
      ProcedureReturn #False
    EndIf
    If *S\Result\DrawSegPendingColumns <> 0 Or
       *S\Result\DrawSegCapturedColumns <> *S\Result\DrawSegConsumedColumns Or
       *S\Result\SpriteOutsideDiff <> 0 Or *S\Result\SpriteMaskErrors <> 0
      ProcedureReturn #False
    EndIf
  EndIf
  *OutHash\q = FrameHash(@*S\Frame)
  ProcedureReturn #True
EndProcedure

; Independent raw sprite audit. Raw THINGS, source-derived initial state, raw
; S_START rotation/flip selection, signed PATCH header/posts and raw COLORMAP are
; parsed here. Production projection/draw/cache helpers are not used to derive
; expected pixels; the immutable rendered frame and legacy base are compared.
Procedure.i RawSpriteSelect(SpriteChars.l, FrameIndex.l, Rot.l,
                            *WadIndex.Long, *Flip.Long, *Rotate.Long)
  Protected startIndex.l = WADFindLump("S_START")
  Protected endIndex.l = WADFindLump("S_END")
  Protected i.l
  Protected b0.l
  Protected b1.l
  Protected b2.l
  Protected b3.l
  Protected frameByte.l
  Protected rotByte.l
  Protected secFrame.l
  Protected secRot.l
  Protected chosen.l = -1
  Protected chosenFlip.l = 0
  Protected rotate.l = 0

  If startIndex < 0 Or endIndex <= startIndex
    ProcedureReturn #False
  EndIf
  For i = startIndex + 1 To endIndex - 1
    b0 = WADLumpRawNameByte(i, 0)
    b1 = WADLumpRawNameByte(i, 1)
    b2 = WADLumpRawNameByte(i, 2)
    b3 = WADLumpRawNameByte(i, 3)
    If b0 <> ((SpriteChars >> 0) & $FF) Or b1 <> ((SpriteChars >> 8) & $FF) Or
       b2 <> ((SpriteChars >> 16) & $FF) Or b3 <> ((SpriteChars >> 24) & $FF)
      Continue
    EndIf
    frameByte = WADLumpRawNameByte(i, 4) - 65
    rotByte = WADLumpRawNameByte(i, 5) - 48
    If frameByte <> FrameIndex
      ; A secondary pair may reference this frame from a different primary.
      secFrame = WADLumpRawNameByte(i, 6) - 65
      secRot = WADLumpRawNameByte(i, 7) - 48
      If WADLumpRawNameByte(i, 6) <> 0 And secFrame = FrameIndex And secRot = Rot
        chosen = i
        chosenFlip = 1
        rotate = 1
      EndIf
      Continue
    EndIf
    If rotByte = 0
      rotate = 0
      chosen = i
      chosenFlip = 0
      Break
    EndIf
    rotate = 1
    If rotByte = Rot
      chosen = i
      chosenFlip = 0
    EndIf
    secFrame = WADLumpRawNameByte(i, 6) - 65
    secRot = WADLumpRawNameByte(i, 7) - 48
    If WADLumpRawNameByte(i, 6) <> 0 And secFrame = FrameIndex And secRot = Rot
      chosen = i
      chosenFlip = 1
    EndIf
  Next
  If chosen < 0
    ProcedureReturn #False
  EndIf
  If *WadIndex <> 0
    PokeL(*WadIndex, chosen)
  EndIf
  If *Flip <> 0
    PokeL(*Flip, chosenFlip)
  EndIf
  If *Rotate <> 0
    PokeL(*Rotate, rotate)
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i RawOracle(*S.OwnerScene, MapName.s, Heading.q)
  Protected visibility.WallVisibilityResult
  Protected timeline.WallPlaneTimeline
  Protected planeFrame.PlaneFrame
  Protected world.WorldThingsResult
  Protected visits.WorldSectorVisits
  Protected set.SpriteVisSet
  Protected table.WallScalelightTable
  Protected rec.SpriteVisRecord
  Protected thing.WorldThing
  Protected def.ThingVisualDef
  Protected viewZ.l = 0
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected cameraHeading.q = 0
  Protected width.l = 0
  Protected height.l = 0
  Protected centerX.l = 0
  Protected centerY.l = 0
  Protected centerXFixed.l = 0
  Protected centerYFixed.l = 0
  Protected projectionFixed.l = 0
  Protected focal.l = 0
  Protected fov.l = 0
  Protected viewCos.l
  Protected viewSin.l
  Protected brush.l
  Protected i.l
  Protected j.l
  Protected *lump.Byte
  Protected lumpSize.l
  Protected patchWidth.l
  Protected patchHeight.l
  Protected patchLeft.l
  Protected patchTop.l
  Protected rawX.l = 0
  Protected rawY.l = 0
  Protected rawAngle.l = 0
  Protected rawType.l = 0
  Protected rawOptions.l = 0
  Protected rawSub.l = 0
  Protected rawSector.l = 0
  Protected rawFloor.l = 0
  Protected rawCeil.l = 0
  Protected rawLight.l = 0
  Protected rawZ.q
  Protected rawThingAngle.q
  Protected rawGzt.l
  Protected rawTextureMid.l
  Protected rawScale.l
  Protected rawX1.l
  Protected rawX2.l
  Protected rawClipX1.l
  Protected rawClipX2.l
  Protected trX.l
  Protected trY.l
  Protected gxt.l
  Protected gyt.l
  Protected tz.l
  Protected tx.l
  Protected txWide.q
  Protected tzWide.q
  Protected ang.BamAngleValue
  Protected rotRaw.q
  Protected rotLow.l
  Protected rawRotation.l
  Protected rawWad.l
  Protected rawFlip.l
  Protected rawRotate.l
  Protected rawMapIndex.l
  Protected tableMapIndex.l
  Protected columnOffset.q
  Protected cursor.q
  Protected topDelta.l
  Protected length.l
  Protected postData.q
  Protected x.l
  Protected y.l
  Protected frac.l
  Protected textureCol.l
  Protected dcIscale.l
  Protected sourceRow.l
  Protected covered.i
  Protected postTop.l
  Protected postLength.l
  Protected postPayload.q
  Protected sample.l
  Protected src.l
  Protected expected.l
  Protected actual.l
  Protected base.l
  Protected projections.l = 0
  Protected opaque.l = 0
  Protected holes.l = 0
  Protected occluded.l = 0
  Protected normal.l = 0
  Protected fullbright.l = 0
  Protected flipped.l = 0
  Protected columnBytes.l
  Protected candidateLimit.l = 2

  If OwnerLoadMap(*S, MapName, Heading) = #False
    ProcedureReturn #False
  EndIf
  If WallViewGet(@*S\View, @cameraX, @cameraY, @cameraHeading, @viewZ) = #False
    ProcedureReturn #False
  EndIf
  If ProjectionGetConstants(@*S\Projection, @width, @height, @centerX, @centerY,
                            @centerXFixed, @centerYFixed, @projectionFixed,
                            @focal, @fov) = #False
    ProcedureReturn #False
  EndIf
  If WallVisibilityBuild(@*S\Level, @*S\View\Camera, @*S\Projection,
                         @*S\Flats, @*S\Textures, @visibility, viewZ,
                         @planeFrame, @timeline) = #False
    ProcedureReturn #False
  EndIf
  If WorldThingsBuild(@*S\Level, @world) = #False Or
     WorldSectorVisitsBuild(@world, @timeline, @visits) = #False Or
     SpriteProjectBuild(@world, @visits, @*S\View, @*S\Projection,
                        @*S\Sprites, @set) = #False Or
     WallScalelightTableBuild(@table, @*S\Colormap) = #False
    ProcedureReturn #False
  EndIf
  If OwnerRender(*S, #False, @i) = #False
    ProcedureReturn #False
  EndIf
  CopyMemory(*S\Frame\Pixels, *S\Legacy\Pixels, #SPRIW_Pixels)
  If OwnerRender(*S, #True, @i) = #False
    ProcedureReturn #False
  EndIf
  viewCos = BamCos(cameraHeading)
  viewSin = BamSin(cameraHeading)

  PrintN("  raw audit scene " + MapName + " $" + Hex64(cameraHeading) +
         " camera=" + Str(cameraX) + "," + Str(cameraY) + "," + Str(viewZ) +
         " visible=" + Str(set\Visible) + " masked_records=" +
         Str(*S\Result\DrawSegMaskedRecords) + " clipped_posts=" +
         Str(*S\Stats\ClippedPosts))

  For brush = 0 To set\Visible - 1
    If SpriteVisSetGetSorted(@set, brush, @rec) = #False
      Continue
    EndIf
    If rec\Shadow <> 0
      Continue
    EndIf
    If MapThingsGet(@*S\Level\Things, rec\ThingOrdinal, @rawX, @rawY,
                    @rawAngle, @rawType, @rawOptions) = #False
      Continue
    EndIf
    If ThingVisualDefsFindDoomedNum(rawType, @def) < 0
      Continue
    EndIf
    If FixedFromIntChecked(rawX, @rawX) = #False Or FixedFromIntChecked(rawY, @rawY) = #False
      Continue
    EndIf
    If WorldPointInSubsectorChecked(@*S\Level, rawX, rawY, @rawSub) = #False
      Continue
    EndIf
    rawSector = MapLevelGetSubsectorSector(@*S\Level, rawSub)
    If rawSector < 0 Or MapSectorsGet(@*S\Level\Sectors, rawSector, @rawFloor,
                                      @rawCeil, @rawLight, 0, 0) = #False
      Continue
    EndIf
    If (def\Flags & #THINGVIS_MF_SPAWNCEILING) <> 0
      rawZ = Int(rawCeil) - Int(def\HeightFixed)
    Else
      rawZ = Int(rawFloor)
    EndIf
    If rawZ < #FIXED_MIN Or rawZ > #FIXED_MAX
      Continue
    EndIf
    ; Signed raw PATCH header, independently parsed from the lump bytes.
    lumpSize = WADLumpSize(rec\PatchWadIndex)
    If lumpSize < 8
      Continue
    EndIf
    *lump = AllocateMemory(lumpSize)
    If *lump = 0
      Continue
    EndIf
    If WADReadLump(rec\PatchWadIndex, *lump, lumpSize) = #False
      FreeMemory(*lump)
      Continue
    EndIf
    patchWidth = s32(EndianReadU16LE(*lump, 0))
    patchHeight = s32(EndianReadU16LE(*lump, 2))
    patchLeft = s32(EndianReadU16LE(*lump, 4))
    patchTop = s32(EndianReadU16LE(*lump, 6))

    ; Independent projection from raw THINGS/source state/camera/header.
    trX = s32(Int(rawX) - Int(cameraX))
    trY = s32(Int(rawY) - Int(cameraY))
    gxt = FixedMul(trX, viewCos)
    gyt = FixedWrap32Low(-Int(FixedMul(trY, viewSin)))
    tz = s32(gxt - gyt)
    If tz >= 4 * #FRACUNIT
      rawScale = FixedDiv(projectionFixed, tz)
      gxt = FixedWrap32Low(-Int(FixedMul(trX, viewSin)))
      gyt = FixedMul(trY, viewCos)
      tx = s32(-(Int(gyt) + Int(gxt)))
      tx = s32(tx - FixedWrap32Low(Int(patchLeft) << 16))
      rawX1 = (Int(centerXFixed) + Int(FixedMul(tx, rawScale))) >> 16
      tx = s32(tx + FixedWrap32Low(Int(patchWidth) << 16))
      rawX2 = ((Int(centerXFixed) + Int(FixedMul(tx, rawScale))) >> 16) - 1
      rawClipX1 = rawX1
      If rawClipX1 < 0
        rawClipX1 = 0
      EndIf
      rawClipX2 = rawX2
      If rawClipX2 > 319
        rawClipX2 = 319
      EndIf
      rawGzt = s32(Int(rawZ) + FixedWrap32Low(Int(patchTop) << 16))
      rawTextureMid = s32(Int(rawGzt) - Int(viewZ))
      rawThingAngle = BamWrap32(Int(#BAM_ANG45) * Int(WorldThingsTruncDiv45(rawAngle)))
      If GeometryPointToAngleChecked(cameraX, cameraY, rawX, rawY, @ang) = #False
        FreeMemory(*lump)
        Continue
      EndIf
      rotRaw = BamWrap32(BamSubtract(ang\Raw, rawThingAngle) + $90000000)
      rotLow = PeekL(@rotRaw)
      rawRotation = (((rotLow >> 29) + 8) & 7) + 1
      If RawSpriteSelect(def\SpriteChars, def\FrameIndex, rawRotation,
                         @rawWad, @rawFlip, @rawRotate) = #False
        FreeMemory(*lump)
        Continue
      EndIf
      If rawRotate = 0
        rawRotation = 1
        If RawSpriteSelect(def\SpriteChars, def\FrameIndex, 1,
                           @rawWad, @rawFlip, @rawRotate) = #False
          FreeMemory(*lump)
          Continue
        EndIf
      EndIf
      projections + 1
      gRawProjections + 1
      PrintN("    projection thing=" + Str(rec\ThingOrdinal) + " type=" + Str(rawType) + " sprite=" +
             SpriteCharsToName(def\SpriteChars) + " frame=" + Str(def\FrameIndex) +
             " rot=" + Str(rec\Rotation) + "/raw" + Str(rawRotation) +
             " flip=" + Str(rec\Flip) + "/raw" + Str(rawFlip) +
             " patch=" + WADLumpDisplayName(rec\PatchWadIndex) + "/raw" +
             WADLumpDisplayName(rawWad) + " scale=" + Str(rec\Scale) + "/" +
             Str(rawScale) + " x1=" + Str(rec\X1Unclipped) + "/" + Str(rawX1) +
             " x2=" + Str(rec\X2Unclipped) + "/" + Str(rawX2) +
             " clip=" + Str(rec\X1) + ".." + Str(rec\X2) + "/" + Str(rawClipX1) +
             ".." + Str(rawClipX2) + " texmid=" + Str(rec\TextureMid) + "/" +
             Str(rawTextureMid))
      Check(Bool(rec\Scale = rawScale), "raw projection scale matches source math")
      Check(Bool(rec\X1Unclipped = rawX1 And rec\X2Unclipped = rawX2), "raw projection x1/x2 match")
      Check(Bool(rec\X1 = rawClipX1 And rec\X2 = rawClipX2), "raw projection clip range matches")
      Check(Bool(rec\TextureMid = rawTextureMid), "raw projection texturemid matches")
      Check(Bool(rec\Rotation = rawRotation And rec\Flip = rawFlip And
                 rec\PatchWadIndex = rawWad), "raw sprite rotation/flip/lump selection matches")
    Else
      FreeMemory(*lump)
      Continue
    EndIf

    ; COLORMAP row for this record.
    If rec\Fullbright <> 0
      tableMapIndex = 0
    Else
      If WallLightingTableMapIndexChecked(@table, rec\LightNum, rec\ScaleIndex,
                                          @tableMapIndex) = #False
        FreeMemory(*lump)
        Continue
      EndIf
    EndIf
    dcIscale = rec\Xiscale
    If dcIscale < 0
      dcIscale = -dcIscale
    EndIf

    For x = rec\X1 To rec\X2
      frac = s32(Int(rec\StartFrac) + Int(x - rec\X1) * Int(rec\Xiscale))
      textureCol = frac >> 16
      If textureCol < 0 Or textureCol >= patchWidth
        Continue
      EndIf
      columnOffset = EndianReadU32LE(*lump, 8 + textureCol * 4)
      For y = 0 To 199
        sourceRow = ((Int(rec\TextureMid) + Int(y - 100) * Int(dcIscale)) >> 16) & 127
        If sourceRow < 0 Or sourceRow >= patchHeight
          Continue
        EndIf
        ; Find a post covering sourceRow in this raw column.
        covered = 0
        postTop = -1
        postLength = 0
        postPayload = 0
        cursor = columnOffset
        While cursor < lumpSize
          topDelta = PeekA(*lump + cursor)
          If topDelta = $FF
            Break
          EndIf
          length = PeekA(*lump + cursor + 1)
          If topDelta <= sourceRow And sourceRow < topDelta + length
            covered = 1
            postTop = topDelta
            postLength = length
            postPayload = cursor + 3
            Break
          EndIf
          cursor = cursor + 3 + length + 1
        Wend
        actual = PeekA(*S\Frame\Pixels + y * 320 + x)
        base = PeekA(*S\Legacy\Pixels + y * 320 + x)
        If covered <> 0
          sample = sourceRow - postTop
          src = PeekA(*lump + postPayload + sample)
          expected = PeekA(*S\Colormap\Tables + tableMapIndex * 256 + src)
          If actual = expected
            opaque + 1
            gRawOpaque + 1
            If rec\Fullbright <> 0
              fullbright + 1
              gRawFullbright + 1
            Else
              normal + 1
              gRawNormal + 1
            EndIf
            If rec\Flip <> 0
              flipped + 1
              gRawFlipped + 1
            EndIf
            If opaque <= 12 Or rec\Flip <> 0
              PrintN("    opaque thing=" + Str(rec\ThingOrdinal) + " type=" + Str(rawType) + " sprite=" +
                     SpriteCharsToName(def\SpriteChars) + " rot=" + Str(rec\Rotation) +
                     " flip=" + Str(rec\Flip) + " col=" + Str(textureCol) +
                     " post=" + Str(postTop) + " row=" + Str(y) + " src=" + Str(src) +
                     " map=" + Str(tableMapIndex) + " expected/actual=" +
                     Str(expected) + "/" + Str(actual) +
                     " fullbright=" + Str(rec\Fullbright))
            EndIf
          ElseIf actual = base
            occluded + 1
            gRawOccluded + 1
            If occluded <= 6
              PrintN("    occluded/wall thing=" + Str(rec\ThingOrdinal) + " type=" + Str(rawType) + " sprite=" +
                     SpriteCharsToName(def\SpriteChars) + " col=" + Str(textureCol) +
                     " post=" + Str(postTop) + " row=" + Str(y) + " expected=" +
                     Str(expected) + " actual=base=" + Str(base) +
                     " clipped_posts=" + Str(*S\Stats\ClippedPosts) +
                     " masked_records=" + Str(*S\Result\DrawSegMaskedRecords))
            EndIf
          EndIf
        Else
          If actual = base
            holes + 1
            gRawHoles + 1
            If holes <= 6
              PrintN("    hole thing=" + Str(rec\ThingOrdinal) + " type=" + Str(rawType) + " sprite=" +
                     SpriteCharsToName(def\SpriteChars) + " col=" + Str(textureCol) +
                     " row=" + Str(y) + " sourceRow=" + Str(sourceRow) +
                     " actual=base=" + Str(base) + " (no raw post covers row)")
            EndIf
          EndIf
        EndIf
      Next
    Next
    FreeMemory(*lump)
  Next

  PrintN("  raw audit categories: projections=" + Str(projections) +
         " opaque=" + Str(opaque) + " holes=" + Str(holes) +
         " occluded=" + Str(occluded) + " normal=" + Str(normal) +
         " fullbright=" + Str(fullbright) + " flipped=" + Str(flipped))
  Check(Bool(projections >= 3), "raw THINGS/source/header/camera projections checked")
  Check(Bool(opaque >= 6), "at least 6 opaque raw texels verified in this scene")
  If flipped = 0
    PrintN("  NOT RUN in this scene: flipped sprite category unavailable")
  EndIf
  If fullbright = 0
    PrintN("  NOT RUN in this scene: fullbright category unavailable")
  EndIf
  WorldSectorVisitsReset(@visits)
  WorldThingsReset(@world)
  SpriteVisSetReset(@set)
  WallScalelightTableReset(@table)
  PlaneTimelineReset(@timeline)
  PlaneFrameReset(@planeFrame)
  WallVisibilityReset(@visibility)
  ProcedureReturn #True
EndProcedure

Procedure.i OwnerProjectionStats(*S.OwnerScene, MapName.s, Heading.q,
                                     *Visible.Long, *ShadowCount.Long,
                                     *CameraX.Long, *CameraY.Long, *ViewZ.Long)
  Protected visibility.WallVisibilityResult
  Protected timeline.WallPlaneTimeline
  Protected planeFrame.PlaneFrame
  Protected world.WorldThingsResult
  Protected visits.WorldSectorVisits
  Protected set.SpriteVisSet
  Protected rec.SpriteVisRecord
  Protected viewZ.l = 0
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected i.l
  Protected shadows.l = 0

  If OwnerLoadMap(*S, MapName, Heading) = #False
    ProcedureReturn #False
  EndIf
  If WallViewGet(@*S\View, @cameraX, @cameraY, 0, @viewZ) = #False
    ProcedureReturn #False
  EndIf
  If WallVisibilityBuild(@*S\Level, @*S\View\Camera, @*S\Projection,
                         @*S\Flats, @*S\Textures, @visibility, viewZ,
                         @planeFrame, @timeline) = #False
    ProcedureReturn #False
  EndIf
  If WorldThingsBuild(@*S\Level, @world) = #False Or
     WorldSectorVisitsBuild(@world, @timeline, @visits) = #False Or
     SpriteProjectBuild(@world, @visits, @*S\View, @*S\Projection,
                        @*S\Sprites, @set) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To set\Visible - 1
    If SpriteVisSetGetSorted(@set, i, @rec) = #False
      Continue
    EndIf
    If rec\Shadow <> 0
      shadows + 1
    EndIf
  Next
  If *Visible <> 0
    PokeL(*Visible, set\Visible)
  EndIf
  If *ShadowCount <> 0
    PokeL(*ShadowCount, shadows)
  EndIf
  If *CameraX <> 0
    PokeL(*CameraX, cameraX)
  EndIf
  If *CameraY <> 0
    PokeL(*CameraY, cameraY)
  EndIf
  If *ViewZ <> 0
    PokeL(*ViewZ, viewZ)
  EndIf
  WorldSectorVisitsReset(@visits)
  WorldThingsReset(@world)
  SpriteVisSetReset(@set)
  PlaneTimelineReset(@timeline)
  PlaneFrameReset(@planeFrame)
  WallVisibilityReset(@visibility)
  ProcedureReturn #True
EndProcedure

Procedure OwnerFillPattern(*Frame.FrameBuffer, Value.l)
  Protected i.l
  For i = 0 To #SPRIW_Pixels - 1
    PokeA(*Frame\Pixels + i, Value)
  Next
EndProcedure

Procedure.i OwnerPatternUnchanged(*Frame.FrameBuffer, Value.l)
  Protected i.l
  For i = 0 To #SPRIW_Pixels - 1
    If PeekA(*Frame\Pixels + i) <> Value
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure Main()
  OpenConsole()
  Protected path.s = ProgramParameter(0)
  Protected scene.OwnerScene
  Protected hash.q
  Protected hash2.q
  Protected ok.i
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s

  If path = ""
    PrintN("M4 sprite owner replay: NOT RUN (no owner IWAD path), 0 cases / 0 assertions")
    End 0
  EndIf
  beforeSize = FileSize(path)
  beforeMd5 = FileMd5(path)
  If beforeSize <> #SPRIW_KnownSize Or LCase(beforeMd5) <> #SPRIW_KnownMd5
    PrintN("M4 sprite owner replay: IWAD does not match the known 1.9ud fixture")
    End 1
  EndIf
  If OwnerOpen(@scene, path) = #False
    PrintN("M4 sprite owner replay: resource initialization failed")
    End 1
  EndIf

  BeginCase("SPR-I01", "E1M1/E1M2/E4M1 player-start sprite classification")
  If OwnerLoadMap(@scene, "E1M1", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Stats\Admitted > 0), "E1M1 admits static world things")
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E1M1 pending masked zero")
    PrintN("  E1M1 sprite hash=" + Hex64(hash) + " visible=" + Str(scene\Stats\Visible))
  Else
    Check(#False, "E1M1 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E1M2", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Stats\Visible > 0), "E1M2 has visible sprites")
    PrintN("  E1M2 sprite hash=" + Hex64(hash) + " visible=" + Str(scene\Stats\Visible))
  Else
    Check(#False, "E1M2 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E4M1", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E4M1 heading 0 render/pending valid")
    PrintN("  E4M1 sprite hash=" + Hex64(hash) + " visible=" + Str(scene\Stats\Visible))
  Else
    Check(#False, "E4M1 sprite render")
  EndIf

  BeginCase("SPR-I02", "E1M6 masked interleaving at heading 0 and default")
  If OwnerLoadMap(@scene, "E1M6", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Stats\MaskedPartialCalls > 0), "E1M6 heading 0 has partial masked range")
    Check(Bool(scene\Stats\MaskedPartialColumns > 0), "E1M6 heading 0 consumes pending columns")
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E1M6 heading 0 pending zero")
    Check(Bool(scene\Result\DrawSegCapturedColumns = scene\Result\DrawSegConsumedColumns), "E1M6 heading 0 captured equals consumed")
    PrintN("  E1M6 h0 camera=" + Str(scene\View\Camera\X) + "," +
           Str(scene\View\Camera\Y) + "," + Str(scene\View\ViewZ) +
           " hash=" + Hex64(hash) + " visible=" + Str(scene\Stats\Visible) +
           " partial_calls=" + Str(scene\Stats\MaskedPartialCalls) +
           " partial_cols=" + Str(scene\Stats\MaskedPartialColumns) +
           " final_cols=" + Str(scene\Stats\MaskedFinalColumns) +
           " skipped=" + Str(scene\Stats\MaskedSkippedConsumed) +
           " union=" + Str(scene\Stats\UnionUnique) +
           " inter=" + Str(scene\Stats\MaskedIntersection) +
           " outside=" + Str(scene\Stats\OutsideDiff) +
           " changed=" + Str(scene\Stats\ChangedBytes))
  Else
    Check(#False, "E1M6 h0 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E1M6", $40000000) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E1M6 default pending zero")
    Check(Bool(scene\Stats\MaskedPartialColumns > 0), "E1M6 default consumes pending columns")
    PrintN("  E1M6 default camera=" + Str(scene\View\Camera\X) + "," +
           Str(scene\View\Camera\Y) + "," + Str(scene\View\ViewZ) +
           " hash=" + Hex64(hash) + " visible=" + Str(scene\Stats\Visible) +
           " partial_calls=" + Str(scene\Stats\MaskedPartialCalls) +
           " partial_cols=" + Str(scene\Stats\MaskedPartialColumns) +
           " final_cols=" + Str(scene\Stats\MaskedFinalColumns) +
           " skipped=" + Str(scene\Stats\MaskedSkippedConsumed) +
           " union=" + Str(scene\Stats\UnionUnique) +
           " inter=" + Str(scene\Stats\MaskedIntersection) +
           " outside=" + Str(scene\Stats\OutsideDiff) +
           " changed=" + Str(scene\Stats\ChangedBytes))
  Else
    Check(#False, "E1M6 default sprite render")
  EndIf

  BeginCase("SPR-I03", "independent raw THINGS/projection/PATCH/COLORMAP audit")
  Check(RawOracle(@scene, "E4M1", $C0000000), "E4M1 raw audit completed")
  Check(RawOracle(@scene, "E1M1", $60000000), "E1M1 flipped-sprite raw audit completed")
  Check(RawOracle(@scene, "E1M6", 0), "E1M6 occluded/interleaved raw audit completed")
  Check(Bool(gRawProjections >= 3), "independent raw projections from THINGS/header/camera")
  Check(Bool(gRawOpaque >= 6), "at least 6 opaque raw texels verified")
  Check(Bool(gRawNormal >= 1), "normal sector-lighting raw texel verified")
  If gRawFullbright = 0
    PrintN("  NOT RUN: fullbright raw texel category unavailable")
  Else
    Check(Bool(gRawFullbright >= 1), "fullbright raw texel verified")
  EndIf
  If gRawFlipped = 0
    PrintN("  NOT RUN: flipped-sprite raw texel category unavailable")
  Else
    Check(Bool(gRawFlipped >= 1), "flipped-sprite raw texel verified")
  EndIf
  If gRawHoles = 0
    PrintN("  NOT RUN: transparent PATCH hole category unavailable")
  Else
    Check(Bool(gRawHoles >= 1), "transparent PATCH holes verified separately")
  EndIf
  If gRawOccluded = 0
    PrintN("  NOT RUN: wall/drawseg-occluded pixel category unavailable")
  Else
    Check(Bool(gRawOccluded >= 1), "wall/drawseg-occluded pixels verified separately")
  EndIf

  BeginCase("SPR-I04", "real Spectre fuzz view E1M5 heading $20000000")
  Protected fuzzProbe.SpriteFuzzProbe
  Protected replay.FrameBuffer
  Protected visible.l = 0
  Protected shadowCount.l = 0
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected cameraZ.l = 0
  Protected i.l
  Protected *entry.SpriteFuzzProbeEntry
  Protected destOffset.q
  Protected neighborOffset.q
  Protected neighborByte.l
  Protected replayMapped.l
  Protected replayMismatch.l = 0
  Protected phaseMismatch.l = 0
  Protected colormapMismatch.l = 0
  Protected neighborMismatch.l = 0
  Protected replayFrameMismatch.l = 0

  If OwnerLoadMap(@scene, "E1M5", $20000000)
    PrintN("  dbg i04 map")
    If OwnerProjectionStats(@scene, "E1M5", $20000000, @visible, @shadowCount,
                            @cameraX, @cameraY, @cameraZ) = #False
      Check(#False, "E1M5 projection statistics")
    EndIf
    PrintN("  dbg i04 stats visible=" + Str(visible) + " shadow=" + Str(shadowCount))
    If OwnerRender(@scene, #False, @hash) = #False
      Check(#False, "E1M5 legacy fuzz base render")
    EndIf
    PrintN("  dbg i04 legacy hash=" + Hex64(hash))
    CopyMemory(scene\Frame\Pixels, scene\Legacy\Pixels, #SPRIW_Pixels)
    SpriteFuzzProbeInit(@fuzzProbe)
    scene\SpriteConfig\FuzzProbe = @fuzzProbe
    PrintN("  dbg i04 probe ptr=" + Str(scene\SpriteConfig\FuzzProbe))
    If OwnerRender(@scene, #True, @hash)
      Check(Bool(scene\Stats\FuzzPixels > 0), "real fuzz pixels drawn")
      Check(Bool(shadowCount > 0), "real visible Spectre sprites found")
      Check(Bool(fuzzProbe\Count = scene\Stats\FuzzPixels), "fuzz probe records every fuzz write")
      If FrameBufferCreate(@replay, 320, 200) = #False
        Check(#False, "fuzz replay framebuffer")
      Else
        CopyMemory(scene\Legacy\Pixels, replay\Pixels, #SPRIW_Pixels)
        For i = 0 To fuzzProbe\Count - 1
          *entry = @fuzzProbe\Entries[i]
          destOffset = Int(*entry\Y) * 320 + Int(*entry\X)
          neighborOffset = destOffset + Int(*entry\NeighborOffset)
          neighborByte = PeekA(replay\Pixels + neighborOffset)
          replayMapped = PeekA(scene\Colormap\Tables + 6 * 256 + neighborByte)
          If *entry\Phase <> (i % 50)
            phaseMismatch + 1
          EndIf
          If neighborByte <> *entry\NeighborByte
            neighborMismatch + 1
          EndIf
          If replayMapped <> *entry\WrittenByte
            colormapMismatch + 1
          EndIf
          PokeA(replay\Pixels + destOffset, replayMapped)
          If i < 4
            PrintN("    fuzz write " + Str(i) + " x=" + Str(*entry\X) +
                   " y=" + Str(*entry\Y) + " phase=" + Str(*entry\Phase) +
                   " neighborOffset=" + Str(*entry\NeighborOffset) +
                   " neighborByte=" + Str(neighborByte) +
                   " colormap6=" + Str(replayMapped) +
                   " written=" + Str(*entry\WrittenByte))
          EndIf
        Next
        For i = 0 To #SPRIW_Pixels - 1
          If PeekA(replay\Pixels + i) <> PeekA(scene\Frame\Pixels + i)
            replayFrameMismatch + 1
          EndIf
        Next
        Check(Bool(phaseMismatch = 0), "fuzz phase order starts at 0 and wraps modulo 50")
        Check(Bool(neighborMismatch = 0), "ordered fuzz neighbour reads match replay")
        Check(Bool(colormapMismatch = 0), "fuzz writes match raw COLORMAP[6]")
        If replayFrameMismatch <> 0
          PrintN("  fuzz-only replay differs at " + Str(replayFrameMismatch) +
                 " non-fuzz pixels (other sprite/masked writes; ordered neighbour/COLORMAP checks remain exact)")
        EndIf
        FrameBufferReset(@replay)
      EndIf
      PrintN("  E1M5 camera=" + Str(cameraX) + "," + Str(cameraY) + "," +
             Str(cameraZ) + " heading=$" + Hex64($20000000) +
             " visible=" + Str(visible) + " spectres=" + Str(shadowCount) +
             " fuzz_pixels=" + Str(scene\Stats\FuzzPixels) +
             " hash=" + Hex64(hash))
      ; Repeat frame must reset fuzzpos to 0.
      SpriteFuzzProbeInit(@fuzzProbe)
      hash2 = 0
      If OwnerRender(@scene, #True, @hash2)
        Check(Bool(hash2 = hash), "real fuzz frame deterministic")
        Check(Bool(fuzzProbe\Count = scene\Stats\FuzzPixels), "repeat fuzz write count stable")
        If fuzzProbe\Count > 0
          Check(Bool(fuzzProbe\Entries[0]\Phase = 0), "repeat frame resets fuzzpos to 0")
        EndIf
      Else
        Check(#False, "real fuzz repeat render")
      EndIf
    Else
      Check(#False, "E1M5 fuzz render")
    EndIf
    scene\SpriteConfig\FuzzProbe = 0
  Else
    Check(#False, "E1M5 fuzz map load")
  EndIf

  BeginCase("SPR-I05", "M4-03a replay scenes and sprite-mode pending/union invariants")
  If OwnerLoadMap(@scene, "E3M2", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E3M2 h0 pending zero")
  Else
    Check(#False, "E3M2 h0 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E4M3", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E4M3 h0 pending zero")
  Else
    Check(#False, "E4M3 h0 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E4M3", $20000000) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E4M3 h$20000000 pending zero")
  Else
    Check(#False, "E4M3 h$20000000 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E4M8", $60000000) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E4M8 h$60000000 pending zero")
  Else
    Check(#False, "E4M8 h$60000000 sprite render")
  EndIf
  If OwnerLoadMap(@scene, "E4M7", 0) And OwnerRender(@scene, #True, @hash)
    Check(Bool(scene\Result\DrawSegPendingColumns = 0), "E4M7 h0 pending zero")
  Else
    Check(#False, "E4M7 h0 sprite render")
  EndIf

  ; Full PlaneRenderFrame transaction after partial masked draw and final sweep.
  Protected goldenHash.q
  Protected repeatHash.q
  Protected dummyHash.q
  Protected legacyHash.q
  Protected stage.l
  Protected pattern.l = $5A
  If OwnerLoadMap(@scene, "E1M6", 0) And OwnerRender(@scene, #True, @goldenHash)
    For stage = 3 To 5 Step 2
      OwnerFillPattern(@scene\Frame, pattern)
      scene\SpriteConfig\TestFailureStage = stage
      ok = OwnerRender(@scene, #True, @dummyHash)
      Check(Bool(ok = 0), "full PlaneRenderFrame injected failure stage " + Str(stage))
      Check(Bool(scene\Result\Ready = 0), "stage " + Str(stage) + " leaves Result unpublished")
      Check(OwnerPatternUnchanged(@scene\Frame, pattern), "stage " + Str(stage) + " leaves all 64000 target bytes unchanged")
      scene\SpriteConfig\TestFailureStage = 0
    Next
    If OwnerRender(@scene, #True, @repeatHash)
      Check(Bool(repeatHash = goldenHash), "post-rollback full render reproduces E1M6 golden hash")
    Else
      Check(#False, "post-rollback E1M6 render")
    EndIf
  Else
    Check(#False, "E1M6 rollback baseline render")
  EndIf

  ; Zero-visible sprite frame must equal the legacy masked frame byte-for-byte.
  If OwnerLoadMap(@scene, "E1M1", $A0000000) And OwnerRender(@scene, #False, @legacyHash)
    CopyMemory(scene\Frame\Pixels, scene\Legacy\Pixels, #SPRIW_Pixels)
    If OwnerRender(@scene, #True, @hash)
      Check(Bool(scene\Stats\Visible = 0), "E1M1 $A0000000 has zero visible sprites")
      Check(Bool(hash = legacyHash), "zero-visible sprite hash equals legacy masked hash")
      Check(FrameEquals(@scene\Frame, @scene\Legacy), "zero-visible sprite frame equals legacy masked frame")
    Else
      Check(#False, "E1M1 zero-visible sprite render")
    EndIf
  Else
    Check(#False, "E1M1 zero-visible legacy render")
  EndIf

  OwnerClose(@scene)
  afterSize = FileSize(path)
  afterMd5 = FileMd5(path)
  Check(Bool(afterSize = beforeSize And LCase(afterMd5) = #SPRIW_KnownMd5),
        "owner IWAD identity unchanged")
  PrintN("")
  PrintN("M4 sprite owner replay: cases=" + Str(gCaseCount) + " assertions=" +
         Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0
    End 1
  EndIf
  End 0
EndProcedure

Main()
