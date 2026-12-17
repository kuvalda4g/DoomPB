; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M5-01 clock-only game/session and level-time state.
;
; Original structure consulted (linuxdoom-1.10, commit
; a77dfb96cb91780ca334d0d4cfd86957558007e0):
;   g_game.c: gametic, levelstarttic, paused, sendpause, G_Ticker pause toggle
;             before P_Ticker in GS_LEVEL.
;   p_tick.c: leveltime, P_Ticker returns while paused; active path updates
;             specials (including picture translation) BEFORE leveltime++.
;   p_setup.c: P_SetupLevel resets leveltime=0.
;   p_spec.c: P_UpdateSpecials reads the current, pre-increment leveltime.
;
; This slice implements the numeric outer-tic clock state and picture-update
; handoff only. No player, mobj, thinker, specials or respawn work is executed;
; those stages are reserved for later M5 slices. maketic/ticcmd generation are
; deliberately absent (M5-02+).
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_GAMECLOCK_PBI, #PB_Constant) = 0

#DOOMPB_GAMECLOCK_PBI = 1

#GAMECLOCK_Magic = $47434C4B
#GAMECLOCK_MaxLevelTime = 2147483647
#GAMECLOCK_MaxInt64 = 9223372036854775807
#GAMECLOCK_StepError = -1
#GAMECLOCK_StepQuit = 0
#GAMECLOCK_StepActive = 1
#GAMECLOCK_StepPaused = 2
#GAMECLOCK_FNV_Offset = -3750763034362895579
#GAMECLOCK_FNV_Prime = 1099511628211

Structure GameClock
  Magic.l
  Ready.l
  GameTic.q
  LevelTime.l
  Paused.l
  PictureUpdateValid.l
  PictureUpdateTime.l
  PausePendingParity.l
  QuitPending.l
  ActiveTics.q
  PausedTics.q
  LevelActiveTics.q
  LevelPausedTics.q
  SessionId.q
  LevelId.q
EndStructure

Global gGameClock_LastError.s = ""

Procedure GameClockSetError(Message.s)
  gGameClock_LastError = Message
EndProcedure

Procedure.s GameClockLastError()
  ProcedureReturn gGameClock_LastError
EndProcedure

Procedure.i GameClockIsValid(*Clock.GameClock)
  Protected levelSum.q

  If *Clock = 0
    ProcedureReturn #False
  EndIf
  If *Clock\Magic <> #GAMECLOCK_Magic Or *Clock\Ready = 0
    ProcedureReturn #False
  EndIf
  If *Clock\GameTic < 0 Or *Clock\ActiveTics < 0 Or *Clock\PausedTics < 0 Or
     *Clock\LevelActiveTics < 0 Or *Clock\LevelPausedTics < 0
    ProcedureReturn #False
  EndIf
  If *Clock\LevelTime < 0 Or *Clock\LevelTime > #GAMECLOCK_MaxLevelTime
    ProcedureReturn #False
  EndIf
  If *Clock\Paused <> 0 And *Clock\Paused <> 1
    ProcedureReturn #False
  EndIf
  If *Clock\PictureUpdateValid <> 0 And *Clock\PictureUpdateValid <> 1
    ProcedureReturn #False
  EndIf
  If *Clock\PictureUpdateTime < 0 Or *Clock\PictureUpdateTime > #GAMECLOCK_MaxLevelTime
    ProcedureReturn #False
  EndIf
  If *Clock\PictureUpdateValid = 0
    If *Clock\PictureUpdateTime <> 0
      ProcedureReturn #False
    EndIf
  Else
    If *Clock\PictureUpdateTime > *Clock\LevelTime
      ProcedureReturn #False
    EndIf
  EndIf
  If *Clock\PausePendingParity <> 0 And *Clock\PausePendingParity <> 1
    ProcedureReturn #False
  EndIf
  If *Clock\QuitPending <> 0 And *Clock\QuitPending <> 1
    ProcedureReturn #False
  EndIf
  If *Clock\SessionId < 1 Or *Clock\LevelId < 1
    ProcedureReturn #False
  EndIf
  ; Lifetime outer tics are exactly active + paused outer tics.
  If *Clock\ActiveTics > #GAMECLOCK_MaxInt64 - *Clock\PausedTics
    ProcedureReturn #False
  EndIf
  If *Clock\ActiveTics + *Clock\PausedTics <> *Clock\GameTic
    ProcedureReturn #False
  EndIf
  ; Current-level outer tics cannot exceed lifetime tics.
  If *Clock\LevelActiveTics > #GAMECLOCK_MaxInt64 - *Clock\LevelPausedTics
    ProcedureReturn #False
  EndIf
  levelSum = *Clock\LevelActiveTics + *Clock\LevelPausedTics
  If levelSum > *Clock\GameTic
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i GameClockInit(*Clock.GameClock)
  If *Clock = 0
    GameClockSetError("GameClockInit: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Clock, Int(SizeOf(GameClock)), 0)
  *Clock\Magic = #GAMECLOCK_Magic
  *Clock\Ready = 1
  *Clock\SessionId = 1
  *Clock\LevelId = 1
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

; Full session reset: gametic, level/picture state, lifetime counters, pending
; controls and paused state return to zero; session identity advances.
Procedure.i GameClockResetSession(*Clock.GameClock)
  Protected oldMagic.l
  Protected newSessionId.q

  If *Clock = 0
    GameClockSetError("GameClockResetSession: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  oldMagic = *Clock\Magic
  If oldMagic = 0
    ProcedureReturn GameClockInit(*Clock)
  EndIf
  If oldMagic <> #GAMECLOCK_Magic
    GameClockSetError("GameClockResetSession: clock has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockResetSession: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  If *Clock\SessionId >= #GAMECLOCK_MaxInt64
    GameClockSetError("GameClockResetSession: session identity overflow.")
    ProcedureReturn #False
  EndIf
  newSessionId = *Clock\SessionId + 1
  FillMemory(*Clock, Int(SizeOf(GameClock)), 0)
  *Clock\Magic = #GAMECLOCK_Magic
  *Clock\Ready = 1
  *Clock\SessionId = newSessionId
  *Clock\LevelId = 1
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

; Level reset helper for a future map load. Resets leveltime, picture handoff,
; paused state and pending level controls; preserves gametic, lifetime counters
; and the session identity. Advances the level identity.
Procedure.i GameClockLevelReset(*Clock.GameClock)
  If *Clock = 0
    GameClockSetError("GameClockLevelReset: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockLevelReset: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  If *Clock\LevelId >= #GAMECLOCK_MaxInt64
    GameClockSetError("GameClockLevelReset: level identity overflow.")
    ProcedureReturn #False
  EndIf
  *Clock\LevelTime = 0
  *Clock\PictureUpdateValid = 0
  *Clock\PictureUpdateTime = 0
  *Clock\Paused = 0
  *Clock\PausePendingParity = 0
  *Clock\LevelActiveTics = 0
  *Clock\LevelPausedTics = 0
  *Clock\LevelId + 1
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i GameClockRequestPauseToggle(*Clock.GameClock)
  If *Clock = 0
    GameClockSetError("GameClockRequestPauseToggle: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockRequestPauseToggle: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  If *Clock\PausePendingParity = 0
    *Clock\PausePendingParity = 1
  Else
    *Clock\PausePendingParity = 0
  EndIf
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i GameClockRequestQuit(*Clock.GameClock)
  If *Clock = 0
    GameClockSetError("GameClockRequestQuit: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockRequestQuit: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  *Clock\QuitPending = 1
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i GameClockClearQuit(*Clock.GameClock)
  If *Clock = 0
    GameClockSetError("GameClockClearQuit: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockClearQuit: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  *Clock\QuitPending = 0
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

; Effective paused state including a pending toggle (read-only; used by the
; diagnostic window to gate Pause/Resume buttons). Returns -1 on invalid input.
Procedure.i GameClockEffectivePaused(*Clock.GameClock)
  If GameClockIsValid(*Clock) = #False
    ProcedureReturn -1
  EndIf
  ProcedureReturn Bool(*Clock\Paused <> *Clock\PausePendingParity)
EndProcedure

; Executes one outer tic transactionally. Returns one of the Step* constants;
; #GAMECLOCK_StepError (-1) reports a checked failure through LastError and
; leaves every field (including pending controls) untouched.
Procedure.i GameClockStep(*Clock.GameClock)
  Protected oldLevelTime.l
  Protected newPaused.i
  Protected max64.q = #GAMECLOCK_MaxInt64

  If *Clock = 0
    GameClockSetError("GameClockStep: clock pointer is null.")
    ProcedureReturn #GAMECLOCK_StepError
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockStep: clock state is invalid.")
    ProcedureReturn #GAMECLOCK_StepError
  EndIf
  If *Clock\QuitPending <> 0
    gGameClock_LastError = ""
    ProcedureReturn #GAMECLOCK_StepQuit
  EndIf

  newPaused = *Clock\Paused ! *Clock\PausePendingParity

  If *Clock\GameTic >= max64
    GameClockSetError("GameClockStep: outer gametic overflow.")
    ProcedureReturn #GAMECLOCK_StepError
  EndIf
  If newPaused <> 0
    If *Clock\PausedTics >= max64 Or *Clock\LevelPausedTics >= max64
      GameClockSetError("GameClockStep: paused tic counter overflow.")
      ProcedureReturn #GAMECLOCK_StepError
    EndIf
    ; Commit paused outer tic: picture and leveltime stay untouched.
    *Clock\GameTic + 1
    *Clock\PausedTics + 1
    *Clock\LevelPausedTics + 1
    *Clock\Paused = 1
    *Clock\PausePendingParity = 0
    gGameClock_LastError = ""
    ProcedureReturn #GAMECLOCK_StepPaused
  EndIf

  ; Active tic: future M5 stages (players, thinkers, specials, respawn) would
  ; run here before the clock increment; M5-01 performs only the picture time
  ; handoff and numeric clock update.
  If *Clock\LevelTime >= #GAMECLOCK_MaxLevelTime
    GameClockSetError("GameClockStep: active tic would advance leveltime beyond 2147483647.")
    ProcedureReturn #GAMECLOCK_StepError
  EndIf
  If *Clock\ActiveTics >= max64 Or *Clock\LevelActiveTics >= max64
    GameClockSetError("GameClockStep: active tic counter overflow.")
    ProcedureReturn #GAMECLOCK_StepError
  EndIf
  oldLevelTime = *Clock\LevelTime
  ; Transaction commit (all checks passed).
  *Clock\GameTic + 1
  *Clock\ActiveTics + 1
  *Clock\LevelActiveTics + 1
  *Clock\Paused = 0
  *Clock\PausePendingParity = 0
  *Clock\PictureUpdateValid = 1
  *Clock\PictureUpdateTime = oldLevelTime
  *Clock\LevelTime = oldLevelTime + 1
  gGameClock_LastError = ""
  ProcedureReturn #GAMECLOCK_StepActive
EndProcedure

Procedure GameClockHashByte(hash.q, value.i)
  ; Unreachable helper placeholder never used; hashing is inlined below.
EndProcedure

; Canonical explicit little-endian numeric state hash (FNV-1a64). Pads nothing;
; never hashes raw struct bytes. Fields are hashed in documented order:
; GameTic, LevelTime, flags (paused/pictureValid/pictureUpdateValid?? actual
; fields), PictureUpdateTime, PausePendingParity, QuitPending, ActiveTics,
; PausedTics, LevelActiveTics, LevelPausedTics, SessionId, LevelId.
Procedure.i GameClockStateHash(*Clock.GameClock, *OutHash.Quad)
  Protected hash.q = #GAMECLOCK_FNV_Offset
  Protected i.i
  Protected v.q
  Protected byteValue.i

  If *OutHash = 0
    GameClockSetError("GameClockStateHash: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    GameClockSetError("GameClockStateHash: clock state is invalid.")
    ProcedureReturn #False
  EndIf
  Macro HashQ(Value)
    v.q = Value
    For i = 0 To 7
      byteValue.i = (v >> (i * 8)) & $FF
      hash = hash ! byteValue
      hash = hash * #GAMECLOCK_FNV_Prime
    Next
  EndMacro
  Macro HashL(Value)
    v.q = Value
    For i = 0 To 3
      byteValue.i = (v >> (i * 8)) & $FF
      hash = hash ! byteValue
      hash = hash * #GAMECLOCK_FNV_Prime
    Next
  EndMacro
  HashQ(*Clock\GameTic)
  HashL(*Clock\LevelTime)
  HashL(*Clock\Paused)
  HashL(*Clock\PictureUpdateValid)
  HashL(*Clock\PictureUpdateTime)
  HashL(*Clock\PausePendingParity)
  HashL(*Clock\QuitPending)
  HashQ(*Clock\ActiveTics)
  HashQ(*Clock\PausedTics)
  HashQ(*Clock\LevelActiveTics)
  HashQ(*Clock\LevelPausedTics)
  HashQ(*Clock\SessionId)
  HashQ(*Clock\LevelId)
  *OutHash\q = hash
  gGameClock_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
