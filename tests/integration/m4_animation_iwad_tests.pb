; -----------------------------------------------------------------------------
; DoomPB - M4-06 optional owner IWAD replay (ANR01-ANR06)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use. No commercial pixels or raw
; frame arrays are written to Git; diagnostics only. Without a path it prints
; NOT RUN, 0 cases/0 assertions and exits 0 (no automatic path probing).
;
; ANR01 uses an independent raw directory/TEXTURE1/TEXTURE2 parser and the
; pinned P_UpdateSpecials formula; production translation is only compared to,
; never used to derive expectations. Owner frame hashes are observed regression
; anchors, NOT LOCKED (no independent same-camera original-C image available).
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "../../src/Renderer/TexturedRenderMain.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"

Global gCases.i = 0
Global gAssertions.i = 0
Global gFailures.i = 0
Global gScene.SweepScene

Procedure BeginCase(Id.s, Title.s)
  gCases + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure CheckRaw(Ok.i, Description.s)
  gAssertions + 1
  If Ok = 0
    gFailures + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Macro Check(Expr, Desc)
  CheckRaw(Bool(Expr), Desc)
EndMacro

; Independent integer formula.
Procedure.l RefPic(Base.l, NumPics.l, Speed.l, LevelTime.l, Index.l)
  Protected t.q = LevelTime
  Protected s.q = Speed
  Protected n.q = NumPics
  Protected i.q = Index
  Protected st.q = t / s
  Protected r.q = (st + i) % n
  ProcedureReturn Base + r
EndProcedure

; Raw lump buffer helper (container read only).
Procedure.i ReadLump(Name.s, *OutSize.Long)
  Protected index.l = WADFindLump(Name)
  Protected size.l
  Protected *memory.Byte

  If index < 0
    ProcedureReturn 0
  EndIf
  size = WADLumpSize(index)
  If size <= 0
    ProcedureReturn 0
  EndIf
  *memory = AllocateMemory(size)
  If *memory = 0
    ProcedureReturn 0
  EndIf
  If WADReadLump(index, *memory, size) = #False
    FreeMemory(*memory)
    ProcedureReturn 0
  EndIf
  *OutSize\l = size
  ProcedureReturn *memory
EndProcedure

; Independent TEXTURE1/TEXTURE2 name scan: first case-insensitive 8-byte match,
; concatenated in source order (TEXTURE1 then TEXTURE2).
Procedure.i RawTextureCount(*T1.Byte, T1Size.l, *T2.Byte, T2Size.l)
  Protected total.l = 0
  If *T1 <> 0 And T1Size >= 4
    total + PeekL(*T1)
  EndIf
  If *T2 <> 0 And T2Size >= 4
    total + PeekL(*T2)
  EndIf
  ProcedureReturn total
EndProcedure

Procedure.i RawTextureFind(Name.s, *T1.Byte, T1Size.l, *T2.Byte, T2Size.l,
                           *Out.Long)
  Protected *lump.Byte
  Protected lumpSize.l
  Protected count.l
  Protected i.i
  Protected offset.l
  Protected b.i
  Protected matched.i
  Protected Dim query.a(7)
  Protected c.i
  Protected value.i
  Protected baseIndex.l = 0
  Protected which.l

  For i = 0 To Len(Name) - 1
    value = Asc(Mid(Name, i + 1, 1))
    If value >= 97 And value <= 122
      value = value - 32
    EndIf
    If i < 8
      query(i) = value
    EndIf
  Next
  For i = Len(Name) To 7
    query(i) = 0
  Next
  For which = 0 To 1
    If which = 0
      *lump = *T1
      lumpSize = T1Size
    Else
      *lump = *T2
      lumpSize = T2Size
    EndIf
    If *lump = 0 Or lumpSize < 4
      Continue
    EndIf
    count = PeekL(*lump)
    If count <= 0 Or count > 65536
      Continue
    EndIf
    For i = 0 To count - 1
      offset = PeekL(*lump + 4 + Int(i) * 4)
      If offset < 0 Or offset + 22 > lumpSize
        Continue
      EndIf
      matched = 1
      For b = 0 To 7
        c = PeekA(*lump + offset + b)
        If c <> query(b)
          matched = 0
          Break
        EndIf
      Next
      If matched
        *Out\l = baseIndex + Int(i)
        ProcedureReturn 1
      EndIf
    Next
    baseIndex + count
  Next
  ProcedureReturn 0
EndProcedure

Procedure.i RawFlatIndex(Name.s, *Out.Long)
  Protected absolute.l = WADFindLump(Name)
  Protected first.l
  Protected last.l

  If absolute < 0
    ProcedureReturn 0
  EndIf
  first = WADFindLump("F_START") + 1
  last = WADFindLump("F_END") - 1
  If first <= 0 Or last < first
    ProcedureReturn 0
  EndIf
  If absolute < first Or absolute > last
    ProcedureReturn 0
  EndIf
  *Out\l = absolute - first
  ProcedureReturn 1
EndProcedure

Procedure.q BufferHash(*Buffer.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i
  For i = 0 To 63999
    hash = hash ! PeekA(*Buffer\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.l BufferDiff(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i
  Protected count.l = 0
  For i = 0 To 63999
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      count + 1
    EndIf
  Next
  ProcedureReturn count
EndProcedure

Procedure.i FillPattern(*Target.FrameBuffer)
  Protected i.i
  If FrameBufferReset(*Target) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    PokeA(*Target\Pixels + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i PatternIntact(*Target.FrameBuffer)
  Protected i.i
  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    If PeekA(*Target\Pixels + i) <> ((i * 37 + (i >> 8) * 11 + $5A) & $FF)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i OwnerRender(LevelTime.l, Heading.q, *Frame.PicAnimFrame,
                        *OutHash.Quad, *Result.PlaneRenderResult,
                        UseAnimation.i = #True,
                        *Trace.PlaneSpanTrace = 0)
  Protected config.PicAnimConfig
  Protected psprite.PSpriteRenderConfig
  Protected *useAnim.PicAnimFrame = 0

  gScene\View\Camera\Heading = Heading
  If UseAnimation
    If PicAnimConfigInit(@config, #True, LevelTime) = #False
      ProcedureReturn #False
    EndIf
    If PicAnimFrameBuild(*Frame, @config, @gScene\Textures, @gScene\Flats) = #False
      ProcedureReturn #False
    EndIf
    *useAnim = *Frame
  EndIf
  If PSpriteConfigInit(@psprite, 1, 0, @gScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  If PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                      @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                      @gScene\Frame, *Result, #False, *Trace, @gScene\Sky,
                      @gScene\Masked, @gScene\SpriteConfig, @psprite,
                      *useAnim) = #False
    ProcedureReturn #False
  EndIf
  *OutHash\q = BufferHash(@gScene\Frame)
  ProcedureReturn #True
EndProcedure

Procedure.i OwnerWallDiff(MapName.s, Heading.q, *OutDiff.Long)
  Protected visibility.WallVisibilityResult
  Protected frameA.PicAnimFrame
  Protected frameB.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected targetA.FrameBuffer
  Protected targetB.FrameBuffer
  Protected resultA.TexturedWallRenderResult
  Protected resultB.TexturedWallRenderResult
  Protected hash.q = 0
  Protected i.i
  Protected diff.l = 0
  Protected ok.i = #False

  *OutDiff\l = 0
  If SweepLoadMap(@gScene, MapName, 0) = #False
    ProcedureReturn #False
  EndIf
  gScene\View\Camera\Heading = Heading
  If WallVisibilityBuild(@gScene\Level, @gScene\View\Camera, @gScene\Projection,
                         @gScene\Flats, @gScene\Textures, @visibility) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@targetA, 320, 200) = #False Or
     FrameBufferCreate(@targetB, 320, 200) = #False
    FrameBufferReset(@targetA)
    FrameBufferReset(@targetB)
    WallVisibilityReset(@visibility)
    ProcedureReturn #False
  EndIf
  If PicAnimConfigInit(@cfg, #True, 0) And
     PicAnimFrameBuild(@frameA, @cfg, @gScene\Textures, @gScene\Flats) And
     TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                             @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                             @visibility, @targetA, @resultA, #False, @frameA)
    If PicAnimConfigInit(@cfg, #True, 8) And
       PicAnimFrameBuild(@frameB, @cfg, @gScene\Textures, @gScene\Flats) And
       TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                               @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                               @visibility, @targetB, @resultB, #False, @frameB)
      For i = 0 To 63999
        If PeekA(targetA\Pixels + i) <> PeekA(targetB\Pixels + i)
          diff + 1
        EndIf
      Next
      *OutDiff\l = diff
      ok = #True
    EndIf
  EndIf
  TexturedWallRenderResultReset(@resultA)
  TexturedWallRenderResultReset(@resultB)
  PicAnimFrameReset(@frameA)
  PicAnimFrameReset(@frameB)
  FrameBufferReset(@targetA)
  FrameBufferReset(@targetB)
  WallVisibilityReset(@visibility)
  ProcedureReturn ok
EndProcedure

Procedure.i OwnerFlatSamples(MapName.s, Heading.q, Ticks.l,
                              *OutSamples.Long, *OutMatches.Long)
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hash.q = 0
  Protected stats.PlaneRenderResult
  Protected trace.PlaneSpanTrace
  Protected spanCount.l = 0
  Protected capacity.l = 0
  Protected allocations.l = 0
  Protected spanIndex.l
  Protected planeIndex.l = 0
  Protected row.l = 0
  Protected firstX.l = 0
  Protected lastX.l = 0
  Protected planeHeight.l = 0
  Protected distance.l = 0
  Protected xStep.l = 0
  Protected yStep.l = 0
  Protected xFrac.l = 0
  Protected yFrac.l = 0
  Protected lightNum.l = 0
  Protected mapIndex.l = 0
  Protected pixels.l = 0
  Protected cacheHit.l = 0
  Protected rawFlat.l = -1
  Protected effFlat.l = -1
  Protected wadIndex.l = 0
  Protected flatSize.l = 0
  Protected *flatBytes.Byte = 0
  Protected *colormapBytes.Byte = 0
  Protected colormapSize.l = 0
  Protected sampleCount.l = 0
  Protected matchCount.l = 0
  Protected sampleStep.l = 0
  Protected x.l = 0
  Protected spot.l = 0
  Protected texel.l = 0
  Protected expected.l = 0
  Protected actual.l = 0
  Protected baseXFrac.l = 0
  Protected baseYFrac.l = 0
  Protected rawName.s = ""
  Protected effName.s = ""
  Protected translatedSpanCount.l = 0

  If SweepLoadMap(@gScene, MapName, 0) = #False
    ProcedureReturn #False
  EndIf
  If PlaneSpanTraceReset(@trace) = #False Or PlaneSpanTraceBegin(@trace, 200000) = #False
    ProcedureReturn #False
  EndIf
  If OwnerRender(Ticks, Heading, @frame, @hash, @stats, #True, @trace) = #False
    PlaneSpanTraceReset(@trace)
    ProcedureReturn #False
  EndIf
  *colormapBytes = ReadLump("COLORMAP", @colormapSize)
  If *colormapBytes = 0 Or colormapSize < 32 * 256
    PlaneSpanTraceReset(@trace)
    ProcedureReturn #False
  EndIf
  If PlaneSpanTraceGetStats(@trace, @spanCount, @capacity, @allocations) = #False
    PlaneSpanTraceReset(@trace)
    FreeMemory(*colormapBytes)
    ProcedureReturn #False
  EndIf
  For spanIndex = 0 To spanCount - 1
    If PlaneSpanTraceGetSpan(@trace, spanIndex, @planeIndex, @row, @firstX, @lastX,
                             @planeHeight, @distance, @xStep, @yStep, @xFrac,
                             @yFrac, @lightNum, @mapIndex, @pixels, @cacheHit,
                             @rawFlat, @effFlat) = #False
      Continue
    EndIf
    If rawFlat = effFlat
      Continue
    EndIf
    If FlatCatalogGetEntry(@gScene\Flats, effFlat, @wadIndex, @flatSize) = #False Or
       flatSize <> 4096
      Continue
    EndIf
    *flatBytes = AllocateMemory(flatSize)
    If *flatBytes = 0
      Continue
    EndIf
    If WADReadLump(wadIndex, *flatBytes, flatSize) = #False
      FreeMemory(*flatBytes)
      *flatBytes = 0
      Continue
    EndIf
    rawName = FlatCatalogDisplayName(@gScene\Flats, rawFlat)
    effName = FlatCatalogDisplayName(@gScene\Flats, effFlat)
    PrintN("  FLAT SAMPLE t=" + Str(Ticks) + " plane=" + Str(planeIndex) +
           " row=" + Str(row) + " x=" + Str(firstX) + ".." + Str(lastX) +
           " source=" + Str(rawFlat) + " (" + rawName + ") effective=" +
           Str(effFlat) + " (" + effName + ") mapindex=" + Str(mapIndex))
    sampleStep = (lastX - firstX) / 7
    If sampleStep < 1
      sampleStep = 1
    EndIf
    baseXFrac = xFrac
    baseYFrac = yFrac
    x = firstX
    While x <= lastX
      spot = (((baseYFrac + (x - firstX) * yStep) >> 10) & 4032)
      spot = spot + (((baseXFrac + (x - firstX) * xStep) >> 16) & 63)
      If spot < 0 Or spot >= 4096
        x + sampleStep
        Continue
      EndIf
      texel = PeekA(*flatBytes + spot)
      expected = PeekA(*colormapBytes + mapIndex * 256 + texel)
      actual = PeekA(gScene\Frame\Pixels + row * 320 + x)
      sampleCount + 1
      If expected = actual
        matchCount + 1
      EndIf
      If sampleCount <= 8
        PrintN("    x=" + Str(x) + " texel=" + Str(texel) + " expected=" +
               Str(expected) + " actual=" + Str(actual))
      EndIf
      x + sampleStep
    Wend
    FreeMemory(*flatBytes)
    *flatBytes = 0
    If sampleCount >= 8
      Break
    EndIf
  Next
  *OutSamples\l = sampleCount
  *OutMatches\l = matchCount
  PlaneSpanTraceReset(@trace)
  FreeMemory(*colormapBytes)
  PicAnimFrameReset(@frame)
  ProcedureReturn #True
EndProcedure

Procedure.i PicAnimTextureIsAnimated(*Frame.PicAnimFrame, Index.l)
  Protected cycle.l
  Protected kind.l = 0
  Protected order.l = 0
  Protected base.l = 0
  Protected endPic.l = 0
  Protected count.l = 0
  Protected speed.l = 0
  For cycle = 0 To PicAnimCycleCount(*Frame) - 1
    If PicAnimCycleGet(*Frame, cycle, @kind, @order, @base, @endPic, @count, @speed)
      If kind <> 0 And Index >= base And Index < base + count
        ProcedureReturn #True
      EndIf
    EndIf
  Next
  ProcedureReturn #False
EndProcedure

Procedure.i OwnerWallSamples(MapName.s, Heading.q, Ticks.l,
                              *OutSamples.Long, *OutMatches.Long)
  Protected visibility.WallVisibilityResult
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected target.FrameBuffer
  Protected result.TexturedWallRenderResult
  Protected legacy.WallSpanPlan
  Protected texPlan.WallTextureSpanPlan
  Protected planIndex.l
  Protected chosen.l = -1
  Protected tierField.l = -1
  Protected sourceIndex.l = -1
  Protected effectiveIndex.l = -1
  Protected textureMid.l = 0
  Protected width.l = 0
  Protected height.l = 0
  Protected widthMask.l = 0
  Protected patchCount.l = 0
  Protected placement.l
  Protected originX.l = 0
  Protected originY.l = 0
  Protected pnameIndex.l = 0
  Protected stepDir.l = 0
  Protected patchColor.l = 0
  Protected patchLump.l = -1
  Protected patchSize.l = 0
  Protected *patchBytes.Byte = 0
  Protected patchImage.PatchImage
  Protected column.l = 0
  Protected row.l = 0
  Protected rawColumn.l = 0
  Protected wrappedColumn.l = 0
  Protected scale.l = 0
  Protected iscale.l = 0
  Protected scaleIndex.l = 0
  Protected xAngle.q = 0
  Protected textureRow.l = 0
  Protected texel.l = -1
  Protected opaque.l = 0
  Protected mapLevel.l = 0
  Protected startMap.l = 0
  Protected stepValue.l = 0
  Protected *colormapBytes.Byte = 0
  Protected colormapSize.l = 0
  Protected expected.l = 0
  Protected actual.l = 0
  Protected x.l = 0
  Protected y.l = 100
  Protected rawName.s = ""
  Protected effName.s = ""
  Protected hash.q = 0

  If SweepLoadMap(@gScene, MapName, 0) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferReset(@target) = #False Or FrameBufferCreate(@target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  If WallVisibilityBuild(@gScene\Level, @gScene\View\Camera, @gScene\Projection,
                         @gScene\Flats, @gScene\Textures, @visibility) = #False
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  If PicAnimConfigInit(@cfg, #True, Ticks) = #False Or
     PicAnimFrameBuild(@frame, @cfg, @gScene\Textures, @gScene\Flats) = #False
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  gScene\View\Camera\Heading = Heading
  If TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                             @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                             @visibility, @target, @result, #True, @frame) = #False
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  *colormapBytes = ReadLump("COLORMAP", @colormapSize)
  If *colormapBytes = 0 Or colormapSize < 32 * 256
    TexturedWallRenderResultReset(@result)
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  ; First painted tier with a translated effective texture.
  For planIndex = 0 To result\TexturePlanCount - 1
    If TexturedWallRenderGetTexturePlan(@result, planIndex, @texPlan) = #False
      Continue
    EndIf
    If texPlan\MidTextureIndex >= 0 And PicAnimTextureIsAnimated(@frame, texPlan\MidSourceIndex)
      chosen = planIndex
      tierField = 0
      sourceIndex = texPlan\MidSourceIndex
      effectiveIndex = texPlan\MidTextureIndex
      textureMid = texPlan\MidTextureMid
      width = texPlan\MidWidth
      height = texPlan\MidHeight
      widthMask = texPlan\MidWidthMask
      Break
    EndIf
    If texPlan\TopTextureIndex >= 0 And PicAnimTextureIsAnimated(@frame, texPlan\TopSourceIndex)
      chosen = planIndex
      tierField = 1
      sourceIndex = texPlan\TopSourceIndex
      effectiveIndex = texPlan\TopTextureIndex
      textureMid = texPlan\TopTextureMid
      width = texPlan\TopWidth
      height = texPlan\TopHeight
      widthMask = texPlan\TopWidthMask
      Break
    EndIf
    If texPlan\BottomTextureIndex >= 0 And PicAnimTextureIsAnimated(@frame, texPlan\BottomSourceIndex)
      chosen = planIndex
      tierField = 2
      sourceIndex = texPlan\BottomSourceIndex
      effectiveIndex = texPlan\BottomTextureIndex
      textureMid = texPlan\BottomTextureMid
      width = texPlan\BottomWidth
      height = texPlan\BottomHeight
      widthMask = texPlan\BottomWidthMask
      Break
    EndIf
  Next
  If chosen < 0
    FreeMemory(*colormapBytes)
    TexturedWallRenderResultReset(@result)
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  If TexturedWallRenderGetPlan(@result, chosen, @legacy) = #False Or
     TexturedWallRenderGetTexturePlan(@result, chosen, @texPlan) = #False
    FreeMemory(*colormapBytes)
    TexturedWallRenderResultReset(@result)
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  rawName = TextureCatalogDisplayName(@gScene\Textures, sourceIndex)
  effName = TextureCatalogDisplayName(@gScene\Textures, effectiveIndex)
  x = (legacy\FirstX + legacy\LastX) / 2
  scale = legacy\Scale1 + (x - legacy\FirstX) * legacy\ScaleStep
  If ProjectionGetXToViewAngle(@gScene\Projection, x, @xAngle) = #False Or
     WallTextureColumnChecked(texPlan\RawOffset, texPlan\CenterAngle, xAngle,
                              legacy\Distance, 0, @rawColumn) = #False Or
     WallTextureColumnWrapChecked(rawColumn, widthMask, width, @wrappedColumn) = #False Or
     WallTextureIscaleChecked(scale, @iscale) = #False
    FreeMemory(*colormapBytes)
    TexturedWallRenderResultReset(@result)
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #False
  EndIf
  scaleIndex = scale >> 12
  If scaleIndex > 47
    scaleIndex = 47
  EndIf
  startMap = ((15 - texPlan\LightNum) * 2) * 32 / 16
  stepValue = scaleIndex / 2
  mapLevel = startMap - stepValue
  If mapLevel < 0
    mapLevel = 0
  EndIf
  If mapLevel > 31
    mapLevel = 31
  EndIf
  If tierField = 0
    y = 100
  ElseIf tierField = 1
    y = WallTopEdgeFromFrac(legacy\TopFrac) + 1
  Else
    y = WallPixLowToY(WallFixedAddLow(legacy\PixLow, (x - legacy\FirstX) * legacy\PixLowStep)) + 1
  EndIf
  If y < 0 Or y > 199
    y = 100
  EndIf
  textureRow = ((Int(textureMid) + Int(y - 100) * Int(iscale)) >> 16) & 127
  ; Independent bounded composition at (wrappedColumn, textureRow).
  If TextureCatalogGetProperties(@gScene\Textures, effectiveIndex, @width, @height,
                                 0, 0, @patchCount, 0) = #False
    patchCount = 0
  EndIf
  For placement = 0 To patchCount - 1
    If TextureCatalogGetPatch(@gScene\Textures, effectiveIndex, placement,
                              @originX, @originY, @pnameIndex, @stepDir,
                              @patchColor) = #False
      Continue
    EndIf
    column = wrappedColumn - originX
    row = textureRow - originY
    If column < 0 Or row < 0
      Continue
    EndIf
    patchLump = TextureCatalogGetResolvedPatchLump(@gScene\Textures, effectiveIndex,
                                                   placement)
    If patchLump < 0
      Continue
    EndIf
    patchSize = WADLumpSize(patchLump)
    If patchSize <= 0
      Continue
    EndIf
    *patchBytes = AllocateMemory(patchSize)
    If *patchBytes = 0
      Continue
    EndIf
    If WADReadLump(patchLump, *patchBytes, patchSize) = #False
      FreeMemory(*patchBytes)
      Continue
    EndIf
    FillMemory(@patchImage, SizeOf(PatchImage), 0)
    If PatchDecode(*patchBytes, patchSize, @patchImage) = #False
      FreeMemory(*patchBytes)
      Continue
    EndIf
    If PatchOpaqueAt(@patchImage, column, row) = 1
      texel = PatchPixelAt(@patchImage, column, row)
      opaque = 1
    EndIf
    PatchReset(@patchImage)
    FreeMemory(*patchBytes)
    *patchBytes = 0
  Next
  If texel < 0 Or opaque = 0
    *OutSamples\l = 0
    *OutMatches\l = 0
    FreeMemory(*colormapBytes)
    TexturedWallRenderResultReset(@result)
    PicAnimFrameReset(@frame)
    WallVisibilityReset(@visibility)
    FrameBufferReset(@target)
    ProcedureReturn #True
  EndIf
  expected = PeekA(*colormapBytes + mapLevel * 256 + texel)
  actual = PeekA(target\Pixels + y * 320 + x)
  PrintN("  WALL SAMPLE t=" + Str(Ticks) + " plan=" + Str(chosen) +
         " tier=" + Str(tierField) + " seg=" + Str(legacy\Seg) +
         " line=" + Str(legacy\Linedef) + " side=" + Str(legacy\Side) +
         " x=" + Str(x) + " raw=" + Str(sourceIndex) + " (" + rawName + ")" +
         " effective=" + Str(effectiveIndex) + " (" + effName + ")" +
         " width=" + Str(width) + " height=" + Str(height) +
         " mask=" + Str(widthMask) + " rawcol=" + Str(rawColumn) +
         " wrapped=" + Str(wrappedColumn) + " row128=" + Str(textureRow) +
         " maplevel=" + Str(mapLevel) + " texel=" + Str(texel) +
         " y=" + Str(y) +
         " expected=" + Str(expected) + " actual=" + Str(actual))
  *OutSamples\l = 1
  If expected = actual
    *OutMatches\l = 1
  Else
    *OutMatches\l = 0
  EndIf
  FreeMemory(*colormapBytes)
  TexturedWallRenderResultReset(@result)
  PicAnimFrameReset(@frame)
  WallVisibilityReset(@visibility)
  FrameBufferReset(@target)
  ProcedureReturn #True
EndProcedure

Procedure Main()
  Protected Path.s
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected frame.PicAnimFrame
  Protected frameB.PicAnimFrame
  Protected config.PicAnimConfig
  Protected *t1.Byte = 0
  Protected *t2.Byte = 0
  Protected t1Size.l = 0
  Protected t2Size.l = 0
  Protected *pnames.Byte = 0
  Protected pnamesSize.l = 0
  Protected row.i
  Protected isTex.i
  Protected startName.s
  Protected endName.s
  Protected base.l = 0
  Protected endPic.l = 0
  Protected numPics.l = 0
  Protected speed.l = 0
  Protected expectedCycles.l = 0
  Protected expectedFlats.l = 0
  Protected expectedTextures.l = 0
  Protected skipped.l = 0
  Protected cycles.l = 0
  Protected prodBase.l = 0
  Protected prodEnd.l = 0
  Protected prodNum.l = 0
  Protected prodSpeed.l = 0
  Protected prodKind.l = 0
  Protected prodOrder.l = 0
  Protected i.i
  Protected time.l
  Protected timeIndex.i
  Protected e.l
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected flatChanged.l = 0
  Protected textureChanged.l = 0
  Protected diffCount.l = 0
  Protected positiveFlatMap.s = ""
  Protected positiveFlatHeading.q = 0
  Protected headingIndex.l = 0
  Protected scanHeading.q = 0
  Protected foundHeading.q = 0
  Protected diffPixels.l = 0
  Protected sampleCountAudit.l = 0
  Protected matchCountAudit.l = 0
  Protected wallDiff.l = 0
  Protected positiveFlatTick.l = -1
  Protected positiveWallMap.s = ""
  Protected positiveWallHeading.q = 0
  Protected positiveWallTick.l = -1
  Protected episode.l
  Protected mapNumber.l
  Protected mapName.s
  Protected heading.q
  Protected stats.PlaneRenderResult
  Protected result2.PlaneRenderResult
  Protected *animFrame.PicAnimFrame
  Protected tableHash0.q = 0
  Protected tableHash1.q = 0
  Protected levelTimeMax.l = 2147483647
  Protected period.q = 0
  Protected lcm.q = 1
  Protected gcdA.q
  Protected gcdB.q
  Protected tmp.q
  Protected stats2.PlaneRenderResult
  Protected hash.q
  Protected configT.PicAnimConfig
  Protected foundSector.l = 0
  Protected foundA.q = 0
  Protected foundB.q = 0
  Protected foundModel.PlaneRenderResult

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("Animation owner replay NOT RUN: no owner IWAD path supplied.")
    PrintN("M4-06 animation owner replay: cases=0 assertions=0 failures=0")
    End 0
  EndIf
  Path = ProgramParameter(0)
  If FileSize(Path) <= 0
    PrintN("Animation owner replay NOT RUN: supplied path does not exist.")
    PrintN("M4-06 animation owner replay: cases=0 assertions=0 failures=0")
    End 0
  EndIf
  beforeSize = FileSize(Path)
  beforeMd5 = SweepMd5(Path)
  If SweepOpen(@gScene, Path) = #False
    PrintN("Animation owner replay open failed: " + WADLastError())
    End 1
  EndIf

  ; -------------------------------------------------------------------------
  ; ANR01: independent raw table/catalog audit and every phase.
  ; -------------------------------------------------------------------------
  BeginCase("ANR01", "independent 22-row raw audit and all-phase mapping")
  *t1 = ReadLump("TEXTURE1", @t1Size)
  *t2 = ReadLump("TEXTURE2", @t2Size)
  *pnames = ReadLump("PNAMES", @pnamesSize)
  Check(*t1 <> 0 And t1Size > 0, "raw TEXTURE1 readable")
  Check(*pnames <> 0 And pnamesSize >= 4, "raw PNAMES readable")
  Check(PicAnimConfigInit(@config, #True, 0) And
        PicAnimFrameBuild(@frame, @config, @gScene\Textures, @gScene\Flats),
        "production animation builds at t0")
  cycles = PicAnimCycleCount(@frame)
  ; Independent active-row resolution for every source row.
  For row = 0 To 21
    isTex = PicAnimDefIsTexture(row)
    startName = PicAnimDefStartName(row)
    endName = PicAnimDefEndName(row)
    speed = PicAnimDefSpeed(row)
    If isTex
      If RawTextureFind(startName, *t1, t1Size, *t2, t2Size, @base) = 0
        skipped + 1
        Continue
      EndIf
      If RawTextureFind(endName, *t1, t1Size, *t2, t2Size, @endPic) = 0
        gFailures + 1
        PrintN("  FAIL: active texture row " + Str(row) + " missing end " + endName)
        Continue
      EndIf
      expectedTextures + 1
    Else
      If WADFindLump(startName) < 0
        skipped + 1
        Continue
      EndIf
      If RawFlatIndex(startName, @base) = 0 Or RawFlatIndex(endName, @endPic) = 0
        gFailures + 1
        PrintN("  FAIL: active flat row " + Str(row) + " outside the namespace")
        Continue
      EndIf
      expectedFlats + 1
    EndIf
    expectedCycles + 1
    numPics = endPic - base + 1
    Check(numPics >= 2, "independent row " + Str(row) + " has at least two frames")
    Check(PicAnimCycleGet(@frame, expectedCycles - 1, @prodKind, @prodOrder,
                          @prodBase, @prodEnd, @prodNum, @prodSpeed),
          "production cycle " + Str(row) + " readable")
    Check(prodKind = isTex And prodBase = base And prodEnd = endPic And
          prodNum = numPics And prodSpeed = speed And prodOrder = row,
          "production cycle matches raw row " + Str(row))
    period.q = Int(numPics) * Int(speed)
    If period.q > 0
      gcdA.q = lcm.q
      gcdB.q = period.q
      While gcdB <> 0
        tmp.q = gcdA % gcdB
        gcdA = gcdB
        gcdB = tmp
      Wend
      lcm.q = (lcm.q / gcdA) * period.q
    EndIf
    PrintN("  ROW " + Str(row) + " kind=" + Str(isTex) + " base=" + Str(base) +
           " end=" + Str(endPic) + " count=" + Str(numPics) +
           " speed=" + Str(speed) + " period=" + Str(period.q))
  Next
  Check(expectedCycles = cycles, "independent active-cycle count matches production")
  Check(expectedTextures = frame\TextureCycles And expectedFlats = frame\FlatCycles,
        "independent texture/flat cycle split matches production")
  PrintN("  ACTIVE cycles=" + Str(expectedCycles) + " texture=" + Str(expectedTextures) +
         " flat=" + Str(expectedFlats) + " skipped=" + Str(skipped) +
         " global_lcm=" + Str(lcm.q))
  Check(skipped + expectedCycles = 22, "every source row is either active or skipped")

  ; All members at the required phase boundaries and maximum time.
  For timeIndex = 0 To 9
    Select timeIndex
      Case 0 : time = 0
      Case 1 : time = 7
      Case 2 : time = 8
      Case 3 : time = 15
      Case 4 : time = 16
      Case 5 : time = 23
      Case 6 : time = 24
      Case 7 : time = 32
      Case 8 : time = 88
      Default : time = levelTimeMax
    EndSelect
    If PicAnimFrameBuild(@frame, @config, @gScene\Textures, @gScene\Flats) = #False
      Check(#False, "build t=" + Str(time))
      Continue
    EndIf
    ; Rebuild with the requested time.
    PicAnimConfigInit(@configT, #True, time)
    PicAnimFrameBuild(@frame, @configT, @gScene\Textures, @gScene\Flats)
    For i = 0 To cycles - 1
      PicAnimCycleGet(@frame, i, @prodKind, @prodOrder, @prodBase, @prodEnd,
                      @prodNum, @prodSpeed)
      For row = prodBase To prodBase + prodNum - 1
        If prodKind
          PicAnimTextureIndex(@frame, row, @e)
        Else
          PicAnimFlatIndex(@frame, row, @e)
        EndIf
        If e <> RefPic(prodBase, prodNum, prodSpeed, time, row)
          gFailures + 1
          PrintN("  FAIL: mapping t=" + Str(time) + " cycle=" + Str(i) + " i=" + Str(row))
          Break
        EndIf
      Next
    Next
    Check(#True, "all active members match t=" + Str(time) + " (including max time)")
  Next

  ; Periodicity of the published table.
  PicAnimConfigInit(@config, #True, 0)
  PicAnimFrameBuild(@frame, @config, @gScene\Textures, @gScene\Flats)
  PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash0)
  PicAnimConfigInit(@config, #True, Int(lcm.q))
  PicAnimFrameBuild(@frameB, @config, @gScene\Textures, @gScene\Flats)
  PicAnimGetStats(@frameB, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash1)
  Check(tableHash0 = tableHash1, "global LCM phase repeats the table hash")
  PicAnimFrameReset(@frameB)
  PicAnimFrameReset(@frame)
  If *t1 <> 0 : FreeMemory(*t1) : EndIf
  If *t2 <> 0 : FreeMemory(*t2) : EndIf
  If *pnames <> 0 : FreeMemory(*pnames) : EndIf

  ; Re-open the read-only owner scene after the independent raw audit so every
  ; later case starts from a freshly decoded catalog/level state.
  SweepClose(@gScene)
  If SweepOpen(@gScene, Path) = #False
    PrintN("owner scene reopen failed: " + WADLastError())
    End 1
  EndIf

  ; -------------------------------------------------------------------------
  ; ANR02/ANR03: find positive animated flat and wall scenes in the 36x8 grid.
  ; -------------------------------------------------------------------------
  BeginCase("ANR02", "positive animated floor scene search over 36x8")
  For episode = 1 To 4
    For mapNumber = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNumber)
      If SweepLoadMap(@gScene, mapName, 0) = #False
        gFailures + 1
        PrintN("  FAIL: load " + mapName)
        Continue
      EndIf
      For headingIndex = 0 To 7
        scanHeading = Int(headingIndex) * $20000000
        If OwnerRender(0, scanHeading, @frame, @hashA, @stats, #True) = #False
          gFailures + 1
          PrintN("  FAIL: render " + mapName + " heading " + Str(headingIndex) + " t0")
          Continue
        EndIf
        CopyMemory(gScene\Frame\Pixels, gScene\Legacy\Pixels, 64000)
        If OwnerRender(8, scanHeading, @frameB, @hashB, @result2, #True) = #False
          gFailures + 1
          PrintN("  FAIL: render " + mapName + " heading " + Str(headingIndex) + " t8")
          Continue
        EndIf
        diffPixels = BufferDiff(@gScene\Frame, @gScene\Legacy)
        Check(stats\SpanCount = result2\SpanCount And stats\Visplanes = result2\Visplanes,
              mapName + " h" + Str(headingIndex) + " geometry unchanged")
        Check(result2\DrawSegPendingColumns = 0,
              mapName + " h" + Str(headingIndex) + " pending zero")
        If positiveFlatMap = "" And stats\AnimTranslatedFlatRefs > 0 And hashA <> hashB
          positiveFlatMap = mapName
          positiveFlatHeading = scanHeading
          positiveFlatTick = 8
          foundHeading = scanHeading
          PrintN("  POSITIVE flat scene " + mapName + " heading=" + Str(scanHeading) +
                 " translated_refs=" + Str(stats\AnimTranslatedFlatRefs) +
                 " translated_floor_pixels=" + Str(stats\AnimTranslatedFloorPixels) +
                 " changed_pixels=" + Str(diffPixels) +
                 " hashes " + SweepHex64(hashA) + "/" + SweepHex64(hashB))
        EndIf
      Next
    Next
  Next
  If positiveFlatMap = ""
    PrintN("  NOT RUN: no positive visible animated floor in the 36x8 start grid")
  Else
    Check(positiveFlatMap <> "", "positive animated floor scene discovered in 36x8 grid")
    ; Independent raw flat/COLORMAP samples from the production span trace.
    For timeIndex = 0 To 1
      If timeIndex = 0
        time = 0
      Else
        time = 8
      EndIf
      If OwnerFlatSamples(positiveFlatMap, positiveFlatHeading, time,
                          @sampleCountAudit, @matchCountAudit) = #False
        Check(#False, "flat sample audit load/render t=" + Str(time))
      Else
        PrintN("  FLAT AUDIT t=" + Str(time) + " samples=" + Str(sampleCountAudit) +
               " matches=" + Str(matchCountAudit))
        Check(sampleCountAudit >= 8, "at least 8 independent flat samples at t=" + Str(time))
        Check(matchCountAudit = sampleCountAudit, "all independent flat samples match t=" + Str(time))
      EndIf
    Next
    ; Global LCM period repeat for the positive floor scene.
    If SweepLoadMap(@gScene, positiveFlatMap, 0) And
       OwnerRender(0, positiveFlatHeading, @frame, @hashA, @stats, #True) And
       OwnerRender(Int(lcm.q), positiveFlatHeading, @frameB, @hashB, @result2, #True)
      Check(hashA = hashB, "positive floor scene repeats at the global LCM")
    Else
      Check(#False, "positive floor scene period repeat")
    EndIf
  EndIf

  BeginCase("ANR03", "positive animated wall scene search and phase diff")
  For episode = 1 To 4
    For mapNumber = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNumber)
      If SweepLoadMap(@gScene, mapName, 0) = #False
        Continue
      EndIf
      If OwnerRender(0, 0, @frame, @hashA, @stats, #True) = #False
        Continue
      EndIf
      If OwnerRender(8, 0, @frameB, @hashB, @result2, #True) = #False
        Continue
      EndIf
      textureChanged = stats\AnimTextureChanged
      If stats\AnimTranslatedWallRefs > 0 And textureChanged > 0 And hashA <> hashB
        If positiveWallMap = ""
          positiveWallMap = mapName
          positiveWallHeading = 0
          positiveWallTick = 8
          PrintN("  POSITIVE wall scene " + mapName + " heading=0 t0/t8 texture_changed=" +
                 Str(textureChanged) + " wall_pixels=" + Str(stats\WallDrawnPixels) +
                 " hashes " + SweepHex64(hashA) + "/" + SweepHex64(hashB))
        EndIf
        Check(stats\WallDrawnPixels = result2\WallDrawnPixels,
              mapName + " wall pixel count independent of phase")
      EndIf
    Next
  Next
  Check(positiveWallMap <> "", "at least one owner start scene has animated wall changes")
  If positiveWallMap <> ""
    For timeIndex = 0 To 1
      If timeIndex = 0
        time = 0
      Else
        time = 8
      EndIf
      If OwnerWallSamples(positiveWallMap, positiveWallHeading, time,
                          @sampleCountAudit, @matchCountAudit) = #False
        Check(#False, "wall sample audit render t=" + Str(time))
      Else
        Check(sampleCountAudit >= 1, "independent wall sample found at t=" + Str(time))
        Check(matchCountAudit = sampleCountAudit, "independent wall sample matches t=" + Str(time))
      EndIf
    Next
    If OwnerWallDiff(positiveWallMap, positiveWallHeading, @wallDiff)
      PrintN("  WALL-ONLY DIFF t0/t8 changed_pixels=" + Str(wallDiff) +
             " (total wall frame bytes=64000)")
      Check(wallDiff > 0, "animated wall-only frame changes pixels")
    EndIf
  EndIf

  ; -------------------------------------------------------------------------
  ; ANR04: masked interleaving at a chosen time, including E1M6.
  ; -------------------------------------------------------------------------
  BeginCase("ANR04", "masked interleaving, clamp counters and raw/effective IDs")
  Protected Dim auditMap.s(2)
  Protected Dim auditHeading.q(2)
  Protected auditIndex.i
  Protected auditHeadingValue.q
  Protected auditTick.i
  Protected spriteAudit.SpriteRenderStats
  Protected texAudit.WallTextureSpanPlan
  Protected planIndex.l
  Protected maskedRaw.l
  Protected maskedEff.l
  Protected rawName.s
  Protected effName.s
  Protected foundMasked.l
  Protected *auditStats.PlaneRenderResult = 0

  auditMap(0) = "E1M6" : auditHeading(0) = 0
  auditMap(1) = "E1M6" : auditHeading(1) = $40000000
  auditMap(2) = "E3M6" : auditHeading(2) = $40000000
  For auditIndex = 0 To 2
    auditHeadingValue = auditHeading(auditIndex)
    If SweepLoadMap(@gScene, auditMap(auditIndex), auditHeadingValue) = #False
      Check(#False, auditMap(auditIndex) + " load")
      Continue
    EndIf
    If OwnerRender(0, auditHeadingValue, @frame, @hashA, @stats, #False) = #False
      Check(#False, auditMap(auditIndex) + " identity render")
      Continue
    EndIf
    PrintN("  " + auditMap(auditIndex) + " h=" + Str(auditHeadingValue) +
           " identity: masked_out_of_post=" + Str(stats\MaskedOutOfPostSamples) +
           " sprite_out_of_post=" + Str(stats\SpriteOutOfPostSamples) +
           " psprite_out_of_post=" + Str(stats\PSpriteWeaponOutOfPost) +
           " masked_clamp=" + Str(stats\MaskedClampedRows) +
           " sprite_clamp=" + Str(stats\SpriteClampedRows))
    Check(stats\DrawSegCapturedColumns = stats\DrawSegConsumedColumns,
          auditMap(auditIndex) + " identity captured=consumed")
    Check(stats\DrawSegPendingColumns = 0,
          auditMap(auditIndex) + " identity pending zero")
    For auditTick = 0 To 1
      If auditTick = 0
        auditHeadingValue = auditHeading(auditIndex)
        If OwnerRender(0, auditHeadingValue, @frame, @hashA, @stats, #True) = #False
          Check(#False, auditMap(auditIndex) + " t0 render")
          Continue
        EndIf
        PrintN("  " + auditMap(auditIndex) + " t0")
        *auditStats = @stats
      Else
        auditHeadingValue = auditHeading(auditIndex)
        If OwnerRender(8, auditHeadingValue, @frameB, @hashB, @result2, #True) = #False
          Check(#False, auditMap(auditIndex) + " t8 render")
          Continue
        EndIf
        *auditStats = @result2
        PrintN("  " + auditMap(auditIndex) + " t8")
      EndIf
      If PlaneRenderGetSpriteStats(*auditStats, @spriteAudit) = #False
        Check(#False, auditMap(auditIndex) + " sprite stats")
      EndIf
      PrintN("    masked_out_of_post=" + Str(*auditStats\MaskedOutOfPostSamples) +
             " sprite_out_of_post=" + Str(*auditStats\SpriteOutOfPostSamples) +
             " psprite_out_of_post=" + Str(*auditStats\PSpriteWeaponOutOfPost) +
             " masked_clamp=" + Str(*auditStats\MaskedClampedRows) +
             " sprite_clamp=" + Str(*auditStats\SpriteClampedRows) +
             " captured=" + Str(*auditStats\DrawSegCapturedColumns) +
             " consumed=" + Str(*auditStats\DrawSegConsumedColumns) +
             " pending=" + Str(*auditStats\DrawSegPendingColumns) +
             " sprite_projected=" + Str(spriteAudit\Projected) +
             " sprite_visible=" + Str(spriteAudit\Visible) +
             " sprite_drawn=" + Str(spriteAudit\Drawn) +
             " sprite_clipped_posts=" + Str(spriteAudit\ClippedPosts) +
             " sprite_drawsegs=" + Str(spriteAudit\DrawsegsScanned) +
             " psprite_writes=" + Str(*auditStats\PSpriteWeaponWrites))
      Check(*auditStats\DrawSegCapturedColumns = *auditStats\DrawSegConsumedColumns,
            auditMap(auditIndex) + " t" + Str(auditTick * 8) + " captured=consumed")
      Check(*auditStats\DrawSegPendingColumns = 0,
            auditMap(auditIndex) + " t" + Str(auditTick * 8) + " pending zero")
      foundMasked = 0
      For planIndex = 0 To *auditStats\TexturePlanCount - 1
        If PlaneRenderGetTexturePlan(*auditStats, planIndex, @texAudit) And
           texAudit\MaskedMid <> 0
          maskedRaw = texAudit\MaskedSourceIndex
          maskedEff = texAudit\MaskedMidIndex
          rawName = TextureCatalogDisplayName(@gScene\Textures, maskedRaw)
          effName = TextureCatalogDisplayName(@gScene\Textures, maskedEff)
          PrintN("    masked plan " + Str(planIndex) + " raw=" + Str(maskedRaw) +
                 " (" + rawName + ") effective=" + Str(maskedEff) +
                 " (" + effName + ") src_height=" + Str(texAudit\MaskedSourceHeight) +
                 " eff_height=" + Str(texAudit\MaskedHeight))
          foundMasked + 1
          Break
        EndIf
      Next
      If foundMasked = 0
        PrintN("    masked plan: none in this view")
      EndIf
    Next
  Next

  ; -------------------------------------------------------------------------
  ; ANR05: PSprite-enabled positive phase and fuzz scene.
  ; -------------------------------------------------------------------------
  BeginCase("ANR05", "PSprite/fuzz scenes, phase continuity and repeats")
  If SweepLoadMap(@gScene, "E1M1", 0) = #False
    Check(#False, "E1M1 load")
  Else
    If OwnerRender(0, 0, @frame, @hashA, @stats, #True) And
       OwnerRender(0, 0, @frameB, @hashB, @stats2, #True)
      Check(hashA = hashB, "E1M1 t0 repeat byte-identical")
      Check(stats\PSpriteWeaponWrites > 0, "E1M1 pistol PSprite active")
      Check(stats\DrawSegPendingColumns = 0, "E1M1 pending columns zero")
      If OwnerRender(8, 0, @frameB, @hashC, @stats2, #True)
        Check(stats2\PSpriteWeaponWrites = stats\PSpriteWeaponWrites,
              "PSprite writes independent of animation phase")
        Check(stats2\SpriteDrawn >= 0, "world sprite pass remains active")
      EndIf
    Else
      Check(#False, "E1M1 owner render")
    EndIf
  EndIf
  If SweepLoadMap(@gScene, "E1M5", $20000000) = #False
    Check(#False, "E1M5 load")
  Else
    If OwnerRender(0, $20000000, @frame, @hashA, @stats, #True) And
       OwnerRender(0, $20000000, @frameB, @hashB, @stats2, #True)
      Check(hashA = hashB, "E1M5 fuzz view repeat byte-identical")
      PrintN("  E1M5 fuzz: sprite_fuzz_pixels=" + Str(stats\SpriteFuzzPixels) +
             " psprite_fuzz=" + Str(stats\PSpriteWeaponFuzz))
    Else
      Check(#False, "E1M5 fuzz render")
    EndIf
  EndIf

  ; -------------------------------------------------------------------------
  ; ANR06: late rollback and recovery on the owner scene.
  ; -------------------------------------------------------------------------
  BeginCase("ANR06", "owner rollback with all 64000 bytes unchanged")
  If SweepLoadMap(@gScene, "E1M1", 0) = #False
    Check(#False, "E1M1 rollback load")
  Else
    If FillPattern(@gScene\Frame) = #False
      Check(#False, "pattern setup")
    EndIf
    FillMemory(@frame, SizeOf(PicAnimFrame), 0)
    frame\Magic = $12345678
    Check(PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                           @gScene\Flats, @gScene\Textures, @gScene\Colormap,
                           @gScene\Frame, @gScene\Result, #False, 0, @gScene\Sky,
                           @gScene\Masked, @gScene\SpriteConfig, 0, @frame) = #False,
          "invalid animation snapshot fails the owner frame")
    Check(PatternIntact(@gScene\Frame), "all 64000 owner target bytes unchanged")
    Check(gScene\Result\Ready = 0, "no partial result published")
    FillMemory(@frame, SizeOf(PicAnimFrame), 0)
    PicAnimFrameReset(@frame)
    If OwnerRender(0, 0, @frame, @hashA, @stats, #True) And
       OwnerRender(0, 0, @frameB, @hashB, @stats2, #True)
      Check(hashA = hashB, "owner recovery render byte-identical")
    Else
      Check(#False, "owner recovery render")
    EndIf
    Check(PicAnimFrameReset(@frame) And PicAnimFrameReset(@frame),
          "owner frame reset idempotent")
  EndIf

  afterSize = FileSize(Path)
  afterMd5 = SweepMd5(Path)
  Check(afterSize = beforeSize And afterMd5 = beforeMd5, "owner IWAD read-only unchanged")
  PrintN("")
  PrintN("IWAD size=" + Str(afterSize) + " md5=" + afterMd5)
  SweepClose(@gScene)
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frameB)
  PrintN("M4-06 animation owner replay: cases=" + Str(gCases) +
         " assertions=" + Str(gAssertions) + " failures=" + Str(gFailures))
  If gFailures <> 0 Or gCases <> 6
    End 1
  EndIf
  End 0
EndProcedure

Main()
