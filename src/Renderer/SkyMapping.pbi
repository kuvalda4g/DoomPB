; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-02 static sky mapping helpers from Linux Doom 1.10 r_sky.c/r_sky.h,
; r_main.c R_ExecuteSetViewSize/R_InitTextureMapping, r_plane.c R_DrawPlanes
; and r_data.c R_InitTextures/R_GetColumn:
;
;   SKYFLATNAME = "F_SKY1" is a flat identity, not the drawn image;
;   ANGLETOSKYSHIFT = 22;
;   pspriteiscale = FRACUNIT * SCREENWIDTH / viewwidth = 65536 at full detail;
;   dc_iscale = pspriteiscale >> detailshift = 65536;
;   skytexturemid = 100 * FRACUNIT = 6553600;
;   angle = viewangle + xtoviewangle[x]                       [unsigned 32-bit BAM]
;   rawColumn = angle >> ANGLETOSKYSHIFT                      [0..1023]
;   sourceX = rawColumn & texturewidthmask
;   frac = skytexturemid + (yl - centery) * dc_iscale
;   row128 = (frac >> FRACBITS) & 127
;   framebuffer = COLORMAP[0][skytexel]
;
; Episode selection follows g_game.c G_InitNew (Ultimate Doom branch only):
; E1 -> SKY1, E2 -> SKY2, E3 -> SKY3, E4 -> SKY4. The map number inside the
; episode never affects the sky. MAPxx/commercial selection is out of scope and
; is rejected, never silently defaulted to SKY1.
;
; Width mask is the original R_InitTextures `highest power of two not exceeding
; width, minus one` (width 96 -> 63), NOT a modulo. Width/height must be positive
; and within the existing texture dimension budget.
;
; Vertical source policy matches the accepted M3-06 bound: height >= 128 uses the
; exact `&127` row; height < 128 uses `row128 % height`, counted per sample as a
; documented bounded fallback instead of an out-of-column read.
;
; This module performs no WAD I/O, composition, allocation or pixel writes.
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SKYMAPPING_PBI, #PB_Constant) = 0

#DOOMPB_SKYMAPPING_PBI = 1

XIncludeFile "../Core/Fixed.pbi"
XIncludeFile "../Core/Angle.pbi"
XIncludeFile "../Map/MapLoader.pbi"
XIncludeFile "../Graphics/TextureDefs.pbi"
XIncludeFile "WallTextureMapping.pbi"

#SKY_ConfigMagic = $534B5931
#SKY_ANGLETOSKYSHIFT = 22
#SKY_ScrWidth = 320
#SKY_ScrHeight = 200
#SKY_ViewWidth = 320
#SKY_ViewHeight = 200
#SKY_CenterY = 100
#SKY_DetailShift = 0
#SKY_FRACBITS = 16
#SKY_FRACUNIT = 65536
#SKY_PspriteIscale = #SKY_FRACUNIT * #SKY_ScrWidth / #SKY_ViewWidth
#SKY_DcIscale = #SKY_PspriteIscale >> #SKY_DetailShift
#SKY_TextureMid = 100 * #SKY_FRACUNIT
#SKY_RowMask = 127
#SKY_ExactSourceRows = 128
#SKY_RawColumnCount = 1024
#SKY_MaxTextureDimension = 4096
#SKY_MaxTexturePixels = 16777216

Structure SkyConfig
  Magic.l
  Ready.l
  Episode.l
  MapNumber.l
  TextureIndex.l
  TextureWidth.l
  TextureHeight.l
  WidthMask.l
  Name.s
EndStructure

Global gSkyMapping_LastError.s = ""

Procedure SkyMappingSetError(Message.s)
  gSkyMapping_LastError = Message
EndProcedure

Procedure.s SkyMappingLastError()
  ProcedureReturn gSkyMapping_LastError
EndProcedure

Procedure.i SkyConfigIsValid(*Config.SkyConfig)
  ProcedureReturn Bool(*Config <> 0 And *Config\Magic = #SKY_ConfigMagic And
                        *Config\Ready <> 0)
EndProcedure

Procedure.i SkyConfigReset(*Config.SkyConfig)
  If *Config = 0
    SkyMappingSetError("Sky config pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Config\Magic <> 0 And *Config\Magic <> #SKY_ConfigMagic
    SkyMappingSetError("Sky config has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  FillMemory(*Config, Int(SizeOf(SkyConfig)), 0)
  *Config\Magic = #SKY_ConfigMagic
  *Config\TextureIndex = -1
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

; Strict episode extraction through the existing canonical map-name contract.
; Only E1..E4 ExMy names are accepted; MAPxx and malformed values fail.
Procedure.i SkyEpisodeFromMapName(MapName.s, *Episode.Long, *MapNumber.Long = 0)
  Protected canonical.s
  Protected episodeChar.s
  Protected mapChar.s

  SkyMappingSetError("")
  If *Episode = 0
    SkyMappingSetError("SkyEpisodeFromMapName: output pointer is null.")
    ProcedureReturn #False
  EndIf
  canonical = MapCanonicalName(MapName)
  If canonical = ""
    SkyMappingSetError("Sky episode: map name is not the validated E#M# form: '" + MapName + "'.")
    ProcedureReturn #False
  EndIf
  If Len(canonical) <> 4 Or Left(canonical, 1) <> "E" Or Mid(canonical, 3, 1) <> "M"
    SkyMappingSetError("Sky episode: canonical map name is malformed: '" + canonical + "'.")
    ProcedureReturn #False
  EndIf
  episodeChar = Mid(canonical, 2, 1)
  mapChar = Mid(canonical, 4, 1)
  If episodeChar < "1" Or episodeChar > "4"
    SkyMappingSetError("Sky episode: Ultimate Doom episode must be 1..4, got '" + canonical + "'.")
    ProcedureReturn #False
  EndIf
  If mapChar < "0" Or mapChar > "9"
    SkyMappingSetError("Sky episode: map number must be a digit, got '" + canonical + "'.")
    ProcedureReturn #False
  EndIf
  *Episode\l = Val(episodeChar)
  If *MapNumber <> 0
    *MapNumber\l = Val(mapChar)
  EndIf
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.s SkyTextureNameForEpisode(Episode.l)
  Select Episode
    Case 1
      ProcedureReturn "SKY1"
    Case 2
      ProcedureReturn "SKY2"
    Case 3
      ProcedureReturn "SKY3"
    Case 4
      ProcedureReturn "SKY4"
  EndSelect
  ProcedureReturn ""
EndProcedure

; Resolves only the episode identity; the texture catalogue is deliberately not
; touched so a frame with no visible sky needs no sky resource at all.
Procedure.i SkyConfigFromMapName(MapName.s, *Config.SkyConfig)
  Protected episode.l = 0
  Protected mapNumber.l = 0
  Protected textureName.s

  SkyMappingSetError("")
  If *Config = 0
    SkyMappingSetError("SkyConfigFromMapName: config pointer is null.")
    ProcedureReturn #False
  EndIf
  If SkyConfigReset(*Config) = #False
    ProcedureReturn #False
  EndIf
  If SkyEpisodeFromMapName(MapName, @episode, @mapNumber) = #False
    SkyMappingSetError("Sky identity: " + SkyMappingLastError())
    ProcedureReturn #False
  EndIf
  textureName = SkyTextureNameForEpisode(episode)
  If textureName = ""
    SkyMappingSetError("Sky identity: no texture name for episode " + Str(episode) + ".")
    ProcedureReturn #False
  EndIf
  *Config\Episode = episode
  *Config\MapNumber = mapNumber
  *Config\Name = textureName
  *Config\TextureIndex = -1
  *Config\Ready = 1
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

; Lazily resolves the episode texture against an already decoded catalog. The
; named texture at numeric catalog index 0 is legal: no wall NoTexture quirk is
; inherited here. TextureCompose happens later in SkyTextureCache.pbi.
Procedure.i SkyConfigResolveTexture(*Config.SkyConfig, *Textures.TextureCatalog)
  Protected index.i
  Protected width.l = 0
  Protected height.l = 0
  Protected masked.l = 0
  Protected columnDirectory.l = 0
  Protected patchCount.l = 0
  Protected sourceKind.l = 0
  Protected widthMask.l = 0
  Protected pixelCount.q = 0

  SkyMappingSetError("")
  If SkyConfigIsValid(*Config) = #False
    SkyMappingSetError("SkyConfigResolveTexture: config is not ready.")
    ProcedureReturn #False
  EndIf
  If *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    SkyMappingSetError("SkyConfigResolveTexture: texture catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  index = TextureCatalogFindName(*Textures, *Config\Name)
  If index < 0
    SkyMappingSetError("Sky texture '" + *Config\Name + "' is absent from the resolved texture catalog.")
    ProcedureReturn #False
  EndIf
  If index >= #TEXTURE_MaxCount
    SkyMappingSetError("Sky texture catalog index is outside the valid domain: " + Str(index) + ".")
    ProcedureReturn #False
  EndIf
  If TextureCatalogGetProperties(*Textures, index, @width, @height, @masked,
                                 @columnDirectory, @patchCount, @sourceKind) = #False
    SkyMappingSetError("Sky texture properties failed: " + TextureDefsLastError())
    ProcedureReturn #False
  EndIf
  If width <= 0 Or width > #SKY_MaxTextureDimension Or
     height <= 0 Or height > #SKY_MaxTextureDimension
    SkyMappingSetError("Sky texture '" + *Config\Name + "' has invalid dimensions " +
                       Str(width) + "x" + Str(height) + ".")
    ProcedureReturn #False
  EndIf
  pixelCount = Int(width) * Int(height)
  If pixelCount <= 0 Or pixelCount > #SKY_MaxTexturePixels
    SkyMappingSetError("Sky texture pixel count exceeds the bounded sky budget.")
    ProcedureReturn #False
  EndIf
  If WallTextureWidthMaskChecked(width, @widthMask) = #False
    SkyMappingSetError("Sky texture width mask failed: " + WallTextureMappingLastError())
    ProcedureReturn #False
  EndIf
  *Config\TextureIndex = index
  *Config\TextureWidth = width
  *Config\TextureHeight = height
  *Config\WidthMask = widthMask
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

; ---------------------------------------------------------------------------
; Exact per-column mapping helpers
; ---------------------------------------------------------------------------

; angle = (viewangle + xtoviewangle[x]) mod 2^32; rawColumn = angle >> 22.
; The BAM sum is checked to stay in 0..$FFFFFFFF before the logical shift.
Procedure.i SkyRawColumnChecked(ViewAngleRaw.q, XToViewAngleRaw.q, *RawColumn.Long)
  Protected angle.q

  SkyMappingSetError("")
  If *RawColumn = 0
    SkyMappingSetError("SkyRawColumnChecked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If BamRawInUnsignedDomain(ViewAngleRaw) = 0 Or
     BamRawInUnsignedDomain(XToViewAngleRaw) = 0
    SkyMappingSetError("Sky column: view/inverse angle is outside the raw unsigned BAM domain.")
    ProcedureReturn #False
  EndIf
  angle = BamAdd(ViewAngleRaw, XToViewAngleRaw)
  If angle < 0 Or angle > $FFFFFFFF
    SkyMappingSetError("Sky column: wrapped BAM angle left the unsigned domain.")
    ProcedureReturn #False
  EndIf
  *RawColumn\l = angle >> #SKY_ANGLETOSKYSHIFT
  If *RawColumn\l < 0 Or *RawColumn\l > (#SKY_RawColumnCount - 1)
    SkyMappingSetError("Sky column: raw column is outside 0..1023: " + Str(*RawColumn\l) + ".")
    ProcedureReturn #False
  EndIf
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SkySourceColumnChecked(RawColumn.l, WidthMask.l, *SourceX.Long)
  SkyMappingSetError("")
  If *SourceX = 0
    SkyMappingSetError("SkySourceColumnChecked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If RawColumn < 0 Or RawColumn > (#SKY_RawColumnCount - 1)
    SkyMappingSetError("Sky source column: raw column is outside 0..1023.")
    ProcedureReturn #False
  EndIf
  If WidthMask < 0 Or WidthMask >= #SKY_MaxTextureDimension
    SkyMappingSetError("Sky source column: width mask is invalid: " + Str(WidthMask) + ".")
    ProcedureReturn #False
  EndIf
  *SourceX\l = RawColumn & WidthMask
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

; frac = skytexturemid + (yl - centery) * dc_iscale, computed in .q before the
; exact source row extraction. Canonical rows are 0..199.
Procedure.i SkyVerticalFracChecked(Y.l, *Frac.Quad)
  Protected fracMin.q = #FIXED_MIN
  Protected fracMax.q = #FIXED_MAX
  Protected value.q

  SkyMappingSetError("")
  If *Frac = 0
    SkyMappingSetError("SkyVerticalFracChecked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Y < 0 Or Y > #SKY_ViewHeight - 1
    SkyMappingSetError("Sky vertical frac: row is outside 0..199: " + Str(Y) + ".")
    ProcedureReturn #False
  EndIf
  value = Int(#SKY_TextureMid) + Int(Y - #SKY_CenterY) * Int(#SKY_DcIscale)
  If value < fracMin Or value > fracMax
    SkyMappingSetError("Sky vertical frac left the signed 16.16 domain.")
    ProcedureReturn #False
  EndIf
  PokeQ(*Frac, value)
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SkySourceRow128Checked(Frac.q, *Row128.Long)
  Protected fracMin.q = #FIXED_MIN
  Protected fracMax.q = #FIXED_MAX

  SkyMappingSetError("")
  If *Row128 = 0
    SkyMappingSetError("SkySourceRow128Checked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Frac < fracMin Or Frac > fracMax
    SkyMappingSetError("Sky source row: frac is outside the signed 16.16 domain.")
    ProcedureReturn #False
  EndIf
  *Row128\l = (Frac >> #SKY_FRACBITS) & #SKY_RowMask
  If *Row128\l < 0 Or *Row128\l > #SKY_RowMask
    SkyMappingSetError("Sky source row: extracted row is outside 0..127.")
    ProcedureReturn #False
  EndIf
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

; Height >= 128: exact row128 (source hard-coded &127 semantics).
; Height < 128: deterministic modulo-height fallback, counted per sample.
Procedure.i SkySourceRowForHeightChecked(Row128.l, Height.l, *Row.Long, *ShortFallback.Long)
  SkyMappingSetError("")
  If *Row = 0 Or *ShortFallback = 0
    SkyMappingSetError("SkySourceRowForHeightChecked: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If Row128 < 0 Or Row128 > #SKY_RowMask
    SkyMappingSetError("Sky source row for height: row128 is outside 0..127.")
    ProcedureReturn #False
  EndIf
  If Height <= 0 Or Height > #SKY_MaxTextureDimension
    SkyMappingSetError("Sky source row for height: texture height is invalid: " + Str(Height) + ".")
    ProcedureReturn #False
  EndIf
  If Height >= #SKY_ExactSourceRows
    *Row\l = Row128
    *ShortFallback\l = 0
  Else
    *Row\l = Row128 % Height
    *ShortFallback\l = 1
  EndIf
  If *Row\l < 0 Or *Row\l >= Height
    SkyMappingSetError("Sky source row for height: bounded row left 0..height-1.")
    ProcedureReturn #False
  EndIf
  gSkyMapping_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
