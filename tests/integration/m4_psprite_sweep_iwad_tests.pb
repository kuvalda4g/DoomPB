; -----------------------------------------------------------------------------
; DoomPB - M4-05 optional PSprite-enabled owner sweep (36 maps x 8 headings)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use; no commercial pixels are
; written or committed. 36 harness cases, 288 unique map/heading scenarios.
; Without an argument it reports NOT RUN, 0/0 and exits 0.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"

Global gSweepCases.i = 0
Global gSweepAssertions.i = 0
Global gSweepFailures.i = 0
Global gSweepScenarios.i = 0
Global gSweepMaxCachePosts.i = 0
Global gSweepMaxPatchCount.i = 0
Global gSweepMinWrites.i = 2147483647
Global gSweepMaxWrites.i = 0
Global gSweepMaxWorkBytes.q = 0
Global gSweepMaxAlloc.i = 0
Global gSweepTotalWrites.q = 0
Global gSweepFullbright.q = 0
Global gSweepFuzz.q = 0
Global gSweepClamps.q = 0
Global gSweepZeroVisibleWeapon.i = 0

Procedure.i SweepRender(WeaponId.l, Heading.q, *OutHash.Quad,
                        *OutStats.PSpriteRenderStats)
  Protected ok.i
  Protected config.PSpriteRenderConfig

  If PSpriteConfigInit(@config, WeaponId, 0, @gSweepScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  config\TestFailureStage = 0
  gSweepScene\View\Camera\Heading = Heading
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig, @config)
  If ok = #False
    ProcedureReturn #False
  EndIf
  If PlaneRenderGetPSpriteStats(@gSweepScene\Result, *OutStats) = #False
    ProcedureReturn #False
  EndIf
  If PlaneRenderGetSpriteStats(@gSweepScene\Result, @gSweepScene\SpriteStats) = #False
    ProcedureReturn #False
  EndIf
  *OutHash\q = SweepHash(@gSweepScene\Frame)
  ProcedureReturn #True
EndProcedure

Procedure.i SweepLegacy(Heading.q, *OutHash.Quad)
  Protected ok.i
  gSweepScene\View\Camera\Heading = Heading
  ok = PlaneRenderFrame(@gSweepScene\Level, @gSweepScene\View,
                        @gSweepScene\Projection, @gSweepScene\Flats,
                        @gSweepScene\Textures, @gSweepScene\Colormap,
                        @gSweepScene\Frame, @gSweepScene\Result, #False, 0,
                        @gSweepScene\Sky, @gSweepScene\Masked,
                        @gSweepScene\SpriteConfig)
  If ok = #False
    ProcedureReturn #False
  EndIf
  *OutHash\q = SweepHash(@gSweepScene\Frame)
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
  Protected legacyHash.q
  Protected hash.q
  Protected hash2.q
  Protected stats.PSpriteRenderStats
  Protected mapX1.l
  Protected mapX2.l
  Protected mapSector.l
  Protected mapLight.l
  Protected mapFailures.l

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("PSprite sweep NOT RUN: no owner IWAD path supplied.")
    PrintN("M4 PSprite owner sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  Path = ProgramParameter(0)
  If FileSize(Path) <= 0
    PrintN("PSprite sweep NOT RUN: supplied path does not exist.")
    PrintN("M4 PSprite owner sweep: cases=0 assertions=0 failures=0 scenarios=0")
    End 0
  EndIf
  beforeSize = FileSize(Path)
  beforeMd5 = SweepMd5(Path)
  If SweepOpen(@gSweepScene, Path) = #False
    PrintN("PSprite sweep owner scene open failed: " + WADLastError())
    End 1
  EndIf

  For episode = 1 To 4
    For mapNumber = 1 To 9
      mapName = "E" + Str(episode) + "M" + Str(mapNumber)
      gSweepCases + 1
      mapFailures = gSweepFailures
      PrintN("CASE SWEEP-" + mapName + ": 8 headings")
      If SweepLoadMap(@gSweepScene, mapName, 0) = #False
        PrintN("  FAIL: " + mapName + " load")
        gSweepFailures + 1
        Continue
      EndIf
      If SweepLegacy(0, @legacyHash) = #False Or
         SweepRender(1, 0, @hash, @stats) = #False
        PrintN("  FAIL: " + mapName + " baseline render")
        gSweepFailures + 1
        Continue
      EndIf
      mapX1 = stats\WeaponX1Raw
      mapX2 = stats\WeaponX2Raw
      mapSector = stats\Sector
      mapLight = stats\SectorLight
      For headingIndex = 0 To 7
        heading = Int(headingIndex) * $20000000
        gSweepScenarios + 1
        If SweepLegacy(heading, @legacyHash) = #False
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " legacy")
          gSweepFailures + 1
          Continue
        EndIf
        If gSweepScene\Result\PSpriteEnabled <> 0
          PrintN("  FAIL: legacy path published PSprite fields")
          gSweepFailures + 1
        EndIf
        If SweepRender(1, heading, @hash, @stats) = #False
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " PSprite render")
          gSweepFailures + 1
          Continue
        EndIf
        gSweepAssertions + 1
        If stats\BaseHash <> legacyHash
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " base parity")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\WeaponX1Raw <> mapX1 Or stats\WeaponX2Raw <> mapX2
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " geometry changed")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\Sector <> mapSector Or stats\SectorLight <> mapLight
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " sector/light changed")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\WeaponWrites <= 0
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " zero pistol writes")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\OutsideDiff <> 0 Or stats\MaskErrors <> 0
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " overlay audit")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\UnionUnique <> stats\WeaponUnique + stats\FlashUnique - stats\Intersection
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " union accounting")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If gSweepScene\Result\DrawSegPendingColumns <> 0
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " pending masked")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If stats\CachePeakBytes > 134217728 Or stats\WorkBytes > 134217728
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " budget")
          gSweepFailures + 1
        EndIf
        gSweepAssertions + 1
        If SweepRender(1, heading, @hash2, @stats) = #False Or hash2 <> hash
          PrintN("  FAIL: " + mapName + " heading " + Str(headingIndex) + " repeat")
          gSweepFailures + 1
        EndIf
        If gSweepScene\SpriteStats\Visible = 0 And stats\WeaponWrites > 0
          gSweepZeroVisibleWeapon + 1
        EndIf
        If stats\CachePosts > gSweepMaxCachePosts : gSweepMaxCachePosts = stats\CachePosts : EndIf
        If stats\CacheCount > gSweepMaxPatchCount : gSweepMaxPatchCount = stats\CacheCount : EndIf
        If stats\WeaponWrites < gSweepMinWrites : gSweepMinWrites = stats\WeaponWrites : EndIf
        If stats\WeaponWrites > gSweepMaxWrites : gSweepMaxWrites = stats\WeaponWrites : EndIf
        If stats\WorkBytes > gSweepMaxWorkBytes : gSweepMaxWorkBytes = stats\WorkBytes : EndIf
        If stats\Allocations > gSweepMaxAlloc : gSweepMaxAlloc = stats\Allocations : EndIf
        gSweepTotalWrites + stats\WeaponWrites
        gSweepFullbright + stats\WeaponFullbright
        gSweepFuzz + stats\WeaponFuzz
        gSweepClamps + stats\WeaponClamped
      Next
      PrintN("  " + mapName + ": sector=" + Str(mapSector) + " light=" + Str(mapLight) +
             " geometry=" + Str(mapX1) + ".." + Str(mapX2) +
             " scenarios=8 failures=" + Str(gSweepFailures - mapFailures))
    Next
  Next

  afterSize = FileSize(Path)
  afterMd5 = SweepMd5(Path)
  If afterSize <> beforeSize Or afterMd5 <> beforeMd5
    gSweepFailures + 1
    PrintN("  FAIL: IWAD read-only unchanged")
  EndIf
  SweepClose(@gSweepScene)
  PrintN("")
  PrintN("M4 PSprite owner sweep: cases=" + Str(gSweepCases) +
         " assertions=" + Str(gSweepAssertions) +
         " scenarios=" + Str(gSweepScenarios) +
         " failures=" + Str(gSweepFailures) +
         " zero_visible_weapon=" + Str(gSweepZeroVisibleWeapon) +
         " max_cache_posts=" + Str(gSweepMaxCachePosts) +
         " max_selected_patches=" + Str(gSweepMaxPatchCount) +
         " min_writes_per_scenario=" + Str(gSweepMinWrites) +
         " max_writes_per_scenario=" + Str(gSweepMaxWrites) +
         " max_work_bytes=" + Str(gSweepMaxWorkBytes) +
         " max_allocations=" + Str(gSweepMaxAlloc) +
         " total_writes=" + Str(gSweepTotalWrites) +
         " fullbright=" + Str(gSweepFullbright) +
         " fuzz=" + Str(gSweepFuzz) +
         " clamps=" + Str(gSweepClamps))
  If gSweepFailures <> 0 Or gSweepScenarios <> 288 Or gSweepCases <> 36
    End 1
  EndIf
  End 0
EndProcedure

Main()
