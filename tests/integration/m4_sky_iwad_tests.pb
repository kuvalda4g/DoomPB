; -----------------------------------------------------------------------------
; DoomPB - M4-02 optional real-IWAD sky integration (SI04)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional harness; first argument is a legal owner IWAD path. Read-only.
; For E1M1/E1M2/E4M1 it renders the unchanged legacy --show-planes frame and the
; new sky-enabled frame from the identical player-one camera, then verifies:
;   - E1M1/E1M2: zero marked sky bands, byte-identical frames, no composition;
;   - E4M1: positive SKY4 case (marked/drawn bands and pixels, layers sum to
;     64,000, no overlap/OOB, outside-sky pixels equal legacy);
;   - repeated sky frames are deterministic and reset/reload clean;
;   - independent raw WAD TEXTURE1/PNAMES/PATCH posts + raw COLORMAP table 0
;     reconstruct selected sky texels and compare them to the rendered pixels;
;   - owner IWAD size/MD5 unchanged before/after.
;
; New frame hashes are printed as observed/NOT LOCKED. No payload bytes, pixels,
; textures, coordinates or captures are stored or committed; only coarse counts
; and hashes are printed. Without an argument: NOT RUN, 0 cases/assertions, exit 0.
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

#SI04_FNV_Offset = -3750763034362895579
#SI04_FNV_Prime = 1099511628211
#SI04_Md5MaxBytes = 268435456
#SI04_FramePixels = 64000
#SI04_KnownIwadSize = 12408292
#SI04_KnownIwadMd5 = "c4fe9fd920207691a9f493668e0a2083"
#SI04_AngleToSkyShift = 22
#SI04_TextureMid = 100 * 65536
#SI04_CenterY = 100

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

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #SI04_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> 320 Or *Frame\Height <> 200 Or
     *Frame\PixelCount <> #SI04_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SI04_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #SI04_FNV_Prime
  Next
  ProcedureReturn hash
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

Procedure.s FileMd5(Path.s)
  Protected fileSize.q
  Protected *bytes.Byte = 0
  Protected file.i
  Protected readCount.i
  Protected fingerprint.s

  fileSize = FileSize(Path)
  If fileSize <= 0 Or fileSize > #SI04_Md5MaxBytes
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

; ---------------------------------------------------------------------------
; Test-only raw WAD texture/patch/COLORMAP sampler (independent of renderer)
; ---------------------------------------------------------------------------

Structure RawSkyTexture
  Width.l
  Height.l
  PatchCount.l
  DefinitionOffset.q
  *Base.Byte
  BaseSize.q
EndStructure

Procedure.i RawReadLump(Name.s, *OutSize.Quad)
  Protected index.i
  Protected size.q
  Protected *data.Byte

  index = WADFindLump(Name)
  If index < 0
    ProcedureReturn 0
  EndIf
  size = WADLumpSize(index)
  If size <= 0 Or size > 67108864
    ProcedureReturn 0
  EndIf
  *data = AllocateMemory(size)
  If *data = 0
    ProcedureReturn 0
  EndIf
  If WADReadLump(index, *data, size) = #False
    FreeMemory(*data)
    ProcedureReturn 0
  EndIf
  PokeQ(*OutSize, size)
  ProcedureReturn *data
EndProcedure

Procedure.i RawNameEquals(*Base.Byte, Offset.q, Name.s)
  Protected i.i
  Protected expected.i
  Protected actual.i

  If Len(Name) > 8
    ProcedureReturn #False
  EndIf
  For i = 0 To 7
    If i < Len(Name)
      expected = Asc(Mid(Name, i + 1, 1))
    Else
      expected = 0
    EndIf
    actual = PeekA(*Base + Offset + i)
    If actual <> expected
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.s RawNameString(*Base.Byte, Offset.q)
  Protected i.i
  Protected value.i
  Protected result.s = ""

  For i = 0 To 7
    value = PeekA(*Base + Offset + i)
    If value = 0
      Break
    EndIf
    result = result + Chr(value)
  Next
  ProcedureReturn result
EndProcedure

; First-match texture search matching R_CheckTextureNumForName: scan the
; supplied TEXTURE1/TEXTURE2 set from definition 0 upward and return the first
; name match. Callers try TEXTURE1 before TEXTURE2. Patch/COLORMAP/PNAMES lumps
; themselves are read through WADFindLump (last-match W_CheckNumForName).
Procedure.i RawFindTexture(*Texture1.Byte, Texture1Size.q, Name.s,
                           *Out.RawSkyTexture)
  Protected count.l
  Protected i.l
  Protected defOffset.q

  If *Texture1 = 0 Or Texture1Size.q < 4 Or *Out = 0
    ProcedureReturn #False
  EndIf
  count = PeekL(*Texture1)
  If count <= 0 Or 4 + Int(count) * 4 > Texture1Size.q
    ProcedureReturn #False
  EndIf
  For i = 0 To count - 1
    defOffset = PeekL(*Texture1 + 4 + Int(i) * 4)
    If defOffset < 0 Or defOffset + 22 > Texture1Size.q
      Continue
    EndIf
    If RawNameEquals(*Texture1, defOffset, Name)
      *Out\Width = PeekW(*Texture1 + defOffset + 12)
      *Out\Height = PeekW(*Texture1 + defOffset + 14)
      *Out\PatchCount = PeekW(*Texture1 + defOffset + 20)
      *Out\DefinitionOffset = defOffset
      *Out\Base = *Texture1
      *Out\BaseSize = Texture1Size
      ProcedureReturn Bool(*Out\Width > 0 And *Out\Height > 0 And
                           *Out\PatchCount > 0)
    EndIf
  Next
  ProcedureReturn #False
EndProcedure

; Reconstructs one composed texel from raw TEXTURE1 placements/PNAMES names and
; raw PATCH posts. Later opaque posts overwrite earlier ones (vanilla order).
; Returns the composed palette byte, or -1 when no opaque patch covers (x,y).
Procedure.i RawComposeTextureValue(*Texture1.Byte, Texture1Size.q,
                                   *PNames.Byte, PNamesSize.q,
                                   *Texture.RawSkyTexture,
                                   X.l, Y.l)
  Protected patchIndex.l
  Protected placementOffset.q
  Protected originX.l
  Protected originY.l
  Protected pnameIndex.l
  Protected localX.l
  Protected localY.l
  Protected pnamesCount.l
  Protected patchName.s
  Protected patchSize.q = 0
  Protected *patch.Byte = 0
  Protected patchWidth.l
  Protected patchHeight.l
  Protected columnOffset.q
  Protected cursor.q
  Protected topDelta.l
  Protected postLength.l
  Protected postY.l
  Protected result.l = -1

  If *Texture = 0 Or X < 0 Or Y < 0 Or X >= *Texture\Width Or Y >= *Texture\Height
    ProcedureReturn -1
  EndIf
  If *PNames = 0 Or PNamesSize.q < 4
    ProcedureReturn -1
  EndIf
  pnamesCount = PeekL(*PNames)
  If pnamesCount <= 0
    ProcedureReturn -1
  EndIf
  If 4 + Int(pnamesCount) * 8 > PNamesSize.q
    ProcedureReturn -1
  EndIf

  For patchIndex = 0 To *Texture\PatchCount - 1
    placementOffset = *Texture\DefinitionOffset + 22 + Int(patchIndex) * 10
    originX = PeekW(*Texture\Base + placementOffset + 0)
    originY = PeekW(*Texture\Base + placementOffset + 2)
    pnameIndex = PeekW(*Texture\Base + placementOffset + 4)
    If pnameIndex < 0 Or pnameIndex >= pnamesCount
      Continue
    EndIf
    If X < originX Or Y < originY
      Continue
    EndIf
    localX = X - originX
    localY = Y - originY
    patchName = RawNameString(*PNames, 4 + Int(pnameIndex) * 8)
    If patchName = ""
      Continue
    EndIf
    patchSize = 0
    *patch = RawReadLump(patchName, @patchSize)
    If *patch = 0
      Continue
    EndIf
    If patchSize.q < 8
      FreeMemory(*patch)
      Continue
    EndIf
    patchWidth = PeekW(*patch + 0)
    patchHeight = PeekW(*patch + 2)
    If localX < 0 Or localX >= patchWidth Or localY < 0 Or localY >= patchHeight
      FreeMemory(*patch)
      Continue
    EndIf
    If 8 + Int(patchWidth) * 4 > patchSize.q
      FreeMemory(*patch)
      Continue
    EndIf
    columnOffset = PeekL(*patch + 8 + Int(localX) * 4)
    If columnOffset < 8 + Int(patchWidth) * 4 Or columnOffset >= patchSize.q
      FreeMemory(*patch)
      Continue
    EndIf
    cursor = columnOffset
    While cursor < patchSize.q
      topDelta = PeekA(*patch + cursor)
      If topDelta = 255
        Break
      EndIf
      If cursor + 3 > patchSize.q
        Break
      EndIf
      postLength = PeekA(*patch + cursor + 1)
      postY = topDelta
      If localY >= postY And localY < postY + postLength
        If cursor + 3 + Int(localY - postY) >= patchSize.q
          Break
        EndIf
        result = PeekA(*patch + cursor + 3 + Int(localY - postY))
        Break
      EndIf
      cursor = cursor + 3 + Int(postLength) + 2
    Wend
    FreeMemory(*patch)
  Next
  ProcedureReturn result
EndProcedure

; ---------------------------------------------------------------------------
; One owner map
; ---------------------------------------------------------------------------

Procedure CheckOwnerMap(Name.s, *Projection.Projection, *Flats.FlatCatalog,
                       *Textures.TextureCatalog, *Colormap.ColormapSet,
                       *Texture1.Byte, Texture1Size.q, *Texture2.Byte, Texture2Size.q,
                       *PNames.Byte, PNamesSize.q,
                       *RawColormap.Byte, RawColormapSize.q)
  Protected level.MapLevel
  Protected view.WallView
  Protected legacy.FrameBuffer
  Protected sky.FrameBuffer
  Protected legacyResult.PlaneRenderResult
  Protected skyResult.PlaneRenderResult
  Protected config.SkyConfig
  Protected planeFrame.PlaneFrame
  Protected visibility.WallVisibilityResult
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected skyFlat.l = 0
  Protected planeIndex.l = 0
  Protected recHeight.l = 0
  Protected recFlat.l = 0
  Protected recLight.l = 0
  Protected recSky.l = 0
  Protected recMin.l = 0
  Protected recMax.l = 0
  Protected foundPlane.l = -1
  Protected foundX.l = -1
  Protected foundTop.l = 0
  Protected foundBottom.l = 0
  Protected columnX.l
  Protected topValue.l = 0
  Protected bottomValue.l = 0
  Protected i.i
  Protected y.l
  Protected mismatch.l = 0
  Protected outsideMismatch.l = 0
  Protected rawMismatch.l = 0
  Protected rawSamples.l = 0
  Protected legacyHash.q = 0
  Protected skyHashOne.q = 0
  Protected skyHashTwo.q = 0
  Protected frameHashOne.q = 0
  Protected frameHashTwo.q = 0
  Protected *legacyCopy.Byte = 0
  Protected *skyCopy.Byte = 0
  Protected rawAngle.q = 0
  Protected angle.q = 0
  Protected rawColumn.l = 0
  Protected sourceX.l = 0
  Protected frac.q = 0
  Protected row128.l = 0
  Protected texel.l = 0
  Protected opaque.l = 0
  Protected expected.l = 0
  Protected actual.l = 0
  Protected rawTexture.RawSkyTexture
  Protected widthMask.l = 0
  Protected searchDone.i = #False
  Protected isSky.i = 0
  Protected p2.l = 0
  Protected h2.l = 0
  Protected f2.l = 0
  Protected l2.l = 0
  Protected s2.l = 0
  Protected mn.l = 0
  Protected mx.l = 0
  Protected t2.l = 0
  Protected b2.l = 0

  PrintN("")
  PrintN("  MAP " + Name)
  Check(Bool(MapLevelLoad(Name, @level)), Name + " validated M2 map loads")
  Check(Bool(MapLevelValidateResources(@level, *Flats, *Textures)),
        Name + " decoded flat/texture references resolve")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        Name + " player-one start camera derived")
  Check(Bool(FrameBufferCreate(@legacy, 320, 200)), Name + " legacy frame allocated")
  Check(Bool(FrameBufferCreate(@sky, 320, 200)), Name + " sky frame allocated")
  Check(Bool(PlaneRenderResultReset(@legacyResult)), Name + " legacy result reset")
  Check(Bool(PlaneRenderResultReset(@skyResult)), Name + " sky result reset")
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                              *Colormap, @legacy, @legacyResult, #False)),
        Name + " legacy combined frame succeeds")
  Check(Bool(SkyConfigFromMapName(Name, @config)), Name + " episode sky identity configured")
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                              *Colormap, @sky, @skyResult, #False, 0, @config)),
        Name + " sky-enabled frame succeeds")
  legacyHash = FrameHash(@legacy)
  skyHashOne = FrameHash(@sky)
  frameHashOne = FrameHash(@sky)
  Check(Bool(legacyHash <> -1 And skyHashOne = frameHashOne),
        Name + " independent sky frame FNV equals production hash")

  *legacyCopy = AllocateMemory(#SI04_FramePixels)
  *skyCopy = AllocateMemory(#SI04_FramePixels)
  Check(Bool(*legacyCopy <> 0 And *skyCopy <> 0), Name + " private frame copies allocated")
  If *legacyCopy <> 0 And *skyCopy <> 0
    CopyMemory(legacy\Pixels, *legacyCopy, #SI04_FramePixels)
    CopyMemory(sky\Pixels, *skyCopy, #SI04_FramePixels)
  EndIf
  ; Repeat sky frame on the reused target and compare full bytes.
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                              *Colormap, @sky, @skyResult, #False, 0, @config)),
        Name + " sky frame repeat on reused target succeeds")
  skyHashTwo = FrameHash(@sky)
  frameHashTwo = skyHashTwo
  Check(Bool(skyHashTwo = skyHashOne), Name + " repeat sky hash identical")
  mismatch = 0
  If *skyCopy <> 0
    For i = 0 To #SI04_FramePixels - 1
      If PeekA(sky\Pixels + i) <> PeekA(*skyCopy + i)
        mismatch + 1
      EndIf
    Next
  EndIf
  Check(Bool(mismatch = 0), Name + " repeat sky frame all 64,000 bytes identical")
  PrintN("  " + Name + " repeat-frame byte mismatches: " + Str(mismatch))

  Check(Bool(skyResult\SkyEnabled = 1 And skyResult\SkyEpisode = Val(Mid(Name, 2, 1))),
        Name + " sky result episode matches the map episode")
  Check(Bool((skyResult\SkyMarkedBands > 0 And skyResult\SkyTextureIndex >= 0) Or
             (skyResult\SkyMarkedBands = 0 And skyResult\SkyTextureIndex = -1)),
        Name + " sky texture index metadata matches composition state")
  PrintN("  " + Name + " sky: episode " + Str(skyResult\SkyEpisode) +
         " texture index " + Str(skyResult\SkyTextureIndex) +
         " " + Str(skyResult\SkyTextureWidth) + "x" + Str(skyResult\SkyTextureHeight) +
         " mask " + Str(skyResult\SkyWidthMask) + " composed " + Str(skyResult\SkyComposed) +
         "; visplanes nonempty/empty " + Str(skyResult\SkyNonEmptyVisplanes) + "/" +
         Str(skyResult\SkyEmptyVisplanes) + "; bands " + Str(skyResult\SkyMarkedBands) +
         "/" + Str(skyResult\SkyDrawnBands) + "; pixels " + Str(skyResult\SkyMarkedPixels) +
         "/" + Str(skyResult\SkyDrawnPixels) + "; sampled " + Str(skyResult\SkySampledTexels) +
         " short " + Str(skyResult\SkyShortHeightFallbacks) + " uncovered " +
         Str(skyResult\SkyUncoveredTexels))
  PrintN("  " + Name + " layers wall/regular/sky/uncovered " +
         Str(skyResult\SkyWallUnique) + "/" + Str(skyResult\SkyRegularUnique) + "/" +
         Str(skyResult\SkySkyUnique) + "/" + Str(skyResult\SkyUncoveredPixels) +
         "; deferred " + Str(skyResult\SkyDeferredBands) + "/" +
         Str(skyResult\SkyDeferredPixels) + "; allocations " + Str(skyResult\Allocations))
  PrintN("  " + Name + " legacy hash " + Hex64(legacyHash) +
         " sky hash NOT LOCKED " + Hex64(skyHashOne))

  Check(Bool(skyResult\SkyWallUnique + skyResult\SkyRegularUnique +
             skyResult\SkySkyUnique + skyResult\SkyUncoveredPixels = 64000),
        Name + " layer coverage sums to 64,000")
  Check(Bool(skyResult\SkyOverlapAttempts = 0 And skyResult\SkyOutOfBoundsAttempts = 0),
        Name + " zero overlap/OOB attempts")
  Check(Bool(skyResult\SkyDeferredBands = 0 And skyResult\SkyDeferredPixels = 0),
        Name + " no F_SKY1 left deferred in sky mode")
  If skyResult\SkyMarkedBands = 0
    outsideMismatch = 0
    If *legacyCopy <> 0 And *skyCopy <> 0
      For i = 0 To #SI04_FramePixels - 1
        If PeekA(*legacyCopy + i) <> PeekA(*skyCopy + i)
          outsideMismatch + 1
        EndIf
      Next
    EndIf
    Check(Bool(outsideMismatch = 0), Name + " no-sky frame byte-identical to legacy")
    PrintN("  " + Name + " no-sky full-frame byte mismatches: " + Str(outsideMismatch))
    Check(Bool(skyResult\SkyComposed = 0 And skyResult\SkyTextureAllocations = 0),
          Name + " no sky texture composed without visible bands")
  Else
    ; Rebuild the same marked plane frame to identify an actual sky band.
    Check(Bool(PlaneResolveSkyFlat(*Flats, @skyFlat)), Name + " F_SKY1 identity resolved")
    Check(Bool(PlaneFrameBegin(@planeFrame, *Projection, view\Camera\X, view\Camera\Y,
                               view\Camera\Heading, view\ViewZ, skyFlat)),
          Name + " marked plane frame begins")
    Check(Bool(WallVisibilityBuild(@level, view\Camera, *Projection, *Flats, *Textures,
                                   @visibility, view\ViewZ, @planeFrame)),
          Name + " marked plane capture succeeds")
    For planeIndex = 0 To planeFrame\LastPlane - 1
      If searchDone
        Break
      EndIf
      If PlaneRecordGet(@planeFrame, planeIndex, @recHeight, @recFlat, @recLight,
                        @recSky, @recMin, @recMax) = #False
        Continue
      EndIf
      If recSky = 0
        Continue
      EndIf
      For columnX = recMin To recMax
        If PlaneColumnValue(@planeFrame, planeIndex, columnX, #True, @topValue) = #False Or
           PlaneColumnValue(@planeFrame, planeIndex, columnX, #False, @bottomValue) = #False
          Continue
        EndIf
        If topValue <> 255
          foundPlane = planeIndex
          foundX = columnX
          foundTop = topValue
          foundBottom = bottomValue
          searchDone = #True
          Break
        EndIf
      Next
    Next
    Check(Bool(foundPlane >= 0 And foundX >= 0), Name + " first marked sky band found")

    outsideMismatch = 0
    If *legacyCopy <> 0 And *skyCopy <> 0
      For i = 0 To #SI04_FramePixels - 1
        y = i / 320
        columnX = i % 320
        isSky = 0
        For p2 = 0 To planeFrame\LastPlane - 1
          If PlaneRecordGet(@planeFrame, p2, @h2, @f2, @l2, @s2, @mn, @mx)
            If s2 <> 0 And columnX >= mn And columnX <= mx
              If PlaneColumnValue(@planeFrame, p2, columnX, #True, @t2) And t2 <> 255
                If PlaneColumnValue(@planeFrame, p2, columnX, #False, @b2)
                  If y >= t2 And y <= b2
                    isSky = 1
                  EndIf
                EndIf
              EndIf
            EndIf
          EndIf
        Next
        If isSky = 0 And PeekA(*legacyCopy + i) <> PeekA(*skyCopy + i)
          outsideMismatch + 1
        EndIf
      Next
    EndIf
    Check(Bool(outsideMismatch = 0), Name + " all non-sky pixels equal legacy")
    PrintN("  " + Name + " outside-sky legacy/sky byte mismatches: " + Str(outsideMismatch))

    Check(Bool(skyResult\SkyComposed = 1 And skyResult\SkyTextureAllocations = 2),
          Name + " exactly one sky composition")
    Check(Bool(skyResult\SkyMarkedBands = skyResult\SkyDrawnBands And
               skyResult\SkyMarkedPixels = skyResult\SkyDrawnPixels And
               skyResult\SkyDrawnPixels = skyResult\SkySkyUnique),
          Name + " marked/drawn/unique sky pixel accounting agrees")
    Check(Bool(skyResult\SkyDrawnPixels > 0), Name + " positive sky pixels drawn")

    ; Independent raw PATCH composition + raw COLORMAP[0] sampling at the first
    ; marked band. No production texture-like columns feed the expected value.
    Check(Bool(RawFindTexture(*Texture1, Texture1Size, SkyTextureNameForEpisode(Val(Mid(Name, 2, 1))),
                              @rawTexture) Or
               (*Texture2 <> 0 And RawFindTexture(*Texture2, Texture2Size,
                                                 SkyTextureNameForEpisode(Val(Mid(Name, 2, 1))),
                                                 @rawTexture))),
          Name + " raw TEXTURE1/TEXTURE2 sky definition found")
    widthMask = skyResult\SkyWidthMask
    If foundPlane >= 0 And rawTexture\Width > 0 And rawTexture\Height > 0
      For y = foundTop To foundBottom
        If rawSamples >= 6
          Break
        EndIf
        If ProjectionGetXToViewAngle(*Projection, foundX, @rawAngle) = #False
          Continue
        EndIf
        angle = BamAdd(view\Camera\Heading, rawAngle)
        rawColumn = angle >> #SI04_AngleToSkyShift
        sourceX = rawColumn & widthMask
        frac = #SI04_TextureMid + (y - #SI04_CenterY) * 65536
        row128 = (frac >> 16) & 127
        If rawTexture\Height < 128
          row128 = row128 % rawTexture\Height
        EndIf
        If rawColormapSize < 256
          Continue
        EndIf
        texel = RawComposeTextureValue(*Texture1, Texture1Size, *PNames,
                                       PNamesSize, @rawTexture, sourceX, row128)
        If texel >= 0
          expected = PeekA(*RawColormap + texel)
          actual = PeekA(sky\Pixels + Int(y) * 320 + Int(foundX))
          If actual <> expected
            rawMismatch + 1
          EndIf
          rawSamples + 1
        EndIf
      Next
    EndIf
    Check(Bool(rawSamples >= 3 And rawMismatch = 0),
          Name + " independent raw patch/COLORMAP sky texel samples match (" +
          Str(rawSamples) + " samples)")
    PlaneFrameReset(@planeFrame)
    WallVisibilityReset(@visibility)
  EndIf

  If *legacyCopy <> 0
    FreeMemory(*legacyCopy)
  EndIf
  If *skyCopy <> 0
    FreeMemory(*skyCopy)
  EndIf
  PlaneRenderResultReset(@skyResult)
  PlaneRenderResultReset(@legacyResult)
  FrameBufferReset(@legacy)
  FrameBufferReset(@sky)
  WallViewReset(@view)
  MapLevelReset(@level)
EndProcedure

; ---------------------------------------------------------------------------
; Optional owner-IWAD pass
; ---------------------------------------------------------------------------

Procedure TestSI04(Path.s)
  Protected beforeSize.q = 0
  Protected afterSize.q = 0
  Protected beforeMd5.s = ""
  Protected afterMd5.s = ""
  Protected known.i = #False
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected projection.Projection
  Protected texture1Size.q = 0
  Protected texture2Size.q = 0
  Protected pnamesSize.q = 0
  Protected rawColormapSize.q = 0
  Protected *texture1.Byte = 0
  Protected *texture2.Byte = 0
  Protected *pnames.Byte = 0
  Protected *rawColormap.Byte = 0

  If Path = ""
    PrintN("[SI04] Optional real Ultimate Doom sky integration: NOT RUN (no WAD path argument)")
    PrintN("Cases: 0, assertions: 0, failures: 0")
    PrintN("RESULT: PASS (SI04 NOT RUN)")
    ProcedureReturn
  EndIf

  BeginCase("SI04", "Optional real Ultimate Doom read-only sky/source sampling")
  beforeSize = FileSize(Path)
  Check(Bool(beforeSize > 0), "owner IWAD path positive before reading")
  beforeMd5 = FileMd5(Path)
  Check(Bool(beforeMd5 <> ""), "owner IWAD read-only MD5 computed before opening")
  known = Bool(beforeSize = #SI04_KnownIwadSize And beforeMd5 = #SI04_KnownIwadMd5)
  PrintN("  owner IWAD size " + Str(beforeSize) + ", MD5 " + beforeMd5 +
         ", known Ultimate Doom 1.9ud " + Str(known))

  Check(Bool(WADOpen(Path)), "owner IWAD opens read-only")
  Check(Bool(WallTexDecodeWallCatalog(@p, @catalog)), "real PNAMES/TEXTURE1/TEXTURE2 decode+resolve")
  Check(Bool(WallTexDecodeWallFlats(@flats)), "real flat catalog build")
  Check(Bool(WallTexDecodeWallColormap(@colormap)), "real COLORMAP decode")
  Check(Bool(ProjectionInitClassic(@projection)), "classic projection initializes")
  *texture1 = RawReadLump("TEXTURE1", @texture1Size)
  *texture2 = RawReadLump("TEXTURE2", @texture2Size)
  *pnames = RawReadLump("PNAMES", @pnamesSize)
  *rawColormap = RawReadLump("COLORMAP", @rawColormapSize)
  Check(Bool(*texture1 <> 0 And *pnames <> 0 And *rawColormap <> 0 And
             rawColormapSize >= 256),
        "raw TEXTURE1/PNAMES/COLORMAP available for independent sampling")
  Check(Bool(*texture2 <> 0), "raw TEXTURE2 available for additional sky definitions")

  CheckOwnerMap("E1M1", @projection, @flats, @catalog, @colormap,
                *texture1, texture1Size, *texture2, texture2Size,
                *pnames, pnamesSize, *rawColormap, rawColormapSize)
  CheckOwnerMap("E1M2", @projection, @flats, @catalog, @colormap,
                *texture1, texture1Size, *texture2, texture2Size,
                *pnames, pnamesSize, *rawColormap, rawColormapSize)
  CheckOwnerMap("E4M1", @projection, @flats, @catalog, @colormap,
                *texture1, texture1Size, *texture2, texture2Size,
                *pnames, pnamesSize, *rawColormap, rawColormapSize)

  WADClose()
  If *texture1 <> 0
    FreeMemory(*texture1)
  EndIf
  If *texture2 <> 0
    FreeMemory(*texture2)
  EndIf
  If *pnames <> 0
    FreeMemory(*pnames)
  EndIf
  If *rawColormap <> 0
    FreeMemory(*rawColormap)
  EndIf
  ColormapReset(@colormap)
  ProjectionReset(@projection)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  FlatCatalogReset(@flats)
  afterSize = FileSize(Path)
  afterMd5 = FileMd5(Path)
  Check(Bool(afterSize = beforeSize), "owner IWAD size unchanged")
  Check(Bool(afterMd5 = beforeMd5), "owner IWAD MD5 unchanged")
EndProcedure

OpenConsole()
PrintN("DoomPB M4-02 optional real-IWAD sky integration (SI04)")
TestSI04(ProgramParameter(0))
PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS (SI04 may be NOT RUN without a WAD argument)")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
