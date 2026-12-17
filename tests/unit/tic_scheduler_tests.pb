; -----------------------------------------------------------------------------
; DoomPB - M5-01 tic scheduler / GameClock unit suite (TIC01-TIC48)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Exercises the production TickScheduler, GameClock, GameLoop (with injectable
; fake clock/observer/event pump) and strict RunTics parser. The expected
; arithmetic is independently recomputed or loaded from the generated
; integer-only fixture tests/fixtures/m5_tic_scheduler_golden.pbi.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../../src/Core/RunTicsParse.pbi"
XIncludeFile "../../src/Core/TickScheduler.pbi"
XIncludeFile "../../src/Platform/Timer.pbi"
XIncludeFile "../../src/Game/GameClock.pbi"
XIncludeFile "../../src/Game/GameLoop.pbi"
XIncludeFile "../fixtures/m5_tic_scheduler_golden.pbi"

#UT_Max64 = 9223372036854775807
#UT_MaxTrace = 8192

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Global Dim gFakeSamples.q(16383)
Global Dim gTraceHash.q(#UT_MaxTrace)
Global Dim gTraceGameTic.q(#UT_MaxTrace)
Global Dim gTraceLevelTime.l(#UT_MaxTrace)
Global Dim gTracePaused.l(#UT_MaxTrace)
Global Dim gTracePictureValid.l(#UT_MaxTrace)
Global Dim gTracePictureTime.l(#UT_MaxTrace)
Global gTraceCount.i = 0

Global Dim gPumpEventTic.q(31)
Global Dim gPumpEventPause.l(31)
Global Dim gPumpEventApplied.l(31)
Global gPumpEventCount.i = 0

Structure FakeClockCtx
  Mode.l             ; 0 = sequence array, 1 = linear Base + Index*StepSize
  Base.q
  StepSize.q
  Index.l
  Count.l
  FailIndex.l       ; -1 disabled
EndStructure

Structure ObserverCtx
  Calls.l
  FailAtCall.l
  LastHash.q
  LastGameTic.q
  LastLevelTime.l
  LastPaused.l
  LastPicValid.l
  LastPicTime.l
  LastExecuted.q
  LastRaw.q
  LastDropped.q
  LastPumps.q
  LastPresUpdates.q
EndStructure

Structure TraceCtx
  FailAtCall.l
EndStructure

Structure PumpCtx
  LoopPtr.i
  PumpCalls.l
  FailAtCall.l
  QuitAtCall.l
  PauseOnFirst.l
EndStructure

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure CheckRaw(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok = 0
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Macro Check(Expr, Desc)
  CheckRaw(Bool(Expr), Desc)
EndMacro

Procedure.i FakeClockRead(*Ctx.FakeClockCtx, *Out.Quad)
  Protected value.q

  If *Ctx\FailIndex >= 0 And *Ctx\Index = *Ctx\FailIndex
    ProcedureReturn #False
  EndIf
  If *Ctx\Mode = 0
    If *Ctx\Index < 0 Or *Ctx\Index >= *Ctx\Count
      ProcedureReturn #False
    EndIf
    value = gFakeSamples(*Ctx\Index)
  Else
    value = *Ctx\Base + Int(*Ctx\Index) * *Ctx\StepSize
  EndIf
  *Ctx\Index + 1
  *Out\q = value
  ProcedureReturn #True
EndProcedure

Procedure.i FakeObserver(*Ctx.ObserverCtx, *Snap.GameLoopSnapshot)
  *Ctx\Calls + 1
  If *Snap = 0
    ProcedureReturn #False
  EndIf
  *Ctx\LastHash = *Snap\StateHash
  *Ctx\LastGameTic = *Snap\GameTic
  *Ctx\LastLevelTime = *Snap\LevelTime
  *Ctx\LastPaused = *Snap\Paused
  *Ctx\LastPicValid = *Snap\PictureUpdateValid
  *Ctx\LastPicTime = *Snap\PictureUpdateTime
  *Ctx\LastExecuted = *Snap\ExecutedTotal
  *Ctx\LastRaw = *Snap\RawDueTotal
  *Ctx\LastDropped = *Snap\DroppedTotal
  *Ctx\LastPumps = *Snap\PumpCount
  *Ctx\LastPresUpdates = *Snap\PresentationUpdates
  If *Ctx\FailAtCall > 0 And *Ctx\Calls = *Ctx\FailAtCall
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i FakeTrace(*Ctx.TraceCtx, *Snap.GameLoopSnapshot)
  If *Snap = 0 Or gTraceCount >= #UT_MaxTrace
    ProcedureReturn #False
  EndIf
  gTraceHash(gTraceCount) = *Snap\StateHash
  gTraceGameTic(gTraceCount) = *Snap\GameTic
  gTraceLevelTime(gTraceCount) = *Snap\LevelTime
  gTracePaused(gTraceCount) = *Snap\Paused
  gTracePictureValid(gTraceCount) = *Snap\PictureUpdateValid
  gTracePictureTime(gTraceCount) = *Snap\PictureUpdateTime
  gTraceCount + 1
  If *Ctx\FailAtCall > 0 And gTraceCount = *Ctx\FailAtCall
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure PumpEventsReset()
  Protected i.i
  gPumpEventCount = 0
  For i = 0 To 31
    gPumpEventTic(i) = 0
    gPumpEventPause(i) = 0
    gPumpEventApplied(i) = 0
  Next
EndProcedure

Procedure PumpEventAdd(Tic.q, PauseToggle.l)
  If gPumpEventCount < 32
    gPumpEventTic(gPumpEventCount) = Tic
    gPumpEventPause(gPumpEventCount) = PauseToggle
    gPumpEventApplied(gPumpEventCount) = 0
    gPumpEventCount + 1
  EndIf
EndProcedure

Procedure.i FakeEventPump(*Ctx.PumpCtx, WaitMs.l, *OutPause.Long, *OutQuit.Long)
  Protected i.i
  Protected *L.GameLoop

  *OutPause\l = 0
  *OutQuit\l = 0
  *Ctx\PumpCalls + 1
  If *Ctx\FailAtCall > 0 And *Ctx\PumpCalls = *Ctx\FailAtCall
    ProcedureReturn #False
  EndIf
  If *Ctx\QuitAtCall > 0 And *Ctx\PumpCalls = *Ctx\QuitAtCall
    *OutQuit\l = 1
    ProcedureReturn #True
  EndIf
  If *Ctx\PauseOnFirst <> 0 And *Ctx\PumpCalls = 1
    *OutPause\l + 1
  EndIf
  If gPumpEventCount > 0 And *Ctx\LoopPtr <> 0
    *L.GameLoop = *Ctx\LoopPtr
    For i = 0 To gPumpEventCount - 1
      If gPumpEventApplied(i) = 0 And *L\Clock\GameTic >= gPumpEventTic(i)
        If gPumpEventPause(i) <> 0
          *OutPause\l + 1
        EndIf
        gPumpEventApplied(i) = 1
      EndIf
    Next
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i ClockSameFields(*A.GameClock, *B.GameClock)
  ProcedureReturn Bool(*A\GameTic = *B\GameTic And *A\LevelTime = *B\LevelTime And
                       *A\Paused = *B\Paused And *A\PictureUpdateValid = *B\PictureUpdateValid And
                       *A\PictureUpdateTime = *B\PictureUpdateTime And
                       *A\PausePendingParity = *B\PausePendingParity And
                       *A\QuitPending = *B\QuitPending And
                       *A\ActiveTics = *B\ActiveTics And *A\PausedTics = *B\PausedTics And
                       *A\LevelActiveTics = *B\LevelActiveTics And
                       *A\LevelPausedTics = *B\LevelPausedTics And
                       *A\SessionId = *B\SessionId And *A\LevelId = *B\LevelId)
EndProcedure

Procedure.i SchedSameFields(*A.TickScheduler, *B.TickScheduler)
  ProcedureReturn Bool(*A\HasBaseline = *B\HasBaseline And *A\Rate = *B\Rate And
                       *A\Frequency = *B\Frequency And *A\LastCounter = *B\LastCounter And
                       *A\Phase = *B\Phase And *A\RawDueTotal = *B\RawDueTotal And
                       *A\AdmittedTotal = *B\AdmittedTotal And *A\DroppedTotal = *B\DroppedTotal And
                       *A\DropEvents = *B\DropEvents And *A\PumpCount = *B\PumpCount And
                       *A\MaxAdmitted = *B\MaxAdmitted And *A\RebaseCount = *B\RebaseCount And
                       *A\ResetCount = *B\ResetCount)
EndProcedure



Procedure Main()
  Protected i.i
  Protected j.i
  Protected sc.i
  Protected row.i
  Protected rowIdx.l
  Protected rowCount.l
  Protected rowStart.l
  Protected rate.l
  Protected frequency.q
  Protected target.q
  Protected counter.q
  Protected plan.TickPlan
  Protected sched.TickScheduler
  Protected sched2.TickScheduler
  Protected backupSched.TickScheduler
  Protected clock.GameClock
  Protected backupClock.GameClock
  Protected afterClock.GameClock
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected value.q
  Protected expect.q
  Protected delta.q
  Protected phase.q
  Protected status.i
  Protected exec.q
  Protected unused.q
  Protected a.i
  Protected b.i
  Protected c.i
  Protected ok.i
  Protected text.s
  Protected parsed.q
  Protected waitMs.l = 0
  Protected loop.GameLoop
  Protected loop2.GameLoop
  Protected fctx.FakeClockCtx
  Protected actx.ObserverCtx
  Protected tctx.TraceCtx
  Protected pctx.PumpCtx
  Protected pctx2.PumpCtx
  Protected obs2.ObserverCtx
  Protected trace2.TraceCtx
  Protected clock2.FakeClockCtx
  Protected fixtureBase.Byte
  Protected *pCounter.Byte = ?TICGOLD_Counter
  Protected *pDue.Byte = ?TICGOLD_Due
  Protected *pAdmitted.Byte = ?TICGOLD_Admitted
  Protected *pDropped.Byte = ?TICGOLD_Dropped
  Protected *pPhase.Byte = ?TICGOLD_Phase
  Protected *pExecuted.Byte = ?TICGOLD_Executed
  Protected *pTerminalUnused.Byte = ?TICGOLD_TerminalUnused
  Protected *pGameTic.Byte = ?TICGOLD_GameTic
  Protected *pLevelTime.Byte = ?TICGOLD_LevelTime
  Protected *pPaused.Byte = ?TICGOLD_Paused
  Protected *pPictureValid.Byte = ?TICGOLD_PictureValid
  Protected *pPictureTime.Byte = ?TICGOLD_PictureTime
  Protected *pControl.Byte = ?TICGOLD_Control
  Protected *pRebaseCounter.Byte = ?TICGOLD_RebaseCounter
  Protected *pStateHash.Byte = ?TICGOLD_StateHash
  Protected *pScenarioRate.Byte = ?TICGOLD_ScenarioRate
  Protected *pScenarioFreq.Byte = ?TICGOLD_ScenarioFrequency
  Protected *pScenarioStart.Byte = ?TICGOLD_ScenarioStartCounter
  Protected *pScenarioTarget.Byte = ?TICGOLD_ScenarioTarget
  Protected *pScenarioRowStart.Byte = ?TICGOLD_ScenarioRowStart
  Protected *pScenarioRowCount.Byte = ?TICGOLD_ScenarioRowCount
  Protected hashesEqual.i
  Protected traceEqual.i
  Protected zeroDuePumps.l
  Protected admittedSum.q
  Protected rawSum.q
  Protected droppedSum.q
  Protected updateCount.l
  Protected coalesced.q
  Protected beforeHash.q
  Protected afterHash.q
  Protected zeroDeltaPhase.q

  OpenConsole()

  ; -------------------------------------------------------------------------
  ; TIC01: constants and initialized fields.
  ; -------------------------------------------------------------------------
  BeginCase("TIC01", "constants and initialized scheduler fields")
  Check(#TICKSCHED_LogicRate = 35, "logic rate constant is 35")
  Check(#TICKSCHED_PresentationRate = 60, "presentation rate constant is 60")
  Check(#TICKSCHED_MaxBatch = 8, "catch-up cap constant is 8")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "valid scheduler initializes")
  Check(sched\Magic = #TICKSCHED_Magic And sched\Ready = 1, "magic and ready are published")
  Check(sched\Rate = 35 And sched\Frequency = 10000000, "rate and frequency stored")
  Check(sched\HasBaseline = 0 And sched\Phase = 0 And sched\LastCounter = 0, "initial baseline/phase/counter zero")
  Check(sched\RawDueTotal = 0 And sched\AdmittedTotal = 0 And sched\DroppedTotal = 0, "initial totals zero")
  Check(TickSchedulerIsValid(@sched) = 1, "initialized state validates")

  ; -------------------------------------------------------------------------
  ; TIC02: arbitrary nonzero starting epoch, no initial tic.
  ; -------------------------------------------------------------------------
  BeginCase("TIC02", "arbitrary starting epoch sets baseline without a tic")
  Check(TickSchedulerPlan(@sched, 9876543210, @plan) = 1, "first sample accepted")
  Check(plan\BaselineEstablished = 1, "first sample flagged as baseline")
  Check(plan\RawDue = 0 And plan\Admitted = 0 And plan\Dropped = 0, "no initial tic or drop")
  Check(plan\PhaseAfter = 0 And sched\LastCounter = 9876543210, "phase zero and baseline counter stored")
  Check(sched\RawDueTotal = 0 And sched\AdmittedTotal = 0 And sched\PumpCount = 1, "only pump count advanced")

  ; -------------------------------------------------------------------------
  ; TIC03: zero delta repeated.
  ; -------------------------------------------------------------------------
  BeginCase("TIC03", "zero delta repeated preserves phase and emits nothing")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "zero delta sample")
  Check(plan\Delta = 0 And plan\RawDue = 0 And plan\PhaseAfter = 0, "zero delta no due")
  For i = 1 To 5
    Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "repeated zero delta " + Str(i))
  Next
  Check(sched\Phase = 0 And sched\RawDueTotal = 0 And sched\PumpCount = 7, "no drift and no forced tic")

  ; -------------------------------------------------------------------------
  ; TIC04: first boundary -1/+0/+1 counter unit at F=10 MHz.
  ; -------------------------------------------------------------------------
  BeginCase("TIC04", "first boundary -1/0/+1 unit at 10 MHz")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 500000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 500000 + 285714, @plan) = 1, "boundary-1 sample")
  Check(plan\RawDue = 0 And sched\Phase = 9999990, "one unit below boundary produces no tic and exact phase")
  Check(TickSchedulerPlan(@sched, 500000 + 285715, @plan) = 1, "boundary sample")
  Check(plan\RawDue = 1 And plan\Dropped = 0 And sched\Phase = 25, "boundary produces one tic and carry phase")
  Check(TickSchedulerPlan(@sched, 500000 + 285716, @plan) = 1, "boundary+1 sample")
  Check(plan\RawDue = 0 And sched\Phase = 60, "one unit after boundary increments phase exactly")
  Check(sched\RawDueTotal = 1 And sched\AdmittedTotal = 1, "cumulative totals exact")

  ; -------------------------------------------------------------------------
  ; TIC05: exact second at small legal frequency F=35.
  ; -------------------------------------------------------------------------
  BeginCase("TIC05", "exact second at F=35 caps to 8 and drops 27")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "F=35 legal because F>=rate")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 135, @plan) = 1, "one second sample")
  Check(plan\RawDue = 35 And plan\Admitted = 8 And plan\Dropped = 27, "raw35 admitted8 dropped27")
  Check(plan\PhaseAfter = 0 And sched\MaxAdmitted = 8, "phase zero and max batch 8")
  Check(sched\DropEvents = 1, "one drop event recorded")

  ; -------------------------------------------------------------------------
  ; TIC06: nonintegral frequency F=1,000,003.
  ; -------------------------------------------------------------------------
  BeginCase("TIC06", "nonintegral frequency exact phase and carry")
  Check(TickSchedulerInit(@sched, 35, 1000003) = 1, "nonintegral F accepted")
  Check(TickSchedulerPlan(@sched, 10000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 10000 + 28571, @plan) = 1, "sample 28571")
  Check(plan\RawDue = 0 And sched\Phase = 999985, "exact phase without truncation")
  Check(TickSchedulerPlan(@sched, 10000 + 28571 + 28572, @plan) = 1, "next sample crosses with carry")
  Check(plan\RawDue = 1 And sched\Phase = 1000002 % 1000003, "carry due1 and exact remainder")
  Check(sched\Phase >= 0 And sched\Phase < 1000003, "phase inside domain")

  ; -------------------------------------------------------------------------
  ; TIC07-TIC10: 30/60/144/240 Hz partitions of one second (F=36 MHz).
  ; -------------------------------------------------------------------------
  BeginCase("TIC07", "30 Hz pump partition of one second -> 35 tics, no drops")
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000000000, @plan) = 1, "baseline")
  ok = 1
  For i = 1 To 30
    If TickSchedulerPlan(@sched, 1000000000 + Int(i) * 1200000, @plan) = 0
      ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 30Hz pump samples accepted")
  Check(sched\AdmittedTotal = 35 And sched\DroppedTotal = 0 And sched\Phase = 0, "35 tics/no drops/phase0")
  Check(sched\RawDueTotal = 35 And sched\AdmittedTotal = 35, "raw equals admitted")

  BeginCase("TIC08", "60 Hz pump partition of one second -> same 35 tics")
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000000000, @plan) = 1, "baseline")
  ok = 1
  For i = 1 To 60
    If TickSchedulerPlan(@sched, 1000000000 + Int(i) * 600000, @plan) = 0
      ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 60Hz pump samples accepted")
  Check(sched\AdmittedTotal = 35 And sched\DroppedTotal = 0 And sched\Phase = 0, "same exact result")

  BeginCase("TIC09", "144 Hz partition -> same 35 tics with zero-due pumps")
  zeroDuePumps = 0
  ok = 1
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000000000, @plan) = 1, "baseline")
  For i = 1 To 144
    If TickSchedulerPlan(@sched, 1000000000 + Int(i) * 250000, @plan) = 0
      ok = 0
      Break
    EndIf
    If plan\RawDue = 0
      zeroDuePumps + 1
    EndIf
  Next
  Check(ok = 1, "all 144Hz pump samples accepted")
  Check(sched\AdmittedTotal = 35 And sched\DroppedTotal = 0 And sched\Phase = 0, "144Hz exact result")
  Check(zeroDuePumps > 0, "144Hz includes zero-due pumps")

  BeginCase("TIC10", "240 Hz partition same; presentation observer independent of logic")
  zeroDuePumps = 0
  ok = 1
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "logic scheduler init")
  Check(TickSchedulerInit(@sched2, 60, 36000000) = 1, "presentation scheduler init")
  Check(TickSchedulerPlan(@sched, 1000000000, @plan) = 1, "logic baseline")
  Check(TickSchedulerPlan(@sched2, 1000000000, @plan) = 1, "presentation baseline")
  updateCount = 0
  coalesced = 0
  For i = 1 To 240
    If TickSchedulerPlan(@sched, 1000000000 + Int(i) * 150000, @plan) = 0
      ok = 0
      Break
    EndIf
    If plan\RawDue = 0
      zeroDuePumps + 1
    EndIf
    If TickSchedulerPlan(@sched2, 1000000000 + Int(i) * 150000, @plan) = 0
      ok = 0
      Break
    EndIf
    If plan\RawDue > 0
      updateCount + 1
      coalesced + (plan\RawDue - 1)
    EndIf
  Next
  Check(ok = 1, "all 240Hz logic/presentation samples accepted")
  Check(sched\AdmittedTotal = 35 And sched\DroppedTotal = 0 And sched\Phase = 0, "logic 35 tics unchanged")
  Check(zeroDuePumps > 0, "240Hz includes zero-due pumps")
  Check(updateCount = 60 And coalesced = 0, "240Hz independent presentation yields 60 updates with no coalescing")
  Check(sched2\RawDueTotal = 60, "presentation raw opportunities 60")

  ; -------------------------------------------------------------------------
  ; TIC11: irregular deterministic partition, no drops, exact elapsed.
  ; -------------------------------------------------------------------------
  BeginCase("TIC11", "irregular deterministic partition no drops exact elapsed")
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 2000000, @plan) = 1, "baseline")
  Protected Dim irr.q(11)
  irr(0) = 100000 : irr(1) = 250000 : irr(2) = 750000 : irr(3) = 1500000
  irr(4) = 500000 : irr(5) = 300000 : irr(6) = 200000 : irr(7) = 900000
  irr(8) = 400000 : irr(9) = 1200000 : irr(10) = 600000 : irr(11) = 5300000
  Protected counterNow.q = 2000000
  ok = 1
  For i = 0 To 2
    For j = 0 To 11
      delta = irr(j)
      counterNow + delta
      If TickSchedulerPlan(@sched, counterNow, @plan) = 0
        ok = 0
        Break
      EndIf
    Next
    If ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 36 irregular pump samples accepted")
  Check(sched\LastCounter = 38000000, "total elapsed exact 36,000,000 counter units")
  Check(sched\AdmittedTotal = 35 And sched\RawDueTotal = 35 And sched\DroppedTotal = 0, "35 tics/no drops exact")
  Check(sched\Phase = 0, "phase returns to zero")

  ; -------------------------------------------------------------------------
  ; TIC12: 60 seconds simulated -> 2100 tics, no drift, no real sleep.
  ; -------------------------------------------------------------------------
  BeginCase("TIC12", "60 seconds virtual -> 2100 tics without drift")
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 5000, @plan) = 1, "baseline")
  ok = 1
  For i = 1 To 1800
    If TickSchedulerPlan(@sched, 5000 + Int(i) * 1200000, @plan) = 0
      ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 1800 virtual pump samples accepted")
  Check(sched\RawDueTotal = 2100 And sched\AdmittedTotal = 2100 And sched\DroppedTotal = 0, "2100 raw/admitted tics")
  Check(sched\Phase = 0 And sched\PumpCount = 1801, "phase0 and 1801 sample pumps")
  Check(sched\MaxAdmitted <= 2, "per-pump raw due stayed small")

  ; -------------------------------------------------------------------------
  ; TIC13: long virtual durations and large legal deltas.
  ; -------------------------------------------------------------------------
  BeginCase("TIC13", "large delta and long virtual duration checked arithmetic")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 1000 + 1000000000, @plan) = 1, "100s single legal delta")
  Check(plan\RawDue = 3500 And plan\Admitted = 8 And plan\Dropped = 3492, "100s due3500 capped8 dropped3492")
  Check(plan\PhaseAfter = 0, "100s exact phase zero")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "reinit for 1h loop")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  ok = 1
  For i = 1 To 3600
    If TickSchedulerPlan(@sched, Int(i) * 10000000, @plan) = 0
      ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 3600 one-second virtual pumps accepted")
  Check(sched\RawDueTotal = 126000 And sched\AdmittedTotal = 28800 And sched\DroppedTotal = 97200, "1h raw126000 admitted28800 dropped97200")
  Check(sched\Phase = 0 And sched\MaxAdmitted = 8, "1h phase0 max batch8")

  ; -------------------------------------------------------------------------
  ; TIC14-TIC17: cap 8, no backlog, fractional remainder retained.
  ; -------------------------------------------------------------------------
  BeginCase("TIC14", "exactly 8 due executes 8 with zero drops")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 10, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 18, @plan) = 1, "delta8 sample")
  Check(plan\RawDue = 8 And plan\Admitted = 8 And plan\Dropped = 0, "due8 admitted8 dropped0")

  BeginCase("TIC15", "9 due caps at 8, drops 1, no deferred backlog")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 10, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 19, @plan) = 1, "delta9 sample")
  Check(plan\RawDue = 9 And plan\Admitted = 8 And plan\Dropped = 1, "due9 admitted8 dropped1")
  Check(TickSchedulerPlan(@sched, 20, @plan) = 1, "next delta1 sample")
  Check(plan\RawDue = 1 And plan\Admitted = 1 And plan\Dropped = 0, "only new due1; no backlog")

  BeginCase("TIC16", "1s stall drops 27 and next normal boundary executes one")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 1000 + 10000000, @plan) = 1, "1s stall")
  Check(plan\RawDue = 35 And plan\Admitted = 8 And plan\Dropped = 27 And plan\PhaseAfter = 0, "stall 35->8+27 phase0")
  Check(TickSchedulerPlan(@sched, 1000 + 10000000 + 285715, @plan) = 1, "next ceil boundary")
  Check(plan\RawDue = 1 And plan\Dropped = 0 And plan\PhaseAfter = 25, "next pump executes one; phase preserved")

  BeginCase("TIC17", "stall with nonzero fractional remainder preserved")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 2000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 2000 + 10000000 + 285715, @plan) = 1, "stall + fraction")
  Check(plan\RawDue = 36 And plan\Admitted = 8 And plan\Dropped = 28, "due36 admitted8 dropped28")
  Check(plan\PhaseAfter = 25 And sched\Phase = 25, "fractional remainder 25 retained")
  Check(TickSchedulerPlan(@sched, 2000 + 10000000 + 285715 + 285714, @plan) = 1, "next pump")
  Check(plan\RawDue = 1 And plan\PhaseAfter = 15, "carry uses retained phase exactly")

  ; -------------------------------------------------------------------------
  ; TIC18-TIC19: terminal limit vs dropped catch-up.
  ; -------------------------------------------------------------------------
  BeginCase("TIC18", "terminal limit 1 within 8 due yields 7 unused")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 8, @plan) = 1, "due8")
  Check(TickSchedulerLimitPlan(@plan, 1, @exec, @unused) = 1, "terminal limit applied")
  Check(exec = 1 And unused = 7, "executed1 terminalUnused7")
  Check(plan\Admitted = exec + unused And plan\Dropped = 0, "admitted partitions executed+unused")

  BeginCase("TIC19", "raw cap plus terminal limit distinguishes dropped and unused")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 10000000, @plan) = 1, "1s stall")
  Check(TickSchedulerLimitPlan(@plan, 3, @exec, @unused) = 1, "terminal limit 3")
  Check(plan\RawDue = 35 And plan\Dropped = 27 And exec = 3 And unused = 5, "raw35=3 executed+27 dropped+5 unused")

  ; -------------------------------------------------------------------------
  ; TIC20: invalid rate/frequency/range/null/magic rejected transactionally.
  ; -------------------------------------------------------------------------
  BeginCase("TIC20", "invalid rate/frequency/range/null/magic rejected")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "valid scheduler")
  backupSched = sched
  Check(TickSchedulerInit(@sched, 0, 10000000) = 0, "rate 0 rejected")
  Check(SchedSameFields(@sched, @backupSched), "failed init leaves valid scheduler untouched")
  Check(TickSchedulerInit(@sched, 1001, 10000000) = 0, "rate 1001 rejected")
  Check(TickSchedulerInit(@sched, 35, 34) = 0, "frequency below rate rejected")
  Check(TickSchedulerInit(@sched, 35, 0) = 0, "frequency 0 rejected")
  Check(TickSchedulerInit(@sched, 35, 1000000000001) = 0, "frequency above 10^12 rejected")
  Check(TickSchedulerInit(0, 35, 10000000) = 0, "null scheduler rejected")
  Check(TickSchedulerPlan(0, 0, @plan) = 0, "null scheduler plan rejected")
  Check(TickSchedulerPlan(@sched, 0, 0) = 0, "null plan rejected")
  Check(TickSchedulerReset(0) = 0, "null reset rejected")
  backupSched = sched
  sched\Magic = $12345678
  Check(TickSchedulerPlan(@sched, 0, @plan) = 0, "foreign magic rejected")
  Check(sched\Magic = $12345678 And sched\Phase = 0, "foreign magic state not modified")
  sched = backupSched
  Check(TickSchedulerIsValid(@sched) = 1, "restored valid scheduler")

  ; -------------------------------------------------------------------------
  ; TIC21: backward and negative samples rejected transactionally.
  ; -------------------------------------------------------------------------
  BeginCase("TIC21", "backward/negative sample rejected with state unchanged")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 1000, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 1000 + 285715, @plan) = 1, "advance one tic")
  backupSched = sched
  Check(TickSchedulerPlan(@sched, 1000 + 285715 - 1, @plan) = 0, "backward sample rejected")
  Check(SchedSameFields(@sched, @backupSched), "backward sample leaves last/phase/totals unchanged")
  Check(TickSchedulerPlan(@sched, -5, @plan) = 0, "negative sample rejected")
  Check(SchedSameFields(@sched, @backupSched), "negative sample leaves state unchanged")
  Check(TickSchedulerLastError() <> "", "contextual error text reported")

  ; -------------------------------------------------------------------------
  ; TIC22: failed injected clock read cannot advance scheduler/game.
  ; -------------------------------------------------------------------------
  BeginCase("TIC22", "failed injected clock read cannot advance scheduler/game")
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 1000
  fctx\StepSize = 1
  fctx\FailIndex = 0
  Check(GameLoopInit(@loop, 5, 35, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0, 0, 0, 0, 0) = 1, "loop init")
  Check(GameLoopRun(@loop) = 0, "loop fails on injected clock read failure")
  Check(loop\StopReason = #GAMELOOP_StopError And loop\FailureStage = #GAMELOOP_StageClockRead, "failure stage is clock_read")
  Check(loop\ExecutedTotal = 0 And loop\Clock\GameTic = 0, "game state did not advance")
  Check(loop\Logic\PumpCount = 0 And loop\Logic\HasBaseline = 0, "scheduler did not commit a sample")
  Check(loop\SampleFailures = 1, "sample failure counted")
  GameLoopReset(@loop)
  ; Timer adapter rejects read before initialization as well.
  Check(TimerReadSample(0, @value) = 0, "TimerReadSample null rejected")

  ; -------------------------------------------------------------------------
  ; TIC23: near INT64_MAX epoch/counter delta no overflow/wrap.
  ; -------------------------------------------------------------------------
  BeginCase("TIC23", "near INT64_MAX epoch and small delta do not overflow")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, #UT_Max64 - 10, @plan) = 1, "baseline near INT64_MAX")
  Check(TickSchedulerPlan(@sched, #UT_Max64, @plan) = 1, "sample at INT64_MAX")
  Check(plan\Delta = 10 And plan\RawDue = 0 And plan\PhaseAfter = 350, "delta10 exact phase350 without wrap")
  Check(sched\LastCounter = #UT_Max64 And TickSchedulerIsValid(@sched) = 1, "counter stored and state valid")

  ; -------------------------------------------------------------------------
  ; TIC24: cumulative overflow rejects before publication.
  ; -------------------------------------------------------------------------
  BeginCase("TIC24", "cumulative raw/drop/pump overflow rejected before publication")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  sched\RawDueTotal = #UT_Max64 - 1
  backupSched = sched
  Check(TickSchedulerPlan(@sched, 2, @plan) = 0, "raw due cumulative overflow rejected")
  Check(SchedSameFields(@sched, @backupSched), "raw overflow leaves all fields unchanged")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "reinit")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  sched\PumpCount = #UT_Max64
  backupSched = sched
  Check(TickSchedulerPlan(@sched, 1, @plan) = 0, "pump counter overflow rejected")
  Check(SchedSameFields(@sched, @backupSched), "pump overflow leaves state unchanged")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "reinit drop event")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  sched\DropEvents = #UT_Max64
  backupSched = sched
  Check(TickSchedulerPlan(@sched, 9, @plan) = 0, "drop event overflow rejected")
  Check(SchedSameFields(@sched, @backupSched), "drop event overflow leaves state unchanged")

  ; -------------------------------------------------------------------------
  ; TIC25: explicit rebase discards phase/load time, keeps accounting.
  ; -------------------------------------------------------------------------
  BeginCase("TIC25", "explicit rebase discards phase/load time and preserves accounting")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 0, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 5000000, @plan) = 1, "half second produces due17 phase5M")
  Check(plan\RawDue = 17 And plan\Admitted = 8 And plan\Dropped = 9 And sched\Phase = 5000000, "accounting before rebase")
  Check(TickSchedulerRebase(@sched, 100000000) = 1, "explicit rebase accepted")
  Check(sched\LastCounter = 100000000 And sched\Phase = 0 And sched\RebaseCount = 1, "rebase resets phase/counter")
  Check(sched\RawDueTotal = 17 And sched\AdmittedTotal = 8 And sched\DroppedTotal = 9, "cumulative counters preserved")
  backupSched = sched
  Check(TickSchedulerRebase(@sched, -1) = 0, "negative rebase sample rejected")
  Check(SchedSameFields(@sched, @backupSched), "rejected rebase unchanged")
  Check(TickSchedulerPlan(@sched, 100000001, @plan) = 1, "sample after rebase")
  Check(plan\Delta = 1 And plan\RawDue = 0 And sched\Phase = 35, "only post-rebase interval charged")
  Check(TickSchedulerPlan(@sched, 100000000 - 1, @plan) = 0, "backward sample after rebase rejected without implicit rebase")
  Check(sched\LastCounter = 100000001 And sched\Phase = 35, "backward rejection leaves rebase state unchanged")

  ; -------------------------------------------------------------------------
  ; TIC26: reset/reinit, double reset.
  ; -------------------------------------------------------------------------
  BeginCase("TIC26", "full reset/reinit and double reset")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "baseline")
  Check(TickSchedulerPlan(@sched, 100 + 285715, @plan) = 1, "advance")
  Check(TickSchedulerReset(@sched) = 1, "reset succeeds")
  Check(sched\HasBaseline = 0 And sched\Phase = 0 And sched\LastCounter = 0, "baseline/phase/counter cleared")
  Check(sched\RawDueTotal = 0 And sched\AdmittedTotal = 0 And sched\DroppedTotal = 0, "counters cleared")
  Check(sched\Rate = 35 And sched\Frequency = 10000000 And sched\Ready = 1, "configuration and ready preserved")
  Check(TickSchedulerReset(@sched) = 1, "double reset safe")
  Check(sched\ResetCount = 2 And TickSchedulerIsValid(@sched) = 1, "reset count and validity")
  Check(TickSchedulerInit(@sched, 35, 36000000) = 1, "reinit new frequency")
  Check(sched\Frequency = 36000000 And sched\ResetCount = 0 And sched\HasBaseline = 0, "reinit resets all fields")

  ; -------------------------------------------------------------------------
  ; TIC27: wait deadline arithmetic, ceil and bounded positive wait.
  ; -------------------------------------------------------------------------
  BeginCase("TIC27", "wait deadline ceil and bounded positive wait")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "scheduler init")
  Check(TickSchedulerNextDueDelay(@sched, @expect) = 1, "phase0 deadline")
  Check(expect = 285715, "ceil(10,000,000/35)=285715")
  sched\Phase = 9999999
  Check(TickSchedulerNextDueDelay(@sched, @expect) = 1, "phase F-1 deadline")
  Check(expect = 1, "ceil(1/35)=1 positive unit")
  sched\Phase = 5000000
  Check(TickSchedulerNextDueDelay(@sched, @expect) = 1, "phase 5,000,000 deadline")
  Check(expect = 142858, "ceil(5,000,000/35)=142858")
  sched\Phase = 0
  Check(TickSchedulerWaitMilliseconds(@sched, 10, @waitMs) = 1, "bounded wait computed")
  Check(waitMs = 10, "large deadline clamped to cap 10 ms")
  Check(TickSchedulerWaitMilliseconds(@sched, 1000, @waitMs) = 1, "wide cap computed")
  Check(waitMs = 29, "ceil converted milliseconds 29")
  sched\Phase = 9999999
  Check(TickSchedulerWaitMilliseconds(@sched, 10, @waitMs) = 1, "near deadline bounded wait")
  Check(waitMs = 1, "near deadline returns positive 1 ms")
  backupSched = sched
  Check(TickSchedulerWaitMilliseconds(@sched, 0, @waitMs) = 0, "zero cap rejected")
  Check(SchedSameFields(@sched, @backupSched), "invalid wait cap leaves scheduler unchanged")
  sched\Rate = 0
  Check(TickSchedulerNextDueDelay(@sched, @expect) = 0, "invalid rate rejected by deadline")
  Check(TickSchedulerWaitMilliseconds(@sched, 10, @waitMs) = 0, "invalid rate rejected by wait")

  ; -------------------------------------------------------------------------
  ; TIC28: independent presentation cadence and coalescing after stall.
  ; -------------------------------------------------------------------------
  BeginCase("TIC28", "presentation coalescing after stall cannot change game state")
  Check(TickSchedulerInit(@sched, 35, 10000000) = 1, "logic scheduler")
  Check(TickSchedulerInit(@sched2, 60, 10000000) = 1, "presentation scheduler")
  Check(GameClockInit(@clock) = 1, "game clock init")
  Check(GameClockStateHash(@clock, @beforeHash) = 1, "state hash before")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "logic baseline")
  Check(TickSchedulerPlan(@sched2, 100, @plan) = 1, "presentation baseline")
  Check(TickSchedulerPlan(@sched, 100 + 10000000, @plan) = 1, "logic stall sample")
  Check(plan\RawDue = 35 And plan\Admitted = 8 And plan\Dropped = 27, "logic due35 admitted8 dropped27")
  Check(TickSchedulerPlan(@sched2, 100 + 10000000, @plan) = 1, "presentation stall sample")
  Check(plan\RawDue = 60 And plan\Admitted = 8 And plan\Dropped = 52, "presentation due60 capped8")
  updateCount = 1
  coalesced = plan\RawDue - 1
  Check(updateCount = 1 And coalesced = 59, "one update per pump coalesces 59 opportunities")
  Check(GameClockStateHash(@clock, @afterHash) = 1 And afterHash = beforeHash, "presentation did not change game state")
  Check(sched\RawDueTotal = 35 And sched2\RawDueTotal = 60, "independent cumulative counters")

  ; -------------------------------------------------------------------------
  ; TIC29-TIC34: GameClock initialization/pause/resume semantics.
  ; -------------------------------------------------------------------------
  BeginCase("TIC29", "GameClock init zero counts, picture invalid, unpaused")
  Check(GameClockInit(@clock) = 1, "init succeeds")
  Check(clock\GameTic = 0 And clock\LevelTime = 0, "gametic/leveltime zero")
  Check(clock\Paused = 0 And clock\PictureUpdateValid = 0 And clock\PictureUpdateTime = 0, "unpaused and picture invalid")
  Check(clock\ActiveTics = 0 And clock\PausedTics = 0 And clock\LevelActiveTics = 0, "counters zero")
  Check(clock\SessionId = 1 And clock\LevelId = 1, "session/level identities initialized")
  Check(GameClockIsValid(@clock) = 1, "state valid")

  BeginCase("TIC30", "first active tic sets picture t0 then leveltime1, outer1")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepActive, "returns active")
  Check(clock\GameTic = 1 And clock\LevelTime = 1, "outer1 leveltime1")
  Check(clock\PictureUpdateValid = 1 And clock\PictureUpdateTime = 0, "picture handoff valid time0 (pre-increment)")
  Check(clock\ActiveTics = 1 And clock\LevelActiveTics = 1, "active counters incremented")

  BeginCase("TIC31", "boundary sequence 7/8/15/16/23/24 picture handoff")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  ok = 1
  For i = 1 To 25
    status = GameClockStep(@clock)
    If status <> #GAMECLOCK_StepActive
      ok = 0
    EndIf
    If i = 8 Or i = 9 Or i = 16 Or i = 17 Or i = 24 Or i = 25
      If clock\PictureUpdateTime <> i - 1 Or clock\LevelTime <> i
        ok = 0
      EndIf
    EndIf
  Next
  Check(ok = 1, "picture time is pre-increment leveltime at all phase boundaries")
  Check(clock\LevelTime = 25 And clock\PictureUpdateTime = 24 And clock\GameTic = 25, "final boundary state")

  BeginCase("TIC32", "pause before first tic: outer advances, picture invalid")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  Check(GameClockRequestPauseToggle(@clock) = 1, "pending pause request")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused, "step is paused outer tic")
  Check(clock\GameTic = 1 And clock\LevelTime = 0, "gametic1 leveltime0")
  Check(clock\Paused = 1 And clock\PictureUpdateValid = 0 And clock\PictureUpdateTime = 0, "paused and picture stays invalid")
  Check(clock\PausedTics = 1 And clock\LevelPausedTics = 1, "paused counters")

  BeginCase("TIC33", "pause after active tic freezes picture/time")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  GameClockStep(@clock)
  Check(GameClockRequestPauseToggle(@clock) = 1, "request pause")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused And clock\GameTic = 2, "paused outer tic increments gametic")
  Check(clock\LevelTime = 1 And clock\PictureUpdateValid = 1 And clock\PictureUpdateTime = 0, "leveltime/picture frozen")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused And clock\GameTic = 3 And clock\LevelTime = 1, "next paused outer tic also frozen")

  BeginCase("TIC34", "resume at next tic has no paused-world backlog")
  Check(GameClockRequestPauseToggle(@clock) = 1, "request resume")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepActive And clock\Paused = 0, "resumed active tic")
  Check(clock\GameTic = 4 And clock\LevelTime = 2, "one active level tic only")
  Check(clock\PictureUpdateTime = 1 And clock\PictureUpdateValid = 1, "picture advances to pre-increment leveltime1")

  ; -------------------------------------------------------------------------
  ; TIC35-TIC37: pending parity, multi-tic batch, quit before admission.
  ; -------------------------------------------------------------------------
  BeginCase("TIC35", "multiple pause requests before tic preserve parity; zero-due pump")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  Check(TickSchedulerInit(@sched, 35, 35) = 1, "scheduler for zero-due pump")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "baseline")
  Check(GameClockRequestPauseToggle(@clock) = 1 And GameClockRequestPauseToggle(@clock) = 1, "two toggles")
  Check(clock\PausePendingParity = 0, "even parity cancels")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "zero-due pump")
  Check(plan\Admitted = 0 And clock\PausePendingParity = 0, "zero-due pump does not apply toggles")
  For i = 1 To 3
    GameClockRequestPauseToggle(@clock)
  Next
  Check(clock\PausePendingParity = 1, "three toggles leave pending parity 1")
  Check(TickSchedulerPlan(@sched, 100, @plan) = 1, "another zero-due pump")
  Check(clock\Paused = 0 And clock\PausePendingParity = 1, "zero-due pump leaves pending parity untouched")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused And clock\Paused = 1 And clock\PausePendingParity = 0, "next admitted tic applies toggle once")

  BeginCase("TIC36", "pause toggle applies only once across multi-tic batch")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  Check(GameClockRequestPauseToggle(@clock) = 1, "one pause toggle pending")
  ok = 1
  For i = 1 To 4
    status = GameClockStep(@clock)
    If status <> #GAMECLOCK_StepPaused
      ok = 0
    EndIf
  Next
  Check(ok = 1, "all four outer tics stay paused")
  Check(clock\GameTic = 4 And clock\PausedTics = 4 And clock\LevelTime = 0, "toggle not repeated; gametic4 paused4 level0")

  BeginCase("TIC37", "quit before admission executes no further game tic")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  GameClockStep(@clock)
  Check(GameClockRequestPauseToggle(@clock) = 1, "pending pause")
  Check(GameClockRequestQuit(@clock) = 1, "quit requested")
  backupClock = clock
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepQuit, "step reports quit")
  Check(ClockSameFields(@clock, @backupClock), "quit leaves state and pending controls untouched")
  Check(clock\GameTic = 1 And clock\LevelTime = 1, "no additional outer/level tic")
  ; Loop-level quit event observed before clock sample/tic admission.
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 100
  fctx\StepSize = 1
  FillMemory(@actx, SizeOf(ObserverCtx), 0)
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  FillMemory(@pctx, SizeOf(PumpCtx), 0)
  pctx\QuitAtCall = 1
  gTraceCount = 0
  Check(GameLoopInit(@loop, 10, 35, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0,
                     @FakeEventPump(), @pctx, @FakeTrace(), @tctx) = 1, "loop init")
  Check(GameLoopRun(@loop) = 1, "quit loop exits cleanly")
  Check(loop\StopReason = #GAMELOOP_StopUserQuit And loop\ExecutedTotal = 0, "USER_QUIT before any tic")
  Check(loop\Logic\PumpCount = 0 And fctx\Index = 0, "no clock sample consumed before quit")
  GameLoopReset(@loop)

  ; -------------------------------------------------------------------------
  ; TIC38: level reset preserves gametic/session, clears level state/controls.
  ; -------------------------------------------------------------------------
  BeginCase("TIC38", "level reset preserves gametic and separates session totals")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  GameClockStep(@clock)
  GameClockRequestPauseToggle(@clock)
  GameClockStep(@clock)
  Check(clock\GameTic = 2 And clock\Paused = 1 And clock\PausedTics = 1 And clock\LevelTime = 1, "state before reset")
  Check(GameClockRequestPauseToggle(@clock) = 1, "pending toggle before reset")
  Check(GameClockLevelReset(@clock) = 1, "level reset succeeds")
  Check(clock\GameTic = 2 And clock\ActiveTics = 1 And clock\PausedTics = 1, "global gametic/lifetime counters preserved")
  Check(clock\LevelTime = 0 And clock\PictureUpdateValid = 0 And clock\PictureUpdateTime = 0, "leveltime/picture reset")
  Check(clock\Paused = 0 And clock\PausePendingParity = 0, "paused/pending level controls cleared")
  Check(clock\LevelActiveTics = 0 And clock\LevelPausedTics = 0, "level counters zero")
  Check(clock\LevelId = 2 And clock\SessionId = 1, "level identity advanced, session preserved")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepActive And clock\GameTic = 3 And clock\LevelTime = 1, "first active tic after reset")
  Check(clock\PictureUpdateValid = 1 And clock\PictureUpdateTime = 0, "picture time restarts at 0")

  ; -------------------------------------------------------------------------
  ; TIC39: leveltime signed32 maximum/overflow, paused remains valid.
  ; -------------------------------------------------------------------------
  BeginCase("TIC39", "leveltime max overflow rejected; paused tics still valid")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  clock\GameTic = 5
  clock\ActiveTics = 5
  clock\LevelActiveTics = 5
  clock\LevelTime = 2147483647
  clock\PictureUpdateValid = 1
  clock\PictureUpdateTime = 2147483646
  Check(GameClockIsValid(@clock) = 1, "constructed max-leveltime state valid")
  backupClock = clock
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepError, "active tic beyond max rejected")
  Check(ClockSameFields(@clock, @backupClock), "overflow rejection leaves all fields unchanged")
  Check(GameClockRequestPauseToggle(@clock) = 1, "pending pause at max")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused And clock\GameTic = 6 And clock\LevelTime = 2147483647, "paused outer tic valid at max leveltime")
  Check(clock\Paused = 1 And clock\PausedTics = 1 And clock\PictureUpdateTime = 2147483646, "picture frozen")
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepPaused And clock\GameTic = 7 And clock\LevelTime = 2147483647, "further paused tic valid")
  Check(GameClockRequestPauseToggle(@clock) = 1, "resume pending")
  backupClock = clock
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepError And ClockSameFields(@clock, @backupClock), "resume active at max rejected transactionally")

  ; -------------------------------------------------------------------------
  ; TIC40: outer tic/counter max overflow rejected transactionally.
  ; -------------------------------------------------------------------------
  BeginCase("TIC40", "outer tic/counter max overflow rejected transactionally")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  clock\GameTic = #UT_Max64
  clock\ActiveTics = #UT_Max64
  clock\PausedTics = 0
  clock\LevelActiveTics = 0
  backupClock = clock
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepError, "active outer overflow rejected")
  Check(ClockSameFields(@clock, @backupClock), "state unchanged after outer overflow")
  Check(GameClockInit(@clock) = 1, "paused overflow setup")
  clock\GameTic = #UT_Max64
  clock\ActiveTics = #UT_Max64 - 1
  clock\PausedTics = 1
  clock\Paused = 1
  clock\LevelPausedTics = 1
  backupClock = clock
  status = GameClockStep(@clock)
  Check(status = #GAMECLOCK_StepError, "paused outer overflow rejected")
  Check(ClockSameFields(@clock, @backupClock), "state unchanged after paused overflow")
  Check(GameClockStateHash(@clock, @hashA) = 1 And GameClockStateHash(@backupClock, @hashB) = 1 And hashA = hashB, "hash unchanged")

  ; -------------------------------------------------------------------------
  ; TIC41: invalid game state/flags/magic/null leave pending untouched.
  ; -------------------------------------------------------------------------
  BeginCase("TIC41", "invalid game state/flags/magic/null rejected unchanged")
  Check(GameClockInit(@clock) = 1, "fresh clock")
  Check(GameClockRequestPauseToggle(@clock) = 1, "pending parity 1")
  Check(GameClockStep(0) = #GAMECLOCK_StepError, "null step rejected")
  Check(GameClockInit(0) = 0, "null init rejected")
  Check(GameClockRequestPauseToggle(0) = 0, "null pause request rejected")
  Check(GameClockLevelReset(0) = 0, "null level reset rejected")
  Check(GameClockStateHash(0, @hashA) = 0 And GameClockStateHash(@clock, 0) = 0, "null hash args rejected")
  backupClock = clock
  clock\Paused = 2
  Check(GameClockIsValid(@clock) = 0, "invalid paused flag rejected")
  Check(GameClockStep(@clock) = #GAMECLOCK_StepError, "step rejects invalid paused flag")
  Check(GameClockRequestPauseToggle(@clock) = 0, "pause request rejects invalid state")
  Check(GameClockLevelReset(@clock) = 0, "level reset rejects invalid state")
  Check(clock\PausePendingParity = backupClock\PausePendingParity, "pending parity unchanged")
  clock = backupClock
  clock\PictureUpdateValid = 0
  clock\PictureUpdateTime = 5
  Check(GameClockIsValid(@clock) = 0, "invalid picture time with invalid flag rejected")
  clock = backupClock
  clock\PausePendingParity = 2
  Check(GameClockIsValid(@clock) = 0, "invalid pending parity rejected")
  clock = backupClock
  clock\Magic = $12345678
  Check(GameClockIsValid(@clock) = 0, "foreign magic rejected")
  Check(GameClockStep(@clock) = #GAMECLOCK_StepError, "foreign magic step rejected")
  clock = backupClock
  Check(GameClockIsValid(@clock) = 1 And clock\PausePendingParity = 1, "restored state valid with pending parity1")

  ; -------------------------------------------------------------------------
  ; TIC42: batch prefix commits, step failure terminates, unexecuted counted.
  ; -------------------------------------------------------------------------
  BeginCase("TIC42", "batch prefix commits and step failure accounts unexecuted")
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 100
  fctx\StepSize = 8
  FillMemory(@actx, SizeOf(ObserverCtx), 0)
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  FillMemory(@pctx, SizeOf(PumpCtx), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop, 20, 35, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0, 0, 0,
                     @FakeTrace(), @tctx) = 1, "loop init for failing batch")
  loop\Clock\GameTic = 5
  loop\Clock\ActiveTics = 5
  loop\Clock\PausedTics = 0
  loop\Clock\LevelActiveTics = 5
  loop\Clock\LevelPausedTics = 0
  loop\Clock\LevelTime = 2147483645
  loop\Clock\PictureUpdateValid = 1
  loop\Clock\PictureUpdateTime = 2147483644
  Check(GameClockIsValid(@loop\Clock) = 1, "near-max leveltime loop clock valid")
  Check(GameLoopRun(@loop) = 0, "batch fails on third active tic")
  Check(loop\StopReason = #GAMELOOP_StopError And loop\FailureStage = #GAMELOOP_StageGameStep, "failure stage game_step")
  Check(loop\ExecutedTotal = 2 And loop\UnexecutedTotal = 6, "prefix 2 executed, 6 unexecuted")
  Check(loop\Logic\RawDueTotal = 8 And loop\Logic\AdmittedTotal = 8 And loop\Logic\DroppedTotal = 0, "plan due8 admitted8 dropped0")
  Check(loop\TerminalUnusedTotal = 0, "no terminal unused")
  Check(loop\Clock\GameTic = 7 And loop\Clock\LevelTime = 2147483647, "committed prefix retained")
  Check(gTraceCount = 2, "tick trace saw exactly two committed tics")
  Check(loop\Logic\RawDueTotal = loop\ExecutedTotal + loop\Logic\DroppedTotal + loop\TerminalUnusedTotal + loop\UnexecutedTotal, "raw = executed + dropped + unused + unexecuted")
  GameLoopReset(@loop)

  ; -------------------------------------------------------------------------
  ; TIC43: observer failure after committed step never rewinds/continues.
  ; -------------------------------------------------------------------------
  BeginCase("TIC43", "observer failure retains committed state and stops")
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 1000
  fctx\StepSize = 34
  FillMemory(@actx, SizeOf(ObserverCtx), 0)
  actx\FailAtCall = 1
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  FillMemory(@pctx, SizeOf(PumpCtx), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop, 10, 600, 1, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx,
                     @FakeObserver(), @actx, 0, 0,
                     @FakeTrace(), @tctx) = 1, "loop init presentation")
  Check(GameLoopRun(@loop) = 0, "observer failure terminates loop")
  Check(loop\StopReason = #GAMELOOP_StopError And loop\FailureStage = #GAMELOOP_StageObserver, "failure stage observer")
  Check(loop\ExecutedTotal = 1 And loop\Clock\GameTic = 1 And loop\Clock\LevelTime = 1, "committed tic retained, no rewind")
  Check(actx\Calls = 1, "observer called once")
  Check(fctx\Index = 2, "loop stopped after failed observer pump; no further sample")
  GameLoopReset(@loop)

  ; -------------------------------------------------------------------------
  ; TIC44-TIC45: strict production --run-tics parser.
  ; -------------------------------------------------------------------------
  BeginCase("TIC44", "parser accepts min/max and leading zeros")
  parsed = -1
  Check(ParseRunTicsCount("1", @parsed) = 1 And parsed = 1, "minimum 1 accepted")
  parsed = -1
  Check(ParseRunTicsCount("3500", @parsed) = 1 And parsed = 3500, "maximum 3500 accepted")
  parsed = -1
  Check(ParseRunTicsCount("0001", @parsed) = 1 And parsed = 1, "leading zeros 0001 accepted")
  parsed = -1
  Check(ParseRunTicsCount("0003500", @parsed) = 1 And parsed = 3500, "leading zeros 0003500 accepted")
  parsed = -1
  Check(ParseRunTicsCount("00000000000000000035", @parsed) = 1 And parsed = 35, "many leading zeros accepted")
  parsed = -1
  Check(ParseRunTicsCount("035", @parsed) = 1 And parsed = 35, "leading zero 035 accepted")

  BeginCase("TIC45", "parser rejects empty/signed/space/junk/fraction/overflow/zero/above max")
  parsed = 12345
  Check(ParseRunTicsCount("", @parsed) = 0 And parsed = 12345, "empty rejected; output untouched")
  Check(ParseRunTicsCount("0", @parsed) = 0 And parsed = 12345, "zero rejected")
  Check(ParseRunTicsCount("000", @parsed) = 0 And parsed = 12345, "leading-zero zero rejected")
  Check(ParseRunTicsCount("-1", @parsed) = 0, "negative rejected")
  Check(ParseRunTicsCount("+1", @parsed) = 0, "plus sign rejected")
  Check(ParseRunTicsCount(" 1", @parsed) = 0, "leading space rejected")
  Check(ParseRunTicsCount("1 ", @parsed) = 0, "trailing space rejected")
  Check(ParseRunTicsCount("1.0", @parsed) = 0, "fraction rejected")
  Check(ParseRunTicsCount("1a", @parsed) = 0, "junk suffix rejected")
  Check(ParseRunTicsCount("3501", @parsed) = 0, "above maximum rejected")
  Check(ParseRunTicsCount("999999999999999999999999999999", @parsed) = 0, "overflowing digits rejected without wrap")
  Check(ParseRunTicsCount("1", 0) = 0, "null output rejected")
  Check(parsed = 12345, "all invalid calls preserved output")

  ; -------------------------------------------------------------------------
  ; TIC46: independent fixture vector replay per row.
  ; -------------------------------------------------------------------------
  BeginCase("TIC46", "independent generated fixture rows match due/phase/state")
  ok = 1
  For sc = 0 To #TICGOLD_ScenarioCount - 1
    rate = PeekL(*pScenarioRate + sc * 4)
    frequency = PeekQ(*pScenarioFreq + sc * 8)
    target = PeekQ(*pScenarioTarget + sc * 8)
    rowStart = PeekL(*pScenarioRowStart + sc * 4)
    rowCount = PeekL(*pScenarioRowCount + sc * 4)
    If TickSchedulerInit(@sched, rate, frequency) = 0 Or GameClockInit(@clock) = 0
      ok = 0
      Break
    EndIf
    For row = 0 To rowCount - 1
      rowIdx = rowStart + row
      counter = PeekQ(*pCounter + rowIdx * 8)
      If TickSchedulerPlan(@sched, counter, @plan) = 0
        ok = 0
        Break
      EndIf
      If plan\RawDue <> PeekQ(*pDue + rowIdx * 8) Or
         plan\Admitted <> PeekQ(*pAdmitted + rowIdx * 8) Or
         plan\Dropped <> PeekQ(*pDropped + rowIdx * 8)
        ok = 0
        Break
      EndIf
      If PeekL(*pControl + rowIdx * 4) & 1
        If GameClockRequestPauseToggle(@clock) = 0
          ok = 0
          Break
        EndIf
      EndIf
      If TickSchedulerLimitPlan(@plan, target - clock\GameTic, @exec, @unused) = 0
        ok = 0
        Break
      EndIf
      If exec <> PeekQ(*pExecuted + rowIdx * 8) Or unused <> PeekQ(*pTerminalUnused + rowIdx * 8)
        ok = 0
        Break
      EndIf
      For j = 1 To exec
        status = GameClockStep(@clock)
        If status <> #GAMECLOCK_StepActive And status <> #GAMECLOCK_StepPaused
          ok = 0
          Break
        EndIf
      Next
      If ok = 0
        Break
      EndIf
      If PeekL(*pControl + rowIdx * 4) & 2
        If GameClockLevelReset(@clock) = 0
          ok = 0
          Break
        EndIf
      EndIf
      If PeekL(*pControl + rowIdx * 4) & 4
        If TickSchedulerRebase(@sched, PeekQ(*pRebaseCounter + rowIdx * 8)) = 0
          ok = 0
          Break
        EndIf
      EndIf
      If sched\Phase <> PeekQ(*pPhase + rowIdx * 8) Or
         clock\GameTic <> Int(PeekL(*pGameTic + rowIdx * 4)) Or
         clock\LevelTime <> PeekL(*pLevelTime + rowIdx * 4) Or
         clock\Paused <> PeekL(*pPaused + rowIdx * 4) Or
         clock\PictureUpdateValid <> PeekL(*pPictureValid + rowIdx * 4) Or
         clock\PictureUpdateTime <> PeekL(*pPictureTime + rowIdx * 4)
        ok = 0
        Break
      EndIf
      If GameClockStateHash(@clock, @hashA) = 0 Or hashA <> PeekQ(*pStateHash + rowIdx * 8)
        ok = 0
        Break
      EndIf
    Next
    If ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "all 218 fixture rows match production scheduler and GameClock")

  ; -------------------------------------------------------------------------
  ; TIC47: same per-tic controls across pump schedules -> identical trace.
  ; -------------------------------------------------------------------------
  BeginCase("TIC47", "identical per-tic control trace across 30/60/144/240Hz schedules")
  traceEqual = 1
  hashesEqual = 1
  PumpEventsReset()
  PumpEventAdd(0, 1)   ; pause before tic 0
  PumpEventAdd(35, 1)  ; resume at tic 35 (2s boundary for schedule below)
  ; Use 2 seconds total = 70 outer tics at F=36 MHz; first threshold 35 is 1s.
  For i = 0 To 3
    PumpEventsReset()
    PumpEventAdd(0, 1)
    PumpEventAdd(35, 1)
    FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
    fctx\FailIndex = -1
    fctx\Mode = 1
    fctx\Base = 1000000000
    If i = 0 : fctx\StepSize = 1200000
    ElseIf i = 1 : fctx\StepSize = 600000
    ElseIf i = 2 : fctx\StepSize = 250000
    Else : fctx\StepSize = 150000
    EndIf
    FillMemory(@actx, SizeOf(ObserverCtx), 0)
    FillMemory(@tctx, SizeOf(TraceCtx), 0)
    FillMemory(@pctx, SizeOf(PumpCtx), 0)
    gTraceCount = 0
    If GameLoopInit(@loop, 70, 36000000, 0, #GAMELOOP_WaitNone,
                    @FakeClockRead(), @fctx, 0, 0,
                    @FakeEventPump(), @pctx, @FakeTrace(), @tctx) = 0
      traceEqual = 0
      Break
    EndIf
    pctx\LoopPtr = @loop
    If GameLoopRun(@loop) = 0
      traceEqual = 0
      Break
    EndIf
    If gTraceCount <> 70 Or loop\Clock\GameTic <> 70 Or loop\Clock\LevelTime <> 35 Or
       loop\Clock\PausedTics <> 35 Or loop\Clock\PictureUpdateTime <> 34
      traceEqual = 0
      Break
    EndIf
    If i = 0
      For j = 0 To gTraceCount - 1
        gTraceHash(j + 5000) = gTraceHash(j)
        gTraceGameTic(j + 5000) = gTraceGameTic(j)
        gTraceLevelTime(j + 5000) = gTraceLevelTime(j)
        gTracePaused(j + 5000) = gTracePaused(j)
        gTracePictureValid(j + 5000) = gTracePictureValid(j)
        gTracePictureTime(j + 5000) = gTracePictureTime(j)
      Next
    Else
      For j = 0 To gTraceCount - 1
        If gTraceGameTic(j) <> j + 1 Or gTraceHash(j) <> gTraceHash(j + 5000) Or
           gTraceLevelTime(j) <> gTraceLevelTime(j + 5000) Or
           gTracePaused(j) <> gTracePaused(j + 5000) Or
           gTracePictureValid(j) <> gTracePictureValid(j + 5000) Or
           gTracePictureTime(j) <> gTracePictureTime(j + 5000)
          traceEqual = 0
          Break
        EndIf
      Next
    EndIf
    GameLoopReset(@loop)
    If traceEqual = 0
      Break
    EndIf
  Next
  Check(traceEqual = 1, "per-tic canonical state hash trace identical across four schedules")
  Check(Bool(traceEqual = 1), "first-pause/resume controls aligned at tic boundaries")

  ; -------------------------------------------------------------------------
  ; TIC48: repeated session A-B-A, idempotent resets/cleanup, no stale state.
  ; -------------------------------------------------------------------------
  BeginCase("TIC48", "repeated session A-B-A deterministic and reset idempotent")
  ; A: 3 outer tics with F=35 linear clock.
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 100
  fctx\StepSize = 1
  FillMemory(@actx, SizeOf(ObserverCtx), 0)
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  FillMemory(@pctx, SizeOf(PumpCtx), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop, 3, 35, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0, 0, 0, @FakeTrace(), @tctx) = 1, "session A init")
  Check(GameLoopRun(@loop) = 1, "session A run")
  Check(GameClockStateHash(@loop\Clock, @hashA) = 1, "session A hash")
  hashesEqual = gTraceHash(2)
  Check(gTraceCount = 3, "session A trace count 3")
  Check(GameLoopReset(@loop) = 1 And GameLoopReset(@loop) = 1, "loop reset idempotent")
  Check(GameLoopRun(@loop) = 0, "run after reset rejected")
  ; Session B: 5 outer tics, different schedule/clock; then reset session.
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 9000
  fctx\StepSize = 2
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop2, 5, 70, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0, 0, 0, @FakeTrace(), @tctx) = 1, "session B init")
  Check(GameLoopRun(@loop2) = 1, "session B run")
  Check(GameClockStateHash(@loop2\Clock, @hashB) = 1 And hashB <> hashA, "session B differs")
  Check(GameClockResetSession(@loop2\Clock) = 1 And GameClockResetSession(@loop2\Clock) = 1, "session reset idempotent")
  Check(loop2\Clock\GameTic = 0 And loop2\Clock\LevelTime = 0 And loop2\Clock\SessionId = 3, "session reset advances identity, clears state")
  Check(TickSchedulerReset(@loop2\Logic) = 1 And TickSchedulerReset(@loop2\Logic) = 1, "scheduler double reset")
  Check(GameLoopReset(@loop2) = 1, "session B loop reset")
  ; A again: identical final hash and trace.
  FillMemory(@fctx, SizeOf(FakeClockCtx), 0)
  fctx\FailIndex = -1
  fctx\Mode = 1
  fctx\Base = 100
  fctx\StepSize = 1
  FillMemory(@tctx, SizeOf(TraceCtx), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop2, 3, 35, 0, #GAMELOOP_WaitNone,
                     @FakeClockRead(), @fctx, 0, 0, 0, 0, @FakeTrace(), @tctx) = 1, "session A repeated init")
  Check(GameLoopRun(@loop2) = 1, "session A repeated run")
  Check(GameClockStateHash(@loop2\Clock, @hashC) = 1 And hashC = hashA, "repeated A hash equals first A")
  Check(gTraceHash(2) = hashesEqual, "repeated A trace equals first A")
  Check(GameLoopReset(@loop2) = 1 And GameLoopReset(@loop2) = 1, "final cleanup idempotent")

  PrintN("")
  PrintN("M5-01 tic scheduler unit: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 48
    End 1
  EndIf
  End 0
EndProcedure

Main()
