; -----------------------------------------------------------------------------
; DoomPB - M5-01 tic loop synthetic integration suite (TLI01-TLI04)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Exercises the real production GameLoop with injectable fake timestamp
; sources, observers, event pumps and tick traces, plus the real M4-06
; PicAnimation bridge on the accepted wholly synthetic animation scene.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "animation_support.pbi"
XIncludeFile "../../src/Game/PicAnimBridge.pbi"
XIncludeFile "../../src/Game/GameLoop.pbi"
XIncludeFile "../fixtures/m4_animation_golden.pbi"
XIncludeFile "../fixtures/m5_tic_scheduler_golden.pbi"

#TINT_MaxTrace = 8192
#TINT_Max64 = 9223372036854775807

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gScene.AnimScene

Global Dim gFakeSamples.q(16383)
Global Dim gTraceHash.q(#TINT_MaxTrace)
Global Dim gTraceGameTic.q(#TINT_MaxTrace)
Global Dim gTraceLevelTime.l(#TINT_MaxTrace)
Global Dim gTracePaused.l(#TINT_MaxTrace)
Global Dim gTracePictureValid.l(#TINT_MaxTrace)
Global Dim gTracePictureTime.l(#TINT_MaxTrace)
Global gTraceCount.i = 0

Global Dim gPumpEventTic.q(31)
Global Dim gPumpEventPause.l(31)
Global Dim gPumpEventApplied.l(31)
Global gPumpEventCount.i = 0

Structure TIFakeClock
  Mode.l
  Base.q
  StepSize.q
  Index.l
  Count.l
  FailIndex.l
EndStructure

Structure TIObserver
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

Structure TITrace
  FailAtCall.l
EndStructure

Structure TIPump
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

Procedure.i TIFakeClockRead(*Ctx.TIFakeClock, *Out.Quad)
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

Procedure.i TIObserverCb(*Ctx.TIObserver, *Snap.GameLoopSnapshot)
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

Procedure.i TITraceCb(*Ctx.TITrace, *Snap.GameLoopSnapshot)
  If *Snap = 0 Or gTraceCount >= #TINT_MaxTrace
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

Procedure TIPumpReset()
  Protected i.i
  gPumpEventCount = 0
  For i = 0 To 31
    gPumpEventTic(i) = 0
    gPumpEventPause(i) = 0
    gPumpEventApplied(i) = 0
  Next
EndProcedure

Procedure TIPumpAdd(Tic.q, PauseToggle.l)
  If gPumpEventCount < 32
    gPumpEventTic(gPumpEventCount) = Tic
    gPumpEventPause(gPumpEventCount) = PauseToggle
    gPumpEventApplied(gPumpEventCount) = 0
    gPumpEventCount + 1
  EndIf
EndProcedure

Procedure.i TIPumpCb(*Ctx.TIPump, WaitMs.l, *OutPause.Long, *OutQuit.Long)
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

Procedure.l PASSRefPic(Base.l, NumPics.l, Speed.l, LevelTime.l, Index.l)
  Protected t.q = LevelTime
  Protected s.q = Speed
  Protected n.q = NumPics
  Protected i.q = Index
  Protected st.q = t / s
  Protected r.q = (st + i) % n
  ProcedureReturn Base + r
EndProcedure

Procedure.i RunFakeLoop(Target.q, Frequency.q, Mode.l, Base.q, StepSize.q,
                        ScheduleCount.l, UsePres.i, EnablePump.i, EnableTrace.i,
                        *Loop.GameLoop, *FC.TIFakeClock, *Obs.TIObserver,
                        *Trace.TITrace, *Pump.TIPump,
                        PresetPauseOnFirst.i = 0, PresetQuitAtCall.l = 0)
  FillMemory(*FC, SizeOf(TIFakeClock), 0)
  *FC\Mode = Mode
  *FC\Base = Base
  *FC\StepSize = StepSize
  *FC\Count = ScheduleCount
  *FC\FailIndex = -1
  FillMemory(*Obs, SizeOf(TIObserver), 0)
  FillMemory(*Trace, SizeOf(TITrace), 0)
  FillMemory(*Pump, SizeOf(TIPump), 0)
  *Pump\PauseOnFirst = PresetPauseOnFirst
  *Pump\QuitAtCall = PresetQuitAtCall
  gTraceCount = 0
  If GameLoopInit(*Loop, Target, Frequency, UsePres, #GAMELOOP_WaitNone,
                  @TIFakeClockRead(), *FC,
                  @TIObserverCb(), *Obs,
                  @TIPumpCb(), *Pump,
                  @TITraceCb(), *Trace) = #False
    ProcedureReturn #False
  EndIf
  *Pump\LoopPtr = *Loop
  If EnablePump = 0
    *Loop\EventPumpProc = 0
  EndIf
  If EnableTrace = 0
    *Loop\TickTraceProc = 0
  EndIf
  ProcedureReturn GameLoopRun(*Loop)
EndProcedure

Procedure.i SaveTraceOffset(Offset.l)
  Protected i.i
  For i = 0 To gTraceCount - 1
    gTraceHash(Offset + i) = gTraceHash(i)
    gTraceGameTic(Offset + i) = gTraceGameTic(i)
    gTraceLevelTime(Offset + i) = gTraceLevelTime(i)
    gTracePaused(Offset + i) = gTracePaused(i)
    gTracePictureValid(Offset + i) = gTracePictureValid(i)
    gTracePictureTime(Offset + i) = gTracePictureTime(i)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i CompareTraceOffset(Offset.l, Count.i)
  Protected i.i
  If Count <> gTraceCount
    ProcedureReturn #False
  EndIf
  For i = 0 To Count - 1
    If gTraceHash(Offset + i) <> gTraceHash(i) Or
       gTraceGameTic(Offset + i) <> gTraceGameTic(i) Or
       gTraceLevelTime(Offset + i) <> gTraceLevelTime(i) Or
       gTracePaused(Offset + i) <> gTracePaused(i) Or
       gTracePictureValid(Offset + i) <> gTracePictureValid(i) Or
       gTracePictureTime(Offset + i) <> gTracePictureTime(i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.l CheckTraceAgainstPauseOracle(ThresholdCount.l, PauseToggles.l, Target.l,
                                        Offset.l)
  Protected i.i
  Protected ti.i
  Protected threshold.i = 0
  Protected parity.l = 0
  Protected active.q = 0
  Protected pausedTotal.q = 0
  Protected expectedPaused.q = 0
  Protected expectedLevel.q = 0
  Protected expectedPicValid.q = 0
  Protected expectedPicTime.q = 0
  Protected mismatches.l = 0
  Protected toggleHere.l
  Protected Dim thresholds.l(8)

  Select PauseToggles
    Case 1
      thresholds(0) = 0 : thresholds(1) = 35 : thresholds(2) = 70
      thresholds(3) = 105 : thresholds(4) = 140 : thresholds(5) = 175
      threshold = 6
    Default
      threshold = 0
  EndSelect

  If gTraceCount <> Target
    ProcedureReturn -1
  EndIf
  For i = 0 To Target - 1
    toggleHere = 0
    For ti = 0 To threshold - 1
      If thresholds(ti) = i
        toggleHere = 1
      EndIf
    Next
    If toggleHere <> 0
      parity = parity ! 1
    EndIf
    If parity <> 0
      pausedTotal + 1
      expectedPaused = 1
      expectedLevel = active
      If active > 0
        expectedPicValid = 1
        expectedPicTime = active - 1
      Else
        expectedPicValid = 0
        expectedPicTime = 0
      EndIf
    Else
      active + 1
      expectedPaused = 0
      expectedLevel = active
      expectedPicValid = 1
      expectedPicTime = active - 1
    EndIf
    If gTraceGameTic(i) <> i + 1 Or gTracePaused(i) <> expectedPaused Or
       gTraceLevelTime(i) <> expectedLevel Or
       gTracePictureValid(i) <> expectedPicValid Or
       gTracePictureTime(i) <> expectedPicTime
      mismatches + 1
    EndIf
  Next
  If mismatches <> 0
    ProcedureReturn mismatches
  EndIf
  ProcedureReturn 0
EndProcedure

Procedure.i CheckAnimGolden(*Frame.PicAnimFrame, TimeIndex.l)
  Protected *pBases.Long = ?ANIMGOLD_TextureBases
  Protected *pTexValues.Long = ?ANIMGOLD_TextureValues
  Protected *pFlatValues.Long = ?ANIMGOLD_FlatValues
  Protected b.i
  Protected k.i
  Protected offset.l
  Protected expected.l
  Protected effective.l
  Protected mismatch.l = 0
  Protected identity.l = 0

  For b = 0 To #ANIMGOLD_TextureBaseCount - 1
    Protected base.l = PeekL(*pBases + b * 4)
    For k = 0 To #ANIMGOLD_TextureCount - 1
      offset = (b * #ANIMGOLD_TimeCount + TimeIndex) * #ANIMGOLD_TextureCount + k
      expected = PeekL(*pTexValues + offset * 4)
      If PicAnimTextureIndex(*Frame, base + k, @effective) = #False Or effective <> expected
        mismatch + 1
      EndIf
    Next
  Next
  For k = 0 To #ANIMGOLD_FlatCount - 1
    expected = PeekL(*pFlatValues + (TimeIndex * #ANIMGOLD_FlatCount + k) * 4)
    If PicAnimFlatIndex(*Frame, #ANIMGOLD_FlatBase + k, @effective) = #False Or effective <> expected
      mismatch + 1
    EndIf
  Next
  ; Nonanimated entries remain identity.
  For k = 0 To 4
    If PicAnimTextureIndex(*Frame, k, @effective) = #False Or effective <> k
      identity + 1
    EndIf
  Next
  For k = 0 To 3
    If PicAnimFlatIndex(*Frame, k, @effective) = #False Or effective <> k
      identity + 1
    EndIf
  Next
  ProcedureReturn Bool(mismatch = 0 And identity = 0)
EndProcedure

Procedure.i CheckAnimRefPic(*Frame.PicAnimFrame, LevelTime.l)
  Protected b.i
  Protected k.i
  Protected expected.l
  Protected effective.l
  Protected mismatch.l = 0
  Protected base0.l = 0

  For b = 0 To 3
    If b = 0 : base0 = 5
    ElseIf b = 1 : base0 = 9
    ElseIf b = 2 : base0 = 13
    Else : base0 = 17
    EndIf
    For k = 0 To 3
      expected = PASSRefPic(base0, 4, 8, LevelTime, base0 + k)
      If PicAnimTextureIndex(*Frame, base0 + k, @effective) = #False Or effective <> expected
        mismatch + 1
      EndIf
    Next
  Next
  For k = 0 To 2
    expected = PASSRefPic(4, 3, 8, LevelTime, 4 + k)
    If PicAnimFlatIndex(*Frame, 4 + k, @effective) = #False Or effective <> expected
      mismatch + 1
    EndIf
  Next
  ProcedureReturn Bool(mismatch = 0)
EndProcedure

Procedure Main()
  Protected loop.GameLoop
  Protected loop2.GameLoop
  Protected fctx.TIFakeClock
  Protected obs.TIObserver
  Protected trace.TITrace
  Protected pump.TIPump
  Protected frame.PicAnimFrame
  Protected disabled.PicAnimFrame
  Protected config.PicAnimConfig
  Protected afterClock.GameClock
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected i.i
  Protected j.i
  Protected s.i
  Protected target.q
  Protected stepSizeMain.q = 0
  Protected ok.i
  Protected mismatch.l
  Protected observerPresent.i
  Protected noPresHash.q = 0
  Protected traceSaved.i = 0
  Protected times.l
  Protected timeIndex.l
  Protected *pTimes.Long = ?ANIMGOLD_Times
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
  Protected *pStateHash.Byte = ?TICGOLD_StateHash
  Protected *pScenarioFreq.Byte = ?TICGOLD_ScenarioFrequency
  Protected *pScenarioStart.Byte = ?TICGOLD_ScenarioStartCounter
  Protected *pScenarioTarget.Byte = ?TICGOLD_ScenarioTarget
  Protected *pScenarioRowStart.Byte = ?TICGOLD_ScenarioRowStart
  Protected *pScenarioRowCount.Byte = ?TICGOLD_ScenarioRowCount
  Protected rowStart.l
  Protected rowCount.l
  Protected rowIdx.l
  Protected rawSum.q = 0
  Protected admittedSum.q = 0
  Protected droppedSum.q = 0
  Protected executedSum.q = 0
  Protected unusedSum.q = 0
  Protected elapsedUnits.q
  Protected expectedPhase.q
  Protected cycle.l
  Protected currentCounter.q
  Protected cycleCount.l = 25
  Protected hashFirst.q = 0
  Protected observedPaused.l = 0
  Protected firstResumedOk.i = 0
  Protected stopBeforeTarget.i = 0
  Protected Dim irrPattern.q(11)
  Protected Dim secondBoundaryThresholds.l(5)

  OpenConsole()

  ; -------------------------------------------------------------------------
  ; TLI01: real GameLoop across 30/60/144/240 Hz and irregular schedules.
  ; -------------------------------------------------------------------------
  BeginCase("TLI01", "real GameLoop schedules, controls, observer independence")
  traceSaved = 0
  For s = 0 To 3
    If s = 0 : stepSizeMain = 1200000
    ElseIf s = 1 : stepSizeMain = 600000
    ElseIf s = 2 : stepSizeMain = 250000
    Else : stepSizeMain = 150000
    EndIf
    Check(RunFakeLoop(350, 36000000, 1, 1000000000, stepSizeMain, 0, 1, 0, 1,
                      @loop, @fctx, @obs, @trace, @pump) = 1,
          "10s schedule " + Str(s) + " empty controls completes")
    Check(gTraceCount = 350, "schedule " + Str(s) + " executed exactly 350 outer tics")
    Check(loop\ExecutedTotal = 350 And loop\Clock\GameTic = 350 And
          loop\Clock\LevelTime = 350 And loop\Clock\PictureUpdateTime = 349,
          "schedule " + Str(s) + " exact active state 350/350/349")
    Check(loop\Logic\RawDueTotal = 350 And loop\Logic\DroppedTotal = 0 And
          loop\Logic\AdmittedTotal = 350 And loop\TerminalUnusedTotal = 0,
          "schedule " + Str(s) + " 350 due/no drops/no terminal unused")
    Check(loop\PresentationUpdates > 0 And obs\Calls = loop\PresentationUpdates,
          "schedule " + Str(s) + " observer cadence matched presentation updates")
    Check(loop\PresentationOpportunities = 600 And
          loop\CoalescedPresentation = 600 - loop\PresentationUpdates,
          "schedule " + Str(s) + " independent 60 Hz opportunities/coalescing")
    Check(loop\Logic\Phase = 0, "schedule " + Str(s) + " final logic phase zero")
    If traceSaved = 0
      SaveTraceOffset(5000)
      traceSaved = 1
      ; Re-run the same schedule without presentation: logic trace must be identical.
      Check(RunFakeLoop(350, 36000000, 1, 1000000000, stepSizeMain, 0, 0, 0, 1,
                        @loop2, @fctx, @obs, @trace, @pump) = 1,
            "observer-free rerun completes")
      Check(GameClockStateHash(@loop2\Clock, @noPresHash) = 1, "observer-free final hash")
      Check(GameClockStateHash(@loop\Clock, @hashA) = 1 And hashA = noPresHash,
            "observer has no effect on deterministic game state")
      Check(CompareTraceOffset(5000, 350), "observer-free trace matches with-observer trace")
      GameLoopReset(@loop2)
    Else
      Check(CompareTraceOffset(5000, 350), "schedule " + Str(s) + " canonical trace identical")
    EndIf
    GameLoopReset(@loop)
  Next

  ; Irregular partition: 12 varying sub-deltas per second summing 36,000,000.
  irrPattern(0) = 1000000 : irrPattern(1) = 4000000 : irrPattern(2) = 2000000
  irrPattern(3) = 600000 : irrPattern(4) = 3400000 : irrPattern(5) = 1200000
  irrPattern(6) = 800000 : irrPattern(7) = 5000000 : irrPattern(8) = 2500000
  irrPattern(9) = 7000000 : irrPattern(10) = 6500000 : irrPattern(11) = 2000000
  currentCounter = 1000000000
  gFakeSamples(0) = currentCounter
  j = 1
  For i = 0 To 9
    For cycle = 0 To 11
      currentCounter + irrPattern(cycle)
      gFakeSamples(j) = currentCounter
      j + 1
    Next
  Next
  Check(RunFakeLoop(350, 36000000, 0, 0, 0, j, 1, 0, 1,
                    @loop, @fctx, @obs, @trace, @pump) = 1,
        "10s irregular schedule completes")
  Check(gTraceCount = 350 And CompareTraceOffset(5000, 350),
        "irregular schedule canonical trace identical")
  Check(loop\Clock\GameTic = 350 And loop\Clock\LevelTime = 350 And
        loop\PresentationOpportunities = 600,
        "irregular schedule exact final state and presentation opportunities")
  GameLoopReset(@loop)

  ; Pause/resume controls aligned at 1-second tic boundaries.
  For s = 0 To 4
    TIPumpReset()
    TIPumpAdd(0, 1)
    TIPumpAdd(35, 1)
    TIPumpAdd(70, 1)
    TIPumpAdd(105, 1)
    TIPumpAdd(140, 1)
    TIPumpAdd(175, 1)
    If s = 0
      Check(RunFakeLoop(350, 36000000, 1, 1000000000, 1200000, 0, 1, 1, 1,
                        @loop, @fctx, @obs, @trace, @pump) = 1, "30Hz controls run")
    ElseIf s = 1
      Check(RunFakeLoop(350, 36000000, 1, 1000000000, 600000, 0, 1, 1, 1,
                        @loop, @fctx, @obs, @trace, @pump) = 1, "60Hz controls run")
    ElseIf s = 2
      Check(RunFakeLoop(350, 36000000, 1, 1000000000, 250000, 0, 1, 1, 1,
                        @loop, @fctx, @obs, @trace, @pump) = 1, "144Hz controls run")
    ElseIf s = 3
      Check(RunFakeLoop(350, 36000000, 1, 1000000000, 150000, 0, 1, 1, 1,
                        @loop, @fctx, @obs, @trace, @pump) = 1, "240Hz controls run")
    Else
      Check(RunFakeLoop(350, 36000000, 0, 0, 0, j, 1, 1, 1,
                        @loop, @fctx, @obs, @trace, @pump) = 1, "irregular controls run")
    EndIf
    Check(gTraceCount = 350, "controlled schedule " + Str(s) + " trace count 350")
    mismatch = CheckTraceAgainstPauseOracle(6, 1, 350, 5000)
    Check(mismatch = 0, "controlled schedule " + Str(s) + " matches independent oracle")
    If s = 0
      SaveTraceOffset(5000)
    Else
      Check(CompareTraceOffset(5000, 350), "controlled schedule " + Str(s) + " trace identical")
    EndIf
    Check(loop\Clock\ActiveTics = 245 And loop\Clock\PausedTics = 105,
          "controlled schedule " + Str(s) + " active245/paused105")
    Check(loop\Clock\LevelTime = 245 And loop\Clock\PictureUpdateTime = 244,
          "controlled schedule " + Str(s) + " leveltime245/picture244")
    Check(loop\Clock\PausedTics = loop\Logic\DroppedTotal + loop\Clock\PausedTics,
          "paused tics are not scheduler drops")
    GameLoopReset(@loop)
  Next

  ; Nonzero epoch and nonintegral frequency F=1,000,003.
  Check(RunFakeLoop(40, 1000003, 1, 123456789, 28571, 0, 0, 0, 1,
                    @loop, @fctx, @obs, @trace, @pump) = 1,
        "F=1,000,003 nonzero epoch loop completes")
  Check(gTraceCount = 40 And loop\Clock\GameTic = 40 And loop\Clock\LevelTime = 40 And
        loop\Clock\PictureUpdateTime = 39, "F=1,000,003 exact 40 tics")
  Check(loop\Logic\RawDueTotal = 40 And loop\Logic\DroppedTotal = 0 And
        loop\TerminalUnusedTotal = 0, "F=1,000,003 no drops/unused")
  elapsedUnits = Int(41) * 28571
  expectedPhase = (elapsedUnits * 35) % 1000003
  Check(loop\Logic\Phase = expectedPhase, "F=1,000,003 exact rational final phase")
  GameLoopReset(@loop)

  ; Quit-before-step stops before another tic admission.
  TIPumpReset()
  Check(RunFakeLoop(20, 35, 1, 1000, 1, 0, 0, 1, 1,
                    @loop, @fctx, @obs, @trace, @pump, 0, 4) = 1, "quit loop exits cleanly")
  Check(loop\StopReason = #GAMELOOP_StopUserQuit And loop\ExecutedTotal = 2 And
        loop\Clock\GameTic = 2 And gTraceCount = 2,
        "USER_QUIT stops before further tic admission")
  Check(fctx\Index = 3, "quit pump consumed no extra clock sample")
  GameLoopReset(@loop)
  GameLoopReset(@loop2)
  gPumpEventCount = 0

  ; -------------------------------------------------------------------------
  ; TLI02: real M4 PicAnim bridge through active/paused/reset states.
  ; -------------------------------------------------------------------------
  BeginCase("TLI02", "PicAnim snapshot bridge phase boundaries/pause/reset")
  If AnimSupportOpen(@gScene, "", 0) = #False
    Check(#False, "synthetic animation scene opens")
  Else
    ; Plain active boundaries t0/7/8/15/16/23/24 -> outer tics 1/8/9/16/17/24/25.
    ok = 1
    For timeIndex = 0 To 6
      times = PeekL(*pTimes + timeIndex * 4)
      If RunFakeLoop(times + 1, 35, 1, 100, 1, 0, 0, 0, 0,
                     @loop, @fctx, @obs, @trace, @pump) = 0
        ok = 0
        Break
      EndIf
      If loop\Clock\PictureUpdateValid <> 1 Or loop\Clock\PictureUpdateTime <> times Or
         loop\Clock\LevelTime <> times + 1 Or loop\Clock\GameTic <> times + 1
        ok = 0
        Break
      EndIf
      If PicAnimBridgeConfigFromClock(@loop\Clock, @config) = 0 Or
         PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 0
        ok = 0
        Break
      EndIf
      If frame\Enabled <> 1 Or frame\LevelTime <> times
        ok = 0
        Break
      EndIf
      If CheckAnimGolden(@frame, timeIndex) = 0
        ok = 0
        Break
      EndIf
      PicAnimFrameReset(@frame)
      GameLoopReset(@loop)
    Next
    Check(ok = 1, "all t0/7/8/15/16/23/24 snapshots match independent golden arrays")

    ; Disabled identity differs from explicit t0 for nonzero-base cycles.
    Check(PicAnimConfigInit(@config, #False, 0) = 1 And
          PicAnimFrameBuild(@disabled, @config, 0, 0) = 1, "disabled identity snapshot")
    Protected eff.l
    Check(PicAnimTextureIndex(@disabled, 5, @eff) = 1 And eff = 5, "disabled texture identity")
    Check(PicAnimFlatIndex(@disabled, 4, @eff) = 1 And eff = 4, "disabled flat identity")
    Check(PicAnimFrameBuild(@disabled, @config, 0, 0) = 1, "rebuild disabled")
    Protected GoldenFrame.PicAnimFrame
    Check(PicAnimConfigInit(@config, #True, 0) = 1 And
          PicAnimFrameBuild(@GoldenFrame, @config, @gScene\C, @gScene\F) = 1,
          "explicit t0 snapshot builds")
    Check(PicAnimTextureIndex(@GoldenFrame, 5, @eff) = 1 And eff <> 5,
          "explicit t0 is not identity")
    Check(CheckAnimGolden(@GoldenFrame, 0) = 1, "explicit t0 matches golden")
    PicAnimFrameReset(@GoldenFrame)

    ; Paused before first tic -> disabled identity, allocation-free.
    TIPumpReset()
    Check(RunFakeLoop(1, 35, 1, 100, 1, 0, 0, 1, 0,
                      @loop, @fctx, @obs, @trace, @pump, 1, 0) = 1,
          "pause-before-first loop completes")
    Check(loop\Clock\GameTic = 1 And loop\Clock\LevelTime = 0 And
          loop\Clock\Paused = 1 And loop\Clock\PictureUpdateValid = 0,
          "paused before first leaves picture invalid")
    Check(PicAnimBridgeBuildFrame(@loop\Clock, @frame, @gScene\C, @gScene\F) = 1,
          "paused-before-first bridge builds")
    Check(frame\Enabled = 0, "bridge emits disabled identity")
    Check(PicAnimTextureIndex(@frame, 5, @eff) = 1 And eff = 5 And
          PicAnimFlatIndex(@frame, 4, @eff) = 1 And eff = 4,
          "paused-before-first mappings are identity")
    Protected enabledStat.l = -1
    Protected allocStat.l = -1
    PicAnimGetStats(@frame, @enabledStat, 0, 0, 0, 0, 0, 0, 0, 0, 0, @allocStat, 0, 0, 0)
    Check(enabledStat = 0 And allocStat = 0, "disabled bridge snapshot allocates nothing")
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)

    ; Pause after active tic holds last table at t8; resume progresses one tic.
    TIPumpReset()
    TIPumpAdd(9, 1)
    Check(RunFakeLoop(12, 35, 1, 100, 1, 0, 0, 1, 0,
                      @loop, @fctx, @obs, @trace, @pump) = 1, "pause-at-9 loop completes")
    Check(loop\Clock\ActiveTics = 9 And loop\Clock\PausedTics = 3 And
          loop\Clock\LevelTime = 9 And loop\Clock\PictureUpdateTime = 8,
          "pause holds picture time at 8 while outer tics 9..11 pause")
    Check(PicAnimBridgeConfigFromClock(@loop\Clock, @config) = 1 And
          PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
          "held snapshot builds")
    Check(CheckAnimGolden(@frame, 2) = 1, "held snapshot matches t8 golden table")
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)

    TIPumpReset()
    TIPumpAdd(9, 1)
    TIPumpAdd(12, 1)
    Check(RunFakeLoop(21, 35, 1, 100, 1, 0, 0, 1, 1,
                      @loop, @fctx, @obs, @trace, @pump) = 1, "pause/resume loop completes")
    Check(loop\Clock\ActiveTics = 18 And loop\Clock\PausedTics = 3 And
          loop\Clock\LevelTime = 18 And loop\Clock\PictureUpdateTime = 17,
          "resume active tics progress one-by-one; no paused-world backlog")
    firstResumedOk = Bool(gTraceCount = 21 And
                          gTraceGameTic(12) = 13 And
                          gTraceLevelTime(12) = 10 And
                          gTracePictureTime(12) = 9 And
                          gTracePaused(12) = 0 And
                          gTracePictureValid(12) = 1)
    Check(firstResumedOk = 1, "first resumed tic uses picture time 9, not paused outer count")
    Check(PicAnimBridgeConfigFromClock(@loop\Clock, @config) = 1 And
          PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
          "resumed snapshot builds")
    Check(CheckAnimRefPic(@frame, 17) = 1, "resumed snapshot matches independent t17 mapping")
    Check(CheckAnimGolden(@frame, 2) = 0, "resumed t17 differs from held t8 table")
    PicAnimFrameReset(@frame)

    ; Level reset restores disabled identity.
    afterClock = loop\Clock
    Check(GameClockLevelReset(@afterClock) = 1, "level reset on running clock")
    Check(PicAnimBridgeBuildFrame(@afterClock, @frame, @gScene\C, @gScene\F) = 1,
          "level-reset snapshot builds")
    Check(frame\Enabled = 0 And PicAnimTextureIndex(@frame, 5, @eff) = 1 And eff = 5,
          "level reset returns disabled identity")
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)

    ; Equivalent 30/144 Hz schedules at picture time 8.
    Check(RunFakeLoop(9, 36000000, 1, 100, 1200000, 0, 0, 0, 0,
                      @loop, @fctx, @obs, @trace, @pump) = 1, "30Hz target9 completes")
    Check(PicAnimBridgeConfigFromClock(@loop\Clock, @config) = 1 And
          PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
          "30Hz snapshot builds")
    Check(CheckAnimGolden(@frame, 2) = 1, "30Hz t8 snapshot golden")
    GameClockStateHash(@loop\Clock, @hashA)
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)
    Check(RunFakeLoop(9, 36000000, 1, 100, 250000, 0, 0, 0, 0,
                      @loop, @fctx, @obs, @trace, @pump) = 1, "144Hz target9 completes")
    Check(PicAnimBridgeConfigFromClock(@loop\Clock, @config) = 1 And
          PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
          "144Hz snapshot builds")
    Check(CheckAnimGolden(@frame, 2) = 1, "144Hz t8 snapshot golden")
    GameClockStateHash(@loop\Clock, @hashB)
    Check(hashA = hashB, "equivalent schedules share canonical state hash")
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)

    ; Rebuild/release and synthetic A/B reopen (variants 0 and 2).
    Check(PicAnimFrameReset(@frame) = 1 And frame\TextureTranslation = 0 And
          frame\FlatTranslation = 0 And frame\Cycles = 0, "frame reset releases arrays")
    Check(PicAnimFrameReset(@frame) = 1, "frame double reset idempotent")
    AnimSupportClose(@gScene)
    Check(WADIsOpen() = 0, "synthetic WAD closed after scene release")
    If AnimSupportOpen(@gScene, "", 2) = 0
      Check(#False, "synthetic variant2 reopens")
    Else
      Check(PicAnimConfigInit(@config, #True, 8) = 1 And
            PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
            "variant2 t8 snapshot builds")
      Check(CheckAnimGolden(@frame, 2) = 1, "variant2 tables match golden (no stale state)")
      PicAnimFrameReset(@frame)
      AnimSupportClose(@gScene)
      If AnimSupportOpen(@gScene, "", 0) = 0
        Check(#False, "synthetic variant0 reopens after variant2")
      Else
        Check(PicAnimConfigInit(@config, #True, 8) = 1 And
              PicAnimFrameBuild(@frame, @config, @gScene\C, @gScene\F) = 1,
              "reopened variant0 t8 snapshot builds")
        Check(CheckAnimGolden(@frame, 2) = 1, "reopened variant0 tables match golden")
        PicAnimFrameReset(@frame)
        AnimSupportClose(@gScene)
      EndIf
    EndIf
    PicAnimFrameReset(@frame)
    PicAnimFrameReset(@disabled)
    gPumpEventCount = 0
  EndIf

  ; -------------------------------------------------------------------------
  ; TLI03: failure seams, prefix recovery, bounded repeated lifecycle.
  ; -------------------------------------------------------------------------
  BeginCase("TLI03", "failure seams, bounded 25-cycle recovery, cleanup")
  ; Injected clock failure on first sample.
  Check(RunFakeLoop(5, 35, 1, 100, 1, 0, 0, 0, 1, @loop, @fctx, @obs, @trace, @pump) = 1,
        "precheck loop")
  GameLoopReset(@loop)
  FillMemory(@fctx, SizeOf(TIFakeClock), 0)
  fctx\Mode = 1 : fctx\Base = 100 : fctx\StepSize = 1 : fctx\FailIndex = 0
  FillMemory(@obs, SizeOf(TIObserver), 0)
  FillMemory(@trace, SizeOf(TITrace), 0)
  FillMemory(@pump, SizeOf(TIPump), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop, 5, 35, 0, #GAMELOOP_WaitNone,
                     @TIFakeClockRead(), @fctx, 0, 0, 0, 0, @TITraceCb(), @trace) = 1,
        "loop init for injected clock failure")
  Check(GameLoopRun(@loop) = 0, "injected first-sample failure stops loop")
  Check(loop\StopReason = #GAMELOOP_StopError And loop\FailureStage = #GAMELOOP_StageClockRead And
        loop\ExecutedTotal = 0 And loop\Clock\GameTic = 0,
        "initial clock failure keeps zero state")
  Check(GameLoopReset(@loop) = 1 And GameLoopReset(@loop) = 1, "reset after failure idempotent")
  ; Invalid GameLoopInit arguments do not publish a ready loop.
  Protected zeroLoop.GameLoop
  FillMemory(@zeroLoop, SizeOf(GameLoop), 0)
  Check(GameLoopInit(@zeroLoop, 5, 35, 0, #GAMELOOP_WaitNone, 0, 0, 0, 0, 0, 0) = 0,
        "null clock proc init rejected")
  Check(GameLoopReset(@zeroLoop) = 1, "reset of uninitialized zero loop safe")

  ; Backward sample failure after a committed prefix.
  gFakeSamples(0) = 100
  gFakeSamples(1) = 101
  gFakeSamples(2) = 100
  Check(RunFakeLoop(5, 35, 0, 0, 0, 3, 0, 0, 1, @loop, @fctx, @obs, @trace, @pump) = 0,
        "backward fake sample fails loop")
  Check(loop\FailureStage = #GAMELOOP_StageLogicScheduler, "backward sample fails in scheduler")
  Check(loop\ExecutedTotal = 1 And loop\Clock\GameTic = 1 And gTraceCount = 1,
        "committed prefix retained on rejected sample")
  Check(loop\Logic\HasBaseline = 1 And loop\Logic\LastCounter = 101, "last valid sample retained")
  GameLoopReset(@loop)

  ; Observer failure after committed tics retains simulation.
  FillMemory(@fctx, SizeOf(TIFakeClock), 0)
  fctx\FailIndex = -1 : fctx\Mode = 1 : fctx\Base = 1000 : fctx\StepSize = 34
  FillMemory(@obs, SizeOf(TIObserver), 0) : obs\FailAtCall = 1
  FillMemory(@trace, SizeOf(TITrace), 0)
  FillMemory(@pump, SizeOf(TIPump), 0)
  gTraceCount = 0
  Check(GameLoopInit(@loop, 10, 600, 1, #GAMELOOP_WaitNone,
                     @TIFakeClockRead(), @fctx, @TIObserverCb(), @obs, 0, 0,
                     @TITraceCb(), @trace) = 1, "observer failure loop init")
  Check(GameLoopRun(@loop) = 0 And loop\FailureStage = #GAMELOOP_StageObserver,
        "observer failure terminates at observer stage")
  Check(loop\ExecutedTotal = 1 And loop\Clock\GameTic = 1 And loop\Clock\LevelTime = 1,
        "observer failure does not rewind committed state")
  Check(obs\Calls = 1 And fctx\Index = 2, "observer failure stops before next pump")
  GameLoopReset(@loop)

  ; Bounded 25 cycles of success -> failure -> reset -> restart.
  ok = 1
  hashFirst = 0
  For cycle = 1 To cycleCount
    ; Success leg.
    If RunFakeLoop(3, 35, 1, 100 + cycle * 10, 1, 0, 0, 0, 1,
                   @loop, @fctx, @obs, @trace, @pump) = 0 Or
       gTraceCount <> 3 Or loop\Clock\GameTic <> 3
      ok = 0
      Break
    EndIf
    If cycle = 1
      GameClockStateHash(@loop\Clock, @hashFirst)
    Else
      GameClockStateHash(@loop\Clock, @hashB)
      If hashB <> hashFirst Or gTraceGameTic(2) <> 3
        ok = 0
        Break
      EndIf
    EndIf
    If GameLoopReset(@loop) = 0 Or GameLoopReset(@loop) = 0
      ok = 0
      Break
    EndIf
    ; Failure leg: backward sample after one committed prefix tic.
    gFakeSamples(0) = 200 + cycle
    gFakeSamples(1) = 201 + cycle
    gFakeSamples(2) = 200 + cycle
    If RunFakeLoop(4, 35, 0, 0, 0, 3, 0, 0, 1,
                   @loop, @fctx, @obs, @trace, @pump) = 1 Or
       loop\FailureStage <> #GAMELOOP_StageLogicScheduler Or
       loop\ExecutedTotal <> 1 Or loop\Clock\GameTic <> 1
      ok = 0
      Break
    EndIf
    If GameLoopReset(@loop) = 0 Or GameClockResetSession(@loop\Clock) = 0
      ok = 0
      Break
    EndIf
  Next
  Check(ok = 1, "25 success/failure/reset/restart cycles deterministic")
  Check(GameLoopReset(@loop) = 1 And GameLoopReset(@loop) = 1, "final loop cleanup idempotent")

  ; Owned animation frame cleanup check (actual pointer release, not counters).
  If AnimSupportOpen(@gScene, "", 0) = 0
    Check(#False, "scene open for cleanup check")
  Else
    Check(AnimSupportFrame(@gScene, #True, 0, @frame, @config) = 1, "owned snapshot builds")
    Check(frame\TextureTranslation <> 0 And frame\FlatTranslation <> 0 And frame\Cycles <> 0,
          "snapshot owns allocated tables")
    Check(PicAnimFrameReset(@frame) = 1 And frame\TextureTranslation = 0 And
          frame\FlatTranslation = 0 And frame\Cycles = 0,
          "snapshot reset releases all owned arrays")
    AnimSupportClose(@gScene)
    Check(WADIsOpen() = 0, "scene close releases open WAD")
  EndIf

  ; -------------------------------------------------------------------------
  ; TLI04: independent fixture replay with stall/drop/terminal/phase/large
  ; counters, presentation coalescing and invalid-sample prefix retention.
  ; -------------------------------------------------------------------------
  BeginCase("TLI04", "independent fixture replay, drop/terminal/phase/coalescing")
  ; Scenario index 5: "stall_drop" (rows = baseline + 4 samples, target 11).
  rowStart = PeekL(*pScenarioRowStart + 5 * 4)
  rowCount = PeekL(*pScenarioRowCount + 5 * 4)
  target = PeekQ(*pScenarioTarget + 5 * 8)
  For i = 0 To rowCount - 1
    gFakeSamples(i) = PeekQ(*pCounter + (rowStart + i) * 8)
  Next
  Check(RunFakeLoop(target, PeekQ(*pScenarioFreq + 5 * 8), 0, 0, 0,
                    rowCount, 1, 0, 1, @loop, @fctx, @obs, @trace, @pump) = 1,
        "stall_drop fixture scenario replays through GameLoop")
  rawSum = 0 : admittedSum = 0 : droppedSum = 0 : executedSum = 0 : unusedSum = 0
  For i = 0 To rowCount - 1
    rowIdx = rowStart + i
    rawSum + PeekQ(*pDue + rowIdx * 8)
    admittedSum + PeekQ(*pAdmitted + rowIdx * 8)
    droppedSum + PeekQ(*pDropped + rowIdx * 8)
    executedSum + PeekQ(*pExecuted + rowIdx * 8)
    unusedSum + PeekQ(*pTerminalUnused + rowIdx * 8)
  Next
  Check(loop\ExecutedTotal = executedSum And loop\Logic\RawDueTotal = rawSum And
        loop\Logic\AdmittedTotal = admittedSum And loop\Logic\DroppedTotal = droppedSum And
        loop\TerminalUnusedTotal = unusedSum And loop\UnexecutedTotal = 0,
        "stall_drop accounting matches fixture sums")
  Check(loop\Logic\RawDueTotal = loop\ExecutedTotal + loop\Logic\DroppedTotal +
        loop\TerminalUnusedTotal + loop\UnexecutedTotal,
        "stall_drop raw=executed+dropped+terminal_unused+unexecuted")
  Check(loop\Logic\DroppedTotal = 27 And loop\ExecutedTotal = 11 And
        loop\Clock\GameTic = 11 And loop\Clock\LevelTime = 11,
        "stall_drop dropped27 executed11 consecutive gametic")
  rowIdx = rowStart + rowCount - 1
  Check(loop\Logic\Phase = PeekQ(*pPhase + rowIdx * 8),
        "stall_drop final fractional phase matches fixture")
  Check(gTraceCount = 11, "stall_drop trace has 11 committed tics")
  ok = 1
  For i = 0 To gTraceCount - 1
    If gTraceGameTic(i) <> i + 1
      ok = 0
    EndIf
  Next
  Check(ok = 1, "stall/drop never skips executed gametic indices")
  GameClockStateHash(@loop\Clock, @hashA)
  Check(hashA = PeekQ(*pStateHash + rowIdx * 8), "final canonical hash matches fixture")
  Check(obs\Calls = loop\PresentationUpdates And obs\Calls > 0,
        "stall_drop observer equals presentation updates")
  GameLoopReset(@loop)

  ; Scenario index 6: "terminal_and_drop" (1s stall, target 3 -> 3+27+5=35).
  rowStart = PeekL(*pScenarioRowStart + 6 * 4)
  rowCount = PeekL(*pScenarioRowCount + 6 * 4)
  target = PeekQ(*pScenarioTarget + 6 * 8)
  For i = 0 To rowCount - 1
    gFakeSamples(i) = PeekQ(*pCounter + (rowStart + i) * 8)
  Next
  Check(RunFakeLoop(target, PeekQ(*pScenarioFreq + 6 * 8), 0, 0, 0,
                    rowCount, 1, 0, 1, @loop, @fctx, @obs, @trace, @pump) = 1,
        "terminal_and_drop fixture scenario replays")
  Check(loop\ExecutedTotal = 3 And loop\Logic\RawDueTotal = 35 And
        loop\Logic\DroppedTotal = 27 And loop\TerminalUnusedTotal = 5 And
        loop\UnexecutedTotal = 0,
        "terminal/drop partition 35=3 executed+27 dropped+5 terminal unused")
  Check(loop\Clock\GameTic = 3 And loop\Clock\LevelTime = 3 And
        loop\Clock\PictureUpdateTime = 2 And loop\Logic\MaxAdmitted = 8,
        "terminal limit exact 3 tics, max batch8")
  Check(loop\PresentationOpportunities = 60 And loop\PresentationUpdates = 1 And
        loop\CoalescedPresentation = 59 And obs\Calls = 1,
        "stall coalesces 60 presentation opportunities into one update")
  Check(loop\Presentation\Phase = 0 And loop\Logic\Phase = 0,
        "both rational phases return to zero at stalled boundary")
  GameLoopReset(@loop)

  ; Large counters near INT64_MAX, no overflow, then invalid backward sample.
  gFakeSamples(0) = #TINT_Max64 - 2
  gFakeSamples(1) = #TINT_Max64 - 1
  gFakeSamples(2) = #TINT_Max64
  Check(RunFakeLoop(2, 35, 0, 0, 0, 3, 0, 0, 1,
                    @loop, @fctx, @obs, @trace, @pump) = 1,
        "near-INT64_MAX fake schedule completes")
  Check(loop\ExecutedTotal = 2 And loop\Clock\GameTic = 2 And
        loop\Logic\LastCounter = #TINT_Max64 And loop\Logic\Phase = 0,
        "near-INT64_MAX deltas exact without wrap")
  GameLoopReset(@loop)

  gFakeSamples(0) = #TINT_Max64 - 5
  gFakeSamples(1) = #TINT_Max64 - 4
  gFakeSamples(2) = #TINT_Max64 - 6
  Check(RunFakeLoop(5, 35, 0, 0, 0, 3, 0, 0, 1,
                    @loop, @fctx, @obs, @trace, @pump) = 0,
        "large-counter backward sample rejected")
  Check(loop\FailureStage = #GAMELOOP_StageLogicScheduler And
        loop\ExecutedTotal = 1 And loop\Clock\GameTic = 1 And
        loop\SampleFailures = 1 And loop\Logic\LastCounter = #TINT_Max64 - 4,
        "invalid sample keeps committed prefix and last valid counter")
  GameLoopReset(@loop)

  ; Pause before first with real loop retains no world catch-up.
  TIPumpReset()
  Check(RunFakeLoop(3, 35, 1, 100, 1, 0, 0, 1, 1,
                    @loop, @fctx, @obs, @trace, @pump, 1, 0) = 1,
        "paused outer loop completes")
  Check(loop\ExecutedTotal = 3 And loop\Clock\GameTic = 3 And
        loop\Clock\PausedTics = 3 And loop\Clock\ActiveTics = 0 And
        loop\Clock\LevelTime = 0 And loop\Clock\PictureUpdateValid = 0,
        "paused outer tics never advance leveltime or picture")
  GameLoopReset(@loop)
  GameLoopReset(@loop2)
  gPumpEventCount = 0

  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M5-01 tic integration: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 4
    End 1
  EndIf
  End 0
EndProcedure

Main()
