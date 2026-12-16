; -----------------------------------------------------------------------------
; DoomPB - M4-07 full static renderer benchmark (BEN4-01)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Test/integration benchmark for the full static software renderer pipeline:
; sky + regular planes + opaque textured walls + masked drawsegs + world
; sprites + pistol PSprite + explicit picture animation snapshot.
;
; Default mode uses wholly synthetic animation-support resources only:
;   (a) cold WAD open/catalog decode/map load/view/projection/frame render/
;       cleanup: 2 warmups + 11 measured;
;   (b) warm already-loaded resources but a complete PlaneRenderFrame:
;       20 warmups + 100 measured;
;   (c) separate nearest-neighbor RGBA 3x conversion: 20 warmups + 100 measured.
; Optional explicit owner IWAD argument benchmarks E1M1/E1M6/E3M6/E4M1 with
; 3 warmups + 20 measured each on already-loaded resources. No owner-IWAD pixels
; or hashes are committed; reported owner hashes are observed NOT LOCKED.
; Synthetic render-only timings are not gameplay FPS or 35 Hz logic timing.
; No hard performance threshold can fail due host variance; failures are only
; missing/failed frames, validation mismatches, clock errors or bad statistics.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "animation_support.pbi"
XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "../fixtures/m4_animation_overlay_golden.pbi"
XIncludeFile "../../src/Platform/FrameOutput.pbi"

#BEN4_Pixels = 64000
#BEN4_W = 320
#BEN4_H = 200
#BEN4_ColdWarmups = 2
#BEN4_ColdMeasured = 11
#BEN4_WarmWarmups = 20
#BEN4_WarmMeasured = 100
#BEN4_ConvertWarmups = 20
#BEN4_ConvertMeasured = 100
#BEN4_OwnerWarmups = 3
#BEN4_OwnerMeasured = 20
#BEN4_KnownSize = 12408292
#BEN4_KnownMd5 = "c4fe9fd920207691a9f493668e0a2083"
#BEN4_Scale = 3
#BEN4_ScaledW = 960
#BEN4_ScaledH = 600
#BEN4_ScaledBytes = 960 * 600 * 4

CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  #BEN4_ClockKind = 1
Import "kernel32.lib"
  QueryPerformanceFrequency(*Frequency)
  QueryPerformanceCounter(*Count)
EndImport
CompilerElse
  #BEN4_ClockKind = 2
CompilerEndIf

Global gBENCases.i = 0
Global gBENAssertions.i = 0
Global gBENFailures.i = 0
Global gBENFrequency.q = 0
Global gBENResolutionUS.q = 0
Global gBENScene.AnimScene
Global gMRRPSprite.PSpriteRenderConfig

Structure BenchRenderSummary
  Hash.q
  Allocations.l
  Spans.l
  Visplanes.l
  DrawSegs.l
  MaskedCells.l
  SpriteVisible.l
  SpriteWrites.l
  PSpriteWrites.l
  WorkBytes.q
  ProvenanceBytes.q
EndStructure

Global gBENWarmSummary.BenchRenderSummary
Global gBENColdSummary.BenchRenderSummary

Procedure BENBegin(Id.s, Title.s)
  gBENCases + 1
  PrintN("")
  PrintN("[" + Id + "] " + Title)
EndProcedure

Procedure BENCheckRaw(Ok.i, Desc.s)
  gBENAssertions + 1
  If Ok = 0
    gBENFailures + 1
    PrintN("  FAIL: " + Desc)
  Else
    PrintN("  ok: " + Desc)
  EndIf
EndProcedure

Macro BENCheck(Expr, Desc)
  BENCheckRaw(Bool(Expr), Desc)
EndMacro

Procedure.i BENInitializeClock(*Frequency.Quad, *ResolutionUS.Quad)
  Protected measuredFrequency.q = 0
  PokeQ(*Frequency, 0)
  PokeQ(*ResolutionUS, 0)
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
    If QueryPerformanceFrequency(*Frequency) = 0
      ProcedureReturn #False
    EndIf
    measuredFrequency = PeekQ(*Frequency)
    If measuredFrequency <= 0
      ProcedureReturn #False
    EndIf
    PokeQ(*ResolutionUS, (1000000 + measuredFrequency - 1) / measuredFrequency)
  CompilerElse
    PokeQ(*Frequency, 1000)
    PokeQ(*ResolutionUS, 1000)
  CompilerEndIf
  ProcedureReturn #True
EndProcedure

Procedure.q BENTicksNow()
  Protected ticks.q = 0
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
    If QueryPerformanceCounter(@ticks) = 0
      ProcedureReturn 0
    EndIf
  CompilerElse
    ticks = ElapsedMilliseconds()
  CompilerEndIf
  ProcedureReturn ticks
EndProcedure

Procedure.q BENElapsedUS(StartTicks.q, StopTicks.q, Frequency.q)
  Protected difference.q = StopTicks - StartTicks
  If difference < 0 Or Frequency <= 0
    ProcedureReturn -1
  EndIf
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
    ProcedureReturn (difference * 1000000) / Frequency
  CompilerElse
    ProcedureReturn difference * 1000
  CompilerEndIf
EndProcedure

Procedure.i BENTimingStats(*Values.Quad, Count.l, *Min.Quad, *Median.Quad,
                          *P95.Quad, *Mean.Quad)
  Protected i.l
  Protected j.l
  Protected key.q = 0
  Protected left.q = 0
  Protected total.q = 0
  Protected p95Index.l = 0
  PokeQ(*Min, -1)
  PokeQ(*Median, -1)
  PokeQ(*P95, -1)
  PokeQ(*Mean, -1)
  If *Values = 0 Or Count <= 0
    ProcedureReturn #False
  EndIf
  For i = 1 To Count - 1
    key = PeekQ(*Values + Int(i) * SizeOf(Quad))
    j = i - 1
    While j >= 0
      left = PeekQ(*Values + Int(j) * SizeOf(Quad))
      If left > key
        PokeQ(*Values + Int(j + 1) * SizeOf(Quad), left)
        j = j - 1
      Else
        Break
      EndIf
    Wend
    PokeQ(*Values + Int(j + 1) * SizeOf(Quad), key)
  Next
  total = 0
  For i = 0 To Count - 1
    total = total + PeekQ(*Values + Int(i) * SizeOf(Quad))
  Next
  PokeQ(*Min, PeekQ(*Values + 0))
  PokeQ(*Median, PeekQ(*Values + Int(Count / 2) * SizeOf(Quad)))
  p95Index = Int((Int(Count) * 95) / 100)
  If p95Index >= Count
    p95Index = Count - 1
  EndIf
  PokeQ(*P95, PeekQ(*Values + Int(p95Index) * SizeOf(Quad)))
  PokeQ(*Mean, total / Int(Count))
  ProcedureReturn #True
EndProcedure

Procedure.q BENFrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i
  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #BEN4_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i BENFillSummary(*Summary.BenchRenderSummary, *Result.PlaneRenderResult)
  If *Result = 0 Or *Result\Ready = 0
    ProcedureReturn #False
  EndIf
  *Summary\Hash = *Result\Hash
  *Summary\Allocations = *Result\Allocations
  *Summary\Spans = *Result\SpanCount
  *Summary\Visplanes = *Result\Visplanes
  *Summary\DrawSegs = *Result\DrawSegCount
  *Summary\MaskedCells = *Result\DrawSegMaskedCells
  *Summary\SpriteVisible = *Result\SpriteVisible
  *Summary\SpriteWrites = *Result\SpriteWrites
  *Summary\PSpriteWrites = *Result\PSpriteTotalWrites
  *Summary\WorkBytes = *Result\SpriteWorkBytes + *Result\PSpriteWorkBytes +
                       *Result\MaskedCachePeakBytes + *Result\SpriteCachePeakBytes
  *Summary\ProvenanceBytes = *Result\ProvenanceBytes
  ProcedureReturn #True
EndProcedure

Procedure.i BENResultInvariants(*Result.PlaneRenderResult, *Frame.FrameBuffer)
  If *Result\Ready = 0 Or *Result\Hash <> BENFrameHash(*Frame)
    ProcedureReturn #False
  EndIf
  If *Result\SkyWallUnique + *Result\SkyRegularUnique + *Result\SkySkyUnique +
     *Result\SkyUncoveredPixels <> #BEN4_Pixels
    ProcedureReturn #False
  EndIf
  If *Result\WallSourceOverlapsVerified <> *Result\WallSourceOverlaps Or
     *Result\WallCoveredPixels + *Result\WallSourceOverlapsVerified <> *Result\WallDrawnPixels
    ProcedureReturn #False
  EndIf
  If *Result\DrawSegCapturedColumns <> *Result\DrawSegMaskedCells Or
     *Result\DrawSegConsumedColumns <> *Result\DrawSegMaskedCells Or
     *Result\DrawSegPendingColumns <> 0 Or
     *Result\MaskedOutsideOverlayDiff <> 0
    ProcedureReturn #False
  EndIf
  If *Result\SpriteWrites <> *Result\SpriteUniquePixels + *Result\SpriteRepeatedWrites Or
     *Result\SpriteOutsideDiff <> 0 Or *Result\SpriteMaskErrors <> 0
    ProcedureReturn #False
  EndIf
  If *Result\PSpriteTotalWrites <> *Result\PSpriteWeaponWrites + *Result\PSpriteFlashWrites Or
     *Result\PSpriteWeaponWrites <> *Result\PSpriteWeaponUnique + *Result\PSpriteWeaponRepeated Or
     *Result\PSpriteOutsideDiff <> 0 Or *Result\PSpriteMaskErrors <> 0
    ProcedureReturn #False
  EndIf
  If *Result\AnimEnabled <> 1 Or *Result\AnimLevelTime <> 8
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

; Cold benchmark: performs full open/decode/map/view/config/render/cleanup.
Procedure.i BENColdFrame(Path.s, ExpectedHash.q, *Summary.BenchRenderSummary)
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected sprites.SpriteCatalog
  Protected level.MapLevel
  Protected view.WallView
  Protected proj.Projection
  Protected sky.SkyConfig
  Protected masked.MaskedRenderConfig
  Protected spriteCfg.SpriteRenderConfig
  Protected pspriteCfg.PSpriteRenderConfig
  Protected animCfg.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected ok.i = #False

  If WADOpen(Path) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@p, @t) = #False Or
     WallTexDecodeWallFlats(@f) = #False Or
     WallTexDecodeWallColormap(@c) = #False Or
     SpriteCatalogBuild(@sprites) = #False Or
     ProjectionInitClassic(@proj) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", @level) = #False Or
     MapLevelValidateResources(@level, @f, @t) = #False Or
     WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector) = #False Or
     SkyConfigFromMapName("E1M1", @sky) = #False Or
     SkyConfigResolveTexture(@sky, @t) = #False Or
     MaskedRenderConfigInit(@masked, #True) = #False Or
     SpriteRenderConfigInit(@spriteCfg, #True, @sprites) = #False Or
     PSpriteConfigInit(@pspriteCfg, 1, 0, @sprites) = #False Or
     PicAnimConfigInit(@animCfg, #True, 8) = #False Or
     PicAnimFrameBuild(@animFrame, @animCfg, @t, @f) = #False Or
     FrameBufferCreate(@frame, 320, 200) = #False Or
     PlaneRenderResultReset(@result) = #False
    PicAnimFrameReset(@animFrame)
    FrameBufferReset(@frame)
    PlaneRenderResultReset(@result)
    SkyConfigReset(@sky)
    MapLevelReset(@level)
    WallViewReset(@view)
    ProjectionReset(@proj)
    SpriteCatalogReset(@sprites)
    FlatCatalogReset(@f)
    TextureCatalogReset(@t)
    PNamesReset(@p)
    ColormapReset(@c)
    WADClose()
    ProcedureReturn #False
  EndIf
  ok = PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result,
                        #True, 0, @sky, @masked, @spriteCfg, @pspriteCfg,
                        @animFrame)
  If ok <> 0
    ok = Bool(result\Hash = ExpectedHash And BENResultInvariants(@result, @frame))
  EndIf
  If ok <> 0
    ok = BENFillSummary(*Summary, @result)
  EndIf
  PicAnimFrameReset(@animFrame)
  FrameBufferReset(@frame)
  PlaneRenderResultReset(@result)
  SkyConfigReset(@sky)
  MapLevelReset(@level)
  WallViewReset(@view)
  ProjectionReset(@proj)
  SpriteCatalogReset(@sprites)
  FlatCatalogReset(@f)
  TextureCatalogReset(@t)
  PNamesReset(@p)
  ColormapReset(@c)
  WADClose()
  ProcedureReturn ok
EndProcedure





Procedure.i BENWarmFramePrebuilt(ExpectedHash.q, *Anim.PicAnimFrame,
                                 *Summary.BenchRenderSummary)
  Protected ok.i
  ok = PlaneRenderFrame(@gBENScene\Level, @gBENScene\View, @gBENScene\Projection,
                        @gBENScene\F, @gBENScene\C, @gBENScene\Cm,
                        @gBENScene\Target, @gBENScene\Result, #True, 0,
                        @gBENScene\Sky, @gBENScene\Masked, @gBENScene\SpriteCfg,
                        @gBENScene\PSpriteCfg, *Anim)
  If ok = 0
    ProcedureReturn #False
  EndIf
  If gBENScene\Result\Hash <> ExpectedHash Or
     BENResultInvariants(@gBENScene\Result, @gBENScene\Target) = #False
    ProcedureReturn #False
  EndIf
  If *Summary <> 0
    If BENFillSummary(*Summary, @gBENScene\Result) = #False
      ProcedureReturn #False
    EndIf
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i BENOpenWarm(Variant.l, *OutAnim.PicAnimFrame,
                       *OutCfg.PicAnimConfig, *OutHash.Quad)
  If AnimSupportOpen(@gBENScene, "", Variant) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(@gBENScene\Target, 320, 200) = #False
    AnimSupportClose(@gBENScene)
    ProcedureReturn #False
  EndIf
  If SkyConfigResolveTexture(@gBENScene\Sky, @gBENScene\C) = #False
    AnimSupportClose(@gBENScene)
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@gBENScene\PSpriteCfg, 1, 0, @gBENScene\Sprites) = #False
    AnimSupportClose(@gBENScene)
    ProcedureReturn #False
  EndIf
  If PicAnimConfigInit(*OutCfg, #True, 8) = #False Or
     PicAnimFrameBuild(*OutAnim, *OutCfg, @gBENScene\C, @gBENScene\F) = #False
    PicAnimFrameReset(*OutAnim)
    AnimSupportClose(@gBENScene)
    ProcedureReturn #False
  EndIf
  If PlaneRenderFrame(@gBENScene\Level, @gBENScene\View, @gBENScene\Projection,
                      @gBENScene\F, @gBENScene\C, @gBENScene\Cm,
                      @gBENScene\Target, @gBENScene\Result, #True, 0,
                      @gBENScene\Sky, @gBENScene\Masked, @gBENScene\SpriteCfg,
                      @gBENScene\PSpriteCfg, *OutAnim) = #False
    PicAnimFrameReset(*OutAnim)
    AnimSupportClose(@gBENScene)
    ProcedureReturn #False
  EndIf
  *OutHash\q = gBENScene\Result\Hash
  ProcedureReturn #True
EndProcedure

Procedure.i BENMakeConversionScene(*Frame.FrameBuffer, *Pal.PaletteSet)
  Protected *palBytes.Byte = AllocateMemory(768)
  Protected *pixels.Byte = AllocateMemory(#BEN4_Pixels)
  Protected i.i
  Protected x.i
  Protected y.i
  If *palBytes = 0 Or *pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 255
    PokeA(*palBytes + i * 3, (i * 3 + 5) & 255)
    PokeA(*palBytes + i * 3 + 1, (i * 5 + 7) & 255)
    PokeA(*palBytes + i * 3 + 2, (i * 11 + 13) & 255)
  Next
  If PaletteDecode(*palBytes, 768, *Pal) = #False
    FreeMemory(*palBytes)
    FreeMemory(*pixels)
    ProcedureReturn #False
  EndIf
  For y = 0 To #BEN4_H - 1
    For x = 0 To #BEN4_W - 1
      PokeA(*pixels + y * #BEN4_W + x, (x * 7 + y * 13) & 255)
    Next
  Next
  If FrameBufferCreate(*Frame, #BEN4_W, #BEN4_H) = #False
    PaletteReset(*Pal)
    FreeMemory(*palBytes)
    FreeMemory(*pixels)
    ProcedureReturn #False
  EndIf
  CopyMemory(*pixels, *Frame\Pixels, #BEN4_Pixels)
  FreeMemory(*pixels)
  FreeMemory(*palBytes)
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Main benchmark
; ---------------------------------------------------------------------------
Procedure.i BENMain()
  OpenConsole()
  Protected path.s = ProgramParameter(0)
Protected *coldTimes.Quad = AllocateMemory((#BEN4_ColdWarmups + #BEN4_ColdMeasured) * SizeOf(Quad))
Protected *warmTimes.Quad = AllocateMemory((#BEN4_WarmWarmups + #BEN4_WarmMeasured) * SizeOf(Quad))
Protected *convTimes.Quad = AllocateMemory((#BEN4_ConvertWarmups + #BEN4_ConvertMeasured) * SizeOf(Quad))
Protected *ownerTimes.Quad = AllocateMemory((#BEN4_OwnerWarmups + #BEN4_OwnerMeasured) * SizeOf(Quad))
Protected animFrame.PicAnimFrame
Protected animCfg.PicAnimConfig
Protected expectedHash.q = PeekQ(?ANIMOGOLD_Hashes + 8)
Protected hash.q = 0
Protected coldMin.q = 0
Protected coldMedian.q = 0
Protected coldP95.q = 0
Protected coldMean.q = 0
Protected warmMin.q = 0
Protected warmMedian.q = 0
Protected warmP95.q = 0
Protected warmMean.q = 0
Protected convMin.q = 0
Protected convMedian.q = 0
Protected convP95.q = 0
Protected convMean.q = 0
Protected ownMin.q = 0
Protected ownMedian.q = 0
Protected ownP95.q = 0
Protected ownMean.q = 0
Protected i.l
Protected warmup.l
Protected failures.l = 0
Protected startTicks.q
Protected stopTicks.q
Protected elapsed.q
Protected sampleIndex.l = 0
Protected phase.i
Protected targetHash.q = 0
Protected *convRgba.Byte
Protected convFrame.FrameBuffer
Protected convPal.PaletteSet
Protected convOk.i = #False
Protected synthWadPath.s
Protected expectedWarm.q = 0
Protected mapNames.s
Protected mapIndex.l
Protected mapList.s = "E1M1,E1M6,E3M6,E4M1"
Protected beforeSize.q
Protected beforeMd5.s
Protected afterSize.q
Protected afterMd5.s
Protected *ownerHash.Quad
Protected *tempSummary.Byte = AllocateMemory(Int(SizeOf(BenchRenderSummary)))
Protected coldWarmOk.i = 0
Protected coldOk.i = 0
Protected warmOk.i = 0
Protected convRunOk.i = 0
Protected ownerOk.i = 0

BENBegin("BEN4-01", "Full static software renderer benchmark: cold, warm, conversion, optional owner")
BENCheck(BENInitializeClock(@gBENFrequency, @gBENResolutionUS),
         "high-resolution monotonic clock initialized (Windows QPC)")
PrintN("  clock: " + Str(#BEN4_ClockKind) + " frequency=" + Str(gBENFrequency) +
       " resolution_us=" + Str(gBENResolutionUS))
PrintN("  compiler: PureBasic " + Str(#PB_Compiler_Version) + " OS=" + Str(#PB_Compiler_OS))
CompilerIf #PB_Compiler_OS = #PB_OS_Windows
Protected cpuId.s = GetEnvironmentVariable("PROCESSOR_IDENTIFIER")
If cpuId <> "" : PrintN("  cpu: " + cpuId) : EndIf
CompilerEndIf
BENCheck(WallTexPrepareFixtureDirectory(), "ignored build fixture directory ready")

; Build synthetic WAD once for cold iterations; warm path uses AnimSupportOpen.
synthWadPath = WallTexFixturePath("m4_bench_synth.wad")
DeleteFile(synthWadPath)
If AnimSupportBuildWad("m4_bench_synth.wad", 0) = #False
  BENCheckRaw(#False, "synthetic benchmark WAD built")
Else
  BENCheckRaw(#True, "synthetic benchmark WAD built once for cold iterations")
EndIf

; (a) Cold: 2 warmups + 11 measured, each full open/decode/load/render/cleanup.
BENCheck(*coldTimes <> 0, "cold sample storage allocated")
sampleIndex = 0
failures = 0
For warmup = 1 To #BEN4_ColdWarmups
  startTicks = BENTicksNow()
  coldWarmOk = BENColdFrame(synthWadPath, expectedHash, @gBENColdSummary)
  stopTicks = BENTicksNow()
  If coldWarmOk = 0 Or startTicks = 0 Or stopTicks = 0
    failures + 1
  EndIf
Next
For i = 1 To #BEN4_ColdMeasured
  startTicks = BENTicksNow()
  coldOk = BENColdFrame(synthWadPath, expectedHash, @gBENColdSummary)
  stopTicks = BENTicksNow()
  If coldOk = 0 Or startTicks = 0 Or stopTicks = 0
    failures + 1
    Continue
  EndIf
  elapsed = BENElapsedUS(startTicks, stopTicks, gBENFrequency)
  If elapsed < 0
    failures + 1
    Continue
  EndIf
  PokeQ(*coldTimes + sampleIndex * SizeOf(Quad), elapsed)
  sampleIndex + 1
Next
BENCheck(failures = 0 And sampleIndex = #BEN4_ColdMeasured,
         "all cold iterations succeeded and validated (count=" + Str(sampleIndex) + ")")
BENCheck(BENTimingStats(*coldTimes, #BEN4_ColdMeasured, @coldMin, @coldMedian,
                        @coldP95, @coldMean),
         "cold timing statistics computed")
PrintN("  BEN4 cold: warmups=" + Str(#BEN4_ColdWarmups) + " measured=" + Str(#BEN4_ColdMeasured) +
       " us min/median/p95/mean=" + Str(coldMin) + "/" + Str(coldMedian) + "/" +
       Str(coldP95) + "/" + Str(coldMean) +
       " hash=$" + SweepHex64(expectedHash) +
       " spans/visplanes/drawsegs/masked=" + Str(gBENColdSummary\Spans) + "/" +
       Str(gBENColdSummary\Visplanes) + "/" + Str(gBENColdSummary\DrawSegs) + "/" +
       Str(gBENColdSummary\MaskedCells) +
       " sprite_visible/writes=" + Str(gBENColdSummary\SpriteVisible) + "/" +
       Str(gBENColdSummary\SpriteWrites) +
       " psprite_writes=" + Str(gBENColdSummary\PSpriteWrites) +
       " allocations=" + Str(gBENColdSummary\Allocations) +
       " work_bytes=" + Str(gBENColdSummary\WorkBytes))

; (b) Warm: 20 warmups + 100 measured complete PlaneRenderFrame on loaded resources.
BENCheck(BENOpenWarm(0, @animFrame, @animCfg, @expectedWarm),
         "warm synthetic scene opened with cached animation t8")
BENCheck(expectedWarm = expectedHash,
         "warm expected hash equals independent ANIMOGOLD t8 fixture hash")
failures = 0
For warmup = 1 To #BEN4_WarmWarmups
  If BENWarmFramePrebuilt(expectedHash, @animFrame, 0) = #False
    failures + 1
  EndIf
Next
sampleIndex = 0
For i = 1 To #BEN4_WarmMeasured
  startTicks = BENTicksNow()
  warmOk = BENWarmFramePrebuilt(expectedHash, @animFrame, @gBENWarmSummary)
  stopTicks = BENTicksNow()
  If warmOk = 0 Or startTicks = 0 Or stopTicks = 0
    failures + 1
    Continue
  EndIf
  elapsed = BENElapsedUS(startTicks, stopTicks, gBENFrequency)
  If elapsed < 0
    failures + 1
    Continue
  EndIf
  PokeQ(*warmTimes + sampleIndex * SizeOf(Quad), elapsed)
  sampleIndex + 1
Next
BENCheck(failures = 0 And sampleIndex = #BEN4_WarmMeasured,
         "all warm frames succeeded and validated (count=" + Str(sampleIndex) + ")")
BENCheck(BENTimingStats(*warmTimes, #BEN4_WarmMeasured, @warmMin, @warmMedian,
                        @warmP95, @warmMean),
         "warm timing statistics computed")
PrintN("  BEN4 warm: warmups=" + Str(#BEN4_WarmWarmups) + " measured=" + Str(#BEN4_WarmMeasured) +
       " us min/median/p95/mean=" + Str(warmMin) + "/" + Str(warmMedian) + "/" +
       Str(warmP95) + "/" + Str(warmMean) +
       " hash=$" + SweepHex64(gBENWarmSummary\Hash) +
       " spans/visplanes/drawsegs/masked=" + Str(gBENWarmSummary\Spans) + "/" +
       Str(gBENWarmSummary\Visplanes) + "/" + Str(gBENWarmSummary\DrawSegs) + "/" +
       Str(gBENWarmSummary\MaskedCells) +
       " sprite_visible/writes=" + Str(gBENWarmSummary\SpriteVisible) + "/" +
       Str(gBENWarmSummary\SpriteWrites) +
       " psprite_writes=" + Str(gBENWarmSummary\PSpriteWrites) +
       " allocations=" + Str(gBENWarmSummary\Allocations) +
       " work_bytes=" + Str(gBENWarmSummary\WorkBytes) +
       " provenance_bytes=" + Str(gBENWarmSummary\ProvenanceBytes))
PicAnimFrameReset(@animFrame)
AnimSupportClose(@gBENScene)
DeleteFile(synthWadPath)

; (c) Separate nearest-neighbor 3x conversion timing (not GUI idle time).
*convRgba = AllocateMemory(#BEN4_ScaledBytes)
BENCheck(*convRgba <> 0, "shaded conversion buffer allocated")
If *convRgba <> 0 And BENMakeConversionScene(@convFrame, @convPal)
  convOk = FrameBufferScaleNearestRGBA(@convFrame, @convPal, 0, #BEN4_Scale,
                                       *convRgba, #BEN4_ScaledBytes)
  BENCheck(convOk <> 0, "conversion warmup validated")
  failures = 0
  For warmup = 1 To #BEN4_ConvertWarmups
    If FrameBufferScaleNearestRGBA(@convFrame, @convPal, 0, #BEN4_Scale,
                                   *convRgba, #BEN4_ScaledBytes) = #False
      failures + 1
    EndIf
  Next
  sampleIndex = 0
  For i = 1 To #BEN4_ConvertMeasured
    startTicks = BENTicksNow()
    convRunOk = FrameBufferScaleNearestRGBA(@convFrame, @convPal, 0,
                                                        #BEN4_Scale, *convRgba,
                                                        #BEN4_ScaledBytes)
    stopTicks = BENTicksNow()
    If convRunOk = 0 Or startTicks = 0 Or stopTicks = 0
      failures + 1
      Continue
    EndIf
    elapsed = BENElapsedUS(startTicks, stopTicks, gBENFrequency)
    If elapsed < 0
      failures + 1
      Continue
    EndIf
    PokeQ(*convTimes + sampleIndex * SizeOf(Quad), elapsed)
    sampleIndex + 1
  Next
  BENCheck(failures = 0 And sampleIndex = #BEN4_ConvertMeasured,
           "all conversion iterations succeeded (count=" + Str(sampleIndex) + ")")
  BENCheck(BENTimingStats(*convTimes, #BEN4_ConvertMeasured, @convMin, @convMedian,
                          @convP95, @convMean), "conversion timing statistics computed")
  PrintN("  BEN4 convert3x: warmups=" + Str(#BEN4_ConvertWarmups) +
         " measured=" + Str(#BEN4_ConvertMeasured) +
         " us min/median/p95/mean=" + Str(convMin) + "/" + Str(convMedian) + "/" +
         Str(convP95) + "/" + Str(convMean) +
         " bytes=" + Str(#BEN4_ScaledBytes) + " (separate conversion only, not GUI idle)")
  FrameBufferReset(@convFrame)
  PaletteReset(@convPal)
EndIf
If *convRgba <> 0
  FreeMemory(*convRgba)
EndIf

; Optional explicit owner IWAD mode.
If path <> ""
  beforeSize = FileSize(path)
  beforeMd5 = SweepMd5(path)
  BENCheck(beforeSize > 0 And beforeMd5 <> "", "explicit owner IWAD readable")
  PrintN("  owner IWAD size=" + Str(beforeSize) + " md5=" + beforeMd5)
  If beforeSize <> #BEN4_KnownSize Or LCase(beforeMd5) <> #BEN4_KnownMd5
    PrintN("  note: owner IWAD differs from the known fixture revision")
  EndIf
  If SweepOpen(@gSweepScene, path) = #False
    BENCheckRaw(#False, "owner benchmark WAD open failed")
  Else
    For mapIndex = 0 To 3
      mapNames = StringField(mapList, mapIndex + 1, ",")
      If SweepLoadMap(@gSweepScene, mapNames, 0) = #False
        BENCheckRaw(#False, "owner map load failed: " + mapNames)
        Continue
      EndIf
      If SkyConfigResolveTexture(@gSweepScene\Sky, @gSweepScene\Textures) = #False
        BENCheckRaw(#False, "owner sky resolve failed: " + mapNames)
        Continue
      EndIf
      If PSpriteConfigInit(@gMRRPSprite, 1, 0, @gSweepScene\Sprites) = #False
        BENCheckRaw(#False, "owner PSprite config failed: " + mapNames)
        Continue
      EndIf
      If PicAnimConfigInit(@animCfg, #True, 8) = #False Or
         PicAnimFrameBuild(@animFrame, @animCfg, @gSweepScene\Textures,
                           @gSweepScene\Flats) = #False
        BENCheckRaw(#False, "owner animation snapshot failed: " + mapNames)
        Continue
      EndIf
      ; Warmup 3 frames and capture expected hash.
      failures = 0
      targetHash = 0
      For warmup = 1 To #BEN4_OwnerWarmups
        PlaneRenderResultReset(@gSweepScene\Result)
        If PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                            @gSweepScene\Projection, @gSweepScene\Flats,
                            @gSweepScene\Textures, @gSweepScene\Colormap,
                            @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                            @gSweepScene\Sky, @gSweepScene\Masked,
                            @gSweepScene\SpriteConfig, @gMRRPSprite,
                            @animFrame) = #False
          failures + 1
        Else
          If warmup = 1 : targetHash = gSweepScene\Result\Hash : EndIf
          If gSweepScene\Result\Hash <> targetHash Or
             gSweepScene\Result\DrawSegPendingColumns <> 0
            failures + 1
          EndIf
          If warmup = #BEN4_OwnerWarmups
            If BENFillSummary(@gBENWarmSummary, @gSweepScene\Result) = #False
              failures + 1
            EndIf
          EndIf
        EndIf
      Next
      sampleIndex = 0
      For i = 1 To #BEN4_OwnerMeasured
        PlaneRenderResultReset(@gSweepScene\Result)
        startTicks = BENTicksNow()
        ownerOk = PlaneRenderFrame(@gSweepScene\Level,
                                               @gSweepScene\View,
                                               @gSweepScene\Projection,
                                               @gSweepScene\Flats,
                                               @gSweepScene\Textures,
                                               @gSweepScene\Colormap,
                                               @gSweepScene\Frame,
                                               @gSweepScene\Result, #False, 0,
                                               @gSweepScene\Sky,
                                               @gSweepScene\Masked,
                                               @gSweepScene\SpriteConfig,
                                               @gMRRPSprite, @animFrame)
        stopTicks = BENTicksNow()
        If ownerOk = 0 Or startTicks = 0 Or stopTicks = 0
          failures + 1
          Continue
        EndIf
        If gSweepScene\Result\Hash <> targetHash Or
           gSweepScene\Result\DrawSegPendingColumns <> 0 Or
           gSweepScene\Result\SpriteOutsideDiff <> 0 Or
           gSweepScene\Result\PSpriteOutsideDiff <> 0
          failures + 1
          Continue
        EndIf
        elapsed = BENElapsedUS(startTicks, stopTicks, gBENFrequency)
        If elapsed < 0
          failures + 1
          Continue
        EndIf
        PokeQ(*ownerTimes + sampleIndex * SizeOf(Quad), elapsed)
        sampleIndex + 1
      Next
      BENCheck(failures = 0 And sampleIndex = #BEN4_OwnerMeasured,
               mapNames + " owner warm frames succeeded (count=" + Str(sampleIndex) + ")")
      BENCheck(BENTimingStats(*ownerTimes, #BEN4_OwnerMeasured, @ownMin,
                              @ownMedian, @ownP95, @ownMean),
               mapNames + " owner timing statistics computed")
      PrintN("  BEN4 owner " + mapNames + ": warmups=" + Str(#BEN4_OwnerWarmups) +
             " measured=" + Str(#BEN4_OwnerMeasured) +
             " us min/median/p95/mean=" + Str(ownMin) + "/" + Str(ownMedian) + "/" +
             Str(ownP95) + "/" + Str(ownMean) +
             " hash=$" + SweepHex64(targetHash) + " (observed NOT LOCKED)" +
             " spans/visplanes/drawsegs/masked=" + Str(gBENWarmSummary\Spans) + "/" +
             Str(gBENWarmSummary\Visplanes) + "/" + Str(gBENWarmSummary\DrawSegs) + "/" +
             Str(gBENWarmSummary\MaskedCells) +
             " sprite_visible/writes=" + Str(gBENWarmSummary\SpriteVisible) + "/" +
             Str(gBENWarmSummary\SpriteWrites) +
             " psprite_writes=" + Str(gBENWarmSummary\PSpriteWrites) +
             " allocations=" + Str(gBENWarmSummary\Allocations) +
             " work_bytes=" + Str(gBENWarmSummary\WorkBytes))
      PicAnimFrameReset(@animFrame)
    Next
    afterSize = FileSize(path)
    afterMd5 = SweepMd5(path)
    BENCheck(afterSize = beforeSize And LCase(afterMd5) = LCase(beforeMd5),
             "owner IWAD unchanged after benchmark")
    PrintN("  owner final IWAD size=" + Str(afterSize) + " md5=" + afterMd5)
    SweepClose(@gSweepScene)
  EndIf
Else
  PrintN("  owner benchmark: NOT RUN (no explicit owner IWAD path); synthetic results only")
EndIf
WallTexCleanupFixtureDirectory()
If *tempSummary <> 0
  FreeMemory(*tempSummary)
EndIf
PrintN("")
PrintN("Cases: " + Str(gBENCases) + ", assertions: " + Str(gBENAssertions) +
       ", failures: " + Str(gBENFailures))
If gBENFailures = 0
  PrintN("RESULT: PASS")
  ProcedureReturn 0
EndIf
PrintN("RESULT: FAIL")
ProcedureReturn gBENFailures
EndProcedure

End BENMain()
