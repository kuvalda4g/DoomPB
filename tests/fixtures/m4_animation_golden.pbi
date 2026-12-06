; -----------------------------------------------------------------------------
; DoomPB - generated M4-06 picture-animation golden mapping fixture
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; GENERATED FILE - do not edit by hand.
; Generator: scripts/gen_pic_animation_golden.py
; Integer-only independent reference: pinned P_UpdateSpecials formula
; pic = base + ((leveltime/speed + i) % numpics), with the absolute
; catalog index i. Synthetic layout: texture bases 5/9/13/17 count 4,
; flat base 4 count 3, speed 8. Times are explicit Doom tics.
; These are numeric mapping expectations, not commercial pixels.
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_M4ANIMATIONGOLDEN_PBI, #PB_Constant) = 0

#DOOMPB_M4ANIMATIONGOLDEN_PBI = 1

#ANIMGOLD_TimeCount = 9
#ANIMGOLD_TextureBaseCount = 4
#ANIMGOLD_TextureCount = 4
#ANIMGOLD_FlatBase = 4
#ANIMGOLD_FlatCount = 3
#ANIMGOLD_RowCount = 22

DataSection
ANIMGOLD_Times:
  Data.l 0, 7, 8, 15, 16, 23, 24, 32, 88

ANIMGOLD_TextureBases:
  Data.l 5, 9, 13, 17

ANIMGOLD_TextureValues:
  Data.l 6, 7, 8, 5, 6, 7, 8, 5, 7, 8, 5, 6, 7, 8, 5, 6, 8, 5, 6, 7, 8, 5, 6, 7, 5, 6, 7, 8, 6, 7, 8, 5, 5, 6, 7, 8, 10, 11, 12, 9, 10, 11, 12, 9, 11, 12, 9, 10, 11, 12, 9, 10, 12, 9, 10, 11, 12, 9, 10, 11, 9, 10, 11, 12, 10, 11, 12, 9, 9, 10, 11, 12, 14, 15, 16, 13, 14, 15, 16, 13, 15, 16, 13, 14, 15, 16, 13, 14, 16, 13, 14, 15, 16, 13, 14, 15, 13, 14, 15, 16, 14, 15, 16, 13, 13, 14, 15, 16, 18, 19, 20, 17, 18, 19, 20, 17, 19, 20, 17, 18, 19, 20, 17, 18, 20, 17, 18, 19, 20, 17, 18, 19, 17, 18, 19, 20, 18, 19, 20, 17, 17, 18, 19, 20

ANIMGOLD_FlatValues:
  Data.l 5, 6, 4, 5, 6, 4, 6, 4, 5, 6, 4, 5, 4, 5, 6, 4, 5, 6, 5, 6, 4, 6, 4, 5, 4, 5, 6

EndDataSection

CompilerEndIf
