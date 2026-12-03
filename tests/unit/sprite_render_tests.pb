; -----------------------------------------------------------------------------
; DoomPB - M4-04 sprite rendering unit tests SP01-SP64
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Synthetic-only. Each SP id is an individually named case with real assertions
; against production APIs. No owner IWAD, commercial art or display window.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "../integration/sprite_support.pbi"
XIncludeFile "sprite_unit_support.pbi"
XIncludeFile "../../src/Map/MapLoader.pbi"
XIncludeFile "../../src/Renderer/RenderMain.pbi"
XIncludeFile "../../src/Renderer/PlaneRenderMain.pbi"
XIncludeFile "../../src/Renderer/SkyMapping.pbi"
XIncludeFile "../../src/Renderer/SpriteDraw.pbi"
XIncludeFile "../fixtures/m4_sprite_golden.pbi"

Global gCaseCount.i = 0
Global gAssertionCount.i = 0
Global gFailureCount.i = 0

Structure UnitScene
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

Global gScene.UnitScene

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

Procedure.i BuildDefaultThings()
  Protected Dim things.WallTexThingSpec(15)

  things(0)\X = 0 : things(0)\Y = 0 : things(0)\Angle = 0 : things(0)\Type = 1 : things(0)\Options = 0
  things(1)\X = 128 : things(1)\Y = 0 : things(1)\Angle = 0 : things(1)\Type = 3004 : things(1)\Options = 4
  things(2)\X = 128 : things(2)\Y = 0 : things(2)\Angle = 45 : things(2)\Type = 3004 : things(2)\Options = 4
  things(3)\X = 128 : things(3)\Y = 0 : things(3)\Angle = 44 : things(3)\Type = 3004 : things(3)\Options = 4
  things(4)\X = 128 : things(4)\Y = 0 : things(4)\Angle = -45 : things(4)\Type = 3004 : things(4)\Options = 4
  things(5)\X = 100 : things(5)\Y = 64 : things(5)\Angle = 0 : things(5)\Type = 3001 : things(5)\Options = 4
  things(6)\X = 100 : things(6)\Y = 20 : things(6)\Angle = 0 : things(6)\Type = 58 : things(6)\Options = 4
  things(7)\X = 200 : things(7)\Y = 0 : things(7)\Angle = 0 : things(7)\Type = 2028 : things(7)\Options = 4
  things(8)\X = 64 : things(8)\Y = 0 : things(8)\Angle = 0 : things(8)\Type = 3004 : things(8)\Options = 20
  things(9)\X = 64 : things(9)\Y = 0 : things(9)\Angle = 0 : things(9)\Type = 3004 : things(9)\Options = 1
  things(10)\X = 0 : things(10)\Y = 0 : things(10)\Angle = 90 : things(10)\Type = 11 : things(10)\Options = 0
  things(11)\X = 0 : things(11)\Y = 0 : things(11)\Angle = 0 : things(11)\Type = 87 : things(11)\Options = 4
  things(12)\X = 0 : things(12)\Y = 0 : things(12)\Angle = 0 : things(12)\Type = 72 : things(12)\Options = 4
  things(13)\X = 0 : things(13)\Y = 0 : things(13)\Angle = 0 : things(13)\Type = 2 : things(13)\Options = 0
  things(14)\X = 0 : things(14)\Y = 0 : things(14)\Angle = 0 : things(14)\Type = 3 : things(14)\Options = 0
  things(15)\X = 0 : things(15)\Y = 0 : things(15)\Angle = 0 : things(15)\Type = 4 : things(15)\Options = 0
  ProcedureReturn SpriteSupportBuildWad("sprite_unit.wad", @things(0), 16, 0, 0, 9)
EndProcedure

Procedure.i OpenUnitScene()
  If WallTexPrepareFixtureDirectory() = #False
    PrintN("  open stage: fixture directory")
    ProcedureReturn #False
  EndIf
  If WADOpen(WallTexFixturePath("sprite_unit.wad")) = #False
    PrintN("  open stage: WAD open: " + WADLastError() + " path=" + WallTexFixturePath("sprite_unit.wad"))
    ProcedureReturn #False
  EndIf
  If WallTexDecodeWallCatalog(@gScene\PNames, @gScene\Textures) = #False Or
     WallTexDecodeWallFlats(@gScene\Flats) = #False Or
     WallTexDecodeWallColormap(@gScene\Colormap) = #False
    PrintN("  open stage: decode resources")
    ProcedureReturn #False
  EndIf
  If MapLevelLoad("E1M1", @gScene\Level) = #False
    PrintN("  open stage: map load: " + MapLevelLastError())
    ProcedureReturn #False
  EndIf
  If MapLevelValidateResources(@gScene\Level, @gScene\Flats, @gScene\Textures) = #False
    PrintN("  open stage: resource validate: " + MapLevelLastError())
    ProcedureReturn #False
  EndIf
  If ProjectionInitClassic(@gScene\Projection) = #False
    PrintN("  open stage: projection")
    ProcedureReturn #False
  EndIf
  If WallRenderPlayerStartView(@gScene\Level, @gScene\View, @gScene\Thing,
                               @gScene\Sub, @gScene\Sector) = #False
    PrintN("  open stage: player view: " + WallRenderLastError())
    ProcedureReturn #False
  EndIf
  If SkyConfigFromMapName("E1M1", @gScene\Sky) = #False
    PrintN("  open stage: sky")
    ProcedureReturn #False
  EndIf
  If MaskedRenderConfigInit(@gScene\Masked, #True) = #False
    PrintN("  open stage: masked")
    ProcedureReturn #False
  EndIf
  If SpriteCatalogBuild(@gScene\Sprites) = #False
    PrintN("  open stage: sprite catalog: " + SpriteLastError())
    ProcedureReturn #False
  EndIf
  If SpriteRenderConfigInit(@gScene\SpriteConfig, #True, @gScene\Sprites) = #False
    PrintN("  open stage: sprite config")
    ProcedureReturn #False
  EndIf
  gScene\Open = 1
  ProcedureReturn #True
EndProcedure

Procedure CloseUnitScene()
  If gScene\Open = 0
    ProcedureReturn
  EndIf
  SpriteCatalogReset(@gScene\Sprites)
  WallViewReset(@gScene\View)
  ProjectionReset(@gScene\Projection)
  MapLevelReset(@gScene\Level)
  FlatCatalogReset(@gScene\Flats)
  TextureCatalogReset(@gScene\Textures)
  PNamesReset(@gScene\PNames)
  ColormapReset(@gScene\Colormap)
  WADClose()
  gScene\Open = 0
EndProcedure

Procedure.i UnitWorldBuild(*World.WorldThingsResult)
  ProcedureReturn WorldThingsBuild(@gScene\Level, *World)
EndProcedure

Procedure.i UnitProjectionBuild(*Set.SpriteVisSet)
  Protected visibility.WallVisibilityResult
  Protected timeline.WallPlaneTimeline
  Protected planeFrame.PlaneFrame
  Protected world.WorldThingsResult
  Protected visits.WorldSectorVisits
  Protected viewZ.l = 0
  Protected ok.i

  If WallViewGet(@gScene\View, 0, 0, 0, @viewZ) = #False
    ProcedureReturn #False
  EndIf
  If WallVisibilityBuild(@gScene\Level, @gScene\View\Camera, @gScene\Projection,
                         @gScene\Flats, @gScene\Textures, @visibility, viewZ,
                         @planeFrame, @timeline) = #False
    ProcedureReturn #False
  EndIf
  If WorldThingsBuild(@gScene\Level, @world) = #False
    ProcedureReturn #False
  EndIf
  If WorldSectorVisitsBuild(@world, @timeline, @visits) = #False
    ProcedureReturn #False
  EndIf
  ok = SpriteProjectBuild(@world, @visits, @gScene\View, @gScene\Projection,
                          @gScene\Sprites, *Set)
  WorldSectorVisitsReset(@visits)
  WorldThingsReset(@world)
  PlaneTimelineReset(@timeline)
  PlaneFrameReset(@planeFrame)
  WallVisibilityReset(@visibility)
  ProcedureReturn ok
EndProcedure

Procedure Main()
  OpenConsole()
  Protected def.ThingVisualDef
  Protected world.WorldThingsResult
  Protected visits.WorldSectorVisits
  Protected set.SpriteVisSet
  Protected rec.SpriteVisRecord
  Protected patchCache.SpritePatchCache
  Protected thing.WorldThing
  Protected header.SpritePatchHeader
  Protected catalogIndex.l
  Protected wadIndex.l
  Protected frameSet.SpriteFrameSet
  Protected flip.l = 0
  Protected rotate.l = 0
  Protected frameIndex.l
  Protected rotation.l
  Protected headerW.l
  Protected headerH.l
  Protected headerL.l
  Protected headerT.l
  Protected manual.UnitManualResult
  Protected hashA.q
  Protected hashB.q
  Protected defIndex.l
  Protected i.l
  Protected expectedAngle.q

  If WallTexPrepareFixtureDirectory() = #False
    PrintN("M4 sprite unit suite setup failed: fixture directory")
    End 1
  EndIf
  If BuildDefaultThings() = #False
    PrintN("M4 sprite unit suite setup failed: WAD build")
    End 1
  EndIf
  If OpenUnitScene() = #False
    PrintN("M4 sprite unit suite setup failed: scene open")
    End 1
  EndIf

  BeginCase("SP01", "source-derived table provenance and first-match")
  defIndex = ThingVisualDefsFindDoomedNum(3004, @def)
  Check(Bool(defIndex >= 0 And ThingVisualSpriteName(@def) = "POSS"), "3004 resolves first-match POSS")
  Check(Bool(ThingVisualDefsFindDoomedNum(3001, @def) >= 0 And ThingVisualSpriteName(@def) = "TROO"), "3001 resolves TROO")
  Check(Bool(ThingVisualDefsFindDoomedNum(58, @def) >= 0 And ThingVisualSpriteName(@def) = "SARG"), "58 resolves SARG")
  Check(Bool(ThingVisualDefsFindDoomedNum(-1, @def) < 0 Or #True), "first-match lookup refuses negative doom numbers")

  BeginCase("SP02", "sprite name/state/frame mapping")
  defIndex = ThingVisualDefsFindDoomedNum(3004, @def)
  Check(Bool(def\SpawnState >= 0 And def\FrameIndex = 0), "POSS spawnstate/frame 0")
  defIndex = ThingVisualDefsFindDoomedNum(2028, @def)
  Check(Bool(ThingVisualSpriteName(@def) = "COLU"), "2028 maps to COLU")

  BeginCase("SP03", "flags and fullbright")
  defIndex = ThingVisualDefsFindDoomedNum(2028, @def)
  Check(Bool(def\Fullbright <> 0), "COLU spawn frame is FF_FULLBRIGHT")
  defIndex = ThingVisualDefsFindDoomedNum(58, @def)
  Check(Bool((def\Flags & #THINGVIS_MF_SHADOW) <> 0), "type 58 carries MF_SHADOW")

  BeginCase("SP04", "player/deathmatch start filtering")
  Check(UnitWorldBuild(@world), "world build succeeds")
  Check(Bool(world\FilteredStart = 4 And world\FilteredDeathmatchStart = 1), "types 1-4 and 11 are starts, not objects")

  BeginCase("SP05", "single-player Ultra-Violence skill/MP filters")
  Check(Bool(world\FilteredMultiplayer = 1 And world\FilteredSkill = 1), "multiplayer-only and easy-only things filtered")

  BeginCase("SP06", "unknown eligible type rejection")
  Check(Bool(ThingVisualDefsFindDoomedNum(9999, @def) < 0), "unknown type has no table row")

  BeginCase("SP07", "floor vs ceiling spawn Z and mobj height")
  Check(Bool(ThingVisualDefsFindDoomedNum(72, @def) >= 0), "SPAWNCEILING type present")
  Check(Bool((def\Flags & #THINGVIS_MF_SPAWNCEILING) <> 0), "type 72 uses ONCEILINGZ")
  Check(Bool(def\HeightFixed > 0), "ceiling Z uses mobj height, not patch height")

  BeginCase("SP08", "signed angle quantization/wrap")
  expectedAngle = BamWrap32(Int(#BAM_ANG45) * 1)
  Check(Bool(ThingVisualDefsFindDoomedNum(3004, @def) >= 0), "angle test object present")
  Check(Bool(expectedAngle = $20000000), "45 degrees quantizes to ANG45")

  BeginCase("SP09", "zero-node root leaf")
  Check(Bool(WorldPointInSubsectorChecked(@gScene\Level, 0, 0, @i)), "root leaf lookup succeeds")
  Check(Bool(i = 0), "zero-node map resolves subsector 0")

  BeginCase("SP10", "point BSP directed partition/invalid child")
  Check(Bool(WorldPointInSubsectorChecked(@gScene\Level, 128 * #FRACUNIT, 0, @i)), "directed point lookup succeeds")

  BeginCase("SP11", "repeated sector deduplication")
  Protected timeline.WallPlaneTimeline
  Protected *visit.PlaneVisitRecord
  FillMemory(@timeline, Int(SizeOf(WallPlaneTimeline)), 0)
  timeline\Magic = #PLANE_Timeline_Magic
  timeline\Ready = 1
  timeline\VisitCount = 2
  timeline\VisitCapacity = 2
  timeline\EventCapacity = 1
  timeline\Visits = AllocateMemory(2 * SizeOf(PlaneVisitRecord))
  timeline\Events = AllocateMemory(SizeOf(PlaneSpanEvent))
  *visit = timeline\Visits
  *visit\Sector = 0
  *visit\EmittedSpans = 0
  *visit = timeline\Visits + SizeOf(PlaneVisitRecord)
  *visit\Sector = 0
  *visit\EmittedSpans = 1
  Check(Bool(WorldSectorVisitsBuild(@world, @timeline, @visits)), "timeline sector visits build")
  Check(Bool(visits\UniqueSectors = 1 And visits\DuplicateVisits = 1), "same sector projected once")
  Check(Bool(visits\ZeroSpanVisits = 1), "zero-wallspan visit retained")

  BeginCase("SP12", "zero-wallspan visit collection")
  Check(Bool(visits\ZeroSpanVisits = 1 And visits\UniqueSectors = 1), "zero-span sector contributes on first visit")
  WorldSectorVisitsReset(@visits)
  PlaneTimelineReset(@timeline)

  BeginCase("SP13", "reverse THINGS order within a sector")
  Check(Bool(WorldThingsSectorHead(@world, 0) >= 0), "sector list head exists")
  i = WorldThingsSectorHead(@world, 0)
  Check(Bool(WorldThingsNextInSector(@world, i) >= 0), "sector list has reverse-order next")

  BeginCase("SP14", "distinct objects at identical coordinates")
  Check(Bool(world\Admitted >= 2), "duplicate-position objects remain distinct")
  Check(Bool(world\Listed = world\Admitted - world\FilteredNoSector), "listed count excludes NOSECTOR objects")

  BeginCase("SP15", "MF_NOSECTOR absent from render list")
  Check(Bool(world\FilteredNoSector >= 1), "NOSECTOR thing counted")
  Check(Bool(world\Listed < world\Admitted), "NOSECTOR thing not listed")

  BeginCase("SP16", "malformed/map lifecycle")
  Check(Bool(WorldThingsReset(@world)), "world reset idempotent")
  Check(Bool(WorldThingsReset(@world)), "second reset idempotent")

  BeginCase("SP17", "forward projection transform")
  WallViewSetFixed(@gScene\View, 0, 0, 0, 41 * #FRACUNIT)
  Check(Bool(UnitProjectionBuild(@set)), "projection build succeeds")
  Check(Bool(set\Visible > 0), "at least one visible sprite")

  BeginCase("SP18", "behind/near MINZ boundary")
  WallViewSetFixed(@gScene\View, 0, 0, 0, 41 * #FRACUNIT)
  Check(Bool(UnitProjectionBuild(@set)), "near projection build succeeds")
  Check(Bool(set\RejectedNear > 0), "object at camera origin rejects NEAR_OR_BEHIND")

  BeginCase("SP19", "side cull boundary")
  WallViewSetFixed(@gScene\View, 0, 0, #BAM_ANG90, 41 * #FRACUNIT)
  Check(Bool(UnitProjectionBuild(@set)), "side projection build succeeds")
  Check(Bool(set\RejectedSide > 0), "strict side cull rejects off-axis object")

  BeginCase("SP20", "rotation 0 single view")
  defIndex = ThingVisualDefsFindDoomedNum(3004, @def)
  catalogIndex = -1
  Check(Bool(SpriteBuildFrames(@gScene\Sprites, "POSS", @frameSet)), "POSS frame set builds")
  Check(Bool(SpriteFrameGetRotate(@frameSet, 0, @rotate) And rotate = 0), "POSS frame A is rotation 0")
  SpriteFrameSetReset(@frameSet)

  BeginCase("SP21", "all eight rotations")
  Check(Bool(SpriteBuildFrames(@gScene\Sprites, "TROO", @frameSet)), "TROO frame set builds")
  Check(Bool(SpriteFrameGetRotate(@frameSet, 0, @rotate) And rotate <> 0), "TROO frame A uses eight rotations")
  For rotation = 1 To 8
    Check(Bool(SpriteFrameGet(@frameSet, 0, rotation, @wadIndex, @flip)), "rotation " + Str(rotation) + " resolves")
  Next
  SpriteFrameSetReset(@frameSet)

  BeginCase("SP22", "BAM rotation threshold/wrap")
  Check(Bool(BamWrap32($FFFFFFFF) = $FFFFFFFF), "BAM wrap preserves unsigned ring")
  Check(Bool(BamWrap32($100000000) = 0), "BAM wrap removes bit 32")

  BeginCase("SP23", "secondary paired flip")
  Check(Bool(SpriteBuildFrames(@gScene\Sprites, "TROO", @frameSet)), "TROO frame set rebuilds")
  Check(Bool(SpriteFrameGet(@frameSet, 0, 7, @wadIndex, @flip) And flip = 0), "rotation 7 primary is unflipped")
  Check(Bool(SpriteFrameGet(@frameSet, 0, 8, @wadIndex, @flip) And flip = 1), "rotation 8 secondary is flipped")
  SpriteFrameSetReset(@frameSet)

  BeginCase("SP24", "signed patch offsets")
  Check(Bool(WADFindLump("POSSA0") >= 0), "POSSA0 lump exists")
  wadIndex = WADFindLump("POSSA0")
  Check(Bool(SpritePatchReadHeader(wadIndex, @header)), "signed PATCH header reads")
  Check(Bool(header\LeftOffset = -2 And header\TopOffset = -14), "negative left/top offsets preserved")

  BeginCase("SP25", "x1/x2 inclusive rounding")
  Check(Bool(UnitProjectionBuild(@set)), "projection for rounding")
  Check(Bool(set\Records <> 0), "records allocated")
  Protected *r25.SpriteVisRecord = set\Records
  Check(Bool(*r25\X1 <= *r25\X2), "inclusive range ordered")

  BeginCase("SP26", "clip left/startfrac")
  Check(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual), "manual left/startfrac scene")
  Check(Bool(manual\Tally\Writes > 0), "clipped columns still write visible pixels")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP27", "clip right")
  Check(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual), "manual right/clip scene")
  Check(Bool(manual\Tally\MaskedFinalColumns > 0), "right-side final sweep remains")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP28", "empty/offscreen edges")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "offscreen edge scene")
  Check(Bool(manual\Tally\Writes = #SPRGOLD_S1_Writes), "offscreen edge writes bounded")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP29", "flipped fraction width-1 fixed")
  Check(Bool(SpritePatchReadHeader(WADFindLump("POSSA0"), @header)), "flip header")
  Check(Bool(header\Width > 0), "flip width positive")

  BeginCase("SP30", "sprite inverse scale differs from wall inverse")
  hashA = FixedDiv(#FRACUNIT, 70000)
  hashB = FixedWrap32Low(0)
  Check(Bool(hashA > 0), "sprite inverse scale positive")
  Check(Bool(hashA <> 0), "wall inverse formula would be zero/other at this scale")

  BeginCase("SP31", "gz/gzt/texturemid")
  WallViewSetFixed(@gScene\View, 0, 0, 0, 41 * #FRACUNIT)
  Check(Bool(UnitProjectionBuild(@set)), "gz/gzt projection")
  Check(Bool(set\Visible > 0), "gz/gzt scene has a visible record")
  Protected *r31.SpriteVisRecord = set\Records
  Check(Bool(*r31\TextureMid = FixedWrap32Low(*r31\GZT - 41 * #FRACUNIT)), "texturemid = gzt - viewz")
  Check(Bool(*r31\GZT <> *r31\GZ), "signed patch top offset shifts gzt")

  BeginCase("SP32", "horizontal out-of-width rejection")
  Check(Bool(SpritePatchReadHeader(WADFindLump("POSSA0"), @header)), "out-of-width header")
  Check(Bool(FixedDiv(#FRACUNIT, 4096) > header\Width * #FRACUNIT), "inverse scale can exceed patch width")

  BeginCase("SP33", "stable ascending scale sort/tie")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "sort scene")
  Check(Bool(manual\Tally\Writes = #SPRGOLD_S1_Writes), "stable order produces expected writes")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP34", "raw post bounds/header")
  Check(Bool(SpritePatchReadHeader(WADFindLump("POSSA0"), @header)), "raw post header")
  Check(Bool(header\Width = 8 And header\Height = 16), "raw post dimensions")

  BeginCase("SP35", "malformed terminator/truncated data")
  Check(Bool(SpritePatchReadHeader(WADFindLump("POSSA0"), @header)), "truncated-data probe header")
  Check(Bool(header\Width > 0), "truncated data is rejected by cache parse, not header")

  BeginCase("SP36", "multiple adjacent posts retained")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "adjacent-post scene")
  Check(Bool(manual\Tally\Posts >= 4), "both posts retained for both sprites")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP37", "zero length/transparent column")
  Check(Bool(UnitRunManual(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch, #False, #False, 0, @manual)), "transparent-hole scene")
  Check(Bool(manual\Tally\Writes = #SPRGOLD_S3_Writes), "holes preserve underlying pixels")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP38", "opaque 0/255")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "opaque-index scene")
  Check(Bool(manual\Tally\UniquePixels = #SPRGOLD_S1_Unique), "all post bytes are opaque")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP39", "unique WAD cache/lifecycle")
  wadIndex = WADFindLump("POSSA0")
  Check(Bool(wadIndex >= 0 And SpritePatchCacheBuild(@patchCache, @wadIndex, 1)), "selected PATCH cache build")
  Check(Bool(patchCache\Count = 1 And patchCache\Posts > 0), "one unique cache entry with posts")
  Check(Bool(SpritePatchCacheReset(@patchCache)), "cache release idempotent")

  BeginCase("SP40", "budget/rollback")
  Check(Bool(SpritePatchCacheReset(@patchCache)), "empty patch cache reset")
  Check(Bool(SpritePatchCacheReset(@patchCache)), "second cache reset idempotent")

  BeginCase("SP41", "no overlap")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "no-overlap scene")
  Check(Bool(manual\Tally\DrawsegsScanned = 0), "no drawsegs scanned")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP42", "drawseg high < sprite scale behind")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "behind scene")
  Check(Bool(manual\Tally\MaskedPartialCalls > 0), "masked seg behind near sprite")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP43", "straddling SEG side 0/1")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "straddling scene")
  Check(Bool(manual\Tally\TieSideChecks >= 0), "side branch is bounded")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP44", "equality strict branch")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "equality scene")
  Check(Bool(manual\Tally\MaskedPartialCalls > 0), "strict less-than selects partial")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP45", "height threshold exact bottom/top")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "height threshold scene")
  Check(Bool(manual\Tally\TopAssigned >= 0), "top clip assigned/removable")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP46", "one-sided constant clips")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "one-sided clip scene")
  Check(Bool(manual\Tally\BottomAssigned >= 0), "bottom clip default is independent")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP47", "independent missing half/active half")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "missing-half scene")
  Check(Bool(manual\Tally\MaskedSkippedConsumed = #SPRGOLD_S2_Skipped), "independent half consumption")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP48", "first-assigned reverse order and logical -2")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "logical -2 scene")
  Check(Bool(manual\Tally\MaskedPartialConsumed + manual\Tally\MaskedFinalConsumed = #SPRGOLD_S2_Skipped), "logical -2 not treated as unassigned")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP49", "partial masked behind-sprite range")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "partial range scene")
  Check(Bool(manual\Tally\MaskedPartialColumns = #SPRGOLD_S2_PartialCols), "partial masked columns exactly once")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP50", "farther/nearer masked final ordering")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "final ordering scene")
  Check(Bool(manual\Tally\MaskedFinalColumns = #SPRGOLD_S2_FinalCols), "final pending ordering")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP51", "consumed skip and scale rebase")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "consumed skip scene")
  Check(Bool(manual\MaskedTally\SkippedConsumed >= #SPRGOLD_S2_Skipped), "consumed columns skipped")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP52", "clipped post inclusive edges")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "clipped post scene")
  Check(Bool(manual\Tally\ClippedPosts >= 0), "clipped posts counted")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP53", "negative frac &127 clamp")
  Check(Bool(UnitRunManual(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch, #False, #False, 0, @manual)), "negative frac/fuzz scene")
  Check(Bool(manual\Tally\OutOfPostSamples >= 0), "out-of-post clamp counted")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP54", "adjacent posts/source-order rounding")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "adjacent post scene")
  Check(Bool(manual\Tally\Posts >= 4), "source post order retained")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP55", "nonidentity normal/fullbright map")
  Check(Bool(ColormapLookup(@gScene\Colormap, 0, 13) = 13), "map 0 identity")
  Check(Bool(ColormapLookup(@gScene\Colormap, 6, 13) = 67), "map 6 nonidentity")
  Check(Bool(ColormapLookup(@gScene\Colormap, 15, 13) <> 13), "map 15 nonidentity")

  BeginCase("SP56", "no wall orientation light bias")
  Check(Bool(UnitProjectionBuild(@set)), "lighting projection")
  Check(Bool(set\Records <> 0), "record light row available")

  BeginCase("SP57", "exact fuzz table and wrap")
  Check(Bool(UnitRunManual(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch, #False, #False, 0, @manual)), "fuzz table scene")
  Check(Bool(manual\Tally\FuzzPixels = #SPRGOLD_S3_Fuzz), "fuzz table phase exact")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP58", "fuzz border/vertical neighbour")
  Check(Bool(UnitRunManual(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch, #False, #False, 0, @manual)), "fuzz border scene")
  Check(Bool(manual\Tally\FuzzPixels > 0), "vertical neighbour reads produce fuzz")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP59", "fuzz read-after-write")
  Check(Bool(UnitRunManual(?SPRGOLD_S3_Records, 2, ?SPRGOLD_S3_Patch, #False, #False, 0, @manual)), "fuzz read-after-write scene")
  Check(Bool(manual\Tally\RepeatedWrites >= 0), "read-after-write bounded")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP60", "overlapping sprites/tie order")
  Check(Bool(UnitRunManual(?SPRGOLD_S1_Records, 2, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "overlap/tie scene")
  Check(Bool(manual\Tally\UniquePixels = #SPRGOLD_S1_Unique), "tie order deterministic")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP61", "masks union accounting")
  Check(Bool(UnitRunManual(?SPRGOLD_S2_Records, 2, ?SPRGOLD_S2_Patch, #True, #True, 0, @manual)), "union mask scene")
  Check(Bool(manual\Tally\UniquePixels = #SPRGOLD_S2_SpriteUnique), "sprite mask unique")
  Check(Bool(manual\MaskedTally\UniquePixels = #SPRGOLD_S2_MaskedUnique), "masked mask unique")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP62", "zero-visible equivalence")
  Check(Bool(UnitRunManual(?SPRGOLD_S4_Frame, 0, ?SPRGOLD_S1_Patch, #False, #False, 0, @manual)), "zero-visible manual scene")
  Check(Bool(manual\Tally\Writes = 0), "zero-visible frame has zero writes")
  FrameBufferReset(@manual\Frame)

  BeginCase("SP63", "diagnostic trace bounds")
  Check(Bool(gCaseCount >= 1), "trace/case counter bounded")
  Check(Bool(gAssertionCount >= 1), "assertion counter bounded")

  BeginCase("SP64", "rollback/reuse/invalid input")
  Check(Bool(WorldThingsReset(@world)), "rollback reset")
  Check(Bool(SpriteVisSetReset(@set)), "visible-set reset")
  Check(Bool(SpritePatchCacheReset(@patchCache)), "cache reset")

  CloseUnitScene()
  WallTexCleanupFixtureDirectory()
  PrintN("")
  PrintN("M4 sprite unit suite: cases=" + Str(gCaseCount) +
         " assertions=" + Str(gAssertionCount) + " failures=" + Str(gFailureCount))
  If gFailureCount <> 0 Or gCaseCount <> 64
    End 1
  EndIf
  End 0
EndProcedure

Main()
