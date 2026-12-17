; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M5-01 reusable clock-only game loop orchestrator.
;
; Owns a GameClock, the 35 Hz logic TickScheduler and an independent 60 Hz
; presentation TickScheduler. Clock sampling, presentation observation and
; window event pumping are injectable procedure pointers so deterministic tests
; use the same production loop with fake timestamps and an observer; the
; production CLI uses the real monotonic timer and optional TicWindow.
;
; Per pump order: bounded event pump (pause/quit) -> clock sample -> validated
; logic scheduler plan -> bounded admitted outer tics (target-limited) ->
; optional presentation observer -> bounded wait/yield. No per-tic heap
; allocation, string formatting or busy-spin occurs in the normal path.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_GAMELOOP_PBI, #PB_Constant) = 0

#DOOMPB_GAMELOOP_PBI = 1

XIncludeFile "../Core/TickScheduler.pbi"
XIncludeFile "GameClock.pbi"

#GAMELOOP_Magic = $474C5031
#GAMELOOP_MaxTarget = 2147483647
#GAMELOOP_WaitNone = 0
#GAMELOOP_WaitDelay1 = 1
#GAMELOOP_WaitEventPump = 2
#GAMELOOP_MaxUiWaitMs = 10
#GAMELOOP_StopNone = 0
#GAMELOOP_StopTickLimit = 1
#GAMELOOP_StopUserQuit = 2
#GAMELOOP_StopError = 3
#GAMELOOP_StageNone = 0
#GAMELOOP_StageEventPump = 2
#GAMELOOP_StageClockRead = 3
#GAMELOOP_StageLogicScheduler = 4
#GAMELOOP_StageGameStep = 5
#GAMELOOP_StageObserver = 6
#GAMELOOP_StagePresentationScheduler = 7
#GAMELOOP_StageWait = 8
#GAMELOOP_StageTickTrace = 9
#GAMELOOP_MaxInt64 = 9223372036854775807

Prototype.i GameLoopClockReadProc(*UserData, *OutCounter.Quad)
Prototype.i GameLoopObserverProc(*UserData, *Snapshot)
Prototype.i GameLoopEventPumpProc(*UserData, WaitMs.l, *OutPauseToggles.Long, *OutQuit.Long)
Prototype.i GameLoopTickTraceProc(*UserData, *Snapshot)

Structure GameLoopSnapshot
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
  StateHash.q
  TargetOuterTics.q
  RawDueTotal.q
  AdmittedTotal.q
  ExecutedTotal.q
  DroppedTotal.q
  TerminalUnusedTotal.q
  UnexecutedTotal.q
  DropEvents.q
  MaxBatch.l
  PumpCount.q
  PresentationUpdates.q
  CoalescedPresentation.q
  PresentationOpportunities.q
  LogicPhase.q
  LogicFrequency.q
  PresentationPhase.q
  PresentationFrequency.q
  PresentationSeq.q
  StopReason.l
EndStructure

Structure GameLoop
  Magic.l
  Ready.l
  Running.l
  Logic.TickScheduler
  Presentation.TickScheduler
  Clock.GameClock
  TargetOuterTics.q
  UsePresentation.l
  WaitMode.l
  ClockProc.i
  ClockUserData.i
  ObserverProc.i
  ObserverUserData.i
  EventPumpProc.i
  EventPumpUserData.i
  TickTraceProc.i
  TickTraceUserData.i
  ExecutedTotal.q
  TerminalUnusedTotal.q
  UnexecutedTotal.q
  PauseRequestsTotal.q
  PresentationUpdates.q
  PresentationOpportunities.q
  CoalescedPresentation.q
  MaxUiWaitMs.l
  StopReason.l
  FailureStage.l
  QuitObserved.l
  SampleFailures.q
  WaitIterations.q
  LastWaitMs.l
EndStructure

Global gGameLoop_LastError.s = ""

Procedure GameLoopSetError(Message.s)
  gGameLoop_LastError = Message
EndProcedure

Procedure.s GameLoopLastError()
  ProcedureReturn gGameLoop_LastError
EndProcedure

Procedure.s GameLoopStageName(Stage.l)
  Select Stage
    Case #GAMELOOP_StageEventPump : ProcedureReturn "event_pump"
    Case #GAMELOOP_StageClockRead : ProcedureReturn "clock_read"
    Case #GAMELOOP_StageLogicScheduler : ProcedureReturn "logic_scheduler"
    Case #GAMELOOP_StageGameStep : ProcedureReturn "game_step"
    Case #GAMELOOP_StageObserver : ProcedureReturn "observer"
    Case #GAMELOOP_StagePresentationScheduler : ProcedureReturn "presentation_scheduler"
    Case #GAMELOOP_StageWait : ProcedureReturn "wait"
    Case #GAMELOOP_StageTickTrace : ProcedureReturn "tick_trace"
  EndSelect
  ProcedureReturn "none"
EndProcedure

Procedure.i GameLoopIsValid(*Loop.GameLoop)
  If *Loop = 0
    ProcedureReturn #False
  EndIf
  If *Loop\Magic <> #GAMELOOP_Magic Or *Loop\Ready = 0
    ProcedureReturn #False
  EndIf
  If TickSchedulerIsValid(@*Loop\Logic) = #False
    ProcedureReturn #False
  EndIf
  If *Loop\UsePresentation <> 0 And *Loop\UsePresentation <> 1
    ProcedureReturn #False
  EndIf
  If *Loop\UsePresentation <> 0 And TickSchedulerIsValid(@*Loop\Presentation) = #False
    ProcedureReturn #False
  EndIf
  If *Loop\WaitMode < #GAMELOOP_WaitNone Or *Loop\WaitMode > #GAMELOOP_WaitEventPump
    ProcedureReturn #False
  EndIf
  If *Loop\TargetOuterTics < 1 Or *Loop\TargetOuterTics > #GAMELOOP_MaxTarget
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(@*Loop\Clock) = #False
    ProcedureReturn #False
  EndIf
  If *Loop\ClockProc = 0
    ProcedureReturn #False
  EndIf
  If *Loop\UsePresentation <> 0 And *Loop\ObserverProc = 0
    ProcedureReturn #False
  EndIf
  If *Loop\WaitMode = #GAMELOOP_WaitEventPump And *Loop\EventPumpProc = 0
    ProcedureReturn #False
  EndIf
  If *Loop\MaxUiWaitMs < 1 Or *Loop\MaxUiWaitMs > 1000
    ProcedureReturn #False
  EndIf
  If *Loop\ExecutedTotal < 0 Or *Loop\TerminalUnusedTotal < 0 Or
     *Loop\UnexecutedTotal < 0 Or *Loop\PauseRequestsTotal < 0 Or
     *Loop\PresentationUpdates < 0 Or *Loop\PresentationOpportunities < 0 Or
     *Loop\CoalescedPresentation < 0 Or *Loop\SampleFailures < 0 Or
     *Loop\WaitIterations < 0
    ProcedureReturn #False
  EndIf
  If *Loop\StopReason < 0 Or *Loop\StopReason > #GAMELOOP_StopError
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i GameLoopInit(*Loop.GameLoop, TargetOuterTics.q, Frequency.q,
                        UsePresentation.i, WaitMode.i, ClockProc.i,
                        ClockUserData.i, ObserverProc.i, ObserverUserData.i,
                        EventPumpProc.i, EventPumpUserData.i,
                        TickTraceProc.i = 0, TickTraceUserData.i = 0)
  If *Loop = 0
    GameLoopSetError("GameLoopInit: loop pointer is null.")
    ProcedureReturn #False
  EndIf
  If TargetOuterTics < 1 Or TargetOuterTics > #GAMELOOP_MaxTarget
    GameLoopSetError("GameLoopInit: target outer tic count is out of range 1..2147483647.")
    ProcedureReturn #False
  EndIf
  If UsePresentation <> 0 And UsePresentation <> 1
    GameLoopSetError("GameLoopInit: UsePresentation must be 0 or 1.")
    ProcedureReturn #False
  EndIf
  If WaitMode < #GAMELOOP_WaitNone Or WaitMode > #GAMELOOP_WaitEventPump
    GameLoopSetError("GameLoopInit: WaitMode is invalid.")
    ProcedureReturn #False
  EndIf
  If ClockProc = 0
    GameLoopSetError("GameLoopInit: ClockProc is null.")
    ProcedureReturn #False
  EndIf
  If UsePresentation <> 0 And ObserverProc = 0
    GameLoopSetError("GameLoopInit: presentation mode requires ObserverProc.")
    ProcedureReturn #False
  EndIf
  If WaitMode = #GAMELOOP_WaitEventPump And EventPumpProc = 0
    GameLoopSetError("GameLoopInit: WaitEventPump mode requires EventPumpProc.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
  If TickSchedulerInit(@*Loop\Logic, #TICKSCHED_LogicRate, Frequency) = #False
    GameLoopSetError("GameLoopInit: logic scheduler init failed: " + TickSchedulerLastError())
    FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
    ProcedureReturn #False
  EndIf
  If UsePresentation <> 0
    If TickSchedulerInit(@*Loop\Presentation, #TICKSCHED_PresentationRate, Frequency) = #False
      GameLoopSetError("GameLoopInit: presentation scheduler init failed: " + TickSchedulerLastError())
      FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
      ProcedureReturn #False
    EndIf
  EndIf
  If GameClockInit(@*Loop\Clock) = #False
    GameLoopSetError("GameLoopInit: game clock init failed: " + GameClockLastError())
    FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
    ProcedureReturn #False
  EndIf
  *Loop\Magic = #GAMELOOP_Magic
  *Loop\Ready = 1
  *Loop\TargetOuterTics = TargetOuterTics
  *Loop\UsePresentation = UsePresentation
  *Loop\WaitMode = WaitMode
  *Loop\ClockProc = ClockProc
  *Loop\ClockUserData = ClockUserData
  *Loop\ObserverProc = ObserverProc
  *Loop\ObserverUserData = ObserverUserData
  *Loop\EventPumpProc = EventPumpProc
  *Loop\EventPumpUserData = EventPumpUserData
  *Loop\TickTraceProc = TickTraceProc
  *Loop\TickTraceUserData = TickTraceUserData
  *Loop\MaxUiWaitMs = #GAMELOOP_MaxUiWaitMs
  gGameLoop_LastError = ""
  ProcedureReturn #True
EndProcedure

; Idempotent cleanup: no heap storage is owned by GameLoop itself; sub-objects
; are static structures. Clears configuration, counters and callbacks.
Procedure.i GameLoopReset(*Loop.GameLoop)
  If *Loop = 0
    GameLoopSetError("GameLoopReset: loop pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Loop\Magic = 0
    FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
    *Loop\Magic = #GAMELOOP_Magic
    gGameLoop_LastError = ""
    ProcedureReturn #True
  EndIf
  If *Loop\Magic <> #GAMELOOP_Magic
    GameLoopSetError("GameLoopReset: loop has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Loop, Int(SizeOf(GameLoop)), 0)
  *Loop\Magic = #GAMELOOP_Magic
  *Loop\Ready = 0
  gGameLoop_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i GameLoopFillSnapshot(*Loop.GameLoop, *Snap.GameLoopSnapshot)
  If *Snap = 0
    ProcedureReturn #False
  EndIf
  If GameClockStateHash(@*Loop\Clock, @*Snap\StateHash) = #False
    ProcedureReturn #False
  EndIf
  *Snap\GameTic = *Loop\Clock\GameTic
  *Snap\LevelTime = *Loop\Clock\LevelTime
  *Snap\Paused = *Loop\Clock\Paused
  *Snap\PictureUpdateValid = *Loop\Clock\PictureUpdateValid
  *Snap\PictureUpdateTime = *Loop\Clock\PictureUpdateTime
  *Snap\PausePendingParity = *Loop\Clock\PausePendingParity
  *Snap\QuitPending = *Loop\Clock\QuitPending
  *Snap\ActiveTics = *Loop\Clock\ActiveTics
  *Snap\PausedTics = *Loop\Clock\PausedTics
  *Snap\LevelActiveTics = *Loop\Clock\LevelActiveTics
  *Snap\LevelPausedTics = *Loop\Clock\LevelPausedTics
  *Snap\SessionId = *Loop\Clock\SessionId
  *Snap\LevelId = *Loop\Clock\LevelId
  *Snap\TargetOuterTics = *Loop\TargetOuterTics
  *Snap\RawDueTotal = *Loop\Logic\RawDueTotal
  *Snap\AdmittedTotal = *Loop\Logic\AdmittedTotal
  *Snap\ExecutedTotal = *Loop\ExecutedTotal
  *Snap\DroppedTotal = *Loop\Logic\DroppedTotal
  *Snap\TerminalUnusedTotal = *Loop\TerminalUnusedTotal
  *Snap\UnexecutedTotal = *Loop\UnexecutedTotal
  *Snap\DropEvents = *Loop\Logic\DropEvents
  *Snap\MaxBatch = *Loop\Logic\MaxAdmitted
  *Snap\PumpCount = *Loop\Logic\PumpCount
  *Snap\PresentationUpdates = *Loop\PresentationUpdates
  *Snap\CoalescedPresentation = *Loop\CoalescedPresentation
  *Snap\PresentationOpportunities = *Loop\PresentationOpportunities
  *Snap\LogicPhase = *Loop\Logic\Phase
  *Snap\LogicFrequency = *Loop\Logic\Frequency
  If *Loop\UsePresentation <> 0
    *Snap\PresentationPhase = *Loop\Presentation\Phase
    *Snap\PresentationFrequency = *Loop\Presentation\Frequency
  Else
    *Snap\PresentationPhase = 0
    *Snap\PresentationFrequency = 0
  EndIf
  *Snap\PresentationSeq = *Loop\PresentationUpdates
  *Snap\StopReason = *Loop\StopReason
  ProcedureReturn #True
EndProcedure

; Computes a bounded positive GUI wait in milliseconds from the nearer of the
; logic and presentation rational deadlines. Used only when WaitMode is
; WaitEventPump; the actual next sample is always read from the clock.
Procedure.i GameLoopComputeWaitMs(*Loop.GameLoop, *OutMs.Long)
  Protected logicMs.l = 0
  Protected presMs.l = 0
  Protected chosen.l

  If *OutMs = 0
    ProcedureReturn #False
  EndIf
  If TickSchedulerWaitMilliseconds(@*Loop\Logic, *Loop\MaxUiWaitMs, @logicMs) = #False
    ProcedureReturn #False
  EndIf
  chosen = logicMs
  If *Loop\UsePresentation <> 0
    If TickSchedulerWaitMilliseconds(@*Loop\Presentation, *Loop\MaxUiWaitMs, @presMs) = #False
      ProcedureReturn #False
    EndIf
    If presMs < chosen
      chosen = presMs
    EndIf
  EndIf
  If chosen < 1
    chosen = 1
  EndIf
  If chosen > *Loop\MaxUiWaitMs
    chosen = *Loop\MaxUiWaitMs
  EndIf
  *OutMs\l = chosen
  ProcedureReturn #True
EndProcedure

Procedure GameLoopFail(*Loop.GameLoop, Stage.l, Message.s)
  *Loop\FailureStage = Stage
  *Loop\StopReason = #GAMELOOP_StopError
  gGameLoop_LastError = GameLoopStageName(Stage) + ": " + Message
EndProcedure

Procedure.i GameLoopRun(*Loop.GameLoop)
  Protected plan.TickPlan
  Protected presPlan.TickPlan
  Protected snapshot.GameLoopSnapshot
  Protected ok.i
  Protected status.i
  Protected counter.q = 0
  Protected pauseToggles.l = 0
  Protected quitReq.l = 0
  Protected executeCount.q = 0
  Protected terminalUnused.q = 0
  Protected remaining.q = 0
  Protected executedThisPump.q = 0
  Protected ticsToRun.q = 0
  Protected ticIndex.q = 0
  Protected unexecuted.q = 0
  Protected stepStop.i = #False
  Protected pendingWaitMs.l = 0
  Protected waitMs.l = 0
  Protected toggleIndex.l
  Protected max64.q = #GAMELOOP_MaxInt64

  If *Loop = 0
    GameLoopSetError("GameLoopRun: loop pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameLoopIsValid(*Loop) = #False
    GameLoopSetError("GameLoopRun: loop is not initialized or its state is invalid.")
    ProcedureReturn #False
  EndIf
  If *Loop\Running <> 0
    GameLoopSetError("GameLoopRun: loop is already running.")
    ProcedureReturn #False
  EndIf
  *Loop\Running = 1
  *Loop\StopReason = #GAMELOOP_StopNone
  *Loop\FailureStage = #GAMELOOP_StageNone
  *Loop\QuitObserved = 0
  gGameLoop_LastError = ""
  pendingWaitMs = 0

  While #True
    If *Loop\Clock\GameTic >= *Loop\TargetOuterTics
      *Loop\StopReason = #GAMELOOP_StopTickLimit
      Break
    EndIf

    ; 1. Bounded event pump / wait: controls apply before this pump's tics.
    pauseToggles = 0
    quitReq = 0
    If *Loop\EventPumpProc <> 0
      ok = CallFunctionFast(*Loop\EventPumpProc, *Loop\EventPumpUserData,
                            pendingWaitMs, @pauseToggles, @quitReq)
      If ok = 0
        GameLoopFail(*Loop, #GAMELOOP_StageEventPump, "event pump failed.")
        Break
      EndIf
      If pauseToggles < 0
        GameLoopFail(*Loop, #GAMELOOP_StageEventPump, "event pump returned a negative pause request count.")
        Break
      EndIf
      If pauseToggles > 0
        If *Loop\PauseRequestsTotal > max64 - pauseToggles
          GameLoopFail(*Loop, #GAMELOOP_StageEventPump, "pause request counter overflow.")
          Break
        EndIf
        *Loop\PauseRequestsTotal + pauseToggles
        For toggleIndex = 1 To (pauseToggles & 1)
          If GameClockRequestPauseToggle(@*Loop\Clock) = #False
            GameLoopFail(*Loop, #GAMELOOP_StageEventPump, GameClockLastError())
            Break
          EndIf
        Next
        If *Loop\StopReason = #GAMELOOP_StopError
          Break
        EndIf
      EndIf
      If quitReq <> 0
        *Loop\QuitObserved = 1
        If GameClockRequestQuit(@*Loop\Clock) = #False
          GameLoopFail(*Loop, #GAMELOOP_StageEventPump, GameClockLastError())
          Break
        EndIf
        *Loop\StopReason = #GAMELOOP_StopUserQuit
        Break
      EndIf
    EndIf
    pendingWaitMs = 0

    ; 2. Monotonic clock sample (or fake clock source).
    counter = 0
    ok = CallFunctionFast(*Loop\ClockProc, *Loop\ClockUserData, @counter)
    If ok = 0
      *Loop\SampleFailures + 1
      GameLoopFail(*Loop, #GAMELOOP_StageClockRead, "clock sample read failed.")
      Break
    EndIf
    If counter < 0
      *Loop\SampleFailures + 1
      GameLoopFail(*Loop, #GAMELOOP_StageClockRead, "clock returned a negative sample.")
      Break
    EndIf

    ; 3. Exact rational logic plan; invalid/decreasing samples reject transactionally.
    If TickSchedulerPlan(@*Loop\Logic, counter, @plan) = #False
      *Loop\SampleFailures + 1
      GameLoopFail(*Loop, #GAMELOOP_StageLogicScheduler, TickSchedulerLastError())
      Break
    EndIf

    ; 4. Terminal target limits admitted tics; unused is not dropped catch-up.
    remaining = *Loop\TargetOuterTics - *Loop\Clock\GameTic
    If remaining < 0
      remaining = 0
    EndIf
    If TickSchedulerLimitPlan(@plan, remaining, @executeCount, @terminalUnused) = #False
      GameLoopFail(*Loop, #GAMELOOP_StageLogicScheduler, TickSchedulerLastError())
      Break
    EndIf
    If *Loop\TerminalUnusedTotal > max64 - terminalUnused
      GameLoopFail(*Loop, #GAMELOOP_StageLogicScheduler, "terminal-unused counter overflow.")
      Break
    EndIf
    *Loop\TerminalUnusedTotal + terminalUnused

    executedThisPump = 0
    stepStop = #False
    ticsToRun = executeCount
    For ticIndex = 1 To ticsToRun
      status = GameClockStep(@*Loop\Clock)
      If status = #GAMECLOCK_StepActive Or status = #GAMECLOCK_StepPaused
        If *Loop\ExecutedTotal >= max64
          unexecuted = ticsToRun - executedThisPump
          If *Loop\UnexecutedTotal <= max64 - unexecuted
            *Loop\UnexecutedTotal + unexecuted
          EndIf
          GameLoopFail(*Loop, #GAMELOOP_StageGameStep, "executed tic counter overflow.")
          stepStop = #True
          Break
        EndIf
        *Loop\ExecutedTotal + 1
        executedThisPump + 1
        If *Loop\TickTraceProc <> 0
          If GameLoopFillSnapshot(*Loop, @snapshot) = #False
            unexecuted = ticsToRun - executedThisPump
            If *Loop\UnexecutedTotal <= max64 - unexecuted
              *Loop\UnexecutedTotal + unexecuted
            EndIf
            GameLoopFail(*Loop, #GAMELOOP_StageTickTrace, "cannot build tick trace snapshot: " + GameClockLastError())
            stepStop = #True
            Break
          EndIf
          If CallFunctionFast(*Loop\TickTraceProc, *Loop\TickTraceUserData, @snapshot) = 0
            unexecuted = ticsToRun - executedThisPump
            If *Loop\UnexecutedTotal <= max64 - unexecuted
              *Loop\UnexecutedTotal + unexecuted
            EndIf
            GameLoopFail(*Loop, #GAMELOOP_StageTickTrace, "tick trace callback failed.")
            stepStop = #True
            Break
          EndIf
        EndIf
      ElseIf status = #GAMECLOCK_StepQuit
        unexecuted = ticsToRun - executedThisPump
        If *Loop\UnexecutedTotal > max64 - unexecuted
          GameLoopFail(*Loop, #GAMELOOP_StageGameStep, "unexecuted counter overflow.")
          stepStop = #True
          Break
        EndIf
        *Loop\UnexecutedTotal + unexecuted
        *Loop\QuitObserved = 1
        *Loop\StopReason = #GAMELOOP_StopUserQuit
        stepStop = #True
        Break
      Else
        unexecuted = ticsToRun - executedThisPump
        If *Loop\UnexecutedTotal <= max64 - unexecuted
          *Loop\UnexecutedTotal + unexecuted
        EndIf
        GameLoopFail(*Loop, #GAMELOOP_StageGameStep, GameClockLastError())
        stepStop = #True
        Break
      EndIf
    Next
    If stepStop
      Break
    EndIf

    ; 5. Independent presentation cadence (at most one observer update per pump).
    If *Loop\UsePresentation <> 0
      If TickSchedulerPlan(@*Loop\Presentation, counter, @presPlan) = #False
        GameLoopFail(*Loop, #GAMELOOP_StagePresentationScheduler, TickSchedulerLastError())
        Break
      EndIf
      If *Loop\PresentationOpportunities > max64 - presPlan\RawDue
        GameLoopFail(*Loop, #GAMELOOP_StagePresentationScheduler, "presentation opportunity counter overflow.")
        Break
      EndIf
      *Loop\PresentationOpportunities + presPlan\RawDue
      If presPlan\RawDue > 0
        If *Loop\PresentationUpdates >= max64
          GameLoopFail(*Loop, #GAMELOOP_StageObserver, "presentation update counter overflow.")
          Break
        EndIf
        *Loop\PresentationUpdates + 1
        If *Loop\CoalescedPresentation > max64 - (presPlan\RawDue - 1)
          GameLoopFail(*Loop, #GAMELOOP_StageObserver, "coalesced presentation counter overflow.")
          Break
        EndIf
        *Loop\CoalescedPresentation + (presPlan\RawDue - 1)
        If GameLoopFillSnapshot(*Loop, @snapshot) = #False
          GameLoopFail(*Loop, #GAMELOOP_StageObserver, "cannot build observer snapshot: " + GameClockLastError())
          Break
        EndIf
        If CallFunctionFast(*Loop\ObserverProc, *Loop\ObserverUserData, @snapshot) = 0
          GameLoopFail(*Loop, #GAMELOOP_StageObserver, "observer failed after committed tics; simulation state retained.")
          Break
        EndIf
      EndIf
    EndIf

    If *Loop\Clock\GameTic >= *Loop\TargetOuterTics
      *Loop\StopReason = #GAMELOOP_StopTickLimit
      Break
    EndIf

    ; 6. Bounded wait/yield; actual time is always read from the clock next.
    Select *Loop\WaitMode
      Case #GAMELOOP_WaitNone
        pendingWaitMs = 0
      Case #GAMELOOP_WaitDelay1
        *Loop\WaitIterations + 1
        Delay(1)
        pendingWaitMs = 0
      Case #GAMELOOP_WaitEventPump
        *Loop\WaitIterations + 1
        If GameLoopComputeWaitMs(*Loop, @waitMs) = #False
          GameLoopFail(*Loop, #GAMELOOP_StageWait, TickSchedulerLastError())
          Break
        EndIf
        *Loop\LastWaitMs = waitMs
        pendingWaitMs = waitMs
    EndSelect
  Wend

  *Loop\Running = 0
  If *Loop\StopReason = #GAMELOOP_StopError
    If gGameLoop_LastError = ""
      gGameLoop_LastError = GameLoopStageName(*Loop\FailureStage) + ": loop terminated with an error."
    EndIf
    ProcedureReturn #False
  EndIf
  If *Loop\StopReason = #GAMELOOP_StopNone
    GameLoopFail(*Loop, #GAMELOOP_StageNone, "loop terminated without a stop reason.")
    ProcedureReturn #False
  EndIf
  gGameLoop_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
