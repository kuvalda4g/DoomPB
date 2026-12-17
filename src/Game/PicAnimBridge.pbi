; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M5-01 bridge from the clock-only GameClock picture handoff to the accepted
; M4-06 PicAnimation API. This helper performs no allocation and does not build
; snapshots inside GameClockStep; callers invoke PicAnimFrameBuild only when a
; runtime material snapshot is actually needed (tests in M5-01).
;
; A fresh diagnostic level has PictureUpdateValid=0 and therefore maps to the
; disabled identity configuration. The first active tic sets valid=1/time=0
; (pre-increment leveltime), matching P_UpdateSpecials before leveltime++.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PICANIMBRIDGE_PBI, #PB_Constant) = 0

#DOOMPB_PICANIMBRIDGE_PBI = 1

XIncludeFile "GameClock.pbi"
XIncludeFile "../Graphics/PicAnimation.pbi"

Procedure.i PicAnimBridgeConfigFromClock(*Clock.GameClock, *OutConfig.PicAnimConfig)
  If *OutConfig = 0
    PicAnimSetError("PicAnimBridgeConfigFromClock: config pointer is null.")
    ProcedureReturn #False
  EndIf
  If GameClockIsValid(*Clock) = #False
    PicAnimSetError("PicAnimBridgeConfigFromClock: game clock state is invalid.")
    ProcedureReturn #False
  EndIf
  If *Clock\PictureUpdateValid = 0
    ProcedureReturn PicAnimConfigInit(*OutConfig, #False, 0)
  EndIf
  ProcedureReturn PicAnimConfigInit(*OutConfig, #True, *Clock\PictureUpdateTime)
EndProcedure

; Builds the M4 translation snapshot for the current clock state. Disabled
; (not-yet-updated) states call PicAnimFrameBuild with null catalogs so they
; remain allocation-free identity snapshots. Returns #False on config/build
; failure and leaves the caller's frame reset/empty by PicAnimFrameBuild.
Procedure.i PicAnimBridgeBuildFrame(*Clock.GameClock, *OutFrame.PicAnimFrame,
                                   *Textures.TextureCatalog, *Flats.FlatCatalog)
  Protected config.PicAnimConfig

  If *OutFrame = 0
    PicAnimSetError("PicAnimBridgeBuildFrame: frame pointer is null.")
    ProcedureReturn #False
  EndIf
  If PicAnimBridgeConfigFromClock(*Clock, @config) = #False
    ProcedureReturn #False
  EndIf
  If config\Enabled = #False
    ProcedureReturn PicAnimFrameBuild(*OutFrame, @config, 0, 0)
  EndIf
  If *Textures = 0 Or *Flats = 0
    PicAnimSetError("PicAnimBridgeBuildFrame: enabled snapshot requires valid texture and flat catalogs.")
    ProcedureReturn #False
  EndIf
  ProcedureReturn PicAnimFrameBuild(*OutFrame, @config, *Textures, *Flats)
EndProcedure

CompilerEndIf
