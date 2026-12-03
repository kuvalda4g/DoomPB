; -----------------------------------------------------------------------------
; DoomPB - M4-04 synthetic sprite/masked integration tests SPI01-SPI03
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; No-IWAD suite. Builds manual synthetic vis/drawseg/cache structures from the
; independent Python fixture and runs the production R_DrawMasked-equivalent.
; Compares exact 64,000-byte frames, hashes, ordering, partial masked
; consumption, union/intersection and deterministic fuzz. Exit 0 on success.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "sprite_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Renderer/SpriteDraw.pbi"
XIncludeFile "../fixtures/m4_sprite_golden.pbi"

#SPITEST_W = 320
#SPITEST_H = 200
#SPITEST_Pixels = 64000
#SPITEST_FNV_Offset = -3750763034362895579
#SPITEST_FNV_Prime = 1099511628211

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Procedure BeginCase(Id.s, Title.s)
  gCaseCount + 1
  PrintN("")
  PrintN("CASE " + Id + ": " + Title)
EndProcedure

Procedure Check(Ok.i, Description.s)
  gAssertionCount + 1
  If Ok
    PrintN("  ok: " + Description)
  Else
    gFailureCount + 1
    PrintN("  FAIL: " + Description)
  EndIf
EndProcedure

Procedure.q FrameHash(*Frame.FrameBuffer)
  Protected hash.q = #SPITEST_FNV_Offset
  Protected i.i

  If *Frame = 0 Or *Frame\Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SPITEST_Pixels - 1
    hash = hash ! PeekA(*Frame\Pixels + i)
    hash = hash * #SPITEST_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.i FrameMismatch(*Frame.FrameBuffer, *Expected.Byte)
  Protected i.i
  Protected mismatch.l = 0

  For i = 0 To #SPITEST_Pixels - 1
    If PeekA(*Frame\Pixels + i) <> PeekA(*Expected + i)
      mismatch + 1
    EndIf
  Next
  ProcedureReturn mismatch
EndProcedure

Procedure.i MakeColormap(*Cm.ColormapSet)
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

Procedure.i MakeTable(*Table.WallScalelightTable)
  Protected *map.Long
  Protected i.l

  *map = AllocateMemory(16 * 48 * 4)
  If *map = 0
    ProcedureReturn #False
  EndIf
  For i = 0 To 16 * 48 - 1
    PokeL(*map + i * 4, 0)
  Next
  *Table\Magic = #LIGHT_Magic
  *Table\Ready = 1
  *Table\Count = 16 * 48
  *Table\Capacity = 16 * 48
  *Table\MapIndex = *map
  ProcedureReturn #True
EndProcedure

; Build one uniform-column patch entry from fixture layout:
; width,height,postCount,(topdelta,length)*,payloadBytes,payload...
Procedure.i MakePatchCache(*Cache.SpritePatchCache, *OutEntry.SpritePatchEntry,
                          *Fixture.Long)
  Protected width.l = PeekL(*Fixture)
  Protected height.l = PeekL(*Fixture + 4)
  Protected postCount.l = PeekL(*Fixture + 8)
  Protected payloadBytes.l = PeekL(*Fixture + 12 + postCount * 8)
  Protected *payload.Byte = *Fixture + 16 + postCount * 8
  Protected *columns.MaskedColumnSource
  Protected *posts.MaskedPost
  Protected *data.Byte
  Protected *dstEntry.SpritePatchEntry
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
  *dstEntry = *Cache\Entries
  *dstEntry\WadIndex = 0
  *dstEntry\Width = width
  *dstEntry\Height = height
  *dstEntry\Columns = AllocateMemory(Int(width) * SizeOf(MaskedColumnSource))
  *dstEntry\Posts = AllocateMemory(Int(postCount) * SizeOf(MaskedPost))
  *dstEntry\Data = AllocateMemory(payloadBytes)
  If *dstEntry\Columns = 0 Or *dstEntry\Posts = 0 Or *dstEntry\Data = 0
    ProcedureReturn #False
  EndIf
  *dstEntry\PostCount = postCount
  *dstEntry\DataBytes = payloadBytes
  For i = 0 To postCount - 1
    *posts = *dstEntry\Posts + i * SizeOf(MaskedPost)
    *posts\TopDelta = PeekL(*Fixture + 12 + i * 8)
    *posts\Length = PeekL(*Fixture + 16 + i * 8)
    *posts\DataOffset = 0
  Next
  For i = 0 To payloadBytes - 1
    PokeA(*dstEntry\Data + i, PeekA(*payload + i))
  Next
  For i = 0 To width - 1
    *columns = *dstEntry\Columns + i * SizeOf(MaskedColumnSource)
    *columns\Kind = #MASKEDCACHE_KindDirect
    *columns\PostCount = postCount
    *columns\FirstPost = 0
    *columns\DataOffset = 0
  Next
  CopyMemory(*dstEntry, *OutEntry, Int(SizeOf(SpritePatchEntry)))
  ProcedureReturn #True
EndProcedure

Procedure.i MakeVisSet(*Set.SpriteVisSet, *Records.Long, Count.l)
  FillMemory(*Set, Int(SizeOf(SpriteVisSet)), 0)
  *Set\Magic = #SPRITEPROJ_Magic
  *Set\Ready = 1
  *Set\Visible = Count
  *Set\Capacity = Count
  *Set\Records = AllocateMemory(Int(Count) * SizeOf(SpriteVisRecord))
  *Set\Order = AllocateMemory(Int(Count) * SizeOf(Long))
  If *Set\Records = 0 Or *Set\Order = 0
    ProcedureReturn #False
  EndIf
  CopyMemory(*Records, *Set\Records, Int(Count) * SizeOf(SpriteVisRecord))
  ProcedureReturn #True
EndProcedure

Procedure ReadRecord(*Fixture.Long, Index.l, *Rec.SpriteVisRecord)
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

Procedure.i EmptyDrawSegs(*Frame.DrawSegFrame)
  FillMemory(*Frame, Int(SizeOf(DrawSegFrame)), 0)
  *Frame\Magic = #DRAWSEGS_Magic
  *Frame\Ready = 1
  *Frame\Count = 0
  ProcedureReturn #True
EndProcedure

Procedure.i MakeScene2DrawSegs(*Frame.DrawSegFrame)
  Protected *records.DrawSegRecord
  Protected *clip.Long
  Protected *pending.Byte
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
    PokeL(*clip + i * 4, PeekL(?SPRGOLD_S2_Ds0ClipTop + i * 4))
    PokeL(*clip + (320 + i) * 4, PeekL(?SPRGOLD_S2_Ds0ClipBottom + i * 4))
    PokeL(*clip + (960 + i) * 4, PeekL(?SPRGOLD_S2_Ds1ClipTop + i * 4))
    PokeL(*clip + (1280 + i) * 4, PeekL(?SPRGOLD_S2_Ds1ClipBottom + i * 4))
    If i >= 100 And i <= 219
      PokeL(*clip + (640 + i) * 4, 0)
      PokeA(*Frame\Pending + (i - 100), 1)
    EndIf
  Next

  *records = *Frame\Records
  *records\SpanIndex = 0
  *records\Seg = 0
  *records\FirstX = 100
  *records\LastX = 219
  *records\Scale1 = 65536
  *records\Scale2 = 65536
  *records\ScaleStep = 0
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
  *records\MaskedShortHeight = 32
  *records\MaskedTextureMid = 0
  *records\LightNum = 0
  *records\CapturedColumns = 120
  *records\Complete = 1
  *records = *Frame\Records + SizeOf(DrawSegRecord)
  *records\SpanIndex = 1
  *records\Seg = 1
  *records\FirstX = 50
  *records\LastX = 269
  *records\Scale1 = 65536
  *records\Scale2 = 65536
  *records\ScaleStep = 0
  *records\Silhouette = #DRAWSEGS_SIL_BOTH
  *records\BsilHeight = 0
  *records\TsilHeight = 0
  *records\TopClipKind = #DRAWSEGS_ClipSnapshot
  *records\TopClipOffset = 960
  *records\BottomClipKind = #DRAWSEGS_ClipSnapshot
  *records\BottomClipOffset = 1280
  *records\Masked = 0
  *records\CapturedColumns = 320
  *records\Complete = 1
  *Frame\MaskedRecords = 1
  *Frame\MaskedCells = 120
  *Frame\CapturedColumns = 120
  *Frame\PendingColumns = 120
  ProcedureReturn #True
EndProcedure

Procedure.i MakeMaskedCache(*Cache.MaskedTextureCache)
  Protected *entry.MaskedTextureEntry
  Protected *columns.MaskedColumnSource
  Protected *posts.MaskedPost
  Protected *data.Byte
  Protected *fixture.Long = ?SPRGOLD_S2_MaskedPatch
  Protected width.l = PeekL(*fixture)
  Protected height.l = PeekL(*fixture + 4)
  Protected postCount.l = PeekL(*fixture + 8)
  Protected payloadBytes.l = PeekL(*Fixture + 12 + postCount * 8)
  Protected *payload.Byte = *fixture + 16 + postCount * 8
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
  *entry\CatalogIndex = 0
  *entry\Width = width
  *entry\Height = height
  *entry\WidthMask = 7
  *entry\ShortHeight = height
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
    *posts\TopDelta = PeekL(*fixture + 12 + i * 8)
    *posts\Length = PeekL(*fixture + 16 + i * 8)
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

Procedure.i RunScene(*Records.Long, RecordCount.l, *PatchFixture.Long,
                     *Expected.Byte, UseDrawSegs.i, UseMasked.i,
                     *OutHash.Quad, *OutFrame.FrameBuffer,
                     *OutTally.SpriteDrawTally,
                     *OutMaskedTally.MaskedDrawTally,
                     TestFailureStage.l = 0)
  Protected frame.FrameBuffer
  Protected spriteOverlay.i = AllocateMemory(#SPITEST_Pixels)
  Protected maskedOverlay.i = AllocateMemory(#SPITEST_Pixels)
  Protected visSet.SpriteVisSet
  Protected spriteCache.SpritePatchCache
  Protected entry.SpritePatchEntry
  Protected maskedCache.MaskedTextureCache
  Protected drawSegs.DrawSegFrame
  Protected table.WallScalelightTable
  Protected colormap.ColormapSet
  Protected tally.SpriteDrawTally
  Protected maskedTally.MaskedDrawTally
  Protected context.SpriteDrawContext
  Protected rec.SpriteVisRecord
  Protected i.l
  Protected ok.i = #False

  If FrameBufferCreate(@frame, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  FrameBufferClear(@frame, #SPRGOLD_BasePixel)
  FillMemory(spriteOverlay, #SPITEST_Pixels, 0)
  FillMemory(maskedOverlay, #SPITEST_Pixels, 0)
  If MakeColormap(@colormap) = #False Or MakeTable(@table) = #False
    ProcedureReturn #False
  EndIf
  If MakeVisSet(@visSet, *Records, RecordCount) = #False
    ProcedureReturn #False
  EndIf
  For i = 0 To RecordCount - 1
    ReadRecord(*Records, i, @rec)
    CopyMemory(@rec, visSet\Records + i * SizeOf(SpriteVisRecord),
               Int(SizeOf(SpriteVisRecord)))
    PokeL(visSet\Order + i * 4, i)
  Next
  If MakePatchCache(@spriteCache, @entry, *PatchFixture) = #False
    ProcedureReturn #False
  EndIf
  If UseDrawSegs
    If MakeScene2DrawSegs(@drawSegs) = #False
      ProcedureReturn #False
    EndIf
  Else
    EmptyDrawSegs(@drawSegs)
  EndIf
  If UseMasked
    If MakeMaskedCache(@maskedCache) = #False
      ProcedureReturn #False
    EndIf
  Else
    FillMemory(@maskedCache, Int(SizeOf(MaskedTextureCache)), 0)
    maskedCache\Magic = #MASKEDCACHE_Magic
    maskedCache\Ready = 1
  EndIf
  FillMemory(@context, Int(SizeOf(SpriteDrawContext)), 0)
  context\Magic = #SPRITEDRAW_Magic
  context\Ready = 1
  context\SegCount = 2
  SpriteDrawTallyReset(@tally)
  MaskedDrawTallyReset(@maskedTally)
  ok = SpriteRenderMaskedFrame(@visSet, @drawSegs, @spriteCache, @maskedCache,
                               @table, @colormap, @frame, spriteOverlay,
                               maskedOverlay, @tally, @maskedTally, @context,
                               TestFailureStage)
  If ok
    *OutHash\q = FrameHash(@frame)
    CopyMemory(@frame, *OutFrame, Int(SizeOf(FrameBuffer)))
    *OutFrame\Pixels = AllocateMemory(#SPITEST_Pixels)
    CopyMemory(frame\Pixels, *OutFrame\Pixels, #SPITEST_Pixels)
    *OutFrame\Magic = #FRAMEBUFFER_Magic
    *OutFrame\Width = 320
    *OutFrame\Height = 200
    *OutFrame\PixelCount = #SPITEST_Pixels
    If *OutTally <> 0
      CopyMemory(@tally, *OutTally, Int(SizeOf(SpriteDrawTally)))
    EndIf
    If *OutMaskedTally <> 0
      CopyMemory(@maskedTally, *OutMaskedTally, Int(SizeOf(MaskedDrawTally)))
    EndIf
  EndIf
  ; Release test-owned objects (frame pixels were copied above).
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

Structure SynthScene
  PNames.PNamesTable
  Textures.TextureCatalog
  Flats.FlatCatalog
  Colormap.ColormapSet
  Level.MapLevel
  Projection.Projection
  View.WallView
  Sky.SkyConfig
  Masked.MaskedRenderConfig
  Sprites.SpriteCatalog
  SpriteConfig.SpriteRenderConfig
  Thing.l
  Sub.l
  Sector.l
  Open.i
EndStructure

Procedure.i SynthBuildScene(Name.s, Variant.l, OmitSarga.i, BrokenSprite.i)
  Protected Dim things.WallTexThingSpec(4)

  things(0)\X = 0 : things(0)\Y = 0 : things(0)\Angle = 0 : things(0)\Type = 1 : things(0)\Options = 0
  things(1)\X = 128 : things(1)\Y = 0 : things(1)\Angle = 0 : things(1)\Type = 3004 : things(1)\Options = 4
  things(2)\X = 128 : things(2)\Y = 64 : things(2)\Angle = 0 : things(2)\Type = 3001 : things(2)\Options = 4
  things(3)\X = 100 : things(3)\Y = 20 : things(3)\Angle = 0 : things(3)\Type = 58 : things(3)\Options = 4
  things(4)\X = 200 : things(4)\Y = 0 : things(4)\Angle = 0 : things(4)\Type = 2028 : things(4)\Options = 4
  ProcedureReturn SpriteSupportBuildWad(Name, @things(0), 5, Variant, 0, 0,
                                        OmitSarga, BrokenSprite)
EndProcedure

Procedure.i SynthOpen(*S.SynthScene, Name.s)
  If WADOpen(WallTexFixturePath(Name)) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@*S\PNames, @*S\Textures) = #False Or
     WallTexDecodeWallFlats(@*S\Flats) = #False Or
     WallTexDecodeWallColormap(@*S\Colormap) = #False
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", @*S\Level) = #False Or
     MapLevelValidateResources(@*S\Level, @*S\Flats, @*S\Textures) = #False
    ProcedureReturn #False
  EndIf
  If ProjectionInitClassic(@*S\Projection) = #False Or
     WallRenderPlayerStartView(@*S\Level, @*S\View, @*S\Thing, @*S\Sub,
                               @*S\Sector) = #False
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName("E1M1", @*S\Sky) = #False Or
     MaskedRenderConfigInit(@*S\Masked, #True) = #False Or
     SpriteCatalogBuild(@*S\Sprites) = #False Or
     SpriteRenderConfigInit(@*S\SpriteConfig, #True, @*S\Sprites) = #False
    ProcedureReturn #False
  EndIf
  *S\Open = 1
  ProcedureReturn #True
EndProcedure

Procedure SynthClose(*S.SynthScene)
  If *S\Open = 0
    ProcedureReturn
  EndIf
  SpriteCatalogReset(@*S\Sprites)
  WallViewReset(@*S\View)
  ProjectionReset(@*S\Projection)
  MapLevelReset(@*S\Level)
  FlatCatalogReset(@*S\Flats)
  TextureCatalogReset(@*S\Textures)
  PNamesReset(@*S\PNames)
  ColormapReset(@*S\Colormap)
  WADClose()
  *S\Open = 0
EndProcedure

Procedure FillPattern(*Frame.FrameBuffer, Value.l)
  Protected i.i
  For i = 0 To #SPITEST_Pixels - 1
    PokeA(*Frame\Pixels + i, Value)
  Next
EndProcedure

Procedure.i FramePatternUnchanged(*Frame.FrameBuffer, Value.l)
  Protected i.i
  For i = 0 To #SPITEST_Pixels - 1
    If PeekA(*Frame\Pixels + i) <> Value
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

Procedure SPI04Case()
  Protected tmpDirOk.i
  Protected scene.SynthScene
  Protected target.FrameBuffer
  Protected frame.FrameBuffer
  Protected result.PlaneRenderResult
  Protected tally.SpriteDrawTally
  Protected maskedTally.MaskedDrawTally
  Protected hash.q
  Protected hashA.q
  Protected hashB.q
  Protected hashA2.q
  Protected goldenPixels.i = 0
  Protected pattern.i = $5A
  Protected stage.l
  Protected ok.i
  Protected i.i
  Protected *saved.Byte

  BeginCase("SPI04", "resource lifecycle, deterministic repeat, rollback and A-B-A")
  tmpDirOk = WallTexPrepareFixtureDirectory()
  Check(tmpDirOk, "synthetic fixture directory available")
  If tmpDirOk = 0
    ProcedureReturn
  EndIf

  If SynthBuildScene("sprlife_a.wad", 0, #False, #False) = #False
    Check(#False, "scene A PWAD build")
    ProcedureReturn
  EndIf
  If SynthBuildScene("sprlife_b.wad", 1, #False, #False) = #False
    Check(#False, "scene B PWAD build")
    ProcedureReturn
  EndIf
  If SynthBuildScene("sprlife_missing.wad", 0, #True, #False) = #False Or
     SynthBuildScene("sprlife_broken.wad", 0, #False, #True) = #False
    Check(#False, "malformed PWAD builds")
    ProcedureReturn
  EndIf

  If FrameBufferCreate(@target, 320, 200) = #False
    Check(#False, "target framebuffer")
    ProcedureReturn
  EndIf
  PlaneRenderResultReset(@result)

  If SynthOpen(@scene, "sprlife_a.wad") = #False
    Check(#False, "scene A resource open")
    SynthClose(@scene)
    FrameBufferReset(@target)
    ProcedureReturn
  EndIf
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  Check(ok, "scene A sprite-enabled render")
  If ok
    hashA = result\Hash
    goldenPixels = result\SpriteUniquePixels
    Check(Bool(goldenPixels > 0), "scene A has visible sprite pixels")
  EndIf
  If ok
    ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                          @scene\Flats, @scene\Textures, @scene\Colormap,
                          @target, @result, #False, 0, @scene\Sky,
                          @scene\Masked, @scene\SpriteConfig)
    Check(Bool(ok And result\Hash = hashA), "scene A repeat hash deterministic")
  EndIf

  ; Late draw-stage injections on the manual masked interleave scene.
  For stage = 3 To 5 Step 2
    ok = RunScene(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch,
                  ?SPRGOLD_S2_Frame, #True, #True, @hash, @frame,
                  @tally, @maskedTally, stage)
    Check(Bool(ok = 0), "manual interleave injected failure stage " + Str(stage))
    Check(Bool(FindString(SpriteDrawLastError(), "injected") > 0),
          "stage " + Str(stage) + " reported its injection point")
  Next

  ; Transactional failures at prepared/base/first-sprite stages.
  For stage = 1 To 4
    If stage = 3
      Continue
    EndIf
    FillPattern(@target, pattern)
    scene\SpriteConfig\TestFailureStage = stage
    ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                          @scene\Flats, @scene\Textures, @scene\Colormap,
                          @target, @result, #False, 0, @scene\Sky,
                          @scene\Masked, @scene\SpriteConfig)
    Check(Bool(ok = 0), "injected sprite failure stage " + Str(stage))
    Check(Bool(result\Ready = 0), "failure stage " + Str(stage) + " leaves result unpublished")
    Check(FramePatternUnchanged(@target, pattern), "failure stage " + Str(stage) + " leaves target bytes unchanged")
    scene\SpriteConfig\TestFailureStage = 0
  Next
  FillPattern(@target, pattern)
  scene\SpriteConfig\TestFailureStage = 0
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  Check(Bool(ok And result\Hash = hashA), "post-failure repeat equals scene A golden hash")
  SynthClose(@scene)

  ; A -> B -> A with same numeric lump indices and different payloads.
  If SynthOpen(@scene, "sprlife_b.wad") = #False
    Check(#False, "scene B resource open")
    SynthClose(@scene)
    FrameBufferReset(@target)
    ProcedureReturn
  EndIf
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  Check(ok, "scene B sprite-enabled render")
  hashB = result\Hash
  Check(Bool(ok And hashB <> hashA), "scene B differs from scene A")
  SynthClose(@scene)

  If SynthOpen(@scene, "sprlife_a.wad") = #False
    Check(#False, "scene A reopen")
    SynthClose(@scene)
    FrameBufferReset(@target)
    ProcedureReturn
  EndIf
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  hashA2 = result\Hash
  Check(Bool(ok And hashA2 = hashA), "A-B-A reopen reproduces scene A hash")
  SynthClose(@scene)

  ; Missing selected sprite resources and malformed selected PATCH.
  If SynthOpen(@scene, "sprlife_missing.wad") = #False
    Check(#False, "missing-sprite scene open")
    SynthClose(@scene)
    FrameBufferReset(@target)
    ProcedureReturn
  EndIf
  FillPattern(@target, pattern)
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  Check(Bool(ok = 0), "missing selected sprite frame-set fails")
  Check(FramePatternUnchanged(@target, pattern), "missing sprite leaves target unchanged")
  SynthClose(@scene)

  If SynthOpen(@scene, "sprlife_broken.wad") = #False
    Check(#False, "broken-patch scene open")
    SynthClose(@scene)
    FrameBufferReset(@target)
    ProcedureReturn
  EndIf
  FillPattern(@target, pattern)
  ok = PlaneRenderFrame(@scene\Level, @scene\View, @scene\Projection,
                        @scene\Flats, @scene\Textures, @scene\Colormap,
                        @target, @result, #False, 0, @scene\Sky,
                        @scene\Masked, @scene\SpriteConfig)
  Check(Bool(ok = 0), "malformed selected sprite PATCH fails")
  Check(FramePatternUnchanged(@target, pattern), "malformed PATCH leaves target unchanged")
  SynthClose(@scene)

  FrameBufferReset(@target)
  PlaneRenderResultReset(@result)
  WallTexCleanupFixtureDirectory()
EndProcedure

Procedure Main()
  OpenConsole()
  Protected hash.q
  Protected frame.FrameBuffer
  Protected record.SpriteVisRecord
  Protected mismatch.l
  Protected tally.SpriteDrawTally
  Protected maskedTally.MaskedDrawTally

  BeginCase("SPI01", "synthetic room depth/order/flip/offsets/fullbright")
  If RunScene(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch,
              ?SPRGOLD_S1_Frame, #False, #False, @hash, @frame,
              @tally, @maskedTally) = #False
    Check(#False, "SPI01 production draw failed")
  Else
    Check(Bool(hash = #SPRGOLD_S1_Hash), "SPI01 FNV-1a64 frame hash")
    mismatch = FrameMismatch(@frame, ?SPRGOLD_S1_Frame)
    Check(Bool(mismatch = 0), "SPI01 exact 64000-byte frame (mismatch " + Str(mismatch) + ")")
    Check(Bool(tally\Writes = #SPRGOLD_S1_Writes), "SPI01 sprite write count")
    Check(Bool(tally\UniquePixels = #SPRGOLD_S1_Unique), "SPI01 sprite unique count")
    Check(Bool(tally\RepeatedWrites = 0), "SPI01 no repeated sprite write")
    FrameBufferReset(@frame)
  EndIf

  BeginCase("SPI02", "synthetic portal, masked partial consumption and clipping")
  If RunScene(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch,
              ?SPRGOLD_S2_Frame, #True, #True, @hash, @frame,
              @tally, @maskedTally) = #False
    Check(#False, "SPI02 production draw failed")
  Else
    Check(Bool(hash = #SPRGOLD_S2_Hash), "SPI02 FNV-1a64 frame hash")
    mismatch = FrameMismatch(@frame, ?SPRGOLD_S2_Frame)
    Check(Bool(mismatch = 0), "SPI02 exact 64000-byte frame (mismatch " + Str(mismatch) + ")")
    Check(Bool(tally\MaskedPartialCalls > 0), "SPI02 sprite-behind partial masked call")
    Check(Bool(tally\MaskedPartialColumns = #SPRGOLD_S2_PartialCols), "SPI02 partial masked column count")
    Check(Bool(tally\MaskedFinalColumns = #SPRGOLD_S2_FinalCols), "SPI02 final pending column count")
    Check(Bool(tally\MaskedSkippedConsumed = #SPRGOLD_S2_Skipped), "SPI02 consumed-before-sprite skip count")
    Check(Bool(tally\UniquePixels = #SPRGOLD_S2_SpriteUnique), "SPI02 sprite unique count")
    Check(Bool(maskedTally\UniquePixels = #SPRGOLD_S2_MaskedUnique), "SPI02 masked unique count")
    Check(Bool(tally\MaskedPartialConsumed + tally\MaskedFinalConsumed = #SPRGOLD_S2_Skipped), "SPI02 independent top/bottom consumption chronology")
    FrameBufferReset(@frame)
  EndIf

  BeginCase("SPI03", "deterministic Spectre fuzz and neighbour read-after-write")
  If RunScene(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch,
              ?SPRGOLD_S3_Frame, #False, #False, @hash, @frame,
              @tally, @maskedTally) = #False
    Check(#False, "SPI03 production draw failed")
  Else
    Check(Bool(hash = #SPRGOLD_S3_Hash), "SPI03 FNV-1a64 frame hash")
    mismatch = FrameMismatch(@frame, ?SPRGOLD_S3_Frame)
    Check(Bool(mismatch = 0), "SPI03 exact 64000-byte frame (mismatch " + Str(mismatch) + ")")
    Check(Bool(tally\FuzzPixels = #SPRGOLD_S3_Fuzz), "SPI03 exact fuzz pixel count")
    Check(Bool(tally\Writes = #SPRGOLD_S3_Writes), "SPI03 total write count")
    FrameBufferReset(@frame)
  EndIf

  SPI04Case()

  PrintN("")
  PrintN("M4 sprite synthetic integration: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0
    End gFailureCount
  EndIf
  End 0
EndProcedure

Main()
