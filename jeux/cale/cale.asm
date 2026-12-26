; FOND DE CALE - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Une grue charge la cale d'un navire. Un rang complet est arrime et disparait.
; Huit rangs font un voyage. Si le chargement penche trop, les colis glissent
; du cote lourd. Fleches : deplacer, tourner, descendre. Espace : lacher.
; P : pause. M : musique. BREAK : abandonner.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/cale/cale.asm CALE
;
; PRINCIPES
; - BUF garde l'image sans le colis suspendu. A chaque image il y est dessine,
;   BUF est copie a l'ecran, puis UNDO efface le colis : rien ne clignote.
; - Une case de la cale fait 3 caracteres sur 1 rangee, donc 6 x 3 points.
;   Le colis avance par cases, mais s'affiche point par point (LAG).
; - GRID : 16 octets par rang, bords compris. Une position tient sur un octet,
;   rang x 16 + colonne, et un choc se lit en une seule lecture.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
KEYM    EQU 3802H           ; rangee de la touche M
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
BUF     EQU 7000H           ; image en preparation, 16 rangees de 64
GRID    EQU 7400H           ; la cale
TEXS    EQU 7500H           ; textures, en trois hauteurs
UNDO    EQU 7600H           ; ce que cache le colis : adresse, octet
STACK   EQU 7FF0H

TICKS   EQU 185             ; passages par image, soit 28 images par seconde
FS      EQU 5310            ; passages par seconde, mesure
ROWS    EQU 14
COLS    EQU 12
GOAL    EQU 8               ; rangs a arrimer par voyage
KINDS   EQU 8
BALLAST EQU 9               ; textures : 0 vide, 1 a 8 colis, 9 lest, 10 sangle
STRAP   EQU 10
TEXN    EQU 11
START0  EQU 5               ; rang 0, colonne 5
DEMO1   EQU 2400            ; attente avant la demonstration, en 1/20 s
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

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
        ld a,1
        ld (MUSON),a
        ld hl,DEMO1
        ld (WAITING),hl
        call TEXTURES

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call QUIET
        ld a,1
        ld (LISTEN),a
        ld hl,DEMO
        ld a,(hl)
        ld (hl),0
        or a
        ld hl,LAST              ; la demonstration rend le score du joueur
        ld de,SCORE
        call nz,COPY3
        call DRAWTITLE
        call RELEASE
.again: ld hl,TUNE
        ld (TPTR),hl
.note:  ld hl,(TPTR)
        ld a,(hl)
        or a
        jr z,.wait
        ld c,a
        push bc
        call PLAY               ; une note, HL avance
        ld (TPTR),hl
        call SEA
        call SEALINE
        pop bc
        call WAITED
        jr .note
.wait:  ld b,40                 ; l'air est fini : le clapot
.beat:  push bc
        call SEA
        call SEALINE
        ld b,13
.idle:  push bc
        ld a,60
        call PAUSEB
        call RND
        pop bc
        ld c,0
        call WAITED
        djnz .idle
        ld c,3
        call WAITED
        pop bc
        djnz .beat
        jr .again

; Une touche ? Espace commence, une autre remet l'attente a zero. Sinon C
; vingtiemes de seconde ont passe ; au bout du compte, la demonstration.
WAITED: ld a,(KEYS)
        and 80H
        jp nz,NEWGAME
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
        ld a,r                  ; le moment choisi par le joueur est le hasard
        ld hl,(SEED)
        xor l
        or 1
        ld l,a
        ld (SEED),hl
        xor a
        ld (VOYAGE),a
        ld a,(DEMO)
        ld (LISTEN),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl
        ld hl,GTUNE
        ld (MPTR),hl
        ld a,1
        ld (MCNT),a
        call DEAL

NEWVOYAGE: ld sp,STACK
        call QUIET
        ld hl,VOYAGE
        inc (hl)
        call SETVOYAGE
        call DRAWALL
        ld hl,BUF+6*64+23
        ld de,TBLANK
        call PUTSW
        ld hl,BUF+7*64+23
        ld de,TDEPART
        call PUTSW
        ld hl,BUF+7*64+35
        ld a,(VOYAGE)
        call PUT2
        ld hl,BUF+8*64+23
        ld de,TBLANK
        call PUTSW
        call BLIT
        ld hl,JGO
        call PLAYALL
        call REDRAW
        call SPAWN

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call READKEYS
        TICK
        ld a,(CLR)
        or a
        jr z,.fall
        call SWEEP
        jr .drawn
.fall:  call CRANE
.drawn:
        TICK
        call TIMERS
        ld a,(FRAME)
        and 7
        call z,SEA
        TICK
        call DRAWLOAD
        call BLIT
        call ERASE
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE

        call DEMOKEY
        ld a,(OVER)
        or a
        jp nz,GAMEOVER
        ld a,(DONE)
        or a
        jp nz,SAIL
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)
        rra
        call c,PAUSE
        ld hl,OLDM              ; M : musique, une fois par appui
        ld a,(KEYM)
        and 20H
        ld b,(hl)
        ld (hl),a
        cpl
        or b
        cpl
        and 20H                 ; vient d'etre enfoncee
        jp z,MAIN
        ld hl,MUSON
        ld a,(hl)
        xor 1
        ld (hl),a
        jp MAIN
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jp nz,MAIN
        jp TITLE
.quit:  call RECORD
        jp TITLE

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
        ld hl,VIDEO+7*64+26
        ld de,TPAUSE
        call PUTSW
        call RELEASE
.wait:  ld a,(KEYP)
        rra
        jr nc,.wait
; Attend que tout soit relache, contacts stables.
RELEASE: ld bc,3000
.l:     ld a,(ANYKEY)
        or a
        jr nz,RELEASE
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

; La cale deborde.
GAMEOVER: call QUIET
        call RECORD
        ld hl,BUF+6*64+23
        ld de,TBLANK
        call PUTSW
        ld hl,BUF+7*64+23
        ld de,TLOST
        call PUTSW
        ld hl,BUF+8*64+23
        ld de,TBLANK
        call PUTSW
        call SHOWBEST
        call BLIT
        ld hl,JOVER
        call PLAYALL
        ld b,60                 ; deux secondes de silence
.l:     push bc
        ld a,TICKS
        call PAUSEB
        call DEMOKEY
        pop bc
        djnz .l
        jp TITLE

; Huit rangs arrimes : le navire part, la place libre est payee.
SAIL:   call QUIET
        ld hl,BUF+7*64+23
        ld de,TSAIL
        call PUTSW
        ld d,0                  ; rang vide apres rang vide, depuis le haut
.row:   push de
        ld a,d
        call ROWEMPTY
        pop de
        jr nz,.done
        push de
        ld a,d                  ; un trait le long du rang
        add a,a
        add a,a
        add a,a
        add a,a
        inc a
        call CELLADR
        ld b,COLS*3
.dash:  ld a,(hl)
        cp 80H
        jr nz,.keep
        ld (hl),8CH
.keep:  inc hl
        djnz .dash
        ld bc,0020H
        call SCOREUP
        call BLIT
        ld hl,JROW
        call PLAYALL
        pop de
        inc d
        ld a,d
        cp ROWS
        jr nz,.row
.done:  ld hl,JSAIL
        call PLAYALL
        jp NEWVOYAGE

; Rang A -> Z s'il est vide.
ROWEMPTY: call ROWADR
        ld b,COLS
        xor a
.l:     inc l
        or (hl)
        djnz .l
        or a
        ret

; Rang A -> HL son debut dans GRID.
ROWADR: add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,GRID/256
        ret

; ======================================================================
; TOUCHES
; ======================================================================
; KEY : touches tenues. EDGE : touches qui viennent d'etre enfoncees.
READKEYS: ld a,(DEMO)
        or a
        ld a,(KEYS)
        call nz,ROBOT
        ld b,a
        ld hl,KEY
        ld a,(hl)
        cpl
        and b
        ld (hl),b
        ld (EDGE),a
        ret

; ======================================================================
; LE COLIS SUSPENDU
; ======================================================================
CRANE:  ld hl,LAG
        ld a,(hl)
        or a
        jr z,.still
        dec (hl)
.still: ld a,(EDGE)
        bit 3,a
        call nz,ROTATE
        TICK
        call SIDE
        TICK
        ld a,(EDGE)
        bit 7,a
        jp nz,RELEASED
        ld a,(KEY)              ; fleche bas : relachee depuis l'arrivee ?
        and 10H
        jr nz,.down
        ld (HELD),a
        jr .wait
.down:  ld a,(HELD)
        or a
        jr nz,.wait
        ld a,(GCNT)
        cp 3
        jr c,.wait
        ld a,2
        ld (GCNT),a
.wait:  ld hl,GCNT
        dec (hl)
        ret nz
        ld a,16
        call TRYMOVE
        jp nz,LOCK
        ld a,2
        ld (LAG),a
        ld a,(SPEED)
        ld (GCNT),a
        call SLIDE
        call GROUNDED
        ret z
        ld a,(GCNT)             ; pose : le temps d'un dernier ajustement
        cp 11
        ret nc
        ld a,11
        ld (GCNT),a
        ret

; NZ si le colis est pose sur quelque chose.
GROUNDED: call SHAPE
        ld a,(POS)
        add a,16
        ld b,a

; Forme HL en position B : Z si elle tient.
FITS:   ld d,GRID/256
.l:     ld a,(hl)
        inc a
        ret z
        dec a
        add a,b
        ld e,a
        ld a,(de)
        or a
        ret nz
        inc hl
        jr .l

; Deplace le colis de A : Z s'il a pu.
TRYMOVE: ld hl,POS
        add a,(hl)
        ld b,a
        push bc
        call SHAPE
        call FITS
        pop bc
        ret nz
        ld a,b
        ld (POS),a
        xor a
        ret

; Forme du colis dans son orientation -> HL.
SHAPE:  ld a,(ROT)
SHAPEA: add a,a
        add a,a
        add a,a
        ld l,a
        ld a,(PIECE)
        rrca
        rrca
        rrca
        add a,l
        ld l,a
        ld h,0
        ld de,PIECES
        add hl,de
        ret

; Un quart de tour, au besoin en s'ecartant d'une case.
ROTATE: ld a,(ROT)
        push af
        inc a
        and 3
        ld (ROT),a
        xor a
        call TRYMOVE
        jr z,.ok
        ld a,1
        call TRYMOVE
        jr z,.ok
        ld a,255
        call TRYMOVE
        jr z,.ok
        ld a,(POS)
        cp 16
        jr c,.no
        ld a,240                ; un rang plus haut
        call TRYMOVE
        jr z,.ok
.no:    pop af
        ld (ROT),a
        ret
.ok:    pop af
        ld hl,XTURN
        ld a,3
        jp SAY

; Gauche et droite, avec repetition.
SIDE:   ld a,(KEY)
        and 60H
        jr z,.none
        cp 60H
        ret z
        ld b,a
        ld a,(EDGE)
        and b
        ld a,6                  ; six images avant de repeter
        jr nz,.go
        ld hl,REPEAT
        dec (hl)
        ret nz
        ld a,2
.go:    ld (REPEAT),a
        ld a,1
        bit 6,b
        jr nz,.right
        ld a,255
.right: call TRYMOVE
        ret nz
        ld hl,XMOVE
        ld a,2
        jp SAY
.none:  ld a,6
        ld (REPEAT),a
        ret

; Le navire penche : un rang sur deux, le colis glisse du cote lourd.
SLIDE:  ld a,(LIST)
        ld b,1
        bit 7,a
        jr z,.abs
        neg
        ld b,255
.abs:   cp 4
        ret c
        ld hl,SLIPC
        inc (hl)
        bit 0,(hl)
        ret nz
        ld a,b
        call TRYMOVE
        ret nz
        ld hl,XSLIDE
        ld a,4
        jp SAY

; Espace : le cable lache. Un point par rang de chute.
RELEASED: ld c,0
.fall:  push bc
        ld a,16
        call TRYMOVE
        pop bc
        jr nz,.down
        ld a,c
        add a,1
        daa
        ld c,a
        TICK
        jr .fall
.down:  ld b,0
        ld a,c
        or a
        call nz,SCOREUP
        xor a
        ld (LAG),a

; Le colis rejoint le chargement.
LOCK:   xor a
        ld (LAG),a
        call SHAPE
.cell:  ld a,(hl)
        cp 255
        jr z,.placed
        push hl
        ld b,a
        ld a,(POS)
        add a,b
        ld l,a
        ld h,GRID/256
        ld b,a
        ld a,(PIECE)
        inc a
        ld (hl),a
        ld c,a
        ld a,b
        push af
        call WEIGH
        pop af
        call CELL
        TICK
        pop hl
        inc hl
        jr .cell
.placed: ld hl,XTHUD
        ld a,5
        call SAY
        call FINDFULL
        ld a,(NFULL)
        or a
        jr z,.next
        ld a,(LIST)             ; a plat avant de poser, ou apres
        ld b,a
        push bc
        call SETLIST
        pop bc
        ld a,(LIST)
        or a
        jr z,.flat
        ld a,b
        or a
.flat:  ld a,1
        jr z,.even
        xor a
.even:  ld (FLAT),a
        ld a,1
        ld (CLR),a
        ld hl,XSTRAP
        ld a,6
        jp SAY
.next:  call SETLIST

; Le colis suivant s'accroche a la grue.
SPAWN:  ld a,(NEXT)
        ld (PIECE),a
        call DEAL
        call SHOWNEXT
        xor a
        ld (ROT),a
        ld (LAG),a
        ld (SLIPC),a
        ld (ASTEP),a
        ld (ACR),a
        ld (ACC),a
        ld (ATRY),a
        ld a,1
        ld (HELD),a
        ld hl,8000H             ; la pire note possible
        ld (ABEST),hl
        ld a,START0
        ld (POS),a
        ld a,(SPEED)
        ld (GCNT),a
        xor a
        call TRYMOVE
        ret z
        ld a,1
        ld (OVER),a
        ret

; Tire le colis suivant, rarement deux fois le meme.
DEAL:   call RND
        and KINDS-1
        ld hl,NEXT
        cp (hl)
        jr nz,.ok
        call RND
        rrca
        rrca
        and KINDS-1
.ok:    ld (NEXT),a
        ret

; ======================================================================
; L'EQUILIBRE
; ======================================================================
; La case A pese sur le navire selon sa colonne : de -11 a +11.
WEIGH:  and 15
        add a,a
        sub 13
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(TORQUE)
        add hl,de
        ld (TORQUE),hl
        ret

; LIST = TORQUE / 24, entre -5 et 5. Un rang complet ne pese rien.
SETLIST: ld hl,(TORQUE)
        ld a,h
        ld c,a                  ; signe
        bit 7,c
        jr z,.plus
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
.plus:  ld de,24
        ld b,0
.div:   or a
        sbc hl,de
        jr c,.done
        inc b
        ld a,b
        cp 5
        jr nz,.div
.done:  ld a,b
        bit 7,c
        jr z,.sign
        neg
.sign:  ld hl,LIST
        cp (hl)
        ret z
        ld (hl),a

; Le petit navire, incline comme le vrai.
DRAWBOAT: ld hl,BUF+9*64+51
        ld c,4
.clr:   ld b,13
.c:     ld (hl),80H
        inc hl
        djnz .c
        ld de,51
        add hl,de
        dec c
        jr nz,.clr
        TICK
        ld a,(LIST)             ; pente x 12, en 1/256 de point
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,a
        ld e,a
        rla
        sbc a,a
        ld d,a
        push de
        ld h,d                  ; bord gauche : -12 pentes
        ld l,e
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,80H+3*256
        or a
        sbc hl,de               ; HL hauteur, 8.8
        pop de
        ld ix,BOATCOL
        ld b,1                  ; B colonne
.col:   push de
        push hl
        ld d,(ix+0)             ; D points de la colonne, de haut en bas
        ld c,h                  ; C ligne
.dot:   srl d
        call c,PLOTB
        inc c
        ld a,d
        or a
        jr nz,.dot
        TICK
        pop hl
        pop de
        add hl,de
        inc ix
        inc b
        ld a,b
        cp 25
        jr nz,.col
        ld hl,BUF+13*64+52
        ld de,TFLAT
        ld a,(LIST)
        or a
        jp z,PUTSW
        ld de,TLEAN
        bit 7,a
        jr z,.abs
        neg
.abs:   cp 4
        jp c,PUTSW
        ld de,TDANGER
        jp PUTSW

; Point B, C du cadre du navire. Garde BC, DE.
PLOTB:  ld a,c
        cp 12
        ret nc
        push bc
        push de
        ld hl,BUF+9*64+51
        ld de,64
.row:   cp 3
        jr c,.in
        sub 3
        add hl,de
        jr .row
.in:    add a,a
        ld d,a
        ld a,b
        and 1
        add a,d
        ld c,a
        srl b
        ld e,b
        ld d,0
        add hl,de
        ld b,0
        push hl
        ld hl,MASKS
        add hl,bc
        ld a,(hl)
        pop hl
        or (hl)
        ld (hl),a
        pop de
        pop bc
        ret

; ======================================================================
; LES RANGS COMPLETS
; ======================================================================
FINDFULL: ld hl,GRID+1
        ld de,FULL
        ld c,0                  ; C rangs complets
.row:   push hl
        ld b,COLS
.cell:  ld a,(hl)
        or a
        jr z,.hole
        inc l
        djnz .cell
        inc c
        ld a,1
.hole:  ld (de),a
        inc de
        TICK
        pop hl
        ld a,l
        add a,16
        ld l,a
        cp ROWS*16+1
        jr nz,.row
        ld a,c
        ld (NFULL),a
        ret

; La sangle passe, une colonne par image.
SWEEP:  ld hl,FULL
        ld a,(CLR)
        ld c,a
        cp COLS+1
        jr nc,.held             ; tout est sangle
.row:   ld a,(hl)
        or a
        jr z,.next
        push hl
        push bc
        ld a,c
        ld c,STRAP
        call CELL
        pop bc
        pop hl
.next:  inc hl
        ld a,c
        add a,16
        ld c,a
        cp ROWS*16
        jr c,.row
.held:  ld hl,CLR
        inc (hl)
        ld a,(hl)
        cp COLS+3               ; deux images de plus, tout sangle
        ret c
        ld (hl),0

; Les rangs arrimes disparaissent, le reste descend.
        ld b,ROWS-1             ; B destination, C source
        ld c,b
.move:  ld hl,FULL
        ld e,c
        ld d,0
        add hl,de
        ld a,(hl)
        or a
        jr nz,.gone
        ld a,b
        cp c
        jr z,.same
        push bc
        ld a,b
        call ROWADR
        ex de,hl
        ld a,c
        call ROWADR
        ld bc,16
        ldir
        TICK
        pop bc
.same:  dec b
.gone:  dec c
        bit 7,c
        jr z,.move
.top:   push bc                 ; rangs vides en haut
        ld a,b
        call ROWADR
        ld b,COLS
        xor a
.zero:  inc l
        ld (hl),a
        djnz .zero
        pop bc
        dec b
        bit 7,b
        jr z,.top
        call REDRAW

        ld a,(NFULL)
        ld b,a
        ld a,(RANKS)
        add a,b
        ld (RANKS),a
        call SHOWRANKS
        ld a,(NFULL)            ; 50, 150 ou 400 points, doubles a plat
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,PRICES
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        push bc
        call SCOREUP
        pop bc
        ld a,(FLAT)
        or a
        ld de,TRANK
        jr z,.said
        call SCOREUP
        ld hl,XFLAT
        ld a,7
        call SAY
        ld de,TDOUBLE
.said:  ld hl,BUF+13*64
        call PUTSW
        ld a,50
        ld (MSGT),a
        ld a,(RANKS)
        cp GOAL
        jp c,SPAWN
        ld a,1
        ld (DONE),a
        ld a,255                ; plus de colis a dessiner
        ld (POS),a
        ret

TIMERS: ld hl,MSGT
        ld a,(hl)
        or a
        jr z,.demo
        dec (hl)
        jr nz,.demo
        ld hl,BUF+13*64
        ld de,TNOMSG
        call PUTSW
.demo:  ld a,(DEMO)
        or a
        ret z
        ld a,(FRAME)
        ld de,TDEMO
        bit 4,a
        jr z,.show
        ld de,TNOMSG
.show:  ld hl,BUF+14*64
        jp PUTSW

; ======================================================================
; PREPARATION D'UN VOYAGE
; ======================================================================
SETVOYAGE: ld a,255               ; une touche deja tenue ne compte pas
        ld (KEY),a
        xor a
        ld (CLR),a
        ld (DONE),a
        ld (OVER),a
        ld (RANKS),a
        ld (MSGT),a
        ld (LIST),a
        ld hl,0
        ld (TORQUE),hl
        ld hl,GRID              ; bords pleins, cale vide
        ld de,ROWS*256+2        ; D rangs, E rangs du fond
.row:   ld (hl),1
        inc l
        ld b,COLS
.in:    ld (hl),0
        inc l
        djnz .in
        ld b,3
.wall:  ld (hl),1
        inc l
        djnz .wall
        dec d
        jr nz,.row
        ld b,32
.floor: ld (hl),1
        inc l
        djnz .floor

        ld a,(VOYAGE)           ; de plus en plus vite
        cp SPEEDN
        jr c,.fast
        ld a,SPEEDN
.fast:  ld e,a
        ld d,0
        ld hl,SPEEDS-1
        add hl,de
        ld a,(hl)
        ld (SPEED),a

        ld a,(VOYAGE)           ; le lest, sur les trois rangs du fond
        dec a
.mod:   cp LAYOUTN
        jr c,.pick
        sub LAYOUTN-1           ; la cale vide ne sert qu'au premier voyage
        jr .mod
.pick:  ld hl,LAYOUTS
        ld de,36
        or a
        jr z,.found
.find:  add hl,de
        dec a
        jr nz,.find
.found: ld c,(ROWS-3)*16+1
.line:  ld b,COLS
.cell:  ld a,(hl)
        cp 'X'
        jr nz,.empty
        push hl
        push bc
        ld l,c
        ld h,GRID/256
        ld (hl),BALLAST
        ld a,c
        call WEIGH
        pop bc
        pop hl
.empty: inc hl
        inc c
        djnz .cell
        ld a,c
        add a,4
        ld c,a
        cp ROWS*16
        jr c,.line
        ret

; ======================================================================
; DESSIN
; ======================================================================
; Case A -> HL sa place dans BUF. Garde BC.
CELLADR: ld e,a
        and 0F0H
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld a,e
        and 15
        ld e,a
        add a,a
        add a,e
        add a,(BUF+64+11)&255
        ld e,a
        ld d,(BUF+64)/256
        add hl,de
        ret

; Texture A -> L son debut dans TEXS.
TEXADR: add a,a
        ld l,a
        add a,a
        add a,a
        add a,a
        add a,l
        ld l,a
        ret

; Dessine la texture C dans la case A.
CELL:   call CELLADR
        ex de,hl
        ld a,c
        call TEXADR
        add a,3
        ld l,a
        ld h,TEXS/256
        ldi
        ldi
        ldi
        ret

; Toute la cale.
REDRAW: ld hl,GRID+1
        ld de,BUF+64+14
        ld c,ROWS
.row:   ld b,COLS
.cell:  ld a,(hl)
        inc l
        push hl
        call TEXADR
        add a,3
        ld l,a
        ld h,TEXS/256
        ld a,(hl)
        ld (de),a
        inc l
        inc de
        ld a,(hl)
        ld (de),a
        inc l
        inc de
        ld a,(hl)
        ld (de),a
        inc de
        pop hl
        bit 0,b
        jr z,.odd
        TICK
.odd:   djnz .cell
        inc l
        inc l
        inc l
        inc l
        ex de,hl
        push bc
        ld bc,28
        add hl,bc
        pop bc
        ex de,hl
        dec c
        jr nz,.row
        ret

; Le chariot, le cable et le colis, par-dessus BUF.
DRAWLOAD: ld iy,UNDO
        ld a,(CLR)
        ld hl,OVER
        or (hl)
        ld hl,DONE
        or (hl)
        ret nz
        ld a,(POS)              ; chariot au-dessus de la colonne du milieu
        inc a
        and 15
        call CELLADR
        ld de,65472             ; -64
        add hl,de
        ld b,3
.cart:  ld a,3CH
        call PUTU
        inc hl
        djnz .cart
        dec hl
        dec hl

        ld a,(POS)              ; cable jusqu'a la premiere case du milieu
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b,a
        push hl
        call SHAPE
.top:   ld a,(hl)
        cp 1
        jr z,.cable
        inc hl
        inc a
        jr nz,.top
        inc b
.cable: pop hl
        inc b
        jr .into
.link:  ld de,64
        add hl,de
        ld a,15H
        call PUTU
.into:  djnz .link
        TICK

        ld a,(PIECE)            ; HL texture, a la bonne hauteur
        inc a
        call TEXADR
        ld b,a
        ld a,(LAG)
        add a,a
        ld c,a
        add a,a
        add a,c
        add a,b
        ld c,a                  ; C moitie haute, C+3 moitie basse
        call SHAPE
.cell:  ld a,(hl)
        cp 255
        ret z
        inc hl
        push hl
        ld hl,POS
        add a,(hl)
        call CELLADR
        push hl
        ld a,c
        add a,3
        ld e,a
        call PUT3
        pop hl
        ld a,(LAG)
        or a
        jr z,.whole
        ld de,65472
        add hl,de
        ld e,c
        call PUT3
.whole:
        TICK
        pop hl
        jr .cell

PUT3:   ld d,TEXS/256
        ld b,3
.l:     ld a,(de)
        call PUTU
        inc de
        inc hl
        djnz .l
        ret

; Ajoute les points A en HL et note l'ancien octet. Garde BC, DE, HL.
PUTU:   ld (iy+0),l
        ld (iy+1),h
        push bc
        ld b,(hl)
        ld (iy+2),b
        or b
        ld (hl),a
        pop bc
        inc iy
        inc iy
        inc iy
        ret

; Defait DRAWLOAD, a rebours.
ERASE:  ld c,0
.l:     push iy
        pop hl
        ld a,l
        or a
        ret z
        dec iy
        dec iy
        dec iy
        ld l,(iy+0)
        ld h,(iy+1)
        ld a,(iy+2)
        ld (hl),a
        inc c
        ld a,c
        and 3
        jr nz,.l
        TICK
        jr .l

BLIT:   ld hl,BUF
        ld de,VIDEO
        ld bc,1024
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

; La mer, de part et d'autre de la coque.
SEA:    ld hl,PHASE
        inc (hl)
        ld a,(hl)
        and 7
        ld e,a
        ld d,0
        ld hl,WAVES
        add hl,de
        push hl
        ld de,BUF+15*64
        ld bc,13
        ldir
        pop hl
        ld de,BUF+15*64+51
        ld bc,13
        ldir
        ret

; Sur la page de titre, la mer va d'un bord a l'autre.
SEALINE: ld hl,BUF+15*64
        ld de,BUF+15*64+8
        ld bc,56
        ldir
        ld hl,BUF+15*64
        ld de,VIDEO+15*64
        ld bc,64
        ldir
        ret

CLEAR:  ld hl,BUF
        ld de,BUF+1
        ld bc,1023
        ld (hl),80H
        ldir
        ret

; Tout le decor d'une partie.
DRAWALL: call CLEAR
        ld hl,BUF+13            ; le rail de la grue
        ld b,38
.rail:  ld (hl),83H
        inc hl
        djnz .rail
        ld hl,BUF+64+13         ; les flancs
        ld de,37
        ld b,ROWS
.side:  ld (hl),0BFH
        add hl,de
        ld (hl),0BFH
        ld de,27
        add hl,de
        ld de,37
        djnz .side
        ld (hl),8BH             ; la quille
        inc hl
        ld b,36
.keel:  ld (hl),8FH
        inc hl
        djnz .keel
        ld (hl),87H
        call SEA
        ld ix,PANELS
        call WORDS
        call SHOWBEST
        call SHOWSCORE
        call SHOWRANKS
        ld hl,BUF+9*64
        ld a,(VOYAGE)
        call PUT2
        call SHOWNEXT
        call SETLIST
        call DRAWBOAT
        jp REDRAW

; Textes : adresse, texte, jusqu'a une adresse nulle.
WORDS:  ld l,(ix+0)
        ld h,(ix+1)
        ld a,h
        or l
        ret z
        ld e,(ix+2)
        ld d,(ix+3)
        ld bc,4
        add ix,bc
        call PUTSW
        jr WORDS

; Le colis suivant, a droite.
SHOWNEXT: ld hl,BUF+2*64+53
        ld c,2
.clr:   ld b,9
.c:     ld (hl),80H
        inc hl
        djnz .c
        ld de,55
        add hl,de
        dec c
        jr nz,.clr
        TICK
        ld a,(PIECE)
        push af
        ld a,(NEXT)
        ld (PIECE),a
        inc a
        ld c,a
        call WIDE               ; couche s'il ne tient pas sur deux rangs
        call SHAPEA
.cell:  ld a,(hl)
        cp 255
        jr z,.done
        inc hl
        push hl
        cp 16                   ; rang, puis colonne x 3
        ld de,BUF+2*64+53
        jr c,.row
        sub 16
        ld de,BUF+3*64+53
.row:   ld l,a
        add a,a
        add a,l
        add a,e
        ld e,a
        ld a,c
        call TEXADR
        add a,3
        ld l,a
        ld h,TEXS/256
        push bc
        ld bc,3
        ldir
        pop bc
        TICK
        pop hl
        jr .cell
.done:  pop af
        ld (PIECE),a
        ret

; Orientation du colis (PIECE) qui tient sur deux rangs -> A.
WIDE:   ld a,(PIECE)
        ld e,a
        ld d,0
        ld hl,LYING
        add hl,de
        ld a,(hl)
        ret

; ======================================================================
; TITRE
; ======================================================================
; Le mot CALE est bati avec les textures des colis.
DRAWTITLE: call CLEAR
        ld hl,LOGO
        ld de,BUF+64+3
.row:   ld a,(hl)
        cp 255
        jr z,.words
        ld b,20
.cell:  ld a,(hl)
        inc hl
        sub '0'
        push hl
        call TEXADR
        add a,3
        ld l,a
        ld h,TEXS/256
        push bc
        ld bc,3
        ldir
        pop bc
        pop hl
        djnz .cell
        inc de
        inc de
        inc de
        inc de
        jr .row
.words: ld ix,TITLEW
        call WORDS
        ld hl,BUF+11
        call PUTSCORE
        ld hl,BUF+57
        ld de,BEST+2
        call PUT6
        call SEA
        call SEALINE
        jp BLIT

; ======================================================================
; SCORE ET TEXTES
; ======================================================================
; BC en decimal code : ajoute au score.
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
SHOWSCORE: ld hl,BUF+3*64
PUTSCORE: ld de,SCORE+2
        jr PUT6

SHOWBEST: ld hl,BUF+6*64
        ld de,BEST+2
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

SHOWRANKS: ld a,(RANKS)
        add a,'0'
        cp '9'+1                ; dix au plus : 7 + 3
        jr c,.ok
        ld a,'0'+GOAL
.ok:    ld (BUF+12*64),a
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

; Hasard : A, sur 65535 valeurs.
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
; DEMONSTRATION : LA MACHINE JOUE
; ======================================================================
; Rend dans A les touches qu'un joueur tiendrait.
ROBOT:  ld a,(CLR)
        or a
        ld a,0
        ret nz
        ld a,(ASTEP)
        cp 52                   ; 4 orientations x 13 colonnes
        jr nc,.act
        call THINK
        exx                     ; tant qu'il reste du temps dans l'image
        ld a,b
        sub 8                   ; le temps passe entre deux TICK
        ld b,a
        exx
        cp 155
        jr nc,ROBOT
        xor a
        ret
.act:   ld a,(FRAME)            ; un geste toutes les quatre images
        and 3
        ld a,0
        ret nz
        ld hl,ATRY
        inc (hl)
        ld a,(hl)
        cp 24
        jr nc,.drop
        ld a,(ROT)
        ld hl,AROT
        cp (hl)
        ld a,8
        ret nz
        ld a,(POS)
        and 15
        ld hl,ACOL
        cp (hl)
        jr z,.drop
        ld a,40H
        ret c
        ld a,20H
        ret
.drop:  ld a,80H
        ret

; Note un placement possible : chute simulee, puis voisinage de chaque case.
THINK:  ld a,(ASTEP)
        cp 52
        ret nc
        inc a
        ld (ASTEP),a
        ld a,(ACR)
        call SHAPEA
        ld (ASHAPE),hl
        ld a,(POS)
        and 0F0H
        ld b,a
        ld a,(ACC)
        or b
        ld b,a
        call FITS
        jp nz,.skip
.fall:  ld a,b
        add a,16
        ld b,a
        ld hl,(ASHAPE)
        call FITS
        push af
        TICK
        pop af
        jr z,.fall
        ld a,b
        sub 16
        ld (APOS),a
        ld a,255                ; les cases du colis lui-meme
        call MARK
        ld iy,0                 ; IY la note
        ld hl,(ASHAPE)
.cell:  ld a,(hl)
        cp 255
        jr z,.rows
        push hl
        ld hl,APOS
        add a,(hl)
        ld l,a
        ld h,GRID/256
        rrca                    ; plus c'est bas, mieux c'est
        rrca
        rrca
        and 1EH
        ld e,a
        ld d,0
        add iy,de
        ld a,l
        ld c,a
        add a,16
        ld l,a
        ld a,(hl)
        ld de,65522             ; un trou dessous : -14
        or a
        jr z,.under
        ld de,0
        inc a
        jr z,.under
        ld e,3
.under: add iy,de
        TICK
        ld l,c
        dec l
        call BESIDE
        inc l
        inc l
        call BESIDE
        TICK
        pop hl
        inc hl
        jr .cell

.rows:  ld a,(APOS)             ; rangs completes
        and 0F0H
        ld l,a
        ld h,GRID/256
        ld c,3
.row:   ld a,l
        cp ROWS*16
        jr nc,.lean
        push hl
        ld b,COLS
.full:  inc l
        ld a,(hl)
        or a
        jr z,.hole
        djnz .full
        ld de,24
        add iy,de
.hole:
        TICK
        pop hl
        ld a,l
        add a,16
        ld l,a
        dec c
        jr nz,.row

.lean:  xor a
        call MARK
        ld a,(LIST)             ; charger plutot du cote leger
        ld b,a
        ld a,(ACC)
        sub 6
        xor b
        rla
        jr c,.light
        ld a,b
        bit 7,a
        jr z,.abs
        neg
.abs:   add a,a
        add a,a
        neg
        ld e,a
        ld d,255
        or a
        jr z,.light
        add iy,de
.light: push iy
        pop hl
        ld de,8000H             ; compare avec signe
        add hl,de
        ex de,hl
        ld hl,(ABEST)
        ld bc,8000H
        add hl,bc
        or a
        sbc hl,de
        jr nc,.skip
        push iy
        pop hl
        ld (ABEST),hl
        ld a,(ACR)
        ld (AROT),a
        ld a,(ACC)
        ld (ACOL),a
.skip:  ld hl,ACC
        inc (hl)
        ld a,(hl)
        cp 13
        ret c
        ld (hl),0
        ld hl,ACR
        inc (hl)
        ld a,(PIECE)            ; les orientations identiques sont ignorees
        ld e,a
        ld d,0
        push hl
        ld hl,TURNS
        add hl,de
        ld a,(hl)
        pop hl
        cp (hl)
        ret nz
        ld a,52
        ld (ASTEP),a
        ret

; Un voisin en HL, bord ou colis : +2.
BESIDE: ld a,(hl)
        or a
        ret z
        inc a
        ret z
        inc iy
        inc iy
        ret

; Ecrit A dans les cases du colis pose en APOS.
MARK:   ld c,a
        ld hl,(ASHAPE)
        ld d,GRID/256
.l:     ld a,(hl)
        cp 255
        ret z
        push hl
        ld hl,APOS
        add a,(hl)
        pop hl
        ld e,a
        ld a,c
        ld (de),a
        inc hl
        jr .l

; ======================================================================
; SON
; ======================================================================
; Bruitage HL, de priorite A. Un son plus important n'est pas coupe.
SAY:    push bc
        ld b,a
        ld a,(PRIO)
        cp b
        jr z,.start
        jr nc,.no
.start: ld a,b
        ld (PRIO),a
        ld (SPTR),hl
        xor a
        ld (SCNT),a
.no:    pop bc
        ret

; Une fois par image : duree, pas, bruit ; duree nulle a la fin.
SOUND:  ld a,(PRIO)
        or a
        jr z,MUSIC
        ld hl,SCNT
        ld a,(hl)
        or a
        jr z,.next
        dec (hl)
        ret nz
.next:  ld hl,(SPTR)
        ld a,(hl)
        or a
        jr z,.end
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
.end:   call QUIET

; Le chant de travail, quand rien d'autre ne sonne.
MUSIC:  ld a,(MUSON)
        or a
        jr z,.mute
        ld hl,MCNT
        dec (hl)
        jr nz,.play
        ld hl,(MPTR)
        ld a,(hl)
        or a
        jr nz,.read
        ld hl,GTUNE
        ld a,(hl)
.read:  ld (MCNT),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (MPTR),hl
        ld (MSTEP),de
.play:  ld a,(MCNT)             ; la derniere image detache la note
        dec a
        jr z,.mute
        ld hl,(MSTEP)
        ld a,h
        or l
        jr z,.mute
        push hl
        exx
        pop de
        ld c,3
        exx
        ret
.mute:  exx
        ld c,0
        exx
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

; Attend A passages.
PAUSEB: exx
        ld b,a
        exx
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
; Les deux ondes sont envoyees tour a tour, 12 700 fois par seconde. Au titre
; et en demonstration, une touche coupe la note.
PLAY:   push hl
        ld hl,ANYKEY
        ld a,(LISTEN)
        or a
        jr nz,.ear
        ld hl,LISTEN            ; vaut 0 : rien a entendre
.ear:   ld (.key+1),hl          ; l'adresse que lit la boucle
        pop hl
        ld a,(hl)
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
        ld hl,0                 ; duree x 634 passages
        ld bc,634
.mul:   add hl,bc
        dec a
        jr nz,.mul
        ld b,h
        ld c,l
        ld hl,0
.l:     add hl,de               ; 140 cycles par passage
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
.key:   ld a,(ANYKEY)
        or a
        jr nz,.cut
        ld a,b
        or c
        jr nz,.l
.cut:   xor a
        out (0FFH),a            ; silence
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
; TEXTURES CALCULEES AU DEPART
; ======================================================================
; Pour chacune, trois hauteurs de 6 octets : moitie haute, moitie basse.
; Un octet graphique tient trois lignes de deux bits, la premiere en bas.
TEXTURES: ld hl,PATTERNS
        ld de,TEXS
        ld c,TEXN
.tex:   push bc
        ld b,3                  ; pose : rien dans la case du dessus
.a:     ld a,80H
        ld (de),a
        inc de
        djnz .a
        push hl
        ld bc,3
        ldir
        pop hl
        ld b,2                  ; un point plus haut, puis deux
.lag:   push bc
        push hl
        ld c,3                  ; moitie haute
.up:    ld a,(hl)
        inc hl
        and 3FH
        bit 1,b
        jr nz,.up1
        and 0FH                 ; deux lignes depassent
        add a,a
        add a,a
        jr .put
.up1:   and 3                   ; une ligne depasse
        rlca
        rlca
        rlca
        rlca
.put:   or 80H
        ld (de),a
        inc de
        dec c
        jr nz,.up
        pop hl
        push hl
        ld c,3                  ; moitie basse
.low:   ld a,(hl)
        inc hl
        and 3FH
        rrca
        rrca
        bit 1,b
        jr nz,.low1
        and 0FH
        rrca
        rrca
        and 3
.low1:  and 0FH
        or 80H
        ld (de),a
        inc de
        dec c
        jr nz,.low
        pop hl
        pop bc
        djnz .lag
        inc hl
        inc hl
        inc hl
        pop bc
        dec c
        jr nz,.tex
        ret

; ======================================================================
; DONNEES
; ======================================================================
MASKS:  DB 1,2,4,8,16,32
PRICES: DW 0050H,0150H,0400H
SPEEDS: DB 20,17,14,12,10,8,7,6,5,4
SPEEDN  EQU 10

; Textures : trois octets graphiques. Les bits 0 et 1 sont la ligne du haut,
; 2 et 3 celle du milieu, 4 et 5 celle du bas.
PATTERNS:
        DB 080H,080H,080H       ; vide
        DB 0BEH,0BFH,0BDH       ; sac : coins ronds
        DB 0BFH,0B3H,09FH       ; malle : poignee
        DB 0B7H,0B3H,0BBH       ; poutre : bouts pleins
        DB 0BFH,0B3H,0BFH       ; caisse vide
        DB 095H,095H,095H       ; conteneur : tole ondulee
        DB 08FH,08FH,085H       ; moteur : bloc
        DB 099H,099H,099H       ; cordage : damier
        DB 0B7H,08CH,0BBH       ; berceau : croisillon
        DB 0A6H,099H,0A6H       ; lest : gravier
        DB 0BFH,0BFH,0BFH       ; sangle

; Huit colis, quatre orientations. Chaque case : rang x 16 + colonne.
PIECES: DB 01H,255,255,255,255,255,255,255              ; sac
        DB 01H,255,255,255,255,255,255,255
        DB 01H,255,255,255,255,255,255,255
        DB 01H,255,255,255,255,255,255,255
        DB 01H,02H,255,255,255,255,255,255              ; malle
        DB 01H,11H,255,255,255,255,255,255
        DB 01H,02H,255,255,255,255,255,255
        DB 01H,11H,255,255,255,255,255,255
        DB 10H,11H,12H,255,255,255,255,255              ; poutre
        DB 01H,11H,21H,255,255,255,255,255
        DB 10H,11H,12H,255,255,255,255,255
        DB 01H,11H,21H,255,255,255,255,255
        DB 00H,10H,11H,255,255,255,255,255              ; equerre
        DB 00H,01H,10H,255,255,255,255,255
        DB 00H,01H,11H,255,255,255,255,255
        DB 01H,10H,11H,255,255,255,255,255
        DB 00H,01H,02H,10H,11H,12H,255,255              ; conteneur
        DB 00H,01H,10H,11H,20H,21H,255,255
        DB 00H,01H,02H,10H,11H,12H,255,255
        DB 00H,01H,10H,11H,20H,21H,255,255
        DB 00H,01H,10H,11H,20H,255,255,255              ; moteur
        DB 00H,01H,02H,11H,12H,255,255,255
        DB 01H,10H,11H,20H,21H,255,255,255
        DB 00H,10H,11H,01H,12H,255,255,255
        DB 00H,01H,10H,11H,21H,255,255,255              ; cordage
        DB 01H,02H,10H,11H,12H,255,255,255
        DB 00H,10H,11H,20H,21H,255,255,255
        DB 00H,01H,02H,10H,11H,255,255,255
        DB 00H,02H,10H,11H,12H,255,255,255              ; berceau
        DB 00H,01H,10H,20H,21H,255,255,255
        DB 00H,01H,02H,10H,12H,255,255,255
        DB 00H,01H,11H,20H,21H,255,255,255
LYING:  DB 0,0,0,0,0,1,1,0
TURNS:  DB 1,2,2,4,2,4,4,4      ; orientations differentes

; Lest de chaque voyage, sur les trois rangs du fond.
LAYOUTN EQU 7
LAYOUTS: DB "............"
        DB "............"
        DB "............"
        DB "............"       ; deux tas aux bouts
        DB "............"
        DB "XX........XX"
        DB "............"       ; la carlingue
        DB "....XXXX...."
        DB "...XXXXXX..."
        DB "XX.........."       ; un tas a gauche : le navire part penche
        DB "XXX........."
        DB "XXXXX......."
        DB "X..X....X..X"       ; les epontilles
        DB "X..X....X..X"
        DB "X..X....X..X"
        DB ".........XXX"       ; un tas a droite
        DB "........XXXX"
        DB "......XXXXXX"
        DB ".X.X.XX.X.X."       ; le ratelier
        DB "............"
        DB "XXXX....XXXX"

; Le petit navire, par colonnes : bit 0 en haut, 6 lignes.
BOATCOL: DB 4,12,28,28,60,60,60,61,62,62,60,60,60,60,62,63,63,62,60,60,28,28,12,4

WAVES:  DB 0B0H,0B8H,0BCH,0BEH,0BDH,0BCH,0B4H,0B0H
        DB 0B0H,0B8H,0BCH,0BEH,0BDH,0BCH,0B4H,0B0H
        DB 0B0H,0B8H,0BCH,0BEH,0BDH,0BCH,0B4H,0B0H

LOGO:   DB "05550066600700008888"
        DB "50000600060700008000"
        DB "50000666660700008880"
        DB "50000600060700008000"
        DB "05550600060777708888"
        DB 255

TITLEW: DW BUF+0,TSCORE0
        DW BUF+25,TNAME0
        DW BUF+50,TBEST
        DW BUF+7*64+8,T1
        DW BUF+8*64+8,T2
        DW BUF+9*64+8,T3
        DW BUF+11*64+6,T4
        DW BUF+12*64+6,T5
        DW BUF+14*64+21,TSTART
        DW 0
TNAME0: DB "F O N D   D E",0
TSCORE0: DB "DERNIER",0
T1:     DB "CHAQUE RANG COMPLET EST ARRIME : IL EN FAUT HUIT",0
T2:     DB "TROP DE POIDS D'UN COTE, ET LES COLIS GLISSENT",0
T3:     DB "RANG ARRIME QUAND LE NAVIRE EST A PLAT : DOUBLE",0
T4:     DB "GAUCHE DROITE : DEPLACER   HAUT : TOURNER   BAS : VITE",0
T5:     DB "ESPACE : LACHER   P : PAUSE   M : MUSIQUE   BREAK : FIN",0
TSTART: DB "ESPACE POUR COMMENCER",0

PANELS: DW BUF,TNAME
        DW BUF+2*64,TSCORE
        DW BUF+5*64,TBEST
        DW BUF+8*64,TTRIP
        DW BUF+11*64,TRANKS
        DW BUF+12*64+1,TGOAL
        DW BUF+52,TNEXT
        DW BUF+7*64+52,TLIST
        DW 0
TNAME:  DB "FOND DE CALE",0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TTRIP:  DB "VOYAGE",0
TRANKS: DB "RANGS",0
TGOAL:  DB " SUR 8",0
TNEXT:  DB "SUIVANT",0
TLIST:  DB "EQUILIBRE",0
TFLAT:  DB "A PLAT     ",0
TLEAN:  DB "PENCHE     ",0
TDANGER: DB "CA GLISSE !",0
TRANK:  DB "ARRIME !    ",0
TDOUBLE: DB "A PLAT : X 2",0
TNOMSG: DB "            ",0
TDEMO:  DB "DEMO        ",0
TPAUSE: DB "   PAUSE   ",0
TBLANK: DB "                  ",0
TDEPART: DB "     VOYAGE       ",0
TLOST:  DB " LA CALE DEBORDE  ",0
TSAIL:  DB " BON VENT !       ",0

; Bruitages : images, pas de l'onde, bruit. FS et 1024 donnent la hauteur.
XMOVE:  DB 1
        DW 180*1024/FS
        DB 0,0
XTURN:  DB 1
        DW 330*1024/FS
        DB 0,1
        DW 440*1024/FS
        DB 0,0
XSLIDE: DB 1
        DW 150*1024/FS
        DB 0,1
        DW 110*1024/FS
        DB 0,1
        DW 140*1024/FS
        DB 0,1
        DW 95*1024/FS
        DB 0,0
XTHUD:  DB 1
        DW 0
        DB 3,2
        DW 70*1024/FS
        DB 0,1
        DW 55*1024/FS
        DB 0,0
XSTRAP: DB 2
        DW 392*1024/FS
        DB 0,2
        DW 440*1024/FS
        DB 0,2
        DW 523*1024/FS
        DB 0,2
        DW 587*1024/FS
        DB 0,2
        DW 698*1024/FS
        DB 0,3
        DW 784*1024/FS
        DB 0,0
XFLAT:  DB 2
        DW 784*1024/FS
        DB 0,2
        DW 587*1024/FS
        DB 0,2
        DW 784*1024/FS
        DB 0,4
        DW 1047*1024/FS
        DB 0,0

; Le chant de travail, original, en sol mineur, a six temps. Une croche dure
; E images.
E       EQU 7
SF3     EQU 174.6*1024/FS
SG3     EQU 196.0*1024/FS
SA3     EQU 220.0*1024/FS
SBB3    EQU 233.1*1024/FS
SC4     EQU 261.6*1024/FS
SD4     EQU 293.7*1024/FS
SEB4    EQU 311.1*1024/FS
SF4     EQU 349.2*1024/FS
SG4     EQU 392.0*1024/FS
SA4     EQU 440.0*1024/FS
SBB4    EQU 466.2*1024/FS
SC5     EQU 523.3*1024/FS
SD5     EQU 587.3*1024/FS
GTUNE:  DB 2*E
        DW SG4
        DB E
        DW SD4
        DB 2*E
        DW SG4
        DB E
        DW SA4
        DB 2*E
        DW SBB4
        DB E
        DW SA4
        DB 3*E
        DW SF4
        DB 2*E
        DW SG4
        DB E
        DW SBB4
        DB 2*E
        DW SD5
        DB E
        DW SC5
        DB 5*E
        DW SA4
        DB E
        DW 0
        DB E
        DW SBB4
        DB E
        DW SC5
        DB E
        DW SBB4
        DB 2*E
        DW SA4
        DB E
        DW SF4
        DB 2*E
        DW SD4
        DB E
        DW SF4
        DB 3*E
        DW SEB4
        DB E
        DW SF4
        DB E
        DW SG4
        DB E
        DW SA4
        DB 2*E
        DW SBB4
        DB E
        DW SA4
        DB 5*E
        DW SG4
        DB E
        DW 0
        DB 3*E
        DW SD4
        DB 2*E
        DW SBB3
        DB E
        DW SG3
        DB 3*E
        DW SC4
        DB 3*E
        DW SA3
        DB 2*E
        DW SBB3
        DB E
        DW SC4
        DB 2*E
        DW SD4
        DB E
        DW SF4
        DB 5*E
        DW SD4
        DB E
        DW 0
        DB 2*E
        DW SEB4
        DB E
        DW SD4
        DB 2*E
        DW SC4
        DB E
        DW SBB3
        DB 2*E
        DW SA3
        DB E
        DW SF3
        DB 3*E
        DW SA3
        DB E
        DW SG3
        DB E
        DW SA3
        DB E
        DW SBB3
        DB 2*E
        DW SA3
        DB E
        DW SF3
        DB 5*E
        DW SG3
        DB E
        DW 0
        DB 0

; Notes a deux voix : pas de l'onde a 12 672 passages par seconde.
NEB2    EQU 77.78*65536/12672
NF2     EQU 87.31*65536/12672
NG2     EQU 98.00*65536/12672
NBB2    EQU 116.5*65536/12672
NC3     EQU 130.8*65536/12672
ND3     EQU 146.8*65536/12672
ND4     EQU 293.7*65536/12672
NEB4    EQU 311.1*65536/12672
NF4     EQU 349.2*65536/12672
NG4     EQU 392.0*65536/12672
NA4     EQU 440.0*65536/12672
NBB4    EQU 466.2*65536/12672
NC5     EQU 523.3*65536/12672
ND5     EQU 587.3*65536/12672
NG5     EQU 784.0*65536/12672

; Le meme chant, plus lent, avec sa basse. En unites de 1/20 de seconde.
TUNE:   DB 8
        DW NG4,NG2
        DB 4
        DW ND4,NG2
        DB 8
        DW NG4,ND3
        DB 4
        DW NA4,ND3
        DB 8
        DW NBB4,NBB2
        DB 4
        DW NA4,NBB2
        DB 12
        DW NF4,NF2
        DB 8
        DW NG4,NEB2
        DB 4
        DW NBB4,NEB2
        DB 8
        DW ND5,NC3
        DB 4
        DW NC5,NC3
        DB 12
        DW NA4,ND3
        DB 12
        DW NA4,NF2
        DB 4
        DW NBB4,NG2
        DB 4
        DW NC5,NG2
        DB 4
        DW NBB4,NG2
        DB 8
        DW NA4,NF2
        DB 4
        DW NF4,NF2
        DB 8
        DW ND4,NBB2
        DB 4
        DW NF4,NBB2
        DB 12
        DW NEB4,NEB2
        DB 4
        DW NF4,NF2
        DB 4
        DW NG4,NF2
        DB 4
        DW NA4,NF2
        DB 8
        DW NBB4,ND3
        DB 4
        DW NA4,ND3
        DB 24
        DW NG4,NG2
        DB 0
JGO:    DB 3
        DW ND4,NG2
        DB 3
        DW NG4,NG2
        DB 3
        DW NA4,ND3
        DB 9
        DW NBB4,NG2
        DB 0
JROW:   DB 1
        DW NG4,NG2
        DB 1
        DW ND5,NG2
        DB 0
JSAIL:  DB 3
        DW ND5,NG2
        DB 3
        DW NBB4,NG2
        DB 3
        DW NC5,NF2
        DB 3
        DW NA4,ND3
        DB 6
        DW NBB4,NC3
        DB 10
        DW NG5,NG2
        DB 0
JOVER:  DB 5
        DW NBB4,NG2
        DB 5
        DW NA4,NF2
        DB 5
        DW NF4,NEB2
        DB 5
        DW NEB4,NC3
        DB 14
        DW ND4,NG2
        DB 0
PROGEND:

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG 7700H
VARS:
FULL:   DS ROWS                 ; 1 : rang complet
SEED:   DS 2
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3
VOYAGE: DS 1
RANKS:  DS 1
NFULL:  DS 1
FLAT:   DS 1
CLR:    DS 1                    ; sangle en cours : sa colonne
DONE:   DS 1
OVER:   DS 1
FRAME:  DS 1
PHASE:  DS 1
PIECE:  DS 1
NEXT:   DS 1
ROT:    DS 1
POS:    DS 1
LAG:    DS 1                    ; points qui restent a descendre a l'ecran
GCNT:   DS 1
SPEED:  DS 1                    ; images par rang
SLIPC:  DS 1
HELD:   DS 1                    ; fleche bas pas encore relachee
KEY:    DS 1
EDGE:   DS 1
REPEAT: DS 1
OLDM:   DS 1
LISTEN: DS 1                    ; 1 : une touche coupe la note
TORQUE: DS 2
LIST:   DS 1                    ; -5 a gauche, 5 a droite
MSGT:   DS 1
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2
ASTEP:  DS 1                    ; le robot : placements deja notes
ACR:    DS 1
ACC:    DS 1
APOS:   DS 1
AROT:   DS 1
ACOL:   DS 1
ATRY:   DS 1
ABEST:  DS 2
ASHAPE: DS 2
MUSON:  DS 1
MCNT:   DS 1
MPTR:   DS 2
MSTEP:  DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
SPARE:  DS 1
VAREND:
        END START
