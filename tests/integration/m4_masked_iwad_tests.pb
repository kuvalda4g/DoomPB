; -----------------------------------------------------------------------------
; DoomPB - M4-03 optional real-IWAD masked overlay integration (DI04)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional harness; first argument is a legal owner IWAD path. Read-only.
; For E1M1/E1M2/E4M1/E1M6 it renders the unchanged sky-enabled base frame and
; the M4-03 masked frame from the identical player-one camera, then verifies:
;   - both frames succeed and the masked base hash equals the base frame;
;   - every masked cell is captured and consumed exactly once, nothing pending;
;   - writes equal unique plus repeated overlay pixels;
;   - no byte changed outside the overlay coverage mask;
;   - base layer intersections sum to the unique overlay pixels;
;   - repeated masked frames are byte-identical and reset/reload clean;
;   - owner IWAD size/MD5 unchanged before/after.
; The bounded E1M6 heading-0 view also gets an internal test-only snapshot that
; replays direct columns from raw TEXTURE1/TEXTURE2 patch definitions, raw PATCH
; posts and raw COLORMAP bytes (opaque texels, transparent holes, clip
; boundaries). The probe has no CLI entry point.
;
; Only coarse counts and hashes are printed; no payload, pixel, texture,
; coordinate or capture data is stored or committed. Without an argument:
; NOT RUN, 0 cases/assertions, exit 0.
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

#DI04_FNV_Offset = -3750763034362895579
#DI04_FNV_Prime = 1099511628211
#DI04_Md5MaxBytes = 268435456
#DI04_FramePixels = 64000
#DI04_KnownIwadSize = 12408292
#DI04_KnownIwadMd5 = "c4fe9fd920207691a9f493668e0a2083"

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
  Protected hash.q = #DI04_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> 320 Or *Frame\Height <> 200 Or
     *Frame\PixelCount <> #DI04_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #DI04_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #DI04_FNV_Prime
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
  If fileSize <= 0 Or fileSize > #DI04_Md5MaxBytes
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
; Independent raw masked-sample verification
; ---------------------------------------------------------------------------

#DI04_ColComposite = 0
#DI04_ColDirect = 1

; Local 32-bit wrap helpers keep the independent sampler free of the renderer's
; masked draw/cache routines; only WAD bytes, raw TEXTURE/PATCH layouts, raw
; COLORMAP and the captured probe metadata are consumed here.
Procedure.q Di04Wrap32(Value.q)
  Protected low.q = Value & $FFFFFFFF

  If low >= $80000000
    low = low - $100000000
  EndIf
  ProcedureReturn low
EndProcedure

Procedure.l Di04AddLow(A.l, B.l)
  Protected wideA.q = A
  Protected wideB.q = B

  ProcedureReturn Di04Wrap32(wideA + wideB)
EndProcedure

Procedure.l Di04SubLow(A.l, B.l)
  Protected wideA.q = A
  Protected wideB.q = B

  ProcedureReturn Di04Wrap32(wideA - wideB)
EndProcedure

Procedure.l Di04FixedMul(A.l, B.l)
  Protected wideA.q = A
  Protected wideB.q = B
  Protected product.q = wideA * wideB

  ProcedureReturn Di04Wrap32(product >> #FRACBITS)
EndProcedure

Procedure.l Di04ReadI16(*Raw.Byte, Offset.i)
  Protected unsigned.q = EndianReadU16LE(*Raw, Offset)

  If unsigned >= 32768
    ProcedureReturn unsigned - 65536
  EndIf
  ProcedureReturn unsigned
EndProcedure

; Returns #DI04_ColDirect only when the raw TEXTURE definition has exactly one
; patch covering this column and that patch resolves to a real lump (> 0). All
; other shapes are composite/fallback and are counted but not sampled directly.
Procedure.i Di04ClassifyColumn(*Catalog.TextureCatalog, TextureIndex.l,
                               Wrapped.l, *PatchLump.Long, *LocalColumn.Long,
                               *PatchWidth.Long)
  Protected width.l = 0
  Protected height.l = 0
  Protected masked.l = 0
  Protected columnDirectory.l = 0
  Protected patchCount.l = 0
  Protected sourceKind.l = 0
  Protected patchIndex.i
  Protected originX.l = 0
  Protected originY.l = 0
  Protected pnameIndex.l = 0
  Protected stepDir.l = 0
  Protected colorMap.l = 0
  Protected resolved.l
  Protected lumpSize.q
  Protected patchW.l
  Protected *head.Byte = 0
  Protected coverCount.l = 0
  Protected coverOrigin.l = 0
  Protected coverWidth.l = 0
  Protected coverLump.l = -1

  If TextureCatalogGetProperties(*Catalog, TextureIndex, @width, @height,
                                 @masked, @columnDirectory, @patchCount,
                                 @sourceKind) = #False
    ProcedureReturn #DI04_ColComposite
  EndIf
  If Wrapped < 0 Or Wrapped >= width
    ProcedureReturn #DI04_ColComposite
  EndIf
  For patchIndex = 0 To patchCount - 1
    If TextureCatalogGetPatch(*Catalog, TextureIndex, patchIndex,
                              @originX, @originY, @pnameIndex, @stepDir,
                              @colorMap) = #False
      ProcedureReturn #DI04_ColComposite
    EndIf
    resolved = TextureCatalogGetResolvedPatchLump(*Catalog, TextureIndex, patchIndex)
    If resolved < 0
      ProcedureReturn #DI04_ColComposite
    EndIf
    lumpSize.q = WADLumpSize(resolved)
    If lumpSize.q < 8
      ProcedureReturn #DI04_ColComposite
    EndIf
    *head = AllocateMemory(lumpSize.q)
    If *head = 0
      ProcedureReturn #DI04_ColComposite
    EndIf
    If WADReadLump(resolved, *head, lumpSize.q) = #False
      FreeMemory(*head)
      ProcedureReturn #DI04_ColComposite
    EndIf
    patchW = Di04ReadI16(*head, 0)
    FreeMemory(*head)
    If patchW <= 0
      ProcedureReturn #DI04_ColComposite
    EndIf
    If Wrapped >= originX And Wrapped < originX + patchW
      coverCount + 1
      coverOrigin = originX
      coverWidth = patchW
      coverLump = resolved
    EndIf
  Next
  If coverCount <> 1 Or coverLump <= 0
    ProcedureReturn #DI04_ColComposite
  EndIf
  *PatchLump\l = coverLump
  *LocalColumn\l = Wrapped - coverOrigin
  *PatchWidth\l = coverWidth
  ProcedureReturn #DI04_ColDirect
EndProcedure

; Re-derives one direct column's writes from raw PATCH posts and raw COLORMAP,
; updating the independent expected frame and last-writer map. Returns the
; number of written rows, or -1 on a checked parse failure.
Procedure.i Di04ApplyDirectColumn(*Probe.MaskedRenderProbe, RecordIndex.l,
                                  *Record.MaskedProbeRecord,
                                  *Column.MaskedProbeColumn, X.l,
                                  *Catalog.TextureCatalog, *RawColormap.Byte,
                                  ColormapSize.q,
                                  *ExpectedFrame.Byte, *LastWriter.Long)
  Protected wrapped.l
  Protected scale.l
  Protected scaleIndex.l
  Protected mapIndex.l
  Protected patchLump.l = 0
  Protected localColumn.l = 0
  Protected patchWidth.l = 0
  Protected *patch.Byte = 0
  Protected lumpSize.q
  Protected patchHeight.l
  Protected columnOffset.l
  Protected cursor.q
  Protected topDelta.l
  Protected length.l
  Protected payload.q
  Protected sprTopScreen.l
  Protected postTop.l
  Protected postBottom.l
  Protected ylRaw.l
  Protected yhRaw.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected iscale.q
  Protected iScaleValue.l
  Protected frac.l
  Protected row.l
  Protected sample.l
  Protected sourceByte.l
  Protected expectedByte.l
  Protected pixel.q
  Protected written.l = 0
  Protected delta.q

  If Di04ClassifyColumn(*Catalog, *Record\CatalogIndex,
                        *Column\RawColumn & *Record\WidthMask,
                        @patchLump, @localColumn, @patchWidth) <> #DI04_ColDirect
    ProcedureReturn 0
  EndIf
  scale = Di04AddLow(*Record\Scale1,
                     Di04Wrap32(Int(X - *Record\FirstX) * Int(*Record\ScaleStep)))
  If scale < 2
    ProcedureReturn -1
  EndIf
  iscale.q = $FFFFFFFF / Int(scale)
  If iscale.q <= 0 Or iscale.q > $7FFFFFFF
    ProcedureReturn -1
  EndIf
  iScaleValue = iscale.q
  scaleIndex = scale >> #LIGHT_SCALESHIFT
  If scaleIndex >= #LIGHT_MAXLIGHTSCALE
    scaleIndex = #LIGHT_MAXLIGHTSCALE - 1
  EndIf
  mapIndex = (15 - *Record\LightNum) * 4 - scaleIndex / 2
  If mapIndex < 0
    mapIndex = 0
  ElseIf mapIndex > 31
    mapIndex = 31
  EndIf

  lumpSize.q = WADLumpSize(patchLump)
  If lumpSize.q < 8
    ProcedureReturn -1
  EndIf
  *patch = AllocateMemory(lumpSize.q)
  If *patch = 0
    ProcedureReturn -1
  EndIf
  If WADReadLump(patchLump, *patch, lumpSize.q) = #False
    FreeMemory(*patch)
    ProcedureReturn -1
  EndIf
  patchHeight = Di04ReadI16(*patch, 2)
  If patchHeight <= 0 Or localColumn < 0 Or localColumn >= patchWidth
    FreeMemory(*patch)
    ProcedureReturn -1
  EndIf
  columnOffset = EndianReadI32LE(*patch, 8 + localColumn * 4)
  If columnOffset < 8 + patchWidth * 4 Or columnOffset >= lumpSize.q
    FreeMemory(*patch)
    ProcedureReturn -1
  EndIf

  sprTopScreen = Di04SubLow(#PROJ_CENTERYFIXED,
                            Di04FixedMul(*Record\TextureMid, scale))
  cursor.q = columnOffset
  While cursor.q < lumpSize.q
    topDelta = PeekA(*patch + cursor.q)
    If topDelta = $FF
      Break
    EndIf
    If cursor.q + 2 >= lumpSize.q
      FreeMemory(*patch)
      ProcedureReturn -1
    EndIf
    length = PeekA(*patch + cursor.q + 1)
    payload.q = cursor.q + 3
    If payload.q + Int(length) + 1 > lumpSize.q
      FreeMemory(*patch)
      ProcedureReturn -1
    EndIf
    If length > 0
      postTop = Di04AddLow(sprTopScreen, Di04Wrap32(Int(scale) * Int(topDelta)))
      postBottom = Di04AddLow(postTop, Di04Wrap32(Int(scale) * Int(length)))
      ylRaw = Di04AddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
      yhRaw = Di04SubLow(postBottom, 1) >> #FRACBITS
      yl = ylRaw
      yh = yhRaw
      If yh >= *Column\BottomClip
        yh = *Column\BottomClip - 1
      EndIf
      If yl <= *Column\TopClip
        yl = *Column\TopClip + 1
      EndIf
      If yl < 0
        yl = 0
      EndIf
      If yh > 199
        yh = 199
      EndIf
      If yl <= yh
        dcTextureMid = Di04SubLow(*Record\TextureMid,
                                  Di04Wrap32(Int(topDelta) << #FRACBITS))
        frac = Di04AddLow(dcTextureMid,
                          Di04Wrap32(Int(yl - #PROJ_CENTERY) * iScaleValue))
        For row = yl To yh
          sample = (frac >> #FRACBITS) & 127
          If sample >= length
            sample = length - 1
          EndIf
          sourceByte = PeekA(*patch + payload.q + Int(sample))
          expectedByte = PeekA(*RawColormap + mapIndex * 256 + sourceByte)
          pixel.q = Int(row) * 320 + Int(X)
          PokeA(*ExpectedFrame + pixel.q, expectedByte)
          PokeL(*LastWriter + pixel.q * SizeOf(Long), RecordIndex)
          written + 1
          frac = Di04AddLow(frac, iScaleValue)
        Next
      EndIf
    EndIf
    cursor.q = payload.q + Int(length) + 1
  Wend

  FreeMemory(*patch)
  ProcedureReturn written
EndProcedure

; Verifies the captured E1M6 overlay against an independently parsed raw source.
; Every candidate pixel must either equal the raw COLORMAP result of the last
; direct writer or, for a transparent hole, equal the untouched base byte.
Procedure CheckProbeSamples(Name.s, *Probe.MaskedRenderProbe,
                            *Base.FrameBuffer, *Masked.FrameBuffer,
                            *Catalog.TextureCatalog,
                            *Result.PlaneRenderResult)
  Protected record.MaskedProbeRecord
  Protected column.MaskedProbeColumn
  Protected recordIndex.l
  Protected columnIndex.l
  Protected x.l
  Protected wrapped.l
  Protected patchLump.l = 0
  Protected localColumn.l = 0
  Protected patchWidth.l = 0
  Protected sourceKind.l
  Protected directColumns.l = 0
  Protected compositeColumns.l = 0
  Protected opaqueMatches.l = 0
  Protected holeMatches.l = 0
  Protected clipMatches.l = 0
  Protected sampleMismatches.l = 0
  Protected scale.l
  Protected scaleIndex.l
  Protected mapIndex.l
  Protected patchHeight.l
  Protected columnOffset.l
  Protected cursor.q
  Protected topDelta.l
  Protected length.l
  Protected payload.q
  Protected sprTopScreen.l
  Protected postTop.l
  Protected postBottom.l
  Protected ylRaw.l
  Protected yhRaw.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected iscale.q
  Protected iScaleValue.l
  Protected frac.l
  Protected row.l
  Protected sample.l
  Protected sourceByte.l
  Protected expectedByte.l
  Protected pixel.q
  Protected previousYh.l = -1000
  Protected gapY.l
  Protected *patch.Byte = 0
  Protected lumpSize.q
  Protected *rawColormap.Byte = 0
  Protected colormapLump.l
  Protected colormapSize.q
  Protected i.i
  Protected probeColumns.l = 0
  Protected Dim lastWriter.l(#DI04_FramePixels - 1)
  Protected Dim expectedFrame.a(#DI04_FramePixels - 1)
  Protected Dim unknownColumn.l(319)

  Check(Bool(MaskedRenderProbeIsValid(*Probe)), Name + " raw probe snapshot is initialized")
  If MaskedRenderProbeIsValid(*Probe) = #False
    ProcedureReturn
  EndIf
  Check(Bool(*Probe\BaseHash = FrameHash(*Base)),
        Name + " probe base hash equals the base frame")
  Check(Bool(*Probe\FinalHash = FrameHash(*Masked)),
        Name + " probe final hash equals the masked frame")
  Check(Bool(*Probe\RecordCount = *Result\DrawSegMaskedRecords),
        Name + " probe records equal the reported masked records")

  For i = 0 To #DI04_FramePixels - 1
    expectedFrame(i) = PeekA(*Base\Pixels + i)
    lastWriter(i) = -1
  Next
  For i = 0 To 319
    unknownColumn(i) = 0
  Next

  colormapLump = WADFindLump("COLORMAP")
  If colormapLump >= 0
    colormapSize = WADLumpSize(colormapLump)
    If colormapSize >= 34 * 256
      *rawColormap = AllocateMemory(colormapSize)
      If *rawColormap <> 0
        If WADReadLump(colormapLump, *rawColormap, colormapSize) = #False
          FreeMemory(*rawColormap)
          *rawColormap = 0
        EndIf
      EndIf
    EndIf
  EndIf
  Check(Bool(*rawColormap <> 0), Name + " independent raw COLORMAP lump loaded")
  If *rawColormap = 0
    ProcedureReturn
  EndIf

  ; First pass: classify every captured column from raw TEXTURE/PATCH shape.
  For recordIndex = 0 To *Probe\RecordCount - 1
    If MaskedRenderProbeGetRecord(*Probe, recordIndex, @record) = #False
      Break
    EndIf
    For columnIndex = 0 To record\ColumnCount - 1
      If MaskedRenderProbeGetColumn(*Probe, record\ColumnOffset + columnIndex,
                                    @column) = #False
        Break
      EndIf
      x = record\FirstX + columnIndex
      wrapped = column\RawColumn & record\WidthMask
      sourceKind = Di04ClassifyColumn(*Catalog, record\CatalogIndex, wrapped,
                                      @patchLump, @localColumn, @patchWidth)
      If sourceKind = #DI04_ColDirect
        directColumns + 1
      Else
        compositeColumns + 1
        If x >= 0 And x <= 319
          unknownColumn(x) = 1
        EndIf
      EndIf
    Next
  Next
  probeColumns = *Probe\ColumnCount
  Check(Bool(probeColumns = *Result\DrawSegMaskedCells),
        Name + " probe columns equal the reported masked cells")
  Check(Bool(directColumns + compositeColumns = probeColumns),
        Name + " every probe column is classified as direct or composite")

  ; Second pass: replay the overlay sweep order (reverse drawseg index) using
  ; raw direct columns only. Composite columns are counted but treated as opaque
  ; unknowns for sample selection.
  For recordIndex = *Probe\RecordCount - 1 To 0 Step -1
    If MaskedRenderProbeGetRecord(*Probe, recordIndex, @record) = #False
      Break
    EndIf
    For columnIndex = 0 To record\ColumnCount - 1
      If MaskedRenderProbeGetColumn(*Probe, record\ColumnOffset + columnIndex,
                                    @column) = #False
        Break
      EndIf
      x = record\FirstX + columnIndex
      If x < 0 Or x > 319
        Continue
      EndIf
      If Di04ClassifyColumn(*Catalog, record\CatalogIndex,
                            column\RawColumn & record\WidthMask,
                            @patchLump, @localColumn, @patchWidth) = #DI04_ColDirect
        If Di04ApplyDirectColumn(*Probe, recordIndex, @record, @column, x,
                                 *Catalog, *rawColormap, colormapSize,
                                 @expectedFrame(0), @lastWriter(0)) < 0
          sampleMismatches + 1
        EndIf
      EndIf
    Next
  Next

  ; Candidate scan: opaque texels, transparent holes and clip boundaries.
  For recordIndex = 0 To *Probe\RecordCount - 1
    If MaskedRenderProbeGetRecord(*Probe, recordIndex, @record) = #False
      Break
    EndIf
    For columnIndex = 0 To record\ColumnCount - 1
      If MaskedRenderProbeGetColumn(*Probe, record\ColumnOffset + columnIndex,
                                    @column) = #False
        Break
      EndIf
      x = record\FirstX + columnIndex
      If x < 0 Or x > 319 Or unknownColumn(x) <> 0
        Continue
      EndIf
      If Di04ClassifyColumn(*Catalog, record\CatalogIndex,
                            column\RawColumn & record\WidthMask,
                            @patchLump, @localColumn, @patchWidth) <> #DI04_ColDirect
        Continue
      EndIf
      scale = Di04AddLow(record\Scale1,
                         Di04Wrap32(Int(x - record\FirstX) * Int(record\ScaleStep)))
      If scale < 2
        Continue
      EndIf
      iscale.q = $FFFFFFFF / Int(scale)
      If iscale.q <= 0 Or iscale.q > $7FFFFFFF
        Continue
      EndIf
      iScaleValue = iscale.q
      scaleIndex = scale >> #LIGHT_SCALESHIFT
      If scaleIndex >= #LIGHT_MAXLIGHTSCALE
        scaleIndex = #LIGHT_MAXLIGHTSCALE - 1
      EndIf
      mapIndex = (15 - record\LightNum) * 4 - scaleIndex / 2
      If mapIndex < 0
        mapIndex = 0
      ElseIf mapIndex > 31
        mapIndex = 31
      EndIf
      lumpSize.q = WADLumpSize(patchLump)
      If lumpSize.q < 8
        Continue
      EndIf
      *patch = AllocateMemory(lumpSize.q)
      If *patch = 0
        Continue
      EndIf
      If WADReadLump(patchLump, *patch, lumpSize.q) = #False
        FreeMemory(*patch)
        Continue
      EndIf
      patchHeight = Di04ReadI16(*patch, 2)
      If patchHeight <= 0 Or localColumn < 0 Or localColumn >= patchWidth
        FreeMemory(*patch)
        Continue
      EndIf
      columnOffset = EndianReadI32LE(*patch, 8 + localColumn * 4)
      If columnOffset < 8 + patchWidth * 4 Or columnOffset >= lumpSize.q
        FreeMemory(*patch)
        Continue
      EndIf
      sprTopScreen = Di04SubLow(#PROJ_CENTERYFIXED,
                                Di04FixedMul(record\TextureMid, scale))
      previousYh = -1000
      cursor.q = columnOffset
      While cursor.q < lumpSize.q
        topDelta = PeekA(*patch + cursor.q)
        If topDelta = $FF
          Break
        EndIf
        If cursor.q + 2 >= lumpSize.q
          Break
        EndIf
        length = PeekA(*patch + cursor.q + 1)
        payload.q = cursor.q + 3
        If payload.q + Int(length) + 1 > lumpSize.q
          Break
        EndIf
        If length > 0
          postTop = Di04AddLow(sprTopScreen, Di04Wrap32(Int(scale) * Int(topDelta)))
          postBottom = Di04AddLow(postTop, Di04Wrap32(Int(scale) * Int(length)))
          ylRaw = Di04AddLow(postTop, #FRACUNIT - 1) >> #FRACBITS
          yhRaw = Di04SubLow(postBottom, 1) >> #FRACBITS
          yl = ylRaw
          yh = yhRaw
          If yh >= column\BottomClip
            yh = column\BottomClip - 1
          EndIf
          If yl <= column\TopClip
            yl = column\TopClip + 1
          EndIf
          If yl < 0
            yl = 0
          EndIf
          If yh > 199
            yh = 199
          EndIf
          ; Transparent gap between the previous visible post and this one.
          If previousYh > -1000
            For gapY = previousYh + 1 To yl - 1
              If gapY < 0 Or gapY > 199
                Continue
              EndIf
              pixel.q = Int(gapY) * 320 + Int(x)
              If lastWriter(pixel.q) = -1 And
                 PeekA(*Masked\Pixels + pixel.q) = PeekA(*Base\Pixels + pixel.q)
                holeMatches + 1
              EndIf
            Next
          EndIf
          If yl <= yh
            dcTextureMid = Di04SubLow(record\TextureMid,
                                      Di04Wrap32(Int(topDelta) << #FRACBITS))
            frac = Di04AddLow(dcTextureMid,
                              Di04Wrap32(Int(yl - #PROJ_CENTERY) * iScaleValue))
            For row = yl To yh
              sample = (frac >> #FRACBITS) & 127
              If sample >= length
                sample = length - 1
              EndIf
              sourceByte = PeekA(*patch + payload.q + Int(sample))
              expectedByte = PeekA(*rawColormap + mapIndex * 256 + sourceByte)
              pixel.q = Int(row) * 320 + Int(x)
              If lastWriter(pixel.q) = recordIndex
                If PeekA(*Masked\Pixels + pixel.q) = expectedByte
                  opaqueMatches + 1
                  If row = column\TopClip + 1 Or row = column\BottomClip - 1
                    clipMatches + 1
                  EndIf
                Else
                  sampleMismatches + 1
                EndIf
              EndIf
              frac = Di04AddLow(frac, iScaleValue)
            Next
          EndIf
          previousYh = yh
        EndIf
        cursor.q = payload.q + Int(length) + 1
      Wend
      FreeMemory(*patch)
    Next
  Next

  PrintN("  " + Name + " probe records/columns " +
         Str(*Probe\RecordCount) + "/" + Str(probeColumns) +
         "; direct/composite columns " + Str(directColumns) + "/" +
         Str(compositeColumns))
  PrintN("  " + Name + " independent raw samples opaque/hole/clip " +
         Str(opaqueMatches) + "/" + Str(holeMatches) + "/" +
         Str(clipMatches) + "; mismatches " + Str(sampleMismatches))
  Check(Bool(sampleMismatches = 0),
        Name + " all independently replayed raw samples match the final frame")
  Check(Bool(opaqueMatches >= 2), Name + " at least two opaque raw texel samples match")
  Check(Bool(opaqueMatches + holeMatches + clipMatches >= 6),
        Name + " at least six independent raw samples were verified")
  Check(Bool(holeMatches >= 1),
        Name + " at least one transparent hole preserves the base byte")
  Check(Bool(clipMatches >= 1),
        Name + " at least one clip-boundary texel matches the raw COLORMAP")

  If *rawColormap <> 0
    FreeMemory(*rawColormap)
    *rawColormap = 0
  EndIf
EndProcedure

; ---------------------------------------------------------------------------
; Per-map masked overlay pass
; ---------------------------------------------------------------------------

Procedure CheckOwnerMap(Name.s, Heading.q, RequireVisible.i, WantProbe.i,
                        *Projection.Projection,
                        *Flats.FlatCatalog,
                        *Textures.TextureCatalog,
                        *Colormap.ColormapSet)
  Protected level.MapLevel
  Protected view.WallView
  Protected base.FrameBuffer
  Protected masked.FrameBuffer
  Protected baseResult.PlaneRenderResult
  Protected maskedResult.PlaneRenderResult
  Protected skyConfig.SkyConfig
  Protected maskedConfig.MaskedRenderConfig
  Protected probe.MaskedRenderProbe
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected baseOk.i = #False
  Protected maskedOk.i = #False
  Protected baseHash.q = 0
  Protected maskedHashOne.q = 0
  Protected maskedHashTwo.q = 0
  Protected mismatch.l = 0
  Protected i.i

  PrintN("")
  PrintN("  MAP " + Name)
  Check(Bool(MapLevelLoad(Name, @level)), Name + " validated M2 map loads")
  Check(Bool(MapLevelValidateResources(@level, *Flats, *Textures)),
        Name + " decoded flat/texture references resolve")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        Name + " player-one start camera derived")
  If Heading >= 0
    view\Camera\Heading = Heading
  EndIf
  Check(Bool(FrameBufferCreate(@base, 320, 200)), Name + " base frame allocated")
  Check(Bool(FrameBufferCreate(@masked, 320, 200)), Name + " masked frame allocated")
  Check(Bool(PlaneRenderResultReset(@baseResult)), Name + " base result reset")
  Check(Bool(PlaneRenderResultReset(@maskedResult)), Name + " masked result reset")
  Check(Bool(SkyConfigFromMapName(Name, @skyConfig)), Name + " episode sky identity configured")
  Check(Bool(MaskedRenderConfigInit(@maskedConfig, #True)), Name + " masked render config initialized")
  If WantProbe <> 0
    FillMemory(@probe, Int(SizeOf(MaskedRenderProbe)), 0)
    Check(Bool(MaskedRenderProbeInit(@probe)), Name + " raw audit probe initialized")
    maskedConfig\Probe = @probe
  EndIf

  baseOk = PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                            *Colormap, @base, @baseResult, #False, 0, @skyConfig)
  Check(Bool(baseOk), Name + " sky-enabled base frame succeeds")
  If baseOk = #False
    PrintN("  base error: " + PlaneRenderLastError())
  EndIf
  maskedOk = PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                              *Colormap, @masked, @maskedResult, #False, 0,
                              @skyConfig, @maskedConfig)
  Check(Bool(maskedOk), Name + " masked overlay frame succeeds")
  If maskedOk = #False
    PrintN("  masked error: " + PlaneRenderLastError())
  EndIf

  If baseOk And maskedOk
    baseHash = FrameHash(@base)
    maskedHashOne = FrameHash(@masked)
    Check(Bool(baseHash <> -1), Name + " base frame FNV hash is valid")
    Check(Bool(maskedResult\MaskedEnabled = 1), Name + " masked result reports enabled mode")
    Check(Bool(maskedResult\MaskedBaseHash = baseHash),
          Name + " masked base hash equals the independently rendered base frame")
    Check(Bool(maskedResult\MaskedFinalHash = maskedHashOne),
          Name + " masked final hash equals the reused-target frame FNV")
    Check(Bool(maskedResult\DrawSegCapturedColumns = maskedResult\DrawSegMaskedCells And
               maskedResult\DrawSegConsumedColumns = maskedResult\DrawSegMaskedCells And
               maskedResult\DrawSegPendingColumns = 0),
          Name + " every masked cell captured and consumed exactly once")
    Check(Bool(maskedResult\MaskedWrites = maskedResult\MaskedUniquePixels + maskedResult\MaskedRepeatedWrites),
          Name + " overlay writes equal unique plus repeated pixels")
    Check(Bool(maskedResult\MaskedBaseWall + maskedResult\MaskedBaseRegular + maskedResult\MaskedBaseSky +
               maskedResult\MaskedBaseUncovered = maskedResult\MaskedUniquePixels),
          Name + " base layer intersections sum to unique overlay pixels")
    Check(Bool(maskedResult\MaskedOutsideOverlayDiff = 0),
          Name + " no byte changed outside the overlay coverage mask")
    Check(Bool(maskedResult\MaskedChangedBytes <= maskedResult\MaskedUniquePixels),
          Name + " changed bytes never exceed unique overlay pixels")

    PrintN("  " + Name + " drawsegs " + Str(maskedResult\DrawSegCount) +
           ", masked " + Str(maskedResult\DrawSegMaskedRecords) +
           "/" + Str(maskedResult\DrawSegMaskedCells) +
           "; processed " + Str(maskedResult\MaskedProcessedRecords) +
           "/" + Str(maskedResult\MaskedProcessedColumns) +
           "; posts " + Str(maskedResult\MaskedPosts) +
           ", rows " + Str(maskedResult\MaskedPostRows) +
           "; writes/unique/repeated " + Str(maskedResult\MaskedWrites) + "/" +
           Str(maskedResult\MaskedUniquePixels) + "/" +
           Str(maskedResult\MaskedRepeatedWrites) +
           "; out-of-post clamp " + Str(maskedResult\MaskedOutOfPostSamples) +
           "; clipped/clamped/offscreen " + Str(maskedResult\MaskedClippedPosts) + "/" +
           Str(maskedResult\MaskedClampedRows) + "/" +
           Str(maskedResult\MaskedOffscreenRows) +
           "; cache direct/fallback columns " +
           Str(maskedResult\MaskedCacheDirectColumns) + "/" +
           Str(maskedResult\MaskedCacheFallbackColumns) +
           ", fallback runs " + Str(maskedResult\MaskedCacheFallbackRuns))
    PrintN("  " + Name + " base wall/regular/sky/uncovered " +
           Str(maskedResult\MaskedBaseWall) + "/" +
           Str(maskedResult\MaskedBaseRegular) + "/" +
           Str(maskedResult\MaskedBaseSky) + "/" +
           Str(maskedResult\MaskedBaseUncovered) +
           "; changed " + Str(maskedResult\MaskedChangedBytes) +
           "; silhouettes none/top/bottom/both " +
           Str(maskedResult\DrawSegSilNone) + "/" +
           Str(maskedResult\DrawSegSilTop) + "/" +
           Str(maskedResult\DrawSegSilBottom) + "/" +
           Str(maskedResult\DrawSegSilBoth))
    PrintN("  " + Name + " base hash " + Hex64(baseHash) +
           " masked hash NOT LOCKED " + Hex64(maskedHashOne) +
           "; masked pixels observed " + Str(Bool(maskedResult\MaskedUniquePixels > 0)))
    If RequireVisible <> 0
      Check(Bool(maskedResult\MaskedUniquePixels > 0),
            Name + " bounded player-start/heading view writes real masked pixels")
    EndIf

    If WantProbe <> 0
      CheckProbeSamples(Name, @probe, @base, @masked, *Textures, @maskedResult)
      ; The repeat must be a normal render without a second snapshot; the first
      ; snapshot remains valid for the already-completed independent checks.
      maskedConfig\Probe = 0
    EndIf

    ; Repeat on the same target and compare all 64,000 bytes.
    Check(Bool(PlaneRenderFrame(@level, @view, *Projection, *Flats, *Textures,
                                *Colormap, @masked, @maskedResult, #False, 0,
                                @skyConfig, @maskedConfig)),
          Name + " masked frame repeat on reused target succeeds")
    maskedHashTwo = FrameHash(@masked)
    Check(Bool(maskedHashTwo = maskedHashOne), Name + " repeat masked hash identical")
    Check(Bool(maskedResult\MaskedFinalHash = maskedHashOne),
          Name + " repeat result final hash matches frame FNV")
    Check(Bool(maskedResult\MaskedOutsideOverlayDiff = 0),
          Name + " repeat masked frame leaves bytes outside the overlay unchanged")
  EndIf

  If WantProbe <> 0
    MaskedRenderProbeRelease(@probe)
  EndIf
  PlaneRenderResultReset(@maskedResult)
  PlaneRenderResultReset(@baseResult)
  FrameBufferReset(@masked)
  FrameBufferReset(@base)
  WallViewReset(@view)
  MapLevelReset(@level)
EndProcedure

; ---------------------------------------------------------------------------
; Optional owner-IWAD pass
; ---------------------------------------------------------------------------

Procedure TestDI04(Path.s)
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

  If Path = ""
    PrintN("[DI04] Optional real Ultimate Doom masked overlay integration: NOT RUN (no WAD path argument)")
    PrintN("Cases: 0, assertions: 0, failures: 0")
    PrintN("RESULT: PASS (DI04 NOT RUN)")
    ProcedureReturn
  EndIf

  BeginCase("DI04", "Optional real Ultimate Doom read-only masked overlay pass")
  beforeSize = FileSize(Path)
  Check(Bool(beforeSize > 0), "owner IWAD path positive before reading")
  beforeMd5 = FileMd5(Path)
  Check(Bool(beforeMd5 <> ""), "owner IWAD read-only MD5 computed before opening")
  known = Bool(beforeSize = #DI04_KnownIwadSize And beforeMd5 = #DI04_KnownIwadMd5)
  PrintN("  owner IWAD size " + Str(beforeSize) + ", MD5 " + beforeMd5 +
         ", known Ultimate Doom 1.9ud " + Str(known))

  Check(Bool(WADOpen(Path)), "owner IWAD opens read-only")
  Check(Bool(WallTexDecodeWallCatalog(@p, @catalog)), "real PNAMES/TEXTURE1/TEXTURE2 decode+resolve")
  Check(Bool(WallTexDecodeWallFlats(@flats)), "real flat catalog build")
  Check(Bool(WallTexDecodeWallColormap(@colormap)), "real COLORMAP decode")
  Check(Bool(ProjectionInitClassic(@projection)), "classic projection initializes")

  CheckOwnerMap("E1M1", -1, 0, 0, @projection, @flats, @catalog, @colormap)
  CheckOwnerMap("E1M2", -1, 0, 0, @projection, @flats, @catalog, @colormap)
  CheckOwnerMap("E4M1", -1, 0, 0, @projection, @flats, @catalog, @colormap)
  ; Bounded observed real view with visible masked midtextures (E1M6 player
  ; start, heading 0). Counts are revision/identity dependent; only >0 is asserted.
  ; The independent raw PATCH/COLORMAP probe runs only for this bounded view.
  CheckOwnerMap("E1M6", 0, 1, 1, @projection, @flats, @catalog, @colormap)

  WADClose()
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
PrintN("DoomPB M4-03 optional real-IWAD masked overlay integration (DI04)")
TestDI04(ProgramParameter(0))
PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS (DI04 may be NOT RUN without a WAD argument)")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
