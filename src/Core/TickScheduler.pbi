; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Pure integer-only fixed-timestep scheduler for the 35 Hz Doom tic cadence.
;
; Original reference semantics (linuxdoom-1.10, commit
; a77dfb96cb91780ca334d0d4cfd86957558007e0):
;   doomdef.h: TICRATE = 35.
;   i_system.c I_GetTime: (sec - base)*TICRATE + usec*TICRATE/1000000.
;   d_net.c TryRunTics / NetUpdate: time-driven outer tic availability.
;
; This is an intentional platform adaptation, not a literal port of
; gettimeofday or the network command/backup machinery. Given a monotonic
; counter frequency F and rate R, every sample is converted with exact integer
; quotient/remainder arithmetic:
;
;   whole = delta / F
;   rem   = delta % F
;   u     = phase + rem * R
;   rawDue = whole * R + u / F
;   phase  = u % F
;
; No floating point, millisecond truncation or accumulated rounding is used.
; Catch-up is capped at 8 admitted logic tics per pump; the excess is dropped
; wall-time opportunity and no whole-tic backlog is deferred. The fractional
; phase is preserved across every accepted sample, including drops.
;
; Checked domain: 1 <= Rate <= 1000, Rate <= Frequency <= 10^12, nonnegative
; signed-64 counter samples, nonnegative signed-64 counters. Every potentially
; overflowing operation and every cumulative counter is checked before the
; sample transaction commits. Invalid samples leave all state untouched.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_TICKSCHEDULER_PBI, #PB_Constant) = 0

#DOOMPB_TICKSCHEDULER_PBI = 1

#TICKSCHED_Magic = $5449434B
#TICKSCHED_PlanMagic = $54504C4E
#TICKSCHED_LogicRate = 35
#TICKSCHED_PresentationRate = 60
#TICKSCHED_MaxBatch = 8
#TICKSCHED_MaxRate = 1000
#TICKSCHED_MaxFrequency = 1000000000000
#TICKSCHED_MaxInt64 = 9223372036854775807

Structure TickScheduler
  Magic.l
  Ready.l
  HasBaseline.l
  Rate.l
  Frequency.q
  LastCounter.q
  Phase.q
  RawDueTotal.q
  AdmittedTotal.q
  DroppedTotal.q
  DropEvents.q
  PumpCount.q
  MaxAdmitted.l
  RebaseCount.q
  ResetCount.q
EndStructure

Structure TickPlan
  Magic.l
  BaselineEstablished.l
  Delta.q
  RawDue.q
  Admitted.q
  Dropped.q
  PhaseBefore.q
  PhaseAfter.q
  LastCounter.q
EndStructure

Global gTickSched_LastError.s = ""

Procedure TickSchedSetError(Message.s)
  gTickSched_LastError = Message
EndProcedure

Procedure.s TickSchedulerLastError()
  ProcedureReturn gTickSched_LastError
EndProcedure

Procedure.i TickSchedulerDomainValid(Rate.l, Frequency.q)
  If Rate < 1 Or Rate > #TICKSCHED_MaxRate
    ProcedureReturn #False
  EndIf
  If Frequency < Rate Or Frequency > #TICKSCHED_MaxFrequency
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i TickSchedulerIsValid(*S.TickScheduler)
  If *S = 0
    ProcedureReturn #False
  EndIf
  If *S\Magic <> #TICKSCHED_Magic Or *S\Ready = 0
    ProcedureReturn #False
  EndIf
  If TickSchedulerDomainValid(*S\Rate, *S\Frequency) = #False
    ProcedureReturn #False
  EndIf
  If *S\HasBaseline <> 0 And *S\HasBaseline <> 1
    ProcedureReturn #False
  EndIf
  If *S\Phase < 0 Or *S\Phase >= *S\Frequency
    ProcedureReturn #False
  EndIf
  If *S\LastCounter < 0
    ProcedureReturn #False
  EndIf
  If *S\RawDueTotal < 0 Or *S\AdmittedTotal < 0 Or *S\DroppedTotal < 0 Or
     *S\DropEvents < 0 Or *S\PumpCount < 0 Or *S\RebaseCount < 0 Or
     *S\ResetCount < 0
    ProcedureReturn #False
  EndIf
  If *S\MaxAdmitted < 0 Or *S\MaxAdmitted > #TICKSCHED_MaxBatch
    ProcedureReturn #False
  EndIf
  If *S\AdmittedTotal > *S\RawDueTotal
    ProcedureReturn #False
  EndIf
  If *S\DroppedTotal > *S\RawDueTotal
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i TickSchedulerInit(*S.TickScheduler, Rate.l, Frequency.q)
  If *S = 0
    TickSchedSetError("TickSchedulerInit: scheduler pointer is null.")
    ProcedureReturn #False
  EndIf
  If TickSchedulerDomainValid(Rate, Frequency) = #False
    TickSchedSetError("TickSchedulerInit: invalid rate/frequency domain (rate " +
                      Str(Rate) + ", frequency " + Str(Frequency) +
                      "); require 1<=rate<=1000 and rate<=frequency<=1000000000000.")
    ProcedureReturn #False
  EndIf
  FillMemory(*S, Int(SizeOf(TickScheduler)), 0)
  *S\Magic = #TICKSCHED_Magic
  *S\Ready = 1
  *S\Rate = Rate
  *S\Frequency = Frequency
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

; Idempotent reset: keeps the configured rate/frequency and ready state, clears
; the baseline, phase and all cumulative counters. Double reset is safe.
Procedure.i TickSchedulerReset(*S.TickScheduler)
  Protected rate.l
  Protected frequency.q
  Protected ready.l
  Protected baseline.l
  Protected phase.q
  Protected lastCounter.q
  Protected rawDue.q
  Protected admitted.q
  Protected dropped.q
  Protected dropEvents.q
  Protected pumpCount.q
  Protected maxAdmitted.l
  Protected rebaseCount.q
  Protected resetCount.q

  If *S = 0
    TickSchedSetError("TickSchedulerReset: scheduler pointer is null.")
    ProcedureReturn #False
  EndIf
  If *S\Magic = 0
    FillMemory(*S, Int(SizeOf(TickScheduler)), 0)
    *S\Magic = #TICKSCHED_Magic
    gTickSched_LastError = ""
    ProcedureReturn #True
  EndIf
  If *S\Magic <> #TICKSCHED_Magic
    TickSchedSetError("TickSchedulerReset: scheduler has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If *S\Ready <> 0 And TickSchedulerIsValid(*S) = #False
    TickSchedSetError("TickSchedulerReset: ready scheduler state is invalid.")
    ProcedureReturn #False
  EndIf
  rate = *S\Rate
  frequency = *S\Frequency
  ready = *S\Ready
  baseline = *S\HasBaseline
  phase = *S\Phase
  lastCounter = *S\LastCounter
  rawDue = *S\RawDueTotal
  admitted = *S\AdmittedTotal
  dropped = *S\DroppedTotal
  dropEvents = *S\DropEvents
  pumpCount = *S\PumpCount
  maxAdmitted = *S\MaxAdmitted
  rebaseCount = *S\RebaseCount
  resetCount = *S\ResetCount
  If ready <> 0
    If TickSchedulerDomainValid(rate, frequency) = #False
      TickSchedSetError("TickSchedulerReset: configuration domain is invalid.")
      ProcedureReturn #False
    EndIf
  EndIf
  FillMemory(*S, Int(SizeOf(TickScheduler)), 0)
  *S\Magic = #TICKSCHED_Magic
  *S\Ready = ready
  *S\Rate = rate
  *S\Frequency = frequency
  *S\ResetCount = resetCount + 1
  If *S\ResetCount < 0
    ; Restore previous state on a hypothetical overflow (not reachable in a
    ; bounded lifetime, but kept transactional for completeness).
    FillMemory(*S, Int(SizeOf(TickScheduler)), 0)
    *S\Magic = #TICKSCHED_Magic
    *S\Ready = ready
    *S\Rate = rate
    *S\Frequency = frequency
    *S\HasBaseline = baseline
    *S\Phase = phase
    *S\LastCounter = lastCounter
    *S\RawDueTotal = rawDue
    *S\AdmittedTotal = admitted
    *S\DroppedTotal = dropped
    *S\DropEvents = dropEvents
    *S\PumpCount = pumpCount
    *S\MaxAdmitted = maxAdmitted
    *S\RebaseCount = rebaseCount
    *S\ResetCount = resetCount
    TickSchedSetError("TickSchedulerReset: reset counter overflow.")
    ProcedureReturn #False
  EndIf
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

; Explicitly rebases the scheduler to a fresh clock sample after a level load
; or similar discontinuity. Fractional phase is intentionally discarded and
; the loading interval is not charged; cumulative accounting is preserved.
Procedure.i TickSchedulerRebase(*S.TickScheduler, NewCounter.q)
  If *S = 0
    TickSchedSetError("TickSchedulerRebase: scheduler pointer is null.")
    ProcedureReturn #False
  EndIf
  If TickSchedulerIsValid(*S) = #False
    TickSchedSetError("TickSchedulerRebase: scheduler is not initialized or its state is invalid.")
    ProcedureReturn #False
  EndIf
  If NewCounter < 0
    TickSchedSetError("TickSchedulerRebase: fresh counter sample is negative: " + Str(NewCounter) + ".")
    ProcedureReturn #False
  EndIf
  If *S\RebaseCount >= #TICKSCHED_MaxInt64
    TickSchedSetError("TickSchedulerRebase: rebase counter overflow.")
    ProcedureReturn #False
  EndIf
  *S\HasBaseline = 1
  *S\LastCounter = NewCounter
  *S\Phase = 0
  *S\RebaseCount + 1
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i TickSchedulerPlan(*S.TickScheduler, CurrentCounter.q, *Plan.TickPlan)
  Protected delta.q
  Protected whole.q
  Protected rem.q
  Protected remR.q
  Protected u.q
  Protected wholeR.q
  Protected carry.q
  Protected rawDue.q
  Protected admitted.q
  Protected dropped.q
  Protected newPhase.q
  Protected newRawTotal.q
  Protected newAdmittedTotal.q
  Protected newDroppedTotal.q
  Protected newPumpCount.q
  Protected newDropEvents.q
  Protected phaseBefore.q
  Protected max64.q = #TICKSCHED_MaxInt64

  If *S = 0
    TickSchedSetError("TickSchedulerPlan: scheduler pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Plan = 0
    TickSchedSetError("TickSchedulerPlan: plan pointer is null.")
    ProcedureReturn #False
  EndIf
  If TickSchedulerIsValid(*S) = #False
    TickSchedSetError("TickSchedulerPlan: scheduler is not initialized or its state is invalid.")
    ProcedureReturn #False
  EndIf
  If CurrentCounter < 0
    TickSchedSetError("TickSchedulerPlan: clock sample is negative: " + Str(CurrentCounter) + ".")
    ProcedureReturn #False
  EndIf

  If *S\HasBaseline = 0
    If *S\PumpCount >= max64
      TickSchedSetError("TickSchedulerPlan: pump counter overflow on baseline sample.")
      ProcedureReturn #False
    EndIf
    *S\LastCounter = CurrentCounter
    *S\Phase = 0
    *S\HasBaseline = 1
    *S\PumpCount + 1
    *Plan\Magic = #TICKSCHED_PlanMagic
    *Plan\BaselineEstablished = 1
    *Plan\Delta = 0
    *Plan\RawDue = 0
    *Plan\Admitted = 0
    *Plan\Dropped = 0
    *Plan\PhaseBefore = 0
    *Plan\PhaseAfter = 0
    *Plan\LastCounter = CurrentCounter
    gTickSched_LastError = ""
    ProcedureReturn #True
  EndIf

  If CurrentCounter < *S\LastCounter
    TickSchedSetError("TickSchedulerPlan: clock sample moved backward from " +
                      Str(*S\LastCounter) + " to " + Str(CurrentCounter) + ".")
    ProcedureReturn #False
  EndIf
  delta = CurrentCounter - *S\LastCounter
  If delta < 0
    TickSchedSetError("TickSchedulerPlan: delta overflow.")
    ProcedureReturn #False
  EndIf

  phaseBefore = *S\Phase
  whole = delta / *S\Frequency
  rem = delta % *S\Frequency
  If rem < 0 Or whole < 0
    TickSchedSetError("TickSchedulerPlan: nonnegative integer decomposition failed.")
    ProcedureReturn #False
  EndIf
  ; rem < F <= 10^12 and Rate <= 1000, so rem*Rate <= 10^15 fits;
  ; still check generally before the multiply.
  If rem > max64 / Int(*S\Rate)
    TickSchedSetError("TickSchedulerPlan: rem*rate overflow.")
    ProcedureReturn #False
  EndIf
  remR = rem * Int(*S\Rate)
  If phaseBefore > max64 - remR
    TickSchedSetError("TickSchedulerPlan: phase accumulation overflow.")
    ProcedureReturn #False
  EndIf
  u = phaseBefore + remR
  If u < 0
    TickSchedSetError("TickSchedulerPlan: phase sum overflow.")
    ProcedureReturn #False
  EndIf
  newPhase = u % *S\Frequency
  carry = u / *S\Frequency
  If newPhase < 0 Or newPhase >= *S\Frequency
    TickSchedSetError("TickSchedulerPlan: new phase is outside 0..frequency-1.")
    ProcedureReturn #False
  EndIf
  If whole > max64 / Int(*S\Rate)
    TickSchedSetError("TickSchedulerPlan: whole*rate overflow.")
    ProcedureReturn #False
  EndIf
  wholeR = whole * Int(*S\Rate)
  If wholeR > max64 - carry
    TickSchedSetError("TickSchedulerPlan: raw due sum overflow.")
    ProcedureReturn #False
  EndIf
  rawDue = wholeR + carry
  If rawDue < 0
    TickSchedSetError("TickSchedulerPlan: raw due overflow.")
    ProcedureReturn #False
  EndIf

  If rawDue > #TICKSCHED_MaxBatch
    admitted = #TICKSCHED_MaxBatch
  Else
    admitted = rawDue
  EndIf
  dropped = rawDue - admitted
  If admitted < 0 Or dropped < 0
    TickSchedSetError("TickSchedulerPlan: catch-up decomposition failed.")
    ProcedureReturn #False
  EndIf

  If *S\RawDueTotal > max64 - rawDue
    TickSchedSetError("TickSchedulerPlan: cumulative raw due overflow.")
    ProcedureReturn #False
  EndIf
  newRawTotal = *S\RawDueTotal + rawDue
  If *S\AdmittedTotal > max64 - admitted
    TickSchedSetError("TickSchedulerPlan: cumulative admitted overflow.")
    ProcedureReturn #False
  EndIf
  newAdmittedTotal = *S\AdmittedTotal + admitted
  If *S\DroppedTotal > max64 - dropped
    TickSchedSetError("TickSchedulerPlan: cumulative dropped overflow.")
    ProcedureReturn #False
  EndIf
  newDroppedTotal = *S\DroppedTotal + dropped
  If *S\PumpCount >= max64
    TickSchedSetError("TickSchedulerPlan: cumulative pump count overflow.")
    ProcedureReturn #False
  EndIf
  newPumpCount = *S\PumpCount + 1
  newDropEvents = *S\DropEvents
  If dropped > 0
    If newDropEvents >= max64
      TickSchedSetError("TickSchedulerPlan: drop event counter overflow.")
      ProcedureReturn #False
    EndIf
    newDropEvents + 1
  EndIf

  ; Commit the sample transaction only after every check passed.
  *S\LastCounter = CurrentCounter
  *S\Phase = newPhase
  *S\RawDueTotal = newRawTotal
  *S\AdmittedTotal = newAdmittedTotal
  *S\DroppedTotal = newDroppedTotal
  *S\DropEvents = newDropEvents
  *S\PumpCount = newPumpCount
  If admitted > *S\MaxAdmitted
    *S\MaxAdmitted = Int(admitted)
  EndIf

  *Plan\Magic = #TICKSCHED_PlanMagic
  *Plan\BaselineEstablished = 0
  *Plan\Delta = delta
  *Plan\RawDue = rawDue
  *Plan\Admitted = admitted
  *Plan\Dropped = dropped
  *Plan\PhaseBefore = phaseBefore
  *Plan\PhaseAfter = newPhase
  *Plan\LastCounter = CurrentCounter
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

; Applies a terminal outer-tic target to an admitted plan without mutating the
; plan. Executed + TerminalUnused = Admitted when Remaining <= Admitted.
Procedure.i TickSchedulerLimitPlan(*Plan.TickPlan, Remaining.q,
                                   *OutExecute.Quad, *OutTerminalUnused.Quad)
  Protected execute.q

  If *Plan = 0
    TickSchedSetError("TickSchedulerLimitPlan: plan pointer is null.")
    ProcedureReturn #False
  EndIf
  If *OutExecute = 0 Or *OutTerminalUnused = 0
    TickSchedSetError("TickSchedulerLimitPlan: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Plan\Magic <> #TICKSCHED_PlanMagic Or *Plan\Admitted < 0 Or
     *Plan\Admitted > #TICKSCHED_MaxBatch
    TickSchedSetError("TickSchedulerLimitPlan: plan is not a valid admitted plan.")
    ProcedureReturn #False
  EndIf
  If Remaining < 0
    TickSchedSetError("TickSchedulerLimitPlan: remaining target is negative.")
    ProcedureReturn #False
  EndIf
  If *Plan\Admitted <= Remaining
    execute = *Plan\Admitted
  Else
    execute = Remaining
  EndIf
  *OutExecute\q = execute
  *OutTerminalUnused\q = *Plan\Admitted - execute
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

; ceil((F - phase) / R): positive clock units until the next rational boundary.
Procedure.i TickSchedulerNextDueDelay(*S.TickScheduler, *OutDelay.Quad)
  Protected remaining.q
  Protected quotient.q
  Protected remainder.q
  Protected delay.q

  If *S = 0
    TickSchedSetError("TickSchedulerNextDueDelay: scheduler pointer is null.")
    ProcedureReturn #False
  EndIf
  If *OutDelay = 0
    TickSchedSetError("TickSchedulerNextDueDelay: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If TickSchedulerIsValid(*S) = #False
    TickSchedSetError("TickSchedulerNextDueDelay: scheduler is not initialized or its state is invalid.")
    ProcedureReturn #False
  EndIf
  remaining = *S\Frequency - *S\Phase
  If remaining <= 0
    TickSchedSetError("TickSchedulerNextDueDelay: remaining phase interval is nonpositive.")
    ProcedureReturn #False
  EndIf
  quotient = remaining / Int(*S\Rate)
  remainder = remaining % Int(*S\Rate)
  If remainder <> 0
    If quotient >= #TICKSCHED_MaxInt64
      TickSchedSetError("TickSchedulerNextDueDelay: ceil delay overflow.")
      ProcedureReturn #False
    EndIf
    quotient + 1
  EndIf
  delay = quotient
  If delay < 1
    delay = 1
  EndIf
  *OutDelay\q = delay
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

; Bounded positive wait in milliseconds, ceil(delayUnits*1000/F), clamped to
; 1..CapMs. All operators are checked; invalid cap/rate are rejected.
Procedure.i TickSchedulerWaitMilliseconds(*S.TickScheduler, CapMs.l, *OutMs.Long)
  Protected delay.q = 0
  Protected max64.q = #TICKSCHED_MaxInt64
  Protected product.q
  Protected ms.q
  Protected remainder.q

  If *OutMs = 0
    TickSchedSetError("TickSchedulerWaitMilliseconds: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If CapMs < 1 Or CapMs > 1000
    TickSchedSetError("TickSchedulerWaitMilliseconds: cap must be in 1..1000 ms.")
    ProcedureReturn #False
  EndIf
  If TickSchedulerNextDueDelay(*S, @delay) = #False
    ProcedureReturn #False
  EndIf
  If delay > max64 / 1000
    TickSchedSetError("TickSchedulerWaitMilliseconds: delay*1000 overflow.")
    ProcedureReturn #False
  EndIf
  product = delay * 1000
  ms = product / *S\Frequency
  remainder = product % *S\Frequency
  If remainder <> 0
    ms + 1
  EndIf
  If ms < 1
    ms = 1
  EndIf
  If ms > CapMs
    ms = CapMs
  EndIf
  *OutMs\l = Int(ms)
  gTickSched_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
