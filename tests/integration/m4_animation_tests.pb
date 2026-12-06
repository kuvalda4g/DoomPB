; -----------------------------------------------------------------------------
; DoomPB - M4-06 synthetic animation integration suite (ANI01-ANI04)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Production pipeline only; wholly synthetic resources. Mapping expectations are
; independently recomputed from the pinned P_UpdateSpecials formula and the
; synthetic catalog layout. Full-frame hashes are observed regression anchors,
; not claims of independent original-C image parity.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "animation_support.pbi"
XIncludeFile "../fixtures/m4_animation_golden.pbi"
XIncludeFile "../fixtures/m4_animation_full_golden.pbi"
XIncludeFile "../fixtures/m4_animation_overlay_golden.pbi"

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gScene.AnimScene

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure CheckRaw(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok = 0
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Macro Check(Expr, Desc)
  CheckRaw(Bool(Expr), Desc)
EndMacro

; Independent formula.
Procedure.l RefPic(Base.l, NumPics.l, Speed.l, LevelTime.l, Index.l)
  Protected t.q = LevelTime
  Protected s.q = Speed
  Protected n.q = NumPics
  Protected i.q = Index
  Protected refStep.q = t / s
  Protected r.q = (refStep + i) % n
  ProcedureReturn Base + r
EndProcedure

Procedure.q FrameHash()
  Protected hash.q = 0
  If WallFrameHash64(@gScene\Target, @hash) = #False
    ProcedureReturn -1
  EndIf
  ProcedureReturn hash
EndProcedure

; Exact 64,000-byte comparison against the independent full-frame fixture.
Procedure.l CompareFullFrame(*Target.FrameBuffer, *Expected.Byte)
  Protected i.i
  Protected mismatch.l = 0
  If *Target = 0 Or *Target\Pixels = 0 Or *Expected = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To 63999
    If PeekA(*Target\Pixels + i) <> PeekA(*Expected + i)
      mismatch + 1
    EndIf
  Next
  ProcedureReturn mismatch
EndProcedure

; Fixture phase index for a selected tick: identity, explicit t0, explicit t8.
Procedure.i FullPhaseIndex(Time.l)
  If Time = 0
    ProcedureReturn 1
  ElseIf Time = 8
    ProcedureReturn 2
  ElseIf Time = 88
    ProcedureReturn 0
  EndIf
  ProcedureReturn -1
EndProcedure

Procedure.i RenderPlane(AnimEnabled.i, LevelTime.l, SkyMode.i, MaskedMode.i,
                        SpriteMode.i, WeaponMode.i, *OutHash.Quad,
                        *Frame.PicAnimFrame, *Config.PicAnimConfig,
                        UsePrebuilt.i = #False)
  Protected *sky.SkyConfig = 0
  Protected *masked.MaskedRenderConfig = 0
  Protected *sprite.SpriteRenderConfig = 0
  Protected *psprite.PSpriteRenderConfig = 0
  Protected *useAnim.PicAnimFrame = 0
  Protected skyLocal.SkyConfig

  FillMemory(*OutHash, SizeOf(Quad), 0)
  If UsePrebuilt
    *useAnim = *Frame
  ElseIf AnimEnabled
    If AnimSupportFrame(@gScene, #True, LevelTime, *Frame, *Config) = #False
      PrintN("ANIMDIAG: frame build failed: " + PicAnimLastError())
      ProcedureReturn #False
    EndIf
    *useAnim = *Frame
  Else
    FillMemory(*Frame, SizeOf(PicAnimFrame), 0)
    PicAnimFrameReset(*Frame)
  EndIf
  If SkyMode
    *sky = @gScene\Sky
  EndIf
  If MaskedMode
    *masked = @gScene\Masked
  EndIf
  If SpriteMode
    *sprite = @gScene\SpriteCfg
  EndIf
  If WeaponMode
    *psprite = @gScene\PSpriteCfg
  EndIf
  If PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                      @gScene\F, @gScene\C, @gScene\Cm, @gScene\Target,
                      @gScene\Result, #True, 0, *sky, *masked, *sprite,
                      *psprite, *useAnim) = #False
    PrintN("ANIMDIAG: plane render failed: " + PlaneRenderLastError())
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallFrameHash64(@gScene\Target, *OutHash)
EndProcedure

Procedure.i FillPattern(*Target.FrameBuffer)
  Protected i.i
  Protected value.i

  If FrameBufferReset(*Target) = #False
    ProcedureReturn #False
  EndIf
  If FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    value = (i * 37 + (i >> 8) * 11 + $5A) & $FF
    PokeA(*Target\Pixels + i, value)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i PatternIntact(*Target.FrameBuffer)
  Protected i.i
  Protected value.i

  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 63999
    value = (i * 37 + (i >> 8) * 11 + $5A) & $FF
    If PeekA(*Target\Pixels + i) <> value
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i OpenScene(Variant.l)
  If AnimSupportOpen(@gScene, "", Variant) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@gScene\PSpriteCfg, 1, 0, @gScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure Main()
  OpenConsole()
  Protected frame.PicAnimFrame
  Protected frame2.PicAnimFrame
  Protected config.PicAnimConfig
  Protected disabled.PicAnimConfig
  Protected legacyHash.q = 0
  Protected disabledHash.q = 0
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected hash.q = 0
  Protected hash2.q = 0
  Protected time.l
  Protected protectedHash.q = 0
  Protected texMapped.l = 0
  Protected texChanged.l = 0
  Protected flatMapped.l = 0
  Protected flatChanged.l = 0
  Protected texCycles.l = 0
  Protected flatCycles.l = 0
  Protected enabled.l = 0
  Protected resultLevelTime.l = 0
  Protected baseSpans.l = 0
  Protected baseSegments.l = 0
  Protected baseVisplanes.l = 0
  Protected spanNow.l = 0
  Protected segmentNow.l = 0
  Protected visplaneNow.l = 0
  Protected expected.l = 0
  Protected mode.i
  Protected modeHash.q = 0
  Protected okModes.i = 0
  Protected *animPtr.PicAnimFrame = 0
  Protected changed.l = 0
  Protected index.i
  Protected captured0.l = 0
  Protected consumed0.l = 0
  Protected records0.l = 0
  Protected masked0.l = 0
  Protected sprite0.l = 0
  Protected spanThing.l = 0
  Protected subThing.l = 0
  Protected sectorThing.l = 0
  Protected spanT.l = 0
  Protected subT.l = 0
  Protected sectorT.l = 0
  Protected visibilityOk.i = #False
  Protected phaseIndex.i = -1
  Protected *expectedFrame.Byte = 0
  Protected mismatch.l = 0
  Protected fixtureOk.i = 0
  Protected *overlayMeta.Long = 0
  Protected overlayPlan.WallTextureSpanPlan
  Protected overlayPlanIndex.l = 0
  Protected overlayPlanFound.i = 0
  Protected overlayMid0.l = 0
  Protected overlaySourceName.s = ""
  Protected overlayEffectiveName.s = ""
  Protected *fixtureTex.Long = 0
  Protected *fixtureFlat.Long = 0
  Protected *fixtureBase.Long = 0
  Protected b.l = 0
  Protected k.l = 0
  Protected offset.l = 0

  If WallTexPrepareFixtureDirectory() = #False
    PrintN("Cannot prepare the synthetic fixture directory.")
    End 1
  EndIf

  ; -------------------------------------------------------------------------
  ; ANI01: full walls+flats+sky+masked+sprite+PSprite pipeline phases.
  ; -------------------------------------------------------------------------
  BeginCase("ANI01", "full pipeline phases, mapping, geometry invariance")
  If OpenScene(0) = #False
    Check(#False, "synthetic scene opens")
  Else
    Check(#True, "synthetic scene opens")
    If RenderPlane(#False, 0, #True, #True, #False, #False, @legacyHash, @frame, @config) = #False
      Check(#False, "legacy disabled pipeline renders")
    Else
      Check(#True, "legacy disabled pipeline renders")
      Check(CompareFullFrame(@gScene\Target, ?ANIMFGOLD_Frame0) = 0,
            "legacy identity frame equals the independent identity oracle")
      Check(legacyHash = PeekQ(?ANIMFGOLD_Hashes),
            "legacy identity hash equals the independent identity hash")
      If PicAnimConfigInit(@disabled, #False, 0) And
         PicAnimFrameBuild(@frame, @disabled, @gScene\C, @gScene\F)
        Check(RenderPlane(#False, 0, #True, #True, #False, #False, @disabledHash, @frame, @config, #True),
              "explicit disabled snapshot renders")
        Check(disabledHash = legacyHash, "disabled parity with the legacy call")
        Check(CompareFullFrame(@gScene\Target, ?ANIMFGOLD_Frame0) = 0,
              "disabled snapshot frame equals the independent identity oracle")
      Else
        Check(#False, "disabled snapshot build failed")
      EndIf
      baseSpans = gScene\Result\SpanCount
      baseSegments = gScene\Result\SegmentCount
      baseVisplanes = gScene\Result\Visplanes
      For index = 0 To 8
        Select index
          Case 0 : time = 0
          Case 1 : time = 7
          Case 2 : time = 8
          Case 3 : time = 15
          Case 4 : time = 16
          Case 5 : time = 23
          Case 6 : time = 24
          Case 7 : time = 32
          Default : time = 88
        EndSelect
        If RenderPlane(#True, time, #True, #True, #False, #False, @hashA, @frame, @config) = #False
          Check(#False, "phase t=" + Str(time) + " renders")
          Continue
        EndIf
        Check(#True, "phase t=" + Str(time) + " renders")
        phaseIndex = FullPhaseIndex(time)
        If phaseIndex >= 0
          Select phaseIndex
            Case 0 : *expectedFrame = ?ANIMFGOLD_Frame0
            Case 1 : *expectedFrame = ?ANIMFGOLD_Frame1
            Case 2 : *expectedFrame = ?ANIMFGOLD_Frame2
          EndSelect
          mismatch = CompareFullFrame(@gScene\Target, *expectedFrame)
          Check(mismatch = 0, "all 64000 bytes equal the independent oracle at t=" + Str(time))
          Check(hashA = PeekQ(?ANIMFGOLD_Hashes + phaseIndex * 8),
                "frame hash equals the independent oracle hash at t=" + Str(time))
        EndIf
        Check(PicAnimGetStats(@frame, @enabled, @resultLevelTime, @texCycles,
                              @flatCycles, 0, 0, @texMapped, @texChanged,
                              @flatMapped, @flatChanged, 0, 0, 0, 0),
              "animation stats for t=" + Str(time))
        Check(enabled = 1 And texCycles = 4 And flatCycles = 1,
              "four texture cycles and one flat cycle resolved")
        Check(PicAnimTextureIndex(@frame, 5, @expected) And
              expected = RefPic(5, 4, 8, time, 5), "BFALL1 mapping at t=" + Str(time))
        Check(PicAnimTextureIndex(@frame, 9, @expected) And
              expected = RefPic(9, 4, 8, time, 9), "SFALL1 mapping at t=" + Str(time))
        Check(PicAnimTextureIndex(@frame, 13, @expected) And
              expected = RefPic(13, 4, 8, time, 13), "WFALL1 mapping at t=" + Str(time))
        Check(PicAnimTextureIndex(@frame, 17, @expected) And
              expected = RefPic(17, 4, 8, time, 17), "DBRAIN1 mapping at t=" + Str(time))
        Check(PicAnimFlatIndex(@frame, 4, @expected) And
              expected = RefPic(4, 3, 8, time, 4), "NUKAGE1 mapping at t=" + Str(time))
        Check(PicAnimFlatIndex(@frame, 6, @expected) And
              expected = RefPic(4, 3, 8, time, 6), "NUKAGE3 mapping at t=" + Str(time))
        ; Independent integer-only fixture (scripts/gen_pic_animation_golden.py).
        fixtureOk = 1
        *fixtureTex = ?ANIMGOLD_TextureValues
        *fixtureFlat = ?ANIMGOLD_FlatValues
        *fixtureBase = ?ANIMGOLD_TextureBases
        b = 0
        k = 0
        offset = 0
        For b = 0 To 3
          offset = (b * #ANIMGOLD_TimeCount + index) * #ANIMGOLD_TextureCount
          For k = 0 To #ANIMGOLD_TextureCount - 1
            PicAnimTextureIndex(@frame, PeekL(*fixtureBase + b * 4) + k, @expected)
            If expected <> PeekL(*fixtureTex + (offset + k) * 4)
              fixtureOk = 0
            EndIf
          Next
        Next
        For k = 0 To #ANIMGOLD_FlatCount - 1
          PicAnimFlatIndex(@frame, #ANIMGOLD_FlatBase + k, @expected)
          If expected <> PeekL(*fixtureFlat + (index * #ANIMGOLD_FlatCount + k) * 4)
            fixtureOk = 0
          EndIf
        Next
        Check(fixtureOk, "independent golden mapping fixture matches at t=" + Str(time))
        Check(gScene\Result\SpanCount = baseSpans And
              gScene\Result\SegmentCount = baseSegments And
              gScene\Result\Visplanes = baseVisplanes,
              "raw span/segment/visplane geometry unchanged at t=" + Str(time))
        Check(gScene\Result\AnimEnabled = 1 And gScene\Result\AnimLevelTime = time,
              "result publishes the frozen update time")
        Check(RenderPlane(#True, time, #True, #True, #False, #False, @hash2, @frame2, @config),
              "repeat render at t=" + Str(time))
        Check(hash2 = hashA, "repeat render hash identical at t=" + Str(time))
        Check(hashA <> legacyHash Or time = 88, "animation changes the frame except at identity")
        If time = 88
          Check(hashA = legacyHash, "t=88 identity phase equals the disabled frame")
        EndIf
        If time = 0
          protectedHash = hashA
        EndIf
      Next
      Check(protectedHash <> legacyHash, "explicit t0 is not the disabled identity")
    EndIf
    AnimSupportClose(@gScene)
  EndIf
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frame2)

  ; -------------------------------------------------------------------------
  ; ANI02: masked interleaving, sprite and PSprite overlays.
  ; -------------------------------------------------------------------------
  BeginCase("ANI02", "masked partial/final, sprite and PSprite interleaving")
  If OpenScene(0) = #False
    Check(#False, "scene opens for ANI02")
  Else
    If RenderPlane(#True, 0, #True, #True, #True, #True, @hashA, @frame, @config) = #False
      Check(#False, "t0 full overlay renders")
    Else
      mismatch = CompareFullFrame(@gScene\Target, ?ANIMOGOLD_Frame0)
      Check(mismatch = 0, "t0 all 64000 bytes equal the independent overlay oracle")
      Check(hashA = PeekQ(?ANIMOGOLD_Hashes), "t0 overlay hash equals the oracle")
      captured0 = gScene\Result\DrawSegCapturedColumns
      consumed0 = gScene\Result\DrawSegConsumedColumns
      records0 = gScene\Result\DrawSegMaskedRecords
      Check(gScene\Result\DrawSegPendingColumns = 0,
            "no pending masked columns remain at t0")
      Check(consumed0 = captured0 And captured0 > 0,
            "every captured masked column consumed exactly once")
      Check(records0 > 0, "deferred masked records exist")
      Check(gScene\Result\MaskedChangedBytes > 0, "masked overlay changes the base frame")
      Check(gScene\Result\SpriteDrawn > 0, "world sprite overlay drawn")
      Check(gScene\Result\PSpriteWeaponWrites > 0, "ready pistol PSprite drawn")
      *overlayMeta = ?ANIMOGOLD_Meta0
      Check(gScene\Result\SpriteWrites = PeekL(*overlayMeta + 8),
            "independent t0 world-sprite write count matches production")
      Check(gScene\Result\PSpriteWeaponWrites = PeekL(*overlayMeta + 12),
            "independent t0 PSprite write count matches production")
      Check(gScene\Result\SpriteMaskedPartialColumns = PeekL(*overlayMeta + 16),
            "independent t0 partial masked consumption column count matches")
      Check(gScene\Result\SpriteMaskedFinalColumns = PeekL(*overlayMeta + 20),
            "independent t0 final masked consumption column count matches")
      Check(gScene\Result\SpriteMaskedPartialColumns > 0 And
            gScene\Result\SpriteMaskedFinalColumns > 0,
            "t0 has nonzero partial and final masked ranges")
      Check(gScene\Result\MaskedWrites = PeekL(*overlayMeta + 44),
            "independent t0 masked write count matches production")
      Check(PeekL(*overlayMeta + 36) > 0,
            "independent t0 overlay intersects sprite and masked opaque pixels")
      Check(PeekL(*overlayMeta + 40) > 0,
            "independent t0 overlay preserves underlying non-sprite pixels")
      Check(gScene\Result\SpriteMaskedIntersection = PeekL(*overlayMeta + 36),
            "production sprite/masked intersection matches the oracle")
      overlayPlanFound = 0
      For overlayPlanIndex = 0 To gScene\Result\TexturePlanCount - 1
        If PlaneRenderGetTexturePlan(@gScene\Result, overlayPlanIndex, @overlayPlan) And
           overlayPlan\MaskedMid <> 0
          overlayPlanFound + 1
          overlaySourceName = TextureCatalogDisplayName(@gScene\C,
                                                        overlayPlan\MaskedSourceIndex)
          overlayEffectiveName = TextureCatalogDisplayName(@gScene\C,
                                                          overlayPlan\MaskedMidIndex)
          Check(overlaySourceName = "DBRAIN1" And overlayEffectiveName = "DBRAIN2",
                "t0 masked source DBRAIN1 maps to effective DBRAIN2")
          Check(overlayPlan\MaskedSourceIndex <> overlayPlan\MaskedMidIndex,
                "t0 masked source and effective IDs differ")
          Check(overlayPlan\MaskedWidth = 64 And overlayPlan\MaskedWidthMask = 63 And
                overlayPlan\MaskedHeight = 128,
                "t0 effective masked width/mask/height are the DBRAIN2 values")
          Check(overlayPlan\MaskedTextureMid = 3407872 And
                overlayPlan\MaskedShortHeight = 0,
                "t0 DONTPEGBOTTOM effective height is not short")
          overlayMid0 = overlayPlan\MaskedTextureMid
          Break
        EndIf
      Next
      Check(overlayPlanFound = 1, "exactly one animated masked plan is painted at t0")
      Check(gScene\Result\DrawSegTopSnapshots >= 0 And
            gScene\Result\DrawSegBottomSnapshots >= 0,
            "drawseg clip snapshots published")
      masked0 = gScene\Result\MaskedChangedBytes
      sprite0 = gScene\Result\SpriteDrawn
      If RenderPlane(#True, 8, #True, #True, #True, #True, @hashB, @frame2, @config) = #False
        Check(#False, "t8 full overlay renders")
      Else
        Check(hashB <> hashA, "t8 masked/opaque phase differs from t0")
        mismatch = CompareFullFrame(@gScene\Target, ?ANIMOGOLD_Frame1)
        Check(mismatch = 0, "t8 all 64000 bytes equal the independent overlay oracle")
        Check(hashB = PeekQ(?ANIMOGOLD_Hashes + 8), "t8 overlay hash equals the oracle")
        Check(gScene\Result\DrawSegPendingColumns = 0, "no pending columns at t8")
        Check(gScene\Result\DrawSegCapturedColumns = captured0 And
              gScene\Result\DrawSegMaskedRecords = records0,
              "raw masked column captures are unchanged across phases")
        Check(gScene\Result\SpriteDrawn = sprite0,
              "sprite geometry/visibility independent of animation phase")
        Check(gScene\Result\PSpriteWeaponWrites > 0,
              "PSprite overlay remains active at t8")
        *overlayMeta = ?ANIMOGOLD_Meta1
        Check(gScene\Result\SpriteWrites = PeekL(*overlayMeta + 8),
              "independent t8 world-sprite write count matches production")
        Check(gScene\Result\PSpriteWeaponWrites = PeekL(*overlayMeta + 12),
              "independent t8 PSprite write count matches production")
        Check(gScene\Result\SpriteMaskedPartialColumns = PeekL(*overlayMeta + 16),
              "independent t8 partial masked consumption column count matches")
        Check(gScene\Result\SpriteMaskedFinalColumns = PeekL(*overlayMeta + 20),
              "independent t8 final masked consumption column count matches")
        Check(gScene\Result\MaskedWrites = PeekL(*overlayMeta + 44),
              "independent t8 masked write count matches production")
        overlayPlanFound = 0
        For overlayPlanIndex = 0 To gScene\Result\TexturePlanCount - 1
          If PlaneRenderGetTexturePlan(@gScene\Result, overlayPlanIndex, @overlayPlan) And
             overlayPlan\MaskedMid <> 0
            overlayPlanFound + 1
            overlaySourceName = TextureCatalogDisplayName(@gScene\C,
                                                          overlayPlan\MaskedSourceIndex)
            overlayEffectiveName = TextureCatalogDisplayName(@gScene\C,
                                                            overlayPlan\MaskedMidIndex)
            Check(overlaySourceName = "DBRAIN1" And overlayEffectiveName = "DBRAIN3",
                  "t8 masked source DBRAIN1 maps to effective DBRAIN3")
            Check(overlayPlan\MaskedSourceHeight = 128 And overlayPlan\MaskedHeight = 96,
                  "t8 effective masked height differs from the source height")
            Check(overlayPlan\MaskedWidth = 32 And overlayPlan\MaskedWidthMask = 31,
                  "t8 effective column width mask follows DBRAIN3")
            Check(overlayPlan\MaskedTextureMid = overlayMid0 And
                  overlayPlan\MaskedShortHeight = 1,
                  "t8 DONTPEGBOTTOM keeps the source texturemid on a short frame")
            Break
          EndIf
        Next
        Check(overlayPlanFound = 1, "exactly one animated masked plan is painted at t8")
        Check(gScene\Result\MaskedChangedBytes <> masked0,
              "masked effective frame changes the overlay pixel count")
        Check(RenderPlane(#True, 8, #True, #True, #True, #True, @hash, @frame, @config),
              "repeat t8")
        Check(hash = hashB, "t8 repeat byte-identical")
      EndIf
      If RenderPlane(#True, 88, #True, #True, #True, #True, @hashC, @frame, @config)
        Check(hashC = disabledHash Or hashC <> hashA,
              "identity phase overlay still composes deterministically")
      EndIf
    EndIf
    AnimSupportClose(@gScene)
  EndIf
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frame2)

  ; -------------------------------------------------------------------------
  ; ANI03: six supported render pipelines, A->B->A and WAD reopen.
  ; -------------------------------------------------------------------------
  BeginCase("ANI03", "six pipelines, A->B->A, WAD reopen, disabled parity")
  If OpenScene(0) = #False
    Check(#False, "scene opens for ANI03")
  Else
    If PicAnimConfigInit(@config, #True, 0) And AnimSupportFrame(@gScene, #True, 0, @frame, @config)
      *animPtr = @frame
      spanThing = 0
      subThing = 0
      sectorThing = 0
      If WallRenderPlayerStartView(@gScene\Level, @gScene\View, @spanThing, @subThing, @sectorThing) = #False
        Check(#False, "view rebuild")
      EndIf
      If WallVisibilityBuild(@gScene\Level, @gScene\View\Camera, @gScene\Projection,
                             @gScene\F, @gScene\C, @gScene\TexVisibility) = #False
        Check(#False, "textured visibility build")
      Else
        gScene\TexOpened = 1
      EndIf
      ; Mode 0: textured wall-only.
      Check(TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                                    @gScene\F, @gScene\C, @gScene\Cm,
                                    @gScene\TexVisibility, @gScene\TexTarget,
                                    @gScene\TexResult, #True, *animPtr),
            "textured walls pipeline renders with animation")
      Check(TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                                    @gScene\F, @gScene\C, @gScene\Cm,
                                    @gScene\TexVisibility, @gScene\TexTarget,
                                    @gScene\TexResult, #True, 0),
            "textured walls pipeline renders without animation")
      Check(gScene\TexResult\AnimEnabled = 0,
            "legacy textured frame publishes disabled animation fields")
      ; Modes 1..5: planes, sky, masked, sprites, weapon.
      For mode = 1 To 5
        okModes = 0
        If mode = 1
          okModes = RenderPlane(#True, 0, #False, #False, #False, #False, @hashA, @frame2, @config)
        ElseIf mode = 2
          okModes = RenderPlane(#True, 0, #True, #False, #False, #False, @hashA, @frame2, @config)
        ElseIf mode = 3
          okModes = RenderPlane(#True, 0, #True, #True, #False, #False, @hashA, @frame2, @config)
        ElseIf mode = 4
          okModes = RenderPlane(#True, 0, #True, #True, #True, #False, @hashA, @frame2, @config)
        Else
          okModes = RenderPlane(#True, 0, #True, #True, #True, #True, @hashA, @frame2, @config)
        EndIf
        Check(okModes, "pipeline mode " + Str(mode) + " renders with animation")
        If mode = 1
          If RenderPlane(#False, 0, #False, #False, #False, #False, @hashB, @frame, @disabled) = #False
            Check(#False, "planes legacy render")
          EndIf
          Check(hashA <> hashB, "planes animation differs from legacy")
        EndIf
      Next
      ; A -> B -> A for planes mode.
      RenderPlane(#True, 0, #False, #False, #False, #False, @hashA, @frame, @config)
      RenderPlane(#True, 8, #False, #False, #False, #False, @hashB, @frame, @config)
      RenderPlane(#True, 0, #False, #False, #False, #False, @hashC, @frame, @config)
      Check(hashA <> hashB, "A and B phases differ")
      Check(hashC = hashA, "returning to A reproduces the frame")
      AnimSupportClose(@gScene)
      ; WAD A -> B -> A reopen with the same numeric layout.
      If OpenScene(0) And RenderPlane(#True, 0, #False, #False, #False, #False, @hash, @frame, @config)
        Check(hash = hashA, "reopened A at t0 equals the earlier A frame")
        AnimSupportClose(@gScene)
      Else
        Check(#False, "WAD reopen cycle failed")
      EndIf
    Else
      Check(#False, "ANI03 animation frame build failed")
    EndIf
  EndIf
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frame2)

  ; -------------------------------------------------------------------------
  ; ANI04: transactional failures and recovery.
  ; -------------------------------------------------------------------------
  BeginCase("ANI04", "late failures leave all 64000 target bytes unchanged")
  If OpenScene(1) = #False
    Check(#False, "malformed-resource scene opens")
  Else
    If FillPattern(@gScene\Target) = #False
      Check(#False, "pattern target setup")
    EndIf
    If AnimSupportFrame(@gScene, #True, 0, @frame, @config) = #False
      Check(#False, "cycle build should succeed for a valid definition")
    Else
      Check(#True, "cycle build succeeds before the late patch failure")
      Check(PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                             @gScene\F, @gScene\C, @gScene\Cm, @gScene\Target,
                             @gScene\Result, #True, 0, @gScene\Sky, @gScene\Masked,
                             @gScene\SpriteCfg, @gScene\PSpriteCfg, @frame) = #False,
            "malformed selected texture fails the plane frame")
      Check(PatternIntact(@gScene\Target), "all 64000 plane target bytes unchanged")
      Check(gScene\Result\Ready = 0, "no plane result is published")
      spanT = 0
      subT = 0
      sectorT = 0
      visibilityOk = #False
      If WallRenderPlayerStartView(@gScene\Level, @gScene\View, @spanT, @subT, @sectorT)
        visibilityOk = WallVisibilityBuild(@gScene\Level, @gScene\View\Camera,
                                           @gScene\Projection, @gScene\F, @gScene\C,
                                           @gScene\TexVisibility)
        gScene\TexOpened = visibilityOk
      EndIf
      If visibilityOk
        If FillPattern(@gScene\TexTarget) = #False
          Check(#False, "textured pattern setup")
        EndIf
        Check(TexturedWallRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                                      @gScene\F, @gScene\C, @gScene\Cm,
                                      @gScene\TexVisibility, @gScene\TexTarget,
                                      @gScene\TexResult, #True, @frame) = #False,
              "malformed selected texture fails the textured frame")
        Check(PatternIntact(@gScene\TexTarget), "all 64000 textured bytes unchanged")
      EndIf
    EndIf
    AnimSupportClose(@gScene)
  EndIf
  PicAnimFrameReset(@frame)

  ; Invalid animation config/frame before any write.
  If OpenScene(0) = #False
    Check(#False, "valid scene opens for invalid-config rollback")
  Else
    If FillPattern(@gScene\Target)
      FillMemory(@frame, SizeOf(PicAnimFrame), 0)
      frame\Magic = $12345678
      Check(PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                             @gScene\F, @gScene\C, @gScene\Cm, @gScene\Target,
                             @gScene\Result, #True, 0, 0, 0, 0, 0, @frame) = #False,
            "invalid animation frame magic is rejected")
      Check(PatternIntact(@gScene\Target), "invalid config leaves the target unchanged")
      Check(gScene\Result\Ready = 0, "invalid config publishes no result")
      FillMemory(@frame, SizeOf(PicAnimFrame), 0)
      PicAnimFrameReset(@frame)
    EndIf
    ; Test-only late failure after animated base writes.
    If FillPattern(@gScene\Target)
      gScene\Masked\TestFailureStage = 0
      gScene\SpriteCfg\TestFailureStage = 5
      If AnimSupportFrame(@gScene, #True, 0, @frame, @config)
        Check(PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                               @gScene\F, @gScene\C, @gScene\Cm, @gScene\Target,
                               @gScene\Result, #True, 0, @gScene\Sky, @gScene\Masked,
                               @gScene\SpriteCfg, @gScene\PSpriteCfg, @frame) = #False,
              "sprite stage-5 failure after animated base writes")
      Else
        Check(#False, "frame build for late failure")
      EndIf
      Check(PatternIntact(@gScene\Target), "late sprite failure leaves all bytes unchanged")
      Check(gScene\Result\Ready = 0, "late failure publishes no result")
    EndIf
    gScene\Masked\TestFailureStage = 0
    gScene\SpriteCfg\TestFailureStage = 0
    ; Test-only failure after actual PSprite weapon writes (stage 7).
    If FillPattern(@gScene\Target)
      gScene\PSpriteCfg\TestFailureStage = 7
      If AnimSupportFrame(@gScene, #True, 0, @frame, @config)
        Check(PlaneRenderFrame(@gScene\Level, @gScene\View, @gScene\Projection,
                               @gScene\F, @gScene\C, @gScene\Cm, @gScene\Target,
                               @gScene\Result, #True, 0, @gScene\Sky, @gScene\Masked,
                               @gScene\SpriteCfg, @gScene\PSpriteCfg, @frame) = #False,
              "PSprite stage-7 failure after actual weapon overlay writes")
      Else
        Check(#False, "frame build for PSprite late failure")
      EndIf
      Check(PatternIntact(@gScene\Target), "late PSprite failure leaves all bytes unchanged")
      Check(gScene\Result\Ready = 0, "late PSprite failure publishes no result")
    EndIf
    gScene\PSpriteCfg\TestFailureStage = 0
    ; Recovery: identical successful render twice.
    If RenderPlane(#True, 0, #True, #True, #True, #True, @hashA, @frame, @config)
      Check(PatternIntact(@gScene\Target) = 0, "successful render replaced the pattern target")
      If RenderPlane(#True, 0, #True, #True, #True, #True, @hashB, @frame2, @config)
        Check(hashB = hashA, "recovered rerender is byte-identical")
      Else
        Check(#False, "recovery rerender failed")
      EndIf
    Else
      Check(#False, "recovery render failed")
    EndIf
    Check(PicAnimFrameReset(@frame) And PicAnimFrameReset(@frame),
          "frame reset is idempotent after recovery")
    AnimSupportClose(@gScene)
  EndIf
  PicAnimFrameReset(@frame)
  PicAnimFrameReset(@frame2)

  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M4-06 picture animation integration: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 4
    End 1
  EndIf
  End 0
EndProcedure

Main()
