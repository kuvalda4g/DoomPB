; -----------------------------------------------------------------------------
; DoomPB - M5-01 optional owner IWAD replay (TLR01-TLR02)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Optional owner-only harness. Read-only IWAD use. No commercial pixels, tables
; or WAD payloads are written to Git. Without a path it prints NOT RUN,
; 0 cases/0 assertions and exits 0 (no automatic path probing). An explicitly
; supplied invalid path fails with exit 1.
;
; TLR01 independently parses raw TEXTURE1/TEXTURE2 and flat directory/namespace
; identities, resolves the literal 22 pinned animdef rows itself and compares
; all active/nonactive catalog entries against production PicAnimation snapshots
; obtained through the real GameLoop/GameClock/PicAnimBridge path.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "psprite_sweep_support.pbi"
XIncludeFile "../../src/Game/PicAnimBridge.pbi"
XIncludeFile "../../src/Game/GameLoop.pbi"

#IW_Max64 = 9223372036854775807
#IW_MaxCycles = 32

Global gCases.i = 0
Global gAssertions.i = 0
Global gFailures.i = 0
Global gScene.SweepScene

Global gRawCycleCount.l = 0
Global Dim gRawKind.l(#IW_MaxCycles)
Global Dim gRawOrder.l(#IW_MaxCycles)
Global Dim gRawBase.l(#IW_MaxCycles)
Global Dim gRawEnd.l(#IW_MaxCycles)
Global Dim gRawNum.l(#IW_MaxCycles)
Global Dim gRawSpeed.l(#IW_MaxCycles)

Global Dim gIWEventsTic.q(31)
Global Dim gIWEventsPause.l(31)
Global Dim gIWEventsApplied.l(31)
Global gIWEventsCount.l = 0

Structure IWFakeClock
  Mode.l
  Base.q
  StepSize.q
  Index.l
  Count.l
  FailIndex.l
EndStructure

Structure IWObserver
  Calls.l
EndStructure

Structure IWPump
  LoopPtr.i
  PumpCalls.l
  PauseOnFirst.l
  QuitAtCall.l
EndStructure

Procedure BeginCase(Id.s, Title.s)
  gCases + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure CheckRaw(Ok.i, Description.s)
  gAssertions + 1
  If Ok = 0
    gFailures + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Macro Check(Expr, Desc)
  CheckRaw(Bool(Expr), Desc)
EndMacro

; Literal copy of the pinned p_spec.c animdefs[] rows, independent of production
; PicAnimDefs.pbi. Rows 0..8 flats, 9..21 textures, speed 8.
Procedure.i IWRowIsTexture(Row.l)
  If Row < 0 Or Row > 21
    ProcedureReturn -1
  EndIf
  If Row <= 8
    ProcedureReturn 0
  EndIf
  ProcedureReturn 1
EndProcedure

Procedure.s IWRowStart(Row.l)
  Select Row
    Case 0 : ProcedureReturn "NUKAGE1"
    Case 1 : ProcedureReturn "FWATER1"
    Case 2 : ProcedureReturn "SWATER1"
    Case 3 : ProcedureReturn "LAVA1"
    Case 4 : ProcedureReturn "BLOOD1"
    Case 5 : ProcedureReturn "RROCK05"
    Case 6 : ProcedureReturn "SLIME01"
    Case 7 : ProcedureReturn "SLIME05"
    Case 8 : ProcedureReturn "SLIME09"
    Case 9 : ProcedureReturn "BLODGR1"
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

Procedure.s IWRowEnd(Row.l)
  Select Row
    Case 0 : ProcedureReturn "NUKAGE3"
    Case 1 : ProcedureReturn "FWATER4"
    Case 2 : ProcedureReturn "SWATER4"
    Case 3 : ProcedureReturn "LAVA4"
    Case 4 : ProcedureReturn "BLOOD3"
    Case 5 : ProcedureReturn "RROCK08"
    Case 6 : ProcedureReturn "SLIME04"
    Case 7 : ProcedureReturn "SLIME08"
    Case 8 : ProcedureReturn "SLIME12"
    Case 9 : ProcedureReturn "BLODGR4"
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

Procedure.l IWRowSpeed(Row.l)
  If Row < 0 Or Row > 21
    ProcedureReturn 0
  EndIf
  ProcedureReturn 8
EndProcedure

Procedure.l IWRefPic(Base.l, NumPics.l, Speed.l, LevelTime.l, Index.l)
  Protected t.q = LevelTime
  Protected s.q = Speed
  Protected n.q = NumPics
  Protected i.q = Index
  Protected st.q = t / s
  Protected r.q = (st + i) % n
  ProcedureReturn Base + r
EndProcedure

Procedure.i IWReadLump(Name.s, *OutSize.Long)
  Protected index.l = WADFindLump(Name)
  Protected size.l
  Protected *memory.Byte

  If index < 0
    ProcedureReturn 0
  EndIf
  size = WADLumpSize(index)
  If size <= 0
    ProcedureReturn 0
  EndIf
  *memory = AllocateMemory(size)
  If *memory = 0
    ProcedureReturn 0
  EndIf
  If WADReadLump(index, *memory, size) = #False
    FreeMemory(*memory)
    ProcedureReturn 0
  EndIf
  *OutSize\l = size
  ProcedureReturn *memory
EndProcedure

Procedure.i IWRawTextureFind(Name.s, *T1.Byte, T1Size.l, *T2.Byte, T2Size.l,
                             *Out.Long)
  Protected *lump.Byte
  Protected lumpSize.l
  Protected count.l
  Protected i.i
  Protected offset.l
  Protected b.i
  Protected matched.i
  Protected Dim query.a(7)
  Protected c.i
  Protected value.i
  Protected baseIndex.l = 0
  Protected which.l

  For i = 0 To Len(Name) - 1
    value = Asc(Mid(Name, i + 1, 1))
    If value >= 97 And value <= 122
      value = value - 32
    EndIf
    If i < 8
      query(i) = value
    EndIf
  Next
  For i = Len(Name) To 7
    query(i) = 0
  Next
  For which = 0 To 1
    If which = 0
      *lump = *T1
      lumpSize = T1Size
    Else
      *lump = *T2
      lumpSize = T2Size
    EndIf
    If *lump = 0 Or lumpSize < 4
      Continue
    EndIf
    count = PeekL(*lump)
    If count <= 0 Or count > 65536
      Continue
    EndIf
    For i = 0 To count - 1
      offset = PeekL(*lump + 4 + Int(i) * 4)
      If offset < 0 Or offset + 22 > lumpSize
        Continue
      EndIf
      matched = 1
      For b = 0 To 7
        c = PeekA(*lump + offset + b)
        If c <> query(b)
          matched = 0
          Break
        EndIf
      Next
      If matched
        *Out\l = baseIndex + Int(i)
        ProcedureReturn 1
      EndIf
    Next
    baseIndex + count
  Next
  ProcedureReturn 0
EndProcedure

Procedure.i IWRawFlatIndex(Name.s, *Out.Long)
  Protected absolute.l = WADFindLump(Name)
  Protected first.l
  Protected last.l

  If absolute < 0
    ProcedureReturn 0
  EndIf
  first = WADFindLump("F_START") + 1
  last = WADFindLump("F_END") - 1
  If first <= 0 Or last < first
    ProcedureReturn 0
  EndIf
  If absolute < first Or absolute > last
    ProcedureReturn 0
  EndIf
  *Out\l = absolute - first
  ProcedureReturn 1
EndProcedure

Procedure.i IWBuildRawCycles()
  Protected *t1.Byte = 0
  Protected *t2.Byte = 0
  Protected t1Size.l = 0
  Protected t2Size.l = 0
  Protected row.i
  Protected isTex.i
  Protected startName.s
  Protected endName.s
  Protected base.l = 0
  Protected endPic.l = 0
  Protected numPics.l = 0
  Protected speed.l = 0
  Protected skipped.l = 0
  Protected expectedCycles.l = 0
  Protected expectedTextures.l = 0
  Protected expectedFlats.l = 0
  Protected lcm.q = 1
  Protected period.q
  Protected gcdA.q
  Protected gcdB.q
  Protected tmp.q

  gRawCycleCount = 0
  *t1 = IWReadLump("TEXTURE1", @t1Size)
  *t2 = IWReadLump("TEXTURE2", @t2Size)
  If *t1 = 0 Or t1Size < 4
    If *t1 <> 0 : FreeMemory(*t1) : EndIf
    If *t2 <> 0 : FreeMemory(*t2) : EndIf
    ProcedureReturn #False
  EndIf
  For row = 0 To 21
    isTex = IWRowIsTexture(row)
    startName = IWRowStart(row)
    endName = IWRowEnd(row)
    speed = IWRowSpeed(row)
    If isTex = 1
      If IWRawTextureFind(startName, *t1, t1Size, *t2, t2Size, @base) = 0
        skipped + 1
        Continue
      EndIf
      If IWRawTextureFind(endName, *t1, t1Size, *t2, t2Size, @endPic) = 0
        gFailures + 1
        PrintN("  FAIL: active raw texture row " + Str(row) + " missing end " + endName)
        Continue
      EndIf
      expectedTextures + 1
    Else
      If WADFindLump(startName) < 0
        skipped + 1
        Continue
      EndIf
      If IWRawFlatIndex(startName, @base) = 0 Or IWRawFlatIndex(endName, @endPic) = 0
        gFailures + 1
        PrintN("  FAIL: active raw flat row " + Str(row) + " outside namespace")
        Continue
      EndIf
      expectedFlats + 1
    EndIf
    numPics = endPic - base + 1
    If numPics < 2 Or gRawCycleCount >= #IW_MaxCycles
      gFailures + 1
      PrintN("  FAIL: raw cycle row " + Str(row) + " invalid numPics=" + Str(numPics))
      Continue
    EndIf
    gRawKind(gRawCycleCount) = isTex
    gRawOrder(gRawCycleCount) = row
    gRawBase(gRawCycleCount) = base
    gRawEnd(gRawCycleCount) = endPic
    gRawNum(gRawCycleCount) = numPics
    gRawSpeed(gRawCycleCount) = speed
    gRawCycleCount + 1
    expectedCycles + 1
    period.q = Int(numPics) * Int(speed)
    gcdA.q = lcm.q
    gcdB.q = period.q
    While gcdB <> 0
      tmp.q = gcdA % gcdB
      gcdA = gcdB
      gcdB = tmp
    Wend
    lcm.q = (lcm.q / gcdA) * period.q
  Next
  If *t1 <> 0 : FreeMemory(*t1) : EndIf
  If *t2 <> 0 : FreeMemory(*t2) : EndIf
  PrintN("  ACTIVE cycles=" + Str(expectedCycles) + " texture=" + Str(expectedTextures) +
         " flat=" + Str(expectedFlats) + " skipped=" + Str(skipped) +
         " global_lcm=" + Str(lcm.q))
  Check(expectedCycles = 13 And expectedTextures = 9 And expectedFlats = 4 And
        skipped = 9 And lcm.q = 96,
        "independent raw audit resolved owner 13 cycles (9 texture/4 flat), LCM 96")
  Check(expectedCycles = gRawCycleCount And skipped + expectedCycles = 22,
        "raw cycle list partitions all 22 pinned rows")
  ProcedureReturn Bool(expectedCycles = gRawCycleCount And gRawCycleCount > 0)
EndProcedure

Procedure.i IWIsAnimated(IsTexture.l, Index.l)
  Protected c.i
  For c = 0 To gRawCycleCount - 1
    If gRawKind(c) = IsTexture And Index >= gRawBase(c) And
       Index <= gRawEnd(c)
      ProcedureReturn #True
    EndIf
  Next
  ProcedureReturn #False
EndProcedure

; Compares every active cycle member at Time against the independent raw row
; formula and every nonactive catalog entry against identity. Returns #True only
; when all entries match; publishes counts.
Procedure.i IWCheckMapping(*Frame.PicAnimFrame, Time.l,
                           *OutActive.Long, *OutIdentity.Long)
  Protected c.i
  Protected idx.i
  Protected expected.l
  Protected effective.l
  Protected activeCount.l = 0
  Protected identityCount.l = 0
  Protected mismatches.l = 0
  Protected texCount.l
  Protected flatCount.l

  If *Frame = 0 Or *Frame\Ready = 0
    ProcedureReturn #False
  EndIf
  For c = 0 To gRawCycleCount - 1
    For idx = gRawBase(c) To gRawEnd(c)
      expected = IWRefPic(gRawBase(c), gRawNum(c), gRawSpeed(c), Time, idx)
      If gRawKind(c) <> 0
        If PicAnimTextureIndex(*Frame, idx, @effective) = #False
          mismatches + 1
        ElseIf effective <> expected
          mismatches + 1
        EndIf
      Else
        If PicAnimFlatIndex(*Frame, idx, @effective) = #False
          mismatches + 1
        ElseIf effective <> expected
          mismatches + 1
        EndIf
      EndIf
      activeCount + 1
    Next
  Next
  texCount = TextureCatalogCount(@gScene\Textures)
  For idx = 0 To texCount - 1
    If IWIsAnimated(1, idx) = #False
      If PicAnimTextureIndex(*Frame, idx, @effective) = #False Or effective <> idx
        mismatches + 1
      Else
        identityCount + 1
      EndIf
    EndIf
  Next
  flatCount = FlatCatalogCount(@gScene\Flats)
  For idx = 0 To flatCount - 1
    If IWIsAnimated(0, idx) = #False
      If PicAnimFlatIndex(*Frame, idx, @effective) = #False Or effective <> idx
        mismatches + 1
      Else
        identityCount + 1
      EndIf
    EndIf
  Next
  *OutActive\l = activeCount
  *OutIdentity\l = identityCount
  ProcedureReturn Bool(mismatches = 0 And activeCount > 0 And identityCount > 0)
EndProcedure

Procedure IWPumpReset()
  Protected i.i
  gIWEventsCount = 0
  For i = 0 To 31
    gIWEventsTic(i) = 0
    gIWEventsPause(i) = 0
    gIWEventsApplied(i) = 0
  Next
EndProcedure

Procedure IWPumpAdd(Tic.q, PauseToggle.l)
  If gIWEventsCount < 32
    gIWEventsTic(gIWEventsCount) = Tic
    gIWEventsPause(gIWEventsCount) = PauseToggle
    gIWEventsApplied(gIWEventsCount) = 0
    gIWEventsCount + 1
  EndIf
EndProcedure

Procedure.i IWFakeClockRead(*Ctx.IWFakeClock, *Out.Quad)
  Protected value.q
  If *Ctx\Mode = 0
    If *Ctx\Index < 0 Or *Ctx\Index >= *Ctx\Count
      ProcedureReturn #False
    EndIf
    value = 0
  Else
    value = *Ctx\Base + Int(*Ctx\Index) * *Ctx\StepSize
  EndIf
  *Ctx\Index + 1
  *Out\q = value
  ProcedureReturn #True
EndProcedure

Procedure.i IWObserverCb(*Ctx.IWObserver, *Snap.GameLoopSnapshot)
  *Ctx\Calls + 1
  ProcedureReturn Bool(*Snap <> 0)
EndProcedure

Procedure.i IWPumpCb(*Ctx.IWPump, WaitMs.l, *OutPause.Long, *OutQuit.Long)
  Protected i.i
  Protected *L.GameLoop

  *OutPause\l = 0
  *OutQuit\l = 0
  *Ctx\PumpCalls + 1
  If *Ctx\QuitAtCall > 0 And *Ctx\PumpCalls = *Ctx\QuitAtCall
    *OutQuit\l = 1
    ProcedureReturn #True
  EndIf
  If *Ctx\PauseOnFirst <> 0 And *Ctx\PumpCalls = 1
    *OutPause\l = 1
  EndIf
  If gIWEventsCount > 0 And *Ctx\LoopPtr <> 0
    *L.GameLoop = *Ctx\LoopPtr
    For i = 0 To gIWEventsCount - 1
      If gIWEventsApplied(i) = 0 And *L\Clock\GameTic >= gIWEventsTic(i)
        If gIWEventsPause(i) <> 0
          *OutPause\l + 1
        EndIf
        gIWEventsApplied(i) = 1
      EndIf
    Next
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i IWRunLoop(Target.q, Frequency.q, Base.q, StepSize.q, UsePres.i,
                      EnablePump.i, PauseOnFirst.i, *Loop.GameLoop,
                      *FC.IWFakeClock, *Obs.IWObserver, *Pump.IWPump)
  Protected observerPtr.i = 0
  Protected pumpPtr.i = 0

  FillMemory(*FC, SizeOf(IWFakeClock), 0)
  *FC\Mode = 1
  *FC\Base = Base
  *FC\StepSize = StepSize
  *FC\FailIndex = -1
  FillMemory(*Obs, SizeOf(IWObserver), 0)
  FillMemory(*Pump, SizeOf(IWPump), 0)
  *Pump\PauseOnFirst = PauseOnFirst
  If UsePres <> 0
    observerPtr = @IWObserverCb()
  EndIf
  If EnablePump <> 0
    pumpPtr = @IWPumpCb()
  EndIf
  If GameLoopInit(*Loop, Target, Frequency, UsePres, #GAMELOOP_WaitNone,
                  @IWFakeClockRead(), *FC, observerPtr, *Obs,
                  pumpPtr, *Pump) = #False
    ProcedureReturn #False
  EndIf
  *Pump\LoopPtr = *Loop
  ProcedureReturn GameLoopRun(*Loop)
EndProcedure

Procedure.i IWCheckDisabledIdentity(*Frame.PicAnimFrame)
  Protected c.i
  Protected idx.i
  Protected effective.l
  Protected activeCount.l = 0
  Protected mismatches.l = 0

  If *Frame = 0 Or *Frame\Ready = 0 Or *Frame\Enabled <> 0
    ProcedureReturn #False
  EndIf
  For c = 0 To gRawCycleCount - 1
    For idx = gRawBase(c) To gRawEnd(c)
      If gRawKind(c) <> 0
        If PicAnimTextureIndex(*Frame, idx, @effective) = #False Or effective <> idx
          mismatches + 1
        EndIf
      Else
        If PicAnimFlatIndex(*Frame, idx, @effective) = #False Or effective <> idx
          mismatches + 1
        EndIf
      EndIf
      activeCount + 1
    Next
  Next
  ProcedureReturn Bool(mismatches = 0 And activeCount > 0)
EndProcedure

Procedure.i IWBuildFrameForClock(*Clock.GameClock, *Frame.PicAnimFrame)
  If PicAnimBridgeBuildFrame(*Clock, *Frame, @gScene\Textures, @gScene\Flats) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure Main()
  Protected Path.s
  Protected beforeSize.q
  Protected afterSize.q
  Protected beforeMd5.s
  Protected afterMd5.s
  Protected loop.GameLoop
  Protected loop2.GameLoop
  Protected fctx.IWFakeClock
  Protected obs.IWObserver
  Protected pump.IWPump
  Protected frame.PicAnimFrame
  Protected frame2.PicAnimFrame
  Protected config.PicAnimConfig
  Protected afterClock.GameClock
  Protected timeIndex.l
  Protected times.l
  Protected activeMatches.l = 0
  Protected identityMatches.l = 0
  Protected ok.i = 1
  Protected cycle.i
  Protected prodKind.l
  Protected prodOrder.l
  Protected prodBase.l
  Protected prodEnd.l
  Protected prodNum.l
  Protected prodSpeed.l
  Protected tableHash0.q = 0
  Protected tableHash96.q = 0
  Protected tableHashA.q = 0
  Protected tableHashB.q = 0
  Protected tableHashC.q = 0
  Protected eff.l
  Protected rawTotalBefore.q
  Protected admittedBefore.q
  Protected droppedBefore.q
  Protected lastCounterBefore.q
  Protected freshCounter.q
  Protected hashA.q = 0
  Protected hashB.q = 0

  OpenConsole()
  If CountProgramParameters() = 0
    PrintN("M5-01 tic owner replay NOT RUN: no owner IWAD path supplied.")
    PrintN("M5-01 tic owner replay: cases=0 assertions=0 failures=0")
    End 0
  EndIf
  Path = ProgramParameter(0)
  If FileSize(Path) <= 0
    PrintN("M5-01 tic owner replay failed: supplied path does not exist: " + Path)
    End 1
  EndIf
  beforeSize = FileSize(Path)
  beforeMd5 = SweepMd5(Path)
  If beforeMd5 = ""
    PrintN("M5-01 tic owner replay failed: cannot read/hash supplied IWAD.")
    End 1
  EndIf
  If SweepOpen(@gScene, Path) = #False
    PrintN("M5-01 tic owner replay open failed: " + WADLastError())
    End 1
  EndIf

  ; -------------------------------------------------------------------------
  ; TLR01: independent raw catalog audit and clock/animation bridge.
  ; -------------------------------------------------------------------------
  BeginCase("TLR01", "independent raw audit and bridge phase/pause/resume mapping")
  Check(IWBuildRawCycles() = 1, "independent raw cycles built")

  ; Production cycle metadata must match raw resolved rows.
  Check(PicAnimConfigInit(@config, #True, 0) = 1 And
        PicAnimFrameBuild(@frame, @config, @gScene\Textures, @gScene\Flats) = 1,
        "production t0 snapshot builds")
  Check(PicAnimCycleCount(@frame) = gRawCycleCount, "production cycle count matches raw")
  ok = 1
  For cycle = 0 To gRawCycleCount - 1
    If PicAnimCycleGet(@frame, cycle, @prodKind, @prodOrder, @prodBase, @prodEnd,
                       @prodNum, @prodSpeed) = #False Or
       prodKind <> gRawKind(cycle) Or prodOrder <> gRawOrder(cycle) Or
       prodBase <> gRawBase(cycle) Or prodEnd <> gRawEnd(cycle) Or
       prodNum <> gRawNum(cycle) Or prodSpeed <> gRawSpeed(cycle)
      ok = 0
    EndIf
  Next
  Check(ok = 1, "every production cycle matches independent raw row order/range/speed")
  Check(IWCheckMapping(@frame, 0, @activeMatches, @identityMatches) = 1,
        "t0 all active entries match raw formula; nonactive identity")
  Check(activeMatches > 0 And identityMatches > 0, "t0 mapping compared active and nonactive entries")
  PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash0)
  PicAnimFrameReset(@frame)

  ; Disabled identity differs from explicit t0 and allocates nothing.
  Check(PicAnimConfigInit(@config, #False, 0) = 1 And
        PicAnimFrameBuild(@frame, @config, 0, 0) = 1, "disabled identity builds")
  Check(PicAnimFrameIsValid(@frame) = 1 And frame\Enabled = 0, "disabled snapshot valid")
  Check(IWCheckDisabledIdentity(@frame) = 1, "disabled snapshot maps active members to identity")
  Check(PicAnimTextureIndex(@frame, gRawBase(0), @eff) = 1 And eff = gRawBase(0),
        "disabled t0 identity differs from explicit t0 cycle mapping")
  PicAnimFrameReset(@frame)

  ; Active boundary times directly through the real GameLoop/GameClock/bridge.
  ok = 1
  For timeIndex = 0 To 8
    Select timeIndex
      Case 0 : times = 0
      Case 1 : times = 7
      Case 2 : times = 8
      Case 3 : times = 15
      Case 4 : times = 16
      Case 5 : times = 23
      Case 6 : times = 24
      Case 7 : times = 95
      Default : times = 96
    EndSelect
    If IWRunLoop(times + 1, 35, 100000 + times * 10, 1, 0, 0, 0,
                 @loop, @fctx, @obs, @pump) = 0
      ok = 0
      Break
    EndIf
    If loop\Clock\PictureUpdateValid <> 1 Or loop\Clock\PictureUpdateTime <> times Or
       loop\Clock\LevelTime <> times + 1 Or loop\Clock\GameTic <> times + 1
      ok = 0
      Break
    EndIf
    If IWBuildFrameForClock(@loop\Clock, @frame) = 0
      ok = 0
      Break
    EndIf
    If IWCheckMapping(@frame, times, @activeMatches, @identityMatches) = 0
      ok = 0
      Break
    EndIf
    If times = 0
      PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash0)
    ElseIf times = 96
      PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHash96)
    EndIf
    PicAnimFrameReset(@frame)
    GameLoopReset(@loop)
  Next
  Check(ok = 1, "all boundary times 0/7/8/15/16/23/24/95/96 match all raw active entries")
  Check(tableHash0 = tableHash96, "96-tic global period reproduces the complete table hash")

  ; Paused before first tic -> disabled identity.
  Check(IWRunLoop(1, 35, 50000, 1, 0, 1, 1, @loop, @fctx, @obs, @pump) = 1,
        "paused-before-first owner loop completes")
  Check(loop\Clock\GameTic = 1 And loop\Clock\LevelTime = 0 And
        loop\Clock\Paused = 1 And loop\Clock\PictureUpdateValid = 0,
        "paused before first keeps owner picture invalid")
  Check(IWBuildFrameForClock(@loop\Clock, @frame) = 1 And frame\Enabled = 0,
        "paused-before-first bridge is disabled identity")
  Check(IWCheckDisabledIdentity(@frame) = 1, "paused-before-first active mappings identity")
  PicAnimFrameReset(@frame)
  GameLoopReset(@loop)

  ; Pause after active tic holds t8 table; resume advances without catch-up.
  IWPumpReset()
  IWPumpAdd(9, 1)
  Check(IWRunLoop(14, 35, 60000, 1, 0, 1, 0, @loop, @fctx, @obs, @pump) = 1,
        "pause-after-active owner loop completes")
  Check(loop\Clock\ActiveTics = 9 And loop\Clock\PausedTics = 5 And
        loop\Clock\LevelTime = 9 And loop\Clock\PictureUpdateTime = 8 And
        loop\Clock\Paused = 1, "pause holds owner picture at t8 across 5 outer tics")
  Check(IWBuildFrameForClock(@loop\Clock, @frame) = 1 And
        IWCheckMapping(@frame, 8, @activeMatches, @identityMatches) = 1,
        "paused owner snapshot matches raw t8 table")
  PicAnimFrameReset(@frame)
  GameLoopReset(@loop)

  IWPumpReset()
  IWPumpAdd(9, 1)
  IWPumpAdd(12, 1)
  Check(IWRunLoop(21, 35, 70000, 1, 0, 1, 0, @loop, @fctx, @obs, @pump) = 1,
        "resume owner loop completes")
  Check(loop\Clock\ActiveTics = 18 And loop\Clock\PausedTics = 3 And
        loop\Clock\LevelTime = 18 And loop\Clock\PictureUpdateTime = 17 And
        loop\Clock\Paused = 0, "resume progresses one active tic at a time")
  Check(IWBuildFrameForClock(@loop\Clock, @frame) = 1 And
        IWCheckMapping(@frame, 17, @activeMatches, @identityMatches) = 1,
        "resumed owner snapshot matches independent t17 mapping")
  PicAnimFrameReset(@frame)
  GameLoopReset(@loop)
  IWPumpReset()

  ; -------------------------------------------------------------------------
  ; TLR02: cadence invariance, reset/rebase identity, close/reopen, read-only.
  ; -------------------------------------------------------------------------
  BeginCase("TLR02", "two cadences, reset/rebase identity, reopen, read-only IWAD")
  IWPumpReset()
  IWPumpAdd(0, 1)
  IWPumpAdd(35, 1)
  Check(IWRunLoop(70, 36000000, 1000000000, 1200000, 1, 1, 0,
                  @loop, @fctx, @obs, @pump) = 1, "30Hz controlled owner cadence runs")
  Check(loop\Clock\GameTic = 70 And loop\Clock\ActiveTics = 35 And
        loop\Clock\PausedTics = 35 And loop\Clock\LevelTime = 35 And
        loop\Clock\PictureUpdateTime = 34, "30Hz controlled owner state exact")
  Check(IWBuildFrameForClock(@loop\Clock, @frame) = 1 And
        IWCheckMapping(@frame, 34, @activeMatches, @identityMatches) = 1,
        "30Hz owner snapshot matches raw t34 table")
  PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHashA)
  GameClockStateHash(@loop\Clock, @hashA)
  Check(obs\Calls > 0 And obs\Calls = loop\PresentationUpdates,
        "30Hz owner observer cadence observes presentation updates")
  PicAnimFrameReset(@frame)
  GameLoopReset(@loop)

  IWPumpReset()
  IWPumpAdd(0, 1)
  IWPumpAdd(35, 1)
  Check(IWRunLoop(70, 36000000, 1000000000, 250000, 1, 1, 0,
                  @loop, @fctx, @obs, @pump) = 1, "144Hz controlled owner cadence runs")
  Check(loop\Clock\GameTic = 70 And loop\Clock\ActiveTics = 35 And
        loop\Clock\PausedTics = 35 And loop\Clock\LevelTime = 35 And
        loop\Clock\PictureUpdateTime = 34, "144Hz controlled owner state exact")
  Check(IWBuildFrameForClock(@loop\Clock, @frame) = 1 And
        IWCheckMapping(@frame, 34, @activeMatches, @identityMatches) = 1,
        "144Hz owner snapshot matches raw t34 table")
  PicAnimGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHashB)
  GameClockStateHash(@loop\Clock, @hashB)
  Check(tableHashA = tableHashB And hashA = hashB,
        "different presentation cadences produce identical owner state/table")
  PicAnimFrameReset(@frame)

  ; Level reset + explicit scheduler rebase -> disabled identity, accounting kept.
  rawTotalBefore = loop\Logic\RawDueTotal
  admittedBefore = loop\Logic\AdmittedTotal
  droppedBefore = loop\Logic\DroppedTotal
  lastCounterBefore = loop\Logic\LastCounter
  afterClock = loop\Clock
  Check(GameClockLevelReset(@afterClock) = 1, "owner level reset succeeds")
  freshCounter = lastCounterBefore + 12345
  Check(TickSchedulerRebase(@loop\Logic, freshCounter) = 1, "explicit owner scheduler rebase succeeds")
  Check(loop\Logic\Phase = 0 And loop\Logic\LastCounter = freshCounter And
        loop\Logic\RebaseCount = 1, "rebase discards phase and adopts fresh sample")
  Check(loop\Logic\RawDueTotal = rawTotalBefore And
        loop\Logic\AdmittedTotal = admittedBefore And
        loop\Logic\DroppedTotal = droppedBefore, "rebase preserves session accounting")
  Check(IWBuildFrameForClock(@afterClock, @frame) = 1 And frame\Enabled = 0,
        "level reset owner bridge is disabled identity")
  Check(IWCheckDisabledIdentity(@frame) = 1, "level reset owner mappings identity")
  PicAnimFrameReset(@frame)
  GameLoopReset(@loop)
  IWPumpReset()

  ; Close/reopen same owner IWAD and repeat t34 mapping.
  SweepClose(@gScene)
  If SweepOpen(@gScene, Path) = #False
    Check(#False, "owner IWAD reopens read-only")
  Else
    Check(IWRunLoop(35, 35, 90000, 1, 0, 0, 0, @loop2, @fctx, @obs, @pump) = 1,
          "reopened owner loop completes for t34")
    Check(loop2\Clock\PictureUpdateTime = 34, "reopened owner reaches picture t34")
    Check(IWBuildFrameForClock(@loop2\Clock, @frame2) = 1 And
          IWCheckMapping(@frame2, 34, @activeMatches, @identityMatches) = 1,
          "reopened owner frame matches independent t34 mapping")
    PicAnimGetStats(@frame2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, @tableHashC)
    Check(tableHashC = tableHashA, "reopened owner table hash matches first run")
    PicAnimFrameReset(@frame2)
    GameLoopReset(@loop2)
  EndIf

  afterSize = FileSize(Path)
  afterMd5 = SweepMd5(Path)
  PrintN("  IWAD size=" + Str(beforeSize) + " md5=" + beforeMd5)
  Check(afterSize = beforeSize And afterMd5 = beforeMd5,
        "owner IWAD size/MD5 unchanged read-only")
  Check(afterSize = 12408292 And afterMd5 = "c4fe9fd920207691a9f493668e0a2083",
        "owner IWAD matches the known Ultimate Doom 1.9ud identification fixture")
  PrintN("  no map lump was loaded or mutated; static renderer CLI paths are covered by the full regression script")

  SweepClose(@gScene)
  PrintN("")
  PrintN("M5-01 tic owner replay: cases=" + Str(gCases) +
         " assertions=" + Str(gAssertions) + " failures=" + Str(gFailures))
  If gFailures <> 0 Or gCases <> 2
    End 1
  EndIf
  End 0
EndProcedure

Main()
