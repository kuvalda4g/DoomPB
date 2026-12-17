; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Console entry point. M1-01/M1-02 provide WAD access, M1-03 provides PLAYPAL
; and patch decoders, and M1-04 adds an indexed framebuffer plus a windowed
; TITLEPIC presentation mode. Gameplay remains out of scope.
; -----------------------------------------------------------------------------

EnableExplicit

XIncludeFile "Core/Endian.pbi"
XIncludeFile "Core/Fixed.pbi"
XIncludeFile "Core/Angle.pbi"
XIncludeFile "Core/TrigTables.pbi"
XIncludeFile "Core/RunTicsParse.pbi"
XIncludeFile "Core/TickScheduler.pbi"
XIncludeFile "Platform/Timer.pbi"
XIncludeFile "Game/GameClock.pbi"
XIncludeFile "Game/GameLoop.pbi"
XIncludeFile "Platform/TicWindow.pbi"
XIncludeFile "Renderer/Geometry.pbi"
XIncludeFile "Renderer/Camera.pbi"
XIncludeFile "Renderer/BSP.pbi"
XIncludeFile "Renderer/Projection.pbi"
XIncludeFile "Renderer/ClipSegs.pbi"
XIncludeFile "Renderer/WallVisibility.pbi"
XIncludeFile "Renderer/WallView.pbi"
XIncludeFile "Renderer/WallProject.pbi"
XIncludeFile "Renderer/WallDraw.pbi"
XIncludeFile "Renderer/RenderMain.pbi"
XIncludeFile "Renderer/WallTextureMapping.pbi"
XIncludeFile "Renderer/WallTextureCache.pbi"
XIncludeFile "Renderer/WallLighting.pbi"
XIncludeFile "Renderer/TexturedWallDraw.pbi"
XIncludeFile "Renderer/TexturedRenderMain.pbi"
XIncludeFile "Renderer/PlaneRenderMain.pbi"
XIncludeFile "WAD/WAD.pbi"
XIncludeFile "Graphics/Palette.pbi"
XIncludeFile "Graphics/Patch.pbi"
XIncludeFile "Graphics/FrameBuffer.pbi"
XIncludeFile "Graphics/Video.pbi"
XIncludeFile "Platform/FrameOutput.pbi"
XIncludeFile "Map/MapLoader.pbi"

#DoomPB_Name    = "DoomPB"
#DoomPB_Version = "0.4.0"

; Exit-code convention shared with scripts/test.ps1 and scripts/test.sh.
#DoomPB_ExitOk      = 0
#DoomPB_ExitFailure = 1
#DoomPB_ExitUsage   = 2



Procedure PrintVersion()
  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
EndProcedure

; Public Ultimate Doom weapon names. -1 = unknown, -2 = Doom II only.
Procedure.i WeaponIdFromName(Name.s)
  Select LCase(Name)
    Case "fist"
      ProcedureReturn 0
    Case "pistol"
      ProcedureReturn 1
    Case "shotgun"
      ProcedureReturn 2
    Case "chaingun"
      ProcedureReturn 3
    Case "rocket", "missile"
      ProcedureReturn 4
    Case "plasma"
      ProcedureReturn 5
    Case "bfg"
      ProcedureReturn 6
    Case "chainsaw"
      ProcedureReturn 7
    Case "supershotgun", "ssg"
      ProcedureReturn -2
    Default
      ProcedureReturn -1
  EndSelect
EndProcedure

; Strict decimal nonnegative tic argument: no sign, no hex, no fraction, no
; whitespace, no empty string and no value above 2147483647. Accumulation uses
; 64-bit arithmetic so an oversized string cannot wrap into a valid value.
Procedure.i ParseLevelTime(Text.s, *Out.Long)
  Protected i.i
  Protected digit.i
  Protected value.q = 0

  If *Out = 0
    ProcedureReturn #False
  EndIf
  If Text = ""
    ProcedureReturn #False
  EndIf
  For i = 1 To Len(Text)
    digit = Asc(Mid(Text, i, 1))
    If digit < 48 Or digit > 57
      ProcedureReturn #False
    EndIf
    value = value * 10 + (digit - 48)
    If value > 2147483647
      ProcedureReturn #False
    EndIf
  Next
  *Out\l = Int(value)
  ProcedureReturn #True
EndProcedure

Procedure PrintHelp()
  PrintN(#DoomPB_Name + " " + #DoomPB_Version + " - native PureBasic source port of Doom")
  PrintN("")
  PrintN("Usage:")
  PrintN("  " + #DoomPB_Name + " [option]")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --dump-info")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --lump-info <name>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-title")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --map-info <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-walls <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-textured-walls <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-planes <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-sky <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-masked <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-sprites <ExMy>")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-weapon <ExMy> [--weapon <name>] [--weapon-flash]")
  PrintN("  " + #DoomPB_Name + " --iwad <path> --show-planes E1M1 [--leveltime <ticks>]")
  PrintN("  " + #DoomPB_Name + " --run-tics <count> [--tic-window]")
  PrintN("")
  PrintN("Options:")
  PrintN("  -h, --help       Show this help and exit")
  PrintN("  -v, --version    Show version information and exit")
  PrintN("      --iwad <path>  WAD file to inspect")
  PrintN("      --dump-info    Print WAD header and directory metadata (requires --iwad)")
  PrintN("      --lump-info <name>")
  PrintN("                     Print one lump's index, offset and size (requires --iwad)")
  PrintN("      --show-title   Open a window with TITLEPIC at 3x nearest-neighbour")
  PrintN("                     (requires --iwad; close the window to exit)")
  PrintN("      --map-info <ExMy>")
  PrintN("                     Load and validate a vanilla Doom map (requires --iwad)")
  PrintN("      --show-walls <ExMy>")
  PrintN("                     Render a real M3-05 wall-only 320x200 debug-color frame")
  PrintN("                     from the player-one start at 3x (requires --iwad)")
  PrintN("      --show-textured-walls <ExMy>")
  PrintN("                     Render a real M3-06 textured/COLORMAP-lit wall-only")
  PrintN("                     320x200 frame from the player-one start at 3x")
  PrintN("                     (requires --iwad)")
  PrintN("      --show-planes <ExMy>")
  PrintN("                     Render the M4-01 wall + floor/ceiling flat frame in the")
  PrintN("                     same M3 online traversal order; F_SKY1 pixels are")
  PrintN("                     deferred/background and counted (requires --iwad)")
  PrintN("      --show-sky <ExMy>")
  PrintN("                     Render the M4-02 combined walls + flats + episode sky")
  PrintN("                     frame; only marked F_SKY1 bands receive SKY1-SKY4")
  PrintN("                     (requires --iwad)")
  PrintN("      --show-masked <ExMy>")
  PrintN("                     Render the M4-03 combined walls + flats + sky frame with")
  PrintN("                     deferred back-to-front masked middle textures (requires")
  PrintN("                     --iwad)")
  PrintN("      --show-sprites <ExMy>")
  PrintN("                     Render the M4-04 static single-player Ultra-Violence")
  PrintN("                     sprite overlay with masked interleaving (requires --iwad)")
  PrintN("      --show-weapon <ExMy>")
  PrintN("                     Render the M4-05 static first-person weapon PSprites over")
  PrintN("                     the world sprite/masked frame (requires --iwad)")
  PrintN("      --weapon <name>")
  PrintN("                     Ready weapon: fist, pistol, shotgun, chaingun, rocket/missile,")
  PrintN("                     plasma, bfg or chainsaw; default pistol")
  PrintN("      --weapon-flash")
  PrintN("                     Static diagnostic muzzle-flash overlay using the first")
  PrintN("                     flashstate and the ready weapon (not a firing tic)")
  PrintN("      --leveltime <ticks>")
  PrintN("                     Opt-in M4-06 static picture animation update time, an")
  PrintN("                     explicit nonnegative Doom tic value 0..2147483647")
  PrintN("                     (not a live timer); valid with the six textured previews")
  PrintN("      --frame-out <path>")
  PrintN("                     M4-07 headless output for the seven map renderer modes:")
  PrintN("                     write exactly 64,000 raw row-major palette index bytes")
  PrintN("                     (no header/palette/RGB) to a new file and exit without")
  PrintN("                     opening a window; never overwrites an existing path")
  PrintN("      --run-tics <count>")
  PrintN("                     M5-01 standalone clock-only diagnostic: run a real")
  PrintN("                     monotonic 35 Hz outer-tic loop for exactly 1..3500 outer")
  PrintN("                     tics (strict unsigned decimal), then print a summary")
  PrintN("                     and exit; requires no IWAD and opens no window by default")
  PrintN("      --tic-window")
  PrintN("                     Optional modifier for --run-tics: open the native 480x240")
  PrintN("                     diagnostic text window with Pause/Resume/Close controls")
  PrintN("                     (diagnostic UI only; not a map or gameplay window)")
  PrintN("")
  PrintN("Without options " + #DoomPB_Name + " prints its bootstrap status and exits.")
  PrintN("WAD metadata, named lookup, TITLEPIC presentation, M3-05 wall-only")
  PrintN("debug colors, M3-06 textured/COLORMAP-lit wall columns, the M4-01")
  PrintN("wall + floor/ceiling flat preview and the M4-02 episode sky preview")
  PrintN("are available.")
  PrintN("The M4-01 preview draws regular flats after walls; F_SKY1 stays")
  PrintN("deferred/background and counted. M4-02 draws the episode sky only in")
  PrintN("marked F_SKY1 bands. M4-03 adds the deferred back-to-front masked")
  PrintN("middle-texture overlay. M4-04 adds an opt-in static world-sprite")
  PrintN("overlay. M4-05 adds a static ready-state first-person weapon PSprites")
  PrintN("overlay and a diagnostic first-flash preview. M4-06 adds opt-in static")
  PrintN("texture/flat picture translation at an explicit leveltime. Animation, AI,")
  PrintN("weapon firing, ammo, inventory, switching, HUD and gameplay remain unimplemented.")
  PrintN("Payload bytes are exposed only through the WAD API, not through this CLI.")
  PrintN("M5-01 adds the standalone --run-tics clock-only diagnostic and reusable")
  PrintN("35 Hz scheduler; gameplay, input, movement, thinkers, HUD and audio remain")
  PrintN("unimplemented.")
  PrintN("No game data is read unless --iwad is supplied.")
EndProcedure

Procedure PrintBootstrapStatus()
  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
  PrintN("Status: bootstrap build. WAD parsing, lump lookup, PLAYPAL/patch")
  PrintN("decoding, a windowed TITLEPIC mode, an M3-05 wall-only debug-color frame,")
  PrintN("an M3-06 textured/COLORMAP-lit wall-only frame mode and an M4-01")
  PrintN("wall + floor/ceiling flat mode are available.")
  PrintN("Gameplay is not implemented yet.")
  PrintN("Use '--iwad <path> --dump-info', '--lump-info <name>', '--show-title',")
  PrintN("'--map-info <ExMy>', '--show-walls <ExMy>', '--show-textured-walls <ExMy>',")
  PrintN("'--show-planes <ExMy>', '--show-sky <ExMy>', '--show-masked <ExMy>',")
  PrintN("'--show-sprites <ExMy>' or '--show-weapon <ExMy>'.")
  PrintN("Use '--run-tics <count> [--tic-window]' for the M5-01 clock-only diagnostic.")
  PrintN("A legally obtained DOOM.WAD is required for game data, never for this build itself.")
EndProcedure

Procedure PrintUsageError(Message.s)
  PrintN(#DoomPB_Name + ": " + Message)
  PrintN("Try '" + #DoomPB_Name + " --help' for usage.")
EndProcedure

; Prints metadata only: never lump bytes or copyrighted payload data.
Procedure.i DumpWadInfo(Path.s)
  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
  PrintN("WAD file: " + WADGetPath())
  PrintN("Type: " + WADGetKindName())
  PrintN("File size: " + Str(WADGetFileSize()))
  PrintN("Lumps: " + Str(WADGetLumpCount()))
  PrintN("Directory offset: " + Str(WADGetDirectoryOffset()))
  PrintN("Directory status: OK")

  WADClose()
  ProcedureReturn #DoomPB_ExitOk
EndProcedure

; Prints lookup metadata only: never lump bytes or copyrighted payload data.
Procedure.i PrintLumpInfo(Path.s, Name.s)
  Protected lumpIndex.i

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  lumpIndex = WADFindLump(Name)
  If lumpIndex < 0
    PrintN(#DoomPB_Name + ": " + WADLastError())
    WADClose()
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
  PrintN("WAD file: " + WADGetPath())
  PrintN("Lump: " + WADLumpDisplayName(lumpIndex))
  PrintN("Index: " + Str(lumpIndex))
  PrintN("Offset: " + Str(WADLumpPosition(lumpIndex)))
  PrintN("Size: " + Str(WADLumpSize(lumpIndex)))

  WADClose()
  ProcedureReturn #DoomPB_ExitOk
EndProcedure

; Loads PLAYPAL and TITLEPIC, decodes them, composites into the indexed
; framebuffer and presents a 3x nearest-neighbour window. Prints metadata only;
; no payload bytes are emitted.
Procedure.i ShowTitle(Path.s)
  Protected palIndex.i
  Protected titleIndex.i
  Protected palSize.q
  Protected titleSize.q
  Protected palBytes.i = 0
  Protected titleBytes.i = 0
  Protected pal.PaletteSet
  Protected pic.PatchImage
  Protected fb.FrameBuffer
  Protected exitCode.i = #DoomPB_ExitFailure
  Protected errorText.s = ""

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  palIndex = WADFindLump("PLAYPAL")
  titleIndex = WADFindLump("TITLEPIC")

  If palIndex < 0
    errorText = "PLAYPAL not found: " + WADLastError()
  ElseIf titleIndex < 0
    errorText = "TITLEPIC not found: " + WADLastError()
  Else
    palSize = WADLumpSize(palIndex)
    titleSize = WADLumpSize(titleIndex)
    If palSize <= 0
      errorText = "PLAYPAL is empty."
    ElseIf titleSize <= 0
      errorText = "TITLEPIC is empty."
    Else
      palBytes = AllocateMemory(palSize)
      titleBytes = AllocateMemory(titleSize)
      If palBytes = 0 Or titleBytes = 0
        errorText = "Out of memory while reading TITLEPIC resources."
      ElseIf WADReadLump(palIndex, palBytes, palSize) = #False
        errorText = "Cannot read PLAYPAL: " + WADLastError()
      ElseIf WADReadLump(titleIndex, titleBytes, titleSize) = #False
        errorText = "Cannot read TITLEPIC: " + WADLastError()
      Else
        WADClose()

        If PaletteDecode(palBytes, palSize, @pal) = #False
          errorText = "Cannot decode PLAYPAL: " + PaletteLastError()
        ElseIf PatchDecode(titleBytes, titleSize, @pic) = #False
          errorText = "Cannot decode TITLEPIC: " + PatchLastError()
        Else
          FreeMemory(palBytes)
          palBytes = 0
          FreeMemory(titleBytes)
          titleBytes = 0

          If FrameBufferCreate(@fb, pic\Width, pic\Height) = #False
            errorText = "Cannot create framebuffer: " + FrameBufferLastError()
          ElseIf FrameBufferClear(@fb, 0) = #False
            errorText = "Cannot clear framebuffer: " + FrameBufferLastError()
          ElseIf FrameBufferBlitPatch(@fb, @pic, 0, 0) = #False
            errorText = "Cannot blit TITLEPIC: " + FrameBufferLastError()
          Else
            PrintN(#DoomPB_Name + " " + #DoomPB_Version)
            PrintN("TITLEPIC: " + Str(pic\Width) + "x" + Str(pic\Height) + " -> " + Str(pic\Width * 3) + "x" + Str(pic\Height * 3) + " (3x nearest-neighbour).")
            PrintN("Close the window to exit.")
            If VideoShowFramebuffer(@fb, @pal, 3) = #False
              errorText = "Cannot show TITLEPIC: " + VideoLastError()
            Else
              exitCode = #DoomPB_ExitOk
            EndIf
          EndIf
        EndIf
      EndIf
    EndIf
  EndIf

  If errorText <> ""
    PrintN(#DoomPB_Name + ": " + errorText)
  EndIf

  If palBytes <> 0
    FreeMemory(palBytes)
  EndIf
  If titleBytes <> 0
    FreeMemory(titleBytes)
  EndIf
  FrameBufferReset(@fb)
  PatchReset(@pic)
  PaletteReset(@pal)
  WADClose()
  ProcedureReturn exitCode
EndProcedure

; Loads and validates a map; prints metadata and link counts only.
Procedure.i PrintMapInfo(Path.s, MapName.s)
  Protected level.MapLevel
  Protected canonical.s = MapCanonicalName(MapName)

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  If MapLevelLoad(MapName, @level) = #False
    PrintN(#DoomPB_Name + ": " + MapLevelLastError())
    MapLevelReset(@level)
    WADClose()
    ProcedureReturn #DoomPB_ExitFailure
  EndIf

  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
  PrintN("WAD file: " + WADGetPath())
  PrintN("Map: " + canonical)
  PrintN("Marker index: " + Str(level\MarkerIndex))
  PrintN("THINGS: " + Str(level\Things\Count))
  PrintN("LINEDEFS: " + Str(level\Linedefs\Count))
  PrintN("SIDEDEFS: " + Str(level\Sidedefs\Count))
  PrintN("VERTEXES: " + Str(level\Vertexes\Count))
  PrintN("SEGS: " + Str(level\Segs\Count))
  PrintN("SSECTORS: " + Str(level\Subsectors\Count))
  PrintN("NODES: " + Str(level\Nodes\Count))
  PrintN("SECTORS: " + Str(level\Sectors\Count))
  PrintN("REJECT: " + Str(level\Reject\Size) + " bytes, required " + Str(level\RejectRequired))
  PrintN("BLOCKMAP: " + Str(level\Blockmap\Width) + "x" + Str(level\Blockmap\Height) + ", cells " + Str(level\BlockmapCells))
  If level\BspRootIsSubsector
    PrintN("BSP root: subsector " + Str(level\BspRootIndex))
  Else
    PrintN("BSP root: node " + Str(level\BspRootIndex))
  EndIf
  PrintN("BSP reachable nodes: " + Str(level\ReachableNodes) + ", unreachable: " + Str(level\UnreachableNodes))
  PrintN("BSP reachable subsectors: " + Str(level\ReachableSubsectors) + ", unreachable: " + Str(level\UnreachableSubsectors))
  PrintN("Validation: OK")

  MapLevelReset(@level)
  WADClose()
  ProcedureReturn #DoomPB_ExitOk
EndProcedure

; Reads one named lump into owned memory from the currently open WAD. Returns a
; null pointer with *OutSize=0 for missing/empty/read failure; never emits bytes.
Procedure.i ShowWallsReadLumpBuffer(Name.s, *OutSize.Quad)
  Protected lumpIndex.i
  Protected lumpSize.q
  Protected memory.i

  *OutSize\q = 0
  lumpIndex = WADFindLump(Name)
  If lumpIndex < 0
    ProcedureReturn 0
  EndIf
  lumpSize = WADLumpSize(lumpIndex)
  If lumpSize <= 0
    ProcedureReturn 0
  EndIf
  memory = AllocateMemory(lumpSize)
  If memory = 0
    ProcedureReturn 0
  EndIf
  If WADReadLump(lumpIndex, memory, lumpSize) = #False
    FreeMemory(memory)
    ProcedureReturn 0
  EndIf
  *OutSize\q = lumpSize
  ProcedureReturn memory
EndProcedure

; Opt-in M3-05 wall-only preview: loads PLAYPAL/PNAMES/TEXTURE1/TEXTURE2,
; builds the F_START/F_END flat catalog, validates one map plus its resources,
; derives the static player-one view (X/Y/heading/viewz), builds the unchanged
; M3-04 ordered visibility spans, renders a real 320x200 debug-color frame
; transactionally and presents it at 3x. Prints metadata/hashes only, never WAD
; bytes, texture/flat pixels, coordinates or screenshots. No fallback camera.
Procedure.i ShowWalls(Path.s, MapName.s, FrameOutPath.s = "")
  Protected canonical.s = MapCanonicalName(MapName)
  Protected wadOpened.i = #False
  Protected palIndex.i
  Protected palSize.q
  Protected pnamesSize.q
  Protected texture1Size.q
  Protected texture2Size.q = 0
  Protected *palBytes.Byte = 0
  Protected *pnamesBytes.Byte = 0
  Protected *texture1Bytes.Byte = 0
  Protected *texture2Bytes.Byte = 0
  Protected hasTexture2.i = #False
  Protected palette.PaletteSet
  Protected pnames.PNamesTable
  Protected textures.TextureCatalog
  Protected flats.FlatCatalog
  Protected level.MapLevel
  Protected projection.Projection
  Protected view.WallView
  Protected visibility.WallVisibilityResult
  Protected target.FrameBuffer
  Protected renderResult.WallRenderResult
  Protected thingIndex.l = 0
  Protected subsectorIndex.l = 0
  Protected sectorIndex.l = 0
  Protected spanCount.l = 0
  Protected segmentCount.l = 0
  Protected processedColumns.l = 0
  Protected drawnPixels.l = 0
  Protected middlePixels.l = 0
  Protected upperPixels.l = 0
  Protected lowerPixels.l = 0
  Protected drawRanges.l = 0
  Protected emptyColumns.l = 0
  Protected clippedColumns.l = 0
  Protected hash.q = 0
  Protected flatCount.l = 0
  Protected textureCount.l = 0
  Protected pnamesCount.l = 0
  Protected paletteCount.l = 0
  Protected windowTitle.s = ""
  Protected errorText.s = ""
  Protected frameWritten.q = 0
  Protected exitCode.i = #DoomPB_ExitFailure

  If FrameOutPath <> ""
    If FrameOutputValidateDestination(FrameOutPath) = #False
      PrintN(#DoomPB_Name + ": " + FrameOutputLastError())
      ProcedureReturn #DoomPB_ExitFailure
    EndIf
  EndIf

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf
  wadOpened = #True

  palIndex = WADFindLump("PLAYPAL")
  If palIndex < 0
    errorText = "PLAYPAL not found: " + WADLastError()
  Else
    palSize = WADLumpSize(palIndex)
    If palSize <= 0
      errorText = "PLAYPAL is empty."
    Else
      *palBytes = AllocateMemory(palSize)
      If *palBytes = 0
        errorText = "Out of memory reading PLAYPAL."
      ElseIf WADReadLump(palIndex, *palBytes, palSize) = #False
        errorText = "Cannot read PLAYPAL: " + WADLastError()
      ElseIf PaletteDecode(*palBytes, palSize, @palette) = #False
        errorText = "Cannot decode PLAYPAL: " + PaletteLastError()
      EndIf
      If *palBytes <> 0
        FreeMemory(*palBytes)
        *palBytes = 0
      EndIf
      If errorText = ""
        paletteCount = PaletteCount(@palette)
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *pnamesBytes = ShowWallsReadLumpBuffer("PNAMES", @pnamesSize)
    If *pnamesBytes = 0
      errorText = "PNAMES is missing, empty or unreadable."
    ElseIf PNamesDecode(*pnamesBytes, pnamesSize, @pnames) = #False
      errorText = "Cannot decode PNAMES: " + PNamesLastError()
    EndIf
    If *pnamesBytes <> 0
      FreeMemory(*pnamesBytes)
      *pnamesBytes = 0
    EndIf
    If errorText = ""
      pnamesCount = PNamesCount(@pnames)
      If pnamesCount <= 0
        errorText = "PNAMES has no patch names."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *texture1Bytes = ShowWallsReadLumpBuffer("TEXTURE1", @texture1Size)
    If *texture1Bytes = 0
      errorText = "TEXTURE1 is missing, empty or unreadable."
    Else
      hasTexture2 = Bool(WADFindLump("TEXTURE2") >= 0)
      If hasTexture2
        *texture2Bytes = ShowWallsReadLumpBuffer("TEXTURE2", @texture2Size)
        If *texture2Bytes = 0
          errorText = "TEXTURE2 exists but is empty or unreadable."
        EndIf
      EndIf
    EndIf
  EndIf
  If errorText = ""
    If TextureCatalogDecode(*texture1Bytes, texture1Size, *texture2Bytes,
                            texture2Size, hasTexture2, @textures) = #False
      errorText = "Cannot decode TEXTURE1/TEXTURE2: " + TextureDefsLastError()
    EndIf
  EndIf
  If *texture1Bytes <> 0
    FreeMemory(*texture1Bytes)
    *texture1Bytes = 0
  EndIf
  If *texture2Bytes <> 0
    FreeMemory(*texture2Bytes)
    *texture2Bytes = 0
  EndIf

  If errorText = ""
    If TextureCatalogResolve(@textures, @pnames) = #False
      errorText = "Cannot resolve texture patch names against the WAD: " + TextureDefsLastError()
    Else
      textureCount = TextureCatalogCount(@textures)
      If textureCount <= 0
        errorText = "TEXTURE1/TEXTURE2 define no textures."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    If FlatCatalogBuild(@flats) = #False
      errorText = "Cannot build the F_START/F_END flat catalog: " + FlatLastError()
    Else
      flatCount = FlatCatalogCount(@flats)
      If flatCount <= 0
        errorText = "F_START/F_END flat namespace is empty."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    If MapLevelLoad(canonical, @level) = #False
      errorText = "Cannot load map " + canonical + ": " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If MapLevelValidateResources(@level, @flats, @textures) = #False
      errorText = "Map resource binding failed: " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If ProjectionInitClassic(@projection) = #False
      errorText = "Cannot initialize the classic 320-column projection: " + ProjectionLastError()
    EndIf
  EndIf
  If errorText = ""
    If WallRenderPlayerStartView(@level, @view, @thingIndex, @subsectorIndex,
                                 @sectorIndex) = #False
      errorText = "Cannot derive the player-one start view: " + WallRenderLastError()
    EndIf
  EndIf
  If errorText = ""
    If WallVisibilityBuild(@level, @view\Camera, @projection, @flats,
                           @textures, @visibility) = #False
      errorText = "Cannot build wall visibility: " + WallVisibilityLastError()
    ElseIf WallVisibilityCount(@visibility) <= 0
      errorText = "Wall visibility produced zero visible spans for " + canonical + "."
    Else
      spanCount = WallVisibilityCount(@visibility)
    EndIf
  EndIf
  If errorText = ""
    If WallRenderFrame(@level, @view, @projection, @flats, @textures,
                       @visibility, @target, @renderResult, #True) = #False
      errorText = "Cannot render wall-only frame: " + WallRenderLastError()
    ElseIf WallRenderGetStats(@renderResult, @spanCount, @segmentCount,
                             0, @processedColumns, @drawnPixels, @middlePixels,
                             @upperPixels, @lowerPixels, 0, 0, 0, @drawRanges,
                             @emptyColumns, @clippedColumns, 0, 0, @hash, 0) = #False
      errorText = "Cannot read rendered wall statistics: " + WallRenderLastError()
    ElseIf drawnPixels <= 0
      errorText = "Rendered wall frame contains zero wall pixels."
    EndIf
  EndIf

  If errorText = ""
    WADClose()
    wadOpened = #False
  EndIf

  If errorText = ""
    PrintN(#DoomPB_Name + " " + #DoomPB_Version)
    PrintN("Map: " + canonical)
    PrintN("PLAYPAL colors: " + Str(paletteCount))
    PrintN("PNAMES names: " + Str(pnamesCount) + ", textures: " + Str(textureCount) +
           ", flats: " + Str(flatCount))
    PrintN("Player-one THING index: " + Str(thingIndex) +
           ", subsector: " + Str(subsectorIndex) + ", floor sector: " + Str(sectorIndex))
    PrintN("View height source: player start floor + VIEWHEIGHT 41 units (static, no bob).")
    PrintN("Visible wall spans: " + Str(spanCount) + ", draw metadata records: " + Str(segmentCount))
    PrintN("Columns processed: " + Str(processedColumns) + ", draw ranges: " + Str(drawRanges))
    PrintN("Wall pixels: middle " + Str(middlePixels) + ", upper " + Str(upperPixels) +
           ", lower " + Str(lowerPixels) + ", total " + Str(drawnPixels))
    PrintN("Vertical clipping: clipped columns " + Str(clippedColumns) +
           ", empty columns " + Str(emptyColumns))
    PrintN("Debug palette indices: background " + Str(#WALLDRAW_BackgroundIndex) +
           ", middle " + Str(#WALLDRAW_MiddleIndex) + ", upper " + Str(#WALLDRAW_UpperIndex) +
           ", lower " + Str(#WALLDRAW_LowerIndex) + " (not textured).")
    PrintN("Frame: 320x200 row-major indexed plane, at " + Str(#VIDEO_DefaultScale) +
           "x nearest-neighbour presentation.")
    PrintN("Frame hash (FNV-1a64, 64000 palette bytes): " + WallFrameHashHex64(hash))
    If FrameOutPath <> ""
      If FrameOutputWriteExclusive(FrameOutPath, target\Pixels, target\PixelCount, @frameWritten) = #False
        errorText = "Cannot write frame output: " + FrameOutputLastError()
      ElseIf frameWritten <> target\PixelCount
        errorText = "Frame output byte count disagrees with the rendered frame."
      Else
        PrintN("Frame output: " + Str(frameWritten) + " raw indexed palette bytes written (no header, palette or RGB conversion).")
        exitCode = #DoomPB_ExitOk
      EndIf
    Else
      PrintN("Close the window to exit.")
      windowTitle = "DoomPB - M3-05 wall-only debug colors (" + canonical + ")"
      If VideoShowFramebuffer(@target, @palette, #VIDEO_DefaultScale, windowTitle) = #False
        errorText = "Cannot show the wall-only frame: " + VideoLastError()
      Else
        exitCode = #DoomPB_ExitOk
      EndIf
    EndIf
  EndIf

  If errorText <> ""
    PrintN(#DoomPB_Name + ": " + errorText)
  EndIf

  ; All owned buffers/objects are released on every path; no WAD bytes retained.
  FrameBufferReset(@target)
  WallRenderResultReset(@renderResult)
  WallVisibilityReset(@visibility)
  WallViewReset(@view)
  ProjectionReset(@projection)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@textures)
  PNamesReset(@pnames)
  PaletteReset(@palette)
  If wadOpened
    WADClose()
  EndIf
  ProcedureReturn exitCode
EndProcedure

; Opt-in M3-06 textured wall-only preview: the same existing M2 resource/map and
; M3-04/M3-05 startup pipeline, plus decoded >=32-table COLORMAP and the new
; unique composed texture cache, exact r_segs/r_draw column sampling, vanilla
; scalelight[16][48] selection and a transactional 320x200 palette-index frame.
; Two-sided masked middles are detected/deferred and never painted opaque.
; Prints metadata/counters/FNV only, never WAD bytes, texture pixels, coordinates
; or screenshots. No fallback camera.
Procedure.i ShowTexturedWalls(Path.s, MapName.s,
                              LevelTimeEnabled.i = #False, LevelTime.l = 0,
                              FrameOutPath.s = "")
  Protected canonical.s = MapCanonicalName(MapName)
  Protected wadOpened.i = #False
  Protected palIndex.i
  Protected palSize.q
  Protected pnamesSize.q
  Protected texture1Size.q
  Protected texture2Size.q = 0
  Protected colormapSize.q
  Protected *palBytes.Byte = 0
  Protected *pnamesBytes.Byte = 0
  Protected *texture1Bytes.Byte = 0
  Protected *texture2Bytes.Byte = 0
  Protected *colormapBytes.Byte = 0
  Protected hasTexture2.i = #False
  Protected palette.PaletteSet
  Protected pnames.PNamesTable
  Protected textures.TextureCatalog
  Protected flats.FlatCatalog
  Protected level.MapLevel
  Protected projection.Projection
  Protected view.WallView
  Protected visibility.WallVisibilityResult
  Protected colormap.ColormapSet
  Protected target.FrameBuffer
  Protected renderResult.TexturedWallRenderResult
  Protected animConfig.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected *animPtr.PicAnimFrame = 0
  Protected animOverlapEntries.l = 0
  Protected animTranslatedWallRefs.l = 0
  Protected animTableBytes.q = 0
  Protected animTableHash.q = 0
  Protected animEnabled.l = 0
  Protected animLevelTime.l = 0
  Protected animTextureCycles.l = 0
  Protected animFlatCycles.l = 0
  Protected animTextureChanged.l = 0
  Protected animFlatChanged.l = 0
  Protected thingIndex.l = 0
  Protected subsectorIndex.l = 0
  Protected sectorIndex.l = 0
  Protected spanCount.l = 0
  Protected segmentCount.l = 0
  Protected texturePlanCount.l = 0
  Protected processedColumns.l = 0
  Protected textureColumnsComputed.l = 0
  Protected drawnPixels.l = 0
  Protected middlePixels.l = 0
  Protected upperPixels.l = 0
  Protected lowerPixels.l = 0
  Protected middleRanges.l = 0
  Protected upperRanges.l = 0
  Protected lowerRanges.l = 0
  Protected drawRanges.l = 0
  Protected emptyColumns.l = 0
  Protected clippedColumns.l = 0
  Protected outOfFrameColumns.l = 0
  Protected textureSamples.l = 0
  Protected uncoveredTexels.l = 0
  Protected shortHeightFallbacks.l = 0
  Protected nonzeroBytes.l = 0
  Protected zeroBytes.l = 0
  Protected composedTextures.l = 0
  Protected requestedReferences.l = 0
  Protected reusedReferences.l = 0
  Protected maskedMidSpans.l = 0
  Protected shortTextures.l = 0
  Protected cacheAllocations.l = 0
  Protected allocations.l = 0
  Protected cacheTempBytes.q = 0
  Protected cachePlaneBytes.q = 0
  Protected cachePeakBytes.q = 0
  Protected hash.q = 0
  Protected flatCount.l = 0
  Protected textureCount.l = 0
  Protected pnamesCount.l = 0
  Protected paletteCount.l = 0
  Protected colormapCount.l = 0
  Protected windowTitle.s = ""
  Protected errorText.s = ""
  Protected frameWritten.q = 0
  Protected exitCode.i = #DoomPB_ExitFailure

  If FrameOutPath <> ""
    If FrameOutputValidateDestination(FrameOutPath) = #False
      PrintN(#DoomPB_Name + ": " + FrameOutputLastError())
      ProcedureReturn #DoomPB_ExitFailure
    EndIf
  EndIf

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf
  wadOpened = #True

  palIndex = WADFindLump("PLAYPAL")
  If palIndex < 0
    errorText = "PLAYPAL not found: " + WADLastError()
  Else
    palSize = WADLumpSize(palIndex)
    If palSize <= 0
      errorText = "PLAYPAL is empty."
    Else
      *palBytes = AllocateMemory(palSize)
      If *palBytes = 0
        errorText = "Out of memory reading PLAYPAL."
      ElseIf WADReadLump(palIndex, *palBytes, palSize) = #False
        errorText = "Cannot read PLAYPAL: " + WADLastError()
      ElseIf PaletteDecode(*palBytes, palSize, @palette) = #False
        errorText = "Cannot decode PLAYPAL: " + PaletteLastError()
      EndIf
      If *palBytes <> 0
        FreeMemory(*palBytes)
        *palBytes = 0
      EndIf
      If errorText = ""
        paletteCount = PaletteCount(@palette)
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *pnamesBytes = ShowWallsReadLumpBuffer("PNAMES", @pnamesSize)
    If *pnamesBytes = 0
      errorText = "PNAMES is missing, empty or unreadable."
    ElseIf PNamesDecode(*pnamesBytes, pnamesSize, @pnames) = #False
      errorText = "Cannot decode PNAMES: " + PNamesLastError()
    EndIf
    If *pnamesBytes <> 0
      FreeMemory(*pnamesBytes)
      *pnamesBytes = 0
    EndIf
    If errorText = ""
      pnamesCount = PNamesCount(@pnames)
      If pnamesCount <= 0
        errorText = "PNAMES has no patch names."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *texture1Bytes = ShowWallsReadLumpBuffer("TEXTURE1", @texture1Size)
    If *texture1Bytes = 0
      errorText = "TEXTURE1 is missing, empty or unreadable."
    Else
      hasTexture2 = Bool(WADFindLump("TEXTURE2") >= 0)
      If hasTexture2
        *texture2Bytes = ShowWallsReadLumpBuffer("TEXTURE2", @texture2Size)
        If *texture2Bytes = 0
          errorText = "TEXTURE2 exists but is empty or unreadable."
        EndIf
      EndIf
    EndIf
  EndIf
  If errorText = ""
    If TextureCatalogDecode(*texture1Bytes, texture1Size, *texture2Bytes,
                            texture2Size, hasTexture2, @textures) = #False
      errorText = "Cannot decode TEXTURE1/TEXTURE2: " + TextureDefsLastError()
    EndIf
  EndIf
  If *texture1Bytes <> 0
    FreeMemory(*texture1Bytes)
    *texture1Bytes = 0
  EndIf
  If *texture2Bytes <> 0
    FreeMemory(*texture2Bytes)
    *texture2Bytes = 0
  EndIf

  If errorText = ""
    If TextureCatalogResolve(@textures, @pnames) = #False
      errorText = "Cannot resolve texture patch names against the WAD: " + TextureDefsLastError()
    Else
      textureCount = TextureCatalogCount(@textures)
      If textureCount <= 0
        errorText = "TEXTURE1/TEXTURE2 define no textures."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *colormapBytes = ShowWallsReadLumpBuffer("COLORMAP", @colormapSize)
    If *colormapBytes = 0
      errorText = "COLORMAP is missing, empty or unreadable."
    ElseIf ColormapDecode(*colormapBytes, colormapSize, @colormap) = #False
      errorText = "Cannot decode COLORMAP: " + ColormapLastError()
    EndIf
    If *colormapBytes <> 0
      FreeMemory(*colormapBytes)
      *colormapBytes = 0
    EndIf
    If errorText = ""
      colormapCount = ColormapCount(@colormap)
      If colormapCount < #LIGHT_MapCountMin
        errorText = "COLORMAP has fewer than " + Str(#LIGHT_MapCountMin) + " classic lighting tables."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    If FlatCatalogBuild(@flats) = #False
      errorText = "Cannot build the F_START/F_END flat catalog: " + FlatLastError()
    Else
      flatCount = FlatCatalogCount(@flats)
      If flatCount <= 0
        errorText = "F_START/F_END flat namespace is empty."
      EndIf
    EndIf
  EndIf

  ; M4-06: resolve the ordered cycles and one frozen translation snapshot before
  ; any material cache or geometry pass. Disabled when --leveltime is omitted.
  If errorText = "" And LevelTimeEnabled
    If PicAnimConfigInit(@animConfig, #True, LevelTime) = #False
      errorText = "Cannot initialize picture animation: " + PicAnimLastError()
    ElseIf PicAnimFrameBuild(@animFrame, @animConfig, @textures, @flats) = #False
      errorText = "Cannot resolve picture animation cycles: " + PicAnimLastError()
    Else
      *animPtr = @animFrame
    EndIf
  EndIf

  If errorText = ""
    If MapLevelLoad(canonical, @level) = #False
      errorText = "Cannot load map " + canonical + ": " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If MapLevelValidateResources(@level, @flats, @textures) = #False
      errorText = "Map resource binding failed: " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If ProjectionInitClassic(@projection) = #False
      errorText = "Cannot initialize the classic 320-column projection: " + ProjectionLastError()
    EndIf
  EndIf
  If errorText = ""
    If WallRenderPlayerStartView(@level, @view, @thingIndex, @subsectorIndex,
                                 @sectorIndex) = #False
      errorText = "Cannot derive the player-one start view: " + WallRenderLastError()
    EndIf
  EndIf
  If errorText = ""
    If WallVisibilityBuild(@level, @view\Camera, @projection, @flats,
                           @textures, @visibility) = #False
      errorText = "Cannot build wall visibility: " + WallVisibilityLastError()
    ElseIf WallVisibilityCount(@visibility) <= 0
      errorText = "Wall visibility produced zero visible spans for " + canonical + "."
    Else
      spanCount = WallVisibilityCount(@visibility)
    EndIf
  EndIf
  If errorText = ""
    If TexturedWallRenderFrame(@level, @view, @projection, @flats, @textures,
                               @colormap, @visibility, @target, @renderResult,
                               #True, *animPtr) = #False
      errorText = "Cannot render the textured wall-only frame: " + TexturedWallRenderLastError()
    ElseIf TexturedWallRenderGetStats(@renderResult, @spanCount, @segmentCount,
                                      0, @texturePlanCount, 0, @processedColumns,
                                      @textureColumnsComputed, @drawnPixels,
                                      @middlePixels, @upperPixels, @lowerPixels,
                                      @middleRanges, @upperRanges, @lowerRanges,
                                      @drawRanges, @emptyColumns, @clippedColumns,
                                      @outOfFrameColumns, @textureSamples,
                                      @uncoveredTexels, @shortHeightFallbacks,
                                      @nonzeroBytes, @zeroBytes, @composedTextures,
                                      @requestedReferences, @reusedReferences,
                                      @maskedMidSpans, @shortTextures,
                                      @cacheAllocations, @allocations,
                                      @cacheTempBytes, @cachePlaneBytes,
                                      @cachePeakBytes, @hash) = #False
      errorText = "Cannot read the textured frame statistics: " + TexturedWallRenderLastError()
    ElseIf drawnPixels <= 0
      errorText = "The textured frame contains zero wall pixels."
    ElseIf nonzeroBytes <= 0
      errorText = "The textured frame contains zero nonzero palette bytes."
    EndIf
  EndIf
  If errorText = "" And *animPtr <> 0
    If TexturedWallRenderGetAnimationStats(@renderResult, @animEnabled,
                                           @animLevelTime, @animTextureCycles,
                                           @animFlatCycles, @animTextureChanged,
                                           @animFlatChanged, @animOverlapEntries,
                                           @animTranslatedWallRefs,
                                           @animTableBytes, @animTableHash) = #False
      errorText = "Cannot read the animation statistics: " + TexturedWallRenderLastError()
    EndIf
  EndIf

  If errorText = ""
    WADClose()
    wadOpened = #False
  EndIf

  If errorText = ""
    PrintN(#DoomPB_Name + " " + #DoomPB_Version)
    PrintN("Map: " + canonical)
    PrintN("PLAYPAL colors: " + Str(paletteCount))
    PrintN("PNAMES names: " + Str(pnamesCount) + ", textures: " + Str(textureCount) +
           ", flats: " + Str(flatCount) + ", COLORMAP tables: " + Str(colormapCount))
    PrintN("Player-one THING index: " + Str(thingIndex) +
           ", subsector: " + Str(subsectorIndex) + ", floor sector: " + Str(sectorIndex))
    PrintN("View height source: player start floor + VIEWHEIGHT 41 units (static, no bob).")
    PrintN("Visible wall spans: " + Str(spanCount) + ", M3-05 draw plans: " +
           Str(segmentCount) + ", textured material plans: " + Str(texturePlanCount))
    PrintN("Columns processed: " + Str(processedColumns) +
           ", texture columns computed: " + Str(textureColumnsComputed) +
           ", tier draw ranges: " + Str(drawRanges))
    PrintN("Textured wall pixels: middle " + Str(middlePixels) + ", upper " + Str(upperPixels) +
           ", lower " + Str(lowerPixels) + ", writes total " + Str(drawnPixels))
    PrintN("Texels sampled: " + Str(textureSamples) +
           ", uncovered-source (mask0) texels: " + Str(uncoveredTexels) +
           ", short-height (<128) fallback rows: " + Str(shortHeightFallbacks))
    PrintN("Used-texture cache: composed " + Str(composedTextures) + " unique textures" +
           " from " + Str(requestedReferences) + " painted-tier references, reused " +
           Str(reusedReferences) + "; short (<128) composed textures " + Str(shortTextures) + ".")
    PrintN("Two-sided masked middles detected/deferred: " + Str(maskedMidSpans) +
           " (not painted opaque; M4 back-to-front scope).")
    PrintN("Vertical clipping: clipped columns " + Str(clippedColumns) +
           ", empty columns " + Str(emptyColumns) + ", out-of-frame columns " +
           Str(outOfFrameColumns))
    PrintN("Lighting: static vanilla scalelight 16x48 over COLORMAP map levels 0..31; extralight 0.")
    PrintN("Frame palette bytes: zero " + Str(zeroBytes) + ", nonzero " + Str(nonzeroBytes) +
           " (total " + Str(#TEXTRENDER_FramePixelCount) + ").")
    PrintN("Allocations: " + Str(allocations) + " (cache caller-level " +
           Str(cacheAllocations) + "); cache temp " + Str(cacheTempBytes) +
           " bytes, planes " + Str(cachePlaneBytes) + ", peak " + Str(cachePeakBytes) + ".")
    PrintN("Frame: 320x200 row-major indexed/COLORMAP-mapped palette plane, at " +
           Str(#VIDEO_DefaultScale) + "x nearest-neighbour presentation.")
    PrintN("Frame hash (FNV-1a64, 64000 palette bytes): " + WallFrameHashHex64(hash))
    If LevelTimeEnabled
      PrintN("Picture animation: enabled at evaluated leveltime " + Str(animLevelTime) +
             "; cycles texture " + Str(animTextureCycles) + "/flat " + Str(animFlatCycles) +
             ", changed entries texture " + Str(animTextureChanged) + "/flat " +
             Str(animFlatChanged) + ", overlaps " + Str(animOverlapEntries) +
             ", table bytes " + Str(animTableBytes) + ", table hash " +
             WallFrameHashHex64(animTableHash) + ".")
    Else
      PrintN("Picture animation: disabled (identity translation tables, no allocation).")
    EndIf
    If FrameOutPath <> ""
      If FrameOutputWriteExclusive(FrameOutPath, target\Pixels, target\PixelCount, @frameWritten) = #False
        errorText = "Cannot write frame output: " + FrameOutputLastError()
      ElseIf frameWritten <> target\PixelCount
        errorText = "Frame output byte count disagrees with the rendered frame."
      Else
        PrintN("Frame output: " + Str(frameWritten) + " raw indexed palette bytes written (no header, palette or RGB conversion).")
        exitCode = #DoomPB_ExitOk
      EndIf
    Else
      PrintN("Close the window to exit.")
      windowTitle = "DoomPB - Textured Walls - " + canonical
      If LevelTimeEnabled
        windowTitle + " - t=" + Str(LevelTime)
      EndIf
      If VideoShowFramebuffer(@target, @palette, #VIDEO_DefaultScale, windowTitle) = #False
        errorText = "Cannot show the textured wall-only frame: " + VideoLastError()
      Else
        exitCode = #DoomPB_ExitOk
      EndIf
    EndIf
  EndIf

  If errorText <> ""
    PrintN(#DoomPB_Name + ": " + errorText)
  EndIf

  ; All owned buffers/objects released on every path; no WAD bytes retained.
  FrameBufferReset(@target)
  TexturedWallRenderResultReset(@renderResult)
  PicAnimFrameReset(@animFrame)
  WallVisibilityReset(@visibility)
  WallViewReset(@view)
  ProjectionReset(@projection)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@textures)
  PNamesReset(@pnames)
  ColormapReset(@colormap)
  PaletteReset(@palette)
  If wadOpened
    WADClose()
  EndIf
  ProcedureReturn exitCode
EndProcedure

; Opt-in M4-01 combined wall + floor/ceiling flat preview: the existing M2
; resource/map pipeline, M3-04 online visibility with the new plane chronology
; hooks, M3-06 textured wall columns and the new regular-flat pass. F_SKY1 is
; detected/normalized and deferred to background with explicit counters; it is
; never loaded or drawn as an ordinary flat. Prints metadata/counters/FNV only,
; never WAD bytes, texture/flat pixels, coordinates or screenshots.
Procedure.i ShowPlanesCore(Path.s, MapName.s, SkyEnabled.i, MaskedEnabled.i,
                           SpriteEnabled.i = #False, PSpriteEnabled.i = #False,
                           WeaponId.i = 1, WeaponFlash.i = #False,
                           LevelTimeEnabled.i = #False, LevelTime.l = 0,
                           FrameOutPath.s = "")
  Protected canonical.s = MapCanonicalName(MapName)
  Protected wadOpened.i = #False
  Protected palIndex.i
  Protected palSize.q
  Protected pnamesSize.q
  Protected texture1Size.q
  Protected texture2Size.q = 0
  Protected colormapSize.q
  Protected *palBytes.Byte = 0
  Protected *pnamesBytes.Byte = 0
  Protected *texture1Bytes.Byte = 0
  Protected *texture2Bytes.Byte = 0
  Protected *colormapBytes.Byte = 0
  Protected hasTexture2.i = #False
  Protected palette.PaletteSet
  Protected pnames.PNamesTable
  Protected textures.TextureCatalog
  Protected flats.FlatCatalog
  Protected level.MapLevel
  Protected projection.Projection
  Protected view.WallView
  Protected colormap.ColormapSet
  Protected target.FrameBuffer
  Protected renderResult.PlaneRenderResult
  Protected animConfig.PicAnimConfig
  Protected animFrame.PicAnimFrame
  Protected *animPtr.PicAnimFrame = 0
  Protected animEnabled.l = 0
  Protected animLevelTime.l = 0
  Protected animTextureCycles.l = 0
  Protected animFlatCycles.l = 0
  Protected animTextureMapped.l = 0
  Protected animTextureChanged.l = 0
  Protected animFlatMapped.l = 0
  Protected animFlatChanged.l = 0
  Protected animOverlapEntries.l = 0
  Protected animTranslatedFlatRefs.l = 0
  Protected animTranslatedWallRefs.l = 0
  Protected animAllocations.l = 0
  Protected animTableBytes.q = 0
  Protected animTableHash.q = 0
  Protected skyConfig.SkyConfig
  Protected maskedConfig.MaskedRenderConfig
  Protected spriteCatalog.SpriteCatalog
  Protected spriteConfig.SpriteRenderConfig
  Protected spriteStats.SpriteRenderStats
  Protected pspriteConfig.PSpriteRenderConfig
  Protected pspriteStats.PSpriteRenderStats
  Protected pspriteResultEnabled.l = 0
  Protected pspriteSuppressed.l = 0
  Protected pspriteActiveSlots.l = 0
  Protected pspriteWeaponId.l = 0
  Protected pspriteFlashEnabled.l = 0
  Protected pspriteSector.l = 0
  Protected pspriteSectorLight.l = 0
  Protected pspriteLightNum.l = 0
  Protected pspriteExtraLight.l = 0
  Protected pspriteInvisibility.l = 0
  Protected pspriteFuzzActive.l = 0
  Protected pspriteWeaponState.l = 0
  Protected pspriteFlashState.l = 0
  Protected pspriteWeaponPatch.l = 0
  Protected pspriteFlashPatch.l = 0
  Protected pspriteWeaponFrame.l = 0
  Protected pspriteFlashFrame.l = 0
  Protected pspriteWeaponFlip.l = 0
  Protected pspriteFlashFlip.l = 0
  Protected pspriteWeaponSX.l = 0
  Protected pspriteFlashSX.l = 0
  Protected pspriteWeaponSY.l = 0
  Protected pspriteFlashSY.l = 0
  Protected pspriteWeaponX1Raw.l = 0
  Protected pspriteWeaponX2Raw.l = 0
  Protected pspriteFlashX1Raw.l = 0
  Protected pspriteFlashX2Raw.l = 0
  Protected pspriteWeaponX1.l = 0
  Protected pspriteWeaponX2.l = 0
  Protected pspriteFlashX1.l = 0
  Protected pspriteFlashX2.l = 0
  Protected pspriteWeaponScale.l = 0
  Protected pspriteFlashScale.l = 0
  Protected pspriteWeaponXiscale.l = 0
  Protected pspriteFlashXiscale.l = 0
  Protected pspriteWeaponStartFrac.l = 0
  Protected pspriteFlashStartFrac.l = 0
  Protected pspriteWeaponTextureMid.l = 0
  Protected pspriteFlashTextureMid.l = 0
  Protected pspriteWeaponLightMap.l = 0
  Protected pspriteFlashLightMap.l = 0
  Protected pspriteWeaponVisible.l = 0
  Protected pspriteFlashVisible.l = 0
  Protected pspriteWeaponDrawn.l = 0
  Protected pspriteFlashDrawn.l = 0
  Protected pspriteCacheCount.l = 0
  Protected pspriteCachePosts.l = 0
  Protected pspriteCacheColumnBytes.q = 0
  Protected pspriteCachePostBytes.q = 0
  Protected pspriteCacheDataBytes.q = 0
  Protected pspriteCachePeakBytes.q = 0
  Protected pspriteCacheAlloc.l = 0
  Protected pspriteWeaponWrites.l = 0
  Protected pspriteWeaponUnique.l = 0
  Protected pspriteWeaponRepeated.l = 0
  Protected pspriteWeaponFullbright.l = 0
  Protected pspriteWeaponFuzz.l = 0
  Protected pspriteWeaponClipped.l = 0
  Protected pspriteWeaponEmpty.l = 0
  Protected pspriteWeaponOffscreen.l = 0
  Protected pspriteWeaponClamped.l = 0
  Protected pspriteWeaponOutOfPost.l = 0
  Protected pspriteFlashWrites.l = 0
  Protected pspriteFlashUnique.l = 0
  Protected pspriteFlashRepeated.l = 0
  Protected pspriteFlashFullbright.l = 0
  Protected pspriteFlashFuzz.l = 0
  Protected pspriteFlashClipped.l = 0
  Protected pspriteFlashEmpty.l = 0
  Protected pspriteFlashOffscreen.l = 0
  Protected pspriteFlashClamped.l = 0
  Protected pspriteFlashOutOfPost.l = 0
  Protected pspriteWeaponColumns.l = 0
  Protected pspriteFlashColumns.l = 0
  Protected pspriteWeaponPosts.l = 0
  Protected pspriteFlashPosts.l = 0
  Protected pspriteWeaponPostRows.l = 0
  Protected pspriteFlashPostRows.l = 0
  Protected pspriteIntersection.l = 0
  Protected pspriteUnionUnique.l = 0
  Protected pspriteTotalWrites.l = 0
  Protected pspriteTotalRepeated.l = 0
  Protected pspriteOutsideDiff.l = 0
  Protected pspriteMaskErrors.l = 0
  Protected pspriteChangedBytes.l = 0
  Protected pspriteOverlayBytes.q = 0
  Protected pspriteBaseHash.q = 0
  Protected pspriteFinalHash.q = 0
  Protected pspriteWorkBytes.q = 0
  Protected pspriteAllocations.l = 0
  Protected pspriteFuzzStart.l = 0
  Protected pspriteFuzzEnd.l = 0
  Protected spriteCatalogBuilt.l = #False
  Protected maskedResultEnabled.l = 0
  Protected skyResultEnabled.l = 0
  Protected skyEpisode.l = 0
  Protected skyTextureIndex.l = -1
  Protected skyTextureWidth.l = 0
  Protected skyTextureHeight.l = 0
  Protected skyWidthMask.l = 0
  Protected skyComposed.l = 0
  Protected skyTextureAlloc.l = 0
  Protected skyMaskAlloc.l = 0
  Protected skyNonEmpty.l = 0
  Protected skyEmptyPlanes.l = 0
  Protected skyMarkedBands.l = 0
  Protected skyMarkedPixels.l = 0
  Protected skyDrawnBands.l = 0
  Protected skyDrawnPixels.l = 0
  Protected skySampledTexels.l = 0
  Protected skyShortFallbacks.l = 0
  Protected skyUncoveredTexels.l = 0
  Protected skyOverlapAttempts.l = 0
  Protected skyOutOfBounds.l = 0
  Protected skyWallUnique.l = 0
  Protected skyRegularUnique.l = 0
  Protected skySkyUnique.l = 0
  Protected skyUncoveredPixels.l = 0
  Protected skyMaskBytes.q = 0
  Protected drawSegCount.l = 0
  Protected drawSegMaskedRecords.l = 0
  Protected drawSegMaskedCells.l = 0
  Protected drawSegCaptured.l = 0
  Protected drawSegConsumed.l = 0
  Protected drawSegPending.l = 0
  Protected drawSegSilNone.l = 0
  Protected drawSegSilTop.l = 0
  Protected drawSegSilBottom.l = 0
  Protected drawSegSilBoth.l = 0
  Protected drawSegTopSnapshots.l = 0
  Protected drawSegBottomSnapshots.l = 0
  Protected drawSegConstantTop.l = 0
  Protected drawSegConstantBottom.l = 0
  Protected drawSegRecordBytes.q = 0
  Protected drawSegClipBytes.q = 0
  Protected drawSegPendingBytes.q = 0
  Protected drawSegTotalBytes.q = 0
  Protected drawSegAlloc.l = 0
  Protected maskedCacheCount.l = 0
  Protected maskedCacheDirectTextures.l = 0
  Protected maskedCacheFallbackTextures.l = 0
  Protected maskedCacheDirectColumns.l = 0
  Protected maskedCacheFallbackColumns.l = 0
  Protected maskedCacheDirectPosts.l = 0
  Protected maskedCacheFallbackRuns.l = 0
  Protected maskedCacheDataBytes.q = 0
  Protected maskedCachePeakBytes.q = 0
  Protected maskedCacheAlloc.l = 0
  Protected maskedProcessedRecords.l = 0
  Protected maskedProcessedColumns.l = 0
  Protected maskedSkippedConsumed.l = 0
  Protected maskedEmptyColumns.l = 0
  Protected maskedPosts.l = 0
  Protected maskedPostRows.l = 0
  Protected maskedWrites.l = 0
  Protected maskedUniquePixels.l = 0
  Protected maskedRepeatedWrites.l = 0
  Protected maskedOutOfPostSamples.l = 0
  Protected maskedClippedPosts.l = 0
  Protected maskedClampedRows.l = 0
  Protected maskedOffscreenRows.l = 0
  Protected maskedBaseWall.l = 0
  Protected maskedBaseRegular.l = 0
  Protected maskedBaseSky.l = 0
  Protected maskedBaseUncovered.l = 0
  Protected maskedChangedBytes.l = 0
  Protected maskedOutsideDiff.l = 0
  Protected maskedOverlayBytes.q = 0
  Protected maskedBaseCopyBytes.q = 0
  Protected maskedBaseHash.q = 0
  Protected maskedFinalHash.q = 0
  Protected maskedOverlayAlloc.l = 0
  Protected frameOk.i = #False
  Protected thingIndex.l = 0
  Protected subsectorIndex.l = 0
  Protected sectorIndex.l = 0
  Protected spanCount.l = 0
  Protected segmentCount.l = 0
  Protected texturePlanCount.l = 0
  Protected visplanes.l = 0
  Protected regularVisplanes.l = 0
  Protected skyVisplanes.l = 0
  Protected emptyVisplanes.l = 0
  Protected populatedVisplanes.l = 0
  Protected skyDeferredBands.l = 0
  Protected skyDeferredPixels.l = 0
  Protected planeSpans.l = 0
  Protected planePixels.l = 0
  Protected planeOpenedRows.l = 0
  Protected planeClosedRows.l = 0
  Protected planeRowCacheHits.l = 0
  Protected planeRowCacheMisses.l = 0
  Protected planeColormapTexels.l = 0
  Protected floorVisplanes.l = 0
  Protected ceilingVisplanes.l = 0
  Protected floorPixels.l = 0
  Protected ceilingPixels.l = 0
  Protected findCalls.l = 0
  Protected findReuse.l = 0
  Protected findCreate.l = 0
  Protected checkCalls.l = 0
  Protected checkMerges.l = 0
  Protected checkSplits.l = 0
  Protected markCeilingCalls.l = 0
  Protected markFloorCalls.l = 0
  Protected markCeilingBands.l = 0
  Protected markFloorBands.l = 0
  Protected timelineVisits.l = 0
  Protected timelineEvents.l = 0
  Protected zeroSpanVisits.l = 0
  Protected skyFindVisits.l = 0
  Protected regularFindVisits.l = 0
  Protected wallProcessedColumns.l = 0
  Protected wallTextureColumnsComputed.l = 0
  Protected wallMiddlePixels.l = 0
  Protected wallUpperPixels.l = 0
  Protected wallLowerPixels.l = 0
  Protected wallDrawnPixels.l = 0
  Protected wallDrawRanges.l = 0
  Protected wallClippedColumns.l = 0
  Protected wallEmptyColumns.l = 0
  Protected wallOutOfFrameColumns.l = 0
  Protected wallTextureSamples.l = 0
  Protected wallCoveredPixels.l = 0
  Protected wallSourceOverlaps.l = 0
  Protected wallSourceOverlapsVerified.l = 0
  Protected provenanceEnabled.l = 0
  Protected provenanceAlloc.l = 0
  Protected provenanceBytes.q = 0
  Protected nonzeroBytes.l = 0
  Protected zeroBytes.l = 0
  Protected composedTextures.l = 0
  Protected requestedReferences.l = 0
  Protected reusedReferences.l = 0
  Protected maskedMidSpans.l = 0
  Protected shortTextures.l = 0
  Protected textureCacheAlloc.l = 0
  Protected flatCacheCount.l = 0
  Protected flatCacheUnique.l = 0
  Protected flatCacheLoaded.l = 0
  Protected planeFrameAlloc.l = 0
  Protected timelineAlloc.l = 0
  Protected zlightAlloc.l = 0
  Protected wallTableAlloc.l = 0
  Protected visibilityAlloc.l = 0
  Protected clipAlloc.l = 0
  Protected frameAlloc.l = 0
  Protected coverageAlloc.l = 0
  Protected metadataAlloc.l = 0
  Protected allocations.l = 0
  Protected visitedNodes.l = 0
  Protected visitedSubsectors.l = 0
  Protected processedSegs.l = 0
  Protected hash.q = 0
  Protected flatCount.l = 0
  Protected textureCount.l = 0
  Protected pnamesCount.l = 0
  Protected paletteCount.l = 0
  Protected colormapCount.l = 0
  Protected windowTitle.s = ""
  Protected errorText.s = ""
  Protected frameWritten.q = 0
  Protected exitCode.i = #DoomPB_ExitFailure

  If FrameOutPath <> ""
    If FrameOutputValidateDestination(FrameOutPath) = #False
      PrintN(#DoomPB_Name + ": " + FrameOutputLastError())
      ProcedureReturn #DoomPB_ExitFailure
    EndIf
  EndIf

  If WADOpen(Path) = #False
    PrintN(#DoomPB_Name + ": " + WADLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf
  wadOpened = #True

  palIndex = WADFindLump("PLAYPAL")
  If palIndex < 0
    errorText = "PLAYPAL not found: " + WADLastError()
  Else
    palSize = WADLumpSize(palIndex)
    If palSize <= 0
      errorText = "PLAYPAL is empty."
    Else
      *palBytes = AllocateMemory(palSize)
      If *palBytes = 0
        errorText = "Out of memory reading PLAYPAL."
      ElseIf WADReadLump(palIndex, *palBytes, palSize) = #False
        errorText = "Cannot read PLAYPAL: " + WADLastError()
      ElseIf PaletteDecode(*palBytes, palSize, @palette) = #False
        errorText = "Cannot decode PLAYPAL: " + PaletteLastError()
      EndIf
      If *palBytes <> 0
        FreeMemory(*palBytes)
        *palBytes = 0
      EndIf
      If errorText = ""
        paletteCount = PaletteCount(@palette)
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *pnamesBytes = ShowWallsReadLumpBuffer("PNAMES", @pnamesSize)
    If *pnamesBytes = 0
      errorText = "PNAMES is missing, empty or unreadable."
    ElseIf PNamesDecode(*pnamesBytes, pnamesSize, @pnames) = #False
      errorText = "Cannot decode PNAMES: " + PNamesLastError()
    EndIf
    If *pnamesBytes <> 0
      FreeMemory(*pnamesBytes)
      *pnamesBytes = 0
    EndIf
    If errorText = ""
      pnamesCount = PNamesCount(@pnames)
      If pnamesCount <= 0
        errorText = "PNAMES has no patch names."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *texture1Bytes = ShowWallsReadLumpBuffer("TEXTURE1", @texture1Size)
    If *texture1Bytes = 0
      errorText = "TEXTURE1 is missing, empty or unreadable."
    Else
      hasTexture2 = Bool(WADFindLump("TEXTURE2") >= 0)
      If hasTexture2
        *texture2Bytes = ShowWallsReadLumpBuffer("TEXTURE2", @texture2Size)
        If *texture2Bytes = 0
          errorText = "TEXTURE2 exists but is empty or unreadable."
        EndIf
      EndIf
    EndIf
    If errorText = ""
      If TextureCatalogDecode(*texture1Bytes, texture1Size, *texture2Bytes,
                              texture2Size, hasTexture2, @textures) = #False
        errorText = "Cannot decode TEXTURE1/TEXTURE2: " + TextureDefsLastError()
      EndIf
    EndIf
    If *texture1Bytes <> 0
      FreeMemory(*texture1Bytes)
      *texture1Bytes = 0
    EndIf
    If *texture2Bytes <> 0
      FreeMemory(*texture2Bytes)
      *texture2Bytes = 0
    EndIf
    If errorText = ""
      If TextureCatalogResolve(@textures, @pnames) = #False
        errorText = "Cannot resolve texture patch names against the WAD: " + TextureDefsLastError()
      Else
        textureCount = TextureCatalogCount(@textures)
        If textureCount <= 0
          errorText = "TEXTURE1/TEXTURE2 define no textures."
        EndIf
      EndIf
    EndIf
  EndIf

  If errorText = ""
    *colormapBytes = ShowWallsReadLumpBuffer("COLORMAP", @colormapSize)
    If *colormapBytes = 0
      errorText = "COLORMAP is missing, empty or unreadable."
    ElseIf ColormapDecode(*colormapBytes, colormapSize, @colormap) = #False
      errorText = "Cannot decode COLORMAP: " + ColormapLastError()
    EndIf
    If *colormapBytes <> 0
      FreeMemory(*colormapBytes)
      *colormapBytes = 0
    EndIf
    If errorText = ""
      colormapCount = ColormapCount(@colormap)
      If colormapCount < #PLANE_ZLIGHT_MapMin
        errorText = "COLORMAP has fewer than " + Str(#PLANE_ZLIGHT_MapMin) + " classic plane lighting tables."
      EndIf
    EndIf
  EndIf

  If errorText = ""
    If FlatCatalogBuild(@flats) = #False
      errorText = "Cannot build the F_START/F_END flat catalog: " + FlatLastError()
    Else
      flatCount = FlatCatalogCount(@flats)
      If flatCount <= 0
        errorText = "F_START/F_END flat namespace is empty."
      EndIf
    EndIf
  EndIf

  ; M4-06: one frozen translation snapshot is resolved before any wall/flat
  ; cache build and shared by every later pass of this frame.
  If errorText = "" And LevelTimeEnabled
    If PicAnimConfigInit(@animConfig, #True, LevelTime) = #False
      errorText = "Cannot initialize picture animation: " + PicAnimLastError()
    ElseIf PicAnimFrameBuild(@animFrame, @animConfig, @textures, @flats) = #False
      errorText = "Cannot resolve picture animation cycles: " + PicAnimLastError()
    Else
      *animPtr = @animFrame
    EndIf
  EndIf

  If errorText = ""
    If MapLevelLoad(canonical, @level) = #False
      errorText = "Cannot load map " + canonical + ": " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If MapLevelValidateResources(@level, @flats, @textures) = #False
      errorText = "Map resource binding failed: " + MapLevelLastError()
    EndIf
  EndIf
  If errorText = ""
    If ProjectionInitClassic(@projection) = #False
      errorText = "Cannot initialize the classic 320x200 projection: " + ProjectionLastError()
    EndIf
  EndIf
  If errorText = ""
    If WallRenderPlayerStartView(@level, @view, @thingIndex, @subsectorIndex,
                                 @sectorIndex) = #False
      errorText = "Cannot derive the player-one start view: " + WallRenderLastError()
    EndIf
  EndIf
  If errorText = "" And SkyEnabled
    If SkyConfigFromMapName(canonical, @skyConfig) = #False
      errorText = "Cannot resolve the episode sky identity: " + SkyMappingLastError()
    EndIf
  EndIf
  If errorText = "" And MaskedEnabled
    If MaskedRenderConfigInit(@maskedConfig, #True) = #False
      errorText = "Cannot initialize the masked renderer: " + MaskedDrawLastError()
    EndIf
  EndIf
  If errorText = "" And SpriteEnabled
    If SpriteCatalogBuild(@spriteCatalog) = #False
      errorText = "Cannot build the S_START/S_END sprite catalog: " + SpriteLastError()
    Else
      spriteCatalogBuilt = #True
      If SpriteRenderConfigInit(@spriteConfig, #True, @spriteCatalog) = #False
        errorText = "Cannot initialize the sprite renderer: " + SpriteRenderLastError()
      EndIf
    EndIf
  EndIf
  If errorText = "" And PSpriteEnabled
    If SpriteEnabled = 0
      errorText = "PSprite mode requires the world sprite/masked pipeline."
    ElseIf PSpriteConfigInit(@pspriteConfig, WeaponId, WeaponFlash, @spriteCatalog) = #False
      errorText = "Cannot initialize the PSprite renderer: " + PSpriteProjectLastError()
    EndIf
  EndIf
  If errorText = ""
    If SpriteEnabled <> 0
      If PSpriteEnabled <> 0
        frameOk = PlaneRenderFrame(@level, @view, @projection, @flats, @textures,
                                   @colormap, @target, @renderResult, #True, 0,
                                   @skyConfig, @maskedConfig, @spriteConfig,
                                   @pspriteConfig, *animPtr)
      Else
        frameOk = PlaneRenderFrame(@level, @view, @projection, @flats, @textures,
                                   @colormap, @target, @renderResult, #True, 0,
                                   @skyConfig, @maskedConfig, @spriteConfig,
                                   0, *animPtr)
      EndIf
    ElseIf MaskedEnabled <> 0
      frameOk = PlaneRenderFrame(@level, @view, @projection, @flats, @textures,
                                 @colormap, @target, @renderResult, #True, 0,
                                 @skyConfig, @maskedConfig, 0, 0, *animPtr)
    ElseIf SkyEnabled
      frameOk = PlaneRenderFrame(@level, @view, @projection, @flats, @textures,
                                 @colormap, @target, @renderResult, #True, 0,
                                 @skyConfig, 0, 0, 0, *animPtr)
    Else
      frameOk = PlaneRenderFrame(@level, @view, @projection, @flats, @textures,
                                 @colormap, @target, @renderResult, #True, 0, 0,
                                 0, 0, 0, *animPtr)
    EndIf
    If frameOk = #False
      errorText = "Cannot render the combined wall+plane frame: " + PlaneRenderLastError()
    ElseIf PlaneRenderGetStats(@renderResult, @spanCount, @segmentCount, 0,
                                @texturePlanCount, 0,
                                @visplanes, @regularVisplanes, @skyVisplanes,
                                @emptyVisplanes, @populatedVisplanes,
                                @skyDeferredBands, @skyDeferredPixels,
                                @planeSpans, @planePixels,
                                @planeOpenedRows, @planeClosedRows,
                                @planeRowCacheHits, @planeRowCacheMisses,
                                @planeColormapTexels,
                                @floorVisplanes, @ceilingVisplanes,
                                @floorPixels, @ceilingPixels,
                                @findCalls, @findReuse, @findCreate,
                                @checkCalls, @checkMerges, @checkSplits,
                                @markCeilingCalls, @markFloorCalls,
                                @markCeilingBands, @markFloorBands,
                                @timelineVisits, @timelineEvents,
                                @zeroSpanVisits, @skyFindVisits, @regularFindVisits,
                                0, 0, 0, 0,
                                @wallProcessedColumns, @wallTextureColumnsComputed,
                                @wallMiddlePixels, @wallUpperPixels, @wallLowerPixels,
                                @wallDrawnPixels, 0, 0, 0, @wallDrawRanges,
                                @wallEmptyColumns, @wallClippedColumns,
                                @wallOutOfFrameColumns, @wallTextureSamples, 0, 0,
                                @wallCoveredPixels, @nonzeroBytes, @zeroBytes,
                                @composedTextures, @requestedReferences,
                                @reusedReferences, @maskedMidSpans, @shortTextures,
                                @textureCacheAlloc, @flatCacheCount, 0,
                                0, @flatCacheUnique, @flatCacheLoaded, 0,
                                @planeFrameAlloc, @timelineAlloc, @zlightAlloc,
                                @wallTableAlloc, @visibilityAlloc, @clipAlloc,
                                @frameAlloc, @coverageAlloc, @metadataAlloc,
                                @allocations,
                                @visitedNodes, @visitedSubsectors, @processedSegs,
                                0, 0, 0, 0, 0, 0, @hash) = #False
      errorText = "Cannot read the combined frame statistics: " + PlaneRenderLastError()
    ElseIf planePixels <= 0
      errorText = "The combined frame contains zero regular floor/ceiling flat pixels."
    ElseIf wallDrawnPixels <= 0
      errorText = "The combined frame contains zero textured wall pixels."
    ElseIf nonzeroBytes <= 0
      errorText = "The combined frame contains zero nonzero palette bytes."
    ElseIf wallCoveredPixels + renderResult\WallSourceOverlaps <> wallDrawnPixels
      errorText = "Wall coverage marks plus verified closed-door source overlaps disagree with painted wall pixels."
    ElseIf renderResult\WallSourceOverlapsVerified <> renderResult\WallSourceOverlaps
      errorText = "Closed-door source overlaps were not all producer-verified."
    Else
      wallSourceOverlaps = renderResult\WallSourceOverlaps
      wallSourceOverlapsVerified = renderResult\WallSourceOverlapsVerified
      provenanceEnabled = renderResult\ProvenanceEnabled
      provenanceAlloc = renderResult\ProvenanceAllocations
      provenanceBytes = renderResult\ProvenanceBytes
    EndIf
  EndIf
  If errorText = "" And *animPtr <> 0
    If PlaneRenderGetAnimationStats(@renderResult, @animEnabled, @animLevelTime,
                                    @animTextureCycles, @animFlatCycles,
                                    @animTextureMapped, @animTextureChanged,
                                    @animFlatMapped, @animFlatChanged,
                                    @animOverlapEntries, @animTranslatedFlatRefs,
                                    @animAllocations, @animTableBytes,
                                    @animTableHash, @animTranslatedWallRefs) = #False
      errorText = "Cannot read the animation statistics: " + PlaneRenderLastError()
    EndIf
  EndIf

  If errorText = "" And SkyEnabled
    If PlaneRenderGetSkyStats(@renderResult, @skyResultEnabled, @skyEpisode,
                              @skyTextureIndex, @skyTextureWidth, @skyTextureHeight,
                              @skyWidthMask, @skyComposed, @skyTextureAlloc,
                              @skyMaskAlloc, @skyNonEmpty, @skyEmptyPlanes,
                              @skyMarkedBands, @skyMarkedPixels, @skyDrawnBands,
                              @skyDrawnPixels, @skySampledTexels,
                              @skyShortFallbacks, @skyUncoveredTexels,
                              @skyOverlapAttempts, @skyOutOfBounds,
                              @skyWallUnique, @skyRegularUnique, @skySkyUnique,
                              @skyUncoveredPixels, @skyMaskBytes) = #False
      errorText = "Cannot read the sky frame statistics: " + PlaneRenderLastError()
    ElseIf skyMarkedBands > 0
      If skyComposed <> 1
        errorText = "Sky mode found marked bands but did not compose the episode texture once."
      ElseIf skyDrawnBands <> skyMarkedBands Or skyDrawnPixels <> skyMarkedPixels
        errorText = "Sky mode marked/drawn band accounting disagrees."
      ElseIf skyOverlapAttempts <> 0 Or skyOutOfBounds <> 0
        errorText = "Sky mode reported overlap or out-of-bounds attempts."
      ElseIf skyWallUnique + skyRegularUnique + skySkyUnique + skyUncoveredPixels <> 64000
        errorText = "Sky mode layer coverage does not sum to the canonical frame."
      EndIf
    ElseIf skyComposed <> 0 Or skyDrawnPixels <> 0
      errorText = "Sky mode with no visible bands composed/drew sky resources."
    EndIf
    If errorText = "" And (skyDeferredBands <> 0 Or skyDeferredPixels <> 0)
      errorText = "Sky mode left F_SKY1 deferred instead of drawing it."
    EndIf
  EndIf

  If errorText = "" And MaskedEnabled
    If PlaneRenderGetMaskedStats(@renderResult, @maskedResultEnabled,
                                 @drawSegCount, @drawSegMaskedRecords,
                                 @drawSegMaskedCells, @drawSegCaptured,
                                 @drawSegConsumed, @drawSegPending,
                                 @drawSegSilNone, @drawSegSilTop,
                                 @drawSegSilBottom, @drawSegSilBoth,
                                 @drawSegTopSnapshots, @drawSegBottomSnapshots,
                                 @drawSegConstantTop, @drawSegConstantBottom,
                                 @drawSegRecordBytes, @drawSegClipBytes,
                                 @drawSegPendingBytes, @drawSegTotalBytes,
                                 @drawSegAlloc, @maskedCacheCount,
                                 @maskedCacheDirectTextures,
                                 @maskedCacheFallbackTextures,
                                 @maskedCacheDirectColumns,
                                 @maskedCacheFallbackColumns,
                                 @maskedCacheDirectPosts,
                                 @maskedCacheFallbackRuns,
                                 @maskedCacheDataBytes, @maskedCachePeakBytes,
                                 @maskedCacheAlloc, @maskedProcessedRecords,
                                 @maskedProcessedColumns, @maskedSkippedConsumed,
                                 @maskedEmptyColumns, @maskedPosts,
                                 @maskedPostRows, @maskedWrites,
                                 @maskedUniquePixels, @maskedRepeatedWrites,
                                 @maskedOutOfPostSamples, @maskedClippedPosts,
                                 @maskedClampedRows, @maskedOffscreenRows,
                                 @maskedBaseWall, @maskedBaseRegular,
                                 @maskedBaseSky, @maskedBaseUncovered,
                                 @maskedChangedBytes, @maskedOutsideDiff,
                                 @maskedOverlayBytes, @maskedBaseCopyBytes,
                                 @maskedBaseHash, @maskedFinalHash,
                                 @maskedOverlayAlloc) = #False
      errorText = "Cannot read masked overlay statistics: " + PlaneRenderLastError()
    ElseIf maskedResultEnabled = 0
      errorText = "Masked mode did not publish its overlay result."
    ElseIf drawSegCaptured <> drawSegMaskedCells Or
           drawSegConsumed <> drawSegMaskedCells Or drawSegPending <> 0
      errorText = "Masked mode capture/consumption accounting disagrees."
    ElseIf maskedWrites <> maskedUniquePixels + maskedRepeatedWrites
      errorText = "Masked mode writes do not equal unique plus repeated overlay pixels."
    ElseIf SpriteEnabled
      If maskedBaseWall + maskedBaseRegular + maskedBaseSky + maskedBaseUncovered <> renderResult\SpriteUnionUnique
        errorText = "Sprite union base intersections do not sum to the unique overlay pixels."
      ElseIf maskedOutsideDiff <> 0 Or renderResult\SpriteMaskErrors <> 0
        errorText = "Sprite union changed bytes outside its overlay coverage or found bad mask bits."
      ElseIf maskedChangedBytes > renderResult\SpriteUnionUnique
        errorText = "Sprite union changed more bytes than its unique overlay pixels."
      EndIf
    ElseIf maskedBaseWall + maskedBaseRegular + maskedBaseSky + maskedBaseUncovered <> maskedUniquePixels
      errorText = "Masked mode base intersections do not sum to the unique overlay pixels."
    ElseIf maskedOutsideDiff <> 0
      errorText = "Masked mode changed bytes outside its overlay coverage."
    ElseIf maskedChangedBytes > maskedUniquePixels
      errorText = "Masked mode changed more bytes than its unique overlay pixels."
    EndIf
  EndIf

  If errorText = ""
    WADClose()
    wadOpened = #False
  EndIf

  If errorText = ""
    PrintN(#DoomPB_Name + " " + #DoomPB_Version)
    PrintN("Map: " + canonical)
    PrintN("PLAYPAL colors: " + Str(paletteCount))
    PrintN("PNAMES names: " + Str(pnamesCount) + ", textures: " + Str(textureCount) +
           ", flats: " + Str(flatCount) + ", COLORMAP tables: " + Str(colormapCount))
    PrintN("Player-one THING index: " + Str(thingIndex) +
           ", subsector: " + Str(subsectorIndex) + ", floor sector: " + Str(sectorIndex))
    PrintN("View height source: player start floor + VIEWHEIGHT 41 units (static, no bob).")
    PrintN("Visible wall spans: " + Str(spanCount) + ", M3-05 plans: " +
           Str(segmentCount) + ", textured material plans: " + Str(texturePlanCount))
    PrintN("Visplanes: created " + Str(visplanes) + ", regular " + Str(regularVisplanes) +
           ", sky " + Str(skyVisplanes) + ", empty " + Str(emptyVisplanes) +
           ", used/populated " + Str(populatedVisplanes))
    PrintN("Plane roles: floor " + Str(floorVisplanes) + ", ceiling " + Str(ceilingVisplanes) +
           "; floor pixels " + Str(floorPixels) + ", ceiling pixels " + Str(ceilingPixels) +
           ", regular flat pixels total " + Str(planePixels))
    If SkyEnabled
      PrintN("Sky mode: episode " + Str(skyEpisode) + " (" +
             SkyTextureNameForEpisode(skyEpisode) + ")")
      If skyMarkedBands > 0
        PrintN("Sky texture: catalog index " + Str(skyTextureIndex) + ", " +
               Str(skyTextureWidth) + "x" + Str(skyTextureHeight) + ", width mask " +
               Str(skyWidthMask) + ", composed " + Str(skyComposed) +
               " (allocations " + Str(skyTextureAlloc) + ").")
        PrintN("Sky bands: marked " + Str(skyMarkedBands) + "/drawn " +
               Str(skyDrawnBands) + ", pixels marked " + Str(skyMarkedPixels) +
               "/drawn " + Str(skyDrawnPixels) + "; texels sampled " +
               Str(skySampledTexels) + ", short-row fallbacks " +
               Str(skyShortFallbacks) + ", uncovered texels " +
               Str(skyUncoveredTexels) + ", COLORMAP map 0.")
        PrintN("Sky layer coverage: wall " + Str(skyWallUnique) + ", regular " +
               Str(skyRegularUnique) + ", sky " + Str(skySkyUnique) +
               ", uncovered " + Str(skyUncoveredPixels) + " (total 64000); masks " +
               Str(skyMaskBytes) + " bytes.")
        PrintN("Sky visplanes: nonempty " + Str(skyNonEmpty) + ", empty " +
               Str(skyEmptyPlanes) + "; overlap/OOB attempts " +
               Str(skyOverlapAttempts) + "/" + Str(skyOutOfBounds) + ".")
      Else
        PrintN("Sky mode: no visible marked F_SKY1 bands; the frame is identical to " +
               "--show-planes and no sky texture was composed.")
      EndIf
      PrintN("Sky (F_SKY1) deferred: bands " + Str(skyDeferredBands) + ", pixels " +
             Str(skyDeferredPixels) + " (zero in a successful sky frame).")
    Else
      PrintN("Sky (F_SKY1) deferred: visplanes " + Str(skyVisplanes) + ", bands " +
             Str(skyDeferredBands) + ", pixels " + Str(skyDeferredPixels) +
             " (background, no flat load/draw).")
    EndIf
    If MaskedEnabled
      PrintN("Masked drawsegs: records " + Str(drawSegCount) + ", masked " +
             Str(drawSegMaskedRecords) + "/columns " + Str(drawSegMaskedCells) +
             "; captured " + Str(drawSegCaptured) + ", consumed " +
             Str(drawSegConsumed) + ", pending " + Str(drawSegPending) + ".")
      PrintN("Drawseg silhouettes: none " + Str(drawSegSilNone) + ", top " +
             Str(drawSegSilTop) + ", bottom " + Str(drawSegSilBottom) +
             ", both " + Str(drawSegSilBoth) + "; top snapshots " +
             Str(drawSegTopSnapshots) + ", bottom snapshots " +
             Str(drawSegBottomSnapshots) + ", constant top/bottom " +
             Str(drawSegConstantTop) + "/" + Str(drawSegConstantBottom) + ".")
      PrintN("Drawseg storage: records " + Str(drawSegRecordBytes) + " bytes, openings " +
             Str(drawSegClipBytes) + ", pending " + Str(drawSegPendingBytes) +
             ", total " + Str(drawSegTotalBytes) + " bytes, allocations " +
             Str(drawSegAlloc) + ".")
      PrintN("Masked cache: unique " + Str(maskedCacheCount) + " (direct textures " +
             Str(maskedCacheDirectTextures) + ", fallback " +
             Str(maskedCacheFallbackTextures) + "); direct columns " +
             Str(maskedCacheDirectColumns) + ", fallback columns " +
             Str(maskedCacheFallbackColumns) + "; direct posts " +
             Str(maskedCacheDirectPosts) + ", fallback runs " +
             Str(maskedCacheFallbackRuns) + ".")
      PrintN("Masked cache memory: payload " + Str(maskedCacheDataBytes) +
             " bytes, peak " + Str(maskedCachePeakBytes) + ", allocations " +
             Str(maskedCacheAlloc) + ".")
      PrintN("Masked overlay: records " + Str(maskedProcessedRecords) +
             ", columns " + Str(maskedProcessedColumns) + ", skipped consumed " +
             Str(maskedSkippedConsumed) + ", empty " + Str(maskedEmptyColumns) +
             "; posts " + Str(maskedPosts) + ", post rows " + Str(maskedPostRows) + ".")
      PrintN("Masked post pixels: writes " + Str(maskedWrites) + ", unique " +
             Str(maskedUniquePixels) + ", repeated " + Str(maskedRepeatedWrites) +
             ", out-of-post samples " + Str(maskedOutOfPostSamples) +
             ", clipped posts " + Str(maskedClippedPosts) + ", clamped rows " +
             Str(maskedClampedRows) + ", offscreen rows " + Str(maskedOffscreenRows) + ".")
      PrintN("Masked base intersections: wall " + Str(maskedBaseWall) + ", regular " +
             Str(maskedBaseRegular) + ", sky " + Str(maskedBaseSky) + ", uncovered " +
             Str(maskedBaseUncovered) + "; changed bytes " + Str(maskedChangedBytes) +
             ", outside-overlay differences " + Str(maskedOutsideDiff) + ".")
      PrintN("Masked overlay storage: mask " + Str(maskedOverlayBytes) + " bytes, base copy " +
             Str(maskedBaseCopyBytes) + ", allocations " + Str(maskedOverlayAlloc) + ".")
      PrintN("Masked base/final hashes: " + WallFrameHashHex64(maskedBaseHash) + " / " +
             WallFrameHashHex64(maskedFinalHash) + ".")
    EndIf
    If SpriteEnabled
      If PlaneRenderGetSpriteStats(@renderResult, @spriteStats) = #False
        errorText = "Cannot read the sprite statistics: " + PlaneRenderLastError()
      Else
        PrintN("Sprite policy: single-player Ultra-Violence (skill bit 4), initial spawnstate, static frame.")
        PrintN("Sprite THINGS: total " + Str(spriteStats\Things) + ", admitted " +
               Str(spriteStats\Admitted) + ", listed " + Str(spriteStats\Listed) +
               "; starts " + Str(spriteStats\FilteredStart) + ", deathmatch " +
               Str(spriteStats\FilteredDeathmatch) + ", MP " +
               Str(spriteStats\FilteredMultiplayer) + ", skill " +
               Str(spriteStats\FilteredSkill) + ", no-sector " +
               Str(spriteStats\FilteredNoSector) + ", nonpositive " +
               Str(spriteStats\RejectedNonpositive) + ", commercial-only " +
               Str(spriteStats\RejectedCommercialOnly) + ".")
        PrintN("Sprite BSP/sector visits: " + Str(spriteStats\SectorVisits) +
               ", unique sectors " + Str(spriteStats\UniqueSectors) +
               ", duplicate " + Str(spriteStats\DuplicateVisits) +
               ", zero-wallspan visits " + Str(spriteStats\ZeroSpanVisits) + ".")
        PrintN("Sprite projection: processed " + Str(spriteStats\Projected) +
               ", visible " + Str(spriteStats\Visible) + "; rejects near/behind " +
               Str(spriteStats\RejectedNear) + ", side " + Str(spriteStats\RejectedSide) +
               ", right " + Str(spriteStats\RejectedOffRight) + ", left " +
               Str(spriteStats\RejectedOffLeft) + ", empty " +
               Str(spriteStats\RejectedEmpty) + ", bad scale " +
               Str(spriteStats\RejectedBadScale) + ".")
        PrintN("Sprite resources: frame sets " + Str(spriteStats\FrameSetCount) +
               ", selected patches " + Str(spriteStats\RequestCount) +
               ", cache entries " + Str(spriteStats\CacheCount) + ", posts " +
               Str(spriteStats\CachePosts) + ", column/post/data bytes " +
               Str(spriteStats\CacheColumnBytes) + "/" + Str(spriteStats\CachePostBytes) +
               "/" + Str(spriteStats\CacheDataBytes) + ", peak " +
               Str(spriteStats\CachePeakBytes) + ", allocations " +
               Str(spriteStats\CacheAllocations) + ".")
        PrintN("Sprite draw: sprites " + Str(spriteStats\Drawn) + " (empty " +
               Str(spriteStats\Empty) + "), columns " + Str(spriteStats\ProcessedColumns) +
               ", posts " + Str(spriteStats\Posts) + ", post rows " +
               Str(spriteStats\PostRows) + ", writes " + Str(spriteStats\Writes) +
               ", unique " + Str(spriteStats\UniquePixels) + ", repeated " +
               Str(spriteStats\RepeatedWrites) + ".")
        PrintN("Sprite lighting/fuzz: fullbright pixels " + Str(spriteStats\FullbrightPixels) +
               ", fuzz pixels " + Str(spriteStats\FuzzPixels) +
               " (deterministic COLORMAP map 6, fuzzpos reset per frame).")
        PrintN("Sprite clipping: clipped posts " + Str(spriteStats\ClippedPosts) +
               ", empty " + Str(spriteStats\EmptyPosts) + ", offscreen rows " +
               Str(spriteStats\OffscreenRows) + ", clamped rows " +
               Str(spriteStats\ClampedRows) + ", out-of-post samples " +
               Str(spriteStats\OutOfPostSamples) + "; drawsegs scanned " +
               Str(spriteStats\DrawsegsScanned) + ", top/bottom assigned " +
               Str(spriteStats\TopAssigned) + "/" + Str(spriteStats\BottomAssigned) +
               ", side checks " + Str(spriteStats\TieSideChecks) + " (" +
               Str(spriteStats\TieSideTrue) + " behind).")
        PrintN("Sprite/masked interleave: partial calls " + Str(spriteStats\MaskedPartialCalls) +
               ", partial columns " + Str(spriteStats\MaskedPartialColumns) +
               ", consumed-before-sprite " + Str(spriteStats\MaskedPartialConsumed) +
               "; final calls " + Str(spriteStats\MaskedFinalCalls) + ", final columns " +
               Str(spriteStats\MaskedFinalColumns) + ", skipped consumed " +
               Str(spriteStats\MaskedFinalConsumed) + ".")
        PrintN("Sprite union audit: sprite/masked union " + Str(spriteStats\UnionUnique) +
               ", intersection " + Str(spriteStats\MaskedIntersection) +
               ", outside diff " + Str(spriteStats\OutsideDiff) + ", mask errors " +
               Str(spriteStats\MaskErrors) + ", changed bytes " +
               Str(spriteStats\ChangedBytes) + "; overlay bytes " +
               Str(spriteStats\OverlayBytes) + ".")
        PrintN("Sprite memory: work bytes " + Str(spriteStats\WorkBytes) +
               ", allocations " + Str(spriteStats\Allocations) + ".")
      EndIf
    EndIf
    If PSpriteEnabled
      If PlaneRenderGetPSpriteStats(@renderResult, @pspriteStats) = #False
        errorText = "Cannot read the PSprite statistics: " + PlaneRenderLastError()
      Else
        pspriteResultEnabled = pspriteStats\Enabled
        pspriteSuppressed = pspriteStats\Suppressed
        pspriteActiveSlots = pspriteStats\ActiveSlots
        pspriteWeaponId = pspriteStats\WeaponId
        pspriteFlashEnabled = pspriteStats\FlashEnabled
        pspriteSector = pspriteStats\Sector
        pspriteSectorLight = pspriteStats\SectorLight
        pspriteLightNum = pspriteStats\LightNum
        pspriteExtraLight = pspriteStats\ExtraLight
        pspriteInvisibility = pspriteStats\Invisibility
        pspriteFuzzActive = pspriteStats\FuzzActive
        pspriteWeaponState = pspriteStats\WeaponState
        pspriteFlashState = pspriteStats\FlashState
        pspriteWeaponPatch = pspriteStats\WeaponPatch
        pspriteFlashPatch = pspriteStats\FlashPatch
        pspriteWeaponFrame = pspriteStats\WeaponFrame
        pspriteFlashFrame = pspriteStats\FlashFrame
        pspriteWeaponFlip = pspriteStats\WeaponFlip
        pspriteFlashFlip = pspriteStats\FlashFlip
        pspriteWeaponSX = pspriteStats\WeaponSX
        pspriteFlashSX = pspriteStats\FlashSX
        pspriteWeaponSY = pspriteStats\WeaponSY
        pspriteFlashSY = pspriteStats\FlashSY
        pspriteWeaponX1Raw = pspriteStats\WeaponX1Raw
        pspriteWeaponX2Raw = pspriteStats\WeaponX2Raw
        pspriteFlashX1Raw = pspriteStats\FlashX1Raw
        pspriteFlashX2Raw = pspriteStats\FlashX2Raw
        pspriteWeaponX1 = pspriteStats\WeaponX1
        pspriteWeaponX2 = pspriteStats\WeaponX2
        pspriteFlashX1 = pspriteStats\FlashX1
        pspriteFlashX2 = pspriteStats\FlashX2
        pspriteWeaponScale = pspriteStats\WeaponScale
        pspriteFlashScale = pspriteStats\FlashScale
        pspriteWeaponXiscale = pspriteStats\WeaponXiscale
        pspriteFlashXiscale = pspriteStats\FlashXiscale
        pspriteWeaponStartFrac = pspriteStats\WeaponStartFrac
        pspriteFlashStartFrac = pspriteStats\FlashStartFrac
        pspriteWeaponTextureMid = pspriteStats\WeaponTextureMid
        pspriteFlashTextureMid = pspriteStats\FlashTextureMid
        pspriteWeaponLightMap = pspriteStats\WeaponLightMap
        pspriteFlashLightMap = pspriteStats\FlashLightMap
        pspriteWeaponVisible = pspriteStats\WeaponVisible
        pspriteFlashVisible = pspriteStats\FlashVisible
        pspriteWeaponDrawn = pspriteStats\WeaponDrawn
        pspriteFlashDrawn = pspriteStats\FlashDrawn
        pspriteCacheCount = pspriteStats\CacheCount
        pspriteCachePosts = pspriteStats\CachePosts
        pspriteCacheColumnBytes = pspriteStats\CacheColumnBytes
        pspriteCachePostBytes = pspriteStats\CachePostBytes
        pspriteCacheDataBytes = pspriteStats\CacheDataBytes
        pspriteCachePeakBytes = pspriteStats\CachePeakBytes
        pspriteCacheAlloc = pspriteStats\CacheAllocations
        pspriteWeaponWrites = pspriteStats\WeaponWrites
        pspriteWeaponUnique = pspriteStats\WeaponUnique
        pspriteWeaponRepeated = pspriteStats\WeaponRepeated
        pspriteWeaponFullbright = pspriteStats\WeaponFullbright
        pspriteWeaponFuzz = pspriteStats\WeaponFuzz
        pspriteWeaponClipped = pspriteStats\WeaponClipped
        pspriteWeaponEmpty = pspriteStats\WeaponEmpty
        pspriteWeaponOffscreen = pspriteStats\WeaponOffscreen
        pspriteWeaponClamped = pspriteStats\WeaponClamped
        pspriteWeaponOutOfPost = pspriteStats\WeaponOutOfPost
        pspriteFlashWrites = pspriteStats\FlashWrites
        pspriteFlashUnique = pspriteStats\FlashUnique
        pspriteFlashRepeated = pspriteStats\FlashRepeated
        pspriteFlashFullbright = pspriteStats\FlashFullbright
        pspriteFlashFuzz = pspriteStats\FlashFuzz
        pspriteFlashClipped = pspriteStats\FlashClipped
        pspriteFlashEmpty = pspriteStats\FlashEmpty
        pspriteFlashOffscreen = pspriteStats\FlashOffscreen
        pspriteFlashClamped = pspriteStats\FlashClamped
        pspriteFlashOutOfPost = pspriteStats\FlashOutOfPost
        pspriteWeaponColumns = pspriteStats\WeaponColumns
        pspriteFlashColumns = pspriteStats\FlashColumns
        pspriteWeaponPosts = pspriteStats\WeaponPosts
        pspriteFlashPosts = pspriteStats\FlashPosts
        pspriteWeaponPostRows = pspriteStats\WeaponPostRows
        pspriteFlashPostRows = pspriteStats\FlashPostRows
        pspriteIntersection = pspriteStats\Intersection
        pspriteUnionUnique = pspriteStats\UnionUnique
        pspriteTotalWrites = pspriteStats\TotalWrites
        pspriteTotalRepeated = pspriteStats\TotalRepeated
        pspriteOutsideDiff = pspriteStats\OutsideDiff
        pspriteMaskErrors = pspriteStats\MaskErrors
        pspriteChangedBytes = pspriteStats\ChangedBytes
        pspriteOverlayBytes = pspriteStats\OverlayBytes
        pspriteBaseHash = pspriteStats\BaseHash
        pspriteFinalHash = pspriteStats\FinalHash
        pspriteWorkBytes = pspriteStats\WorkBytes
        pspriteAllocations = pspriteStats\Allocations
        pspriteFuzzStart = pspriteStats\FuzzStart
        pspriteFuzzEnd = pspriteStats\FuzzEnd

        If pspriteResultEnabled = 0
          errorText = "PSprite mode did not publish its overlay result."
        ElseIf pspriteSuppressed <> 0
          errorText = "PSprite mode was suppressed by a side-view offset in the public preview."
        ElseIf pspriteActiveSlots < 1
          errorText = "PSprite mode produced no active ready weapon slot."
        ElseIf pspriteWeaponState < 0 Or pspriteWeaponPatch <= 0
          errorText = "PSprite ready state/patch is unresolved."
        ElseIf pspriteWeaponVisible = 0 Or pspriteWeaponDrawn = 0 Or pspriteWeaponWrites <= 0
          errorText = "PSprite ready weapon is not visible/written in the canonical preview."
        ElseIf pspriteWeaponWrites <> pspriteWeaponUnique + pspriteWeaponRepeated
          errorText = "PSprite weapon writes do not equal unique plus repeated pixels."
        ElseIf pspriteFlashEnabled <> 0 And pspriteFlashState < 0
          errorText = "PSprite flash preview requested but its state is unresolved."
        ElseIf pspriteFlashEnabled <> 0 And pspriteFlashWrites <> pspriteFlashUnique + pspriteFlashRepeated
          errorText = "PSprite flash writes do not equal unique plus repeated pixels."
        ElseIf pspriteUnionUnique <> pspriteWeaponUnique + pspriteFlashUnique - pspriteIntersection
          errorText = "PSprite union does not equal weapon+flash-intersection."
        ElseIf pspriteTotalWrites <> pspriteWeaponWrites + pspriteFlashWrites
          errorText = "PSprite total writes disagree with per-layer writes."
        ElseIf pspriteTotalRepeated <> pspriteTotalWrites - pspriteUnionUnique
          errorText = "PSprite total repeated writes disagree with the union."
        ElseIf pspriteOutsideDiff <> 0 Or pspriteMaskErrors <> 0
          errorText = "PSprite overlay changed bytes outside its union or found bad mask bits."
        ElseIf pspriteChangedBytes > pspriteUnionUnique
          errorText = "PSprite overlay changed more bytes than its union."
        ElseIf pspriteBaseHash <> maskedFinalHash
          errorText = "PSprite pre-weapon hash differs from the world/masked stage hash."
        ElseIf pspriteFinalHash <> hash
          errorText = "PSprite final hash differs from the published frame hash."
        EndIf
        If errorText = ""
          PrintN("PSprite mode: static ready-state overlay (no tics/actions/firing/ammo).")
          PrintN("PSprite weapon: " + WeaponVisualDefsWeaponName(pspriteWeaponId) +
                 " (id " + Str(pspriteWeaponId) + "), ready state " +
                 Str(pspriteWeaponState) + " (" +
                 WeaponVisualDefsStateName(pspriteWeaponState) + "), patch lump " +
                 Str(pspriteWeaponPatch) + ", frame " + Str(pspriteWeaponFrame) +
                 ", flip " + Str(pspriteWeaponFlip) + ".")
          If pspriteFlashEnabled <> 0
            PrintN("PSprite flash (diagnostic composite): state " +
                   Str(pspriteFlashState) + " (" +
                   WeaponVisualDefsStateName(pspriteFlashState) + "), patch lump " +
                   Str(pspriteFlashPatch) + ", frame " + Str(pspriteFlashFrame) +
                   ", flip " + Str(pspriteFlashFlip) + "; drawn after the weapon.")
          Else
            PrintN("PSprite flash: inactive (no flash resource loaded).")
          EndIf
          PrintN("PSprite camera light: sector " + Str(pspriteSector) + ", lightlevel " +
                 Str(pspriteSectorLight) + ", lightnum " + Str(pspriteLightNum) +
                 ", extralight " + Str(pspriteExtraLight) + ", invisibility " +
                 Str(pspriteInvisibility) + ", fuzz " + Str(pspriteFuzzActive) +
                 "; map " + Str(pspriteWeaponLightMap) + "/" + Str(pspriteFlashLightMap) +
                 " at scale index 47.")
          PrintN("PSprite weapon geometry: sx=" + Str(pspriteWeaponSX) +
                 " sy=" + Str(pspriteWeaponSY) + ", x1raw=" + Str(pspriteWeaponX1Raw) +
                 " x2raw=" + Str(pspriteWeaponX2Raw) + ", x1=" + Str(pspriteWeaponX1) +
                 " x2=" + Str(pspriteWeaponX2) + ", scale=" + Str(pspriteWeaponScale) +
                 " iscale=" + Str(pspriteWeaponXiscale) + ", startfrac=" +
                 Str(pspriteWeaponStartFrac) + ", texturemid=" +
                 Str(pspriteWeaponTextureMid) + ".")
          If pspriteFlashEnabled <> 0
            PrintN("PSprite flash geometry: sx=" + Str(pspriteFlashSX) +
                   " sy=" + Str(pspriteFlashSY) + ", x1raw=" + Str(pspriteFlashX1Raw) +
                   " x2raw=" + Str(pspriteFlashX2Raw) + ", x1=" + Str(pspriteFlashX1) +
                   " x2=" + Str(pspriteFlashX2) + ", scale=" + Str(pspriteFlashScale) +
                   " iscale=" + Str(pspriteFlashXiscale) + ", startfrac=" +
                   Str(pspriteFlashStartFrac) + ", texturemid=" +
                   Str(pspriteFlashTextureMid) + ".")
          EndIf
          PrintN("PSprite cache: entries " + Str(pspriteCacheCount) + ", posts " +
                 Str(pspriteCachePosts) + ", column/post/data bytes " +
                 Str(pspriteCacheColumnBytes) + "/" + Str(pspriteCachePostBytes) + "/" +
                 Str(pspriteCacheDataBytes) + ", peak " + Str(pspriteCachePeakBytes) +
                 ", allocations " + Str(pspriteCacheAlloc) + ".")
          PrintN("PSprite weapon draw: columns " + Str(pspriteWeaponColumns) +
                 ", posts " + Str(pspriteWeaponPosts) + ", rows " +
                 Str(pspriteWeaponPostRows) + ", writes " + Str(pspriteWeaponWrites) +
                 ", unique " + Str(pspriteWeaponUnique) + ", repeated " +
                 Str(pspriteWeaponRepeated) + ", fullbright " +
                 Str(pspriteWeaponFullbright) + ", fuzz " + Str(pspriteWeaponFuzz) +
                 ", clipped " + Str(pspriteWeaponClipped) + ", empty " +
                 Str(pspriteWeaponEmpty) + ", offscreen " + Str(pspriteWeaponOffscreen) +
                 ", clamped " + Str(pspriteWeaponClamped) + ", out-of-post " +
                 Str(pspriteWeaponOutOfPost) + ".")
          If pspriteFlashEnabled <> 0
            PrintN("PSprite flash draw: columns " + Str(pspriteFlashColumns) +
                   ", posts " + Str(pspriteFlashPosts) + ", rows " +
                   Str(pspriteFlashPostRows) + ", writes " + Str(pspriteFlashWrites) +
                   ", unique " + Str(pspriteFlashUnique) + ", repeated " +
                   Str(pspriteFlashRepeated) + ", fullbright " +
                   Str(pspriteFlashFullbright) + ", fuzz " + Str(pspriteFlashFuzz) +
                   ", clipped " + Str(pspriteFlashClipped) + ", empty " +
                   Str(pspriteFlashEmpty) + ", offscreen " + Str(pspriteFlashOffscreen) +
                   ", clamped " + Str(pspriteFlashClamped) + ", out-of-post " +
                   Str(pspriteFlashOutOfPost) + ".")
          EndIf
          PrintN("PSprite union audit: weapon " + Str(pspriteWeaponUnique) +
                 " + flash " + Str(pspriteFlashUnique) + " - intersection " +
                 Str(pspriteIntersection) + " = " + Str(pspriteUnionUnique) +
                 "; total writes " + Str(pspriteTotalWrites) + ", repeated " +
                 Str(pspriteTotalRepeated) + ", changed bytes " + Str(pspriteChangedBytes) +
                 ", outside diff " + Str(pspriteOutsideDiff) + ", mask errors " +
                 Str(pspriteMaskErrors) + ", overlay bytes " + Str(pspriteOverlayBytes) + ".")
          PrintN("PSprite fuzz phase: start " + Str(pspriteFuzzStart) + ", end " +
                 Str(pspriteFuzzEnd) + " (continues the world sprite pass).")
          PrintN("PSprite base/final hashes: " + WallFrameHashHex64(pspriteBaseHash) +
                 " / " + WallFrameHashHex64(pspriteFinalHash) + ".")
          PrintN("PSprite memory: work bytes " + Str(pspriteWorkBytes) +
                 ", allocations " + Str(pspriteAllocations) + ".")
        EndIf
      EndIf
    EndIf
    PrintN("FindPlane: calls " + Str(findCalls) + ", reused " + Str(findReuse) +
           ", created " + Str(findCreate) + "; CheckPlane: calls " + Str(checkCalls) +
           ", merges " + Str(checkMerges) + ", splits " + Str(checkSplits))
    PrintN("Plane marks: ceiling calls " + Str(markCeilingCalls) + "/stored bands " +
           Str(markCeilingBands) + ", floor calls " + Str(markFloorCalls) + "/stored bands " +
           Str(markFloorBands))
    PrintN("Chronology audit: subsector visits " + Str(timelineVisits) +
           ", clip-span events " + Str(timelineEvents) + ", zero-span visits " +
           Str(zeroSpanVisits) + ", sky-find visits " + Str(skyFindVisits) +
           ", regular-find visits " + Str(regularFindVisits))
    PrintN("Plane spans: opened rows " + Str(planeOpenedRows) + ", closed rows " +
           Str(planeClosedRows) + ", horizontal spans " + Str(planeSpans) +
           "; row-cache hits " + Str(planeRowCacheHits) + ", misses " +
           Str(planeRowCacheMisses) + ", COLORMAP texels " + Str(planeColormapTexels))
    PrintN("Textured wall pixels: middle " + Str(wallMiddlePixels) + ", upper " +
           Str(wallUpperPixels) + ", lower " + Str(wallLowerPixels) + ", writes total " +
           Str(wallDrawnPixels) + "; columns " + Str(wallProcessedColumns) +
           ", texture columns " + Str(wallTextureColumnsComputed) +
           ", draw ranges " + Str(wallDrawRanges))
    PrintN("Wall clipping: clipped columns " + Str(wallClippedColumns) +
           ", empty columns " + Str(wallEmptyColumns) + ", out-of-frame columns " +
           Str(wallOutOfFrameColumns) + "; texels sampled " + Str(wallTextureSamples))
    PrintN("Explicit wall coverage: covered cells " + Str(wallCoveredPixels) +
           ", painted wall pixels " + Str(wallDrawnPixels) +
           ", producer-verified closed-door source overlaps " +
           Str(wallSourceOverlapsVerified) + "/" + Str(wallSourceOverlaps) +
           " (provenance enabled " + Str(provenanceEnabled) +
           ", allocations " + Str(provenanceAlloc) +
           ", bytes " + Str(provenanceBytes) + "); other plane overlap aborts explicitly.")
    PrintN("Used-texture cache: composed " + Str(composedTextures) +
           " from " + Str(requestedReferences) + " tier references, reused " +
           Str(reusedReferences) + "; masked middles deferred " + Str(maskedMidSpans) +
           "; short textures " + Str(shortTextures))
    PrintN("Used-flat cache: unique " + Str(flatCacheUnique) + ", loaded " +
           Str(flatCacheLoaded) + ", entries " + Str(flatCacheCount) +
           " (all while WAD open; sky never loaded).")
    PrintN("Frame palette bytes: zero " + Str(zeroBytes) + ", nonzero " +
           Str(nonzeroBytes) + " (total " + Str(#PLANERENDER_FramePixelCount) + ").")
    PrintN("Allocations: total " + Str(allocations) + " (visibility " +
           Str(visibilityAlloc) + ", plane frame " + Str(planeFrameAlloc) +
           ", timeline " + Str(timelineAlloc) + ", zlight " + Str(zlightAlloc) +
           ", wall table " + Str(wallTableAlloc) + ", texture cache " +
           Str(textureCacheAlloc) + ", clip " + Str(clipAlloc) + ", frame " +
           Str(frameAlloc) + ", coverage " + Str(coverageAlloc) + ", metadata " +
           Str(metadataAlloc) + ").")
    PrintN("Plane lighting: zlight 16x128 over COLORMAP map levels 0..31, sector light + extralight 0.")
    PrintN("Frame: 320x200 row-major indexed/COLORMAP-mapped palette plane, at " +
           Str(#VIDEO_DefaultScale) + "x nearest-neighbour presentation.")
    PrintN("Frame hash (FNV-1a64, 64000 palette bytes): " + WallFrameHashHex64(hash))
    If LevelTimeEnabled
      PrintN("Picture animation: enabled at evaluated leveltime " + Str(animLevelTime) +
             "; cycles texture " + Str(animTextureCycles) + "/flat " + Str(animFlatCycles) +
             ", mapped entries texture " + Str(animTextureMapped) + "/flat " +
             Str(animFlatMapped) + ", changed texture " + Str(animTextureChanged) +
             "/flat " + Str(animFlatChanged) + ", translated plane refs " +
             Str(animTranslatedFlatRefs) + ", overlaps " + Str(animOverlapEntries) +
             ", allocations " + Str(animAllocations) + ", table bytes " +
             Str(animTableBytes) + ", table hash " + WallFrameHashHex64(animTableHash) + ".")
    Else
      PrintN("Picture animation: disabled (identity translation tables, no allocation).")
    EndIf
    If errorText = ""
      If FrameOutPath <> ""
        If FrameOutputWriteExclusive(FrameOutPath, target\Pixels, target\PixelCount, @frameWritten) = #False
          errorText = "Cannot write frame output: " + FrameOutputLastError()
        ElseIf frameWritten <> target\PixelCount
          errorText = "Frame output byte count disagrees with the rendered frame."
        Else
          PrintN("Frame output: " + Str(frameWritten) + " raw indexed palette bytes written (no header, palette or RGB conversion).")
          exitCode = #DoomPB_ExitOk
        EndIf
      Else
        PrintN("Close the window to exit.")
        If PSpriteEnabled
          windowTitle = "DoomPB - Textured Walls + Flats + Sky + Masked + Sprites + Weapon - " + canonical
        ElseIf SpriteEnabled
          windowTitle = "DoomPB - Textured Walls + Flats + Sky + Masked + Sprites - " + canonical
        ElseIf MaskedEnabled
          windowTitle = "DoomPB - Textured Walls + Flats + Sky + Masked - " + canonical
        ElseIf SkyEnabled
          windowTitle = "DoomPB - Textured Walls + Flats + Sky - " + canonical
        Else
          windowTitle = "DoomPB - Textured Walls + Flats - " + canonical
        EndIf
        If LevelTimeEnabled
          windowTitle + " - t=" + Str(LevelTime)
        EndIf
        If VideoShowFramebuffer(@target, @palette, #VIDEO_DefaultScale, windowTitle) = #False
          errorText = "Cannot show the combined wall+plane frame: " + VideoLastError()
        Else
          exitCode = #DoomPB_ExitOk
        EndIf
      EndIf
    EndIf
  EndIf

  If errorText <> ""
    PrintN(#DoomPB_Name + ": " + errorText)
  EndIf

  ; All owned buffers/objects are released on every path; no WAD bytes retained.
  FrameBufferReset(@target)
  PlaneRenderResultReset(@renderResult)
  PicAnimFrameReset(@animFrame)
  WallViewReset(@view)
  ProjectionReset(@projection)
  MapLevelReset(@level)
  FlatCatalogReset(@flats)
  TextureCatalogReset(@textures)
  PNamesReset(@pnames)
  ColormapReset(@colormap)
  If spriteCatalogBuilt
    SpriteCatalogReset(@spriteCatalog)
  EndIf
  PaletteReset(@palette)
  If wadOpened
    WADClose()
  EndIf
  ProcedureReturn exitCode
EndProcedure

; Legacy --show-planes wrapper: identical signature/behaviour and no sky resource
; acquisition. --show-sky reuses the same resource-loading pipeline explicitly.
Procedure.i ShowPlanes(Path.s, MapName.s, LevelTimeEnabled.i = #False, LevelTime.l = 0,
                       FrameOutPath.s = "")
  ProcedureReturn ShowPlanesCore(Path, MapName, #False, #False, #False, #False, 1, #False, LevelTimeEnabled, LevelTime, FrameOutPath)
EndProcedure

Procedure.i ShowSky(Path.s, MapName.s, LevelTimeEnabled.i = #False, LevelTime.l = 0,
                    FrameOutPath.s = "")
  ProcedureReturn ShowPlanesCore(Path, MapName, #True, #False, #False, #False, 1, #False, LevelTimeEnabled, LevelTime, FrameOutPath)
EndProcedure

Procedure.i ShowMasked(Path.s, MapName.s, LevelTimeEnabled.i = #False, LevelTime.l = 0,
                       FrameOutPath.s = "")
  ProcedureReturn ShowPlanesCore(Path, MapName, #True, #True, #False, #False, 1, #False, LevelTimeEnabled, LevelTime, FrameOutPath)
EndProcedure

; M4-04 opt-in static sprite preview: sky + masked + sprites in one pipeline.
Procedure.i ShowSprites(Path.s, MapName.s, LevelTimeEnabled.i = #False, LevelTime.l = 0,
                        FrameOutPath.s = "")
  ProcedureReturn ShowPlanesCore(Path, MapName, #True, #True, #True, #False, 1, #False, LevelTimeEnabled, LevelTime, FrameOutPath)
EndProcedure

; M4-05 opt-in static ready weapon PSprite preview: world sprites + masked +
; sky, then the two ordered PSprite slots. No firing/tic/ammo simulation.
Procedure.i ShowWeapon(Path.s, MapName.s, WeaponId.i, FlashEnabled.i,
                       LevelTimeEnabled.i = #False, LevelTime.l = 0,
                       FrameOutPath.s = "")
  ProcedureReturn ShowPlanesCore(Path, MapName, #True, #True, #True, #True,
                                 WeaponId, FlashEnabled, LevelTimeEnabled, LevelTime, FrameOutPath)
EndProcedure

; ---------------------------------------------------------------------------
; M5-01 clock-only diagnostic mode (no WAD, no framebuffer, no world rendering)
; ---------------------------------------------------------------------------

Structure RunTicsClockContext
  Clock.MonotonicClock
  FirstCounter.q
  LastCounter.q
  Samples.q
EndStructure

Procedure.i RunTicsClockRead(*Ctx.RunTicsClockContext, *OutCounter.Quad)
  Protected value.q = 0

  If TimerReadSample(@*Ctx\Clock, @value) = #False
    ProcedureReturn #False
  EndIf
  If *Ctx\Samples = 0
    *Ctx\FirstCounter = value
  EndIf
  *Ctx\LastCounter = value
  *Ctx\Samples + 1
  *OutCounter\q = value
  ProcedureReturn #True
EndProcedure

Procedure.i RunTicsObserver(*Win.TicWindow, *Snapshot.GameLoopSnapshot)
  ProcedureReturn TicWindowObserver(*Win, *Snapshot)
EndProcedure

Procedure.i RunTicsEventPump(*Win.TicWindow, WaitMs.l, *OutPause.Long, *OutQuit.Long)
  ProcedureReturn TicWindowEventPump(*Win, WaitMs, *OutPause, *OutQuit)
EndProcedure

Procedure.s RunTicsHex64(Value.q)
  Protected text.s = ""
  Protected i.i
  Protected nibble.i
  Protected digit.i

  For i = 15 To 0 Step -1
    nibble = (Value >> (i * 4)) & $F
    If nibble < 10
      digit = nibble + 48
    Else
      digit = nibble + 55
    EndIf
    text + Chr(digit)
  Next
  ProcedureReturn text
EndProcedure

Procedure.s RunTicsStopReasonName(Reason.l)
  Select Reason
    Case #GAMELOOP_StopTickLimit : ProcedureReturn "TICK_LIMIT"
    Case #GAMELOOP_StopUserQuit : ProcedureReturn "USER_QUIT"
    Case #GAMELOOP_StopError : ProcedureReturn "ERROR"
  EndSelect
  ProcedureReturn "NONE"
EndProcedure

Procedure.q RunTicsUnitsToMicroseconds(Value.q, Frequency.q, *Valid.Long)
  Protected whole.q
  Protected rem.q
  Protected wholeUS.q
  Protected remProduct.q
  Protected remUS.q
  Protected resultUS.q

  *Valid\l = 0
  If Value < 0 Or Frequency <= 0
    ProcedureReturn 0
  EndIf
  whole = Value / Frequency
  rem = Value % Frequency
  If whole > 9223372036854775807 / 1000000
    ProcedureReturn 0
  EndIf
  wholeUS = whole * 1000000
  If rem > 9223372036854775807 / 1000000
    ProcedureReturn 0
  EndIf
  remProduct = rem * 1000000
  remUS = remProduct / Frequency
  If remProduct % Frequency <> 0
    remUS + 1
  EndIf
  If wholeUS > 9223372036854775807 - remUS
    ProcedureReturn 0
  EndIf
  resultUS = wholeUS + remUS
  *Valid\l = 1
  ProcedureReturn resultUS
EndProcedure

Procedure.i RunTicsDiagnostic(Requested.q, UseWindow.i)
  Protected clock.MonotonicClock
  Protected loop.GameLoop
  Protected win.TicWindow
  Protected clockCtx.RunTicsClockContext
  Protected winCreated.i = #False
  Protected loopReady.i = #False
  Protected ran.i = #False
  Protected minDelta.q = 0
  Protected maxDelta.q = 0
  Protected positiveSamples.l = 0
  Protected granularityOk.i = #False
  Protected unitsUSValid.l = 0
  Protected minUS.q = 0
  Protected elapsedUnits.q = 0
  Protected elapsedUS.q = 0
  Protected elapsedUSValid.l = 0
  Protected frequency.q = 0
  Protected waitMode.i
  Protected observerProc.i = 0
  Protected eventPumpProc.i = 0
  Protected windowData.i = 0
  Protected exitCode.i = #DoomPB_ExitFailure
  Protected stopReason.l = 0
  Protected stateHash.q = 0
  Protected stateHashOk.i = #False
  Protected errorText.s = ""

  If TimerInit(@clockCtx\Clock) = #False
    PrintN(#DoomPB_Name + ": " + TimerLastError())
    ProcedureReturn #DoomPB_ExitFailure
  EndIf
  frequency = clockCtx\Clock\Frequency
  granularityOk = TimerMeasureGranularity(@clockCtx\Clock, 4, @minDelta, @maxDelta, @positiveSamples)
  If granularityOk
    minUS = RunTicsUnitsToMicroseconds(minDelta, frequency, @unitsUSValid)
  EndIf

  clockCtx\FirstCounter = 0
  clockCtx\LastCounter = 0
  clockCtx\Samples = 0
  waitMode = #GAMELOOP_WaitDelay1
  If UseWindow <> 0
    waitMode = #GAMELOOP_WaitEventPump
    observerProc = @RunTicsObserver()
    eventPumpProc = @RunTicsEventPump()
    windowData = @win
  EndIf
  If GameLoopInit(@loop, Requested, frequency, Bool(UseWindow <> 0), waitMode,
                  @RunTicsClockRead(), @clockCtx,
                  observerProc, windowData,
                  eventPumpProc, windowData, 0, 0) = #False
    errorText = GameLoopLastError()
  Else
    loopReady = #True
    If UseWindow <> 0
      If TicWindowCreate(@win, @loop\Clock) = #False
        errorText = TicWindowLastError()
      Else
        winCreated = #True
      EndIf
    EndIf
  EndIf

  If errorText = ""
    ; First clock sample inside GameLoopRun establishes the timing epoch after
    ; window creation has completed.
    ran = GameLoopRun(@loop)
    stopReason = loop\StopReason
    If ran = #False
      errorText = GameLoopLastError()
    EndIf
  EndIf

  If winCreated
    TicWindowReset(@win)
    winCreated = #False
  EndIf

  If clockCtx\Samples >= 2 And clockCtx\LastCounter >= clockCtx\FirstCounter
    elapsedUnits = clockCtx\LastCounter - clockCtx\FirstCounter
    elapsedUS = RunTicsUnitsToMicroseconds(elapsedUnits, frequency, @elapsedUSValid)
  EndIf
  If loopReady
    stateHashOk = GameClockStateHash(@loop\Clock, @stateHash)
  EndIf

  If errorText <> ""
    PrintN(#DoomPB_Name + ": " + errorText)
  EndIf

  PrintN(#DoomPB_Name + " " + #DoomPB_Version)
  PrintN("Mode: clock-only (M5-01 diagnostic; no player/mobj/world rendering)")
  PrintN("Clock backend: " + TimerBackendName(@clockCtx\Clock))
  PrintN("Clock frequency: " + Str(frequency) + " ticks/s")
  If granularityOk
    PrintN("Timer granularity observed: intervals=" + Str(positiveSamples) +
           " min_units=" + Str(minDelta) + " max_units=" + Str(maxDelta) +
           " approx_min_us=" + Str(minUS))
  Else
    PrintN("Timer granularity observed: measurement failed: " + TimerLastError())
  EndIf
  PrintN("Rate: 35 logic Hz, 60 presentation Hz")
  PrintN("Requested outer tics: " + Str(Requested))
  If loopReady
    PrintN("Executed outer tics: " + Str(loop\ExecutedTotal) + " (gametic " + Str(loop\Clock\GameTic) + ")")
    PrintN("Active tics: " + Str(loop\Clock\ActiveTics) + ", paused tics: " + Str(loop\Clock\PausedTics))
    PrintN("Level time: " + Str(loop\Clock\LevelTime))
    PrintN("Picture update: valid=" + Str(loop\Clock\PictureUpdateValid) +
           " time=" + Str(loop\Clock\PictureUpdateTime))
    PrintN("Paused state: " + Str(loop\Clock\Paused) +
           ", pending pause parity: " + Str(loop\Clock\PausePendingParity) +
           ", quit pending: " + Str(loop\Clock\QuitPending))
    PrintN("Raw due wall-time tics: " + Str(loop\Logic\RawDueTotal) +
           ", admitted: " + Str(loop\Logic\AdmittedTotal) +
           ", dropped: " + Str(loop\Logic\DroppedTotal) +
           ", drop events: " + Str(loop\Logic\DropEvents))
    PrintN("Max batch: " + Str(loop\Logic\MaxAdmitted) +
           ", terminal-unused tics: " + Str(loop\TerminalUnusedTotal) +
           ", unexecuted plan tics: " + Str(loop\UnexecutedTotal))
    PrintN("Sample failures: " + Str(loop\SampleFailures) +
           ", pumps: " + Str(loop\Logic\PumpCount) +
           ", wait iterations: " + Str(loop\WaitIterations))
    PrintN("Logic final phase: " + Str(loop\Logic\Phase) + " / " + Str(loop\Logic\Frequency))
    PrintN("Presentation updates: " + Str(loop\PresentationUpdates) +
           ", opportunities: " + Str(loop\PresentationOpportunities) +
           ", coalesced: " + Str(loop\CoalescedPresentation))
    PrintN("Presentation final phase: " + Str(loop\Presentation\Phase) +
           " / " + Str(loop\Presentation\Frequency))
    PrintN("Elapsed counter units: " + Str(elapsedUnits) +
           " (frequency " + Str(frequency) + ", approx_us " + Str(elapsedUS) +
           ", us_valid " + Str(elapsedUSValid) + ")")
    PrintN("Stop reason: " + RunTicsStopReasonName(stopReason) +
           ", failure stage: " + GameLoopStageName(loop\FailureStage))
    PrintN("State hash (FNV-1a64 canonical): " + RunTicsHex64(stateHash) +
           " (valid " + Str(stateHashOk) + ")")
    PrintN("Summary: mode=clock-only rate=35 requested=" + Str(Requested) +
           " executed=" + Str(loop\ExecutedTotal) +
           " gametic=" + Str(loop\Clock\GameTic) +
           " active=" + Str(loop\Clock\ActiveTics) +
           " paused=" + Str(loop\Clock\PausedTics) +
           " leveltime=" + Str(loop\Clock\LevelTime) +
           " picture_valid=" + Str(loop\Clock\PictureUpdateValid) +
           " picture_time=" + Str(loop\Clock\PictureUpdateTime) +
           " raw_due=" + Str(loop\Logic\RawDueTotal) +
           " admitted=" + Str(loop\Logic\AdmittedTotal) +
           " dropped=" + Str(loop\Logic\DroppedTotal) +
           " max_batch=" + Str(loop\Logic\MaxAdmitted) +
           " terminal_unused=" + Str(loop\TerminalUnusedTotal) +
           " unexecuted=" + Str(loop\UnexecutedTotal) +
           " pumps=" + Str(loop\Logic\PumpCount) +
           " presentation_updates=" + Str(loop\PresentationUpdates) +
           " coalesced=" + Str(loop\CoalescedPresentation) +
           " elapsed_units=" + Str(elapsedUnits) +
           " frequency=" + Str(frequency) +
           " stop_reason=" + RunTicsStopReasonName(stopReason))
  Else
    PrintN("Summary: mode=clock-only rate=35 requested=" + Str(Requested) +
           " executed=0 stop_reason=ERROR")
  EndIf
  If stopReason = #GAMELOOP_StopError Or errorText <> ""
    exitCode = #DoomPB_ExitFailure
  ElseIf stopReason = #GAMELOOP_StopTickLimit Or stopReason = #GAMELOOP_StopUserQuit
    exitCode = #DoomPB_ExitOk
  EndIf

  If loopReady
    GameLoopReset(@loop)
  EndIf
  TimerReset(@clockCtx\Clock)
  ProcedureReturn exitCode
EndProcedure

Define argumentCount.i
Define argument.s
Define exitCode.i = #DoomPB_ExitOk
Define wadPath.s = ""
Define dumpInfo.i = #False
Define lumpInfo.i = #False
Define lumpName.s = ""
Define showTitle.i = #False
Define mapInfo.i = #False
Define mapName.s = ""
Define showWalls.i = #False
Define wallsMapName.s = ""
Define showTexturedWalls.i = #False
Define texturedMapName.s = ""
Define showPlanes.i = #False
Define planesMapName.s = ""
Define showSky.i = #False
Define skyMapName.s = ""
Define showMasked.i = #False
Define maskedMapName.s = ""
Define showSprites.i = #False
Define spritesMapName.s = ""
Define showWeapon.i = #False
Define weaponMapName.s = ""
Define weaponId.i = 1
Define weaponName.s = ""
Define weaponOptionSeen.i = #False
Define weaponFlash.i = #False
Define levelTimeSeen.i = #False
Define levelTimeValue.l = 0
Define frameOutSeen.i = #False
Define framePath.s = ""
Define runTicsSeen.i = #False
Define runTicsCount.q = 0
Define ticWindow.i = #False
Define sawIwad.i = #False
Define index.i
Define parseError.s = ""

; PrintN() needs an attached console in this build; harmless when stdout is redirected.
OpenConsole()

argumentCount = CountProgramParameters()

If argumentCount = 0
  PrintBootstrapStatus()
ElseIf argumentCount = 1
  argument = ProgramParameter(0)
  Select LCase(argument)
    Case "-h", "--help", "-?"
      PrintHelp()
    Case "-v", "--version"
      PrintVersion()
    Case "--iwad"
      PrintUsageError("'--iwad' requires a file path.")
      exitCode = #DoomPB_ExitUsage
    Case "--dump-info"
      PrintUsageError("'--dump-info' requires '--iwad <path>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--lump-info"
      PrintUsageError("'--lump-info' requires '--iwad <path> <name>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-title"
      PrintUsageError("'--show-title' requires '--iwad <path>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--map-info"
      PrintUsageError("'--map-info' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-walls"
      PrintUsageError("'--show-walls' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-textured-walls"
      PrintUsageError("'--show-textured-walls' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-planes"
      PrintUsageError("'--show-planes' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-sky"
      PrintUsageError("'--show-sky' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-masked"
      PrintUsageError("'--show-masked' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-sprites"
      PrintUsageError("'--show-sprites' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--show-weapon"
      PrintUsageError("'--show-weapon' requires '--iwad <path> <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--weapon"
      PrintUsageError("'--weapon' requires '--show-weapon <ExMy>' and a weapon name.")
      exitCode = #DoomPB_ExitUsage
    Case "--weapon-flash"
      PrintUsageError("'--weapon-flash' requires '--show-weapon <ExMy>'.")
      exitCode = #DoomPB_ExitUsage
    Case "--leveltime"
      PrintUsageError("'--leveltime' requires a nonnegative tic value and one of the six textured preview modes.")
      exitCode = #DoomPB_ExitUsage
    Case "--frame-out"
      PrintUsageError("'--frame-out' requires a path and one of the seven map renderer modes.")
      exitCode = #DoomPB_ExitUsage
    Case "--run-tics"
      PrintUsageError("'--run-tics' requires a count in 1..3500.")
      exitCode = #DoomPB_ExitUsage
    Case "--tic-window"
      PrintUsageError("'--tic-window' requires '--run-tics <count>'.")
      exitCode = #DoomPB_ExitUsage
    Default
      PrintUsageError("unknown option '" + argument + "'.")
      exitCode = #DoomPB_ExitUsage
  EndSelect
Else
  index = 0
  While index < argumentCount And parseError = ""
    argument = ProgramParameter(index)
    Select LCase(argument)
      Case "--iwad"
        If sawIwad
          parseError = "duplicate '--iwad' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--iwad' requires a file path."
        Else
          index + 1
          wadPath = ProgramParameter(index)
          If wadPath = ""
            parseError = "'--iwad' requires a non-empty file path."
          Else
            sawIwad = #True
          EndIf
        EndIf
      Case "--dump-info"
        If dumpInfo
          parseError = "duplicate '--dump-info' option."
        Else
          dumpInfo = #True
        EndIf
      Case "--lump-info"
        If lumpInfo
          parseError = "duplicate '--lump-info' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--lump-info' requires a lump name."
        Else
          index + 1
          lumpName = ProgramParameter(index)
          If lumpName = ""
            parseError = "'--lump-info' requires a non-empty lump name."
          Else
            lumpInfo = #True
          EndIf
        EndIf
      Case "--show-title"
        If showTitle
          parseError = "duplicate '--show-title' option."
        Else
          showTitle = #True
        EndIf
      Case "--map-info"
        If mapInfo
          parseError = "duplicate '--map-info' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--map-info' requires a map name."
        Else
          index + 1
          mapName = ProgramParameter(index)
          If mapName = ""
            parseError = "'--map-info' requires a non-empty map name."
          Else
            mapInfo = #True
          EndIf
        EndIf
      Case "--show-walls"
        If showWalls
          parseError = "duplicate '--show-walls' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-walls' requires a map name."
        Else
          index + 1
          wallsMapName = ProgramParameter(index)
          If wallsMapName = ""
            parseError = "'--show-walls' requires a non-empty map name."
          Else
            showWalls = #True
          EndIf
        EndIf
      Case "--show-textured-walls"
        If showTexturedWalls
          parseError = "duplicate '--show-textured-walls' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-textured-walls' requires a map name."
        Else
          index + 1
          texturedMapName = ProgramParameter(index)
          If texturedMapName = ""
            parseError = "'--show-textured-walls' requires a non-empty map name."
          Else
            showTexturedWalls = #True
          EndIf
        EndIf
      Case "--show-planes"
        If showPlanes
          parseError = "duplicate '--show-planes' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-planes' requires a map name."
        Else
          index + 1
          planesMapName = ProgramParameter(index)
          If planesMapName = ""
            parseError = "'--show-planes' requires a non-empty map name."
          Else
            showPlanes = #True
          EndIf
        EndIf
      Case "--show-sky"
        If showSky
          parseError = "duplicate '--show-sky' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-sky' requires a map name."
        Else
          index + 1
          skyMapName = ProgramParameter(index)
          If skyMapName = ""
            parseError = "'--show-sky' requires a non-empty map name."
          Else
            showSky = #True
          EndIf
        EndIf
      Case "--show-masked"
        If showMasked
          parseError = "duplicate '--show-masked' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-masked' requires a map name."
        Else
          index + 1
          maskedMapName = ProgramParameter(index)
          If maskedMapName = ""
            parseError = "'--show-masked' requires a non-empty map name."
          Else
            showMasked = #True
          EndIf
        EndIf
      Case "--show-sprites"
        If showSprites
          parseError = "duplicate '--show-sprites' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-sprites' requires a map name."
        Else
          index + 1
          spritesMapName = ProgramParameter(index)
          If spritesMapName = ""
            parseError = "'--show-sprites' requires a non-empty map name."
          Else
            showSprites = #True
          EndIf
        EndIf
      Case "--show-weapon"
        If showWeapon
          parseError = "duplicate '--show-weapon' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--show-weapon' requires a map name."
        Else
          index + 1
          weaponMapName = ProgramParameter(index)
          If weaponMapName = ""
            parseError = "'--show-weapon' requires a non-empty map name."
          Else
            showWeapon = #True
          EndIf
        EndIf
      Case "--weapon"
        If weaponOptionSeen
          parseError = "duplicate '--weapon' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--weapon' requires a weapon name."
        Else
          index + 1
          weaponName = ProgramParameter(index)
          If weaponName = ""
            parseError = "'--weapon' requires a non-empty weapon name."
          Else
            weaponId = WeaponIdFromName(weaponName)
            If weaponId = -2
              parseError = "'" + weaponName + "' is the Doom II super shotgun and is not available in Ultimate Doom mode."
            ElseIf weaponId < 0
              parseError = "unknown weapon '" + weaponName + "'; expected fist, pistol, shotgun, chaingun, rocket/missile, plasma, bfg or chainsaw."
            Else
              weaponOptionSeen = #True
            EndIf
          EndIf
        EndIf
      Case "--weapon-flash"
        If weaponFlash
          parseError = "duplicate '--weapon-flash' option."
        Else
          weaponFlash = #True
        EndIf
      Case "--leveltime"
        If levelTimeSeen
          parseError = "duplicate '--leveltime' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--leveltime' requires a tic value."
        Else
          index + 1
          levelTimeSeen = #True
          If ParseLevelTime(ProgramParameter(index), @levelTimeValue) = #False
            parseError = "'--leveltime' requires a strict decimal integer in 0..2147483647."
          EndIf
        EndIf
      Case "--frame-out"
        If frameOutSeen
          parseError = "duplicate '--frame-out' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--frame-out' requires an output path."
        Else
          index + 1
          framePath = ProgramParameter(index)
          If framePath = ""
            parseError = "'--frame-out' requires a non-empty output path."
          Else
            frameOutSeen = #True
          EndIf
        EndIf
      Case "--run-tics"
        If runTicsSeen
          parseError = "duplicate '--run-tics' option."
        ElseIf index + 1 >= argumentCount
          parseError = "'--run-tics' requires a count in 1..3500."
        Else
          index + 1
          If ParseRunTicsCount(ProgramParameter(index), @runTicsCount) = #False
            parseError = "'--run-tics' requires a strict unsigned decimal integer in 1..3500."
          Else
            runTicsSeen = #True
          EndIf
        EndIf
      Case "--tic-window"
        If ticWindow
          parseError = "duplicate '--tic-window' option."
        Else
          ticWindow = #True
        EndIf
      Default
        parseError = "unknown option '" + argument + "'."
    EndSelect
    index + 1
  Wend

  If parseError <> ""
    PrintUsageError(parseError)
    exitCode = #DoomPB_ExitUsage
  ElseIf ticWindow And runTicsSeen = 0
    PrintUsageError("'--tic-window' is valid only with '--run-tics <count>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf runTicsSeen And (sawIwad Or dumpInfo Or lumpInfo Or showTitle Or mapInfo Or
                           showWalls Or showTexturedWalls Or showPlanes Or showSky Or
                           showMasked Or showSprites Or showWeapon Or levelTimeSeen Or
                           frameOutSeen Or weaponOptionSeen Or weaponFlash)
    PrintUsageError("'--run-tics' is a standalone clock-only mode and cannot be combined with --iwad, metadata/renderer modes, --leveltime, --frame-out or weapon options.")
    exitCode = #DoomPB_ExitUsage
  ElseIf (weaponOptionSeen Or weaponFlash) And showWeapon = 0
    PrintUsageError("'--weapon' and '--weapon-flash' require '--show-weapon <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showWeapon And weaponFlash And (weaponId = 0 Or weaponId = 7)
    PrintUsageError("'--weapon-flash' is invalid for " + WeaponVisualDefsWeaponName(weaponId) +
                    ": the source flashstate is S_NULL.")
    exitCode = #DoomPB_ExitUsage
  ElseIf dumpInfo + lumpInfo + showTitle + mapInfo + showWalls + showTexturedWalls + showPlanes + showSky + showMasked + showSprites + showWeapon > 1
    PrintUsageError("only one of '--dump-info', '--lump-info', '--show-title', '--map-info', '--show-walls', '--show-textured-walls', '--show-planes', '--show-sky', '--show-masked', '--show-sprites' and '--show-weapon' may be used; '--weapon'/'--weapon-flash' modify '--show-weapon'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf levelTimeSeen And (showTexturedWalls = 0 And showPlanes = 0 And showSky = 0 And showMasked = 0 And showSprites = 0 And showWeapon = 0)
    PrintUsageError("'--leveltime' is valid only with '--show-textured-walls', '--show-planes', '--show-sky', '--show-masked', '--show-sprites' or '--show-weapon'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf frameOutSeen And (showWalls = 0 And showTexturedWalls = 0 And showPlanes = 0 And showSky = 0 And showMasked = 0 And showSprites = 0 And showWeapon = 0)
    PrintUsageError("'--frame-out' is valid only with one of the seven map renderer modes ('--show-walls', '--show-textured-walls', '--show-planes', '--show-sky', '--show-masked', '--show-sprites' or '--show-weapon'); it is not valid with metadata commands or '--show-title'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf runTicsSeen
    exitCode = RunTicsDiagnostic(runTicsCount, ticWindow)
  ElseIf ticWindow
    PrintUsageError("'--tic-window' is valid only with '--run-tics <count>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf dumpInfo And sawIwad
    exitCode = DumpWadInfo(wadPath)
  ElseIf lumpInfo And sawIwad
    exitCode = PrintLumpInfo(wadPath, lumpName)
  ElseIf showTitle And sawIwad
    exitCode = ShowTitle(wadPath)
  ElseIf mapInfo And sawIwad
    exitCode = PrintMapInfo(wadPath, mapName)
  ElseIf showWalls And sawIwad
    exitCode = ShowWalls(wadPath, wallsMapName, framePath)
  ElseIf showTexturedWalls And sawIwad
    exitCode = ShowTexturedWalls(wadPath, texturedMapName, levelTimeSeen, levelTimeValue, framePath)
  ElseIf showPlanes And sawIwad
    exitCode = ShowPlanes(wadPath, planesMapName, levelTimeSeen, levelTimeValue, framePath)
  ElseIf showSky And sawIwad
    exitCode = ShowSky(wadPath, skyMapName, levelTimeSeen, levelTimeValue, framePath)
  ElseIf showMasked And sawIwad
    exitCode = ShowMasked(wadPath, maskedMapName, levelTimeSeen, levelTimeValue, framePath)
  ElseIf showSprites And sawIwad
    exitCode = ShowSprites(wadPath, spritesMapName, levelTimeSeen, levelTimeValue, framePath)
  ElseIf showWeapon And sawIwad
    exitCode = ShowWeapon(wadPath, weaponMapName, weaponId, weaponFlash,
                          levelTimeSeen, levelTimeValue, framePath)
  ElseIf dumpInfo
    PrintUsageError("'--dump-info' requires '--iwad <path>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf lumpInfo
    PrintUsageError("'--lump-info' requires '--iwad <path> <name>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showTitle
    PrintUsageError("'--show-title' requires '--iwad <path>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf mapInfo
    PrintUsageError("'--map-info' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showWalls
    PrintUsageError("'--show-walls' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showTexturedWalls
    PrintUsageError("'--show-textured-walls' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showPlanes
    PrintUsageError("'--show-planes' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showSky
    PrintUsageError("'--show-sky' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showMasked
    PrintUsageError("'--show-masked' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showSprites
    PrintUsageError("'--show-sprites' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf showWeapon
    PrintUsageError("'--show-weapon' requires '--iwad <path> <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  ElseIf sawIwad
    PrintUsageError("'--iwad' requires '--dump-info', '--lump-info <name>', '--show-title', '--map-info <ExMy>', '--show-walls <ExMy>', '--show-textured-walls <ExMy>', '--show-planes <ExMy>', '--show-sky <ExMy>', '--show-masked <ExMy>', '--show-sprites <ExMy>' or '--show-weapon <ExMy>'.")
    exitCode = #DoomPB_ExitUsage
  Else
    PrintUsageError("no action specified.")
    exitCode = #DoomPB_ExitUsage
  EndIf
EndIf

End exitCode
