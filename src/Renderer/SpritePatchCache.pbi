; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-04 owned raw sprite PATCH cache. One entry is built per selected absolute
; WAD lump index while the WAD is open. It preserves the original column/post
; order, absolute unsigned topdelta, post length, zero-length posts and the
; terminating 0xFF byte validation rules.
;
; The shared MaskedParseRawColumn bounded parser from MaskedTextureCache.pbi is
; reused unchanged, so the sprite path cannot silently accept a weaker PATCH
; layout than the accepted M4-03 masked path. Unlike a composed texture, sprite
; columns have no width mask: sampling must stay inside the selected PATCH width.
;
; The cache owns column descriptors, post descriptors and copied payload bytes.
; No WAD or catalog pointer is retained across Reset/close. Draw loops only read
; the owned arrays.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SPRITEPATCHCACHE_PBI, #PB_Constant) = 0

#DOOMPB_SPRITEPATCHCACHE_PBI = 1

XIncludeFile "../Core/Endian.pbi"
XIncludeFile "../WAD/WAD.pbi"
XIncludeFile "MaskedTextureCache.pbi"

#SPRITECACHE_Magic = $53504331
#SPRITECACHE_MaxPatches = 4096
#SPRITECACHE_MaxDimension = 4096
#SPRITECACHE_MaxColumnsBytes = 16777216
#SPRITECACHE_MaxPosts = 1000000
#SPRITECACHE_MaxPostsBytes = 33554432
#SPRITECACHE_MaxDataBytes = 67108864
#SPRITECACHE_MaxTotalBytes = 134217728
#SPRITECACHE_MaxPostsPerColumn = 4096

Structure SpritePatchHeader
  WadIndex.l
  Width.l
  Height.l
  LeftOffset.l
  TopOffset.l
EndStructure

Structure SpritePatchEntry
  WadIndex.l
  Width.l
  Height.l
  LeftOffset.l
  TopOffset.l
  PostCount.l
  *Columns.MaskedColumnSource
  *Posts.MaskedPost
  *Data.Byte
  DataBytes.q
  ColumnBytes.q
  PostBytes.q
  Allocations.l
EndStructure

Structure SpritePatchCache
  Magic.l
  Ready.l
  Count.l
  Capacity.l
  *Entries.SpritePatchEntry
  Requested.l
  Reused.l
  DirectColumns.l
  Posts.l
  ColumnBytes.q
  PostBytes.q
  DataBytes.q
  PeakBytes.q
  Allocations.l
EndStructure

Global gSpritePatchCache_LastError.s = ""

Procedure SpritePatchCacheSetError(Message.s)
  gSpritePatchCache_LastError = Message
EndProcedure

Procedure.s SpritePatchCacheLastError()
  ProcedureReturn gSpritePatchCache_LastError
EndProcedure

Procedure.i SpritePatchCacheIsValid(*Cache.SpritePatchCache)
  ProcedureReturn Bool(*Cache <> 0 And *Cache\Magic = #SPRITECACHE_Magic)
EndProcedure

Procedure.i SpritePatchReadI16LE(*Data.Byte, Offset.q)
  Protected value.l = EndianReadU16LE(*Data, Int(Offset))

  If value >= $8000
    value = value - $10000
  EndIf
  ProcedureReturn value
EndProcedure

; Reads and validates a classic PATCH header from one absolute WAD lump. The
; lump is read into owned temporary memory and released immediately; only the
; five numeric fields are published.
Procedure.i SpritePatchReadHeader(WadIndex.l, *Out.SpritePatchHeader)
  Protected lumpSize.l
  Protected *bytes.Byte
  Protected width.l
  Protected height.l
  Protected leftOffset.l
  Protected topOffset.l

  SpritePatchCacheSetError("")
  If *Out = 0
    SpritePatchCacheSetError("Sprite patch header output pointer is null.")
    ProcedureReturn #False
  EndIf
  If WADIsOpen() = #False
    SpritePatchCacheSetError("Sprite patch header read: no WAD is open.")
    ProcedureReturn #False
  EndIf
  lumpSize = WADLumpSize(WadIndex)
  If lumpSize < 8
    SpritePatchCacheSetError("Sprite patch lump " + Str(WadIndex) +
                             " is shorter than an 8-byte header.")
    ProcedureReturn #False
  EndIf
  *bytes = AllocateMemory(lumpSize)
  If *bytes = 0
    SpritePatchCacheSetError("Sprite patch header read: out of memory.")
    ProcedureReturn #False
  EndIf
  If WADReadLump(WadIndex, *bytes, lumpSize) = #False
    SpritePatchCacheSetError("Sprite patch header read failed: " + WADLastError())
    FreeMemory(*bytes)
    ProcedureReturn #False
  EndIf
  width = SpritePatchReadI16LE(*bytes, 0)
  height = SpritePatchReadI16LE(*bytes, 2)
  leftOffset = SpritePatchReadI16LE(*bytes, 4)
  topOffset = SpritePatchReadI16LE(*bytes, 6)
  FreeMemory(*bytes)

  If width <= 0 Or width > #SPRITECACHE_MaxDimension
    SpritePatchCacheSetError("Sprite patch " + Str(WadIndex) +
                             " has invalid signed width " + Str(width) + ".")
    ProcedureReturn #False
  EndIf
  If height <= 0 Or height > #SPRITECACHE_MaxDimension
    SpritePatchCacheSetError("Sprite patch " + Str(WadIndex) +
                             " has invalid signed height " + Str(height) + ".")
    ProcedureReturn #False
  EndIf
  *Out\WadIndex = WadIndex
  *Out\Width = width
  *Out\Height = height
  *Out\LeftOffset = leftOffset
  *Out\TopOffset = topOffset
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchEntryReset(*Entry.SpritePatchEntry)
  If *Entry = 0
    SpritePatchCacheSetError("Sprite patch entry pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Entry\Columns <> 0
    FreeMemory(*Entry\Columns)
  EndIf
  If *Entry\Posts <> 0
    FreeMemory(*Entry\Posts)
  EndIf
  If *Entry\Data <> 0
    FreeMemory(*Entry\Data)
  EndIf
  FillMemory(*Entry, Int(SizeOf(SpritePatchEntry)), 0)
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCacheReset(*Cache.SpritePatchCache)
  Protected i.l

  If *Cache = 0
    SpritePatchCacheSetError("Sprite patch cache pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Cache\Magic = #SPRITECACHE_Magic
    If *Cache\Entries <> 0
      If *Cache\Count < 0 Or *Cache\Capacity < 0 Or
         *Cache\Count > *Cache\Capacity Or *Cache\Capacity > #SPRITECACHE_MaxPatches
        SpritePatchCacheSetError("Sprite patch cache count/capacity metadata is inconsistent.")
        ProcedureReturn #False
      EndIf
      For i = 0 To *Cache\Capacity - 1
        If SpritePatchEntryReset(*Cache\Entries + Int(i) * SizeOf(SpritePatchEntry)) = #False
          ProcedureReturn #False
        EndIf
      Next
      FreeMemory(*Cache\Entries)
    EndIf
  ElseIf *Cache\Magic <> 0
    SpritePatchCacheSetError("Sprite patch cache has an unrecognized Magic value.")
    ProcedureReturn #False
  ElseIf *Cache\Entries <> 0
    SpritePatchCacheSetError("Sprite patch cache has an unexplained entry pointer without a Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Cache, Int(SizeOf(SpritePatchCache)), 0)
  *Cache\Magic = #SPRITECACHE_Magic
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCacheFindSlot(*Cache.SpritePatchCache, WadIndex.l)
  Protected i.l
  Protected *entry.SpritePatchEntry

  If SpritePatchCacheIsValid(*Cache) = #False
    SpritePatchCacheSetError("Sprite patch cache is not initialized.")
    ProcedureReturn -1
  EndIf
  If *Cache\Entries = 0
    SpritePatchCacheSetError("Sprite patch cache has no entries.")
    ProcedureReturn -1
  EndIf
  For i = 0 To *Cache\Count - 1
    *entry = *Cache\Entries + Int(i) * SizeOf(SpritePatchEntry)
    If *entry\WadIndex = WadIndex
      ProcedureReturn i
    EndIf
  Next
  SpritePatchCacheSetError("Selected sprite patch lump " + Str(WadIndex) +
                           " is absent from the cache.")
  ProcedureReturn -1
EndProcedure

; Builds one entry per distinct selected absolute WAD index. Request order is
; retained; duplicates count as Reused and are not reread. Every column is
; validated twice with the accepted bounded raw parser (dry size pass, then
; exact-copy pass). Any failure releases the whole cache transactionally.
Procedure.i SpritePatchCacheBuild(*Cache.SpritePatchCache,
                                 *WadIndices.Long, RequestCount.l)
  Protected i.l
  Protected wadIndex.l
  Protected lumpSize.l
  Protected *bytes.Byte
  Protected width.l
  Protected height.l
  Protected leftOffset.l
  Protected topOffset.l
  Protected tableEnd.q
  Protected x.l
  Protected columnOffset.q
  Protected dummyPost.l = 0
  Protected dummyData.q = 0
  Protected postCount.l = 0
  Protected dataBytes.q = 0
  Protected totalPosts.l = 0
  Protected totalData.q = 0
  Protected *entry.SpritePatchEntry
  Protected *columns.MaskedColumnSource
  Protected *posts.MaskedPost
  Protected *data.Byte
  Protected postCursor.l = 0
  Protected dataCursor.q = 0
  Protected columnBytes.q
  Protected postBytes.q
  Protected entryBytes.q
  Protected totalBytes.q
  Protected duplicate.i
  Protected allocations.l = 0

  SpritePatchCacheSetError("")
  If *Cache = 0
    SpritePatchCacheSetError("Sprite patch cache build: cache pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Cache\Magic <> 0 And *Cache\Magic <> #SPRITECACHE_Magic
    SpritePatchCacheSetError("Sprite patch cache build: unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  If SpritePatchCacheReset(*Cache) = #False
    ProcedureReturn #False
  EndIf
  If RequestCount < 0 Or RequestCount > #SPRITECACHE_MaxPatches
    SpritePatchCacheSetError("Sprite patch cache build: request count is outside 0.." +
                             Str(#SPRITECACHE_MaxPatches) + ".")
    ProcedureReturn #False
  EndIf
  If RequestCount > 0 And *WadIndices = 0
    SpritePatchCacheSetError("Sprite patch cache build: request pointer is null.")
    ProcedureReturn #False
  EndIf
  If WADIsOpen() = #False And RequestCount > 0
    SpritePatchCacheSetError("Sprite patch cache build: no WAD is open.")
    ProcedureReturn #False
  EndIf

  If RequestCount > 0
    *Cache\Entries = AllocateMemory(Int(RequestCount) * SizeOf(SpritePatchEntry))
    If *Cache\Entries = 0
      SpritePatchCacheSetError("Sprite patch cache build: out of memory for entries.")
      ProcedureReturn #False
    EndIf
    FillMemory(*Cache\Entries, Int(RequestCount) * SizeOf(SpritePatchEntry), 0)
    allocations + 1
  EndIf
  *Cache\Capacity = RequestCount
  *Cache\Magic = #SPRITECACHE_Magic

  For i = 0 To RequestCount - 1
    wadIndex = PeekL(*WadIndices + Int(i) * SizeOf(Long))
    *Cache\Requested + 1
    If SpritePatchCacheFindSlot(*Cache, wadIndex) >= 0
      *Cache\Reused + 1
      Continue
    EndIf
    If wadIndex < 0
      SpritePatchCacheSetError("Sprite patch cache build: negative WAD index.")
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    lumpSize = WADLumpSize(wadIndex)
    If lumpSize < 8
      SpritePatchCacheSetError("Sprite patch cache build: lump " + Str(wadIndex) +
                               " is shorter than its header.")
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    *bytes = AllocateMemory(lumpSize)
    If *bytes = 0
      SpritePatchCacheSetError("Sprite patch cache build: out of memory for raw lump.")
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    If WADReadLump(wadIndex, *bytes, lumpSize) = #False
      SpritePatchCacheSetError("Sprite patch cache build: " + WADLastError())
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    width = SpritePatchReadI16LE(*bytes, 0)
    height = SpritePatchReadI16LE(*bytes, 2)
    leftOffset = SpritePatchReadI16LE(*bytes, 4)
    topOffset = SpritePatchReadI16LE(*bytes, 6)
    If width <= 0 Or width > #SPRITECACHE_MaxDimension Or
       height <= 0 Or height > #SPRITECACHE_MaxDimension
      SpritePatchCacheSetError("Sprite patch cache build: invalid signed dimensions " +
                               Str(width) + "x" + Str(height) + ".")
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    tableEnd.q = 8 + Int(width) * 4
    If tableEnd.q > lumpSize
      SpritePatchCacheSetError("Sprite patch cache build: column-offset table is truncated.")
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf

    ; Dry pass: validate every column and total exact descriptor/payload sizes.
    totalPosts = 0
    totalData = 0
    For x = 0 To width - 1
      postCount = 0
      dataBytes = 0
      If MaskedParseRawColumn(*bytes, lumpSize, width, x, 1, 0, @dummyPost,
                              0, @dummyData, @postCount, @dataBytes) = #False
        SpritePatchCacheSetError("Sprite patch cache build column " + Str(x) +
                                 ": " + MaskedTextureCacheLastError())
        FreeMemory(*bytes)
        SpritePatchCacheReset(*Cache)
        ProcedureReturn #False
      EndIf
      totalPosts = totalPosts + postCount
      totalData = totalData + dataBytes
    Next
    columnBytes = Int(width) * Int(SizeOf(MaskedColumnSource))
    postBytes = Int(totalPosts) * Int(SizeOf(MaskedPost))
    If columnBytes <= 0 Or columnBytes > #SPRITECACHE_MaxColumnsBytes Or
       totalPosts > #SPRITECACHE_MaxPosts Or postBytes > #SPRITECACHE_MaxPostsBytes Or
       totalData > #SPRITECACHE_MaxDataBytes
      SpritePatchCacheSetError("Sprite patch cache build: per-entry byte/post budget exceeded.")
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf

    *entry = *Cache\Entries + Int(*Cache\Count) * SizeOf(SpritePatchEntry)
    *entry\WadIndex = wadIndex
    *entry\Width = width
    *entry\Height = height
    *entry\LeftOffset = leftOffset
    *entry\TopOffset = topOffset
    *entry\ColumnBytes = columnBytes
    *entry\PostBytes = postBytes
    *entry\DataBytes = totalData
    *entry\Columns = AllocateMemory(columnBytes)
    allocations + 1
    If totalPosts > 0
      *entry\Posts = AllocateMemory(postBytes)
      allocations + 1
    EndIf
    If totalData > 0
      *entry\Data = AllocateMemory(totalData)
      allocations + 1
    EndIf
    If *entry\Columns = 0 Or (totalPosts > 0 And *entry\Posts = 0) Or
       (totalData > 0 And *entry\Data = 0)
      SpritePatchCacheSetError("Sprite patch cache build: out of memory for entry " + Str(wadIndex) + ".")
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    FillMemory(*entry\Columns, Int(columnBytes), 0)

    postCursor = 0
    dataCursor = 0
    For x = 0 To width - 1
      postCount = 0
      dataBytes = 0
      columnOffset.q = EndianReadU32LE(*bytes, 8 + Int(x) * 4)
      *columns = *entry\Columns + Int(x) * SizeOf(MaskedColumnSource)
      *columns\Kind = #MASKEDCACHE_KindDirect
      *columns\FirstPost = postCursor
      *columns\DataOffset = Int(dataCursor)
      If MaskedParseRawColumn(*bytes, lumpSize, width, x, 0, *entry\Posts,
                              @postCursor, *entry\Data, @dataCursor,
                              @postCount, @dataBytes) = #False
        SpritePatchCacheSetError("Sprite patch cache copy column " + Str(x) +
                                 ": " + MaskedTextureCacheLastError())
        FreeMemory(*bytes)
        SpritePatchCacheReset(*Cache)
        ProcedureReturn #False
      EndIf
      *columns\PostCount = postCount
      totalPosts = postCount
    Next
    *entry\PostCount = postCursor
    *entry\Allocations = 1 + Bool(postCursor > 0) + Bool(totalData > 0)
    *Cache\DirectColumns + width
    *Cache\Posts + postCursor
    *Cache\ColumnBytes + columnBytes
    *Cache\PostBytes + postBytes
    *Cache\DataBytes + totalData
    totalBytes = *Cache\ColumnBytes + *Cache\PostBytes + *Cache\DataBytes
    If totalBytes > #SPRITECACHE_MaxTotalBytes
      SpritePatchCacheSetError("Sprite patch cache build: combined cache budget exceeded.")
      FreeMemory(*bytes)
      SpritePatchCacheReset(*Cache)
      ProcedureReturn #False
    EndIf
    If totalBytes > *Cache\PeakBytes
      *Cache\PeakBytes = totalBytes
    EndIf
    FreeMemory(*bytes)
    *Cache\Count + 1
  Next

  *Cache\Allocations = allocations
  *Cache\Ready = 1
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCacheCount(*Cache.SpritePatchCache)
  If SpritePatchCacheIsValid(*Cache) = #False
    SpritePatchCacheSetError("Sprite patch cache is not initialized.")
    ProcedureReturn -1
  EndIf
  ProcedureReturn *Cache\Count
EndProcedure

; Borrowed read-only entry address for one frame. Never retained after Reset.
Procedure.i SpritePatchCacheEntryPtr(*Cache.SpritePatchCache, Slot.l)
  If SpritePatchCacheIsValid(*Cache) = #False
    SpritePatchCacheSetError("Sprite patch cache is not initialized.")
    ProcedureReturn 0
  EndIf
  If Slot < 0 Or Slot >= *Cache\Count Or *Cache\Entries = 0
    SpritePatchCacheSetError("Sprite patch cache slot is outside the built entries.")
    ProcedureReturn 0
  EndIf
  ProcedureReturn *Cache\Entries + Int(Slot) * SizeOf(SpritePatchEntry)
EndProcedure

Procedure.i SpritePatchCacheColumnGet(*Entry.SpritePatchEntry, Column.l,
                                      *PostCount.Long, *FirstPost.Long,
                                      *DataOffset.Long)
  Protected *source.MaskedColumnSource

  If *Entry = 0 Or *Entry\Columns = 0 Or *Entry\Width <= 0
    SpritePatchCacheSetError("Sprite patch column access: entry is not initialized.")
    ProcedureReturn #False
  EndIf
  If Column < 0 Or Column >= *Entry\Width
    SpritePatchCacheSetError("Sprite patch column is outside the PATCH width.")
    ProcedureReturn #False
  EndIf
  *source = *Entry\Columns + Int(Column) * SizeOf(MaskedColumnSource)
  If *PostCount <> 0
    PokeL(*PostCount, *source\PostCount)
  EndIf
  If *FirstPost <> 0
    PokeL(*FirstPost, *source\FirstPost)
  EndIf
  If *DataOffset <> 0
    PokeL(*DataOffset, *source\DataOffset)
  EndIf
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCachePostGet(*Entry.SpritePatchEntry, PostIndex.l,
                                    *TopDelta.Long, *Length.Long,
                                    *DataOffset.Long)
  Protected *post.MaskedPost

  If *Entry = 0 Or *Entry\Posts = 0
    SpritePatchCacheSetError("Sprite patch post access: entry has no post storage.")
    ProcedureReturn #False
  EndIf
  If PostIndex < 0 Or PostIndex >= *Entry\PostCount
    SpritePatchCacheSetError("Sprite patch post index is outside the entry range.")
    ProcedureReturn #False
  EndIf
  *post = *Entry\Posts + Int(PostIndex) * SizeOf(MaskedPost)
  If *TopDelta <> 0
    PokeL(*TopDelta, *post\TopDelta)
  EndIf
  If *Length <> 0
    PokeL(*Length, *post\Length)
  EndIf
  If *DataOffset <> 0
    PokeL(*DataOffset, *post\DataOffset)
  EndIf
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCacheDataByte(*Entry.SpritePatchEntry, Offset.l,
                                     *Value.Long)
  If *Entry = 0 Or *Entry\Data = 0
    SpritePatchCacheSetError("Sprite patch payload access: entry has no data storage.")
    ProcedureReturn #False
  EndIf
  If Offset < 0 Or Int(Offset) >= *Entry\DataBytes
    SpritePatchCacheSetError("Sprite patch payload offset is outside the entry range.")
    ProcedureReturn #False
  EndIf
  If *Value <> 0
    PokeL(*Value, PeekA(*Entry\Data + Int(Offset)))
  EndIf
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SpritePatchCacheGetStats(*Cache.SpritePatchCache,
                                     *Count.Long, *Capacity.Long,
                                     *Requested.Long, *Reused.Long,
                                     *DirectColumns.Long, *Posts.Long,
                                     *ColumnBytes.Quad, *PostBytes.Quad,
                                     *DataBytes.Quad, *PeakBytes.Quad,
                                     *Allocations.Long)
  If SpritePatchCacheIsValid(*Cache) = #False
    SpritePatchCacheSetError("Sprite patch cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Count <> 0
    PokeL(*Count, *Cache\Count)
  EndIf
  If *Capacity <> 0
    PokeL(*Capacity, *Cache\Capacity)
  EndIf
  If *Requested <> 0
    PokeL(*Requested, *Cache\Requested)
  EndIf
  If *Reused <> 0
    PokeL(*Reused, *Cache\Reused)
  EndIf
  If *DirectColumns <> 0
    PokeL(*DirectColumns, *Cache\DirectColumns)
  EndIf
  If *Posts <> 0
    PokeL(*Posts, *Cache\Posts)
  EndIf
  If *ColumnBytes <> 0
    PokeQ(*ColumnBytes, *Cache\ColumnBytes)
  EndIf
  If *PostBytes <> 0
    PokeQ(*PostBytes, *Cache\PostBytes)
  EndIf
  If *DataBytes <> 0
    PokeQ(*DataBytes, *Cache\DataBytes)
  EndIf
  If *PeakBytes <> 0
    PokeQ(*PeakBytes, *Cache\PeakBytes)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Cache\Allocations)
  EndIf
  gSpritePatchCache_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
