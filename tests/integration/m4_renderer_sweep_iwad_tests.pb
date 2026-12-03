; -----------------------------------------------------------------------------
; DoomPB - M4-03a permanent headless owner-IWAD renderer sweep (RS)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Optional owner-IWAD harness. It renders every Ultimate Doom map E1M1..E4M9 at
; eight fixed raw BAM headings, using the actual production map/resource loading,
; projection, static player-one view, sky and deferred masked pass. No window is
; opened and no gameplay state is changed. The owner WAD is read-only.
;
; For each of the 288 unique map/heading scenarios the harness records:
;   - success/failure phase and diagnostic;
;   - camera/view/subsector identity;
;   - frame hash and span/plane/masked counters;
;   - base wall/plane/sky/uncovered ownership and overlay accounting;
;   - out-of-post/clamp/fallback/outside-overlay diagnostics.
; A successful scenario is rendered twice and every one of the 64,000 palette
; bytes plus the canonical hash must match. Local CSV/JSONL diagnostics are
; written only under ignored build/; no commercial pixels or payloads are
; exported. Without an argument the harness prints NOT RUN, 0 cases/0 assertions
; and exits 0. A supplied missing/corrupt file fails with a diagnostic.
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
XIncludeFile "wall_texture_support.pbi"

#RS_FramePixels = 64000
#RS_KnownIwadSize = 12408292
#RS_KnownIwadMd5 = "c4fe9fd920207691a9f493668e0a2083"
#RS_Md5MaxBytes = 268435456
#RS_FNV_Offset = -3750763034362895579
#RS_FNV_Prime = 1099511628211

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gScenarioCount.i = 0
Global gSuccessCount.i = 0
Global gCsvFile.i = 0
Global gJsonFile.i = 0
Global gMaxSpans.l = 0
Global gMaxVisplanes.l = 0
Global gMaxDrawSegs.l = 0
Global gMaxClipCells.l = 0
Global gMaxDrawSegBytes.q = 0
Global gMaxMaskedCells.l = 0
Global gMaxAllocations.l = 0
Global gClipMin.l = 0
Global gClipMax.l = 0
Global gClipCount.q = 0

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

Procedure.s Hex32(Value.q)
  Protected result.s = ""
  Protected shift.i
  Protected nibble.i
  Protected digit.i
  Protected low.q = Value & $FFFFFFFF

  For shift = 7 To 0 Step -1
    nibble = (low >> (shift * 4)) & $F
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
  If fileSize <= 0 Or fileSize > #RS_Md5MaxBytes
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

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #RS_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> 320 Or *Frame\Height <> 200 Or
     *Frame\PixelCount <> #RS_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #RS_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #RS_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameEquals(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i

  If *A = 0 Or *B = 0 Or *A\Pixels = 0 Or *B\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #RS_FramePixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i FrameBytesValid(*Frame.FrameBuffer)
  Protected i.i
  Protected value.i

  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #RS_FramePixels - 1
    value = PeekA(*Frame\Pixels + i)
    If value < 0 Or value > 255
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i ResultBaseAccounting(*Result.PlaneRenderResult, *Sum.Long)
  Protected total.l = 0

  If *Result = 0 Or *Result\Ready = 0
    ProcedureReturn #False
  EndIf
  If *Result\SkyEnabled <> 0
    total = *Result\SkyWallUnique + *Result\SkyRegularUnique +
            *Result\SkySkyUnique + *Result\SkyUncoveredPixels
  Else
    total = *Result\WallCoveredPixels + *Result\PlanePixels
    If total < 0 Or total > Int(#RS_FramePixels)
      ProcedureReturn #False
    EndIf
  EndIf
  *Sum\l = total
  If *Result\SkyEnabled <> 0
    ProcedureReturn Bool(total = Int(#RS_FramePixels))
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i ResultMaskedAccounting(*Result.PlaneRenderResult)
  If *Result\MaskedEnabled = 0
    ProcedureReturn #True
  EndIf
  If *Result\DrawSegCapturedColumns <> *Result\DrawSegMaskedCells Or
     *Result\DrawSegConsumedColumns <> *Result\DrawSegMaskedCells Or
     *Result\DrawSegPendingColumns <> 0
    ProcedureReturn #False
  EndIf
  If *Result\MaskedWrites <> *Result\MaskedUniquePixels + *Result\MaskedRepeatedWrites
    ProcedureReturn #False
  EndIf
  If (*Result\MaskedBaseWall + *Result\MaskedBaseRegular + *Result\MaskedBaseSky + *Result\MaskedBaseUncovered) <> *Result\MaskedUniquePixels
    ProcedureReturn #False
  EndIf
  If *Result\MaskedOutsideOverlayDiff <> 0
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure WriteScenarioCsv(Map.s, Heading.q, X.l, Y.l, Z.l, Sub.l, Sector.l,
                           Success.i, Phase.s, ErrorText.s,
                           Hash.q, Spans.l, Planes.l, Walls.l, Regular.l,
                           Sky.l, Uncovered.l, MaskedRecords.l, Captured.l,
                           Consumed.l, Pending.l, Writes.l, Unique.l, Repeated.l,
                           OutOfPost.l, Fallbacks.l, Oob.l, Overlap.l, Clamp.l,
                           RepeatOk.i)
  If gCsvFile = 0
    ProcedureReturn
  EndIf
  WriteStringN(gCsvFile,
    Map + "," + Str(Heading) + ",$" + Hex32(Heading) + "," +
    Str(X) + "," + Str(Y) + "," + Str(Z) + "," +
    Str(Sub) + "," + Str(Sector) + "," + Str(Success) + "," +
    Phase + "," + ReplaceString(ErrorText, ",", ";") + "," +
    Hex64(Hash) + "," + Str(Spans) + "," + Str(Planes) + "," +
    Str(Walls) + "," + Str(Regular) + "," + Str(Sky) + "," + Str(Uncovered) + "," +
    Str(MaskedRecords) + "," + Str(Captured) + "," + Str(Consumed) + "," +
    Str(Pending) + "," + Str(Writes) + "," + Str(Unique) + "," +
    Str(Repeated) + "," + Str(OutOfPost) + "," + Str(Fallbacks) + "," +
    Str(Oob) + "," + Str(Overlap) + "," + Str(Clamp) + "," + Str(RepeatOk))
EndProcedure

Procedure WriteScenarioJson(Map.s, Heading.q, X.l, Y.l, Z.l, Sub.l, Sector.l,
                            Success.i, Phase.s, ErrorText.s,
                            Hash.q, Spans.l, Planes.l, Walls.l, Regular.l,
                            Sky.l, Uncovered.l, MaskedRecords.l, Captured.l,
                            Consumed.l, Pending.l, Writes.l, Unique.l, Repeated.l,
                            OutOfPost.l, Fallbacks.l, Oob.l, Overlap.l, Clamp.l,
                            RepeatOk.i)
  Protected escaped.s

  If gJsonFile = 0
    ProcedureReturn
  EndIf
  escaped = ReplaceString(ReplaceString(ErrorText, "\", "\\"), Chr(34), "\" + Chr(34))
  WriteStringN(gJsonFile,
    "{" + Chr(34) + "map" + Chr(34) + ":" + Chr(34) + Map + Chr(34) + "," +
    Chr(34) + "heading" + Chr(34) + ":" + Str(Heading) + "," +
    Chr(34) + "heading_hex" + Chr(34) + ":" + Chr(34) + "$" + Hex32(Heading) + Chr(34) + "," +
    Chr(34) + "x" + Chr(34) + ":" + Str(X) + "," +
    Chr(34) + "y" + Chr(34) + ":" + Str(Y) + "," +
    Chr(34) + "z" + Chr(34) + ":" + Str(Z) + "," +
    Chr(34) + "subsector" + Chr(34) + ":" + Str(Sub) + "," +
    Chr(34) + "sector" + Chr(34) + ":" + Str(Sector) + "," +
    Chr(34) + "success" + Chr(34) + ":" + Str(Success) + "," +
    Chr(34) + "phase" + Chr(34) + ":" + Chr(34) + Phase + Chr(34) + "," +
    Chr(34) + "error" + Chr(34) + ":" + Chr(34) + escaped + Chr(34) + "," +
    Chr(34) + "hash" + Chr(34) + ":" + Chr(34) + Hex64(Hash) + Chr(34) + "," +
    Chr(34) + "spans" + Chr(34) + ":" + Str(Spans) + "," +
    Chr(34) + "planes" + Chr(34) + ":" + Str(Planes) + "," +
    Chr(34) + "wall" + Chr(34) + ":" + Str(Walls) + "," +
    Chr(34) + "regular" + Chr(34) + ":" + Str(Regular) + "," +
    Chr(34) + "sky" + Chr(34) + ":" + Str(Sky) + "," +
    Chr(34) + "uncovered" + Chr(34) + ":" + Str(Uncovered) + "," +
    Chr(34) + "masked_records" + Chr(34) + ":" + Str(MaskedRecords) + "," +
    Chr(34) + "captured" + Chr(34) + ":" + Str(Captured) + "," +
    Chr(34) + "consumed" + Chr(34) + ":" + Str(Consumed) + "," +
    Chr(34) + "pending" + Chr(34) + ":" + Str(Pending) + "," +
    Chr(34) + "writes" + Chr(34) + ":" + Str(Writes) + "," +
    Chr(34) + "unique" + Chr(34) + ":" + Str(Unique) + "," +
    Chr(34) + "repeated" + Chr(34) + ":" + Str(Repeated) + "," +
    Chr(34) + "out_of_post" + Chr(34) + ":" + Str(OutOfPost) + "," +
    Chr(34) + "fallbacks" + Chr(34) + ":" + Str(Fallbacks) + "," +
    Chr(34) + "oob" + Chr(34) + ":" + Str(Oob) + "," +
    Chr(34) + "overlap" + Chr(34) + ":" + Str(Overlap) + "," +
    Chr(34) + "clamped" + Chr(34) + ":" + Str(Clamp) + "," +
    Chr(34) + "repeat_ok" + Chr(34) + ":" + Str(RepeatOk) + "}")
EndProcedure

Procedure TestMapHeading(MapName.s, Heading.q,
                         *Projection.Projection, *Flats.FlatCatalog,
                         *Textures.TextureCatalog, *Colormap.ColormapSet,
                         *Level.MapLevel, *View.WallView, *Frame.FrameBuffer,
                         *Frame2.FrameBuffer, *Result.PlaneRenderResult,
                         *Result2.PlaneRenderResult, *Sky.SkyConfig,
                         *Masked.MaskedRenderConfig,
                         MapOk.i, MapError.s, LoadSub.l, LoadSector.l,
                         LoadX.l, LoadY.l, LoadZ.l)
  Protected ok.i
  Protected repeatOk.i = 0
  Protected hash.q = 0
  Protected repeatHash.q = 0
  Protected sum.l = 0
  Protected phase.s = "ok"
  Protected errorText.s = ""
  Protected frameOk.i = #False
  Protected repeatFrameOk.i = #False
  Protected accountingOk.i = #False
  Protected maskedOk.i = #False
  Protected walls.l = 0
  Protected regular.l = 0
  Protected skyPixels.l = 0
  Protected uncovered.l = 0
  Protected spans.l = 0
  Protected planes.l = 0
  Protected sub.l = LoadSub
  Protected sector.l = LoadSector
  Protected x.l = LoadX
  Protected y.l = LoadY
  Protected z.l = LoadZ

  gScenarioCount + 1
  If MapOk = 0
    phase = "map"
    errorText = MapError
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] FAIL map: " + MapError)
    gFailureCount + 1
    gAssertionCount + 1
    WriteScenarioCsv(MapName, Heading, x, y, z, sub, sector, 0, phase, errorText,
                     hash, spans, planes, walls, regular, skyPixels, uncovered,
                     0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    WriteScenarioJson(MapName, Heading, x, y, z, sub, sector, 0, phase, errorText,
                      hash, spans, planes, walls, regular, skyPixels, uncovered,
                      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    ProcedureReturn
  EndIf

  *View\Camera\Heading = Heading
  If FrameBufferClear(*Frame, 0) = #False Or
     FrameBufferClear(*Frame2, 0) = #False
    phase = "clear"
    errorText = FrameBufferLastError()
    ok = 0
  Else
    ok = PlaneRenderFrame(*Level, *View, *Projection, *Flats, *Textures,
                          *Colormap, *Frame, *Result, #False, 0, *Sky, *Masked)
    If ok = 0
      phase = "render"
      errorText = PlaneRenderLastError()
    EndIf
  EndIf

  If ok <> 0
    frameOk = FrameBytesValid(*Frame)
    accountingOk = ResultBaseAccounting(*Result, @sum)
    maskedOk = ResultMaskedAccounting(*Result)
    hash = *Result\Hash
    spans = *Result\EmittedFragments
    planes = *Result\Visplanes
    walls = *Result\WallCoveredPixels
    regular = *Result\PlanePixels
    skyPixels = *Result\SkyDrawnPixels
    uncovered = Int(#RS_FramePixels) - walls - regular - skyPixels
    x = *View\Camera\X
    y = *View\Camera\Y
    z = *View\ViewZ
    sub = LoadSub
    sector = LoadSector
    repeatOk = PlaneRenderFrame(*Level, *View, *Projection, *Flats, *Textures,
                                *Colormap, *Frame2, *Result2, #False, 0, *Sky, *Masked)
    If repeatOk <> 0
      repeatHash = *Result2\Hash
      repeatFrameOk = FrameEquals(*Frame, *Frame2)
      If repeatHash <> hash Or repeatFrameOk = #False
        phase = "repeat"
        errorText = "repeat hash/bytes differ"
        ok = 0
      EndIf
      If ResultBaseAccounting(*Result2, @sum) = #False Or
         ResultMaskedAccounting(*Result2) = #False
        PrintN("    repeat accounting detail: ready=" + Str(*Result2\Ready) +
               " sky=" + Str(*Result2\SkyEnabled) +
               " sw/sr/ss/su=" + Str(*Result2\SkyWallUnique) + "/" +
               Str(*Result2\SkyRegularUnique) + "/" + Str(*Result2\SkySkyUnique) + "/" +
               Str(*Result2\SkyUncoveredPixels) +
               " w/p=" + Str(*Result2\WallCoveredPixels) + "/" + Str(*Result2\PlanePixels) +
               " cap/con/pend=" + Str(*Result2\DrawSegCapturedColumns) + "/" +
               Str(*Result2\DrawSegConsumedColumns) + "/" + Str(*Result2\DrawSegPendingColumns) +
               " cells=" + Str(*Result2\DrawSegMaskedCells) +
               " mw/u/r=" + Str(*Result2\MaskedWrites) + "/" +
               Str(*Result2\MaskedUniquePixels) + "/" + Str(*Result2\MaskedRepeatedWrites) +
               " base=" + Str(*Result2\MaskedBaseWall) + "/" +
               Str(*Result2\MaskedBaseRegular) + "/" + Str(*Result2\MaskedBaseSky) + "/" +
               Str(*Result2\MaskedBaseUncovered) +
               " outside=" + Str(*Result2\MaskedOutsideOverlayDiff))
        phase = "repeat-accounting"
        errorText = "repeat accounting failed"
        ok = 0
      EndIf
      PlaneRenderResultReset(*Result2)
    Else
      phase = "repeat-render"
      errorText = PlaneRenderLastError()
      ok = 0
    EndIf
  EndIf

  If frameOk = #False And ok <> 0
    phase = "frame"
    errorText = "frame bytes invalid"
    ok = 0
  EndIf
  If accountingOk = #False And ok <> 0
    phase = "accounting"
    errorText = "base layer accounting failed"
    ok = 0
  EndIf
  If maskedOk = #False And ok <> 0
    phase = "masked-accounting"
    errorText = "masked accounting failed"
    ok = 0
  EndIf

  If ok <> 0
    gSuccessCount + 1
    If *Result\EmittedFragments > gMaxSpans : gMaxSpans = *Result\EmittedFragments : EndIf
    If *Result\Visplanes > gMaxVisplanes : gMaxVisplanes = *Result\Visplanes : EndIf
    If *Result\DrawSegCount > gMaxDrawSegs : gMaxDrawSegs = *Result\DrawSegCount : EndIf
    If *Result\DrawSegMaskedCells > gMaxMaskedCells : gMaxMaskedCells = *Result\DrawSegMaskedCells : EndIf
    If *Result\DrawSegTotalBytes > gMaxDrawSegBytes : gMaxDrawSegBytes = *Result\DrawSegTotalBytes : EndIf
    If *Result\DrawSegClipBytes > gMaxClipCells * 4 : gMaxClipCells = *Result\DrawSegClipBytes / 4 : EndIf
    If *Result\Allocations > gMaxAllocations : gMaxAllocations = *Result\Allocations : EndIf
    If *Result\ClipValueCount > 0
      If *Result\ClipMinValue < gClipMin : gClipMin = *Result\ClipMinValue : EndIf
      If *Result\ClipMaxValue > gClipMax : gClipMax = *Result\ClipMaxValue : EndIf
      gClipCount + *Result\ClipValueCount
    EndIf
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] OK hash=" + Hex64(hash) +
           " spans=" + Str(spans) + " planes=" + Str(planes) +
           " wall=" + Str(walls) + " reg=" + Str(regular) +
           " sky=" + Str(skyPixels) + " unc=" + Str(uncovered) +
           " masked=" + Str(*Result\MaskedUniquePixels) +
           " clamp=" + Str(*Result\MaskedOutOfPostSamples))
  Else
    gFailureCount + 1
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] FAIL " + phase + ": " + errorText)
  EndIf
  gAssertionCount + 1
  If maskedOk = 0 And ok <> 0
    gFailureCount + 1
  EndIf

  WriteScenarioCsv(MapName, Heading, x, y, z, sub, sector, Bool(ok <> 0), phase,
                   errorText, hash, spans, planes, walls, regular, skyPixels,
                   uncovered, *Result\DrawSegMaskedRecords,
                   *Result\DrawSegCapturedColumns, *Result\DrawSegConsumedColumns,
                   *Result\DrawSegPendingColumns, *Result\MaskedWrites,
                   *Result\MaskedUniquePixels, *Result\MaskedRepeatedWrites,
                   *Result\MaskedOutOfPostSamples, *Result\MaskedCacheFallbackRuns,
                   *Result\WallOutOfFrameColumns + *Result\MaskedOffscreenRows,
                   *Result\WallSourceOverlaps, *Result\MaskedClampedRows, Bool(repeatOk <> 0 And repeatFrameOk <> 0))
  WriteScenarioJson(MapName, Heading, x, y, z, sub, sector, Bool(ok <> 0), phase,
                    errorText, hash, spans, planes, walls, regular, skyPixels,
                    uncovered, *Result\DrawSegMaskedRecords,
                    *Result\DrawSegCapturedColumns, *Result\DrawSegConsumedColumns,
                    *Result\DrawSegPendingColumns, *Result\MaskedWrites,
                    *Result\MaskedUniquePixels, *Result\MaskedRepeatedWrites,
                    *Result\MaskedOutOfPostSamples, *Result\MaskedCacheFallbackRuns,
                    *Result\WallOutOfFrameColumns + *Result\MaskedOffscreenRows,
                    *Result\WallSourceOverlaps, *Result\MaskedClampedRows, Bool(repeatOk <> 0 And repeatFrameOk <> 0))
  PlaneRenderResultReset(*Result)
EndProcedure

Procedure Main()
  OpenConsole()
  Protected iwadPath.s = ProgramParameter(0)
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected pnames.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected projection.Projection
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected frame2.FrameBuffer
  Protected result.PlaneRenderResult
  Protected result2.PlaneRenderResult
  Protected sky.SkyConfig
  Protected masked.MaskedRenderConfig
  Protected episode.l
  Protected mapNum.l
  Protected headingIndex.l
  Protected headingStep.q = 536870912
  Protected thing.l
  Protected sub.l
  Protected sector.l
  Protected mapName.s
  Protected mapOk.i
  Protected mapError.s
  Protected loadOk.i
  Protected headings.q
  Protected startMs.i
  Protected elapsedMs.i
  Protected csvPath.s = "build/m4_renderer_sweep.csv"
  Protected jsonPath.s = "build/m4_renderer_sweep.jsonl"

  If iwadPath = ""
    PrintN("M4 renderer sweep: NOT RUN (no owner IWAD path), 0 cases / 0 assertions")
    End 0
  EndIf
  If FileSize(iwadPath) <= 0
    PrintN("M4 renderer sweep: supplied IWAD is missing or unreadable: " + iwadPath)
    End 1
  EndIf

  beforeSize = FileSize(iwadPath)
  beforeMd5 = FileMd5(iwadPath)
  PrintN("M4 renderer sweep: IWAD size=" + Str(beforeSize) +
         " md5=" + beforeMd5)

  If WADOpen(iwadPath) = #False
    PrintN("M4 renderer sweep: WAD open failed: " + WADLastError())
    End 1
  EndIf
  If WallTexDecodeWallCatalog(@pnames, @catalog) = #False Or
     WallTexDecodeWallFlats(@flats) = #False Or
     WallTexDecodeWallColormap(@colormap) = #False Or
     ProjectionInitClassic(@projection) = #False
    PrintN("M4 renderer sweep: resource/projection initialization failed")
    WADClose()
    End 1
  EndIf
  If FrameBufferCreate(@frame, 320, 200) = #False Or
     FrameBufferCreate(@frame2, 320, 200) = #False
    PrintN("M4 renderer sweep: framebuffer allocation failed: " + FrameBufferLastError())
    ProjectionReset(@projection)
    ColormapReset(@colormap)
    FlatCatalogReset(@flats)
    TextureCatalogReset(@catalog)
    PNamesReset(@pnames)
    WADClose()
    End 1
  EndIf
  If PlaneRenderResultReset(@result) = #False Or
     PlaneRenderResultReset(@result2) = #False
    PrintN("M4 renderer sweep: result initialization failed")
    End 1
  EndIf
  If MaskedRenderConfigInit(@masked, #True) = #False
    PrintN("M4 renderer sweep: masked config initialization failed: " + MaskedDrawLastError())
    End 1
  EndIf

  gCsvFile = CreateFile(#PB_Any, csvPath)
  gJsonFile = CreateFile(#PB_Any, jsonPath)
  If gCsvFile = 0 Or gJsonFile = 0
    PrintN("M4 renderer sweep: cannot create local diagnostics under build/")
    End 1
  EndIf
  WriteStringN(gCsvFile,
    "map,heading,heading_hex,x,y,z,subsector,sector,success,phase,error,hash," +
    "spans,planes,wall,regular,sky,uncovered,masked_records,captured,consumed," +
    "pending,writes,unique,repeated,out_of_post,fallbacks,oob,overlap,clamped,repeat_ok")

  startMs = ElapsedMilliseconds()
  For episode = 1 To 4
    For mapNum = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNum)
      loadOk = MapLevelLoad(mapName, @level)
      If loadOk = 0
        mapOk = 0
        mapError = MapLevelLastError()
        sub = 0
        sector = 0
      ElseIf MapLevelValidateResources(@level, @flats, @catalog) = #False
        mapOk = 0
        mapError = MapLevelLastError()
        sub = 0
        sector = 0
      ElseIf SkyConfigFromMapName(mapName, @sky) = #False
        mapOk = 0
        mapError = "sky config: " + SkyMappingLastError()
        sub = 0
        sector = 0
      ElseIf WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector) = #False
        mapOk = 0
        mapError = WallRenderLastError()
        sub = 0
        sector = 0
      Else
        mapOk = 1
        mapError = ""
      EndIf

      BeginCase(mapName, "headless eight-heading owner sweep")
      For headingIndex = 0 To 7
        headings = headingIndex * headingStep
        If mapOk <> 0
          TestMapHeading(mapName, headings, @projection, @flats, @catalog,
                         @colormap, @level, @view, @frame, @frame2,
                         @result, @result2, @sky, @masked,
                         1, "", sub, sector, view\Camera\X, view\Camera\Y,
                         view\ViewZ)
        Else
          TestMapHeading(mapName, headings, @projection, @flats, @catalog,
                         @colormap, @level, @view, @frame, @frame2,
                         @result, @result2, @sky, @masked,
                         0, mapError, 0, 0, 0, 0, 0)
        EndIf
      Next
      If loadOk <> 0
        MapLevelReset(@level)
      EndIf
    Next
  Next
  elapsedMs = ElapsedMilliseconds() - startMs

  CloseFile(gCsvFile)
  CloseFile(gJsonFile)
  gCsvFile = 0
  gJsonFile = 0

  PlaneRenderResultReset(@result)
  PlaneRenderResultReset(@result2)
  FrameBufferReset(@frame)
  FrameBufferReset(@frame2)
  WallViewReset(@view)
  MapLevelReset(@level)
  ProjectionReset(@projection)
  ColormapReset(@colormap)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@pnames)
  WADClose()

  afterSize = FileSize(iwadPath)
  afterMd5 = FileMd5(iwadPath)
  Check(Bool(afterSize = beforeSize And afterMd5 = beforeMd5),
        "owner IWAD identity unchanged after read-only sweep")
  Check(Bool(gScenarioCount = 288),
        "exactly 288 unique map/heading scenarios executed")
  Check(Bool(gSuccessCount = gScenarioCount),
        "all sweep scenarios rendered with valid accounting")
  Check(Bool(gMaxSpans <= 200000 And gMaxVisplanes <= 1024 And
             gMaxDrawSegs <= 200000 And gMaxDrawSegBytes <= 134217728),
        "sweep maxima stay within renderer/drawseg budgets")
  Check(Bool(gClipMin >= -1048576 And gClipMax <= 1048575),
        "observed clip values stay inside the checked logical domain")

  PrintN("")
  PrintN("M4 renderer sweep summary: scenarios=" + Str(gScenarioCount) +
         " successes=" + Str(gSuccessCount) +
         " failures=" + Str(gFailureCount) +
         " cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) +
         " elapsed_ms=" + Str(elapsedMs))
  PrintN("M4 renderer sweep maxima: spans=" + Str(gMaxSpans) +
         " visplanes=" + Str(gMaxVisplanes) + " drawsegs=" + Str(gMaxDrawSegs) +
         " clip_cells=" + Str(gMaxClipCells) + " drawseg_bytes=" + Str(gMaxDrawSegBytes) +
         " masked_cells=" + Str(gMaxMaskedCells) + " allocations=" + Str(gMaxAllocations))
PrintN("M4 renderer sweep clip values: min=" + Str(gClipMin) +
         " max=" + Str(gClipMax) + " observations=" + Str(gClipCount))
PrintN("M4 renderer sweep diagnostics: " + csvPath + " and " + jsonPath +
         " (ignored build storage)")
  PrintN("M4 renderer sweep RESULT: " +
         Bool(gFailureCount = 0 And gSuccessCount = gScenarioCount And
              gScenarioCount = 288))
  If gFailureCount <> 0 Or gSuccessCount <> gScenarioCount Or gScenarioCount <> 288
    End 1
  EndIf
  End 0
EndProcedure

Main()
