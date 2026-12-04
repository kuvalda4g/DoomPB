; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-05 static player-weapon PSprites: model, source-derived selection and the
; R_DrawPSprite fixed-point projection. This module performs no pixel writes and
; owns no WAD payload pointers. It resolves exactly two ordered slots
; (ps_weapon, ps_flash), copies state metadata, reads only the selected raw PATCH
; header/cache while the WAD is open, and leaves drawing to PSpriteDraw.pbi.
;
; Source correspondence (Linux Doom 1.10):
;   - p_pspr.h psprnum_t/pspdef_t, NUMPSPRITES=2, FF_FULLBRIGHT/FF_FRAMEMASK;
;   - d_items.c weaponinfo[] five state ids; S_NULL is inactive, stored as -1;
;   - r_things.c R_DrawPSprite slot zero, signed PATCH offsets, half-unit
;     texturemid, pspritescale/pspriteiscale and FF_FULLBRIGHT/fixedcolormap/
;     invisibility precedence;
;   - r_things.c R_DrawPlayerSprites player-sector light row MAXLIGHTSCALE-1;
;   - r_things.c BASEYCENTER=100; r_main.c R_ExecuteSetViewSize sets
;     centerxfrac/centeryfrac, psprite scales and projection.
;
; The preview chooses a settled ready state (sx=FRACUNIT, sy=32*FRACUNIT),
; zero bob/extralight and no simulation. It does not run P_SetPsprite, weapon
; actions, tics, ammo, inventory, switching, attacks or sound.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PSPRITEPROJECT_PBI, #PB_Constant) = 0

#DOOMPB_PSPRITEPROJECT_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Graphics/Sprite.pbi"
XIncludeFile "../Map/MapLevel.pbi"
XIncludeFile "../Game/WeaponVisualDefs.pbi"
XIncludeFile "Projection.pbi"
XIncludeFile "WallLighting.pbi"
XIncludeFile "WallView.pbi"
XIncludeFile "RenderMain.pbi"
XIncludeFile "SpritePatchCache.pbi"
XIncludeFile "SpriteDraw.pbi"

#PSPRITE_ConfigMagic = $50534331
#PSPRITE_ResultMagic = $50535231
#PSPRITE_SlotWeapon = 0
#PSPRITE_SlotFlash = 1
#PSPRITE_SlotCount = 2
#PSPRITE_WeaponTop = 32 * #FRACUNIT
#PSPRITE_DefaultSX = #FRACUNIT
#PSPRITE_DefaultSY = #PSPRITE_WeaponTop
#PSPRITE_CenterXFixed = #PROJ_CENTERXFIXED
#PSPRITE_CenterY = #PROJ_CENTERY
#PSPRITE_CenterYFixed = #PROJ_CENTERYFIXED
#PSPRITE_ViewWidth = #PROJ_VIEWWIDTH
#PSPRITE_ViewHeight = #PROJ_VIEWHEIGHT
#PSPRITE_LightScaleIndex = #LIGHT_MAXLIGHTSCALE - 1
#PSPRITE_LightLevels = #LIGHT_LEVELS
#PSPRITE_LightSegShift = #LIGHT_SEGSHIFT
#PSPRITE_FuzzMap = 6
#PSPRITE_MaxRequests = 2
#PSPRITE_FullbrightBit = $8000
#PSPRITE_FrameMask = $7FFF

#PSPRITE_RejectNone = 0
#PSPRITE_RejectRight = 1
#PSPRITE_RejectLeft = 2
#PSPRITE_RejectEmpty = 3

Structure PSpriteRenderConfig
  Magic.l
  Ready.l
  Enabled.l
  WeaponId.l
  FlashEnabled.l
  *Catalog.SpriteCatalog
  ; Settled ready-state coordinates (signed 16.16). Public mode keeps the source
  ; A_WeaponReady bob=0 values; tests may supply deterministic synthetic values.
  SX.l
  SY.l
  ; Renderer-only diagnostic branches. The CLI keeps all of these canonical:
  ; extra light 0, camera-sector light, viewangleoffset 0, no fixed colormap,
  ; invisibility 0. They are not gameplay powers.
  ExtraLight.l
  UseSectorLightOverride.l
  SectorLightOverride.l
  ViewAngleOffset.l
  FixedColormapEnabled.l
  FixedColormap.l
  Invisibility.l
  ; Synthetic-only active/inactive controls for renderer branch coverage.
  WeaponInactive.l
  FlashOnly.l
  ; Internal test-only late-failure stage; the CLI never sets this.
  TestFailureStage.l
  ; Internal test-only ordered fuzz-write probe; null in normal rendering.
  *FuzzProbe.SpriteFuzzProbe
EndStructure

Structure PSpriteSlot
  Active.l
  SlotIndex.l
  StateId.l
  SpriteIndex.l
  SpriteChars.l
  FrameIndex.l
  FrameRaw.l
  Fullbright.l
  Tics.l
  SX.l
  SY.l
  PatchWadIndex.l
  PatchSlot.l
  Width.l
  Height.l
  LeftOffset.l
  TopOffset.l
  Flip.l
  X1Raw.l
  X2Raw.l
  X1.l
  X2.l
  Scale.l
  Xiscale.l
  StartFrac.l
  TextureMid.l
  LightNum.l
  LightMap.l
  Shadow.l
  Visible.l
  RejectReason.l
EndStructure

Structure PSpriteRenderResult
  Magic.l
  Ready.l
  Enabled.l
  Suppressed.l
  WeaponId.l
  FlashEnabled.l
  ActiveSlotCount.l
  Weapon.PSpriteSlot
  Flash.PSpriteSlot
  Cache.SpritePatchCache
  Sector.l
  SectorLight.l
  LightNum.l
  ExtraLight.l
  FixedColormap.l
  Invisibility.l
  FuzzActive.l
  CacheBuilt.l
  CacheCount.l
  CachePosts.l
  CacheColumnBytes.q
  CachePostBytes.q
  CacheDataBytes.q
  CachePeakBytes.q
  CacheAllocations.l
  Allocations.l
EndStructure

Global gPSpriteProject_LastError.s = ""

Procedure PSpriteProjectSetError(Message.s)
  gPSpriteProject_LastError = Message
EndProcedure

Procedure.s PSpriteProjectLastError()
  ProcedureReturn gPSpriteProject_LastError
EndProcedure

Procedure.i PSpriteConfigIsValid(*Config.PSpriteRenderConfig)
  ProcedureReturn Bool(*Config <> 0 And *Config\Magic = #PSPRITE_ConfigMagic And
                        *Config\Ready <> 0)
EndProcedure

Procedure.i PSpriteResultIsValid(*Result.PSpriteRenderResult)
  ProcedureReturn Bool(*Result <> 0 And *Result\Magic = #PSPRITE_ResultMagic)
EndProcedure

Procedure.i PSpriteResultReset(*Result.PSpriteRenderResult)
  If *Result = 0
    PSpriteProjectSetError("PSprite result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Result\Magic = #PSPRITE_ResultMagic
    SpritePatchCacheReset(@*Result\Cache)
  ElseIf *Result\Magic <> 0
    PSpriteProjectSetError("PSprite result has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Result, Int(SizeOf(PSpriteRenderResult)), 0)
  *Result\Magic = #PSPRITE_ResultMagic
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

; Public/static configuration. WeaponId 8 (supershotgun) is rejected here,
; before any sprite catalog/PATCH/WAD access. A flash request for a weapon whose
; source flashstate is S_NULL is rejected with an explicit diagnostic.
Procedure.i PSpriteConfigInit(*Config.PSpriteRenderConfig, WeaponId.l,
                              FlashEnabled.i, *Catalog.SpriteCatalog)
  Protected def.WeaponVisualDef
  Protected state.WeaponVisualStateDef

  If *Config = 0
    PSpriteProjectSetError("PSprite config pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Config\Magic <> 0 And *Config\Magic <> #PSPRITE_ConfigMagic
    PSpriteProjectSetError("PSprite config has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If WeaponId < 0 Or WeaponId >= WeaponVisualDefsWeaponCount()
    PSpriteProjectSetError("PSprite weapon id is outside the source table: " + Str(WeaponId) + ".")
    ProcedureReturn #False
  EndIf
  If WeaponVisualDefsGetWeapon(WeaponId, @def) = #False
    PSpriteProjectSetError("PSprite weapon lookup failed: " + WeaponVisualDefsLastError())
    ProcedureReturn #False
  EndIf
  If def\UltimateDoom = 0
    PSpriteProjectSetError("PSprite weapon '" + WeaponVisualDefsWeaponName(WeaponId) +
                           "' is Doom II only and is unavailable in Ultimate Doom mode.")
    ProcedureReturn #False
  EndIf
  If FlashEnabled <> 0
    If def\FlashState < 0
      PSpriteProjectSetError("Weapon '" + WeaponVisualDefsWeaponName(WeaponId) +
                             "' has S_NULL flashstate; --weapon-flash is invalid.")
      ProcedureReturn #False
    EndIf
    If WeaponVisualDefsGetState(def\FlashState, @state) = #False
      PSpriteProjectSetError("Weapon flash state lookup failed: " +
                             WeaponVisualDefsLastError())
      ProcedureReturn #False
    EndIf
  EndIf
  If FlashEnabled <> 0 And (*Catalog = 0 Or *Catalog\Magic <> #SPRITE_CatalogMagic)
    PSpriteProjectSetError("PSprite flash preview requires an initialized sprite catalog.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Config, Int(SizeOf(PSpriteRenderConfig)), 0)
  *Config\Magic = #PSPRITE_ConfigMagic
  *Config\Ready = 1
  *Config\Enabled = 1
  *Config\WeaponId = WeaponId
  *Config\FlashEnabled = Bool(FlashEnabled <> 0)
  *Config\Catalog = *Catalog
  *Config\SX = #PSPRITE_DefaultSX
  *Config\SY = #PSPRITE_DefaultSY
  *Config\ExtraLight = 0
  *Config\UseSectorLightOverride = 0
  *Config\SectorLightOverride = 0
  *Config\ViewAngleOffset = 0
  *Config\FixedColormapEnabled = 0
  *Config\FixedColormap = 0
  *Config\Invisibility = 0
  *Config\WeaponInactive = 0
  *Config\FlashOnly = 0
  *Config\TestFailureStage = 0
  *Config\FuzzProbe = 0
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteConfigSetPosition(*Config.PSpriteRenderConfig, SX.l, SY.l)
  If PSpriteConfigIsValid(*Config) = #False
    PSpriteProjectSetError("PSprite config is not initialized.")
    ProcedureReturn #False
  EndIf
  *Config\SX = SX
  *Config\SY = SY
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

; Internal/renderer-only diagnostic branches. map indexes 0..31 are supported;
; vanilla's special inverse map 32+ is deliberately deferred with an explicit
; rejection rather than being silently clamped.
Procedure.i PSpriteConfigSetDiagnostics(*Config.PSpriteRenderConfig,
                                       ExtraLight.l,
                                       UseSectorLightOverride.l,
                                       SectorLightOverride.l,
                                       ViewAngleOffset.l,
                                       FixedColormapEnabled.l,
                                       FixedColormap.l,
                                       Invisibility.l)
  If PSpriteConfigIsValid(*Config) = #False
    PSpriteProjectSetError("PSprite config is not initialized.")
    ProcedureReturn #False
  EndIf
  If ExtraLight < -16 Or ExtraLight > 16
    PSpriteProjectSetError("PSprite diagnostic extralight is outside -16..16.")
    ProcedureReturn #False
  EndIf
  If UseSectorLightOverride <> 0 And
     (SectorLightOverride < -32768 Or SectorLightOverride > 32767)
    PSpriteProjectSetError("PSprite diagnostic sector light is outside the signed 16-bit source domain.")
    ProcedureReturn #False
  EndIf
  If FixedColormapEnabled <> 0 And (FixedColormap < 0 Or FixedColormap > 31)
    PSpriteProjectSetError("PSprite fixed colormap is outside the supported 0..31 range; " +
                           "the vanilla special map 32+ inverse branch is deferred.")
    ProcedureReturn #False
  EndIf
  If Invisibility < 0
    PSpriteProjectSetError("PSprite invisibility counter cannot be negative.")
    ProcedureReturn #False
  EndIf
  *Config\ExtraLight = ExtraLight
  *Config\UseSectorLightOverride = Bool(UseSectorLightOverride <> 0)
  *Config\SectorLightOverride = SectorLightOverride
  *Config\ViewAngleOffset = ViewAngleOffset
  *Config\FixedColormapEnabled = Bool(FixedColormapEnabled <> 0)
  *Config\FixedColormap = FixedColormap
  *Config\Invisibility = Invisibility
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteConfigSetLayerControl(*Config.PSpriteRenderConfig,
                                         WeaponInactive.l, FlashOnly.l)
  If PSpriteConfigIsValid(*Config) = #False
    PSpriteProjectSetError("PSprite config is not initialized.")
    ProcedureReturn #False
  EndIf
  If FlashOnly <> 0 And *Config\FlashEnabled = 0
    PSpriteProjectSetError("PSprite synthetic flash-only mode requires flash to be enabled.")
    ProcedureReturn #False
  EndIf
  If FlashOnly <> 0 And WeaponInactive = 0
    PSpriteProjectSetError("PSprite synthetic flash-only mode requires the weapon slot inactive.")
    ProcedureReturn #False
  EndIf
  *Config\WeaponInactive = Bool(WeaponInactive <> 0)
  *Config\FlashOnly = Bool(FlashOnly <> 0)
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteLowAdd(A.l, B.l)
  ProcedureReturn FixedWrap32Low(Int(A) + Int(B))
EndProcedure

Procedure.i PSpriteLowSub(A.l, B.l)
  ProcedureReturn FixedWrap32Low(Int(A) - Int(B))
EndProcedure

; Resolve one weapon state to its absolute sprite PATCH and frame metadata.
; No action pointer or tic transition is read.
Procedure.i PSpriteResolveState(*Catalog.SpriteCatalog, *State.WeaponVisualStateDef,
                                *Slot.PSpriteSlot)
  Protected frameSet.SpriteFrameSet
  Protected name.s
  Protected wadIndex.l = 0
  Protected flip.l = 0
  Protected header.SpritePatchHeader

  name = WeaponVisualSpriteName(*State)
  If SpriteBuildFrames(*Catalog, name, @frameSet) = #False
    PSpriteProjectSetError("PSprite sprite frame set '" + name + "' failed: " +
                           SpriteLastError())
    ProcedureReturn #False
  EndIf
  If SpriteFrameGet(@frameSet, *State\FrameIndex, 1, @wadIndex, @flip) = #False
    PSpriteProjectSetError("PSprite rotation slot 1 (source slot 0) failed: " +
                           SpriteLastError())
    SpriteFrameSetReset(@frameSet)
    ProcedureReturn #False
  EndIf
  SpriteFrameSetReset(@frameSet)
  If wadIndex <= 0
    PSpriteProjectSetError("PSprite state '" + WeaponVisualDefsStateName(*State\StateId) +
                           "' resolved an invalid absolute WAD index.")
    ProcedureReturn #False
  EndIf
  If SpritePatchReadHeader(wadIndex, @header) = #False
    PSpriteProjectSetError("PSprite selected PATCH header failed: " +
                           SpritePatchCacheLastError())
    ProcedureReturn #False
  EndIf

  *Slot\Active = 1
  *Slot\StateId = *State\StateId
  *Slot\SpriteIndex = *State\SpriteIndex
  *Slot\SpriteChars = *State\SpriteChars
  *Slot\FrameIndex = *State\FrameIndex
  *Slot\FrameRaw = *State\FrameRaw
  *Slot\Fullbright = *State\Fullbright
  *Slot\Tics = *State\Tics
  *Slot\PatchWadIndex = wadIndex
  *Slot\Width = header\Width
  *Slot\Height = header\Height
  *Slot\LeftOffset = header\LeftOffset
  *Slot\TopOffset = header\TopOffset
  *Slot\Flip = flip
  *Slot\Visible = 1
  *Slot\RejectReason = #PSPRITE_RejectNone
  gPSpriteProject_LastError = ""
  ProcedureReturn #True
EndProcedure

; Exact R_DrawPSprite geometry for one slot. Signed PATCH offsets and low-32
; wrapping are preserved. Slot zero is always selected (rotation 1 in the PB
; Sprite API) and flip is honoured; no camera heading/tz/xscale participates.
Procedure.i PSpriteProjectSlot(*Slot.PSpriteSlot, Scale.l, IScale.l,
                               *Config.PSpriteRenderConfig)
  Protected tx.l
  Protected widthFixed.l
  Protected x1raw.l
  Protected x2raw.l
  Protected x1.l
  Protected x2.l
  Protected startFrac.l
  Protected xiscale.l
  Protected topFixed.l
  Protected textureMid.l
  Protected delta.l
  Protected sum.l

  If *Slot = 0 Or *Slot\Active = 0 Or *Config = 0
    PSpriteProjectSetError("PSprite projection requires an active slot and config.")
    ProcedureReturn #False
  EndIf
  If Scale <= 0 Or IScale <= 0
    PSpriteProjectSetError("PSprite pspritescale/pspriteiscale must be positive.")
    ProcedureReturn #False
  EndIf

  tx = PSpriteLowSub(*Config\SX, 160 * #FRACUNIT)
  tx = PSpriteLowSub(tx, FixedWrap32Low(Int(*Slot\LeftOffset) << #FRACBITS))
  sum = PSpriteLowAdd(#PSPRITE_CenterXFixed, FixedMul(tx, Scale))
  x1raw = sum >> #FRACBITS
  If x1raw >= #PSPRITE_ViewWidth
    *Slot\X1Raw = x1raw
    *Slot\X2Raw = x1raw - 1
    *Slot\Visible = 0
    *Slot\RejectReason = #PSPRITE_RejectRight
    ProcedureReturn #True
  EndIf
  widthFixed = FixedWrap32Low(Int(*Slot\Width) << #FRACBITS)
  tx = PSpriteLowAdd(tx, widthFixed)
  sum = PSpriteLowAdd(#PSPRITE_CenterXFixed, FixedMul(tx, Scale))
  x2raw = (sum >> #FRACBITS) - 1
  *Slot\X1Raw = x1raw
  *Slot\X2Raw = x2raw
  If x2raw < 0
    *Slot\Visible = 0
    *Slot\RejectReason = #PSPRITE_RejectLeft
    ProcedureReturn #True
  EndIf
  If x1raw < 0
    x1 = 0
  Else
    x1 = x1raw
  EndIf
  If x2raw >= #PSPRITE_ViewWidth
    x2 = #PSPRITE_ViewWidth - 1
  Else
    x2 = x2raw
  EndIf
  If x1 > x2
    *Slot\Visible = 0
    *Slot\RejectReason = #PSPRITE_RejectEmpty
    ProcedureReturn #True
  EndIf
  *Slot\X1 = x1
  *Slot\X2 = x2
  *Slot\Scale = Scale

  If *Slot\Flip <> 0
    startFrac = PSpriteLowSub(widthFixed, 1)
    xiscale = PSpriteLowSub(0, IScale)
  Else
    startFrac = 0
    xiscale = IScale
  EndIf
  If x1 > x1raw
    delta = PSpriteLowSub(x1, x1raw)
    startFrac = PSpriteLowAdd(startFrac, FixedWrap32Low(Int(xiscale) * Int(delta)))
  EndIf
  *Slot\StartFrac = startFrac
  *Slot\Xiscale = xiscale

  topFixed = FixedWrap32Low(Int(*Slot\TopOffset) << #FRACBITS)
  textureMid = PSpriteLowAdd(#PSPRITE_CenterYFixed, #FRACUNIT / 2)
  textureMid = PSpriteLowSub(textureMid, PSpriteLowSub(*Config\SY, topFixed))
  *Slot\TextureMid = textureMid
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteFindCacheSlot(*Cache.SpritePatchCache, WadIndex.l)
  Protected i.l
  Protected *entry.SpritePatchEntry

  For i = 0 To *Cache\Count - 1
    *entry = SpritePatchCacheEntryPtr(*Cache, i)
    If *entry <> 0 And *entry\WadIndex = WadIndex
      ProcedureReturn i
    EndIf
  Next
  ProcedureReturn -1
EndProcedure

Procedure.i PSpritePickLightMap(*Config.PSpriteRenderConfig, *Slot.PSpriteSlot,
                                *Table.WallScalelightTable, LightNum.l)
  If *Slot\Shadow <> 0
    *Slot\LightMap = #PSPRITE_FuzzMap
    ProcedureReturn #True
  EndIf
  If *Config\FixedColormapEnabled <> 0
    *Slot\LightMap = *Config\FixedColormap
    ProcedureReturn #True
  EndIf
  If *Slot\Fullbright <> 0
    *Slot\LightMap = 0
    ProcedureReturn #True
  EndIf
  If WallLightingTableMapIndexChecked(*Table, LightNum, #PSPRITE_LightScaleIndex,
                                      @*Slot\LightMap) = #False
    PSpriteProjectSetError("PSprite light-row lookup failed: " + WallLightingLastError())
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

; Build the static two-slot model and the raw selected-PATCH cache. Must be
; called with the WAD open. On any diagnostic failure the result is reset and no
; partial slot/cache state is published.
Procedure.i PSpriteRenderBuild(*Config.PSpriteRenderConfig, *Level.MapLevel,
                               *View.WallView, *Table.WallScalelightTable,
                               *Colormap.ColormapSet,
                               *Result.PSpriteRenderResult)
  Protected def.WeaponVisualDef
  Protected weaponState.WeaponVisualStateDef
  Protected flashState.WeaponVisualStateDef
  Protected cameraX.l = 0
  Protected cameraY.l = 0
  Protected heading.q = 0
  Protected viewZ.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected lightLevel.l = 0
  Protected sectorLight.l = 0
  Protected lightNum.l = 0
  Protected scale.l
  Protected iscale.l
  Protected width.l = 0
  Protected viewHeight.l = 0
  Protected centerX.l = 0
  Protected centerY.l = 0
  Protected centerXFixed.l = 0
  Protected centerYFixed.l = 0
  Protected projectionFixed.l = 0
  Protected focal.l = 0
  Protected fov.l = 0
  Protected Dim requests.l(#PSPRITE_MaxRequests - 1)
  Protected requestCount.l = 0
  Protected i.l
  Protected cacheSlot.l
  Protected wadIndex.l
  Protected savedBuildError.s

  If *Result = 0
    PSpriteProjectSetError("PSprite render build: result pointer is null.")
    ProcedureReturn #False
  EndIf
  If PSpriteResultReset(*Result) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigIsValid(*Config) = #False
    PSpriteProjectSetError("PSprite render build: config is not ready.")
    ProcedureReturn #False
  EndIf
  *Result\Enabled = 1
  *Result\WeaponId = *Config\WeaponId
  *Result\FlashEnabled = *Config\FlashEnabled
  *Result\ExtraLight = *Config\ExtraLight
  *Result\FixedColormap = *Config\FixedColormap
  *Result\Invisibility = *Config\Invisibility

  ; Source R_DrawMasked draws PSprites only when viewangleoffset is zero. A
  ; nonzero value suppresses both slots before any catalog/PATCH/lump work.
  If *Config\ViewAngleOffset <> 0
    *Result\Suppressed = 1
    *Result\Ready = 1
    gPSpriteProject_LastError = ""
    ProcedureReturn #True
  EndIf

  If *Level = 0 Or MapLevelIsReady(*Level) = #False
    PSpriteProjectSetError("PSprite render build: map level is not ready.")
    Goto PSpriteBuildFailure
  EndIf
  If *View = 0 Or WallViewIsValid(*View) = #False
    PSpriteProjectSetError("PSprite render build: wall view is not ready.")
    Goto PSpriteBuildFailure
  EndIf
  If *Table = 0 Or WallScalelightTableIsValid(*Table) = #False
    PSpriteProjectSetError("PSprite render build: wall scalelight table is not ready.")
    Goto PSpriteBuildFailure
  EndIf
  If *Colormap = 0 Or *Colormap\Magic <> #COLORMAP_Magic
    PSpriteProjectSetError("PSprite render build: COLORMAP is not ready.")
    Goto PSpriteBuildFailure
  EndIf
  If *Config\Catalog = 0 Or *Config\Catalog\Magic <> #SPRITE_CatalogMagic
    PSpriteProjectSetError("PSprite render build: sprite catalog is not initialized.")
    Goto PSpriteBuildFailure
  EndIf
  If WADIsOpen() = #False
    PSpriteProjectSetError("PSprite render build: no WAD is open.")
    Goto PSpriteBuildFailure
  EndIf
  If WeaponVisualDefsGetWeapon(*Config\WeaponId, @def) = #False
    PSpriteProjectSetError("PSprite render build weapon lookup failed: " +
                           WeaponVisualDefsLastError())
    Goto PSpriteBuildFailure
  EndIf

  width = #PSPRITE_ViewWidth
  viewHeight = #PSPRITE_ViewHeight
  centerX = #PROJ_CENTERX
  centerY = #PROJ_CENTERY
  centerXFixed = #PROJ_CENTERXFIXED
  centerYFixed = #PROJ_CENTERYFIXED
  If width <> #PSPRITE_ViewWidth Or viewHeight <> #PSPRITE_ViewHeight
    PSpriteProjectSetError("PSprite render build: non-canonical 320x200 view.")
    Goto PSpriteBuildFailure
  EndIf
  scale = Int((Int(65536) * Int(width)) / #PSPRITE_ViewWidth)
  iscale = Int((Int(65536) * Int(#PSPRITE_ViewWidth)) / Int(width))
  If scale <= 0 Or iscale <= 0
    PSpriteProjectSetError("PSprite scale derivation failed.")
    Goto PSpriteBuildFailure
  EndIf

  If WallViewGet(*View, @cameraX, @cameraY, @heading, @viewZ) = #False
    PSpriteProjectSetError("PSprite render build camera read failed: " + WallViewLastError())
    Goto PSpriteBuildFailure
  EndIf
  If WallPlayerSubsectorChecked(*Level, cameraX, cameraY, @sub) = #False
    PSpriteProjectSetError("PSprite camera subsector lookup failed: " + WallRenderLastError())
    Goto PSpriteBuildFailure
  EndIf
  sector = MapLevelGetSubsectorSector(*Level, sub)
  If sector < 0
    PSpriteProjectSetError("PSprite camera sector lookup failed: " + MapLevelLastError())
    Goto PSpriteBuildFailure
  EndIf
  If MapSectorsGet(@*Level\Sectors, sector, 0, 0, @lightLevel, 0, 0) = #False
    PSpriteProjectSetError("PSprite camera sector read failed: " + MapDecodeLastError())
    Goto PSpriteBuildFailure
  EndIf
  *Result\Sector = sector
  If *Config\UseSectorLightOverride <> 0
    sectorLight = *Config\SectorLightOverride
  Else
    sectorLight = lightLevel
  EndIf
  *Result\SectorLight = sectorLight
  lightNum = (Int(sectorLight) >> #PSPRITE_LightSegShift) + Int(*Config\ExtraLight)
  If lightNum < 0
    lightNum = 0
  ElseIf lightNum >= #PSPRITE_LightLevels
    lightNum = #PSPRITE_LightLevels - 1
  EndIf
  *Result\LightNum = lightNum

  *Result\Weapon\SlotIndex = #PSPRITE_SlotWeapon
  *Result\Flash\SlotIndex = #PSPRITE_SlotFlash
  *Result\Weapon\SX = *Config\SX
  *Result\Weapon\SY = *Config\SY
  *Result\Flash\SX = *Config\SX
  *Result\Flash\SY = *Config\SY

  If *Config\WeaponInactive = 0
    If WeaponVisualDefsGetState(def\ReadyState, @weaponState) = #False
      PSpriteProjectSetError("PSprite ready-state lookup failed: " +
                             WeaponVisualDefsLastError())
      Goto PSpriteBuildFailure
    EndIf
    If PSpriteResolveState(*Config\Catalog, @weaponState, @*Result\Weapon) = #False
      Goto PSpriteBuildFailure
    EndIf
    wadIndex = *Result\Weapon\PatchWadIndex
    If requestCount < #PSPRITE_MaxRequests
      requests(requestCount) = wadIndex
      requestCount + 1
    EndIf
  EndIf
  If *Config\FlashEnabled <> 0
    If WeaponVisualDefsGetState(def\FlashState, @flashState) = #False
      PSpriteProjectSetError("PSprite flash-state lookup failed: " +
                             WeaponVisualDefsLastError())
      Goto PSpriteBuildFailure
    EndIf
    If PSpriteResolveState(*Config\Catalog, @flashState, @*Result\Flash) = #False
      Goto PSpriteBuildFailure
    EndIf
    wadIndex = *Result\Flash\PatchWadIndex
    For i = 0 To requestCount - 1
      If requests(i) = wadIndex
        Break
      EndIf
    Next
    If i >= requestCount And requestCount < #PSPRITE_MaxRequests
      requests(requestCount) = wadIndex
      requestCount + 1
    EndIf
  EndIf

  *Result\ActiveSlotCount = Bool(*Result\Weapon\Active <> 0) + Bool(*Result\Flash\Active <> 0)
  If requestCount = 0
    ; No active slot: exact base parity and no cache allocation.
    *Result\Ready = 1
    gPSpriteProject_LastError = ""
    ProcedureReturn #True
  EndIf

  If SpritePatchCacheBuild(@*Result\Cache, @requests(0), requestCount) = #False
    PSpriteProjectSetError("PSprite raw PATCH cache build failed: " +
                           SpritePatchCacheLastError())
    Goto PSpriteBuildFailure
  EndIf
  *Result\CacheBuilt = 1
  If SpritePatchCacheGetStats(@*Result\Cache, @*Result\CacheCount,
                              0, 0, 0, 0, @*Result\CachePosts,
                              @*Result\CacheColumnBytes, @*Result\CachePostBytes,
                              @*Result\CacheDataBytes, @*Result\CachePeakBytes,
                              @*Result\CacheAllocations) = #False
    PSpriteProjectSetError("PSprite cache statistics failed: " +
                           SpritePatchCacheLastError())
    Goto PSpriteBuildFailure
  EndIf

  If *Result\Weapon\Active <> 0
    cacheSlot = PSpriteFindCacheSlot(@*Result\Cache, *Result\Weapon\PatchWadIndex)
    If cacheSlot < 0
      PSpriteProjectSetError("PSprite weapon PATCH is absent from its private cache.")
      Goto PSpriteBuildFailure
    EndIf
    *Result\Weapon\PatchSlot = cacheSlot
    *Result\Weapon\Shadow = Bool(*Config\Invisibility > 4 * 32 Or
                                 (*Config\Invisibility & 8) <> 0)
    If PSpritePickLightMap(*Config, @*Result\Weapon, *Table, lightNum) = #False
      Goto PSpriteBuildFailure
    EndIf
    If PSpriteProjectSlot(@*Result\Weapon, scale, iscale, *Config) = #False
      Goto PSpriteBuildFailure
    EndIf
  EndIf
  If *Result\Flash\Active <> 0
    cacheSlot = PSpriteFindCacheSlot(@*Result\Cache, *Result\Flash\PatchWadIndex)
    If cacheSlot < 0
      PSpriteProjectSetError("PSprite flash PATCH is absent from its private cache.")
      Goto PSpriteBuildFailure
    EndIf
    *Result\Flash\PatchSlot = cacheSlot
    *Result\Flash\Shadow = Bool(*Config\Invisibility > 4 * 32 Or
                                (*Config\Invisibility & 8) <> 0)
    If PSpritePickLightMap(*Config, @*Result\Flash, *Table, lightNum) = #False
      Goto PSpriteBuildFailure
    EndIf
    If PSpriteProjectSlot(@*Result\Flash, scale, iscale, *Config) = #False
      Goto PSpriteBuildFailure
    EndIf
  EndIf

  *Result\FuzzActive = Bool(*Result\Weapon\Shadow <> 0 Or *Result\Flash\Shadow <> 0)
  *Result\Allocations = *Result\CacheAllocations + 1
  *Result\Ready = 1
  gPSpriteProject_LastError = ""
  ProcedureReturn #True

  PSpriteBuildFailure:
  savedBuildError = gPSpriteProject_LastError
  PSpriteResultReset(*Result)
  PSpriteProjectSetError(savedBuildError)
  ProcedureReturn #False
EndProcedure

CompilerEndIf
