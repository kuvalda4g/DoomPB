; -----------------------------------------------------------------------------
; DoomPB - M4-02 sky rendering unit tests SK01-SK48
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Self-authored synthetic WADs/resources only. Covers episode selection, map
; normalization/rejection, F_SKY1 identity, catalog index 0/duplicate/missing
; behavior, BAM wrapping/raw columns, width masks (256/512/96/1), vertical
; frac/row128/height policies, COLORMAP map 0, coverage collision, invalid bands,
; cache ownership/reset/build-once, malformed resources, A->B->A lifecycle,
; counters/budgets/FNV text and legacy regression preservation.
;
; Exit code: 0 on success, else failure count.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/sky_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../fixtures/m4_plane_golden.pbi"
XIncludeFile "../fixtures/m4_sky_golden.pbi"

#SKYU_FramePixels = 64000
#SKYU_FNV_Offset = -3750763034362895579
#SKYU_FNV_Prime = 1099511628211
#SKYU_ANG45 = $20000000
#SKYU_ANG90 = $40000000
#SKYU_ANG180 = $80000000
#SKYU_ANG270 = $C0000000

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0
Global gProjection.Projection
Global gSkyFlat.l = 0
Global gPrimaryFile.s = "m4sky_unit_primary.wad"
Global gPrimaryP.PNamesTable
Global gPrimaryC.TextureCatalog
Global gPrimaryF.FlatCatalog
Global gPrimaryCm.ColormapSet
Global gPrimaryConfig.SkyConfig
Global gPrimaryCache.SkyTextureCache

Global *gFullSkyFrame.Byte = ?SKYGOLD_FullSkyFrame
Global *gRow128.Long = ?SKYGOLD_Row128

Structure UnitDraw
  Target.FrameBuffer
  Tally.SkyDrawTally
  *Wall.Byte
  *Sky.Byte
  *Plane.Byte
EndStructure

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

Procedure.q FnvFrame(*Pixels.Byte)
  Protected hash.q = #SKYU_FNV_Offset
  Protected i.i

  If *Pixels = 0
    ProcedureReturn -1
  EndIf
  For i = 0 To #SKYU_FramePixels - 1
    hash = hash ! PeekA(*Pixels + i)
    hash = hash * #SKYU_FNV_Prime
  Next
  ProcedureReturn hash
EndProcedure

Procedure.s Hex64(Value.q)
  Protected result.s = ""
  Protected shift.i
  Protected nibble.i

  For shift = 15 To 0 Step -1
    nibble = (Value >> (shift * 4)) & $F
    If nibble < 10
      result = result + Chr(nibble + 48)
    Else
      result = result + Chr(nibble + 55)
    EndIf
  Next
  ProcedureReturn result
EndProcedure

Procedure.i OpenDecode(FileName.s, *P.PNamesTable, *C.TextureCatalog,
                       *F.FlatCatalog, *Cm.ColormapSet)
  WADClose()
  If WADOpen(WallTexFixturePath(FileName)) = #False
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(*P, *C) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallFlats(*F) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallColormap(*Cm) = #False
    WADClose()
    ProcedureReturn #False
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure CloseDecode(*P.PNamesTable, *C.TextureCatalog, *F.FlatCatalog,
                      *Cm.ColormapSet)
  ColormapReset(*Cm)
  FlatCatalogReset(*F)
  TextureCatalogReset(*C)
  PNamesReset(*P)
  WADClose()
EndProcedure

Procedure.i OpenPrimary()
  If OpenDecode(gPrimaryFile, @gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm) = #False
    ProcedureReturn #False
  EndIf
  If PlaneResolveSkyFlat(@gPrimaryF, @gSkyFlat) = #False
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName("E1M1", @gPrimaryConfig) = #False
    ProcedureReturn #False
  EndIf
  If SkyConfigResolveTexture(@gPrimaryConfig, @gPrimaryC) = #False
    ProcedureReturn #False
  EndIf
  If SkyTextureCacheReset(@gPrimaryCache) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn SkyTextureCacheBuild(@gPrimaryCache, @gPrimaryC, @gPrimaryConfig)
EndProcedure

Procedure.i UnitDrawBegin(*D.UnitDraw, Marker.l)
  *D\Wall = AllocateMemory(#SKYU_FramePixels)
  *D\Sky = AllocateMemory(#SKYU_FramePixels)
  *D\Plane = AllocateMemory(#SKYU_FramePixels)
  If *D\Wall = 0 Or *D\Sky = 0 Or *D\Plane = 0
    ProcedureReturn #False
  EndIf
  FillMemory(*D\Wall, #SKYU_FramePixels, 0)
  FillMemory(*D\Sky, #SKYU_FramePixels, 0)
  FillMemory(*D\Plane, #SKYU_FramePixels, 0)
  If FrameBufferCreate(@*D\Target, 320, 200) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn FrameBufferClear(@*D\Target, Marker)
EndProcedure

Procedure UnitDrawFree(*D.UnitDraw)
  If *D\Wall <> 0
    FreeMemory(*D\Wall)
    *D\Wall = 0
  EndIf
  If *D\Sky <> 0
    FreeMemory(*D\Sky)
    *D\Sky = 0
  EndIf
  If *D\Plane <> 0
    FreeMemory(*D\Plane)
    *D\Plane = 0
  EndIf
  FrameBufferReset(@*D\Target)
EndProcedure

Procedure.i UnitDrawRun(*PF.PlaneFrame, PlaneIndex.l, *Config.SkyConfig,
                        *Cache.SkyTextureCache, *Cm.ColormapSet, *D.UnitDraw)
  Protected context.SkyDrawContext

  If SkyDrawTallyReset(@*D\Tally) = #False
    ProcedureReturn #False
  EndIf
  context\Magic = #SKY_DrawContextMagic
  context\Config = *Config
  context\Cache = *Cache
  context\Colormap = *Cm
  context\Target = @*D\Target
  context\WallCoverage = *D\Wall
  context\SkyCoverage = *D\Sky
  context\PlaneCoverage = *D\Plane
  context\Tally = @*D\Tally
  ProcedureReturn SkyDrawPlane(*PF, PlaneIndex, @context)
EndProcedure

Procedure.i MakeSkyFrame(Heading.q, SkyFlat.l, Top.l, Bottom.l, MinX.l, MaxX.l,
                         *PF.PlaneFrame, *PI.Long)
  Protected checked.l = 0
  Protected merged.l = 0
  Protected x.l

  If PlaneFrameBegin(*PF, @gProjection, 0, 0, Heading, 41 * 65536, SkyFlat) = #False
    ProcedureReturn #False
  EndIf
  If PlaneFindPlane(*PF, 0, SkyFlat, 0, *PI) = #False
    ProcedureReturn #False
  EndIf
  If PlaneCheckPlane(*PF, *PI\l, MinX, MaxX, @checked, @merged) = #False
    ProcedureReturn #False
  EndIf
  *PI\l = checked
  For x = MinX To MaxX
    If PlaneColumnSetBand(*PF, *PI\l, x, Top, Bottom) = #False
      ProcedureReturn #False
    EndIf
  Next
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; SK01-SK06: episode identity and map normalization/rejection
; ---------------------------------------------------------------------------

Procedure TestEpisodeCases()
  Protected config.SkyConfig
  Protected episode.l = 0
  Protected mapNumber.l = 0
  Protected names.s = "E1M1|E2M7|E3M3|E4M9"
  Protected expected.s = "SKY1|SKY2|SKY3|SKY4"
  Protected i.i
  Protected mapName.s

  For i = 0 To 3
    mapName = StringField(names, i + 1, "|")
    BeginCase("SK0" + Str(i + 1), "Episode " + Str(i + 1) + " selects " +
              StringField(expected, i + 1, "|"))
    Check(Bool(SkyConfigFromMapName(mapName, @config)), "config ready")
    Check(Bool(config\Episode = i + 1), "episode number")
    Check(Bool(config\Name = StringField(expected, i + 1, "|")), "texture name")
    Check(Bool(config\TextureIndex = -1), "texture not resolved eagerly")
  Next

  BeginCase("SK05", "Canonical map normalization")
  Check(Bool(SkyEpisodeFromMapName("e1m1", @episode, @mapNumber)), "lowercase e1m1 accepted")
  Check(Bool(episode = 1 And mapNumber = 1), "lowercase normalized episode/map")
  Check(Bool(SkyEpisodeFromMapName("E4m9", @episode, @mapNumber)), "mixed case E4m9 accepted")
  Check(Bool(episode = 4 And mapNumber = 9), "mixed case normalized")
  Check(Bool(SkyConfigFromMapName("e2m5", @config) And config\Name = "SKY2"),
        "config uses normalized map identity")

  BeginCase("SK06", "Invalid episode/MAPxx/malformed map rejected, no SKY1 default")
  Check(Bool(SkyConfigFromMapName("MAP01", @config) = #False), "MAP01 rejected")
  Check(Bool(SkyConfigFromMapName("E5M1", @config) = #False), "episode 5 rejected")
  Check(Bool(SkyConfigFromMapName("E0M1", @config) = #False), "episode 0 rejected")
  Check(Bool(SkyConfigFromMapName("E1", @config) = #False), "short name rejected")
  Check(Bool(SkyConfigFromMapName("E1M10", @config) = #False), "long map rejected")
  Check(Bool(SkyConfigFromMapName("E1Mx", @config) = #False), "non-digit map rejected")
  Check(Bool(SkyConfigFromMapName("", @config) = #False), "empty map rejected")
  Check(Bool(config\Ready = 0 Or config\Name = ""), "no fallback SKY1 published")
EndProcedure

; ---------------------------------------------------------------------------
; SK07-SK14: identity, catalog index 0/duplicate/missing, keys and eligibility
; ---------------------------------------------------------------------------

Procedure TestIdentityCases()
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected cm.ColormapSet
  Protected config.SkyConfig
  Protected cache.SkyTextureCache
  Protected frame.PlaneFrame
  Protected planeIndex.l = 0
  Protected splitIndex.l = 0
  Protected merged.l = 0
  Protected checked.l = 0
  Protected height.l = 0
  Protected flatPic.l = 0
  Protected light.l = 0
  Protected sky.l = 0
  Protected minX.l = 0
  Protected maxX.l = 0
  Protected skyIndex.l = 0
  Protected fileName.s
  Protected configNoSky.SkyConfig
  Protected x.l = 0
  Protected scanBands.l = 0
  Protected scanPixels.l = 0
  Protected scanNonEmpty.l = 0
  Protected scanEmpty.l = 0
  Protected draw.UnitDraw
  Protected *rec.PlaneRecord

  BeginCase("SK07", "F_SKY1 identity resolved; regular flat index 0 is distinct")
  Check(Bool(OpenPrimary()), "primary synthetic WAD ready")
  Check(Bool(PlaneResolveSkyFlat(@gPrimaryF, @skyIndex)), "F_SKY1 resolved")
  Check(Bool(skyIndex = 4), "synthetic F_SKY1 catalog flat index 4")
  Check(Bool(FlatCatalogFindName(@gPrimaryF, "FLOOR1") = 0), "regular flat index 0 is FLOOR1")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, skyIndex)),
        "plane frame begins with sky identity")
  Check(Bool(PlaneFindPlane(@frame, 0, 0, 160, @planeIndex)), "regular flat index 0 plane created")
  Check(Bool(PlaneRecordGet(@frame, planeIndex, @height, @flatPic, @light, @sky,
                            @minX, @maxX)), "regular record readable")
  Check(Bool(sky = 0 And flatPic = 0), "index 0 regular plane is not sky")
  Check(Bool(PlaneFindPlane(@frame, 999, skyIndex, 200, @planeIndex)), "sky plane created with odd key")
  Check(Bool(PlaneRecordGet(@frame, planeIndex, @height, @flatPic, @light, @sky,
                            @minX, @maxX)), "sky record readable")
  Check(Bool(sky = 1 And height = 0 And light = 0), "sky key normalized to 0/0")
  PlaneFrameReset(@frame)

  BeginCase("SK08", "Named sky at catalog index 0 is directly usable")
  fileName = "m4sky_unit_index0.wad"
  Check(Bool(SkyBuildResourceWad(fileName, 17, 9, 512, 128, 0, 1, 0, 1, 1, 1)),
        "index-0 sky WAD built")
  Check(Bool(OpenDecode(fileName, @p, @catalog, @flats, @cm)), "WAD decoded")
  Check(Bool(TextureCatalogFindName(@catalog, "SKY1") = 0), "SKY1 is catalog index 0")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "episode sky resolved")
  Check(Bool(config\TextureIndex = 0), "resolved index remains 0, not NoTexture")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "index-0 sky composes")
  Check(Bool(PeekA(cache\Image\Pixels + 0) = 11), "composed index-0 texel is pattern A")
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK09", "Duplicate named sky uses the first catalog match")
  fileName = "m4sky_unit_duplicate.wad"
  Check(Bool(SkyBuildResourceWad(fileName, 17, 9, 512, 128, 0, 0, 1, 1, 1, 1)),
        "duplicate SKY1 WAD built")
  Check(Bool(OpenDecode(fileName, @p, @catalog, @flats, @cm)), "WAD decoded")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "sky resolved")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "first duplicate composes")
  Check(Bool(PeekA(cache\Image\Pixels + 0) = 11), "first SKY1 pattern A wins over second B")
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK10", "Missing visible sky fails; no bands permits lazy skip")
  fileName = "m4sky_unit_nosky.wad"
  Check(Bool(SkyBuildResourceWad(fileName, 17, 9, 512, 128, 0, 0, 0, 1, 0, 1)),
        "WAD without SKY1 built")
  Check(Bool(OpenDecode(fileName, @p, @catalog, @flats, @cm)), "WAD decoded")
  Check(Bool(SkyConfigFromMapName("E1M1", @configNoSky)), "episode identity ready")
  Check(Bool(SkyConfigResolveTexture(@configNoSky, @catalog) = #False),
        "missing SKY1 resolution fails for visible bands")
  Check(Bool(PlaneResolveSkyFlat(@flats, @skyIndex)), "F_SKY1 flat still exists")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, skyIndex)),
        "no-band frame begins")
  Check(Bool(SkyFrameScanBands(@frame, @scanBands, @scanPixels, @scanNonEmpty, @scanEmpty)),
        "no-band scan succeeds")
  Check(Bool(scanBands = 0 And scanPixels = 0 And scanNonEmpty = 0), "lazy skip has no bands")
  PlaneFrameReset(@frame)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK11", "Empty visplane and sentinel columns are skipped")
  Check(Bool(OpenPrimary()), "primary WAD ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, gSkyFlat)),
        "frame begins")
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @planeIndex)), "empty sky plane created")
  Check(Bool(SkyFrameScanBands(@frame, @scanBands, @scanPixels, @scanNonEmpty, @scanEmpty)),
        "empty scan succeeds")
  Check(Bool(scanBands = 0 And scanEmpty = 1), "minx>maxx counts as empty, no bands")
  PlaneFrameReset(@frame)
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 10, 20, 0, 2, @frame, @planeIndex)),
        "3-column sky frame made")
  Check(Bool(PlaneTopSentinelSet(@frame, planeIndex, 1)), "middle column sentinel set")
  Check(Bool(SkyFrameScanBands(@frame, @scanBands, @scanPixels, @scanNonEmpty, @scanEmpty)),
        "sentinel scan succeeds")
  Check(Bool(scanBands = 2 And scanPixels = 22), "sentinel column skipped, others counted")
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK12", "Split same-key sky records render as separate bands once composed")
  Check(Bool(OpenPrimary()), "primary WAD ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, gSkyFlat)),
        "frame begins")
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @planeIndex)), "sky plane created")
  Check(Bool(Bool(PlaneCheckPlane(@frame, planeIndex, 0, 99, @checked, @merged)) And merged = 1),
        "first range merges into plane")
  planeIndex = checked
  For x = 0 To 99
    PlaneColumnSetBand(@frame, planeIndex, x, 5, 9)
  Next
  Check(Bool(Bool(PlaneCheckPlane(@frame, planeIndex, 50, 149, @splitIndex, @merged)) And merged = 0),
        "overlap splits a copied same-key plane")
  For x = 50 To 149
    PlaneColumnSetBand(@frame, splitIndex, x, 30, 34)
  Next
  Check(Bool(PlaneRecordGet(@frame, splitIndex, @height, @flatPic, @light, @sky,
                            @minX, @maxX)), "split record readable")
  Check(Bool(sky = 1 And height = 0 And light = 0 And minX = 50 And maxX = 149),
        "split copies normalized sky key and bounds")
  Check(Bool(SkyFrameScanBands(@frame, @scanBands, @scanPixels, @scanNonEmpty, @scanEmpty)),
        "split scan succeeds")
  Check(Bool(scanBands = 200 And scanPixels = 1000),
        "split keeps the old record and duplicates the overlap bands")
  Check(Bool(UnitDrawBegin(@draw, 77)), "draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "first sky record draws")
  Check(Bool(UnitDrawRun(@frame, splitIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "split sky record draws in disjoint rows")
  Check(Bool(draw\Tally\DrawnBands = 100 And draw\Tally\DrawnPixels = 500),
        "split record drawn with exact counts")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK13", "Sky key height/light normalization unchanged")
  Check(Bool(OpenPrimary()), "primary WAD ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, gSkyFlat)),
        "frame begins")
  Check(Bool(PlaneFindPlane(@frame, 12345, gSkyFlat, -3000, @planeIndex)),
        "odd sky key plane created")
  Check(Bool(PlaneRecordGet(@frame, planeIndex, @height, @flatPic, @light, @sky,
                            @minX, @maxX)), "record readable")
  Check(Bool(height = 0 And light = 0 And flatPic = gSkyFlat And sky = 1),
        "height/light normalized, flat identity retained")
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK14", "Sky ceiling below view height remains eligible")
  Protected Dim sectors.WallTexSectorSpec(1)
  Protected Dim lines.WallTexLineSpec(1)
  Protected Dim sides.WallTexSideSpec(1)
  Protected Dim verts.WallTexVertexSpec(2)
  Protected Dim segs.WallTexSegSpec(1)
  Protected Dim subs.WallTexSubSpec(1)
  Protected level.MapLevel
  Protected floorPlane.l = -1
  Protected ceilPlane.l = -1
  Protected viewz.l = 41 * 65536
  sectors(0)\FloorHeight = 0
  sectors(0)\CeilingHeight = 32
  sectors(0)\FloorName = "FLOOR1"
  sectors(0)\CeilingName = "F_SKY1"
  sectors(0)\LightLevel = 160
  lines(0)\V1 = 0 : lines(0)\V2 = 1 : lines(0)\Flags = 0
  lines(0)\Side0 = 0 : lines(0)\Side1 = -1
  sides(0)\Sector = 0 : sides(0)\TopName = "-" : sides(0)\BottomName = "-"
  sides(0)\MidName = "TEXMID"
  verts(0)\X = 100 : verts(0)\Y = 64
  verts(1)\X = 100 : verts(1)\Y = -64
  segs(0)\V1 = 0 : segs(0)\V2 = 1 : segs(0)\RawAngle = 49152
  segs(0)\Line = 0 : segs(0)\Side = 0
  subs(0)\NumSegs = 1 : subs(0)\FirstSeg = 0
  Check(Bool(WallTexBuildMapLevel(@level, @sectors(0), 1, @lines(0), 1,
                                  @sides(0), 1, @verts(0), 2, @segs(0), 1,
                                  @subs(0), 1, 0, 0, 0, 0)), "one-sector sky map built")
  Check(Bool(OpenPrimary()), "primary flat catalog ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, viewz, gSkyFlat)),
        "frame begins")
  Check(Bool(PlaneSubsectorPrepare(@frame, @level, @gPrimaryF, 0, gSkyFlat, viewz,
                                   @floorPlane, @ceilPlane)), "subsector eligibility prepared")
  Check(Bool(floorPlane >= 0 And ceilPlane >= 0), "floor and sky ceiling planes created")
  Check(Bool(PlaneRecordGet(@frame, ceilPlane, @height, @flatPic, @light, @sky,
                            @minX, @maxX)), "ceiling record readable")
  Check(Bool(sky = 1 And height = 0 And flatPic = gSkyFlat),
        "sky ceiling below viewz is still eligible/normalized")
  PlaneFrameReset(@frame)
  MapLevelReset(@level)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)
EndProcedure

; ---------------------------------------------------------------------------
; SK15-SK28: exact mapping helpers
; ---------------------------------------------------------------------------

Procedure TestMappingCases()
  Protected raw.l = 0
  Protected sourceX.l = 0
  Protected frac.q = 0
  Protected row.l = 0
  Protected fallback.l = 0
  Protected mask.l = 0
  Protected rawAngle.q = 0
  Protected i.i
  Protected ok.i = #True

  BeginCase("SK15", "BAM addition wraps at 0/0xFFFFFFFF")
  Check(Bool(SkyRawColumnChecked($FFFFFFFF, 1, @raw)), "max+1 wraps")
  Check(Bool(raw = 0), "wrapped raw column 0")
  Check(Bool(SkyRawColumnChecked($FFFFFFFF, $FFFFFFFF, @raw)), "max+max wraps")
  Check(Bool(raw = 1023), "raw column 1023")
  Check(Bool(SkyRawColumnChecked($80000000, $80000000, @raw)), "half+half wraps to 0")
  Check(Bool(raw = 0), "zero raw column")

  BeginCase("SK16", "Raw columns at BAM 0/90/180/270/max")
  Check(Bool(Bool(SkyRawColumnChecked(0, 0, @raw)) And raw = 0), "0 -> 0")
  Check(Bool(Bool(SkyRawColumnChecked(#SKYU_ANG90, 0, @raw)) And raw = 256), "ANG90 -> 256")
  Check(Bool(Bool(SkyRawColumnChecked(#SKYU_ANG180, 0, @raw)) And raw = 512), "ANG180 -> 512")
  Check(Bool(Bool(SkyRawColumnChecked(#SKYU_ANG270, 0, @raw)) And raw = 768), "ANG270 -> 768")
  Check(Bool(Bool(SkyRawColumnChecked($FFFFFFFF, 0, @raw)) And raw = 1023), "max -> 1023")

  BeginCase("SK17", "Canonical xtoviewangle left/center/right; x=320 is not a pixel")
  Check(Bool(ProjectionGetXToViewAngle(@gProjection, 0, @rawAngle)), "left angle readable")
  Check(Bool(SkyRawColumnChecked(0, rawAngle, @raw)), "left mapped")
  Check(Bool(ProjectionGetXToViewAngle(@gProjection, 160, @rawAngle)), "center angle readable")
  Check(Bool(SkyRawColumnChecked(0, rawAngle, @raw)), "center mapped")
  Check(Bool(ProjectionGetXToViewAngle(@gProjection, 320, @rawAngle)), "right sentinel angle readable")
  Check(Bool(SkyRawColumnChecked(0, rawAngle, @raw)), "right sentinel mapped without framebuffer read")
  Check(Bool(raw >= 0 And raw <= 1023), "right sentinel raw column bounded")

  BeginCase("SK18", "Negative relative angle transported as unsigned bits")
  Check(Bool(Bool(SkyRawColumnChecked($FFFFFFFF, 2, @raw)) And raw = 0), "-1+2 wraps to raw 0")
  Check(Bool(Bool(SkyRawColumnChecked($80000000, $80000000, @raw)) And raw = 0), "ANG180+ANG180 -> 0")

  BeginCase("SK19", "Fine raw-angle boundary at 1<<22")
  Check(Bool(Bool(SkyRawColumnChecked($3FFFFF, 1, @raw)) And raw = 1), "one below boundary +1 -> 1")
  Check(Bool(Bool(SkyRawColumnChecked($3FFFFF, 0, @raw)) And raw = 0), "one below boundary -> 0")
  Check(Bool(Bool(SkyRawColumnChecked($7FFFFF, 1, @raw)) And raw = 2), "second boundary +1 -> 2")

  BeginCase("SK20", "Width 256 mask and four repeats over a full turn")
  Check(Bool(Bool(WallTextureWidthMaskChecked(256, @mask)) And mask = 255), "mask 255")
  Check(Bool(Bool(SkySourceColumnChecked(0, 255, @sourceX)) And sourceX = 0), "raw 0")
  Check(Bool(Bool(SkySourceColumnChecked(256, 255, @sourceX)) And sourceX = 0), "quarter turn repeats")
  Check(Bool(Bool(SkySourceColumnChecked(512, 255, @sourceX)) And sourceX = 0), "half turn repeats")
  Check(Bool(Bool(SkySourceColumnChecked(768, 255, @sourceX)) And sourceX = 0), "three-quarter repeats")
  Check(Bool(Bool(SkySourceColumnChecked(1023, 255, @sourceX)) And sourceX = 255), "max raw -> 255")

  BeginCase("SK21", "512-wide sky distinguishes a 90-degree shift")
  Check(Bool(Bool(WallTextureWidthMaskChecked(512, @mask)) And mask = 511), "mask 511")
  Check(Bool(Bool(SkySourceColumnChecked(0, 511, @sourceX)) And sourceX = 0), "raw 0")
  Check(Bool(Bool(SkySourceColumnChecked(128, 511, @sourceX)) And sourceX = 128), "45-degree shift")
  Check(Bool(Bool(SkySourceColumnChecked(256, 511, @sourceX)) And sourceX = 256), "90-degree shift")
  Check(Bool(Bool(SkySourceColumnChecked(512, 511, @sourceX)) And sourceX = 0), "180-degree repeat")

  BeginCase("SK22", "Width 96 uses mask 63, not modulo 96")
  Check(Bool(Bool(WallTextureWidthMaskChecked(96, @mask)) And mask = 63), "96 -> 63")
  Check(Bool(Bool(SkySourceColumnChecked(64, 63, @sourceX)) And sourceX = 0), "64 & 63 = 0")
  Check(Bool(Bool(SkySourceColumnChecked(95, 63, @sourceX)) And sourceX = 31), "95 & 63 = 31")
  Check(Bool(Bool(SkySourceColumnChecked(96, 63, @sourceX)) And sourceX = 32), "96 & 63 = 32, not 0")

  BeginCase("SK23", "Width 1 mask 0; invalid dimensions rejected")
  Check(Bool(Bool(WallTextureWidthMaskChecked(1, @mask)) And mask = 0), "width 1 mask 0")
  Check(Bool(WallTextureWidthMaskChecked(0, @mask) = #False), "width 0 rejected")
  Check(Bool(WallTextureWidthMaskChecked(4097, @mask) = #False), "width 4097 rejected")
  Check(Bool(SkySourceRowForHeightChecked(0, 0, @row, @fallback) = #False), "height 0 rejected")
  Check(Bool(SkySourceRowForHeightChecked(0, 4097, @row, @fallback) = #False), "height 4097 rejected")

  BeginCase("SK24", "Canonical skytexturemid/iscale and row128 for all 200 rows")
  Check(Bool(#SKY_TextureMid = 6553600 And #SKY_DcIscale = 65536 And
             #SKY_ANGLETOSKYSHIFT = 22 And #SKY_CenterY = 100),
        "canonical constants")
  ok = #True
  For i = 0 To 199
    If SkyVerticalFracChecked(i, @frac) = #False Or
       SkySourceRow128Checked(frac, @row) = #False Or row <> (i & 127)
      ok = #False
    EndIf
  Next
  Check(ok, "row128 == y & 127 for every row 0..199")

  BeginCase("SK25", "Row wrap at 127/128 and endpoints 0/199")
  Check(Bool(Bool(SkyVerticalFracChecked(127, @frac) And SkySourceRow128Checked(frac, @row)) And
        row = 127), "y=127 -> 127")
  Check(Bool(Bool(SkyVerticalFracChecked(128, @frac) And SkySourceRow128Checked(frac, @row)) And
        row = 0), "y=128 -> 0")
  Check(Bool(Bool(SkyVerticalFracChecked(0, @frac) And SkySourceRow128Checked(frac, @row)) And
        row = 0), "y=0 -> 0")
  Check(Bool(Bool(SkyVerticalFracChecked(199, @frac) And SkySourceRow128Checked(frac, @row)) And
        row = 71), "y=199 -> 71")
  Check(Bool(SkyVerticalFracChecked(200, @frac) = #False), "y=200 rejected")

  BeginCase("SK26", "Height 128 uses exact row128")
  ok = #True
  For i = 0 To 127
    If SkySourceRowForHeightChecked(i, 128, @row, @fallback) = #False Or
       row <> i Or fallback <> 0
      ok = #False
    EndIf
  Next
  Check(ok, "height 128 samples rows exactly with no fallback")

  BeginCase("SK27", "Height 256 uses only rows 0..127")
  Check(Bool(Bool(SkySourceRowForHeightChecked(127, 256, @row, @fallback)) And
        row = 127 And fallback = 0), "row127")
  Check(Bool(Bool(SkySourceRowForHeightChecked(0, 256, @row, @fallback)) And
        row = 0 And fallback = 0), "row0")
  Check(Bool(SkySourceRowForHeightChecked(128, 256, @row, @fallback) = #False),
        "row128 is not a valid raw row128 input")

  BeginCase("SK28", "Height < 128 bounded fallback counted per sample")
  Check(Bool(Bool(SkySourceRowForHeightChecked(127, 100, @row, @fallback)) And
        row = 27 And fallback = 1), "127 mod 100 = 27 fallback")
  Check(Bool(Bool(SkySourceRowForHeightChecked(99, 100, @row, @fallback)) And
        row = 99 And fallback = 1), "99 mod 100 = 99 fallback")
  Check(Bool(Bool(SkySourceRowForHeightChecked(50, 64, @row, @fallback)) And
        row = 50 And fallback = 1), "50 mod 64 = 50 fallback")
  Check(Bool(Bool(SkySourceRowForHeightChecked(0, 128, @row, @fallback)) And fallback = 0),
        "height 128 not a fallback")
EndProcedure

; ---------------------------------------------------------------------------
; SK29-SK40: drawing, map 0, coverage and cache ownership
; ---------------------------------------------------------------------------

Procedure TestDrawCases()
  Protected frame.PlaneFrame
  Protected planeIndex.l = 0
  Protected splitIndex.l = 0
  Protected merged.l = 0
  Protected checked.l = 0
  Protected i.i
  Protected x.l
  Protected y.l
  Protected ok.i = #True
  Protected mism.l = 0
  Protected count0.l = 0
  Protected count255.l = 0
  Protected *record.PlaneRecord
  Protected fileName.s
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected cm.ColormapSet
  Protected config.SkyConfig
  Protected cache.SkyTextureCache
  Protected draw.UnitDraw
  Protected draw2.UnitDraw
  Protected *cmapBytes.Byte = 0
  Protected cmapSize.q = 0
  Protected cm2.ColormapSet
  Protected *shortBytes.Byte = 0
  Protected shortCm.ColormapSet
  Protected *firstCopy.Byte = 0
  Protected height.l = 0
  Protected flatPic.l = 0
  Protected light.l = 0
  Protected sky.l = 0
  Protected minX.l = 0
  Protected maxX.l = 0
  Protected pan.l = 0

  BeginCase("SK29", "Non-identity COLORMAP map 0; palette 0/255 are ordinary colors")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 127, 0, 319, @frame, @planeIndex)),
        "full 512-wide band frame made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "sky draws with map 0")
  count0 = 0
  count255 = 0
  For i = 0 To #SKYU_FramePixels - 1
    pan = PeekA(draw\Target\Pixels + i)
    If pan = 17
      count0 + 1
    ElseIf pan = 16
      count255 + 1
    EndIf
  Next
  Check(Bool(count0 > 0), "texel 0 maps to palette 17 through map 0")
  Check(Bool(count255 > 0), "texel 255 maps to palette 16 through map 0")
  Check(Bool(count0 > 0 And count255 > 0), "palette 0/255 treated as ordinary sky colors")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK30", "Other COLORMAP tables/sector light do not change sky samples")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 127, 0, 319, @frame, @planeIndex)),
        "band frame made")
  *cmapBytes = WallTexMakeColormap(32, 17, 23, @cmapSize)
  Check(Bool(*cmapBytes <> 0), "alternate 32-table COLORMAP built")
  Check(Bool(ColormapDecode(*cmapBytes, cmapSize, @cm2)), "alternate COLORMAP decoded")
  Check(Bool(UnitDrawBegin(@draw, 9)), "first draw target/masks allocated")
  Check(Bool(UnitDrawBegin(@draw2, 9)), "second draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "sky drawn with original COLORMAP")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @cm2, @draw2)), "sky drawn with alternate COLORMAP")
  mism = 0
  For i = 0 To #SKYU_FramePixels - 1
    If PeekA(draw\Target\Pixels + i) <> PeekA(draw2\Target\Pixels + i)
      mism + 1
    EndIf
  Next
  Check(Bool(mism = 0), "only map 0 is used; other tables are irrelevant")
  UnitDrawFree(@draw)
  UnitDrawFree(@draw2)
  ColormapReset(@cm2)
  If *cmapBytes <> 0
    FreeMemory(*cmapBytes)
  EndIf
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK31", "Fixed heading sampling invariant to camera translation/viewz")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 1234 * 65536, -5678 * 65536, 0,
                             41 * 65536, gSkyFlat)), "first camera frame begins")
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @planeIndex)), "first plane created")
  Check(Bool(PlaneCheckPlane(@frame, planeIndex, 0, 319, @checked, @merged)),
        "first range set")
  planeIndex = checked
  For x = 0 To 319
    PlaneColumnSetBand(@frame, planeIndex, x, 40, 60)
  Next
  Check(Bool(UnitDrawBegin(@draw, 3)), "first draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "first camera sky draws")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, -9000 * 65536, 9000 * 65536, 0,
                             -20 * 65536, gSkyFlat)), "second camera frame begins")
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @planeIndex)), "second plane created")
  Check(Bool(PlaneCheckPlane(@frame, planeIndex, 0, 319, @checked, @merged)),
        "second range set")
  planeIndex = checked
  For x = 0 To 319
    PlaneColumnSetBand(@frame, planeIndex, x, 40, 60)
  Next
  Check(Bool(UnitDrawBegin(@draw2, 3)), "second draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw2)), "second camera sky draws")
  mism = 0
  For i = 0 To #SKYU_FramePixels - 1
    If PeekA(draw\Target\Pixels + i) <> PeekA(draw2\Target\Pixels + i)
      mism + 1
    EndIf
  Next
  Check(Bool(mism = 0), "same heading/bands sample identical texels")
  UnitDrawFree(@draw)
  UnitDrawFree(@draw2)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK32", "Mask-0 texels counted/mapped; invalid mask byte rejected")
  fileName = "m4sky_unit_sparse.wad"
  Check(Bool(SkyBuildResourceWad(fileName, 17, 9, 512, 128, 2, 0, 0, 1, 1, 1)),
        "sparse-patch sky WAD built")
  Check(Bool(OpenDecode(fileName, @p, @catalog, @flats, @cm)), "sparse WAD decoded")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "sparse sky resolved")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "sparse sky composed")
  Check(Bool(PlaneResolveSkyFlat(@flats, @gSkyFlat)), "sparse sky flat resolved")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 127, 0, 10, @frame, @planeIndex)),
        "sparse band frame made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "sparse draw target/masks allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @config, @cache, @cm, @draw)),
        "sparse sky draws")
  Check(Bool(draw\Tally\UncoveredTexels > 0), "mask-0 texels counted explicitly")
  If cache\Image\Mask <> 0
    Protected savedMask.i = PeekA(cache\Image\Mask)
    PokeA(cache\Image\Mask, 2)
    Check(Bool(SkyTextureCacheSample(@cache, 0, 0, @pan, @ok) = #False),
          "invalid mask byte rejected")
    PokeA(cache\Image\Mask, savedMask)
  EndIf
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK33", "One-pixel bands and inclusive y endpoints")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 0, 0, 319, @frame, @planeIndex)),
        "y=0 one-pixel band made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "y=0 band draws")
  Check(Bool(PeekA(draw\Target\Pixels + 0) <> 9 And PeekA(draw\Target\Pixels + 320) = 9),
        "row 0 painted, row 1 untouched")
  Check(Bool(draw\Tally\DrawnPixels = 320), "exactly 320 pixels painted")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 199, 199, 0, 319, @frame, @planeIndex)),
        "y=199 one-pixel band made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "second draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "y=199 band draws")
  Check(Bool(PeekA(draw\Target\Pixels + 199 * 320) <> 9), "row 199 painted")
  Check(Bool(draw\Tally\DrawnPixels = 320), "row 199 inclusive exactly once")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK34", "Disjoint gaps/disconnected bands remain untouched")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 10, 10, 0, 29, @frame, @planeIndex)),
        "wide record made")
  For x = 10 To 19
    PlaneTopSentinelSet(@frame, planeIndex, x)
  Next
  Check(Bool(UnitDrawBegin(@draw, 77)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "gapped bands draw")
  mism = 0
  For x = 10 To 19
    If PeekA(draw\Target\Pixels + 10 * 320 + x) <> 77
      mism + 1
    EndIf
  Next
  Check(Bool(mism = 0), "sentinel gap columns untouched")
  Check(Bool(draw\Tally\DrawnBands = 20), "only the two disjoint bands drawn")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK35", "Invalid y range fails; sentinel bottom ignored")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 20, 25, 0, 1, @frame, @planeIndex)),
        "valid band frame made")
  *record = frame\Records + Int(planeIndex) * SizeOf(PlaneRecord)
  PokeL(*record\Bottom + (0 + 1) * SizeOf(Long), 10)
  Check(Bool(SkyFrameScanBands(@frame, @pan, @pan, @pan, @pan) = #False),
        "top>bottom band fails scan")
  PokeL(*record\Top + (0 + 1) * SizeOf(Long), 255)
  PokeL(*record\Bottom + (0 + 1) * SizeOf(Long), 0)
  Check(Bool(SkyFrameScanBands(@frame, @pan, @pan, @pan, @pan)),
        "sentinel top ignores bottom value")
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK36", "Padded/invalid x boundaries are never framebuffer columns")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 8, 8, 0, 0, @frame, @planeIndex)),
        "single-column band made")
  Check(Bool(PlaneColumnSetBand(@frame, planeIndex, -1, 0, 0) = #False),
        "padded x=-1 store rejected")
  Check(Bool(PlaneColumnSetBand(@frame, planeIndex, 320, 0, 0) = #False),
        "padded x=320 store rejected")
  Check(Bool(UnitDrawBegin(@draw, 77)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "single column draws")
  Check(Bool(PeekA(draw\Target\Pixels + 8 * 320 + 0) <> 77), "column 0 painted")
  Check(Bool(PeekA(draw\Target\Pixels + 8 * 320 + 1) = 77 And
             PeekA(draw\Target\Pixels + 8 * 320 + 319) = 77),
        "columns 1/319 untouched, no OOB")
  Check(Bool(draw\Tally\OutOfBoundsAttempts = 0), "zero out-of-bounds attempts")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK37", "Sky over wall-coverage mark fails even if palette is 0")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 10, 10, 0, 0, @frame, @planeIndex)),
        "band frame made")
  Check(Bool(UnitDrawBegin(@draw, 0)), "draw allocated")
  PokeA(draw\Wall + 10 * 320, 1)
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw) = #False), "wall collision fails")
  Check(Bool(draw\Tally\OverlapAttempts = 1), "overlap counted")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK38", "Sky over regular-plane coverage fails even if value is 0")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 10, 10, 0, 0, @frame, @planeIndex)),
        "band frame made")
  Check(Bool(UnitDrawBegin(@draw, 0)), "draw allocated")
  PokeA(draw\Plane + 10 * 320, 1)
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw) = #False), "plane collision fails")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK39", "Overlapping sky records diagnosed; separate records safe")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(PlaneFrameBegin(@frame, @gProjection, 0, 0, 0, 41 * 65536, gSkyFlat)),
        "frame begins")
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @planeIndex)), "plane 0 created")
  Check(Bool(PlaneCheckPlane(@frame, planeIndex, 0, 9, @checked, @merged)), "plane 0 range")
  planeIndex = checked
  For x = 0 To 9
    PlaneColumnSetBand(@frame, planeIndex, x, 5, 5)
  Next
  Check(Bool(PlaneFindPlane(@frame, 0, gSkyFlat, 0, @splitIndex)), "plane 1 created")
  Check(Bool(PlaneCheckPlane(@frame, splitIndex, 5, 14, @checked, @merged)), "plane 1 range")
  splitIndex = checked
  For x = 5 To 14
    PlaneColumnSetBand(@frame, splitIndex, x, 5, 5)
  Next
  Check(Bool(UnitDrawBegin(@draw, 77)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "first record draws")
  Check(Bool(UnitDrawRun(@frame, splitIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw) = #False), "overlap diagnosed")
  Check(Bool(draw\Tally\OverlapAttempts > 0), "overlap counter positive")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK40", "Cache ownership, reset twice, compose once")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(gPrimaryCache\Composed = 1 And gPrimaryCache\Allocations = 2),
        "one composition, pixel+mask allocation")
  Check(Bool(SkyTextureCacheReset(@gPrimaryCache)), "first reset succeeds")
  Check(Bool(SkyTextureCacheReset(@gPrimaryCache)), "second reset idempotent")
  Check(Bool(SkyTextureCacheIsValid(@gPrimaryCache) And gPrimaryCache\Built = 0),
        "cache reusable empty")
  Check(Bool(SkyTextureCacheSample(@gPrimaryCache, 0, 0, @pan, @pan) = #False),
        "sample after reset fails, no stale image")
  Check(Bool(SkyTextureCacheBuild(@gPrimaryCache, @gPrimaryC, @gPrimaryConfig)),
        "rebuild after reset succeeds")
  Check(Bool(gPrimaryCache\Composed = 1 And gPrimaryCache\TextureIndex >= 0),
        "rebuild composes exactly once")
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)
EndProcedure

; ---------------------------------------------------------------------------
; SK41-SK48: malformed resources, lifecycle, counters and legacy regression
; ---------------------------------------------------------------------------

Procedure LoadScene(FileName.s, MapName.s, *P.PNamesTable, *C.TextureCatalog,
                    *F.FlatCatalog, *Cm.ColormapSet, *Level.MapLevel,
                    *View.WallView, *Thing.Long, *Sub.Long, *Sector.Long)
  If OpenDecode(FileName, *P, *C, *F, *Cm) = #False
    ProcedureReturn #False
  EndIf
  If MapLevelLoad(MapName, *Level) = #False
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(*Level, *F, *C) = #False
    ProcedureReturn #False
  EndIf
  ProcedureReturn WallRenderPlayerStartView(*Level, *View, *Thing, *Sub, *Sector)
EndProcedure

Procedure TestLifecycleCases()
  Protected frame.PlaneFrame
  Protected planeIndex.l = 0
  Protected i.i
  Protected x.l
  Protected fileName.s
  Protected p.PNamesTable
  Protected catalog.TextureCatalog
  Protected flats.FlatCatalog
  Protected cm.ColormapSet
  Protected config.SkyConfig
  Protected cache.SkyTextureCache
  Protected draw.UnitDraw
  Protected draw2.UnitDraw
  Protected level.MapLevel
  Protected view.WallView
  Protected legacy.FrameBuffer
  Protected legacyResult.PlaneRenderResult
  Protected skyTarget.FrameBuffer
  Protected skyResult.PlaneRenderResult
  Protected thing.l = 0
  Protected sub.l = 0
  Protected sector.l = 0
  Protected *canary.Byte = 0
  Protected mism.l = 0
  Protected hashA.q = 0
  Protected hashB.q = 0
  Protected hashA2.q = 0
  Protected sampleA.l = 0
  Protected sampleB.l = 0
  Protected sampleA2.l = 0
  Protected ok.i = #True
  Protected *cmapBytes.Byte = 0
  Protected cmapSize.q = 0
  Protected *shortBytes.Byte = 0
  Protected shortCm.ColormapSet
  Protected pan.l = 0
  Protected rawAngle.q = 0
  Protected rawColumn.l = 0
  Protected sourceX.l = 0
  Protected texel.l = 0
  Protected actual.l = 0
  Protected expected.l = 0
  Protected hashText.s = ""
  Protected palette.PaletteSet
  Protected *palBytes.Byte = 0
  Protected *rgba.Byte = 0
  Protected small.FrameBuffer

  BeginCase("SK41", "Malformed cache/image metadata and malformed texture fail")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(SkyTextureCacheBuild(@gPrimaryCache, @gPrimaryC, @gPrimaryConfig)),
        "baseline cache rebuilds")
  Protected savedWidth.l = gPrimaryConfig\TextureWidth
  gPrimaryConfig\TextureWidth = savedWidth + 1
  Check(Bool(SkyTextureCacheBuild(@gPrimaryCache, @gPrimaryC, @gPrimaryConfig) = #False),
        "catalog dimension mismatch fails")
  gPrimaryConfig\TextureWidth = savedWidth
  Check(Bool(SkyTextureCacheBuild(@gPrimaryCache, @gPrimaryC, @gPrimaryConfig)),
        "restored cache builds")
  Check(Bool(SkyTextureCacheSample(@gPrimaryCache, 0, 0, @pan, @pan)), "sample before corruption")
  Protected savedMagic.l = gPrimaryCache\Image\Magic
  gPrimaryCache\Image\Magic = 0
  Check(Bool(SkyTextureCacheSample(@gPrimaryCache, 0, 0, @pan, @pan) = #False),
        "corrupt image magic rejected")
  gPrimaryCache\Image\Magic = savedMagic
  Check(Bool(SkyTextureCacheSample(@gPrimaryCache, 0, 0, @pan, @pan)), "sample restored")
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)
  fileName = "m4sky_unit_badpatch.wad"
  Check(Bool(SkyBuildResourceWad(fileName, 17, 9, 512, 128, 0, 0, 0, 0, 1, 1)),
        "malformed patch WAD built")
  Check(Bool(OpenDecode(fileName, @p, @catalog, @flats, @cm)), "bad-patch catalog still resolves")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "bad-patch sky identity resolves")
  Check(Bool(SkyTextureCacheReset(@cache)), "bad-patch cache initialized")
  Check(Bool(SkyTextureCacheBuild(@cache, @catalog, @config) = #False),
        "malformed required sky texture fails composition")
  Check(Bool(cache\Built = 0 And cache\Composed = 0), "failed cache left empty")
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK42", "Missing/short COLORMAP fails; only map 0 is used")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 10, 10, 0, 0, @frame, @planeIndex)),
        "band frame made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "draw allocated")
  *shortBytes = WallTexNewZero(16 * 256)
  Check(Bool(*shortBytes <> 0), "16-table COLORMAP buffer allocated")
  Check(Bool(ColormapDecode(*shortBytes, 16 * 256, @shortCm)), "short COLORMAP decoded")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @shortCm, @draw) = #False), "short COLORMAP rejected for sky")
  FillMemory(@shortCm, SizeOf(ColormapSet), 0)
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @shortCm, @draw) = #False), "missing COLORMAP rejected")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "valid >=32-table COLORMAP accepted")
  UnitDrawFree(@draw)
  If *shortBytes <> 0
    FreeMemory(*shortBytes)
  EndIf
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK43", "All-sky synthetic band pattern equals independent frame")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 199, 0, 319, @frame, @planeIndex)),
        "full-screen sky band made")
  Check(Bool(UnitDrawBegin(@draw, 0)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "full-screen sky draws")
  mism = 0
  For i = 0 To #SKYU_FramePixels - 1
    If PeekA(draw\Target\Pixels + i) <> PeekA(*gFullSkyFrame + i)
      mism + 1
    EndIf
  Next
  Check(Bool(mism = 0), "all 64,000 pixels equal independent all-sky oracle")
  Check(Bool(FnvFrame(draw\Target\Pixels) = #SKYGOLD_FullSkyHash),
        "independent frame hash equals fixture")
  Check(Bool(Hex64(FnvFrame(draw\Target\Pixels)) = Hex64(#SKYGOLD_FullSkyHash)),
        "canonical 16-uppercase-hex text")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK44", "No-visible-sky sky mode equals legacy frame exactly")
  fileName = "m4sky_unit_indoor.wad"
  Check(Bool(SkyBuildSceneWad(fileName, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 0, 1, 1)),
        "indoor scene WAD without SKY1 built")
  Check(Bool(LoadScene(fileName, "E1M1", @p, @catalog, @flats, @cm, @level, @view,
                       @thing, @sub, @sector)), "scene loads/validates/view derives")
  Check(Bool(FrameBufferCreate(@legacy, 320, 200)), "legacy frame allocated")
  Check(Bool(FrameBufferCreate(@skyTarget, 320, 200)), "sky frame allocated")
  Check(Bool(PlaneRenderResultReset(@legacyResult)), "legacy result reset")
  Check(Bool(PlaneRenderResultReset(@skyResult)), "sky result reset")
  Check(Bool(PlaneRenderFrame(@level, @view, @gProjection, @flats, @catalog,
                              @cm, @legacy, @legacyResult, #False)),
        "legacy frame renders")
  Check(Bool(FnvFrame(legacy\Pixels) = #PLGOLD_PI01_Hash), "legacy PI01 fixture preserved")
  Check(Bool(SkyConfigFromMapName("E1M1", @config)), "sky identity configured")
  Check(Bool(PlaneRenderFrame(@level, @view, @gProjection, @flats, @catalog,
                              @cm, @skyTarget, @skyResult, #False, 0, @config)),
        "sky mode renders")
  mism = 0
  For i = 0 To #SKYU_FramePixels - 1
    If PeekA(legacy\Pixels + i) <> PeekA(skyTarget\Pixels + i)
      mism + 1
    EndIf
  Next
  Check(Bool(mism = 0), "all bytes identical to legacy")
  Check(Bool(skyResult\SkyMarkedBands = 0 And skyResult\SkyComposed = 0 And
             skyResult\SkyTextureAllocations = 0), "no sky resource composed")
  PlaneRenderResultReset(@skyResult)
  PlaneRenderResultReset(@legacyResult)
  FrameBufferReset(@legacy)
  FrameBufferReset(@skyTarget)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK45", "Late sky failure preserves every target byte")
  fileName = "m4sky_unit_badscene.wad"
  Check(Bool(SkyBuildSceneWad(fileName, "E1M1", 17, 9, 512, 128, 0, 0, 0, 0, 1, 1, 2)),
        "bad-patch P02 scene WAD built")
  Check(Bool(LoadScene(fileName, "E1M1", @p, @catalog, @flats, @cm, @level, @view,
                       @thing, @sub, @sector)), "bad scene loads")
  Check(Bool(FrameBufferCreate(@skyTarget, 320, 200)), "rollback target allocated")
  Check(Bool(FrameBufferClear(@skyTarget, 123)), "rollback target canary-filled")
  *canary = AllocateMemory(#SKYU_FramePixels)
  Check(Bool(*canary <> 0), "canary copy allocated")
  If *canary <> 0
    CopyMemory(skyTarget\Pixels, *canary, #SKYU_FramePixels)
  EndIf
  Check(Bool(PlaneRenderResultReset(@skyResult)), "rollback result reset")
  Check(Bool(SkyConfigFromMapName("E1M1", @config)), "rollback identity configured")
  Check(Bool(PlaneRenderFrame(@level, @view, @gProjection, @flats, @catalog,
                              @cm, @skyTarget, @skyResult, #False, 0, @config) = #False),
        "visible malformed sky fails frame")
  mism = 0
  If *canary <> 0
    For i = 0 To #SKYU_FramePixels - 1
      If PeekA(skyTarget\Pixels + i) <> PeekA(*canary + i)
        mism + 1
      EndIf
    Next
  EndIf
  Check(Bool(mism = 0), "all 64,000 target bytes preserved")
  Check(Bool(skyResult\Ready = 0 And skyResult\SkyEnabled = 0), "failed stats reset/unpublished")
  If *canary <> 0
    FreeMemory(*canary)
  EndIf
  PlaneRenderResultReset(@skyResult)
  FrameBufferReset(@skyTarget)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK46", "A->B->A catalog/WAD lifecycle and independent samples")
  Protected fileA.s = "m4sky_unit_a.wad"
  Protected fileB.s = "m4sky_unit_b.wad"
  Check(Bool(SkyBuildResourceWad(fileA, 17, 9, 512, 128, 0, 0, 0, 1, 1, 1)),
        "texture A WAD built")
  Check(Bool(SkyBuildResourceWad(fileB, 17, 9, 512, 128, 1, 0, 0, 1, 1, 1)),
        "texture B WAD built")
  Check(Bool(OpenDecode(fileA, @p, @catalog, @flats, @cm)), "A decoded")
  Check(Bool(PlaneResolveSkyFlat(@flats, @gSkyFlat)), "A flat resolved")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "A sky resolved")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "A cache composed")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 0, 0, 319, @frame, @planeIndex)),
        "A band frame made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "A draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @config, @cache, @cm, @draw)), "A draws")
  sampleA = PeekA(draw\Target\Pixels + 100)
  UnitDrawFree(@draw)
  hashA = FnvFrame(cache\Image\Pixels)
  PlaneFrameReset(@frame)
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)
  Check(Bool(OpenDecode(fileB, @p, @catalog, @flats, @cm)), "B decoded after close/reopen")
  Check(Bool(PlaneResolveSkyFlat(@flats, @gSkyFlat)), "B flat resolved")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "B sky resolved")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "B cache composed")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 0, 0, 319, @frame, @planeIndex)),
        "B band frame made")
  Check(Bool(UnitDrawBegin(@draw, 9)), "B draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @config, @cache, @cm, @draw)), "B draws")
  sampleB = PeekA(draw\Target\Pixels + 100)
  hashB = FnvFrame(cache\Image\Pixels)
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  Check(Bool(sampleA <> sampleB And hashA <> hashB), "B has distinct texture/sample")
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)
  Check(Bool(OpenDecode(fileA, @p, @catalog, @flats, @cm)), "A reopened")
  Check(Bool(PlaneResolveSkyFlat(@flats, @gSkyFlat)), "A flat re-resolved")
  Check(Bool(SkyConfigFromMapName("E1M1", @config) And
             SkyConfigResolveTexture(@config, @catalog)), "A sky re-resolved")
  Check(Bool(SkyTextureCacheReset(@cache) And SkyTextureCacheBuild(@cache, @catalog, @config)),
        "A cache recomposed after reopen")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 0, 0, 0, 319, @frame, @planeIndex)),
        "A band frame remade")
  Check(Bool(UnitDrawBegin(@draw2, 9)), "A repeat draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @config, @cache, @cm, @draw2)), "A draws again")
  sampleA2 = PeekA(draw2\Target\Pixels + 100)
  hashA2 = FnvFrame(cache\Image\Pixels)
  UnitDrawFree(@draw2)
  PlaneFrameReset(@frame)
  Check(Bool(sampleA2 = sampleA And hashA2 = hashA), "A->B->A reproduces exact sample/hash")
  SkyTextureCacheReset(@cache)
  CloseDecode(@p, @catalog, @flats, @cm)

  BeginCase("SK47", "Counters, budgets and canonical FNV formatting")
  Check(Bool(OpenPrimary()), "primary WAD/cache ready")
  Check(Bool(MakeSkyFrame(0, gSkyFlat, 20, 40, 50, 59, @frame, @planeIndex)),
        "counted band frame made")
  Check(Bool(UnitDrawBegin(@draw, 0)), "draw allocated")
  Check(Bool(UnitDrawRun(@frame, planeIndex, @gPrimaryConfig, @gPrimaryCache,
                         @gPrimaryCm, @draw)), "counted sky draws")
  Check(Bool(draw\Tally\MarkedBands = 10 And draw\Tally\DrawnBands = 10),
        "marked/drawn band counters")
  Check(Bool(draw\Tally\MarkedPixels = 210 And draw\Tally\DrawnPixels = 210),
        "marked/drawn pixel counters")
  Check(Bool(draw\Tally\SampledTexels = draw\Tally\DrawnPixels),
        "one sampled texel per painted pixel")
  Check(Bool(draw\Tally\ShortHeightFallbacks = 0 And draw\Tally\UncoveredTexels = 0),
        "height 128 no fallback/uncovered")
  hashText = Hex64(FnvFrame(draw\Target\Pixels))
  Check(Bool(Len(hashText) = 16), "16-hex-digit FNV text")
  ok = #True
  For i = 1 To 16
    pan = Asc(Mid(hashText, i, 1))
    If Not ((pan >= 48 And pan <= 57) Or (pan >= 65 And pan <= 70))
      ok = #False
    EndIf
  Next
  Check(ok, "FNV text uppercase hex only")
  Check(Bool(#SKY_MaxCacheBytes = 33554432 And #SKY_MaxTexturePixels = 16777216),
        "sky pixel/byte budgets bounded")
  UnitDrawFree(@draw)
  PlaneFrameReset(@frame)
  CloseDecode(@gPrimaryP, @gPrimaryC, @gPrimaryF, @gPrimaryCm)

  BeginCase("SK48", "Legacy defaults, nearest-neighbour and fixture preservation")
  fileName = "m4sky_unit_legacy.wad"
  Check(Bool(SkyBuildSceneWad(fileName, "E1M1", 17, 9, 512, 128, 0, 0, 0, 1, 1, 1, 1)),
        "T01 scene with unused SKY1 built")
  Check(Bool(LoadScene(fileName, "E1M1", @p, @catalog, @flats, @cm, @level, @view,
                       @thing, @sub, @sector)), "legacy scene loads")
  Check(Bool(FrameBufferCreate(@legacy, 320, 200)), "legacy frame allocated")
  Check(Bool(PlaneRenderResultReset(@legacyResult)), "legacy result reset")
  Check(Bool(PlaneRenderFrame(@level, @view, @gProjection, @flats, @catalog,
                              @cm, @legacy, @legacyResult, #False)),
        "legacy frame renders with old signature")
  Check(Bool(legacyResult\SkyEnabled = 0 And legacyResult\SkyComposed = 0 And
             legacyResult\SkyTextureAllocations = 0), "legacy sky extension fields zero")
  Check(Bool(FnvFrame(legacy\Pixels) = #PLGOLD_PI01_Hash), "frozen PI01 legacy hash preserved")
  ; Nearest-neighbour 8-bit -> RGBA at 3x remains exact blocks.
  *palBytes = AllocateMemory(768)
  Check(Bool(*palBytes <> 0), "synthetic palette buffer allocated")
  If *palBytes <> 0
    FillMemory(*palBytes, 768, 0)
    PokeA(*palBytes + 1 * 3 + 0, 10)
    PokeA(*palBytes + 1 * 3 + 1, 20)
    PokeA(*palBytes + 1 * 3 + 2, 30)
    Check(Bool(PaletteDecode(*palBytes, 768, @palette)), "palette decoded")
  EndIf
  Check(Bool(FrameBufferCreate(@small, 2, 2)), "small frame allocated")
  If *palBytes <> 0
    FrameBufferClear(@small, 0)
    FrameBufferSetPixel(@small, 0, 0, 1)
    *rgba = AllocateMemory(6 * 6 * 4)
    Check(Bool(*rgba <> 0), "RGBA destination allocated")
    If *rgba <> 0
      Check(Bool(FrameBufferScaleNearestRGBA(@small, @palette, 0, 3, *rgba, 6 * 6 * 4)),
            "3x nearest-neighbour conversion succeeds")
      Check(Bool(PeekA(*rgba + 0) = 10 And PeekA(*rgba + 1) = 20 And
                 PeekA(*rgba + 2) = 30 And PeekA(*rgba + 3) = 255),
            "source pixel replicated as exact 3x block")
      FreeMemory(*rgba)
    EndIf
  EndIf
  FrameBufferReset(@small)
  If *palBytes <> 0
    FreeMemory(*palBytes)
  EndIf
  PaletteReset(@palette)
  PlaneRenderResultReset(@legacyResult)
  FrameBufferReset(@legacy)
  WallViewReset(@view)
  MapLevelReset(@level)
  CloseDecode(@p, @catalog, @flats, @cm)
EndProcedure

; ---------------------------------------------------------------------------
; Main
; ---------------------------------------------------------------------------

OpenConsole()
PrintN("DoomPB M4-02 sky unit tests (SK01-SK48)")
Check(Bool(WallTexPrepareFixtureDirectory()), "synthetic fixture directory ready")
Check(Bool(SkyBuildResourceWad(gPrimaryFile, 17, 9, 512, 128, 0, 0, 0, 1, 1, 1)),
      "primary synthetic sky resource WAD built")
Check(Bool(ProjectionInitClassic(@gProjection)), "canonical projection initialized")

TestEpisodeCases()
TestMappingCases()
TestIdentityCases()
TestDrawCases()
TestLifecycleCases()

ProjectionReset(@gProjection)
WallTexCleanupFixtureDirectory()
PrintN("")
PrintN("Cases: " + Str(gCaseCount) + ", assertions: " + Str(gAssertionCount) +
       ", failures: " + Str(gFailureCount))
If gFailureCount = 0
  PrintN("RESULT: PASS")
  End 0
EndIf
PrintN("RESULT: FAIL")
End gFailureCount
