; -----------------------------------------------------------------------------
; DoomPB - M4-05 PSprite synthetic integration tests PIW01-PIW04
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic-only full production pipeline: WAD -> resources -> map -> online
; walls/flats/sky/masked/world-sprite prep -> PSprite overlay transaction.
; No owner IWAD, commercial art or display window.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../unit/psprite_unit_support.pbi"
XIncludeFile "../fixtures/m4_psprite_golden.pbi"

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok
    PrintN("  ok: " + Description)
  Else
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  EndIf
EndProcedure

Procedure.i RenderScene(WithPSprite.i, WeaponId.l, FlashEnabled.i,
                        SX.l, SY.l, ViewOffset.l, Invisibility.l,
                        UseLightOverride.i, SectorLight.l, TestStage.l,
                        *OutHash.Quad, *OutStats.PSpriteRenderStats,
                        *Trace.PlaneSpanTrace = 0)
  Protected ok.i
  Protected *config.PSpriteRenderConfig = 0

  If PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, WeaponId, FlashEnabled,
                       @gPSpriteTestScene\Sprites) = #False
    PrintN("  render config: " + PSpriteProjectLastError())
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetPosition(@gPSpriteTestScene\PSpriteConfig, SX, SY) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, 0,
                                 UseLightOverride, SectorLight, ViewOffset,
                                 0, 0, Invisibility) = #False
    PrintN("  render diagnostics: " + PSpriteProjectLastError())
    ProcedureReturn #False
  EndIf
  gPSpriteTestScene\PSpriteConfig\TestFailureStage = TestStage
  If WithPSprite <> 0
    *config = @gPSpriteTestScene\PSpriteConfig
  EndIf
  ok = PlaneRenderFrame(@gPSpriteTestScene\Level, @gPSpriteTestScene\View,
                        @gPSpriteTestScene\Projection, @gPSpriteTestScene\Flats,
                        @gPSpriteTestScene\Textures, @gPSpriteTestScene\Colormap,
                        @gPSpriteTestScene\Target, @gPSpriteTestScene\Result,
                        #False, *Trace, @gPSpriteTestScene\Sky,
                        @gPSpriteTestScene\Masked,
                        @gPSpriteTestScene\SpriteConfig, *config)
  If ok = 0
    PrintN("  render failure: " + PlaneRenderLastError())
    ProcedureReturn #False
  EndIf
  If *OutHash <> 0
    *OutHash\q = gPSpriteTestScene\Result\Hash
  EndIf
  If *OutStats <> 0
    ProcedureReturn PlaneRenderGetPSpriteStats(@gPSpriteTestScene\Result, *OutStats)
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i FrameEqualsLabel(*Expected.Byte)
  Protected i.l

  If gPSpriteTestScene\Target\Pixels = 0 Or *Expected = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    If PeekA(gPSpriteTestScene\Target\Pixels + i) <> PeekA(*Expected + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.q TargetHash()
  Protected hash.q = -3750763034362895579
  Protected i.l

  If gPSpriteTestScene\Target\Pixels = 0
    ProcedureReturn 0
  EndIf
  For i = 0 To 63999
    hash = hash ! PeekA(gPSpriteTestScene\Target\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i CopyTarget(*Out.Byte)
  If *Out = 0 Or gPSpriteTestScene\Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  CopyMemory(gPSpriteTestScene\Target\Pixels, *Out, 64000)
  ProcedureReturn #True
EndProcedure

; Independent overlay expectation: the oracle golden encodes the PSprite union
; by differing from the synthetic base pixel; all other bytes keep the accepted
; production world/masked base. This separates the independent PSprite math from
; the accepted world renderer without copying production overlay output.
Procedure.i BuildExpected(*Base.Byte, *Golden.Byte, *Out.Byte)
  Protected i.l
  Protected value.l

  If *Base = 0 Or *Golden = 0 Or *Out = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    value = PeekA(*Golden + i)
    If value <> #PSPRGOLD_BasePixel
      PokeA(*Out + i, value)
    Else
      PokeA(*Out + i, PeekA(*Base + i))
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.q BufferHash(*Buf.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.l

  For i = 0 To 63999
    hash = hash ! PeekA(*Buf + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i TargetEquals(*Expected.Byte)
  Protected i.l

  If *Expected = 0 Or gPSpriteTestScene\Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    If PeekA(gPSpriteTestScene\Target\Pixels + i) <> PeekA(*Expected + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

; Uneven test pattern: every byte differs from its neighbours and from 0x5A.
Procedure UnevenPattern(*Buf.Byte)
  Protected i.l
  For i = 0 To 63999
    PokeA(*Buf + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
EndProcedure

Procedure.q BufferHashPattern(*Buf.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.l
  For i = 0 To 63999
    hash = hash ! PeekA(*Buf + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure Main()
  Protected hash.q
  Protected hash2.q
  Protected hashLegacy.q
  Protected stats.PSpriteRenderStats
  Protected legacyStats.PlaneRenderResult
  Protected *px.Byte
  Protected x.l
  Protected y.l
  Protected found.i
  Protected expected.l
  Protected pattern.l = $5A
  Protected i.l
  Protected flashAfterWeapon.i
  Protected spriteStatsA.SpriteRenderStats
  Protected spriteStatsB.SpriteRenderStats
  Protected *baseBuf.Byte
  Protected *expectedBuf.Byte
  Protected *patternBuf.Byte
  Protected expectedHash.q
  Protected patternHash.q
  Protected trace.PlaneSpanTrace
  Protected probe.MaskedRenderProbe
  Protected probeOk.i

  OpenConsole()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0) = #False
    PrintN("M4 PSprite integration setup failed")
    End 1
  EndIf
  *baseBuf = AllocateMemory(64000)
  *expectedBuf = AllocateMemory(64000)
  *patternBuf = AllocateMemory(64000)
  If *baseBuf = 0 Or *expectedBuf = 0 Or *patternBuf = 0
    PrintN("M4 PSprite integration buffer allocation failed")
    End 1
  EndIf
  UnevenPattern(*patternBuf)
  patternHash = BufferHashPattern(*patternBuf)

  BeginCase("PIW01", "exact ready overlay over the synthetic world frame")
  Check(Bool(RenderScene(0, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hashLegacy, 0)),
        "legacy world/masked base")
  Check(Bool(CopyTarget(*baseBuf)), "capture pre-weapon base")
  Check(Bool(BuildExpected(*baseBuf, ?PSPRGOLD_WeaponFrame, *expectedBuf)),
        "independent expected overlay on base")
  expectedHash = BufferHash(*expectedBuf)
  Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
        "full production PSprite frame")
  Check(Bool(stats\Enabled = 1 And stats\Suppressed = 0), "PSprite enabled/not suppressed")
  Check(Bool(stats\WeaponState = 10), "pistol ready state")
  Check(Bool(stats\WeaponX1Raw = #PSPRGOLD_Weapon_x1raw And
             stats\WeaponX2Raw = #PSPRGOLD_Weapon_x2raw), "signed-offset raw range")
  Check(Bool(stats\WeaponX1 = #PSPRGOLD_Weapon_x1 And
             stats\WeaponX2 = #PSPRGOLD_Weapon_x2), "clipped range")
  Check(Bool(stats\WeaponTextureMid = #PSPRGOLD_Weapon_texturemid),
        "half-unit texturemid")
  Check(Bool(stats\WeaponWrites = #PSPRGOLD_WeaponWrites), "weapon writes exact")
  Check(Bool(stats\WeaponUnique = #PSPRGOLD_WeaponUnique), "weapon unique exact")
  Check(Bool(stats\OutsideDiff = 0 And stats\MaskErrors = 0), "no outside/mask errors")
  Check(Bool(stats\BaseHash = hashLegacy), "pre-weapon hash equals legacy base")
  Check(Bool(hash = expectedHash), "final frame hash equals independent expectation")
  Check(Bool(TargetEquals(*expectedBuf)), "all 64000 bytes equal independent expectation")
  Check(Bool(TargetHash() = expectedHash), "target independent FNV")
  Check(Bool(hash <> hashLegacy), "overlay changes the base frame")

  BeginCase("PIW02", "two-layer weapon+flash, overlap and fullbright")
  Check(Bool(BuildExpected(*baseBuf, ?PSPRGOLD_TwoLayerFrame, *expectedBuf)),
        "independent two-layer expectation")
  expectedHash = BufferHash(*expectedBuf)
  Check(Bool(RenderScene(1, 1, 1, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
        "weapon+flash frame")
  Check(Bool(stats\FlashEnabled = 1 And stats\FlashState = 17), "pistol flash state")
  Check(Bool(stats\WeaponWrites = #PSPRGOLD_WeaponWrites), "weapon layer writes")
  Check(Bool(stats\FlashWrites = #PSPRGOLD_FlashWrites), "flash layer writes")
  Check(Bool(stats\Intersection = #PSPRGOLD_Intersection), "intersection exact")
  Check(Bool(stats\UnionUnique = #PSPRGOLD_Union), "union exact")
  Check(Bool(stats\TotalWrites = #PSPRGOLD_TotalWrites), "total writes exact")
  Check(Bool(stats\TotalRepeated = #PSPRGOLD_TotalRepeated), "total repeated exact")
  Check(Bool(stats\FlashFullbright = stats\FlashWrites), "all flash rows fullbright")
  Check(Bool(stats\FlashLightMap = 0), "flash uses COLORMAP map 0")
  Check(Bool(hash = expectedHash), "two-layer hash equals independent expectation")
  Check(Bool(TargetEquals(*expectedBuf)), "exact two-layer frame on production base")
  flashAfterWeapon = #False
  For y = 0 To 199
    For x = 0 To 319
      i = y * 320 + x
      If PeekA(*baseBuf + i) <> PeekA(*expectedBuf + i) And
         PeekA(*expectedBuf + i) >= 90 And
         PeekA(*expectedBuf + i) < 130
        flashAfterWeapon = #True
        Break 2
      EndIf
    Next
  Next
  Check(Bool(flashAfterWeapon), "flash mapped color overwrites weapon where opaque")
  Check(Bool(stats\ChangedBytes = #PSPRGOLD_ChangedTwoLayer), "changed bytes exact")

  BeginCase("PIW03", "legacy base parity, no world sprite required, suppressed/offscreen")
  Check(Bool(RenderScene(0, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hashLegacy, 0)),
        "legacy sprite/masked frame")
  Check(Bool(gPSpriteTestScene\Result\PSpriteEnabled = 0), "legacy result has no PSprite fields")
  Check(Bool(gPSpriteTestScene\Result\SpriteEnabled = 1), "world sprite pipeline enabled")
  Check(Bool(gPSpriteTestScene\Result\SpriteVisible = 0), "no visible world sprites required")
  Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
        "PSprite frame")
  Check(Bool(stats\BaseHash = hashLegacy), "PSprite pre-weapon hash equals legacy")
  Check(Bool(gPSpriteTestScene\Result\MaskedFinalHash = hashLegacy),
        "masked-stage hash preserved as pre-weapon")
  Check(Bool(hash <> hashLegacy), "final differs only by PSprite overlay")
  Check(Bool(stats\OutsideDiff = 0), "no bytes outside the PSprite union")
  Check(Bool(stats\ChangedBytes <= stats\UnionUnique), "changed bytes bounded by union")
  Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 1, 0, 0, 0, 0, @hash, @stats)),
        "suppressed side-view frame")
  Check(Bool(stats\Suppressed = 1 And stats\CacheCount = 0), "suppression skips resources")
  Check(Bool(hash = hashLegacy), "suppressed final equals legacy")
  Check(Bool(RenderScene(1, 1, 0, 160 * 65536 - 500 * 65536, 2097152, 0, 0, 0, 0, 0,
                         @hash, @stats)), "fully offscreen weapon")
  Check(Bool(stats\WeaponVisible = 0 And stats\WeaponWrites = 0), "offscreen slot has no writes")
  Check(Bool(hash = hashLegacy), "offscreen final equals legacy")
  Check(Bool(RenderScene(0, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash2, 0)),
        "legacy rerender")
  Check(Bool(hash2 = hashLegacy), "legacy frame deterministic")

  BeginCase("PIW04", "late failure rollback, missing resource, A-B-A, disabled mode")
  If FrameBufferCreate(@gPSpriteTestScene\Target, 320, 200) = #False
    Check(#False, "pattern target create")
  Else
    CopyMemory(*patternBuf, gPSpriteTestScene\Target\Pixels, 64000)
    Check(Bool(BufferHashPattern(*patternBuf) = patternHash), "uneven pattern hash stable")
    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "caller-owned trace initialized")

    Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 6, @hash, @stats,
                           @trace) = #False), "stage 6 before overlay fails")
    Check(Bool(TargetEquals(*patternBuf)), "stage 6 preserves all 64000 target bytes")
    Check(Bool(gPSpriteTestScene\Result\Ready = 0), "stage 6 result not Ready")
    Check(Bool(gPSpriteTestScene\Result\PSpriteEnabled = 0 And
               gPSpriteTestScene\Result\PSpriteCacheCount = 0 And
               gPSpriteTestScene\Result\PSpriteWeaponWrites = 0 And
               gPSpriteTestScene\Result\PSpriteFlashWrites = 0 And
               gPSpriteTestScene\Result\PSpriteFinalHash = 0 And
               gPSpriteTestScene\Result\PSpriteBaseHash = 0 And
               gPSpriteTestScene\Result\PSpriteAllocations = 0 And
               gPSpriteTestScene\Result\PSpriteCachePeakBytes = 0),
          "stage 6 publishes no partial PSprite counters/records")
    Check(Bool(gPSpriteTestScene\Result\Plans = 0 And
               gPSpriteTestScene\Result\TexturePlans = 0 And
               gPSpriteTestScene\Result\SpanCount = 0 And
               gPSpriteTestScene\Result\SegmentCount = 0 And
               gPSpriteTestScene\Result\Hash = 0), "stage 6 plan/hash metadata reset")
    Check(Bool(FindString(PlaneRenderLastError(), "before the PSprite overlay") > 0),
          "stage 6 failure names the injection point")
    Check(Bool(PlaneSpanTraceReset(@trace) And trace\Ready = 0),
          "stage 6 caller trace reset contract")

    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "trace reinitialized before stage 7")
    Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 7, @hash, @stats,
                           @trace) = #False), "stage 7 after weapon writes fails")
    Check(Bool(TargetEquals(*patternBuf)), "stage 7 preserves all 64000 target bytes")
    Check(Bool(FindString(PlaneRenderLastError(), "after weapon writes") > 0),
          "stage 7 proves weapon writes occurred before failure")
    Check(Bool(gPSpriteTestScene\Result\Ready = 0 And
               gPSpriteTestScene\Result\PSpriteWeaponWrites = 0 And
               gPSpriteTestScene\Result\PSpriteFinalHash = 0),
          "stage 7 publishes no partial counters")
    Check(Bool(gPSpriteTestScene\Result\Plans = 0 And gPSpriteTestScene\Result\Hash = 0),
          "stage 7 metadata reset")

    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "trace reinitialized before stage 8")
    Check(Bool(RenderScene(1, 1, 1, 65536, 2097152, 0, 0, 0, 0, 8, @hash, @stats,
                           @trace) = #False), "stage 8 after flash writes fails")
    Check(Bool(TargetEquals(*patternBuf)), "stage 8 preserves all 64000 target bytes")
    Check(Bool(FindString(PlaneRenderLastError(), "after flash writes") > 0),
          "stage 8 proves flash writes occurred before failure")
    Check(Bool(gPSpriteTestScene\Result\Ready = 0 And
               gPSpriteTestScene\Result\PSpriteFlashWrites = 0 And
               gPSpriteTestScene\Result\PSpriteFinalHash = 0),
          "stage 8 publishes no partial counters")

    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "trace reinitialized before stage 9")
    Check(Bool(RenderScene(1, 1, 1, 65536, 2097152, 0, 0, 0, 0, 9, @hash, @stats,
                           @trace) = #False), "stage 9 after audit fails")
    Check(Bool(TargetEquals(*patternBuf)), "stage 9 preserves all 64000 target bytes")
    Check(Bool(FindString(PlaneRenderLastError(), "after the PSprite audit") > 0),
          "stage 9 failure names the injection point")
    Check(Bool(gPSpriteTestScene\Result\Ready = 0 And
               gPSpriteTestScene\Result\PSpriteUnionUnique = 0 And
               gPSpriteTestScene\Result\PSpriteFinalHash = 0),
          "stage 9 publishes no partial audit counters")

    ; Legacy masked probe is explicitly invalid in PSprite/sprite mode.
    probeOk = MaskedRenderProbeInit(@probe)
    gPSpriteTestScene\Masked\Probe = @probe
    Check(Bool(probeOk), "legacy masked probe initialized")
    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "trace reinitialized for probe rejection")
    Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats,
                           @trace) = #False), "sprite mode rejects legacy masked probe")
    Check(Bool(TargetEquals(*patternBuf)), "probe rejection preserves all 64000 target bytes")
    Check(Bool(FindString(PlaneRenderLastError(), "legacy masked probe") > 0),
          "probe rejection names the contract")
    MaskedRenderProbeRelease(@probe)
    gPSpriteTestScene\Masked\Probe = 0

    Check(Bool(PlaneSpanTraceBegin(@trace, 1000)), "trace reinitialized for recovery")
    Check(Bool(RenderScene(1, 1, 1, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats,
                           @trace)), "rerender after late failures")
    Check(Bool(BuildExpected(*baseBuf, ?PSPRGOLD_TwoLayerFrame, *expectedBuf)),
          "independent rerender expectation")
    expectedHash = BufferHash(*expectedBuf)
    Check(Bool(hash = expectedHash), "rerender exact independent hash")
    Check(Bool(TargetEquals(*expectedBuf)), "rerender exact 64000-byte frame")
    Check(Bool(PlaneSpanTraceReset(@trace) And trace\Ready = 0), "trace reset after recovery")
  EndIf

  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0, 1, 0) = #False
    Check(#False, "broken selected PATCH scene")
  Else
    If FrameBufferCreate(@gPSpriteTestScene\Target, 320, 200)
      CopyMemory(*patternBuf, gPSpriteTestScene\Target\Pixels, 64000)
      Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats) = #False),
            "missing selected PISG fails")
      Check(Bool(TargetEquals(*patternBuf)),
            "missing selected resource preserves all 64000 target bytes")
      Check(Bool(gPSpriteTestScene\Result\Ready = 0), "missing resource result not Ready")
      Check(Bool(FindString(PlaneRenderLastError(), "frame set") > 0),
            "diagnostic identifies selected frame set")
    Else
      Check(#False, "missing-resource target create")
    EndIf
    PSpriteTestSceneClose()
  EndIf

  ; A -> B -> A with the same numeric PISGA0 lump index but different bytes and
  ; signed left offset (WeaponVariant 1).
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0, 0, 0) = #False
    Check(#False, "A scene")
  Else
    Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
          "A render")
    hash2 = hash
    PSpriteTestSceneClose()
    If PSpriteTestSceneOpen(0, 0, 0, 1, 0, 0, 1) = #False
      Check(#False, "B scene")
    Else
      Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
            "B render")
      Check(Bool(hash <> hash2), "B patch bytes/offset change the frame")
      Check(Bool(stats\WeaponPatch = gPSpriteTestScene\Result\PSpriteWeaponPatch),
            "B selected numeric lump id reported")
      PSpriteTestSceneClose()
      If PSpriteTestSceneOpen(0, 0, 0, 1, 0, 0, 0) = #False
        Check(#False, "A reopen")
      Else
        Check(Bool(RenderScene(1, 1, 0, 65536, 2097152, 0, 0, 0, 0, 0, @hash, @stats)),
              "A reopened render")
        Check(Bool(hash = hash2), "A hash restored exactly")
      EndIf
    EndIf
  EndIf

  FreeMemory(*baseBuf)
  FreeMemory(*expectedBuf)
  FreeMemory(*patternBuf)
  PSpriteTestSceneClose()
  PrintN("")
  PrintN("M4 PSprite synthetic integration: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 4
    End 1
  EndIf
  End 0
EndProcedure

Main()
