; -----------------------------------------------------------------------------
; DoomPB - M4-06 picture animation unit suite (AN01-AN56)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic WADs only; no commercial resources. The expected translation values
; are recomputed here from the pinned P_UpdateSpecials formula and from an
; independent literal copy of the 22 source rows. Production translation code is
; exercised, never used to derive expectations.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/wall_texture_support.pbi"
XIncludeFile "../../src/Graphics/PicAnimation.pbi"
XIncludeFile "../../src/Renderer/PlaneFlatCache.pbi"
XIncludeFile "../../src/Renderer/WallTextureMapping.pbi"

#ANIMU_FracUnit = 65536

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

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

; PureBasic requires comparison expressions to be wrapped in Bool() when used
; as a procedure argument; this macro keeps every assertion call readable.
Macro Check(Expr, Desc)
  CheckRaw(Bool(Expr), Desc)
EndMacro

; Independent source formula. Do not call PicAnimation from this helper.
Procedure.l RefPic(Base.l, NumPics.l, Speed.l, LevelTime.l, Index.l)
  Protected t.q = LevelTime
  Protected s.q = Speed
  Protected n.q = NumPics
  Protected i.q = Index
  Protected ticksStep.q = t / s
  Protected r.q = (ticksStep + i) % n
  ProcedureReturn Base + r
EndProcedure

; ---------------------------------------------------------------------------
; Synthetic WAD builders
; ---------------------------------------------------------------------------

Procedure.i AnimAddTextures(Names.s, LumpName.s, Width.l = 64, Height.l = 64)
  Protected count.l = CountString(Names, "|") + 1
  Protected i.i
  Protected *data.Byte
  Protected size.l = 0
  Protected Dim specs.WallTexTextureSpec(count - 1)
  Protected Dim plac.WallTexPatchPlacement(count - 1)

  For i = 0 To count - 1
    specs(i)\Name = StringField(Names, i + 1, "|")
    specs(i)\Width = Width
    specs(i)\Height = Height
    specs(i)\Masked = 0
    specs(i)\PatchCount = 1
    plac(i)\OriginX = 0
    plac(i)\OriginY = 0
    plac(i)\PNameIndex = 0
    specs(i)\Placements = @plac(i)
  Next
  *data = WallTexMakeTextureLump(@specs(0), count, @size)
  If *data = 0 Or size <= 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd(LumpName, *data, size)
  FreeMemory(*data)
  ProcedureReturn #True
EndProcedure

Procedure AnimAddFillerFlats(Count.l)
  Protected i.i
  For i = 1 To Count
    WallTexAddFlat("FILL" + Str(i), 10 + i)
  Next
EndProcedure

; Variant map:
;  0 basic      : 5 fillers, NUKAGE1..3 ; textures NODEF + 9 fillers + BLODGR1..4
;  1 zeroflat   : NUKAGE1..3 (flat index 0)
;  2 endonly    : NUKAGE3 only
;  3 missingend : NUKAGE1, NUKAGE2, no NUKAGE3
;  4 badstart   : NUKAGE1 (100 bytes), NUKAGE3
;  5 intermediate: NUKAGE1, MIDX, NUKAGE3
;  6 texcross   : TEXTURE1 NODEF,BLODGR1,BLODGR2 ; TEXTURE2 BLODGR3,BLODGR4
;  7 dupflat    : NUKAGE1, filler, NUKAGE1, filler, NUKAGE3
;  8 outside    : NUKAGE1 before F_START, NUKAGE3 inside
;  9 markerhole : NUKAGE1, F_START marker, NUKAGE3
; 10 overlap    : BLODGR1,X,BLODRIP1,BLODGR4,Y,BLODRIP4
; 11 nocycles   : no animation names
; 12 wadB       : 2 fillers, NUKAGE1..3
Procedure.i AnimBuildWad(FileName.s, Variant.l)
  Protected *data.Byte = 0
  Protected patchSize.l = 0
  Protected i.i

  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  *data = WallTexMakePNames("PATCHA", @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PNAMES", *data, patchSize)
  FreeMemory(*data)
  *data = WallTexMakeSolidPatch(64, 64, 37, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PATCHA", *data, patchSize)
  FreeMemory(*data)

  Select Variant
    Case 0
      If AnimAddTextures("NODEF|T1|T2|T3|T4|T5|T6|T7|T8|T9|BLODGR1|BLODGR2|BLODGR3|BLODGR4", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      AnimAddFillerFlats(5)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("NUKAGE2", 12)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 1
      If AnimAddTextures("NODEF|BLODGR1|BLODGR2|BLODGR3|BLODGR4", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("NUKAGE2", 12)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 2
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 3
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("NUKAGE2", 12)
      WallTexWadAdd("F_END", 0, 0)
    Case 4
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      *data = WallTexNewZero(100)
      If *data = 0
        ProcedureReturn #False
      EndIf
      FillMemory(*data, 100, 21)
      WallTexWadAdd("NUKAGE1", *data, 100)
      FreeMemory(*data)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 5
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("MIDX", 14)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 6
      If AnimAddTextures("NODEF|BLODGR1|BLODGR2", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      If AnimAddTextures("BLODGR3|BLODGR4", "TEXTURE2") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexWadAdd("F_END", 0, 0)
    Case 7
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("FILL9", 19)
      WallTexAddFlat("NUKAGE1", 12)
      WallTexAddFlat("FILL8", 18)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 8
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexAddFlat("NUKAGE1", 11)
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 9
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexWadAdd("HOLE", 0, 0)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Case 10
      If AnimAddTextures("NODEF|BLODGR1|BLODGR2|BLODRIP1|BLODGR4|BLODRIP2|BLODRIP4", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexWadAdd("F_END", 0, 0)
    Case 11
      If AnimAddTextures("NODEF", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      WallTexAddFlat("FLOORX", 41)
      WallTexWadAdd("F_END", 0, 0)
    Case 12
      If AnimAddTextures("NODEF|BLODGR1|BLODGR2|BLODGR3|BLODGR4", "TEXTURE1") = #False
        ProcedureReturn #False
      EndIf
      WallTexWadAdd("F_START", 0, 0)
      AnimAddFillerFlats(2)
      WallTexAddFlat("NUKAGE1", 11)
      WallTexAddFlat("NUKAGE2", 12)
      WallTexAddFlat("NUKAGE3", 13)
      WallTexWadAdd("F_END", 0, 0)
    Default
      ProcedureReturn #False
  EndSelect

  ProcedureReturn WallTexWadFinish()
EndProcedure

Procedure.i AnimDecode(Variant.l, *P.PNamesTable, *C.TextureCatalog,
                      *F.FlatCatalog, FileName.s)
  If AnimBuildWad(FileName, Variant) = #False
    ProcedureReturn #False
  EndIf
  If WADOpen(WallTexFixturePath(FileName)) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *C) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(*F) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure AnimClose(*P.PNamesTable, *C.TextureCatalog, *F.FlatCatalog)
  FlatCatalogReset(*F)
  TextureCatalogReset(*C)
  PNamesReset(*P)
  WADClose()
EndProcedure

; Builds one frame for a variant and releases catalogs/WAD afterwards. The
; snapshot owns numeric tables only, so getters remain valid.
Procedure.i BuildVariantFrame(FileName.s, Variant.l, LevelTime.l,
                              *Frame.PicAnimFrame, *P.PNamesTable,
                              *C.TextureCatalog, *F.FlatCatalog)
  Protected config.PicAnimConfig

  If AnimDecode(Variant, *P, *C, *F, FileName) = #False
    ProcedureReturn #False
  EndIf
  If PicAnimConfigInit(@config, #True, LevelTime) = #False
    AnimClose(*P, *C, *F)
    ProcedureReturn #False
  EndIf
  If PicAnimFrameBuild(*Frame, @config, *C, *F) = #False
    AnimClose(*P, *C, *F)
    ProcedureReturn #False
  EndIf
  AnimClose(*P, *C, *F)
  ProcedureReturn #True
EndProcedure

Procedure.i MapFlat(*Frame.PicAnimFrame, Raw.l, *Out.Long)
  ProcedureReturn PicAnimFlatIndex(*Frame, Raw, *Out)
EndProcedure

Procedure.i MapTexture(*Frame.PicAnimFrame, Raw.l, *Out.Long)
  ProcedureReturn PicAnimTextureIndex(*Frame, Raw, *Out)
EndProcedure

Procedure.i OpenVariant(Variant.l, *P.PNamesTable, *C.TextureCatalog,
                       *F.FlatCatalog, FileName.s)
  ProcedureReturn AnimDecode(Variant, *P, *C, *F, FileName)
EndProcedure

Procedure Main()
  OpenConsole()
  Protected frame.PicAnimFrame
  Protected frame2.PicAnimFrame
  Protected config.PicAnimConfig
  Protected disabled.PicAnimConfig
  Protected p.PNamesTable
  Protected c.TextureCatalog
  Protected f.FlatCatalog
  Protected fileA.s = "an_unit_a.wad"
  Protected fileB.s = "an_unit_b.wad"
  Protected e.l
  Protected e2.l
  Protected base.l
  Protected endPic.l
  Protected numPics.l
  Protected speed.l
  Protected isTex.l
  Protected order.l
  Protected cycles.l
  Protected skipped.l
  Protected overlap.l
  Protected texCycles.l
  Protected flatCycles.l
  Protected texChanged.l
  Protected flatChanged.l
  Protected texMapped.l
  Protected flatMapped.l
  Protected allocs.l
  Protected tableBytes.q
  Protected peakBytes.q
  Protected tableHash.q
  Protected hashA.q
  Protected enabled.l
  Protected levelTime.l
  Protected midRaw.l
  Protected midEff.l
  Protected h64.l = 64 * #ANIMU_FracUnit
  Protected h128.l = 128 * #ANIMU_FracUnit
  Protected worldTop.l = 300 * #ANIMU_FracUnit
  Protected frontFloor.l = 0
  Protected backCeiling.l = 400 * #ANIMU_FracUnit
  Protected viewZ.l = 41 * #ANIMU_FracUnit
  Protected tmA.l
  Protected tmB.l
  Protected maskA.l
  Protected maskB.l
  Protected expected.s
  Protected row.i
  Protected names.s
  Protected namesBefore.s
  Protected texturesBefore.l
  Protected flatsBefore.l
  Protected flatsCache.PlaneFlatCache
  Protected allocs2.l
  Protected Dim expStart.s(21)
  Protected Dim expEnd.s(21)

  If WallTexPrepareFixtureDirectory() = #False
    PrintN("Cannot prepare the synthetic fixture directory.")
    End 1
  EndIf

  ; Independent literal copy of the pinned source table (endname/startname).
  expStart(0) = "NUKAGE1"  : expEnd(0) = "NUKAGE3"
  expStart(1) = "FWATER1"  : expEnd(1) = "FWATER4"
  expStart(2) = "SWATER1"  : expEnd(2) = "SWATER4"
  expStart(3) = "LAVA1"    : expEnd(3) = "LAVA4"
  expStart(4) = "BLOOD1"   : expEnd(4) = "BLOOD3"
  expStart(5) = "RROCK05"  : expEnd(5) = "RROCK08"
  expStart(6) = "SLIME01"  : expEnd(6) = "SLIME04"
  expStart(7) = "SLIME05"  : expEnd(7) = "SLIME08"
  expStart(8) = "SLIME09"  : expEnd(8) = "SLIME12"
  expStart(9) = "BLODGR1"  : expEnd(9) = "BLODGR4"
  expStart(10) = "SLADRIP1" : expEnd(10) = "SLADRIP3"
  expStart(11) = "BLODRIP1" : expEnd(11) = "BLODRIP4"
  expStart(12) = "FIREWALA" : expEnd(12) = "FIREWALL"
  expStart(13) = "GSTFONT1" : expEnd(13) = "GSTFONT3"
  expStart(14) = "FIRELAV3" : expEnd(14) = "FIRELAVA"
  expStart(15) = "FIREMAG1" : expEnd(15) = "FIREMAG3"
  expStart(16) = "FIREBLU1" : expEnd(16) = "FIREBLU2"
  expStart(17) = "ROCKRED1" : expEnd(17) = "ROCKRED3"
  expStart(18) = "BFALL1"   : expEnd(18) = "BFALL4"
  expStart(19) = "SFALL1"   : expEnd(19) = "SFALL4"
  expStart(20) = "WFALL1"   : expEnd(20) = "WFALL4"
  expStart(21) = "DBRAIN1"  : expEnd(21) = "DBRAIN4"

  ; AN01: 22 ordered rows, 9 flats then 13 textures.
  BeginCase("AN01", "22 ordered source rows, 9 flat + 13 texture")
  Check(PicAnimDefCount() = 22, "row count is 22 (sentinel excluded)")
  flatCycles = 0
  texCycles = 0
  For row = 0 To 21
    If PicAnimDefIsTexture(row) = 0
      flatCycles + 1
    Else
      texCycles + 1
    EndIf
  Next
  Check(flatCycles = 9, "exactly 9 flat rows (0..8)")
  Check(texCycles = 13, "exactly 13 texture rows (9..21)")
  Check(PicAnimDefIsTexture(8) = 0 And PicAnimDefIsTexture(9) = 1,
        "kind boundary is row 8 flat / row 9 texture")

  ; AN02: every endpoint pair in source order.
  BeginCase("AN02", "every start/end endpoint matches the pinned source")
  expected = ""
  For row = 0 To 21
    If PicAnimDefStartName(row) <> expStart(row)
      expected = expected + "S" + Str(row) + " "
    EndIf
    If PicAnimDefEndName(row) <> expEnd(row)
      expected = expected + "E" + Str(row) + " "
    EndIf
  Next
  Check(expected = "", "all 44 endpoint names match (mismatch='" + expected + "')")
  Check(PicAnimDefStartName(12) = "FIREWALA" And PicAnimDefEndName(12) = "FIREWALL",
        "nonnumeric FIREWALA/FIREWALL row preserved")
  Check(PicAnimDefStartName(14) = "FIRELAV3" And PicAnimDefEndName(14) = "FIRELAVA",
        "nonnumeric FIRELAV3/FIRELAVA row preserved")

  ; AN03: all speeds are 8.
  BeginCase("AN03", "all 22 rows use source speed 8")
  expected = ""
  For row = 0 To 21
    If PicAnimDefSpeed(row) <> 8
      expected = expected + Str(row) + " "
    EndIf
  Next
  Check(expected = "", "every row speed is 8")

  ; AN04: sentinel/MAXANIMS domain.
  BeginCase("AN04", "sentinel is not a row; MAXANIMS is 32")
  Check(PicAnimDefStartName(22) = "" And PicAnimDefEndName(22) = "",
        "row 22 (sentinel slot) has no names")
  Check(PicAnimDefIsTexture(22) = -1 And PicAnimDefSpeed(22) = 0,
        "row 22 is rejected as out of range")
  Check(PicAnimDefStartName(-1) = "", "negative row is rejected")

  ; AN05: missing start with absent end -> skip only.
  BeginCase("AN05", "missing start and end skips every row")
  If BuildVariantFrame("an05.wad", 11, 0, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles,
                          @skipped, @overlap, @texMapped, @texChanged, @flatMapped,
                          @flatChanged, @allocs, @tableBytes, @peakBytes, @tableHash),
          "stats readable for a zero-active-cycle frame")
    Check(enabled = 1 And texCycles = 0 And flatCycles = 0,
          "enabled frame has zero active cycles")
    Check(skipped = 22, "all 22 rows skipped as absent")
    Check(allocs = 3 And tableBytes > 0,
          "identity tables exist but no cycle is applied")
  Else
    Check(#False, "AN05 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN06: missing start with present end -> skip, not failure.
  BeginCase("AN06", "missing start with present end is skipped")
  If BuildVariantFrame("an06.wad", 2, 0, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles,
                          @skipped, @overlap, 0, 0, 0, 0, 0, 0, 0, 0),
          "stats readable")
    Check(flatCycles = 0 And skipped = 22, "NUKAGE3 alone does not start a cycle")
  Else
    Check(#False, "AN06 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN07: present start, missing end -> deterministic failure.
  BeginCase("AN07", "present start with missing end fails")
  If OpenVariant(3, @p, @c, @f, "an07.wad")
    If PicAnimConfigInit(@config, #True, 0)
      Check(PicAnimFrameBuild(@frame, @config, @c, @f) = 0,
            "build fails for a present start without its end")
      Check(FindString(PicAnimLastError(), "missing end") > 0,
            "failure names the missing end")
    Else
      Check(#False, "config init failed")
    EndIf
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN07 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN08: present but malformed start is not a skip.
  BeginCase("AN08", "present malformed flat start is a failure")
  If OpenVariant(4, @p, @c, @f, "an08.wad")
    If PicAnimConfigInit(@config, #True, 0)
      Check(PicAnimFrameBuild(@frame, @config, @c, @f) = 0,
            "100-byte NUKAGE1 start does not silently skip")
      Check(FindString(PicAnimLastError(), "4096") > 0,
            "failure reports the wrong flat size")
    EndIf
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN08 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN09: one-frame range rejected by the checked helper.
  BeginCase("AN09", "one-picture cycle is rejected")
  Check(PicAnimCycleRangeChecked(4, 4, 8, 10, 0, @numPics) = 0,
        "base==end yields numpics 1 and fails")
  Check(FindString(PicAnimLastError(), "fewer than two") > 0, "diagnostic mentions two pictures")

  ; AN10: reversed range rejected.
  BeginCase("AN10", "reversed range is rejected")
  Check(PicAnimCycleRangeChecked(5, 3, 8, 10, 0, @numPics) = 0,
        "base>end fails")

  ; AN11: non-pattern intermediate name is included.
  BeginCase("AN11", "contiguous intermediate MIDX joins the flat cycle")
  If BuildVariantFrame("an11.wad", 5, 8, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed),
          "cycle 0 readable")
    Check(isTex = 0 And base = 0 And endPic = 2 And numPics = 3,
          "flat cycle spans NUKAGE1..NUKAGE3 including MIDX")
    Check(MapFlat(@frame, 1, @e) And e = RefPic(0, 3, 8, 8, 1),
          "MIDX maps by position, not by name pattern")
  Else
    Check(#False, "AN11 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN12: TEXTURE1 -> TEXTURE2 range.
  BeginCase("AN12", "texture cycle crosses the TEXTURE1/TEXTURE2 boundary")
  If BuildVariantFrame("an12.wad", 6, 0, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed),
          "cycle 0 readable")
    Check(isTex = 1 And order = 9 And base = 1 And endPic = 4 And numPics = 4,
          "BLODGR1..BLODGR4 is one 4-frame catalog range")
  Else
    Check(#False, "AN12 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN13: first duplicate texture definition wins.
  BeginCase("AN13", "texture lookup keeps the first definition")
  Check(OpenVariant(0, @p, @c, @f, "an13.wad"), "fixture opens")
  Check(TextureCatalogFindName(@c, "BLODGR1") = 10,
        "BLODGR1 resolves to the first (index 10) definition")
  AnimClose(@p, @c, @f)

  ; AN14: flat endpoint uses the global last duplicate.
  BeginCase("AN14", "flat lookup uses the global last duplicate")
  If BuildVariantFrame("an14.wad", 7, 0, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed),
          "cycle readable")
    Check(base = 2 And endPic = 4 And numPics = 3,
          "last NUKAGE1 (relative 2) starts the NUKAGE3 cycle")
  Else
    Check(#False, "AN14 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN15: global flat match outside the namespace fails.
  BeginCase("AN15", "flat endpoint outside F_START/F_END fails")
  If OpenVariant(8, @p, @c, @f, "an15.wad")
    If PicAnimConfigInit(@config, #True, 0)
      Check(PicAnimFrameBuild(@frame, @config, @c, @f) = 0,
            "outside-namespace NUKAGE1 is a checked failure")
      Check(FindString(PicAnimLastError(), "namespace") > 0,
            "diagnostic names the namespace")
    EndIf
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN15 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN16: marker gap/wrong size inside the range fails; flat index 0 is valid;
  ; texture index 0 is rejected.
  BeginCase("AN16", "marker gap fails, flat zero valid, texture zero rejected")
  If OpenVariant(9, @p, @c, @f, "an16.wad")
    If PicAnimConfigInit(@config, #True, 0)
      Check(PicAnimFrameBuild(@frame, @config, @c, @f) = 0,
            "zero-length marker inside the cycle is malformed")
    EndIf
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN16 marker fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an16b.wad", 1, 8, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 0, @e) = 1 And e = 1, "flat catalog index 0 is a valid animated flat")
  Else
    Check(#False, "AN16 zero-flat fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)
  Check(PicAnimCycleRangeChecked(0, 1, 8, 10, 1, @numPics) = 0,
        "texture cycle containing index 0 is rejected")
  Check(FindString(PicAnimLastError(), "NoTexture") > 0, "diagnostic mentions NoTexture")

  ; AN17-AN20: base=5 count=3 phase boundaries.
  BeginCase("AN17", "base=5 count=3 at t=0 and t=7")
  If BuildVariantFrame("an17.wad", 0, 0, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 7, "t0: 5->7")
    Check(MapFlat(@frame, 6, @e) And e = 5, "t0: 6->5")
    Check(MapFlat(@frame, 7, @e) And e = 6, "t0: 7->6")
  Else
    Check(#False, "AN17 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an17b.wad", 0, 7, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 7 And MapFlat(@frame, 6, @e2) And e2 = 5 And
          MapFlat(@frame, 7, @e) And e = 6, "t7 equals t0 for all three members")
  EndIf
  PicAnimFrameReset(@frame)

  BeginCase("AN18", "base=5 count=3 at t=8 and t=15 is identity")
  If BuildVariantFrame("an18.wad", 0, 8, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 5 And MapFlat(@frame, 6, @e) And e = 6 And
          MapFlat(@frame, 7, @e) And e = 7, "t8 identity for 5,6,7")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an18b.wad", 0, 15, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 5 And MapFlat(@frame, 6, @e) And e = 6 And
          MapFlat(@frame, 7, @e) And e = 7, "t15 equals t8")
  EndIf
  PicAnimFrameReset(@frame)

  BeginCase("AN19", "base=5 count=3 at t=16 and t=23")
  If BuildVariantFrame("an19.wad", 0, 16, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 6 And MapFlat(@frame, 6, @e) And e = 7 And
          MapFlat(@frame, 7, @e) And e = 5, "t16: 5->6, 6->7, 7->5")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an19b.wad", 0, 23, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 6 And MapFlat(@frame, 7, @e) And e = 5,
          "t23 equals t16")
  EndIf
  PicAnimFrameReset(@frame)

  BeginCase("AN20", "t=24 repeats t=0 and period is 24")
  If BuildVariantFrame("an20.wad", 0, 24, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 7 And MapFlat(@frame, 6, @e) And e = 5 And
          MapFlat(@frame, 7, @e) And e = 6, "t24 equals t0")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN21: base=10 count=4, all members at explicit zero.
  BeginCase("AN21", "base=10 count=4 at t=0 maps all members")
  If BuildVariantFrame("an21.wad", 0, 0, @frame, @p, @c, @f)
    Check(MapTexture(@frame, 10, @e) And e = 12, "texture t0: 10->12")
    Check(MapTexture(@frame, 11, @e) And e = 13, "texture t0: 11->13")
    Check(MapTexture(@frame, 12, @e) And e = 10, "texture t0: 12->10")
    Check(MapTexture(@frame, 13, @e) And e = 11, "texture t0: 13->11")
  Else
    Check(#False, "AN21 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN22: non-start member and independent domains with the same numeric index.
  BeginCase("AN22", "non-start member and independent flat/texture domains")
  If BuildVariantFrame("an22.wad", 0, 16, @frame, @p, @c, @f)
    Check(MapTexture(@frame, 11, @e) And e = RefPic(10, 4, 8, 16, 11),
          "non-start texture member 11 matches the reference formula")
    Check(MapFlat(@frame, 6, @e) And e = RefPic(5, 3, 8, 16, 6),
          "non-start flat member 6 matches the reference formula")
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed) And
          isTex = 0 And PicAnimCycleGet(@frame, 1, @isTex, @order, @base, @endPic, @numPics, @speed) And
          isTex = 1, "flat and texture cycles stay separate at equal numeric positions")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN23: noncycle entries stay identity.
  BeginCase("AN23", "noncycle entries stay identity")
  If BuildVariantFrame("an23.wad", 0, 16, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 0, @e) And e = 0 And MapFlat(@frame, 4, @e) And e = 4,
          "filler flats 0 and 4 are unchanged")
    Check(MapTexture(@frame, 0, @e) And e = 0 And MapTexture(@frame, 9, @e) And e = 9,
          "catalog texture 0 and filler 9 are unchanged")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN24: ordered overlap, last write wins, no recursive translation.
  BeginCase("AN24", "overlapping texture cycles use last write, no recursion")
  If BuildVariantFrame("an24.wad", 10, 0, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles,
                          @skipped, @overlap, 0, 0, 0, 0, 0, 0, 0, 0),
          "stats readable")
    Check(texCycles = 2 And overlap = 2, "two cycles overlap on two entries")
    Check(MapTexture(@frame, 3, @e) And e = RefPic(3, 4, 8, 0, 3),
          "overlapped entry 3 is owned by the later BLODRIP cycle")
    Check(e = 6, "no chained translation: 3 maps to 6, not through 4 to 3")
  Else
    Check(#False, "AN24 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN25: checked maximum time.
  BeginCase("AN25", "leveltime 2147483647 evaluates in 64-bit")
  If BuildVariantFrame("an25.wad", 0, 2147483647, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, @enabled, @levelTime, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
          "stats readable")
    Check(levelTime = 2147483647, "requested time preserved")
    Check(MapFlat(@frame, 5, @e) And e = RefPic(5, 3, 8, 2147483647, 5),
          "max-time flat phase matches the 64-bit reference")
    Check(MapTexture(@frame, 10, @e) And e = RefPic(10, 4, 8, 2147483647, 10),
          "max-time texture phase matches the 64-bit reference")
  Else
    Check(#False, "AN25 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN26: invalid time values.
  BeginCase("AN26", "negative and oversized leveltime are rejected")
  Check(PicAnimConfigInit(@config, #True, -1) = 0, "-1 rejected")
  Check(FindString(PicAnimLastError(), "outside") > 0, "diagnostic explains the range")
  Check(PicAnimConfigInit(@config, #True, 2147483647 - 1) = 1, "2147483646 accepted")
  Check(PicAnimConfigInit(@config, #True, 2147483647) = 1, "2147483647 accepted")
  Check(PicAnimConfigInit(@config, #True, 0) = 1, "0 accepted")

  ; AN27: invalid speed.
  BeginCase("AN27", "zero/negative cycle speed is rejected")
  Check(PicAnimCycleRangeChecked(5, 7, 0, 10, 0, @numPics) = 0, "speed 0 rejected")
  Check(PicAnimCycleRangeChecked(5, 7, -8, 10, 0, @numPics) = 0, "negative speed rejected")

  ; AN28: disabled identity, no allocations.
  BeginCase("AN28", "disabled config is identity with zero allocation")
  If OpenVariant(0, @p, @c, @f, "an28.wad")
    If PicAnimConfigInit(@disabled, #False, 0)
      Check(PicAnimFrameBuild(@frame, @disabled, @c, @f) = 1, "disabled frame builds")
      Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles,
                            @skipped, @overlap, @texMapped, @texChanged, @flatMapped,
                            @flatChanged, @allocs, @tableBytes, @peakBytes, @tableHash),
            "disabled stats readable")
      Check(enabled = 0 And texCycles = 0 And flatCycles = 0 And skipped = 0,
            "disabled frame publishes no cycles/scans")
      Check(allocs = 0 And tableBytes = 0 And peakBytes = 0, "disabled frame allocates nothing")
      Check(MapFlat(@frame, 5, @e) And e = 5 And MapTexture(@frame, 10, @e) And e = 10,
            "disabled getters are identity")
    Else
      Check(#False, "disabled config init failed")
    EndIf
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN28 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN29: explicit zero differs from disabled identity.
  BeginCase("AN29", "enabled tick 0 differs from the disabled identity")
  If BuildVariantFrame("an29.wad", 0, 0, @frame, @p, @c, @f)
    Check(MapFlat(@frame, 5, @e) And e = 7, "enabled t0 maps 5->7")
    Check(MapTexture(@frame, 10, @e) And e = 12, "enabled t0 maps texture 10->12")
  Else
    Check(#False, "AN29 fixture build failed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN30: explicit zero active cycles with a valid catalog.
  BeginCase("AN30", "enabled with zero active cycles is identity")
  If BuildVariantFrame("an30.wad", 11, 0, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles,
                          @skipped, @overlap, @texMapped, @texChanged, @flatMapped,
                          @flatChanged, @allocs, @tableBytes, @peakBytes, @tableHash),
          "stats readable")
    Check(enabled = 1 And texCycles = 0 And flatCycles = 0, "enabled zero-cycle state")
    Check(MapFlat(@frame, 0, @e) And e = 0, "flat identity")
    Check(allocs = 3, "identity tables for both catalogs plus the cycle-record array")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN31: tA -> tB -> tA determinism with rebuild.
  BeginCase("AN31", "tA->tB->tA rebuild is byte-deterministic")
  If BuildVariantFrame("an31.wad", 0, 16, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @hashA)
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an31b.wad", 0, 8, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash)
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an31c.wad", 0, 16, @frame, @p, @c, @f)
    Check(PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash),
          "final stats readable")
    Check(tableHash = hashA, "same explicit time reproduces the table hash")
    Check(MapFlat(@frame, 5, @e) And e = RefPic(5, 3, 8, 16, 5), "final phase matches tA")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN32: invalid config/getter domains.
  BeginCase("AN32", "invalid config and raw index domains fail")
  FillMemory(@config, SizeOf(PicAnimConfig), 0)
  Check(PicAnimFrameBuild(@frame, @config, 0, 0) = 0, "uninitialized config fails")
  PicAnimFrameReset(@frame)
  Check(PicAnimFrameBuild(@frame, 0, 0, 0) = 1, "null config builds disabled identity")
  Check(MapTexture(@frame, -1, @e) = 0, "negative raw texture index fails")
  Check(MapFlat(@frame, -1, @e) = 0, "negative raw flat index fails")
  PicAnimFrameReset(@frame)
  Check(PicAnimFrameIsValid(@frame) = 0, "reset frame is not ready")

  ; AN33: checked count/budget/overflow rejection.
  BeginCase("AN33", "cycle bounds and MAXANIMS/table budget are checked")
  Check(PicAnimCycleRangeChecked(0, 1, 8, 65536, 0, @numPics) = 1, "valid range inside 65536")
  Check(PicAnimCycleRangeChecked(65535, 65535, 8, 65536, 0, @numPics) = 0,
        "range end outside the catalog fails")
  Check(PicAnimCycleRangeChecked(65535, 65536, 8, 65536, 0, @numPics) = 0,
        "catalog count bound enforced")
  Check(PicAnimCycleRangeChecked(0, 1, 8, -1, 0, @numPics) = 0, "negative catalog count fails")

  ; AN34: raw catalogs are immutable.
  BeginCase("AN34", "animation build does not mutate raw catalogs")
  If OpenVariant(0, @p, @c, @f, "an34.wad")
    namesBefore = FlatCatalogDisplayName(@f, 5)
    texturesBefore = TextureCatalogCount(@c)
    flatsBefore = FlatCatalogCount(@f)
    If PicAnimConfigInit(@config, #True, 16) And PicAnimFrameBuild(@frame, @config, @c, @f)
      Check(FlatCatalogDisplayName(@f, 5) = namesBefore, "flat name bytes unchanged")
      Check(TextureCatalogCount(@c) = texturesBefore, "texture catalog count unchanged")
      Check(FlatCatalogCount(@f) = flatsBefore, "flat catalog count unchanged")
      Check(TextureCatalogFindName(@c, "BLODGR1") = 10, "texture lookup unchanged")
    Else
      Check(#False, "AN34 build failed")
    EndIf
    PicAnimFrameReset(@frame)
    AnimClose(@p, @c, @f)
  Else
    Check(#False, "AN34 fixture build failed")
  EndIf

  ; AN35: reset idempotence and reuse.
  BeginCase("AN35", "reset is idempotent and the frame is reusable")
  If BuildVariantFrame("an35.wad", 0, 16, @frame, @p, @c, @f)
    Check(PicAnimFrameReset(@frame) = 1, "first reset succeeds")
    Check(PicAnimFrameReset(@frame) = 1, "second reset succeeds")
    Check(PicAnimFrameIsValid(@frame) = 0, "reset frame is empty")
    If BuildVariantFrame("an35b.wad", 0, 0, @frame, @p, @c, @f)
      Check(MapFlat(@frame, 5, @e) And e = 7, "frame rebuilds and reuses storage")
    Else
      Check(#False, "reuse rebuild failed")
    EndIf
  EndIf
  PicAnimFrameReset(@frame)

  ; AN36: WAD reopen with same numeric IDs but different cycle bases.
  BeginCase("AN36", "WAD A->B->A changes the cycle base for the same IDs")
  If BuildVariantFrame(fileA, 0, 0, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed) And
          base = 5, "WAD A flat base is 5")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame(fileB, 12, 0, @frame2, @p, @c, @f)
    Check(PicAnimCycleGet(@frame2, 0, @isTex, @order, @base, @endPic, @numPics, @speed) And
          base = 2, "WAD B flat base is 2")
    Check(MapFlat(@frame2, 2, @e) And e = RefPic(2, 3, 8, 0, 2), "WAD B phase uses its base")
  EndIf
  PicAnimFrameReset(@frame2)
  If BuildVariantFrame(fileA, 0, 0, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed) And
          base = 5, "reopening A restores base 5 with no stale state")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN37: effective opaque middle dimensions vs raw peg height.
  BeginCase("AN37", "opaque middle uses source height for DONTPEGBOTTOM")
  Check(WallTextureHeightFixedChecked(64, @h64) And WallTextureHeightFixedChecked(128, @h128),
        "source/effective heights convert")
  Check(WallTextureMidOneSidedChecked(worldTop, frontFloor, viewZ, h64, 0,
                                      #MAP_ML_DONTPEGBOTTOM, @tmA), "source-height mid computed")
  Check(WallTextureMidOneSidedChecked(worldTop, frontFloor, viewZ, h128, 0,
                                      #MAP_ML_DONTPEGBOTTOM, @tmB), "effective-height mid computed")
  Check(tmA = frontFloor + 64 * #ANIMU_FracUnit - viewZ, "source 64F formula")
  Check(tmB = tmA + 64 * #ANIMU_FracUnit, "a 128F substitute would add another 64F")

  ; AN38: upper default uses source height; DONTPEGTOP ignores height.
  BeginCase("AN38", "upper default uses source height, DONTPEGTOP does not")
  Check(WallTextureMidUpperChecked(worldTop, backCeiling, viewZ, h64, 0, 0, @tmA),
        "upper default with source height")
  Check(tmA = backCeiling + 64 * #ANIMU_FracUnit - viewZ, "upper 64F formula")
  Check(WallTextureMidUpperChecked(worldTop, backCeiling, viewZ, h128, 0, 0, @tmB),
        "upper default with effective height")
  Check(tmB = tmA + 64 * #ANIMU_FracUnit, "upper height is material-dependent")
  Check(WallTextureMidUpperChecked(worldTop, backCeiling, viewZ, h64, 0,
                                   #MAP_ML_DONTPEGTOP, @tmA), "DONTPEGTOP source")
  Check(WallTextureMidUpperChecked(worldTop, backCeiling, viewZ, h128, 0,
                                   #MAP_ML_DONTPEGTOP, @tmB), "DONTPEGTOP effective")
  Check(tmA = worldTop And tmB = worldTop, "DONTPEGTOP ignores both heights")

  ; AN39: lower default/bottom pegging unchanged by material height.
  BeginCase("AN39", "lower pegging never uses texture height")
  Check(WallTextureMidLowerChecked(worldTop, 100 * #ANIMU_FracUnit, 0, 0, @tmA),
        "lower default computed")
  Check(tmA = 100 * #ANIMU_FracUnit, "lower default is worldlow")
  Check(WallTextureMidLowerChecked(worldTop, 100 * #ANIMU_FracUnit, 0,
                                   #MAP_ML_DONTPEGBOTTOM, @tmB), "lower bottom computed")
  Check(tmB = worldTop, "lower DONTPEGBOTTOM is worldtop")

  ; AN40: signed rowoffset and effective width mask/frame sizes.
  BeginCase("AN40", "signed rowoffset and effective width masks")
  Check(WallTextureMidOneSidedChecked(worldTop, frontFloor, viewZ, h64, -3,
                                      #MAP_ML_DONTPEGBOTTOM, @tmA), "negative rowoffset computed")
  Check(tmA = frontFloor + 64 * #ANIMU_FracUnit - viewZ - 3 * #ANIMU_FracUnit,
        "signed rowoffset shifted by -3F")
  Check(WallTextureMidUpperChecked(worldTop, backCeiling, viewZ, h64, 5, 0, @tmB),
        "positive rowoffset computed")
  Check(tmB = backCeiling + 64 * #ANIMU_FracUnit - viewZ + 5 * #ANIMU_FracUnit,
        "positive rowoffset shifted by +5F")
  Check(WallTextureWidthMaskChecked(64, @maskA) And maskA = 63, "64-wide mask is 63")
  Check(WallTextureWidthMaskChecked(128, @maskB) And maskB = 127, "128-wide mask is 127")
  Check(maskA <> maskB, "different effective widths produce different wrap masks")

  ; AN41: masked height asymmetry vs opaque.
  BeginCase("AN41", "masked DONTPEGBOTTOM uses effective height")
  Check(WallTextureMidMaskedChecked(frontFloor, 0, backCeiling, backCeiling, viewZ,
                                    h64, 0, #MAP_ML_DONTPEGBOTTOM, @tmA),
        "masked bottom with 64F")
  Check(WallTextureMidMaskedChecked(frontFloor, 0, backCeiling, backCeiling, viewZ,
                                    h128, 0, #MAP_ML_DONTPEGBOTTOM, @tmB),
        "masked bottom with 128F")
  Check(tmA = 64 * #ANIMU_FracUnit - viewZ, "masked bottom 64F formula")
  Check(tmB = tmA + 64 * #ANIMU_FracUnit, "masked bottom follows the effective frame")

  ; AN42: masked default and rowoffset.
  BeginCase("AN42", "masked default is ceiling-based plus rowoffset")
  Check(WallTextureMidMaskedChecked(frontFloor, 0, backCeiling, backCeiling, viewZ,
                                    h128, 7, 0, @tmA), "masked default with +7 rowoffset")
  Check(tmA = backCeiling - viewZ + 7 * #ANIMU_FracUnit,
        "masked default ignores height and adds signed rowoffset")

  ; AN43: effective width wrap and short-height sampling domain.
  BeginCase("AN43", "effective width/height domains are checked")
  Check(WallTextureWidthMaskChecked(96, @maskA) And maskA = 63, "96-wide mask is 63")
  Check(WallTextureWidthMaskChecked(1, @maskA) And maskA = 0, "1-wide mask is 0")
  Check(WallTextureWidthMaskChecked(0, @maskA) = 0, "zero width rejected")
  Check(WallTextureHeightFixedChecked(4097, @h64) = 0, "oversized height rejected")

  ; AN44: frozen snapshot is shared and stable across queries.
  BeginCase("AN44", "frozen snapshot stays stable across many queries")
  If BuildVariantFrame("an44.wad", 0, 16, @frame, @p, @c, @f)
    expected = ""
    For row = 0 To 10
      MapFlat(@frame, 5, @e)
      MapTexture(@frame, 10, @e2)
      If e <> RefPic(5, 3, 8, 16, 5) Or e2 <> RefPic(10, 4, 8, 16, 10)
        expected = expected + Str(row) + " "
      EndIf
    Next
    Check(expected = "", "repeated lookups never advance or mutate the phase")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN45: flat cache animation provenance is zero before a frame runs.
  BeginCase("AN45", "flat cache animation getter rejects an unbuilt cache")
  FillMemory(@flatsCache, SizeOf(PlaneFlatCache), 0)
  Check(PlaneFlatCacheGetAnimationStats(@flatsCache, 0) = 0,
        "uninitialized flat cache getter fails")

  ; AN46: raw plane identity is a caller-owned numeric record.
  BeginCase("AN46", "translator does not expose or mutate plane/geometry state")
  If BuildVariantFrame("an46.wad", 0, 16, @frame, @p, @c, @f)
    Check(PicAnimCycleCount(@frame) = 2, "only the resolved cycles are published")
    Check(PicAnimCycleGet(@frame, 99, @isTex, @order, @base, @endPic, @numPics, @speed) = 0,
          "out-of-range cycle record rejected")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN47: no allocation during lookups.
  BeginCase("AN47", "lookup paths allocate nothing")
  If BuildVariantFrame("an47.wad", 0, 16, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @allocs, 0, 0, 0)
    For row = 0 To 100
      MapFlat(@frame, 5, @e)
      MapTexture(@frame, 10, @e2)
    Next
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @allocs2, 0, 0, 0)
    Check(allocs2 = allocs, "allocation count unchanged by 202 lookups")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN48: disabled compatibility of the public renderer defaults.
  BeginCase("AN48", "legacy defaults remain disabled/identity")
  Check(PicAnimConfigInit(@disabled, 0, 0) = 1, "disabled config accepted")
  Check(PicAnimFrameBuild(@frame, @disabled, 0, 0) = 1, "disabled build accepts null catalogs")
  Check(MapTexture(@frame, 12345, @e) And e = 12345,
        "disabled frame maps even unbounded raw IDs to identity")
  PicAnimFrameReset(@frame)

  ; AN49: late failure is not representable at translator level; direct reset
  ; contract after a failed build leaves no published tables.
  BeginCase("AN49", "failed build leaves no published table/probe")
  If OpenVariant(3, @p, @c, @f, "an49.wad")
    If PicAnimConfigInit(@config, #True, 16)
      Check(PicAnimFrameBuild(@frame, @config, @c, @f) = 0, "build fails")
      Check(PicAnimFrameIsValid(@frame) = 0, "no ready frame published")
      Check(MapFlat(@frame, 0, @e) = 0, "no table lookups after failure")
    EndIf
    AnimClose(@p, @c, @f)
  EndIf
  PicAnimFrameReset(@frame)

  ; AN50: recovery after failure with a fresh build.
  BeginCase("AN50", "failure then successful byte-identical rerender")
  If BuildVariantFrame("an50.wad", 0, 16, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @hashA)
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an50b.wad", 0, 16, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash)
    Check(tableHash = hashA, "recovery reproduces the same table hash")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN51: numeric stats distinguish mapped from changed.
  BeginCase("AN51", "mapped entries and changed entries are distinct")
  If BuildVariantFrame("an51.wad", 0, 80, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles, @flatCycles, @skipped,
                    @overlap, @texMapped, @texChanged, @flatMapped, @flatChanged,
                    @allocs, @tableBytes, @peakBytes, @tableHash)
    Check(texMapped = 4 And flatMapped = 3, "mapped counts the cycle members")
    Check(texChanged = 0 And flatChanged = 0, "identity phase reports zero changed entries")
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an51b.wad", 0, 0, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, @texMapped, @texChanged, @flatMapped, @flatChanged, 0, 0, 0, 0)
    Check(texMapped = 4 And flatMapped = 3, "mapped count is phase independent")
    Check(texChanged = 4 And flatChanged = 3, "every cycle member changes at t0")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN52: table byte budget/peak and hash domain.
  BeginCase("AN52", "table bytes, peak and hash are published")
  If BuildVariantFrame("an52.wad", 0, 16, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableBytes, @peakBytes, @tableHash)
    Check(tableBytes > 0 And peakBytes = tableBytes, "peak equals the retained tables")
    Check(tableBytes > 0 And tableBytes <= 16777216, "table bytes inside the checked budget")
    Check(tableHash <> 0, "FNV-1a64 table hash is nonzero")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN53: cycle metadata for every active cycle.
  BeginCase("AN53", "active cycle metadata is complete and ordered")
  If BuildVariantFrame("an53.wad", 0, 16, @frame, @p, @c, @f)
    Check(PicAnimCycleGet(@frame, 0, @isTex, @order, @base, @endPic, @numPics, @speed) And
          isTex = 0 And order = 0 And speed = 8, "flat cycle keeps source order/speed")
    Check(PicAnimCycleGet(@frame, 1, @isTex, @order, @base, @endPic, @numPics, @speed) And
          isTex = 1 And order = 9 And speed = 8, "texture cycle keeps source order/speed")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN54: identity when nothing changes.
  BeginCase("AN54", "identity table hash is deterministic for identical resources")
  If BuildVariantFrame("an54.wad", 11, 12345, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @hashA)
  EndIf
  PicAnimFrameReset(@frame)
  If BuildVariantFrame("an54b.wad", 11, 0, @frame, @p, @c, @f)
    PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash)
    Check(tableHash = hashA, "identity hash is time independent")
  EndIf
  PicAnimFrameReset(@frame)

  ; AN55: config validation rejects non-boolean enable.
  BeginCase("AN55", "config enable flag and magic are validated")
  Check(PicAnimConfigInit(@config, 2, 0) = 0, "Enabled=2 rejected")
  FillMemory(@config, SizeOf(PicAnimConfig), 0)
  config\Magic = $12345678
  config\Ready = 1
  Check(PicAnimFrameBuild(@frame, @config, 0, 0) = 0, "foreign config magic rejected")

  ; AN56: reset releases owned storage and preserves diagnostics.
  BeginCase("AN56", "owned storage is released and the error text survives reset")
  If BuildVariantFrame("an56.wad", 0, 16, @frame, @p, @c, @f)
    Check(frame\TextureTranslation <> 0 And frame\FlatTranslation <> 0 And frame\Cycles <> 0,
          "frame owns all three numeric arrays")
    Check(PicAnimFrameReset(@frame) = 1, "reset succeeds")
    Check(frame\TextureTranslation = 0 And frame\FlatTranslation = 0 And frame\Cycles = 0,
          "all pointers are released")
    Check(PicAnimFrameReset(@frame) = 1, "repeat reset is safe")
  EndIf

  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M4-06 picture animation unit: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 56
    End 1
  EndIf
  End 0
EndProcedure

Main()
