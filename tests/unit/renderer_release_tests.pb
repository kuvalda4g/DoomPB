; -----------------------------------------------------------------------------
; DoomPB - M4-07 renderer release unit suite (MR4-01..MR4-40)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Synthetic-only. Expected values are computed independently from original
; integer source formulas, literal tables and generated fixtures; production
; results are never used as their own oracle. No owner IWAD, commercial art or
; display window is required. Fixture files stay in ignored build/.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/animation_support.pbi"
XIncludeFile "../integration/camera_sweep_support.pbi"
XIncludeFile "../unit/psprite_unit_support.pbi"
XIncludeFile "../fixtures/m4_animation_full_golden.pbi"
XIncludeFile "../fixtures/m4_animation_overlay_golden.pbi"
XIncludeFile "../../src/Platform/FrameOutput.pbi"
XIncludeFile "../../src/Graphics/Video.pbi"

#MR4_Pixels = 64000
#MR4_MapName = "E1M1"

Global gMR4Cases.i = 0
Global gMR4Assertions.i = 0
Global gMR4Failures.i = 0
Global gMR4Scene.AnimScene

Procedure MR4Begin(Id.s, Title.s)
  gMR4Cases + 1
  PrintN("")
  PrintN("[" + Id + "] " + Title)
EndProcedure

Procedure MR4CheckRaw(Ok.i, Desc.s)
  gMR4Assertions + 1
  If Ok = 0
    gMR4Failures + 1
    PrintN("  FAIL: " + Desc)
  Else
    PrintN("  ok: " + Desc)
  EndIf
EndProcedure

Macro MR4Check(Expr, Desc)
  MR4CheckRaw(Bool(Expr), Desc)
EndMacro

; Independent low-32/signed helpers (no production Fixed mathematics).
Procedure.l MR4Wrap32(Value.q)
  Protected low.q = Value & $FFFFFFFF
  If low >= $80000000
    low = low - $100000000
  EndIf
  ProcedureReturn low
EndProcedure

Procedure.l MR4FixedMul(A.l, B.l)
  ProcedureReturn MR4Wrap32((Int(A) * Int(B)) >> 16)
EndProcedure

Procedure.q MR4Abs64(Value.q)
  If Value < 0
    ProcedureReturn -Value
  EndIf
  ProcedureReturn Value
EndProcedure

Procedure.l MR4RefFixedDiv(A.l, B.l)
  Protected magnitudeA.q = MR4Abs64(A)
  Protected magnitudeB.q = MR4Abs64(B)
  Protected scaled.q
  Protected quotient.q
  If (magnitudeA >> 14) >= magnitudeB
    If ((A ! B) < 0)
      ProcedureReturn -2147483648
    EndIf
    ProcedureReturn 2147483647
  EndIf
  scaled = Int(A) * 65536
  quotient = scaled / Int(B)
  ProcedureReturn MR4Wrap32(quotient)
EndProcedure

Procedure.l MR4RefScale(Projection.l, Distance.l, SineA.l, SineB.l)
  Protected num.l = MR4FixedMul(Projection, SineB)
  Protected numHigh.l = num >> 16
  Protected den.l = MR4FixedMul(Distance, SineA)
  Protected scale.l
  If den > numHigh
    scale = MR4RefFixedDiv(num, den)
    If scale > 64 * 65536
      scale = 64 * 65536
    ElseIf scale < 256
      scale = 256
    EndIf
  Else
    scale = 64 * 65536
  EndIf
  ProcedureReturn scale
EndProcedure

Procedure.s MR4Hex64(Value.q)
  Protected s.s = ""
  Protected i.i
  Protected n.i
  Protected d.i
  For i = 15 To 0 Step -1
    n = (Value >> (i * 4)) & $F
    If n < 10 : d = n + 48 : Else : d = n + 55 : EndIf
    s + Chr(d)
  Next
  ProcedureReturn s
EndProcedure

Procedure.q MR4FrameHash(*Frame.FrameBuffer)
  Protected hash.q = -3750763034362895579
  Protected i.i
  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #MR4_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i MR4FrameEquals(*A.FrameBuffer, *B.FrameBuffer)
  Protected i.i
  For i = 0 To #MR4_Pixels - 1
    If PeekA(*A\Pixels + i) <> PeekA(*B\Pixels + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MR4BytesEqual(*A.Byte, *B.Byte, Count.l = #MR4_Pixels)
  Protected i.i
  If *A = 0 Or *B = 0 Or Count < 0
    ProcedureReturn #False
  EndIf
  For i = 0 To Count - 1
    If PeekA(*A + i) <> PeekA(*B + i)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MR4FillPattern(*Target.FrameBuffer)
  Protected i.i
  If FrameBufferReset(*Target) = #False Or FrameBufferCreate(*Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To #MR4_Pixels - 1
    PokeA(*Target\Pixels + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MR4PatternIntact(*Target.FrameBuffer)
  Protected i.i
  If *Target = 0 Or *Target\Magic <> #FRAMEBUFFER_Magic Or *Target\Pixels = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To #MR4_Pixels - 1
    If PeekA(*Target\Pixels + i) <> ((i * 37 + (i >> 8) * 11 + $5A) & $FF)
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i MR4MakeColormap(*Cm.ColormapSet)
  Protected *tables.Byte = AllocateMemory(32 * 256)
  Protected m.l
  Protected p.l
  If *tables = 0
    ProcedureReturn #False
  EndIf
  For m = 0 To 31
    For p = 0 To 255
      PokeA(*tables + m * 256 + p, (p + 9 * m) & 255)
    Next
  Next
  FillMemory(*Cm, Int(SizeOf(ColormapSet)), 0)
  *Cm\Magic = #COLORMAP_Magic
  *Cm\MapCount = 32
  *Cm\Tables = *tables
  ProcedureReturn #True
EndProcedure

Procedure.i MR4MakeTable(*Table.WallScalelightTable, MapIndex.l = 0)
  Protected *map.Long
  Protected i.l
  *map = AllocateMemory(16 * 48 * 4)
  If *map = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 16 * 48 - 1
    PokeL(*map + i * 4, MapIndex)
  Next
  FillMemory(*Table, Int(SizeOf(WallScalelightTable)), 0)
  *Table\Magic = #LIGHT_Magic
  *Table\Ready = 1
  *Table\Count = 16 * 48
  *Table\Capacity = 16 * 48
  *Table\MapIndex = *map
  ProcedureReturn #True
EndProcedure

Procedure.i MR4MaskedEntryInit(*Entry.MaskedTextureEntry,
                              *Column.MaskedColumnSource,
                              *Posts.MaskedPost, *Data.Byte,
                              PostCount.l, DataBytes.l, Kind.l = #MASKEDCACHE_KindDirect)
  FillMemory(*Entry, Int(SizeOf(MaskedTextureEntry)), 0)
  *Entry\Width = 1
  *Entry\Height = 128
  *Entry\WidthMask = 0
  *Entry\PostCount = PostCount
  *Entry\Columns = *Column
  *Entry\Posts = *Posts
  *Entry\Data = *Data
  *Entry\DataBytes = DataBytes
  *Entry\CatalogIndex = 10
  FillMemory(*Column, Int(SizeOf(MaskedColumnSource)), 0)
  *Column\Kind = Kind
  *Column\PostCount = PostCount
  *Column\FirstPost = 0
  *Column\DataOffset = 0
  ProcedureReturn #True
EndProcedure

Procedure.i MR4SpriteEntryInit(*Entry.SpritePatchEntry,
                              *Column.MaskedColumnSource,
                              *Posts.MaskedPost, *Data.Byte,
                              PostCount.l, DataBytes.l, Width.l, Height.l,
                              WadIndex.l)
  FillMemory(*Entry, Int(SizeOf(SpritePatchEntry)), 0)
  *Entry\WadIndex = WadIndex
  *Entry\Width = Width
  *Entry\Height = Height
  *Entry\PostCount = PostCount
  *Entry\Columns = *Column
  *Entry\Posts = *Posts
  *Entry\Data = *Data
  *Entry\DataBytes = DataBytes
  FillMemory(*Column, Int(SizeOf(MaskedColumnSource)), 0)
  *Column\Kind = #MASKEDCACHE_KindDirect
  *Column\PostCount = PostCount
  *Column\FirstPost = 0
  *Column\DataOffset = 0
  ProcedureReturn #True
EndProcedure

; Independent masked column replay for a single post at one x column.
Procedure.i MR4RefMaskedColumn(*Expected.Byte, *Data.Byte, TopDelta.l, Length.l,
                               Scale.l, TextureMid.l, X.l,
                               *OutClamps.Long)
  Protected iScale.q = $FFFFFFFF / Int(Scale)
  Protected sprTop.l
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected initial.q
  Protected frac.l
  Protected row.l
  Protected row128.l
  Protected sample.l
  Protected clamps.l = 0
  Protected i.i

  If *Expected = 0 Or *OutClamps = 0 Or Scale < 256 Or Scale <= 0
    ProcedureReturn #False
  EndIf
  If iScale <= 0 Or iScale > #FIXED_MAX
    ProcedureReturn #False
  EndIf
  FillMemory(*Expected, #MR4_Pixels, 0)
  sprTop = MR4Wrap32(100 * 65536 - MR4FixedMul(TextureMid, Scale))
  postTop = MR4Wrap32(Int(sprTop) + MR4Wrap32(Int(Scale) * Int(TopDelta)))
  postBottom = MR4Wrap32(Int(postTop) + MR4Wrap32(Int(Scale) * Int(Length)))
  yl = MR4Wrap32(Int(postTop) + 65535) >> 16
  yh = MR4Wrap32(Int(postBottom) - 1) >> 16
  If yh >= 200 : yh = 199 : EndIf
  If yl <= -1 : yl = 0 : EndIf
  If yl > yh Or yl > 199 Or yh < 0
    *OutClamps\l = 0
    ProcedureReturn #True
  EndIf
  dcTextureMid = MR4Wrap32(Int(TextureMid) - (Int(TopDelta) << 16))
  initial = Int(dcTextureMid) + Int(yl - 100) * Int(iScale)
  frac = MR4Wrap32(initial)
  For row = yl To yh
    row128 = (frac >> 16) & 127
    sample = row128
    If sample >= Length
      sample = Length - 1
      clamps + 1
    EndIf
    If sample < 0 Or sample >= 9
      ; caller only supplies small synthetic payloads
      If sample < 0 Or sample > 64
        *OutClamps\l = clamps
        ProcedureReturn #False
      EndIf
    EndIf
    If row >= 0 And row <= 199 And X >= 0 And X <= 319
      PokeA(*Expected + row * 320 + X, PeekA(*Data + sample))
    EndIf
    frac = MR4Wrap32(Int(frac) + iScale)
  Next
  *OutClamps\l = clamps
  ProcedureReturn #True
EndProcedure

; Independent sprite post replay for one visible record with a single post
; and identity/map-m9 synthetic COLORMAP table.
Procedure.i MR4RefSpriteFrame(*Expected.Byte, *Data.Byte, TopDelta.l, Length.l,
                              Scale.l, TextureMid.l, Xiscale.l,
                              X1.l, X2.l, MapIndex.l, Fullbright.i,
                              *OutClamps.Long, *OutRows.Long,
                              *OutFirstY.Long, *OutFirstRow128.Long,
                              *OutFirstSample.Long, *OutFirstSource.Long)
  Protected dcIscale.q
  Protected sprTop.l
  Protected postTop.l
  Protected postBottom.l
  Protected yl.l
  Protected yh.l
  Protected dcTextureMid.l
  Protected rowFrac.l
  Protected row.l
  Protected sourceFrac.l
  Protected row128.l
  Protected sample.l
  Protected sourceByte.l
  Protected mapped.l
  Protected clamps.l = 0
  Protected rows.l = 0
  Protected firstY.l = -1
  Protected firstRow128.l = -1
  Protected firstSample.l = -1
  Protected firstSource.l = -1
  Protected x.l
  Protected frac.l
  Protected col.l

  If *Expected = 0 Or *Data = 0 Or *OutClamps = 0 Or *OutRows = 0
    ProcedureReturn #False
  EndIf
  dcIscale = Xiscale
  If dcIscale < 0
    dcIscale = -dcIscale
  EndIf
  If dcIscale < 0 Or dcIscale > #FIXED_MAX
    ProcedureReturn #False
  EndIf
  FillMemory(*Expected, #MR4_Pixels, 0)
  sprTop = MR4Wrap32(100 * 65536 - MR4FixedMul(TextureMid, Scale))
  postTop = MR4Wrap32(Int(sprTop) + MR4Wrap32(Int(Scale) * Int(TopDelta)))
  postBottom = MR4Wrap32(Int(postTop) + MR4Wrap32(Int(Scale) * Int(Length)))
  yl = MR4Wrap32(Int(postTop) + 65535) >> 16
  yh = MR4Wrap32(Int(postBottom) - 1) >> 16
  If yh >= 200 : yh = 199 : EndIf
  If yl <= -1 : yl = 0 : EndIf
  If yl > yh Or yl > 199 Or yh < 0
    *OutClamps\l = 0
    *OutRows\l = 0
    ProcedureReturn #True
  EndIf
  dcTextureMid = MR4Wrap32(Int(TextureMid) - (Int(TopDelta) << 16))
  rowFrac = MR4Wrap32(Int(dcTextureMid) + Int(yl - 100) * dcIscale)
  For row = yl To yh
    sourceFrac = rowFrac >> 16
    row128 = sourceFrac & 127
    sample = row128
    If sample >= Length
      sample = Length - 1
      clamps + 1
    EndIf
    sourceByte = PeekA(*Data + sample)
    mapped = (sourceByte + 9 * MapIndex) & 255
    If Fullbright <> 0
      ; fullbright only changes projection map; direct replay uses explicit map
    EndIf
    If firstY < 0
      firstY = row
      firstRow128 = row128
      firstSample = sample
      firstSource = sourceByte
    EndIf
    PokeA(*Expected + row * 320 + X1, mapped)
    rows + 1
    rowFrac = MR4Wrap32(Int(rowFrac) + dcIscale)
  Next
  *OutClamps\l = clamps
  *OutRows\l = rows
  *OutFirstY\l = firstY
  *OutFirstRow128\l = firstRow128
  *OutFirstSample\l = firstSample
  *OutFirstSource\l = firstSource
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Synthetic camera-selection PWAD: two closed rectangular sectors in a single
; root partition node. Variant 0 normal; 1 right room too short; 2 left floor
; outside the checked floor+41 fixed view domain.
; ---------------------------------------------------------------------------
Procedure.i MR4BuildSelectionWad(FileName.s, Variant.l)
  Protected Dim sectors.WallTexSectorSpec(1)
  Protected Dim lines.WallTexLineSpec(7)
  Protected Dim sides.WallTexSideSpec(7)
  Protected Dim verts.WallTexVertexSpec(7)
  Protected Dim segs.WallTexSegSpec(7)
  Protected Dim subs.WallTexSubSpec(1)
  Protected Dim nodes.WallTexNodeSpec(0)
  Protected Dim things.WallTexThingSpec(0)
  Protected i.l
  Protected ok.i

  sectors(0)\FloorHeight = 0 : sectors(0)\CeilingHeight = 128
  sectors(0)\FloorName = "FLOOR1" : sectors(0)\CeilingName = "CEIL1"
  sectors(0)\LightLevel = 160
  sectors(1)\FloorHeight = 8 : sectors(1)\CeilingHeight = 112
  sectors(1)\FloorName = "FLOOR2" : sectors(1)\CeilingName = "CEIL2"
  sectors(1)\LightLevel = 96
  If Variant = 1
    sectors(1)\CeilingHeight = 40
  ElseIf Variant = 2
    sectors(0)\FloorHeight = -32768
    sectors(0)\CeilingHeight = -32712
  EndIf

  verts(0)\X = -400 : verts(0)\Y = -160
  verts(1)\X = -64 : verts(1)\Y = -160
  verts(2)\X = -64 : verts(2)\Y = 160
  verts(3)\X = -400 : verts(3)\Y = 160
  verts(4)\X = 64 : verts(4)\Y = -160
  verts(5)\X = 400 : verts(5)\Y = -160
  verts(6)\X = 400 : verts(6)\Y = 160
  verts(7)\X = 64 : verts(7)\Y = 160

  ; Left rectangle: bottom right->left, right top->bottom, top left->right,
  ; left bottom->top, keeping the interior on front side 0.
  lines(0)\V1 = 1 : lines(0)\V2 = 0 : lines(0)\Side0 = 0 : lines(0)\Side1 = -1
  lines(1)\V1 = 2 : lines(1)\V2 = 1 : lines(1)\Side0 = 1 : lines(1)\Side1 = -1
  lines(2)\V1 = 3 : lines(2)\V2 = 2 : lines(2)\Side0 = 2 : lines(2)\Side1 = -1
  lines(3)\V1 = 0 : lines(3)\V2 = 3 : lines(3)\Side0 = 3 : lines(3)\Side1 = -1
  lines(4)\V1 = 5 : lines(4)\V2 = 4 : lines(4)\Side0 = 4 : lines(4)\Side1 = -1
  lines(5)\V1 = 6 : lines(5)\V2 = 5 : lines(5)\Side0 = 5 : lines(5)\Side1 = -1
  lines(6)\V1 = 7 : lines(6)\V2 = 6 : lines(6)\Side0 = 6 : lines(6)\Side1 = -1
  lines(7)\V1 = 4 : lines(7)\V2 = 7 : lines(7)\Side0 = 7 : lines(7)\Side1 = -1

  For i = 0 To 7
    If i < 4
      sides(i)\Sector = 0
    Else
      sides(i)\Sector = 1
    EndIf
    sides(i)\MidName = "TEXMID"
    sides(i)\TopName = "-"
    sides(i)\BottomName = "-"
    sides(i)\TextureOffset = 0
    sides(i)\RowOffset = 0
    segs(i)\V1 = lines(i)\V1
    segs(i)\V2 = lines(i)\V2
    segs(i)\Line = i
    segs(i)\Side = 0
    segs(i)\Offset = 0
    Select i
      Case 0, 4 : segs(i)\RawAngle = 32768
      Case 1, 5 : segs(i)\RawAngle = 49152
      Case 2, 6 : segs(i)\RawAngle = 0
      Default : segs(i)\RawAngle = 16384
    EndSelect
  Next

  subs(0)\NumSegs = 4 : subs(0)\FirstSeg = 0
  subs(1)\NumSegs = 4 : subs(1)\FirstSeg = 4

  ; Partition x=0; side0 (x>0) is child0 and selects right subsector 1.
  nodes(0)\OriginX = 0 : nodes(0)\OriginY = 0
  nodes(0)\DX = 0 : nodes(0)\DY = 1
  nodes(0)\Box0Top = -160 : nodes(0)\Box0Bottom = 160
  nodes(0)\Box0Left = 64 : nodes(0)\Box0Right = 400
  nodes(0)\Box1Top = -160 : nodes(0)\Box1Bottom = 160
  nodes(0)\Box1Left = -400 : nodes(0)\Box1Right = -64
  nodes(0)\Child0 = $8001
  nodes(0)\Child1 = $8000

  things(0)\X = 200 : things(0)\Y = 0 : things(0)\Angle = 0
  things(0)\Type = 1 : things(0)\Options = 0

  If WallTexWadBegin(FileName) = #False
    ProcedureReturn #False
  EndIf
  WallTexAddPalette()
  WallTexAddStandardFlatNamespace()
  ok = WallTexAddStandardWallResources(37, 201, 73, 19, 17, 9)
  If ok
    ok = WallTexBuildMapLumps(@sectors(0), 2, @lines(0), 8, @sides(0), 8,
                              @verts(0), 8, @segs(0), 8, @subs(0), 2,
                              @nodes(0), 1, @things(0), 1)
  EndIf
  If ok
    ok = WallTexAddMapLumpsToWad(#MR4_MapName)
  EndIf
  If ok
    ok = WallTexWadFinish()
  Else
    If gWallTexWadFile <> 0
      CloseFile(gWallTexWadFile)
      gWallTexWadFile = 0
    EndIf
  EndIf
  WallTexFreeMap()
  ProcedureReturn ok
EndProcedure

Procedure.i MR4SelectSessionOpen(FileName.s, *P.PNamesTable,
                                 *T.TextureCatalog, *F.FlatCatalog,
                                 *C.ColormapSet, *Level.MapLevel,
                                 *Proj.Projection)
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected view.WallView
  If WallTexPrepareFixtureDirectory() = #False
    ProcedureReturn #False
  EndIf
  If MR4BuildSelectionWad(FileName, 0) = #False
    ProcedureReturn #False
  EndIf
  If WADOpen(WallTexFixturePath(FileName)) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *T) = #False Or
     WallTexDecodeWallFlats(*F) = #False Or
     WallTexDecodeWallColormap(*C) = #False Or
     MapLevelLoad(#MR4_MapName, *Level) = #False Or
     MapLevelValidateResources(*Level, *F, *T) = #False Or
     ProjectionInitClassic(*Proj) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(*Level, @view, @thing, @sub, @sector) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  WallViewReset(@view)
  ProcedureReturn #True
EndProcedure

Procedure MR4SelectSessionClose(*P.PNamesTable, *T.TextureCatalog,
                                *F.FlatCatalog, *C.ColormapSet,
                                *Level.MapLevel, *Proj.Projection)
  If WADIsOpen()
    WADClose()
  EndIf
  PNamesReset(*P)
  TextureCatalogReset(*T)
  FlatCatalogReset(*F)
  ColormapReset(*C)
  MapLevelReset(*Level)
  ProjectionReset(*Proj)
EndProcedure

Procedure.i MR4OpenAnim(Variant.l)
  If AnimSupportOpen(@gMR4Scene, "", Variant) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigInit(@gMR4Scene\PSpriteCfg, 1, 0, @gMR4Scene\Sprites) = #False
    AnimSupportClose(@gMR4Scene)
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure.i MR4RenderFull(AnimEnabled.i, LevelTime.l, SkyMode.i, MaskedMode.i,
                          SpriteMode.i, WeaponMode.i, FlashEnabled.i,
                          Invisibility.l, *OutHash.Quad, *Frame.PicAnimFrame,
                          *Config.PicAnimConfig, UsePrebuilt.i = #False)
  Protected *sky.SkyConfig = 0
  Protected *masked.MaskedRenderConfig = 0
  Protected *sprite.SpriteRenderConfig = 0
  Protected *psprite.PSpriteRenderConfig = 0
  Protected *useAnim.PicAnimFrame = 0

  PokeQ(*OutHash, 0)
  If UsePrebuilt
    *useAnim = *Frame
  ElseIf AnimEnabled
    If AnimSupportFrame(@gMR4Scene, #True, LevelTime, *Frame, *Config) = #False
      ProcedureReturn #False
    EndIf
    *useAnim = *Frame
  Else
    FillMemory(*Frame, Int(SizeOf(PicAnimFrame)), 0)
    PicAnimFrameReset(*Frame)
  EndIf
  If SkyMode : *sky = @gMR4Scene\Sky : EndIf
  If MaskedMode : *masked = @gMR4Scene\Masked : EndIf
  If SpriteMode : *sprite = @gMR4Scene\SpriteCfg : EndIf
  If WeaponMode
    If PSpriteConfigInit(@gMR4Scene\PSpriteCfg, 1, FlashEnabled,
                         @gMR4Scene\Sprites) = #False
      ProcedureReturn #False
    EndIf
    If PSpriteConfigSetDiagnostics(@gMR4Scene\PSpriteCfg, 0, 0, 0, 0,
                                   0, 0, Invisibility) = #False
      ProcedureReturn #False
    EndIf
    *psprite = @gMR4Scene\PSpriteCfg
  EndIf
  If PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View, @gMR4Scene\Projection,
                      @gMR4Scene\F, @gMR4Scene\C, @gMR4Scene\Cm,
                      @gMR4Scene\Target, @gMR4Scene\Result, #True, 0,
                      *sky, *masked, *sprite, *psprite, *useAnim) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallFrameHash64(@gMR4Scene\Target, *OutHash)
EndProcedure

Procedure.i MR4ConfigurePSprite(WeaponId.l, FlashEnabled.l, ExtraLight.l,
                                UseOverride.l, SectorLight.l, ViewOffset.l,
                                FixedEnabled.l, FixedMap.l, Invis.l)
  If PSpriteConfigInit(@gPSpriteTestScene\PSpriteConfig, WeaponId, FlashEnabled,
                       @gPSpriteTestScene\Sprites) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetPosition(@gPSpriteTestScene\PSpriteConfig, 65536,
                              2097152) = #False
    ProcedureReturn #False
  EndIf
  If PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, ExtraLight,
                                 UseOverride, SectorLight, ViewOffset,
                                 FixedEnabled, FixedMap, Invis) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn PSpriteTestSceneBuildModel()
EndProcedure

; ---------------------------------------------------------------------------
; Individual cases
; ---------------------------------------------------------------------------

Procedure MR4Test01()
  MR4Begin("MR4-01", "Raw BAM low-32 wrap arithmetic")
  MR4Check((MR4Wrap32(-1) & $FFFFFFFF) = $FFFFFFFF, "independent low32 helper maps -1 to $FFFFFFFF")
  MR4Check(BamWrap32(-1) = $FFFFFFFF And BamWrap32($100000000) = 0,
           "BamWrap32 masks negative and oversized Quad inputs")
  MR4Check(BamAdd($FFFFFFFF, 2) = 1, "BamAdd wraps unsigned modulo 2^32")
  MR4Check(BamSubtract(0, 1) = $FFFFFFFF, "BamSubtract wraps below zero")
  MR4Check(BamNegate($80000000) = $80000000, "BamNegate preserves ANG180 bit pattern")
  MR4Check(BamAdd($12345678, $FEDCBA98) = ($12345678 + $FEDCBA98) & $FFFFFFFF,
           "BamAdd matches independent Quad mask for arbitrary pair")
  MR4Check(BamFineIndex($80000000) = 4096, "BamFineIndex uses raw unsigned bits")
EndProcedure

Procedure MR4Test02()
  Protected idx.l = 123
  Protected sine.l = 456
  Protected expectedSine.l
  Protected expectedIndex.l
  MR4Begin("MR4-02", "Checked signed fine-index boundary and rejection")
  MR4Check(WallSignedSineIndexChecked(0, @idx, @sine), "raw angle 0 accepted")
  MR4Check(idx = 0 And sine = 25, "raw 0 maps to pinned finesine[0] = 25")
  expectedIndex = $7FFFFFFF >> 19
  expectedSine = PeekL(*gTrigSine + expectedIndex * 4)
  MR4Check(WallSignedSineIndexChecked($7FFFFFFF, @idx, @sine),
           "largest signed-positive raw angle accepted")
  MR4Check(idx = expectedIndex And sine = expectedSine,
           "raw $7FFFFFFF maps to fine index 4095 with pinned table sine")
  idx = 111 : sine = 222
  MR4Check(WallSignedSineIndexChecked($80000000, @idx, @sine) = #False,
           "raw $80000000 negative C-int domain rejected")
  MR4Check(idx = 111 And sine = 222, "rejection leaves caller outputs unchanged")
  MR4Check(FindString(WallProjectLastError(), "80000000") > 0,
           "rejection diagnostic names raw $80000000")
  MR4Check(WallSignedSineIndexChecked($FFFFFFFF, @idx, @sine) = #False,
           "raw $FFFFFFFF rejected")
  MR4Check(idx = 111 And sine = 222, "second rejection also preserves outputs")
  expectedIndex = $40000000 >> 19
  MR4Check(WallSignedSineIndexChecked($40000000, @idx, @sine) And
           idx = expectedIndex And sine = PeekL(*gTrigSine + expectedIndex * 4),
           "raw $40000000 maps through signed domain and exact table entry")
EndProcedure

Procedure MR4Test03()
  Protected scale.l = 777
  Protected scale2.l = 888
  MR4Begin("MR4-03", "Negative scale-angle rejection and unchanged output")
  MR4Check(WallScaleFromGlobalAngleChecked(0, $40000000, 0, 100 << 16,
                                           160 << 16, @scale) = #False,
           "anglea = $80000000 rejected by scale calculation")
  MR4Check(scale = 777, "anglea rejection leaves scale output unchanged")
  MR4Check(FindString(WallProjectLastError(), "anglea sine failed") > 0,
           "diagnostic distinguishes anglea failure")
  MR4Check(WallScaleFromGlobalAngleChecked(0, $20000000, $E0000000, 100 << 16,
                                           160 << 16, @scale2) = #False,
           "angleb = $80000000 rejected with valid anglea")
  MR4Check(scale2 = 888, "angleb rejection leaves scale output unchanged")
  MR4Check(FindString(WallProjectLastError(), "angleb sine failed") > 0,
           "diagnostic distinguishes angleb failure")
EndProcedure

Procedure MR4Test04()
  Protected mag.q = 111
  Protected off.q = 222
  Protected hyp.l = 333
  MR4Begin("MR4-04", "Distinct INT_MIN, abs and zero-hyp failure contracts")
  MR4Check(WallAngleOffsetChecked($80000000, 0, @mag, @off) = #False,
           "INT32_MIN angular delta explicitly rejected")
  MR4Check(mag = 111 And off = 222, "INT_MIN rejection preserves outputs")
  MR4Check(FindString(WallProjectLastError(), "INT32_MIN") > 0,
           "INT_MIN diagnostic is distinct")
  MR4Check(WallSegPointDistanceChecked(0, 0, 0, 0, @hyp) = #False,
           "coincident camera/seg vertex fails distance")
  MR4Check(hyp = 333, "zero-hyp failure preserves output")
  MR4Check(FindString(WallProjectLastError(), "coincides") > 0,
           "zero-hyp diagnostic names coincidence")
  MR4Check(WallSegPointDistanceChecked(0, 0, 36 << 16, 48 << 16, @hyp),
           "valid 3-4-5 fixed point distance succeeds")
  Protected ratio.l = MR4RefFixedDiv(36 << 16, 48 << 16)
  Protected slopeIdx.l = ratio >> (#FRACBITS - #BAM_SLOPEBITS)
  Protected atan.l = PeekL(*gTrigTanToAngle + slopeIdx * 4)
  Protected fineAngle.l = Int(BamFineIndex(BamAdd(atan, #BAM_ANG90)))
  Protected sineVal.l = PeekL(*gTrigSine + fineAngle * 4)
  Protected expectedHyp.l = MR4RefFixedDiv(48 << 16, sineVal)
  MR4Check(hyp = expectedHyp,
           "3-4-5 geometry distance equals independent tantoangle/finesine arithmetic")
EndProcedure

Procedure MR4Test05()
  Protected sineA.l
  Protected sineB.l
  Protected proj.l = 160 << 16
  Protected dist.l = 100 << 16
  Protected expected.l
  Protected out.l = 0
  MR4Begin("MR4-05", "Scale numerator/denominator exact branch and clamp edges")
  TrigSineChecked(1024, @sineA)
  TrigSineChecked(512, @sineB)
  MR4Check(sineA > 0 And sineB > 0, "pinned positive sine entries read")
  expected = MR4RefScale(proj, dist, sineA, sineB)
  MR4Check(WallScaleFromSinesChecked(proj, dist, sineA, sineB, @out) And
           out = expected, "ordinary scale calculation equals independent C formula")
  MR4Check(WallScaleFromSinesChecked(proj, 1, sineA, sineB, @out) And
           out = 64 * 65536, "tiny distance clamps to source maximum 64*FRACUNIT")
  MR4Check(WallScaleFromSinesChecked(1, dist, sineA, sineB, @out) And
           out = 256, "small numerator clamps to source minimum 256")
  expected = MR4RefScale(proj, dist, sineB, sineA)
  MR4Check(WallScaleFromSinesChecked(proj, dist, sineB, sineA, @out) And
           out = expected, "swapped sines match independent numerator/denominator")
EndProcedure

Procedure MR4Test06()
  Protected finalScale.l = 0
  Protected stepVal.l = 0
  Protected expectedSine.l
  Protected expectedScale.l
  Protected out.l = 0
  MR4Begin("MR4-06", "Scale endpoints, stepVal clipping and valid guarded camera")
  MR4Check(WallScaleStepChecked(10, 20, 1000, 2000, @finalScale, @stepVal),
           "two-column scale stepVal succeeds")
  MR4Check(finalScale = 2000 And stepVal = 100, "positive scale stepVal exact")
  MR4Check(WallScaleStepChecked(10, 20, 2000, 1000, @finalScale, @stepVal),
           "negative difference accepted")
  MR4Check(stepVal = -100, "negative scale stepVal truncates to -100")
  MR4Check(WallScaleStepChecked(7, 7, 1234, 9999, @finalScale, @stepVal),
           "single column endpoint accepted")
  MR4Check(finalScale = 1234 And stepVal = 0,
           "single column writes scale1 and zero stepVal")
  finalScale = 55 : stepVal = 66
  MR4Check(WallScaleStepChecked(20, 10, 1000, 2000, @finalScale, @stepVal) = #False,
           "reversed columns rejected")
  MR4Check(finalScale = 55 And stepVal = 66, "invalid range preserves outputs")
  MR4Check(WallScaleStepChecked(0, 10, 2147483647, -2147483648,
                                @finalScale, @stepVal) = #False,
           "signed32 endpoint difference overflow rejected")
  ; Valid guarded angle pair: anglea=$50000000, angleb=$40000000.
  expectedSine = 0
  expectedScale = MR4RefScale(160 << 16, 100 << 16,
                              PeekL(*gTrigSine + ($50000000 >> 19) * 4),
                              PeekL(*gTrigSine + ($40000000 >> 19) * 4))
  MR4Check(WallScaleFromGlobalAngleChecked(0, $10000000, $10000000, 100 << 16,
                                           160 << 16, @out),
           "valid guarded angle pair accepted")
  MR4Check(out = expectedScale, "valid guarded camera scale equals independent formula")
EndProcedure

Procedure MR4Test07()
  Protected selA.CameraSweepSelection
  Protected selB.CameraSweepSelection
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected level.MapLevel
  Protected proj.Projection
  MR4Begin("MR4-07", "Deterministic bounded interior camera selection")
  MR4Check(MR4SelectSessionOpen("mr4_sel07.wad", @p, @t, @f, @c, @level, @proj),
           "synthetic two-room selection WAD opened")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @selA),
           "selection completes on synthetic map")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @selB),
           "second selection completes")
  MR4Check(selA\Magic = selB\Magic And selA\Count = selB\Count And
           selA\X0 = selB\X0 And selA\Y0 = selB\Y0 And
           selA\FixedX0 = selB\FixedX0 And selA\FixedY0 = selB\FixedY0 And
           selA\X1 = selB\X1 And selA\Y1 = selB\Y1,
           "repeated selection is byte-for-byte deterministic")
  MR4Check(selA\Count = 2, "two distinct interior positions selected")
  MR4Check(selA\DistinctSector = 1 And selA\DistinctLeaf = 1 And
           selA\DistinctPosition = 1, "prefers distinct sector/leaf/position")
  MR4Check(selA\MaxLeaves = 64 And selA\MaxCandidatesPerLeaf = 64 And
           selA\MaxCandidateBudget = 4096 And selA\GridStep = 16 And
           selA\MinClearance = 8 And selA\MinRoomHeight = 56,
           "fixed candidate policy bounds published")
  MR4Check(selA\LeavesVisited = 2 And selA\BudgetUsed > 0 And
           selA\BudgetUsed <= 4096 And selA\ValidCandidates >= 2,
           "bounded leaf/budget accounting reasonable")
  MR4Check(selA\X0 = -392 And selA\Y0 = -152 And selA\Leaf0 = 0 And
           selA\Sector0 = 0, "slot0 is first row-major valid left-room lattice point")
  MR4Check(selA\X1 = 72 And selA\Y1 = -152 And selA\Leaf1 = 1 And
           selA\Sector1 = 1, "slot1 is first valid distinct right-room point")
  MR4SelectSessionClose(@p, @t, @f, @c, @level, @proj)
EndProcedure

Procedure MR4Test08()
  Protected sel.CameraSweepSelection
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected level.MapLevel
  Protected proj.Projection
  Protected subFixed.l = 0
  Protected x.l
  Protected y.l
  Protected leaf.l
  Protected numSegs.l
  Protected firstSeg.l
  Protected v1.l
  Protected v2.l
  Protected rawAngle.l
  Protected line.l
  Protected side.l
  Protected offset.l
  Protected vx.l
  Protected vy.l
  Protected vx2.l
  Protected vy2.l
  Protected i.l
  Protected segOk.i
  Protected sector.l
  Protected floorH.l
  Protected ceilH.l
  Protected lightH.l
  MR4Begin("MR4-08", "BSP leaf/sector interior verification of selected points")
  MR4Check(MR4SelectSessionOpen("mr4_sel08.wad", @p, @t, @f, @c, @level, @proj),
           "synthetic selection WAD opened")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel), "selection ran")
  MR4Check(sel\Count = 2, "two slots available")
  For i = 0 To 1
    If i = 0
      x = sel\X0 : y = sel\Y0 : leaf = sel\Leaf0
    Else
      x = sel\X1 : y = sel\Y1 : leaf = sel\Leaf1
    EndIf
    MR4Check(WallPlayerSubsectorChecked(@level, x << 16, y << 16, @subFixed) And
             subFixed = leaf, "slot " + Str(i) + " maps through bounded BSP lookup to same leaf")
    sector = MapLevelGetSubsectorSector(@level, leaf)
    MR4Check(sector >= 0 And MapSectorsGet(@level\Sectors, sector,
                                            @floorH, @ceilH, @lightH, 0, 0),
             "slot " + Str(i) + " sector readable")
    MR4Check(MapSubsectorsGet(@level\Subsectors, leaf, @numSegs, @firstSeg) And
             numSegs = 4, "slot " + Str(i) + " leaf seg range readable")
    segOk = #True
    For line = 0 To numSegs - 1
      If MapSegsGet(@level\Segs, firstSeg + line, @v1, @v2, @rawAngle,
                    @line, @side, @offset) = #False Or
         MapVertexesGet(@level\Vertexes, v1, @vx, @vy) = #False Or
         MapVertexesGet(@level\Vertexes, v2, @vx2, @vy2) = #False
        segOk = #False
        Break
      EndIf
      If CameraSweepPointOnSegSideMap(x, y, vx, vy, vx2, vy2) <> 0
        segOk = #False
      EndIf
      If CameraSweepPointSegDistance(x, y, vx, vy, vx2, vy2) < 8.0
        segOk = #False
      EndIf
    Next
    MR4Check(segOk, "slot " + Str(i) + " independent front-side/clearance check passes")
  Next
  MR4SelectSessionClose(@p, @t, @f, @c, @level, @proj)
EndProcedure

Procedure MR4Test09()
  Protected sel.CameraSweepSelection
  Protected selBad.CameraSweepSelection
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected level.MapLevel
  Protected proj.Projection
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected view.WallView
  MR4Begin("MR4-09", "Checked camera height and rejected room/floor domains")
  MR4Check(WallTexPrepareFixtureDirectory(), "fixture directory ready")
  MR4Check(MR4BuildSelectionWad("mr4_sel09a.wad", 1), "short-room variant WAD built")
  MR4Check(WADOpen(WallTexFixturePath("mr4_sel09a.wad")) And
           WallTexDecodeWallCatalog(@p, @t) And WallTexDecodeWallFlats(@f) And
           WallTexDecodeWallColormap(@c) And MapLevelLoad(#MR4_MapName, @level),
           "short-room map loaded")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel), "short-room selection ran")
  MR4Check(sel\Count = 2 And sel\DistinctSector = 0 And sel\DistinctLeaf = 0 And
           sel\DistinctPosition = 1, "short room rejected, fallback stays in valid room")
  MR4Check(sel\RejectedRoom > 0, "short room candidates counted in rejected-room category")
  MR4Check(sel\Z0 = (0 << 16) + 41 * 65536, "checked view Z is floor + 41 fixed units")
  WADClose() : PNamesReset(@p) : TextureCatalogReset(@t) : FlatCatalogReset(@f)
  ColormapReset(@c) : MapLevelReset(@level)
  MR4Check(MR4BuildSelectionWad("mr4_sel09b.wad", 2), "floor-domain variant WAD built")
  MR4Check(WADOpen(WallTexFixturePath("mr4_sel09b.wad")) And
           WallTexDecodeWallCatalog(@p, @t) And WallTexDecodeWallFlats(@f) And
           WallTexDecodeWallColormap(@c) And MapLevelLoad(#MR4_MapName, @level),
           "floor-domain map loaded")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @selBad), "negative-floor selection ran")
  MR4Check(selBad\Count = 2 And selBad\Sector0 = 0,
           "extreme signed16 floor with valid room height accepted")
  MR4Check(selBad\Z0 = (-32768 << 16) + 41 * 65536,
           "checked fixed view Z at extreme floor equals floor+41 formula")
  MR4Check(MapLevelValidateResources(@level, @f, @t), "selected map resources validate")
  MR4Check(WallRenderPlayerStartView(@level, @view, @thing, @sub, @sector),
           "player start view derived")
  WallViewReset(@view)
  WADClose() : PNamesReset(@p) : TextureCatalogReset(@t) : FlatCatalogReset(@f)
  ColormapReset(@c) : MapLevelReset(@level)
EndProcedure

Procedure MR4Test10()
  MR4Begin("MR4-10", "Boundary/interior helper rejection distinctions")
  MR4Check(CameraSweepPointOnSegSideMap(-392, -152, -64, -160, -400, -160) = 0,
           "interior point is front side of bottom edge")
  MR4Check(CameraSweepPointOnSegSideMap(-392, -160, -64, -160, -400, -160) = 1,
           "point on boundary is rejected as non-front")
  MR4Check(CameraSweepPointSegDistance(-392, -160, -64, -160, -400, -160) < 0.0001,
           "boundary point distance is zero")
  MR4Check(CameraSweepPointSegDistance(-392, -152, -64, -160, -400, -160) >= 7.999999 And
           CameraSweepPointSegDistance(-392, -152, -64, -160, -400, -160) <= 8.000001,
           "interior clearance distance exact 8 map units")
  MR4Check(CameraSweepPointSegDistance(-392, -153, -64, -160, -400, -160) < 8.0,
           "clearance below 8 is detected")
  MR4Check(CameraSweepPointOnSegSideMap(0, 0, -64, -160, -400, -160) = 0,
           "helper is independent of candidate grid")
EndProcedure

Procedure MR4Test11()
  Protected sel.CameraSweepSelection
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected level.MapLevel
  Protected proj.Projection
  Protected classified.l = 0
  MR4Begin("MR4-11", "Selection reset, caps and invalid-call behavior")
  MR4Check(CameraSweepSelectMap(0, 0, 0, @sel) = #False, "null level rejected")
  MR4Check(CameraSweepIsValid(@sel), "failed selection still leaves canonical reset object")
  MR4Check(CameraSweepSelectMap(0, 0, 0, 0) = #False, "null output rejected")
  MR4Check(MR4SelectSessionOpen("mr4_sel11.wad", @p, @t, @f, @c, @level, @proj),
           "selection WAD opened")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel) And
           sel\Magic = $43535750, "selection resets and publishes canonical Magic")
  MR4Check(sel\Count = 2, "selection count bounded to slots")
  classified = sel\ValidCandidates + sel\RejectedTiny + sel\RejectedNotLeaf +
               sel\RejectedSector + sel\RejectedRoom + sel\RejectedFloorDomain +
               sel\RejectedClearance + sel\RejectedStart + sel\RejectedNotInterior
  MR4Check(sel\ValidCandidates > 0 And classified = sel\BudgetUsed,
           "every budgeted candidate is classified once")
  MR4SelectSessionClose(@p, @t, @f, @c, @level, @proj)
EndProcedure

Procedure MR4Test12()
  Protected sel1.CameraSweepSelection
  Protected sel2.CameraSweepSelection
  Protected p.PNamesTable
  Protected t.TextureCatalog
  Protected f.FlatCatalog
  Protected c.ColormapSet
  Protected level.MapLevel
  Protected proj.Projection
  Protected view.WallView
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected hash.q = 0
  Protected hash2.q = 0
  Protected ok12.i = 0
  MR4Begin("MR4-12", "Selected valid interior tuple renders and recovers after failure")
  MR4Check(MR4SelectSessionOpen("mr4_sel12.wad", @p, @t, @f, @c, @level, @proj),
           "selection/render WAD opened")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel1), "pre-render selection ran")
  MR4Check(FrameBufferCreate(@frame, 320, 200), "render target created")
  MR4Check(PlaneRenderResultReset(@result), "render result reset")
  MR4Check(WallViewSetFixed(@view, sel1\FixedX0, sel1\FixedY0, 0, sel1\Z0),
           "selected slot0 tuple installed in view")
  ok12 = PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result)
  If ok12 = #False
    PrintN("  render error: " + PlaneRenderLastError())
  EndIf
  MR4Check(ok12, "selected interior tuple renders successfully")
  MR4Check(result\Ready = 1 And result\Hash = MR4FrameHash(@frame),
           "ready hash equals independent 64000-byte FNV")
  hash = result\Hash
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel2) And
           sel2\X0 = sel1\X0 And sel2\Y0 = sel1\Y0 And
           sel2\FixedX0 = sel1\FixedX0 And sel2\FixedY0 = sel1\FixedY0,
           "selection remains identical after a successful render")
  MR4Check(WallViewSetFixed(@view, sel1\FixedX0 + 1, sel1\FixedY0, 0, sel1\Z0),
           "offset view set for deterministic failure")
  ; Passing an invalid result magic fails transactionally before writes.
  Protected badResult.PlaneRenderResult
  badResult\Magic = $12345678
  MR4Check(MR4FillPattern(@frame), "pattern target installed for rollback")
  MR4Check(PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame,
                            @badResult) = #False, "invalid result rejected")
  MR4Check(MR4PatternIntact(@frame), "invalid result leaves all 64000 target bytes unchanged")
  MR4Check(WallViewSetFixed(@view, sel1\FixedX0, sel1\FixedY0, 0, sel1\Z0),
           "selected tuple restored")
  MR4Check(PlaneRenderFrame(@level, @view, @proj, @f, @t, @c, @frame, @result),
           "recovery render succeeds")
  hash2 = result\Hash
  MR4Check(hash2 = hash, "recovery reproduces selected-tuple frame exactly")
  MR4Check(CameraSweepSelectMap(@level, 200 * 65536, 0, @sel2) And
           sel2\X0 = sel1\X0 And sel2\Y0 = sel1\Y0,
           "selection tuple was never discarded after failures")
  PlaneRenderResultReset(@result)
  FrameBufferReset(@frame)
  WallViewReset(@view)
  MR4SelectSessionClose(@p, @t, @f, @c, @level, @proj)
EndProcedure

; Shared span/coverage setup for MR4-13..16 and MR4-17..18.
Procedure.i MR4InitSpan(*Frame.FrameBuffer, *Flat.FlatImage, *Color.ColormapSet,
                        *Params.PlaneMapParams, *Tally.PlaneDrawTally,
                        *Coverage.Byte, *Producers.Long, *Owners.Long)
  Protected *flatBytes.Byte
  Protected i.i
  If FrameBufferCreate(*Frame, 320, 200) = #False Or
     ColormapReset(*Color) = #False
    ProcedureReturn #False
  EndIf
  FrameBufferClear(*Frame, 0)
  *flatBytes = AllocateMemory(4096)
  If *flatBytes = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*flatBytes, 4096, 11)
  FlatImageReset(*Flat)
  *Flat\Magic = #FLAT_ImageMagic
  *Flat\Width = 64
  *Flat\Height = 64
  *Flat\PixelCount = 4096
  *Flat\Pixels = *flatBytes
  If MR4MakeColormap(*Color) = #False Or PlaneDrawTallyReset(*Tally) = #False
    ProcedureReturn #False
  EndIf
  FillMemory(*Coverage, #MR4_Pixels, 0)
  FillMemory(*Producers, #MR4_Pixels * SizeOf(Long), 0)
  FillMemory(*Owners, 322 * SizeOf(Long), 0)
  *Params\XFrac = 0
  *Params\YFrac = 0
  *Params\XStep = 65536
  *Params\YStep = 0
  *Params\MapIndex = 0
  ProcedureReturn #True
EndProcedure

Procedure MR4Test13()
  Protected frame.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *prods.Long = AllocateMemory(#MR4_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  MR4Begin("MR4-13", "Same-producer closed-door upper/floor and lower/ceiling legal overwrite")
  MR4Check(MR4InitSpan(@frame, @flat, @color, @params, @tally, *cov, *prods, *owners),
           "span scene initialized")
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_ClosedTop)
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  PokeL(*owners + (87 + 1) * SizeOf(Long), 6)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners), "upper/floor same producer accepted")
  MR4Check(PeekA(*cov + 119 * 320 + 87) = #WALLCOVER_None And
           tally\SourceWallOverlaps = 1 And
           tally\SourceWallOverlapsVerified = 1 And
           PeekA(frame\Pixels + 119 * 320 + 87) = 11,
           "legal overwrite clears wall ownership, counts verified overlap and paints plane")
  PokeA(*cov + 130 * 320 + 100, #WALLCOVER_ClosedBottom)
  PokeL(*prods + (130 * 320 + 100) * SizeOf(Long), 9)
  PokeL(*owners + (100 + 1) * SizeOf(Long), 9)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 130, 100, 100,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedBottom,
                            *prods, *owners), "lower/ceiling same producer accepted")
  MR4Check(PeekA(*cov + 130 * 320 + 100) = #WALLCOVER_None And
           tally\SourceWallOverlaps = 2 And
           tally\SourceWallOverlapsVerified = 2 And
           PeekA(frame\Pixels + 130 * 320 + 100) = 11,
           "symmetric lower/ceiling overwrite verified")
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@frame) : ColormapReset(@color)
EndProcedure

Procedure MR4Test14()
  Protected frame.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *prods.Long = AllocateMemory(#MR4_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  MR4Begin("MR4-14", "Ordinary wall and wrong-tier closed-door coverage rejection")
  MR4Check(MR4InitSpan(@frame, @flat, @color, @params, @tally, *cov, *prods, *owners),
           "span scene initialized")
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_Wall)
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  PokeL(*owners + (87 + 1) * SizeOf(Long), 6)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "ordinary wall coverage still rejected even with allowance")
  MR4Check(PeekA(*cov + 119 * 320 + 87) = #WALLCOVER_Wall And
           PeekA(frame\Pixels + 119 * 320 + 87) = 0,
           "rejected wall pixel ownership/byte unchanged")
  PokeA(*cov + 120 * 320 + 88, #WALLCOVER_ClosedTop)
  PokeL(*prods + (120 * 320 + 88) * SizeOf(Long), 6)
  PokeL(*owners + (88 + 1) * SizeOf(Long), 6)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 120, 88, 88,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedBottom,
                            *prods, *owners) = #False,
           "closed top code with bottom allowance rejected")
  PokeA(*cov + 121 * 320 + 89, #WALLCOVER_ClosedBottom)
  PokeL(*prods + (121 * 320 + 89) * SizeOf(Long), 6)
  PokeL(*owners + (89 + 1) * SizeOf(Long), 6)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 121, 89, 89,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "closed bottom code with top allowance rejected")
  MR4Check(FindString(PlaneDrawLastError(), "overlap") > 0 Or
           FindString(PlaneDrawLastError(), "closed-door") > 0,
           "rejection diagnostic explains coverage policy")
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@frame) : ColormapReset(@color)
EndProcedure

Procedure MR4Test15()
  Protected frame.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *prods.Long = AllocateMemory(#MR4_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  MR4Begin("MR4-15", "Unrelated same-type producer must fail closed")
  MR4Check(MR4InitSpan(@frame, @flat, @color, @params, @tally, *cov, *prods, *owners),
           "span scene initialized")
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_ClosedTop)
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  PokeL(*owners + (87 + 1) * SizeOf(Long), 7)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "different producer span of same tier code rejected")
  MR4Check(FindString(PlaneDrawLastError(), "producer mismatch") > 0,
           "diagnostic names producer mismatch")
  MR4Check(PeekA(*cov + 119 * 320 + 87) = #WALLCOVER_ClosedTop And
           PeekA(frame\Pixels + 119 * 320 + 87) = 0 And
           tally\SourceWallOverlaps = 0 And tally\SourceWallOverlapsVerified = 0,
           "failed overlap leaves coverage, pixel and counters untouched")
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@frame) : ColormapReset(@color)
EndProcedure

Procedure MR4Test16()
  Protected frame.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *prods.Long = AllocateMemory(#MR4_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  MR4Begin("MR4-16", "Missing provenance pointers/records fail closed")
  MR4Check(MR4InitSpan(@frame, @flat, @color, @params, @tally, *cov, *prods, *owners),
           "span scene initialized")
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_ClosedTop)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            0, 0) = #False, "missing provenance arrays rejected")
  MR4Check(FindString(PlaneDrawLastError(), "lacks producer provenance") > 0,
           "diagnostic names absent provenance arrays")
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "unset wall producer record rejected")
  MR4Check(FindString(PlaneDrawLastError(), "no recorded producer") > 0,
           "diagnostic names missing wall producer")
  PokeL(*prods + (119 * 320 + 87) * SizeOf(Long), 6)
  MR4Check(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "unset plane band owner rejected")
  MR4Check(FindString(PlaneDrawLastError(), "plane band column") > 0,
           "diagnostic names missing band producer")
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@frame) : ColormapReset(@color)
EndProcedure

Procedure MR4Test17()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected stored.l = 0
  Protected owner.l = 0
  Protected frameBuf.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected pixels.l = 0
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *prods.Long = AllocateMemory(#MR4_Pixels * SizeOf(Long))
  Protected *owners.Long = AllocateMemory(322 * SizeOf(Long))
  MR4Begin("MR4-17", "Merged visplane preserves distinct per-column band producers")
  MR4Check(ProjectionInitClassic(@proj), "projection initialized")
  MR4Check(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1024, #True),
           "provenance-enabled plane frame created")
  MR4Check(PlaneFindPlane(@frame, 0, 41, 192, @plane), "merged visplane created")
  MR4Check(PlaneMarkFloorBand(@frame, plane, 10, -1, 200, 150, @stored, 2) And
           stored = 1, "column 10 marked by producer span 2")
  MR4Check(PlaneMarkFloorBand(@frame, plane, 11, -1, 200, 150, @stored, 5) And
           stored = 1, "column 11 marked by producer span 5")
  MR4Check(PlaneBandOwnerGet(@frame, plane, 10, @owner) And owner = 2,
           "column 10 owner is span 2")
  MR4Check(PlaneBandOwnerGet(@frame, plane, 11, @owner) And owner = 5,
           "column 11 owner is span 5")
  MR4Check(PlaneBandOwnerGet(@frame, plane, 12, @owner) And owner = -1,
           "unmarked column owner is unset -1")
  MR4Check(MR4InitSpan(@frameBuf, @flat, @color, @params, @tally, *cov,
                       *prods, *owners), "span frame initialized")
  ; Use a dedicated owner board for span drawing matching the PlaneFrame owners.
  PokeA(*cov + 151 * 320 + 10, #WALLCOVER_ClosedTop)
  PokeL(*prods + (151 * 320 + 10) * SizeOf(Long), 3)
  PokeL(*owners + (10 + 1) * SizeOf(Long), 3)
  MR4Check(PlaneDrawOneSpan(@frameBuf, *cov, @flat, @color, @params, 151, 10, 10,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners), "column 10 accepts matching producer 3")
  PokeA(*cov + 151 * 320 + 11, #WALLCOVER_ClosedTop)
  PokeL(*prods + (151 * 320 + 11) * SizeOf(Long), 3)
  MR4Check(PlaneDrawOneSpan(@frameBuf, *cov, @flat, @color, @params, 151, 11, 11,
                            @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                            *prods, *owners) = #False,
           "column 11 rejects producer 3 because its owner is span 5")
  FreeMemory(*owners) : FreeMemory(*prods) : FreeMemory(*cov)
  FlatImageReset(@flat) : FrameBufferReset(@frameBuf) : ColormapReset(@color)
  PlaneFrameReset(@frame) : ProjectionReset(@proj)
EndProcedure

Procedure MR4Test18()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected stored.l = 0
  Protected owner.l = 0
  MR4Begin("MR4-18", "Split plane/fragment ordinal owner overwrite and reset")
  MR4Check(ProjectionInitClassic(@proj), "projection initialized")
  MR4Check(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1024, #True),
           "provenance frame created")
  MR4Check(PlaneFindPlane(@frame, 0, 41, 192, @plane), "plane created")
  MR4Check(PlaneMarkCeilingBand(@frame, plane, 20, -1, 200, 60, @stored, 7) And
           PlaneBandOwnerGet(@frame, plane, 20, @owner) And owner = 7,
           "fragment ordinal 7 recorded at column 20")
  MR4Check(PlaneMarkCeilingBand(@frame, plane, 21, -1, 200, 60, @stored, 7) And
           PlaneBandOwnerGet(@frame, plane, 21, @owner) And owner = 7,
           "same fragment 7 recorded at column 21")
  MR4Check(PlaneMarkFloorBand(@frame, plane, 20, -1, 200, 120, @stored, 9) And
           PlaneBandOwnerGet(@frame, plane, 20, @owner) And owner = 9,
           "later fragment ordinal 9 overwrites column 20 owner")
  MR4Check(PlaneBandOwnerGet(@frame, plane, 21, @owner) And owner = 7,
           "column 21 retains its original fragment 7 owner")
  MR4Check(PlaneMarkFloorBand(@frame, plane, 22, -1, 200, 120, @stored, -1) = #False,
           "invalid producer span rejected when provenance enabled")
  MR4Check(FindString(PlanesLastError(), "producer span") > 0,
           "invalid producer diagnostic names producer span")
  MR4Check(PlaneFrameReset(@frame), "provenance frame reset")
  MR4Check(PlaneFrameReset(@frame), "second reset idempotent")
  MR4Check(frame\Owners = 0 And frame\OwnerBytes = 0 And frame\ProvenanceEnabled = 0,
           "owner board and bytes cleared on reset")
  ProjectionReset(@proj)
EndProcedure

Procedure MR4Test19()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected ownerBytes.q
  MR4Begin("MR4-19", "Bounded lazy provenance owner allocation and reset")
  MR4Check(ProjectionInitClassic(@proj), "projection initialized")
  MR4Check(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1024),
           "legacy frame begins without provenance")
  MR4Check(frame\ProvenanceEnabled = 0 And frame\Owners = 0 And
           frame\OwnerBytes = 0 And frame\Allocations = 3,
           "legacy frame allocates no owner board")
  MR4Check(PlaneFrameEnableProvenance(@frame), "provenance enabled lazily")
  ownerBytes = 1024 * 322 * 4
  MR4Check(frame\ProvenanceEnabled = 1 And frame\Owners <> 0 And
           frame\OwnerBytes = ownerBytes And frame\Allocations = 4,
           "owner board exactly 1,318,912 bytes and one allocation")
  MR4Check(frame\OwnerBytes <= #PLANE_MaxOwnerBytes, "owner bytes within checked cap")
  MR4Check(PlaneFrameEnableProvenance(@frame) And frame\Allocations = 4,
           "second enable is idempotent with no extra allocation")
  MR4Check(PlaneFrameReset(@frame) And PlaneFrameReset(@frame),
           "provenance frame reset twice cleanly")
  MR4Check(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1024, 2) = #False,
           "non-0/1 provenance flag rejected")
  MR4Check(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 0) = #False,
           "visplane cap 0 rejected")
  ProjectionReset(@proj)
EndProcedure

Procedure MR4Test20()
  Protected trace.PlaneOverlapTrace
  Protected rec.PlaneOverlapRecord
  Protected got.PlaneOverlapRecord
  Protected count.l = 0
  Protected capacity.l = 0
  Protected allocs.l = 0
  Protected i.l
  MR4Begin("MR4-20", "Bounded provenance overlap trace capacity and validation")
  FillMemory(@trace, Int(SizeOf(PlaneOverlapTrace)), 0)
  MR4Check(PlaneOverlapTraceReset(0) = #False, "null trace reset rejected")
  MR4Check(PlaneOverlapTraceBegin(@trace, 0) = #False, "capacity 0 rejected")
  MR4Check(PlaneOverlapTraceBegin(@trace, #PLANE_DRAW_MaxOverlapRecords + 1) = #False,
           "capacity above cap rejected")
  MR4Check(PlaneOverlapTraceBegin(@trace, 8), "bounded trace capacity 8 allocated")
  MR4Check(PlaneOverlapTraceGetStats(@trace, @count, @capacity, @allocs) And
           count = 0 And capacity = 8 And allocs = 1,
           "trace stats initial exact")
  rec\X = 1 : rec\Y = 2 : rec\WallSpanIndex = 3 : rec\PlaneBandSpan = 3
  rec\PlaneIndex = 1 : rec\PlaneHeight = 0 : rec\PlaneFlatPic = 5
  rec\PlaneLight = 100 : rec\PlaneIsFloor = 1
  rec\MarkedTop = 0 : rec\MarkedBottom = 199
  rec\CoverageCode = #WALLCOVER_ClosedTop
  MR4Check(PlaneOverlapTraceAdd(@trace, 1, 2, 3, 3, 1, 0, 5, 100, 1, 0, 199,
                                #WALLCOVER_ClosedTop), "valid overlap record added")
  MR4Check(PlaneOverlapTraceGet(@trace, 0, @got) And got\X = 1 And got\Y = 2 And
           got\WallSpanIndex = 3 And got\CoverageCode = #WALLCOVER_ClosedTop,
           "added record readable with exact fields")
  MR4Check(PlaneOverlapTraceAdd(@trace, 320, 2, 3, 3, 1, 0, 5, 100, 1, 0, 199,
                                #WALLCOVER_ClosedTop) = #False,
           "out-of-frame x rejected")
  For i = 1 To 7
    MR4Check(PlaneOverlapTraceAdd(@trace, i, 2, 3, 3, 1, 0, 5, 100, 1, 0, 199,
                                  #WALLCOVER_ClosedTop), "record " + Str(i) + " added")
  Next
  MR4Check(PlaneOverlapTraceAdd(@trace, 8, 2, 3, 3, 1, 0, 5, 100, 1, 0, 199,
                                #WALLCOVER_ClosedTop) = #False,
           "ninth record exceeds bounded capacity")
  MR4Check(FindString(PlaneDrawLastError(), "budget") > 0,
           "capacity diagnostic names budget")
  MR4Check(PlaneOverlapTraceGet(@trace, 8, @got) = #False,
           "out-of-range trace record read rejected")
  MR4Check(PlaneOverlapTraceReset(@trace) And trace\Ready = 0, "trace reset releases records")
  MR4Check(PlaneOverlapTraceReset(@trace), "trace reset idempotent")
  FillMemory(@trace, Int(SizeOf(PlaneOverlapTrace)), 0)
EndProcedure

Procedure MR4Test21()
  Protected frame.FrameBuffer
  Protected tally.MaskedDrawTally
  Protected entry.MaskedTextureEntry
  Protected column.MaskedColumnSource
  Protected post.MaskedPost
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected *data.Byte = AllocateMemory(32)
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *expected.Byte = AllocateMemory(#MR4_Pixels)
  Protected clamps.l = 0
  Protected i.i
  Protected mism.i = 0
  MR4Begin("MR4-21", "Masked frac/iscale boundary and safe payload clamp")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200), "frame created")
  MR4Check(MaskedDrawTallyReset(@tally), "masked tally reset")
  For i = 0 To 8
    PokeA(*data + i, 101 + i)
  Next
  FillMemory(*cov, #MR4_Pixels, 0)
  post\TopDelta = 0 : post\Length = 9 : post\DataOffset = 0
  MR4Check(MR4MaskedEntryInit(@entry, @column, @post, *data, 1, 9), "entry initialized")
  MR4Check(MR4RefMaskedColumn(*expected, *data, 0, 9, 65536, 100 << 16, 40, @clamps) And
           clamps = 0, "independent replay predicts zero clamps at exact boundary")
  FrameBufferClear(@frame, 0)
  MR4Check(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 65536,
                            100 << 16, 0, -1, 200, 40, *cov, @tally),
           "valid boundary masked column draws")
  MR4Check(tally\OutOfPostSamples = 0 And tally\Writes = 9 And tally\PostRows = 9,
           "boundary column writes nine rows with zero clamps")
  For i = 0 To 8
    If PeekA(frame\Pixels + i * 320 + 40) <> PeekA(*expected + i * 320 + 40)
      mism + 1
    EndIf
  Next
  MR4Check(mism = 0 And PeekA(frame\Pixels + 8 * 320 + 40) = 109,
           "all boundary row bytes equal independent replay, last sample length-1")
  ; E1M6-known class: scale 40960, topdelta 55, length 9, texturemid 1507328.
  MaskedDrawTallyReset(@tally)
  FrameBufferClear(@frame, 0)
  PokeA(*cov + 0, 0)
  post\TopDelta = 55 : post\Length = 9 : post\DataOffset = 0
  MR4MaskedEntryInit(@entry, @column, @post, *data, 1, 9)
  MR4Check(MR4RefMaskedColumn(*expected, *data, 55, 9, 40960, 1507328, 0, @clamps) And
           clamps = 1, "independent replay predicts one row-120 clamp")
  MR4Check(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 40960,
                            1507328, 0, -1, 200, 0, *cov, @tally),
           "out-of-post masked column draws bounded")
  MR4Check(tally\OutOfPostSamples = clamps And tally\OutOfPostRecordCount = 1,
           "production clamp count and bounded record count match oracle")
  MR4Check(PeekA(frame\Pixels + 120 * 320 + 0) = PeekA(*data + 8),
           "row 120 clamps to payload[length-1] byte 9")
  MR4Check(tally\OutOfPostRecords[0]\Y = 120 And
           tally\OutOfPostRecords[0]\TopDelta = 55 And
           tally\OutOfPostRecords[0]\Length = 9 And
           tally\OutOfPostRecords[0]\Frac = -12 And
           tally\OutOfPostRecords[0]\Row128 = 127 And
           tally\OutOfPostRecords[0]\Sample = 8 And
           tally\OutOfPostRecords[0]\IScale = 104857 And
           tally\OutOfPostRecords[0]\SourceByte = 109 And
           tally\OutOfPostRecords[0]\MappedByte = 109,
           "bounded inline diagnostic record matches independent E1M6 class")
  FreeMemory(*expected) : FreeMemory(*cov) : FreeMemory(*data)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure MR4Test22()
  Protected frame.FrameBuffer
  Protected tally.MaskedDrawTally
  Protected entry.MaskedTextureEntry
  Protected column.MaskedColumnSource
  Protected Dim posts.MaskedPost(2)
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected *data.Byte = AllocateMemory(8)
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected *expected.Byte = AllocateMemory(#MR4_Pixels)
  Protected clamps.l = 0
  Protected i.i
  MR4Begin("MR4-22", "Masked adjacent/empty/malformed posts and palette 0/255 opacity")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200) And MaskedDrawTallyReset(@tally),
           "frame/tally ready")
  PokeA(*data + 0, 0) : PokeA(*data + 1, 255)
  PokeA(*data + 2, 1) : PokeA(*data + 3, 255)
  posts(0)\TopDelta = 0 : posts(0)\Length = 2 : posts(0)\DataOffset = 0
  posts(1)\TopDelta = 2 : posts(1)\Length = 2 : posts(1)\DataOffset = 2
  posts(2)\TopDelta = 5 : posts(2)\Length = 0 : posts(2)\DataOffset = 4
  MR4MaskedEntryInit(@entry, @column, @posts(0), *data, 3, 4)
  FrameBufferClear(@frame, 77)
  FillMemory(*cov, #MR4_Pixels, 0)
  ; Independent replay of post 0 and adjacent post 1 at scale 65536.
  MR4Check(MR4RefMaskedColumn(*expected, *data, 0, 2, 65536, 131072, 60, @clamps),
           "independent replay post 0")
  MR4Check(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 65536,
                            131072, 0, -1, 200, 60, *cov, @tally),
           "adjacent/empty masked posts draw")
  MR4Check(tally\Posts = 3 And tally\Writes = 4 And tally\UniquePixels = 4,
           "three posts counted including one skipped zero-length post")
  MR4Check(PeekA(frame\Pixels + 98 * 320 + 60) = 0 And
           PeekA(frame\Pixels + 99 * 320 + 60) = 255,
           "palette indices 0 and 255 are opaque written bytes in source order")
  MR4Check(PeekA(*cov + 98 * 320 + 60) = 1 And PeekA(*cov + 99 * 320 + 60) = 1,
           "palette index 0 also marks overlay coverage")
  MR4Check(PeekA(frame\Pixels + 100 * 320 + 60) = 1 And
           PeekA(frame\Pixels + 101 * 320 + 60) = 1,
           "adjacent post resets post-relative sampling as expected")
  ; Truncated payload: post 0 asks for offset 1 while DataBytes is 1.
  MaskedDrawTallyReset(@tally)
  FrameBufferClear(@frame, 0)
  FillMemory(*cov, #MR4_Pixels, 0)
  MR4MaskedEntryInit(@entry, @column, @posts(0), *data, 3, 1)
  MR4Check(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 65536,
                            131072, 0, -1, 200, 60, *cov, @tally) = #False,
           "truncated post payload rejected")
  MR4Check(FindString(MaskedDrawLastError(), "payload") > 0,
           "malformed payload diagnostic names payload")
  FreeMemory(*expected) : FreeMemory(*cov) : FreeMemory(*data)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure.i MR4SpriteContext(*Context.SpriteDrawContext)
  Protected x.l
  FillMemory(*Context, Int(SizeOf(SpriteDrawContext)), 0)
  *Context\Magic = #SPRITEDRAW_Magic
  *Context\Ready = 1
  For x = 0 To 319
    *Context\ClipTop[x] = -1
    *Context\ClipBot[x] = 200
  Next
  ProcedureReturn #True
EndProcedure

Procedure MR4Test23()
  Protected frame.FrameBuffer
  Protected entry.SpritePatchEntry
  Protected column.MaskedColumnSource
  Protected post.MaskedPost
  Protected context.SpriteDrawContext
  Protected tally.SpriteDrawTally
  Protected rec.SpriteVisRecord
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected *data.Byte = AllocateMemory(16)
  Protected *overlay.Byte = AllocateMemory(#MR4_Pixels)
  Protected *expected.Byte = AllocateMemory(#MR4_Pixels)
  Protected clamps.l = 0
  Protected rows.l = 0
  Protected firstY.l = 0
  Protected firstRow128.l = 0
  Protected firstSample.l = 0
  Protected firstSource.l = 0
  Protected i.i
  Protected mism.i = 0
  MR4Begin("MR4-23", "Sprite frac/xiscale boundary and bounded out-of-post clamp")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200) And MR4SpriteContext(@context) And
           SpriteDrawTallyReset(@tally), "frame/context/tally ready")
  For i = 0 To 8
    PokeA(*data + i, 101 + i)
  Next
  post\TopDelta = 0 : post\Length = 9 : post\DataOffset = 0
  MR4Check(MR4SpriteEntryInit(@entry, @column, @post, *data, 1, 9, 1, 9, 1),
           "sprite patch entry initialized")
  FillMemory(@rec, Int(SizeOf(SpriteVisRecord)), 0)
  rec\PatchWadIndex = 1 : rec\PatchSlot = 0 : rec\ThingOrdinal = 44
  rec\X1 = 10 : rec\X2 = 10 : rec\Scale = 65536
  rec\TextureMid = 100 << 16 : rec\StartFrac = 0 : rec\Xiscale = 65536
  rec\Width = 1 : rec\Height = 9 : rec\MapIndex = 0 : rec\ScaleIndex = 47
  rec\Fullbright = 1 : rec\Rotation = 1
  FillMemory(*overlay, #MR4_Pixels, 0)
  FrameBufferClear(@frame, 0)
  MR4Check(MR4RefSpriteFrame(*expected, *data, 0, 9, 65536, 100 << 16,
                             65536, 10, 10, 0, 1, @clamps, @rows,
                             @firstY, @firstRow128, @firstSample, @firstSource),
           "independent sprite replay boundary")
  MR4Check(clamps = 0 And rows = 9, "unit-xiscale boundary predicts nine valid rows")
  MR4Check(SpriteDrawVisSprite(@rec, @entry, 0, @frame, @table, @color,
                               *overlay, @tally, @context, 0),
           "sprite boundary draws")
  MR4Check(tally\OutOfPostSamples = 0 And tally\Writes = 9 And
           tally\FullbrightPixels = 9 and tally\FuzzPixels = 0,
           "boundary sprite tally exact including fullbright count")
  For i = 0 To 8
    If PeekA(frame\Pixels + i * 320 + 10) <> PeekA(*expected + i * 320 + 10)
      mism + 1
    EndIf
  Next
  MR4Check(mism = 0, "all nine boundary sprite pixels equal independent replay")
  ; Magnified row stepping with absolute Xiscale 131072 triggers safe clamps.
  SpriteDrawTallyReset(@tally)
  FillMemory(*overlay, #MR4_Pixels, 0)
  FrameBufferClear(@frame, 0)
  rec\StartFrac = 0 : rec\Xiscale = 131072
  MR4Check(MR4RefSpriteFrame(*expected, *data, 0, 9, 65536, 100 << 16,
                             131072, 10, 10, 0, 1, @clamps, @rows,
                             @firstY, @firstRow128, @firstSample, @firstSource) And
           clamps > 0, "independent replay predicts clamps for 2x xiscale")
  MR4Check(SpriteDrawVisSprite(@rec, @entry, 0, @frame, @table, @color,
                               *overlay, @tally, @context, 0),
           "out-of-post sprite draws bounded")
  MR4Check(tally\OutOfPostSamples = clamps And tally\Writes = rows,
           "sprite clamp count matches independent replay")
  MR4Check(tally\OutOfPostRecordCount = clamps And clamps <= 16,
           "inline sprite diagnostic records bounded and complete")
  MR4Check(tally\OutOfPostRecords[0]\Y = firstY And
           tally\OutOfPostRecords[0]\Row128 = firstRow128 And
           tally\OutOfPostRecords[0]\Sample = 8 And
           tally\OutOfPostRecords[0]\Length = 9 And
           tally\OutOfPostRecords[0]\SourceByte = 109 And
           tally\OutOfPostRecords[0]\MappedByte = 109 And
           tally\OutOfPostRecords[0]\ThingOrdinal = 44 And
           tally\OutOfPostRecords[0]\PatchWadIndex = 1,
           "first sprite diagnostic record equals independent replay fields")
  For i = 0 To 8
    If PeekA(frame\Pixels + i * 320 + 10) <> PeekA(*expected + i * 320 + 10)
      mism + 1
    EndIf
  Next
  MR4Check(mism = 0, "all clamped sprite rows equal bounded payload replay")
  FreeMemory(*expected) : FreeMemory(*overlay) : FreeMemory(*data)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure MR4Test24()
  Protected frame.FrameBuffer
  Protected entry.SpritePatchEntry
  Protected column.MaskedColumnSource
  Protected Dim posts.MaskedPost(2)
  Protected context.SpriteDrawContext
  Protected tally.SpriteDrawTally
  Protected rec.SpriteVisRecord
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected *data.Byte = AllocateMemory(8)
  Protected *overlay.Byte = AllocateMemory(#MR4_Pixels)
  Protected clamps.l = 0
  Protected rows.l = 0
  Protected firstY.l = 0
  Protected firstRow128.l = 0
  Protected firstSample.l = 0
  Protected firstSource.l = 0
  MR4Begin("MR4-24", "Sprite adjacent/empty/malformed posts and 0/255 opacity")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200) And MR4SpriteContext(@context) And
           SpriteDrawTallyReset(@tally), "frame/context/tally ready")
  PokeA(*data + 0, 0) : PokeA(*data + 1, 255)
  PokeA(*data + 2, 1) : PokeA(*data + 3, 255)
  posts(0)\TopDelta = 0 : posts(0)\Length = 2 : posts(0)\DataOffset = 0
  posts(1)\TopDelta = 2 : posts(1)\Length = 2 : posts(1)\DataOffset = 2
  posts(2)\TopDelta = 5 : posts(2)\Length = 0 : posts(2)\DataOffset = 4
  MR4SpriteEntryInit(@entry, @column, @posts(0), *data, 3, 4, 1, 9, 1)
  FillMemory(@rec, Int(SizeOf(SpriteVisRecord)), 0)
  rec\PatchWadIndex = 1 : rec\ThingOrdinal = 44
  rec\X1 = 10 : rec\X2 = 10 : rec\Scale = 65536
  rec\TextureMid = 131072 : rec\StartFrac = 0 : rec\Xiscale = 65536
  rec\Width = 1 : rec\Height = 9 : rec\MapIndex = 0 : rec\ScaleIndex = 47
  rec\Rotation = 1
  FillMemory(*overlay, #MR4_Pixels, 0)
  FrameBufferClear(@frame, 77)
  MR4Check(SpriteDrawVisSprite(@rec, @entry, 0, @frame, @table, @color,
                               *overlay, @tally, @context, 0),
           "adjacent and empty sprite posts draw")
  MR4Check(tally\Posts = 3 And tally\EmptyPosts = 1 And tally\Posts >= 3,
           "three posts counted, including zero-length empty post")
  MR4Check(tally\OutOfPostSamples = 0, "adjacent posts sample without clamps")
  MR4Check(PeekA(frame\Pixels + 98 * 320 + 10) = 0 And
           PeekA(frame\Pixels + 99 * 320 + 10) = 255,
           "indices 0 and 255 are opaque sprite bytes")
  MR4Check(PeekA(*overlay + 98 * 320 + 10) = 1 And
           PeekA(*overlay + 99 * 320 + 10) = 1,
           "index 0 writes overlay mask too")
  ; Truncated payload: first post reads offset 1 with DataBytes=1.
  SpriteDrawTallyReset(@tally)
  FillMemory(*overlay, #MR4_Pixels, 0)
  FrameBufferClear(@frame, 0)
  MR4SpriteEntryInit(@entry, @column, @posts(0), *data, 3, 1, 1, 9, 1)
  MR4Check(SpriteDrawVisSprite(@rec, @entry, 0, @frame, @table, @color,
                               *overlay, @tally, @context, 0) = #False,
           "truncated sprite post payload rejected")
  MR4Check(FindString(SpriteDrawLastError(), "payload") > 0,
           "sprite malformed diagnostic names payload")
  FreeMemory(*overlay) : FreeMemory(*data)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure MR4Test25()
  Protected frame.FrameBuffer
  Protected entry.SpritePatchEntry
  Protected column.MaskedColumnSource
  Protected post.MaskedPost
  Protected context.SpriteDrawContext
  Protected tally.SpriteDrawTally
  Protected probe.SpriteFuzzProbe
  Protected rec.SpriteVisRecord
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected *data.Byte = AllocateMemory(2)
  Protected *overlay.Byte = AllocateMemory(#MR4_Pixels)
  Protected *work.Byte = AllocateMemory(#MR4_Pixels)
  Protected i.l
  Protected row.l
  Protected x.l
  Protected offset.l
  Protected neighbor.l
  Protected expectedByte.l
  Protected mism.l = 0
  Protected phaseCheck.l
  Dim offsets.l(49)
  Protected ok.i = #True
  MR4Begin("MR4-25", "Fuzz ordered neighbour writes, phase wrap and PSprite continuation")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200) And MR4SpriteContext(@context) And
           SpriteDrawTallyReset(@tally), "frame/context/tally ready")
  PokeA(*data, 0)
  post\TopDelta = 0 : post\Length = 10 : post\DataOffset = 0
  MR4SpriteEntryInit(@entry, @column, @post, *data, 1, 1, 1, 16, 1)
  FillMemory(@rec, Int(SizeOf(SpriteVisRecord)), 0)
  rec\PatchWadIndex = 1 : rec\ThingOrdinal = 7
  rec\X1 = 10 : rec\X2 = 10 : rec\Scale = 65536
  rec\TextureMid = 100 << 16 : rec\StartFrac = 0 : rec\Xiscale = 65536
  rec\Width = 1 : rec\Height = 16 : rec\MapIndex = 6 : rec\ScaleIndex = 47
  rec\Shadow = 1 : rec\Rotation = 1
  ; Literal independent copy of the original 50-entry fuzz offset table.
  offsets(0)=320 : offsets(1)=-320 : offsets(2)=320 : offsets(3)=-320
  offsets(4)=320 : offsets(5)=320 : offsets(6)=-320 : offsets(7)=320
  offsets(8)=320 : offsets(9)=-320 : offsets(10)=320 : offsets(11)=320
  offsets(12)=320 : offsets(13)=-320 : offsets(14)=320 : offsets(15)=320
  offsets(16)=320 : offsets(17)=-320 : offsets(18)=-320 : offsets(19)=-320
  offsets(20)=-320 : offsets(21)=320 : offsets(22)=-320 : offsets(23)=-320
  offsets(24)=320 : offsets(25)=320 : offsets(26)=320 : offsets(27)=320
  offsets(28)=-320 : offsets(29)=320 : offsets(30)=-320 : offsets(31)=320
  offsets(32)=320 : offsets(33)=-320 : offsets(34)=-320 : offsets(35)=320
  offsets(36)=320 : offsets(37)=-320 : offsets(38)=-320 : offsets(39)=-320
  offsets(40)=-320 : offsets(41)=320 : offsets(42)=320 : offsets(43)=320
  offsets(44)=320 : offsets(45)=-320 : offsets(46)=320 : offsets(47)=320
  offsets(48)=-320 : offsets(49)=320
  For i = 0 To #MR4_Pixels - 1
    PokeA(*work + i, (i * 17 + (i >> 8) * 5 + 23) & 255)
  Next
  CopyMemory(*work, frame\Pixels, #MR4_Pixels)
  FillMemory(*overlay, #MR4_Pixels, 0)
  SpriteDrawTallyReset(@tally)
  tally\FuzzPos = 7
  SpriteFuzzProbeInit(@probe)
  MR4Check(SpriteDrawVisSprite(@rec, @entry, 6, @frame, @table, @color,
                               *overlay, @tally, @context, @probe),
           "fuzz sprite draws")
  MR4Check(tally\FuzzPixels = 9 And tally\FuzzPos = 16,
           "fuzz writes 9 rows and advances phase 7->16")
  MR4Check(probe\Count = 9, "fuzz probe captured all ordered writes")
  For i = 0 To probe\Count - 1
    row = probe\Entries[i]\Y
    x = probe\Entries[i]\X
    phaseCheck = (7 + i) % 50
    offset = offsets(phaseCheck)
    neighbor = PeekA(*work + row * 320 + x + offset)
    expectedByte = (neighbor + 54) & 255
    If probe\Entries[i]\Phase <> phaseCheck Or
       probe\Entries[i]\NeighborOffset <> offset Or
       probe\Entries[i]\NeighborByte <> neighbor Or
       probe\Entries[i]\WrittenByte <> expectedByte Or
       probe\Entries[i]\X <> 10 Or probe\Entries[i]\Y <> row
      ok = #False
    EndIf
    PokeA(*work + row * 320 + x, expectedByte)
  Next
  MR4Check(ok, "ordered probe matches independent table/colour/neighbour replay")
  For i = 0 To #MR4_Pixels - 1
    If PeekA(frame\Pixels + i) <> PeekA(*work + i)
      mism + 1
    EndIf
  Next
  MR4Check(mism = 0, "full frame equals independent ordered read-after-write replay")
  ; PSprite continuity through synthetic scene with world phase 13.
  MR4Check(PSpriteTestSceneOpen(0, 0, 0, 1, 0), "synthetic PSprite scene opens")
  MR4Check(PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, 0, 0, 0,
                                       0, 0, 0, 129) And
           PSpriteTestSceneBuildModel(), "invisibility diagnostic model builds")
  MR4Check(PSpriteTestSceneDraw(13), "PSprite fuzz draw at world phase 13")
  MR4Check(gPSpriteTestScene\Draw\FuzzStart = 13 And
           gPSpriteTestScene\Draw\Weapon\FuzzPixels > 0 And
           gPSpriteTestScene\Draw\FuzzEnd = (13 + gPSpriteTestScene\Draw\Weapon\FuzzPixels) % 50,
           "PSprite phase continues from world phase 13 exactly")
  MR4Check(PSpriteTestSceneDraw(13) And gPSpriteTestScene\Draw\FuzzStart = 13,
           "repeated deterministic phase input stable")
  PSpriteTestSceneClose()
  FreeMemory(*work) : FreeMemory(*overlay) : FreeMemory(*data)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure MR4Test26()
  Protected frame.FrameBuffer
  MR4Begin("MR4-26", "Normal/fullbright/fixed-map/invisibility precedence and map32 rejection")
  MR4Check(PSpriteTestSceneOpen(0, 0, 0, 1, 1), "PSprite synthetic scene opens")
  MR4Check(MR4ConfigurePSprite(1, 1, 0, 1, 128, 0, 0, 0, 0),
           "dim sector override model builds")
  MR4Check(gPSpriteTestScene\Model\LightNum = 8 And
           gPSpriteTestScene\Model\Weapon\LightMap > 0,
           "normal lighting selects nonzero map for dim light row")
  MR4Check(gPSpriteTestScene\Model\Flash\LightMap = 0 And
           gPSpriteTestScene\Model\Flash\Fullbright <> 0,
           "fullbright flash resolves COLORMAP map 0")
  MR4Check(MR4ConfigurePSprite(1, 1, 0, 0, 0, 0, 1, 3, 0),
           "fixed-colormap model builds")
  MR4Check(gPSpriteTestScene\Model\Weapon\LightMap = 3 And
           gPSpriteTestScene\Model\Flash\LightMap = 3,
           "fixed map 3 precedes normal/fullbright selection")
  MR4Check(MR4ConfigurePSprite(1, 1, 0, 0, 0, 0, 1, 3, 129),
           "invisibility plus fixed-colormap model builds")
  MR4Check(gPSpriteTestScene\Model\FuzzActive = 1 And
           gPSpriteTestScene\Model\Weapon\Shadow = 1 And
           gPSpriteTestScene\Model\Weapon\LightMap = 6 And
           gPSpriteTestScene\Model\Flash\LightMap = 6,
           "invisibility fuzz map 6 precedes fixed map and fullbright")
  MR4Check(PSpriteTestSceneDraw(0) And gPSpriteTestScene\Draw\Weapon\FuzzPixels > 0,
           "fuzz layer actually writes pixels through production draw")
  MR4Check(PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, 0, 0, 0,
                                       0, 1, 32, 0) = #False,
           "special powerup fixed map 32+ explicitly rejected")
  MR4Check(PSpriteConfigSetDiagnostics(@gPSpriteTestScene\PSpriteConfig, 0, 0, 0,
                                       0, 0, 0, 128) And
           PSpriteTestSceneBuildModel() And gPSpriteTestScene\Model\FuzzActive = 0,
           "invisibility boundary 128 does not activate fuzz")
  MR4Check(PSpriteTestSceneDraw(0), "boundary draw succeeds")
  PSpriteTestSceneClose()
EndProcedure

Procedure MR4Test27()
  Protected i.i
  Protected changedOutside.l = 0
  MR4Begin("MR4-27", "Screen-only weapon overlay preserves non-overlay bytes")
  MR4Check(PSpriteTestSceneOpen(0, 0, 0, 1, 0), "PSprite scene opens")
  MR4Check(MR4ConfigurePSprite(1, 0, 0, 0, 0, 0, 0, 0, 0), "pistol model builds")
  MR4Check(PSpriteTestSceneDraw(), "overlay draw succeeds")
  MR4Check(gPSpriteTestScene\Draw\Weapon\Writes > 0 And
           gPSpriteTestScene\Draw\OutsideDiff = 0 And
           gPSpriteTestScene\Draw\MaskErrors = 0,
           "screen-only weapon writes inside mask with zero outside differences")
  For i = 0 To #MR4_Pixels - 1
    If PeekA(gPSpriteTestScene\Frame\Pixels + i) <> PeekA(gPSpriteTestScene\BaseCopy + i) And
       PeekA(gPSpriteTestScene\WeaponMask + i) = 0
      changedOutside + 1
    EndIf
  Next
  MR4Check(changedOutside = 0, "every changed frame byte is covered by weapon mask")
  MR4Check(PeekA(gPSpriteTestScene\WeaponMask + 0) = 0 And
           PeekA(gPSpriteTestScene\WeaponMask + 199 * 320) = 0,
           "screen clip does not invent writes outside canonical bounds")
  PSpriteTestSceneClose()
EndProcedure

Procedure MR4Test28()
  Protected frame.FrameBuffer
  Protected ds.DrawSegFrame
  Protected *rec.DrawSegRecord
  Protected maskedCache.MaskedTextureCache
  Protected entry.MaskedTextureEntry
  Protected column.MaskedColumnSource
  Protected post.MaskedPost
  Protected *data.Byte = AllocateMemory(8)
  Protected *cov.Byte = AllocateMemory(#MR4_Pixels)
  Protected table.WallScalelightTable
  Protected color.ColormapSet
  Protected tally.MaskedDrawTally
  Protected *records.DrawSegRecord
  Protected *cells.Long
  Protected *pending.Byte
  Protected i.l
  Protected x.l
  Protected ok.i
  MR4Begin("MR4-28", "Masked partial/final range consumption and skip semantics")
  MR4Check(MR4MakeColormap(@color) And MR4MakeTable(@table, 0), "colormap/table ready")
  MR4Check(FrameBufferCreate(@frame, 320, 200), "frame created")
  FrameBufferClear(@frame, 0)
  FillMemory(*cov, #MR4_Pixels, 0)
  For i = 0 To 3
    PokeA(*data + i, 10 + i)
  Next
  post\TopDelta = 0 : post\Length = 4 : post\DataOffset = 0
  MR4MaskedEntryInit(@entry, @column, @post, *data, 1, 4)
  FillMemory(@maskedCache, Int(SizeOf(MaskedTextureCache)), 0)
  maskedCache\Magic = #MASKEDCACHE_Magic
  maskedCache\Ready = 1
  maskedCache\Count = 1
  maskedCache\Capacity = 1
  maskedCache\Entries = @entry
  FillMemory(@ds, Int(SizeOf(DrawSegFrame)), 0)
  *records = AllocateMemory(Int(SizeOf(DrawSegRecord)))
  *cells = AllocateMemory(30 * SizeOf(Long))
  *pending = AllocateMemory(5)
  FillMemory(*records, Int(SizeOf(DrawSegRecord)), 0)
  FillMemory(*cells, 30 * SizeOf(Long), 0)
  FillMemory(*pending, 5, 0)
  ds\Magic = #DRAWSEGS_Magic
  ds\Ready = 1
  ds\Count = 1
  ds\Capacity = 1
  ds\Records = *records
  ds\ClipCells = *cells
  ds\ClipCapacity = 30
  ds\ClipUsed = 30
  ds\Pending = *pending
  ds\PendingCapacity = 5
  ds\PendingUsed = 5
  ds\MaskedRecords = 1
  ds\MaskedCells = 5
  ds\CapturedColumns = 5
  ds\ConsumedColumns = 0
  ds\PendingColumns = 5
  *rec = ds\Records
  *rec\FirstX = 100 : *rec\LastX = 104
  *rec\Scale1 = 65536 : *rec\Scale2 = 65536 : *rec\ScaleStep = 0
  *rec\TopClipKind = #DRAWSEGS_ClipSnapshot : *rec\TopClipOffset = 0
  *rec\BottomClipKind = #DRAWSEGS_ClipSnapshot : *rec\BottomClipOffset = 5
  *rec\Masked = 1 : *rec\MaskedCacheSlot = 0
  *rec\MaskedColumnOffset = 10 : *rec\MaskedPendingOffset = 0
  *rec\MaskedColumnCount = 5
  *rec\MaskedWidth = 1 : *rec\MaskedWidthMask = 0 : *rec\MaskedHeight = 128
  *rec\MaskedTextureMid = 100 << 16 : *rec\LightNum = 0 : *rec\Complete = 1
  For i = 0 To 4
    PokeL(*cells + i * SizeOf(Long), -1)
    PokeL(*cells + (5 + i) * SizeOf(Long), 200)
    PokeL(*cells + (10 + i) * SizeOf(Long), i)
    PokeA(*pending + i, #DRAWSEGS_PendingColumn)
  Next
  MR4Check(MaskedDrawTallyReset(@tally), "masked tally reset")
  ok = MaskedRenderSegRange(@ds, 0, 100, 102, @frame, @maskedCache, @table,
                            @color, *cov, @tally)
  MR4Check(ok, "partial range 100..102 succeeds")
  MR4Check(ds\PendingColumns = 2 And ds\ConsumedColumns = 3 And
           tally\ProcessedColumns = 3, "partial range consumes three pending columns")
  ok = MaskedRenderSegRange(@ds, 0, 101, 104, @frame, @maskedCache, @table,
                            @color, *cov, @tally)
  MR4Check(ok, "overlapping partial/final range 101..104 succeeds")
  MR4Check(ds\PendingColumns = 0 And ds\ConsumedColumns = 5 And
           tally\SkippedConsumed = 2 And tally\ProcessedColumns = 5,
           "consumed columns skipped exactly once; all five consumed")
  ok = MaskedRenderSegRange(@ds, 0, 100, 104, @frame, @maskedCache, @table,
                            @color, *cov, @tally)
  MR4Check(ok And ds\PendingColumns = 0 And tally\SkippedConsumed = 7 And
           tally\Writes = tally\PostRows,
           "repeated full range only skips consumed columns, no duplicate writes")
  MR4Check(MR4FrameHash(@frame) <> 0, "final frame has deterministic bytes")
  FreeMemory(*pending) : FreeMemory(*cells) : FreeMemory(*records)
  FreeMemory(*data) : FreeMemory(*cov)
  FrameBufferReset(@frame) : WallScalelightTableReset(@table) : ColormapReset(@color)
EndProcedure

Procedure MR4Test29()
  Protected eff.l = 0
  Protected raw.l = 0
  Protected tm128.l = 0
  Protected tm96.l = 0
  Protected tmDefault128.l = 0
  Protected tmDefault96.l = 0
  MR4Begin("MR4-29", "Animation raw/effective IDs and masked pegging asymmetry")
  MR4Check(MR4OpenAnim(0), "synthetic animation scene opens")
  raw = TextureCatalogFindName(@gMR4Scene\C, "DBRAIN1")
  MR4Check(raw > 0, "raw masked texture DBRAIN1 present")
  ; Explicit t=0 maps DBRAIN1 -> DBRAIN2; t=8 maps it -> DBRAIN3.
  Protected frameA.PicAnimFrame
  Protected cfgA.PicAnimConfig
  MR4Check(PicAnimConfigInit(@cfgA, #True, 0) And
           PicAnimFrameBuild(@frameA, @cfgA, @gMR4Scene\C, @gMR4Scene\F),
           "t0 animation snapshot built")
  MR4Check(PicAnimTextureIndex(@frameA, raw, @eff) And eff <> raw And
           TextureCatalogDisplayName(@gMR4Scene\C, eff) = "DBRAIN2",
           "t0 raw DBRAIN1 maps to effective DBRAIN2")
  PicAnimFrameReset(@frameA)
  MR4Check(PicAnimConfigInit(@cfgA, #True, 8) And
           PicAnimFrameBuild(@frameA, @cfgA, @gMR4Scene\C, @gMR4Scene\F),
           "t8 animation snapshot built")
  MR4Check(PicAnimTextureIndex(@frameA, raw, @eff) And
           TextureCatalogDisplayName(@gMR4Scene\C, eff) = "DBRAIN3",
           "t8 raw DBRAIN1 maps to effective DBRAIN3")
  PicAnimFrameReset(@frameA)
  ; Masked ceiling-based default is independent of effective height; explicit
  ; DONTPEGBOTTOM uses effective height 128 vs 96, delta -2097152.
  MR4Check(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                       41 << 16, 128 << 16, 0, 0, @tmDefault128) And
           WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                       41 << 16, 96 << 16, 0, 0, @tmDefault96),
           "default ceiling pegging computed for both heights")
  MR4Check(tmDefault128 = (96 - 41) << 16 And tmDefault96 = (96 - 41) << 16,
           "ceiling-based masked mid is identical for 128 and 96 effective height")
  MR4Check(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                       41 << 16, 128 << 16, 0,
                                       #MAP_ML_DONTPEGBOTTOM, @tm128) And
           WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                       41 << 16, 96 << 16, 0,
                                       #MAP_ML_DONTPEGBOTTOM, @tm96),
           "DONTPEGBOTTOM computed for effective heights 128 and 96")
  MR4Check(tm128 = (32 + 128 - 41) << 16 And tm96 = (32 + 96 - 41) << 16 And
           tm96 - tm128 = -2097152,
           "effective-height bottom peg differs by exact -2097152 delta")
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test30()
  Protected frame.PicAnimFrame
  Protected config.PicAnimConfig
  Protected eff.l = 0
  Protected eff2.l = 0
  Protected hash0.q = 0
  Protected hash8.q = 0
  Protected hash0b.q = 0
  Protected rawT.l
  Protected rawF.l
  Protected expected.l
  MR4Begin("MR4-30", "Animation identity, explicit t0, period and phase hashes")
  MR4Check(MR4OpenAnim(0), "synthetic animation scene opens")
  MR4Check(AnimSupportFrame(@gMR4Scene, #False, 0, @frame, @config), "disabled snapshot")
  rawT = TextureCatalogFindName(@gMR4Scene\C, "BFALL1")
  rawF = FlatCatalogFindName(@gMR4Scene\F, "NUKAGE1")
  MR4Check(rawT > 0 And rawF >= 0, "raw animated texture/flat IDs present")
  MR4Check(PicAnimTextureIndex(@frame, rawT, @eff) And eff = rawT And
           PicAnimFlatIndex(@frame, rawF, @eff2) And eff2 = rawF,
           "disabled animation is exact identity")
  PicAnimFrameReset(@frame)
  ; Independent P_UpdateSpecials formula: base + ((t/speed + absoluteIndex)%n).
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 0, @frame, @config), "enabled t0 snapshot")
  expected = rawT + ((0 / 8 + rawT) % 4)
  MR4Check(PicAnimTextureIndex(@frame, rawT, @eff) And eff = expected,
           "t0 mapping equals independent P_UpdateSpecials formula")
  MR4Check(eff <> rawT, "explicit t0 differs from disabled identity")
  MR4Check(PicAnimTextureIndex(@frame, rawT, @eff2), "t0 mapping readable")
  PicAnimFrameReset(@frame)
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 32, @frame, @config) And
           PicAnimTextureIndex(@frame, rawT, @eff2),
           "t32 snapshot for 4-frame speed-8 texture cycle")
  MR4Check(eff2 = expected, "texture cycle repeats after its 32-tic period")
  PicAnimFrameReset(@frame)
  expected = rawF + ((0 / 8 + rawF) % 3)
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 0, @frame, @config) And
           PicAnimFlatIndex(@frame, rawF, @eff), "flat t0 mapping")
  MR4Check(eff = expected, "flat t0 mapping equals independent formula")
  PicAnimFrameReset(@frame)
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 24, @frame, @config) And
           PicAnimFlatIndex(@frame, rawF, @eff2),
           "flat t24 snapshot for 3-frame speed-8 cycle")
  MR4Check(eff2 = expected, "flat cycle repeats after its 24-tic period")
  PicAnimFrameReset(@frame)
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hash0, @frame, @config), "full overlay t0 renders")
  MR4Check(MR4RenderFull(#True, 8, #True, #True, #True, #True, 0, 0,
                         @hash8, @frame, @config), "full overlay t8 renders")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hash0b, @frame, @config), "full overlay t0 repeats")
  MR4Check(hash0b = hash0 And hash0 <> hash8,
           "t0 repeat byte-identical and t8 distinct")
  MR4Check(gMR4Scene\Result\AnimEnabled = 1 And
           gMR4Scene\Result\SpanCount > 0,
           "animation result publishes enabled flag and stable geometry")
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test31()
  Protected frame.PicAnimFrame
  Protected config.PicAnimConfig
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected hashI.q = 0
  Protected bytesCopy = AllocateMemory(#MR4_Pixels)
  MR4Begin("MR4-31", "Animation A-B-A exact frame bytes and disabled overlay parity")
  MR4Check(bytesCopy <> 0, "frame copy buffer allocated")
  MR4Check(MR4OpenAnim(0), "synthetic animation scene opens")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hashA, @frame, @config), "A t0 renders")
  CopyMemory(gMR4Scene\Target\Pixels, bytesCopy, #MR4_Pixels)
  MR4Check(MR4RenderFull(#True, 8, #True, #True, #True, #True, 0, 0,
                         @hashB, @frame, @config), "B t8 renders")
  MR4Check(hashB <> hashA, "B differs from A")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hashC, @frame, @config), "A rerender")
  MR4Check(hashC = hashA, "A-B-A hash returns exactly")
  MR4Check(MR4BytesEqual(bytesCopy, gMR4Scene\Target\Pixels),
           "A-B-A all 64000 bytes identical")
  MR4Check(MR4RenderFull(#False, 0, #True, #True, #True, #True, 0, 0,
                         @hashI, @frame, @config), "disabled overlay renders")
  MR4Check(hashI <> hashA, "disabled identity differs from explicit t0 overlay")
  MR4Check(gMR4Scene\Result\AnimEnabled = 0, "disabled mode publishes AnimEnabled=0")
  FrameBufferCreate(@gMR4Scene\Target, 320, 200)
  FreeMemory(bytesCopy)
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test32()
  Protected numPics.l = 0
  Protected config.PicAnimConfig
  Protected frame.PicAnimFrame
  Protected texCycles.l = 0
  Protected flatCycles.l = 0
  Protected skipped.l = 0
  Protected overlapEntries.l = 0
  Protected enabled.l = 0
  Protected levelTime.l = 0
  Protected texMapped.l = 0
  Protected texChanged.l = 0
  Protected flatMapped.l = 0
  Protected flatChanged.l = 0
  Protected allocCount.l = 0
  Protected tableBytes.q = 0
  Protected peakBytes.q = 0
  Protected tableHash.q = 0
  Protected cfg.PicAnimConfig
  MR4Begin("MR4-32", "Animation resource bounds, invalid configs and ownership")
  MR4Check(PicAnimConfigInit(@config, 2, 0) = #False, "enabled=2 rejected")
  MR4Check(PicAnimConfigInit(@config, #True, -1) = #False, "negative leveltime rejected")
  MR4Check(PicAnimConfigInit(@config, #True, 2147483647), "max leveltime accepted")
  MR4Check(PicAnimConfigInit(@config, #False, 0) And PicAnimConfigIsValid(@config),
           "disabled config valid")
  MR4Check(PicAnimCycleRangeChecked(4, 7, 8, 10, #True, @numPics) And numPics = 4,
           "valid texture cycle range reports four pictures")
  MR4Check(PicAnimCycleRangeChecked(0, 3, 8, 10, #True, @numPics) = #False And
           FindString(PicAnimLastError(), "NoTexture") > 0,
           "texture cycle containing catalog index 0 rejected")
  MR4Check(PicAnimCycleRangeChecked(0, 2, 8, 10, #False, @numPics) And numPics = 3,
           "flat cycle index 0 is valid")
  MR4Check(PicAnimCycleRangeChecked(4, 4, 8, 10, #True, @numPics) = #False,
           "single-picture cycle rejected")
  MR4Check(PicAnimCycleRangeChecked(4, 11, 8, 10, #True, @numPics) = #False,
           "cycle exceeding catalog count rejected")
  MR4Check(PicAnimCycleRangeChecked(4, 7, 0, 10, #True, @numPics) = #False,
           "zero speed rejected")
  MR4Check(PicAnimCycleRangeChecked(-1, 2, 8, 10, #False, @numPics) = #False,
           "negative base rejected")
  MR4Check(MR4OpenAnim(0), "synthetic animation scene opens")
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 0, @frame, @cfg), "frame build for bounds")
  MR4Check(PicAnimGetStats(@frame, @enabled, @levelTime, @texCycles,
                           @flatCycles, @skipped, @overlapEntries,
                           @texMapped, @texChanged, @flatMapped, @flatChanged,
                           @allocCount, @tableBytes, @peakBytes, @tableHash),
           "frame stats readable")
  MR4Check(enabled = 1 And texCycles = 4 And flatCycles = 1 And
           texMapped > 0 And flatMapped > 0,
           "four texture cycles and one flat cycle resolved with mapped rows")
  MR4Check(frame\TableBytes > 0 And frame\TableBytes <= #PICANIM_MaxTableBytes And
           frame\Allocations <= 8,
           "translation table bytes/allocations bounded")
  MR4Check(PicAnimFrameReset(@frame) And PicAnimFrameReset(@frame),
           "frame reset idempotent")
  FillMemory(@frame, Int(SizeOf(PicAnimFrame)), 0)
  frame\Magic = $12345678
  MR4Check(PicAnimFrameReset(@frame) = #False, "foreign frame magic not freed")
  FillMemory(@frame, Int(SizeOf(PicAnimFrame)), 0)
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test33()
  Protected *palBytes.Byte = AllocateMemory(768)
  Protected pal.PaletteSet
  Protected frame.FrameBuffer
  Protected *rgba.Byte = AllocateMemory(960 * 600 * 4)
  Protected expectedR.i
  Protected expectedG.i
  Protected expectedB.i
  Protected idx.i
  Protected x.i
  Protected y.i
  Protected mism.i = 0
  Protected i.i
  MR4Begin("MR4-33", "Independent asymmetric index-to-RGB 3x nearest comparison")
  MR4Check(*palBytes <> 0 And *rgba <> 0, "palette/frame/scale buffers allocated")
  For i = 0 To 255
    PokeA(*palBytes + i * 3, (i * 3 + 5) & 255)
    PokeA(*palBytes + i * 3 + 1, (i * 5 + 7) & 255)
    PokeA(*palBytes + i * 3 + 2, (i * 11 + 13) & 255)
  Next
  PokeA(*palBytes + 0, 1) : PokeA(*palBytes + 1, 2) : PokeA(*palBytes + 2, 3)
  PokeA(*palBytes + 255 * 3, 250) : PokeA(*palBytes + 255 * 3 + 1, 240)
  PokeA(*palBytes + 255 * 3 + 2, 230)
  Pal.PaletteSet
  FillMemory(@pal, Int(SizeOf(PaletteSet)), 0)
  MR4Check(PaletteDecode(*palBytes, 768, @pal), "synthetic palette decoded")
  MR4Check(FrameBufferCreate(@frame, 320, 200), "canonical frame created")
  For y = 0 To 199
    For x = 0 To 319
      idx = (x * 7 + y * 13 + (x / 3) * 29 + (y / 5) * 31) & 255
      PokeA(frame\Pixels + y * 320 + x, idx)
    Next
  Next
  PokeA(frame\Pixels + 0, 0)
  PokeA(frame\Pixels + 319, 255)
  PokeA(frame\Pixels + 199 * 320, 255)
  PokeA(frame\Pixels + 199 * 320 + 319, 0)
  MR4Check(FrameBufferScaleNearestRGBA(@frame, @pal, 0, 3, *rgba, 960 * 600 * 4),
           "production scale 3 conversion succeeds")
  For y = 0 To 599
    For x = 0 To 959
      idx = PeekA(frame\Pixels + (y / 3) * 320 + (x / 3))
      expectedR = PeekA(*palBytes + idx * 3)
      expectedG = PeekA(*palBytes + idx * 3 + 1)
      expectedB = PeekA(*palBytes + idx * 3 + 2)
      i = (y * 960 + x) * 4
      If PeekA(*rgba + i) <> expectedR Or PeekA(*rgba + i + 1) <> expectedG Or
         PeekA(*rgba + i + 2) <> expectedB Or PeekA(*rgba + i + 3) <> 255
        mism + 1
      EndIf
    Next
  Next
  MR4Check(mism = 0, "all 576000 scaled pixels equal independent palette formula")
  MR4Check(PeekA(*rgba + 0) = 1 And PeekA(*rgba + 1) = 2 And PeekA(*rgba + 2) = 3,
           "palette index 0 corner RGB exact opaque")
  i = (599 * 960 + 959) * 4
  MR4Check(PeekA(*rgba + i) = 1 And PeekA(*rgba + i + 1) = 2 And
           PeekA(*rgba + i + 2) = 3, "opposite index 0 corner exact")
  i = (0 * 960 + 959) * 4
  MR4Check(PeekA(*rgba + i) = 250 And PeekA(*rgba + i + 1) = 240 And
           PeekA(*rgba + i + 2) = 230, "palette index 255 corner RGB exact")
  MR4Check(FrameBufferScaleNearestRGBA(@frame, @pal, 0, 16, *rgba, 10) = #False,
           "undersized scaled capacity rejected")
  FreeMemory(*rgba) : FrameBufferReset(@frame) : PaletteReset(@pal)
  FreeMemory(*palBytes)
EndProcedure

Procedure MR4Test34()
  Protected image.i
  Protected *rgba.Byte = AllocateMemory(64 * 32 * 4)
  Protected *expected.Byte = AllocateMemory(64 * 32 * 4)
  Protected x.i
  Protected y.i
  Protected i.i
  Protected mism.i = 0
  Protected format.i
  Protected pitch.i
  Protected supported.i = #False
  Protected baseFormat.i = 0
  Protected color.l
  MR4Begin("MR4-34", "RGB upload format/pitch/readback comparison")
  MR4Check(*rgba <> 0 And *expected <> 0, "upload buffers allocated")
  For y = 0 To 31
    For x = 0 To 63
      i = (y * 64 + x) * 4
      PokeA(*rgba + i, (x * 5 + y * 3 + 1) & 255)
      PokeA(*rgba + i + 1, (x * 7 + y * 11 + 2) & 255)
      PokeA(*rgba + i + 2, (x * 13 + y * 17 + 3) & 255)
      PokeA(*rgba + i + 3, 255)
      PokeA(*expected + i, (x * 5 + y * 3 + 1) & 255)
      PokeA(*expected + i + 1, (x * 7 + y * 11 + 2) & 255)
      PokeA(*expected + i + 2, (x * 13 + y * 17 + 3) & 255)
    Next
  Next
  MR4Check(VideoUploadRGBA(0, 64, 32, 1) = #False, "null RGBA upload rejected")
  image = CreateImage(#PB_Any, 64, 32, 32)
  MR4Check(image <> 0, "headless PB image created")
  If image <> 0
    MR4Check(VideoUploadRGBA(*rgba, 64, 32, image), "VideoUploadRGBA succeeds")
    If StartDrawing(ImageOutput(image)) <> 0
      format = DrawingBufferPixelFormat()
      pitch = DrawingBufferPitch()
      baseFormat = format & ~#PB_PixelFormat_ReversedY
      supported = Bool(baseFormat = #PB_PixelFormat_32Bits_RGB Or baseFormat = #PB_PixelFormat_32Bits_BGR Or baseFormat = #PB_PixelFormat_24Bits_RGB Or baseFormat = #PB_PixelFormat_24Bits_BGR)
      MR4Check(pitch >= 64 * 3, "drawing buffer pitch covers image row bytes")
      MR4Check(supported, "drawing buffer pixel format is one of supported 24/32 RGB/BGR")
      For y = 0 To 31
        For x = 0 To 63
          i = (y * 64 + x) * 4
          ; Point returns cross-format RGB drawing coordinate colour, so this
          ; readback independently checks orientation and channel order.
          color = Point(x, y)
          If Red(color) <> PeekA(*expected + i) Or
             Green(color) <> PeekA(*expected + i + 1) Or
             Blue(color) <> PeekA(*expected + i + 2)
            mism + 1
          EndIf
        Next
      Next
      StopDrawing()
      MR4Check(mism = 0, "all 2048 uploaded pixels equal expected RGB readback")
      PrintN("  upload format=" + Str(format) + " pitch=" + Str(pitch) +
             " supported=" + Str(supported))
    Else
      MR4Check(#False, "StartDrawing image output for readback")
    EndIf
    FreeImage(image)
  EndIf
  FreeMemory(*expected) : FreeMemory(*rgba)
EndProcedure

Procedure.q MR4FrameHashFromBytes(*Bytes.Byte)
  Protected hash.q = -3750763034362895579
  Protected i.i
  For i = 0 To #MR4_Pixels - 1
    hash = hash ! PeekA(*Bytes + i)
    hash = hash * 1099511628211
  Next
  ProcedureReturn hash
EndProcedure

Procedure MR4Test35()
  Protected path.s
  Protected *data.Byte = AllocateMemory(#MR4_Pixels)
  Protected *readData.Byte = AllocateMemory(#MR4_Pixels)
  Protected written.q = 0
  Protected hash.q = 0
  Protected i.i
  Protected file.i
  Protected readCount.i
  Protected ok.i
  MR4Begin("MR4-35", "Headless raw frame output exact bytes and hash")
  MR4Check(WallTexPrepareFixtureDirectory(), "fixture directory ready")
  path = WallTexFixturePath("mr4 frame out 35.bin")
  DeleteFile(path)
  MR4Check(*data <> 0 And *readData <> 0, "raw buffers allocated")
  For i = 0 To #MR4_Pixels - 1
    PokeA(*data + i, (i * 37 + (i >> 8) * 11 + $5A) & $FF)
    hash = hash ! PeekA(*data + i)
    hash = hash * 1099511628211
  Next
  MR4Check(FrameOutputWriteExclusive(path, *data, #MR4_Pixels, @written),
           "raw capture written to path with spaces")
  MR4Check(written = #MR4_Pixels And FileSize(path) = #MR4_Pixels,
           "capture file has exactly 64000 bytes")
  file = ReadFile(#PB_Any, path)
  MR4Check(file <> 0, "capture file reopens")
  If file <> 0
    readCount = ReadData(file, *readData, #MR4_Pixels)
    CloseFile(file)
    MR4Check(readCount = #MR4_Pixels And MR4BytesEqual(*readData, *data),
             "file bytes equal final raw indexed frame without header/banner")
    hash = -3750763034362895579
    For i = 0 To #MR4_Pixels - 1
      hash = hash ! PeekA(*readData + i)
      hash = hash * 1099511628211
    Next
    MR4Check(hash = MR4FrameHashFromBytes(*readData), "independent raw hash consistent")
    MR4Check(hash = 7123181282155065125, "known synthetic captured raw hash exact")
  EndIf
  FreeMemory(*readData) : FreeMemory(*data)
  DeleteFile(path)
EndProcedure

Procedure MR4Test36()
  Protected path.s
  Protected existing.s
  Protected parent.s
  Protected *data.Byte = AllocateMemory(#MR4_Pixels)
  Protected written.q = 0
  Protected i.i
  Protected file.i
  MR4Begin("MR4-36", "Output no-overwrite and failure cleanup contract")
  MR4Check(WallTexPrepareFixtureDirectory(), "fixture directory ready")
  path = WallTexFixturePath("mr4 frame out 36.bin")
  existing = WallTexFixturePath("mr4 existing sentinel.bin")
  DeleteFile(path)
  DeleteFile(existing)
  MR4Check(*data <> 0, "raw buffer allocated")
  For i = 0 To #MR4_Pixels - 1
    PokeA(*data + i, i & 255)
  Next
  MR4Check(FrameOutputWriteExclusive(path, *data, #MR4_Pixels, @written),
           "initial frame capture written")
  For i = 0 To #MR4_Pixels - 1
    PokeA(*data + i, (255 - (i & 255)) & 255)
  Next
  written = 123
  MR4Check(FrameOutputWriteExclusive(path, *data, #MR4_Pixels, @written) = #False,
           "attempt to overwrite existing capture rejected")
  MR4Check(written = 123 And FileSize(path) = #MR4_Pixels,
           "failed overwrite leaves destination size and out-written untouched")
  ; Create a small sentinel via PureBasic file API.
  file = CreateFile(#PB_Any, existing)
  MR4Check(file <> 0, "sentinel file created")
  If file <> 0
    WriteString(file, "KEEP")
    CloseFile(file)
  EndIf
  MR4Check(FrameOutputWriteExclusive(existing, *data, #MR4_Pixels, @written) = #False,
           "existing non-capture file also protected")
  MR4Check(FileSize(existing) = 4, "sentinel file unchanged")
  DeleteFile(existing)
  MR4Check(FrameOutputWriteExclusive("", *data, #MR4_Pixels, @written) = #False,
           "empty destination rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("missing-parent\\x.bin"),
                                     *data, #MR4_Pixels, @written) = #False,
           "missing parent directory rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("trailing\\"), *data,
                                     #MR4_Pixels, @written) = #False,
           "trailing separator directory path rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath(""), *data, #MR4_Pixels,
                                     @written) = #False, "existing directory rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("parents-file.bin"),
                                     *data, #MR4_Pixels, @written), "parent test file created")
  parent = WallTexFixturePath("parents-file.bin")
  MR4Check(FrameOutputWriteExclusive(parent + "\\child.bin", *data, #MR4_Pixels,
                                     @written) = #False, "file used as parent rejected")
  DeleteFile(parent)
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("zero.bin"), *data, 0,
                                     @written) = #False, "zero byte count rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("over.bin"), *data,
                                     #FRAMEOUTPUT_MaxBytes + 1, @written) = #False,
           "byte count above cap rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("null.bin"), 0,
                                     #MR4_Pixels, @written) = #False,
           "null pixel source rejected")
  MR4Check(FrameOutputWriteExclusive(WallTexFixturePath("nullout.bin"), *data,
                                     #MR4_Pixels, 0) = #False,
           "null written output rejected")
  MR4Check(FileSize(WallTexFixturePath("zero.bin")) = -1 And
           FileSize(WallTexFixturePath("over.bin")) = -1 And
           FileSize(WallTexFixturePath("null.bin")) = -1,
           "rejected writes create no output files")
  DeleteFile(path)
  FreeMemory(*data)
  DeleteFile(existing)
EndProcedure

Procedure MR4Test37()
  Protected fb.FrameBuffer
  Protected pal.PaletteSet
  Protected res.PlaneRenderResult
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected frame2.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hash.q = 0
  Protected hash2.q = 0
  MR4Begin("MR4-37", "Canonical reset/ownership and bounded allocation ledger")
  FillMemory(@pal, Int(SizeOf(PaletteSet)), 0)
  FillMemory(@fb, Int(SizeOf(FrameBuffer)), 0)
  FillMemory(@res, Int(SizeOf(PlaneRenderResult)), 0)
  FillMemory(@frame2, Int(SizeOf(PicAnimFrame)), 0)
  MR4Check(FrameBufferReset(@fb) And FrameBufferReset(@fb), "empty framebuffer reset idempotent")
  MR4Check(FrameBufferCreate(@fb, 320, 200) And FrameBufferReset(@fb) And
           fb\Pixels = 0, "framebuffer release clears owned pixels")
  MR4Check(PaletteReset(@pal) And PaletteReset(@pal), "palette reset idempotent")
  MR4Check(PlaneRenderResultReset(@res) And PlaneRenderResultReset(@res) And
           res\Ready = 0 And res\Plans = 0, "result reset idempotent and empty")
  FillMemory(@res, Int(SizeOf(PlaneRenderResult)), 0)
  res\Magic = $13572468
  MR4Check(PlaneRenderResultReset(@res) = #False, "foreign result magic not freed")
  FillMemory(@res, Int(SizeOf(PlaneRenderResult)), 0)
  PlaneRenderResultReset(@res)
  MR4Check(MR4OpenAnim(0), "animation scene opens for ledger")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hash, @frame2, @cfg), "full pipeline render succeeds")
  MR4Check(gMR4Scene\Result\Allocations > 0 And gMR4Scene\Result\Allocations < 100000,
           "total allocations positive and bounded")
  MR4Check(gMR4Scene\Result\MaskedBaseCopyBytes = #PLANERENDER_CoverageBytes And
           gMR4Scene\Result\CoverageAllocations = 1,
           "coverage allocation bytes/counters exact")
  MR4Check(gMR4Scene\Result\PSpriteCachePeakBytes < 134217728 And
           gMR4Scene\Result\SpriteWorkBytes < 134217728,
           "sprite/PSprite work byte budgets bounded")
  Protected firstAlloc.l = gMR4Scene\Result\Allocations
  MR4Check(MR4RenderFull(#True, 8, #True, #True, #True, #True, 0, 0,
                         @hash2, @frame2, @cfg), "repeat render succeeds")
  MR4Check(gMR4Scene\Result\Allocations = firstAlloc,
           "identical warm frame allocation count returns to baseline")
  MR4Check(PicAnimFrameReset(@frame2) And PicAnimFrameReset(@frame2),
           "animation frame reset idempotent")
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test38()
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected trace.PlaneSpanTrace
  Protected stage.l
  Protected kind.l
  Protected ok.i
  Protected failedCount.l = 0
  Protected hash.q = 0
  MR4Begin("MR4-38", "Injected stage rollback preserves 64000 bytes and metadata")
  MR4Check(MR4OpenAnim(0), "animation scene opens")
  MR4Check(AnimSupportFrame(@gMR4Scene, #True, 0, @frame, @cfg),
           "valid animation snapshot built")
  For kind = 0 To 2
    If kind = 0
      For stage = 1 To 2
        gMR4Scene\Masked\TestFailureStage = stage
        gMR4Scene\SpriteCfg\TestFailureStage = 0
        gMR4Scene\PSpriteCfg\TestFailureStage = 0
        MR4Check(MR4FillPattern(@gMR4Scene\Target), "pattern setup masked stage")
        PlaneSpanTraceReset(@trace)
        PlaneSpanTraceBegin(@trace, 1000)
        ok = PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View,
                              @gMR4Scene\Projection, @gMR4Scene\F,
                              @gMR4Scene\C, @gMR4Scene\Cm, @gMR4Scene\Target,
                              @gMR4Scene\Result, #True, @trace,
                              @gMR4Scene\Sky, @gMR4Scene\Masked, 0, 0,
                              @frame)
        MR4Check(ok = #False, "masked stage " + Str(stage) + " fails")
        MR4Check(MR4PatternIntact(@gMR4Scene\Target), "all 64000 bytes preserved masked stage")
        MR4Check(gMR4Scene\Result\Ready = 0 And gMR4Scene\Result\Plans = 0 And
                 gMR4Scene\Result\Hash = 0, "no partial result published masked stage")
        MR4Check(FindString(PlaneRenderLastError(), "injected failure") > 0,
                 "masked stage diagnostic names injection")
        MR4Check(PlaneSpanTraceReset(@trace) And trace\Ready = 0,
                 "caller trace reset contract")
        failedCount + 1
      Next
    ElseIf kind = 1
      For stage = 1 To 5
        gMR4Scene\Masked\TestFailureStage = 0
        gMR4Scene\SpriteCfg\TestFailureStage = stage
        gMR4Scene\PSpriteCfg\TestFailureStage = 0
        MR4Check(MR4FillPattern(@gMR4Scene\Target), "pattern setup sprite stage")
        ok = PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View,
                              @gMR4Scene\Projection, @gMR4Scene\F,
                              @gMR4Scene\C, @gMR4Scene\Cm, @gMR4Scene\Target,
                              @gMR4Scene\Result, #True, 0,
                              @gMR4Scene\Sky, @gMR4Scene\Masked,
                              @gMR4Scene\SpriteCfg, @gMR4Scene\PSpriteCfg,
                              @frame)
        MR4Check(ok = #False, "sprite stage " + Str(stage) + " fails")
        MR4Check(MR4PatternIntact(@gMR4Scene\Target), "all 64000 bytes preserved sprite stage")
        MR4Check(gMR4Scene\Result\Ready = 0 And gMR4Scene\Result\Plans = 0,
                 "no partial result published sprite stage")
        failedCount + 1
      Next
    Else
      For stage = 6 To 9
        gMR4Scene\Masked\TestFailureStage = 0
        gMR4Scene\SpriteCfg\TestFailureStage = 0
        PSpriteConfigInit(@gMR4Scene\PSpriteCfg, 1, 1, @gMR4Scene\Sprites)
        gMR4Scene\PSpriteCfg\TestFailureStage = stage
        MR4Check(MR4FillPattern(@gMR4Scene\Target), "pattern setup PSprite stage")
        ok = PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View,
                              @gMR4Scene\Projection, @gMR4Scene\F,
                              @gMR4Scene\C, @gMR4Scene\Cm, @gMR4Scene\Target,
                              @gMR4Scene\Result, #True, 0,
                              @gMR4Scene\Sky, @gMR4Scene\Masked,
                              @gMR4Scene\SpriteCfg, @gMR4Scene\PSpriteCfg,
                              @frame)
        MR4Check(ok = #False, "PSprite stage " + Str(stage) + " fails")
        MR4Check(MR4PatternIntact(@gMR4Scene\Target), "all 64000 bytes preserved PSprite stage")
        MR4Check(gMR4Scene\Result\Ready = 0 And gMR4Scene\Result\Plans = 0 And
                 gMR4Scene\Result\PSpriteWeaponWrites = 0 And
                 gMR4Scene\Result\PSpriteFlashWrites = 0,
                 "PSprite failure publishes no partial counters/metadata")
        failedCount + 1
      Next
    EndIf
  Next
  gMR4Scene\Masked\TestFailureStage = 0
  gMR4Scene\SpriteCfg\TestFailureStage = 0
  gMR4Scene\PSpriteCfg\TestFailureStage = 0
  MR4Check(failedCount = 11, "all 11 representative failure stages executed")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hash, @frame, @cfg), "recovery render after all failures")
  MR4Check(gMR4Scene\Result\Ready = 1 And gMR4Scene\Result\Hash = hash,
           "recovery result ready with canonical hash")
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test39()
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashC.q = 0
  Protected copyA = AllocateMemory(#MR4_Pixels)
  Protected i.l
  MR4Begin("MR4-39", "Failure recovery interleaved with A-B-A byte identity")
  MR4Check(copyA <> 0, "copy buffer allocated")
  MR4Check(MR4OpenAnim(0), "animation scene opens")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hashA, @frame, @cfg), "baseline A renders")
  CopyMemory(gMR4Scene\Target\Pixels, copyA, #MR4_Pixels)
  For i = 1 To 10
    MR4Check(MR4FillPattern(gMR4Scene\Target), "pattern target setup iteration " + Str(i))
    gMR4Scene\SpriteCfg\TestFailureStage = 4
    MR4Check(PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View,
                              @gMR4Scene\Projection, @gMR4Scene\F,
                              @gMR4Scene\C, @gMR4Scene\Cm, @gMR4Scene\Target,
                              @gMR4Scene\Result, #True, 0, @gMR4Scene\Sky,
                              @gMR4Scene\Masked, @gMR4Scene\SpriteCfg,
                              @gMR4Scene\PSpriteCfg, @frame) = #False,
             "injected failure iteration " + Str(i))
    MR4Check(MR4PatternIntact(@gMR4Scene\Target), "pattern intact iteration " + Str(i))
    gMR4Scene\SpriteCfg\TestFailureStage = 0
    MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                           @hashC, @frame, @cfg), "recovery A iteration " + Str(i))
    MR4Check(hashC = hashA And MR4BytesEqual(copyA, gMR4Scene\Target\Pixels),
             "recovered A bytes identical iteration " + Str(i))
  Next
  MR4Check(MR4RenderFull(#True, 8, #True, #True, #True, #True, 0, 0,
                         @hashB, @frame, @cfg), "B t8 renders")
  MR4Check(hashB <> hashA, "B differs from A")
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hashC, @frame, @cfg), "A returns after B")
  MR4Check(hashC = hashA And MR4BytesEqual(copyA, gMR4Scene\Target\Pixels),
           "A-B-A exact 64000-byte recovery")
  FreeMemory(copyA)
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMR4Scene)
EndProcedure

Procedure MR4Test40()
  Protected frame.PicAnimFrame
  Protected cfg.PicAnimConfig
  Protected hash.q = 0
  MR4Begin("MR4-40", "No-IWAD clean state and invalid snapshot rejection")
  MR4Check(WADIsOpen() = #False, "no WAD remains open between synthetic scenes")
  MR4Check(MR4OpenAnim(0), "synthetic scene opens without owner IWAD")
  MR4Check(MR4FillPattern(@gMR4Scene\Target), "pattern target prepared")
  FillMemory(@frame, Int(SizeOf(PicAnimFrame)), 0)
  frame\Magic = $12345678
  MR4Check(PlaneRenderFrame(@gMR4Scene\Level, @gMR4Scene\View,
                            @gMR4Scene\Projection, @gMR4Scene\F,
                            @gMR4Scene\C, @gMR4Scene\Cm, @gMR4Scene\Target,
                            @gMR4Scene\Result, #True, 0, @gMR4Scene\Sky,
                            @gMR4Scene\Masked, @gMR4Scene\SpriteCfg,
                            @gMR4Scene\PSpriteCfg, @frame) = #False,
           "invalid animation snapshot rejected")
  MR4Check(MR4PatternIntact(@gMR4Scene\Target),
           "invalid snapshot leaves 64000 target bytes unchanged")
  MR4Check(gMR4Scene\Result\Ready = 0 And gMR4Scene\Result\Plans = 0,
           "invalid snapshot publishes no partial result")
  FillMemory(@frame, Int(SizeOf(PicAnimFrame)), 0)
  PicAnimFrameReset(@frame)
  MR4Check(MR4RenderFull(#True, 0, #True, #True, #True, #True, 0, 0,
                         @hash, @frame, @cfg), "valid snapshot recovers")
  MR4Check(gMR4Scene\Result\Ready = 1, "recovered result ready")
  PicAnimFrameReset(@frame)
  AnimSupportClose(@gMR4Scene)
  MR4Check(WADIsOpen() = #False, "synthetic scene cleanup closes WAD")
EndProcedure

Procedure Main()
  OpenConsole()
  If WallTexPrepareFixtureDirectory() = #False
    PrintN("M4-07 release unit suite: fixture directory unavailable")
    End 1
  EndIf
  MR4Test01() : MR4Test02() : MR4Test03() : MR4Test04() : MR4Test05()
  MR4Test06() : MR4Test07() : MR4Test08() : MR4Test09() : MR4Test10()
  MR4Test11() : MR4Test12() : MR4Test13() : MR4Test14() : MR4Test15()
  MR4Test16() : MR4Test17() : MR4Test18() : MR4Test19() : MR4Test20()
  MR4Test21() : MR4Test22() : MR4Test23() : MR4Test24() : MR4Test25()
  MR4Test26() : MR4Test27() : MR4Test28() : MR4Test29() : MR4Test30()
  MR4Test31() : MR4Test32() : MR4Test33() : MR4Test34() : MR4Test35()
  MR4Test36() : MR4Test37() : MR4Test38() : MR4Test39() : MR4Test40()
  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("Cases: " + Str(gMR4Cases) + ", assertions: " + Str(gMR4Assertions) +
         ", failures: " + Str(gMR4Failures))
  If gMR4Failures = 0 And gMR4Cases = 40
    PrintN("RESULT: PASS")
    End 0
  EndIf
  PrintN("RESULT: FAIL")
  End gMR4Failures + Bool(gMR4Cases <> 40)
EndProcedure

Main()
