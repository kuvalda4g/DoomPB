; -----------------------------------------------------------------------------
; DoomPB - M4-02 synthetic sky WAD/patch support (test only)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Wholly original synthetic PWAD resources for the sky tests. It reuses the
; existing wall_texture_support streamed WAD writer/decoders and adds:
;   - a full-opaque or sparse pattern sky patch (texture size configurable);
;   - a second pattern patch for duplicate-name / A-B-A lifecycle cases;
;   - SKY1 as a catalog texture at a chosen position (first or last);
;   - optional malformed SKYPATCH payload for late compose rollback;
;   - optional absent sky texture/COLORMAP selectors.
;
; Existing PATCHA/PATCHB/PATCHUP/PATCHLO pixels, placements, flats and COLORMAP
; values match the M4-01 PI02 resource layout so the legacy wall+flat frame stays
; byte-identical. No commercial bytes, extracted graphics or display calls.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SKYSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_SKYSUPPORT_PBI = 1

XIncludeFile "wall_texture_support.pbi"

; Pattern modes: 0 = A stripe, 1 = B stripe, 2 = sparse A (transparent rows).
Procedure.i SkyMakePatternPatch(Width.l, Height.l, Mode.l, *OutSize.Long)
  Protected columnBytes.l
  Protected total.q
  Protected *data.Byte
  Protected offset.q
  Protected x.l
  Protected y.l
  Protected length.l
  Protected pixel.l
  Protected value.l

  If *OutSize = 0 Or Width <= 0 Or Width > 4096 Or Height <= 0 Or Height > 4096
    ProcedureReturn 0
  EndIf
  If Mode = 2
    length = Height / 2
  Else
    length = Height
  EndIf
  If length < 1
    length = 1
  EndIf
  columnBytes = length + 5
  total = 8 + Int(Width) * 4 + Int(Width) * columnBytes
  If total <= 0 Or total > 16777216
    ProcedureReturn 0
  EndIf
  *data = WallTexNewZero(total)
  If *data = 0
    ProcedureReturn 0
  EndIf
  WallTexPut16(*data, 0, Width)
  WallTexPut16(*data, 2, Height)
  WallTexPut16(*data, 4, 0)
  WallTexPut16(*data, 6, 0)
  offset = 8 + Int(Width) * 4
  For x = 0 To Width - 1
    WallTexPut32(*data, 8 + Int(x) * 4, FixedWrap32Low(offset))
    PokeA(*data + offset + 0, 0)
    PokeA(*data + offset + 1, length)
    PokeA(*data + offset + 2, 0)
    For y = 0 To length - 1
      If Mode = 1
        pixel = (x * 5 + y * 11 + 101) & 255
      Else
        pixel = (x * 7 + y * 3 + 11) & 255
      EndIf
      value = pixel
      PokeA(*data + offset + 3 + Int(y), value)
    Next
    PokeA(*data + offset + 3 + length, 0)
    PokeA(*data + offset + 4 + length, 255)
    offset = offset + columnBytes
  Next
  *OutSize\l = FixedWrap32Low(total)
  ProcedureReturn *data
EndProcedure

; Adds PLAYPAL, the standard flat namespace, 32-table COLORMAP and the resource
; lumps. SkyFirst puts SKY1 at catalog texture index 0; DuplicateSky appends a
; second SKY1 definition that must never win the first-match lookup.
Procedure.i SkyAddResources(ColormapBase.l, ColormapStep.l,
                            SkyWidth.l, SkyHeight.l, SkyMode.l,
                            SkyFirst.i, DuplicateSky.i,
                            SkyPatchValid.i, IncludeSkyTexture.i,
                            IncludeColormap.i)
  Protected *data.Byte
  Protected size.q
  Protected patchSize.l
  Protected specCount.l = 5
  Protected specIndex.l = 0
  Protected skySpecIndex.l = -1
  Protected duplicateSpecIndex.l = -1
  Protected nameList.s = "PATCHA|PATCHB|PATCHUP|PATCHLO|SKYPATCH|SKYALT"
  Protected Dim specs.WallTexTextureSpec(7)
  Protected Dim nodPlac.WallTexPatchPlacement(1)
  Protected Dim midPlac.WallTexPatchPlacement(2)
  Protected Dim upPlac.WallTexPatchPlacement(1)
  Protected Dim loPlac.WallTexPatchPlacement(1)
  Protected Dim extraPlac.WallTexPatchPlacement(1)
  Protected Dim skyPlac.WallTexPatchPlacement(1)
  Protected Dim dupPlac.WallTexPatchPlacement(1)

  *data = WallTexMakePNames(nameList, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PNAMES", *data, size)
  FreeMemory(*data)

  ; Standard definitions keep exactly the PI02 dimensions/patch layout.
  specs(0)\Name = "NODEF" : specs(0)\Width = 8 : specs(0)\Height = 128
  specs(0)\Masked = 0 : specs(0)\PatchCount = 1
  nodPlac(0)\PNameIndex = 0 : nodPlac(0)\OriginX = 0 : nodPlac(0)\OriginY = 0
  specs(0)\Placements = @nodPlac(0)

  specs(1)\Name = "TEXMID" : specs(1)\Width = 64 : specs(1)\Height = 128
  specs(1)\Masked = 0 : specs(1)\PatchCount = 2
  midPlac(0)\PNameIndex = 0 : midPlac(0)\OriginX = 0 : midPlac(0)\OriginY = 0
  midPlac(1)\PNameIndex = 1 : midPlac(1)\OriginX = 32 : midPlac(1)\OriginY = 0
  specs(1)\Placements = @midPlac(0)

  specs(2)\Name = "TEXUP" : specs(2)\Width = 96 : specs(2)\Height = 72
  specs(2)\Masked = 0 : specs(2)\PatchCount = 1
  upPlac(0)\PNameIndex = 2 : upPlac(0)\OriginX = 0 : upPlac(0)\OriginY = 0
  specs(2)\Placements = @upPlac(0)

  specs(3)\Name = "TEXLO" : specs(3)\Width = 64 : specs(3)\Height = 64
  specs(3)\Masked = 0 : specs(3)\PatchCount = 1
  loPlac(0)\PNameIndex = 3 : loPlac(0)\OriginX = 0 : loPlac(0)\OriginY = 0
  specs(3)\Placements = @loPlac(0)

  specs(4)\Name = "TEXEXTRA" : specs(4)\Width = 64 : specs(4)\Height = 128
  specs(4)\Masked = 0 : specs(4)\PatchCount = 1
  extraPlac(0)\PNameIndex = 0 : extraPlac(0)\OriginX = 0 : extraPlac(0)\OriginY = 0
  specs(4)\Placements = @extraPlac(0)

  If IncludeSkyTexture
    specCount = specCount + 1
    skyPlac(0)\PNameIndex = 4
    skyPlac(0)\OriginX = 0
    skyPlac(0)\OriginY = 0
  EndIf

  If SkyFirst And IncludeSkyTexture
    ; Move the finished standard definitions one slot up and put SKY1 first.
    For specIndex = specCount - 2 To 0 Step -1
      specs(specIndex + 1) = specs(specIndex)
    Next
    specs(0)\Name = "SKY1"
    specs(0)\Width = SkyWidth
    specs(0)\Height = SkyHeight
    specs(0)\Masked = 0
    specs(0)\PatchCount = 1
    specs(0)\Placements = @skyPlac(0)
    skySpecIndex = 0
  ElseIf IncludeSkyTexture
    specs(specCount - 1)\Name = "SKY1"
    specs(specCount - 1)\Width = SkyWidth
    specs(specCount - 1)\Height = SkyHeight
    specs(specCount - 1)\Masked = 0
    specs(specCount - 1)\PatchCount = 1
    specs(specCount - 1)\Placements = @skyPlac(0)
    skySpecIndex = specCount - 1
  EndIf

  If DuplicateSky And IncludeSkyTexture
    specCount = specCount + 1
    duplicateSpecIndex = specCount - 1
    dupPlac(0)\PNameIndex = 5
    dupPlac(0)\OriginX = 0
    dupPlac(0)\OriginY = 0
    specs(duplicateSpecIndex)\Name = "SKY1"
    specs(duplicateSpecIndex)\Width = SkyWidth
    specs(duplicateSpecIndex)\Height = SkyHeight
    specs(duplicateSpecIndex)\Masked = 0
    specs(duplicateSpecIndex)\PatchCount = 1
    specs(duplicateSpecIndex)\Placements = @dupPlac(0)
  EndIf

  *data = WallTexMakeTextureLump(@specs(0), specCount, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("TEXTURE1", *data, size)
  FreeMemory(*data)

  If IncludeColormap
    *data = WallTexMakeColormap(32, ColormapBase, ColormapStep, @size)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("COLORMAP", *data, size)
    FreeMemory(*data)
  EndIf

  *data = WallTexMakeSolidPatch(32, 128, 37, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PATCHA", *data, patchSize)
  FreeMemory(*data)

  *data = WallTexMakeSolidPatch(32, 128, 201, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PATCHB", *data, patchSize)
  FreeMemory(*data)

  *data = WallTexMakeSolidPatch(96, 72, 73, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PATCHUP", *data, patchSize)
  FreeMemory(*data)

  *data = WallTexMakeSolidPatch(64, 64, 19, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PATCHLO", *data, patchSize)
  FreeMemory(*data)

  If IncludeSkyTexture
    If SkyPatchValid
      *data = SkyMakePatternPatch(SkyWidth, SkyHeight, SkyMode, @patchSize)
    Else
      ; One-byte malformed payload: the catalog resolves the lump but compose
      ; fails late, preserving the caller target transaction.
      *data = WallTexNewZero(1)
      patchSize = 1
    EndIf
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("SKYPATCH", *data, patchSize)
    FreeMemory(*data)
    *data = SkyMakePatternPatch(SkyWidth, SkyHeight, 1, @patchSize)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("SKYALT", *data, patchSize)
    FreeMemory(*data)
  EndIf

  ProcedureReturn #True
EndProcedure

; Full resource PWAD with PLAYPAL + standard flats + sky-capable resources.
Procedure.i SkyBuildResourceWad(FileName.s, ColormapBase.l, ColormapStep.l,
                                SkyWidth.l, SkyHeight.l, SkyMode.l,
                                SkyFirst.i, DuplicateSky.i, SkyPatchValid.i,
                                IncludeSkyTexture.i, IncludeColormap.i)
  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  WallTexAddStandardFlatNamespace()
  If SkyAddResources(ColormapBase, ColormapStep, SkyWidth, SkyHeight, SkyMode,
                     SkyFirst, DuplicateSky, SkyPatchValid, IncludeSkyTexture,
                     IncludeColormap) = #False
    CloseFile(gWallTexWadFile)
    gWallTexWadFile = 0
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

; Resource PWAD plus the synthetic P02 sky-ceiling scene under its own marker.
Procedure.i SkyBuildSceneWad(FileName.s, MarkerName.s, ColormapBase.l,
                             ColormapStep.l, SkyWidth.l, SkyHeight.l,
                             SkyMode.l, SkyFirst.i, DuplicateSky.i,
                             SkyPatchValid.i, IncludeSkyTexture.i,
                             IncludeColormap.i, SceneMode.i)
  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  WallTexAddStandardFlatNamespace()
  If SkyAddResources(ColormapBase, ColormapStep, SkyWidth, SkyHeight, SkyMode,
                     SkyFirst, DuplicateSky, SkyPatchValid, IncludeSkyTexture,
                     IncludeColormap) = #False
    CloseFile(gWallTexWadFile)
    gWallTexWadFile = 0
    ProcedureReturn #False
  EndIf
  If SceneMode = 1
    If WallTexBuildT01MapLumps() = #False
      CloseFile(gWallTexWadFile)
      gWallTexWadFile = 0
      ProcedureReturn #False
    EndIf
  Else
    If WallTexBuildP02MapLumps() = #False
      CloseFile(gWallTexWadFile)
      gWallTexWadFile = 0
      ProcedureReturn #False
    EndIf
  EndIf
  If WallTexAddMapLumpsToWad(MarkerName) = #False
    CloseFile(gWallTexWadFile)
    gWallTexWadFile = 0
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

CompilerEndIf
