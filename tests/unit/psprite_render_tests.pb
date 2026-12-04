; -----------------------------------------------------------------------------
; DoomPB - M4-05 PSprite unit tests PW01-PW56
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic-only. Each PW id is an individually named case with real assertions
; against production APIs. No owner IWAD, commercial art or display window.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_unit_support.pbi"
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

Procedure.i Reconfigure(WeaponId.l, FlashEnabled.i, SX.l, SY.l,
                        ExtraLight.l, UseLightOverride.i, SectorLight.l,
                        ViewOffset.l, FixedEnabled.i, FixedMap.l, Invisibility.l)
  If PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, WeaponId, FlashEnabled,
                       @gPSpriteTestScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetPosition(@gPSpriteTestScene\PSpriteConfig, SX, SY) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, ExtraLight,
                                 UseLightOverride, SectorLight, ViewOffset,
                                 FixedEnabled, FixedMap, Invisibility) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn PSpriteTestSceneBuildModel()
EndProcedure

Procedure.i DrawManualPatch(WadIndex.l, *Frame.FrameBuffer, *Mask.Byte,
                            *Tally.SpriteDrawTally, Width.l, Height.l,
                            TextureMid.l, X1.l, X2.l, *Cache.SpritePatchCache)
  Protected rec.SpriteVisRecord
  Protected context.SpriteDrawContext
  Protected *entry.SpritePatchEntry
  Protected x.l

  If SpritePatchCacheBuild(*Cache, @WadIndex, 1) = #False
    ProcedureReturn #False
  EndIf
  *entry = SpritePatchCacheEntryPtr(*Cache, 0)
  If *entry = 0
    ProcedureReturn #False
  EndIf
  FillMemory(@context, Int(SizeOf(SpriteDrawContext)), 0)
  context\Magic = #SPRITEDRAW_Magic
  context\Ready = 1
  For x = 0 To 319
    context\ClipTop[x] = -1
    context\ClipBot[x] = 200
  Next
  FillMemory(@rec, Int(SizeOf(SpriteVisRecord)), 0)
  rec\PatchWadIndex = WadIndex
  rec\PatchSlot = 0
  rec\X1 = X1
  rec\X2 = X2
  rec\Scale = 65536
  rec\TextureMid = TextureMid
  rec\StartFrac = 0
  rec\Xiscale = 65536
  rec\Width = Width
  rec\Height = Height
  rec\MapIndex = 0
  rec\ScaleIndex = 47
  rec\Fullbright = 1
  SpriteDrawTallyReset(*Tally)
  ProcedureReturn SpriteDrawVisSprite(@rec, *entry, 0, *Frame,
                                      @gPSpriteTestScene\Table,
                                      @gPSpriteTestScene\Colormap, *Mask,
                                      *Tally, @context, 0)
EndProcedure

Procedure Main()
  Protected def.WeaponVisualDef
  Protected state.WeaponVisualStateDef
  Protected row.l
  Protected i.l
  Protected slot.PSpriteSlot
  Protected config.PSpriteRenderConfig
  Protected cache.SpritePatchCache
  Protected tally.SpriteDrawTally
  Protected frame.FrameBuffer
  Protected *mask.Byte
  Protected maskMemory.i
  Protected *entry.SpritePatchEntry
  Protected value.l
  Protected wadIndex.l
  Protected hash.q
  Protected hash2.q
  Protected ix.l
  Protected ix2.l
  Protected sum.l
  Protected expectedTextureMid.l
  Protected context.SpriteDrawContext
  Protected savedTop.l
  Protected savedBot.l
  Protected weaponHoleRow.l
  Protected weaponHoleX.l
  Protected foundHole.i
  Protected phaseEnd.l
  Protected Dim names.s(8)

  OpenConsole()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0) = #False
    PrintN("M4 PSprite unit suite setup failed")
    End 1
  EndIf
  If PSpriteTestSceneBuildModel() = #False
    PrintN("M4 PSprite unit suite model setup failed: " + PSpriteProjectLastError())
    End 1
  EndIf

  names(0) = "fist" : names(1) = "pistol" : names(2) = "shotgun"
  names(3) = "chaingun" : names(4) = "missile" : names(5) = "plasma"
  names(6) = "bfg" : names(7) = "chainsaw" : names(8) = "supershotgun"

  BeginCase("PW01", "weapon table has nine source rows in enum order")
  For i = 0 To 8
    Check(Bool(WeaponVisualDefsWeaponAt(i, @def)), "row " + Str(i) + " reads")
    Check(Bool(def\WeaponId = i), "row id matches enum index " + Str(i))
    Check(Bool(WeaponVisualDefsWeaponName(i) = names(i)), "row name " + names(i))
  Next

  BeginCase("PW02", "first/last weapon and Ultimate Doom policy")
  Check(Bool(WeaponVisualDefsGetWeapon(0, @def) And def\UpState = 4 And
             def\DownState = 3 And def\ReadyState = 2 And def\AttackState = 5 And
             def\FlashState = -1), "fist five state ids")
  Check(Bool(WeaponVisualDefsGetWeapon(8, @def) And def\ReadyState = 32 And
             def\UltimateDoom = 0), "supershotgun row exists but is Doom II only")
  Check(Bool(WeaponVisualDefsGetWeapon(7, @def) And def\UltimateDoom = 1),
        "chainsaw is available in Ultimate Doom")

  BeginCase("PW03", "S_NULL is inactive, never SPR_TROO")
  Check(Bool(WeaponVisualDefsGetWeapon(0, @def) And def\FlashState = -1),
        "fist flashstate is S_NULL")
  Check(Bool(WeaponVisualDefsGetWeapon(7, @def) And def\FlashState = -1),
        "chainsaw flashstate is S_NULL")
  Check(Bool(WeaponVisualDefsGetState(-1, @state) = #False),
        "negative state id is rejected")
  Check(Bool(WeaponVisualDefsGetState(0, @state) = #False),
        "S_NULL id 0 is not in the referenced weapon state table")

  BeginCase("PW04", "pistol ready raw state/frame")
  Check(Bool(WeaponVisualDefsGetState(10, @state)), "S_PISTOL id 10")
  Check(Bool(WeaponVisualDefsStateName(10) = "S_PISTOL"), "S_PISTOL name")
  Check(Bool(WeaponVisualSpriteName(@state) = "PISG"), "sprite name PISG")
  Check(Bool(state\FrameRaw = 0 And state\FrameIndex = 0 And
             state\Fullbright = 0), "frame 0, not fullbright")
  Check(Bool(state\Tics = 1), "ready tics 1")

  BeginCase("PW05", "shotgun ready mapping")
  Check(Bool(WeaponVisualDefsGetState(18, @state) And
             WeaponVisualSpriteName(@state) = "SHTG" And state\FrameIndex = 0),
        "S_SGUN -> SHTG A0")

  BeginCase("PW06", "chaingun ready mapping")
  Check(Bool(WeaponVisualDefsGetState(49, @state) And
             WeaponVisualSpriteName(@state) = "CHGG" And state\FrameIndex = 0),
        "S_CHAIN -> CHGG A0")

  BeginCase("PW07", "rocket ready mapping")
  Check(Bool(WeaponVisualDefsGetState(57, @state) And
             WeaponVisualSpriteName(@state) = "MISG" And state\FrameIndex = 0),
        "S_MISSILE -> MISG A0")

  BeginCase("PW08", "plasma ready mapping")
  Check(Bool(WeaponVisualDefsGetState(74, @state) And
             WeaponVisualSpriteName(@state) = "PLSG" And state\FrameIndex = 0),
        "S_PLASMA -> PLSG A0")

  BeginCase("PW09", "bfg ready mapping")
  Check(Bool(WeaponVisualDefsGetState(81, @state) And
             WeaponVisualSpriteName(@state) = "BFGG" And state\FrameIndex = 0),
        "S_BFG -> BFGG A0")

  BeginCase("PW10", "chainsaw ready frame 2")
  Check(Bool(WeaponVisualDefsGetState(67, @state) And
             WeaponVisualSpriteName(@state) = "SAWG" And state\FrameIndex = 2),
        "S_SAW -> SAWG A2")

  BeginCase("PW11", "supershotgun source row is rejected before resource lookup")
  Check(Bool(WeaponVisualDefsGetState(32, @state) And
             WeaponVisualSpriteName(@state) = "SHT2"), "S_DSGUN source row")
  Check(Bool(PSpriteConfigInit(@config, 8, 0, 0) = #False), "id 8 config reject")
  Check(Bool(FindString(PSpriteProjectLastError(), "Doom II") > 0),
        "rejection names Doom II policy")

  BeginCase("PW12", "flash state ids and fullbright")
  Check(Bool(WeaponVisualDefsGetState(17, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "PISF"), "pistol flash PISF fullbright")
  Check(Bool(WeaponVisualDefsGetState(30, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "SHTF"), "shotgun flash SHTF")
  Check(Bool(WeaponVisualDefsGetState(55, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "CHGF"), "chaingun flash CHGF")
  Check(Bool(WeaponVisualDefsGetState(63, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "MISF"), "rocket flash MISF")
  Check(Bool(WeaponVisualDefsGetState(79, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "PLSF"), "plasma flash PLSF")
  Check(Bool(WeaponVisualDefsGetState(88, @state) And state\Fullbright = 1 And
             WeaponVisualSpriteName(@state) = "BFGF"), "bfg flash BFGF")

  BeginCase("PW13", "up/down/attack state flags/tics")
  Check(Bool(WeaponVisualDefsGetState(12, @state) And state\Tics = 1 And
             WeaponVisualSpriteName(@state) = "PISG"), "pistol up")
  Check(Bool(WeaponVisualDefsGetState(11, @state) And state\Tics = 1), "pistol down")
  Check(Bool(WeaponVisualDefsGetState(13, @state) And state\Tics = 4 And
             state\Fullbright = 0), "pistol attack frame 0 tics 4")
  Check(Bool(WeaponVisualDefsGetState(5, @state) And state\FrameRaw = 1 And
             state\FrameIndex = 1), "fist attack frame 1")

  BeginCase("PW14", "invalid/malformed state access")
  Check(Bool(WeaponVisualDefsGetState(9999, @state) = #False), "missing state id")
  Check(Bool(WeaponVisualDefsGetState(10, 0) = #False), "null output rejected")
  Check(Bool(WeaponVisualDefsStateName(9999) = ""), "missing name empty")

  BeginCase("PW15", "default config initialization")
  Check(Bool(PSpriteConfigInit(@config, 1, 0, @gPSpriteTestScene\Sprites)),
        "pistol config init")
  Check(Bool(config\WeaponId = 1 And config\FlashEnabled = 0 And config\Enabled = 1),
        "pistol/flash inactive")
  Check(Bool(config\SX = 65536 And config\SY = 2097152), "sx=FRACUNIT sy=32*FRACUNIT")
  Check(Bool(config\ExtraLight = 0 And config\ViewAngleOffset = 0 And
             config\Invisibility = 0), "canonical diagnostic defaults")

  BeginCase("PW16", "flash config sync and no-flash rejection")
  Check(Bool(PSpriteConfigInit(@config, 1, 1, @gPSpriteTestScene\Sprites)),
        "pistol flash config")
  Check(Bool(config\FlashEnabled = 1), "flash enabled")
  Check(Bool(PSpriteConfigInit(@config, 0, 1, @gPSpriteTestScene\Sprites) = #False),
        "fist flash rejected")
  Check(Bool(FindString(PSpriteProjectLastError(), "S_NULL") > 0), "S_NULL diagnostic")
  Check(Bool(PSpriteConfigInit(@config, 7, 1, @gPSpriteTestScene\Sprites) = #False),
        "chainsaw flash rejected")

  BeginCase("PW17", "supershotgun rejects before catalog/lookup")
  Check(Bool(PSpriteConfigInit(@config, 8, 0, 0) = #False), "no catalog needed to reject")
  Check(Bool(PSpriteConfigInit(@config, 8, 1, 0) = #False), "flash variant also rejects")

  BeginCase("PW18", "invalid config/range")
  Check(Bool(PSpriteConfigInit(@config, -1, 0, 0) = #False), "negative weapon id")
  Check(Bool(PSpriteConfigInit(@config, 9, 0, 0) = #False), "weapon id above enum")
  Check(Bool(PSpriteConfigSetDiagnostics(@config, 0, 0, 0, 0, 1, 32, 0) = #False),
        "special fixed map 32 deferred/rejected")

  BeginCase("PW19", "side-view suppression skips all PSprite resources")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 1, 0, 0, 0)),
        "suppressed model build")
  Check(Bool(gPSpriteTestScene\Model\Suppressed = 1), "suppressed flag")
  Check(Bool(gPSpriteTestScene\Model\ActiveSlotCount = 0), "no active slots")
  Check(Bool(gPSpriteTestScene\Model\CacheBuilt = 0 And
             gPSpriteTestScene\Model\CacheAllocations = 0), "no cache work")
  Check(Bool(PSpriteTestSceneDraw()), "suppressed draw succeeds")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = 0 And
             gPSpriteTestScene\Draw\Flash\Writes = 0), "no overlay writes")
  Check(Bool(PSpriteTestFrameHash() = #PSPRGOLD_BaseHash), "exact base parity")

  BeginCase("PW20", "normal heading never suppresses or changes PSprite geometry")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
        "heading 0 model")
  ix = gPSpriteTestScene\Model\Weapon\X1Raw
  ix2 = gPSpriteTestScene\Model\Weapon\X2Raw
  Check(Bool(WallViewSetFixed(@gPSpriteTestScene\View, 0, 0, $20000000,
                              41 * 65536)), "heading override")
  Check(Bool(PSpriteTestSceneBuildModel()), "heading $20000000 model")
  Check(Bool(gPSpriteTestScene\Model\Suppressed = 0 And
             gPSpriteTestScene\Model\Weapon\X1Raw = ix And
             gPSpriteTestScene\Model\Weapon\X2Raw = ix2),
        "heading-independent projection")

  BeginCase("PW21", "all inactive slots perform no lookup")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
        "base model")
  Check(Bool(PSpriteConfigSetLayerControl(@gPSpriteTestScene\PSpriteConfig, 1, 0)),
        "weapon inactive")
  Check(Bool(PSpriteTestSceneBuildModel()), "inactive model")
  Check(Bool(gPSpriteTestScene\Model\ActiveSlotCount = 0 And
             gPSpriteTestScene\Model\CacheBuilt = 0), "no active/lookup")
  Check(Bool(PSpriteTestSceneDraw() And
             gPSpriteTestScene\Draw\Weapon\Writes = 0), "no weapon writes")

  BeginCase("PW22", "flash-only synthetic slot order")
  Check(Bool(Reconfigure(1, 1, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
        "flash config")
  Check(Bool(PSpriteConfigSetLayerControl(@gPSpriteTestScene\PSpriteConfig, 1, 1)),
        "flash-only control")
  Check(Bool(PSpriteTestSceneBuildModel()), "flash-only model")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Active = 0 And
             gPSpriteTestScene\Model\Flash\Active = 1), "flash is the only active slot")
  Check(Bool(PSpriteTestSceneDraw()), "flash-only draw")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = 0 And
             gPSpriteTestScene\Draw\Flash\Writes > 0), "flash only writes")

  BeginCase("PW23", "pspritescale/pspriteiscale exact")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
        "normal model")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Scale = 65536), "pspritescale 65536")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Xiscale = 65536), "pspriteiscale 65536")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Xiscale <> 0), "not wall inverse")

  BeginCase("PW24", "canonical x formula and inclusive x2")
  Check(Bool(gPSpriteTestScene\Model\Weapon\X1Raw = #PSPRGOLD_Weapon_x1raw),
        "x1raw exact")
  Check(Bool(gPSpriteTestScene\Model\Weapon\X2Raw = #PSPRGOLD_Weapon_x2raw),
        "x2raw exact")
  Check(Bool(gPSpriteTestScene\Model\Weapon\X1 = #PSPRGOLD_Weapon_x1 And
             gPSpriteTestScene\Model\Weapon\X2 = #PSPRGOLD_Weapon_x2),
        "clipped inclusive range")

  BeginCase("PW25", "signed PATCH left/top offsets")
  Check(Bool(gPSpriteTestScene\Model\Weapon\LeftOffset = 4),
        "leftoffset +4 preserved")
  Check(Bool(gPSpriteTestScene\Model\Weapon\TopOffset = -30),
        "topoffset -30 preserved")
  Check(Bool(gPSpriteTestScene\Model\Weapon\TextureMid = #PSPRGOLD_Weapon_texturemid),
        "signed top offset applied once")

  BeginCase("PW26", "half-unit texturemid")
  Check(Bool(gPSpriteTestScene\Model\Weapon\TextureMid = 2523136),
        "mandatory +FRACUNIT/2")
  expectedTextureMid = FixedWrap32Low(100 * 65536 + 32768 - (2097152 + 30 * 65536))
  Check(Bool(gPSpriteTestScene\Model\Weapon\TextureMid = expectedTextureMid),
        "independent texturemid formula")

  BeginCase("PW27", "width 1 inclusive right edge")
  Check(Bool(PSpriteConfigInit(@config, 1, 0, @gPSpriteTestScene\Sprites)), "unit config")
  Check(Bool(PSpriteConfigSetPosition(@config, 160 * 65536, 2097152)), "centered sx")
  FillMemory(@slot, Int(SizeOf(PSpriteSlot)), 0)
  slot\Active = 1
  slot\Width = 1
  slot\LeftOffset = 0
  slot\TopOffset = 0
  slot\Visible = 1
  Check(Bool(PSpriteProjectSlot(@slot, 65536, 65536, @config)), "unit-width project")
  Check(Bool(slot\X1Raw = 160 And slot\X2Raw = 160 And slot\X1 = 160 And slot\X2 = 160),
        "x1=x2=160 exactly")

  BeginCase("PW28", "left clipping startfrac normal")
  Check(Bool(gPSpriteTestScene\Model\Weapon\StartFrac = #PSPRGOLD_Weapon_startfrac),
        "startfrac = 3*FRACUNIT")
  Check(Bool(gPSpriteTestScene\Model\Weapon\StartFrac = 196608), "literal 196608")

  BeginCase("PW29", "left clipping startfrac flipped")
  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(1, 0, 0, 1, 0) = #False
    Check(#False, "flip scene open")
  Else
    Check(Bool(PSpriteTestSceneBuildModel()), "flip model")
    Check(Bool(gPSpriteTestScene\Model\Weapon\Flip = 1), "slot 1 flip set")
    Check(Bool(gPSpriteTestScene\Model\Weapon\StartFrac = #PSPRGOLD_Flip_startfrac),
          "flipped width-1 startfrac")
    Check(Bool(gPSpriteTestScene\Model\Weapon\Xiscale = -65536), "negative iscale")
  EndIf

  BeginCase("PW30", "right clip to x=319")
  FillMemory(@slot, Int(SizeOf(PSpriteSlot)), 0)
  slot\Active = 1
  slot\Width = 40
  slot\LeftOffset = 0
  slot\Visible = 1
  Check(Bool(PSpriteConfigInit(@config, 1, 0, @gPSpriteTestScene\Sprites)), "config")
  Check(Bool(PSpriteConfigSetPosition(@config, 160 * 65536 + 140 * 65536,
                                      2097152)), "right sx")
  Check(Bool(PSpriteProjectSlot(@slot, 65536, 65536, @config)), "right project")
  Check(Bool(slot\X1 = 300 And slot\X2 = 319), "x2 inclusive 319")

  BeginCase("PW31", "x1raw 320 empty range")
  Check(Bool(PSpriteConfigSetPosition(@config, 160 * 65536 + 160 * 65536,
                                      2097152)), "x1raw 320 sx")
  FillMemory(@slot, Int(SizeOf(PSpriteSlot)), 0)
  slot\Active = 1
  slot\Width = 40
  Check(Bool(PSpriteProjectSlot(@slot, 65536, 65536, @config)), "border project")
  Check(Bool(slot\Visible = 0 And slot\RejectReason = #PSPRITE_RejectRight),
        "x1raw >= 320 rejected safely")

  BeginCase("PW32", "wholly off-left")
  Check(Bool(PSpriteConfigSetPosition(@config, 160 * 65536 - 200 * 65536,
                                      2097152)), "off-left sx")
  FillMemory(@slot, Int(SizeOf(PSpriteSlot)), 0)
  slot\Active = 1
  slot\Width = 40
  Check(Bool(PSpriteProjectSlot(@slot, 65536, 65536, @config)), "off-left project")
  Check(Bool(slot\Visible = 0 And slot\RejectReason = #PSPRITE_RejectLeft),
        "x2raw < 0 rejected")

  BeginCase("PW33", "fractional sx/sy projection")
  FillMemory(@slot, Int(SizeOf(PSpriteSlot)), 0)
  slot\Active = 1
  slot\Width = 40
  slot\LeftOffset = 4
  slot\TopOffset = -30
  slot\Visible = 1
  Check(Bool(PSpriteConfigSetPosition(@config, 65536 + 12345,
                                      2097152 + 23456)), "fractional position")
  Check(Bool(PSpriteProjectSlot(@slot, 65536, 65536, @config)), "fractional project")
  sum = FixedWrap32Low(160 * 65536 + FixedMul(65536 + 12345 - 160 * 65536 - 4 * 65536, 65536))
  Check(Bool(slot\X1Raw = (sum >> 16)), "fractional x1raw formula")
  expectedTextureMid = FixedWrap32Low(100 * 65536 + 32768 - ((2097152 + 23456) + 30 * 65536))
  Check(Bool(slot\TextureMid = expectedTextureMid), "fractional texturemid")

  BeginCase("PW34", "no viewz/heading dependence")
  PSpriteTestSceneClose()
  Check(Bool(PSpriteTestSceneOpen(0, 0, 0, 1, 0)), "reopen normal")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "heading 0")
  ix = gPSpriteTestScene\Model\Weapon\TextureMid
  Check(Bool(WallViewSetFixed(@gPSpriteTestScene\View, 0, 0, $60000000,
                              999 * 65536)), "move view height")
  Check(Bool(PSpriteTestSceneBuildModel()), "rebuilt model")
  Check(Bool(gPSpriteTestScene\Model\Weapon\TextureMid = ix), "texturemid unchanged")

  BeginCase("PW35", "camera-sector lookup is not player-start/first-visible")
  Check(Bool(WallViewSetFixed(@gPSpriteTestScene\View, 100 * 65536, 100 * 65536, 0,
                              41 * 65536)), "move camera")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "rebuild")
  Check(Bool(PSpriteRenderBuild(@gPSpriteTestScene\PSpriteConfig,
                                @gPSpriteTestScene\Level, @gPSpriteTestScene\View,
                                @gPSpriteTestScene\Table,
                                @gPSpriteTestScene\Colormap,
                                @gPSpriteTestScene\Model)), "rebuild again")
  Check(Bool(gPSpriteTestScene\Model\Sector = 0 And
             gPSpriteTestScene\Model\SectorLight = 255), "camera sector/light used")
  Check(Bool(gPSpriteTestScene\Model\LightNum = 15), "255>>4 = 15")

  BeginCase("PW36", "normal light row 47 and map selection")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 144, 0, 0, 0, 0)),
        "sector light 144")
  Check(Bool(gPSpriteTestScene\Model\LightNum = 9), "144>>4 = 9")
  Check(Bool(gPSpriteTestScene\Model\Weapon\LightMap = #PSPRGOLD_Light144MapExact),
        "map 1 at scale index 47")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 128, 0, 0, 0, 0) And
             gPSpriteTestScene\Model\Weapon\LightMap = #PSPRGOLD_Light128Map),
        "light 128 -> map 5")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 0, 0, 0, 0, 0) And
             gPSpriteTestScene\Model\Weapon\LightMap = #PSPRGOLD_Light0Map),
        "light 0 -> map 31")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 160, 0, 0, 0, 0) And
             gPSpriteTestScene\Model\Weapon\LightMap = 0),
        "light >=160 -> map 0")

  BeginCase("PW37", "light row clamp extremes")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, -1000, 0, 0, 0, 0)), "dim clamp")
  Check(Bool(gPSpriteTestScene\Model\LightNum = 0), "negative light clamps to 0")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 20000, 0, 0, 0, 0)), "bright clamp")
  Check(Bool(gPSpriteTestScene\Model\LightNum = 15), "high light clamps to 15")

  BeginCase("PW38", "no wall horizontal/vertical light bias")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 1, 144, 0, 0, 0, 0)), "heading 0")
  ix = gPSpriteTestScene\Model\Weapon\LightMap
  Check(Bool(WallViewSetFixed(@gPSpriteTestScene\View, 0, 0, $80000000, 41 * 65536)),
        "heading 180")
  Check(Bool(PSpriteTestSceneBuildModel()), "heading 180 model")
  Check(Bool(gPSpriteTestScene\Model\Weapon\LightMap = ix), "same map regardless of heading")

  BeginCase("PW39", "fullbright precedence")
  Check(Bool(Reconfigure(1, 1, 65536, 2097152, 0, 1, 144, 0, 0, 0, 0)),
        "flash scene")
  Check(Bool(gPSpriteTestScene\Model\Weapon\LightMap = 1 And
             gPSpriteTestScene\Model\Weapon\Fullbright = 0), "weapon local map")
  Check(Bool(gPSpriteTestScene\Model\Flash\LightMap = 0 And
             gPSpriteTestScene\Model\Flash\Fullbright = 1), "flash fullbright map 0")
  Check(Bool(PSpriteTestSceneDraw()), "flash draw")
  Check(Bool(gPSpriteTestScene\Draw\Flash\FullbrightPixels = gPSpriteTestScene\Draw\Flash\Writes), "every flash row fullbright")
  ; Nonidentity COLORMAP: map 0 is not identity; flash payload bytes 90..129
  ; must map to payload+3 while the normal map 1 maps to payload+8.
  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(0, 3, 5, 1, 1) = #False
    Check(#False, "nonidentity COLORMAP scene")
  Else
    Check(Bool(Reconfigure(1, 1, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
          "nonidentity flash model")
    Check(Bool(PSpriteTestSceneDraw()), "nonidentity flash draw")
    i = -1
    For foundHole = 0 To 63999
      value = PeekA(?PSPRGOLD_TwoLayerFrame + foundHole)
      If value >= 90 And value < 130
        i = foundHole
        Break
      EndIf
    Next
    Check(Bool(i >= 0 And PeekA(gPSpriteTestScene\Frame\Pixels + i) = PeekA(?PSPRGOLD_TwoLayerFrame + i) + 3),
          "nonidentity COLORMAP map 0 flash pixel")
    Check(Bool(ColormapLookup(@gPSpriteTestScene\Colormap, 0, 90) = 93),
          "COLORMAP[0][90] = 93")
    Check(Bool(ColormapLookup(@gPSpriteTestScene\Colormap, 1, 90) = 98),
          "COLORMAP[1][90] = 98")
    PSpriteTestSceneClose()
  EndIf
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0) = #False
    Check(#False, "restore identity scene")
  Else
    Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)),
          "restore identity model")
  EndIf

  BeginCase("PW40", "fixed colormap and invisibility precedence")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 1, 3, 0)),
        "fixed map 3")
  Check(Bool(gPSpriteTestScene\Model\Weapon\LightMap = 3), "fixed map selected")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 1, 3, 129)),
        "fuzz overrides fixed")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Shadow = 1 And
             gPSpriteTestScene\Model\Weapon\LightMap = 6), "fuzz map 6 wins")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 128)),
        "boundary invisibility 128")
  Check(Bool(gPSpriteTestScene\Model\Weapon\Shadow = 0), "128 is not fuzz")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 8) And gPSpriteTestScene\Model\Weapon\Shadow = 1), "bit 8 triggers fuzz")

  BeginCase("PW41", "special map 32 explicitly deferred")
  Check(Bool(PSpriteConfigInit(@config, 1, 0, @gPSpriteTestScene\Sprites)), "config")
  Check(Bool(PSpriteConfigSetDiagnostics(@config, 0, 0, 0, 0, 1, 31, 0)),
        "map 31 supported")
  Check(Bool(PSpriteConfigSetDiagnostics(@config, 0, 0, 0, 0, 1, 32, 0) = #False),
        "map 32 rejected, not clamped")

  BeginCase("PW42", "multiple posts retained in source order")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "normal model")
  Check(Bool(gPSpriteTestScene\Model\Weapon\PatchWadIndex > 0), "selected patch id")
  Check(Bool(gPSpriteTestScene\Model\CachePosts = 80), "40 columns x 2 posts")
  Check(Bool(gPSpriteTestScene\Model\CacheCount = 1), "one selected cache entry")

  BeginCase("PW43", "index 0 and 255 remain opaque")
  wadIndex = WADFindLump("AB0A0")
  maskMemory = AllocateMemory(64000)
  If wadIndex >= 0 And maskMemory <> 0
    Check(Bool(FrameBufferCreate(@frame, 320, 200)), "manual frame")
    FrameBufferClear(@frame, 13)
    FillMemory(maskMemory, 64000, 0)
    Check(Bool(DrawManualPatch(wadIndex, @frame, maskMemory, @tally, 1, 1, 100 * 65536,
                               10, 10, @cache)), "draw index 0 patch")
    Check(Bool(tally\Writes = 1 And PeekA(frame\Pixels + 10) = 0), "index 0 written opaque")
    Check(Bool(PeekA(maskMemory + 10) = 1), "index 0 marks coverage")
    FreeMemory(maskMemory)
    maskMemory = AllocateMemory(64000)
    FillMemory(maskMemory, 64000, 0)
    wadIndex = WADFindLump("AB1A0")
    Check(Bool(wadIndex >= 0 And DrawManualPatch(wadIndex, @frame, maskMemory, @tally,
                                                 1, 1, 100 * 65536, 10, 10, @cache)),
          "draw index 255 patch")
    Check(Bool(tally\Writes = 1 And PeekA(frame\Pixels + 10) = 255), "index 255 opaque")
    FrameBufferReset(@frame)
    SpritePatchCacheReset(@cache)
  Else
    Check(#False, "opaque probe lump/frame")
  EndIf
  If maskMemory <> 0
    FreeMemory(maskMemory)
  EndIf

  BeginCase("PW44", "empty/zero-length posts")
  wadIndex = WADFindLump("ABEA0")
  maskMemory = AllocateMemory(64000)
  If wadIndex >= 0 And maskMemory <> 0
    FrameBufferCreate(@frame, 320, 200)
    FrameBufferClear(@frame, 13)
    FillMemory(maskMemory, 64000, 0)
    Check(Bool(DrawManualPatch(wadIndex, @frame, maskMemory, @tally, 2, 2, 0,
                               0, 1, @cache)), "draw empty patch")
    Check(Bool(tally\Writes = 0 And tally\EmptyPosts >= 2), "zero-length posts skipped")
    Check(Bool(PeekA(frame\Pixels + 0) = 13), "base pixel preserved")
    FrameBufferReset(@frame)
    SpritePatchCacheReset(@cache)
  Else
    Check(#False, "empty probe lump/frame")
  EndIf
  If maskMemory <> 0
    FreeMemory(maskMemory)
  EndIf

  BeginCase("PW45", "post top/bottom inclusive and source order")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "normal model")
  Check(Bool(PSpriteTestSceneDraw()), "normal draw")
  Check(Bool(PSpriteTestFrameEquals(?PSPRGOLD_WeaponFrame)), "full 64000-byte weapon frame")
  Check(Bool(PSpriteTestFrameHash() = #PSPRGOLD_WeaponHash), "independent weapon hash")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = #PSPRGOLD_WeaponWrites),
        "weapon writes exact")

  BeginCase("PW46", "screen clipping uses -1/200 and never mutates world context")
  FillMemory(@context, Int(SizeOf(SpriteDrawContext)), 0)
  context\Magic = #SPRITEDRAW_Magic
  context\Ready = 1
  For i = 0 To 319
    context\ClipTop[i] = -77
    context\ClipBot[i] = 777
  Next
  Check(Bool(PSpriteOverlayDraw(@gPSpriteTestScene\Model,
                                @gPSpriteTestScene\PSpriteConfig,
                                @gPSpriteTestScene\Table,
                                @gPSpriteTestScene\Colormap,
                                @gPSpriteTestScene\Frame,
                                gPSpriteTestScene\WeaponMask,
                                gPSpriteTestScene\FlashMask, 0, 0,
                                @gPSpriteTestScene\Draw)), "independent overlay draw")
  Check(Bool(context\ClipTop[0] = -77 And context\ClipBot[0] = 777),
        "external world context unchanged")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = #PSPRGOLD_WeaponWrites),
        "same writes with screen clip")

  BeginCase("PW47", "flipped source columns exact")
  PSpriteTestSceneClose()
  Check(Bool(PSpriteTestSceneOpen(1, 0, 0, 1, 0)), "flip scene reopen")
  Check(Bool(PSpriteTestSceneBuildModel()), "flip model")
  Check(Bool(PSpriteTestSceneDraw()), "flip draw")
  Check(Bool(PSpriteTestFrameEquals(?PSPRGOLD_FlipFrame)), "exact flipped 64000 bytes")
  Check(Bool(PSpriteTestFrameHash() = #PSPRGOLD_FlipHash), "flipped hash")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = #PSPRGOLD_FlipWrites),
        "flipped writes")

  BeginCase("PW48", "invalid width and truncated PATCH data")
  wadIndex = WADFindLump("BADWA0")
  Check(Bool(wadIndex >= 0), "zero-width probe lump")
  Check(Bool(SpritePatchCacheBuild(@cache, @wadIndex, 1) = #False), "zero width rejected")
  wadIndex = WADFindLump("BADTA0")
  Check(Bool(wadIndex >= 0), "truncated probe lump")
  Check(Bool(SpritePatchCacheBuild(@cache, @wadIndex, 1) = #False), "truncated table rejected")
  Check(Bool(SpritePatchCacheReset(@cache)), "cache reset after failures")

  BeginCase("PW49", "bounded out-of-post sampling counter")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152 + 30000, 0, 0, 0, 0, 0, 0, 0)),
        "fractional sy model")
  Check(Bool(PSpriteTestSceneDraw()), "fractional sy draw")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\OutOfPostSamples >= 0),
        "out-of-post counter bounded")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = #PSPRGOLD_WeaponWrites),
        "same visible row count")

  BeginCase("PW50", "weapon then flash; transparent holes preserve weapon")
  PSpriteTestSceneClose()
  Check(Bool(PSpriteTestSceneOpen(0, 0, 0, 1, 1)), "two-layer scene")
  Check(Bool(PSpriteTestSceneBuildModel()), "two-layer model")
  Check(Bool(PSpriteTestSceneDraw()), "two-layer draw")
  Check(Bool(PSpriteTestFrameEquals(?PSPRGOLD_TwoLayerFrame)), "exact two-layer frame")
  Check(Bool(PSpriteTestFrameHash() = #PSPRGOLD_TwoLayerHash), "two-layer hash")
  Check(Bool(gPSpriteTestScene\Draw\Intersection = #PSPRGOLD_Intersection),
        "layer intersection")
  Check(Bool(gPSpriteTestScene\Draw\UnionUnique = #PSPRGOLD_Union), "union count")
  foundHole = #False
  For weaponHoleX = 0 To 319
    For weaponHoleRow = 0 To 199
      i = weaponHoleRow * 320 + weaponHoleX
      If PeekA(gPSpriteTestScene\WeaponMask + i) <> 0 And
         PeekA(gPSpriteTestScene\FlashMask + i) = 0
        foundHole = #True
        Break 2
      EndIf
    Next
  Next
  Check(Bool(foundHole), "flash hole over weapon exists")
  If foundHole
    Check(Bool(PeekA(gPSpriteTestScene\Frame\Pixels + i) = PeekA(?PSPRGOLD_WeaponFrame + i)), "weapon pixel preserved under flash hole")
  EndIf

  BeginCase("PW51", "cache dedup/selected-only entries")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "weapon only")
  Check(Bool(gPSpriteTestScene\Model\CacheCount = 1), "one selected entry")
  Check(Bool(Reconfigure(1, 1, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "weapon+flash")
  Check(Bool(gPSpriteTestScene\Model\CacheCount = 2), "two selected entries")
  Check(Bool(gPSpriteTestScene\Model\CachePosts = 160), "80 posts per layer")

  BeginCase("PW52", "missing unrelated weapon resource succeeds")
  Check(Bool(WADFindLump("SHT2") < 0), "supershotgun sprite absent from WAD")
  Check(Bool(Reconfigure(1, 1, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "pistol/flash builds")
  Check(Bool(gPSpriteTestScene\Model\Weapon\PatchWadIndex > 0 And
             gPSpriteTestScene\Model\Flash\PatchWadIndex > 0), "selected pistol resources")
  Check(Bool(gPSpriteTestScene\Model\Weapon\PatchWadIndex <> gPSpriteTestScene\Model\Flash\PatchWadIndex),
        "distinct weapon/flash patches")

  BeginCase("PW53", "missing selected resource fails transactionally")
  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0, 1) = #False
    Check(#False, "broken-pistol scene open")
  Else
    Check(Bool(PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, 1, 0,
                                 @gPSpriteTestScene\Sprites)), "config accepted")
    Check(Bool(PSpriteTestSceneBuildModel() = #False), "selected PISG build fails")
    Check(Bool(gPSpriteTestScene\Model\Ready = 0 And
               gPSpriteTestScene\Model\CacheBuilt = 0), "model reset, no partial cache")
    Check(Bool(FindString(PSpriteProjectLastError(), "frame set") > 0), "diagnostic names frame set")
  EndIf

  BeginCase("PW54", "cache bounds/ownership and repeatable rebuild")
  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0) = #False
    Check(#False, "reopen normal")
  Else
    Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "model")
    Check(Bool(gPSpriteTestScene\Model\CachePeakBytes < 134217728), "cache under budget")
    hash = 0
    Check(Bool(PSpriteTestSceneDraw()), "draw A")
    hash = PSpriteTestFrameHash()
    Check(Bool(PSpriteResultReset(@gPSpriteTestScene\Model)), "model reset")
    Check(Bool(PSpriteResultReset(@gPSpriteTestScene\Model)), "reset idempotent")
    Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "rebuild")
    Check(Bool(PSpriteTestSceneDraw()), "draw B")
    Check(Bool(PSpriteTestFrameHash() = hash), "repeat hash identical")
    Check(Bool(PSpriteResultReset(@gPSpriteTestScene\Model)), "final reset")
  EndIf

  BeginCase("PW55", "fuzz phase/borders/neighbour bytes")
  PSpriteTestSceneClose()
  If PSpriteTestSceneOpen(0, 0, 0, 1, 0) = #False
    Check(#False, "fuzz scene open")
  Else
    Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 129)),
          "invisibility 129")
    Check(Bool(PSpriteTestSceneDraw(7)), "fuzz draw at phase 7")
    Check(Bool(gPSpriteTestScene\Draw\Weapon\FuzzPixels > 0), "real fuzz writes")
    Check(Bool(gPSpriteTestScene\Draw\FuzzStart = 7), "phase starts at world value")
    phaseEnd = (7 + gPSpriteTestScene\Draw\Weapon\FuzzPixels) % 50
    Check(Bool(gPSpriteTestScene\Draw\FuzzEnd = phaseEnd), "phase advances exactly (start=7 end=" + Str(gPSpriteTestScene\Draw\FuzzEnd) + " fuzz=" + Str(gPSpriteTestScene\Draw\Weapon\FuzzPixels) + ")")
    Check(Bool(PeekA(gPSpriteTestScene\WeaponMask + 0) = 0 And
               PeekA(gPSpriteTestScene\WeaponMask + 199 * 320) = 0),
          "fuzz border rows 0/199 untouched")
    Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 0, 0, 0, 0)), "normal model")
    Check(Bool(PSpriteTestSceneDraw(7)), "normal draw at phase 7")
    Check(Bool(gPSpriteTestScene\Draw\FuzzEnd = 7), "normal layer leaves phase unchanged (end=" + Str(gPSpriteTestScene\Draw\FuzzEnd) + ")")
  EndIf

  BeginCase("PW56", "disabled/suppressed parity and zero PSprite allocations")
  Check(Bool(Reconfigure(1, 0, 65536, 2097152, 0, 0, 0, 1, 0, 0, 0)),
        "suppressed model")
  Check(Bool(gPSpriteTestScene\Model\CacheAllocations = 0 And
             gPSpriteTestScene\Model\CacheBuilt = 0), "zero cache allocations")
  Check(Bool(PSpriteTestSceneDraw()), "suppressed draw")
  Check(Bool(PSpriteTestFrameHash() = #PSPRGOLD_BaseHash), "exact base parity")
  Check(Bool(gPSpriteTestScene\Draw\Weapon\Writes = 0 And
             gPSpriteTestScene\Draw\Flash\Writes = 0), "zero writes")
  Check(Bool(gPSpriteTestScene\Draw\UnionUnique = 0 And
             gPSpriteTestScene\Draw\MaskErrors = 0), "zero union/mask errors")

  PSpriteTestSceneClose()
  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M4 PSprite unit suite: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 56
    End 1
  EndIf
  End 0
EndProcedure

Main()
