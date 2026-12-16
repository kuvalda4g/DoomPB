; -----------------------------------------------------------------------------
; DoomPB - a native PureBasic source port of Doom
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; M4-07 headless control-frame output adapter.
;
; Writes a caller-owned indexed framebuffer byte plane as one raw file with
; exactly ByteCount bytes (no header, palette, RGB conversion or console text).
; The destination is validated without creating or truncating it, and on
; Windows the final file is opened directly with CreateFileW(CREATE_NEW) so an
; existing file, directory or alias target can never be overwritten and no
; check-then-truncate race exists on the tested platform. A failed or partial
; write removes only the file created by this invocation. No parent directory
; is created automatically.
;
; Non-Windows platforms fail closed: the portable PureBasic file API used here
; has no verified exclusive-create primitive, and a check-then-create sequence
; could race and overwrite an existing destination. Until a real Linux host
; verifies a safe native exclusive-create path, both destination validation and
; writing return a diagnostic failure without creating or touching any file.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_FRAMEOUTPUT_PBI, #PB_Constant) = 0

#DOOMPB_FRAMEOUTPUT_PBI = 1

#FRAMEOUTPUT_MaxBytes = 67108864
#FRAMEOUTPUT_ChunkBytes = 1048576

CompilerIf #PB_Compiler_OS = #PB_OS_Windows
Import "kernel32.lib"
  CreateFileW(FileName.s, dwDesiredAccess.l, dwShareMode.l, lpSecurityAttributes.i, dwCreationDisposition.l, dwFlagsAndAttributes.l, hTemplateFile.i) As "CreateFileW"
  WriteFile(hFile.i, lpBuffer.i, nNumberOfBytesToWrite.l, lpNumberOfBytesWritten.i, lpOverlapped.i) As "WriteFile"
  CloseHandle(hObject.i) As "CloseHandle"
  DeleteFileW(lpFileName.s) As "DeleteFileW"
  GetFileAttributesW(lpFileName.s) As "GetFileAttributesW"
EndImport
CompilerEndIf

Global gFrameOutput_LastError.s = ""

Procedure FrameOutputSetError(Message.s)
  gFrameOutput_LastError = Message
EndProcedure

Procedure.s FrameOutputLastError()
  ProcedureReturn gFrameOutput_LastError
EndProcedure

; Extracts the parent directory of a path without touching the filesystem.
; Returns "" for a bare filename (the current directory is then validated only
; by the exclusive create operation).
Procedure.s FrameOutputParentDir(Path.s)
  Protected i.i
  Protected ch.s
  Protected sep.i = -1
  Protected parent.s

  For i = Len(Path) To 1 Step -1
    ch = Mid(Path, i, 1)
    If ch = "\" Or ch = "/"
      sep = i
      Break
    EndIf
  Next
  If sep < 0
    ProcedureReturn ""
  EndIf
  If sep = 1
    ProcedureReturn Left(Path, 1)
  EndIf
  parent = Left(Path, sep - 1)
  While Len(parent) > 1
    ch = Right(parent, 1)
    If ch = "\" Or ch = "/"
      parent = Left(parent, Len(parent) - 1)
    Else
      Break
    EndIf
  Wend
  If Len(parent) = 2 And Mid(parent, 2, 1) = ":"
    parent = parent + "\"
  EndIf
  ProcedureReturn parent
EndProcedure

; Rejects empty paths, trailing-separator directory spellings, existing files,
; directories and existing symlink/alias targets, and missing/non-directory
; parents. Never creates anything. A later exclusive creation still performs
; the authoritative race-safe check.
Procedure.i FrameOutputValidateDestination(Path.s)
  Protected parent.s
  Protected attr.q

  FrameOutputSetError("")
  If Path = ""
    FrameOutputSetError("frame output path is empty.")
    ProcedureReturn #False
  EndIf
  If Right(Path, 1) = "\" Or Right(Path, 1) = "/"
    FrameOutputSetError("frame output path names a directory: " + Path)
    ProcedureReturn #False
  EndIf

  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  attr = GetFileAttributesW(Path) & $FFFFFFFF
  If attr <> $FFFFFFFF
    If (attr & $10) <> 0
      FrameOutputSetError("frame output destination is an existing directory: " + Path)
    Else
      FrameOutputSetError("frame output destination already exists: " + Path)
    EndIf
    ProcedureReturn #False
  EndIf
  CompilerElse
  FrameOutputSetError("frame output exclusive creation is not verified on this platform; failing closed without creating output: " + Path)
  ProcedureReturn #False
  CompilerEndIf

  parent = FrameOutputParentDir(Path)
  If parent <> ""
    CompilerIf #PB_Compiler_OS = #PB_OS_Windows
    attr = GetFileAttributesW(parent) & $FFFFFFFF
    If attr = $FFFFFFFF
      FrameOutputSetError("frame output parent directory does not exist: " + parent)
      ProcedureReturn #False
    EndIf
    If (attr & $10) = 0
      FrameOutputSetError("frame output parent path is not a directory: " + parent)
      ProcedureReturn #False
    EndIf
    CompilerEndIf
  EndIf

  gFrameOutput_LastError = ""
  ProcedureReturn #True
EndProcedure

; Writes *Pixels/ByteCount to Path exclusively. On any partial/failed write or
; close it removes only the file this call created (the CREATE_NEW/exclusive
; open succeeded, so the path did not belong to the user before this call).
Procedure.i FrameOutputWriteExclusive(Path.s, *Pixels.Byte, ByteCount.q, *OutWritten.Quad)
  Protected offset.q = 0
  Protected remaining.q
  Protected chunk.l
  Protected written.l
  Protected ok.i
  Protected finalSize.q

  FrameOutputSetError("")
  If *OutWritten = 0
    FrameOutputSetError("FrameOutputWriteExclusive: written output pointer is null.")
    ProcedureReturn #False
  EndIf
  If *Pixels = 0
    FrameOutputSetError("FrameOutputWriteExclusive: pixel source pointer is null.")
    ProcedureReturn #False
  EndIf
  If ByteCount <= 0 Or ByteCount > #FRAMEOUTPUT_MaxBytes
    FrameOutputSetError("FrameOutputWriteExclusive: byte count is outside 1.." + Str(#FRAMEOUTPUT_MaxBytes) + ".")
    ProcedureReturn #False
  EndIf
  If FrameOutputValidateDestination(Path) = #False
    ProcedureReturn #False
  EndIf

  CompilerIf #PB_Compiler_OS = #PB_OS_Windows
  Protected handle.i
  handle = CreateFileW(Path, $40000000, 0, 0, 1, $80, 0)
  If handle = -1 Or handle = 0
    FrameOutputSetError("cannot create frame output file exclusively (it may already exist or the parent is not writable): " + Path)
    ProcedureReturn #False
  EndIf

  While offset < ByteCount
    remaining = ByteCount - offset
    If remaining > #FRAMEOUTPUT_ChunkBytes
      chunk = #FRAMEOUTPUT_ChunkBytes
    Else
      chunk = Int(remaining)
    EndIf
    written = 0
    ok = WriteFile(handle, *Pixels + offset, chunk, @written, 0)
    If ok = 0 Or written <> chunk
      CloseHandle(handle)
      DeleteFileW(Path)
      FrameOutputSetError("frame output write failed or was partial; the incomplete file created by this invocation was removed: " + Path)
      ProcedureReturn #False
    EndIf
    offset + written
  Wend

  ok = CloseHandle(handle)
  If ok = 0
    DeleteFileW(Path)
    FrameOutputSetError("frame output close failed; the file created by this invocation was removed: " + Path)
    ProcedureReturn #False
  EndIf
  CompilerElse
  ; Unreachable after the fail-closed validation above, retained as an explicit
  ; guard so no non-Windows build can fall through to a check-then-create race.
  FrameOutputSetError("frame output exclusive creation is not verified on this platform; failing closed without creating output: " + Path)
  ProcedureReturn #False
  CompilerEndIf

  finalSize = FileSize(Path)
  If finalSize <> ByteCount
    CompilerIf #PB_Compiler_OS = #PB_OS_Windows
    DeleteFileW(Path)
    CompilerElse
    DeleteFile(Path)
    CompilerEndIf
    FrameOutputSetError("frame output byte count verification failed after close; the file created by this invocation was removed: " + Path)
    ProcedureReturn #False
  EndIf

  *OutWritten\q = offset
  gFrameOutput_LastError = ""
  ProcedureReturn #True
EndProcedure

CompilerEndIf
