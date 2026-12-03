; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Read-only access to the reproducible source-derived map-placeable thing table.
; The numeric rows are generated from pinned Linux Doom 1.10 info.c/info.h by
; scripts/gen_thing_visual_defs.py. This module never opens a WAD and owns no
; heap memory.
;
; Source semantics preserved:
;   - P_SpawnMapThing resolves a map type with the first mobjinfo[] entry whose
;     doomednum equals the THINGS type (linear scan from index 0);
;   - mobj->sprite and mobj->frame come from states[info->spawnstate], with the
;     high FF_FULLBRIGHT bit masked for the frame index;
;   - static height is mobjinfo[].height (fixed), not a PATCH height;
;   - radius/mobjtype/state/flags are published for audit and never guessed.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_THINGVISUALDEFS_PBI, #PB_Constant) = 0

#DOOMPB_THINGVISUALDEFS_PBI = 1

XIncludeFile "ThingVisualDefsData.pbi"

Structure ThingVisualDef
  DoomedNum.l
  MobjType.l
  SpriteIndex.l
  SpriteChars.l
  SpawnState.l
  FrameRaw.l
  FrameIndex.l
  Fullbright.l
  Flags.l
  HeightFixed.l
  RadiusFixed.l
EndStructure

Global gThingVisualDefs_LastError.s = ""

Procedure ThingVisualSetError(Message.s)
  gThingVisualDefs_LastError = Message
EndProcedure

Procedure.s ThingVisualDefsLastError()
  ProcedureReturn gThingVisualDefs_LastError
EndProcedure

; Pointer to the immutable generated table. Callers must treat it as read-only
; and must not retain it across process exit (it lives in the code image).
Procedure.i ThingVisualDefsData()
  ProcedureReturn ?ThingVisualDefData
EndProcedure

Procedure.i ThingVisualDefsCount()
  ProcedureReturn #THINGVIS_DefCount
EndProcedure

Procedure.i ThingVisualDefsGet(Index.l, *Out.ThingVisualDef)
  Protected *row.ThingVisualDef

  If *Out = 0
    ThingVisualSetError("Thing visual definition output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= #THINGVIS_DefCount
    ThingVisualSetError("Thing visual definition index is outside 0.." +
                        Str(#THINGVIS_DefCount - 1) + ": " + Str(Index) + ".")
    ProcedureReturn #False
  EndIf
  *row = ?ThingVisualDefData + Int(Index) * SizeOf(ThingVisualDef)
  CopyMemory(*row, *Out, Int(SizeOf(ThingVisualDef)))
  gThingVisualDefs_LastError = ""
  ProcedureReturn #True
EndProcedure

; P_SpawnMapThing's first-match linear doomednum resolution. Returns the row
; index or -1 for an unknown/non-placeable type (the caller classifies this as
; a rejected map thing, never as a silent skip).
Procedure.i ThingVisualDefsFindDoomedNum(DoomedNum.l, *Out.ThingVisualDef)
  Protected i.l
  Protected *row.ThingVisualDef

  If *Out = 0
    ThingVisualSetError("Thing visual lookup output pointer is null.")
    ProcedureReturn -1
  EndIf
  For i = 0 To #THINGVIS_DefCount - 1
    *row = ?ThingVisualDefData + Int(i) * SizeOf(ThingVisualDef)
    If *row\DoomedNum = DoomedNum
      CopyMemory(*row, *Out, Int(SizeOf(ThingVisualDef)))
      gThingVisualDefs_LastError = ""
      ProcedureReturn i
    EndIf
  Next
  ThingVisualSetError("No map-placeable mobjinfo entry has doomednum " +
                      Str(DoomedNum) + ".")
  ProcedureReturn -1
EndProcedure

; Raw ASCII byte 0..3 of the four-character sprite id for a definition.
Procedure.i ThingVisualSpriteNameByte(*Def.ThingVisualDef, Offset.l)
  If *Def = 0 Or Offset < 0 Or Offset > 3
    ThingVisualSetError("Thing visual sprite-name byte offset is invalid.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn (*Def\SpriteChars >> (Offset * 8)) & $FF
EndProcedure

Procedure.s ThingVisualSpriteName(*Def.ThingVisualDef)
  Protected i.l
  Protected value.l
  Protected result.s = ""

  If *Def = 0
    ThingVisualSetError("Thing visual definition pointer is null.")
    ProcedureReturn ""
  EndIf
  For i = 0 To 3
    value = (*Def\SpriteChars >> (i * 8)) & $FF
    If value >= 32 And value <= 126
      result + Chr(value)
    Else
      result + "."
    EndIf
  Next
  gThingVisualDefs_LastError = ""
  ProcedureReturn result
EndProcedure

CompilerEndIf
