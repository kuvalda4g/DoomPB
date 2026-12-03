; -----------------------------------------------------------------------------
; DoomPB - M4-04 unit-test-only sprite structure helpers
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SPRITEUNITSUPPORT_PBI, #PB_Constant) = 0

#DOOMPB_SPRITEUNITSUPPORT_PBI = 1

XIncludeFile "../../src/Renderer/SpriteDraw.pbi"
XIncludeFile "../fixtures/m4_sprite_golden.pbi"

Structure UnitManualResult
  Frame.FrameBuffer
  Tally.SpriteDrawTally
  MaskedTally.MaskedDrawTally
  SpriteMask.Byte[64000]
  MaskedMask.Byte[64000]
  Ready.l
EndStructure

Procedure.i UnitMakeColormap(*Cm.ColormapSet)
  Protected *tables.Byte
  Protected m.l
  Protected p.l

  *tables = AllocateMemory(32 * 256)
  If *tables = 0
    ProcedureReturn #False
  EndIf
  For m = 0 To 31
    For p = 0 To 255
      PokeA(*tables + m * 256 + p, (p + 9 * m) & 255)
    Next
  Next
  *Cm\Magic = #COLORMAP_Magic
  *Cm\MapCount = 32
  *Cm\Tables = *tables
  ProcedureReturn #True
EndProcedure

Procedure.i UnitMakeTable(*Table.WallScalelightTable, MapIndex.l = 0)
  Protected *map.Long
  Protected i.l

  *map = AllocateMemory(16 * 48 * 4)
  If *map = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 16 * 48 - 1
    PokeL(*map + i * 4, MapIndex)
  Next
  *Table\Magic = #LIGHT_Magic
  *Table\Ready = 1
  *Table\Count = 16 * 48
  *Table\Capacity = 16 * 48
  *Table\MapIndex = *map
  ProcedureReturn #True
EndProcedure

Procedure.i UnitMakePatch(*Cache.SpritePatchCache, *Fixture.Long)
  Protected width.l = PeekL(*Fixture)
  Protected height.l = PeekL(*Fixture + 4)
  Protected postCount.l = PeekL(*Fixture + 8)
  Protected payloadBytes.l = PeekL(*Fixture + 12 + postCount * 8)
  Protected *payload.Byte = *Fixture + 16 + postCount * 8
  Protected *entry.SpritePatchEntry
  Protected *columns.MaskedColumnSource
  Protected *posts.MaskedPost
  Protected i.l

  FillMemory(*Cache, Int(SizeOf(SpritePatchCache)), 0)
  *Cache\Magic = #SPRITECACHE_Magic
  *Cache\Ready = 1
  *Cache\Count = 1
  *Cache\Capacity = 1
  *Cache\Entries = AllocateMemory(Int(SizeOf(SpritePatchEntry)))
  If *Cache\Entries = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Cache\Entries, Int(SizeOf(SpritePatchEntry)), 0)
  *entry = *Cache\Entries
  *entry\WadIndex = 0
  *entry\Width = width
  *entry\Height = height
  *entry\Columns = AllocateMemory(Int(width) * SizeOf(MaskedColumnSource))
  *entry\Posts = AllocateMemory(Int(postCount) * SizeOf(MaskedPost))
  *entry\Data = AllocateMemory(payloadBytes)
  If *entry\Columns = 0 Or *entry\Posts = 0 Or *entry\Data = 0
    ProcedureReturn #False
  EndIf
  *entry\PostCount = postCount
  *entry\DataBytes = payloadBytes
  For i = 0 To postCount - 1
    *posts = *entry\Posts + i * SizeOf(MaskedPost)
    *posts\TopDelta = PeekL(*Fixture + 12 + i * 8)
    *posts\Length = PeekL(*Fixture + 16 + i * 8)
    *posts\DataOffset = 0
  Next
  For i = 0 To payloadBytes - 1
    PokeA(*entry\Data + i, PeekA(*payload + i))
  Next
  For i = 0 To width - 1
    *columns = *entry\Columns + i * SizeOf(MaskedColumnSource)
    *columns\Kind = #MASKEDCACHE_KindDirect
    *columns\PostCount = postCount
    *columns\FirstPost = 0
    *columns\DataOffset = 0
  Next
  ProcedureReturn #True
EndProcedure

Procedure UnitReadRecord(*Fixture.Long, Index.l, *Rec.SpriteVisRecord)
  Protected *base.Long = *Fixture + Index * 29 * 4

  *Rec\ThingOrdinal = PeekL(*base + 0)
  *Rec\ProjectionOrdinal = PeekL(*base + 4)
  *Rec\Sector = PeekL(*base + 8)
  *Rec\Subsector = PeekL(*base + 12)
  *Rec\PatchWadIndex = PeekL(*base + 16)
  *Rec\PatchSlot = PeekL(*base + 20)
  *Rec\Flip = PeekL(*base + 24)
  *Rec\X1Unclipped = PeekL(*base + 28)
  *Rec\X2Unclipped = PeekL(*base + 32)
  *Rec\X1 = PeekL(*base + 28)
  *Rec\X2 = PeekL(*base + 32)
  *Rec\GX = PeekL(*base + 36)
  *Rec\GY = PeekL(*base + 40)
  *Rec\GZ = PeekL(*base + 44)
  *Rec\GZT = PeekL(*base + 48)
  *Rec\Scale = PeekL(*base + 52)
  *Rec\TextureMid = PeekL(*base + 56)
  *Rec\StartFrac = PeekL(*base + 60)
  *Rec\Xiscale = PeekL(*base + 64)
  *Rec\Width = PeekL(*base + 68)
  *Rec\Height = PeekL(*base + 72)
  *Rec\LeftOffset = PeekL(*base + 76)
  *Rec\TopOffset = PeekL(*base + 80)
  *Rec\LightNum = PeekL(*base + 84)
  *Rec\ScaleIndex = PeekL(*base + 88)
  *Rec\MapIndex = PeekL(*base + 92)
  *Rec\Fullbright = PeekL(*base + 96)
  *Rec\Shadow = PeekL(*base + 100)
  *Rec\FrameIndex = PeekL(*base + 104)
  *Rec\Rotation = PeekL(*base + 108)
  *Rec\Flags = PeekL(*base + 112)
EndProcedure

Procedure.i UnitMakeVisSet(*Set.SpriteVisSet, *Fixture.Long, Count.l)
  Protected rec.SpriteVisRecord
  Protected i.l

  FillMemory(*Set, Int(SizeOf(SpriteVisSet)), 0)
  *Set\Magic = #SPRITEPROJ_Magic
  *Set\Ready = 1
  *Set\Visible = Count
  *Set\Capacity = Count
  If Count > 0
    *Set\Records = AllocateMemory(Int(Count) * SizeOf(SpriteVisRecord))
    *Set\Order = AllocateMemory(Int(Count) * SizeOf(Long))
    If *Set\Records = 0 Or *Set\Order = 0
      ProcedureReturn #False
    EndIf
  EndIf
  For i = 0 To Count - 1
    UnitReadRecord(*Fixture, i, @rec)
    CopyMemory(@rec, *Set\Records + i * SizeOf(SpriteVisRecord),
               Int(SizeOf(SpriteVisRecord)))
    PokeL(*Set\Order + i * SizeOf(Long), i)
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i UnitEmptyDrawSegs(*Frame.DrawSegFrame)
  FillMemory(*Frame, Int(SizeOf(DrawSegFrame)), 0)
  *Frame\Magic = #DRAWSEGS_Magic
  *Frame\Ready = 1
  *Frame\Count = 0
  ProcedureReturn #True
EndProcedure

Procedure.i UnitMakeDrawSegs(*Frame.DrawSegFrame)
  Protected *records.DrawSegRecord
  Protected *clip.Long
  Protected i.l

  FillMemory(*Frame, Int(SizeOf(DrawSegFrame)), 0)
  *Frame\Magic = #DRAWSEGS_Magic
  *Frame\Ready = 1
  *Frame\Count = 2
  *Frame\Capacity = 2
  *Frame\Records = AllocateMemory(2 * SizeOf(DrawSegRecord))
  *Frame\ClipCells = AllocateMemory(320 * 5 * SizeOf(Long))
  *Frame\Pending = AllocateMemory(320)
  If *Frame\Records = 0 Or *Frame\ClipCells = 0 Or *Frame\Pending = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Frame\Records, 2 * SizeOf(DrawSegRecord), 0)
  FillMemory(*Frame\Pending, 320, 0)
  *clip = *Frame\ClipCells
  For i = 0 To 319
    PokeL(*clip + i * 4, -1)
    PokeL(*clip + (320 + i) * 4, 200)
    PokeL(*clip + (960 + i) * 4, 65)
    PokeL(*clip + (1280 + i) * 4, 68)
    If i >= 100 And i <= 219
      PokeL(*clip + (640 + i) * 4, 0)
      PokeA(*Frame\Pending + (i - 100), 1)
    EndIf
  Next
  *records = *Frame\Records
  *records\FirstX = 100
  *records\LastX = 219
  *records\Scale1 = 65536
  *records\Scale2 = 65536
  *records\Silhouette = 0
  *records\BsilHeight = 2147483647
  *records\TsilHeight = -2147483648
  *records\TopClipKind = #DRAWSEGS_ClipSnapshot
  *records\TopClipOffset = 0
  *records\BottomClipKind = #DRAWSEGS_ClipSnapshot
  *records\BottomClipOffset = 320
  *records\Masked = 1
  *records\MaskedColumnOffset = 640
  *records\MaskedPendingOffset = 0
  *records\MaskedColumnCount = 120
  *records\MaskedWidth = 8
  *records\MaskedWidthMask = 7
  *records\MaskedHeight = 32
  *records\MaskedTextureMid = 0
  *records\LightNum = 0
  *records\Complete = 1
  *records = *Frame\Records + SizeOf(DrawSegRecord)
  *records\FirstX = 50
  *records\LastX = 269
  *records\Scale1 = 65536
  *records\Scale2 = 65536
  *records\Silhouette = #DRAWSEGS_SIL_BOTH
  *records\BsilHeight = 0
  *records\TsilHeight = 0
  *records\TopClipKind = #DRAWSEGS_ClipSnapshot
  *records\TopClipOffset = 960
  *records\BottomClipKind = #DRAWSEGS_ClipSnapshot
  *records\BottomClipOffset = 1280
  *records\Complete = 1
  *Frame\MaskedRecords = 1
  *Frame\MaskedCells = 120
  *Frame\PendingColumns = 120
  ProcedureReturn #True
EndProcedure

Procedure.i UnitMakeMasked(*Cache.MaskedTextureCache, *Fixture.Long)
  Protected width.l = PeekL(*Fixture)
  Protected height.l = PeekL(*Fixture + 4)
  Protected postCount.l = PeekL(*Fixture + 8)
  Protected payloadBytes.l = PeekL(*Fixture + 12 + postCount * 8)
  Protected *payload.Byte = *Fixture + 16 + postCount * 8
  Protected *entry.MaskedTextureEntry
  Protected *columns.MaskedColumnSource
  Protected *posts.MaskedPost
  Protected i.l

  FillMemory(*Cache, Int(SizeOf(MaskedTextureCache)), 0)
  *Cache\Magic = #MASKEDCACHE_Magic
  *Cache\Ready = 1
  *Cache\Count = 1
  *Cache\Capacity = 1
  *Cache\Entries = AllocateMemory(Int(SizeOf(MaskedTextureEntry)))
  If *Cache\Entries = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*Cache\Entries, Int(SizeOf(MaskedTextureEntry)), 0)
  *entry = *Cache\Entries
  *entry\Width = width
  *entry\Height = height
  *entry\WidthMask = 7
  *entry\Columns = AllocateMemory(Int(width) * SizeOf(MaskedColumnSource))
  *entry\Posts = AllocateMemory(Int(postCount) * SizeOf(MaskedPost))
  *entry\Data = AllocateMemory(payloadBytes)
  If *entry\Columns = 0 Or *entry\Posts = 0 Or *entry\Data = 0
    ProcedureReturn #False
  EndIf
  *entry\PostCount = postCount
  *entry\DataBytes = payloadBytes
  For i = 0 To postCount - 1
    *posts = *entry\Posts + i * SizeOf(MaskedPost)
    *posts\TopDelta = PeekL(*Fixture + 12 + i * 8)
    *posts\Length = PeekL(*Fixture + 16 + i * 8)
  Next
  For i = 0 To payloadBytes - 1
    PokeA(*entry\Data + i, PeekA(*payload + i))
  Next
  For i = 0 To width - 1
    *columns = *entry\Columns + i * SizeOf(MaskedColumnSource)
    *columns\Kind = #MASKEDCACHE_KindDirect
    *columns\PostCount = postCount
  Next
  ProcedureReturn #True
EndProcedure

Procedure.i UnitRunManual(*Records.Long, RecordCount.l, *PatchFixture.Long,
                          UseDrawSegs.i, UseMasked.i, Stage.l,
                          *Out.UnitManualResult)
  Protected frame.FrameBuffer
  Protected spriteOverlay.i
  Protected maskedOverlay.i
  Protected visSet.SpriteVisSet
  Protected spriteCache.SpritePatchCache
  Protected maskedCache.MaskedTextureCache
  Protected drawSegs.DrawSegFrame
  Protected table.WallScalelightTable
  Protected colormap.ColormapSet
  Protected tally.SpriteDrawTally
  Protected maskedTally.MaskedDrawTally
  Protected context.SpriteDrawContext
  Protected ok.i

  *Out\Ready = 0
  spriteOverlay = AllocateMemory(64000)
  maskedOverlay = AllocateMemory(64000)
  If spriteOverlay = 0 Or maskedOverlay = 0
    ProcedureReturn #False
  EndIf
  FillMemory(@*Out\SpriteMask, 64000, 0)
  FillMemory(@*Out\MaskedMask, 64000, 0)
  If FrameBufferCreate(@frame, 320, 200) = #False
    FreeMemory(spriteOverlay)
    FreeMemory(maskedOverlay)
    ProcedureReturn #False
  EndIf
  FrameBufferClear(@frame, #SPRGOLD_BasePixel)
  If UnitMakeColormap(@colormap) = #False Or UnitMakeTable(@table) = #False Or
     UnitMakeVisSet(@visSet, *Records, RecordCount) = #False Or
     UnitMakePatch(@spriteCache, *PatchFixture) = #False
    ProcedureReturn #False
  EndIf
  If UseDrawSegs
    If UnitMakeDrawSegs(@drawSegs) = #False
      ProcedureReturn #False
    EndIf
  Else
    UnitEmptyDrawSegs(@drawSegs)
  EndIf
  If UseMasked
    If UnitMakeMasked(@maskedCache, ?SPRGOLD_S2_MaskedPatch) = #False
      ProcedureReturn #False
    EndIf
  Else
    maskedCache\Magic = #MASKEDCACHE_Magic
    maskedCache\Ready = 1
  EndIf
  context\Magic = #SPRITEDRAW_Magic
  context\Ready = 1
  SpriteDrawTallyReset(@tally)
  MaskedDrawTallyReset(@maskedTally)
  ok = SpriteRenderMaskedFrame(@visSet, @drawSegs, @spriteCache, @maskedCache,
                               @table, @colormap, @frame, spriteOverlay,
                               maskedOverlay, @tally, @maskedTally, @context,
                               Stage)
  If ok
    *Out\Frame = frame
    CopyMemory(@tally, @*Out\Tally, Int(SizeOf(SpriteDrawTally)))
    CopyMemory(@maskedTally, @*Out\MaskedTally, Int(SizeOf(MaskedDrawTally)))
    CopyMemory(spriteOverlay, @*Out\SpriteMask, 64000)
    CopyMemory(maskedOverlay, @*Out\MaskedMask, 64000)
    *Out\Ready = 1
    ; Caller owns the copied framebuffer now.
    frame\Magic = 0
    frame\Pixels = 0
  EndIf
  FrameBufferReset(@frame)
  FreeMemory(spriteOverlay)
  FreeMemory(maskedOverlay)
  SpriteVisSetReset(@visSet)
  SpritePatchCacheReset(@spriteCache)
  MaskedTextureCacheReset(@maskedCache)
  DrawSegFrameReset(@drawSegs)
  WallScalelightTableReset(@table)
  ColormapReset(@colormap)
  ProcedureReturn ok
EndProcedure

Procedure UnitMakeWorldOne(*World.WorldThingsResult, *Thing.WorldThing)
  FillMemory(*World, Int(SizeOf(WorldThingsResult)), 0)
  *World\Magic = #WORLDTHINGS_Magic
  *World\Ready = 1
  *World\ThingCount = 1
  *World\Admitted = 1
  *World\Listed = 1
  *World\SectorCount = 1
  *World\Capacity = 1
  *World\Things = AllocateMemory(Int(SizeOf(WorldThing)))
  *World\SectorHeads = AllocateMemory(Int(SizeOf(Long)))
  *World\SectorCounts = AllocateMemory(Int(SizeOf(Long)))
  If *World\Things = 0 Or *World\SectorHeads = 0 Or *World\SectorCounts = 0
    ProcedureReturn #False
  EndIf
  CopyMemory(*Thing, *World\Things, Int(SizeOf(WorldThing)))
  PokeL(*World\SectorHeads, 0)
  PokeL(*World\SectorCounts, 1)
  ProcedureReturn #True
EndProcedure

Procedure UnitMakeVisitsOne(*Visits.WorldSectorVisits)
  FillMemory(*Visits, Int(SizeOf(WorldSectorVisits)), 0)
  *Visits\Magic = #SPRITEPROJ_Magic
  *Visits\Ready = 1
  *Visits\VisitCount = 1
  *Visits\SectorCount = 1
  *Visits\UniqueSectors = 1
  *Visits\Capacity = 1
  *Visits\SectorOrder = AllocateMemory(Int(SizeOf(Long)))
  *Visits\Seen = AllocateMemory(1)
  If *Visits\SectorOrder = 0 Or *Visits\Seen = 0
    ProcedureReturn #False
  EndIf
  PokeL(*Visits\SectorOrder, 0)
  PokeA(*Visits\Seen, 1)
  ProcedureReturn #True
EndProcedure

CompilerEndIf
