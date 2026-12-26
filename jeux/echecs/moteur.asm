; ======================================================================
; MOTEUR D'ECHECS
; ======================================================================
; Case : rang x 16 + colonne (a1 = 00, h8 = 77H). Une case hors du plateau a
; le bit 3 ou 7 leve et contient OFF : les rayons s'y arretent seuls.
; Piece : couleur (10H blanc, 20H noir) + type (1 pion, 2 cavalier, 3 fou,
; 4 tour, 5 dame, 6 roi). Coup : depart, arrivee ; les bits 7 et 3 de
; l'arrivee disent la promotion (0 dame, 8 cavalier, 80H tour, 88H fou).
; Scores : 100 par pion, positifs pour le camp au trait.
; IX designe la fiche du demi-coup en cours, 64 octets.

OFF     EQU 40H
NOEP    EQU 80H
MATE    EQU 15000
MATED   EQU 14000           ; au-dela : un mat annonce
INFIN   EQU 16000
MAXPLY  EQU 38

; Fiche d'un demi-coup
FCAP    EQU 16              ; piece prise, sa case, sa place dans la liste
FCSQ    EQU 17
FCSL    EQU 18
FMF     EQU 19              ; coup joue : depart, arrivee, piece
FMT     EQU 20
FMP     EQU 21
FK1     EQU 22              ; deux coups tueurs : arrivee, depart
FK2     EQU 24
FALPHA  EQU 26
FBETA   EQU 28
FBEST   EQU 30
FBM     EQU 32              ; meilleur coup : arrivee, depart
FDEPTH  EQU 34
FCHK    EQU 35              ; 1 : le camp au trait est en echec
FLPTR   EQU 36
FLEND   EQU 38
FCOUNT  EQU 40
FSEVAL  EQU 41
FPV     EQU 43
FTTM    EQU 44              ; coup de la table : arrivee, depart
FORIGA  EQU 46
FCURS   EQU 48              ; note de tri du coup en cours
FGIVES  EQU 49
FRED    EQU 50
FSTAGE  EQU 51
FNULL   EQU 52              ; 1 : le coup precedent etait nul
FQUIET  EQU 53
FQSTART EQU 54              ; debut des coups calmes dans la liste
FFINE   EQU 56              ; criteres fins, vus des blancs

LDI16 MACRO
        REPT 16
        ldi
        ENDR
ENDM

; ---- Preparation, une fois -------------------------------------------
ENGINIT: ld hl,PTAB             ; par piece : decalage, pages, masque
        ld de,PTAB+1
        ld bc,255
        ld (hl),0
        ldir
        ld ix,TYPES
        ld c,11H
.type:  ld b,(ix+2)
        call .fill
        ld a,c
        add a,10H
        ld c,a
        ld b,(ix+3)
        call .fill
        ld a,c
        sub 0FH
        ld c,a
        ld de,4
        add ix,de
        cp 17H
        jr nz,.type
        ld hl,BITS
        ld a,1
.bits:  ld (hl),a
        inc hl
        add a,a
        jr nz,.bits
        jr .pst
.fill:  ld l,c                  ; piece C, masque d'attaque B
        ld h,PTAB/256
        ld a,(ix+0)
        ld (hl),a
        set 6,l
        ld a,(ix+1)
        ld (hl),a
        res 6,l
        set 7,l
        ld (hl),b
        set 6,l
        sub ZOB/256
        jr z,.low
        ld a,1
.low:   add a,PSTM/256
        ld (hl),a
        ret

.pst:   ld hl,PSTDATA           ; tables de position, symetriques
        ld c,1
.ptype: ld de,PSTM
        call UNPACK
        ld de,PSTE
        call UNPACK
        inc c
        ld a,c
        cp 7
        jr nz,.ptype

        ld hl,ZOB               ; nombres au hasard des positions
        ld bc,2048
        exx                     ; B' x, C' a, D' b, E' c
        ld bc,1234H
        ld de,5678H
        exx
.rnd:   exx
        inc b
        ld a,c
        xor e
        xor b
        ld c,a
        add a,d
        ld d,a
        srl a
        add a,e
        xor c
        ld e,a
        exx
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.rnd

        ld hl,ATT               ; geometrie : arrivee - depart
        ld de,ATT+1
        ld bc,511
        ld (hl),0
        ldir
        ld h,ATT/256
        ld de,GEOM
.geom:  ld a,(de)               ; pas, masque, longueur
        or a
        jr z,.gdone
        ld c,a
        inc de
        ld a,(de)
        inc de
        ld b,a
        ld a,(de)
        inc de
        push de
        ld e,a
        ld a,c
.gl:    ld l,a
        ld a,(hl)
        or b
        ld (hl),a
        inc h
        ld (hl),c
        dec h
        ld a,l
        add a,c
        dec e
        jr nz,.gl
        pop de
        jr .geom
.gdone:
        ld hl,BRD-32            ; sous l'echiquier, pour arreter les rayons
        ld b,32
.under: ld (hl),OFF
        inc hl
        djnz .under
        ld hl,DISTS             ; distance de roi, par difference de cases
.dist:  ld a,l
        add a,77H               ; rang et colonne, decales de 7
        ld b,a
        and 15
        sub 7
        jr nc,.dc
        neg
.dc:    ld c,a
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        sub 7
        jr nc,.dr
        neg
.dr:    cp c
        jr nc,.dm
        ld a,c
.dm:    ld (hl),a
        inc l
        jr nz,.dist
        ld hl,PIDX+8            ; droits de roque perdus par case
        ld a,15
        ld b,0
.cm:    bit 3,l
        jr z,.cn
        ld (hl),a
.cn:    inc l
        jr nz,.cm
        ld hl,PIDX+8
        ld (hl),13              ; a1
        ld l,0CH
        ld (hl),12              ; e1
        ld l,0FH
        ld (hl),14              ; h1
        ld l,78H
        ld (hl),7               ; a8
        ld l,7CH
        ld (hl),3               ; e8
        ld l,7FH
        ld (hl),11              ; h8

; Vide la table des positions et l'historique.
NEWTT:  ld hl,TT
        ld de,TT+1
        ld bc,TTSIZE-1
        ld (hl),0
        ldir
        ld hl,PCACHE
        ld de,PCACHE+1
        ld bc,2303
        ld (hl),0
        ldir
        ld hl,HIST
        ld de,HIST+1
        ld bc,1023
        ld (hl),0
        ldir
        ret

; Quatre colonnes donnees par rang : e a h, dans la table DE pour le type C.
UNPACK: ld a,c
        cp 5
        jr c,.lowp
        inc d
.lowp:  push bc
        ld a,c
        dec a
        ld b,a
        and 1
        rlca
        rlca
        rlca
        ld c,a
        ld a,b
        and 2
        rrca
        rrca
        or c
        ld e,a                  ; decalage du type
        ld b,8
.rank:  push bc
        ld b,4
        ld a,e
        ld (UNP),a
.file:  ld a,(UNP)              ; colonnes d,c,b,a puis e,f,g,h
        add a,b
        dec a
        ld e,a
        ld a,(hl)
        ld (de),a
        ld a,(UNP)
        add a,8
        sub b
        ld e,a
        ld a,(hl)
        ld (de),a
        inc hl
        djnz .file
        ld a,(UNP)
        add a,16
        ld e,a
        pop bc
        djnz .rank
        pop bc
        ret

; ---- Position --------------------------------------------------------
; Reconstruit tout d'apres BRD, SIDE, CASTLE, EP et FIFTY.
SETUP:  ld hl,PLIST
        ld b,48
        xor a
.pl:    ld (hl),a
        inc hl
        djnz .pl
        ld hl,PFILE
        ld b,32
.pf:    ld (hl),a
        inc hl
        djnz .pf
        ld hl,HASH
        ld b,11                 ; HASH, PKEY, MG, EG, PHASE
.st:    ld (hl),a
        inc hl
        djnz .st
        ld (NOHASH),a
        ld a,11H                ; premiere place libre, le roi en 0
        ld (PLIST+1),a
        ld a,21H
        ld (PLIST+2),a
        ld l,0
.sq:    ld h,BRD/256
        ld a,l
        and 88H
        jr z,.on
        ld (hl),OFF
        jr .nx
.on:    ld a,(hl)
        or a
        jr z,.nx
        ld b,a
        ld c,l
        push hl
        and 7
        cp 6
        jr nz,.man
        ld a,b
        and 30H
        jr .slot
.man:   ld a,b
        rrca
        rrca
        rrca
        rrca
        and 3
        ld l,a
        ld h,PLIST/256
        ld a,(hl)
        inc (hl)
.slot:  ld h,PLIST/256
        ld l,a
        ld (hl),c
        ld h,PIDX/256
        ld l,c
        ld (hl),a
        call HXOR
        call ADDP
        ld a,b
        and 7
        dec a
        call z,PAWNX
        pop hl
.nx:    inc l
        jr nz,.sq
        ld a,(SIDE)
        cp 20H
        call z,SIDEKEY
        ld a,(CASTLE)
        call CASKEY
        ld a,(EP)
        cp NOEP
        call nz,EPKEY
        ret

; Hachage de la piece B en C, inutile dans QSEARCH. Garde BC.
HXOR:   ld a,(NOHASH)
        or a
        ret nz
        ld h,PTAB/256
        ld l,b
        ld a,(hl)
        xor c
        set 6,l
        ld h,(hl)
        ld l,a
        ld de,HASH
        bit 5,b
        jr nz,.black
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        ret
.black: inc e                   ; memes nombres, dans un autre ordre
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        ld e,HASH&255
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        ret

; Pion B en C : cle des pions, et bits de rang par colonne. Garde BC.
PAWNX:  ld h,ZOB/256
        ld l,c
        ld a,(hl)
        inc h
        ld d,(hl)
        ld hl,PKEY
        bit 4,b
        jr nz,.w
        ld e,a                  ; noir : octets echanges
        ld a,d
        ld d,e
.w:     xor (hl)
        ld (hl),a
        inc hl
        ld a,d
        xor (hl)
        ld (hl),a
; Les bits seuls, pour UNMAKE.
PAWNF:  ld a,c
        rrca
        rrca
        rrca
        rrca
        and 7
        ld e,a
        ld d,0
        ld hl,BITS
        add hl,de
        ld d,(hl)               ; bit du rang
        ld a,l
        xor 7                   ; BITS est aligne sur 16
        ld l,a
        ld e,(hl)               ; bit du rang vu par les noirs
        ld a,c
        and 7
        bit 5,b
        jr z,.white
        add a,16
.white: add a,PFILE&255
        ld l,a
        ld h,PFILE/256
        ld a,d
        xor (hl)
        ld (hl),a
        ld a,l
        add a,8
        ld l,a
        ld a,e
        xor (hl)
        ld (hl),a
        ret

SIDEKEY: ld hl,HASH
        ld a,(hl)
        xor 5AH
        ld (hl),a
        inc hl
        ld a,(hl)
        xor 0C3H
        ld (hl),a
        inc hl
        ld a,(hl)
        xor 96H
        ld (hl),a
        ret

; Droits A (0 a 15) dans la cle.
CASKEY: add a,ZOB2+128&255
        ld l,a
        ld h,ZOB2/256
        jr KEY3
; Prise en passant vers A : seule la colonne compte.
EPKEY:  and 7
        add a,ZOB2+160&255
        ld l,a
        ld h,ZOB2/256
KEY3:   ld de,HASH
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        inc e
        inc h
        ld a,(de)
        xor (hl)
        ld (de),a
        ret

; Valeur de position de la piece B en C : D milieu, E finale. Garde BC.
PVAL:   ld h,PTAB/256
        ld l,b
        ld a,(hl)
        xor c
        bit 5,b
        jr z,.w
        xor 70H
.w:     set 7,l
        set 6,l
        ld h,(hl)
        ld l,a
        ld d,(hl)
        inc h
        inc h
        ld e,(hl)
        ret

; Ajoute ou retire la piece B en C : materiel, position, phase. Garde BC.
ADDP:   ld a,b
        jr PSUM
SUBP:   ld a,b
        xor 30H                 ; retirer un blanc = ajouter un noir
PSUM:   ld (PSIGN),a
        call PVAL
        push bc
        ld c,e                  ; C finale
        ld a,b
        and 7
        add a,a
        add a,a
        ld b,d                  ; B milieu
        ld l,a
        ld h,0
        ld de,VALUES
        add hl,de
        ld a,b
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld a,(hl)
        add a,e
        ld e,a
        inc hl
        ld a,(hl)
        adc a,d
        ld d,a                  ; DE milieu, materiel compris
        inc hl
        push hl
        ld hl,(MG)
        ld a,(PSIGN)
        bit 4,a
        jr z,.sub
        add hl,de
        jr .mg
.sub:   or a
        sbc hl,de
.mg:    ld (MG),hl
        pop hl
        ld a,c
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld a,(hl)
        add a,e
        ld e,a
        inc hl
        ld a,(hl)
        adc a,d
        ld d,a
        ld hl,(EG)
        ld a,(PSIGN)
        bit 4,a
        jr z,.sub2
        add hl,de
        jr .eg
.sub2:  or a
        sbc hl,de
.eg:    ld (EG),hl
        pop bc
        ld a,b                  ; phase : le signe vient du vrai camp
        and 7
        ld e,a
        ld d,0
        ld hl,PHASES
        add hl,de
        ld e,(hl)
        ld hl,PSIGN
        ld a,b
        xor (hl)
        ld a,(PHASE)
        jr nz,.less
        add a,e
        ld (PHASE),a
        ret
.less:  sub e
        ld (PHASE),a
        ret

; ---- Jouer et defaire ------------------------------------------------
; Joue MVF -> MVT. Garde IX.
MAKE:   push ix
        pop de
        ld hl,STATE
        LDI16
        ld a,(MVF)
        ld c,a
        ld h,BRD/256
        ld l,a
        ld b,(hl)               ; B piece, C depart
        ld (hl),0
        ld (ix+FMF),a
        ld (ix+FMP),b
        ld a,(MVT)
        ld (ix+FMT),a
        and 77H
        ld e,a                  ; E arrivee
        ld hl,FIFTY
        inc (hl)
        ld hl,EP
        ld d,(hl)
        bit 7,d
        jr nz,.noep
        ld (hl),NOEP
        push de
        ld a,d
        call EPKEY
        pop de
.noep:  ld h,BRD/256
        ld l,e
        ld a,(hl)
        or a
        jr nz,.take
        ld (ix+FCAP),a
        ld a,d
        cp e
        jr nz,.moved
        ld a,b
        and 7
        dec a
        jr nz,.moved
        ld a,e
        xor 10H
        ld l,a
        ld a,(hl)
        ld (hl),0
.take:  push de
        push bc
        ld (ix+FCAP),a
        ld (ix+FCSQ),l
        ld b,a
        ld c,l
        ld h,PIDX/256
        ld e,(hl)               ; E sa place
        ld (ix+FCSL),e
        rrca
        rrca
        rrca
        rrca
        and 3
        ld l,a
        ld h,PLIST/256
        dec (hl)
        ld l,(hl)
        ld a,(hl)               ; la derniere piece prend sa place
        ld l,e
        ld (hl),a
        ld h,PIDX/256
        ld l,a
        ld (hl),e
        call HXOR
        call SUBP
        ld a,b
        and 7
        dec a
        call z,PAWNX
        xor a
        ld (FIFTY),a
        pop bc
        pop de

.moved: ld h,PIDX/256
        ld l,c
        ld a,(hl)
        ld l,e
        ld (hl),a
        ld h,PLIST/256
        ld l,a
        ld (hl),e
        ld a,b
        and 7
        dec a
        jp z,.pawn
.plain: ld h,BRD/256
        ld l,e
        ld (hl),b
        push de
        call HXOR
        call PVAL
        pop hl
        ld c,l                  ; C arrivee
        push de
        call HXOR
        call PVAL
        pop hl                  ; HL ancien, DE nouveau
        ld a,d
        sub h
        ld d,a
        ld a,e
        sub l
        ld e,a
        call DIFF
.rights: ld a,(CASTLE)
        or a
        jr z,.flip
        ld d,a
        ld h,PIDX/256
        ld a,(ix+FMF)
        add a,8
        ld l,a
        ld a,(hl)
        ld e,a
        ld a,c
        add a,8
        ld l,a
        ld a,(hl)
        and e
        and d
        cp d
        jr z,.same
        ld (CASTLE),a
        push de
        call CASKEY
        pop de
        ld a,d
        call CASKEY
.same:  ld a,b
        and 7
        cp 6
        jr nz,.flip
        ld a,c
        sub (ix+FMF)
        cp 2
        jr z,.short
        cp 254
        jr nz,.flip
        ld e,c                  ; grand roque : la tour va a droite du roi
        inc e
        ld a,c
        sub 2
        jr .rook
.short: ld e,c
        dec e
        ld a,c
        inc a
.rook:  ld c,a
        ld a,b
        and 30H
        or 4
        ld b,a
        call SLIDE
        push de
        call HXOR
        call PVAL
        pop hl
        ld c,l
        push de
        call HXOR
        call PVAL
        pop hl
        ld a,d
        sub h
        ld d,a
        ld a,e
        sub l
        ld e,a
        call DIFF
.flip:  ld hl,SIDE
        ld a,(hl)
        xor 30H
        ld (hl),a
        jp SIDEKEY

.pawn:  xor a
        ld (FIFTY),a
        push de
        call PAWNX
        pop de
        ld a,e
        and 70H
        jr z,.promo
        cp 70H
        jr z,.promo
        push de
        push bc
        ld c,e
        call PAWNX
        pop bc
        pop de
        ld a,e
        sub c
        cp 20H
        jr z,.double
        cp 0E0H
        jr nz,.go
.double: ld h,BRD/256           ; en passant : seulement s'il y a un preneur
        ld l,e
        ld a,b
        xor 30H
        inc l
        cp (hl)
        jr z,.ep
        dec l
        dec l
        cp (hl)
        jr nz,.go
.ep:    ld a,c
        add a,e
        rra
        ld (EP),a
        push de
        call EPKEY
        pop de
.go:    jp .plain

.promo: push de
        call HXOR
        call SUBP
        pop de
        ld c,e
        ld a,(ix+FMT)
        rlca                    ; bits 7 et 3 -> 0 a 3
        ld d,0
        jr nc,.p1
        ld d,2
.p1:    and 10H
        jr z,.p2
        inc d
.p2:    ld e,d
        ld d,0
        ld hl,PROMOS
        add hl,de
        ld a,b
        and 30H
        or (hl)
        ld b,a
        ld h,BRD/256
        ld l,c
        ld (hl),b
        call HXOR
        call ADDP
        jp .rights

; Ajoute D, E (vus par la piece B) a MG et EG. Garde BC.
DIFF:   ld a,b
        and 20H
        jr z,.w
        xor a
        sub d
        ld d,a
        xor a
        sub e
        ld e,a
.w:     ld a,e
        ld (PSIGN),a
        ld a,d
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(MG)
        add hl,de
        ld (MG),hl
        ld a,(PSIGN)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(EG)
        add hl,de
        ld (EG),hl
        ret

; La piece B passe de C a E : plateau et listes. Garde BC, DE.
SLIDE:  ld h,BRD/256
        ld l,c
        ld (hl),0
        ld l,e
        ld (hl),b
        ld h,PIDX/256
        ld l,c
        ld a,(hl)
        ld l,e
        ld (hl),a
        ld h,PLIST/256
        ld l,a
        ld (hl),e
        ret

UNMAKE: push ix
        pop hl
        ld de,STATE
        LDI16
        ld b,(ix+FMP)
        ld a,(ix+FMT)
        and 77H
        ld c,a                  ; C arrivee, E depart
        ld e,(ix+FMF)
        call SLIDE
        ld a,b
        and 7
        dec a
        jr z,.pawn
        cp 5
        jr nz,.taken
        ld a,c                  ; roque : la tour revient
        sub e
        cp 2
        jr z,.short
        cp 254
        jr nz,.taken
        ld a,c
        sub 2
        ld e,a
        inc c
        jr .rook
.short: ld e,c
        inc e
        dec c
.rook:  ld a,b
        and 30H
        or 4
        ld b,a
        jp SLIDE
.pawn:  push bc
        ld a,c
        and 70H
        jr z,.promo
        cp 70H
        jr z,.promo
        push de
        call PAWNF
        pop de
.promo: ld c,e
        call PAWNF
        pop bc
.taken: ld a,(ix+FCAP)
        or a
        ret z
        ld b,a
        ld c,(ix+FCSQ)
        ld e,(ix+FCSL)
        ld h,BRD/256
        ld l,c
        ld (hl),b
        rrca
        rrca
        rrca
        rrca
        and 3
        ld l,a
        ld h,PLIST/256
        ld d,(hl)               ; D place de la derniere
        inc (hl)
        ld l,d
        ld a,(hl)
        ld l,e
        ld (hl),c
        ld h,PIDX/256
        ld l,a
        ld (hl),d
        ld l,c
        ld (hl),e
        ld a,b
        and 7
        dec a
        ret nz
        jp PAWNF

; ---- Echecs ----------------------------------------------------------
; Case C attaquee par la couleur A ? Retenue si oui. Garde C.
ATTACKED: ld l,a
        ld h,PLIST/256
        rrca
        rrca
        rrca
        rrca
        ld e,a
        ld d,h
        ld a,(de)
        sub l
        ld b,a                  ; B nombre de pieces
        ld d,ATT/256
.next:  ld a,c
        sub (hl)
        ld e,a
        ld a,(de)
        or a
        jr nz,.maybe
.no:    inc l
        djnz .next
        or a
        ret
.maybe: push hl
        ld l,(hl)
        ld h,BRD/256
        ld h,(hl)               ; H piece, L sa case
        push hl
        ld l,h
        set 7,l
        ld h,PTAB/256
        and (hl)
        pop hl
        jr z,.miss
        and 18H
        jr z,.hit
        inc d                   ; glisse : le chemin est-il libre ?
        ld a,(de)
        dec d
        ld e,a
        ld h,BRD/256
        ld a,l
.walk:  add a,e
        cp c
        jr z,.hit
        ld l,a
        ld a,(hl)
        or a
        ld a,l
        jr z,.walk
.miss:  pop hl
        jr .no
.hit:   pop hl
        scf
        ret

; Le camp A est-il en echec ? Retenue si oui.
CHECKED: ld l,a
        ld h,PLIST/256
        ld c,(hl)
        xor 30H
        jr ATTACKED

; Apres MAKE : le coup laisse-t-il son propre roi en prise ? Retenue si oui.
ILLEGAL: ld a,(ix+FCHK)
        or a
        jr nz,FULLCHK
        ld a,(ix+FMP)
        and 7
        cp 6
        jr z,FULLCHK
        dec a
        jr nz,.pin
        ld a,(ix+FCAP)          ; en passant : deux pieces quittent un rang
        or a
        jr z,.pin
        ld a,(ix+FMT)
        and 77H
        cp (ix+FCSQ)
        jr nz,FULLCHK
.pin:   ld a,(SIDE)
        xor 30H
        ld l,a
        ld h,PLIST/256
        ld c,(hl)
        ld a,(SIDE)
        ld b,a
        ld a,(ix+FMF)
; Le roi en C est-il vise, dans la direction de la case A, par une piece a
; longue portee de la couleur B ? Retenue si oui.
RAYHIT: sub c
        ld l,a
        ld h,ATT/256
        ld a,(hl)
        and 18H
        ret z                   ; pas aligne : rien a craindre
        ld e,a
        inc h
        ld d,(hl)
        ld h,BRD/256
        ld a,c
.w:     add a,d
        ld l,a
        ld a,(hl)
        or a
        ld a,l
        jr z,.w
        ld a,(hl)
        ld l,a
        and b
        ret z
        ld h,PTAB/256
        set 7,l
        ld a,(hl)
        and e
        ret z
        scf
        ret
FULLCHK: ld a,(SIDE)
        xor 30H
        jr CHECKED

; Apres MAKE : le coup donne-t-il echec ? A = 1 ou 0.
GIVES:  ld a,(SIDE)
        ld l,a
        ld h,PLIST/256
        ld c,(hl)               ; C le roi adverse
        ld a,(ix+FMP)
        and 7
        cp 6
        jr z,.full
        dec a
        jr nz,.plain
        ld a,(ix+FMT)
        and 70H
        jr z,.full
        cp 70H
        jr z,.full
        ld a,(ix+FCAP)
        or a
        jr z,.plain
        ld a,(ix+FMT)
        cp (ix+FCSQ)
        jr nz,.full
.plain: ld a,(SIDE)
        xor 30H
        ld b,a                  ; B celui qui vient de jouer
        ld h,ATT/256
        ld a,(ix+FMT)
        and 77H
        ld d,a
        ld a,c
        sub d
        ld l,a
        ld a,(hl)
        or a
        jr z,.disc
        ld l,(ix+FMP)
        set 7,l
        ld h,PTAB/256
        and (hl)
        jr z,.disc
        and 18H
        jr z,.yes
        ld a,d
        call RAYHIT
        jr c,.yes
.disc:  ld a,(ix+FMF)
        call RAYHIT
        ld a,0
        rla
        ret
.yes:   ld a,1
        ret
.full:  ld a,(SIDE)
        xor 30H
        call ATTACKED
        ld a,0
        rla
        ret

; Avant MAKE : le coup MVF-MVT peut-il donner echec ? NZ si peut-etre.
MAYCHK: ld a,(SIDE)
        xor 30H
        ld l,a
        ld h,PLIST/256
        ld c,(hl)
        ld d,ATT/256
        ld a,(MVF)
        ld l,a
        ld a,c
        sub l
        ld e,a
        ld a,(de)
        and 18H
        ret nz
        ld a,(MVT)
        and 77H
        ld e,a
        ld a,c
        sub e
        ld e,a
        ld a,(de)
        or a
        ret z
        ld h,BRD/256
        ld l,(hl)
        ld h,PTAB/256
        set 7,l
        and (hl)
        ret

; ---- Generation ------------------------------------------------------
; Une entree : arrivee, note, depart. HL' pointe la suivante, B' le depart,
; C' le decalage du type, D' la page de son historique.
; C depart, B masque de l'adversaire, H page du plateau.
GENCAP: ld a,(ix+FLEND)
        exx
        ld l,a
        ld h,(ix+FLEND+1)
        exx
        ld a,(SIDE)
        ld l,a
        xor 30H
        ld b,a
        or 1
        ld (GPAWN+1),a          ; un pion adverse
        ld (GPAWN2+1),a
        ld a,0FH                ; ou se tient un pion qui defend la case
        bit 5,b
        jr nz,.def
        ld a,0EFH
.def:   ld (GDEF+1),a
        ld a,l
        rrca
        rrca
        rrca
        rrca
        ld d,PLIST/256
        ld e,a
        ld a,(de)
        ld (GEND),a
        ld h,d
.piece: push hl
        ld c,(hl)
        ld h,BRD/256
        ld l,c
        ld a,(hl)
        and 7
        dec a
        jp z,.pawn
        dec a
        jr z,.knight
        dec a
        jp z,.bishop
        dec a
        jp z,.rook
        dec a
        jp z,.queen
        ld a,c
        add a,1
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,255
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,16
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,240
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,15
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,17
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,241
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,239
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        jp .done
.knight:
        ld a,c
        add a,14
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,18
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,31
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,33
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,242
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,238
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,225
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        ld a,c
        add a,223
        ld l,a
        ld a,(hl)
        and b
        call nz,CAPT
        jp .done
.queen: call .diag
.rook:  ld d,1
        call RAYC
        ld d,255
        call RAYC
        ld d,16
        call RAYC
        ld d,240
        call RAYC
        jr .done
.bishop: call .diag
.done:  pop hl
        inc l
        ld a,(GEND)
        cp l
        jp nz,.piece
        exx
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        exx
        ret
.diag:  ld d,15
        call RAYC
        ld d,17
        call RAYC
        ld d,239
        call RAYC
        ld d,241
        jp RAYC

.pawn:  ld d,16
        bit 5,b
        jr nz,.up
        ld d,240
.up:    ld a,c
        add a,d
        ld l,a
        add a,d
        and 88H
        jr nz,.last
        dec l
        call .side
        inc l
        inc l
        call .side
        jr .done
.side:  ld a,(hl)
        and b
        jr nz,.cap
        ld a,(EP)
        cp l
        ret nz
        ld a,150                ; en passant
        jr .put
.cap:   ld a,(hl)
        and 7
        rlca
        rlca
        rlca
        rlca
        add a,133
.put:   ld e,a
        ld a,l
        jp CWRITE
.last:  ld a,(hl)               ; promotion en dame
        or a
        jr nz,.lcap
        ld a,220
        call .put
.lcap:  dec l
        ld a,(hl)
        and b
        ld a,230
        call nz,.put
        inc l
        inc l
        ld a,(hl)
        and b
        ld a,230
        call nz,.put
        jp .done

RAYC:   ld a,c
.s:     add a,d
        ld l,a
        ld a,(hl)
        or a
        ld a,l
        jr z,.s
        ld a,(hl)
        and b
        ret z
; Prise en L. Les plus belles d'abord ; une piece chere qui prend une piece
; defendue par un pion passe apres les coups calmes.
CAPT:   ld a,(hl)
        and 7
        ld e,a                  ; E victime
        ld a,l
        ld (CSQ),a
        ld l,c
        ld a,(hl)
        and 7
        ld d,a                  ; D preneur
        ld hl,CAPLOW-1
        add a,l
        ld l,a
        ld a,e
        cp (hl)
        jr c,CLOW
CGOOD:  ld a,e
        rlca
        rlca
        rlca
        rlca
        add a,134
        sub d
        ld e,a
CPUT:   ld a,(CSQ)
        ld l,a
        ld h,BRD/256
; Ecrit la prise de C en A, note E. Garde BC, HL.
CWRITE: exx
        ld (hl),a
        inc hl
        exx
        ld a,e
        exx
        ld (hl),a
        inc hl
        exx
        ld a,c
        exx
        ld (hl),a
        inc hl
        exx
        ret
CLOW:   ld h,BRD/256
        ld a,(CSQ)
GDEF:   add a,0
        ld l,a
        ld a,(hl)
GPAWN:  cp 0
        jr z,CPUT
        inc l
        inc l
        ld a,(hl)
GPAWN2: cp 0
        jr z,CPUT
        jr CGOOD

; Coups calmes, notes par l'historique, roques, sous-promotions.
GENQUI: ld a,(ix+FLEND)
        exx
        ld l,a
        ld h,(ix+FLEND+1)
        exx
        ld a,(SIDE)
        ld l,a
        ld b,a
        rrca
        rrca
        rrca
        rrca
        ld d,PLIST/256
        ld e,a
        ld a,(de)
        ld (GEND),a
        ld h,d
.piece: push hl
        ld c,(hl)
        ld h,BRD/256
        ld l,c
        ld e,(hl)
        ld l,e
        ld h,PTAB/256
        ld d,(hl)               ; decalage du type
        set 6,l
        set 7,l
        ld a,(hl)
        sub PSTM/256
        bit 5,e
        jr z,.white
        add a,2
.white: add a,HIST/256
        ld l,a
        ld a,c
        exx
        ld b,a
        exx
        ld a,d
        exx
        ld c,a
        exx
        ld a,l
        exx
        ld d,a
        exx
        ld a,e
        and 7
        ld h,BRD/256
        dec a
        jp z,.pawn
        dec a
        jr z,.knight
        dec a
        jr z,.bishop
        dec a
        jr z,.rook
        dec a
        jr z,.queen
        call CASTLES
        ld de,KSTEPS
        jr .leap
.knight: ld de,NSTEPS
.leap:  ld h,BRD/256
.step:  ld a,(de)
        or a
        jr z,.done
        inc de
        add a,c
        ld l,a
        ld a,(hl)
        or a
        jr nz,.step
        ld a,l
        exx
        ld (hl),a
        inc hl
        xor c
        ld e,a
        ld a,(de)
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        exx
        jr .step
.queen: call .diag
.rook:  ld d,1
        call RAYQ
        ld d,255
        call RAYQ
        ld d,16
        call RAYQ
        ld d,240
        call RAYQ
        jr .done
.bishop: call .diag
.done:  pop hl
        inc l
        ld a,(GEND)
        cp l
        jp nz,.piece
        exx
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        exx
        ret
.diag:  ld d,15
        call RAYQ
        ld d,17
        call RAYQ
        ld d,239
        call RAYQ
        ld d,241
        jp RAYQ

.pawn:  ld d,16
        bit 4,b
        jr nz,.up
        ld d,240
.up:    ld a,c
        add a,d
        ld l,a
        add a,d
        and 88H
        jr nz,.last
        ld a,(hl)
        or a
        jr nz,.done
        call QUIET1
        ld a,c                  ; depuis son rang de depart ?
        sub d
        sub d
        and 88H
        jr z,.done
        ld a,l
        add a,d
        ld l,a
        ld a,(hl)
        or a
        call z,QUIET1
        jr .done
.last:  ld a,(hl)
        or a
        call z,.under
        dec l
        ld a,(hl)
        and 30H
        xor b
        cp 30H
        call z,.under
        inc l
        inc l
        ld a,(hl)
        and 30H
        xor b
        cp 30H
        call z,.under
        jr .done
.under: ld a,l                  ; cavalier, tour, fou
        ld e,2
        or 8
        call .uput
        ld a,l
        ld e,0
        or 80H
        call .uput
        ld a,l
        or 88H
.uput:  exx
        ld (hl),a
        inc hl
        exx
        ld a,e
        exx
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        exx
        ret

RAYQ:   ld l,c
.s:     ld a,l
        add a,d
        ld l,a
        ld a,(hl)
        or a
        ret nz
        ld a,l
        exx
        ld (hl),a
        inc hl
        xor c
        ld e,a
        ld a,(de)
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        exx
        jp .s

QUIET1: ld a,l
        exx
        ld (hl),a
        inc hl
        xor c
        ld e,a
        ld a,(de)
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        exx
        ret

; Roques du roi en C. La case d'arrivee est controlee par ILLEGAL.
CASTLES: ld a,(ix+FCHK)
        or a
        ret nz
        ld a,(CASTLE)
        bit 4,b
        jr nz,.w
        rrca
        rrca
.w:     ld e,a
        bit 0,e
        jr z,.long
        ld l,c
        inc l
        ld a,(hl)
        inc l
        or (hl)
        jr nz,.long
        dec l
        call .safe
        jr c,.long
        ld l,c
        inc l
        inc l
        call QUIET1
.long:  bit 1,e
        ret z
        ld l,c
        dec l
        ld a,(hl)
        dec l
        or (hl)
        dec l
        or (hl)
        ret nz
        inc l
        inc l
        call .safe
        ret c
        ld l,c
        dec l
        dec l
        jp QUIET1
.safe:  push bc
        push de
        push hl
        ld a,b
        ld c,l
        xor 30H
        call ATTACKED
        pop hl
        pop de
        pop bc
        ret

; Sort le coup le mieux note : MVT, MVF, A sa note. Z s'il n'en reste pas.
PICK:   ld e,(ix+FLEND)
        ld d,(ix+FLEND+1)
        ld l,(ix+FLPTR)
        ld h,(ix+FLPTR+1)
        or a
        sbc hl,de
        ret z
        add hl,de
        ld a,(ix+FCURS)
        or a
        jr nz,.sort
        ld a,(hl)
        ld (MVT),a
        inc hl
        inc hl
        ld a,(hl)
        ld (MVF),a
        inc hl
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
        or 1
        ld a,0
        ret
.sort:
        push hl
        ld (PBEST),hl
        inc hl
        ld c,(hl)
.l:     inc hl
        inc hl
        ld a,l
        cp e
        jr z,.end
.go:    inc hl
        ld a,c
        cp (hl)
        jr nc,.l
        ld c,(hl)
        dec hl
        ld (PBEST),hl
        inc hl
        jp .l
.end:   ld a,h
        cp d
        jr nz,.go
        pop de                  ; DE la premiere, HL la meilleure
        ld hl,(PBEST)
        ld b,(hl)
        ld a,(de)
        ld (hl),a
        ld a,b
        ld (de),a
        ld (MVT),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        ld b,(hl)
        ld a,(de)
        ld (hl),a
        ld a,b
        ld (de),a
        ld (MVF),a
        inc de
        ld (ix+FLPTR),e
        ld (ix+FLPTR+1),d
        ld (ix+FCURS),c
        or 1
        ld a,c
        ret

; ---- Evaluation ------------------------------------------------------
; HL = score du camp au trait.
; EVAL : complete. EVALQ : apres une prise, les criteres fins de la mere.
EVALQ:  call EVALB
        ret c
        ld (EFAST),hl
INHERIT: ld l,(ix+FFINE-64)
        ld h,(ix+FFINE-63)
        ld (ix+FFINE),l
        ld (ix+FFINE+1),h
EVSUM:  ld de,(EFAST)           ; HL criteres fins ; score du camp au trait
        add hl,de
        ld a,(SIDE)
        cp 10H
        call nz,NEGHL
        ld de,TEMPO
        add hl,de
        ret

EVAL:   call EVALB
        ret c
        ld (EFAST),hl
        ld a,(PLY)
        or a
        jr z,.full
        ld a,(ix+FNULL)         ; apres un tour passe, rien n'a change
        or a
        jr nz,INHERIT
        call INHERIT            ; trop loin de la fenetre : assez precis
        ld (ESUM),hl
        ld e,(ix+FALPHA)
        ld d,(ix+FALPHA+1)
        or a
        sbc hl,de
        ld de,-LAZYM
        or a
        sbc hl,de
        jp m,.lazy
        ld hl,(ESUM)
        ld e,(ix+FBETA)
        ld d,(ix+FBETA+1)
        or a
        sbc hl,de
        ld de,LAZYM
        or a
        sbc hl,de
        jp p,.lazy
.full:  call FINE
        ld (ix+FFINE),l
        ld (ix+FFINE+1),h
        jr EVSUM
.lazy:  ld hl,(ESUM)
        ret

; HL = materiel, cases, pions et abri, vus des blancs. Retenue et 0 si nulle.
EVALB:  ld hl,(PKEY)
        ld a,h
        or l
        jr nz,.play
        ld a,(PHASE)            ; ni pion ni piece capable de mater
        cp 2
        jr nc,.play
        ld hl,0
        ld (ix+FFINE),l
        ld (ix+FFINE+1),h
        scf
        ret
.play:  call PAWNS              ; PMG et PEG, en demi-points
        ld hl,(PMG)
        add hl,hl
        ld de,(MG)
        add hl,de
        ld (EMG),hl
        ld hl,(PEG)
        add hl,hl
        ld de,(EG)
        add hl,de
        ld (EEG),hl
        ld a,(PHASE)
        cp 8
        jr c,.few
        call SHELTER
        jr .mix
.few:   call LONE
.mix:   call TAPER
        or a
        ret

; Roi seul et plus de pion : le pousser au bord et rapprocher l'autre roi,
; sinon la machine ne saurait pas mater.
LONE:   ld hl,(PKEY)
        ld a,h
        or l
        ret nz
        ld a,(PLIST+2)
        cp 21H
        ld a,(PLIST+20H)
        jr z,.bk
        ld a,(PLIST+1)
        cp 11H
        ret nz
        call .far
        call NEGHL
        jr .add
.bk:    call .far
.add:   ld de,(EEG)
        add hl,de
        ld (EEG),hl
        ret
; HL = 10 x ecart au centre + 4 x (14 - ecart entre les rois).
.far:   ld c,a
        call .edge
        ld b,a
        ld a,c
        rrca
        rrca
        rrca
        rrca
        call .edge
        add a,b
        ld b,a                  ; 0 a 6
        add a,a
        add a,a
        add a,b
        ld b,a                  ; 5 x ecart au centre
        ld a,(PLIST+10H)
        ld h,a
        ld a,(PLIST+20H)
        ld l,a
        and 7
        ld c,a
        ld a,h
        and 7
        sub c
        jr nc,.p1
        neg
.p1:    ld c,a
        ld a,l
        and 70H
        ld l,a
        ld a,h
        and 70H
        sub l
        jr nc,.p2
        neg
.p2:    rrca
        rrca
        rrca
        rrca
        add a,c                 ; ecart entre les rois
        add a,a
        neg
        add a,28
        add a,b
        ld l,a
        ld h,0
        add hl,hl
        ret
.edge:  and 7                   ; 0 au centre, 3 au bord
        cp 4
        jr nc,.e1
        cpl
        add a,4                 ; 3 - colonne
        ret
.e1:    sub 4
        ret

; HL = melange de EMG et EEG selon le materiel restant.
TAPER:  ld a,(PHASE)
        cp 25
        jr c,.ph
        ld a,24
.ph:    ld e,a
        ld d,0
        ld hl,PH16
        add hl,de
        ld a,(hl)               ; 0 a 16
        ld hl,(EMG)
        ld de,(EEG)
        or a
        sbc hl,de
        ex de,hl                ; DE = milieu - finale
        ld hl,0
        ld b,5
.mul:   add hl,hl
        rlca
        bit 5,a
        jr z,.z
        add hl,de
.z:     djnz .mul
        ld b,4
.div:   sra h
        rr l
        djnz .div
        ld de,(EEG)
        add hl,de
        ret

; Mobilite, rois menaces, tours sur colonnes, fous, pions passes. HL score
; vu des blancs. HL' milieu et DE' finale s'ajoutent au fil des pieces.
FINE:   exx
        ld hl,0
        ld d,h
        ld e,l
        exx
        ld a,20H
        call .camp
        exx
        xor a                   ; noirs : a retrancher
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        xor a
        sub e
        ld e,a
        ld a,0
        sbc a,d
        ld d,a
        exx
        ld a,10H
        call .camp
        exx
        ld (EMG),hl
        ld (EEG),de
        exx
        jp TAPER

.camp:  ld l,a                  ; A camp
        ld (FSIDE),a
        or OFF
        ld (.own+1),a
        ld a,l
        xor 30H
        ld e,a
        ld d,PLIST/256
        ld a,(de)
        ld (FKING),a            ; roi adverse
        ld (.fk+1),a
        ld a,l
        rrca
        rrca
        rrca
        rrca
        ld e,a
        ld a,(de)
        ld (.end+1),a
        xor a
        ld (FPAIR),a
        ld h,d
.loop:  inc l
.end:   ld a,0
        cp l
        jp z,.rest
        ld e,(hl)               ; E case de la piece
        ld d,BRD/256
        ld a,(de)
        and 7
        dec a
        jr z,.loop
        push hl
        ld b,e                  ; B case de la piece
        ld c,0                  ; C cases libres atteintes
        dec a
        jp z,.knight
        dec a
        jp z,.bishop
        dec a
        jp z,.rook
        xor a
        ld h,BRD/256
        ld l,b
        ld de,1
.qs1: add hl,de
        or (hl)
        jr nz,.qn1
        inc c
        jp .qs1
.qn1:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFFFH
.qs2: add hl,de
        or (hl)
        jr nz,.qn2
        inc c
        jp .qs2
.qn2:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,16
.qs3: add hl,de
        or (hl)
        jr nz,.qn3
        inc c
        jp .qs3
.qn3:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFF0H
.qs4: add hl,de
        or (hl)
        jr nz,.qn4
        inc c
        jp .qs4
.qn4:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,15
.qs5: add hl,de
        or (hl)
        jr nz,.qn5
        inc c
        jp .qs5
.qn5:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,17
.qs6: add hl,de
        or (hl)
        jr nz,.qn6
        inc c
        jp .qs6
.qn6:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFEFH
.qs7: add hl,de
        or (hl)
        jr nz,.qn7
        inc c
        jp .qs7
.qn7:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFF1H
.qs8: add hl,de
        or (hl)
        jr nz,.qn8
        inc c
        jp .qs8
.qn8:
        ld a,48
        ld d,96+24
        jp .add
.bishop:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,15
.bs1: add hl,de
        or (hl)
        jr nz,.bn1
        inc c
        jp .bs1
.bn1:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,17
.bs2: add hl,de
        or (hl)
        jr nz,.bn2
        inc c
        jp .bs2
.bn2:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFEFH
.bs3: add hl,de
        or (hl)
        jr nz,.bn3
        inc c
        jp .bs3
.bn3:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFF1H
.bs4: add hl,de
        or (hl)
        jr nz,.bn4
        inc c
        jp .bs4
.bn4:
        ld hl,FPAIR
        inc (hl)
        ld a,16
        ld d,96+8
        jp .add
.rook:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,1
.rs1: add hl,de
        or (hl)
        jr nz,.rn1
        inc c
        jp .rs1
.rn1:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFFFH
.rs2: add hl,de
        or (hl)
        jr nz,.rn2
        inc c
        jp .rs2
.rn2:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,16
.rs3: add hl,de
        or (hl)
        jr nz,.rn3
        inc c
        jp .rs3
.rn3:
        xor a
        ld h,BRD/256
        ld l,b
        ld de,0FFF0H
.rs4: add hl,de
        or (hl)
        jr nz,.rn4
        inc c
        jp .rs4
.rn4:
        ld a,(FSIDE)            ; colonne sans pion ami ?
        and 20H
        rrca
        ld l,a
        ld a,b
        and 7
        or l
        add a,PFILE&255
        ld l,a
        ld h,PFILE/256
        ld a,(hl)
        or a
        jr nz,.closed
        ld a,l
        xor 16
        ld l,a
        ld a,(hl)
        ld hl,ROPM+256*ROPE     ; ni pion ennemi : ouverte
        or a
        jr z,.open
        ld hl,RSEM+256*RSEE
.open:  ld a,l
        exx
        call ADDMG
        exx
        ld a,h
        exx
        call ADDEG
        exx
.closed: ld a,32
        ld d,96+16
        jr .add
.knight: ld h,d
.own:   ld d,0
        ld a,e
        add a,14
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k0
        inc c
.k0:
        ld a,e
        add a,18
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k1
        inc c
.k1:
        ld a,e
        add a,31
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k2
        inc c
.k2:
        ld a,e
        add a,33
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k3
        inc c
.k3:
        ld a,e
        add a,242
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k4
        inc c
.k4:
        ld a,e
        add a,238
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k5
        inc c
.k5:
        ld a,e
        add a,225
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k6
        inc c
.k6:
        ld a,e
        add a,223
        ld l,a
        ld a,(hl)
        and d
        jr nz,.k7
        inc c
.k7:
        xor a
        ld d,96
.add:   add a,c                 ; mobilite
        ld l,a
        ld h,MOBTAB/256
        ld c,(hl)
        set 7,l
        ld a,(hl)
        exx
        ld c,a
        rla
        sbc a,a
        ld b,a
        ex de,hl
        add hl,bc
        ex de,hl
        exx
.fk:    ld a,0                  ; distance au roi adverse
        sub b
        ld l,a
        ld h,DISTS/256
        ld a,(hl)
        add a,d
        ld l,a
        ld h,MOBTAB/256
        ld a,(hl)
        add a,c
        exx
        ld c,a
        rla
        sbc a,a
        ld b,a
        add hl,bc
        exx
        pop hl
        jp .loop

.rest:  ld a,(FPAIR)
        cp 2
        jr c,.passed
        exx
        ld a,PAIRM
        call ADDMG
        ld a,PAIRE
        call ADDEG
        exx
; Pions passes : la course des rois, et la case devant.
.passed: ld a,(PKEY)
        ld l,a
        ld h,PCACHE/256+5
        ld a,(FSIDE)
        cp 10H
        jr z,.wp
        inc h
.wp:    ld a,(hl)
        or a
        ret z
        ld c,a                  ; C colonnes a voir
        ld a,(FSIDE)
        and 20H
        rrca
        jr z,.view
        add a,8                 ; rangs vus par son camp
.view:  add a,PFILE&255
        ld l,a
        ld h,PFILE/256
        ld b,0                  ; B colonne
.pass:  srl c
        jr nc,.pnext
        push hl
        ld a,(hl)
        ld e,255                ; E rang du plus avance
.top:   inc e
        srl a
        jr nz,.top
        ld a,e                  ; case devant lui
        inc a
        rlca
        rlca
        rlca
        rlca
        or b
        ld d,a
        ld a,(FSIDE)
        cp 10H
        jr z,.sq
        ld a,d
        xor 70H
        ld d,a
.sq:    ld h,BRD/256            ; occupee ?
        ld l,d
        ld a,(hl)
        or a
        jr z,.free
        ld a,e
        add a,BLKM&255
        ld l,a
        ld h,BLKM/256
        ld a,(hl)
        exx
        call ADDMG
        exx
        ld a,l
        add a,8
        ld l,a
        ld a,(hl)
        exx
        call ADDEG
        exx
.free:  ld a,(FKING)
        sub d
        ld l,a
        ld h,DISTS/256
        ld a,(hl)
        ld l,a
        ld a,e
        add a,KENE&255
        call .race
        ld a,(FSIDE)
        ld l,a
        ld h,PLIST/256
        ld a,(hl)
        sub d
        ld l,a
        ld h,DISTS/256
        ld a,(hl)
        ld l,a
        ld a,e
        add a,KOWN&255
        call .race
        pop hl
.pnext: inc hl
        inc b
        ld a,c
        or a
        jr nz,.pass
        ret
; Ajoute en finale la distance L fois la valeur en A (page de KENE), sur 2.
.race:  push de
        push bc
        ld b,l
        ld l,a
        ld h,KENE/256
        ld a,(hl)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,0
        ld a,b
        or a
        jr z,.r0
.rm:    add hl,de
        djnz .rm
        sra h
        rr l
.r0:    push hl
        exx
        pop bc
        ex de,hl
        add hl,bc
        ex de,hl
        exx
        pop bc
        pop de
        ret
; Avec les registres secondaires : ajoute A signe.
ADDMG:  ld c,a
        rla
        sbc a,a
        ld b,a
        add hl,bc
        ret
ADDEG:  ld c,a
        rla
        sbc a,a
        ld b,a
        ex de,hl
        add hl,bc
        ex de,hl
        ret

; Le roi derriere ses pions : corrige EMG. Garde d'une fois sur l'autre.
SHELTER: ld a,(PLIST+20H)
        and 7
        rlca
        rlca
        rlca
        ld l,a
        ld a,(PLIST+10H)
        and 7
        or l
        or 80H
        ld e,a                  ; E colonnes des deux rois
        ld a,(PKEY)
        ld l,a
        ld h,PCACHE/256+3
        ld a,(hl)
        cp e
        jr z,.known
        ld (hl),e
        push hl
        ld a,(PLIST+20H)
        ld de,PFILE+16
        call .king
        push de
        ld a,(PLIST+10H)
        ld de,PFILE
        call .king
        pop hl
        ld a,l
        sub e
        pop hl
        inc h
        ld (hl),a
        dec h
.known: inc h
        ld a,(hl)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(EMG)
        add hl,de
        add hl,de               ; demi-points
        ld (EMG),hl
        ret
.king:  and 7                   ; trois colonnes autour du roi
        jr nz,.a
        inc a
.a:     cp 7
        jr nz,.b
        dec a
.b:     dec a
        add a,e
        ld l,a
        ld h,d
        ld e,0
        ld b,3
.f:     ld a,(hl)
        or a
        jr nz,.pawn
        ld a,e                  ; colonne sans pion ami
        add a,SHSEMI
        ld e,a
        ld a,l
        xor 16
        ld l,a
        ld a,(hl)
        or a
        jr nz,.half
        ld a,e                  ; ni ennemi : ouverte
        add a,SHOPEN
        ld e,a
.half:  ld a,l
        xor 16
        ld l,a
        jr .n
.pawn:  push hl
        ld a,l                  ; le rang vu par son camp
        bit 4,a
        jr z,.own
        add a,8
.own:   ld l,a
        ld a,(hl)
        pop hl
        and 6                   ; deuxieme ou troisieme rang
        jr nz,.n
        ld a,e
        add a,SHADV
        ld e,a
.n:     inc hl
        djnz .f
        ld d,0
        ret

; Structure de pions, gardee en memoire d'une position a l'autre.
PAWNS:  ld hl,(PKEY)
        ld a,h
        ld h,PCACHE/256
        cp (hl)
        jr nz,.miss
        inc h
        ld e,(hl)
        inc h
        ld c,(hl)
        ld a,h
        add a,5
        ld h,a
        ld d,(hl)
        inc h
        ld b,(hl)
        ld (PMG),de
        ld (PEG),bc
        ret
.miss:  ld (hl),a
        push hl
        exx
        ld hl,0                 ; HL' milieu, DE' finale
        ld d,h
        ld e,l
        exx
        ld hl,0
        ld (WPASS),hl
        ld hl,PFILE+16          ; noirs : comptes puis retournes
        ld de,PFILE+8
        ld a,8
        ld (PDELTA),a
        call .camp
        ld a,(WPASS)
        ld (BPASS),a
        xor a
        ld (WPASS),a
        exx
        call NEGHL
        ex de,hl
        call NEGHL
        ex de,hl
        exx
        ld hl,PFILE
        ld de,PFILE+16
        xor a
        ld (PDELTA),a
        call .camp
        exx
        ld (PMG),hl
        ld (PEG),de
        exx
        pop hl
        inc h
        ld a,(PMG)
        ld (hl),a
        inc h
        ld a,(PEG)
        ld (hl),a
        inc h
        ld (hl),0               ; abri des rois a refaire
        inc h
        inc h
        ld a,(WPASS)
        ld (hl),a
        inc h
        ld a,(BPASS)
        ld (hl),a
        inc h
        ld a,(PMG+1)
        ld (hl),a
        inc h
        ld a,(PEG+1)
        ld (hl),a
        ret
; HL colonnes de ce camp (ou sa vue, + PDELTA), DE celles de l'autre dans la
; meme orientation.
.camp:  ld a,(PDELTA)
        add a,l
        ld l,a
        ld c,0                  ; C colonne
.file:  ld a,(hl)
        or a
        jp z,.next
        ld b,a                  ; B pions de la colonne
        dec a
        and b
        jr z,.single
        exx
        ld a,-PDBLM
        call ADDMG
        ld a,-PDBLE
        call ADDEG
        exx
.single: ld a,c                 ; voisins
        or a
        ld a,0
        jr z,.nol
        dec hl
        ld a,(hl)
        inc hl
.nol:   bit 0,c
        jr z,.r
        bit 1,c
        jr z,.r
        bit 2,c
        jr nz,.nor
.r:     inc hl
        or (hl)
        dec hl
.nor:   or a
        jr nz,.sup
        exx
        ld a,-PISOM
        call ADDMG
        ld a,-PISOE
        call ADDEG
        exx
.sup:   ld h,a                  ; soutenus ou cote a cote
        add a,a
        or h
        and b
        ld h,PFILE/256
.pro:   jr z,.alone
        push de
        ld e,a
        dec a
        and e
        ld e,a
        exx
        ld a,PPROM
        call ADDMG
        ld a,PPROE
        call ADDEG
        exx
        ld a,e
        pop de
        or a
        jr .pro
.alone: push hl                 ; passe : rien devant, colonnes voisines comprises
        push de
        ex de,hl
        ld a,(hl)
        ld e,a
        ld a,c
        or a
        jr z,.el
        dec hl
        ld a,(hl)
        or e
        ld e,a
        inc hl
.el:    ld a,c
        cp 7
        jr z,.er
        inc hl
        ld a,(hl)
        or e
        ld e,a
.er:    ld a,b                  ; bit du pion le plus avance
        ld d,0
.top:   inc d
        srl a
        jr nz,.top              ; D rang + 1
        ld a,1
        ld b,d
.pw:    add a,a
        djnz .pw                ; 2 puissance (rang + 1), 0 au-dela de 7
        dec a
        cp e
        jr c,.blocked           ; un pion adverse devant
        ld hl,PASSM-1
        ld a,d
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        exx
        call ADDMG
        exx
        ld de,8
        add hl,de
        ld a,(hl)
        exx
        call ADDEG
        exx
        ld a,c
        ld hl,BITS
        add a,l
        ld l,a
        ld a,(WPASS)
        or (hl)
        ld (WPASS),a
.blocked: pop de
        pop hl
.next:  inc hl
        inc de
        inc c
        ld a,c
        cp 8
        jp nz,.file
        ret

; ---- Table des positions ---------------------------------------------
; HL = fiche de HASH. 8 octets : cle (3), coup (2), score (2), profondeur et
; borne (1 : au moins, 2 : au plus, 3 : exact, dans les bits 6 et 7).
TTADDR: ld hl,(HASH)
        ld a,l
        and 0F8H
        ld l,a
        ld a,h
        and 7FH
        cp TTPAGES
        jr c,.ok
        sub 128-TTPAGES
.ok:    add a,TT/256
        ld h,a
        ret

; Z si la position est connue ; HL sur le coup.
TTFIND: call TTADDR
        ld de,HASH+1
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        inc hl
        ret

; Range HL, borne A, profondeur (IX+FDEPTH), coup FBM.
TTSTORE: ld c,a
        ld (TSCORE),hl
        ld de,MATED             ; un mat se compte depuis cette position
        or a
        sbc hl,de
        jp m,.neg
        ld hl,(TSCORE)
        ld a,(PLY)
        ld e,a
        ld d,0
        add hl,de
        ld (TSCORE),hl
        jr .put
.neg:   ld hl,(TSCORE)
        add hl,de
        bit 7,h
        jp z,.put
        ld hl,(TSCORE)
        ld a,(PLY)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld (TSCORE),hl
.put:   call TTADDR
        ld b,1                  ; B : 1 si autre position
        push hl
        ld de,HASH+1
        ld a,(de)
        cp (hl)
        jr nz,.other
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.other
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.other
        dec b
.other: pop hl
        push hl
        ld de,HASH+1
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        inc hl
        ld a,(ix+FBM)
        ld e,a
        ld a,(ix+FBM+1)
        ld d,a
        or e
        jr nz,.move
        dec b
        jr z,.move              ; sans coup : garde l'ancien de cette position
        inc hl
        inc hl
        jr .score
.move:  ld (hl),e
        inc hl
        ld (hl),d
        inc hl
.score: ld de,(TSCORE)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,c
        rrca
        rrca
        or (ix+FDEPTH)
        ld (hl),a
        pop hl
        ret

; ---- Recherche -------------------------------------------------------
; Horloge et arret, toutes les 64 positions.
POLL:   ld hl,NODES
        inc (hl)
        ld a,(hl)
        and 63
        ret nz
        ld a,(hl)
        or a
        jr nz,.clock
        inc hl
        inc (hl)
        jr nz,.clock
        inc hl
        inc (hl)
.clock: in a,(CLKPORT)
        cp 255
        jr z,.old
        ld b,a
        ld a,(LASTCLK)
        ld c,a
        ld a,b
        ld (LASTCLK),a
        sub c
        jr nc,.add
        add a,250               ; l'horloge va de 0 a 249 dixiemes
        jr .add
.old:   ld a,7                  ; vraie machine : estimation
.add:   ld e,a
        ld d,0
        ld hl,(ELAPSED)
        add hl,de
        ld (ELAPSED),hl
        ld de,(LIMIT)
        or a
        sbc hl,de
        jr c,.keys
        ld a,1
        ld (ABORT),a
.keys:  jp USERPOLL

; Fiche suivante, et retour.
DOWN:   ld de,64
        add ix,de
        ld hl,PLY
        inc (hl)
        ret
UP:     ld de,65472             ; garde HL, le score
        add ix,de
        ld a,(PLY)
        dec a
        ld (PLY),a
        ret

; Position deja vue depuis le dernier coup irreversible ? Z si oui.
REPEATED: ld a,(FIFTY)
        sub 4
        jr c,.no
        srl a
        inc a
        ld b,a                  ; nombre de positions du meme camp
        ld hl,(HPTR)            ; HPTR : apres la position en cours
        ld de,65516             ; -20 : quatre demi-coups avant
        add hl,de
.l:     ld a,h                  ; debut de la memoire ?
        cp HMEM/256
        jr c,.no
        push hl
        ld de,HASH
        ld a,(de)
        cp (hl)
        jr nz,.n
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.n
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.n
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.n
        pop hl
        ret
.n:     pop hl
        ld de,65528
        add hl,de
        djnz .l
.no:    or 1
        ret

PUSHH:  ld de,(HPTR)
        ld hl,HASH
        ldi
        ldi
        ldi
        ldi
        ld (HPTR),de
        ret
POPH:   ld hl,(HPTR)
        dec hl
        dec hl
        dec hl
        dec hl
        ld (HPTR),hl
        ret

; Recherche, FALPHA, FBETA, FDEPTH, FCHK, FPV, FNULL deja poses. HL score.
SEARCH: call POLL
        ld a,(ABORT)
        or a
        ret nz
        ld (ix+FBM),a
        ld (ix+FBM+1),a
        ld (ix+FTTM),a
        ld (ix+FTTM+1),a
        ld a,(PLY)
        or a
        jr z,.start
        cp MAXPLY-2
        jp nc,EVAL
        ld a,(ix+FLPTR+1)       ; plus de place pour une liste de coups
        cp LASTLST
        jp nc,EVAL
        ld a,(FIFTY)
        cp 100
        jr nc,.draw
        call REPEATED
        jr nz,.start
.draw:  ld hl,0
        ret
.start: ld a,(ix+FCHK)          ; un echec se regarde un coup plus loin
        or a
        jr z,.calm
        inc (ix+FDEPTH)
.calm:  ld a,(ix+FDEPTH)
        or a
        jp z,QSEARCH
        jp m,QSEARCH
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        ld (ix+FORIGA),l
        ld (ix+FORIGA+1),h

        call TTFIND
        jp nz,.unknown
        ld a,(hl)
        ld (ix+FTTM),a
        inc hl
        ld a,(hl)
        ld (ix+FTTM+1),a
        inc hl
        ld a,(PLY)
        or a
        jp z,.unknown
        ld a,(ix+FPV)
        or a
        jp nz,.unknown
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        and 3FH
        cp (ix+FDEPTH)
        jr c,.unknown
        ld c,(hl)               ; C borne, DE score
        ld hl,MATED
        or a
        sbc hl,de
        jp p,.notwin
        ld a,(PLY)
        ld l,a
        ld h,0
        ex de,hl
        or a
        sbc hl,de
        jr .known
.notwin: ld hl,MATED
        add hl,de
        bit 7,h
        jp z,.plain
        ld a,(PLY)
        ld l,a
        ld h,0
        add hl,de
        jr .known
.plain: ex de,hl
.known: bit 6,c                 ; au moins : coupe si >= beta
        jr z,.upper
        push hl
        ld e,(ix+FBETA)
        ld d,(ix+FBETA+1)
        or a
        sbc hl,de
        pop hl
        ret p
.upper: bit 7,c                 ; au plus : coupe si <= alpha
        jr z,.unknown
        push hl
        ld e,(ix+FALPHA)
        ld d,(ix+FALPHA+1)
        or a
        sbc hl,de
        pop hl
        ret m
        ret z
.unknown:
        ld a,(ix+FTTM+1)        ; rien de connu : un coup moins loin
        or (ix+FTTM)
        jr nz,.hint
        ld a,(ix+FDEPTH)
        cp 4
        jr c,.hint
        dec (ix+FDEPTH)
.hint:  ld a,(ix+FCHK)
        or a
        jp nz,.moves
        call EVAL
        ld (ix+FSEVAL),l
        ld (ix+FSEVAL+1),h
        ld a,(ix+FPV)
        or a
        jp nz,.moves
        ld e,(ix+FBETA)         ; DE = evaluation - beta
        ld d,(ix+FBETA+1)
        or a
        sbc hl,de
        ex de,hl
        jp m,.moves
        ld a,(ix+FDEPTH)        ; si large que l'adversaire ne rattrapera pas
        cp 5
        jr nc,.tnull
        ld hl,0
        ld bc,RFPM
.rfp:   add hl,bc
        dec a
        jr nz,.rfp
        ex de,hl
        or a
        sbc hl,de
        jp m,.tnull
        ld l,(ix+FSEVAL)
        ld h,(ix+FSEVAL+1)
        ret
.tnull: ld a,(ix+FNULL)         ; passer son tour suffit-il ?
        or a
        jp nz,.moves
        ld a,(ix+FDEPTH)
        cp 3
        jp c,.moves
        call PIECES
        jp z,.moves
        push ix
        pop de
        ld hl,STATE
        LDI16
        ld a,(EP)
        bit 7,a
        jr nz,.ne
        call EPKEY
        ld a,NOEP
        ld (EP),a
.ne:    xor a
        ld (FIFTY),a
        ld a,(SIDE)
        xor 30H
        ld (SIDE),a
        call SIDEKEY
        call PUSHH
        ld a,(ix+FDEPTH)
        sub 4
        ld b,a
        cp 4
        jr c,.nr
        dec b
.nr:    bit 7,b
        jr z,.nd
        ld b,0
.nd:    ld (ix+64+FDEPTH),b
        xor a
        ld (ix+64+FCHK),a
        ld (ix+64+FPV),a
        inc a
        ld (ix+64+FNULL),a
        call ZEROWB             ; fenetre -beta, -beta+1
        call DOWN
        call SEARCH
        call UP
        call NEGHL
        push hl
        push ix
        pop hl
        ld de,STATE
        LDI16
        call POPH
        pop hl
        ld a,(ABORT)
        or a
        ret nz
        ld e,(ix+FBETA)
        ld d,(ix+FBETA+1)
        push hl
        or a
        sbc hl,de
        pop hl
        jp m,.moves
        push hl                 ; pas de mat annonce sur un tour passe
        ld de,MATED
        or a
        sbc hl,de
        pop hl
        ret m
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        ret

.moves: ld hl,-INFIN
        ld (ix+FBEST),l
        ld (ix+FBEST+1),h
        ld l,(ix+FLPTR)
        ld h,(ix+FLPTR+1)
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        xor a
        ld (ix+FCOUNT),a
        ld (ix+FSTAGE),a
        dec a
        ld (ix+FCURS),a
        inc a
        ld (ix+64+FK1+1),a      ; les tueurs du niveau suivant changent
        ld (ix+64+FK1),a

.next:  ld a,(ix+FSTAGE)
        or a
        jr nz,.gen1
        inc (ix+FSTAGE)
        call TTPLAY             ; d'abord le coup de la table
        jr c,.gen1
        ld (ix+FCURS),255
        jr .try
.gen1:  ld a,(ix+FSTAGE)
        dec a
        jr nz,.pick
        inc (ix+FSTAGE)
        call GENCAP
.pick:  call PICK
        jr z,.more
        cp 128
        jr nc,.got
        ld b,a
        ld a,(ix+FSTAGE)
        cp 2
        ld a,b
        jr nz,.got
        ld l,(ix+FLPTR)         ; mauvaise prise : remise, d'abord les calmes
        ld h,(ix+FLPTR+1)
        dec hl
        dec hl
        dec hl
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
.more:  ld a,(ix+FSTAGE)
        cp 2
        jp nz,.over
        inc (ix+FSTAGE)
        ld l,(ix+FLEND)
        ld h,(ix+FLEND+1)
        ld (ix+FQSTART),l
        ld (ix+FQSTART+1),h
        ld (ix+FCURS),255
        call GENQUI
        call KILLERS
        jr .pick
.got:   ld hl,(MVT)             ; deja joue : celui de la table
        ld a,l
        cp (ix+FTTM)
        jr nz,.try
        ld a,h
        cp (ix+FTTM+1)
        jr z,.next

.try:   ld a,(MVT)              ; calme : ni prise ni promotion
        and 77H
        ld l,a
        ld h,BRD/256
        ld a,(hl)
        or a
        ld b,0
        jr nz,.kind
        ld a,(ix+FCURS)
        cp 128
        jr c,.quiet
        cp 255
        jr nz,.kind
.quiet: inc b
.kind:  ld (ix+FQUIET),b
        djnz .play              ; coups calmes sans espoir pres des feuilles
        ld a,(ix+FDEPTH)
        cp 4
        jr nc,.play
        ld a,(ix+FCHK)
        or (ix+FPV)
        jr nz,.play
        ld a,(ix+FCOUNT)
        or a
        jr z,.play
        ld a,(ix+FBEST+1)       ; pas tant qu'on se fait mater
        sub 0C0H
        cp 10
        jr c,.play
        ld e,(ix+FDEPTH)
        ld d,0
        ld hl,LMPN-1
        add hl,de
        ld a,(ix+FCOUNT)
        cp (hl)
        jp nc,.over             ; assez de coups essayes
        ld hl,FUTM-2            ; evaluation + marge <= alpha
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld e,(ix+FSEVAL)
        ld d,(ix+FSEVAL+1)
        add hl,de
        ld e,(ix+FALPHA)
        ld d,(ix+FALPHA+1)
        or a
        sbc hl,de
        jp p,.play
        call MAYCHK
        jp z,.next
.play:  call MAKE
        call ILLEGAL
        jr nc,.legal
        call UNMAKE
        jp .next
.legal: inc (ix+FCOUNT)
        call GIVES
        ld (ix+FGIVES),a
        ld a,(ix+FCOUNT)
        dec a
        jp z,.first
        ld a,(ix+FQUIET)
        or a
        jp z,.full
        ld a,(ix+FCHK)
        or (ix+FGIVES)
        jp nz,.full
        ld a,(ix+FDEPTH)        ; les coups tardifs, moins loin
        cp 3
        jp c,.full
        ld b,0
        ld a,(ix+FCOUNT)
        cp 4
        jr c,.red
        inc b
        cp 10
        jr c,.red
        ld a,(ix+FDEPTH)
        cp 5
        jr c,.red
        inc b
        ld a,(ix+FCOUNT)
        cp 24
        jr c,.red
        inc b
.red:   ld a,(ix+FCURS)         ; un coup qui a bien servi est moins reduit
        cp 64
        jr c,.pvr
        ld a,b
        or a
        jr z,.pvr
        dec b
.pvr:   ld a,(ix+FPV)
        or a
        jr z,.redok
        ld a,b
        or a
        jr z,.redok
        dec b
.redok: ld a,b
        or a
        jr z,.full
        ld (ix+FRED),a
        ld a,(ix+FDEPTH)
        dec a
        sub b
        jr z,.r1
        jr nc,.r2
.r1:    ld a,1
.r2:    ld (ix+64+FDEPTH),a
        call CHILD0
        jp c,.stop
        call ABOVEA
        jr nc,.worse
.full:  ld a,(ix+FDEPTH)        ; fenetre nulle, profondeur entiere
        dec a
        ld (ix+64+FDEPTH),a
        call CHILD0
        jp c,.stop
        ld a,(ix+FPV)
        or a
        jr z,.scored
        call ABOVEA
        jr nc,.scored
        ld a,1                  ; meilleur que prevu : vraie fenetre
        jr .open
.first: ld a,(ix+FPV)
.open:  ld (ix+64+FPV),a
        ld a,(ix+FDEPTH)
        dec a
        ld (ix+64+FDEPTH),a
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        call NEGHL
        ld (ix+64+FBETA),l
        ld (ix+64+FBETA+1),h
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        call NEGHL
        ld (ix+64+FALPHA),l
        ld (ix+64+FALPHA+1),h
        call CHILD
        jp c,.stop
.scored:
.worse: push hl
        call UNMAKE
        pop hl
        ld e,(ix+FBEST)
        ld d,(ix+FBEST+1)
        ex de,hl
        or a
        sbc hl,de
        jp p,.next              ; pas mieux
        ld (ix+FBEST),e
        ld (ix+FBEST+1),d
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        or a
        sbc hl,de
        jp p,.next
        ld a,(ix+FMT)           ; nouveau meilleur coup
        ld (ix+FBM),a
        ld a,(ix+FMF)
        ld (ix+FBM+1),a
        ld a,(PLY)
        or a
        call z,ROOTBEST
        ld e,(ix+FBEST)
        ld d,(ix+FBEST+1)
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        or a
        sbc hl,de
        jr z,.cut
        jp m,.cut
        ld (ix+FALPHA),e
        ld (ix+FALPHA+1),d
        jp .next
.cut:   ld a,(ix+FQUIET)
        or a
        call nz,GOODQ
        ld a,1
        jr .store
.stop:  call UNMAKE
        ld hl,0
        ret

.over:  ld a,(ix+FCOUNT)
        or a
        jr nz,.some
        ld hl,0                 ; mat ou pat
        ld a,(ix+FCHK)
        or a
        ret z
        ld a,(PLY)
        ld l,a
        ld h,0
        ld de,-MATE
        add hl,de
        ret
.some:  ld l,(ix+FBM)
        ld a,(ix+FBM+1)
        or l
        ld a,2
        jr z,.store
        ld a,3
.store: ld l,(ix+FBEST)
        ld h,(ix+FBEST+1)
        push hl
        call TTSTORE
        pop hl
        ret

; Fille en fenetre nulle autour d'alpha, profondeur deja posee.
CHILD0: xor a
        ld (ix+64+FPV),a
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        call NEGHL
        ld (ix+64+FBETA),l
        ld (ix+64+FBETA+1),h
        dec hl
        ld (ix+64+FALPHA),l
        ld (ix+64+FALPHA+1),h
; HL = score de la position fille, vu d'ici. Retenue si on arrete tout.
CHILD:  ld a,(ix+FGIVES)
        ld (ix+64+FCHK),a
        xor a
        ld (ix+64+FNULL),a
        ld a,(ix+FLEND)
        ld (ix+64+FLPTR),a
        ld a,(ix+FLEND+1)
        ld (ix+64+FLPTR+1),a
        call PUSHH
        call DOWN
        call SEARCH
        call UP
        call NEGHL
        push hl
        call POPH
        pop hl
        ld a,(ABORT)
        rra
        ret

; Retenue si HL > alpha. Garde HL.
ABOVEA: push hl
        ex de,hl
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        or a
        sbc hl,de
        pop hl
        jp m,.yes
        or a
        ret
.yes:   scf
        ret

ZEROWB: ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        call NEGHL
        ld (ix+64+FALPHA),l
        ld (ix+64+FALPHA+1),h
        inc hl
        ld (ix+64+FBETA),l
        ld (ix+64+FBETA+1),h
        ld a,(ix+FLPTR)
        ld (ix+64+FLPTR),a
        ld a,(ix+FLPTR+1)
        ld (ix+64+FLPTR+1),a
        ret

NEGHL:  xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ret

; NZ si le camp au trait a autre chose que des pions et son roi.
PIECES: ld a,(SIDE)
        ld l,a
        rrca
        rrca
        rrca
        rrca
        ld e,a
        ld d,PLIST/256
        ld a,(de)
        sub l
        dec a
        ret z
        ld b,a
        ld h,d
        inc l
        ld d,BRD/256
.l:     ld e,(hl)
        ld a,(de)
        and 7
        dec a
        ret nz
        inc l
        djnz .l
        ret

; Coup de la table dans MVT, MVF. Retenue s'il n'est pas jouable.
TTPLAY: ld l,(ix+FTTM)
        ld h,(ix+FTTM+1)
        ld a,l
        or h
        jr z,.no
        ld (MVT),hl
        ld d,BRD/256
        ld e,h
        ld a,e
        and 88H
        jr nz,.forget
        ld a,(SIDE)
        ld c,a
        ld a,(de)
        ld b,a
        and c
        jr z,.forget
        ld a,l
        and 77H
        ld e,a
        ld a,(de)
        ld d,a
        and c
        jr nz,.forget
        ld a,d
        and 7
        cp 6
        jr z,.forget
        ld a,b                  ; roque : attendre qu'il soit genere
        and 7
        cp 6
        jr nz,.ok
        ld a,e
        sub h
        cp 2
        jr z,.forget
        cp 254
        jr z,.forget
.ok:    or a
        ret
.forget: xor a
        ld (ix+FTTM),a
        ld (ix+FTTM+1),a
.no:    scf
        ret

; Les deux coups tueurs passent devant les autres calmes.
KILLERS: ld a,(ix+FK1)
        or (ix+FK1+1)
        ret z
        ld l,(ix+FQSTART)
        ld h,(ix+FQSTART+1)
        ld e,(ix+FLEND)
        ld d,(ix+FLEND+1)
.l:     ld a,l
        cp e
        jr nz,.go
        ld a,h
        cp d
        ret z
.go:    ld a,(hl)
        cp (ix+FK1)
        jr z,.one
        cp (ix+FK2)
        jr z,.two
.n:     inc hl
        inc hl
        inc hl
        jr .l
.one:   inc hl
        inc hl
        ld a,(hl)
        cp (ix+FK1+1)
        ld b,127
        jr z,.mark
        dec hl
        dec hl
        ld a,(hl)
        cp (ix+FK2)
        jr nz,.n
.two:   inc hl
        inc hl
        ld a,(hl)
        cp (ix+FK2+1)
        ld b,126
        jr z,.mark
        inc hl
        jr .l
.mark:  dec hl
        ld (hl),b
        inc hl
        inc hl
        jr .l

; Un coup calme a coupe : tueur, et historique.
GOODQ:  ld a,(ix+FBM)
        ld h,(ix+FBM+1)
        cp (ix+FK1)
        jr nz,.new
        ld a,h
        cp (ix+FK1+1)
        jr z,.hist
.new:   ld a,(ix+FK1)
        ld (ix+FK2),a
        ld a,(ix+FK1+1)
        ld (ix+FK2+1),a
        ld a,(ix+FBM)
        ld (ix+FK1),a
        ld (ix+FK1+1),h
.hist:  ld l,(ix+FMP)
        ld b,l
        ld h,PTAB/256
        ld a,(ix+FBM)
        and 77H
        xor (hl)
        ld e,a
        set 6,l
        set 7,l
        ld a,(hl)
        sub PSTM/256
        bit 5,b
        jr z,.w
        add a,2
.w:     add a,HIST/256
        ld d,a
        ld a,(ix+FDEPTH)
        cp 9
        jr c,.d
        ld a,8
.d:     ld b,a
        xor a
.sq:    add a,(ix+FDEPTH)
        djnz .sq
        ld c,a
        ld a,(de)
        add a,c
        jr c,.age
        cp 120
        jr nc,.age
        ld (de),a
        ret
.age:   ld a,119
        ld (de),a
AGING:  ld hl,HIST              ; tout l'historique est divise par deux
        ld bc,4
.h:     srl (hl)
        inc hl
        djnz .h
        dec c
        jr nz,.h
        ret

; Prises seules, jusqu'au calme.
QSEARCH: ld a,1                  ; les prises ne sont pas dans la table
        ld (NOHASH),a
        call EVAL
        call QEVAL
        xor a
        ld (NOHASH),a
        ret
QUIES:  call EVALQ
QEVAL:
        ld a,(PLY)
        cp MAXPLY-2
        ret nc
        ld a,(ix+FLPTR+1)
        cp LASTLST
        ret nc
        ld (ix+FBEST),l
        ld (ix+FBEST+1),h
        ld (ix+FSEVAL),l
        ld (ix+FSEVAL+1),h
        ex de,hl
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        or a
        sbc hl,de
        ex de,hl
        ret z
        ret m
        ex de,hl
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        or a
        sbc hl,de
        jp p,.gen
        ld (ix+FALPHA),e
        ld (ix+FALPHA+1),d
.gen:   ld l,(ix+FLPTR)
        ld h,(ix+FLPTR+1)
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        ld (ix+FCURS),255
        call GENCAP
.next:  call PICK
        jp z,.done
        cp 128
        jp c,.done
        ld b,a                  ; le roi est en prise : le coup d'avant etait
        ld a,(MVT)              ; illegal, il ne vaut rien
        and 77H
        ld l,a
        ld h,BRD/256
        ld a,(hl)
        and 7
        cp 6
        jr nz,.legal
        ld hl,INFIN
        ret
.legal: ld a,b
        sub 128                 ; gain possible insuffisant ? les suivants aussi
        rrca
        rrca
        rrca
        and 1EH
        ld e,a
        ld d,0
        ld hl,GAINS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld e,(ix+FSEVAL)
        ld d,(ix+FSEVAL+1)
        add hl,de
        ld e,(ix+FALPHA)
        ld d,(ix+FALPHA+1)
        or a
        sbc hl,de
        jp m,.done
        call MAKE
        call ILLEGAL
        jr c,.bad
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        call NEGHL
        ld (ix+64+FBETA),l
        ld (ix+64+FBETA+1),h
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        call NEGHL
        ld (ix+64+FALPHA),l
        ld (ix+64+FALPHA+1),h
        ld a,(ix+FLEND)
        ld (ix+64+FLPTR),a
        ld a,(ix+FLEND+1)
        ld (ix+64+FLPTR+1),a
        xor a
        ld (ix+64+FCHK),a
        call DOWN
        call POLL
        call QUIES
        call UP
        call NEGHL
        push hl
        call UNMAKE
        pop hl
        ld a,(ABORT)
        or a
        ret nz
        ld e,(ix+FBEST)
        ld d,(ix+FBEST+1)
        ex de,hl
        or a
        sbc hl,de
        jp p,.next
        ld (ix+FBEST),e
        ld (ix+FBEST+1),d
        ld l,(ix+FBETA)
        ld h,(ix+FBETA+1)
        or a
        sbc hl,de
        jr z,.done
        jp m,.done
        ld l,(ix+FALPHA)
        ld h,(ix+FALPHA+1)
        or a
        sbc hl,de
        jp p,.next
        ld (ix+FALPHA),e
        ld (ix+FALPHA+1),d
        jp .next
.bad:   call UNMAKE
        jp .next
.done:  ld l,(ix+FBEST)
        ld h,(ix+FBEST+1)
        ret

ROOTBEST: ld a,(ix+FBM)
        ld (RMOVE),a
        ld a,(ix+FBM+1)
        ld (RMOVE+1),a
        ld l,(ix+FBEST)
        ld h,(ix+FBEST+1)
        ld (RSCORE),hl
        jp SHOWBM

; ---- Trouver un coup -------------------------------------------------
; LIMIT en dixiemes de seconde, MAXD profondeur maximale. Rend RMOVE (arrivee,
; depart ; 0 et 0 sans coup), RSCORE et RDEPTH.
THINK:  xor a
        ld (ABORT),a
        ld (PLY),a
        ld (RDEPTH),a
        ld h,a
        ld l,a
        ld (NODES),hl
        ld (NODES+2),hl
        ld (ELAPSED),hl
        ld (RMOVE),hl
        in a,(CLKPORT)
        ld (LASTCLK),a
        ld hl,FRAMES            ; tueurs oublies, historique attenue
        ld de,FRAMES+1
        ld bc,MAXPLY*64-1
        ld (hl),0
        ldir
        call AGING
        ld ix,FRAMES
        ld hl,LISTS
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
        ld a,(SIDE)
        call CHECKED
        ld a,0
        rla
        ld (RCHK),a
        call ONLYONE            ; retenue s'il n'y a rien a choisir
        ret c
        ld a,1
        ld (IDEPTH),a
        ld hl,0
        ld (RSCORE),hl
.deep:  ld hl,(RSCORE)
        ld (PREVS),hl
        ld a,(IDEPTH)           ; fenetre etroite autour du score precedent
        cp 5
        jr c,.wide
        ld de,-30
        add hl,de
        ld (WALPHA),hl
        ld de,60
        add hl,de
        ld (WBETA),hl
        jr .run
.wide:  ld hl,-INFIN
        ld (WALPHA),hl
        ld hl,INFIN
        ld (WBETA),hl
.run:   ld hl,LISTS
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
        ld hl,(WALPHA)
        ld (ix+FALPHA),l
        ld (ix+FALPHA+1),h
        ld hl,(WBETA)
        ld (ix+FBETA),l
        ld (ix+FBETA+1),h
        ld a,(IDEPTH)
        ld (ix+FDEPTH),a
        ld a,(RCHK)
        ld (ix+FCHK),a
        ld a,1
        ld (ix+FPV),a
        ld (ix+FNULL),a
        call SEARCH
        ld a,(ABORT)
        or a
        jr nz,.end
        ld de,(WALPHA)          ; hors de la fenetre : on recommence
        push hl
        or a
        sbc hl,de
        pop hl
        jr z,.fail
        jp m,.fail
        ld de,(WBETA)
        push hl
        or a
        sbc hl,de
        pop hl
        jp p,.fail
        ld (RSCORE),hl
        ld a,(IDEPTH)
        ld (RDEPTH),a
        ld de,MATED             ; mat trouve : inutile d'aller plus loin
        push hl
        or a
        sbc hl,de
        pop hl
        jp p,.end
        ld de,MATED
        add hl,de
        bit 7,h
        jp nz,.end
        ld a,(IDEPTH)
        inc a
        ld (IDEPTH),a
        ld b,a
        ld a,(MAXD)
        cp b
        jr c,.end
        ld hl,(ELAPSED)         ; plus de 55 % du temps : pas le temps de finir
        ld de,(LIMIT)
        add hl,hl
        or a
        sbc hl,de
        jp c,.deep
.end:   ret
.fail:  jp .wide

; Retenue s'il y a zero ou un coup legal ; le seul est mis dans RMOVE.
ONLYONE: ld l,(ix+FLPTR)
        ld h,(ix+FLPTR+1)
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        ld a,(RCHK)
        ld (ix+FCHK),a
        ld (ix+FCURS),255
        call GENCAP
        call GENQUI
        xor a
        ld (ix+FCOUNT),a
.l:     call PICK
        jr z,.end
        call MAKE
        call ILLEGAL
        push af
        call UNMAKE
        pop af
        jr c,.l
        ld hl,(MVT)
        ld (RMOVE),hl
        inc (ix+FCOUNT)
        jr .l
.end:   ld hl,LISTS
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
        ld a,(ix+FCOUNT)
        cp 2
        ret

; ---- Donnees ---------------------------------------------------------
; Pages : decalage du type, page de hachage, attaque du blanc, du noir.
TYPES:  DB 0,ZOB/256,1,2
        DB 8,ZOB/256,4,4
        DB 80H,ZOB/256,8,8
        DB 88H,ZOB/256,10H,10H
        DB 0,ZOB/256+4,18H,18H
        DB 8,ZOB/256+4,20H,20H
; Pas, masque, longueur : pions, cavalier, fou, tour, roi.
GEOM:   DB 15,1,1,17,1,1,241,2,1,239,2,1
        DB 14,4,1,18,4,1,31,4,1,33,4,1
        DB 242,4,1,238,4,1,225,4,1,223,4,1
        DB 15,8,7,17,8,7,241,8,7,239,8,7
        DB 1,10H,7,255,10H,7,16,10H,7,240,10H,7
        DB 1,20H,1,255,20H,1,16,20H,1,240,20H,1
        DB 15,20H,1,17,20H,1,241,20H,1,239,20H,1,0
NSTEPS: DB 14,18,31,33,242,238,225,223,0
KSTEPS: DB 1,255,16,240,15,17,241,239,0
PROMOS: DB 5,2,4,3
        ORG ($+15)&65520
CAPLOW: DB 0,2,2,4,5,0          ; par preneur : prises a verifier sous ce type
PHASES: DB 0,0,1,1,2,4,0
PH16:   DB 0,1,1,2,3,3,4,5,5,6,7,7,8,9,9,10,11,11,12,13,13,14,15,15,16
; Gain espere d'une prise, marge comprise, par victime.
GAINS:  DW 280,280,520,540,720,1200,1200,1200
LMPN:   DB 6,11,19
FUTM:   DW 110,210,320
RFPM    EQU 85
LAZYM   EQU 170                 ; au-dela, les criteres fins ne changent rien
        INCLUDE valeurs.asm
