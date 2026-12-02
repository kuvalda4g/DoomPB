; -----------------------------------------------------------------------------
; DoomPB - M4-02 synthetic integration tests SI01-SI03
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Standalone no-IWAD suite. Builds wholly original synthetic PWADs through the
; shared support module, decodes resources with production APIs, and verifies:
;   SI01 indoor/no visible sky: sky-enabled frame byte-identical to legacy, no
;        sky texture composed, all counters/coverage consistent;
;   SI02 outdoor/portal P02 scene: full 64,000-byte frame and layer counts equal
;        the independent generated fixture, marked bands/texels/map-0 samples
;        checked, 45/90-degree rotation with a 512-wide sky, gap/sentinel and
;        palette-0 coverage;
;   SI03 A->B->A WAD/catalog lifecycle, repeat determinism, malformed visible
;        sky compose rollback preserving every target byte, invalid band and
;        missing COLORMAP diagnostics, and valid no-sky/missing-texture skip.
;
; Synthetic WADs are written only under the ignored build fixture directory. No
; owner IWAD, commercial pixels, extracted graphics or display window is used.
; Exit code: 0 when every assertion passed, else the failure count.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/sky_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../fixtures/m4_plane_golden.pbi"
XIncludeFile "../fixtures/m4_sky_golden.pbi"

#SKYTEST_FrameWidth = 320
#SKYTEST_FrameHeight = 200
#SKYTEST_FramePixels = 64000
#SKYTEST_FNV_Offset = -3750763034362895579
#SKYTEST_FNV_Prime = 1099511628211
#SKYTEST_MarkerSize = 8
#SKYTEST_ANG45 = $20000000
#SKYTEST_ANG90 = $40000000

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Global *gPi02Frame.Byte = ?SKYGOLD_Pi02Frame
Global *gPi02SkyMask.Byte = ?SKYGOLD_Pi02SkyMask
Global *gPi02WallMask.Byte = ?SKYGOLD_Pi02WallMask
Global *gPi02RegularMask.Byte = ?SKYGOLD_Pi02RegularMask
Global *gFullSkyFrame.Byte = ?SKYGOLD_FullSkyFrame
Global *gRotationValues.Long = ?SKYGOLD_RotationValues
Global *gPi02Samples.Long = ?SKYGOLD_Pi02SampleValues
Global *gPi02HashValue.Quad = ?SKYGOLD_Pi02HashValue

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok = 0
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #SKYTEST_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> #SKYTEST_FrameWidth Or *Frame\Height <> #SKYTEST_FrameHeight Or
     *Frame\PixelCount <> #SKYTEST_FramePixels Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SKYTEST_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #SKYTEST_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameEqualsFixture(*Frame.FrameBuffer, *Fixture.Byte)
  Protected i.i
  Protected mismatch.l = 0

  If *Frame = 0 Or *Frame\Pixels = 0 Or *Fixture = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SKYTEST_FramePixels - 1
    If PeekA(*Frame\Pixels + i) <> PeekA(*Fixture + i)
      mismatch + 1
    EndIf
  Next
  ProcedureReturn mismatch
EndProcedure

Procedure.i OpenDecodedScene(FileName.s, *P.PNamesTable, *C.TextureCatalog,
                             *F.FlatCatalog, *Cm.ColormapSet,
                             *Level.MapLevel, MapName.s)
  If WADOpen(FileName) = #False
    PrintN("  scene open error: " + WADLastError())
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *C) = #False
    PrintN("  scene catalog error: " + TextureDefsLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(*F) = #False
    PrintN("  scene flat error: " + FlatLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallColormap(*Cm) = #False
    PrintN("  scene colormap error: " + ColormapLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If MapLevelLoad(MapName, *Level) = #False
    PrintN("  scene map error: " + MapLevelLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(*Level, *F, *C) = #False
    PrintN("  scene resource validate error: " + MapLevelLastError())
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; SI01 - indoor/no visible sky
; ---------------------------------------------------------------------------

Procedure TestSI01(*Projection.Projection)
  Protected fileName.s = "m4sky_si01_no_sky.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected legacy.FrameBuffer
  Protected sky.FrameBuffer
  Protected legacyResult.PlaneRenderResult
  Protected skyResult.PlaneRenderResult
  Protected config.SkyConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected mismatch.l = 0
  Protected skyIndex.l = 0
  Protected skyEnabled.l = 0
  Protected composed.l = 0
  Protected skyBands.l = 0
  Protected skyPixels.l = 0
  Protected deferredBands.l = 0
  Protected deferredPixels.l = 0
  Protected i.i
  Protected legacyOk.i = #False
  Protected skyOk.i = #False

  BeginCase("SI01", "Indoor no-sky frame equals legacy byte-for-byte without composing")
  Check(Bool(SkyBuildSceneWad(fileName, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 0, 1, 1)),
        "synthetic indoor PWAD built without SKY1 texture")
  Check(Bool(OpenDecodedScene(WallTexFixturePath(fileName), @p, @catalog, @flats,
                              @colormap, @level, "E1M1")),
        "indoor WAD resources decode/load/validate")
  Check(Bool(TextureCatalogFindName(@catalog, "SKY1") < 0),
        "indoor catalog really has no SKY1 texture")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "player-one start view derived")
  Check(Bool(FrameBufferCreate(@legacy, 320, 200)), "legacy frame allocated")
  Check(Bool(FrameBufferCreate(@sky, 320, 200)), "sky frame allocated")
  Check(Bool(PlaneRenderResultReset(@legacyResult)), "legacy result reset")
  Check(Bool(PlaneRenderResultReset(@skyResult)), "sky result reset")
  legacyOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @legacy, @legacyResult, #False)
  Check(Bool(legacyOk), "legacy --show-planes frame succeeds")
  Check(Bool(SkyConfigFromMapName("E1M1", @config)), "episode 1 sky identity configured")
  skyOk = PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                           @colormap, @sky, @skyResult, #False, 0, @config)
  Check(Bool(skyOk), "sky-enabled indoor frame succeeds")
  If legacyOk And skyOk
    Check(Bool(FrameHash(@legacy) = FrameHash(@sky)), "raw frame hash identical")
    mismatch = 0
    For i = 0 To #SKYTEST_FramePixels - 1
      If PeekA(legacy\Pixels + i) <> PeekA(sky\Pixels + i)
        mismatch + 1
      EndIf
    Next
    Check(Bool(mismatch = 0), "all 64,000 legacy bytes preserved outside/inside sky")
    Check(Bool(PlaneRenderGetSkyStats(@skyResult, @skyEnabled, 0, @skyIndex, 0, 0,
                                      0, @composed, 0, 0, 0, 0, @skyBands,
                                      @skyPixels, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)),
          "sky statistics accessible")
    Check(Bool(skyEnabled = 1), "result reports sky-enabled mode")
    Check(Bool(skyBands = 0 And skyPixels = 0), "no marked sky bands/pixels")
    Check(Bool(composed = 0 And skyResult\SkyTextureIndex = -1),
          "no sky texture resolved/composed lazily")
    Check(Bool(skyResult\SkyComposed = 0 And skyResult\SkyTextureAllocations = 0),
          "texture allocation count zero")
    Check(Bool(skyResult\SkyWallUnique + skyResult\SkyRegularUnique +
               skyResult\SkySkyUnique + skyResult\SkyUncoveredPixels = 64000),
          "legacy layer split still totals 64,000")
    Check(Bool(skyResult\SkyDeferredBands = 0 And skyResult\SkyDeferredPixels = 0),
          "no deferred F_SKY1 in sky mode")
  EndIf

  PlaneRenderResultReset(@skyResult)
  PlaneRenderResultReset(@legacyResult)
  FrameBufferReset(@legacy)
  FrameBufferReset(@sky)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
EndProcedure

; ---------------------------------------------------------------------------
; SI02 - outdoor/portal scene against the independent fixture
; ---------------------------------------------------------------------------

Procedure TestSI02(*Projection.Projection)
  Protected fileName.s = "m4sky_si02_outdoor.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected legacy.FrameBuffer
  Protected sky.FrameBuffer
  Protected legacyResult.PlaneRenderResult
  Protected skyResult.PlaneRenderResult
  Protected config.SkyConfig
  Protected cache.SkyTextureCache
  Protected tally.SkyDrawTally
  Protected fixedFrame.FrameBuffer
  Protected fixedPlane.PlaneFrame
  Protected projection.Projection
  Protected context.SkyDrawContext
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected skyFlat.l = 0
  Protected planeIndex.l = 0
  Protected checkedIndex.l = 0
  Protected merged.l = 0
  Protected x.l
  Protected y.l
  Protected i.i
  Protected mismatch.l = 0
  Protected sampleIndex.l
  Protected heading.q
  Protected *wallMask.Byte = 0
  Protected *skyMask.Byte = 0
  Protected *planeMask.Byte = 0
  Protected skyFrameHash.q = 0
  Protected legacyHash.q = 0
  Protected expected.q = 0
  Protected zeroSkyPixels.l = 0
  Protected direction.q = 0
  Protected sampleHeading.q = 0
  Protected sampleX.l = 0
  Protected sampleY.l = 0
  Protected mappedSample.l = 0
  Protected setupOk.i = #True

  BeginCase("SI02", "Outdoor P02 scene: full frame/masks/samples/rotation vs oracle")
  Check(Bool(SkyBuildSceneWad(fileName, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 1, 1, 2)),
        "synthetic P02 outdoor PWAD with 512x128 SKY1 and non-identity COLORMAP[0] built")
  Check(Bool(OpenDecodedScene(WallTexFixturePath(fileName), @p, @catalog, @flats,
                              @colormap, @level, "E1M1")),
        "outdoor resources decode/load/validate")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "player-one start view derived")
  Check(Bool(FrameBufferCreate(@legacy, 320, 200)), "legacy frame allocated")
  Check(Bool(FrameBufferCreate(@sky, 320, 200)), "sky frame allocated")
  Check(Bool(PlaneRenderResultReset(@legacyResult)), "legacy result reset")
  Check(Bool(PlaneRenderResultReset(@skyResult)), "sky result reset")
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @legacy, @legacyResult, #False)),
        "legacy M4-01 P02 frame succeeds")
  legacyHash = FrameHash(@legacy)
  Check(Bool(legacyHash = #PLGOLD_PI02_Hash), "legacy PI02 synthetic frame hash preserved")
  Check(Bool(SkyConfigFromMapName("E1M1", @config)), "episode 1 selects SKY1")
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @sky, @skyResult, #False, 0, @config)),
        "sky-enabled P02 frame succeeds")
  skyFrameHash = FrameHash(@sky)
  Check(Bool(skyFrameHash = #SKYGOLD_Pi02Hash),
        "full sky frame hash equals independent oracle")
  expected = PeekQ(*gPi02HashValue)
  Check(Bool(skyFrameHash = expected), "independent DataSection hash value agrees")
  mismatch = FrameEqualsFixture(@sky, *gPi02Frame)
  Check(Bool(mismatch = 0), "all 64,000 bytes equal independent oracle frame")
  Check(Bool(skyResult\SkyEpisode = 1 And skyResult\SkyTextureWidth = 512 And
             skyResult\SkyTextureHeight = 128 And skyResult\SkyWidthMask = 511),
        "SKY1 512x128 width mask 511 resolved")
  Check(Bool(skyResult\SkyComposed = 1 And skyResult\SkyTextureAllocations = 2 And
             skyResult\SkyMaskAllocations = 2),
        "exactly one sky composition and two mask allocations")
  Check(Bool(skyResult\SkyMarkedBands = #SKYGOLD_Pi02SkyBands And
             skyResult\SkyDrawnBands = #SKYGOLD_Pi02SkyBands And
             skyResult\SkyMarkedPixels = #SKYGOLD_Pi02SkyPixels And
             skyResult\SkyDrawnPixels = #SKYGOLD_Pi02SkyPixels),
        "marked/drawn sky bands and pixels equal oracle")
  Check(Bool(skyResult\SkySampledTexels = skyResult\SkyDrawnPixels And
             skyResult\SkyShortHeightFallbacks = 0 And
             skyResult\SkyUncoveredTexels = 0),
        "every sampled texel accounted, no short/uncovered samples")
  Check(Bool(skyResult\SkyWallUnique = #SKYGOLD_Pi02WallPixels And
             skyResult\SkyRegularUnique = #SKYGOLD_Pi02RegularPixels And
             skyResult\SkySkyUnique = #SKYGOLD_Pi02SkyUnique And
             skyResult\SkyUncoveredPixels = #SKYGOLD_Pi02UncoveredPixels),
        "wall/regular/sky/uncovered layer counts equal oracle")
  Check(Bool(skyResult\SkyOverlapAttempts = 0 And skyResult\SkyOutOfBoundsAttempts = 0),
        "no overlap/OOB attempts in successful sky mode")
  Check(Bool(skyResult\SkyDeferredBands = 0 And skyResult\SkyDeferredPixels = 0),
        "sky mode fully replaces legacy deferral")
  ; Sample texels/map-0 outputs for fixed coordinates from the oracle.
  For sampleIndex = 0 To #SKYGOLD_Pi02SampleCount - 1
    x = PeekL(*gPi02Samples + (sampleIndex * 7 + 0) * SizeOf(Long))
    y = PeekL(*gPi02Samples + (sampleIndex * 7 + 1) * SizeOf(Long))
    expected = PeekL(*gPi02Samples + (sampleIndex * 7 + 6) * SizeOf(Long))
    If PeekA(sky\Pixels + Int(y) * 320 + Int(x)) <> expected
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "oracle sky sample coordinates/map-0 values match")
  ; Palette 0 is a legitimate sky color: count it within the oracle sky mask.
  zeroSkyPixels = 0
  For i = 0 To #SKYTEST_FramePixels - 1
    If PeekA(*gPi02SkyMask + i) <> 0 And PeekA(*gPi02Frame + i) = 0
      zeroSkyPixels + 1
    EndIf
  Next
  Check(Bool(zeroSkyPixels > 0), "palette index 0 occurs as an ordinary sky pixel")
  ; Legacy frame and sky frame differ only inside the oracle sky mask.
  mismatch = 0
  For i = 0 To #SKYTEST_FramePixels - 1
    If PeekA(*gPi02SkyMask + i) = 0 And
       PeekA(legacy\Pixels + i) <> PeekA(sky\Pixels + i)
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "every pixel outside sky coverage unchanged from legacy")

  ; --- fixed-band rotation with the same composed 512-wide SKY1 -------------
  Check(Bool(PlaneResolveSkyFlat(@flats, @skyFlat)), "F_SKY1 flat identity resolved")
  Check(Bool(ProjectionInitClassic(@projection)), "fixed-band projection ready")
  Check(Bool(SkyConfigResolveTexture(@config, @catalog)), "SKY1 resolved for fixed band")
  Check(Bool(SkyTextureCacheReset(@cache)), "sky cache initialized")
  Check(Bool(SkyTextureCacheBuild(@cache, @catalog, @config)), "SKY1 composed once for rotation")
  Check(Bool(SkyDrawTallyReset(@tally)), "fixed-band tally reset")
  *wallMask = AllocateMemory(#SKYTEST_FramePixels)
  *skyMask = AllocateMemory(#SKYTEST_FramePixels)
  *planeMask = AllocateMemory(#SKYTEST_FramePixels)
  Check(Bool(*wallMask <> 0 And *skyMask <> 0 And *planeMask <> 0), "fixed-band masks allocated")
  If *wallMask <> 0 And *skyMask <> 0 And *planeMask <> 0
    For heading = 0 To 2
      direction = 0
      If heading = 1
        direction = #SKYTEST_ANG45
      ElseIf heading = 2
        direction = #SKYTEST_ANG90
      EndIf
      FillMemory(*wallMask, #SKYTEST_FramePixels, 0)
      FillMemory(*skyMask, #SKYTEST_FramePixels, 0)
      FillMemory(*planeMask, #SKYTEST_FramePixels, 0)
      Check(Bool(PlaneFrameBegin(@fixedPlane, @projection, 0, 0, direction,
                                 41 * 65536, skyFlat)), "fixed-band plane frame begins")
      Check(Bool(PlaneFindPlane(@fixedPlane, 0, skyFlat, 0, @planeIndex)),
            "fixed-band sky visplane created")
      Check(Bool(PlaneCheckPlane(@fixedPlane, planeIndex, 0, 319, @checkedIndex, @merged)),
            "fixed-band full column range checked")
      planeIndex = checkedIndex
      setupOk = #True
      For x = 0 To 319
        If PlaneColumnSetBand(@fixedPlane, planeIndex, x, 0, 199) = #False
          setupOk = #False
        EndIf
      Next
      Check(Bool(setupOk), "fixed-band 320 full-height columns stored")
      If setupOk = 0
        Check(#False, "fixed-band column setup aborted")
      Else
        Check(Bool(FrameBufferCreate(@fixedFrame, 320, 200)), "fixed-band frame created")
        Check(Bool(FrameBufferClear(@fixedFrame, 77)), "fixed-band frame marker-cleared")
        context\Magic = #SKY_DrawContextMagic
        context\Config = @config
        context\Cache = @cache
        context\Colormap = @colormap
        context\Target = @fixedFrame
        context\WallCoverage = *wallMask
        context\SkyCoverage = *skyMask
        context\PlaneCoverage = *planeMask
        context\Tally = @tally
        Check(Bool(SkyDrawPlane(@fixedPlane, planeIndex, @context)),
              "fixed-band sky plane draws for heading " + Str(heading))
        For sampleIndex = 0 To #SKYGOLD_RotationSampleCount - 1
          sampleHeading = PeekL(*gRotationValues + (sampleIndex * 8 + 0) * SizeOf(Long))
          sampleX = PeekL(*gRotationValues + (sampleIndex * 8 + 1) * SizeOf(Long))
          sampleY = PeekL(*gRotationValues + (sampleIndex * 8 + 2) * SizeOf(Long))
          mappedSample = PeekL(*gRotationValues + (sampleIndex * 8 + 7) * SizeOf(Long))
          If sampleHeading = direction
            Check(Bool(PeekA(fixedFrame\Pixels + sampleY * 320 + sampleX) = mappedSample),
                  "rotation oracle sample heading " + Str(heading) + " x/y " +
                  Str(sampleX) + "/" + Str(sampleY))
          EndIf
        Next
        FrameBufferReset(@fixedFrame)
      EndIf
      PlaneFrameReset(@fixedPlane)
    Next
    FreeMemory(*wallMask)
    FreeMemory(*skyMask)
    FreeMemory(*planeMask)
  EndIf

  PlaneRenderResultReset(@skyResult)
  PlaneRenderResultReset(@legacyResult)
  FrameBufferReset(@legacy)
  FrameBufferReset(@sky)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
EndProcedure

; ---------------------------------------------------------------------------
; SI03 - lifecycle and rollback
; ---------------------------------------------------------------------------

Procedure.i RenderSkyHash(FileName.s, MapName.s, *Projection.Projection,
                          *OutHash.Quad, *OutComposed.Long)
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected config.SkyConfig
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected ok.i = #False

  If OpenDecodedScene(FileName, @p, @catalog, @flats, @colormap, @level, MapName) = #False
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector) = #False
    Goto RenderSkyHashDone
  EndIf
  If FrameBufferCreate(@frame, 320, 200) = #False
    Goto RenderSkyHashDone
  EndIf
  If PlaneRenderResultReset(@result) = #False
    Goto RenderSkyHashDone
  EndIf
  If SkyConfigFromMapName(MapName, @config) = #False
    Goto RenderSkyHashDone
  EndIf
  If PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog, @colormap,
                      @frame, @result, #False, 0, @config) = #False
    Goto RenderSkyHashDone
  EndIf
  PokeQ(*OutHash, FrameHash(@frame))
  *OutComposed\l = result\SkyComposed
  ok = #True

  RenderSkyHashDone:
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()
  ProcedureReturn ok
EndProcedure

Procedure TestSI03(*Projection.Projection)
  Protected fileA.s = "m4sky_si03_a.wad"
  Protected fileB.s = "m4sky_si03_b.wad"
  Protected fileBad.s = "m4sky_si03_bad.wad"
  Protected fileNoSky.s = "m4sky_si03_nosky.wad"
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected colormap.ColormapSet
  Protected level.MapLevel
  Protected view.WallView
  Protected target.FrameBuffer
  Protected result.PlaneRenderResult
  Protected config.SkyConfig
  Protected cache.SkyTextureCache
  Protected projection.Projection
  Protected tally.SkyDrawTally
  Protected planeFrame.PlaneFrame
  Protected skyFlat.l = 0
  Protected planeIndex.l = 0
  Protected checkedIndex.l = 0
  Protected merged.l = 0
  Protected x.l
  Protected y.l
  Protected i.i
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashA2.q = 0
  Protected composed.l = 0
  Protected *canary.Byte = 0
  Protected preserved.i = #False
  Protected mismatch.l = 0
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected *wallMask.Byte = 0
  Protected *skyMask.Byte = 0
  Protected *planeMask.Byte = 0
  Protected context.SkyDrawContext

  BeginCase("SI03", "A->B->A lifecycle, reset/reopen and transactional rollback")
  Check(Bool(SkyBuildSceneWad(fileA, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 1, 1, 2)),
        "WAD A built with SKY1 pattern A")
  Check(Bool(SkyBuildSceneWad(fileB, "E1M1", 17, 9, 512, 128, 1, 0, 0, 1, 1, 1, 2)),
        "WAD B built with SKY1 pattern B")
  Check(Bool(SkyBuildSceneWad(fileBad, "E1M1", 17, 9, 512, 128, 0, 0, 0, 0, 1, 1, 2)),
        "WAD with malformed SKYPATCH built for late rollback")
  Check(Bool(SkyBuildSceneWad(fileNoSky, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 0, 1, 1)),
        "indoor no-sky WAD built without SKY1")
  Check(Bool(RenderSkyHash(WallTexFixturePath(fileA), "E1M1", *Projection, @hashA, @composed)),
        "A renders first")
  Check(Bool(composed = 1), "A composed exactly one sky texture")
  Check(Bool(RenderSkyHash(WallTexFixturePath(fileB), "E1M1", *Projection, @hashB, @composed)),
        "B renders after WAD close/reopen")
  Check(Bool(hashB <> hashA), "B distinct texture produces a distinct frame")
  Check(Bool(RenderSkyHash(WallTexFixturePath(fileA), "E1M1", *Projection, @hashA2, @composed)),
        "A renders again after reopen")
  Check(Bool(hashA2 = hashA), "A->B->A returns the exact original frame hash")
  Check(Bool(RenderSkyHash(WallTexFixturePath(fileA), "E1M1", *Projection, @hashA2, @composed)),
        "A fresh repeated render succeeds")
  Check(Bool(hashA2 = hashA), "fresh/reused frames deterministic after reopen")

  ; Malformed visible sky payload: catalog resolves, compose fails inside the
  ; private frame transaction; the caller target must remain byte-for-byte.
  Check(Bool(OpenDecodedScene(WallTexFixturePath(fileBad), @p, @catalog, @flats,
                              @colormap, @level, "E1M1")),
        "bad-patch WAD catalog/map still load")
  Check(Bool(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector)),
        "bad-patch player view derived")
  Check(Bool(FrameBufferCreate(@target, 320, 200)), "rollback target allocated")
  Check(Bool(FrameBufferClear(@target, 123)), "rollback target filled with canary index")
  *canary = AllocateMemory(#SKYTEST_FramePixels)
  Check(Bool(*canary <> 0), "rollback canary copy allocated")
  If *canary <> 0
    CopyMemory(target\Pixels, *canary, #SKYTEST_FramePixels)
  EndIf
  Check(Bool(PlaneRenderResultReset(@result)), "rollback result reset")
  Check(Bool(SkyConfigFromMapName("E1M1", @config)), "rollback sky identity configured")
  Check(Bool(PlaneRenderFrame(@level, @view, *Projection, @flats, @catalog,
                              @colormap, @target, @result, #False, 0, @config) = #False),
        "malformed visible sky texture fails the frame")
  mismatch = 0
  If *canary <> 0
    For i = 0 To #SKYTEST_FramePixels - 1
      If PeekA(target\Pixels + i) <> PeekA(*canary + i)
        mismatch + 1
      EndIf
    Next
  EndIf
  Check(Bool(mismatch = 0), "failed sky frame preserved every target byte")
  Check(Bool(result\Ready = 0 And result\SkyEnabled = 0), "failed result unpublished/reset")

  ; Reopen a valid A-class WAD for the direct mapping/failure helper tests.
  WADClose()
  PlaneRenderResultReset(@result)
  FrameBufferReset(@target)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  Check(Bool(OpenDecodedScene(WallTexFixturePath(fileA), @p, @catalog, @flats,
                              @colormap, @level, "E1M1")),
        "valid WAD reopened for direct diagnostics")

  ; Direct invalid band and overlap diagnostics through SkyDrawPlane.
  Check(Bool(PlaneResolveSkyFlat(@flats, @skyFlat)), "sky flat resolved for direct failure tests")
  Check(Bool(ProjectionInitClassic(@projection)), "direct projection initialized")
  Check(Bool(SkyConfigResolveTexture(@config, @catalog)), "direct SKY config resolved")
  Check(Bool(SkyTextureCacheReset(@cache)), "direct cache initialized")
  Check(Bool(SkyTextureCacheBuild(@cache, @catalog, @config)), "direct cache composed")
  Check(Bool(SkyDrawTallyReset(@tally)), "direct tally reset")
  *wallMask = AllocateMemory(#SKYTEST_FramePixels)
  *skyMask = AllocateMemory(#SKYTEST_FramePixels)
  *planeMask = AllocateMemory(#SKYTEST_FramePixels)
  Check(Bool(*wallMask <> 0 And *skyMask <> 0 And *planeMask <> 0), "direct masks allocated")
  If *wallMask <> 0 And *skyMask <> 0 And *planeMask <> 0
    Check(Bool(PlaneFrameBegin(@planeFrame, @projection, 0, 0, 0, 41 * 65536, skyFlat)),
          "direct plane frame begins")
    Check(Bool(PlaneFindPlane(@planeFrame, 0, skyFlat, 0, @planeIndex)),
          "direct sky plane created")
    Check(Bool(PlaneCheckPlane(@planeFrame, planeIndex, 10, 20, @checkedIndex, @merged)),
          "direct plane range checked")
    planeIndex = checkedIndex
    Check(Bool(PlaneColumnSetBand(@planeFrame, planeIndex, 10, 20, 10) = #False),
          "top>bottom band store rejected at creation")
    Check(Bool(PlaneColumnSetBand(@planeFrame, planeIndex, 10, 20, 25)),
          "valid direct band stored")
    Check(Bool(FrameBufferCreate(@target, 320, 200)), "direct target created")
    Check(Bool(FrameBufferClear(@target, 55)), "direct target marker-cleared")
    ; Wall coverage collision at (10,20) even though the target byte is not 0.
    PokeA(*wallMask + 20 * 320 + 10, 1)
    context\Magic = #SKY_DrawContextMagic
    context\Config = @config
    context\Cache = @cache
    context\Colormap = @colormap
    context\Target = @target
    context\WallCoverage = *wallMask
    context\SkyCoverage = *skyMask
    context\PlaneCoverage = *planeMask
    context\Tally = @tally
    Check(Bool(SkyDrawPlane(@planeFrame, planeIndex, @context) = #False),
          "sky over wall-coverage mark fails even with nonzero palette")
    PokeA(*wallMask + 20 * 320 + 10, 0)
    PokeA(*planeMask + 20 * 320 + 10, 1)
    Check(Bool(SkyDrawPlane(@planeFrame, planeIndex, @context) = #False),
          "sky over regular-plane coverage fails")
    PokeA(*planeMask + 20 * 320 + 10, 0)
    Check(Bool(SkyDrawPlane(@planeFrame, planeIndex, @context)),
          "sky draws once coverage is clear")
    Check(Bool(SkyDrawPlane(@planeFrame, planeIndex, @context) = #False),
          "overlapping second sky draw is diagnosed")
    FrameBufferReset(@target)
  EndIf
  PlaneFrameReset(@planeFrame)
  If *wallMask <> 0
    FreeMemory(*wallMask)
  EndIf
  If *skyMask <> 0
    FreeMemory(*skyMask)
  EndIf
  If *planeMask <> 0
    FreeMemory(*planeMask)
  EndIf
  SkyTextureCacheReset(@cache)
  PlaneRenderResultReset(@result)
  FrameBufferReset(@target)
  WallViewReset(@view)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@catalog)
  PNamesReset(@p)
  ColormapReset(@colormap)
  WADClose()

  ; Valid no-sky WAD with absent selected episode texture: lazy skip succeeds.
  Check(Bool(RenderSkyHash(WallTexFixturePath(fileNoSky), "E1M1", *Projection, @hashA2, @composed)),
        "indoor WAD without SKY1 still renders in sky mode")
  Check(Bool(composed = 0), "absent sky texture not composed without visible bands")
  If *canary <> 0
    FreeMemory(*canary)
  EndIf
EndProcedure

; ---------------------------------------------------------------------------
; Main
; ---------------------------------------------------------------------------

OpenConsole()
PrintN("DoomPB M4-02 synthetic sky integration (SI01-SI03)")
Define projection.Projection
Check(Bool(ProjectionInitClassic(@projection)), "canonical 320x200 projection initialized")
TestSI01(@projection)
TestSI02(@projection)
TestSI03(@projection)
ProjectionReset(@projection)
PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
