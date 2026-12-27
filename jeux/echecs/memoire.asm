; Memoire de travail du moteur.
; PSTDATA, a la fin du code, peut deborder sur PCACHE : ENGINIT le lit une seule
; fois, avant que NEWTT ne vide PCACHE. Tout le reste doit finir avant 8600H.
FRAMES  EQU 4400H               ; fiches des demi-coups
STACK   EQU 51FEH
PSTM    EQU 4000H               ; positions au milieu de partie, en finale
PSTE    EQU 4200H
WORK    EQU 9000H
BRD     EQU WORK
PIDX    EQU WORK+100H           ; place dans la liste ; droits de roque
ATT     EQU WORK+200H           ; geometrie, puis pas
PTAB    EQU WORK+400H
HIST    EQU WORK+500H
ZOB     EQU WORK+900H
ZOB2    EQU ZOB+400H            ; moities libres des pages dame et roi
PLIST   EQU WORK+1100H
VARS    EQU PLIST+40H
PCACHE  EQU 8600H               ; pions : cle, milieu, finale, rois, abri, passes
DISTS   EQU WORK+1200H
HMEM    EQU WORK+1400H          ; positions deja vues
LISTS   EQU WORK+1700H
TT      EQU 0B600H
LASTLST EQU TT/256-3            ; il faut au plus 654 octets par liste
TTPAGES EQU 74
TTSIZE  EQU TTPAGES*256

STATE   EQU VARS                ; 16 octets gardes par MAKE
HASH    EQU STATE
PKEY    EQU STATE+4
MG      EQU STATE+6
EG      EQU STATE+8
PHASE   EQU STATE+10
CASTLE  EQU STATE+11            ; 1 et 2 blancs, 4 et 8 noirs
EP      EQU STATE+12
FIFTY   EQU STATE+13
SIDE    EQU STATE+14
PFILE   EQU VARS+32             ; colonnes de pions : blancs, noirs, deux vues
BITS    EQU VARS+16
MVT     EQU VARS+64
MVF     EQU VARS+65
PSIGN   EQU VARS+66
GEND    EQU VARS+67
PBEST   EQU VARS+68
WPASS   EQU VARS+72
BPASS   EQU VARS+73
PDELTA  EQU VARS+74
EMG     EQU VARS+76
EEG     EQU VARS+78
TSCORE  EQU VARS+80
PLY     EQU VARS+82
ABORT   EQU VARS+83
NODES   EQU VARS+84
LASTCLK EQU VARS+88
ELAPSED EQU VARS+89
LIMIT   EQU VARS+91
HPTR    EQU VARS+93
RMOVE   EQU VARS+95
RSCORE  EQU VARS+97
RDEPTH  EQU VARS+99
RCHK    EQU VARS+100
IDEPTH  EQU VARS+101
PREVS   EQU VARS+102
WALPHA  EQU VARS+104
WBETA   EQU VARS+106
MAXD    EQU VARS+108
UNP     EQU VARS+109
NOHASH  EQU VARS+110
CSQ     EQU VARS+111
EFAST   EQU VARS+112
FSIDE   EQU VARS+114
FKING   EQU VARS+116
FPAIR   EQU VARS+117
PMG     EQU VARS+118
PEG     EQU VARS+120
ESUM    EQU VARS+122
