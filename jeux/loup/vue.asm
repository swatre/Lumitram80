; A PAS DE LOUP : la vue en 3D.
;
; Un rayon part pour chacune des 64 colonnes. Il saute d'un bord de case au
; suivant jusqu'a une haie : HL dit quel bord vient d'abord, celui en X
; (negatif) ou celui en Y. Franchir un bord ajoute DE ou BC a HL ; IX suit la
; carte. La distance se calcule ensuite par une somme de logarithmes, sans
; multiplication ni division : 32 pas par octave, 160 pour une case.

SINP    EQU SINT//256
SECP    EQU SECT//256
LOGP    EQU LOGT//256
TOPP    EQU TOPT//256       ; BOTT suit
SHBP    EQU SHBT//256
XOFP    EQU XOFT//256
KTP     EQU KTOP//256
KBP     EQU KBOT//256
PATP    EQU PATS//256
VARP    EQU VARS//256
SQP     EQU SQUARE//256

; Fin de la page de KTOP. On y entre par l'octet bas de l'adresse.
        ORG KTOP+0C0H
SKY:
        REPT 15
        ld (hl),a
        add hl,de
        ENDR
        jp (ix)
WALL:
        REPT 7
        ld (hl),b
        add hl,de
        ld (hl),c
        add hl,de
        ENDR
        ld (hl),b
        add hl,de
        jp WALLED

; HL = D x E, par la difference des carres. Change A, B, C.
MULB:   ld a,d
        add a,e
        ld l,a
        ld a,SQP
        adc a,0
        ld h,a
        ld c,(hl)
        inc h
        inc h
        ld b,(hl)
        ld a,d
        sub e
        jr nc,.p
        neg
.p:     ld l,a
        ld h,SQP
        ld a,c
        sub (hl)
        ld c,a
        ld h,SQP+2
        ld a,b
        sbc a,(hl)
        ld h,a
        ld l,c
        ret

; Le sinus et le cosinus du regard.
TRIG:   ld hl,(HEAD)
        ld a,h
        and 3
        ld c,a
        ld a,l
        bit 0,c
        jr z,.even
        cpl
.even:  ld l,a
        ld h,SINP
        ld b,(hl)
        cpl
        ld l,a
        ld a,(hl)
        ld (COSH),a
        ld a,b
        ld (SINH),a
        ld a,c                  ; cosinus negatif dans les quarts 1 et 2
        inc a
        rra
        and 1
        ld (COSG),a
        ld a,c                  ; sinus negatif dans les quarts 2 et 3
        rra
        and 1
        ld (SING),a
        ret

; Un rayon sur quatre est lance. Si deux voisins touchent la meme face, les
; colonnes entre eux s'en deduisent : une haie a moins de huit cases couvre plus
; de quatre colonnes, rien ne peut donc se cacher entre les deux.
VIEW:   call TOCK
        ld a,(PX)               ; chemin jusqu'au premier bord, par quart
        ld (QF+3),a
        ld (QF+5),a
        cpl
        ld (QF+1),a
        ld (QF+7),a
        ld a,(PY)
        ld (QF+4),a
        ld (QF+6),a
        cpl
        ld (QF+0),a
        ld (QF+2),a
        ld hl,QF
        ld de,QF+8
        ld b,8
.eigth: ld a,(hl)
        rrca
        rrca
        rrca
        and 31
        ld (de),a
        inc hl
        inc de
        djnz .eigth
        ld a,(PX+1)
        ld e,a
        ld a,(PY+1)
        call CELL
        ld (MPTR),hl
        ld hl,BUF
        ld (CPTR),hl
        ld a,SECP
        ld (QP+1),a
        ld iy,COLT
        call CAST
        ld hl,PREV
        call KEEP
        call SHADE
        ld de,8                 ; la premiere fois, deux colonnes entre eux
.group: ld (SPAN),de
        add iy,de
        call CAST
        ld hl,NEXT
        call KEEP
        ld hl,0
        ld bc,(SPAN)
        or a
        sbc hl,bc
        ex de,hl
        add iy,de
        ld hl,PREV
        ld de,NEXT
        call ALIKE
        ld a,(SPAN)
        ld bc,(NEXT+1)
        jr nz,.differ
        cp 8
        ld a,(PREV)
        jr z,.two
        ld hl,NEXT
        add a,(hl)
        rra
        push af
        ld hl,PREV
        add a,(hl)
        rra
        call SHADE
        pop af
        push af
        ld bc,(NEXT+1)
        call SHADE
        pop af
        jr .three
.two:   call SHADE              ; deux colonnes : celles des bords
        ld a,(NEXT)
.three: ld hl,NEXT
        add a,(hl)
        rra
        ld bc,(NEXT+1)
        call SHADE
        jr .last
.differ: cp 8                   ; un rayon au milieu, puis on recommence
        jr z,.each
        ld de,4
        add iy,de
        call CAST
        ld hl,MID
        call KEEP
        ld de,-4
        add iy,de
        ld hl,PREV
        ld de,MID
        call BETWEEN
        call SHADE
        ld a,(MID)
        ld bc,(MID+1)
        call SHADE
        ld hl,MID
        ld de,NEXT
        call BETWEEN
        call SHADE
        jr .last
.each:  call CAST
        call SHADE
        call CAST
        call SHADE
.last:  ld hl,NEXT
        ld de,PREV
        ld bc,5
        ldir
        ld a,(NEXT)
        ld bc,(NEXT+1)
        call SHADE
        ld de,12
        ld a,(CPTR)
        cp 64
        jp nz,.group
        ret

; Garde un rayon en HL : distance, case, assombrissement, adresse.
KEEP:   ld (hl),a
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld de,(HITP)
        ld (hl),e
        inc hl
        ld (hl),d
; Un passage de son, la ou la vitesse importe peu. Change A.
TOCK:
        TICK
        ret
; Z si les rayons HL et DE touchent la meme face, ou le noir tous les deux.
ALIKE:  ld a,(de)
        and (hl)
        inc a
        ret z
        ld a,(de)
        inc a
        jr z,.no
        ld a,(hl)
        inc a
        jr z,.no
        push hl
        ld b,4
.l:     inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,.out
        djnz .l
.out:   pop hl
        ret
.no:    or 1
        ret
; La colonne entre les rayons HL et DE : deduite, ou lancee.
BETWEEN: push de
        call ALIKE
        pop de
        jp nz,CAST
        ld a,(de)
        add a,(hl)
        rra
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        ret

; Lance le rayon de la colonne IY. Rend sa distance A, 255 au-dela de huit
; cases, son assombrissement B, sa case C, et HITP, son adresse.
CAST:   ld (SPS),sp
        TICK
        ld l,(iy+0)
        ld h,(iy+1)
        ld de,(HEAD)
        add hl,de
        ld a,h
        and 3
        add a,a
        ld c,a                  ; deux fois le quart
        ld a,l
        bit 1,c
        jr z,.even
        cpl
.even:  ld (QP),a
        ld l,a
        ld h,SINP
        ld b,(hl)               ; pente en Y
        cpl
        ld l,a
        ld e,(hl)               ; pente en X
        ld a,c
        ld (QUAD),a
        ld a,b
        ld (DYV),a
        ld a,e
        ld (DXV),a
        ld l,c
        ld h,VARP
        ld d,(hl)
        inc l
        ld c,(hl)
        push bc
        call MULB
        pop de
        push hl
        TICK
        call MULB
        pop de
        or a
        sbc hl,de
        rr h
        rr l
        ld a,(DYV)
        ld d,a
        ld e,0
        srl d
        rr e
        ld a,(DXV)
        ld b,a
        ld c,0
        srl b
        rr c
        xor a
        sub c
        ld c,a
        sbc a,a
        sub b
        ld b,a
        ld ix,(MPTR)
        TICK
        ld a,(QUAD)
        cp 4
        jp z,.q2
        jp nc,.q3
        ld sp,32
        or a
        jp nz,.q1

.q0:    ld a,h
        or a
        jp m,.x0
.y0:    add hl,bc
        add ix,sp
        ld a,(ix+0)
        or a
        jp m,HITY
        ld a,h
        or a
        jp p,.y0
.x0:    add hl,de
        inc ix
        ld a,(ix+0)
        or a
        jp m,HITX
        ld a,h
        or a
        jp m,.x0
        jp .y0

.q1:    ld a,h
        or a
        jp m,.x1
.y1:    add hl,bc
        add ix,sp
        ld a,(ix+0)
        or a
        jp m,HITY
        ld a,h
        or a
        jp p,.y1
.x1:    add hl,de
        dec ix
        ld a,(ix+0)
        or a
        jp m,HITX
        ld a,h
        or a
        jp m,.x1
        jp .y1

.q2:    ld sp,-32
        ld a,h
        or a
        jp m,.x1
        jp .y1
.q3:    ld sp,-32
        jp .q0

; Une haie, atteinte par un bord en X. A : la case.
HITX:   ld sp,(SPS)
        ld c,a
        TICK
        ld (HITP),ix
        ld hl,(HITP)
        ld a,l                  ; une case sur deux est plus sombre
        rlca
        rlca
        rlca
        xor l
        rra
        sbc a,a
        and 6
        ld b,a
        ld a,l
        and 31
        ld e,a
        ld a,(PX+1)
        sub e
        jr nc,.p
        neg
.p:     dec a
        cp 8
        jr nc,FOG
        rrca
        rrca
        rrca
        ld d,a
        ld a,(QUAD)
        add a,9
        ld l,a
        ld h,VARP
        ld a,(hl)
        add a,d
        jr nz,.some
        inc a
.some:  ld l,a
        ld h,LOGP
        ld a,(hl)
        ld hl,(QP)
        add a,(hl)
        jr c,FOG
        sub (iy+2)
        ret nc
        xor a
        ret

HITY:   ld sp,(SPS)
        ld c,a
        TICK
        ld (HITP),ix
        ld hl,(HITP)
        ld a,l
        rlca
        rlca
        rlca
        xor l
        rra
        sbc a,a
        and 6
        add a,7                 ; ces faces-la sont plus sombres
        ld b,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        and 31
        ld e,a
        ld a,(PY+1)
        sub e
        jr nc,.p
        neg
.p:     dec a
        cp 8
        jr nc,FOG
        rrca
        rrca
        rrca
        ld d,a
        ld a,(QUAD)
        add a,8
        ld l,a
        ld h,VARP
        ld a,(hl)
        add a,d
        jr nz,.some
        inc a
.some:  ld l,a
        ld h,LOGP
        ld d,(hl)
        ld hl,(QP)
        ld a,l
        cpl
        ld l,a
        ld a,d
        add a,(hl)
        jr c,FOG
        sub (iy+2)
        ret nc
        xor a
        ret

FOG:    ld a,255
        ret

; Dessine la colonne IY, puis passe a la suivante. A : indice de distance ;
; B : assombrissement ; C : la case.
SHADE:  ld (iy+3),a
        inc a
        jr nz,.seen
        ld bc,8080H
        jr DRAWCOL
.seen:  dec a
        ld l,a
        ld h,SHBP
        ld a,(hl)
        add a,b
        rra
        and 7CH
        bit 6,c                 ; le portail
        jr z,.hedge
        ld a,32
        bit 0,c
        jr z,.hedge
        ld a,36
.hedge: ld l,a
        ld a,(CPTR)
        add a,a
        and 2
        add a,l
        ld l,a
        ld h,PATP
        ld b,(hl)               ; rangees paires, impaires
        inc l
        ld c,(hl)

; La colonne : du ciel, une case de bord, la haie jusqu'en bas, puis le sol
; par-dessus.
DRAWCOL:
        TICK
        ld l,(iy+3)
        ld h,TOPP
        ld e,(hl)
        inc h
        ld a,(hl)
        ld (BOTV),a
        ld h,KTP
        ld l,e
        ld a,(hl)
        ld (.sj+1),a
        set 6,l
        ld a,(hl)
        ld (.wj+1),a
        ld a,l
        add a,64
        ld l,a
        ld a,b
        bit 2,e
        jr z,.p
        ld a,c
.p:     and (hl)
        or 80H
        ld (.tc+1),a
        ld hl,(CPTR)
        ld de,64
        ld a,80H
        ld ix,.tc
.sj:    jp SKY
.tc:    ld (hl),0
        add hl,de
.wj:    jp WALL
WALLED:
        TICK
        ld a,(BOTV)
        cp 60
        jr nc,.end
        ld l,a
        ld h,KBP
        ld e,(hl)
        set 6,l
        ld d,(hl)
        bit 2,l
        jr z,.q
        ld b,c
.q:     ld a,l
        add a,64
        ld l,a
        ld a,(hl)
        and b
        or 80H
        ld b,a
        ld a,l
        add a,64
        ld l,a
        ld a,(hl)
        ld (.fj+1),a
        ld hl,(CPTR)
        add hl,de
        ld (hl),b
        ld de,64
        add hl,de
        ld a,80H
        ld ix,.end
.fj:    jp SKY
.end:   ld de,4
        add iy,de
        ld hl,CPTR
        inc (hl)
        ld a,(hl)
        and 7
        ret nz
        jp CHECK

; Adresse HL dans la carte de la case X = E, Y = A. Ne change pas BC.
CELL:   ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,MAP//256
        add hl,de
        ret

; ======================================================================
; CE QUI SE POSE DANS LA VUE
; ======================================================================
; Du joueur vers le point TX, TY : profondeur DEP et ecart LAT, vers la droite.
; Retenue au-dela de huit cases.
AIM:    call TOCK
        ld hl,(TX)
        ld de,(PX)
        call .gap
        ret c
        ld (ARX),hl
        ld (SGX),a
        ld b,h
        ld hl,(TY)
        ld de,(PY)
        call .gap
        ret c
        ld (SGY),a
        ld a,b
        or h
        ld c,32                 ; tout pres, deux fois plus de precision
        cp 4
        jr c,.near
        ld c,0
        srl h
        rr l
.near:  srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (RY8),a
        ld hl,(ARX)
        ld a,c
        ld (SCL),a
        or a
        jr nz,.nearx
        srl h
        rr l
.nearx: srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (RX8),a
        ld d,a
        TICK
        ld a,(COSH)
        ld e,a
        ld a,(COSG)
        ld hl,SGX
        xor (hl)
        call .term
        push hl
        ld a,(RY8)
        ld d,a
        ld a,(SINH)
        ld e,a
        ld a,(SING)
        ld hl,SGY
        xor (hl)
        call .term
        pop de
        add hl,de
        ld (DEP),hl
        TICK
        ld a,(RY8)
        ld d,a
        ld a,(COSH)
        ld e,a
        ld a,(COSG)
        ld hl,SGY
        xor (hl)
        call .term
        push hl
        ld a,(RX8)
        ld d,a
        ld a,(SINH)
        ld e,a
        ld a,(SING)
        ld hl,SGX
        xor (hl)
        xor 1
        call .term
        pop de
        add hl,de
        ld (LAT),hl
        TICK
        or a
        ret
; HL - DE : valeur absolue HL, signe A. Retenue si 8 cases ou plus.
.gap:   or a
        sbc hl,de
        ld a,0
        jp p,.pos
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld a,1
.pos:   ld d,a
        ld a,7
        cp h
        ld a,d
        ret
; HL = D x E / 4, change de signe si A = 1.
.term:  push af
        call MULB
        srl h
        rr l
        srl h
        rr l
        pop af
        or a
        ret z
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ret

; Le point TX, TY, dessin de nature A : le range s'il est devant.
SEEN:   ld (KIND),a
        call AIM
        ret c
        ld hl,(DEP)
        bit 7,h
        ret nz
        ld a,h
        cp 40H
        ret nc
        add hl,hl
        add hl,hl
        ld a,h
        cp 13                   ; sur nous
        ret c
        ld l,a
        ld h,LOGP
        ld c,(hl)               ; C : son logarithme
        ld hl,SCL
        ld a,c
        sub (hl)
        jr nc,.z
        xor a
.z:     ld (ZOBJ),a
        ld hl,(LAT)
        xor a
        bit 7,h
        jr z,.pos
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld a,1
.pos:   ld (SGX),a
        ld a,h
        cp 40H
        ret nc
        add hl,hl
        add hl,hl
        ld a,h
        or a
        jr z,.mid
        ld l,a
        ld h,LOGP
        ld a,(hl)
        sub c
        jr nc,.wide
        cp 128
        jr nc,.in
        xor a
        jr .mid
.wide:  cp 41
        ret nc
.in:    add a,128
        ld l,a
        ld h,XOFP
        ld a,(hl)
.mid:   ld b,a
        ld a,(SGX)
        or a
        ld a,128                ; colonne + 96
        jr z,.right
        sub b
        jr .set
.right: add a,b
.set:   ld b,a
        ld hl,(VEND)
        ld a,(ZOBJ)
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        ld a,(KIND)
        ld (hl),a
        inc hl
        ld (VEND),hl
        ld hl,VCOUNT
        inc (hl)
        ret

; Dessine les objets ranges, du plus loin au plus proche.
SPRITES: ld a,(VCOUNT)
        or a
        ret z
        ld b,a
        ld hl,VLIST
        ld c,0                  ; la plus grande distance
        ld de,VLIST
.max:   ld a,(hl)
        cp c
        jr c,.no
        ld c,a
        ld e,l
        ld d,h
.no:    inc hl
        inc hl
        inc hl
        djnz .max
        ld a,c
        or a
        ret z
        ld (ZOBJ),a
        TICK
        ex de,hl
        ld (hl),0               ; pris
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        call SPRITE
        jr SPRITES

; Dessin de nature A (table), a la distance ZOBJ, centre en B - 96.
SPRITE: ld l,a
        ld h,0
        add hl,hl
        ld de,KINDS
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(ZOBJ)
        ld hl,CLASS
        ld c,0
.class: cp (hl)
        jr c,.found
        inc hl
        inc c
        jr .class
.found: ld a,c
        add a,a
        ld l,a
        ld h,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DE : le dessin
        ld a,(ZOBJ)
        ld l,a
        ld h,TOPP+1
        ld a,(hl)               ; ses pieds touchent le sol
        ld c,a
        srl a
        srl a
        bit 0,c
        jr nz,.foot
        bit 1,c
        jr nz,.foot
        dec a
.foot:  cp 15
        jr c,.row
        ld a,14
.row:   inc a
        ex de,hl
        ld c,(hl)               ; largeur
        inc hl
        ld d,(hl)               ; hauteur
        inc hl
        ld (SDATA),hl
        sub d
        ld e,a                  ; rangee du haut
        ld a,d
        ld (SHIGH),a
        ld a,c
        ld (SWIDE),a
        srl a
        ld d,a
        ld a,b
        sub d
        ld (SCOL),a             ; colonne + 96
        ld a,e
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,BUF-96
        add hl,de
        ld (STOP),hl
.col:
        TICK
        ld a,(SCOL)
        sub 96
        jr c,.skip
        cp 64
        jr nc,.skip
        add a,a                 ; cachee par une haie ?
        add a,a
        add a,3
        ld l,a
        ld h,COLT//256
        ld a,(ZOBJ)
        cp (hl)
        jr nc,.skip
        ld a,(SCOL)
        ld e,a
        ld d,0
        ld hl,(STOP)
        add hl,de
        ld de,(SDATA)
        ld a,(SHIGH)
        ld b,a
.cell:  ld a,(de)
        inc de
        and (hl)
        ld c,a
        ld a,(de)
        inc de
        or c
        ld (hl),a
        ld a,l
        add a,64
        ld l,a
        jr nc,.same
        inc h
.same:  bit 0,b
        jr z,.quiet
        TICK
.quiet: djnz .cell
.skip:  ld hl,(SDATA)
        ld a,(SHIGH)
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld (SDATA),hl
        ld hl,SCOL
        inc (hl)
        ld hl,SWIDE
        dec (hl)
        jp nz,.col
        ret

; Le ciel : la lune au nord, et des etoiles. Ils passent derriere les haies.
HEAVEN: ld hl,768
        call .bearing
        jr nc,.stars
        sub 3
        ld c,a                  ; colonne, peut deborder a gauche
        ld de,MOON
        ld hl,BUF+64
        ld b,3
.row:   push bc
        ld b,7
.dot:   ld a,c
        cp 64
        jr nc,.out
        push hl
        add a,l
        ld l,a
        ld a,(hl)
        cp 80H
        jr nz,.hid
        ld a,(de)
        ld (hl),a
.hid:   pop hl
.out:   inc c
        inc de
        djnz .dot
        call TOCK
        pop bc
        push bc
        ld bc,64
        add hl,bc
        pop bc
        TICK
        djnz .row
.stars: ld ix,STARS
        ld b,STARN
.star:  push bc
        TICK
        ld l,(ix+0)
        ld h,0
        add hl,hl
        add hl,hl
        call .bearing
        jr nc,.next
        cp 64
        jr nc,.next
        ld e,(ix+1)
        ld d,BUF//256
        ld h,0
        ld l,a
        add hl,de
        ld a,(hl)
        cp 80H
        jr nz,.next
        ld a,(ix+2)
        ld (hl),a
.next:  inc ix
        inc ix
        inc ix
        pop bc
        djnz .star
        ret
; Colonne A de la direction HL. Retenue si elle est dans la vue.
.bearing: ld de,(HEAD)
        or a
        sbc hl,de
        ld a,h
        and 3
        jr z,.right
        cp 3
        jr z,.left
        or a
        ret
.right: ld a,l
        cp 120
        ret nc
        call .tan
        add a,32
        cp 68
        ret
.left:  xor a
        sub l
        cp 120
        ret nc
        call .tan
        ld l,a
        ld a,32
        sub l
        scf
        ret
.tan:   ld hl,TANT
        call ADDA
        ld a,(hl)
        ret
