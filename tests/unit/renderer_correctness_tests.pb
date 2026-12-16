; -----------------------------------------------------------------------------
; DoomPB - M4-03a renderer-correctness unit suite (RC01-RC18)
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
;
; Focused synthetic checks for the corrected R_RenderSegLoop clip chronology,
; checked offscreen clip domain, closed-door source overlap and masked
; post-relative sampling. Expected values come from the independent integer
; fixture; no commercial data or production-derived expectations are used.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../../src/Core/Endian.pbi"
XIncludeFile "../../src/Core/Fixed.pbi"
XIncludeFile "../../src/Core/Angle.pbi"
XIncludeFile "../../src/Core/TrigTables.pbi"
XIncludeFile "../../src/Renderer/Geometry.pbi"
XIncludeFile "../../src/Renderer/Projection.pbi"
XIncludeFile "../../src/Renderer/WallSpanDefs.pbi"
XIncludeFile "../../src/Renderer/WallProject.pbi"
XIncludeFile "../../src/Renderer/WallDraw.pbi"
XIncludeFile "../../src/Renderer/Planes.pbi"
XIncludeFile "../../src/Renderer/PlaneFill.pbi"
XIncludeFile "../../src/Renderer/PlaneDraw.pbi"
XIncludeFile "../../src/Renderer/WallTextureMapping.pbi"
XIncludeFile "../../src/Renderer/WallLighting.pbi"
XIncludeFile "../../src/Renderer/TexturedWallDraw.pbi"
XIncludeFile "../../src/Renderer/DrawSegs.pbi"
XIncludeFile "../../src/Renderer/MaskedDraw.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/Graphics/FrameBuffer.pbi"
XIncludeFile "../../src/Graphics/Flat.pbi"
XIncludeFile "../../src/Graphics/Colormap.pbi"
XIncludeFile "../fixtures/m4_renderer_correctness_golden.pbi"

#RC_ViewWidth = 320
#RC_ViewHeight = 200
#RC_Pixels = 64000
#RC_PlanMagic = $57504731

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("[" + Id + "] " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok
    PrintN("  PASS: " + Description)
  Else
    PrintN("  FAIL: " + Description)
    gFailureCount + 1
  EndIf
EndProcedure

Procedure.i InitFrame(*Frame.PlaneFrame, *Proj.Projection)
  If ProjectionInitClassic(*Proj) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn PlaneFrameBegin(*Frame, *Proj, 0, 0, 0, 41 << 16, -1, 1024)
EndProcedure

Procedure MakePlan(*Plan.WallSpanPlan, FirstX.l, LastX.l, YlFrac.l, YhFrac.l,
                   PixHighVal.l, PixLowVal.l,
                   TopTier.i, BottomTier.i, MiddleTier.i,
                   MarkCeiling.i, MarkFloor.i)
  FillMemory(*Plan, Int(SizeOf(WallSpanPlan)), 0)
  *Plan\Magic = #RC_PlanMagic
  *Plan\Ready = 1
  *Plan\FirstX = FirstX
  *Plan\LastX = LastX
  *Plan\TopFrac = YlFrac
  *Plan\BottomFrac = YhFrac
  *Plan\PixHigh = PixHighVal
  *Plan\PixLow = PixLowVal
  *Plan\TopTier = TopTier
  *Plan\BottomTier = BottomTier
  *Plan\MiddleTier = MiddleTier
  *Plan\MarkCeiling = MarkCeiling
  *Plan\MarkFloor = MarkFloor
  *Plan\TwoSided = 1
  *Plan\Kind = #WALL_KIND_PASS
EndProcedure

Procedure.i MakeFlat(*Image.FlatImage, Pixel.l)
  Protected *Pixels.Byte = AllocateMemory(4096)

  If *Pixels = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Pixels, 4096, Pixel)
  *Image\Magic = #FLAT_ImageMagic
  *Image\Width = 64
  *Image\Height = 64
  *Image\PixelCount = 4096
  *Image\Pixels = *Pixels
  ProcedureReturn #True
EndProcedure

Procedure.i MakeColor(*C.ColormapSet)
  Protected *Bytes.Byte = AllocateMemory(32 * 256)
  Protected map.l, texel.l

  If *Bytes = 0
    ProcedureReturn #False
  EndIf
  For map = 0 To 31
    For texel = 0 To 255
      PokeA(*Bytes + map * 256 + texel, texel)
    Next
  Next
  If ColormapDecode(*Bytes, 32 * 256, *C) = #False
    FreeMemory(*Bytes)
    ProcedureReturn #False
  EndIf
  FreeMemory(*Bytes)
  ProcedureReturn #True
EndProcedure

Procedure.i MakeTexture(*Image.TextureImage, Pixel.l, Width.l, Height.l)
  Protected *Pixels.Byte
  Protected *Mask.Byte
  Protected i.i

  *Pixels = AllocateMemory(Width * Height)
  *Mask = AllocateMemory(Width * Height)
  If *Pixels = 0 Or *Mask = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Pixels, Width * Height, Pixel)
  FillMemory(*Mask, Width * Height, 1)
  *Image\Magic = #TEXTURE_ImageMagic
  *Image\Width = Width
  *Image\Height = Height
  *Image\PixelCount = Width * Height
  *Image\OpaqueCount = Width * Height
  *Image\Pixels = *Pixels
  *Image\Mask = *Mask
  ProcedureReturn #True
EndProcedure

Procedure.i ReadClip(*Clip.WallVerticalClip, Column.l, *Ceil.Long, *Floor.Long)
  ProcedureReturn WallVerticalClipGet(*Clip, Column, *Ceil, *Floor)
EndProcedure

Procedure TestRC01()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected stored.l = 0
  Protected top.l = 0
  Protected bottom.l = 0

  BeginCase("RC01", "Pre-tier ceiling/floor marks use the old clip and inclusive endpoints")
  Check(Bool(InitFrame(@frame, @proj)), "RC01 frame initialized")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @plane)), "RC01 plane created")
  Check(Bool(PlaneMarkCeilingBand(@frame, plane, 50, 20, 80, 40, @stored) And
             stored = 1), "RC01 ceiling band stored")
  PlaneColumnValue(@frame, plane, 50, #True, @top)
  PlaneColumnValue(@frame, plane, 50, #False, @bottom)
  Check(Bool(top = #RCG_RC01_CeilTop And bottom = #RCG_RC01_CeilBottom),
        "RC01 ceiling endpoints equal independent oracle")
  Check(Bool(PlaneMarkFloorBand(@frame, plane, 50, 20, 80, 60, @stored) And
             stored = 1), "RC01 floor band stored")
  PlaneColumnValue(@frame, plane, 50, #True, @top)
  PlaneColumnValue(@frame, plane, 50, #False, @bottom)
  Check(Bool(top = #RCG_RC01_FloorTop And bottom = #RCG_RC01_FloorBottom),
        "RC01 floor endpoints equal independent oracle")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC02()
  Protected plan.WallSpanPlan
  Protected clip.WallVerticalClip
  Protected tally.WallDrawTally
  Protected frame.FrameBuffer
  Protected planeClip.WallVerticalClip
  Protected planeFrame.PlaneFrame
  Protected proj.Projection
  Protected ceilH.l = -1
  Protected floorH.l = -1
  Protected fillTally.PlaneFillTally

  BeginCase("RC02", "Lower tier reads the live ceilingclip, not a stale snapshot")
  MakePlan(@plan, 0, 0, 10 << 12, 60 << 12, 50 << 12, 40 << 12, 1, 1, 0, 0, 0)
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RC02 debug frame created")
  FrameBufferClear(@frame, 0)
  Check(Bool(WallVerticalClipBegin(@clip)), "RC02 debug clip initialized")
  Check(Bool(WallDrawTallyReset(@tally)), "RC02 debug tally initialized")
  Check(Bool(WallDrawSpan(@frame, @plan, @clip, @tally)), "RC02 debug span drawn")
  Check(Bool(PeekA(frame\Pixels + 40 * 320) = #WALLDRAW_UpperIndex),
        "RC02 stale snapshot would have overwritten row 40; live clip preserves upper tier")
  Check(Bool(PeekA(frame\Pixels + 51 * 320) = #WALLDRAW_LowerIndex),
        "RC02 live lower tier starts at independent expected row")
  ReadClip(@clip, 0, @ceilH, @floorH)
  Check(Bool(ceilH = #RCG_RC02_UpperMid And floorH = #RCG_RC02_LiveFloorClip),
        "RC02 debug final clip equals live expectation")

  Check(Bool(InitFrame(@planeFrame, @proj)), "RC02 plane frame initialized")
  Check(Bool(WallVerticalClipBegin(@planeClip)), "RC02 dry clip initialized")
  Check(Bool(PlaneFillTallyReset(@fillTally)), "RC02 dry tally initialized")
  Check(Bool(PlaneFillSpan(@planeFrame, @plan, @ceilH, @floorH, @planeClip,
                           @fillTally)), "RC02 dry span replayed")
  ReadClip(@planeClip, 0, @ceilH, @floorH)
  Check(Bool(ceilH = #RCG_RC02_UpperMid And floorH = #RCG_RC02_LiveFloorClip),
        "RC02 dry and debug clip chronology agree")
  WallDrawTallyReset(@tally)
  FrameBufferReset(@frame)
  WallVerticalClipReset(@clip)
  WallVerticalClipReset(@planeClip)
  PlaneFrameReset(@planeFrame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC03()
  Protected plan.WallSpanPlan
  Protected clip.WallVerticalClip
  Protected tally.WallDrawTally
  Protected frame.FrameBuffer
  Protected ceil.l = 0
  Protected floor.l = 0

  BeginCase("RC03", "Mark-only ceiling and empty upper tier feed the live lower clamp")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RC03 debug frame created")
  FrameBufferClear(@frame, 0)
  Check(Bool(WallVerticalClipBegin(@clip)), "RC03 clip initialized")
  Check(Bool(WallDrawTallyReset(@tally)), "RC03 tally initialized")
  ; mark-only ceiling (no upper tier), yl=10, pixlow mid=5, yh=30.
  MakePlan(@plan, 0, 0, 10 << 12, 30 << 12, 0, 5 << 12, 0, 1, 0, 1, 0)
  Check(Bool(WallDrawSpan(@frame, @plan, @clip, @tally)), "RC03 mark-only span drawn")
  Check(Bool(PeekA(frame\Pixels + 5 * 320) = 0 And
             PeekA(frame\Pixels + 10 * 320) = #WALLDRAW_LowerIndex),
        "RC03 mark-only live ceiling prevents lower overdraw above yl")
  ReadClip(@clip, 0, @ceil, @floor)
  Check(Bool(ceil = 9 And floor = 10), "RC03 mark-only final clip exact")

  ; Upper tier present but empty (mid < yl); sets ceilingclip=yl-1.
  WallVerticalClipBegin(@clip)
  FrameBufferClear(@frame, 0)
  MakePlan(@plan, 0, 0, 10 << 12, 30 << 12, 8 << 12, 5 << 12, 1, 1, 0, 0, 0)
  Check(Bool(WallDrawSpan(@frame, @plan, @clip, @tally)), "RC03 empty upper span drawn")
  Check(Bool(PeekA(frame\Pixels + 5 * 320) = 0 And
             PeekA(frame\Pixels + 10 * 320) = #WALLDRAW_LowerIndex),
        "RC03 empty upper tier still closes the live ceiling boundary")

  ; Neither mark nor upper tier: live and stale are identical, source lower start.
  WallVerticalClipBegin(@clip)
  FrameBufferClear(@frame, 0)
  MakePlan(@plan, 0, 0, 10 << 12, 30 << 12, 0, 5 << 12, 0, 1, 0, 0, 0)
  Check(Bool(WallDrawSpan(@frame, @plan, @clip, @tally)), "RC03 no-mark lower span drawn")
  Check(Bool(PeekA(frame\Pixels + 5 * 320) = #WALLDRAW_LowerIndex),
        "RC03 no upper/mark keeps the source lower start row")
  FrameBufferReset(@frame)
  WallVerticalClipReset(@clip)
EndProcedure

Procedure TestRC04()
  Protected plan.WallSpanPlan
  Protected clip.WallVerticalClip
  Protected tally.WallDrawTally
  Protected frame.FrameBuffer
  Protected ceil.l = 0
  Protected floor.l = 0

  BeginCase("RC04", "One-sided middle closes the column even for an empty range")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RC04 frame created")
  FrameBufferClear(@frame, 0)
  Check(Bool(WallVerticalClipBegin(@clip)), "RC04 clip initialized")
  Check(Bool(WallDrawTallyReset(@tally)), "RC04 tally initialized")
  MakePlan(@plan, 0, 0, 10 << 12, 5 << 12, 0, 0, 0, 0, 1, 0, 0)
  Check(Bool(WallDrawSpan(@frame, @plan, @clip, @tally)), "RC04 empty middle span drawn")
  ReadClip(@clip, 0, @ceil, @floor)
  Check(Bool(ceil = 200 And floor = -1), "RC04 empty one-sided middle closes 200/-1")
  Check(Bool(tally\MiddlePixels = 0 And tally\EmptyColumns = 1),
        "RC04 empty middle writes no pixels but is counted empty")
  FrameBufferReset(@frame)
  WallVerticalClipReset(@clip)
EndProcedure

Procedure TestRC05()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected stored.l = 0
  Protected before.l = 0

  BeginCase("RC05", "Offscreen ceiling clip values are checked logical boundaries")
  Check(Bool(InitFrame(@frame, @proj)), "RC05 frame initialized")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @plane)), "RC05 plane created")
  Check(Bool(PlaneMarkCeilingBand(@frame, plane, 10, #RCG_RC05_OffscreenClip, 200, 4, @stored) And
             stored = 0), "RC05 positive offscreen clip accepted with no band")
  Check(Bool(PlaneMarkCeilingBand(@frame, plane, 11, #RCG_RC05_NegativeClip, 200, 0, @stored) And
             stored = 0 And frame\OffscreenCeilingBands = 1),
        "RC05 negative offscreen band suppressed and counted")
  before = frame\MarkCeilingCalls
  Check(Bool(PlaneMarkCeilingBand(@frame, plane, 12, #PLANE_ClipDomainMax + 1, 200, 4, @stored) = #False And
             frame\MarkCeilingCalls = before And
             FindString(PlanesLastError(), "checked logical domain") > 0),
        "RC05 out-of-logical-domain clip rejected without call mutation")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC06()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected stored.l = 0
  Protected top.l = 0
  Protected bottom.l = 0

  BeginCase("RC06", "Offscreen floor clip values keep partial/empty visibility distinct")
  Check(Bool(InitFrame(@frame, @proj)), "RC06 frame initialized")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @plane)), "RC06 plane created")
  Check(Bool(PlaneMarkFloorBand(@frame, plane, 20, -12, -5, -8, @stored) And
             stored = 0 And frame\OffscreenFloorBands = 1),
        "RC06 fully offscreen negative floor band suppressed and counted")
  Check(Bool(PlaneMarkFloorBand(@frame, plane, 21, 10, 40, 12, @stored) And stored = 1),
        "RC06 partially visible floor band stored")
  PlaneColumnValue(@frame, plane, 21, #True, @top)
  PlaneColumnValue(@frame, plane, 21, #False, @bottom)
  Check(Bool(top = 13 And bottom = 39), "RC06 partial band endpoints exact")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC07()
  BeginCase("RC07", "HEIGHTBITS edge rounding and signed shifts")
  Check(Bool(WallTopEdgeFromFrac(0) = #RCG_RC07_Yl0), "RC07 top frac 0 exact")
  Check(Bool(WallTopEdgeFromFrac(4095) = #RCG_RC07_Yl4095), "RC07 top frac +4095 fencepost")
  Check(Bool(WallTopEdgeFromFrac(4096) = #RCG_RC07_Yl4096), "RC07 top frac 4096 exact")
  Check(Bool(WallTopEdgeFromFrac(4097) = #RCG_RC07_Yl4097), "RC07 top frac +1")
  Check(Bool(WallBottomEdgeFromFrac(-1) = #RCG_RC07_YhNeg1), "RC07 bottom frac -1 arithmetic shift")
  Check(Bool(WallBottomEdgeFromFrac(-4096) = #RCG_RC07_YhNeg4096), "RC07 bottom frac -4096 arithmetic shift")
EndProcedure

Procedure TestRC08()
  Protected plan.WallSpanPlan
  Protected clipA.WallVerticalClip
  Protected clipB.WallVerticalClip
  Protected tally.WallDrawTally
  Protected frame.FrameBuffer
  Protected planeFrame.PlaneFrame
  Protected proj.Projection
  Protected ceilH.l = -1
  Protected floorH.l = -1
  Protected fillTally.PlaneFillTally
  Protected x.l
  Protected same.i = 1

  BeginCase("RC08", "Dry and debug replays produce identical clip state at every column")
  MakePlan(@plan, 0, 4, 10 << 12, 60 << 12, 50 << 12, 40 << 12, 1, 1, 0, 0, 0)
  plan\TopStep = 0
  plan\BottomStep = 0
  plan\PixHighStep = 0
  plan\PixLowStep = 0
  FrameBufferCreate(@frame, 320, 200)
  FrameBufferClear(@frame, 0)
  WallVerticalClipBegin(@clipA)
  WallDrawTallyReset(@tally)
  Check(Bool(WallDrawSpan(@frame, @plan, @clipA, @tally)), "RC08 debug replay drawn")
  Check(Bool(InitFrame(@planeFrame, @proj)), "RC08 plane frame initialized")
  WallVerticalClipBegin(@clipB)
  PlaneFillTallyReset(@fillTally)
  Check(Bool(PlaneFillSpan(@planeFrame, @plan, @ceilH, @floorH, @clipB,
                           @fillTally)), "RC08 dry replay succeeds")
  For x = 0 To 4
    WallVerticalClipGet(@clipA, x, @ceilH, @floorH)
    Check(Bool(ceilH = 50 And floorH = 51), "RC08 debug column " + Str(x) + " live clip")
    WallVerticalClipGet(@clipB, x, @ceilH, @floorH)
    If ceilH <> 50 Or floorH <> 51
      same = 0
    EndIf
  Next
  Check(Bool(same), "RC08 dry and debug clip histories identical")
  FrameBufferReset(@frame)
  WallVerticalClipReset(@clipA)
  WallVerticalClipReset(@clipB)
  PlaneFrameReset(@planeFrame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC09()
  Protected image.TextureImage
  Protected frameA.FrameBuffer
  Protected frameB.FrameBuffer
  Protected color.ColormapSet
  Protected table.WallScalelightTable
  Protected coverage.Byte
  Protected *cov = AllocateMemory(#RC_Pixels)
  Protected samples.l = 0
  Protected uncovered.l = 0
  Protected fallbacks.l = 0
  Protected pixels.l = 0
  Protected x.l

  BeginCase("RC09", "Debug solid range and textured tier primitive share inclusive clipping")
  Check(Bool(FrameBufferCreate(@frameA, 320, 200)), "RC09 debug frame created")
  Check(Bool(FrameBufferCreate(@frameB, 320, 200)), "RC09 textured frame created")
  FrameBufferClear(@frameA, 0)
  FrameBufferClear(@frameB, 0)
  Check(Bool(MakeTexture(@image, 7, 1, 128)), "RC09 synthetic 1x128 texture built")
  Check(Bool(MakeColor(@color)), "RC09 synthetic identity COLORMAP built")
  Check(Bool(WallScalelightTableBuild(@table, @color)), "RC09 scalelight table built")
  WallDrawSolidColumn(@frameA, 0, 10, 20, #WALLDRAW_LowerIndex, @pixels)
  Check(Bool(WallTextureDrawColumn(@frameB, @image, @table, @color, 0, 0, 1,
                                   0, 10, 20, 0, 65536, 0, 0,
                                   @pixels, @samples, @uncovered, @fallbacks,
                                   *cov, #WALLCOVER_Wall) = #WALLTEXDRAW_RangeDrawn),
        "RC09 textured tier primitive draws the same inclusive range")
  For x = 10 To 20
    Check(Bool(PeekA(frameB\Pixels + x * 320) = 7 And PeekA(*cov + x * 320) = #WALLCOVER_Wall),
          "RC09 textured row " + Str(x) + " clipped/painted exactly")
  Next
  Check(Bool(PeekA(frameB\Pixels + 9 * 320) = 0 And PeekA(frameB\Pixels + 21 * 320) = 0),
        "RC09 textured primitive leaves adjacent rows untouched")
  FreeMemory(*cov)
  TextureImageReset(@image)
  FrameBufferReset(@frameA)
  FrameBufferReset(@frameB)
  WallScalelightTableReset(@table)
  ColormapReset(@color)
EndProcedure

Procedure TestRC10()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected p0.l = 0
  Protected p1.l = 0
  Protected merged.l = 0
  Protected stored.l = 0

  BeginCase("RC10", "Plane identity reuse and occupied-intersection split")
  Check(Bool(InitFrame(@frame, @proj)), "RC10 frame initialized")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @p0)), "RC10 first plane created")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @p1) And p1 = p0),
        "RC10 identical key reuses plane")
  Check(Bool(PlaneCheckPlane(@frame, p0, 10, 20, @p1, @merged) And merged = 1 And p1 = p0),
        "RC10 disjoint interval merges into same plane")
  PlaneMarkCeilingBand(@frame, p0, 15, -1, 200, 20, @stored)
  Check(Bool(PlaneCheckPlane(@frame, p0, 10, 20, @p1, @merged) And merged = 0 And p1 <> p0),
        "RC10 occupied intersection creates a split plane")
  Check(Bool(PlaneCheckPlane(@frame, p1, 30, 40, @p1, @merged) And merged = 1),
        "RC10 split plane accepts a new disjoint interval")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC11()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected plane.l = 0
  Protected top.l = 0
  Protected bottom.l = 0

  BeginCase("RC11", "R_MakeSpans padded sentinels and row edge storage")
  Check(Bool(InitFrame(@frame, @proj)), "RC11 frame initialized")
  Check(Bool(PlaneFindPlane(@frame, 0, 41, 192, @plane)), "RC11 plane created")
  Check(Bool(PlaneColumnSetBand(@frame, plane, 0, 0, 0) And
             PlaneColumnSetBand(@frame, plane, 319, 199, 199)),
        "RC11 single-pixel row 0/199 bands stored")
  PlaneColumnValue(@frame, plane, 0, #True, @top)
  PlaneColumnValue(@frame, plane, 319, #False, @bottom)
  Check(Bool(top = 0 And bottom = 199), "RC11 boundary bands exact")
  Check(Bool(PlaneTopSentinelSet(@frame, plane, -1) And PlaneTopSentinelSet(@frame, plane, 320)),
        "RC11 padded top sentinels accepted at -1/320")
  PlaneColumnValue(@frame, plane, -1, #True, @top)
  PlaneColumnValue(@frame, plane, 320, #True, @top)
  Check(Bool(top = 255), "RC11 sentinel value 0xFF exact")
  Check(Bool(PlaneColumnSetBand(@frame, plane, 320, 0, 0) = #False),
        "RC11 drawable band store rejects x=320")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure TestRC12()
  Protected frame.FrameBuffer
  Protected flat.FlatImage
  Protected color.ColormapSet
  Protected params.PlaneMapParams
  Protected tally.PlaneDrawTally
  Protected *cov = AllocateMemory(#RC_Pixels)
  Protected *prods = AllocateMemory(#RC_Pixels * 4)
  Protected *owners = AllocateMemory(322 * 4)
  Protected pixels.l = 0

  BeginCase("RC12", "Closed-door source overlap code is the only permitted plane overwrite")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RC12 frame created")
  FrameBufferClear(@frame, 0)
  Check(Bool(MakeFlat(@flat, 11)), "RC12 flat built")
  Check(Bool(MakeColor(@color)), "RC12 colormap built")
  Check(Bool(PlaneDrawTallyReset(@tally)), "RC12 tally initialized")
  FillMemory(*cov, #RC_Pixels, 0)
  FillMemory(*prods, #RC_Pixels * 4, 0)
  FillMemory(*owners, 322 * 4, 0)
  params\XFrac = 0
  params\YFrac = 0
  params\XStep = 65536
  params\YStep = 0
  params\MapIndex = 0
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_Wall)
  Check(Bool(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                              @tally, @pixels, 0, 0, #WALLCOVER_None,
                              *prods, *owners) = #False),
        "RC12 ordinary wall coverage still aborts")
  FillMemory(*cov, #RC_Pixels, 0)
  PokeA(*cov + 119 * 320 + 87, #WALLCOVER_ClosedTop)
  PokeL(*prods + (119 * 320 + 87) * 4, 6)
  PokeL(*owners + (87 + 1) * 4, 6)
  Check(Bool(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 119, 87, 87,
                              @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                              *prods, *owners)),
        "RC12 closed-door upper/floor same-producer overlap permitted")
  Check(Bool(PeekA(*cov + 119 * 320 + 87) = #WALLCOVER_None And
             tally\SourceWallOverlaps = 1 And
             tally\SourceWallOverlapsVerified = 1),
        "RC12 permitted overwrite clears wall ownership and is counted")
  PokeA(*cov + 120 * 320 + 88, #WALLCOVER_ClosedTop)
  Check(Bool(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 120, 88, 88,
                              @tally, @pixels, 0, 0, #WALLCOVER_ClosedBottom,
                              *prods, *owners) = #False),
        "RC12 cross-type closed-door overlap still aborts")
  PokeA(*cov + 121 * 320 + 89, #WALLCOVER_Wall)
  Check(Bool(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 121, 89, 89,
                              @tally, @pixels, 0, 0, #WALLCOVER_ClosedTop,
                              *prods, *owners) = #False),
        "RC12 ordinary wall code is not hidden by an active allowance")
  PokeA(*cov + 122 * 320 + 90, #WALLCOVER_ClosedBottom)
  PokeL(*prods + (122 * 320 + 90) * 4, 6)
  PokeL(*owners + (90 + 1) * 4, 6)
  Check(Bool(PlaneDrawOneSpan(@frame, *cov, @flat, @color, @params, 122, 90, 90,
                              @tally, @pixels, 0, 0, #WALLCOVER_ClosedBottom,
                              *prods, *owners)),
        "RC12 closed-door lower/ceiling same-producer overlap permitted symmetrically")
  FreeMemory(*owners)
  FreeMemory(*prods)
  FreeMemory(*cov)
  FlatImageReset(@flat)
  FrameBufferReset(@frame)
  ColormapReset(@color)
EndProcedure

Procedure TestRC13()
  Protected sil.l = 0
  Protected bsil.l = 0
  Protected tsil.l = 0

  BeginCase("RC13", "Drawseg silhouette/constant/snapshot inputs")
  Check(Bool(DrawSegSilhouetteForFixed(0, 128 << 16, -16 << 16, -8 << 16,
                                       41 << 16, 1, @sil, @bsil, @tsil)),
        "RC13 closed-door silhouette computed")
  Check(Bool((sil & #DRAWSEGS_SIL_TOP) <> 0), "RC13 closed door sets top silhouette")
  Check(Bool((sil & #DRAWSEGS_SIL_BOTTOM) <> 0), "RC13 closed door sets bottom silhouette")
  Check(Bool(DrawSegSilhouetteForFixed(0, 128 << 16, 32 << 16, 96 << 16,
                                       41 << 16, 1, @sil, @bsil, @tsil)),
        "RC13 open portal silhouette computed")
  Check(Bool(sil = #DRAWSEGS_SIL_NONE), "RC13 open portal has no silhouette bits")
  Check(Bool(DrawSegSilhouetteForFixed(0, 128 << 16, 0, 0,
                                       41 << 16, 0, @sil, @bsil, @tsil)),
        "RC13 one-sided silhouette computed")
  Check(Bool(sil = #DRAWSEGS_SIL_BOTH And bsil = #DRAWSEGS_MAXINT And
             tsil = #DRAWSEGS_MININT),
        "RC13 one-sided constant sentinels exact")
EndProcedure

Procedure TestRC14()
  Protected ds.DrawSegFrame
  Protected record.DrawSegRecord

  BeginCase("RC14", "Drawseg frame reset/access contract before snapshot capture")
  Check(Bool(DrawSegFrameReset(@ds)), "RC14 zeroed frame reset")
  Check(Bool(DrawSegFrameCount(@ds) = -1), "RC14 empty not-ready count sentinel")
  Check(Bool(DrawSegFrameGetRecord(@ds, 0, @record) = #False),
        "RC14 invalid record access rejected")
  Check(Bool(DrawSegFrameGetClipColumn(@ds, 0, 0, 0, 0) = #False),
        "RC14 invalid clip access rejected")
  Check(Bool(DrawSegFrameMarkConsumed(@ds, 0, 0) = #False),
        "RC14 invalid consumed mark rejected")
  Check(Bool(DrawSegFrameReset(@ds)), "RC14 repeated reset idempotent")
  ; Manually owned snapshot arena proves clips are not narrowed to signed short.
  Protected *rec.DrawSegRecord = AllocateMemory(SizeOf(DrawSegRecord))
  Protected *cell.Long = AllocateMemory(SizeOf(Long))
  Protected top.l = 0, bottom.l = 0
  Check(Bool(*rec <> 0 And *cell <> 0), "RC14 synthetic snapshot arena allocated")
  If *rec <> 0 And *cell <> 0
    FillMemory(*rec, SizeOf(DrawSegRecord), 0)
    PokeL(*cell, -1048576)
    *rec\FirstX = 0 : *rec\LastX = 0
    *rec\TopClipKind = #DRAWSEGS_ClipSnapshot
    *rec\BottomClipKind = #DRAWSEGS_ClipSnapshot
    *rec\TopClipOffset = 0 : *rec\BottomClipOffset = 0
    ds\Magic = #DRAWSEGS_Magic : ds\Ready = 1 : ds\Count = 1
    ds\Records = *rec : ds\ClipCells = *cell : ds\ClipUsed = 1
    Check(Bool(DrawSegFrameGetClipColumn(@ds, 0, 0, @top, @bottom) And top = -1048576),
          "RC14 drawseg opening snapshot preserves full Long clip value")
    DrawSegFrameReset(@ds)
  EndIf
EndProcedure

Procedure TestRC15()
  Protected frac.l = -12
  Protected sample.l = 0
  Protected sourceRow.l = 0
  Protected fallback.l = 0

  BeginCase("RC15", "Masked post-relative &127 sampling classes")
  Check(Bool(WallTextureSourceRow128(0) = #RCG_RC15_NormalMasked), "RC15 normal masked row")
  Check(Bool(WallTextureSourceRow128(frac) = #RCG_RC15_NegativeMasked),
        "RC15 negative frac -1 &127 = 127")
  Check(Bool((frac >> 16) = #RCG_RC15_NegativeSigned), "RC15 signed pre-mask sample -1")
  Check(Bool(#RCG_RC15_NegativeMasked - #RCG_RC15_Length = #RCG_RC15_NegativeDelta),
        "RC15 out-of-post delta class exact")
  Check(Bool(WallTextureSourceRow128((#RCG_RC15_Length << 16)) = #RCG_RC15_EqualLengthMasked),
        "RC15 sample == length class")
  Check(Bool(WallTextureSourceRow128(((#RCG_RC15_Length + 1) << 16)) = #RCG_RC15_OverLengthMasked),
        "RC15 sample == length+1 class")
  Check(Bool(WallTextureSourceRow128(127 << 16) = #RCG_RC15_127Masked), "RC15 sample 127")
  Check(Bool(WallTextureSourceRow128(128 << 16) = #RCG_RC15_128Masked), "RC15 128 wraps to 0")
  sample = WallTextureSourceRow128(frac)
  Check(Bool(Bool(sample >= #RCG_RC15_Length) And sample = #RCG_RC15_NegativeMasked),
        "RC15 bounded policy clamps to post length-1")
  Check(Bool(WallTextureSourceRowBounded(127, 128, @sourceRow, @fallback) And
             sourceRow = 127 And fallback = 0), "RC15 height 128 exact row")
  Check(Bool(WallTextureSourceRowBounded(127, 72, @sourceRow, @fallback) And
             fallback = 1), "RC15 short texture fallback flagged")
EndProcedure

Procedure TestRC16()
  Protected entry.MaskedTextureEntry
  Protected post.MaskedPost
  Protected source.MaskedColumnSource
  Protected frame.FrameBuffer
  Protected color.ColormapSet
  Protected table.WallScalelightTable
  Protected tally.MaskedDrawTally
  Protected *data.Byte = AllocateMemory(9)
  Protected *cov = AllocateMemory(#RC_Pixels)
  Protected i.i

  BeginCase("RC16", "Malformed direct post payload is rejected without out-of-bounds read")
  Check(Bool(MakeColor(@color)), "RC16 colormap built")
  Check(Bool(WallScalelightTableBuild(@table, @color)), "RC16 scalelight built")
  Check(Bool(FrameBufferCreate(@frame, 320, 200)), "RC16 frame created")
  FrameBufferClear(@frame, 0)
  Check(Bool(MaskedDrawTallyReset(@tally)), "RC16 tally initialized")
  For i = 0 To 8
    PokeA(*data + i, i + 1)
  Next
  post\TopDelta = 55
  post\Length = 9
  post\DataOffset = 0
  entry\CatalogIndex = 10
  entry\Width = 1
  entry\Height = 128
  entry\WidthMask = 0
  entry\ShortHeight = 0
  source\Kind = #MASKEDCACHE_KindDirect
  source\PostCount = 1
  source\FirstPost = 0
  source\DataOffset = 0
  entry\PostCount = 1
  entry\Columns = @source
  entry\Posts = @post
  entry\Data = *data
  entry\DataBytes = 9
  FillMemory(*cov, #RC_Pixels, 0)
  Check(Bool(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 40960, 1507328,
                              0, -1, 200, 0, *cov, @tally)),
        "RC16 valid short post draws with bounded clamp")
  Check(Bool(tally\OutOfPostSamples = 1), "RC16 one out-of-post sample counted")
  Check(Bool(PeekA(frame\Pixels + 120 * 320) = 9),
        "RC16 clamped sample uses last payload byte exactly")
  Check(Bool(MaskedTextureCacheDataByte(@entry, 9, @i) = #False),
        "RC16 payload offset exactly at end rejected")
  entry\DataBytes = 6
  Check(Bool(MaskedDrawColumn(@frame, @entry, @table, @color, 0, 40960, 1507328,
                              0, -1, 200, 0, *cov, @tally) = #False),
        "RC16 truncated payload rejected transactionally")
  FreeMemory(*data)
  FreeMemory(*cov)
  FrameBufferReset(@frame)
  MaskedDrawTallyReset(@tally)
  WallScalelightTableReset(@table)
  ColormapReset(@color)
EndProcedure

Procedure TestRC17()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected ds.DrawSegFrame
  Protected result.PlaneRenderResult

  BeginCase("RC17", "Failure/rollback primitives leave no ready partial state")
  Check(Bool(PlaneRenderResultReset(@result)), "RC17 result reset")
  Check(Bool(PlaneRenderResultIsValid(@result) And result\Ready = 0),
        "RC17 reset result valid but not ready")
  Check(Bool(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1024) = #False),
        "RC17 uninitialized projection rejected before allocation")
  Check(Bool(DrawSegFrameReset(@ds)), "RC17 drawseg reset")
  Check(Bool(DrawSegFrameGetRecord(@ds, 0, 0) = #False), "RC17 no partial record published")
  Check(Bool(PlaneRenderResultReset(@result)), "RC17 second reset succeeds")
EndProcedure

Procedure TestRC18()
  Protected proj.Projection
  Protected frame.PlaneFrame
  Protected clip.WallVerticalClip
  Protected ds.DrawSegFrame

  BeginCase("RC18", "Repeated reset/cap boundaries and stale-pointer rejection")
  Check(Bool(InitFrame(@frame, @proj)), "RC18 frame initialized")
  Check(Bool(PlaneFrameReset(@frame)), "RC18 frame reset")
  Check(Bool(PlaneFrameReset(@frame)), "RC18 frame reset twice")
  Check(Bool(PlaneFrameIsValid(@frame) = #False), "RC18 reset frame not ready")
  Check(Bool(PlaneFrameBegin(@frame, @proj, 0, 0, 0, 41 << 16, -1, 1025) = #False),
        "RC18 visplane cap+1 rejected")
  Check(Bool(WallVerticalClipBegin(@clip)), "RC18 clip begin")
  Check(Bool(WallVerticalClipReset(@clip)), "RC18 clip reset")
  Check(Bool(WallVerticalClipReset(@clip)), "RC18 clip reset twice")
  Check(Bool(WallVerticalClipGet(@clip, 0, 0, 0) = #False), "RC18 stale clip access rejected")
  Check(Bool(DrawSegFrameReset(@ds)), "RC18 drawseg reset")
  Check(Bool(DrawSegFrameReset(@ds)), "RC18 drawseg reset twice")
  PlaneFrameReset(@frame)
  ProjectionReset(@proj)
EndProcedure

Procedure Main()
  OpenConsole()
  TestRC01() : TestRC02() : TestRC03() : TestRC04() : TestRC05() : TestRC06()
  TestRC07() : TestRC08() : TestRC09() : TestRC10() : TestRC11() : TestRC12()
  TestRC13() : TestRC14() : TestRC15() : TestRC16() : TestRC17() : TestRC18()
  PrintN("")
  PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
         ", failures: " + Str(gFailureCount))
  If gFailureCount = 0
    PrintN("RESULT: PASS")
    End 0
  EndIf
  PrintN("RESULT: FAIL")
  End gFailureCount
EndProcedure

Main()
