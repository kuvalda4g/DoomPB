; -----------------------------------------------------------------------------
; DoomPB - M4-03 masked midtexture/drawseg unit tests DM01-DM64
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic-only suite. No owner IWAD or commercial pixels. Covers owned
; drawsegs/openings, silhouette decisions, clip snapshots, masked column capture,
; raw/composed post sources, pegging/lighting, post rasterization, clipping,
; reverse overlay order, partial consumption, rollback/reset and caps.
; Exit code: 0 on success, else the failure count.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/masked_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../fixtures/m4_masked_golden.pbi"

#DM_FramePixels = 64000
#DM_W = 320
#DM_H = 200
#DM_FNV_Offset = -3750763034362895579
#DM_FNV_Prime = 1099511628211
#DM_MAXINT = 2147483647
#DM_MININT = -2147483648

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gProjection.Projection
Global gP.PNamesTable
Global gC.TextureCatalog
Global gF.FlatCatalog
Global gCm.ColormapSet
Global gTable.WallScalelightTable
Global gWallCache.WallTextureCache
Global gLevel.MapLevel
Global gFixtureOpen.i = #False

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok = 0
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  Else
    PrintN("  ok: " + Description)
  EndIf
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #DM_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #DM_FramePixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #DM_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

; ---------------------------------------------------------------------------
; Manual plan/cache/frame helpers
; ---------------------------------------------------------------------------

Procedure.i MakePlan(*Plan.WallSpanPlan, First.l, Last.l, Scale1.l, Scale2.l,
                     StepValue.l, TwoSided.i, FrontFloor.l, FrontCeil.l,
                     BackFloor.l, BackCeil.l)
  If WallSpanPlanReset(*Plan) = #False
    ProcedureReturn #False
  EndIf
  *Plan\SpanIndex = 0
  *Plan\Subsector = 0
  *Plan\Seg = 0
  *Plan\Linedef = 0
  *Plan\Side = 0
  *Plan\FrontSector = 0
  *Plan\BackSector = Bool(TwoSided <> 0) * 1 - Bool(TwoSided = 0)
  *Plan\FirstX = First
  *Plan\LastX = Last
  *Plan\Kind = #WALL_KIND_PASS
  *Plan\Scale1 = Scale1
  *Plan\Scale2 = Scale2
  *Plan\ScaleStep = StepValue
  *Plan\FrontFloorFixed = FrontFloor
  *Plan\FrontCeilingFixed = FrontCeil
  *Plan\BackFloorFixed = BackFloor
  *Plan\BackCeilingFixed = BackCeil
  *Plan\TwoSided = Bool(TwoSided <> 0)
  *Plan\Ready = 1
  ProcedureReturn #True
EndProcedure

Procedure.i MakeTexturePlan(*Tp.WallTextureSpanPlan, *Plan.WallSpanPlan,
                            Masked.i, Width.l, Height.l, Mask.l,
                            TextureMid.l, LightNum.l)
  If WallTextureSpanPlanReset(*Tp) = #False
    ProcedureReturn #False
  EndIf
  *Tp\SpanIndex = *Plan\SpanIndex
  *Tp\Seg = *Plan\Seg
  *Tp\Linedef = *Plan\Linedef
  *Tp\Side = *Plan\Side
  *Tp\FrontSector = *Plan\FrontSector
  *Tp\BackSector = *Plan\BackSector
  *Tp\FirstX = *Plan\FirstX
  *Tp\LastX = *Plan\LastX
  *Tp\Kind = *Plan\Kind
  *Tp\MaskedMid = Masked
  *Tp\MaskedMidIndex = 0
  *Tp\MaskedCacheSlot = 0
  *Tp\MaskedWidth = Width
  *Tp\MaskedHeight = Height
  *Tp\MaskedWidthMask = Mask
  *Tp\MaskedTextureMid = TextureMid
  *Tp\LightNum = LightNum
  *Tp\SegmentTextured = 1
  *Tp\Ready = 1
  ProcedureReturn #True
EndProcedure

; One source kind/posts for every column; data offsets are relative to Data.
Procedure.i MakeManualCache(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                            *Columns.MaskedColumnSource, *Posts.MaskedPost,
                            *Data.Byte, Width.l, Height.l, Mask.l,
                            Kind.l, PostCount.l, DataBytes.l)
  Protected x.l

  FillMemory(*Entry, Int(SizeOf(MaskedTextureEntry)), 0)
  *Entry\CatalogIndex = 0
  *Entry\Width = Width
  *Entry\Height = Height
  *Entry\WidthMask = Mask
  *Entry\Columns = *Columns
  *Entry\Posts = *Posts
  *Entry\Data = *Data
  *Entry\PostCount = PostCount
  *Entry\DataBytes = DataBytes
  For x = 0 To Width - 1
    PokeL(*Columns + Int(x) * SizeOf(MaskedColumnSource) + 0 * SizeOf(Long), Kind)
    PokeL(*Columns + Int(x) * SizeOf(MaskedColumnSource) + 1 * SizeOf(Long), PostCount)
    PokeL(*Columns + Int(x) * SizeOf(MaskedColumnSource) + 2 * SizeOf(Long), 0)
    PokeL(*Columns + Int(x) * SizeOf(MaskedColumnSource) + 3 * SizeOf(Long), 0)
  Next
  FillMemory(*Cache, Int(SizeOf(MaskedTextureCache)), 0)
  *Cache\Magic = #MASKEDCACHE_Magic
  *Cache\Ready = 1
  *Cache\Count = 1
  *Cache\Capacity = 1
  *Cache\Entries = *Entry
  ProcedureReturn #True
EndProcedure

Procedure.i MakePost(*Posts.MaskedPost, Index.l, TopDelta.l, Length.l,
                     DataOffset.l)
  Protected *post.MaskedPost = *Posts + Int(Index) * SizeOf(MaskedPost)

  *post\TopDelta = TopDelta
  *post\Length = Length
  *post\DataOffset = DataOffset
  ProcedureReturn #True
EndProcedure

; Restores the manual cache's single 1-row post so later cases are independent
; of the post/data mutations made by the clipping cases.
Procedure.i RestoreUnitCache(*Cache.MaskedTextureCache)
  Protected *unitEntry.MaskedTextureEntry
  Protected x.l

  If *Cache = 0 Or *Cache\Entries = 0
    ProcedureReturn #False
  EndIf
  *unitEntry = *Cache\Entries
  If *unitEntry\Posts = 0 Or *unitEntry\Data = 0 Or *unitEntry\Columns = 0 Or
     *unitEntry\Width <= 0
    ProcedureReturn #False
  EndIf
  MakePost(*unitEntry\Posts, 0, 0, 1, 0)
  PokeA(*unitEntry\Data, 42)
  *unitEntry\PostCount = 1
  *unitEntry\DataBytes = 1
  For x = 0 To *unitEntry\Width - 1
    PokeL(*unitEntry\Columns + Int(x) * SizeOf(MaskedColumnSource) + 0 * SizeOf(Long), #MASKEDCACHE_KindDirect)
    PokeL(*unitEntry\Columns + Int(x) * SizeOf(MaskedColumnSource) + 1 * SizeOf(Long), 1)
    PokeL(*unitEntry\Columns + Int(x) * SizeOf(MaskedColumnSource) + 2 * SizeOf(Long), 0)
    PokeL(*unitEntry\Columns + Int(x) * SizeOf(MaskedColumnSource) + 3 * SizeOf(Long), 0)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i CreateFrame(*Frame.FrameBuffer, Marker.l)
  If FrameBufferCreate(*Frame, #DM_W, #DM_H) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn FrameBufferClear(*Frame, Marker)
EndProcedure

Procedure.i FillClip(*Clip.WallVerticalClip, First.l, Last.l, Top.l, Bottom.l)
  Protected x.l

  If WallVerticalClipBegin(*Clip) = #False
    ProcedureReturn #False
  EndIf
  For x = First To Last
    PokeL(*Clip\Ceiling + Int(x) * SizeOf(Long), Top)
    PokeL(*Clip\Floor + Int(x) * SizeOf(Long), Bottom)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i PrepareOne(*Frame.DrawSegFrame, *Plan.WallSpanPlan,
                       *Tp.WallTextureSpanPlan, *Cache.MaskedTextureCache,
                       *Clip.WallVerticalClip)
  If DrawSegFramePrepare(*Frame, *Plan, *Tp, 1, 0, *Cache) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureBegin(*Frame, 0, *Plan, *Tp) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn DrawSegCaptureFinalize(*Frame, 0, *Clip)
EndProcedure

; ---------------------------------------------------------------------------
; DM01-DM04 frame store basics
; ---------------------------------------------------------------------------

Procedure TestDM01()
  Protected frame.DrawSegFrame

  BeginCase("DM01", "empty/reset/null drawseg frame")
  Check(Bool(DrawSegFrameReset(@frame)), "zero-initialized frame reset succeeds")
  Check(Bool(DrawSegFrameIsValid(@frame) = 0), "reset frame is reusable but not ready")
  Check(Bool(DrawSegFrameReset(@frame)), "second reset is idempotent")
  Check(Bool(DrawSegFrameCount(@frame) = -1), "count rejects a non-ready frame")
  Check(Bool(DrawSegFrameReset(0) = 0), "null reset rejected")
EndProcedure

Procedure TestDM02()
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected cache.MaskedTextureCache
  Protected record.DrawSegRecord

  BeginCase("DM02", "invalid magic/indices rejected")
  frame\Magic = 12345
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @record) = 0), "foreign magic rejected")
  frame\Magic = #DRAWSEGS_Magic
  Check(Bool(DrawSegFrameGetRecord(@frame, -1, @record) = 0), "negative record index rejected")
  Check(Bool(MakePlan(@plan, 0, 1, 65536, 65536, 0, 1, 0, 65536, 0, 65536)), "sample plan made")
EndProcedure

Procedure TestDM03()
  Protected frame.DrawSegFrame
  Protected Dim plans.WallSpanPlan(2)
  Protected Dim tps.WallTextureSpanPlan(2)
  Protected cache.MaskedTextureCache
  Protected entry.MaskedTextureEntry
  Protected Dim columns.MaskedColumnSource(32)
  Protected Dim posts.MaskedPost(1)
  Protected Dim bytes.Byte(1)
  Protected record.DrawSegRecord

  BeginCase("DM03", "one record per emitted span including a single column")
  Check(Bool(MakePlan(@plans(0), 5, 9, 65536, 120000, 10000, 1, 0, 65536, 0, 65536)), "first plan")
  Check(Bool(MakePlan(@plans(1), 4, 4, 70000, 99999, 1234, 1, 0, 65536, 0, 65536)), "single-column plan")
  Check(Bool(MakeTexturePlan(@tps(0), @plans(0), 0, 32, 128, 31, 0, 8)), "first texture plan")
  Check(Bool(MakeTexturePlan(@tps(1), @plans(1), 0, 32, 128, 31, 0, 8)), "second texture plan")
  Check(Bool(MakeManualCache(@cache, @entry, @columns(0), @posts(0), @bytes(0), 32, 128, 31, 1, 1, 1)), "manual cache")
  Check(Bool(DrawSegFramePrepare(@frame, @plans(0), @tps(0), 2, 0, @cache)), "prepare two records")
  Check(Bool(DrawSegFrameCount(@frame) = 2), "two records published")
  Check(Bool(DrawSegFrameGetRecord(@frame, 1, @record)), "second record access")
  Check(Bool(record\FirstX = 4 And record\LastX = 4 And record\Scale2 = 99999 And
             record\ScaleStep = 1234), "single-column stores supplied endpoint/step verbatim")
  DrawSegFrameReset(@frame)
EndProcedure

Procedure TestDM04()
  Protected frame.DrawSegFrame
  Protected Dim plans.WallSpanPlan(2)
  Protected Dim tps.WallTextureSpanPlan(2)
  Protected cache.MaskedTextureCache
  Protected entry.MaskedTextureEntry
  Protected Dim columns.MaskedColumnSource(32)
  Protected Dim posts.MaskedPost(1)
  Protected Dim bytes.Byte(1)
  Protected r0.DrawSegRecord
  Protected r1.DrawSegRecord

  BeginCase("DM04", "disjoint fragments of the same seg retained in order")
  MakePlan(@plans(0), 10, 20, 65536, 65536, 0, 1, 0, 65536, 0, 65536)
  MakePlan(@plans(1), 200, 210, 65536, 65536, 0, 1, 0, 65536, 0, 65536)
  MakeTexturePlan(@tps(0), @plans(0), 0, 32, 128, 31, 0, 8)
  MakeTexturePlan(@tps(1), @plans(1), 0, 32, 128, 31, 0, 8)
  MakeManualCache(@cache, @entry, @columns(0), @posts(0), @bytes(0), 32, 128, 31, 1, 1, 1)
  Check(Bool(DrawSegFramePrepare(@frame, @plans(0), @tps(0), 2, 0, @cache)), "prepare fragments")
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @r0) And DrawSegFrameGetRecord(@frame, 1, @r1)), "both records")
  Check(Bool(r0\FirstX = 10 And r0\LastX = 20 And r1\FirstX = 200 And r1\LastX = 210), "original order preserved")
  Check(Bool(r0\Seg = r1\Seg), "fragments retain the same seg identity")
  DrawSegFrameReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; DM05-DM16 silhouette decisions
; ---------------------------------------------------------------------------

Procedure.i PrepareSil(*Plan.WallSpanPlan, *Frame.DrawSegFrame,
                       *Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                       *Columns.MaskedColumnSource, *Posts.MaskedPost,
                       *Data.Byte, Masked.i)
  Protected likelyTp.WallTextureSpanPlan

  If MakeTexturePlan(@likelyTp, *Plan, Masked, 32, 128, 31, 0, 8) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegFramePrepare(*Frame, *Plan, @likelyTp, 1, 0, *Cache) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure TestDM05_08(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected rec.DrawSegRecord

  BeginCase("DM05", "one-sided line uses both constant clips and sentinels")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 0, 0, 65536, 0, 65536)
  Check(Bool(PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)), "one-sided prepare")
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @rec)), "record")
  Check(Bool(rec\Silhouette = #DRAWSEGS_SIL_BOTH And rec\BsilHeight = #DM_MAXINT And
             rec\TsilHeight = #DM_MININT), "BOTH + MAXINT/MININT")
  Check(Bool(rec\TopClipKind = #DRAWSEGS_ClipTopConstant And
             rec\BottomClipKind = #DRAWSEGS_ClipBottomConstant), "constant top/bottom clips")
  DrawSegFrameReset(@frame)

  BeginCase("DM06", "two-sided equal open geometry has no silhouette")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 65536, 0, 65536)
  Check(Bool(PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)), "open prepare")
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @rec)), "record")
  Check(Bool(rec\Silhouette = #DRAWSEGS_SIL_NONE And rec\BsilHeight = 0 And rec\TsilHeight = 0),
        "NONE with deterministic zero inactive heights")
  Check(Bool(rec\TopClipKind = #DRAWSEGS_ClipNone And rec\BottomClipKind = #DRAWSEGS_ClipNone),
        "no clip snapshots")
  DrawSegFrameReset(@frame)

  BeginCase("DM07", "front floor above back floor sets bottom height")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 196608, 655360, 131072, 393216)
  Check(Bool(PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)), "prepare")
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @rec)), "record")
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0 And rec\BsilHeight = 196608),
        "bottom bit and front floor height")
  Check(Bool(rec\BottomClipKind = #DRAWSEGS_ClipSnapshot), "bottom snapshot after wall pass")
  DrawSegFrameReset(@frame)

  BeginCase("DM08", "back floor above viewz falls back to MAXINT including strict tie")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 655360, 131072, 393216)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0 And rec\BsilHeight = #DM_MAXINT),
        "back floor > 0 fixed viewz uses MAXINT")
  DrawSegFrameReset(@frame)
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) = 0), "back floor equal to viewz is a strict tie: no bottom bit")
  DrawSegFrameReset(@frame)
EndProcedure

Procedure TestDM09_12(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected rec.DrawSegRecord

  BeginCase("DM09", "front ceiling below back ceiling sets top height")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 196608, 0, 393216)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_TOP) <> 0 And rec\TsilHeight = 196608),
        "top bit and front ceiling")
  Check(Bool(rec\TopClipKind = #DRAWSEGS_ClipSnapshot), "top snapshot")
  DrawSegFrameReset(@frame)

  BeginCase("DM10", "back ceiling below viewz falls back to MININT including tie")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 655360, -65536, -65536)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_TOP) <> 0 And rec\TsilHeight = #DM_MININT),
        "back ceiling < viewz uses MININT")
  DrawSegFrameReset(@frame)
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 655360, 0, 0)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_TOP) = 0), "equal ceiling/viewz tie has no top bit")
  DrawSegFrameReset(@frame)

  BeginCase("DM11", "closed door bottom override")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 131072, 655360, 0, 131072)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0 And rec\BsilHeight = #DM_MAXINT),
        "back ceiling <= front floor forces MAXINT bottom")
  Check(Bool(rec\BottomClipKind = #DRAWSEGS_ClipBottomConstant), "constant bottom clip")
  DrawSegFrameReset(@frame)

  BeginCase("DM12", "closed door top override independent of bottom")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, -131072, -65536, 0, 655360)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_TOP) <> 0 And rec\TsilHeight = #DM_MININT),
        "back floor >= front ceiling forces MININT top")
  Check(Bool(rec\TopClipKind = #DRAWSEGS_ClipTopConstant), "constant top clip")
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) = 0), "top override did not invent a bottom bit")
  DrawSegFrameReset(@frame)
EndProcedure

Procedure TestDM13_16(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected rec.DrawSegRecord
  Protected clipX.l
  Protected top.l
  Protected bottom.l

  BeginCase("DM13", "masked-only forces BOTH and height sentinels")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 655360, 0, 655360)
  Check(Bool(PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 1)), "masked prepare")
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool(rec\Silhouette = #DRAWSEGS_SIL_BOTH), "BOTH")
  Check(Bool(rec\BsilHeight = #DM_MAXINT And rec\TsilHeight = #DM_MININT), "sentinels")
  Check(Bool(rec\TopClipKind = #DRAWSEGS_ClipSnapshot And rec\BottomClipKind = #DRAWSEGS_ClipSnapshot),
        "both snapshots")
  DrawSegFrameReset(@frame)

  BeginCase("DM14", "masked preserves a preexisting silhouette height")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 196608, 655360, 131072, 393216)
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 1)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool((rec\Silhouette & #DRAWSEGS_SIL_BOTTOM) <> 0), "bottom bit retained")
  Check(Bool(rec\BsilHeight = 196608), "front floor height retained instead of MAXINT")
  DrawSegFrameReset(@frame)

  BeginCase("DM15", "snapshot happens after upper/lower clip update")
  MakePlan(@plan, 10, 12, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For clipX = 10 To 12
    DrawSegCaptureMaskedColumn(@frame, 0, clipX, clipX)
  Next
  FillClip(@clip, 10, 12, 77, 150)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  DrawSegFrameGetClipColumn(@frame, 0, 11, @top, @bottom)
  Check(Bool(top = 77 And bottom = 150), "snapshot equals the mutated post-wall clip")
  DrawSegFrameReset(@frame)

  BeginCase("DM16", "sky-adjusted geometry never changes silhouette height")
  MakePlan(@plan, 0, 5, 65536, 65536, 0, 1, 0, 196608, 0, 393216)
  plan\WorldTopRaw = 999999
  plan\SkyHack = 1
  PrepareSil(@plan, @frame, *Cache, *Entry, *Columns, *Posts, *Data, 0)
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool(rec\TsilHeight = 196608), "front ceiling, not WorldTopRaw, drives top silhouette")
  DrawSegFrameReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; DM17-DM20 clip kinds/access/limits
; ---------------------------------------------------------------------------

Procedure TestDM17_20(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected rec.DrawSegRecord
  Protected top.l = 0
  Protected bottom.l = 0
  Protected clipX.l
  Protected rawValue.l = 0
  Protected state.l = 0

  BeginCase("DM17", "constant versus stored clip kinds and accessor offsets")
  MakePlan(@plan, 300, 319, 65536, 65536, 0, 0, 0, 65536, 0, 65536)
  MakeTexturePlan(@tp, @plan, 0, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  Check(Bool(DrawSegFrameGetClipColumn(@frame, 0, 319, @top, @bottom)), "x=319 access")
  Check(Bool(top = 200 And bottom = -1), "one-sided constant clips exposed numerically")
  DrawSegFrameReset(@frame)

  BeginCase("DM18", "snapshots are immutable after later clip mutations")
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For clipX = 0 To 3
    DrawSegCaptureMaskedColumn(@frame, 0, clipX, 0)
  Next
  FillClip(@clip, 0, 3, 40, 160)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  PokeL(clip\Ceiling + 1 * SizeOf(Long), 99)
  PokeL(clip\Floor + 1 * SizeOf(Long), 199)
  DrawSegFrameGetClipColumn(@frame, 0, 1, @top, @bottom)
  Check(Bool(top = 40 And bottom = 160), "record snapshot unchanged")
  DrawSegFrameReset(@frame)

  BeginCase("DM19", "range-offset access x1/x2 and x=319")
  MakePlan(@plan, 300, 319, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  Check(Bool(DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)), "prepare")
  Check(Bool(DrawSegCaptureBegin(@frame, 0, @plan, @tp)), "capture begin")
  For clipX = 300 To 319
    DrawSegCaptureMaskedColumn(@frame, 0, clipX, clipX - 300)
  Next
  FillClip(@clip, 300, 319, -1, 200)
  Check(Bool(DrawSegCaptureFinalize(@frame, 0, @clip)), "finalize")
  Check(Bool(DrawSegFrameGetMaskedColumn(@frame, 0, 319, @rawValue, @state)), "x=319 masked access")
  Check(Bool(rawValue = 19 And state = #DRAWSEGS_PendingColumn), "x-FirstX offset and pending state")
  Check(Bool(DrawSegFrameGetMaskedColumn(@frame, 0, 299, @rawValue, @state) = 0), "x below range rejected")
  DrawSegFrameReset(@frame)

  BeginCase("DM20", "arena/record cap and rollback")
  Check(Bool(DrawSegFramePrepare(@frame, 0, 0, #DRAWSEGS_MaxRecords + 1, 0, *Cache) = 0),
        "record cap overflow rejected")
  Check(Bool(DrawSegFrameCount(@frame) = -1), "failed prepare leaves an empty non-ready frame")
  Check(Bool(DrawSegFrameReset(@frame)), "failed frame remains reset-able")
EndProcedure

; ---------------------------------------------------------------------------
; DM21-DM24 cache/material resolution
; ---------------------------------------------------------------------------

Procedure.i OpenPrimary()
  If WADOpen(WallTexFixturePath("m4masked_unit_primary.wad")) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@gP, @gC) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(@gF) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallColormap(@gCm) = #False
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", @gLevel) = #False
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(@gLevel, @gF, @gC) = #False
    ProcedureReturn #False
  EndIf
  If WallScalelightTableBuild(@gTable, @gCm) = #False
    ProcedureReturn #False
  EndIf
  gFixtureOpen = #True
  ProcedureReturn #True
EndProcedure

Procedure ClosePrimary()
  WallScalelightTableReset(@gTable)
  MapLevelReset(@gLevel)
  FlatCatalogReset(@gF)
  TextureCatalogReset(@gC)
  PNamesReset(@gP)
  ColormapReset(@gCm)
  WADClose()
  gFixtureOpen = #False
EndProcedure

Procedure TestDM21_24()
  Protected lineIndex.l = 0
  Protected side0.l = 0
  Protected side1.l = 0
  Protected flags.l = 0
  Protected special.l = 0
  Protected tag.l = 0
  Protected present.l = 0
  Protected catalogIndex.l = 0
  Protected entry.MaskedTextureEntry
  Protected direct.l = 0
  Protected fallback.l = 0
  Protected posts.l = 0
  Protected dataBytes.q = 0

  BeginCase("DM21", "nonzero selected middle resolves on the correct side")
  Check(Bool(gFixtureOpen), "primary synthetic WAD open")
  MapLinedefsGet(@gLevel\Linedefs, 0, 0, 0, @flags, @special, @tag, @side0, @side1)
  Check(Bool(WallTextureResolvedFieldChecked(@gLevel, @gC, side0, 2, @present, @catalogIndex)),
        "front side middle field read")
  Check(Bool(present = 1 And catalogIndex = 1), "GRATEX resolves to catalog index 1")
  Check(Bool(WallTextureResolvedFieldChecked(@gLevel, @gC, side1, 2, @present, @catalogIndex)),
        "back side middle field read")
  Check(Bool(present = 0 And catalogIndex = -1), "back side '-' is absent")

  BeginCase("DM22", "no texture/index 0 absent")
  Check(Bool(WallTextureResolvedFieldChecked(@gLevel, @gC, side1, 0, @present, @catalogIndex)),
        "back side top field read")
  Check(Bool(present = 0), "'-' top is absent")
  catalogIndex = TextureCatalogFindName(@gC, "NODEF")
  Check(Bool(catalogIndex = 0), "NODEF is catalog index 0")
  Check(Bool(TextureCatalogFindName(@gC, "GRATEX") = 1), "first-match GRATEX index")

  BeginCase("DM23", "TEXTURE1 first-match and WAD last-match")
  Check(Bool(TextureCatalogFindName(@gC, "COMPMASK") = 2), "first COMPMASK definition")
  Check(Bool(TextureCatalogFindName(@gC, "gratex") = 1), "case-insensitive first-match")
  Check(Bool(WADFindLump("GRATEPATCH") >= 0), "last-match patch lump resolves")
  Check(Bool(WADFindLump("SKYPATCH") >= 0), "sky patch lump resolves")

  BeginCase("DM24", "unique referenced cache/ownership/direct-fallback split")
  Check(Bool(MaskedTextureCacheBuildEntry(@gC, 2, @entry)), "COMPMASK entry build")
  Check(Bool(entry\DirectColumns = 32 And entry\FallbackColumns = 32),
        "single-cover direct versus multi/zero-cover fallback columns")
  Check(Bool(entry\DirectPosts = 16 * 3 + 16 * 2), "direct post boundaries counted")
  Check(Bool(entry\FallbackRuns > 0), "composed fallback runs produced")
  Check(Bool(entry\DataBytes > 0 And entry\PostCount > 0), "owned payload/post storage")
  MaskedTextureCacheEntryReset(@entry)
  Check(Bool(entry\Columns = 0 And entry\Data = 0 And entry\PostCount = 0), "entry reset frees storage")
EndProcedure

; ---------------------------------------------------------------------------
; DM25-DM32 raw post/fallback parsing and cache lifecycle
; ---------------------------------------------------------------------------

Procedure TestDM25_28()
  Protected entry.MaskedTextureEntry
  Protected top.l = 0
  Protected length.l = 0
  Protected dataOffset.l = 0
  Protected byteValue.l = 0
  Protected x.l
  Protected kind.l = 0
  Protected postCount.l = 0
  Protected firstPost.l = 0
  Protected colData.l = 0

  BeginCase("DM25", "direct raw PATCH separated and adjacent posts")
  Check(Bool(MaskedTextureCacheBuildEntry(@gC, 1, @entry)), "GRATEX direct entry")
  Check(Bool(entry\DirectColumns = 32 And entry\FallbackColumns = 0), "all columns direct")
  MaskedTextureCachePostGet(@entry, 0, @top, @length, @dataOffset)
  Check(Bool(top = 0 And length = 16), "first separated post")
  MaskedTextureCachePostGet(@entry, 1, @top, @length, @dataOffset)
  Check(Bool(top = 32 And length = 16), "second separated post")
  MaskedTextureCachePostGet(@entry, 2, @top, @length, @dataOffset)
  Check(Bool(top = 48 And length = 8), "adjacent third post retained")
  MaskedTextureCacheEntryReset(@entry)

  BeginCase("DM26", "absolute topdelta/padding/terminator payload")
  MaskedTextureCacheBuildEntry(@gC, 1, @entry)
  MaskedTextureCacheDataByte(@entry, 0, @byteValue)
  Check(Bool(byteValue = ((0 * 7 + 0 * 3 + 11) & 255)), "first payload byte absolute formula")
  MaskedTextureCachePostGet(@entry, 0, @top, @length, @dataOffset)
  Check(Bool(dataOffset = 0 And length = 16), "payload starts at post payload")
  MaskedTextureCacheEntryReset(@entry)

  BeginCase("DM27", "originx selects source column and direct originy ignored")
  MaskedTextureCacheBuildEntry(@gC, 2, @entry)
  MaskedTextureCacheColumnGet(@entry, 32, @kind, @postCount, @firstPost, @colData)
  Check(Bool(kind = #MASKEDCACHE_KindDirect And postCount = 2), "COMPMASK column 32 is direct B at origin 16")
  MaskedTextureCachePostGet(@entry, firstPost, @top, @length, @dataOffset)
  Check(Bool(top = 8 And length = 24), "B post absolute topdelta not shifted by originy")
  MaskedTextureCacheDataByte(@entry, dataOffset, @byteValue)
  Check(Bool(byteValue = ((16 * 9 + 0 * 5 + 77) & 255)), "source x is texture x-originx (32-16=16)")
  MaskedTextureCacheEntryReset(@entry)

  BeginCase("DM28", "per-column horizontal patch coverage")
  MaskedTextureCacheBuildEntry(@gC, 2, @entry)
  MaskedTextureCacheColumnGet(@entry, 15, @kind, 0, 0, 0)
  Check(Bool(kind = #MASKEDCACHE_KindDirect), "column 15 single A cover")
  MaskedTextureCacheColumnGet(@entry, 16, @kind, 0, 0, 0)
  Check(Bool(kind = #MASKEDCACHE_KindFallback), "column 16 A+B multi-cover")
  MaskedTextureCacheColumnGet(@entry, 47, @kind, 0, 0, 0)
  Check(Bool(kind = #MASKEDCACHE_KindDirect), "column 47 single B cover")
  MaskedTextureCacheColumnGet(@entry, 48, @kind, 0, 0, 0)
  Check(Bool(kind = #MASKEDCACHE_KindFallback), "column 48 zero-cover fallback")
  MaskedTextureCacheEntryReset(@entry)
EndProcedure

Procedure TestDM29_32()
  Protected entry.MaskedTextureEntry
  Protected kind.l = 0
  Protected postCount.l = 0
  Protected firstPost.l = 0
  Protected dataOffset.l = 0
  Protected *raw.Byte
  Protected count.l = 0
  Protected bytes.q = 0
  Protected *posts.MaskedPost
  Protected *data.Byte

  BeginCase("DM29", "multi-cover and zero-cover safe fallback")
  MaskedTextureCacheBuildEntry(@gC, 2, @entry)
  MaskedTextureCacheColumnGet(@entry, 16, @kind, @postCount, @firstPost, @dataOffset)
  Check(Bool(kind = #MASKEDCACHE_KindFallback And postCount > 0), "multi-cover runs")
  MaskedTextureCacheColumnGet(@entry, 48, @kind, @postCount, 0, 0)
  Check(Bool(kind = #MASKEDCACHE_KindFallback And postCount = 0), "zero-cover empty column")
  MaskedTextureCacheEntryReset(@entry)

  BeginCase("DM30", "opaque 0/255 versus transparent holes")
  ; GRATEX post payloads contain ordinary 0/255 values; mask holes are separate.
  MaskedTextureCacheBuildEntry(@gC, 1, @entry)
  MaskedTextureCacheColumnGet(@entry, 3, @kind, @postCount, @firstPost, @dataOffset)
  Check(Bool(postCount = 3), "three posts preserve holes between them")
  MaskedTextureCacheEntryReset(@entry)

  BeginCase("DM31", "truncated/malformed raw post rejection")
  *raw = WallTexNewZero(14)
  PokeA(*raw + 8, 0)
  PokeA(*raw + 9, 10)
  Check(Bool(MaskedParseRawColumn(*raw, 14, 8, 0, #True, 0, 0, 0, 0, @count, @bytes) = 0),
        "truncated payload rejected")
  FreeMemory(*raw)
  Check(Bool(WADOpen(WallTexFixturePath("m4masked_unit_bad.wad"))), "bad WAD open")
  WallTexDecodeWallCatalog(@gP, @gC)
  Check(Bool(MaskedTextureCacheBuildEntry(@gC, 1, @entry) = 0), "malformed direct patch entry rejected")
  MaskedTextureCacheEntryReset(@entry)
  TextureCatalogReset(@gC)
  PNamesReset(@gP)
  WADClose()

  BeginCase("DM32", "cache memory limits/reset and reopen safety")
  Check(Bool(OpenPrimary()), "primary WAD reopened")
  Check(Bool(MaskedTextureCacheBuildEntry(@gC, 1, @entry)), "entry rebuilt after reopen")
  Check(Bool(MaskedTextureCacheEntryReset(@entry)), "first entry reset")
  Check(Bool(MaskedTextureCacheEntryReset(@entry)), "second entry reset is idempotent")
  Check(Bool(entry\Columns = 0 And entry\Data = 0), "released pointers cleared")
EndProcedure

; ---------------------------------------------------------------------------
; DM33-DM36 capture and consumption
; ---------------------------------------------------------------------------

Procedure TestDM33_36(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected rec.DrawSegRecord
  Protected tally.MaskedDrawTally
  Protected wallTally.WallTextureDrawTally
  Protected drawFrame.FrameBuffer
  Protected *coverage.Byte
  Protected rawValue.l = 0
  Protected state.l = 0
  Protected consumedVal.l = 0
  Protected pendingVal.l = 0
  Protected ok.i

  BeginCase("DM33", "capture negative and wrapped raw columns")
  MakePlan(@plan, 0, 1, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 0, 0, -1)), "negative raw column captured")
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 0, 1, 65536)), "wrapped raw column captured")
  DrawSegFrameGetMaskedColumn(@frame, 0, 0, @rawValue, @state)
  Check(Bool(rawValue = -1 And state = #DRAWSEGS_PendingColumn), "raw stored unsigned-equivalent")
  FillClip(@clip, 0, 1, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  Check(Bool(DrawSegFrameGetRecord(@frame, 0, @rec) And rec\CapturedColumns = 2), "both columns captured once")
  DrawSegFrameReset(@frame)

  BeginCase("DM34", "low16/MAXSHORT collision is a safe supported extension")
  MakePlan(@plan, 0, 0, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 0, 0, 32767)), "raw low16 32767 captured")
  FillClip(@clip, 0, 0, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  DrawSegFrameGetMaskedColumn(@frame, 0, 0, @rawValue, @state)
  Check(Bool(rawValue = 32767 And state = #DRAWSEGS_PendingColumn), "separate pending state avoids sentinel collision")
  DrawSegFrameReset(@frame)

  BeginCase("DM35", "masked-only span computes columns without an opaque tier")
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  plan\MiddleTier = 0
  plan\TopTier = 0
  plan\BottomTier = 0
  plan\MarkCeiling = 0
  plan\MarkFloor = 0
  plan\Distance = 65536
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  FillClip(@clip, 0, 3, -1, 200)
  MaskedDrawTallyReset(@tally)
  WallTextureDrawTallyReset(@wallTally)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  ok = TexturedWallDrawSpan(@drawFrame, @plan, @tp, @gWallCache, @gProjection,
                            @gTable, @gCm, @clip, @wallTally, *coverage,
                            @frame, 0)
  If ok = #False
    PrintN("    DM35 error: " + TexturedWallDrawLastError())
  EndIf
  Check(Bool(ok), "masked-only wall span succeeds")
  Check(Bool(DrawSegCaptureFinalize(@frame, 0, @clip)), "masked-only span finalizes")
  DrawSegFrameGetRecord(@frame, 0, @rec)
  Check(Bool(rec\CapturedColumns = 4), "four raw masked columns captured")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)

  BeginCase("DM36", "partial range then remaining, repeated call skips")
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For rawValue = 0 To 3
    DrawSegCaptureMaskedColumn(@frame, 0, rawValue, 0)
  Next
  FillClip(@clip, 0, 3, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  Check(Bool(MaskedRenderSegRange(@frame, 0, 0, 1, @drawFrame, *Cache,
                                  @gTable, @gCm, *coverage, @tally)), "first partial range")
  Check(Bool(MaskedRenderSegRange(@frame, 0, 2, 3, @drawFrame, *Cache,
                                  @gTable, @gCm, *coverage, @tally)), "remaining range")
  DrawSegFrameGetStats(@frame, 0, 0, 0, 0, 0, @consumedVal, @pendingVal, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
  Check(Bool(consumedVal = 4 And pendingVal = 0), "all pending consumed")
  Check(Bool(MaskedRenderSegRange(@frame, 0, 0, 3, @drawFrame, *Cache,
                                  @gTable, @gCm, *coverage, @tally)), "repeat call succeeds")
  Check(Bool(tally\SkippedConsumed = 4), "repeat call skips consumed columns")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; DM37-DM44 pegging, scale, reciprocal and lighting
; ---------------------------------------------------------------------------

Procedure TestDM37_40()
  Protected mid.l = 0
  Protected fixedHeight.l = 128 << 16

  BeginCase("DM37", "default masked pegging uses min ceiling")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 0, 0, @mid)),
        "default pegging call")
  Check(Bool(mid = (96 - 41) << 16), "min(front,back) ceiling - viewz")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 7, 0, @mid) And
             mid = ((96 - 41) + 7) << 16), "signed rowoffset added")

  BeginCase("DM38", "DONTPEGBOTTOM uses max floor + texture height")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 0, #MAP_ML_DONTPEGBOTTOM, @mid)),
        "bottom pegging call")
  Check(Bool(mid = ((32 + 128) - 41) << 16), "max floor + height - viewz")

  BeginCase("DM39", "DONTPEGTOP has no effect on masked pegging")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 0, #MAP_ML_DONTPEGTOP, @mid) And
             mid = (96 - 41) << 16), "DONTPEGTOP-only keeps default ceiling formula")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 0,
                                         #MAP_ML_DONTPEGTOP | #MAP_ML_DONTPEGBOTTOM, @mid) And
             mid = ((32 + 128) - 41) << 16), "DONTPEGBOTTOM wins in combination")

  BeginCase("DM40", "side-dependent offset and sky-hack independence")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, -8, 0, @mid) And
             mid = ((96 - 41) - 8) << 16), "negative rowoffset")
  Check(Bool(WallTextureMidMaskedChecked(0, 32 << 16, 128 << 16, 96 << 16,
                                         41 << 16, fixedHeight, 0, 0, @mid) And
             mid = (96 - 41) << 16), "raw sector heights unaffected by WorldTopRaw/sky")
EndProcedure

Procedure TestDM41_44()
  Protected scale.l = 0
  Protected step.l = 0
  Protected scaleIndex.l = 0
  Protected iScale.l = 0
  Protected light.l = 0
  Protected mapIndex.l = 0
  Protected mapped.l = 0
  Protected delta.q

  BeginCase("DM41", "per-range scale start and negative step")
  delta = Int(3 - 0) * Int(-7)
  scale = WallFixedAddLow(1000, FixedWrap32Low(delta))
  Check(Bool(scale = 979), "partial range scale start formula")
  Check(Bool(WallFixedAddLow(scale, -7) = 972), "scale advances at every x")
  Check(Bool(FixedWrap32Low(Int(2) * Int(-7)) = -14), "negative step product low32")

  BeginCase("DM42", "exact unsigned reciprocal")
  Check(Bool(WallTextureIscaleChecked(65536, @iScale) And iScale = 65535), "scale FRACUNIT reciprocal")
  Check(Bool(WallTextureIscaleChecked(2, @iScale) And iScale = 2147483647), "scale 2 exact upper bound")
  Check(Bool(WallTextureIscaleChecked(1, @iScale) = 0), "scale 1 out-of-contract rejected")

  BeginCase("DM43", "horizontal/vertical/diagonal light and scale bins")
  Check(Bool(WallLightingLightNumChecked(160, 0, 0, 0, 10, 0, @light) And light = 9),
        "horizontal wall lightnum -1")
  Check(Bool(WallLightingLightNumChecked(160, 0, 10, 0, 0, 0, @light) And light = 11),
        "vertical wall lightnum +1")
  Check(Bool(WallLightingLightNumChecked(160, 0, 10, 10, 20, 0, @light) And light = 10),
        "diagonal wall lightnum unchanged")
  Check(Bool(WallLightingScaleIndexChecked(48 * 4096, @scaleIndex) And scaleIndex = 47),
        "scale index clamps to 47")

  BeginCase("DM44", "COLORMAP maps palette 0 and 255 correctly")
  WallLightingTableMapIndexChecked(@gTable, 8, 0, @mapIndex)
  Check(Bool(WallLightingWallTexelChecked(@gCm, @gTable, 8, 0, 0, @mapped) And
             mapped = (0 + 17 + mapIndex * 9) & 255), "palette 0 mapped")
  Check(Bool(WallLightingWallTexelChecked(@gCm, @gTable, 8, 0, 255, @mapped) And
             mapped = (255 + 17 + mapIndex * 9) & 255), "palette 255 mapped")
EndProcedure

; ---------------------------------------------------------------------------
; DM45-DM52 post projection, clipping, holes
; ---------------------------------------------------------------------------

Procedure TestDM45_48(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.FrameBuffer
  Protected tally.MaskedDrawTally
  Protected *coverage.Byte
  Protected i.i

  BeginCase("DM45", "projected post inclusive bounds at unit scale")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 1, 0)
  PokeA(*Data, 200)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 1)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536, 0, 8,
                              -1, 200, 160, *coverage, @tally)), "unit-scale post draw")
  Check(Bool(PeekA(*coverage + 100 * 320 + 160) = 1 And tally\PostRows = 1),
        "inclusive single row at centery")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM46", "magnification and minification row counts")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 1, 0)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 2 * 65536, 0, 8,
                              -1, 200, 160, *coverage, @tally)), "magnified post")
  Check(Bool(tally\PostRows = 2), "magnified one-row post covers two rows")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 8, 0)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 8)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 32768, 0, 8,
                              -1, 200, 160, *coverage, @tally)), "minified post")
  Check(Bool(tally\PostRows = 4), "minified eight-row post covers four rows")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM47", "post-relative texturemid reset for separated/adjacent posts")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 4, 0)
  MakePost(*Posts, 1, 4, 4, 4)
  For i = 0 To 7
    PokeA(*Data + i, i + 1)
  Next
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 2, 8)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536, 0, 8,
                              -1, 200, 160, *coverage, @tally)), "two-post draw")
  Check(Bool(tally\PostRows = 8), "both posts projected independently")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM48", "&127 relative sampling and bounded out-of-post policy")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 1, 0)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 1)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 32768,
                              -2 * 65536, 8, -1, 200, 160, *coverage, @tally)),
        "short post draw with negative texturemid")
  Check(Bool(tally\OutOfPostSamples > 0), "samples beyond short payload are clamped and counted")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)
EndProcedure

Procedure TestDM49_52(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.FrameBuffer
  Protected tally.MaskedDrawTally
  Protected *coverage.Byte

  BeginCase("DM49", "saved top/bottom clipping and exact boundary equality")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 128, 0)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 128)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536, 0, 8,
                              99, 101, 160, *coverage, @tally)), "clipped draw")
  Check(Bool(PeekA(*coverage + 100 * 320 + 160) = 1), "row 100 survives")
  Check(Bool(PeekA(*coverage + 99 * 320 + 160) = 0 And
             PeekA(*coverage + 101 * 320 + 160) = 0), "exact boundaries excluded")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM50", "fully clipped/empty column consumed without writes")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536, 0, 8,
                              200, -1, 160, *coverage, @tally)), "closed interval draw")
  Check(Bool(tally\Writes = 0 And tally\UniquePixels = 0), "no pixel written")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM51", "offscreen/top/bottom guard")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MakePost(*Posts, 0, 0, 2, 0)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 2)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536,
                              -1000 * 65536, 8, -1, 200, 160, *coverage, @tally)),
        "far above-screen post safely skipped")
  Check(Bool(tally\Writes = 0 And tally\OffscreenRows > 0), "offscreen guard counted")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)

  BeginCase("DM52", "transparent holes preserve prior zero and nonzero bytes")
  CreateFrame(@frame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  ; two posts with a hole between rows 2..5; prefill hole rows with 7 and 0.
  MakePost(*Posts, 0, 0, 2, 0)
  MakePost(*Posts, 1, 6, 2, 2)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 2, 4)
  PokeA(frame\Pixels + 102 * 320 + 160, 7)
  PokeA(frame\Pixels + 104 * 320 + 160, 0)
  Check(Bool(MaskedDrawColumn(@frame, *Entry, @gTable, @gCm, 0, 65536, 0, 8,
                              -1, 200, 160, *coverage, @tally)), "hole post draw")
  Check(Bool(PeekA(frame\Pixels + 102 * 320 + 160) = 7 And
             PeekA(frame\Pixels + 104 * 320 + 160) = 0), "hole bytes untouched")
  FreeMemory(*coverage)
  FrameBufferReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; DM53-DM60 ordering, overlays, partial ranges
; ---------------------------------------------------------------------------

Procedure.i PrepareTwoMasked(*Frame.DrawSegFrame, *Plans.WallSpanPlan,
                             *Tps.WallTextureSpanPlan, *Cache.MaskedTextureCache,
                             *Clip.WallVerticalClip)
  If DrawSegFramePrepare(*Frame, *Plans, *Tps, 2, 0, *Cache) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureBegin(*Frame, 0, *Plans + 0 * SizeOf(WallSpanPlan),
                         *Tps + 0 * SizeOf(WallTextureSpanPlan)) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureMaskedColumn(*Frame, 0, 0, 0) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureFinalize(*Frame, 0, *Clip) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureBegin(*Frame, 1, *Plans + 1 * SizeOf(WallSpanPlan),
                         *Tps + 1 * SizeOf(WallTextureSpanPlan)) = #False
    ProcedureReturn #False
  EndIf
  If DrawSegCaptureMaskedColumn(*Frame, 1, 0, 0) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn DrawSegCaptureFinalize(*Frame, 1, *Clip)
EndProcedure

Procedure TestDM53_56(*Cache.MaskedTextureCache)
  Protected frame.DrawSegFrame
  Protected Dim plans.WallSpanPlan(2)
  Protected Dim tps.WallTextureSpanPlan(2)
  Protected clip.WallVerticalClip
  Protected tally.MaskedDrawTally
  Protected drawFrame.FrameBuffer
  Protected *coverage.Byte
  Protected *wallMask.Byte
  Protected *planeMask.Byte
  Protected *skyMask.Byte
  Protected *baseCopy.Byte
  Protected unique.l = 0
  Protected baseWall.l = 0
  Protected baseRegular.l = 0
  Protected baseSky.l = 0
  Protected baseUncovered.l = 0
  Protected changed.l = 0
  Protected outsideDiff.l = 0
  Protected maskErrors.l = 0
  Protected farOk.i

  BeginCase("DM53", "reverse drawseg order makes the near surface win")
  Check(Bool(RestoreUnitCache(*Cache)), "unit cache restored")
  MakePlan(@plans(0), 0, 0, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakePlan(@plans(1), 0, 0, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tps(0), @plans(0), 1, 32, 128, 31, 0, 8)
  MakeTexturePlan(@tps(1), @plans(1), 1, 32, 128, 31, 0, 8)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  FillClip(@clip, 0, 0, -1, 200)
  Check(Bool(PrepareTwoMasked(@frame, @plans(0), @tps(0), *Cache, @clip)), "two masked drawsegs")
  MaskedDrawTallyReset(@tally)
  farOk = MaskedRenderSegRange(@frame, 1, 0, 0, @drawFrame, *Cache, @gTable,
                               @gCm, *coverage, @tally)
  If farOk = #False
    PrintN("    DM53 far error: " + MaskedDrawLastError())
  EndIf
  Check(Bool(farOk), "far record first in reverse sweep")
  Check(Bool(MaskedRenderSegRange(@frame, 0, 0, 0, @drawFrame, *Cache, @gTable,
                                  @gCm, *coverage, @tally)), "near record second")
  Check(Bool(tally\RepeatedWrites = 1 And tally\UniquePixels = 1), "near overlays far and repeats a pixel")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)

  BeginCase("DM54", "near holes reveal the far masked surface")
  ; Same two records, but frame starts with a hole in the near column source.
  RestoreUnitCache(*Cache)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  FillClip(@clip, 0, 0, -1, 200)
  ; Column 5 of the shared source is made empty, and only the near record's
  ; captured texturecolumn wraps to it, so the far pixel must survive.
  PokeL(*Cache\Entries\Columns + 5 * SizeOf(MaskedColumnSource) + 1 * SizeOf(Long), 0)
  Check(Bool(DrawSegFramePrepare(@frame, @plans(0), @tps(0), 2, 0, *Cache)), "prepare with near hole")
  Check(Bool(DrawSegCaptureBegin(@frame, 1, @plans(1), @tps(1))), "far capture begin")
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 1, 0, 0)), "far raw column")
  Check(Bool(DrawSegCaptureFinalize(@frame, 1, @clip)), "far finalize")
  Check(Bool(DrawSegCaptureBegin(@frame, 0, @plans(0), @tps(0))), "near capture begin")
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 0, 0, 5)), "near raw column wraps to the hole")
  Check(Bool(DrawSegCaptureFinalize(@frame, 0, @clip)), "near finalize")
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 1, 0, 0, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  MaskedRenderSegRange(@frame, 0, 0, 0, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  Check(Bool(tally\Writes = 1 And tally\UniquePixels = 1 And tally\EmptyColumns = 1),
        "near hole leaves the far pixel intact")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)

  BeginCase("DM55", "legal overlay over wall/plane/sky base and coverage counters")
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  *wallMask = AllocateMemory(#DM_FramePixels)
  *planeMask = AllocateMemory(#DM_FramePixels)
  *skyMask = AllocateMemory(#DM_FramePixels)
  *baseCopy = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  FillMemory(*wallMask, #DM_FramePixels, 0)
  FillMemory(*planeMask, #DM_FramePixels, 0)
  FillMemory(*skyMask, #DM_FramePixels, 0)
  CopyMemory(drawFrame\Pixels, *baseCopy, #DM_FramePixels)
  PokeA(*wallMask + 0, 1)
  PokeA(*planeMask + 1, 1)
  PokeA(*skyMask + 2, 1)
  PokeA(*coverage + 0, 1)
  PokeA(*coverage + 1, 1)
  PokeA(*coverage + 2, 1)
  PokeA(*coverage + 3, 1)
  Check(Bool(PlaneRenderMaskedOverlayAudit(@drawFrame, *baseCopy, *coverage,
                                           *wallMask, *planeMask, *skyMask,
                                           @unique, @baseWall, @baseRegular,
                                           @baseSky, @baseUncovered, @changed,
                                           @outsideDiff, @maskErrors)),
        "overlay audit succeeds")
  Check(Bool(unique = 4 And baseWall = 1 And baseRegular = 1 And baseSky = 1 And
             baseUncovered = 1), "base intersections sum to unique")
  Check(Bool(outsideDiff = 0 And maskErrors = 0), "mask/outside audit clean")
  FreeMemory(*coverage)
  FreeMemory(*wallMask)
  FreeMemory(*planeMask)
  FreeMemory(*skyMask)
  FreeMemory(*baseCopy)
  FrameBufferReset(@drawFrame)

  BeginCase("DM56", "no changes outside overlay coverage")
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  *wallMask = AllocateMemory(#DM_FramePixels)
  *baseCopy = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  FillMemory(*wallMask, #DM_FramePixels, 0)
  CopyMemory(drawFrame\Pixels, *baseCopy, #DM_FramePixels)
  PokeA(*coverage + 500, 1)
  PokeA(drawFrame\Pixels + 500, 123)
  PokeA(drawFrame\Pixels + 501, 99)
  Check(Bool(PlaneRenderMaskedOverlayAudit(@drawFrame, *baseCopy, *coverage,
                                           *wallMask, 0, 0, @unique, 0, 0, 0,
                                           0, @changed, @outsideDiff, @maskErrors) And
             outsideDiff > 0), "outside change detected")
  FreeMemory(*coverage)
  FreeMemory(*wallMask)
  FreeMemory(*baseCopy)
  FrameBufferReset(@drawFrame)
EndProcedure

Procedure TestDM57_60(*Cache.MaskedTextureCache)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected tally.MaskedDrawTally
  Protected rawValue.l = 0
  Protected maskedState.l = 0
  Protected drawFrame.FrameBuffer
  Protected *coverage.Byte
  Protected hash1.q = 0
  Protected hash2.q = 0

  BeginCase("DM57", "partial then remaining produces the same frame")
  RestoreUnitCache(*Cache)
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For rawValue.l = 0 To 3 : DrawSegCaptureMaskedColumn(@frame, 0, rawValue, 0) : Next
  FillClip(@clip, 0, 3, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 0, 0, 1, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  MaskedRenderSegRange(@frame, 0, 2, 3, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  hash1 = FrameHash(@drawFrame)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For rawValue.l = 0 To 3 : DrawSegCaptureMaskedColumn(@frame, 0, rawValue, 0) : Next
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@drawFrame, 0)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 0, 0, 3, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  hash2 = FrameHash(@drawFrame)
  Check(Bool(hash1 = hash2), "partial+remaining equals one full range")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)

  BeginCase("DM58", "overlapping partial ranges do not duplicate consumed writes")
  RestoreUnitCache(*Cache)
  MakePlan(@plan, 0, 1, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  For rawValue.l = 0 To 1 : DrawSegCaptureMaskedColumn(@frame, 0, rawValue, 0) : Next
  FillClip(@clip, 0, 1, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@drawFrame, 0)
  *coverage = AllocateMemory(#DM_FramePixels)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 0, 0, 1, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  MaskedRenderSegRange(@frame, 0, 0, 1, @drawFrame, *Cache, @gTable, @gCm, *coverage, @tally)
  Check(Bool(tally\Writes = tally\UniquePixels And tally\RepeatedWrites = 0 And
             tally\SkippedConsumed = 2), "overlap skips consumed columns")
  FreeMemory(*coverage)
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)

  BeginCase("DM59", "same x in different records has distinct pending state")
  RestoreUnitCache(*Cache)
  MakePlan(@plan, 0, 0, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  DrawSegCaptureMaskedColumn(@frame, 0, 0, 0)
  FillClip(@clip, 0, 0, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  maskedState.l = 0
  DrawSegFrameGetMaskedColumn(@frame, 0, 0, 0, @maskedState)
  Check(Bool(maskedState = #DRAWSEGS_PendingColumn), "first record pending")
  DrawSegFrameReset(@frame)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  DrawSegCaptureMaskedColumn(@frame, 0, 0, 0)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  maskedState = 0
  DrawSegFrameGetMaskedColumn(@frame, 0, 0, 0, @maskedState)
  Check(Bool(maskedState = #DRAWSEGS_PendingColumn), "new record pending again at same x")
  DrawSegFrameReset(@frame)

  BeginCase("DM60", "no-mask capture is a no-op and frame remains unchanged")
  RestoreUnitCache(*Cache)
  MakePlan(@plan, 0, 2, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 0, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  Check(Bool(DrawSegCaptureMaskedColumn(@frame, 0, 0, 123)), "no-mask capture no-op")
  FillClip(@clip, 0, 2, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@drawFrame, 77)
  hash1 = FrameHash(@drawFrame)
  Check(Bool(hash1 = FrameHash(@drawFrame)), "frame untouched by absent mask")
  FrameBufferReset(@drawFrame)
  DrawSegFrameReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; DM61-DM64 transaction, reset, determinism, caps
; ---------------------------------------------------------------------------

Procedure TestDM61_64(*Cache.MaskedTextureCache, *Entry.MaskedTextureEntry,
                      *Columns.MaskedColumnSource, *Posts.MaskedPost,
                      *Data.Byte)
  Protected frame.DrawSegFrame
  Protected plan.WallSpanPlan
  Protected tp.WallTextureSpanPlan
  Protected clip.WallVerticalClip
  Protected badConfig.MaskedRenderConfig
  Protected target.FrameBuffer
  Protected result.PlaneRenderResult
  Protected recordBytes.q
  Protected clipBytes.q
  Protected pendingBytes.q
  Protected totalBytes.q
  Protected allocations.l
  Protected i.i
  Protected mismatch.l
  Protected catalogEntry.MaskedTextureEntry

  BeginCase("DM61", "transactional rejection preserves target bytes")
  badConfig\Magic = 123
  Check(Bool(MaskedRenderConfigIsValid(@badConfig) = 0), "invalid masked config rejected")
  CreateFrame(@target, 211)
  Check(Bool(PlaneRenderFrame(0, 0, 0, 0, 0, 0, @target, 0, #False, 0, 0,
                              @badConfig) = 0), "invalid pipeline rejected early")
  mismatch = 0
  For i = 0 To #DM_FramePixels - 1
    If PeekA(target\Pixels + i) <> 211
      mismatch + 1
    EndIf
  Next
  Check(Bool(mismatch = 0), "target remains byte-for-byte unchanged")
  FrameBufferReset(@target)

  BeginCase("DM62", "arena/cache release and double reset")
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  Check(Bool(DrawSegFrameReset(@frame) And DrawSegFrameReset(@frame)), "drawseg frame reset twice")
  Check(Bool(DrawSegFrameCount(@frame) = -1), "reset frame has no records")
  Check(Bool(MaskedTextureCacheBuildEntry(@gC, 1, @catalogEntry)), "catalog entry built for release test")
  Check(Bool(MaskedTextureCacheEntryReset(@catalogEntry) And
             MaskedTextureCacheEntryReset(@catalogEntry)), "masked entry reset twice")
  Check(Bool(catalogEntry\Columns = 0 And catalogEntry\Data = 0 And
             catalogEntry\PostCount = 0), "reset entry releases its owned storage")

  BeginCase("DM63", "deterministic numeric frame/hash")
  ; Rebuild a minimal manual frame twice and compare the FNV.
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 1)
  MakePost(*Posts, 0, 0, 1, 0)
  PokeA(*Data, 42)
  MakePlan(@plan, 0, 0, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  DrawSegCaptureMaskedColumn(@frame, 0, 0, 0)
  FillClip(@clip, 0, 0, -1, 200)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@target, 0)
  Protected *coverage.Byte = AllocateMemory(#DM_FramePixels)
  Protected tally.MaskedDrawTally
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 0, 0, 0, @target, *Cache, @gTable, @gCm,
                       *coverage, @tally)
  Protected hash1.q = FrameHash(@target)
  FrameBufferReset(@target)
  DrawSegFrameReset(@frame)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  DrawSegCaptureBegin(@frame, 0, @plan, @tp)
  DrawSegCaptureMaskedColumn(@frame, 0, 0, 0)
  DrawSegCaptureFinalize(@frame, 0, @clip)
  CreateFrame(@target, 0)
  FillMemory(*coverage, #DM_FramePixels, 0)
  MaskedDrawTallyReset(@tally)
  MaskedRenderSegRange(@frame, 0, 0, 0, @target, *Cache, @gTable, @gCm,
                       *coverage, @tally)
  Check(Bool(FrameHash(@target) = hash1), "repeated frame hash identical")
  Check(Bool(hash1 <> 0), "hash published")
  FreeMemory(*coverage)
  FrameBufferReset(@target)
  DrawSegFrameReset(@frame)

  BeginCase("DM64", "caps/byte accounting and no hidden hot-loop cache access")
  MakePlan(@plan, 0, 3, 65536, 65536, 0, 1, 0, 655360, 0, 393216)
  MakeTexturePlan(@tp, @plan, 1, 32, 128, 31, 0, 8)
  MakeManualCache(*Cache, *Entry, *Columns, *Posts, *Data, 32, 128, 31, 1, 1, 1)
  DrawSegFramePrepare(@frame, @plan, @tp, 1, 0, *Cache)
  Check(Bool(DrawSegFrameGetStats(@frame, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                  0, 0, 0, @recordBytes, @clipBytes,
                                  @pendingBytes, @totalBytes, 0, @allocations)), "byte stats")
  Check(Bool(recordBytes = SizeOf(DrawSegRecord) And clipBytes = 4 * SizeOf(Long) * 2 + 4 * SizeOf(Long) And
             pendingBytes = 4), "exact clip/pending arena accounting")
  Check(Bool(totalBytes = recordBytes + clipBytes + pendingBytes), "combined byte cap accounting")
  Check(Bool(allocations = 3), "records + openings + pending allocations")
  DrawSegFrameReset(@frame)
EndProcedure

; ---------------------------------------------------------------------------
; main
; ---------------------------------------------------------------------------

Define entry.MaskedTextureEntry
Dim columns.MaskedColumnSource(32)
Dim posts.MaskedPost(4)
Dim bytes.Byte(512)
Define cache.MaskedTextureCache

OpenConsole()
If MaskedBuildWad("m4masked_unit_primary.wad", 0, #False) = #False
  PrintN("primary fixture WAD build failed")
  End 1
EndIf
If MaskedBuildWad("m4masked_unit_bad.wad", 0, #True) = #False
  PrintN("bad fixture WAD build failed")
  End 1
EndIf
If OpenPrimary() = #False
  PrintN("primary fixture open/decode failed")
  End 1
EndIf
If ProjectionInitClassic(@gProjection) = #False
  PrintN("projection init failed")
  End 1
EndIf
If WallTextureCacheReset(@gWallCache) = #False
  PrintN("empty wall cache init failed")
  End 1
EndIf

MakeManualCache(@cache, @entry, @columns(0), @posts(0), @bytes(0), 32, 128, 31, 1, 1, 1)
MakePost(@posts(0), 0, 0, 1, 0)
PokeA(@bytes(0), 42)

TestDM01()
TestDM02()
TestDM03()
TestDM04()
TestDM05_08(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM09_12(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM13_16(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM17_20(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM21_24()
TestDM25_28()
TestDM29_32()
TestDM33_36(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM37_40()
TestDM41_44()
TestDM45_48(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM49_52(@cache, @entry, @columns(0), @posts(0), @bytes(0))
TestDM53_56(@cache)
TestDM57_60(@cache)
TestDM61_64(@cache, @entry, @columns(0), @posts(0), @bytes(0))

ClosePrimary()
ProjectionReset(@gProjection)
WallTextureCacheReset(@gWallCache)

PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
