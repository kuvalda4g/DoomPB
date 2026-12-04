; -----------------------------------------------------------------------------
; DoomPB - GENERATED player-weapon visual table
; Copyright (C) 2026 DoomPB contributors
; SPDX-License-Identifier: GPL-2.0-only
;
; Derived from pinned Linux Doom 1.10 doomdef.h/d_items.c/d_items.h/
; info.c/info.h. Upstream engine metadata is copyright (C) 1993-1996 by
; id Software, Inc. under the DOOM Source Code License. This numeric table
; contains no WAD payload, sprite art or action-function pointers.
; source-root=linuxdoom-1.10; files=doomdef.h,d_items.c,d_items.h,info.c,info.h; source-sha256=doomdef.h=643daca966fb762fa86f39ce9a1779355117578527bf2e295163647f9ad0d74e;d_items.c=76531d5366de1157cf3d8510ef749617cfc46b6e721845bda4324cd697028fe6;d_items.h=322a73acb345703c9f00ae7528900daa3a49bd27c670d5acee4196c1ded74bda;info.c=e09631527669ee528bdae20a47be79e1cb33972b39964c33ac4814e1701a0949;info.h=3e68ee6cc13323e69cbcf208e9a0af7b13867bead49e66d765abefa5d914b0dd
; -----------------------------------------------------------------------------

CompilerIf Defined(DOOMPB_WEAPONVISUALDEFSDATA_PBI, #PB_Constant) = 0

#DOOMPB_WEAPONVISUALDEFSDATA_PBI = 1

#WEAPONVIS_WeaponCount = 9
#WEAPONVIS_StateCount = 43
#WEAPONVIS_SourceStateCount = 967
#WEAPONVIS_WeaponNameBytes = 16
#WEAPONVIS_StateNameBytes = 24

DataSection
  WeaponVisualWeaponData:
  ; 0 fist ammo=am_noammo up=S_PUNCHUP down=S_PUNCHDOWN ready=S_PUNCH attack=S_PUNCH1 flash=S_NULL
  Data.l 0,5,4,3,2,5,-1,1
  ; 1 pistol ammo=am_clip up=S_PISTOLUP down=S_PISTOLDOWN ready=S_PISTOL attack=S_PISTOL1 flash=S_PISTOLFLASH
  Data.l 1,0,12,11,10,13,17,1
  ; 2 shotgun ammo=am_shell up=S_SGUNUP down=S_SGUNDOWN ready=S_SGUN attack=S_SGUN1 flash=S_SGUNFLASH1
  Data.l 2,1,20,19,18,21,30,1
  ; 3 chaingun ammo=am_clip up=S_CHAINUP down=S_CHAINDOWN ready=S_CHAIN attack=S_CHAIN1 flash=S_CHAINFLASH1
  Data.l 3,0,51,50,49,52,55,1
  ; 4 missile ammo=am_misl up=S_MISSILEUP down=S_MISSILEDOWN ready=S_MISSILE attack=S_MISSILE1 flash=S_MISSILEFLASH1
  Data.l 4,3,59,58,57,60,63,1
  ; 5 plasma ammo=am_cell up=S_PLASMAUP down=S_PLASMADOWN ready=S_PLASMA attack=S_PLASMA1 flash=S_PLASMAFLASH1
  Data.l 5,2,76,75,74,77,79,1
  ; 6 bfg ammo=am_cell up=S_BFGUP down=S_BFGDOWN ready=S_BFG attack=S_BFG1 flash=S_BFGFLASH1
  Data.l 6,2,83,82,81,84,88,1
  ; 7 chainsaw ammo=am_noammo up=S_SAWUP down=S_SAWDOWN ready=S_SAW attack=S_SAW1 flash=S_NULL
  Data.l 7,5,70,69,67,71,-1,1
  ; 8 supershotgun ammo=am_shell up=S_DSGUNUP down=S_DSGUNDOWN ready=S_DSGUN attack=S_DSGUN1 flash=S_DSGUNFLASH1
  Data.l 8,1,34,33,32,35,47,0
  WeaponVisualStateData:
  ; 2 S_PUNCH sprite=SPR_PUNG frame=0 tics=1
  Data.l 2,2,1196315984,0,0,0,1,0,0
  ; 3 S_PUNCHDOWN sprite=SPR_PUNG frame=0 tics=1
  Data.l 3,2,1196315984,0,0,0,1,0,0
  ; 4 S_PUNCHUP sprite=SPR_PUNG frame=0 tics=1
  Data.l 4,2,1196315984,0,0,0,1,0,0
  ; 5 S_PUNCH1 sprite=SPR_PUNG frame=1 tics=4
  Data.l 5,2,1196315984,1,1,0,4,0,0
  ; 10 S_PISTOL sprite=SPR_PISG frame=0 tics=1
  Data.l 10,3,1196640592,0,0,0,1,0,0
  ; 11 S_PISTOLDOWN sprite=SPR_PISG frame=0 tics=1
  Data.l 11,3,1196640592,0,0,0,1,0,0
  ; 12 S_PISTOLUP sprite=SPR_PISG frame=0 tics=1
  Data.l 12,3,1196640592,0,0,0,1,0,0
  ; 13 S_PISTOL1 sprite=SPR_PISG frame=0 tics=4
  Data.l 13,3,1196640592,0,0,0,4,0,0
  ; 17 S_PISTOLFLASH sprite=SPR_PISF frame=32768 tics=7
  Data.l 17,4,1179863376,32768,0,1,7,0,0
  ; 18 S_SGUN sprite=SPR_SHTG frame=0 tics=1
  Data.l 18,1,1196705875,0,0,0,1,0,0
  ; 19 S_SGUNDOWN sprite=SPR_SHTG frame=0 tics=1
  Data.l 19,1,1196705875,0,0,0,1,0,0
  ; 20 S_SGUNUP sprite=SPR_SHTG frame=0 tics=1
  Data.l 20,1,1196705875,0,0,0,1,0,0
  ; 21 S_SGUN1 sprite=SPR_SHTG frame=0 tics=3
  Data.l 21,1,1196705875,0,0,0,3,0,0
  ; 30 S_SGUNFLASH1 sprite=SPR_SHTF frame=32768 tics=4
  Data.l 30,5,1179928659,32768,0,1,4,0,0
  ; 32 S_DSGUN sprite=SPR_SHT2 frame=0 tics=1
  Data.l 32,6,844384339,0,0,0,1,0,0
  ; 33 S_DSGUNDOWN sprite=SPR_SHT2 frame=0 tics=1
  Data.l 33,6,844384339,0,0,0,1,0,0
  ; 34 S_DSGUNUP sprite=SPR_SHT2 frame=0 tics=1
  Data.l 34,6,844384339,0,0,0,1,0,0
  ; 35 S_DSGUN1 sprite=SPR_SHT2 frame=0 tics=3
  Data.l 35,6,844384339,0,0,0,3,0,0
  ; 47 S_DSGUNFLASH1 sprite=SPR_SHT2 frame=32776 tics=5
  Data.l 47,6,844384339,32776,8,1,5,0,0
  ; 49 S_CHAIN sprite=SPR_CHGG frame=0 tics=1
  Data.l 49,7,1195853891,0,0,0,1,0,0
  ; 50 S_CHAINDOWN sprite=SPR_CHGG frame=0 tics=1
  Data.l 50,7,1195853891,0,0,0,1,0,0
  ; 51 S_CHAINUP sprite=SPR_CHGG frame=0 tics=1
  Data.l 51,7,1195853891,0,0,0,1,0,0
  ; 52 S_CHAIN1 sprite=SPR_CHGG frame=0 tics=4
  Data.l 52,7,1195853891,0,0,0,4,0,0
  ; 55 S_CHAINFLASH1 sprite=SPR_CHGF frame=32768 tics=5
  Data.l 55,8,1179076675,32768,0,1,5,0,0
  ; 57 S_MISSILE sprite=SPR_MISG frame=0 tics=1
  Data.l 57,9,1196640589,0,0,0,1,0,0
  ; 58 S_MISSILEDOWN sprite=SPR_MISG frame=0 tics=1
  Data.l 58,9,1196640589,0,0,0,1,0,0
  ; 59 S_MISSILEUP sprite=SPR_MISG frame=0 tics=1
  Data.l 59,9,1196640589,0,0,0,1,0,0
  ; 60 S_MISSILE1 sprite=SPR_MISG frame=1 tics=8
  Data.l 60,9,1196640589,1,1,0,8,0,0
  ; 63 S_MISSILEFLASH1 sprite=SPR_MISF frame=32768 tics=3
  Data.l 63,10,1179863373,32768,0,1,3,0,0
  ; 67 S_SAW sprite=SPR_SAWG frame=2 tics=4
  Data.l 67,11,1196900691,2,2,0,4,0,0
  ; 69 S_SAWDOWN sprite=SPR_SAWG frame=2 tics=1
  Data.l 69,11,1196900691,2,2,0,1,0,0
  ; 70 S_SAWUP sprite=SPR_SAWG frame=2 tics=1
  Data.l 70,11,1196900691,2,2,0,1,0,0
  ; 71 S_SAW1 sprite=SPR_SAWG frame=0 tics=4
  Data.l 71,11,1196900691,0,0,0,4,0,0
  ; 74 S_PLASMA sprite=SPR_PLSG frame=0 tics=1
  Data.l 74,12,1196641360,0,0,0,1,0,0
  ; 75 S_PLASMADOWN sprite=SPR_PLSG frame=0 tics=1
  Data.l 75,12,1196641360,0,0,0,1,0,0
  ; 76 S_PLASMAUP sprite=SPR_PLSG frame=0 tics=1
  Data.l 76,12,1196641360,0,0,0,1,0,0
  ; 77 S_PLASMA1 sprite=SPR_PLSG frame=0 tics=3
  Data.l 77,12,1196641360,0,0,0,3,0,0
  ; 79 S_PLASMAFLASH1 sprite=SPR_PLSF frame=32768 tics=4
  Data.l 79,13,1179864144,32768,0,1,4,0,0
  ; 81 S_BFG sprite=SPR_BFGG frame=0 tics=1
  Data.l 81,14,1195853378,0,0,0,1,0,0
  ; 82 S_BFGDOWN sprite=SPR_BFGG frame=0 tics=1
  Data.l 82,14,1195853378,0,0,0,1,0,0
  ; 83 S_BFGUP sprite=SPR_BFGG frame=0 tics=1
  Data.l 83,14,1195853378,0,0,0,1,0,0
  ; 84 S_BFG1 sprite=SPR_BFGG frame=0 tics=20
  Data.l 84,14,1195853378,0,0,0,20,0,0
  ; 88 S_BFGFLASH1 sprite=SPR_BFGF frame=32768 tics=11
  Data.l 88,15,1179076162,32768,0,1,11,0,0
  WeaponVisualWeaponNames:
  Data.b 102,105,115,116,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 112,105,115,116,111,108,0,0,0,0,0,0,0,0,0,0
  Data.b 115,104,111,116,103,117,110,0,0,0,0,0,0,0,0,0
  Data.b 99,104,97,105,110,103,117,110,0,0,0,0,0,0,0,0
  Data.b 109,105,115,115,105,108,101,0,0,0,0,0,0,0,0,0
  Data.b 112,108,97,115,109,97,0,0,0,0,0,0,0,0,0,0
  Data.b 98,102,103,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 99,104,97,105,110,115,97,119,0,0,0,0,0,0,0,0
  Data.b 115,117,112,101,114,115,104,111,116,103,117,110,0,0,0,0
  WeaponVisualStateNames:
  Data.b 83,95,80,85,78,67,72,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,85,78,67,72,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,85,78,67,72,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,85,78,67,72,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,73,83,84,79,76,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,73,83,84,79,76,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,73,83,84,79,76,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,73,83,84,79,76,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,73,83,84,79,76,70,76,65,83,72,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,71,85,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,71,85,78,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,71,85,78,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,71,85,78,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,71,85,78,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,68,83,71,85,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,68,83,71,85,78,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,68,83,71,85,78,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,68,83,71,85,78,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,68,83,71,85,78,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,67,72,65,73,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,67,72,65,73,78,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,67,72,65,73,78,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,67,72,65,73,78,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,67,72,65,73,78,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,77,73,83,83,73,76,69,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,77,73,83,83,73,76,69,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,77,73,83,83,73,76,69,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,77,73,83,83,73,76,69,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,77,73,83,83,73,76,69,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,65,87,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,65,87,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,65,87,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,83,65,87,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,76,65,83,77,65,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,76,65,83,77,65,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,76,65,83,77,65,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,76,65,83,77,65,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,80,76,65,83,77,65,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,66,70,71,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,66,70,71,68,79,87,78,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,66,70,71,85,80,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,66,70,71,49,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
  Data.b 83,95,66,70,71,70,76,65,83,72,49,0,0,0,0,0,0,0,0,0,0,0,0,0
EndDataSection

CompilerEndIf
