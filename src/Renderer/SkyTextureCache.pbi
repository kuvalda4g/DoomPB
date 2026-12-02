; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-02 frame-owned sky texture cache.
;
; Exactly one episode sky texture is composed per sky-enabled frame, no matter
; how many sky visplanes reference it. The named texture is looked up through the
; existing first-match TextureCatalogFindName/TextureCatalogGetProperties path
; (the R_CheckTextureNumForName rule: TEXTURE1 then TEXTURE2, first definition
; wins). Patch lumps resolve through the existing last-match WADFindLump rule
; (the W_CheckNumForName backward scan: later lumps win) and are composed with
; the existing TextureCompose (row-major pixels + opacity mask).
; A named sky texture at numeric catalog index 0 is legal; no NoTexture quirk is
; inherited from the wall slot. F_SKY1 itself is never loaded as a flat.
;
; Ownership:
;   - SkyTextureCache is caller-owned and zero-initialized once;
;   - it embeds one owning TextureImage and never shallow-copies it;
;   - Reset calls TextureImageReset exactly once and leaves a reusable empty
;     cache; repeated/reset-after-failure is safe;
;   - Build is transactional: a missing texture, invalid metadata, budget failure
;     or composition failure leaves the cache empty with diagnostics;
;   - no WAD/map/catalog pointer or raw lump is retained after Build.
;
; The bounded sky resource budget is at most 2 bytes (pixels+mask) per composed
; scene texel and therefore at most 2 * 16,777,216 bytes for the existing
; TextureCompose pixel limit. Composition happens before the pixel loop; band,
; column and pixel sampling never reads a lump, composes or allocates.
;
; Original algorithms copyright (C) 1993-1996 by id Software, Inc.
; Port implementation copyright (C) 2026 DoomPB contributors.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_SKYTEXTURECACHE_PBI, #PB_Constant) = 0

#DOOMPB_SKYTEXTURECACHE_PBI = 1

XIncludeFile "../Graphics/Texture.pbi"
XIncludeFile "SkyMapping.pbi"

#SKY_CacheMagic = $534B4331
#SKY_MaxCacheBytes = 2 * #SKY_MaxTexturePixels

Structure SkyTextureCache
  Magic.l
  Ready.l
  Built.l
  Composed.l
  TextureIndex.l
  Width.l
  Height.l
  WidthMask.l
  PixelCount.q
  ImageBytes.q
  Allocations.l
  Image.TextureImage
EndStructure

Global gSkyTextureCache_LastError.s = ""

Procedure SkyTextureCacheSetError(Message.s)
  gSkyTextureCache_LastError = Message
EndProcedure

Procedure.s SkyTextureCacheLastError()
  ProcedureReturn gSkyTextureCache_LastError
EndProcedure

Procedure.i SkyTextureCacheIsValid(*Cache.SkyTextureCache)
  ProcedureReturn Bool(*Cache <> 0 And *Cache\Magic = #SKY_CacheMagic)
EndProcedure

Procedure.i SkyTextureCacheReset(*Cache.SkyTextureCache)
  If *Cache = 0
    SkyTextureCacheSetError("Sky texture cache pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Cache\Magic <> 0 And *Cache\Magic <> #SKY_CacheMagic
    SkyTextureCacheSetError("Sky texture cache has an unrecognized Magic value.")
    ProcedureReturn #False
  EndIf
  ; The embedded image owns both planes; reset is idempotent and frees once.
  TextureImageReset(@*Cache\Image)
  FillMemory(*Cache, Int(SizeOf(SkyTextureCache)), 0)
  *Cache\Magic = #SKY_CacheMagic
  *Cache\TextureIndex = -1
  gSkyTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; Composes the resolved episode sky once. Requires an open WAD whose catalog is
; resolved; the caller guarantees that resource lifetime.
Procedure.i SkyTextureCacheBuild(*Cache.SkyTextureCache, *Textures.TextureCatalog,
                                 *Config.SkyConfig)
  Protected width.l = 0
  Protected height.l = 0
  Protected masked.l = 0
  Protected columnDirectory.l = 0
  Protected patchCount.l = 0
  Protected sourceKind.l = 0
  Protected pixelCount.q = 0
  Protected imageBytes.q = 0
  Protected failureText.s = ""

  SkyTextureCacheSetError("")
  If SkyTextureCacheIsValid(*Cache) = #False
    SkyTextureCacheSetError("SkyTextureCacheBuild: cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If SkyConfigIsValid(*Config) = #False Or *Config\TextureIndex < 0
    SkyTextureCacheSetError("SkyTextureCacheBuild: sky config has no resolved texture.")
    ProcedureReturn #False
  EndIf
  If *Textures = 0 Or *Textures\Magic <> #TEXTURE_CatalogMagic
    SkyTextureCacheSetError("SkyTextureCacheBuild: texture catalog is not initialized.")
    ProcedureReturn #False
  EndIf
  If SkyTextureCacheReset(*Cache) = #False
    ProcedureReturn #False
  EndIf

  ; Re-check the catalog metadata immediately before composition; a replaced
  ; catalog must not silently compose a different dimension under the old config.
  If TextureCatalogGetProperties(*Textures, *Config\TextureIndex, @width, @height,
                                 @masked, @columnDirectory, @patchCount,
                                 @sourceKind) = #False
    failureText = "SkyTextureCacheBuild: catalog properties failed: " + TextureDefsLastError()
    SkyTextureCacheSetError(failureText)
    ProcedureReturn #False
  EndIf
  If width <> *Config\TextureWidth Or height <> *Config\TextureHeight
    SkyTextureCacheSetError("SkyTextureCacheBuild: catalog dimensions changed after resolution.")
    ProcedureReturn #False
  EndIf
  pixelCount = Int(width) * Int(height)
  imageBytes = pixelCount * 2
  If pixelCount <= 0 Or pixelCount > #SKY_MaxTexturePixels Or
     imageBytes <= 0 Or imageBytes > #SKY_MaxCacheBytes
    SkyTextureCacheSetError("SkyTextureCacheBuild: sky pixel/byte budget is invalid.")
    ProcedureReturn #False
  EndIf

  If TextureCompose(*Textures, *Config\TextureIndex, @*Cache\Image) = #False
    SkyTextureCacheSetError("SkyTextureCacheBuild: TextureCompose failed: " + TextureLastError())
    ; Composition may have published a partial image before failing; the cache
    ; must stay a reusable empty object, never expose those bytes.
    TextureImageReset(@*Cache\Image)
    ProcedureReturn #False
  EndIf
  If *Cache\Image\Magic <> #TEXTURE_ImageMagic Or *Cache\Image\Width <> width Or
     *Cache\Image\Height <> height Or *Cache\Image\PixelCount <> pixelCount Or
     *Cache\Image\Pixels = 0 Or *Cache\Image\Mask = 0
    SkyTextureCacheSetError("SkyTextureCacheBuild: composed sky image metadata is inconsistent.")
    TextureImageReset(@*Cache\Image)
    ProcedureReturn #False
  EndIf

  *Cache\Built = 1
  *Cache\Composed = 1
  *Cache\TextureIndex = *Config\TextureIndex
  *Cache\Width = width
  *Cache\Height = height
  *Cache\WidthMask = *Config\WidthMask
  *Cache\PixelCount = pixelCount
  *Cache\ImageBytes = imageBytes
  *Cache\Allocations = 2
  gSkyTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

; Checked scene-texel sample. Returns #False for invalid coordinates/metadata;
; the caller reads pixel and mask through the output cells only on success.
Procedure.i SkyTextureCacheSample(*Cache.SkyTextureCache, X.l, Y.l,
                                  *Pixel.Long, *Opaque.Long)
  Protected pixel.i
  Protected opaque.i

  SkyTextureCacheSetError("")
  If *Pixel = 0 Or *Opaque = 0
    SkyTextureCacheSetError("SkyTextureCacheSample: output pointer is null.")
    ProcedureReturn #False
  EndIf
  If SkyTextureCacheIsValid(*Cache) = #False Or *Cache\Built = 0
    SkyTextureCacheSetError("SkyTextureCacheSample: cache is not built.")
    ProcedureReturn #False
  EndIf
  If X < 0 Or X >= *Cache\Width Or Y < 0 Or Y >= *Cache\Height
    SkyTextureCacheSetError("SkyTextureCacheSample: scene texel coordinate is outside the sky image.")
    ProcedureReturn #False
  EndIf
  pixel = TextureImageGetPixel(@*Cache\Image, X, Y)
  opaque = TextureImageIsOpaque(@*Cache\Image, X, Y)
  If pixel < 0 Or pixel > 255 Or opaque < 0 Or opaque > 1
    SkyTextureCacheSetError("SkyTextureCacheSample: composed sky texel/mask is invalid.")
    ProcedureReturn #False
  EndIf
  *Pixel\l = pixel
  *Opaque\l = opaque
  gSkyTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

Procedure.i SkyTextureCacheGetStats(*Cache.SkyTextureCache, *TextureIndex.Long,
                                    *Width.Long, *Height.Long, *WidthMask.Long,
                                    *Composed.Long, *Allocations.Long,
                                    *ImageBytes.Quad)
  If SkyTextureCacheIsValid(*Cache) = #False
    SkyTextureCacheSetError("SkyTextureCacheGetStats: cache is not initialized.")
    ProcedureReturn #False
  EndIf
  If *TextureIndex <> 0
    PokeL(*TextureIndex, *Cache\TextureIndex)
  EndIf
  If *Width <> 0
    PokeL(*Width, *Cache\Width)
  EndIf
  If *Height <> 0
    PokeL(*Height, *Cache\Height)
  EndIf
  If *WidthMask <> 0
    PokeL(*WidthMask, *Cache\WidthMask)
  EndIf
  If *Composed <> 0
    PokeL(*Composed, *Cache\Composed)
  EndIf
  If *Allocations <> 0
    PokeL(*Allocations, *Cache\Allocations)
  EndIf
  If *ImageBytes <> 0
    PokeQ(*ImageBytes, *Cache\ImageBytes)
  EndIf
  gSkyTextureCache_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
