; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Strict command-line parser for the M5-01 clock-only diagnostic selector
; --run-tics <count>. Unsigned decimal digits only; leading zeros are accepted;
; the numeric value must be in 1..3500. Accumulation is guarded before the
; multiply so an oversized string can never wrap into a valid value.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_RUNTICSPARSE_PBI, #PB_Constant) = 0

#DOOMPB_RUNTICSPARSE_PBI = 1

#RUN_TICS_MIN = 1
#RUN_TICS_MAX = 3500

Procedure.i ParseRunTicsCount(Text.s, *Out.Quad)
  Protected i.i
  Protected digit.i
  Protected value.q = 0
  Protected ch.i

  If *Out = 0
    ProcedureReturn #False
  EndIf
  If Text = ""
    ProcedureReturn #False
  EndIf
  For i = 1 To Len(Text)
    ch = Asc(Mid(Text, i, 1))
    If ch < 48 Or ch > 57
      ProcedureReturn #False
    EndIf
    digit = ch - 48
    ; Guard BEFORE the multiply: value can never exceed #RUN_TICS_MAX/10
    ; before applying another digit, so value*10 cannot overflow.
    If value > (#RUN_TICS_MAX / 10)
      ProcedureReturn #False
    EndIf
    value = value * 10 + digit
    If value > #RUN_TICS_MAX
      ProcedureReturn #False
    EndIf
  Next
  If value < #RUN_TICS_MIN
    ProcedureReturn #False
  EndIf
  *Out\q = value
  ProcedureReturn #True
EndProcedure

CompilerEndIf
