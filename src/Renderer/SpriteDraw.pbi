; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-04 R_DrawSprite / R_DrawVisSprite / R_DrawMaskedColumn / R_DrawFuzzColumn
; equivalent for the static preview.
;
; Critical source ordering is preserved:
;   1. stable far-to-near visible sprites (already sorted by SpriteProject);
;   2. each sprite scans every drawseg from newest to oldest, draws a masked
;      middle range immediately when the seg is behind the sprite, otherwise
;      saves the first-writer silhouette clip for that pixel column;
;   3. after all sprites, remaining pending masked drawseg ranges are swept in
;      reverse creation order. M4-03's pending-consumption model means no masked
;      column is ever drawn twice.
;
; Clip cells use independent top/bottom assigned bits, not the C `-2` sentinel:
; M4-03a legally stores logical clip row -2, so -2 cannot mean "unassigned".
; Missing active silhouette halves are a diagnostic, never synthesized.
;
; Fuzz uses the exact 50-entry r_draw.c offset table. Each offset is +-320, i.e.
; a vertical neighbour row at the same x, despite the source's misleading
; left/right comment. The current private frame is read after earlier writes.
; fuzzpos starts at 0 for each static frame, a documented deterministic preview
; divergence from the runtime global that otherwise persists between frames.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SPRITEDRAW_PBI, #PB_Constant) = 0

#DOOMPB_SPRITEDRAW_PBI = 1

XIncludeFile "../Graphics/FrameBuffer.pbi"
XIncludeFile "../Graphics/Colormap.pbi"
XIncludeFile "../Map/MapLevel.pbi"
XIncludeFile "DrawSegs.pbi"
XIncludeFile "MaskedDraw.pbi"
XIncludeFile "SpriteProject.pbi"
XIncludeFile "SpritePatchCache.pbi"
XIncludeFile "WallLighting.pbi"

#SPRITEDRAW_Magic = $53524431
#SPRITEDRAW_TallyMagic = $53525431
#SPRITEDRAW_Width = #PROJ_VIEWWIDTH
#SPRITEDRAW_Height = #PROJ_VIEWHEIGHT
#SPRITEDRAW_Pixels = #SPRITEDRAW_Width * #SPRITEDRAW_Height
#SPRITEDRAW_CenterY = #PROJ_CENTERY
#SPRITEDRAW_FuzzTable = 50
#SPRITEDRAW_FuzzMap = 6
#SPRITEDRAW_SilNone = #DRAWSEGS_SIL_NONE
#SPRITEDRAW_SilBottom = #DRAWSEGS_SIL_BOTTOM
#SPRITEDRAW_SilTop = #DRAWSEGS_SIL_TOP
#SPRITEDRAW_FuzzProbeMagic = $53524650
#SPRITEDRAW_FuzzProbeCapacity = 256

Structure SpriteFuzzProbeEntry
  X.l
  Y.l
  Phase.l
  NeighborOffset.l
  NeighborByte.l
  WrittenByte.l
EndStructure

; Internal test-only ordered fuzz-write probe. Fixed storage, no heap, never
; referenced by the CLI or published through PlaneRenderResult.
Structure SpriteFuzzProbe
  Magic.l
  Ready.l
  Count.l
  Entries.SpriteFuzzProbeEntry[#SPRITEDRAW_FuzzProbeCapacity]
EndStructure

Declare.i SpriteFuzzProbeIsValid(*Probe.SpriteFuzzProbe)

DataSection
  SpriteFuzzOffsetData:
  Data.l 320,-320,320,-320,320,320,-320
  Data.l 320,320,-320,320,320,320,-320
  Data.l 320,320,320,-320,-320,-320,-320
  Data.l 320,-320,-320,320,320,320,320,-320
  Data.l 320,-320,320,320,-320,-320,320
  Data.l 320,-320,-320,-320,-320,320,320
  Data.l 320,320,-320,320,320,-320,320
EndDataSection

Structure SpriteSegGeometry
  V1X.l
  V1Y.l
  V2X.l
  V2Y.l
EndStructure

Structure SpriteDrawContext
  Magic.l
  Ready.l
  SegCount.l
  *Segs.SpriteSegGeometry
  Allocations.l
  ClipBot.l[320]
  ClipTop.l[320]
  BottomSet.b[320]
  TopSet.b[320]
EndStructure

#SPRITEDRAW_OutOfPostCapacity = 16

; Bounded inline diagnostic sample record; no heap allocation. Recorded only
; when the safe payload clamp fires (rare).
Structure SpriteOutOfPostSample
  X.l
  Y.l
  ThingOrdinal.l
  PatchWadIndex.l
  Width.l
  Height.l
  FrameIndex.l
  Rotation.l
  Flip.l
  TextureColumn.l
  PostIndex.l
  TopDelta.l
  Length.l
  DataOffset.l
  Scale.l
  Xiscale.l
  DcIscale.l
  TextureMid.l
  DcTextureMid.l
  RowFrac.l
  SourceFrac.l
  Row128.l
  Sample.l
  Fullbright.l
  MapIndex.l
  ClipTop.l
  ClipBot.l
  SourceByte.l
  MappedByte.l
  DrawsegX1.l
EndStructure

Structure SpriteDrawTally
  Magic.l
  SpritesDrawn.l
  SpritesEmpty.l
  ProcessedColumns.l
  Posts.l
  PostRows.l
  Writes.l
  UniquePixels.l
  RepeatedWrites.l
  FullbrightPixels.l
  FuzzPixels.l
  ClippedPosts.l
  EmptyPosts.l
  OffscreenRows.l
  ClampedRows.l
  OutOfPostSamples.l
  DrawsegsScanned.l
  TopAssigned.l
  BottomAssigned.l
  TieSideChecks.l
  TieSideTrue.l
  TieSideFalse.l
  MaskedPartialCalls.l
  MaskedPartialColumns.l
  MaskedPartialConsumed.l
  MaskedFinalCalls.l
  MaskedFinalColumns.l
  MaskedFinalConsumed.l
  MaskedSkippedConsumed.l
  InvalidTextureColumns.l
  FuzzPos.l
  OutOfPostRecordCount.l
  OutOfPostRecords.SpriteOutOfPostSample[#SPRITEDRAW_OutOfPostCapacity]
EndStructure

Global gSpriteDraw_LastError.s = ""

Procedure SpriteDrawSetError(Message.s)
  gSpriteDraw_LastError = Message
EndProcedure

Procedure.s SpriteDrawLastError()
  ProcedureReturn gSpriteDraw_LastError
EndProcedure

Procedure.i SpriteDrawContextIsValid(*Context.SpriteDrawContext)
  ProcedureReturn Bool(*Context <> 0 And *Context\Magic = #SPRITEDRAW_Magic And
                        *Context\Ready <> 0)
EndProcedure

Procedure.i SpriteDrawContextReset(*Context.SpriteDrawContext)
  If *Context = 0
    SpriteDrawSetError("Sprite draw context pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Context\Magic = #SPRITEDRAW_Magic
    If *Context\Segs <> 0
      FreeMemory(*Context\Segs)
    EndIf
  ElseIf *Context\Magic <> 0
    SpriteDrawSetError("Sprite draw context has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Context\Segs <> 0
    SpriteDrawSetError("Sprite draw context has an unexplained seg pointer without a Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Context, Int(SizeOf(SpriteDrawContext)), 0)
  *Context\Magic = #SPRITEDRAW_Magic
  ProcedureReturn #True
EndProcedure

; Copies fixed v1/v2 coordinates for every SEG once per frame. R_DrawSprite's
; point-on-seg-side test needs the actual seg direction, not a linedef or camera.
Procedure.i SpriteDrawPrepare(*Level.MapLevel, *Context.SpriteDrawContext)
  Protected segCount.l
  Protected i.l
  Protected v1.l = 0
  Protected v2.l = 0
  Protected rawAngle.l = 0
  Protected line.l = 0
  Protected side.l = 0
  Protected offset.l = 0
  Protected x1.l = 0
  Protected y1.l = 0
  Protected x2.l = 0
  Protected y2.l = 0
  Protected fixedX1.l = 0
  Protected fixedY1.l = 0
  Protected fixedX2.l = 0
  Protected fixedY2.l = 0
  Protected bytes.q
  Protected *seg.SpriteSegGeometry

  SpriteDrawSetError("")
  If *Context = 0
    SpriteDrawSetError("Sprite draw prepare: context pointer is null.")
    ProcedureReturn #False
  EndIf
  If SpriteDrawContextReset(*Context) = #False
    ProcedureReturn #False
  EndIf
  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    SpriteDrawSetError("Sprite draw prepare: map level is not ready.")
    ProcedureReturn #False
  EndIf
  segCount = MapSegsCount(@*Level\Segs)
  If segCount <= 0 Or segCount > #MAP_MaxRecords
    SpriteDrawSetError("Sprite draw prepare: SEGS count is invalid.")
    ProcedureReturn #False
  EndIf
  bytes.q = Int(segCount) * Int(SizeOf(SpriteSegGeometry))
  If bytes.q <= 0 Or bytes.q > 67108864
    SpriteDrawSetError("Sprite draw prepare: seg geometry byte budget exceeded.")
    ProcedureReturn #False
  EndIf
  *Context\Segs = AllocateMemory(bytes.q)
  If *Context\Segs = 0
    SpriteDrawSetError("Sprite draw prepare: out of memory for seg geometry.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Context\Segs, Int(bytes.q), 0)
  For i = 0 To segCount - 1
    If MapSegsGet(@*Level\Segs, i, @v1, @v2, @rawAngle, @line, @side, @offset) = #False
      SpriteDrawSetError("Sprite draw prepare: SEGS " + Str(i) + " read failed: " +
                         MapDecodeLastError())
      SpriteDrawContextReset(*Context)
      ProcedureReturn #False
    EndIf
    If MapVertexesGet(@*Level\Vertexes, v1, @x1, @y1) = #False Or
       MapVertexesGet(@*Level\Vertexes, v2, @x2, @y2) = #False
      SpriteDrawSetError("Sprite draw prepare: SEGS " + Str(i) + " vertex read failed: " +
                         MapDecodeLastError())
      SpriteDrawContextReset(*Context)
      ProcedureReturn #False
    EndIf
    If FixedFromIntChecked(x1, @fixedX1) = #False Or
       FixedFromIntChecked(y1, @fixedY1) = #False Or
       FixedFromIntChecked(x2, @fixedX2) = #False Or
       FixedFromIntChecked(y2, @fixedY2) = #False
      SpriteDrawSetError("Sprite draw prepare: SEGS " + Str(i) + " fixed conversion failed: " +
                         FixedLastError())
      SpriteDrawContextReset(*Context)
      ProcedureReturn #False
    EndIf
    *seg = *Context\Segs + Int(i) * SizeOf(SpriteSegGeometry)
    *seg\V1X = fixedX1
    *seg\V1Y = fixedY1
    *seg\V2X = fixedX2
    *seg\V2Y = fixedY2
  Next
  *Context\SegCount = segCount
  *Context\Allocations = 1
  *Context\Ready = 1
  gSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteDrawTallyIsValid(*Tally.SpriteDrawTally)
  ProcedureReturn Bool(*Tally <> 0 And *Tally\Magic = #SPRITEDRAW_TallyMagic)
EndProcedure

Procedure.i SpriteDrawTallyReset(*Tally.SpriteDrawTally)
  If *Tally = 0
    SpriteDrawSetError("Sprite draw tally pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Tally\Magic <> 0 And *Tally\Magic <> #SPRITEDRAW_TallyMagic
    SpriteDrawSetError("Sprite draw tally has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Tally, Int(SizeOf(SpriteDrawTally)), 0)
  *Tally\Magic = #SPRITEDRAW_TallyMagic
  gSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteDrawMarkPixel(*Tally.SpriteDrawTally, *Overlay.Byte,
                                PixelOffset.q)
  If *Overlay = 0 Or PixelOffset < 0 Or PixelOffset >= #SPRITEDRAW_Pixels
    SpriteDrawSetError("Sprite draw overlay pixel offset escaped the canonical frame.")
    ProcedureReturn #False
  EndIf
  If PeekA(*Overlay + PixelOffset) = 0
    PokeA(*Overlay + PixelOffset, 1)
    *Tally\UniquePixels + 1
  Else
    *Tally\RepeatedWrites + 1
  EndIf
  *Tally\Writes + 1
  ProcedureReturn #True
EndProcedure

; R_DrawVisSprite for one visible record. MapIndex is pre-resolved 0..31 for
; normal/fullbright sprites; fuzz ignores it and uses COLORMAP map 6.
Procedure.i SpriteDrawVisSprite(*Rec.SpriteVisRecord,
                                *Entry.SpritePatchEntry,
                                MapIndex.l,
                                *Frame.FrameBuffer,
                                *Table.WallScalelightTable,
                                *Colormap.ColormapSet,
                                *Overlay.Byte,
                                *Tally.SpriteDrawTally,
                                *Context.SpriteDrawContext,
                                *FuzzProbe.SpriteFuzzProbe = 0)
  Protected textureColumn.l
  Protected frac.l
  Protected xiscale.l
  Protected dcIscale.l
  Protected iScaleWide.q
  Protected sprTopScreen.l
  Protected x.l
  Protected postCount.l = 0
  Protected firstPost.l = 0
  Protected columnData.l = 0
  Protected postIndex.l
  Protected topDelta.l = 0
  Protected length.l = 0
  Protected dataOffset.l = 0
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected clipped.i
  Protected clamped.i
  Protected dcTextureMid.l
  Protected initialFrac.q
  Protected rowFrac.l
  Protected row.l
  Protected sample.l
  Protected sourceByte.l = 0
  Protected mapped.l
  Protected planeOffset.q
  Protected neighborOffset.q
  Protected neighborByte.l
  Protected fuzzOffset.l
  Protected fuzzPos.l
  Protected rowWidth.l = #SPRITEDRAW_Width
  Protected sourceFrac.l
  Protected row128.l
  Protected wroteOutOfPost.i
  Protected *sampleRec.SpriteOutOfPostSample

  SpriteDrawSetError("")
  If *Rec = 0 Or *Entry = 0 Or *Frame = 0 Or *Overlay = 0 Or *Tally = 0 Or *Context = 0
    SpriteDrawSetError("Sprite draw: null record/entry/frame/overlay/tally/context.")
    ProcedureReturn #False
  EndIf
  If SpriteDrawContextIsValid(*Context) = #False
    SpriteDrawSetError("Sprite draw: draw context is not ready.")
    ProcedureReturn #False
  EndIf
  If *Frame\Magic <> #FRAMEBUFFER_Magic Or *Frame\Width <> #SPRITEDRAW_Width Or
     *Frame\Height <> #SPRITEDRAW_Height Or *Frame\PixelCount <> #SPRITEDRAW_Pixels Or
     *Frame\Pixels = 0
    SpriteDrawSetError("Sprite draw: framebuffer is not the canonical 320x200 plane.")
    ProcedureReturn #False
  EndIf
  If *Entry\WadIndex <> *Rec\PatchWadIndex Or *Entry\Width <> *Rec\Width Or
     *Entry\Height <> *Rec\Height
    SpriteDrawSetError("Sprite draw: cache entry identity disagrees with the visible record.")
    ProcedureReturn #False
  EndIf
  If *Rec\X1 < 0 Or *Rec\X2 >= #SPRITEDRAW_Width Or *Rec\X1 > *Rec\X2
    SpriteDrawSetError("Sprite draw: visible x range is outside the frame.")
    ProcedureReturn #False
  EndIf
  If *Rec\Shadow = 0 And (MapIndex < 0 Or MapIndex > 31)
    SpriteDrawSetError("Sprite draw: resolved COLORMAP map index is outside 0..31.")
    ProcedureReturn #False
  EndIf

  iScaleWide = Int(*Rec\Xiscale)
  If iScaleWide < 0
    iScaleWide = -iScaleWide
  EndIf
  If iScaleWide > #FIXED_MAX
    SpriteDrawSetError("Sprite draw: absolute xiscale exceeds the signed fixed domain.")
    ProcedureReturn #False
  EndIf
  dcIscale = Int(iScaleWide)
  sprTopScreen = SpriteSubLow(#PROJ_CENTERYFIXED,
                              FixedMul(*Rec\TextureMid, *Rec\Scale))
  frac = *Rec\StartFrac
  xiscale = *Rec\Xiscale
  fuzzPos = *Tally\FuzzPos

  For x = *Rec\X1 To *Rec\X2
    textureColumn = frac >> #FRACBITS
    If textureColumn < 0 Or textureColumn >= *Entry\Width
      *Tally\InvalidTextureColumns + 1
      SpriteDrawSetError("Sprite draw: texture column " + Str(textureColumn) +
                         " escaped PATCH width " + Str(*Entry\Width) + ".")
      ProcedureReturn #False
    EndIf
    If SpritePatchCacheColumnGet(*Entry, textureColumn, @postCount, @firstPost,
                                 @columnData) = #False
      SpriteDrawSetError("Sprite draw column access failed: " + SpritePatchCacheLastError())
      ProcedureReturn #False
    EndIf
    *Tally\ProcessedColumns + 1
    If postCount <= 0
      *Tally\EmptyPosts + 1
      frac = SpriteAddLow(frac, xiscale)
      Continue
    EndIf

    For postIndex = 0 To postCount - 1
      If SpritePatchCachePostGet(*Entry, firstPost + postIndex, @topDelta,
                                 @length, @dataOffset) = #False
        SpriteDrawSetError("Sprite draw post access failed: " + SpritePatchCacheLastError())
        ProcedureReturn #False
      EndIf
      *Tally\Posts + 1
      If length <= 0
        *Tally\EmptyPosts + 1
        Continue
      EndIf
      postTop = SpriteAddLow(sprTopScreen,
                             FixedWrap32Low(Int(*Rec\Scale) * Int(topDelta)))
      postBottom = SpriteAddLow(postTop,
                                FixedWrap32Low(Int(*Rec\Scale) * Int(length)))
      yl = SpriteAddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
      yh = SpriteSubLow(postBottom, 1) >> #FRACBITS

      clipped = #False
      If yh >= *Context\ClipBot[x]
        yh = *Context\ClipBot[x] - 1
        clipped = #True
      EndIf
      If yl <= *Context\ClipTop[x]
        yl = *Context\ClipTop[x] + 1
        clipped = #True
      EndIf
      If clipped <> 0
        *Tally\ClippedPosts + 1
      EndIf
      clamped = #False
      If yl < 0
        yl = 0
        clamped = #True
      EndIf
      If yh > #SPRITEDRAW_Height - 1
        yh = #SPRITEDRAW_Height - 1
        clamped = #True
      EndIf
      If clamped <> 0
        *Tally\ClampedRows + 1
      EndIf
      If yh < 0 Or yl > #SPRITEDRAW_Height - 1 Or yl > yh
        *Tally\OffscreenRows + 1
        Continue
      EndIf

      dcTextureMid = SpriteSubLow(*Rec\TextureMid,
                                  FixedWrap32Low(Int(topDelta) << #FRACBITS))
      initialFrac.q = Int(dcTextureMid) + Int(yl - #SPRITEDRAW_CenterY) * Int(dcIscale)
      rowFrac = FixedWrap32Low(initialFrac.q)

      If *Rec\Shadow <> 0
        If yl = 0
          yl = 1
        EndIf
        If yh = #SPRITEDRAW_Height - 1
          yh = #SPRITEDRAW_Height - 2
        EndIf
        If yl > yh
          *Tally\OffscreenRows + 1
          Continue
        EndIf
        For row = yl To yh
          planeOffset.q = Int(row) * rowWidth + Int(x)
          If planeOffset.q < 0 Or planeOffset.q >= #SPRITEDRAW_Pixels
            SpriteDrawSetError("Sprite fuzz destination escaped the frame.")
            ProcedureReturn #False
          EndIf
          fuzzOffset = PeekL(?SpriteFuzzOffsetData + Int(fuzzPos) * SizeOf(Long))
          neighborOffset.q = planeOffset.q + Int(fuzzOffset)
          If neighborOffset.q < 0 Or neighborOffset.q >= #SPRITEDRAW_Pixels
            SpriteDrawSetError("Sprite fuzz vertical neighbour escaped the frame.")
            ProcedureReturn #False
          EndIf
          neighborByte = PeekA(*Frame\Pixels + neighborOffset.q)
          mapped = ColormapLookup(*Colormap, #SPRITEDRAW_FuzzMap, neighborByte)
          If mapped < 0
            SpriteDrawSetError("Sprite fuzz COLORMAP lookup failed: " + ColormapLastError())
            ProcedureReturn #False
          EndIf
          PokeA(*Frame\Pixels + planeOffset.q, mapped)
          If SpriteDrawMarkPixel(*Tally, *Overlay, planeOffset.q) = #False
            ProcedureReturn #False
          EndIf
          If SpriteFuzzProbeIsValid(*FuzzProbe) And
             *FuzzProbe\Count < #SPRITEDRAW_FuzzProbeCapacity
            *FuzzProbe\Entries[*FuzzProbe\Count]\X = x
            *FuzzProbe\Entries[*FuzzProbe\Count]\Y = row
            *FuzzProbe\Entries[*FuzzProbe\Count]\Phase = fuzzPos
            *FuzzProbe\Entries[*FuzzProbe\Count]\NeighborOffset = fuzzOffset
            *FuzzProbe\Entries[*FuzzProbe\Count]\NeighborByte = neighborByte
            *FuzzProbe\Entries[*FuzzProbe\Count]\WrittenByte = mapped
            *FuzzProbe\Count + 1
          EndIf
          *Tally\FuzzPixels + 1
          *Tally\PostRows + 1
          fuzzPos + 1
          If fuzzPos >= #SPRITEDRAW_FuzzTable
            fuzzPos = 0
          EndIf
          rowFrac = SpriteAddLow(rowFrac, dcIscale)
        Next
      Else
        For row = yl To yh
          sourceFrac = rowFrac >> #FRACBITS
          row128 = sourceFrac & 127
          sample = row128
          wroteOutOfPost = #False
          If sample >= length
            sample = length - 1
            *Tally\OutOfPostSamples + 1
            wroteOutOfPost = #True
          EndIf
          If SpritePatchCacheDataByte(*Entry, dataOffset + sample, @sourceByte) = #False
            SpriteDrawSetError("Sprite post payload sample failed: " + SpritePatchCacheLastError())
            ProcedureReturn #False
          EndIf
          mapped = ColormapLookup(*Colormap, MapIndex, sourceByte)
          If mapped < 0
            SpriteDrawSetError("Sprite COLORMAP lookup failed: " + ColormapLastError())
            ProcedureReturn #False
          EndIf
          If wroteOutOfPost <> 0 And *Tally\OutOfPostRecordCount < #SPRITEDRAW_OutOfPostCapacity
            *sampleRec = *Tally\OutOfPostRecords[*Tally\OutOfPostRecordCount]
            *sampleRec\X = x
            *sampleRec\Y = row
            *sampleRec\ThingOrdinal = *Rec\ThingOrdinal
            *sampleRec\PatchWadIndex = *Rec\PatchWadIndex
            *sampleRec\Width = *Rec\Width
            *sampleRec\Height = *Rec\Height
            *sampleRec\FrameIndex = *Rec\FrameIndex
            *sampleRec\Rotation = *Rec\Rotation
            *sampleRec\Flip = *Rec\Flip
            *sampleRec\TextureColumn = textureColumn
            *sampleRec\PostIndex = postIndex
            *sampleRec\TopDelta = topDelta
            *sampleRec\Length = length
            *sampleRec\DataOffset = dataOffset
            *sampleRec\Scale = *Rec\Scale
            *sampleRec\Xiscale = *Rec\Xiscale
            *sampleRec\DcIscale = dcIscale
            *sampleRec\TextureMid = *Rec\TextureMid
            *sampleRec\DcTextureMid = dcTextureMid
            *sampleRec\RowFrac = rowFrac
            *sampleRec\SourceFrac = sourceFrac
            *sampleRec\Row128 = row128
            *sampleRec\Sample = sample
            *sampleRec\Fullbright = *Rec\Fullbright
            *sampleRec\MapIndex = MapIndex
            *sampleRec\ClipTop = *Context\ClipTop[x]
            *sampleRec\ClipBot = *Context\ClipBot[x]
            *sampleRec\SourceByte = sourceByte
            *sampleRec\MappedByte = mapped
            *sampleRec\DrawsegX1 = *Rec\X1
            *Tally\OutOfPostRecordCount + 1
          EndIf
          planeOffset.q = Int(row) * rowWidth + Int(x)
          If planeOffset.q < 0 Or planeOffset.q >= #SPRITEDRAW_Pixels
            SpriteDrawSetError("Sprite destination escaped the frame.")
            ProcedureReturn #False
          EndIf
          PokeA(*Frame\Pixels + planeOffset.q, mapped)
          If SpriteDrawMarkPixel(*Tally, *Overlay, planeOffset.q) = #False
            ProcedureReturn #False
          EndIf
          If *Rec\Fullbright <> 0
            *Tally\FullbrightPixels + 1
          EndIf
          *Tally\PostRows + 1
          rowFrac = SpriteAddLow(rowFrac, dcIscale)
        Next
      EndIf
    Next
    frac = SpriteAddLow(frac, xiscale)
  Next

  *Tally\FuzzPos = fuzzPos
  gSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteDrawOne(*Rec.SpriteVisRecord,
                            *DrawSegs.DrawSegFrame,
                            *SpriteCache.SpritePatchCache,
                            *MaskedCache.MaskedTextureCache,
                            *Table.WallScalelightTable,
                            *Colormap.ColormapSet,
                            *Frame.FrameBuffer,
                            *SpriteOverlay.Byte,
                            *MaskedOverlay.Byte,
                            *Tally.SpriteDrawTally,
                            *MaskedTally.MaskedDrawTally,
                            *Context.SpriteDrawContext,
                            *FuzzProbe.SpriteFuzzProbe = 0)
  Protected dsCount.l
  Protected dsIndex.l
  Protected record.DrawSegRecord
  Protected r1.l
  Protected r2.l
  Protected high.l
  Protected low.l
  Protected behind.i
  Protected side.l = 0
  Protected sil.l
  Protected x.l
  Protected clipValue.l = 0
  Protected *seg.SpriteSegGeometry
  Protected *entry.SpritePatchEntry
  Protected mapIndex.l = 0
  Protected pcBefore.l
  Protected scBefore.l
  Protected prBefore.l
  Protected writesBefore.l
  Protected totalWritesBefore.l

  SpriteDrawSetError("")
  If *Rec = 0 Or *DrawSegs = 0 Or *SpriteCache = 0 Or *MaskedCache = 0 Or
     *Table = 0 Or *Colormap = 0 Or *Frame = 0 Or *SpriteOverlay = 0 Or
     *MaskedOverlay = 0 Or *Tally = 0 Or *MaskedTally = 0 Or *Context = 0
    SpriteDrawSetError("R_DrawSprite: null argument.")
    ProcedureReturn #False
  EndIf
  If DrawSegFrameIsValid(*DrawSegs) = #False
    SpriteDrawSetError("R_DrawSprite: drawseg frame is not ready.")
    ProcedureReturn #False
  EndIf
  If SpriteDrawContextIsValid(*Context) = #False
    SpriteDrawSetError("R_DrawSprite: draw context is not ready.")
    ProcedureReturn #False
  EndIf
  *entry = SpritePatchCacheEntryPtr(*SpriteCache, *Rec\PatchSlot)
  If *entry = 0
    SpriteDrawSetError("R_DrawSprite: selected PATCH cache entry is unavailable: " +
                       SpritePatchCacheLastError())
    ProcedureReturn #False
  EndIf
  If *entry\WadIndex <> *Rec\PatchWadIndex Or *entry\Width <> *Rec\Width Or
     *entry\Height <> *Rec\Height
    SpriteDrawSetError("R_DrawSprite: selected PATCH identity disagrees with the record.")
    ProcedureReturn #False
  EndIf

  If *Rec\Shadow <> 0
    mapIndex = #SPRITEDRAW_FuzzMap
  ElseIf *Rec\Fullbright <> 0
    mapIndex = 0
  Else
    If WallLightingTableMapIndexChecked(*Table, *Rec\LightNum, *Rec\ScaleIndex,
                                        @mapIndex) = #False
      SpriteDrawSetError("R_DrawSprite: sprite lighting table lookup failed: " +
                         WallLightingLastError())
      ProcedureReturn #False
    EndIf
  EndIf

  ; Independent assigned bits; -2 remains a legal saved logical clip value.
  For x = *Rec\X1 To *Rec\X2
    *Context\ClipBot[x] = 0
    *Context\ClipTop[x] = 0
    *Context\BottomSet[x] = 0
    *Context\TopSet[x] = 0
  Next

  dsCount = DrawSegFrameCount(*DrawSegs)
  If dsCount < 0
    SpriteDrawSetError("R_DrawSprite: drawseg count read failed: " + DrawSegsLastError())
    ProcedureReturn #False
  EndIf
  For dsIndex = dsCount - 1 To 0 Step -1
    If DrawSegFrameGetRecord(*DrawSegs, dsIndex, @record) = #False
      SpriteDrawSetError("R_DrawSprite: drawseg record read failed: " + DrawSegsLastError())
      ProcedureReturn #False
    EndIf
    If record\FirstX > *Rec\X2 Or record\LastX < *Rec\X1 Or
       (record\Silhouette = #SPRITEDRAW_SilNone And record\Masked = 0)
      Continue
    EndIf
    *Tally\DrawsegsScanned + 1
    If record\FirstX > *Rec\X1
      r1 = record\FirstX
    Else
      r1 = *Rec\X1
    EndIf
    If record\LastX < *Rec\X2
      r2 = record\LastX
    Else
      r2 = *Rec\X2
    EndIf
    If record\Scale1 > record\Scale2
      high = record\Scale1
      low = record\Scale2
    Else
      high = record\Scale2
      low = record\Scale1
    EndIf

    behind = Bool(high < *Rec\Scale)
    If behind = 0 And low < *Rec\Scale
      *Tally\TieSideChecks + 1
      If record\Seg < 0 Or record\Seg >= *Context\SegCount
        SpriteDrawSetError("R_DrawSprite: drawseg references a SEG outside the map.")
        ProcedureReturn #False
      EndIf
      *seg = *Context\Segs + Int(record\Seg) * SizeOf(SpriteSegGeometry)
      If GeometryPointOnSegSideChecked(*Rec\GX, *Rec\GY, *seg\V1X, *seg\V1Y,
                                       *seg\V2X, *seg\V2Y, @side) = #False
        SpriteDrawSetError("R_DrawSprite: point-on-seg-side failed: " + GeometryLastError())
        ProcedureReturn #False
      EndIf
      If side = 0
        behind = 1
        *Tally\TieSideTrue + 1
      Else
        *Tally\TieSideFalse + 1
      EndIf
    EndIf

    If behind <> 0
      If record\Masked <> 0
        pcBefore = *MaskedTally\ProcessedColumns
        scBefore = *MaskedTally\SkippedConsumed
        prBefore = *MaskedTally\ProcessedRecords
        If MaskedRenderSegRange(*DrawSegs, dsIndex, r1, r2, *Frame,
                                *MaskedCache, *Table, *Colormap, *MaskedOverlay,
                                *MaskedTally) = #False
          SpriteDrawSetError("R_DrawSprite: partial masked range failed: " +
                             MaskedDrawLastError())
          ProcedureReturn #False
        EndIf
        *Tally\MaskedPartialCalls + 1
        *Tally\MaskedPartialColumns + (*MaskedTally\ProcessedColumns - pcBefore)
        *Tally\MaskedPartialConsumed + (*MaskedTally\SkippedConsumed - scBefore)
      EndIf
      Continue
    EndIf

    sil = record\Silhouette
    If *Rec\GZ >= record\BsilHeight
      sil = sil & ~#SPRITEDRAW_SilBottom
    EndIf
    If *Rec\GZT <= record\TsilHeight
      sil = sil & ~#SPRITEDRAW_SilTop
    EndIf
    If (sil & #SPRITEDRAW_SilBottom) <> 0
      For x = r1 To r2
        If *Context\BottomSet[x] = 0
          If DrawSegFrameGetClipHalf(*DrawSegs, dsIndex, x, 1, @clipValue) = #False
            SpriteDrawSetError("R_DrawSprite: active bottom silhouette has no saved clip: " +
                               DrawSegsLastError())
            ProcedureReturn #False
          EndIf
          *Context\ClipBot[x] = clipValue
          *Context\BottomSet[x] = 1
          *Tally\BottomAssigned + 1
        EndIf
      Next
    EndIf
    If (sil & #SPRITEDRAW_SilTop) <> 0
      For x = r1 To r2
        If *Context\TopSet[x] = 0
          If DrawSegFrameGetClipHalf(*DrawSegs, dsIndex, x, 0, @clipValue) = #False
            SpriteDrawSetError("R_DrawSprite: active top silhouette has no saved clip: " +
                               DrawSegsLastError())
            ProcedureReturn #False
          EndIf
          *Context\ClipTop[x] = clipValue
          *Context\TopSet[x] = 1
          *Tally\TopAssigned + 1
        EndIf
      Next
    EndIf
  Next

  For x = *Rec\X1 To *Rec\X2
    If *Context\BottomSet[x] = 0
      *Context\ClipBot[x] = #SPRITEDRAW_Height
    EndIf
    If *Context\TopSet[x] = 0
      *Context\ClipTop[x] = -1
    EndIf
  Next

  totalWritesBefore = *Tally\Writes
  If SpriteDrawVisSprite(*Rec, *entry, mapIndex, *Frame, *Table, *Colormap,
                         *SpriteOverlay, *Tally, *Context, *FuzzProbe) = #False
    ProcedureReturn #False
  EndIf
  *Tally\SpritesDrawn + 1
  writesBefore = *Tally\Writes - totalWritesBefore
  If writesBefore = 0
    *Tally\SpritesEmpty + 1
  EndIf
  gSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; Complete R_DrawMasked equivalent for the sprite-enabled frame: sorted sprites
; first, partial masked ranges interleaved behind each sprite, then the remaining
; pending masked columns in reverse drawseg order. No pixel-depth buffer exists.
Procedure.i SpriteRenderMaskedFrame(*Set.SpriteVisSet,
                                    *DrawSegs.DrawSegFrame,
                                    *SpriteCache.SpritePatchCache,
                                    *MaskedCache.MaskedTextureCache,
                                    *Table.WallScalelightTable,
                                    *Colormap.ColormapSet,
                                    *Frame.FrameBuffer,
                                    *SpriteOverlay.Byte,
                                    *MaskedOverlay.Byte,
                                    *Tally.SpriteDrawTally,
                                    *MaskedTally.MaskedDrawTally,
                                    *Context.SpriteDrawContext,
                                    TestFailureStage.l = 0,
                                    *FuzzProbe.SpriteFuzzProbe = 0)
  Protected visible.l
  Protected i.l
  Protected rec.SpriteVisRecord
  Protected dsCount.l
  Protected dsIndex.l
  Protected record.DrawSegRecord
  Protected pcBefore.l
  Protected scBefore.l
  Protected prBefore.l

  SpriteDrawSetError("")
  If SpriteVisSetIsValid(*Set) = #False
    SpriteDrawSetError("R_DrawMasked: visible set is not ready.")
    ProcedureReturn #False
  EndIf
  If DrawSegFrameIsValid(*DrawSegs) = #False
    SpriteDrawSetError("R_DrawMasked: drawseg frame is not ready.")
    ProcedureReturn #False
  EndIf
  If SpritePatchCacheIsValid(*SpriteCache) = #False
    SpriteDrawSetError("R_DrawMasked: sprite patch cache is not ready.")
    ProcedureReturn #False
  EndIf
  If MaskedTextureCacheIsValid(*MaskedCache) = #False
    SpriteDrawSetError("R_DrawMasked: masked texture cache is not ready.")
    ProcedureReturn #False
  EndIf
  If WallScalelightTableIsValid(*Table) = #False
    SpriteDrawSetError("R_DrawMasked: wall scalelight table is not ready.")
    ProcedureReturn #False
  EndIf
  If *Colormap = 0 Or *Colormap\Magic <> #COLORMAP_Magic
    SpriteDrawSetError("R_DrawMasked: COLORMAP is not ready.")
    ProcedureReturn #False
  EndIf
  If *Frame = 0 Or *SpriteOverlay = 0 Or *MaskedOverlay = 0 Or
     *Tally = 0 Or *MaskedTally = 0 Or *Context = 0
    SpriteDrawSetError("R_DrawMasked: null frame/overlay/tally/context.")
    ProcedureReturn #False
  EndIf
  If SpriteDrawTallyReset(*Tally) = #False
    ProcedureReturn #False
  EndIf

  visible = SpriteVisSetCount(*Set)
  If visible < 0
    SpriteDrawSetError("R_DrawMasked: visible count read failed: " + SpriteProjectLastError())
    ProcedureReturn #False
  EndIf
  For i = 0 To visible - 1
    If SpriteVisSetGetSorted(*Set, i, @rec) = #False
      SpriteDrawSetError("R_DrawMasked: sorted record read failed: " + SpriteProjectLastError())
      ProcedureReturn #False
    EndIf
    If SpriteDrawOne(@rec, *DrawSegs, *SpriteCache, *MaskedCache, *Table,
                     *Colormap, *Frame, *SpriteOverlay, *MaskedOverlay,
                     *Tally, *MaskedTally, *Context, *FuzzProbe) = #False
      ProcedureReturn #False
    EndIf
    If TestFailureStage = 3 And *Tally\MaskedPartialCalls > 0
      SpriteDrawSetError("Sprite path test-only injected failure after a partial masked range.")
      ProcedureReturn #False
    EndIf
    If TestFailureStage = 4 And *Tally\Writes > 0
      SpriteDrawSetError("Sprite path test-only injected failure after the first sprite write.")
      ProcedureReturn #False
    EndIf
  Next

  dsCount = DrawSegFrameCount(*DrawSegs)
  If dsCount < 0
    SpriteDrawSetError("R_DrawMasked: drawseg count read failed: " + DrawSegsLastError())
    ProcedureReturn #False
  EndIf
  For dsIndex = dsCount - 1 To 0 Step -1
    If DrawSegFrameGetRecord(*DrawSegs, dsIndex, @record) = #False
      SpriteDrawSetError("R_DrawMasked: final sweep record read failed: " + DrawSegsLastError())
      ProcedureReturn #False
    EndIf
    If record\Masked <> 0
      pcBefore = *MaskedTally\ProcessedColumns
      scBefore = *MaskedTally\SkippedConsumed
      prBefore = *MaskedTally\ProcessedRecords
      If MaskedRenderSegRange(*DrawSegs, dsIndex, record\FirstX, record\LastX,
                              *Frame, *MaskedCache, *Table, *Colormap,
                              *MaskedOverlay, *MaskedTally) = #False
        SpriteDrawSetError("R_DrawMasked: final masked sweep failed: " +
                           MaskedDrawLastError())
        ProcedureReturn #False
      EndIf
      *Tally\MaskedFinalCalls + 1
      *Tally\MaskedFinalColumns + (*MaskedTally\ProcessedColumns - pcBefore)
      *Tally\MaskedFinalConsumed + (*MaskedTally\SkippedConsumed - scBefore)
      If TestFailureStage = 5
        SpriteDrawSetError("Sprite path test-only injected failure during the final masked sweep.")
        ProcedureReturn #False
      EndIf
    EndIf
  Next
  *Tally\MaskedSkippedConsumed = *MaskedTally\SkippedConsumed
  gSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

#SPRITEDRAW_ConfigMagic = $53524331
#SPRITEDRAW_ResultMagic = $53525231

Structure SpriteRenderConfig
  Magic.l
  Ready.l
  Enabled.l
  *Catalog.SpriteCatalog
  ; Internal test-only late-failure stages. 0 = normal; the CLI never sets this.
  TestFailureStage.l
  ; Internal test-only ordered fuzz-write probe; null in normal rendering.
  *FuzzProbe.SpriteFuzzProbe
EndStructure

Structure SpriteRenderResult
  Magic.l
  Ready.l
  Enabled.l
  World.WorldThingsResult
  Visits.WorldSectorVisits
  Visible.SpriteVisSet
  Cache.SpritePatchCache
  Context.SpriteDrawContext
  DrawTally.SpriteDrawTally
EndStructure

Global gSpriteRender_LastError.s = ""

Procedure SpriteRenderSetError(Message.s)
  gSpriteRender_LastError = Message
EndProcedure

Procedure.s SpriteRenderLastError()
  ProcedureReturn gSpriteRender_LastError
EndProcedure

Procedure.i SpriteFuzzProbeIsValid(*Probe.SpriteFuzzProbe)
  ProcedureReturn Bool(*Probe <> 0 And *Probe\Magic = #SPRITEDRAW_FuzzProbeMagic And
                        *Probe\Ready <> 0)
EndProcedure

Procedure.i SpriteFuzzProbeInit(*Probe.SpriteFuzzProbe)
  If *Probe = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Probe, Int(SizeOf(SpriteFuzzProbe)), 0)
  *Probe\Magic = #SPRITEDRAW_FuzzProbeMagic
  *Probe\Ready = 1
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteRenderConfigIsValid(*Config.SpriteRenderConfig)
  ProcedureReturn Bool(*Config <> 0 And *Config\Magic = #SPRITEDRAW_ConfigMagic And
                        *Config\Ready <> 0)
EndProcedure

Procedure.i SpriteRenderConfigInit(*Config.SpriteRenderConfig, Enabled.i,
                                   *Catalog.SpriteCatalog)
  If *Config = 0
    SpriteRenderSetError("Sprite render config pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Config\Magic <> 0 And *Config\Magic <> #SPRITEDRAW_ConfigMagic
    SpriteRenderSetError("Sprite render config has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If Enabled <> 0 And (*Catalog = 0 Or *Catalog\Magic <> #SPRITE_CatalogMagic)
    SpriteRenderSetError("Sprite render config requires an initialized sprite catalog.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Config, Int(SizeOf(SpriteRenderConfig)), 0)
  *Config\Magic = #SPRITEDRAW_ConfigMagic
  *Config\Ready = 1
  *Config\Enabled = Bool(Enabled <> 0)
  *Config\Catalog = *Catalog
  *Config\TestFailureStage = 0
  gSpriteRender_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpriteRenderResultIsValid(*Result.SpriteRenderResult)
  ProcedureReturn Bool(*Result <> 0 And *Result\Magic = #SPRITEDRAW_ResultMagic)
EndProcedure

Procedure.i SpriteRenderResultReset(*Result.SpriteRenderResult)
  If *Result = 0
    SpriteRenderSetError("Sprite render result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Result\Magic = #SPRITEDRAW_ResultMagic
    WorldThingsReset(@*Result\World)
    WorldSectorVisitsReset(@*Result\Visits)
    SpriteVisSetReset(@*Result\Visible)
    SpritePatchCacheReset(@*Result\Cache)
    SpriteDrawContextReset(@*Result\Context)
    SpriteDrawTallyReset(@*Result\DrawTally)
  ElseIf *Result\Magic <> 0
    SpriteRenderSetError("Sprite render result has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Result, Int(SizeOf(SpriteRenderResult)), 0)
  *Result\Magic = #SPRITEDRAW_ResultMagic
  ProcedureReturn #True
EndProcedure

#SPRITEDRAW_StatsMagic = $53525331

Structure SpriteRenderStats
  Magic.l
  Ready.l
  Enabled.l
  Things.l
  Admitted.l
  Listed.l
  FilteredStart.l
  FilteredDeathmatch.l
  FilteredMultiplayer.l
  FilteredSkill.l
  FilteredNoSector.l
  RejectedNonpositive.l
  RejectedCommercialOnly.l
  SectorVisits.l
  UniqueSectors.l
  DuplicateVisits.l
  ZeroSpanVisits.l
  Projected.l
  Visible.l
  RejectedNear.l
  RejectedSide.l
  RejectedOffRight.l
  RejectedOffLeft.l
  RejectedEmpty.l
  RejectedBadScale.l
  RequestCount.l
  FrameSetCount.l
  CacheCount.l
  CachePosts.l
  CacheColumnBytes.q
  CachePostBytes.q
  CacheDataBytes.q
  CachePeakBytes.q
  CacheAllocations.l
  Drawn.l
  Empty.l
  ProcessedColumns.l
  Posts.l
  PostRows.l
  Writes.l
  UniquePixels.l
  RepeatedWrites.l
  FullbrightPixels.l
  FuzzPixels.l
  ClippedPosts.l
  EmptyPosts.l
  OffscreenRows.l
  ClampedRows.l
  OutOfPostSamples.l
  DrawsegsScanned.l
  TopAssigned.l
  BottomAssigned.l
  TieSideChecks.l
  TieSideTrue.l
  TieSideFalse.l
  MaskedPartialCalls.l
  MaskedPartialColumns.l
  MaskedPartialConsumed.l
  MaskedFinalCalls.l
  MaskedFinalColumns.l
  MaskedFinalConsumed.l
  MaskedSkippedConsumed.l
  OverlayBytes.q
  UnionUnique.l
  MaskedIntersection.l
  OutsideDiff.l
  MaskErrors.l
  ChangedBytes.l
  UnionAllocations.l
  WorkBytes.q
  Allocations.l
EndStructure

CompilerEndIf
