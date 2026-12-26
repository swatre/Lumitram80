; LA NUEE - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Des insectes geants fondent sur la recolte. Un canon a eau et quatre meules
; de foin la defendent. Fleches : deplacer. Espace : tirer. P : pause.
; BREAK : abandonner.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/nuee/nuee.asm NUEE
;
; PRINCIPES
; - L'ecran est compose dans BUF, puis copie d'un coup : rien ne clignote.
; - La machine n'a ni horloge ni circuit sonore. La macro TICK, semee partout
;   a intervalles a peu pres egaux, fait avancer une onde ET compte le temps :
;   une image dure TICKS passages, quel que soit le nombre d'insectes.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
BUF     EQU 7000H           ; image en preparation, 16 rangees de 64
HAYNEW  EQU 7400H           ; le foin intact, 2 rangees de 64
HAYB    EQU 7480H           ; le foin, abime pendant le jeu
STACK   EQU 7FF0H

TICKS   EQU 185             ; passages par image, soit 28 images par seconde
FS      EQU 5310            ; passages par seconde, mesure
SW      EQU 128             ; points par ligne
HAYTOP  EQU 36              ; premiere ligne du foin
GROUND  EQU 42              ; premiere ligne du canon
COLS    EQU 10
RANKS   EQU 4
SLOTS   EQU 40
PITCHX  EQU 10
PITCHY  EQU 6
INSW    EQU 5               ; largeurs des dessins en cellules
CANW    EQU 7
QUEENW  EQU 8
DEMO1   EQU 2400            ; attente avant la demonstration, en 1/20 s
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes
INSV    EQU 90              ; 6 decalages x 3 rangees x INSW

TICK MACRO
        exx
        add hl,de
        ld a,h
        and c
        out (0FFH),a
        dec b
        exx
ENDM

; Bruit : pas tire au hasard. Meme duree pour tous les sons sans bruit.
STIR MACRO
        ld a,(NOISE)
        or a
        call nz,STIRUP
ENDM

COPY16 MACRO
        REPT 16
        ldi
        ENDR
        TICK
ENDM

        ORG 5200H

START:  di
        ld sp,STACK
        exx
        ld hl,0
        ld de,0
        ld bc,0
        exx
        ld hl,VARS
        ld de,VARS+1
        ld bc,VAREND-VARS-1
        ld (hl),0
        ldir
        ld hl,1978
        ld (SEED),hl
        ld a,3
        ld (FLAP),a
        ld hl,DEMO1
        ld (WAITING),hl
        call TABLES
        call SHAPES
        call MAKEHAY
        call SHOWALL

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call QUIET
        ld hl,DEMO
        ld a,(hl)
        ld (hl),0
        or a
        jr z,.again
        ld hl,LAST              ; la demonstration rend le score du joueur
        ld de,SCORE
        call COPY3
        call SHOWALL
        call DRAWTITLE
        call UNTOUCHED
.again: ld hl,TUNE
        ld (TPTR),hl
.note:  call FLIP
        call DRAWTITLE
        ld hl,(TPTR)
        ld a,(hl)
        or a
        jr z,.wait
        inc a                   ; le dessin du titre compte aussi
        inc a
        ld c,a
        push bc
        call PLAY               ; une note, HL avance
        ld (TPTR),hl
        pop bc
        call WAITED
        jr .note
.wait:  ld b,30                 ; l'air est fini : battements d'ailes
.beat:  push bc
        call FLIP
        call DRAWTITLE
        ld b,10
.idle:  push bc
        ld a,60
        exx
        ld b,a
        exx
        call IDLE
        call RND
        ld c,0
        call WAITED
        pop bc
        djnz .idle
        ld c,4
        call WAITED
        pop bc
        djnz .beat
        jr .again

; Une touche ? Espace commence, une autre remet l'attente a zero. Sinon C
; vingtiemes de seconde ont passe ; au bout du compte, la demonstration.
WAITED: ld a,(KEYS)
        and 80H
        jr nz,NEWGAME
        ld a,(ANYKEY)
        or a
        jr z,.none
        ld hl,DEMO1
        ld (WAITING),hl
        ret
.none:  ld hl,(WAITING)
        ld e,c
        ld d,0
        or a
        sbc hl,de
        ld (WAITING),hl
        ret nc
        ld hl,DEMO2
        ld (WAITING),hl
        ld a,1
        ld (DEMO),a
        ld hl,DEMOLEN
        ld (DEMOT),hl
        ld hl,SCORE
        ld de,LAST
        call COPY3

NEWGAME: ld sp,STACK
        ld a,3
        ld (LIVES),a
        xor a
        ld (WAVE),a
        ld (EXTRA),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl
        ld a,r                  ; le moment choisi par le joueur est le hasard
        ld hl,(SEED)
        xor l
        or 1
        ld l,a
        ld (SEED),hl
        ld a,58
        ld (PX),a

NEWWAVE: ld sp,STACK
        ld a,(WAVE)
        inc a
        ld (WAVE),a
        call SETWAVE
        call GROW
        call SHOWALL
        call COMPOSE
        ld hl,BUF+11*64+27
        ld de,TNIGHT
        call PUTSW
        ld a,(WAVE)
        call PUT2
        call BLIT
        ld hl,JWAVE
        call PLAYALL

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call CANNON
        call SHOT
        TICK
        call SWARM
        TICK
        call VENOMS
        TICK
        call DIVER
        TICK
        call QUEEN
        TICK
        call TIMERS
        call COMPOSE
        call BLIT
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE
        call DEMOKEY

        ld a,(LOST)
        or a
        jp nz,GAMEOVER
        ld a,(DEAD)
        cp 1
        jr z,.reborn
        ld a,(COUNT)
        ld hl,EXT               ; attend la fin de l'eclaboussure
        or (hl)
        ld hl,DEAD
        or (hl)
        jr z,.cleared
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)
        rra
        call c,PAUSE
        jp MAIN
.quit:  call QUIET
        jp TITLE
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jp nz,MAIN
        jp TITLE
.cleared: call QUIET
        jp NEWWAVE
.reborn: xor a
        ld (DEAD),a
        ld hl,LIVES
        dec (hl)
        jp z,GAMEOVER
        ld a,58
        ld (PX),a
        call SHOWALL
        jp MAIN

; Pendant la demonstration, toute touche ramene au titre.
DEMOKEY: ld a,(DEMO)
        or a
        ret z
        ld a,(ANYKEY)
        or a
        ret z
        ld hl,DEMO1
        ld (WAITING),hl
        jp TITLE

PAUSE:  call QUIET
        ld hl,VIDEO+11*64+29
        ld de,TPAUSE
        call PUTSW
        call RELEASE
.wait:  ld a,(KEYP)
        rra
        jr nc,.wait
RELEASE: ld bc,3000             ; contacts stables
.l:     ld a,(KEYP)
        rra
        jr c,RELEASE
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

; Attend que tout soit relache, contacts stables.
UNTOUCHED: ld bc,3000
.l:     ld a,(ANYKEY)
        or a
        jr nz,UNTOUCHED
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

GAMEOVER: call QUIET
        call RECORD
        call SHOWALL
        call COMPOSE
        ld hl,BUF+5*64+18
        ld de,TBLANK
        call PUTSW
        ld hl,BUF+6*64+18
        ld de,TLOST
        call PUTSW
        ld hl,BUF+7*64+18
        ld de,TBLANK
        call PUTSW
        call BLIT
        ld hl,JOVER
        call PLAYALL
        ld b,60                 ; deux secondes de silence
.l:     push bc
        ld a,TICKS
        exx
        ld b,a
        exx
        call IDLE
        call DEMOKEY
        pop bc
        djnz .l
        jp TITLE

; ======================================================================
; CANON A EAU
; ======================================================================
CANNON: ld a,(DEAD)
        or a
        jr z,.alive
        dec a                   ; 1 : la suite est decidee par MAIN
        ret z
        ld (DEAD),a
        ret
.alive: ld a,(FRAME)            ; 1 ou 2 points par image
        and 1
        inc a
        ld b,a
        ld a,(DEMO)
        or a
        ld a,(KEYS)
        call nz,ROBOT
        ld c,a
        ld a,(PX)
        bit 5,c
        jr z,.right
        sub b
        jr nc,.right
        xor a
.right: bit 6,c
        jr z,.move
        add a,b
        cp SW-12
        jr c,.move
        ld a,SW-12
.move:  ld (PX),a
        ld a,c
        and 88H                 ; espace, ou fleche haut
        ret z
        ld a,(SY)
        or a
        ret nz                  ; un seul jet a la fois
        ld a,(PX)
        add a,5
        ld (SX),a
        ld a,GROUND-1
        ld (SY),a
        ld hl,XSHOT
        ld a,3
        jp SAY

; ======================================================================
; DEMONSTRATION : LA MACHINE JOUE
; ======================================================================
; Rend dans A les touches qu'un joueur tiendrait. Garde B.
ROBOT:  push bc
        exx                     ; le temps passe entre deux TICK
        ld a,b
        sub 17
        ld b,a
        exx
        call .think
        pop bc
        ret
.think: ld ix,VENOM             ; une goutte tombe sur le canon ?
        ld b,3
.drop:  ld a,(ix+0)
        cp 24
        jr c,.safe
        ld a,(ix+1)
        call NEAR
        jp c,DODGE
.safe:  inc ix
        inc ix
        djnz .drop
        TICK
        ld a,(DON)
        dec a
        jr nz,.queen
        ld a,(DX)
        add a,4
        ld e,a
        ld a,(DY)
        cp GROUND-16
        jp c,AIM                ; le plongeur est encore haut : le viser
        ld a,e
        call NEAR
        jp c,DODGE
.queen: ld a,(QON)
        or a
        jr z,.swarm
        ld a,(QX)               ; la reine avance d'un point par image
        add a,7+18
        ld e,a
        ld a,(QDIR)
        or a
        ld a,e
        jr z,.ahead
        sub 36
.ahead: ld e,a
        sub 6
        cp SW-14
        jp c,AIM

.swarm: ld a,(COUNT)            ; de combien la nuee avance avant l'impact
        ld b,28
        cp 2
        jr c,.lead
        ld b,14
        cp 4
        jr c,.lead
        ld b,7
        cp 10
        jr c,.lead
        ld b,3
.lead:  ld a,(DIR)
        or a
        ld a,b
        jr z,.first
        neg
.first: ld hl,FX
        add a,(hl)
        add a,4
        ld d,a                  ; D colonne visee du premier insecte
        ld ix,ALIVE
        ld b,255                ; B plus petit ecart, E sa colonne
        ld e,SW/2
        ld c,0
.cell:  ld a,(ix+0)
        dec a
        jr nz,.next
        ld a,(PX)
        add a,5
        sub d
        jr nc,.abs
        neg
.abs:   cp b
        jr nc,.next
        ld b,a
        ld e,d
.next:  inc ix
        ld a,d
        add a,PITCHX
        ld d,a
        inc c
        ld a,c
        and 3
        jr nz,.still
        TICK
.still: ld a,c
        cp 10
        jr z,.odd
        cp 30
        jr z,.odd
        cp 20
        jr z,.row
        cp SLOTS
        jr nz,.cell
        jr AIM
.odd:   ld a,d                  ; rang decale de 5 points
        sub COLS*PITCHX-5
        jr .rank
.row:   ld a,d
        sub COLS*PITCHX+5
.rank:  ld d,a
        jr .cell

; Va vers la colonne E et tire si rien ne gene.
AIM:    ld a,(PX)
        add a,5
        ld c,a
        sub e
        ld d,20H                ; gauche
        jr nc,.abs
        neg
        ld d,40H                ; droite
.abs:   cp 2
        jr nc,.move
        ld d,0
.move:  cp 4
        ld a,d
        ret nc
        push de
        call RND                ; du foin au-dessus ? rarement, au travers
        and 63
        jr z,.fire
        ld b,HAYTOP
.hay:   push bc
        call HAYADR
        and (hl)
        pop bc
        jr nz,.no
        inc b
        ld a,b
        cp HAYTOP+6
        jr nz,.hay
.fire:
        TICK
        pop de
        ld a,d
        or 80H
        ret
.no:    pop de
        ld a,d
        or a
        ret nz
        ld a,40H                ; sort de dessous la meule
        ret

; Colonne A : retenue si elle menace le canon. Rend A - PX + 3.
NEAR:   ld hl,PX
        sub (hl)
        add a,3
        cp 18
        ret

; S'ecarte de la menace, sauf contre un bord.
DODGE:  cp 9
        ld a,(PX)
        jr c,.right
        cp 4
        ld a,20H
        ret nc
        ld a,40H
        ret
.right: cp SW-16
        ld a,40H
        ret c
        ld a,20H
        ret

; Le jet monte de deux points, un par un pour ne rien traverser.
SHOT:   ld a,(SY)
        or a
        ret z
        call .one
        ld a,(SY)
        or a
        ret z
.one:   ld a,(SY)
        dec a
        ld (SY),a
        cp 3
        jr c,.end
        ld b,a
        ld a,(SX)
        ld c,a
        call HITHAY
        jr nz,.end
        call HITQUEEN
        jr c,.end
        call HITDIVER
        jr c,.end
        call HITSWARM
        ret nc
.end:   xor a
        ld (SY),a
        ret

; Les HITxxx recoivent B = ligne, C = colonne du point, et les gardent.

; Le foin arrete tout. Rend NZ s'il a ete touche.
HITHAY: ld a,b
        sub HAYTOP
        cp 6
        jr nc,.no
        push bc
        call HAYADR
        and (hl)
        pop bc
        ret z
        call DIG
        or 1
        ret
.no:    xor a
        ret

HITQUEEN: ld a,(QON)
        or a
        ret z
        ld a,b
        sub 3
        cp 5
        ret nc
        ld a,(QX)
        ld e,a
        ld a,c
        sub e
        cp 14
        ret nc
        xor a
        ld (QON),a
        ld a,e
        add a,3
        ld c,a
        ld b,3
        call SPLASH
        ld a,e
        srl a
        ld (MSGX),a
        ld a,30
        ld (MSGT),a
        call GROW               ; la recompense : le foin repousse
        ld bc,0200H
        call SCOREUP
        ld hl,XBONUS
        ld a,5
        call SAY
        scf
        ret

HITDIVER: ld a,(DON)
        or a
        ret z
        ld a,(DY)
        ld e,a
        ld a,b
        sub e
        cp 5
        ret nc
        ld a,(DX)
        ld d,a
        ld a,c
        sub d
        cp 8
        ret nc
        ld b,e
        ld c,d
        call SPLASH
        xor a
        ld (DON),a
        ld a,(DSLOT)
        call KILLSLOT
        ld bc,0050H
        call SCOREUP
        ld hl,XHIT
        ld a,4
        call SAY
        scf
        ret

HITSWARM: ld a,(FY)
        ld e,a
        ld a,b
        sub e
        jr c,.above             ; au-dessus de la nuee, vers la reine
        ld d,0                  ; D rang
.rank:  cp PITCHY
        jr c,.found
        sub PITCHY
        inc d
        jr .rank
.found: cp 5
        ret nc
        ld a,d
        cp RANKS
        ret nc
        and 1
        ld e,a
        add a,a
        add a,a
        add a,e                 ; un rang sur deux est decale de 5 points
        ld e,a
        ld a,(FX)
        add a,e
        ld e,a
        ld a,c
        sub e
        cp COLS*PITCHX
        jr nc,.miss
        ld e,0                  ; E colonne
.col:   cp PITCHX
        jr c,.slot
        sub PITCHX
        inc e
        jr .col
.slot:  cp 8
        ret nc
        ld a,d                  ; case = rang x 10 + colonne
        add a,a
        ld l,a
        add a,a
        add a,a
        add a,l
        add a,e
        ld e,a
        ld hl,ALIVE
        ld d,0
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.miss
        push de
        ld a,e
        call SLOTXY
        call SPLASH
        pop de
        ld a,e
        push de
        call KILLSLOT
        pop de
        ld a,e
        call SPECIES
        ld hl,POINTS
        ld e,a
        ld d,0
        add hl,de
        ld b,0
        ld c,(hl)
        call SCOREUP
        ld hl,XHIT
        ld a,4
        call SAY
        scf
        ret
.above:
.miss:  or a
        ret

; Efface l'insecte de la case A et remesure la nuee.
KILLSLOT: ld e,a
        ld d,0
        ld hl,ALIVE
        add hl,de
        ld (hl),0
        jp EXTENT

; Case A -> C, B : position de l'insecte.
SLOTXY: ld b,0
.r:     cp COLS
        jr c,.c
        sub COLS
        inc b
        jr .r
.c:     add a,a                 ; colonne x 10
        ld c,a
        add a,a
        add a,a
        add a,c
        ld c,a
        ld a,b
        and 1
        jr z,.even
        ld a,5
.even:  add a,c
        ld c,a
        ld a,(FX)
        add a,c
        ld c,a
        ld a,b                  ; rang x 6
        add a,a
        ld b,a
        add a,a
        add a,b
        ld b,a
        ld a,(FY)
        add a,b
        ld b,a
        ret

; Case A -> A : espece de son rang.
SPECIES: ld hl,RANKSP
.r:     sub COLS
        jr c,.ok
        inc hl
        jr .r
.ok:    ld a,(hl)
        ret

SPLASH: ld a,c
        ld (EXX1),a
        ld a,b
        ld (EXY1),a
        ld a,7
        ld (EXT),a
        ret

; ======================================================================
; LA NUEE
; ======================================================================
SWARM:  ld a,(DEAD)
        or a
        ret nz
        ld a,(COUNT)
        or a
        ret z
        ld hl,STEPC
        dec (hl)
        ret nz
        ld a,(COUNT)            ; moins ils sont, plus ils vont vite
        add a,2
        ld b,0
.div:   sub 6
        jr c,.done
        inc b
        jr .div
.done:  inc b
        ld a,(WAVE)
        cp 4
        jr c,.slow
        dec b
        jr nz,.slow
        inc b
.slow:  ld (hl),b
        ld hl,FLAP
        dec (hl)
        jr nz,.move
        ld (hl),3
        call FLIP
        ld hl,XWINGA            ; bourdonnement d'ailes, sur deux tons
        or a
        jr z,.buzz
        ld hl,XWINGB
.buzz:  ld a,1
        call SAY
.move:  call STEP
        ld a,(COUNT)
        dec a
        ret nz                  ; le dernier va deux fois plus vite

STEP:   ld a,(DIR)
        or a
        jr nz,.left
        ld a,(FX)
        ld hl,RMAX
        add a,(hl)
        cp SW-8
        jr nc,.turn
        ld hl,FX
        inc (hl)
        ret
.left:  ld a,(FX)
        ld hl,LMIN
        add a,(hl)
        jr z,.turn
        ld hl,FX
        dec (hl)
        ret
.turn:  ld a,(DIR)
        xor 1
        ld (DIR),a
        ld hl,FY
        inc (hl)

; La nuee mange le foin ligne par ligne, puis la recolte.
LANDED: ld a,(BOT)
        add a,a
        ld b,a
        add a,a
        add a,b
        ld b,a
        ld a,(FY)
        add a,b
        add a,4
        cp GROUND+1
        jr c,.high
        ld a,1
        ld (LOST),a
        ret
.high:  sub HAYTOP
        ret c
        cp 6
        ret nc
        add a,HAYTOP
        ld b,a
        ld c,0
        call HAYADR             ; HL debut de la rangee, A premier point
        ld b,a
        add a,a
        or b                    ; les deux points de la cellule
        cpl
        ld c,a
        ld a,l
        and 0C0H
        ld l,a
        ld b,64
.eat:   ld a,(hl)
        and c
        ld (hl),a
        inc hl
        djnz .eat
        ret

; Mesure la nuee : COUNT, LMIN, RMAX, BOT.
EXTENT: ld ix,ALIVE
        ld hl,0FF00H            ; H le plus a gauche, L le plus a droite
        ld c,0
        ld d,c
.rank:
        TICK
        ld a,d
        and 1
        jr z,.even
        ld a,5
.even:  ld e,a
        ld b,COLS
.col:   ld a,(ix+0)
        or a
        jr z,.next
        inc c
        ld a,d
        ld (BOT),a
        ld a,e
        cp h
        jr nc,.nl
        ld h,a
.nl:    cp l
        jr c,.next
        ld l,a
.next:  inc ix
        ld a,e
        add a,PITCHX
        ld e,a
        djnz .col
        inc d
        ld a,d
        cp RANKS
        jr nz,.rank
        ld a,h
        ld (LMIN),a
        ld a,l
        ld (RMAX),a
        ld a,c
        ld (COUNT),a
        ret

FLIP:   ld a,(ANIM)
        xor 1
        ld (ANIM),a
        ret

; ======================================================================
; GOUTTES DE VENIN
; ======================================================================
VENOMS: ld a,(DEAD)
        or a
        ret nz
        ld ix,VENOM
        ld b,3
.each:  push bc
        ld a,(ix+0)
        or a
        call nz,FALL
        ld a,(ix+0)
        or a
        jr z,.next
        ld a,(WAVE)             ; plus vite a partir de la nuit 3
        cp 3
        jr c,.next
        ld a,(FRAME)
        and 1
        call z,FALL
.next:  pop bc
        inc ix
        inc ix
        djnz .each

        call RND                ; une nouvelle goutte ?
        and 63
        ld b,a
        ld a,(WAVE)
        add a,4
        cp 12
        jr c,.rate
        ld a,12
.rate:  cp b
        ret c
        call RND
        and 15
        cp COLS
        ret nc
        ld hl,ALIVE+30          ; l'insecte le plus bas de la colonne
        ld e,a
        ld d,0
        add hl,de
        add a,30
        ld c,a
.seek:  ld a,(hl)
        dec a
        jr z,.drop
        ld de,65526             ; -10
        add hl,de
        ld a,c
        sub COLS
        ld c,a
        jr nc,.seek
        ret
.drop:  ld a,c
        call SLOTXY
SPIT:   ld a,b                  ; depuis l'insecte en B, C
        cp HAYTOP
        ret nc
        ld ix,VENOM
        ld a,(ix+0)
        or a
        jr z,.free
        ld a,(ix+2)
        inc ix
        inc ix
        or a
        jr z,.free
        ld a,(WAVE)             ; deux gouttes la premiere nuit, trois ensuite
        dec a
        ret z
        ld a,(ix+2)
        inc ix
        inc ix
        or a
        ret nz
.free:  ld a,b
        add a,5
        ld (ix+0),a
        ld a,c
        add a,3
        ld (ix+1),a
        ret

; Une goutte descend d'un point. IX la designe.
FALL:   ld a,(ix+0)
        inc a
        ld (ix+0),a
        cp 46
        jr nc,.gone
        ld b,a
        ld c,(ix+1)
        call HITHAY
        jr nz,.gone
        ld a,b
        cp GROUND
        ret c
        ld a,(PX)
        ld e,a
        ld a,c
        sub e
        cp 12
        ret nc
        call CRASH
.gone:  ld (ix+0),0
        ret

; Le canon est touche.
CRASH:  ld a,(DEAD)
        or a
        ret nz
        ld a,50
        ld (DEAD),a
        ld hl,VENOM
        ld b,6
.l:     ld (hl),0
        inc hl
        djnz .l
        ld hl,XCRASH
        ld a,6
        jp SAY

; ======================================================================
; PLONGEURS : un insecte quitte la nuee, a partir de la nuit 2
; ======================================================================
DIVER:  ld a,(DEAD)
        or a
        ret nz
        ld a,(DON)
        or a
        jr nz,.fly
        ld a,(WAVE)
        cp 2
        ret c
        ld hl,DTIME
        dec (hl)
        ret nz
        call RND
        and 63
        add a,50
        ld (DTIME),a
        call RND
        and 63
        cp SLOTS
        ret nc
        ld e,a
        ld d,0
        ld hl,ALIVE
        add hl,de
        ld a,(hl)
        cp 1
        ret nz
        ld (hl),2               ; absent, mais toujours compte
        ld a,e
        ld (DSLOT),a
        call SLOTXY
        ld a,c
        ld (DX),a
        ld a,b
        ld (DY),a
        ld a,1
        ld (DON),a
        ld hl,XDIVE
        ld a,3
        jp SAY

.fly:   dec a
        jp nz,.home
        ld hl,DY                ; descend en se dandinant vers le canon
        inc (hl)
        ld a,(hl)
        cp GROUND+2
        jr nc,.out
        cp 24
        jr nz,.quiet
        ld b,a
        ld a,(DX)
        ld c,a
        call SPIT
.quiet: ld a,(DY)
        and 8
        ld b,1
        jr z,.sway
        ld b,255
.sway:  ld a,(DX)
        add a,b
        ld c,a
        ld a,(PX)
        add a,2
        cp c
        jr z,.set
        inc c
        jr nc,.set
        dec c
        dec c
.set:   ld a,c
        cp SW-8
        jr c,.inside
        cp 200
        ld a,0
        jr nc,.inside
        ld a,SW-8
.inside: ld (DX),a
        add a,4                 ; les meules souffrent de son passage
        ld c,a
        ld a,(DY)
        add a,4
        ld b,a
        call HITHAY
        ld a,(DY)
        cp GROUND-4
        ret c
        ld a,(PX)
        ld b,a
        ld a,(DX)
        add a,7
        sub b
        cp 19
        ret nc
        call CRASH
        ld a,(DX)
        ld c,a
        ld a,(DY)
        ld b,a
        call SPLASH
        xor a
        ld (DON),a
        ld a,(DSLOT)
        jp KILLSLOT

.out:   ld a,2                  ; revient par le haut
        ld (DON),a
        ld a,3
        ld (DY),a
.home:  ld a,(DSLOT)
        call SLOTXY
        ld a,c
        ld (DX),a
        ld hl,DY
        inc (hl)
        ld a,(hl)
        cp b
        ret c
        xor a
        ld (DON),a
        ld a,(DSLOT)
        ld e,a
        ld d,0
        ld hl,ALIVE
        add hl,de
        ld (hl),1
        ret

; ======================================================================
; LA REINE
; ======================================================================
QUEEN:  ld a,(DEAD)
        or a
        ret nz
        ld a,(QON)
        or a
        jr nz,.fly
        ld hl,(QTIME)
        dec hl
        ld (QTIME),hl
        ld a,h
        or l
        ret nz
        call RND
        ld l,a
        ld h,2                  ; de 18 a 27 secondes
        ld (QTIME),hl
        and 1
        ld (QDIR),a
        ld b,0
        jr z,.start
        ld b,SW-14
.start: ld a,b
        ld (QX),a
        ld a,1
        ld (QON),a
        ret
.fly:   ld hl,XQUEEN
        ld a,2
        call SAY
        ld hl,QX
        ld a,(QDIR)
        or a
        jr nz,.left
        inc (hl)
        ld a,(hl)
        cp SW-13
        ret c
        jr .gone
.left:  dec (hl)
        ret nz
.gone:  xor a
        ld (QON),a
        ret

TIMERS: ld hl,EXT
        ld a,(hl)
        or a
        jr z,.msg
        dec (hl)
.msg:   ld hl,MSGT
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret

; ======================================================================
; PREPARATION D'UNE NUIT
; ======================================================================
SETWAVE: xor a
        ld (SY),a
        ld (DON),a
        ld (QON),a
        ld (EXT),a
        ld (MSGT),a
        ld (DEAD),a
        ld (LOST),a
        ld (DIR),a
        ld hl,VENOM
        ld b,6
.v:     ld (hl),a
        inc hl
        djnz .v
        ld a,14
        ld (FX),a
        inc a
        ld (STEPC),a
        ld a,90
        ld (DTIME),a
        ld hl,450
        ld (QTIME),hl
        ld a,(WAVE)             ; cinq formations, puis de plus en plus bas
        dec a
        ld b,9
.mod:   cp 5
        jr c,.pick
        sub 5
        inc b
        inc b
        jr .mod
.pick:  ld c,a
        ld a,b
        cp 14                   ; au plus bas, juste au-dessus du foin
        jr c,.low
        ld a,13
.low:   ld (FY),a
        ld hl,WAVES
        ld de,44
        ld a,c
        or a
        jr z,.copy
.find:  add hl,de
        dec a
        jr nz,.find
.copy:  ld de,RANKSP            ; les especes, puis les cases
        ld bc,4
        ldir
        ld de,ALIVE
        ld b,SLOTS
.cell:  ld a,(hl)
        sub '.'
        jr z,.put
        ld a,1
.put:   ld (de),a
        inc hl
        inc de
        djnz .cell
        jp EXTENT

; Le foin repousse, assez vite pour ne pas figer l'image.
GROW:   ld hl,HAYNEW
        ld de,HAYB
        ld bc,128
.l:
        COPY16
        ld a,b
        or c
        jr nz,.l
        ret

; Quatre meules, dessinees point par point : trop lent pendant une partie.
MAKEHAY: ld hl,HAYB
        ld de,HAYB+1
        ld bc,127
        ld (hl),80H
        ldir
        ld ix,HAYPIC
        ld b,HAYTOP
.line:  ld h,(ix+0)
        ld l,(ix+1)
        inc ix
        inc ix
        ld c,10
.dot:   add hl,hl
        jr nc,.next
        push hl
        push bc
        ld e,4
.bale:  push de
        call HAYADR
        or (hl)
        ld (hl),a
        pop de
        ld a,c
        add a,32
        ld c,a
        dec e
        jr nz,.bale
        pop bc
        pop hl
.next:  inc c
        ld a,c
        cp 22
        jr nz,.dot
        inc b
        ld a,b
        cp HAYTOP+6
        jr nz,.line
        ld hl,HAYB
        ld de,HAYNEW
        ld bc,128
        ldir
        ret

; B ligne, C colonne -> HL cellule du foin, A masque. Garde BC.
HAYADR: ld a,b
        sub HAYTOP
        ld l,HAYB&255
        cp 3
        jr c,.top
        sub 3
        ld l,(HAYB+64)&255
.top:   ld h,HAYB/256
        ld e,a
        ld a,c
        srl a
        add a,l
        ld l,a
        ld a,e
; A = ligne dans la cellule, C colonne -> A masque du point.
MASK:   push hl
        add a,a
        ld e,a
        ld a,c
        and 1
        add a,e
        ld hl,MASKS
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        pop hl
        ret

; Creuse le foin autour de B, C : le centre toujours, le reste au hasard.
DIG:    push bc
        call .one
        dec b
        call .maybe
        dec c
        call .maybe
        inc c
        inc c
        call .maybe
        inc b
        call .maybe
        dec c
        dec c
        call .maybe
        inc b
        inc c
        call .maybe
        pop bc
        ret
.maybe: call RND
        and 3
        ret z
.one:   ld a,b
        sub HAYTOP
        cp 6
        ret nc
        bit 7,c
        ret nz
        call HAYADR
        cpl
        and (hl)
        ld (hl),a
        ret

; ======================================================================
; DESSIN
; ======================================================================
COMPOSE: call CLEAR
        call DRAWSWARM
        ld a,(DON)
        or a
        jr z,.nodiver
        ld a,(DSLOT)
        call SPECIES
        call INSPIC
        ld a,(DX)
        ld c,a
        ld a,(DY)
        ld b,a
        call DRAWINS
.nodiver: ld a,(QON)
        or a
        jr z,.noqueen
        ld a,(QX)
        ld c,a
        ld b,3
        call DRAWQUEEN
.noqueen: call DRAWCAN
        ld a,(SY)
        or a
        jr z,.noshot
        ld b,a
        ld a,(SX)
        ld c,a
        call PLOT
        inc b
        call PLOT
.noshot: ld ix,VENOM
        ld b,3
.venom: push bc
        ld a,(ix+0)
        or a
        jr z,.dry
        ld b,a
        rrca                    ; la goutte zigzague
        and 1
        add a,(ix+1)
        ld c,a
        call PLOT
        inc b
        call PLOT
.dry:   pop bc
        inc ix
        inc ix
        djnz .venom
        ld a,(EXT)
        or a
        jr z,.nosplash
        ld hl,VSPLASH
        cp 4
        jr nc,.wet
        ld hl,VSPLASH+INSV
.wet:   ld a,(EXX1)
        ld c,a
        ld a,(EXY1)
        ld b,a
        call DRAWINS
.nosplash: ld a,(DEMO)
        or a
        jr z,.nodemo
        ld a,(FRAME)
        and 16
        ld hl,BUF+64+60
        ld de,TDEMO
        call z,PUTSW
.nodemo: ld a,(MSGT)
        or a
        ret z
        ld hl,BUF+64
        ld a,(MSGX)
        ld e,a
        ld d,0
        add hl,de
        ld de,T200
        jp PUTSW

DRAWQUEEN: ld hl,VQUEEN
        ld de,144               ; 6 x 3 x QUEENW
        ld a,(ANIM)
        or a
        jr z,.up
        add hl,de
.up:    ld a,QUEENW
        jp DRAWW

DRAWCAN: ld a,(PX)
        ld c,a
        ld b,GROUND
        ld hl,VCANNON
        ld a,(DEAD)
        or a
        jr z,.whole
        ld hl,VWRECK
        bit 2,a
        jr z,.whole
        ld de,126               ; 6 x 3 x CANW
        add hl,de
.whole: ld a,CANW
        jp DRAWW

; Efface l'image, pose le sol et le foin. La pile sert a ecrire vite.
CLEAR:  ld (SAVESP),sp
        ld sp,BUF+1024
        ld hl,0B0B0H            ; la ligne du sol
        REPT 16
        push hl
        ENDR
        TICK
        REPT 16
        push hl
        ENDR
        TICK
        ld hl,8080H
        ld b,28
.l:
        REPT 16
        push hl
        ENDR
        TICK
        djnz .l
        ld sp,(SAVESP)
        ld hl,HAYB
        ld de,BUF+12*64
        ld bc,128
.hay:
        COPY16
        ld a,b
        or c
        jp nz,.hay
        ret

; Copie l'image a l'ecran, sauf la rangee du score.
BLIT:   ld hl,BUF+64
        ld de,VIDEO+64
        ld bc,960
.row:
        COPY16
        COPY16
        COPY16
        COPY16
        STIR
        ld a,b
        or c
        jp nz,.row
        ret

DRAWSWARM: ld ix,ALIVE
        xor a
        ld (RANK),a
        ld a,(FY)
        ld (RY),a
.rank:  ld a,(RANK)
        ld e,a
        ld d,0
        ld hl,RANKSP
        add hl,de
        ld a,(hl)
        call INSPIC             ; HL dessins de l'espece
        ld a,(RANK)
        and 1
        jr z,.even
        ld a,5
.even:  ld c,a
        ld a,(FX)
        add a,c
        ld c,a                  ; colonne, avec signe
        push hl
        ld a,(RY)
        call ROWADR             ; DE rangee, A ligne dans la cellule
        pop hl
        ld (ROWMOD),a
        push de
        ld de,15
        call VARI
        ld (PIC),hl
        pop hl
        ld a,c                  ; colonne / 2, avec signe
        sra a
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ld b,COLS
.col:   bit 0,(ix+0)
        jr z,.skip
        push bc
        push hl
        ld de,(PIC)
        ld a,(ROWMOD)
        cp 2
        jr z,.three
        call INS2
        jr .drawn
.three: call INS3
.drawn: pop hl
        pop bc
.skip:  inc ix
        ld de,INSW
        add hl,de
        djnz .col
        TICK
        STIR
        ld a,(RY)
        add a,PITCHY
        ld (RY),a
        ld a,(RANK)
        inc a
        ld (RANK),a
        cp RANKS
        jp nz,.rank
        ret

; Espece A -> HL : ses dessins, ailes selon ANIM.
INSPIC: add a,a
        ld b,a
        ld a,(ANIM)
        add a,b
        ld hl,VINSECT
        ret z
        ld de,INSV
        ld b,a
.l:     add hl,de
        djnz .l
        ret

; Un insecte : HL dessins, B ligne, C colonne.
DRAWINS: push hl
        ld a,b
        call ROWADR
        pop hl
        push af
        push de
        ld de,15
        call VARI
        pop de
        ex de,hl
        srl c
        ld b,0
        add hl,bc
        pop af
        cp 2
        jr nz,INS2
; Trois ou deux rangees de cinq cellules : DE dessin, HL image.
INS3:
        REPT 5
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc hl
        ENDR
        ld bc,59
        add hl,bc
        TICK
INS2:
        REPT 5
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc hl
        ENDR
        ld bc,59
        add hl,bc
        TICK
        REPT 5
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc hl
        ENDR
        TICK
        ret

; Dessin de largeur A : HL dessins, B ligne, C colonne.
DRAWW:  ld (WIDTH),a
        push hl
        ld a,b
        call ROWADR
        pop hl
        push de
        push af
        ld a,(WIDTH)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        pop af
        call VARI
        pop de
        ex de,hl
        srl c
        ld b,0
        add hl,bc
        ld b,3
.row:   push bc
        push hl
        ld a,(WIDTH)
        ld b,a
.cell:  ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc hl
        djnz .cell
        TICK
        pop hl
        ld bc,64
        add hl,bc
        pop bc
        djnz .row
        ret

; HL + (A x 2 + colonne impaire) x DE. Garde C.
VARI:   add a,a
        ld b,a
        ld a,c
        and 1
        or b
        ret z
        ld b,a
.l:     add hl,de
        djnz .l
        ret

; Ligne A -> DE rangee de l'image, A ligne dans la cellule. Garde C.
ROWADR: ld h,YTAB/256
        ld l,a
        ld b,(hl)
        set 6,l
        ld e,(hl)
        res 6,l
        set 7,l
        ld d,(hl)
        ld a,b
        ret

; Allume le point B, C de l'image. Garde BC.
PLOT:   push bc
        ld a,b
        call ROWADR
        ld l,c
        srl l
        ld h,0
        add hl,de
        call MASK
        or (hl)
        ld (hl),a
        pop bc
        ret

; ======================================================================
; TITRE
; ======================================================================
DRAWTITLE: call CLEAR
        ld hl,BUF+12*64         ; pas de foin ici
        ld de,BUF+12*64+1
        ld bc,127
        ld (hl),80H
        ldir
        ld ix,LOGO
        ld b,3
.line:  ld c,28
        ld d,6
.byte:  ld e,8
        ld a,(ix+0)
        inc ix
.bit:   rlca
        jr nc,.off
        push af
        push de
        call PLOT               ; chaque point double, en large et en haut
        inc c
        call PLOT
        inc b
        call PLOT
        dec c
        call PLOT
        dec b
        pop de
        pop af
.off:   inc c
        inc c
        dec e
        jr nz,.bit
        dec d
        jr nz,.byte
        inc b
        inc b
        ld a,b
        cp 13
        jr nz,.line
        ld ix,CAST
.cast:  ld a,(ix+0)
        cp 255
        jr z,.words
        ld c,(ix+1)
        ld b,(ix+2)
        inc ix
        inc ix
        inc ix
        cp 3
        jr z,.queen
        push bc
        call INSPIC
        pop bc
        call DRAWINS
        jr .cast
.queen: call DRAWQUEEN
        jr .cast
.words: ld ix,WORDS
.word:  ld l,(ix+0)
        ld h,(ix+1)
        ld a,h
        or l
        jp z,BLIT
        ld e,(ix+2)
        ld d,(ix+3)
        ld bc,4
        add ix,bc
        call PUTSW
        jr .word

; ======================================================================
; SCORE ET TEXTES
; ======================================================================
; BC en decimal code : ajoute au score, avec un canon offert a 1500.
SCOREUP: ld hl,SCORE
        ld a,(hl)
        add a,c
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,b
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        daa
        ld (hl),a
        ld a,(EXTRA)
        or a
        jr nz,SHOWSCORE
        ld hl,(SCORE+1)         ; centaines
        ld a,h
        or a
        jr nz,.give
        ld a,l
        cp 15H
        jr c,SHOWSCORE
.give:  ld a,1
        ld (EXTRA),a
        ld hl,LIVES
        inc (hl)
        ld hl,XBONUS
        ld a,5
        call SAY
SHOWALL: ld hl,VIDEO
        ld de,VIDEO+1
        ld bc,63
        ld (hl),' '
        ldir
        ld hl,VIDEO
        ld de,TSCORE
        call PUTSW
        ld hl,VIDEO+17
        ld de,TBEST
        call PUTSW
        ld hl,VIDEO+36
        ld de,TNIGHT
        call PUTSW
        ld a,(WAVE)
        call PUT2
        ld hl,VIDEO+50
        ld de,TCANS
        call PUTSW
        ld a,(LIVES)
        add a,'0'
        ld (hl),a
        ld hl,VIDEO+24
        ld de,BEST+2
        call PUT6
SHOWSCORE: ld hl,VIDEO+6
        ld de,SCORE+2
; Six chiffres depuis l'octet fort DE.
PUT6:   ld b,3
.l:     ld a,(de)
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        ld a,(de)
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        dec de
        djnz .l
        ret

; Nombre A sur deux chiffres.
PUT2:   ld b,'0'
.tens:  sub 10
        jr c,.unit
        inc b
        jr .tens
.unit:  add a,'0'+10
        ld (hl),b
        inc hl
        ld (hl),a
        ret

; Texte DE, fini par 0, en HL.
PUTSW:  ld a,(de)
        or a
        ret z
        ld (hl),a
        inc de
        inc hl
        jr PUTSW

; La demonstration ne bat pas de record.
RECORD: ld a,(DEMO)
        or a
        ret nz
        ld hl,SCORE+2
        ld de,BEST+2
        ld b,3
.cmp:   ld a,(de)
        cp (hl)
        jr c,.better
        ret nz
        dec hl
        dec de
        djnz .cmp
        ret
.better: ld hl,SCORE
        ld de,BEST
COPY3:  ld bc,3
        ldir
        ret

; Hasard : A et L, sur 65535 valeurs.
RND:    push hl
        ld hl,(SEED)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (SEED),hl
        ld a,l
        pop hl
        ret

; ======================================================================
; SON
; ======================================================================
; Bruitage HL, de priorite A. Un son plus important n'est pas coupe.
SAY:    push bc
        ld b,a
        ld a,(PRIO)
        cp b
        jr z,.same
        jr nc,.no
.start: ld a,b
        ld (PRIO),a
        ld (SPTR),hl
        xor a
        ld (SCNT),a
.no:    pop bc
        ret
.same:  ld a,b                  ; un son continu n'est pas relance
        cp 3
        jr nc,.start
        pop bc
        ret

; Une fois par image : duree, pas, bruit ; duree nulle a la fin.
SOUND:  ld hl,SCNT
        ld a,(hl)
        or a
        jr z,.next
        dec (hl)
        ret nz
.next:  ld hl,(SPTR)
        ld a,(PRIO)
        or a
        ret z
        ld a,(hl)
        or a
        jr z,QUIET
        ld (SCNT),a
        inc hl
        ld a,(hl)
        inc hl
        exx
        ld e,a
        exx
        ld a,(hl)
        inc hl
        exx
        ld d,a
        ld c,3
        exx
        ld a,(hl)
        inc hl
        ld (NOISE),a
        ld (SPTR),hl
        ret

QUIET:  xor a
        ld (NOISE),a
        ld (PRIO),a
        ld (SCNT),a
        exx
        ld c,a
        exx
        out (0FFH),a
        ret

STIRUP: exx
        ld e,a
        ld a,r
        xor h
        and e
        ld d,a
        exx
        ret

; Attend la fin de l'image en faisant sonner l'onde.
IDLE:
        TICK
        STIR
        ld b,13
.d:     djnz .d
        exx
        ld a,b
        exx
        dec a
        cp 200                  ; 0, ou deja depasse
        jr c,IDLE
        ret

; Air a deux voix, hors du jeu. HL : duree, pas de la voix 1, de la voix 2.
; Les deux ondes sont envoyees tour a tour, 15 000 fois par seconde.
PLAY:   ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        push bc
        exx
        pop de
        ld hl,0
        exx
        ld hl,0                 ; duree x 765 passages
        ld bc,765
.mul:   add hl,bc
        dec a
        jr nz,.mul
        ld b,h
        ld c,l
        ld hl,0
.l:     add hl,de               ; 116 cycles par passage
        ld a,h
        rlca
        and 1
        inc a
        out (0FFH),a
        exx
        add hl,de
        ld a,h
        rlca
        and 1
        inc a
        out (0FFH),a
        exx
        dec bc
        ld a,b
        or c
        jr nz,.l
        out (0FFH),a            ; A = 0 : silence
        exx
        ld de,0
        ld bc,0
        exx
        pop hl
        ret

PLAYALL: ld a,(hl)
        or a
        ret z
        call PLAY
        push hl
        call DEMOKEY
        pop hl
        ld b,0                  ; detache les notes
.gap:   djnz .gap
        jr PLAYALL

; ======================================================================
; TABLES CALCULEES AU DEPART
; ======================================================================
; Pour chaque ligne : reste par 3, et adresse de sa rangee.
TABLES: ld hl,YTAB
        ld de,BUF
        ld b,16
.row:   ld c,0
.line:  ld (hl),c
        set 6,l
        ld (hl),e
        res 6,l
        set 7,l
        ld (hl),d
        res 7,l
        inc l
        inc c
        ld a,c
        cp 3
        jr nz,.line
        push hl
        ld hl,64
        add hl,de
        ex de,hl
        pop hl
        djnz .row
        ret

; Chaque dessin existe en 6 decalages : 3 en hauteur, 2 en largeur.
SHAPES: ld ix,PICTURES
        ld hl,VINSECT
.next:  ld a,(ix+0)             ; largeur en cellules, 0 a la fin
        or a
        ret z
        ld (WIDTH),a
        inc ix
        ld b,0                  ; B decalage : hauteur x 2 + largeur
.shift: push bc
        ld a,(WIDTH)            ; HL cellules vides
        ld c,a
        add a,a
        add a,c
        ld c,a
        push hl
.blank: ld (hl),80H
        inc hl
        dec c
        jr nz,.blank
        ex (sp),hl              ; HL ce dessin, pile : le suivant
        ld (PIC),hl
        push ix
        ld c,0                  ; C ligne du modele
.line:  ld h,(ix+0)
        ld l,(ix+1)
        inc ix
        inc ix
        ld d,0                  ; D colonne du modele
.dot:   add hl,hl
        call c,DOT
        inc d
        ld a,d
        cp 16
        jr nz,.dot
        inc c
        ld a,c
        cp 5
        jr nz,.line
        pop ix
        pop hl
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,.shift
        ld de,10
        add ix,de
        jr .next

; Pose le point D, C du modele dans PIC, avec le decalage B.
DOT:    push hl
        push bc
        push de
        ld a,b
        srl a                   ; retenue : decalage en largeur
        ld e,a
        ld a,d
        adc a,0
        ld d,a                  ; D colonne
        ld a,e
        add a,c                 ; A ligne
        ld hl,(PIC)
.row:   cp 3
        jr c,.cell
        sub 3
        push de
        ld de,(WIDTH)
        ld d,0
        add hl,de
        pop de
        jr .row
.cell:  ld c,d
        ld e,d
        srl e
        ld d,0
        add hl,de
        call MASK
        or (hl)
        ld (hl),a
        pop de
        pop bc
        pop hl
        ret

; ======================================================================
; DONNEES
; ======================================================================
MASKS:  DB 1,2,4,8,16,32
POINTS: DB 10H,20H,30H

; Largeur en cellules, puis cinq lignes de 16 points.
PICTURES:
        DB 5                    ; criquet de profil, tourne vers la droite
        GFX "XX.............."
        GFX ".XXX..XX........"
        GFX "XXXXXXXX........"
        GFX "..XXXXX........."
        GFX ".X..X.X........."
        DB 5
        GFX "...XX..........."
        GFX "XXXX..XX........"
        GFX "XXXXXXXX........"
        GFX ".XXXXXX........."
        GFX "X..X..X........."
        DB 5                    ; frelon
        GFX "X..XX..X........"
        GFX "XX.XX.XX........"
        GFX ".XXXXXX........."
        GFX "...XX..........."
        GFX "...XX..........."
        DB 5
        GFX "...XX..........."
        GFX ".XXXXXX........."
        GFX "XX.XX.XX........"
        GFX "X..XX..X........"
        GFX "...XX..........."
        DB 5                    ; scarabee, elytres fermes puis ouverts
        GFX "..X..X.........."
        GFX "...XX..........."
        GFX "XXX..XXX........"
        GFX "XXX..XXX........"
        GFX ".XX..XX........."
        DB 5
        GFX "...XX..........."
        GFX "XX.XX.XX........"
        GFX "XX.XX.XX........"
        GFX ".X.XX.X........."
        GFX "...XX..........."
        DB 5                    ; eclaboussure
        GFX "...X............"
        GFX ".X..X.X........."
        GFX "...XX..........."
        GFX ".X..X..........."
        GFX "...X..X........."
        DB 5
        GFX "X..X...X........"
        GFX "................"
        GFX "X......X........"
        GFX "................"
        GFX ".X..X..X........"
        DB 8                    ; reine
        GFX "XXXX......XXXX.."
        GFX "XXXXXX..XXXXXX.."
        GFX "..XXXXXXXXXX...."
        GFX ".....XXXX......."
        GFX "......XX........"
        DB 8
        GFX "......XX........"
        GFX "....XXXXXX......"
        GFX ".XXXXXXXXXXXX..."
        GFX "XXXX.XXXX.XXXX.."
        GFX "XX....XX....XX.."
        DB 7                    ; canon a eau
        GFX ".....XX........."
        GFX "X....XX....X...."
        GFX "XXXXXXXXXXXX...."
        GFX ".XXXXXXXXXX....."
        GFX ".XX......XX....."
        DB 7                    ; epave
        GFX "..X.....X......."
        GFX ".....X.....X...."
        GFX "X..X..X.X......."
        GFX "..XX.XXX..X....."
        GFX ".XXXXXX.XXXX...."
        DB 7
        GFX "X.....X....X...."
        GFX "...X............"
        GFX ".X...X...X......"
        GFX "...X.XX.X..X...."
        GFX "XX.XXXXXXX.X...."
        DB 0

HAYPIC: GFX "....XXXX........"
        GFX "..XXXXXXXX......"
        GFX ".XXXXXXXXXX....."
        GFX "XXXXXXXXXXXX...."
        GFX "XXXXXXXXXXXX...."
        GFX "XXXXXXXXXXXX...."

; Cinq formations : especes des rangs, puis les cases.
WAVES:  DB 2,1,0,0
        DB "XXXXXXXXXX"
        DB "XXXXXXXXXX"
        DB "XXXXXXXXXX"
        DB ".........."
        DB 2,1,1,0              ; la pointe
        DB "XX......XX"
        DB "XXXX..XXXX"
        DB ".XXXXXXXX."
        DB "...XXXX..."
        DB 2,2,1,0              ; les deux essaims
        DB "..XX..XX.."
        DB ".XXXXXXXX."
        DB "XXXX..XXXX"
        DB ".XX....XX."
        DB 2,1,1,0              ; les colonnes
        DB "XX.XXXX.XX"
        DB "XX.XXXX.XX"
        DB "XX.XXXX.XX"
        DB "XX.XXXX.XX"
        DB 2,2,1,0              ; le nuage
        DB "XXXXXXXXXX"
        DB "XXXXXXXXXX"
        DB "XXXXXXXXXX"
        DB "XXXXXXXXXX"

LOGO:   GFX "X.....XXX....X...X.X...X.XXXXX.XXXXX............"
        GFX "X....X...X...XX..X.X...X.X.....X................"
        GFX "X....XXXXX...X.X.X.X...X.XXXX..XXXX............."
        GFX "X....X...X...X..XX.X...X.X.....X................"
        GFX "XXXX.X...X...X...X..XXX..XXXXX.XXXXX............"

CAST:   DB 0,12,21              ; espece, colonne, ligne
        DB 1,12,29
        DB 2,72,21
        DB 3,69,29
        DB 255

WORDS:  DW BUF+5*64+22,TSUB
        DW BUF+7*64+13,T10
        DW BUF+10*64+13,T20
        DW BUF+7*64+42,T30
        DW BUF+10*64+42,TQUEEN
        DW BUF+12*64+7,TKEYS
        DW BUF+14*64+21,TSTART
        DW 0
TSUB:   DB "DEFENDEZ LA RECOLTE !",0
T10:    DB "CRIQUET    10 POINTS",0
T20:    DB "FRELON     20 POINTS",0
T30:    DB "SCARABEE  30 POINTS",0
TQUEEN: DB "REINE    200 + FOIN",0
TKEYS:  DB "FLECHES : DEPLACER    ESPACE : TIRER    P : PAUSE",0
TSTART: DB "ESPACE POUR COMMENCER",0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TNIGHT: DB "NUIT ",0
TCANS:  DB "CANONS ",0
TPAUSE: DB "PAUSE",0
TDEMO:  DB "DEMO",0
T200:   DB "+200",0
TBLANK: DB "                           ",0
TLOST:  DB "   LA RECOLTE EST PERDUE   ",0

; Bruitages : images, pas de l'onde, bruit. FS et 1024 donnent la hauteur.
XSHOT:  DB 1
        DW 0
        DB 3,1
        DW 950*1024/FS
        DB 0,1
        DW 760*1024/FS
        DB 0,1
        DW 600*1024/FS
        DB 0,0
XHIT:   DB 2
        DW 0
        DB 7,1
        DW 620*1024/FS
        DB 0,1
        DW 440*1024/FS
        DB 0,1
        DW 300*1024/FS
        DB 0,1
        DW 200*1024/FS
        DB 0,0
XCRASH: DB 10
        DW 0
        DB 15,14
        DW 0
        DB 3,20
        DW 0
        DB 1,0
XWINGA: DB 1
        DW 116*1024/FS
        DB 0,1
        DW 98*1024/FS
        DB 0,0
XWINGB: DB 1
        DW 87*1024/FS
        DB 0,1
        DW 104*1024/FS
        DB 0,0
XQUEEN: DB 2
        DW 698*1024/FS
        DB 0,2
        DW 554*1024/FS
        DB 0,2
        DW 622*1024/FS
        DB 0,2
        DW 494*1024/FS
        DB 0,0
XDIVE:  DB 2
        DW 880*1024/FS
        DB 0,2
        DW 784*1024/FS
        DB 0,2
        DW 659*1024/FS
        DB 0,2
        DW 523*1024/FS
        DB 0,2
        DW 415*1024/FS
        DB 0,2
        DW 330*1024/FS
        DB 0,0
XBONUS: DB 2
        DW 440*1024/FS
        DB 0,2
        DW 554*1024/FS
        DB 0,2
        DW 659*1024/FS
        DB 0,2
        DW 554*1024/FS
        DB 0,2
        DW 659*1024/FS
        DB 0,4
        DW 880*1024/FS
        DB 0,0

; Notes : pas de l'onde a 15 294 passages par seconde.
NE2     EQU 82.41*65536/15294
NF2     EQU 87.31*65536/15294
NG2     EQU 98.00*65536/15294
NA2     EQU 110.0*65536/15294
NC3     EQU 130.8*65536/15294
ND3     EQU 146.8*65536/15294
NE3     EQU 164.8*65536/15294
NGS4    EQU 415.3*65536/15294
NA4     EQU 440.0*65536/15294
NB4     EQU 493.9*65536/15294
NC5     EQU 523.3*65536/15294
ND5     EQU 587.3*65536/15294
NDS5    EQU 622.3*65536/15294
NE5     EQU 659.3*65536/15294
NF5     EQU 698.5*65536/15294
NGS5    EQU 830.6*65536/15294
NA5     EQU 880.0*65536/15294

; Air original en la mineur, en unites de 1/20 de seconde.
TUNE:   DB 2
        DW NA4,NA2
        DB 2
        DW NB4,NA2
        DB 4
        DW NE5,NA2
        DB 2
        DW NDS5,NA2
        DB 2
        DW NE5,NA2
        DB 4
        DW NC5,NE2
        DB 2
        DW ND5,NF2
        DB 2
        DW NF5,NF2
        DB 4
        DW NA5,NF2
        DB 4
        DW NF5,NC3
        DB 4
        DW NE5,NC3
        DB 2
        DW NC5,ND3
        DB 2
        DW NB4,ND3
        DB 4
        DW ND5,ND3
        DB 2
        DW NC5,NA2
        DB 2
        DW NA4,NA2
        DB 4
        DW NE5,NA2
        DB 4
        DW NB4,NE2
        DB 2
        DW NGS4,NE2
        DB 2
        DW NB4,NE2
        DB 4
        DW NE5,NE3
        DB 2
        DW NF5,NF2
        DB 2
        DW NE5,NF2
        DB 4
        DW ND5,NG2
        DB 2
        DW NGS5,NE2
        DB 2
        DW NE5,NE2
        DB 4
        DW NB4,NE3
        DB 8
        DW NA4,NA2
        DB 0
JWAVE:  DB 2
        DW NE5,NA2
        DB 2
        DW NDS5,NA2
        DB 2
        DW NE5,NA2
        DB 4
        DW NA5,NE2
        DB 2
        DW NGS5,NE3
        DB 6
        DW NA5,NA2
        DB 0
JOVER:  DB 4
        DW NE5,NA2
        DB 4
        DW ND5,NG2
        DB 4
        DW NC5,NF2
        DB 3
        DW NB4,NE2
        DB 3
        DW NGS4,NE2
        DB 10
        DW NA4,NA2
        DB 0
PROGEND:

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG 7500H
YTAB:   DS 256
VINSECT: DS 6*INSV
VSPLASH: DS 2*INSV
VQUEEN: DS 288
VCANNON: DS 126
VWRECK: DS 252
VARS:
ALIVE:  DS SLOTS                ; 0 vide, 1 dans la nuee, 2 en plongee
RANKSP: DS 4
VENOM:  DS 8                    ; ligne et colonne de trois gouttes
SEED:   DS 2
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2
LIVES:  DS 1
WAVE:   DS 1
EXTRA:  DS 1
FRAME:  DS 1
PX:     DS 1
SX:     DS 1
SY:     DS 1
DEAD:   DS 1
LOST:   DS 1
FX:     DS 1
FY:     DS 1
DIR:    DS 1
STEPC:  DS 1
FLAP:   DS 1
ANIM:   DS 1
COUNT:  DS 1
LMIN:   DS 1
RMAX:   DS 1
BOT:    DS 1
DON:    DS 1                    ; plongeur : 1 descend, 2 revient
DX:     DS 1
DY:     DS 1
DSLOT:  DS 1
DTIME:  DS 1
QON:    DS 1
QX:     DS 1
QDIR:   DS 1
QTIME:  DS 2
EXT:    DS 1
EXX1:   DS 1
EXY1:   DS 1
MSGT:   DS 1
MSGX:   DS 1
RANK:   DS 1
RY:     DS 1
ROWMOD: DS 1
PIC:    DS 2
WIDTH:  DS 2
SAVESP: DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
SPARE:  DS 1
VAREND:
        END START
