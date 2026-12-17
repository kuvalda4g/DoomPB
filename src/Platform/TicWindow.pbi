; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M5-01 optional native diagnostic window (480x240 client). Displays outer/level
; clock counters, pause state, dropped opportunities and picture update time.
; Pause/Resume button events become a pending pause toggle applied at the next
; admitted outer tic; Close/titlebar close becomes a quit request observed
; before any further tic admission. Presentation updates are driven by the
; GameLoop 60 Hz observer cadence, never per tic.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_TICWINDOW_PBI, #PB_Constant) = 0

#DOOMPB_TICWINDOW_PBI = 1

XIncludeFile "../Game/GameLoop.pbi"

#TICWINDOW_Magic = $54574931
#TICWINDOW_Title = "DoomPB 0.4.0 - M5-01 tic loop diagnostic"
#TICWINDOW_ClientWidth = 480
#TICWINDOW_ClientHeight = 240
#TICWINDOW_MaxEventsPerPump = 64

Structure TicWindow
  Magic.l
  Ready.l
  Window.i
  Text1.i
  Text2.i
  Text3.i
  Text4.i
  Text5.i
  Text6.i
  ButtonPause.i
  ButtonResume.i
  ButtonClose.i
  *Clock.GameClock
  UpdateCount.q
  LastGameTic.q
  LastStopReason.l
  ClosedByUser.l
EndStructure

Global gTicWindow_LastError.s = ""

Procedure TicWindowSetError(Message.s)
  gTicWindow_LastError = Message
EndProcedure

Procedure.s TicWindowLastError()
  ProcedureReturn gTicWindow_LastError
EndProcedure

Procedure.i TicWindowCreate(*W.TicWindow, *Clock.GameClock)
  Protected window.i = 0

  If *W = 0
    TicWindowSetError("TicWindowCreate: window pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Clock = 0 Or GameClockIsValid(*Clock) = #False
    TicWindowSetError("TicWindowCreate: game clock is not initialized.")
    ProcedureReturn #False
  EndIf
  FillMemory(*W, Int(SizeOf(TicWindow)), 0)
  window = OpenWindow(#PB_Any, 0, 0, #TICWINDOW_ClientWidth, #TICWINDOW_ClientHeight,
                      #TICWINDOW_Title,
                      #PB_Window_SystemMenu | #PB_Window_ScreenCentered | #PB_Window_InnerCoordinate)
  If window = 0
    TicWindowSetError("TicWindowCreate: cannot open diagnostic window.")
    ProcedureReturn #False
  EndIf
  *W\Window = window
  *W\Text1 = TextGadget(#PB_Any, 12, 10, 456, 18, "Outer tic: 0   Level time: 0")
  *W\Text2 = TextGadget(#PB_Any, 12, 34, 456, 18, "Paused: no   Pending toggle: 0")
  *W\Text3 = TextGadget(#PB_Any, 12, 58, 456, 18, "Limit: 0   Dropped: 0")
  *W\Text4 = TextGadget(#PB_Any, 12, 82, 456, 18, "Picture update: invalid")
  *W\Text5 = TextGadget(#PB_Any, 12, 106, 456, 18, "Raw due: 0   Executed: 0   Terminal unused: 0")
  *W\Text6 = TextGadget(#PB_Any, 12, 130, 456, 18, "Pumps: 0   Presentation updates: 0")
  *W\ButtonPause = ButtonGadget(#PB_Any, 12, 180, 130, 40, "Pause")
  *W\ButtonResume = ButtonGadget(#PB_Any, 160, 180, 130, 40, "Resume")
  *W\ButtonClose = ButtonGadget(#PB_Any, 330, 180, 130, 40, "Close")
  If *W\Text1 = 0 Or *W\Text2 = 0 Or *W\Text3 = 0 Or *W\Text4 = 0 Or
     *W\Text5 = 0 Or *W\Text6 = 0 Or *W\ButtonPause = 0 Or
     *W\ButtonResume = 0 Or *W\ButtonClose = 0
    CloseWindow(window)
    FillMemory(*W, Int(SizeOf(TicWindow)), 0)
    *W\Magic = #TICWINDOW_Magic
    TicWindowSetError("TicWindowCreate: cannot create diagnostic gadgets; window closed.")
    ProcedureReturn #False
  EndIf
  *W\Magic = #TICWINDOW_Magic
  *W\Ready = 1
  *W\Clock = *Clock
  gTicWindow_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i TicWindowIsValid(*W.TicWindow)
  If *W = 0 Or *W\Magic <> #TICWINDOW_Magic Or *W\Ready = 0
    ProcedureReturn #False
  EndIf
  If *W\Window = 0
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure TicWindowProcessEvent(*W.TicWindow, Event.i,
                               *InOutPauseToggles.Long, *InOutQuit.Long)
  Protected gadget.i
  Protected effective.l

  If Event = #PB_Event_CloseWindow
    *InOutQuit\l = 1
    *W\ClosedByUser = 1
    ProcedureReturn #True
  EndIf
  If Event = #PB_Event_Gadget
    gadget = EventGadget()
    If gadget = *W\ButtonClose
      *InOutQuit\l = 1
      ProcedureReturn #True
    ElseIf gadget = *W\ButtonPause
      effective = 0
      If *W\Clock <> 0
        effective = GameClockEffectivePaused(*W\Clock)
      EndIf
      If effective = 0
        *InOutPauseToggles\l + 1
      EndIf
    ElseIf gadget = *W\ButtonResume
      effective = 0
      If *W\Clock <> 0
        effective = GameClockEffectivePaused(*W\Clock)
      EndIf
      If effective = 1
        *InOutPauseToggles\l + 1
      EndIf
    EndIf
  EndIf
  ProcedureReturn #True
EndProcedure

; GameLoop EventPumpProc implementation. Bounded drain of at most 64 events per
; pump; WaitMs>0 yields with WaitWindowEvent(WaitMs) (bounded GUI wait).
Procedure.i TicWindowEventPump(*W.TicWindow, WaitMs.l,
                              *OutPauseToggles.Long, *OutQuit.Long)
  Protected event.i
  Protected count.l = 0

  If *OutPauseToggles = 0 Or *OutQuit = 0
    TicWindowSetError("TicWindowEventPump: output pointer is null.")
    ProcedureReturn #False
  EndIf
  *OutPauseToggles\l = 0
  *OutQuit\l = 0
  If TicWindowIsValid(*W) = #False
    TicWindowSetError("TicWindowEventPump: diagnostic window is not ready.")
    ProcedureReturn #False
  EndIf
  If WaitMs < 0 Or WaitMs > 1000
    TicWindowSetError("TicWindowEventPump: wait timeout is outside 0..1000 ms.")
    ProcedureReturn #False
  EndIf
  If WaitMs > 0
    event = WaitWindowEvent(WaitMs)
  Else
    event = WindowEvent()
  EndIf
  While event <> 0 And count < #TICWINDOW_MaxEventsPerPump And *OutQuit\l = 0
    count + 1
    TicWindowProcessEvent(*W, event, *OutPauseToggles, *OutQuit)
    If *OutQuit\l <> 0 Or count >= #TICWINDOW_MaxEventsPerPump
      Break
    EndIf
    event = WindowEvent()
  Wend
  gTicWindow_LastError = ""
  ProcedureReturn #True
EndProcedure

; GameLoop ObserverProc implementation at presentation cadence only.
Procedure.i TicWindowObserver(*W.TicWindow, *Snapshot.GameLoopSnapshot)
  Protected pictureText.s

  If TicWindowIsValid(*W) = #False
    TicWindowSetError("TicWindowObserver: diagnostic window is not ready.")
    ProcedureReturn #False
  EndIf
  If *Snapshot = 0
    TicWindowSetError("TicWindowObserver: snapshot pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Snapshot\PictureUpdateValid <> 0
    pictureText = "valid, time=" + Str(*Snapshot\PictureUpdateTime)
  Else
    pictureText = "invalid (identity translation)"
  EndIf
  SetGadgetText(*W\Text1, "Outer tic: " + Str(*Snapshot\GameTic) +
                          "   Level time: " + Str(*Snapshot\LevelTime))
  If *Snapshot\Paused <> 0
    SetGadgetText(*W\Text2, "Paused: yes   Pending toggle: " + Str(*Snapshot\PausePendingParity))
  Else
    SetGadgetText(*W\Text2, "Paused: no   Pending toggle: " + Str(*Snapshot\PausePendingParity))
  EndIf
  SetGadgetText(*W\Text3, "Limit: " + Str(*Snapshot\TargetOuterTics) +
                          "   Dropped: " + Str(*Snapshot\DroppedTotal))
  SetGadgetText(*W\Text4, "Picture update: " + pictureText)
  SetGadgetText(*W\Text5, "Raw due: " + Str(*Snapshot\RawDueTotal) +
                          "   Executed: " + Str(*Snapshot\ExecutedTotal) +
                          "   Terminal unused: " + Str(*Snapshot\TerminalUnusedTotal))
  SetGadgetText(*W\Text6, "Pumps: " + Str(*Snapshot\PumpCount) +
                          "   Presentation updates: " + Str(*Snapshot\PresentationUpdates))
  *W\UpdateCount + 1
  *W\LastGameTic = *Snapshot\GameTic
  *W\LastStopReason = *Snapshot\StopReason
  gTicWindow_LastError = ""
  ProcedureReturn #True
EndProcedure

; Idempotent release of native window and gadgets.
Procedure.i TicWindowReset(*W.TicWindow)
  If *W = 0
    TicWindowSetError("TicWindowReset: window pointer is null.")
    ProcedureReturn #False
  EndIf
  If *W\Magic = 0
    FillMemory(*W, Int(SizeOf(TicWindow)), 0)
    *W\Magic = #TICWINDOW_Magic
    gTicWindow_LastError = ""
    ProcedureReturn #True
  EndIf
  If *W\Magic <> #TICWINDOW_Magic
    TicWindowSetError("TicWindowReset: window has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If *W\Window <> 0
    CloseWindow(*W\Window)
    *W\Window = 0
  EndIf
  FillMemory(*W, Int(SizeOf(TicWindow)), 0)
  *W\Magic = #TICWINDOW_Magic
  gTicWindow_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
