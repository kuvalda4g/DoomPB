; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-05 PSprites raster/draw layer. Reuses the accepted raw PATCH cache and the
; exact M4-04 R_DrawVisSprite/R_DrawMaskedColumn post sampler instead of adding
; a second divergent raster path. The only renderer difference is a screen-only
; clip context (mfloorclip=200, mceilingclip=-1), no drawsegs, no world
; projection/depth/sector filtering, and slot order ps_weapon -> ps_flash.
;
; Source correspondence:
;   - r_things.c R_DrawMaskedColumn post top/bottom rounding/clipping;
;   - r_things.c R_DrawVisSprite column/row stepping and abs(xiscale);
;   - r_things.c R_DrawPSprite slot zero, texturemid, flip startfrac;
;   - r_things.c R_DrawPlayerSprites screen clip initialization and slot order;
;   - r_things.c R_DrawMasked draws PSprites after all world/masked ranges.
;
; Fuzz reuses the exact 50-entry deterministic table and phase carried from the
; world sprite pass. Inactive/normal layers never advance the phase. The preview
; resets phase once per frame; runtime vanilla keeps a global phase.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PSPRITEDRAW_PBI, #PB_Constant) = 0

#DOOMPB_PSPRITEDRAW_PBI = 1

XIncludeFile "../Graphics/FrameBuffer.pbi"
XIncludeFile "../Graphics/Colormap.pbi"
XIncludeFile "SpriteDraw.pbi"
XIncludeFile "PSpriteProject.pbi"

#PSPRITEDRAW_Magic = $50534431
#PSPRITEDRAW_Pixels = #PROJ_VIEWWIDTH * #PROJ_VIEWHEIGHT
#PSPRITEDRAW_Width = #PROJ_VIEWWIDTH
#PSPRITEDRAW_Height = #PROJ_VIEWHEIGHT
#PSPRITEDRAW_ScreenTop = -1
#PSPRITEDRAW_ScreenBottom = #PROJ_VIEWHEIGHT

Structure PSpriteLayerDraw
  Active.l
  Visible.l
  Drawn.l
  ProcessedColumns.l
  Posts.l
  PostRows.l
  Writes.l
  Unique.l
  Repeated.l
  FullbrightPixels.l
  FuzzPixels.l
  ClippedPosts.l
  EmptyPosts.l
  OffscreenRows.l
  ClampedRows.l
  OutOfPostSamples.l
EndStructure

Structure PSpriteDrawResult
  Magic.l
  Ready.l
  Enabled.l
  Suppressed.l
  Weapon.PSpriteLayerDraw
  Flash.PSpriteLayerDraw
  Intersection.l
  UnionUnique.l
  WeaponMaskCount.l
  FlashMaskCount.l
  OutsideDiff.l
  MaskErrors.l
  ChangedBytes.l
  FuzzStart.l
  FuzzEnd.l
EndStructure

Global gPSpriteDraw_LastError.s = ""

Procedure PSpriteDrawSetError(Message.s)
  gPSpriteDraw_LastError = Message
EndProcedure

Procedure.s PSpriteDrawLastError()
  ProcedureReturn gPSpriteDraw_LastError
EndProcedure

Procedure.i PSpriteDrawResultReset(*Out.PSpriteDrawResult)
  If *Out = 0
    PSpriteDrawSetError("PSprite draw result pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Out\Magic <> 0 And *Out\Magic <> #PSPRITEDRAW_Magic
    PSpriteDrawSetError("PSprite draw result has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Out, Int(SizeOf(PSpriteDrawResult)), 0)
  *Out\Magic = #PSPRITEDRAW_Magic
  gPSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure PSpriteCopyLayerTally(*Layer.PSpriteLayerDraw, *Tally.SpriteDrawTally)
  *Layer\ProcessedColumns = *Tally\ProcessedColumns
  *Layer\Posts = *Tally\Posts
  *Layer\PostRows = *Tally\PostRows
  *Layer\Writes = *Tally\Writes
  *Layer\Unique = *Tally\UniquePixels
  *Layer\Repeated = *Tally\RepeatedWrites
  *Layer\FullbrightPixels = *Tally\FullbrightPixels
  *Layer\FuzzPixels = *Tally\FuzzPixels
  *Layer\ClippedPosts = *Tally\ClippedPosts
  *Layer\EmptyPosts = *Tally\EmptyPosts
  *Layer\OffscreenRows = *Tally\OffscreenRows
  *Layer\ClampedRows = *Tally\ClampedRows
  *Layer\OutOfPostSamples = *Tally\OutOfPostSamples
EndProcedure

Procedure.i PSpriteBuildRecord(*Slot.PSpriteSlot, *Rec.SpriteVisRecord)
  If *Slot = 0 Or *Rec = 0
    PSpriteDrawSetError("PSprite draw record input is null.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Rec, Int(SizeOf(SpriteVisRecord)), 0)
  *Rec\PatchWadIndex = *Slot\PatchWadIndex
  *Rec\PatchSlot = *Slot\PatchSlot
  *Rec\Flip = *Slot\Flip
  *Rec\X1 = *Slot\X1
  *Rec\X2 = *Slot\X2
  *Rec\Scale = *Slot\Scale
  *Rec\TextureMid = *Slot\TextureMid
  *Rec\StartFrac = *Slot\StartFrac
  *Rec\Xiscale = *Slot\Xiscale
  *Rec\Width = *Slot\Width
  *Rec\Height = *Slot\Height
  *Rec\LeftOffset = *Slot\LeftOffset
  *Rec\TopOffset = *Slot\TopOffset
  *Rec\LightNum = *Slot\LightNum
  *Rec\ScaleIndex = #PSPRITE_LightScaleIndex
  *Rec\MapIndex = *Slot\LightMap
  *Rec\Fullbright = *Slot\Fullbright
  *Rec\Shadow = *Slot\Shadow
  *Rec\FrameIndex = *Slot\FrameIndex
  *Rec\Rotation = 1
  ProcedureReturn #True
EndProcedure

; Draw one active slot using the M4-04 raw post sampler. The screen context has
; no SEG geometry and no assigned silhouette masks, exactly matching
; R_DrawPlayerSprites' mfloorclip=screenheightarray/mceilingclip=negonearray.
Procedure.i PSpriteDrawSlot(*Model.PSpriteRenderResult, *Slot.PSpriteSlot,
                            *Table.WallScalelightTable, *Colormap.ColormapSet,
                            *Frame.FrameBuffer, *Mask.Byte,
                            *Context.SpriteDrawContext,
                            *Tally.SpriteDrawTally,
                            *Layer.PSpriteLayerDraw, FuzzPos.l,
                            *FuzzProbe.SpriteFuzzProbe = 0)
  Protected rec.SpriteVisRecord
  Protected *entry.SpritePatchEntry

  If *Slot\Active = 0
    ProcedureReturn #True
  EndIf
  *Layer\Active = 1
  If *Slot\Visible = 0
    ProcedureReturn #True
  EndIf
  If PSpriteBuildRecord(*Slot, @rec) = #False
    ProcedureReturn #False
  EndIf
  *entry = SpritePatchCacheEntryPtr(@*Model\Cache, *Slot\PatchSlot)
  If *entry = 0
    PSpriteDrawSetError("PSprite cache entry is unavailable: " + SpritePatchCacheLastError())
    ProcedureReturn #False
  EndIf
  If SpriteDrawTallyReset(*Tally) = #False
    PSpriteDrawSetError("PSprite tally reset failed: " + SpriteDrawLastError())
    ProcedureReturn #False
  EndIf
  *Tally\FuzzPos = FuzzPos
  If SpriteDrawVisSprite(@rec, *entry, *Slot\LightMap, *Frame, *Table, *Colormap,
                         *Mask, *Tally, *Context, *FuzzProbe) = #False
    PSpriteDrawSetError("PSprite post raster failed: " + SpriteDrawLastError())
    ProcedureReturn #False
  EndIf
  *Layer\Visible = 1
  *Layer\Drawn = 1
  PSpriteCopyLayerTally(*Layer, *Tally)
  ProcedureReturn #True
EndProcedure

; Draw ps_weapon then ps_flash into the private frame and two independent 0/1
; masks. The caller supplies the pre-overlay fuzz phase; a normal layer leaves
; it unchanged and a fuzz layer advances it deterministically.
Procedure.i PSpriteOverlayDraw(*Model.PSpriteRenderResult,
                               *Config.PSpriteRenderConfig,
                               *Table.WallScalelightTable,
                               *Colormap.ColormapSet,
                               *Frame.FrameBuffer,
                               *WeaponMask.Byte, *FlashMask.Byte,
                               WorldFuzzPos.l,
                               TestFailureStage.l,
                               *Out.PSpriteDrawResult,
                               *FuzzProbe.SpriteFuzzProbe = 0)
  Protected context.SpriteDrawContext
  Protected weaponTally.SpriteDrawTally
  Protected flashTally.SpriteDrawTally
  Protected x.l
  Protected phase.l

  PSpriteDrawSetError("")
  If *Out = 0
    PSpriteDrawSetError("PSprite overlay output pointer is null.")
    ProcedureReturn #False
  EndIf
  If PSpriteDrawResultReset(*Out) = #False
    ProcedureReturn #False
  EndIf
  If *Model = 0 Or PSpriteResultIsValid(*Model) = #False Or *Model\Ready = 0
    PSpriteDrawSetError("PSprite overlay model is not ready.")
    ProcedureReturn #False
  EndIf
  If *Config = 0 Or PSpriteConfigIsValid(*Config) = #False
    PSpriteDrawSetError("PSprite overlay config is not ready.")
    ProcedureReturn #False
  EndIf
  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> #PSPRITEDRAW_Width Or *Frame\Height <> #PSPRITEDRAW_Height Or
     *Frame\PixelCount <> #PSPRITEDRAW_Pixels Or *Frame\Pixels = 0
    PSpriteDrawSetError("PSprite overlay requires the canonical 320x200 frame.")
    ProcedureReturn #False
  EndIf
  If *WeaponMask = 0 Or *FlashMask = 0
    PSpriteDrawSetError("PSprite overlay masks are null.")
    ProcedureReturn #False
  EndIf
  If TestFailureStage < 0 Or TestFailureStage > 9
    PSpriteDrawSetError("PSprite test failure stage is outside 0..9.")
    ProcedureReturn #False
  EndIf
  If TestFailureStage = 6
    PSpriteDrawSetError("PSprite path test-only injected failure before the overlay.")
    ProcedureReturn #False
  EndIf

  *Out\Enabled = 1
  *Out\Suppressed = *Model\Suppressed
  *Out\FuzzStart = WorldFuzzPos
  If *Model\Suppressed <> 0 Or *Model\ActiveSlotCount = 0
    *Out\FuzzEnd = WorldFuzzPos
    *Out\Ready = 1
    ProcedureReturn #True
  EndIf

  ; A screen-only context: no SEG list, no world clip mutation. The clip arrays
  ; are exactly mfloorclip=200 and mceilingclip=-1 for every column.
  FillMemory(@context, Int(SizeOf(SpriteDrawContext)), 0)
  context\Magic = #SPRITEDRAW_Magic
  context\Ready = 1
  context\SegCount = 0
  context\Segs = 0
  context\Allocations = 0
  For x = 0 To #PSPRITEDRAW_Width - 1
    context\ClipTop[x] = #PSPRITEDRAW_ScreenTop
    context\ClipBot[x] = #PSPRITEDRAW_ScreenBottom
    context\TopSet[x] = 1
    context\BottomSet[x] = 1
  Next

  phase = WorldFuzzPos
  If *Model\Weapon\Active <> 0
    If PSpriteDrawSlot(*Model, @*Model\Weapon, *Table, *Colormap, *Frame,
                       *WeaponMask, @context, @weaponTally, @*Out\Weapon,
                       phase, *FuzzProbe) = #False
      ProcedureReturn #False
    EndIf
    phase = weaponTally\FuzzPos
  EndIf
  If TestFailureStage = 7 And *Out\Weapon\Writes > 0
    PSpriteDrawSetError("PSprite path test-only injected failure after weapon writes.")
    ProcedureReturn #False
  EndIf

  If *Model\Flash\Active <> 0
    If PSpriteDrawSlot(*Model, @*Model\Flash, *Table, *Colormap, *Frame,
                       *FlashMask, @context, @flashTally, @*Out\Flash,
                       phase, *FuzzProbe) = #False
      ProcedureReturn #False
    EndIf
    phase = flashTally\FuzzPos
  EndIf
  If TestFailureStage = 8 And *Out\Flash\Writes > 0
    PSpriteDrawSetError("PSprite path test-only injected failure after flash writes.")
    ProcedureReturn #False
  EndIf
  *Out\FuzzEnd = phase
  *Out\Ready = 1
  gPSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; Independent overlay audit. Every mask cell must be 0/1; the union is the
; ordered weapon->flash OR; bytes outside the union must equal the immutable
; pre-weapon frame; changed bytes are counted across the whole frame.
Procedure.i PSpriteOverlayAudit(*Frame.FrameBuffer, *BaseCopy.Byte,
                                *WeaponMask.Byte, *FlashMask.Byte,
                                *UnionMask.Byte, *Out.PSpriteDrawResult)
  Protected cell.l
  Protected weaponBit.l
  Protected flashBit.l
  Protected unionBit.l
  Protected frameByte.l
  Protected baseByte.l

  PSpriteDrawSetError("")
  If *Frame = 0 Or *Frame\Magic <> #FRAMEBUFFER_Magic Or
     *Frame\Width <> #PSPRITEDRAW_Width Or *Frame\Height <> #PSPRITEDRAW_Height Or
     *Frame\PixelCount <> #PSPRITEDRAW_Pixels Or *Frame\Pixels = 0
    PSpriteDrawSetError("PSprite audit requires the canonical 320x200 frame.")
    ProcedureReturn #False
  EndIf
  If *BaseCopy = 0 Or *WeaponMask = 0 Or *FlashMask = 0 Or *UnionMask = 0
    PSpriteDrawSetError("PSprite audit base/mask pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Out = 0 Or *Out\Magic <> #PSPRITEDRAW_Magic
    PSpriteDrawSetError("PSprite audit result is not initialized.")
    ProcedureReturn #False
  EndIf

  *Out\UnionUnique = 0
  *Out\Intersection = 0
  *Out\WeaponMaskCount = 0
  *Out\FlashMaskCount = 0
  *Out\OutsideDiff = 0
  *Out\MaskErrors = 0
  *Out\ChangedBytes = 0
  For cell = 0 To #PSPRITEDRAW_Pixels - 1
    weaponBit = PeekA(*WeaponMask + cell)
    flashBit = PeekA(*FlashMask + cell)
    If weaponBit <> 0 And weaponBit <> 1
      *Out\MaskErrors + 1
      weaponBit = 0
    EndIf
    If flashBit <> 0 And flashBit <> 1
      *Out\MaskErrors + 1
      flashBit = 0
    EndIf
    If weaponBit <> 0
      *Out\WeaponMaskCount + 1
    EndIf
    If flashBit <> 0
      *Out\FlashMaskCount + 1
    EndIf
    unionBit = Bool(weaponBit <> 0 Or flashBit <> 0)
    PokeA(*UnionMask + cell, unionBit)
    If unionBit <> 0
      *Out\UnionUnique + 1
    EndIf
    If weaponBit <> 0 And flashBit <> 0
      *Out\Intersection + 1
    EndIf
    frameByte = PeekA(*Frame\Pixels + cell)
    baseByte = PeekA(*BaseCopy + cell)
    If frameByte <> baseByte
      *Out\ChangedBytes + 1
      If unionBit = 0
        *Out\OutsideDiff + 1
      EndIf
    EndIf
  Next
  If *Out\UnionUnique <> *Out\Weapon\Unique + *Out\Flash\Unique - *Out\Intersection
    PSpriteDrawSetError("PSprite audit union count disagrees with layer masks.")
    ProcedureReturn #False
  EndIf
  gPSpriteDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
