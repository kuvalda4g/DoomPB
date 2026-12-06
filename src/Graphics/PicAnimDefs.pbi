; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Static table of the original Linux Doom 1.10 picture-animation definitions.
;
; Provenance: ../doom-original/linuxdoom-1.10/p_spec.c, commit
; a77dfb96cb91780ca334d0d4cfd86957558007e0, animdef_t animdefs[] rows
; (source lines ~101-132). The source struct stores the end name first and the
; start name second; this table preserves the source row order (0..21) and is
; deliberately finite: no generator is needed and no Boom/ZDoom ANIMATED or
; ANIMDEFS extension is accepted. The {-1} sentinel is not a row and is not
; counted here.
;
; Row summary: 9 flats (order 0..8) and 13 textures (order 9..21). Every row
; uses speed 8. FIREWALA/FIREWALL and FIRELAV3/FIRELAVA are the two deliberately
; nonnumeric endpoints; no row requires alphabetical order or a numeric suffix.
;
; Doom II-only rows are kept verbatim. Availability is decided later by the
; actual WAD directory/catalogs (missing start skips the row), never by a
; hardcoded episode or game-version gate.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PICANIMDEFS_PBI, #PB_Constant) = 0

#DOOMPB_PICANIMDEFS_PBI = 1

#PICANIMDEF_Count = 22

; Returns the number of source animdef rows, excluding the sentinel.
Procedure.i PicAnimDefCount()
  ProcedureReturn #PICANIMDEF_Count
EndProcedure

; #True for a texture animation row, #False for a flat row, -1 for a bad index.
Procedure.i PicAnimDefIsTexture(Index.l)
  If Index < 0 Or Index >= #PICANIMDEF_Count
    ProcedureReturn -1
  EndIf
  Select Index
    Case 0, 1, 2, 3, 4, 5, 6, 7, 8
      ProcedureReturn #False
    Default
      ProcedureReturn #True
  EndSelect
EndProcedure

; The original animdef_t\startname field (the cycle base picture).
Procedure.s PicAnimDefStartName(Index.l)
  Select Index
    Case 0  : ProcedureReturn "NUKAGE1"
    Case 1  : ProcedureReturn "FWATER1"
    Case 2  : ProcedureReturn "SWATER1"
    Case 3  : ProcedureReturn "LAVA1"
    Case 4  : ProcedureReturn "BLOOD1"
    Case 5  : ProcedureReturn "RROCK05"
    Case 6  : ProcedureReturn "SLIME01"
    Case 7  : ProcedureReturn "SLIME05"
    Case 8  : ProcedureReturn "SLIME09"
    Case 9  : ProcedureReturn "BLODGR1"
    Case 10 : ProcedureReturn "SLADRIP1"
    Case 11 : ProcedureReturn "BLODRIP1"
    Case 12 : ProcedureReturn "FIREWALA"
    Case 13 : ProcedureReturn "GSTFONT1"
    Case 14 : ProcedureReturn "FIRELAV3"
    Case 15 : ProcedureReturn "FIREMAG1"
    Case 16 : ProcedureReturn "FIREBLU1"
    Case 17 : ProcedureReturn "ROCKRED1"
    Case 18 : ProcedureReturn "BFALL1"
    Case 19 : ProcedureReturn "SFALL1"
    Case 20 : ProcedureReturn "WFALL1"
    Case 21 : ProcedureReturn "DBRAIN1"
  EndSelect
  ProcedureReturn ""
EndProcedure

; The original animdef_t\endname field (the cycle last picture).
Procedure.s PicAnimDefEndName(Index.l)
  Select Index
    Case 0  : ProcedureReturn "NUKAGE3"
    Case 1  : ProcedureReturn "FWATER4"
    Case 2  : ProcedureReturn "SWATER4"
    Case 3  : ProcedureReturn "LAVA4"
    Case 4  : ProcedureReturn "BLOOD3"
    Case 5  : ProcedureReturn "RROCK08"
    Case 6  : ProcedureReturn "SLIME04"
    Case 7  : ProcedureReturn "SLIME08"
    Case 8  : ProcedureReturn "SLIME12"
    Case 9  : ProcedureReturn "BLODGR4"
    Case 10 : ProcedureReturn "SLADRIP3"
    Case 11 : ProcedureReturn "BLODRIP4"
    Case 12 : ProcedureReturn "FIREWALL"
    Case 13 : ProcedureReturn "GSTFONT3"
    Case 14 : ProcedureReturn "FIRELAVA"
    Case 15 : ProcedureReturn "FIREMAG3"
    Case 16 : ProcedureReturn "FIREBLU2"
    Case 17 : ProcedureReturn "ROCKRED3"
    Case 18 : ProcedureReturn "BFALL4"
    Case 19 : ProcedureReturn "SFALL4"
    Case 20 : ProcedureReturn "WFALL4"
    Case 21 : ProcedureReturn "DBRAIN4"
  EndSelect
  ProcedureReturn ""
EndProcedure

; Every source row uses speed 8 tics; a bad index yields 0.
Procedure.l PicAnimDefSpeed(Index.l)
  If Index < 0 Or Index >= #PICANIMDEF_Count
    ProcedureReturn 0
  EndIf
  ProcedureReturn 8
EndProcedure

CompilerEndIf
