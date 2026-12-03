; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-02 sky band drawing from Linux Doom 1.10 r_plane.c R_DrawPlanes and
; r_draw.c R_DrawColumn:
;
;   for each marked sky visplane in creation order:
;     if (pl->minx > pl->maxx) continue;
;     for x = minx..maxx:
;       yl = pl->top[x], yh = pl->bottom[x]
;       if yl == 0xFF continue;                 (empty sentinel; yh ignored)
;       angle = viewangle + xtoviewangle[x]      [unsigned 32-bit BAM]
;       rawColumn = angle >> ANGLETOSKYSHIFT
;       sourceX = rawColumn & texturewidthmask
;       for y = yl..yh inclusive:
;         frac = skytexturemid + (y - centery) * dc_iscale
;         row128 = (frac >> FRACBITS) & 127
;         sourceY = row policy for texture height
;         texel = skyTexture[sourceY*width + sourceX]
;         framebuffer = COLORMAP[0][texel]       (map zero, full bright)
;
; Only already marked sky bands are touched; the module never scans the frame
; for black pixels, sector names or screen halves. Wall and regular-plane
; coverage masks are explicit inputs: a sky write over a nonzero wall or plane
; cell is an overlap failure, and a repeated sky write is reported as an
; overlapping-sky diagnostic rather than silently overwriting. Palette index 0
; and 255 are ordinary opaque colors and are never used as coverage tests.
;
; Uncovered composed texels (mask=0) follow the existing documented M2/M3
; index-0/mask-0 policy and are routed through COLORMAP[0] like every other sky
; texel, with an explicit SkyUncoveredTexels counter.
;
; The module writes only pixels; it allocates nothing and performs no WAD read,
; composition or COLORMAP decode in the column/pixel loops.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SKYDRAW_PBI, #PB_Constant) = 0

#DOOMPB_SKYDRAW_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Graphics/FrameBuffer.pbi"
XIncludeFile "../Graphics/Colormap.pbi"
XIncludeFile "Planes.pbi"
XIncludeFile "SkyMapping.pbi"
XIncludeFile "SkyTextureCache.pbi"

#SKY_DrawTallyMagic = $534B4431
#SKY_DrawContextMagic = $534B4443
#SKY_DrawPixelCount = #SKY_ViewWidth * #SKY_ViewHeight

Structure SkyDrawTally
  Magic.l
  SkyVisplanesScanned.l
  SkyVisplanesNonEmpty.l
  SkyVisplanesEmpty.l
  MarkedBands.l
  MarkedPixels.l
  DrawnBands.l
  DrawnPixels.l
  SampledTexels.l
  ShortHeightFallbacks.l
  UncoveredTexels.l
  OverlapAttempts.l
  OutOfBoundsAttempts.l
EndStructure

Structure SkyDrawContext
  Magic.l
  *Config.SkyConfig
  *Cache.SkyTextureCache
  *Colormap.ColormapSet
  *Target.FrameBuffer
  *WallCoverage.Byte
  *SkyCoverage.Byte
  *PlaneCoverage.Byte
  *Tally.SkyDrawTally
EndStructure

Global gSkyDraw_LastError.s = ""

Procedure SkyDrawSetError(Message.s)
  gSkyDraw_LastError = Message
EndProcedure

Procedure.s SkyDrawLastError()
  ProcedureReturn gSkyDraw_LastError
EndProcedure

Procedure.i SkyDrawTallyReset(*Tally.SkyDrawTally)
  If *Tally = 0
    SkyDrawSetError("Sky draw tally pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Tally\Magic <> 0 And *Tally\Magic <> #SKY_DrawTallyMagic
    SkyDrawSetError("Sky draw tally has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Tally, Int(SizeOf(SkyDrawTally)), 0)
  *Tally\Magic = #SKY_DrawTallyMagic
  gSkyDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SkyDrawContextIsValid(*Context.SkyDrawContext)
  ProcedureReturn Bool(*Context <> 0 And *Context\Magic = #SKY_DrawContextMagic)
EndProcedure

; ---------------------------------------------------------------------------
; Marked-band scan (used before lazy texture resolution)
; ---------------------------------------------------------------------------

; Scans only existing sky records. Returns non-empty/empty sky visplane counts
; and the exact marked band/pixel totals. Malformed drawable rows fail rather
; than being silently clipped. No pixel is written and no resource is loaded.
Procedure.i SkyFrameScanBands(*Frame.PlaneFrame, *Bands.Long, *Pixels.Long,
                              *NonEmpty.Long, *Empty.Long)
  Protected planeIndex.l
  Protected planeCount.l = 0
  Protected height.l = 0
  Protected flatPic.l = 0
  Protected lightLevel.l = 0
  Protected sky.l = 0
  Protected minX.l = 0
  Protected maxX.l = 0
  Protected columnX.l
  Protected topValue.l = 0
  Protected bottomValue.l = 0
  Protected bands.l = 0
  Protected pixels.l = 0
  Protected nonEmpty.l = 0
  Protected empty.l = 0

  SkyDrawSetError("")
  If *Bands = 0 Or *Pixels = 0 Or *NonEmpty = 0 Or *Empty = 0
    SkyDrawSetError("SkyFrameScanBands: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If PlaneFrameIsValid(*Frame) = #False
    SkyDrawSetError("SkyFrameScanBands: plane frame is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Frame\SkyFlatIndex = -1
    SkyDrawSetError("SkyFrameScanBands: frame has no resolved F_SKY1 identity.")
    ProcedureReturn #False
  EndIf
  planeCount = *Frame\LastPlane
  If planeCount < 0 Or planeCount > *Frame\Capacity
    SkyDrawSetError("SkyFrameScanBands: visplane count is outside the frame capacity.")
    ProcedureReturn #False
  EndIf

  For planeIndex = 0 To planeCount - 1
    If PlaneRecordGet(*Frame, planeIndex, @height, @flatPic, @lightLevel,
                      @sky, @minX, @maxX) = #False
      SkyDrawSetError("SkyFrameScanBands: record access failed: " + PlanesLastError())
      ProcedureReturn #False
    EndIf
    If sky = 0
      Continue
    EndIf
    If sky <> 1
      SkyDrawSetError("SkyFrameScanBands: plane " + Str(planeIndex) + " sky flag is invalid.")
      ProcedureReturn #False
    EndIf
    If flatPic <> *Frame\SkyFlatIndex Or height <> 0 Or lightLevel <> 0
      SkyDrawSetError("SkyFrameScanBands: sky plane " + Str(planeIndex) +
                      " key is not the normalized F_SKY1 identity.")
      ProcedureReturn #False
    EndIf
    If minX < 0 Or minX > #SKY_ViewWidth Or maxX < -1 Or maxX > #SKY_ViewWidth - 1
      SkyDrawSetError("SkyFrameScanBands: sky plane " + Str(planeIndex) + " column bounds are invalid.")
      ProcedureReturn #False
    EndIf
    If minX > maxX
      empty + 1
      Continue
    EndIf
    If minX > #SKY_ViewWidth - 1
      SkyDrawSetError("SkyFrameScanBands: nonempty sky plane minx exceeds columns.")
      ProcedureReturn #False
    EndIf
    nonEmpty + 1
    For columnX = minX To maxX
      If PlaneColumnValue(*Frame, planeIndex, columnX, #True, @topValue) = #False Or
         PlaneColumnValue(*Frame, planeIndex, columnX, #False, @bottomValue) = #False
        SkyDrawSetError("SkyFrameScanBands: sky column access failed: " + PlanesLastError())
        ProcedureReturn #False
      EndIf
      If topValue = 255
        ; Source sentinel: bottom is not consulted for an empty column.
        Continue
      EndIf
      If topValue < 0 Or topValue > #SKY_ViewHeight - 1 Or
         bottomValue < 0 Or bottomValue > #SKY_ViewHeight - 1 Or
         topValue > bottomValue
        SkyDrawSetError("SkyFrameScanBands: sky plane " + Str(planeIndex) +
                        " column " + Str(columnX) + " has an invalid marked band.")
        ProcedureReturn #False
      EndIf
      bands + 1
      pixels + (bottomValue - topValue + 1)
    Next
  Next

  *Bands\l = bands
  *Pixels\l = pixels
  *NonEmpty\l = nonEmpty
  *Empty\l = empty
  gSkyDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; One marked sky visplane
; ---------------------------------------------------------------------------

Procedure.i SkyDrawPlane(*Frame.PlaneFrame, PlaneIndex.l, *Context.SkyDrawContext)
  Protected *config.SkyConfig
  Protected *cache.SkyTextureCache
  Protected *colormap.ColormapSet
  Protected *target.FrameBuffer
  Protected *wallCoverage.Byte
  Protected *skyCoverage.Byte
  Protected *planeCoverage.Byte
  Protected *tally.SkyDrawTally
  Protected height.l = 0
  Protected flatPic.l = 0
  Protected lightLevel.l = 0
  Protected sky.l = 0
  Protected minX.l = 0
  Protected maxX.l = 0
  Protected columnX.l
  Protected topValue.l = 0
  Protected bottomValue.l = 0
  Protected rawColumn.l = 0
  Protected sourceX.l = 0
  Protected row128.l = 0
  Protected sourceRow.l = 0
  Protected shortFallback.l = 0
  Protected texel.l = 0
  Protected mapped.l = 0
  Protected opaque.l = 0
  Protected frac.q = 0
  Protected xToView.q = 0
  Protected y.l
  Protected pixelOffset.q = 0
  Protected coverageValue.i
  Protected bandPixels.l = 0
  Protected heightMask.l = 0

  SkyDrawSetError("")
  If *Context = 0 Or SkyDrawContextIsValid(*Context) = #False
    SkyDrawSetError("SkyDrawPlane: draw context is not initialized.")
    ProcedureReturn #False
  EndIf
  *config = *Context\Config
  *cache = *Context\Cache
  *colormap = *Context\Colormap
  *target = *Context\Target
  *wallCoverage = *Context\WallCoverage
  *skyCoverage = *Context\SkyCoverage
  *planeCoverage = *Context\PlaneCoverage
  *tally = *Context\Tally
  If SkyConfigIsValid(*config) = #False Or *config\TextureIndex < 0
    SkyDrawSetError("SkyDrawPlane: sky config has no resolved episode texture.")
    ProcedureReturn #False
  EndIf
  If SkyTextureCacheIsValid(*cache) = #False Or *cache\Built = 0
    SkyDrawSetError("SkyDrawPlane: sky texture cache is not built.")
    ProcedureReturn #False
  EndIf
  If *colormap = 0 Or *colormap\Magic <> #COLORMAP_Magic
    SkyDrawSetError("SkyDrawPlane: COLORMAP is not initialized.")
    ProcedureReturn #False
  EndIf
  If ColormapCount(*colormap) < 32
    SkyDrawSetError("SkyDrawPlane: COLORMAP has fewer than 32 classic tables.")
    ProcedureReturn #False
  EndIf
  If *target = 0 Or *target\Magic <> #FRAMEBUFFER_Magic Or
     *target\Width <> #SKY_ViewWidth Or *target\Height <> #SKY_ViewHeight Or
     *target\PixelCount <> #SKY_DrawPixelCount Or *target\Pixels = 0
    SkyDrawSetError("SkyDrawPlane: target framebuffer is not the canonical 320x200 plane.")
    ProcedureReturn #False
  EndIf
  If *wallCoverage = 0 Or *skyCoverage = 0 Or *planeCoverage = 0
    SkyDrawSetError("SkyDrawPlane: coverage masks are required for the sky pass.")
    ProcedureReturn #False
  EndIf
  If *tally = 0 Or *tally\Magic <> #SKY_DrawTallyMagic
    SkyDrawSetError("SkyDrawPlane: sky draw tally is not initialized.")
    ProcedureReturn #False
  EndIf
  If PlaneFrameIsValid(*Frame) = #False
    SkyDrawSetError("SkyDrawPlane: plane frame is not initialized.")
    ProcedureReturn #False
  EndIf
  If *Frame\SkyFlatIndex = -1
    SkyDrawSetError("SkyDrawPlane: frame has no resolved F_SKY1 identity.")
    ProcedureReturn #False
  EndIf
  If PlaneRecordGet(*Frame, PlaneIndex, @height, @flatPic, @lightLevel, @sky,
                    @minX, @maxX) = #False
    SkyDrawSetError("SkyDrawPlane: record access failed: " + PlanesLastError())
    ProcedureReturn #False
  EndIf
  If sky <> 1
    SkyDrawSetError("SkyDrawPlane: plane is not a marked sky visplane.")
    ProcedureReturn #False
  EndIf
  If flatPic <> *Frame\SkyFlatIndex Or height <> 0 Or lightLevel <> 0
    SkyDrawSetError("SkyDrawPlane: sky key is not the normalized F_SKY1 identity.")
    ProcedureReturn #False
  EndIf
  If minX < 0 Or minX > #SKY_ViewWidth Or maxX < -1 Or maxX > #SKY_ViewWidth - 1
    SkyDrawSetError("SkyDrawPlane: sky plane column bounds are invalid.")
    ProcedureReturn #False
  EndIf
  If minX > maxX
    *tally\SkyVisplanesEmpty + 1
    gSkyDraw_LastError = ""
    ProcedureReturn #True
  EndIf
  If minX > #SKY_ViewWidth - 1
    SkyDrawSetError("SkyDrawPlane: nonempty sky plane minx exceeds columns.")
    ProcedureReturn #False
  EndIf
  If *cache\WidthMask <> *config\WidthMask Or *cache\Height <> *config\TextureHeight
    SkyDrawSetError("SkyDrawPlane: sky cache metadata disagrees with the resolved config.")
    ProcedureReturn #False
  EndIf

  *tally\SkyVisplanesScanned + 1
  *tally\SkyVisplanesNonEmpty + 1
  heightMask = *cache\WidthMask

  For columnX = minX To maxX
    If PlaneColumnValue(*Frame, PlaneIndex, columnX, #True, @topValue) = #False Or
       PlaneColumnValue(*Frame, PlaneIndex, columnX, #False, @bottomValue) = #False
      SkyDrawSetError("SkyDrawPlane: sky column access failed: " + PlanesLastError())
      ProcedureReturn #False
    EndIf
    If topValue = 255
      Continue
    EndIf
    If topValue < 0 Or topValue > #SKY_ViewHeight - 1 Or
       bottomValue < 0 Or bottomValue > #SKY_ViewHeight - 1 Or
       topValue > bottomValue
      SkyDrawSetError("SkyDrawPlane: marked band at column " + Str(columnX) + " is invalid.")
      ProcedureReturn #False
    EndIf
    *tally\MarkedBands + 1
    *tally\MarkedPixels + (bottomValue - topValue + 1)

    xToView = PeekQ(*Frame\XToViewAngle + Int(columnX) * SizeOf(Quad))
    If SkyRawColumnChecked(*Frame\ViewAngle, xToView, @rawColumn) = #False
      SkyDrawSetError("SkyDrawPlane: column mapping failed: " + SkyMappingLastError())
      ProcedureReturn #False
    EndIf
    If SkySourceColumnChecked(rawColumn, heightMask, @sourceX) = #False
      SkyDrawSetError("SkyDrawPlane: source column failed: " + SkyMappingLastError())
      ProcedureReturn #False
    EndIf
    If sourceX < 0 Or sourceX >= *cache\Width
      SkyDrawSetError("SkyDrawPlane: source column is outside the composed sky width.")
      ProcedureReturn #False
    EndIf

    bandPixels = 0
    For y = topValue To bottomValue
      If SkyVerticalFracChecked(y, @frac) = #False
        SkyDrawSetError("SkyDrawPlane: vertical frac failed: " + SkyMappingLastError())
        ProcedureReturn #False
      EndIf
      If SkySourceRow128Checked(frac, @row128) = #False
        SkyDrawSetError("SkyDrawPlane: row128 failed: " + SkyMappingLastError())
        ProcedureReturn #False
      EndIf
      If SkySourceRowForHeightChecked(row128, *cache\Height, @sourceRow, @shortFallback) = #False
        SkyDrawSetError("SkyDrawPlane: source row failed: " + SkyMappingLastError())
        ProcedureReturn #False
      EndIf
      If SkyTextureCacheSample(*cache, sourceX, sourceRow, @texel, @opaque) = #False
        SkyDrawSetError("SkyDrawPlane: sky texel sample failed: " + SkyTextureCacheLastError())
        ProcedureReturn #False
      EndIf
      If shortFallback <> 0
        *tally\ShortHeightFallbacks + 1
      EndIf
      If opaque = 0
        *tally\UncoveredTexels + 1
        ; Index 0/mask 0 is the existing documented uncovered-texel policy.
      EndIf
      mapped = ColormapLookup(*colormap, 0, texel)
      If mapped < 0 Or mapped > 255
        SkyDrawSetError("SkyDrawPlane: COLORMAP map 0 lookup failed for texel " + Str(texel) + ".")
        ProcedureReturn #False
      EndIf
      *tally\SampledTexels + 1

      pixelOffset = Int(y) * Int(#SKY_ViewWidth) + Int(columnX)
      If pixelOffset < 0 Or pixelOffset >= #SKY_DrawPixelCount
        *tally\OutOfBoundsAttempts + 1
        SkyDrawSetError("SkyDrawPlane: framebuffer pixel offset left the frame.")
        ProcedureReturn #False
      EndIf
      coverageValue = PeekA(*wallCoverage + pixelOffset)
      If coverageValue <> 0
        *tally\OverlapAttempts + 1
        SkyDrawSetError("SkyDrawPlane: sky write overlaps a painted wall pixel at x=" +
                        Str(columnX) + ", y=" + Str(y) + ".")
        ProcedureReturn #False
      EndIf
      coverageValue = PeekA(*planeCoverage + pixelOffset)
      If coverageValue <> 0
        *tally\OverlapAttempts + 1
        SkyDrawSetError("SkyDrawPlane: sky write overlaps a regular-plane pixel at x=" +
                        Str(columnX) + ", y=" + Str(y) + ".")
        ProcedureReturn #False
      EndIf
      coverageValue = PeekA(*skyCoverage + pixelOffset)
      If coverageValue <> 0
        *tally\OverlapAttempts + 1
        SkyDrawSetError("SkyDrawPlane: overlapping marked sky records at x=" +
                        Str(columnX) + ", y=" + Str(y) + ".")
        ProcedureReturn #False
      EndIf
      PokeA(*target\Pixels + pixelOffset, mapped)
      PokeA(*skyCoverage + pixelOffset, 1)
      bandPixels + 1
    Next
    *tally\DrawnBands + 1
    *tally\DrawnPixels + bandPixels
  Next

  gSkyDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Layer coverage audit for sky-enabled frames
; ---------------------------------------------------------------------------

; Each mask cell must be 0/1, no pixel may belong to two layers, and the four
; classes (wall, regular plane, sky, uncovered) must sum to exactly 64,000.
Procedure.i SkyDrawAuditMasks(*WallCoverage.Byte, *SkyCoverage.Byte,
                              *PlaneCoverage.Byte, *WallCount.Long,
                              *PlaneCount.Long, *SkyCount.Long,
                              *UncoveredCount.Long, *OverlapCount.Long)
  Protected cellIndex.i
  Protected wallValue.i
  Protected skyValue.i
  Protected planeValue.i
  Protected walls.l = 0
  Protected planes.l = 0
  Protected skies.l = 0
  Protected overlaps.l = 0
  Protected wallPresence.l = 0

  SkyDrawSetError("")
  If *WallCoverage = 0 Or *SkyCoverage = 0 Or *PlaneCoverage = 0 Or
     *WallCount = 0 Or *PlaneCount = 0 Or *SkyCount = 0 Or
     *UncoveredCount = 0 Or *OverlapCount = 0
    SkyDrawSetError("SkyDrawAuditMasks: coverage/counter pointer is null.")
    ProcedureReturn #False
  EndIf
  For cellIndex = 0 To #SKY_DrawPixelCount - 1
    wallValue = PeekA(*WallCoverage + cellIndex)
    skyValue = PeekA(*SkyCoverage + cellIndex)
    planeValue = PeekA(*PlaneCoverage + cellIndex)
    If wallValue <> #WALLCOVER_None And wallValue <> #WALLCOVER_Wall And
       wallValue <> #WALLCOVER_ClosedTop And wallValue <> #WALLCOVER_ClosedBottom
      SkyDrawSetError("SkyDrawAuditMasks: wall coverage byte is not a recognized wall code at cell " + Str(cellIndex) + ".")
      ProcedureReturn #False
    EndIf
    If skyValue <> 0 And skyValue <> 1
      SkyDrawSetError("SkyDrawAuditMasks: sky coverage byte is not 0/1 at cell " + Str(cellIndex) + ".")
      ProcedureReturn #False
    EndIf
    If planeValue <> 0 And planeValue <> 1
      SkyDrawSetError("SkyDrawAuditMasks: plane coverage byte is not 0/1 at cell " + Str(cellIndex) + ".")
      ProcedureReturn #False
    EndIf
    wallPresence = Bool(wallValue <> #WALLCOVER_None)
    If wallPresence + skyValue + planeValue > 1
      overlaps + 1
    EndIf
    If wallPresence <> 0
      walls + 1
    EndIf
    If skyValue <> 0
      skies + 1
    EndIf
    If planeValue <> 0
      planes + 1
    EndIf
  Next
  If overlaps <> 0
    *OverlapCount\l = overlaps
    SkyDrawSetError("SkyDrawAuditMasks: " + Str(overlaps) + " framebuffer pixels belong to multiple layers.")
    ProcedureReturn #False
  EndIf
  *WallCount\l = walls
  *PlaneCount\l = planes
  *SkyCount\l = skies
  *UncoveredCount\l = Int(#SKY_DrawPixelCount) - walls - planes - skies
  *OverlapCount\l = 0
  gSkyDraw_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
