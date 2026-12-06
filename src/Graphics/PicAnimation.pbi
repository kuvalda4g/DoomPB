; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Deterministic static picture animation (the global texture/flat translation
; part of the original P_InitPicAnims and P_UpdateSpecials).
;
; Original semantics (linuxdoom-1.10, commit a77dfb96cb91780ca334d0d4cfd86957558007e0):
;
;   p_spec.c:animdefs[]     -> PicAnimDefs.pbi (22 ordered rows, MAXANIMS 32)
;   P_InitPicAnims          -> PicAnimFrameBuild()
;   P_UpdateSpecials        -> PicAnimFrameBuild() applies, for every active
;                              cycle and every catalog index i in
;                              [basepic, basepic+numpics):
;
;       pic = basepic + ((leveltime/speed + i) % numpics)
;
;   The modulo input uses the absolute catalog index i, not i-basepic. This is
;   intentionally not an identity phase at explicit time zero: at basepic=5,
;   numpics=3, speed=8, t=0 maps 5->7, 6->5, 7->6. "Identity" is a separate
;   disabled/not-yet-updated state.
;
;   The source uses texturetranslation[]/flattranslation[] and leaves every
;   nonanimated catalog index at its own value. DoomPB builds a fresh immutable
;   per-frame snapshot with identity for all entries before applying cycles in
;   source order; later cycles overwrite earlier ones (last write wins, no chain
;   translation, no recursion, no global re-sorting).
;
; Bounded safety adaptations (documented in docs/PORTING_NOTES.md):
;   - leveltime is an explicit nonnegative tic value 0..2147483647; no clock,
;     no accumulation and no previous-phase state. step+i is computed in 64-bit
;     and the modulo is nonnegative, so no signed overflow occurs.
;   - A texture cycle that would contain catalog index 0 is rejected, because
;     the accepted port maps numeric texture 0 to the NoTexture quirk; allowing
;     a cycle to introduce/remove a wall tier would change geometry semantics.
;     Flat index 0 is a valid flat and is not treated as absence.
;   - Flat endpoints use the vanilla global W_CheckNumForName order (last match
;     in the whole directory) and then must fall inside the current F_START/
;     F_END namespace with the exact catalog absolute index and a 4096-byte
;     payload. A global match outside the namespace is a checked failure, never
;     silently rebased to an earlier local duplicate.
;   - Present-but-malformed active cycles are deterministic build failures
;     before any translation table is published.
;
; Ownership:
;   - PicAnimConfig and PicAnimFrame are caller-owned, zero-initialized once.
;   - A ready frame owns its translation arrays and cycle records; Reset frees
;     them, is idempotent and a failed build leaves the frame empty.
;   - Disabled/absent config allocates nothing and does not scan animdefs.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_PICANIMATION_PBI, #PB_Constant) = 0

#DOOMPB_PICANIMATION_PBI = 1

XIncludeFile "PicAnimDefs.pbi"
XIncludeFile "Flat.pbi"
XIncludeFile "TextureDefs.pbi"
XIncludeFile "../WAD/WAD.pbi"

#PICANIM_ConfigMagic       = $50494331
#PICANIM_FrameMagic        = $50494631
#PICANIM_MaxAnims          = 32
#PICANIM_MaxLevelTime      = 2147483647
#PICANIM_MaxTableBytes     = 16777216
#PICANIM_FlatByteSize      = 4096
#PICANIM_FNV_Offset        = -3750763034362895579
#PICANIM_FNV_Prime         = 1099511628211

Structure PicAnimConfig
  Magic.l
  Ready.l
  Enabled.l
  LevelTime.l
EndStructure

Structure PicAnimCycle
  IsTexture.l
  Order.l
  BasePic.l
  EndPic.l
  NumPics.l
  Speed.l
EndStructure

Structure PicAnimFrame
  Magic.l
  Ready.l
  Enabled.l
  LevelTime.l
  TextureCount.l
  FlatCount.l
  *TextureTranslation.Long
  *FlatTranslation.Long
  CycleCount.l
  CycleCapacity.l
  *Cycles.PicAnimCycle
  TextureCycles.l
  FlatCycles.l
  SkippedRows.l
  OverlapEntries.l
  TextureMapped.l
  TextureChanged.l
  FlatMapped.l
  FlatChanged.l
  Allocations.l
  TableBytes.q
  PeakBytes.q
  TableHash.q
EndStructure

Global gPicAnim_LastError.s = ""

Procedure PicAnimSetError(Message.s)
  gPicAnim_LastError = Message
EndProcedure

Procedure.s PicAnimLastError()
  ProcedureReturn gPicAnim_LastError
EndProcedure

; ---------------------------------------------------------------------------
; Config
; ---------------------------------------------------------------------------

; Enabled must be explicit 0/1. LevelTime is always range-checked (nonnegative
; signed 32-bit tic value), even when animation is disabled, so a malformed
; argument cannot be silently accepted.
Procedure.i PicAnimConfigInit(*Config.PicAnimConfig, Enabled.i, LevelTime.l)
  If *Config = 0
    PicAnimSetError("Picture animation config pointer is null.")
    ProcedureReturn #False
  EndIf
  If Enabled <> #False And Enabled <> #True
    PicAnimSetError("Picture animation Enabled must be 0 or 1: " + Str(Enabled) + ".")
    ProcedureReturn #False
  EndIf
  If LevelTime < 0 Or LevelTime > #PICANIM_MaxLevelTime
    PicAnimSetError("Picture animation leveltime is outside 0..2147483647: " + Str(LevelTime) + ".")
    ProcedureReturn #False
  EndIf
  FillMemory(*Config, Int(SizeOf(PicAnimConfig)), 0)
  *Config\Magic = #PICANIM_ConfigMagic
  *Config\Ready = 1
  *Config\Enabled = Enabled
  *Config\LevelTime = LevelTime
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PicAnimConfigIsValid(*Config.PicAnimConfig)
  ProcedureReturn Bool(*Config <> 0 And *Config\Magic = #PICANIM_ConfigMagic And
                        *Config\Ready <> 0)
EndProcedure

Procedure.i PicAnimConfigReset(*Config.PicAnimConfig)
  If *Config = 0
    PicAnimSetError("Picture animation config pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Config\Magic <> 0 And *Config\Magic <> #PICANIM_ConfigMagic
    PicAnimSetError("Picture animation config has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Config, Int(SizeOf(PicAnimConfig)), 0)
  *Config\Magic = #PICANIM_ConfigMagic
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Checked cycle range helper (also exercised directly by the unit suite)
; ---------------------------------------------------------------------------

; Validates one resolved cycle domain without touching any resource. Returns
; #True and NumPics when the range, speed and texture-zero policy are safe.
; The caller still has to validate every included resource payload.
Procedure.i PicAnimCycleRangeChecked(BasePic.l, EndPic.l, Speed.l,
                                     CatalogCount.l, IsTexture.i,
                                     *NumPics.Long)
  Protected numPics.q

  If *NumPics = 0
    PicAnimSetError("PicAnimCycleRangeChecked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If IsTexture <> #False And IsTexture <> #True
    PicAnimSetError("Picture animation cycle kind must be 0 or 1.")
    ProcedureReturn #False
  EndIf
  If Speed <= 0
    PicAnimSetError("Picture animation cycle speed must be positive: " + Str(Speed) + ".")
    ProcedureReturn #False
  EndIf
  If CatalogCount < 0 Or CatalogCount > #TEXTURE_MaxCount
    PicAnimSetError("Picture animation catalog count is outside the checked domain: " + Str(CatalogCount) + ".")
    ProcedureReturn #False
  EndIf
  If BasePic < 0 Or BasePic >= CatalogCount
    PicAnimSetError("Picture animation cycle base is outside the catalog: " + Str(BasePic) + ".")
    ProcedureReturn #False
  EndIf
  If EndPic < 0 Or EndPic >= CatalogCount
    PicAnimSetError("Picture animation cycle end is outside the catalog: " + Str(EndPic) + ".")
    ProcedureReturn #False
  EndIf
  numPics.q = Int(EndPic) - Int(BasePic) + 1
  If numPics < 2
    PicAnimSetError("Picture animation cycle has fewer than two pictures: base " +
                    Str(BasePic) + " end " + Str(EndPic) + ".")
    ProcedureReturn #False
  EndIf
  If Int(BasePic) + numPics.q > Int(CatalogCount)
    PicAnimSetError("Picture animation cycle exceeds the catalog end.")
    ProcedureReturn #False
  EndIf
  If IsTexture <> 0 And BasePic <= 0 And Int(BasePic) + numPics.q > 0
    PicAnimSetError("Animated texture cycle contains catalog index 0 (NoTexture).")
    ProcedureReturn #False
  EndIf
  *NumPics\l = Int(numPics)
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Frame ownership
; ---------------------------------------------------------------------------

Procedure.i PicAnimFrameIsValid(*Frame.PicAnimFrame)
  ProcedureReturn Bool(*Frame <> 0 And *Frame\Magic = #PICANIM_FrameMagic And
                        *Frame\Ready <> 0)
EndProcedure

Procedure.i PicAnimFrameReset(*Frame.PicAnimFrame)
  If *Frame = 0
    PicAnimSetError("Picture animation frame pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Frame\Magic = #PICANIM_FrameMagic
    If *Frame\TextureTranslation <> 0
      FreeMemory(*Frame\TextureTranslation)
    EndIf
    If *Frame\FlatTranslation <> 0
      FreeMemory(*Frame\FlatTranslation)
    EndIf
    If *Frame\Cycles <> 0
      FreeMemory(*Frame\Cycles)
    EndIf
  ElseIf *Frame\Magic <> 0
    PicAnimSetError("Picture animation frame has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Frame\TextureTranslation <> 0 Or *Frame\FlatTranslation <> 0 Or *Frame\Cycles <> 0
    PicAnimSetError("Picture animation frame has unexplained pointers without a Magic value.")
    ProcedureReturn #False
  EndIf

  FillMemory(*Frame, Int(SizeOf(PicAnimFrame)), 0)
  *Frame\Magic = #PICANIM_FrameMagic
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Endpoint resolution
; ---------------------------------------------------------------------------

; Vanilla R_CheckTextureNumForName: first catalog match, -1 when absent.
; Present definitions with unsafe dimensions are caught later by the checked
; properties read, so a present-but-malformed start is not a skip.
Procedure.i PicAnimResolveTextureEndpoint(*Textures.TextureCatalog, Name.s,
                                          *Index.Long)
  Protected resolved.i

  resolved = TextureCatalogFindName(*Textures, Name)
  If resolved < 0
    PicAnimSetError("Texture is not present in the catalog: " + Name)
    ProcedureReturn #False
  EndIf
  *Index\l = resolved
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; Vanilla R_FlatNumForName uses the global last-match WAD lookup and subtracts
; firstflat. DoomPB reproduces that, then insists the absolute directory index
; equals the catalog entry and the payload is exactly 4096 bytes.
Procedure.i PicAnimResolveFlatEndpoint(*Flats.FlatCatalog, Name.s,
                                       *Index.Long)
  Protected absoluteIndex.l
  Protected relativeIndex.q
  Protected catalogWadIndex.l = 0
  Protected catalogSize.l = 0

  If *Flats = 0 Or *Flats\Magic <> #FLAT_CatalogMagic
    PicAnimSetError("Picture animation flat catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  absoluteIndex = WADFindLump(Name)
  If absoluteIndex < 0
    PicAnimSetError("Flat is not present in the WAD directory: " + Name)
    ProcedureReturn #False
  EndIf
  relativeIndex.q = Int(absoluteIndex) - Int(*Flats\FirstLump)
  If relativeIndex.q < 0 Or relativeIndex.q >= Int(*Flats\Count)
    PicAnimSetError("Flat " + Name + " resolves outside the F_START/F_END namespace: absolute " +
                    Str(absoluteIndex) + ", firstflat " + Str(*Flats\FirstLump) +
                    ", count " + Str(*Flats\Count) + ".")
    ProcedureReturn #False
  EndIf
  If FlatCatalogGetEntry(*Flats, Int(relativeIndex.q), @catalogWadIndex, @catalogSize) = #False
    PicAnimSetError("Cannot read flat catalog entry for " + Name + ": " + FlatLastError())
    ProcedureReturn #False
  EndIf
  If catalogWadIndex <> absoluteIndex
    PicAnimSetError("Flat " + Name + " catalog entry absolute index disagrees with the global lookup.")
    ProcedureReturn #False
  EndIf
  If catalogSize <> #PICANIM_FlatByteSize
    PicAnimSetError("Flat " + Name + " is not a 4096-byte flat payload: size " +
                    Str(catalogSize) + ".")
    ProcedureReturn #False
  EndIf
  *Index\l = Int(relativeIndex.q)
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Build
; ---------------------------------------------------------------------------

; Continues FNV-1a64 over little-endian 32-bit values; the caller chains the
; texture table into the flat table so the published hash depends on both.
Procedure.q PicAnimHashTable(*Values.Long, Count.l, Seed.q)
  Protected hash.q = Seed
  Protected i.i
  Protected value.l
  Protected byteIndex.i
  Protected byteValue.i

  If *Values = 0 Or Count <= 0
    ProcedureReturn hash
  EndIf
  For i = 0 To Count - 1
    value = PeekL(*Values + Int(i) * 4)
    For byteIndex = 0 To 3
      byteValue = (value >> (byteIndex * 8)) & $FF
      hash = hash ! byteValue
      hash = hash * #PICANIM_FNV_Prime
    Next
  Next
  ProcedureReturn hash
EndProcedure

; Builds one immutable per-frame translation snapshot.
;
; *Config may be null or disabled: no catalog scan, no animdef scan, no
; allocation; getters then return identity and Enabled stays 0.
Procedure.i PicAnimFrameBuild(*Frame.PicAnimFrame, *Config.PicAnimConfig,
                              *Textures.TextureCatalog, *Flats.FlatCatalog)
  Protected enabled.i = #False
  Protected levelTime.l = 0
  Protected textureCount.l = 0
  Protected flatCount.l = 0
  Protected textureBytes.q = 0
  Protected flatBytes.q = 0
  Protected cyclesBytes.q = 0
  Protected totalBytes.q = 0
  Protected textureMemory.i = 0
  Protected flatMemory.i = 0
  Protected cycleMemory.i = 0
  Protected i.i
  Protected row.l
  Protected isTexture.i
  Protected startName.s
  Protected endName.s
  Protected basePic.l = 0
  Protected endPic.l = 0
  Protected speed.l = 0
  Protected numPics.l = 0
  Protected cycleCount.l = 0
  Protected textureCycles.l = 0
  Protected flatCycles.l = 0
  Protected skipped.l = 0
  Protected overlapEntries.q = 0
  Protected overlapCount.q = 0
  Protected textureMapped.q = 0
  Protected textureChanged.q = 0
  Protected flatMapped.q = 0
  Protected flatChanged.q = 0
  Protected allocations.l = 0
  Protected ticksStep.q = 0
  Protected timeQ.q = 0
  Protected speedQ.q = 0
  Protected picQ.q = 0
  Protected numQ.q = 0
  Protected pic.q = 0
  Protected *translation.Long
  Protected *cycle.PicAnimCycle
  Protected *previousCycle.PicAnimCycle
  Protected overlapLow.l = 0
  Protected overlapHigh.l = 0
  Protected width.l = 0
  Protected height.l = 0
  Protected patchCount.l = 0
  Protected wadIndex.l = 0
  Protected lumpSize.l = 0
  Protected failureText.s = ""
  Protected hash.q = #PICANIM_FNV_Offset

  PicAnimSetError("")
  If *Frame = 0
    PicAnimSetError("PicAnimFrameBuild: frame pointer is null.")
    ProcedureReturn #False
  EndIf
  If PicAnimFrameReset(*Frame) = #False
    ProcedureReturn #False
  EndIf

  If PicAnimConfigIsValid(*Config) = #False
    If *Config <> 0
      PicAnimSetError("PicAnimFrameBuild: supplied config is not ready.")
      PicAnimFrameReset(*Frame)
      ProcedureReturn #False
    EndIf
  Else
    enabled = *Config\Enabled
    levelTime = *Config\LevelTime
  EndIf

  *Frame\Enabled = Bool(enabled)
  *Frame\LevelTime = levelTime

  If enabled = #False
    ; Disabled identity: deliberately no catalogs, tables, scans or allocations.
    *Frame\Ready = 1
    gPicAnim_LastError = ""
    ProcedureReturn #True
  EndIf

  If *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    failureText = "PicAnimFrameBuild: texture catalog is not initialized."
    Goto PicAnimBuildFailure
  EndIf
  If *Flats = 0 Or *Flats\Magic <> #FLAT_CatalogMagic
    failureText = "PicAnimFrameBuild: flat catalog is not initialized."
    Goto PicAnimBuildFailure
  EndIf
  If WADIsOpen() = #False
    failureText = "PicAnimFrameBuild: the current WAD must be open to resolve animation endpoints."
    Goto PicAnimBuildFailure
  EndIf
  textureCount = TextureCatalogCount(*Textures)
  flatCount = FlatCatalogCount(*Flats)
  If textureCount < 0 Or textureCount > #TEXTURE_MaxCount Or
     flatCount < 0 Or flatCount > #FLAT_MaxCount
    failureText = "PicAnimFrameBuild: catalog counts are outside the checked domain."
    Goto PicAnimBuildFailure
  EndIf

  textureBytes.q = Int(textureCount) * 4
  flatBytes.q = Int(flatCount) * 4
  cyclesBytes.q = Int(#PICANIM_MaxAnims) * Int(SizeOf(PicAnimCycle))
  totalBytes.q = textureBytes.q + flatBytes.q + cyclesBytes.q
  If totalBytes.q < 0 Or totalBytes.q > #PICANIM_MaxTableBytes
    failureText = "PicAnimFrameBuild: animation table bytes " + Str(totalBytes.q) +
                  " exceed the checked budget " + Str(#PICANIM_MaxTableBytes) + "."
    Goto PicAnimBuildFailure
  EndIf

  If textureCount > 0
    textureMemory = AllocateMemory(textureBytes.q)
    If textureMemory = 0
      failureText = "PicAnimFrameBuild: out of memory for the texture translation table."
      Goto PicAnimBuildFailure
    EndIf
    For i = 0 To textureCount - 1
      PokeL(textureMemory + Int(i) * 4, Int(i))
    Next
    allocations + 1
  EndIf
  If flatCount > 0
    flatMemory = AllocateMemory(flatBytes.q)
    If flatMemory = 0
      failureText = "PicAnimFrameBuild: out of memory for the flat translation table."
      Goto PicAnimBuildFailure
    EndIf
    For i = 0 To flatCount - 1
      PokeL(flatMemory + Int(i) * 4, Int(i))
    Next
    allocations + 1
  EndIf
  cycleMemory = AllocateMemory(cyclesBytes.q)
  If cycleMemory = 0
    failureText = "PicAnimFrameBuild: out of memory for the animation cycle records."
    Goto PicAnimBuildFailure
  EndIf
  FillMemory(cycleMemory, Int(cyclesBytes.q), 0)
  allocations + 1

  *Frame\TextureTranslation = textureMemory
  *Frame\FlatTranslation = flatMemory
  *Frame\Cycles = cycleMemory
  *Frame\CycleCapacity = #PICANIM_MaxAnims
  *Frame\TextureCount = textureCount
  *Frame\FlatCount = flatCount

  ; P_InitPicAnims: source order, skip only when the START name is absent.
  For row = 0 To PicAnimDefCount() - 1
    isTexture = PicAnimDefIsTexture(row)
    If isTexture < 0
      failureText = "PicAnimFrameBuild: source animdef row index is invalid."
      Goto PicAnimBuildFailure
    EndIf
    startName = PicAnimDefStartName(row)
    endName = PicAnimDefEndName(row)
    speed = PicAnimDefSpeed(row)
    If startName = "" Or endName = "" Or speed <= 0
      failureText = "PicAnimFrameBuild: source animdef row " + Str(row) + " is malformed."
      Goto PicAnimBuildFailure
    EndIf

    If isTexture <> 0
      If TextureCatalogFindName(*Textures, startName) < 0
        skipped + 1
        Continue
      EndIf
      If PicAnimResolveTextureEndpoint(*Textures, startName, @basePic) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " start resolution failed: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
      If PicAnimResolveTextureEndpoint(*Textures, endName, @endPic) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " present start has a missing end: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
    Else
      ; The original flat branch tests W_CheckNumForName for the start name.
      If WADFindLump(startName) < 0
        skipped + 1
        Continue
      EndIf
      If PicAnimResolveFlatEndpoint(*Flats, startName, @basePic) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " start resolution failed: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
      If PicAnimResolveFlatEndpoint(*Flats, endName, @endPic) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " present start has a missing end: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
    EndIf

    If cycleCount >= #PICANIM_MaxAnims
      failureText = "PicAnimFrameBuild: active cycle count exceeds MAXANIMS 32."
      Goto PicAnimBuildFailure
    EndIf
    If isTexture <> 0
      If PicAnimCycleRangeChecked(basePic, endPic, speed, textureCount, #True, @numPics) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " texture cycle is invalid: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
    Else
      If PicAnimCycleRangeChecked(basePic, endPic, speed, flatCount, #False, @numPics) = #False
        failureText = "PicAnimFrameBuild: row " + Str(row) + " flat cycle is invalid: " + PicAnimLastError()
        Goto PicAnimBuildFailure
      EndIf
    EndIf

    ; Validate every included resource without decoding images.
    For i = basePic To basePic + numPics - 1
      If isTexture <> 0
        If TextureCatalogGetProperties(*Textures, Int(i), @width, @height,
                                       0, 0, @patchCount, 0) = #False
          failureText = "PicAnimFrameBuild: texture cycle row " + Str(row) +
                        " frame " + Str(i) + " is malformed: " + TextureDefsLastError()
          Goto PicAnimBuildFailure
        EndIf
        If width <= 0 Or height <= 0 Or width > #TEXTURE_MaxDimension Or
           height > #TEXTURE_MaxDimension
          failureText = "PicAnimFrameBuild: texture cycle row " + Str(row) +
                        " frame " + Str(i) + " has invalid dimensions."
          Goto PicAnimBuildFailure
        EndIf
      Else
        If FlatCatalogGetEntry(*Flats, Int(i), @wadIndex, @lumpSize) = #False
          failureText = "PicAnimFrameBuild: flat cycle row " + Str(row) +
                        " frame " + Str(i) + " catalog entry failed: " + FlatLastError()
          Goto PicAnimBuildFailure
        EndIf
        If lumpSize <> #PICANIM_FlatByteSize
          failureText = "PicAnimFrameBuild: flat cycle row " + Str(row) +
                        " frame " + Str(i) + " has wrong size " + Str(lumpSize) + "."
          Goto PicAnimBuildFailure
        EndIf
      EndIf
    Next

    ; Ordered overlap accounting: count already-covered entries, then append the
    ; cycle. Application below writes in source order, so the last cycle wins.
    *cycle = cycleMemory + Int(cycleCount) * SizeOf(PicAnimCycle)
    For i = 0 To cycleCount - 1
      *previousCycle = cycleMemory + Int(i) * SizeOf(PicAnimCycle)
      If *previousCycle\IsTexture <> isTexture
        Continue
      EndIf
      overlapLow = basePic
      If *previousCycle\BasePic > overlapLow
        overlapLow = *previousCycle\BasePic
      EndIf
      overlapHigh = basePic + numPics - 1
      If *previousCycle\BasePic + *previousCycle\NumPics - 1 < overlapHigh
        overlapHigh = *previousCycle\BasePic + *previousCycle\NumPics - 1
      EndIf
      If overlapLow <= overlapHigh
        overlapEntries + Int(overlapHigh) - Int(overlapLow) + 1
        overlapCount + 1
      EndIf
    Next

    *cycle\IsTexture = isTexture
    *cycle\Order = row
    *cycle\BasePic = basePic
    *cycle\EndPic = endPic
    *cycle\NumPics = numPics
    *cycle\Speed = speed
    cycleCount + 1
    If isTexture <> 0
      textureCycles + 1
      textureMapped + Int(numPics)
    Else
      flatCycles + 1
      flatMapped + Int(numPics)
    EndIf
  Next

  ; P_UpdateSpecials for the explicit update time, in source order.
  For i = 0 To cycleCount - 1
    *cycle = cycleMemory + Int(i) * SizeOf(PicAnimCycle)
    If *cycle\IsTexture <> 0
      *translation = textureMemory
    Else
      *translation = flatMemory
    EndIf
    speedQ.q = *cycle\Speed
    numQ.q = *cycle\NumPics
    timeQ.q = levelTime
    ticksStep.q = timeQ.q / speedQ.q
    For row = *cycle\BasePic To *cycle\BasePic + *cycle\NumPics - 1
      picQ.q = (ticksStep.q + Int(row)) % numQ.q
      pic.q = *cycle\BasePic + picQ.q
      PokeL(*translation + Int(row) * 4, Int(pic.q))
    Next
  Next

  For i = 0 To textureCount - 1
    If PeekL(textureMemory + Int(i) * 4) <> i
      textureChanged + 1
    EndIf
  Next
  For i = 0 To flatCount - 1
    If PeekL(flatMemory + Int(i) * 4) <> i
      flatChanged + 1
    EndIf
  Next

  hash = PicAnimHashTable(textureMemory, textureCount, #PICANIM_FNV_Offset)
  hash = PicAnimHashTable(flatMemory, flatCount, hash)

  *Frame\CycleCount = cycleCount
  *Frame\TextureCycles = textureCycles
  *Frame\FlatCycles = flatCycles
  *Frame\SkippedRows = skipped
  *Frame\OverlapEntries = Int(overlapEntries)
  *Frame\TextureMapped = Int(textureMapped)
  *Frame\TextureChanged = Int(textureChanged)
  *Frame\FlatMapped = Int(flatMapped)
  *Frame\FlatChanged = Int(flatChanged)
  *Frame\Allocations = allocations
  *Frame\TableBytes = textureBytes.q + flatBytes.q + cyclesBytes.q
  *Frame\PeakBytes = *Frame\TableBytes
  *Frame\TableHash = hash
  *Frame\Ready = 1
  gPicAnim_LastError = ""
  ProcedureReturn #True

  PicAnimBuildFailure:
  If failureText = ""
    failureText = PicAnimLastError()
  EndIf
  If *Frame\Magic = #PICANIM_FrameMagic
    ; Reset releases the arrays already published on the half-built frame.
    PicAnimFrameReset(*Frame)
  EndIf
  PicAnimSetError(failureText)
  ProcedureReturn #False
EndProcedure

; ---------------------------------------------------------------------------
; Lookups and read-only accessors
; ---------------------------------------------------------------------------

; Maps one raw catalog texture index to the frozen effective index.
Procedure.i PicAnimTextureIndex(*Frame.PicAnimFrame, RawIndex.l, *Effective.Long)
  If *Effective = 0
    PicAnimSetError("PicAnimTextureIndex: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Frame = 0 Or *Frame\Magic <> #PICANIM_FrameMagic Or *Frame\Ready = 0
    PicAnimSetError("Picture animation frame is not ready.")
    ProcedureReturn #False
  EndIf
  If RawIndex < 0
    PicAnimSetError("Picture animation texture index is negative: " + Str(RawIndex) + ".")
    ProcedureReturn #False
  EndIf
  If *Frame\Enabled = 0
    *Effective\l = RawIndex
    gPicAnim_LastError = ""
    ProcedureReturn #True
  EndIf
  If RawIndex >= *Frame\TextureCount Or *Frame\TextureTranslation = 0
    PicAnimSetError("Picture animation texture index is outside the snapshot: " + Str(RawIndex) + ".")
    ProcedureReturn #False
  EndIf
  *Effective\l = PeekL(*Frame\TextureTranslation + Int(RawIndex) * 4)
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

; Maps one raw catalog flat index to the frozen effective index. Flat index 0 is
; a valid flat and is returned unchanged for a disabled frame.
Procedure.i PicAnimFlatIndex(*Frame.PicAnimFrame, RawIndex.l, *Effective.Long)
  If *Effective = 0
    PicAnimSetError("PicAnimFlatIndex: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Frame = 0 Or *Frame\Magic <> #PICANIM_FrameMagic Or *Frame\Ready = 0
    PicAnimSetError("Picture animation frame is not ready.")
    ProcedureReturn #False
  EndIf
  If RawIndex < 0
    PicAnimSetError("Picture animation flat index is negative: " + Str(RawIndex) + ".")
    ProcedureReturn #False
  EndIf
  If *Frame\Enabled = 0
    *Effective\l = RawIndex
    gPicAnim_LastError = ""
    ProcedureReturn #True
  EndIf
  If RawIndex >= *Frame\FlatCount Or *Frame\FlatTranslation = 0
    PicAnimSetError("Picture animation flat index is outside the snapshot: " + Str(RawIndex) + ".")
    ProcedureReturn #False
  EndIf
  *Effective\l = PeekL(*Frame\FlatTranslation + Int(RawIndex) * 4)
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PicAnimCycleCount(*Frame.PicAnimFrame)
  If *Frame = 0 Or *Frame\Magic <> #PICANIM_FrameMagic Or *Frame\Ready = 0
    PicAnimSetError("Picture animation frame is not ready.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Frame\CycleCount
EndProcedure

Procedure.i PicAnimCycleGet(*Frame.PicAnimFrame, Index.l,
                            *IsTexture.Long, *Order.Long, *BasePic.Long,
                            *EndPic.Long, *NumPics.Long, *Speed.Long)
  Protected *cycle.PicAnimCycle

  If *Frame = 0 Or *Frame\Magic <> #PICANIM_FrameMagic Or *Frame\Ready = 0
    PicAnimSetError("Picture animation frame is not ready.")
    ProcedureReturn #False
  EndIf
  If Index < 0 Or Index >= *Frame\CycleCount Or *Frame\Cycles = 0
    PicAnimSetError("Picture animation cycle index is out of range: " + Str(Index) + ".")
    ProcedureReturn #False
  EndIf
  *cycle = *Frame\Cycles + Int(Index) * SizeOf(PicAnimCycle)
  If *IsTexture <> 0 : PokeL(*IsTexture, *cycle\IsTexture) : EndIf
  If *Order <> 0 : PokeL(*Order, *cycle\Order) : EndIf
  If *BasePic <> 0 : PokeL(*BasePic, *cycle\BasePic) : EndIf
  If *EndPic <> 0 : PokeL(*EndPic, *cycle\EndPic) : EndIf
  If *NumPics <> 0 : PokeL(*NumPics, *cycle\NumPics) : EndIf
  If *Speed <> 0 : PokeL(*Speed, *cycle\Speed) : EndIf
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i PicAnimGetStats(*Frame.PicAnimFrame,
                            *Enabled.Long, *LevelTime.Long,
                            *TextureCycles.Long, *FlatCycles.Long,
                            *SkippedRows.Long, *OverlapEntries.Long,
                            *TextureMapped.Long, *TextureChanged.Long,
                            *FlatMapped.Long, *FlatChanged.Long,
                            *Allocations.Long, *TableBytes.Quad,
                            *PeakBytes.Quad, *TableHash.Quad)
  If *Frame = 0 Or *Frame\Magic <> #PICANIM_FrameMagic Or *Frame\Ready = 0
    PicAnimSetError("Picture animation frame is not ready.")
    ProcedureReturn #False
  EndIf
  If *Enabled <> 0 : PokeL(*Enabled, *Frame\Enabled) : EndIf
  If *LevelTime <> 0 : PokeL(*LevelTime, *Frame\LevelTime) : EndIf
  If *TextureCycles <> 0 : PokeL(*TextureCycles, *Frame\TextureCycles) : EndIf
  If *FlatCycles <> 0 : PokeL(*FlatCycles, *Frame\FlatCycles) : EndIf
  If *SkippedRows <> 0 : PokeL(*SkippedRows, *Frame\SkippedRows) : EndIf
  If *OverlapEntries <> 0 : PokeL(*OverlapEntries, *Frame\OverlapEntries) : EndIf
  If *TextureMapped <> 0 : PokeL(*TextureMapped, *Frame\TextureMapped) : EndIf
  If *TextureChanged <> 0 : PokeL(*TextureChanged, *Frame\TextureChanged) : EndIf
  If *FlatMapped <> 0 : PokeL(*FlatMapped, *Frame\FlatMapped) : EndIf
  If *FlatChanged <> 0 : PokeL(*FlatChanged, *Frame\FlatChanged) : EndIf
  If *Allocations <> 0 : PokeL(*Allocations, *Frame\Allocations) : EndIf
  If *TableBytes <> 0 : PokeQ(*TableBytes, *Frame\TableBytes) : EndIf
  If *PeakBytes <> 0 : PokeQ(*PeakBytes, *Frame\PeakBytes) : EndIf
  If *TableHash <> 0 : PokeQ(*TableHash, *Frame\TableHash) : EndIf
  gPicAnim_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
