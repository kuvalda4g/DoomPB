; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Read-only access to the reproducible source-derived player-weapon table.
; Numeric weapon rows and referenced weapon states are generated from pinned
; Linux Doom 1.10 doomdef.h/d_items.c/d_items.h/info.c/info.h by
; scripts/gen_weapon_visual_defs.py. This module never opens a WAD, owns no
; heap memory and exposes no action-function pointers.
;
; Source semantics preserved:
;   - weapontype_t order 0..8 (fist, pistol, shotgun, chaingun, missile,
;     plasma, bfg, chainsaw, supershotgun) and the pulse ammo enum;
;   - weaponinfo_t fields ammo/up/down/ready/atk/flash copied as numeric state
;     ids; S_NULL (0) is stored as -1 so it can never alias SPR_TROO;
;   - state_t frame is kept raw (FF_FULLBRIGHT 0x8000 preserved) with the
;     masked frame index and fullbright flag published separately;
;   - no animation transitions or action calls are implemented.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_WEAPONVISUALDEFS_PBI, #PB_Constant) = 0

#DOOMPB_WEAPONVISUALDEFS_PBI = 1

XIncludeFile "WeaponVisualDefsData.pbi"

#WEAPONVIS_FullbrightBit = $8000
#WEAPONVIS_FrameMask = $7FFF

Structure WeaponVisualDef
  WeaponId.l
  Ammo.l
  UpState.l
  DownState.l
  ReadyState.l
  AttackState.l
  FlashState.l
  UltimateDoom.l
EndStructure

Structure WeaponVisualStateDef
  StateId.l
  SpriteIndex.l
  SpriteChars.l
  FrameRaw.l
  FrameIndex.l
  Fullbright.l
  Tics.l
  Misc1.l
  Misc2.l
EndStructure

Global gWeaponVisualDefs_LastError.s = ""

Procedure WeaponVisualSetError(Message.s)
  gWeaponVisualDefs_LastError = Message
EndProcedure

Procedure.s WeaponVisualDefsLastError()
  ProcedureReturn gWeaponVisualDefs_LastError
EndProcedure

Procedure.i WeaponVisualDefsWeaponCount()
  ProcedureReturn #WEAPONVIS_WeaponCount
EndProcedure

Procedure.i WeaponVisualDefsStateCount()
  ProcedureReturn #WEAPONVIS_StateCount
EndProcedure

Procedure.i WeaponVisualDefsWeaponData()
  ProcedureReturn ?WeaponVisualWeaponData
EndProcedure

Procedure.i WeaponVisualDefsStateData()
  ProcedureReturn ?WeaponVisualStateData
EndProcedure

; Weapon rows are stored in source enum order, so a validated id is also the
; row index. The stored id is re-checked to prevent a table/layout mismatch.
Procedure.i WeaponVisualDefsGetWeapon(WeaponId.l, *Out.WeaponVisualDef)
  Protected *row.WeaponVisualDef

  If *Out = 0
    WeaponVisualSetError("Weapon visual definition output pointer is null.")
    ProcedureReturn #False
  EndIf
  If WeaponId < 0 Or WeaponId >= #WEAPONVIS_WeaponCount
    WeaponVisualSetError("Weapon id is outside 0.." + Str(#WEAPONVIS_WeaponCount - 1) +
                         ": " + Str(WeaponId) + ".")
    ProcedureReturn #False
  EndIf
  *row = ?WeaponVisualWeaponData + Int(WeaponId) * SizeOf(WeaponVisualDef)
  If *row\WeaponId <> WeaponId
    WeaponVisualSetError("Generated weapon row identity does not match its enum index.")
    ProcedureReturn #False
  EndIf
  CopyMemory(*row, *Out, Int(SizeOf(WeaponVisualDef)))
  gWeaponVisualDefs_LastError = ""
  ProcedureReturn #True
EndProcedure

; Weapon rows can also be enumerated in source order (tests/audit only).
Procedure.i WeaponVisualDefsWeaponAt(Index.l, *Out.WeaponVisualDef)
  Protected *row.WeaponVisualDef

  If *Out = 0
    WeaponVisualSetError("Weapon visual row output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= #WEAPONVIS_WeaponCount
    WeaponVisualSetError("Weapon row index is outside 0.." +
                         Str(#WEAPONVIS_WeaponCount - 1) + ".")
    ProcedureReturn #False
  EndIf
  *row = ?WeaponVisualWeaponData + Int(Index) * SizeOf(WeaponVisualDef)
  CopyMemory(*row, *Out, Int(SizeOf(WeaponVisualDef)))
  gWeaponVisualDefs_LastError = ""
  ProcedureReturn #True
EndProcedure

; States are sorted by numeric statenum_t id. A missing referenced state is a
; diagnostic failure, never S_NULL or SPR_TROO substitution.
Procedure.i WeaponVisualDefsGetState(StateId.l, *Out.WeaponVisualStateDef)
  Protected i.l
  Protected *row.WeaponVisualStateDef

  If *Out = 0
    WeaponVisualSetError("Weapon state definition output pointer is null.")
    ProcedureReturn #False
  EndIf
  For i = 0 To #WEAPONVIS_StateCount - 1
    *row = ?WeaponVisualStateData + Int(i) * SizeOf(WeaponVisualStateDef)
    If *row\StateId = StateId
      CopyMemory(*row, *Out, Int(SizeOf(WeaponVisualStateDef)))
      gWeaponVisualDefs_LastError = ""
      ProcedureReturn #True
    EndIf
  Next
  WeaponVisualSetError("No referenced weapon state has id " + Str(StateId) + ".")
  ProcedureReturn #False
EndProcedure

Procedure.i WeaponVisualDefsStateAt(Index.l, *Out.WeaponVisualStateDef)
  Protected *row.WeaponVisualStateDef

  If *Out = 0
    WeaponVisualSetError("Weapon state row output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= #WEAPONVIS_StateCount
    WeaponVisualSetError("Weapon state row index is outside 0.." +
                         Str(#WEAPONVIS_StateCount - 1) + ".")
    ProcedureReturn #False
  EndIf
  *row = ?WeaponVisualStateData + Int(Index) * SizeOf(WeaponVisualStateDef)
  CopyMemory(*row, *Out, Int(SizeOf(WeaponVisualStateDef)))
  gWeaponVisualDefs_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.s WeaponVisualNameFromBytes(*Bytes.Byte, ByteCount.l)
  Protected i.l
  Protected value.l
  Protected result.s = ""

  If *Bytes = 0
    ProcedureReturn ""
  EndIf
  For i = 0 To ByteCount - 1
    value = PeekA(*Bytes + Int(i))
    If value = 0
      Break
    EndIf
    If value >= 32 And value <= 126
      result + Chr(value)
    Else
      result + "."
    EndIf
  Next
  ProcedureReturn result
EndProcedure

Procedure.s WeaponVisualDefsWeaponName(WeaponId.l)
  Protected *name.Byte

  If WeaponId < 0 Or WeaponId >= #WEAPONVIS_WeaponCount
    WeaponVisualSetError("Weapon id is outside the generated name table.")
    ProcedureReturn ""
  EndIf
  gWeaponVisualDefs_LastError = ""
  *name = ?WeaponVisualWeaponNames + Int(WeaponId) * #WEAPONVIS_WeaponNameBytes
  ProcedureReturn WeaponVisualNameFromBytes(*name, #WEAPONVIS_WeaponNameBytes)
EndProcedure

Procedure.s WeaponVisualDefsStateName(StateId.l)
  Protected i.l
  Protected *row.WeaponVisualStateDef
  Protected *name.Byte

  For i = 0 To #WEAPONVIS_StateCount - 1
    *row = ?WeaponVisualStateData + Int(i) * SizeOf(WeaponVisualStateDef)
    If *row\StateId = StateId
      gWeaponVisualDefs_LastError = ""
      *name = ?WeaponVisualStateNames + Int(i) * #WEAPONVIS_StateNameBytes
      ProcedureReturn WeaponVisualNameFromBytes(*name, #WEAPONVIS_StateNameBytes)
    EndIf
  Next
  WeaponVisualSetError("No referenced weapon state has id " + Str(StateId) + ".")
  ProcedureReturn ""
EndProcedure

Procedure.i WeaponVisualDefsStateNameByte(StateId.l, ByteOffset.l)
  Protected i.l
  Protected *row.WeaponVisualStateDef

  If ByteOffset < 0 Or ByteOffset >= #WEAPONVIS_StateNameBytes
    WeaponVisualSetError("Weapon state name byte offset is outside the fixed field.")
    ProcedureReturn -1
  EndIf
  For i = 0 To #WEAPONVIS_StateCount - 1
    *row = ?WeaponVisualStateData + Int(i) * SizeOf(WeaponVisualStateDef)
    If *row\StateId = StateId
      gWeaponVisualDefs_LastError = ""
      ProcedureReturn PeekA(?WeaponVisualStateNames +
                            Int(i) * #WEAPONVIS_StateNameBytes + Int(ByteOffset))
    EndIf
  Next
  WeaponVisualSetError("No referenced weapon state has id " + Str(StateId) + ".")
  ProcedureReturn -1
EndProcedure

Procedure.i WeaponVisualSpriteNameByte(*State.WeaponVisualStateDef, Offset.l)
  If *State = 0 Or Offset < 0 Or Offset > 3
    WeaponVisualSetError("Weapon sprite-name byte offset is invalid.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn (*State\SpriteChars >> (Offset * 8)) & $FF
EndProcedure

Procedure.s WeaponVisualSpriteName(*State.WeaponVisualStateDef)
  Protected i.l
  Protected value.l
  Protected result.s = ""

  If *State = 0
    WeaponVisualSetError("Weapon state definition pointer is null.")
    ProcedureReturn ""
  EndIf
  For i = 0 To 3
    value = (*State\SpriteChars >> (i * 8)) & $FF
    If value >= 32 And value <= 126
      result + Chr(value)
    Else
      result + "."
    EndIf
  Next
  gWeaponVisualDefs_LastError = ""
  ProcedureReturn result
EndProcedure

; Explicit Ultimate Doom availability policy: rows 0..7 are selectable, row 8
; (supershotgun) exists for source-table completeness but must be rejected
; before any sprite resource lookup.
Procedure.i WeaponVisualDefsIsUltimateDoom(WeaponId.l)
  Protected def.WeaponVisualDef

  If WeaponVisualDefsGetWeapon(WeaponId, @def) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn def\UltimateDoom
EndProcedure

CompilerEndIf
