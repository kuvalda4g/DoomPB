; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Monotonic platform timer adapter for M5-01.
;
; Windows: verified kernel32.lib QueryPerformanceFrequency/QueryPerformanceCounter.
; The frequency is queried once at initialization (never hardcoded to 10 MHz),
; both API return values are checked and samples must be nonnegative signed64.
; No GetTickCount, wall-clock Date(), or floating-point seconds are used.
;
; Non-Windows: compile-safe fail-closed adapter. Native clock_gettime linking
; has not been verified with the Linux PureBasic 6.41 compiler in this
; Windows-first slice, so no unverified backend or wall-clock fallback is
; exposed. The pure TickScheduler remains platform independent and fully
; testable.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_TIMER_PBI, #PB_Constant) = 0

#DOOMPB_TIMER_PBI = 1

#TIMER_Magic = $544D5231
#TIMER_BackendUnverified = 0
#TIMER_BackendWindowsQPC = 1
#TIMER_MaxFrequency = 1000000000000

CompilerIf #PB_Compiler_OS = #PB_OS_Windows
Import "kernel32.lib"
  QueryPerformanceFrequency(*Frequency)
  QueryPerformanceCounter(*Count)
EndImport
CompilerEndIf

Structure MonotonicClock
  Magic.l
  Ready.l
  Backend.l
  Frequency.q
  InitSamples.l
EndStructure

Global gTimer_LastError.s = ""

Procedure TimerSetError(Message.s)
  gTimer_LastError = Message
EndProcedure

Procedure.s TimerLastError()
  ProcedureReturn gTimer_LastError
EndProcedure

Procedure.s TimerBackendName(*Clock.MonotonicClock)
  If *Clock = 0 Or *Clock\Magic <> #TIMER_Magic Or *Clock\Ready = 0
    ProcedureReturn "uninitialized"
  EndIf
  Select *Clock\Backend
    Case #TIMER_BackendWindowsQPC
      ProcedureReturn "Windows QueryPerformanceCounter/QueryPerformanceFrequency"
    Default
      ProcedureReturn "unverified"
  EndSelect
EndProcedure

Procedure.i TimerIsValid(*Clock.MonotonicClock)
  If *Clock = 0
    ProcedureReturn #False
  EndIf
  If *Clock\Magic <> #TIMER_Magic Or *Clock\Ready = 0
    ProcedureReturn #False
  EndIf
  If *Clock\Backend <> #TIMER_BackendWindowsQPC
    ProcedureReturn #False
  EndIf
  If *Clock\Frequency < 1 Or *Clock\Frequency > #TIMER_MaxFrequency
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i TimerInit(*Clock.MonotonicClock)
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  Protected frequency.q = 0
  Protected ok.i
  CompilerEndIf

  If *Clock = 0
    TimerSetError("TimerInit: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  ok = QueryPerformanceFrequency(@frequency)
  If ok = 0
    TimerSetError("TimerInit: QueryPerformanceFrequency failed.")
    ProcedureReturn #False
  EndIf
  If frequency < 1 Or frequency > #TIMER_MaxFrequency
    TimerSetError("TimerInit: QueryPerformanceFrequency returned an out-of-domain frequency: " +
                  Str(frequency) + ".")
    ProcedureReturn #False
  EndIf
  FillMemory(*Clock, Int(SizeOf(MonotonicClock)), 0)
  *Clock\Magic = #TIMER_Magic
  *Clock\Ready = 1
  *Clock\Backend = #TIMER_BackendWindowsQPC
  *Clock\Frequency = frequency
  *Clock\InitSamples = 2
  gTimer_LastError = ""
  ProcedureReturn #True
  CompilerElse
  TimerSetError("TimerInit: native monotonic clock backend is not verified on this platform; failing closed.")
  ProcedureReturn #False
  CompilerEndIf
EndProcedure

Procedure.i TimerReadSample(*Clock.MonotonicClock, *OutCounter.Quad)
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  Protected sample.q = 0
  Protected ok.i
  CompilerEndIf

  If *OutCounter = 0
    TimerSetError("TimerReadSample: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If TimerIsValid(*Clock) = #False
    TimerSetError("TimerReadSample: clock is not initialized or has an invalid state.")
    ProcedureReturn #False
  EndIf
  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  ok = QueryPerformanceCounter(@sample)
  If ok = 0
    TimerSetError("TimerReadSample: QueryPerformanceCounter failed.")
    ProcedureReturn #False
  EndIf
  If sample < 0
    TimerSetError("TimerReadSample: QueryPerformanceCounter returned a negative sample: " +
                  Str(sample) + ".")
    ProcedureReturn #False
  EndIf
  *OutCounter\q = sample
  gTimer_LastError = ""
  ProcedureReturn #True
  CompilerElse
  TimerSetError("TimerReadSample: native monotonic clock backend is not verified on this platform; failing closed.")
  ProcedureReturn #False
  CompilerEndIf
EndProcedure

; Measures observed positive sample spacing with the same validated clock and
; bounded 1 ms yields. This is reported separately from the QPC frequency: it
; reflects the host wait/wake granularity, not the counter resolution.
Procedure.i TimerMeasureGranularity(*Clock.MonotonicClock, Samples.l,
                                    *OutMinDelta.Quad, *OutMaxDelta.Quad,
                                    *OutPositiveCount.Long)
  Protected i.l
  Protected prev.q = 0
  Protected cur.q = 0
  Protected delta.q
  Protected minDelta.q = 0
  Protected maxDelta.q = 0
  Protected positives.l = 0

  If *OutMinDelta = 0 Or *OutMaxDelta = 0 Or *OutPositiveCount = 0
    TimerSetError("TimerMeasureGranularity: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Samples < 2 Or Samples > 16
    TimerSetError("TimerMeasureGranularity: sample count must be in 2..16.")
    ProcedureReturn #False
  EndIf
  If TimerReadSample(*Clock, @prev) = #False
    ProcedureReturn #False
  EndIf
  For i = 2 To Samples
    Delay(1)
    If TimerReadSample(*Clock, @cur) = #False
      ProcedureReturn #False
    EndIf
    If cur < prev
      TimerSetError("TimerMeasureGranularity: clock moved backward during measurement.")
      ProcedureReturn #False
    EndIf
    delta = cur - prev
    If delta > 0
      positives + 1
      If minDelta = 0 Or delta < minDelta
        minDelta = delta
      EndIf
      If delta > maxDelta
        maxDelta = delta
      EndIf
    EndIf
    prev = cur
  Next
  *OutMinDelta\q = minDelta
  *OutMaxDelta\q = maxDelta
  *OutPositiveCount\l = positives
  gTimer_LastError = ""
  ProcedureReturn #True
EndProcedure

; Idempotent reset: releases no OS handle (QPC is a stateless API), clears the
; structure and keeps a valid magic marker.
Procedure.i TimerReset(*Clock.MonotonicClock)
  If *Clock = 0
    TimerSetError("TimerReset: clock pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Clock\Magic = 0
    FillMemory(*Clock, Int(SizeOf(MonotonicClock)), 0)
    *Clock\Magic = #TIMER_Magic
    gTimer_LastError = ""
    ProcedureReturn #True
  EndIf
  If *Clock\Magic <> #TIMER_Magic
    TimerSetError("TimerReset: clock has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Clock, Int(SizeOf(MonotonicClock)), 0)
  *Clock\Magic = #TIMER_Magic
  gTimer_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
