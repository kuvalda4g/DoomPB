; -----------------------------------------------------------------------------
; DoomPB - M4-05 wholly synthetic PSprite/map support (test only)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Builds original synthetic PWADs containing a closed solid-color room and a
; complete weapon sprite namespace. The room has no placeable world things
; except the player-one start, so the pre-weapon frame is independent and
; uniform. PATCH payloads vary per column so a flipped slot is observable.
; No commercial bytes, extracted art or display calls.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PSPRITESUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_PSPRITESUPPORT_PBI = 1

XIncludeFile "sprite_support.pbi"

; These values are mirrored independently by scripts/gen_psprite_golden.py.
#PSPRSUP_BasePixel = 13
#PSPRSUP_WeaponWidth = 40
#PSPRSUP_WeaponHeight = 40
#PSPRSUP_WeaponLeft = 4
#PSPRSUP_WeaponTop = -30
#PSPRSUP_WeaponHoleStart = 6
#PSPRSUP_WeaponHoleLength = 4
#PSPRSUP_WeaponPixel = 40
#PSPRSUP_FlashWidth = 40
#PSPRSUP_FlashHeight = 40
#PSPRSUP_FlashLeft = 6
#PSPRSUP_FlashTop = -30
#PSPRSUP_FlashHoleStart = 10
#PSPRSUP_FlashHoleLength = 5
#PSPRSUP_FlashPixel = 90

; Sparse PATCH with two posts and one transparent hole per column. Payload
; bytes vary by column ((Pixel + x) & 255) so horizontal flip changes the frame.
Procedure.i PSpriteSupportMakePatch(Width.l, Height.l, Pixel.l,
                                    HoleStart.l, HoleLength.l,
                                    LeftOffset.l, TopOffset.l, *OutSize.Long)
  Protected *data.Byte
  Protected *column.Byte
  Protected x.l
  Protected y.l
  Protected cursor.q
  Protected size.q
  Protected totalColumnBytes.l
  Protected postStart.l
  Protected secondBase.l
  Protected columnPixel.l

  If Width <= 0 Or Height <= 0 Or Pixel < 0 Or Pixel > 255 Or
     HoleStart < 0 Or HoleLength < 0 Or HoleStart + HoleLength > Height
    *OutSize\l = 0
    ProcedureReturn 0
  EndIf
  totalColumnBytes = Height + 10
  size.q = 8 + Int(Width) * 4 + Int(Width) * totalColumnBytes
  *data = WallTexNewZero(size)
  If *data = 0
    *OutSize\l = 0
    ProcedureReturn 0
  EndIf
  WallTexPut16(*data, 0, Width)
  WallTexPut16(*data, 2, Height)
  WallTexPut16(*data, 4, LeftOffset & $FFFF)
  WallTexPut16(*data, 6, TopOffset & $FFFF)
  cursor = 8 + Int(Width) * 4
  For x = 0 To Width - 1
    columnPixel = (Pixel + x) & 255
    *column = *data + cursor + Int(x) * totalColumnBytes
    WallTexPut32(*data, 8 + Int(x) * 4,
                 FixedWrap32Low(cursor + Int(x) * totalColumnBytes))
    PokeA(*column, 0)
    PokeA(*column + 1, HoleStart & $FF)
    PokeA(*column + 2, 0)
    For y = 0 To HoleStart - 1
      PokeA(*column + 3 + y, columnPixel)
    Next
    PokeA(*column + 3 + HoleStart, 0)
    postStart = HoleStart + HoleLength
    secondBase = HoleStart + 4
    PokeA(*column + secondBase, postStart & $FF)
    PokeA(*column + secondBase + 1, (Height - postStart) & $FF)
    PokeA(*column + secondBase + 2, 0)
    For y = postStart To Height - 1
      PokeA(*column + secondBase + 3 + (y - postStart), columnPixel)
    Next
    PokeA(*column + secondBase + 3 + (Height - postStart), 0)
    PokeA(*column + secondBase + 4 + (Height - postStart), $FF)
  Next
  *OutSize\l = FixedWrap32Low(size)
  ProcedureReturn *data
EndProcedure

Procedure.i PSpriteSupportAddPatch(Name.s, Width.l, Height.l, Pixel.l,
                                   HoleStart.l, HoleLength.l,
                                   Left.l, Top.l)
  Protected *data.Byte
  Protected size.l

  *data = PSpriteSupportMakePatch(Width, Height, Pixel, HoleStart, HoleLength,
                                  Left, Top, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd(Name, *data, size)
  FreeMemory(*data)
  ProcedureReturn #True
EndProcedure

; Adds a second S_START/S_END namespace after the sprite_support one. The
; catalog builder intentionally uses the last matching markers, so this becomes
; the active weapon-only namespace. No world sprites are needed by these tests.
Procedure.i PSpriteSupportAddWeaponSprites(FlipPistol.i, BrokenPistol.i = #False,
                                           WeaponVariant.l = 0)
  Protected Dim names.s(13)
  Protected i.l
  Protected j.l
  Protected name.s
  Protected *data.Byte
  Protected patchSize.l

  names(0) = "PUNG" : names(1) = "PISG" : names(2) = "SHTG"
  names(3) = "CHGG" : names(4) = "MISG" : names(5) = "PLSG"
  names(6) = "BFGG" : names(7) = "SAWG" : names(8) = "PISF"
  names(9) = "SHTF" : names(10) = "CHGF" : names(11) = "MISF"
  names(12) = "PLSF" : names(13) = "BFGF"

  WallTexWadAdd("S_START", 0, 0)
  For i = 0 To 13
    name = names(i)
    If i <= 7
      If i = 7
        ; SAWG ready state is frame 2; keep frames A0..A2 contiguous.
        If PSpriteSupportAddPatch(name + "A0", #PSPRSUP_WeaponWidth,
                                  #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant,
                                  #PSPRSUP_WeaponHoleStart,
                                  #PSPRSUP_WeaponHoleLength,
                                  #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
          ProcedureReturn #False
        EndIf
        If PSpriteSupportAddPatch(name + "A1", #PSPRSUP_WeaponWidth,
                                  #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant + 1,
                                  #PSPRSUP_WeaponHoleStart,
                                  #PSPRSUP_WeaponHoleLength,
                                  #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
          ProcedureReturn #False
        EndIf
        If PSpriteSupportAddPatch(name + "A2", #PSPRSUP_WeaponWidth,
                                  #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant + 2,
                                  #PSPRSUP_WeaponHoleStart,
                                  #PSPRSUP_WeaponHoleLength,
                                  #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
          ProcedureReturn #False
        EndIf
      ElseIf i = 1 And BrokenPistol <> 0
        ; Deliberately omit every PISG lump: the selected pistol resource fails.
      ElseIf i = 1 And FlipPistol <> 0
        ; Explicit eight rotations, with rotation slot 1 supplied by the
        ; secondary half of PISGA8A1 and therefore flipped.
        name = "PISG"
        For j = 2 To 7
          If PSpriteSupportAddPatch(name + "A" + Str(j), #PSPRSUP_WeaponWidth,
                                    #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant,
                                    #PSPRSUP_WeaponHoleStart,
                                    #PSPRSUP_WeaponHoleLength,
                                    #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
            ProcedureReturn #False
          EndIf
        Next
        If PSpriteSupportAddPatch("PISGA8A1", #PSPRSUP_WeaponWidth,
                                  #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant,
                                  #PSPRSUP_WeaponHoleStart,
                                  #PSPRSUP_WeaponHoleLength,
                                  #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
          ProcedureReturn #False
        EndIf
      Else
        If PSpriteSupportAddPatch(name + "A0", #PSPRSUP_WeaponWidth,
                                  #PSPRSUP_WeaponHeight, #PSPRSUP_WeaponPixel + WeaponVariant,
                                  #PSPRSUP_WeaponHoleStart,
                                  #PSPRSUP_WeaponHoleLength,
                                  #PSPRSUP_WeaponLeft + WeaponVariant, #PSPRSUP_WeaponTop) = #False
          ProcedureReturn #False
        EndIf
      EndIf
    Else
      If PSpriteSupportAddPatch(name + "A0", #PSPRSUP_FlashWidth,
                                #PSPRSUP_FlashHeight, #PSPRSUP_FlashPixel + WeaponVariant,
                                #PSPRSUP_FlashHoleStart,
                                #PSPRSUP_FlashHoleLength,
                                #PSPRSUP_FlashLeft + WeaponVariant, #PSPRSUP_FlashTop) = #False
        ProcedureReturn #False
      EndIf
    EndIf
  Next
  ; Extra opaque-index/empty/malformed PATCH probes in the same namespace.
  *data = WallTexMakeSolidPatch(1, 1, 0, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("AB0A0", *data, patchSize)
  FreeMemory(*data)
  *data = WallTexMakeSolidPatch(1, 1, 255, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("AB1A0", *data, patchSize)
  FreeMemory(*data)
  If PSpriteSupportAddPatch("ABEA0", 2, 2, 17, 0, 2, 0, 0) = #False
    ProcedureReturn #False
  EndIf
  *data = WallTexNewZero(8)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexPut16(*data, 0, 0)
  WallTexPut16(*data, 2, 1)
  WallTexWadAdd("BADWA0", *data, 8)
  FreeMemory(*data)
  *data = WallTexNewZero(8)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexPut16(*data, 0, 4)
  WallTexPut16(*data, 2, 4)
  WallTexWadAdd("BADTA0", *data, 8)
  FreeMemory(*data)
  WallTexWadAdd("S_END", 0, 0)
  ProcedureReturn #True
EndProcedure

; One closed room, one sector, zero nodes. The player start is the only THING.
Procedure.i PSpriteSupportBuildThings(*Things.WallTexThingSpec)
  *Things\X = 0 : *Things\Y = 0 : *Things\Angle = 0
  *Things\Type = 1 : *Things\Options = 0
  ProcedureReturn #True
EndProcedure

Procedure.i PSpriteSupportBuildWad(FileName.s, FlipPistol.i = #False,
                                   ColormapBase.l = 0, ColormapStep.l = 0,
                                   BrokenPistol.i = #False,
                                   WeaponVariant.l = 0)
  Protected things.WallTexThingSpec
  Protected mapOk.i

  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  If SpriteSupportAddResources(0, ColormapBase, ColormapStep, #False, #False) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteSupportAddWeaponSprites(FlipPistol, BrokenPistol, WeaponVariant) = #False
    ProcedureReturn #False
  EndIf
  PSpriteSupportBuildThings(@things)
  mapOk = SpriteSupportBuildRoomLumps(@things, 1)
  If mapOk = #False
    ProcedureReturn #False
  EndIf
  If WallTexAddMapLumpsToWad("E1M1") = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

CompilerEndIf
