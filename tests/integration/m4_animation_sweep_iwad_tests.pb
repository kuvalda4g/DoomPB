; -----------------------------------------------------------------------------
; DoomPB - M4-06 optional animation-enabled owner sweep
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use; no commercial pixels are
; written or committed. 36 harness cases, 576 unique map/heading/time tuples
; (36 maps x 8 absolute headings x explicit leveltime 0 and 8). Each successful
; render is repeated and compared byte-for-byte. Without a path it reports
; NOT RUN, 0/0 and exits 0. The three previous sweep harnesses are untouched.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"

Global gSweepCases.i = 0
Global gSweepAssertions.i = 0
Global gSweepFailures.i = 0
Global gSweepScenarios.i = 0
Global gSweepRepeat.q = 0
Global gSweepChangedPairs.i = 0
Global gSweepZeroDiffPairs.i = 0
Global gSweepTableChangedPairs.i = 0
Global gSweepFrameChangedPairs.i = 0
Global gSweepFrameIdenticalPairs.i = 0
Global gSweepNoVisiblePairs.i = 0
Global gSweepVisibleNoDiffPairs.i = 0
Global gSweepSelectedNoDiffPairs.i = 0
Global gSweepFlatPositive.i = 0
Global gSweepMiddlePositive.i = 0
Global gSweepTopPositive.i = 0
Global gSweepBottomPositive.i = 0
Global gSweepMaskedPositive.i = 0
Global gSweepFlatPixels.q = 0
Global gSweepFloorPixels.q = 0
Global gSweepCeilingPixels.q = 0
Global gSweepChangedPixelsMin.l = 2147483647
Global gSweepChangedPixelsMax.l = 0
Global gSweepChangedPixelsTotal.q = 0
Global gSweepFlatChangedScenarios.i = 0
Global gSweepTextureChangedScenarios.i = 0
Global gSweepMaskedScenarios.i = 0
Global gSweepPendingBad.i = 0
Global gSweepMaxTableBytes.q = 0
Global gSweepMaxCycles.i = 0
Global gSweepMaxTextureCycles.i = 0
Global gSweepMaxFlatCycles.i = 0
Global gSweepMaxTotalCycles.i = 0
Global gSweepMaxSnapshotAlloc.i = 0
Global gSweepMaxPipelineAlloc.i = 0
Global gSweepMaxCacheBytes.q = 0
Global gSweepMaxAlloc.i = 0
Global gSweepMaxSpan.i = 0
Global gSweepMaxVisplanes.i = 0
Global gSweepFuzz.i = 0
Global gSweepMaskedClamp.i = 0
Global gSweepSpriteClamp.i = 0
Global gSweepMaskedOutOfPost.i = 0
Global gSweepSpriteOutOfPost.i = 0
Global gSweepPSpriteClamp.i = 0
Global gSweepPSpriteOutOfPost.i = 0
Global gSweepTableHash.q = 0
Global gSweepTableHashSet.i = 0

Procedure.i SweepAnimRender(LevelTime.l, Heading.q, *OutHash.Quad,
                            *OutStats.PlaneRenderResult, *Frame.PicAnimFrame)
  Protected config.PicAnimConfig
  Protected psprite.PSpriteRenderConfig

  gSweepScene\View\Camera\Heading = Heading
  If PicAnimConfigInit(@config, #True, LevelTime) = #False
    ProcedureReturn #False
  EndIf
  If PicAnimFrameBuild(*Frame, @config, @gSweepScene\Textures, @gSweepScene\Flats) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@psprite, 1, 0, @gSweepScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  If PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                      @gSweepScene\Projection, @gSweepScene\Flats,
                      @gSweepScene\Textures, @gSweepScene\Colormap,
                      @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                      @gSweepScene\Sky, @gSweepScene\Masked,
                      @gSweepScene\SpriteConfig, @psprite, *Frame) = #False
    ProcedureReturn #False
  EndIf
  CopyStructure(@gSweepScene\Result, *OutStats, PlaneRenderResult)
  *OutHash\q = SweepHash(@gSweepScene\Frame)
  ProcedureReturn #True
EndProcedure

Procedure.l SweepFrameDiff(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i
  Protected count.l = 0
  For i = 0 To #PSPIWSW_Pixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      count + 1
    EndIf
  Next
  ProcedureReturn count
EndProcedure

Procedure.i SweepLegacy(Heading.q, *OutHash.Quad)
  gSweepScene\View\Camera\Heading = Heading
  If PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                      @gSweepScene\Projection, @gSweepScene\Flats,
                      @gSweepScene\Textures, @gSweepScene\Colormap,
                      @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                      @gSweepScene\Sky, @gSweepScene\Masked,
                      @gSweepScene\SpriteConfig) = #False
    ProcedureReturn #False
  EndIf
  *OutHash\q = SweepHash(@gSweepScene\Frame)
  ProcedureReturn #True
EndProcedure

Procedure.i SweepWriteCsv(Path.s)
  Protected file.i = CreateFile(#PB_Any, Path)
  If file = 0
    ProcedureReturn #False
  EndIf
  WriteStringN(file, "map,heading,tick,hash,spans,segments,visplanes,flat_changed,texture_changed,translated_flat_refs,masked_changed,pending,repeat_equal,status")
  WriteStringN(file, "summary,0,0,,0,0,0,0,0,0,0,0,0,scenarios=" + Str(gSweepScenarios))
  CloseFile(file)
  ProcedureReturn #True
EndProcedure

Procedure Main()
  Protected Path.s
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected mapNumber.l
  Protected episode.l
  Protected mapName.s
  Protected headingIndex.l
  Protected heading.q
  Protected tickIndex.l
  Protected tick.l
  Protected hashA.q
  Protected hashB.q
  Protected legacyHash.q
  Protected frame.PicAnimFrame
  Protected frame2.PicAnimFrame
  Protected stats.PlaneRenderResult
  Protected stats2.PlaneRenderResult
  Protected mapFailures.l
  Protected baseSpans.l
  Protected baseVisplanes.l
  Protected zeroDiffHere.l
  Protected pairTableHash.q = 0
  Protected pairVisible.i = 0
  Protected pairFlatRefs.l = 0
  Protected pairFloorPixels.q = 0
  Protected pairCeilingPixels.q = 0
  Protected pairMiddle.l = 0
  Protected pairTop.l = 0
  Protected pairBottom.l = 0
  Protected pairMasked.l = 0
  Protected visiblePair.i = 0
  Protected diff.l = 0
  Protected tableChanged.i = 0
  Protected currentVisible.i = 0
  Protected cacheBytes.q = 0
  Protected file.i

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("Animation sweep NOT RUN: no owner IWAD path supplied.")
    PrintN("M4-06 animation owner sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  Path = ProgramParameter(0)
  If FileSize(Path) <= 0
    PrintN("Animation sweep NOT RUN: supplied path does not exist.")
    PrintN("M4-06 animation owner sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  beforeSize = FileSize(Path)
  beforeMd5 = SweepMd5(Path)
  If SweepOpen(@gSweepScene, Path) = #False
    PrintN("Animation sweep owner scene open failed: " + WADLastError())
    End 1
  EndIf

  For episode = 1 To 4
    For mapNumber = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNumber)
      gSweepCases + 1
      mapFailures = gSweepFailures
      PrintN("CASE SWEEP-ANIM-" + mapName + ": 8 headings x 2 ticks")
      If SweepLoadMap(@gSweepScene, mapName, 0) = #False
        PrintN("  FAIL: " + mapName + " load")
        gSweepFailures + 1
        Continue
      EndIf
      For headingIndex = 0 To 7
        heading = Int(headingIndex) * $20000000
        If SweepLegacy(heading, @legacyHash) = #False
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " legacy baseline")
          gSweepFailures + 1
          Continue
        EndIf
        baseSpans = gSweepScene\Result\SpanCount
        baseVisplanes = gSweepScene\Result\Visplanes
        zeroDiffHere = 0
        pairTableHash = 0
        pairVisible = 0
        For tickIndex = 0 To 1
          If tickIndex = 0
            tick = 0
          Else
            tick = 8
          EndIf
          gSweepScenarios + 1
          If SweepAnimRender(tick, heading, @hashA, @stats, @frame) = #False
            PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) +
                   " t=" + Str(tick) + " render: " + PlaneRenderLastError())
            gSweepFailures + 1
            Continue
          EndIf
          gSweepAssertions + 1
          If stats\SpanCount <> baseSpans Or stats\Visplanes <> baseVisplanes
            PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) +
                   " t=" + Str(tick) + " geometry changed")
            gSweepFailures + 1
          EndIf
          gSweepAssertions + 1
          If stats\DrawSegPendingColumns <> 0
            gSweepPendingBad + 1
            PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) +
                   " t=" + Str(tick) + " pending masked columns")
            gSweepFailures + 1
          EndIf
          gSweepAssertions + 1
          If SweepAnimRender(tick, heading, @hashB, @stats2, @frame2) = #False Or hashB <> hashA
            PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) +
                   " t=" + Str(tick) + " repeat mismatch")
            gSweepFailures + 1
          Else
            gSweepRepeat + 1
          EndIf
          gSweepAssertions + 1
          If stats\AnimEnabled <> 1 Or stats\AnimLevelTime <> tick
            PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) +
                   " t=" + Str(tick) + " frozen snapshot fields")
            gSweepFailures + 1
          EndIf
          currentVisible = Bool(stats\AnimTranslatedFlatRefs > 0 Or
                                stats\AnimTranslatedWallRefs > 0 Or
                                stats\AnimTranslatedMaskedRefs > 0)
          gSweepAssertions + 1
          If stats\AnimTextureCycles > gSweepMaxTextureCycles : gSweepMaxTextureCycles = stats\AnimTextureCycles : EndIf
          If stats\AnimFlatCycles > gSweepMaxFlatCycles : gSweepMaxFlatCycles = stats\AnimFlatCycles : EndIf
          If stats\AnimTextureCycles + stats\AnimFlatCycles > gSweepMaxTotalCycles
            gSweepMaxTotalCycles = stats\AnimTextureCycles + stats\AnimFlatCycles
          EndIf
          If stats\AnimTableBytes > gSweepMaxTableBytes : gSweepMaxTableBytes = stats\AnimTableBytes : EndIf
          If stats\AnimAllocations > gSweepMaxSnapshotAlloc : gSweepMaxSnapshotAlloc = stats\AnimAllocations : EndIf
          If stats\Allocations > gSweepMaxPipelineAlloc : gSweepMaxPipelineAlloc = stats\Allocations : EndIf
          cacheBytes = stats\MaskedCachePeakBytes +
                       stats\SpriteCachePeakBytes + stats\PSpriteCachePeakBytes
          If cacheBytes > gSweepMaxCacheBytes : gSweepMaxCacheBytes = cacheBytes : EndIf
          If stats\SpanCount > gSweepMaxSpan : gSweepMaxSpan = stats\SpanCount : EndIf
          If stats\Visplanes > gSweepMaxVisplanes : gSweepMaxVisplanes = stats\Visplanes : EndIf
          If stats\SpriteFuzzPixels > 0 : gSweepFuzz + 1 : EndIf
          gSweepMaskedClamp + stats\MaskedClampedRows
          gSweepSpriteClamp + stats\SpriteClampedRows
          gSweepMaskedOutOfPost + stats\MaskedOutOfPostSamples
          gSweepSpriteOutOfPost + stats\SpriteOutOfPostSamples
          gSweepPSpriteClamp + stats\PSpriteWeaponClamped + stats\PSpriteFlashClamped
          gSweepPSpriteOutOfPost + stats\PSpriteWeaponOutOfPost + stats\PSpriteFlashOutOfPost
          If tickIndex = 0
            pairTableHash = stats\AnimTableHash
            pairVisible = currentVisible
            pairFlatRefs = stats\AnimTranslatedFlatRefs
            pairFloorPixels = stats\AnimTranslatedFloorPixels
            pairCeilingPixels = stats\AnimTranslatedCeilingPixels
            pairMiddle = stats\AnimTranslatedMiddle
            pairTop = stats\AnimTranslatedTop
            pairBottom = stats\AnimTranslatedBottom
            pairMasked = stats\AnimTranslatedMaskedRefs
            CopyMemory(gSweepScene\Frame\Pixels, gSweepScene\Legacy\Pixels,
                       #PSPIWSW_Pixels)
          Else
            pairFlatRefs + stats\AnimTranslatedFlatRefs
            pairFloorPixels + stats\AnimTranslatedFloorPixels
            pairCeilingPixels + stats\AnimTranslatedCeilingPixels
            If stats\AnimTranslatedMiddle > 0
              pairMiddle = 1
            EndIf
            If stats\AnimTranslatedTop > 0
              pairTop = 1
            EndIf
            If stats\AnimTranslatedBottom > 0
              pairBottom = 1
            EndIf
            If stats\AnimTranslatedMaskedRefs > 0
              pairMasked = 1
            EndIf
            visiblePair = Bool(pairVisible <> 0 Or currentVisible <> 0)
            diff = SweepFrameDiff(@gSweepScene\Frame, @gSweepScene\Legacy)
            tableChanged = Bool(stats\AnimTableHash <> pairTableHash)
            If tableChanged
              gSweepTableChangedPairs + 1
            EndIf
            If diff > 0
              gSweepFrameChangedPairs + 1
              gSweepChangedPairs + 1
              gSweepChangedPixelsTotal + diff
              If diff < gSweepChangedPixelsMin : gSweepChangedPixelsMin = diff : EndIf
              If diff > gSweepChangedPixelsMax : gSweepChangedPixelsMax = diff : EndIf
            Else
              gSweepFrameIdenticalPairs + 1
              gSweepZeroDiffPairs + 1
              If tableChanged And visiblePair <> 0
                gSweepSelectedNoDiffPairs + 1
              EndIf
            EndIf
            If visiblePair = 0
              gSweepNoVisiblePairs + 1
            ElseIf diff = 0
              gSweepVisibleNoDiffPairs + 1
            EndIf
            If pairFlatRefs > 0
              gSweepFlatPositive + 1
              gSweepFlatPixels + pairFloorPixels + pairCeilingPixels
              gSweepFloorPixels + pairFloorPixels
              gSweepCeilingPixels + pairCeilingPixels
            EndIf
            If pairMiddle > 0
              gSweepMiddlePositive + 1
            EndIf
            If pairTop > 0
              gSweepTopPositive + 1
            EndIf
            If pairBottom > 0
              gSweepBottomPositive + 1
            EndIf
            If pairMasked > 0
              gSweepMaskedPositive + 1
            EndIf
            If stats\AnimFlatChanged > 0 Or pairFlatRefs > 0
              gSweepFlatChangedScenarios + 1
            EndIf
            If stats\AnimTextureChanged > 0
              gSweepTextureChangedScenarios + 1
            EndIf
            If stats\MaskedChangedBytes > 0
              gSweepMaskedScenarios + 1
            EndIf
          EndIf
        Next
      Next
      PrintN("  " + mapName + ": spans=" + Str(baseSpans) +
             " visplanes=" + Str(baseVisplanes) +
             " failures=" + Str(gSweepFailures - mapFailures))
    Next
  Next

  afterSize = FileSize(Path)
  afterMd5 = SweepMd5(Path)
  If afterSize <> beforeSize Or afterMd5 <> beforeMd5
    gSweepFailures + 1
    PrintN("  FAIL: IWAD read-only unchanged")
  EndIf
  SweepClose(@gSweepScene)
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frame2)

  file = CreateFile(#PB_Any, "build/m4_animation_sweep.csv")
  If file
    WriteStringN(file, "map,heading,tick,hash,spans,visplanes,flat_changed,texture_changed,translated_flat_refs,masked_changed,pending,status")
    WriteStringN(file, "SUMMARY,0,0,," + Str(gSweepScenarios) + "," + Str(gSweepChangedPairs) + ",0,0,0,0," + Str(gSweepPendingBad) + ",repeats=" + Str(gSweepRepeat))
    CloseFile(file)
  EndIf
  file = CreateFile(#PB_Any, "build/m4_animation_sweep.jsonl")
  If file
    WriteStringN(file, "{" + Chr(34) + "scenarios" + Chr(34) + ":" + Str(gSweepScenarios) + "," +
                       Chr(34) + "cases" + Chr(34) + ":" + Str(gSweepCases) + "," +
                       Chr(34) + "changed_pairs" + Chr(34) + ":" + Str(gSweepChangedPairs) + "," +
                       Chr(34) + "zero_diff_pairs" + Chr(34) + ":" + Str(gSweepZeroDiffPairs) + "," +
                       Chr(34) + "repeat_renders" + Chr(34) + ":" + Str(gSweepRepeat) + "}")
    CloseFile(file)
  EndIf

  PrintN("")
  PrintN("M4-06 animation owner sweep: cases=" + Str(gSweepCases) +
         " assertions=" + Str(gSweepAssertions) +
         " scenarios=" + Str(gSweepScenarios) +
         " failures=" + Str(gSweepFailures) +
         " repeat_renders=" + Str(gSweepRepeat) +
         " table_changed_pairs=" + Str(gSweepTableChangedPairs) +
         " frame_changed_pairs=" + Str(gSweepFrameChangedPairs) +
         " frame_identical_pairs=" + Str(gSweepFrameIdenticalPairs) +
         " changed_pixels_min=" + Str(gSweepChangedPixelsMin) +
         " changed_pixels_max=" + Str(gSweepChangedPixelsMax) +
         " changed_pixels_total=" + Str(gSweepChangedPixelsTotal) +
         " no_visible_material_pairs=" + Str(gSweepNoVisiblePairs) +
         " visible_no_diff_pairs=" + Str(gSweepVisibleNoDiffPairs) +
         " selected_no_diff_pairs=" + Str(gSweepSelectedNoDiffPairs) +
         " visible_flat_pairs=" + Str(gSweepFlatPositive) +
         " visible_flat_pixels=" + Str(gSweepFlatPixels) +
         " visible_floor_pixels=" + Str(gSweepFloorPixels) +
         " visible_ceiling_pixels=" + Str(gSweepCeilingPixels) +
         " visible_middle_pairs=" + Str(gSweepMiddlePositive) +
         " visible_top_pairs=" + Str(gSweepTopPositive) +
         " visible_bottom_pairs=" + Str(gSweepBottomPositive) +
         " visible_masked_pairs=" + Str(gSweepMaskedPositive) +
         " flat_changed_scenarios=" + Str(gSweepFlatChangedScenarios) +
         " texture_changed_scenarios=" + Str(gSweepTextureChangedScenarios) +
         " masked_scenarios=" + Str(gSweepMaskedScenarios) +
         " pending_bad=" + Str(gSweepPendingBad) +
         " texture_cycles=" + Str(gSweepMaxTextureCycles) +
         " flat_cycles=" + Str(gSweepMaxFlatCycles) +
         " total_cycles=" + Str(gSweepMaxTotalCycles) +
         " max_table_bytes=" + Str(gSweepMaxTableBytes) +
         " max_snapshot_allocations=" + Str(gSweepMaxSnapshotAlloc) +
         " max_pipeline_allocations=" + Str(gSweepMaxPipelineAlloc) +
         " max_cache_bytes=" + Str(gSweepMaxCacheBytes) +
         " max_spans=" + Str(gSweepMaxSpan) +
         " max_visplanes=" + Str(gSweepMaxVisplanes) +
         " fuzz_scenarios=" + Str(gSweepFuzz) +
         " masked_clamped_rows=" + Str(gSweepMaskedClamp) +
         " masked_out_of_post=" + Str(gSweepMaskedOutOfPost) +
         " sprite_clamped_rows=" + Str(gSweepSpriteClamp) +
         " sprite_out_of_post=" + Str(gSweepSpriteOutOfPost) +
         " psprite_clamped_rows=" + Str(gSweepPSpriteClamp) +
         " psprite_out_of_post=" + Str(gSweepPSpriteOutOfPost))
  If gSweepFailures <> 0 Or gSweepScenarios <> 576 Or gSweepCases <> 36
    End 1
  EndIf
  End 0
EndProcedure

Main()
