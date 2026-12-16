; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-03 masked post rasterizer and R_RenderMaskedSegRange-equivalent. The post
; primitive is deliberately sprite-agnostic so a future M4-04 pass can reuse it.
;
; Source correspondence:
;   r_things.c R_DrawMaskedColumn: basetexturemid saved, per-post
;     topscreen = sprtopscreen + spryscale*topdelta;
;     bottomscreen = topscreen + spryscale*length;
;     dc_yl = (topscreen+FRACUNIT-1)>>FRACBITS;
;     dc_yh = (bottomscreen-1)>>FRACBITS;
;     clip to mfloorclip-1 / mceilingclip+1, then dc_texturemid = base -
;     (topdelta<<FRACBITS) and R_DrawColumn's frac/%127 sampling relative to the
;     post payload.
;   r_segs.c R_RenderMaskedSegRange: spryscale = scale1+(x1-ds.x1)*scalestep,
;     scale advanced at every x, consumed maskedtexturecol columns skipped,
;     walllights selected by front light + orientation, dc_iscale unsigned
;     reciprocal, texturemid from min/max sector heights and rowoffset.
;
; Direct raw PATCH columns use the exact post-relative &127 sample with a bounded
; length check; a sample outside the post is clamped to the last payload byte and
; counted (the original could read padding/adjacent memory there). Composed
; fallback runs use a documented safe linear run-relative row instead of &127, so
; a long nonclassic run is not artificially limited to 128 rows.
;
; Transparency is binary: only opaque post/run payload bytes are written. Holes
; never read COLORMAP or write a substitute palette index. Palette 0 and 255 are
; ordinary opaque source values. Saved clip snapshots are never mutated; only the
; per-column pending state changes from pending to consumed.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_MASKEDDRAW_PBI, #PB_Constant) = 0

#DOOMPB_MASKEDDRAW_PBI = 1

XIncludeFile "../Graphics/FrameBuffer.pbi"
XIncludeFile "../Graphics/Colormap.pbi"
XIncludeFile "WallTextureMapping.pbi"
XIncludeFile "WallLighting.pbi"
XIncludeFile "DrawSegs.pbi"
XIncludeFile "MaskedTextureCache.pbi"

#MASKEDDRAW_TallyMagic = $4D445431
#MASKEDDRAW_ConfigMagic = $4D444331
#MASKEDDRAW_ProbeMagic = $4D505231
#MASKEDDRAW_ViewWidth = #PROJ_VIEWWIDTH
#MASKEDDRAW_ViewHeight = #PROJ_VIEWHEIGHT
#MASKEDDRAW_PixelCount = #MASKEDDRAW_ViewWidth * #MASKEDDRAW_ViewHeight
#MASKEDDRAW_CenterY = #PROJ_CENTERY

; Internal test-only probe: captures immutable masked drawseg metadata, raw
; texture columns and saved clip columns before the overlay sweep so an
; independent harness can re-derive expected rows from raw PATCH posts and
; COLORMAP bytes. It is never referenced by the CLI and owns only its snapshot.
Structure MaskedProbeColumn
  RawColumn.l
  TopClip.l
  BottomClip.l
EndStructure

Structure MaskedProbeRecord
  CatalogIndex.l
  TextureMid.l
  LightNum.l
  Scale1.l
  ScaleStep.l
  FirstX.l
  LastX.l
  Width.l
  WidthMask.l
  Height.l
  ShortHeight.l
  ColumnOffset.l
  ColumnCount.l
EndStructure

Structure MaskedRenderProbe
  Magic.l
  Ready.l
  RecordCount.l
  RecordCapacity.l
  ColumnCount.l
  ColumnCapacity.l
  BaseHash.q
  FinalHash.q
  *Records.MaskedProbeRecord
  *Columns.MaskedProbeColumn
  Allocations.l
EndStructure

Structure MaskedRenderConfig
  Magic.l
  Ready.l
  Enabled.l
  ; Internal test-only late-failure stage. 0 = normal; 1 = fail after the base
  ; wall/plane/sky pass; 2 = fail after the first masked overlay record. The CLI
  ; never sets this field; it exists only for transactional test harnesses.
  TestFailureStage.l
  ; Optional internal test-only probe snapshot; null in normal rendering.
  *Probe.MaskedRenderProbe
EndStructure

#MASKEDDRAW_OutOfPostCapacity = 16

; Bounded inline diagnostic sample record; no heap allocation. Recorded only
; when the safe payload clamp fires (rare) and retained in PlaneRenderResult so
; audit harnesses can independently replay the raw PATCH byte arithmetic.
Structure MaskedOutOfPostSample
  X.l
  Y.l
  PostIndex.l
  TopDelta.l
  Length.l
  DataOffset.l
  Scale.l
  IScale.l
  TextureMid.l
  DcTextureMid.l
  Row.l
  Frac.l
  Row128.l
  Sample.l
  Kind.l
  WrappedColumn.l
  SourceByte.l
  MappedByte.l
  LightNum.l
  ScaleIndex.l
  MapIndex.l
EndStructure

Structure MaskedDrawTally
  Magic.l
  ProcessedRecords.l
  ProcessedColumns.l
  SkippedConsumed.l
  EmptyColumns.l
  Posts.l
  PostRows.l
  Writes.l
  UniquePixels.l
  RepeatedWrites.l
  OutOfPostSamples.l
  ClippedPosts.l
  ClampedRows.l
  OffscreenRows.l
  OutOfPostRecordCount.l
  OutOfPostRecords.MaskedOutOfPostSample[#MASKEDDRAW_OutOfPostCapacity]
EndStructure

Global gMaskedDraw_LastError.s = ""

Procedure MaskedDrawSetError(Message.s)
  gMaskedDraw_LastError = Message
EndProcedure

Procedure.s MaskedDrawLastError()
  ProcedureReturn gMaskedDraw_LastError
EndProcedure

Procedure.i MaskedRenderConfigIsValid(*Config.MaskedRenderConfig)
  ProcedureReturn Bool(*Config <> 0 And *Config\Magic = #MASKEDDRAW_ConfigMagic And
                        *Config\Ready <> 0)
EndProcedure

Procedure.i MaskedRenderConfigInit(*Config.MaskedRenderConfig, Enabled.i)
  If *Config = 0
    MaskedDrawSetError("Masked render config pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Config\Magic <> 0 And *Config\Magic <> #MASKEDDRAW_ConfigMagic
    MaskedDrawSetError("Masked render config has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Config, Int(SizeOf(MaskedRenderConfig)), 0)
  *Config\Magic = #MASKEDDRAW_ConfigMagic
  *Config\Ready = 1
  *Config\Enabled = Bool(Enabled <> 0)
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure


; ---------------------------------------------------------------------------
; Internal test-only masked overlay probe
; ---------------------------------------------------------------------------

Procedure.i MaskedRenderProbeIsValid(*Probe.MaskedRenderProbe)
  ProcedureReturn Bool(*Probe <> 0 And *Probe\Magic = #MASKEDDRAW_ProbeMagic And
                        *Probe\Ready <> 0)
EndProcedure

Procedure.i MaskedRenderProbeRelease(*Probe.MaskedRenderProbe)
  If *Probe = 0
    MaskedDrawSetError("Masked render probe pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Probe\Magic <> 0 And *Probe\Magic <> #MASKEDDRAW_ProbeMagic
    MaskedDrawSetError("Masked render probe has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If *Probe\Records <> 0
    FreeMemory(*Probe\Records)
  EndIf
  If *Probe\Columns <> 0
    FreeMemory(*Probe\Columns)
  EndIf
  FillMemory(*Probe, Int(SizeOf(MaskedRenderProbe)), 0)
  *Probe\Magic = #MASKEDDRAW_ProbeMagic
  *Probe\Ready = 1
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedRenderProbeInit(*Probe.MaskedRenderProbe)
  If *Probe = 0
    MaskedDrawSetError("Masked render probe pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Probe\Magic <> 0 And *Probe\Magic <> #MASKEDDRAW_ProbeMagic
    MaskedDrawSetError("Masked render probe has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If *Probe\Records <> 0 Or *Probe\Columns <> 0
    MaskedDrawSetError("Masked render probe has unexplained owned pointers.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Probe, Int(SizeOf(MaskedRenderProbe)), 0)
  *Probe\Magic = #MASKEDDRAW_ProbeMagic
  *Probe\Ready = 1
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; Allocates the snapshot arrays for one frame. Capacity comes from the prepared
; drawseg frame, so no masked records/columns can appear after this point.
Procedure.i MaskedRenderProbeBegin(*Probe.MaskedRenderProbe,
                                   RecordCapacity.l, ColumnCapacity.l)
  Protected recordBytes.q
  Protected columnBytes.q

  MaskedDrawSetError("")
  If MaskedRenderProbeIsValid(*Probe) = #False
    MaskedDrawSetError("Masked render probe is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Probe\Records <> 0 Or *Probe\Columns <> 0
    MaskedDrawSetError("Masked render probe already owns a snapshot.")
    ProcedureReturn #False
  EndIf
  If RecordCapacity < 0 Or ColumnCapacity < 0
    MaskedDrawSetError("Masked render probe capacity is negative.")
    ProcedureReturn #False
  EndIf
  recordBytes.q = Int(RecordCapacity) * SizeOf(MaskedProbeRecord)
  columnBytes.q = Int(ColumnCapacity) * SizeOf(MaskedProbeColumn)
  If RecordCapacity > 0
    *Probe\Records = AllocateMemory(recordBytes.q)
    If *Probe\Records = 0
      MaskedDrawSetError("Out of memory for the masked probe record snapshot.")
      ProcedureReturn #False
    EndIf
    FillMemory(*Probe\Records, Int(recordBytes.q), 0)
    *Probe\Allocations + 1
  EndIf
  If ColumnCapacity > 0
    *Probe\Columns = AllocateMemory(columnBytes.q)
    If *Probe\Columns = 0
      If *Probe\Records <> 0
        FreeMemory(*Probe\Records)
        *Probe\Records = 0
        *Probe\Allocations - 1
      EndIf
      MaskedDrawSetError("Out of memory for the masked probe column snapshot.")
      ProcedureReturn #False
    EndIf
    FillMemory(*Probe\Columns, Int(columnBytes.q), 0)
    *Probe\Allocations + 1
  EndIf
  *Probe\RecordCapacity = RecordCapacity
  *Probe\ColumnCapacity = ColumnCapacity
  *Probe\RecordCount = 0
  *Probe\ColumnCount = 0
  *Probe\BaseHash = 0
  *Probe\FinalHash = 0
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; Copies one masked drawseg's immutable metadata plus every raw texture column
; and saved clip column. Must run before the overlay consumes the columns.
Procedure.i MaskedRenderProbeCapture(*Probe.MaskedRenderProbe,
                                     *DrawSegs.DrawSegFrame, DsIndex.l)
  Protected record.DrawSegRecord
  Protected *snapshot.MaskedProbeRecord
  Protected *column.MaskedProbeColumn
  Protected cell.l
  Protected rawColumn.l = 0
  Protected state.l = 0
  Protected topClip.l = 0
  Protected bottomClip.l = 0

  MaskedDrawSetError("")
  If MaskedRenderProbeIsValid(*Probe) = #False
    MaskedDrawSetError("Masked render probe is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Probe\RecordCount >= *Probe\RecordCapacity
    MaskedDrawSetError("Masked render probe record capacity was exceeded.")
    ProcedureReturn #False
  EndIf
  If DrawSegFrameGetRecord(*DrawSegs, DsIndex, @record) = #False
    MaskedDrawSetError("Masked render probe record read failed: " + DrawSegsLastError())
    ProcedureReturn #False
  EndIf
  If record\Masked = 0
    MaskedDrawSetError("Masked render probe was offered a non-masked record.")
    ProcedureReturn #False
  EndIf
  If record\MaskedColumnCount < 0 Or
     *Probe\ColumnCount + record\MaskedColumnCount > *Probe\ColumnCapacity
    MaskedDrawSetError("Masked render probe column capacity was exceeded.")
    ProcedureReturn #False
  EndIf
  *snapshot = *Probe\Records + Int(*Probe\RecordCount) * SizeOf(MaskedProbeRecord)
  *snapshot\CatalogIndex = record\MaskedCatalogIndex
  *snapshot\TextureMid = record\MaskedTextureMid
  *snapshot\LightNum = record\LightNum
  *snapshot\Scale1 = record\Scale1
  *snapshot\ScaleStep = record\ScaleStep
  *snapshot\FirstX = record\FirstX
  *snapshot\LastX = record\LastX
  *snapshot\Width = record\MaskedWidth
  *snapshot\WidthMask = record\MaskedWidthMask
  *snapshot\Height = record\MaskedHeight
  *snapshot\ShortHeight = record\MaskedShortHeight
  *snapshot\ColumnOffset = *Probe\ColumnCount
  *snapshot\ColumnCount = record\MaskedColumnCount
  For cell = 0 To record\MaskedColumnCount - 1
    If DrawSegFrameGetMaskedColumn(*DrawSegs, DsIndex, record\FirstX + cell,
                                   @rawColumn, @state) = #False
      MaskedDrawSetError("Masked render probe raw column read failed: " + DrawSegsLastError())
      ProcedureReturn #False
    EndIf
    If state <> #DRAWSEGS_PendingColumn
      MaskedDrawSetError("Masked render probe captured a non-pending column.")
      ProcedureReturn #False
    EndIf
    If DrawSegFrameGetClipColumn(*DrawSegs, DsIndex, record\FirstX + cell,
                                 @topClip, @bottomClip) = #False
      MaskedDrawSetError("Masked render probe clip read failed: " + DrawSegsLastError())
      ProcedureReturn #False
    EndIf
    *column = *Probe\Columns + Int(*Probe\ColumnCount + cell) * SizeOf(MaskedProbeColumn)
    *column\RawColumn = rawColumn
    *column\TopClip = topClip
    *column\BottomClip = bottomClip
  Next
  *Probe\ColumnCount + record\MaskedColumnCount
  *Probe\RecordCount + 1
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedRenderProbeSetHashes(*Probe.MaskedRenderProbe,
                                       BaseHash.q, FinalHash.q)
  If MaskedRenderProbeIsValid(*Probe) = #False
    MaskedDrawSetError("Masked render probe is not initialized.")
    ProcedureReturn #False
  EndIf
  *Probe\BaseHash = BaseHash
  *Probe\FinalHash = FinalHash
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedRenderProbeGetRecord(*Probe.MaskedRenderProbe, Index.l,
                                       *Record.MaskedProbeRecord)
  If MaskedRenderProbeIsValid(*Probe) = #False Or *Record = 0 Or
     Index < 0 Or Index >= *Probe\RecordCount
    MaskedDrawSetError("Masked probe record access is outside the snapshot.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Probe\Records + Int(Index) * SizeOf(MaskedProbeRecord), *Record,
             Int(SizeOf(MaskedProbeRecord)))
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedRenderProbeGetColumn(*Probe.MaskedRenderProbe, Index.l,
                                       *Column.MaskedProbeColumn)
  If MaskedRenderProbeIsValid(*Probe) = #False Or *Column = 0 Or
     Index < 0 Or Index >= *Probe\ColumnCount
    MaskedDrawSetError("Masked probe column access is outside the snapshot.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*Probe\Columns + Int(Index) * SizeOf(MaskedProbeColumn), *Column,
             Int(SizeOf(MaskedProbeColumn)))
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedDrawTallyReset(*Tally.MaskedDrawTally)
  If *Tally = 0
    MaskedDrawSetError("Masked draw tally pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Tally\Magic <> 0 And *Tally\Magic <> #MASKEDDRAW_TallyMagic
    MaskedDrawSetError("Masked draw tally has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Tally, Int(SizeOf(MaskedDrawTally)), 0)
  *Tally\Magic = #MASKEDDRAW_TallyMagic
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; R_DrawMaskedColumn-equivalent post primitive
; ---------------------------------------------------------------------------

; Draws one masked texture column for a single screen x. ClipTop/ClipBottom are
; the exact saved drawseg values (mceilingclip/mfloorclip). Returns #False only
; for invalid inputs/diagnostics; fully clipped/empty columns return #True.
Procedure.i MaskedDrawColumn(*FrameBuffer.FrameBuffer,
                             *Entry.MaskedTextureEntry,
                             *Table.WallScalelightTable,
                             *Colormap.ColormapSet,
                             WrappedColumn.l,
                             Scale.l,
                             TextureMid.l,
                             LightNum.l,
                             ClipTop.l,
                             ClipBottom.l,
                             X.l,
                             *Coverage.Byte,
                             *Tally.MaskedDrawTally)
  Protected kind.l = 0
  Protected postCount.l = 0
  Protected firstPost.l = 0
  Protected columnData.l = 0
  Protected scaleIndex.l = 0
  Protected iScale.l = 0
  Protected sprTopScreen.l = 0
  Protected postIndex.l
  Protected topDelta.l = 0
  Protected length.l = 0
  Protected dataOffset.l = 0
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected frac.l = 0
  Protected row.l
  Protected sample.l
  Protected sourceByte.l = 0
  Protected mappedIndex.l = 0
  Protected planeOffset.q
  Protected rowWidth.l
  Protected clamped.l = #False
  Protected clipped.l = #False
  Protected wroteRow.i
  Protected row128.l
  Protected rawSample.l
  Protected *sampleRec.MaskedOutOfPostSample

  MaskedDrawSetError("")
  If *FrameBuffer = 0 Or *FrameBuffer\Magic <> #FRAMEBUFFER_Magic Or
     *FrameBuffer\Width <> #MASKEDDRAW_ViewWidth Or
     *FrameBuffer\Height <> #MASKEDDRAW_ViewHeight Or
     *FrameBuffer\PixelCount <> #MASKEDDRAW_PixelCount Or *FrameBuffer\Pixels = 0
    MaskedDrawSetError("Masked column draw: framebuffer is not the canonical 320x200 plane.")
    ProcedureReturn #False
  EndIf
  If *Entry = 0 Or *Entry\Width <= 0 Or *Entry\Height <= 0 Or
     *Entry\WidthMask < 0 Or *Entry\WidthMask >= *Entry\Width
    MaskedDrawSetError("Masked column draw: masked texture entry is not initialized.")
    ProcedureReturn #False
  EndIf
  If WrappedColumn < 0 Or WrappedColumn >= *Entry\Width
    MaskedDrawSetError("Masked column draw: wrapped texture column is outside the entry width.")
    ProcedureReturn #False
  EndIf
  If X < 0 Or X > #MASKEDDRAW_ViewWidth - 1
    MaskedDrawSetError("Masked column draw: screen x is outside the canonical frame.")
    ProcedureReturn #False
  EndIf
  If *Coverage = 0 Or *Tally = 0 Or *Tally\Magic <> #MASKEDDRAW_TallyMagic
    MaskedDrawSetError("Masked column draw: coverage/tally is not initialized.")
    ProcedureReturn #False
  EndIf
  If WallLightingScaleIndexChecked(Scale, @scaleIndex) = #False
    MaskedDrawSetError("Masked column draw scale index failed: " + WallLightingLastError())
    ProcedureReturn #False
  EndIf
  If WallTextureIscaleChecked(Scale, @iScale) = #False
    MaskedDrawSetError("Masked column draw iscale failed: " + WallTextureMappingLastError())
    ProcedureReturn #False
  EndIf
  If LightNum < 0 Or LightNum >= #LIGHT_LEVELS
    MaskedDrawSetError("Masked column draw light row is outside 0..15.")
    ProcedureReturn #False
  EndIf
  If MaskedTextureCacheColumnGet(*Entry, WrappedColumn, @kind, @postCount,
                                 @firstPost, @columnData) = #False
    MaskedDrawSetError("Masked column source access failed: " + MaskedTextureCacheLastError())
    ProcedureReturn #False
  EndIf

  sprTopScreen = WallFixedSubLow(#PROJ_CENTERYFIXED, FixedMul(TextureMid, Scale))
  rowWidth = Int(#MASKEDDRAW_ViewWidth)
  If postCount = 0
    *Tally\EmptyColumns + 1
    gMaskedDraw_LastError = ""
    ProcedureReturn #True
  EndIf

  For postIndex = 0 To postCount - 1
    If MaskedTextureCachePostGet(*Entry, firstPost + postIndex, @topDelta,
                                 @length, @dataOffset) = #False
      MaskedDrawSetError("Masked post access failed: " + MaskedTextureCacheLastError())
      ProcedureReturn #False
    EndIf
    *Tally\Posts + 1
    If length <= 0
      Continue
    EndIf
    clamped = #False
    postTop = WallFixedAddLow(sprTopScreen,
                              FixedWrap32Low(Int(Scale) * Int(topDelta)))
    postBottom = WallFixedAddLow(postTop,
                                 FixedWrap32Low(Int(Scale) * Int(length)))
    yl = WallFixedAddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
    yh = WallFixedSubLow(postBottom, 1) >> #FRACBITS

    clipped = #False
    If yh >= ClipBottom
      yh = ClipBottom - 1
      clipped = #True
    EndIf
    If yl <= ClipTop
      yl = ClipTop + 1
      clipped = #True
    EndIf
    If clipped
      *Tally\ClippedPosts + 1
    EndIf
    If yl < 0
      yl = 0
      clamped = #True
    EndIf
    If yh > #MASKEDDRAW_ViewHeight - 1
      yh = #MASKEDDRAW_ViewHeight - 1
      clamped = #True
    EndIf
    If clamped
      *Tally\ClampedRows + 1
    EndIf
    If yh < 0 Or yl > #MASKEDDRAW_ViewHeight - 1 Or yl > yh
      *Tally\OffscreenRows + 1
      Continue
    EndIf

    dcTextureMid = WallFixedSubLow(TextureMid, FixedWrap32Low(Int(topDelta) << #FRACBITS))
    If WallTextureFracChecked(dcTextureMid, yl, #MASKEDDRAW_CenterY, iScale, @frac) = #False
      MaskedDrawSetError("Masked post initial frac failed: " + WallTextureMappingLastError())
      ProcedureReturn #False
    EndIf

    For row = yl To yh
      row128 = 0
      rawSample = 0
      wroteRow = #False
      If kind = #MASKEDCACHE_KindDirect
        ; Exact source post-relative &127 sampling.
        row128 = WallTextureSourceRow128(frac)
        rawSample = row128
        sample = row128
        If sample >= length
          sample = length - 1
          *Tally\OutOfPostSamples + 1
          wroteRow = #True
        EndIf
      Else
        ; Safe non-vanilla fallback: linear run-relative row, bounded.
        rawSample = frac >> #FRACBITS
        sample = rawSample
        If sample < 0
          sample = 0
          *Tally\OutOfPostSamples + 1
          wroteRow = #True
        ElseIf sample >= length
          sample = length - 1
          *Tally\OutOfPostSamples + 1
          wroteRow = #True
        EndIf
      EndIf
      If MaskedTextureCacheDataByte(*Entry, dataOffset + sample, @sourceByte) = #False
        MaskedDrawSetError("Masked post payload sample failed: " + MaskedTextureCacheLastError())
        ProcedureReturn #False
      EndIf
      If WallLightingWallTexelChecked(*Colormap, *Table, LightNum, scaleIndex,
                                      sourceByte, @mappedIndex) = #False
        MaskedDrawSetError("Masked COLORMAP lookup failed: " + WallLightingLastError())
        ProcedureReturn #False
      EndIf
      If wroteRow <> 0 And *Tally\OutOfPostRecordCount < #MASKEDDRAW_OutOfPostCapacity
        *sampleRec = *Tally\OutOfPostRecords[*Tally\OutOfPostRecordCount]
        *sampleRec\X = X
        *sampleRec\Y = row
        *sampleRec\PostIndex = postIndex
        *sampleRec\TopDelta = topDelta
        *sampleRec\Length = length
        *sampleRec\DataOffset = dataOffset
        *sampleRec\Scale = Scale
        *sampleRec\IScale = iScale
        *sampleRec\TextureMid = TextureMid
        *sampleRec\DcTextureMid = dcTextureMid
        *sampleRec\Row = row
        *sampleRec\Frac = frac
        *sampleRec\Row128 = row128
        *sampleRec\Sample = sample
        *sampleRec\Kind = kind
        *sampleRec\WrappedColumn = WrappedColumn
        *sampleRec\SourceByte = sourceByte
        *sampleRec\MappedByte = mappedIndex
        *sampleRec\LightNum = LightNum
        *sampleRec\ScaleIndex = scaleIndex
        If WallLightingTableMapIndexChecked(*Table, LightNum, scaleIndex, @rawSample) = #False
          rawSample = -1
        EndIf
        *sampleRec\MapIndex = rawSample
        *Tally\OutOfPostRecordCount + 1
      EndIf
      If mappedIndex < 0 Or mappedIndex > 255
        MaskedDrawSetError("Masked mapped palette index is outside 0..255.")
        ProcedureReturn #False
      EndIf
      planeOffset.q = Int(row) * rowWidth + Int(X)
      If planeOffset.q < 0 Or planeOffset.q >= #MASKEDDRAW_PixelCount
        MaskedDrawSetError("Masked destination offset escaped the canonical plane.")
        ProcedureReturn #False
      EndIf
      PokeA(*FrameBuffer\Pixels + planeOffset.q, mappedIndex)
      If PeekA(*Coverage + planeOffset.q) = 0
        PokeA(*Coverage + planeOffset.q, 1)
        *Tally\UniquePixels + 1
      Else
        *Tally\RepeatedWrites + 1
      EndIf
      *Tally\Writes + 1
      *Tally\PostRows + 1
      frac = WallTextureFracAdvance(frac, iScale)
    Next row
  Next

  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; R_RenderMaskedSegRange-equivalent
; ---------------------------------------------------------------------------

; Renders an inclusive partial range of one owned drawseg. Every x advances the
; scale exactly once, even for already consumed or empty columns. A captured
; pending column is drawn and marked consumed exactly once; a consumed column is
; skipped without writing. Fully clipped/empty columns are still consumed.
Procedure.i MaskedRenderSegRange(*DrawSegs.DrawSegFrame, DsIndex.l,
                                 X1.l, X2.l,
                                 *FrameBuffer.FrameBuffer,
                                 *MaskedCache.MaskedTextureCache,
                                 *Table.WallScalelightTable,
                                 *Colormap.ColormapSet,
                                 *Coverage.Byte,
                                 *Tally.MaskedDrawTally)
  Protected record.DrawSegRecord
  Protected *entry.MaskedTextureEntry
  Protected scale.l
  Protected x.l
  Protected rawColumn.l = 0
  Protected state.l = 0
  Protected wrapped.l
  Protected topClip.l = 0
  Protected bottomClip.l = 0
  Protected delta.q
  Protected drawn.i

  MaskedDrawSetError("")
  If DrawSegFrameIsValid(*DrawSegs) = #False
    MaskedDrawSetError("Masked drawseg range: drawseg frame is not ready.")
    ProcedureReturn #False
  EndIf
  If *MaskedCache = 0 Or MaskedTextureCacheIsValid(*MaskedCache) = #False
    MaskedDrawSetError("Masked drawseg range: masked cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Table = 0 Or WallScalelightTableIsValid(*Table) = #False
    MaskedDrawSetError("Masked drawseg range: wall scalelight table is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Colormap = 0 Or *Colormap\Magic <> #COLORMAP_Magic Or
     WallLightingValidateColormap(*Colormap, 0) = #False
    MaskedDrawSetError("Masked drawseg range: COLORMAP is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Tally = 0 Or *Tally\Magic <> #MASKEDDRAW_TallyMagic
    MaskedDrawSetError("Masked drawseg range: tally is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Coverage = 0
    MaskedDrawSetError("Masked drawseg range: overlay coverage plane is null.")
    ProcedureReturn #False
  EndIf
  If DsIndex < 0 Or DsIndex >= *DrawSegs\Count Or *DrawSegs\Records = 0
    MaskedDrawSetError("Masked drawseg range: record index is outside the frame.")
    ProcedureReturn #False
  EndIf
  If DrawSegFrameGetRecord(*DrawSegs, DsIndex, @record) = #False
    ProcedureReturn #False
  EndIf
  If record\Masked = 0
    MaskedDrawSetError("Masked drawseg range: record has no masked middle texture.")
    ProcedureReturn #False
  EndIf
  If record\Complete = 0
    MaskedDrawSetError("Masked drawseg range: record capture is not complete.")
    ProcedureReturn #False
  EndIf
  If X1 < record\FirstX Or X2 > record\LastX Or X1 > X2 Or
     X1 < 0 Or X2 > #MASKEDDRAW_ViewWidth - 1
    MaskedDrawSetError("Masked drawseg range: inclusive range is outside the record/frame.")
    ProcedureReturn #False
  EndIf
  *entry = MaskedTextureCacheEntryPtr(*MaskedCache, record\MaskedCacheSlot)
  If *entry = 0
    MaskedDrawSetError("Masked drawseg range: cache entry is unavailable: " + MaskedTextureCacheLastError())
    ProcedureReturn #False
  EndIf
  If *entry\Width <> record\MaskedWidth Or *entry\Height <> record\MaskedHeight Or
     *entry\WidthMask <> record\MaskedWidthMask
    MaskedDrawSetError("Masked drawseg range: cache entry metadata disagrees with the drawseg.")
    ProcedureReturn #False
  EndIf

  delta.q = Int(X1 - record\FirstX) * Int(record\ScaleStep)
  scale = WallFixedAddLow(record\Scale1, FixedWrap32Low(delta))
  For x = X1 To X2
    If DrawSegFrameGetMaskedColumn(*DrawSegs, DsIndex, x, @rawColumn, @state) = #False
      ProcedureReturn #False
    EndIf
    Select state
      Case #DRAWSEGS_PendingColumn
        wrapped = rawColumn & record\MaskedWidthMask
        If wrapped < 0 Or wrapped >= record\MaskedWidth
          MaskedDrawSetError("Masked drawseg range: wrapped column escaped the texture width.")
          ProcedureReturn #False
        EndIf
        If DrawSegFrameGetClipColumn(*DrawSegs, DsIndex, x, @topClip, @bottomClip) = #False
          ProcedureReturn #False
        EndIf
        drawn = MaskedDrawColumn(*FrameBuffer, *entry, *Table, *Colormap,
                                 wrapped, scale,
                                 record\MaskedTextureMid, record\LightNum,
                                 topClip, bottomClip, x, *Coverage, *Tally)
        If drawn = #False
          MaskedDrawSetError("Masked drawseg range column failed: " + MaskedDrawLastError())
          ProcedureReturn #False
        EndIf
        If DrawSegFrameMarkConsumed(*DrawSegs, DsIndex, x) = #False
          ProcedureReturn #False
        EndIf
        *Tally\ProcessedColumns + 1
      Case #DRAWSEGS_PendingConsumed
        *Tally\SkippedConsumed + 1
      Default
        MaskedDrawSetError("Masked drawseg range: column pending state is uninitialized.")
        ProcedureReturn #False
    EndSelect
    scale = WallFixedAddLow(scale, record\ScaleStep)
  Next
  *Tally\ProcessedRecords + 1
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i MaskedDrawGetStats(*Tally.MaskedDrawTally,
                               *ProcessedRecords.Long, *ProcessedColumns.Long,
                               *SkippedConsumed.Long, *EmptyColumns.Long,
                               *Posts.Long, *PostRows.Long, *Writes.Long,
                               *UniquePixels.Long, *RepeatedWrites.Long,
                               *OutOfPostSamples.Long, *ClippedPosts.Long,
                               *ClampedRows.Long, *OffscreenRows.Long)
  If *Tally = 0 Or *Tally\Magic <> #MASKEDDRAW_TallyMagic
    MaskedDrawSetError("Masked draw tally is not initialized.")
    ProcedureReturn #False
  EndIf
  If *ProcessedRecords <> 0
    PokeL(*ProcessedRecords, *Tally\ProcessedRecords)
  EndIf
  If *ProcessedColumns <> 0
    PokeL(*ProcessedColumns, *Tally\ProcessedColumns)
  EndIf
  If *SkippedConsumed <> 0
    PokeL(*SkippedConsumed, *Tally\SkippedConsumed)
  EndIf
  If *EmptyColumns <> 0
    PokeL(*EmptyColumns, *Tally\EmptyColumns)
  EndIf
  If *Posts <> 0
    PokeL(*Posts, *Tally\Posts)
  EndIf
  If *PostRows <> 0
    PokeL(*PostRows, *Tally\PostRows)
  EndIf
  If *Writes <> 0
    PokeL(*Writes, *Tally\Writes)
  EndIf
  If *UniquePixels <> 0
    PokeL(*UniquePixels, *Tally\UniquePixels)
  EndIf
  If *RepeatedWrites <> 0
    PokeL(*RepeatedWrites, *Tally\RepeatedWrites)
  EndIf
  If *OutOfPostSamples <> 0
    PokeL(*OutOfPostSamples, *Tally\OutOfPostSamples)
  EndIf
  If *ClippedPosts <> 0
    PokeL(*ClippedPosts, *Tally\ClippedPosts)
  EndIf
  If *ClampedRows <> 0
    PokeL(*ClampedRows, *Tally\ClampedRows)
  EndIf
  If *OffscreenRows <> 0
    PokeL(*OffscreenRows, *Tally\OffscreenRows)
  EndIf
  gMaskedDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
