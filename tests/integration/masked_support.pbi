; -----------------------------------------------------------------------------
; DoomPB - M4-03 synthetic masked-midtexture WAD/patch support (test only)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Wholly original synthetic PWAD resources for the masked renderer tests. The
; patch/post patterns and texture definitions mirror scripts/gen_masked_golden.py
; exactly:
;   PNAMES: GRATEPATCH, GRATEB, PATCHUP, PATCHLO
;   GRATEPATCH 32x128 A posts: (0,16), (32,16), (48,8)  [separated + adjacent]
;   GRATEB     32x128 B posts: (8,24), (64,16)
;   TEXTURE1: NODEF 8x128, GRATEX 32x128 (direct), COMPMASK 64x128 (A@0,B@16),
;             TEXUP 96x72, TEXLO 64x64
;   COLORMAP map m: (p + 17 + 9*m) & 255; standard FLOOR1/2 CEIL1/2 F_SKY1 flats.
; Map E1M1 mirrors the M01 scene: two sectors, near GRATEX two-sided portal, far
; COMPMASK two-sided portal with TEXUP/TEXLO tiers, one one-sided TEXLO wall.
; No commercial bytes, extracted graphics or display calls.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_MASKEDSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_MASKEDSUPPORT_PBI = 1

XIncludeFile "wall_texture_support.pbi"
XIncludeFile "sky_support.pbi"

; One patch column with an arbitrary ordered post list. Post payload formulas are
; supplied by the caller through Mode (0=A, 1=B). Absolute topdelta and holes are
; preserved; adjacent and separated posts remain separate.
Procedure.i MaskedMakeStructuredPatch(Width.l, Height.l, Mode.l, Variant.l,
                                      *OutSize.Long)
  Protected *data.Byte
  Protected *column.Byte
  Protected cursor.q
  Protected size.q
  Protected x.l
  Protected y.l
  Protected post.l
  Protected topDelta.l
  Protected length.l
  Protected value.l
  Protected columnBytes.l = 0
  Protected postCount.l
  Protected offsets.l = 0

  If Width <= 0 Or Height <= 0 Or Width > 4096 Or Height > 4096
    *OutSize\l = 0
    ProcedureReturn 0
  EndIf
  If Mode = 0
    columnBytes = (4 + 16) + (4 + 16) + (4 + 8) + 1
    postCount = 3
  Else
    columnBytes = (4 + 24) + (4 + 16) + 1
    postCount = 2
  EndIf
  size.q = 8 + Int(Width) * 4 + Int(Width) * columnBytes
  *data = WallTexNewZero(size)
  If *data = 0
    *OutSize\l = 0
    ProcedureReturn 0
  EndIf
  WallTexPut16(*data, 0, Width)
  WallTexPut16(*data, 2, Height)
  WallTexPut16(*data, 4, 0)
  WallTexPut16(*data, 6, 0)
  cursor = 8 + Int(Width) * 4
  For x = 0 To Width - 1
    WallTexPut32(*data, 8 + Int(x) * 4, FixedWrap32Low(cursor))
    *column = *data + cursor
    offsets = 0
    For post = 0 To postCount - 1
      If Mode = 0
        Select post
          Case 0
            topDelta = 0 : length = 16
          Case 1
            topDelta = 32 : length = 16
          Default
            topDelta = 48 : length = 8
        EndSelect
      Else
        If post = 0
          topDelta = 8 : length = 24
        Else
          topDelta = 64 : length = 16
        EndIf
      EndIf
      PokeA(*column + offsets + 0, topDelta)
      PokeA(*column + offsets + 1, length)
      PokeA(*column + offsets + 2, 0)
      For y = 0 To length - 1
        If Mode = 0
          Select post
            Case 0
              value = (x * 7 + y * 3 + 11 + Variant) & 255
            Case 1
              value = (x * 5 + y * 11 + 101 + Variant) & 255
            Default
              value = (x * 3 + y * 13 + 47 + Variant) & 255
          EndSelect
        Else
          If post = 0
            value = (x * 9 + y * 5 + 77 + Variant) & 255
          Else
            value = (x * 2 + y * 7 + 23 + Variant) & 255
          EndIf
        EndIf
        PokeA(*column + offsets + 3 + y, value)
      Next
      PokeA(*column + offsets + 3 + length, 0)
      offsets = offsets + 4 + length
    Next
    PokeA(*column + offsets, $FF)
    cursor = cursor + columnBytes
  Next
  *OutSize\l = FixedWrap32Low(size)
  ProcedureReturn *data
EndProcedure

; Standard resources plus the masked texture catalog. Variant changes only
; synthetic payload values; BrokenPatch replaces GRATEPATCH with a truncated
; patch so cache construction fails transactionally.
Procedure.i MaskedAddResources(Variant.l, BrokenPatch.i)
  Protected *data.Byte
  Protected size.q
  Protected patchSize.l
  Protected Dim specs.WallTexTextureSpec(6)
  Protected Dim nodPlac.WallTexPatchPlacement(1)
  Protected Dim gratePlac.WallTexPatchPlacement(1)
  Protected Dim compPlac.WallTexPatchPlacement(2)
  Protected Dim upPlac.WallTexPatchPlacement(1)
  Protected Dim loPlac.WallTexPatchPlacement(1)
  Protected Dim skyPlac.WallTexPatchPlacement(1)

  *data = WallTexMakePNames("GRATEPATCH|GRATEB|PATCHUP|PATCHLO|SKYPATCH", @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("PNAMES", *data, size)
  FreeMemory(*data)

  specs(0)\Name = "NODEF" : specs(0)\Width = 8 : specs(0)\Height = 128
  specs(0)\Masked = 0 : specs(0)\PatchCount = 1
  nodPlac(0)\PNameIndex = 0 : nodPlac(0)\OriginX = 0 : nodPlac(0)\OriginY = 0
  specs(0)\Placements = @nodPlac(0)

  specs(1)\Name = "GRATEX" : specs(1)\Width = 32 : specs(1)\Height = 128
  specs(1)\Masked = 1 : specs(1)\PatchCount = 1
  gratePlac(0)\PNameIndex = 0 : gratePlac(0)\OriginX = 0 : gratePlac(0)\OriginY = 0
  specs(1)\Placements = @gratePlac(0)

  specs(2)\Name = "COMPMASK" : specs(2)\Width = 64 : specs(2)\Height = 128
  specs(2)\Masked = 1 : specs(2)\PatchCount = 2
  compPlac(0)\PNameIndex = 0 : compPlac(0)\OriginX = 0 : compPlac(0)\OriginY = 0
  compPlac(1)\PNameIndex = 1 : compPlac(1)\OriginX = 16 : compPlac(1)\OriginY = 0
  specs(2)\Placements = @compPlac(0)

  specs(3)\Name = "TEXUP" : specs(3)\Width = 96 : specs(3)\Height = 72
  specs(3)\Masked = 0 : specs(3)\PatchCount = 1
  upPlac(0)\PNameIndex = 2 : upPlac(0)\OriginX = 0 : upPlac(0)\OriginY = 0
  specs(3)\Placements = @upPlac(0)

  specs(4)\Name = "TEXLO" : specs(4)\Width = 64 : specs(4)\Height = 64
  specs(4)\Masked = 0 : specs(4)\PatchCount = 1
  loPlac(0)\PNameIndex = 3 : loPlac(0)\OriginX = 0 : loPlac(0)\OriginY = 0
  specs(4)\Placements = @loPlac(0)

  specs(5)\Name = "SKY1" : specs(5)\Width = 512 : specs(5)\Height = 128
  specs(5)\Masked = 0 : specs(5)\PatchCount = 1
  skyPlac(0)\PNameIndex = 4 : skyPlac(0)\OriginX = 0 : skyPlac(0)\OriginY = 0
  specs(5)\Placements = @skyPlac(0)

  *data = WallTexMakeTextureLump(@specs(0), 6, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("TEXTURE1", *data, size)
  FreeMemory(*data)

  *data = WallTexMakeColormap(32, 17, 9, @size)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("COLORMAP", *data, size)
  FreeMemory(*data)

  If BrokenPatch
    ; Truncated header/table payload: cache parse must reject, rollback target.
    *data = WallTexNewZero(12)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexPut16(*data, 0, 32)
    WallTexPut16(*data, 2, 128)
    WallTexWadAdd("GRATEPATCH", *data, 12)
    FreeMemory(*data)
  Else
    *data = MaskedMakeStructuredPatch(32, 128, 0, Variant, @patchSize)
    If *data = 0
      ProcedureReturn #False
    EndIf
    WallTexWadAdd("GRATEPATCH", *data, patchSize)
    FreeMemory(*data)
  EndIf

  *data = MaskedMakeStructuredPatch(32, 128, 1, Variant, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("GRATEB", *data, patchSize)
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

  *data = SkyMakePatternPatch(512, 128, 0, @patchSize)
  If *data = 0
    ProcedureReturn #False
  EndIf
  WallTexWadAdd("SKYPATCH", *data, patchSize)
  FreeMemory(*data)

  ProcedureReturn #True
EndProcedure

Procedure.i MaskedBuildM01MapLumps()
  Protected Dim sectors.WallTexSectorSpec(2)
  Protected Dim lines.WallTexLineSpec(3)
  Protected Dim sides.WallTexSideSpec(5)
  Protected Dim verts.WallTexVertexSpec(6)
  Protected Dim segs.WallTexSegSpec(3)
  Protected Dim subs.WallTexSubSpec(1)
  Protected Dim things.WallTexThingSpec(1)

  sectors(0)\FloorHeight = 0 : sectors(0)\CeilingHeight = 128
  sectors(0)\FloorName = "FLOOR1" : sectors(0)\CeilingName = "F_SKY1"
  sectors(0)\LightLevel = 160
  sectors(1)\FloorHeight = 32 : sectors(1)\CeilingHeight = 96
  sectors(1)\FloorName = "FLOOR2" : sectors(1)\CeilingName = "CEIL2"
  sectors(1)\LightLevel = 96

  lines(0)\V1 = 0 : lines(0)\V2 = 1 : lines(0)\Flags = 4
  lines(0)\Side0 = 0 : lines(0)\Side1 = 1
  lines(1)\V1 = 2 : lines(1)\V2 = 3 : lines(1)\Flags = 4
  lines(1)\Side0 = 2 : lines(1)\Side1 = 3
  lines(2)\V1 = 4 : lines(2)\V2 = 5 : lines(2)\Flags = 0
  lines(2)\Side0 = 4 : lines(2)\Side1 = -1

  sides(0)\TextureOffset = 11 : sides(0)\RowOffset = -8 : sides(0)\Sector = 0
  sides(0)\TopName = "-" : sides(0)\BottomName = "-" : sides(0)\MidName = "GRATEX"
  sides(1)\TextureOffset = 0 : sides(1)\RowOffset = 0 : sides(1)\Sector = 1
  sides(1)\TopName = "-" : sides(1)\BottomName = "-" : sides(1)\MidName = "-"
  sides(2)\TextureOffset = 3 : sides(2)\RowOffset = 5 : sides(2)\Sector = 0
  sides(2)\TopName = "TEXUP" : sides(2)\BottomName = "TEXLO" : sides(2)\MidName = "COMPMASK"
  sides(3)\TextureOffset = 0 : sides(3)\RowOffset = 0 : sides(3)\Sector = 1
  sides(3)\TopName = "-" : sides(3)\BottomName = "-" : sides(3)\MidName = "-"
  sides(4)\TextureOffset = 2 : sides(4)\RowOffset = -3 : sides(4)\Sector = 0
  sides(4)\TopName = "-" : sides(4)\BottomName = "-" : sides(4)\MidName = "TEXLO"

  verts(0)\X = 100 : verts(0)\Y = 64
  verts(1)\X = 100 : verts(1)\Y = -64
  verts(2)\X = 300 : verts(2)\Y = 32767
  verts(3)\X = 300 : verts(3)\Y = -32767
  verts(4)\X = 200 : verts(4)\Y = 240
  verts(5)\X = 300 : verts(5)\Y = 240

  segs(0)\V1 = 0 : segs(0)\V2 = 1 : segs(0)\RawAngle = 49152
  segs(0)\Line = 0 : segs(0)\Side = 0 : segs(0)\Offset = 0
  segs(1)\V1 = 2 : segs(1)\V2 = 3 : segs(1)\RawAngle = 49152
  segs(1)\Line = 1 : segs(1)\Side = 0 : segs(1)\Offset = 4
  segs(2)\V1 = 4 : segs(2)\V2 = 5 : segs(2)\RawAngle = 0
  segs(2)\Line = 2 : segs(2)\Side = 0 : segs(2)\Offset = 2

  subs(0)\NumSegs = 3 : subs(0)\FirstSeg = 0
  things(0)\X = 0 : things(0)\Y = 0 : things(0)\Angle = 0
  things(0)\Type = 1 : things(0)\Options = 0
  ProcedureReturn WallTexBuildMapLumps(@sectors(0), 2, @lines(0), 3,
                                       @sides(0), 5, @verts(0), 6,
                                       @segs(0), 3, @subs(0), 1, 0, 0, @things(0), 1)
EndProcedure

; Builds one complete wholly synthetic PWAD. FileName lives under the ignored
; fixture directory; Variant changes synthetic patch payloads, BrokenPatch
; produces a deliberately malformed direct source for rollback tests.
Procedure.i MaskedBuildWad(FileName.s, Variant.l, BrokenPatch.i = #False)
  Protected mapOk.i

  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  If MaskedAddResources(Variant, BrokenPatch) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddStandardFlatNamespace()
  mapOk = MaskedBuildM01MapLumps()
  If mapOk = #False
    ProcedureReturn #False
  EndIf
  If WallTexAddMapLumpsToWad("E1M1") = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallTexWadFinish()
EndProcedure

CompilerEndIf
