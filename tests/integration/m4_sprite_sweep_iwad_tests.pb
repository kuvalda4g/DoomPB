; -----------------------------------------------------------------------------
; DoomPB - M4-04 permanent sprite-enabled owner-IWAD sweep (SPS)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Optional owner-IWAD harness: all 36 Ultimate Doom maps x eight raw BAM headings
; through the actual production sky + masked + sprite pipeline. Each tuple is
; rendered twice and compared byte-for-byte; every sprite accounting invariant,
; pending masked consumption, overlay union, caps and WAD identity are audited.
; No window, WAD write, commercial pixel export or gameplay state is used.
; Diagnostics stay under ignored build/. Without an IWAD path: NOT RUN, 0/0, exit0.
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
XIncludeFile "wall_texture_support.pbi"

#SPS_FramePixels = 64000
#SPS_KnownIwadSize = 12408292
#SPS_KnownIwadMd5 = "c4fe9fd920207691a9f493668e0a2083"
#SPS_Md5MaxBytes = 268435456
#SPS_FNV_Offset = -3750763034362895579
#SPS_FNV_Prime = 1099511628211
#SPS_MaxWorkBytes = 134217728

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gScenarioCount.i = 0
Global gSuccessCount.i = 0
Global gCsvFile.i = 0
Global gJsonFile.i = 0
Global gMaxObjects.l = 0
Global gMaxVisible.l = 0
Global gMaxRequests.l = 0
Global gMaxCachePosts.l = 0
Global gMaxWorkBytes.q = 0
Global gMaxAlloc.l = 0
Global gMaxWrites.l = 0
Global gMaxUnion.l = 0
Global gMaxMaskedCells.l = 0
Global gMaxOutOfPost.l = 0
Global gSpriteScenarios.i = 0
Global gFullbrightScenarios.i = 0
Global gFuzzScenarios.i = 0
Global gInterleaveScenarios.i = 0
Global gInterleaveZeroColumnScenarios.i = 0
Global gMaskedScenarios.i = 0
Global gClampScenarios.i = 0
Global gSpriteClampScenarios.i = 0
Global gMaskedClampScenarios.i = 0
Global gSpriteClampTotal.q = 0
Global gMaskedClampTotal.q = 0
Global gZeroVisibleScenarios.i = 0
Global gFirstFuzz.s = ""
Global gFirstInterleave.s = ""
Global gFirstSpriteClamp.s = ""
Global gFirstMaskedClamp.s = ""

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
  If fileSize <= 0 Or fileSize > #SPS_Md5MaxBytes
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
  Protected hash.q = #SPS_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> 320 Or *Frame\Height <> 200 Or
     *Frame\PixelCount <> #SPS_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SPS_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #SPS_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameEquals(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i

  If *A = 0 Or *B = 0 Or *A\Pixels = 0 Or *B\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #SPS_FramePixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure WriteScenario(Map.s, Heading.q, X.l, Y.l, Z.l, Sub.l, Sector.l,
                       Success.i, Phase.s, ErrorText.s, Hash.q,
                       *Stats.SpriteRenderStats, RepeatOk.i)
  Protected escaped.s
  Protected line.s

  If gCsvFile <> 0
    line = Map + "," + Str(Heading) + ",$" + Hex32(Heading) + "," +
           Str(X) + "," + Str(Y) + "," + Str(Z) + "," + Str(Sub) + "," +
           Str(Sector) + "," + Str(Success) + "," + Phase + "," +
           ReplaceString(ErrorText, ",", ";") + "," + Hex64(Hash) + "," +
           Str(*Stats\Things) + "," + Str(*Stats\Admitted) + "," +
           Str(*Stats\Listed) + "," + Str(*Stats\FilteredStart) + "," +
           Str(*Stats\FilteredDeathmatch) + "," + Str(*Stats\FilteredMultiplayer) + "," +
           Str(*Stats\FilteredSkill) + "," + Str(*Stats\FilteredNoSector) + "," +
           Str(*Stats\RejectedNonpositive) + "," + Str(*Stats\RejectedCommercialOnly) + "," +
           Str(*Stats\SectorVisits) + "," + Str(*Stats\UniqueSectors) + "," +
           Str(*Stats\DuplicateVisits) + "," + Str(*Stats\ZeroSpanVisits) + "," +
           Str(*Stats\Projected) + "," + Str(*Stats\Visible) + "," +
           Str(*Stats\RejectedNear) + "," + Str(*Stats\RejectedSide) + "," +
           Str(*Stats\RejectedOffRight) + "," + Str(*Stats\RejectedOffLeft) + "," +
           Str(*Stats\RejectedEmpty) + "," + Str(*Stats\RequestCount) + "," +
           Str(*Stats\CacheCount) + "," + Str(*Stats\CachePosts) + "," +
           Str(*Stats\CacheDataBytes) + "," + Str(*Stats\Drawn) + "," +
           Str(*Stats\Writes) + "," + Str(*Stats\UniquePixels) + "," +
           Str(*Stats\RepeatedWrites) + "," + Str(*Stats\FullbrightPixels) + "," +
           Str(*Stats\FuzzPixels) + "," + Str(*Stats\MaskedPartialCalls) + "," +
           Str(*Stats\MaskedPartialColumns) + "," + Str(*Stats\MaskedFinalCalls) + "," +
           Str(*Stats\MaskedFinalColumns) + "," + Str(*Stats\MaskedSkippedConsumed) + "," +
           Str(*Stats\UnionUnique) + "," + Str(*Stats\MaskedIntersection) + "," +
           Str(*Stats\OutsideDiff) + "," + Str(*Stats\MaskErrors) + "," +
           Str(*Stats\OutOfPostSamples) + "," + Str(*Stats\WorkBytes) + "," +
           Str(*Stats\Allocations) + "," + Str(RepeatOk)
    WriteStringN(gCsvFile, line)
  EndIf
  If gJsonFile <> 0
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
      Chr(34) + "things" + Chr(34) + ":" + Str(*Stats\Things) + "," +
      Chr(34) + "admitted" + Chr(34) + ":" + Str(*Stats\Admitted) + "," +
      Chr(34) + "listed" + Chr(34) + ":" + Str(*Stats\Listed) + "," +
      Chr(34) + "visible" + Chr(34) + ":" + Str(*Stats\Visible) + "," +
      Chr(34) + "projected" + Chr(34) + ":" + Str(*Stats\Projected) + "," +
      Chr(34) + "requests" + Chr(34) + ":" + Str(*Stats\RequestCount) + "," +
      Chr(34) + "cache" + Chr(34) + ":" + Str(*Stats\CacheCount) + "," +
      Chr(34) + "drawn" + Chr(34) + ":" + Str(*Stats\Drawn) + "," +
      Chr(34) + "writes" + Chr(34) + ":" + Str(*Stats\Writes) + "," +
      Chr(34) + "unique" + Chr(34) + ":" + Str(*Stats\UniquePixels) + "," +
      Chr(34) + "repeated" + Chr(34) + ":" + Str(*Stats\RepeatedWrites) + "," +
      Chr(34) + "fullbright" + Chr(34) + ":" + Str(*Stats\FullbrightPixels) + "," +
      Chr(34) + "fuzz" + Chr(34) + ":" + Str(*Stats\FuzzPixels) + "," +
      Chr(34) + "masked_partial" + Chr(34) + ":" + Str(*Stats\MaskedPartialCalls) + "," +
      Chr(34) + "masked_final" + Chr(34) + ":" + Str(*Stats\MaskedFinalCalls) + "," +
      Chr(34) + "union" + Chr(34) + ":" + Str(*Stats\UnionUnique) + "," +
      Chr(34) + "intersection" + Chr(34) + ":" + Str(*Stats\MaskedIntersection) + "," +
      Chr(34) + "outside" + Chr(34) + ":" + Str(*Stats\OutsideDiff) + "," +
      Chr(34) + "mask_errors" + Chr(34) + ":" + Str(*Stats\MaskErrors) + "," +
      Chr(34) + "out_of_post" + Chr(34) + ":" + Str(*Stats\OutOfPostSamples) + "," +
      Chr(34) + "work_bytes" + Chr(34) + ":" + Str(*Stats\WorkBytes) + "," +
      Chr(34) + "allocations" + Chr(34) + ":" + Str(*Stats\Allocations) + "," +
      Chr(34) + "repeat_ok" + Chr(34) + ":" + Str(RepeatOk) + "}")
  EndIf
EndProcedure

Procedure TestScenario(MapName.s, Heading.q,
                       *Projection.Projection, *Flats.FlatCatalog,
                       *Textures.TextureCatalog, *Colormap.ColormapSet,
                       *Level.MapLevel, *View.WallView,
                       *Frame.FrameBuffer, *Frame2.FrameBuffer,
                       *Result.PlaneRenderResult, *Result2.PlaneRenderResult,
                       *Sky.SkyConfig, *Masked.MaskedRenderConfig,
                       *Sprite.SpriteRenderConfig, *Catalog.SpriteCatalog,
                       MapOk.i, MapError.s, LoadSub.l, LoadSector.l,
                       LoadX.l, LoadY.l, LoadZ.l)
  Protected ok.i = 0
  Protected repeatOk.i = 0
  Protected hash.q = 0
  Protected repeatHash.q = 0
  Protected phase.s = "ok"
  Protected errorText.s = ""
  Protected stats.SpriteRenderStats
  Protected stats2.SpriteRenderStats
  Protected frameOk.i = #False
  Protected repeatFrameOk.i = #False
  Protected statsOk.i = #False
  Protected filteredTotal.l = 0
  Protected sub.l = LoadSub
  Protected sector.l = LoadSector
  Protected x.l = LoadX
  Protected y.l = LoadY
  Protected z.l = LoadZ

  gScenarioCount + 1
  If MapOk = 0
    phase = "map"
    errorText = MapError
    gFailureCount + 1
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] FAIL map: " + errorText)
    FillMemory(@stats, Int(SizeOf(SpriteRenderStats)), 0)
    WriteScenario(MapName, Heading, x, y, z, sub, sector, 0, phase, errorText,
                  hash, @stats, 0)
    ProcedureReturn
  EndIf

  *View\Camera\Heading = Heading
  If FrameBufferClear(*Frame, 0) = #False Or FrameBufferClear(*Frame2, 0) = #False
    phase = "clear"
    errorText = FrameBufferLastError()
    ok = 0
  Else
    ok = PlaneRenderFrame(*Level, *View, *Projection, *Flats, *Textures,
                          *Colormap, *Frame, *Result, #False, 0, *Sky, *Masked,
                          *Sprite)
    If ok = 0
      phase = "render"
      errorText = PlaneRenderLastError()
    EndIf
  EndIf

  If ok <> 0
    statsOk = PlaneRenderGetSpriteStats(*Result, @stats)
    If statsOk = #False
      phase = "stats"
      errorText = PlaneRenderLastError()
      ok = 0
    EndIf
  EndIf

  If ok <> 0
    frameOk = Bool(FrameHash(*Frame) = *Result\Hash)
    hash = *Result\Hash
    If *Result\DrawSegCapturedColumns <> *Result\DrawSegConsumedColumns Or
       *Result\DrawSegPendingColumns <> 0 Or *Result\SpriteMaskErrors <> 0 Or
       *Result\SpriteOutsideDiff <> 0 Or stats\UnionUnique > #SPS_FramePixels Or
       stats\WorkBytes > #SPS_MaxWorkBytes
      phase = "sprite-accounting"
      errorText = "pending/consumed/union/work invariant failed"
      ok = 0
    EndIf
    ; NoSector objects are admitted but deliberately absent from sector lists.
    filteredTotal = stats\FilteredStart + stats\FilteredDeathmatch +
                    stats\FilteredMultiplayer + stats\FilteredSkill +
                    stats\RejectedNonpositive + stats\RejectedCommercialOnly
    If stats\Things < stats\Admitted Or stats\Admitted < stats\Listed Or
       stats\Listed <> stats\Admitted - stats\FilteredNoSector Or
       stats\Admitted <> stats\Things - filteredTotal
      phase = "thing-accounting"
      errorText = "THINGS admission/filter accounting failed"
      ok = 0
    EndIf
    If stats\Projected <> stats\Visible + stats\RejectedNear + stats\RejectedSide +
                           stats\RejectedOffRight + stats\RejectedOffLeft +
                           stats\RejectedEmpty + stats\RejectedBadScale
      phase = "projection-accounting"
      errorText = "projection reject accounting failed"
      ok = 0
    EndIf
    If stats\UniquePixels <> stats\Writes - stats\RepeatedWrites
      phase = "sprite-accounting"
      errorText = "sprite write/unique/repeat accounting failed"
      ok = 0
    EndIf
    If stats\Drawn > stats\Visible
      phase = "draw-accounting"
      errorText = "more sprites drawn than visible"
      ok = 0
    EndIf
    x = *View\Camera\X
    y = *View\Camera\Y
    z = *View\ViewZ
    sub = LoadSub
    sector = LoadSector
  EndIf

  If ok <> 0
    repeatOk = PlaneRenderFrame(*Level, *View, *Projection, *Flats, *Textures,
                                *Colormap, *Frame2, *Result2, #False, 0, *Sky,
                                *Masked, *Sprite)
    If repeatOk = 0
      phase = "repeat-render"
      errorText = PlaneRenderLastError()
      ok = 0
    Else
      repeatHash = *Result2\Hash
      repeatFrameOk = FrameEquals(*Frame, *Frame2)
      If repeatHash <> hash Or repeatFrameOk = #False
        phase = "repeat"
        errorText = "repeat hash/bytes differ"
        ok = 0
      EndIf
      If PlaneRenderGetSpriteStats(*Result2, @stats2) = #False Or
         stats2\Visible <> stats\Visible Or stats2\Writes <> stats\Writes Or
         stats2\UnionUnique <> stats\UnionUnique Or
         stats2\FuzzPixels <> stats\FuzzPixels
        phase = "repeat-accounting"
        errorText = "repeat sprite statistics differ"
        ok = 0
      EndIf
      PlaneRenderResultReset(*Result2)
    EndIf
  EndIf

  If frameOk = #False And ok <> 0
    phase = "frame"
    errorText = "frame hash mismatch"
    ok = 0
  EndIf

  If ok <> 0
    gSuccessCount + 1
    If stats\Admitted > gMaxObjects : gMaxObjects = stats\Admitted : EndIf
    If stats\Visible > gMaxVisible : gMaxVisible = stats\Visible : EndIf
    If stats\RequestCount > gMaxRequests : gMaxRequests = stats\RequestCount : EndIf
    If stats\CachePosts > gMaxCachePosts : gMaxCachePosts = stats\CachePosts : EndIf
    If stats\WorkBytes > gMaxWorkBytes : gMaxWorkBytes = stats\WorkBytes : EndIf
    If stats\Allocations > gMaxAlloc : gMaxAlloc = stats\Allocations : EndIf
    If stats\Writes > gMaxWrites : gMaxWrites = stats\Writes : EndIf
    If stats\UnionUnique > gMaxUnion : gMaxUnion = stats\UnionUnique : EndIf
    If stats\OutOfPostSamples > gMaxOutOfPost : gMaxOutOfPost = stats\OutOfPostSamples : EndIf
    If *Result\DrawSegMaskedCells > gMaxMaskedCells : gMaxMaskedCells = *Result\DrawSegMaskedCells : EndIf
    If stats\Visible > 0
      gSpriteScenarios + 1
    EndIf
    If stats\FullbrightPixels > 0
      gFullbrightScenarios + 1
    EndIf
    If stats\FuzzPixels > 0
      gFuzzScenarios + 1
      If gFirstFuzz = ""
        gFirstFuzz = MapName + " $" + Hex32(Heading)
      EndIf
    EndIf
    If stats\MaskedPartialCalls > 0
      gInterleaveScenarios + 1
      If stats\MaskedPartialColumns <= 0
        gInterleaveZeroColumnScenarios + 1
      EndIf
      If gFirstInterleave = ""
        gFirstInterleave = MapName + " $" + Hex32(Heading)
      EndIf
    EndIf
    If *Result\DrawSegMaskedRecords > 0
      gMaskedScenarios + 1
    EndIf
    If stats\Visible = 0
      gZeroVisibleScenarios + 1
    EndIf
    If stats\OutOfPostSamples > 0
      gClampScenarios + 1
      gSpriteClampScenarios + 1
      gSpriteClampTotal + stats\OutOfPostSamples
      If gFirstSpriteClamp = ""
        gFirstSpriteClamp = MapName + " $" + Hex32(Heading)
      EndIf
    EndIf
    If *Result\MaskedOutOfPostSamples > 0
      gClampScenarios + 1
      gMaskedClampScenarios + 1
      gMaskedClampTotal + *Result\MaskedOutOfPostSamples
      If gFirstMaskedClamp = ""
        gFirstMaskedClamp = MapName + " $" + Hex32(Heading)
      EndIf
    EndIf
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] OK hash=" + Hex64(hash) +
           " things=" + Str(stats\Admitted) + " visible=" + Str(stats\Visible) +
           " writes=" + Str(stats\Writes) + " full=" + Str(stats\FullbrightPixels) +
           " fuzz=" + Str(stats\FuzzPixels) + " partial=" +
           Str(stats\MaskedPartialCalls) + " union=" + Str(stats\UnionUnique))
  Else
    gFailureCount + 1
    PrintN("  [" + MapName + " $" + Hex32(Heading) + "] FAIL " + phase + ": " + errorText)
  EndIf
  gAssertionCount + 1
  WriteScenario(MapName, Heading, x, y, z, sub, sector, Bool(ok <> 0), phase,
                errorText, hash, @stats, Bool(repeatOk <> 0 And repeatFrameOk <> 0))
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
  Protected sprites.SpriteCatalog
  Protected spriteConfig.SpriteRenderConfig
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
  Protected csvPath.s = "build/m4_sprite_sweep.csv"
  Protected jsonPath.s = "build/m4_sprite_sweep.jsonl"

  If iwadPath = ""
    PrintN("M4 sprite sweep: NOT RUN (no owner IWAD path), 0 cases / 0 assertions")
    End 0
  EndIf
  If FileSize(iwadPath) <= 0
    PrintN("M4 sprite sweep: supplied IWAD is missing or unreadable: " + iwadPath)
    End 1
  EndIf

  beforeSize = FileSize(iwadPath)
  beforeMd5 = FileMd5(iwadPath)
  PrintN("M4 sprite sweep: IWAD size=" + Str(beforeSize) + " md5=" + beforeMd5)

  If WADOpen(iwadPath) = #False
    PrintN("M4 sprite sweep: WAD open failed: " + WADLastError())
    End 1
  EndIf
  If WallTexDecodeWallCatalog(@pnames, @catalog) = #False Or
     WallTexDecodeWallFlats(@flats) = #False Or
     WallTexDecodeWallColormap(@colormap) = #False Or
     ProjectionInitClassic(@projection) = #False Or
     SpriteCatalogBuild(@sprites) = #False
    PrintN("M4 sprite sweep: resource/projection/sprite-catalog initialization failed")
    WADClose()
    End 1
  EndIf
  If FrameBufferCreate(@frame, 320, 200) = #False Or
     FrameBufferCreate(@frame2, 320, 200) = #False
    PrintN("M4 sprite sweep: framebuffer allocation failed: " + FrameBufferLastError())
    End 1
  EndIf
  If PlaneRenderResultReset(@result) = #False Or
     PlaneRenderResultReset(@result2) = #False
    PrintN("M4 sprite sweep: result initialization failed")
    End 1
  EndIf
  If MaskedRenderConfigInit(@masked, #True) = #False
    PrintN("M4 sprite sweep: masked config initialization failed: " + MaskedDrawLastError())
    End 1
  EndIf
  If SpriteRenderConfigInit(@spriteConfig, #True, @sprites) = #False
    PrintN("M4 sprite sweep: sprite config initialization failed: " + SpriteRenderLastError())
    End 1
  EndIf

  gCsvFile = CreateFile(#PB_Any, csvPath)
  gJsonFile = CreateFile(#PB_Any, jsonPath)
  If gCsvFile = 0 Or gJsonFile = 0
    PrintN("M4 sprite sweep: cannot create local diagnostics under build/")
    End 1
  EndIf
  WriteStringN(gCsvFile,
    "map,heading,heading_hex,x,y,z,subsector,sector,success,phase,error,hash," +
    "things,admitted,listed,starts,dmstarts,mp,skill,nosector,nonpositive," +
    "commercial_only,visits,unique_sectors,duplicate_visits,zero_span_visits," +
    "projected,visible,near,side,off_right,off_left,empty,requests,cache," +
    "cache_posts,cache_data_bytes,drawn,writes,unique,repeated,fullbright,fuzz," +
    "masked_partial_calls,masked_partial_columns,masked_final_calls," +
    "masked_final_columns,masked_skipped,union,intersection,outside,mask_errors," +
    "out_of_post,work_bytes,allocations,repeat_ok")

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

      BeginCase(mapName, "sprite-enabled eight-heading owner sweep")
      For headingIndex = 0 To 7
        headings = headingIndex * headingStep
        If mapOk <> 0
          TestScenario(mapName, headings, @projection, @flats, @catalog,
                       @colormap, @level, @view, @frame, @frame2, @result,
                       @result2, @sky, @masked, @spriteConfig, @sprites,
                       1, "", sub, sector, view\Camera\X, view\Camera\Y,
                       view\ViewZ)
        Else
          TestScenario(mapName, headings, @projection, @flats, @catalog,
                       @colormap, @level, @view, @frame, @frame2, @result,
                       @result2, @sky, @masked, @spriteConfig, @sprites,
                       0, mapError, 0, 0, 0, 0, 0)
        EndIf
      Next
      If loadOk <> 0
        MapLevelReset(@level)
      EndIf
    Next
  Next
  elapsedMs = ElapsedMilliseconds() - startMs

  If gCsvFile <> 0
    CloseFile(gCsvFile)
    gCsvFile = 0
  EndIf
  If gJsonFile <> 0
    CloseFile(gJsonFile)
    gJsonFile = 0
  EndIf

  PlaneRenderResultReset(@result)
  PlaneRenderResultReset(@result2)
  FrameBufferReset(@frame)
  FrameBufferReset(@frame2)
  SpriteCatalogReset(@sprites)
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
        "owner IWAD identity unchanged after read-only sprite sweep")
  Check(Bool(gScenarioCount = 288),
        "exactly 288 unique map/heading sprite scenarios executed")
  Check(Bool(gSuccessCount = gScenarioCount),
        "all sprite sweep scenarios rendered with valid accounting")
  Check(Bool(gMaxWorkBytes <= #SPS_MaxWorkBytes And gMaxObjects <= 65536 And
             gMaxVisible <= 65536 And gMaxRequests <= 65536),
        "sprite sweep maxima stay within checked object/visible/request/work budgets")
  Check(Bool(gMaxUnion <= #SPS_FramePixels And gMaxOutOfPost >= 0),
        "sprite union stays within the canonical frame")
  Check(Bool(gInterleaveZeroColumnScenarios = 0),
        "every interleaving scenario consumes at least one pending masked column")

  PrintN("")
  PrintN("M4 sprite sweep summary: scenarios=" + Str(gScenarioCount) +
         " successes=" + Str(gSuccessCount) + " failures=" + Str(gFailureCount) +
         " cases=" + Str(gCaseCount) + " assertions=" + Str(gAssertionCount) +
         " elapsed_ms=" + Str(elapsedMs))
  PrintN("M4 sprite sweep maxima: objects=" + Str(gMaxObjects) +
         " visible=" + Str(gMaxVisible) + " requests=" + Str(gMaxRequests) +
         " cache_posts=" + Str(gMaxCachePosts) + " writes=" + Str(gMaxWrites) +
         " union=" + Str(gMaxUnion) + " masked_cells=" + Str(gMaxMaskedCells) +
         " work_bytes=" + Str(gMaxWorkBytes) + " allocations=" + Str(gMaxAlloc))
  PrintN("M4 sprite sweep coverage: sprite=" + Str(gSpriteScenarios) +
         " fullbright=" + Str(gFullbrightScenarios) + " fuzz=" + Str(gFuzzScenarios) +
         " masked=" + Str(gMaskedScenarios) + " interleave=" + Str(gInterleaveScenarios) +
         " interleave_zero_columns=" + Str(gInterleaveZeroColumnScenarios) +
         " zero_visible=" + Str(gZeroVisibleScenarios) +
         " clamp=" + Str(gClampScenarios) + " sprite_clamp_scenarios=" +
         Str(gSpriteClampScenarios) + " masked_clamp_scenarios=" +
         Str(gMaskedClampScenarios))
  PrintN("M4 sprite sweep clamp totals: sprite=" + Str(gSpriteClampTotal) +
         " masked=" + Str(gMaskedClampTotal) +
         " first_sprite=" + gFirstSpriteClamp + " first_masked=" + gFirstMaskedClamp)
  PrintN("M4 sprite sweep first fuzz: " + gFirstFuzz + "; first interleave: " + gFirstInterleave)
  PrintN("M4 sprite sweep diagnostics: " + csvPath + " and " + jsonPath +
         " (ignored build storage)")
  PrintN("M4 sprite sweep RESULT: " +
         Bool(gFailureCount = 0 And gSuccessCount = gScenarioCount And gScenarioCount = 288))
  If gFailureCount <> 0 Or gSuccessCount <> gScenarioCount Or gScenarioCount <> 288
    End 1
  EndIf
  End 0
EndProcedure

Main()
