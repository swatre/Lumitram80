; A PAS DE LOUP - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; La nuit, dans un labyrinthe de haies, un berger cherche ses agneaux egares.
; Un loup le cherche aussi, a l'oreille : courir fait du bruit. Le portail
; s'ouvre quand tous les agneaux sont retrouves ; il est au nord, sous la lune.
; Haut, bas : marcher. Gauche, droite : tourner. Espace, avec haut : courir.
; Espace et bas : demi-tour. ENTER : lancer un caillou, dont le bruit attire le loup. P : pause.
; BREAK : fin. Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/loup/dessins.py, puis
;             python jeux/outils/asm80.py jeux/loup/loup.asm LOUP
;
; PRINCIPES
; - La vue est un lancer de rayons, dans vue.asm. Le regard tourne librement :
;   1024 angles par tour, 0 a l'est, 256 au sud, 768 au nord.
; - Positions en 256es de case. MAP : 32 cases par rangee. Bit 7 : on n'y passe
;   pas. Bit 6 : portail, bit 0 : ouvert. Sinon, bits 0 a 2 : le chemin du loup
;   vers son but ; bits 3 a 5 : celui de la demonstration.
; - FLOOD calcule ces chemins par inondation depuis le but, un peu par image.
; - Le loup va ou il a entendu un bruit, ou vu le berger. Sinon il rode au
;   hasard, et suit parfois son odeur.
; - Une image dure un temps fixe, que CHECK mesure en passages de TICK. SOUND
;   avance a intervalles reguliers, plusieurs fois par image.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; ENTER, BREAK, fleches et barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; La memoire du BASIC est libre une fois le jeu lance.
SQUARE  EQU 4000H           ; quarts de carres, octets bas puis hauts
COLT    EQU 4400H           ; par colonne : angle, correction, distance vue
VARS    EQU 4500H
QUEUES  EQU 4600H           ; deux files de 256 octets
BUF     EQU 4800H           ; image en preparation, 16 rangees de 64
MAP     EQU 4C00H           ; le labyrinthe, 32 x 32
VLIST   EQU 4F00H           ; objets en vue
STACK   EQU 7FF0H

FS      EQU 3000            ; passages par seconde
IMAGE   EQU 300             ; passages par image, soit 10 images par seconde
BEAT    EQU 43              ; passages par pas de bruitage, soit 70 par seconde
TICKS   EQU 100             ; un trentieme de seconde, hors du jeu
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 900             ; duree en images, soit 90 secondes
NIGHTS  EQU 8

LAMBN   EQU 5
STONEN  EQU 5
SKIN    EQU 77              ; le berger garde cette distance des haies
WALKS   EQU 36              ; pas par image, en 256es de case
RUNS    EQU 68
BREATHS EQU 80

; Etats du loup.
PROWL   EQU 0               ; il rode
ALERT   EQU 1               ; il va voir d'ou vient un bruit
CHASE   EQU 2               ; il vous a vu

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

; Execute une fois, dans la zone de l'image, qui l'efface ensuite.
        ORG BUF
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
        ld (FIRST),a
        ld hl,DEMO1
        ld (WAITING),hl
        ld de,0                 ; quarts de carres : n x n / 4
        ld bc,0
        ld hl,SQUARE
.sq:    ld (hl),e
        inc h
        inc h
        ld (hl),d
        dec h
        dec h
        inc hl
        inc bc
        push hl
        ld h,b
        ld l,c
        srl h
        rr l
        add hl,de
        ex de,hl
        pop hl
        ld a,b
        cp 2
        jr nz,.sq
        ld ix,COLT              ; les colonnes, en miroir
        ld iy,COLT+63*4
        ld hl,COLA
        ld b,32
.cola:  ld a,(hl)
        ld (ix+0),a
        ld (ix+1),0FFH
        cpl
        ld (iy+0),a
        ld (iy+1),0
        set 5,l
        ld a,(hl)
        ld (ix+2),a
        ld (iy+2),a
        res 5,l
        inc l
        ld de,4
        add ix,de
        ld de,-4
        add iy,de
        djnz .cola
        jp TITLE

; La fin de la carte ne sert pas : des donnees y restent.
        ORG VLIST+3*(LAMBN+STONEN+1)
; Avant chaque nuit.
JCARD:
        DB 8
        DW NE4,NA2
        DB 8
        DW NA4,NE3
        DB 8
        DW NC5,NE3
        DB 8
        DW NB4,NE3
        DB 14
        DW NA4,NA2
        DB 0
; Le portail est passe.
JSAVED:
        DB 5
        DW NC5,NC3
        DB 5
        DW NE5,NG3
        DB 5
        DW NG5,NC4
        DB 8
        DW NE5,NG3
        DB 5
        DW NG5,NE4
        DB 16
        DW NA5,NF3
        DB 0
; Fin de partie.
JOVER:
        DB 9
        DW NE5,NA2
        DB 9
        DW NC5,NE3
        DB 9
        DW NB4,NGS3
        DB 9
        DW NGS4,NE3
        DB 22
        DW NA4,NA2
        DB 0
; Le jour se leve.
JDAWN:
        DB 7
        DW NC5,NC3
        DB 7
        DW NE5,NG3
        DB 7
        DW NG5,NC4
        DB 7
        DW NA5,NF3
        DB 7
        DW NG5,NC4
        DB 7
        DW NE5,NG3
        DB 7
        DW ND5,NG2
        DB 7
        DW NE5,ND3
        DB 7
        DW NF5,NB3
        DB 12
        DW NE5,NC3
        DB 6
        DW 0,0
        DB 7
        DW NG5,NE3
        DB 7
        DW NA5,NF3
        DB 7
        DW NG5,NG3
        DB 20
        DW NC5,NC3
        DB 0


; La demonstration : la direction C, ou une autre si le loup arrive de la.
; Rend A = C.
DODGE:  ld a,(SEES)
        or a
        ld a,c
        ret z
        ld a,(SDIR)
        xor 2
        cp c
        ld a,c
        ret nz
        ld b,3
.other: ld a,c
        inc a
        and 3
        ld c,a
        ld a,(PX+1)
        ld e,a
        ld a,(PY+1)
        call CELL
        ld a,c
        call MAZE__offset
        add hl,de
        ld a,(hl)
        or a
        ld a,c
        ret p
        djnz .other
        ret
LOWEND:

        ORG 5000H
        INCLUDE tables.asm
        INCLUDE vue.asm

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
        call PADS
        pop bc
        call WAITED
        jr .note
.wait:  ld b,30                 ; l'air est fini : un silence
.beat:  push bc
        call PADS
        ld b,10
.idle:  push bc
        ld a,TICKS//2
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

; Une touche ? Espace commence, gauche et droite changent de nuit, une autre
; remet l'attente a zero. Sinon C vingtiemes de seconde ont passe ; au bout du
; compte, la demonstration.
WAITED: ld a,(KEYS)
        and 80H
        jp nz,NEWGAME
        ld a,(ANYKEY)
        or a
        jr z,.none
        ld hl,DEMO1
        ld (WAITING),hl
        ld a,(KEYS)
        ld hl,FIRST             ; nuit 1, 3 ou 5
        bit 6,a
        jr nz,.up
        bit 5,a
        ret z
        ld a,(hl)
        sub 2
        jr nc,.set
        ld a,5
        jr .set
.up:    ld a,(hl)
        add a,2
        cp 6
        jr c,.set
        ld a,1
.set:   ld (hl),a
        push bc
        call SHOWFIRST
        call RELEASE
        pop bc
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
        xor a
        ld (ROUND),a
        ld a,3
        ld (LIVES),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl
        ld a,(DEMO)
        ld (LISTEN),a
        or a
        ld a,(FIRST)
        jr z,.from
        ld a,2
.from:  ld (NIGHT),a

NEWNIGHT: ld hl,(SEED)          ; la meme nuit apres un echec
        ld (NSEED),hl
AGAIN:  ld sp,STACK
        call QUIET
        ld hl,(NSEED)
        ld (SEED),hl
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        call SETUP
        call CARD
        ld a,1
        ld (HUDNEW),a
        call SYNC

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   ld hl,0
        ld (PASSED),hl
        ld hl,FRAME
        inc (hl)
        call RND
        xor a
        ld (LOUD),a
        call PLAYER
        call CHECK
        call FLOCK
        call THROWN
        call WOLF
        call CHECK
        ld ix,PATHW
        call FLOODING
        call CHECK
        call TRIG
        call VIEW
        call SCENE
        call CHECK
        call TELL
        call HUD
        ld a,60                 ; quinze rangees
        call BLITS
        ld hl,(PASSED)          ; pour les essais
        ld (SPENT),hl
.idle:
        TICK
        STIR
        ld b,16
.d:     djnz .d
        call CHECK
        ld hl,(PASSED)
        ld de,IMAGE
        or a
        sbc hl,de
        jr c,.idle

        ld a,(CAUGHT)
        or a
        jp nz,EATEN
        ld a,(HOME)
        or a
        jp nz,SAVED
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
.demo:  call DEMOKEY
        ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jp nz,MAIN
        jp TITLE
.quit:  call RECORD
        jp TITLE

; Le loup a saute.
EATEN:  call GAPE
        ld hl,XROAR
        ld a,9
        call SAY
        ld b,75
.roar:  push bc
        ld a,BEAT
        call PAUSEB
        call SOUND
        call DEMOKEY
        pop bc
        djnz .roar
        ld hl,LIVES
        dec (hl)
        jp nz,AGAIN
        ld a,(DEMO)
        or a
        jp nz,TITLE
        call RECORD
        call SCREEN
        ld b,5
        ld de,TOVER1
        call CENTRE
        ld b,7
        ld de,TOVER2
        call CENTRE
        ld b,10
        call SHOWSCORE
        ld hl,JOVER
        call PLAYALL
        ld a,60
        call FREEZE
        jp TITLE

; Le portail est passe. Prime de 500 points ; si le loup n'a rien vu, autant
; et un berger de plus.
SAVED:  call QUIET
        ld bc,500H
        call SCOREUP
        call SCREEN
        ld b,4
        ld de,TSAVED
        call CENTRE
        ld a,(SPOTTED)
        or a
        jr nz,.seen
        ld bc,500H
        call SCOREUP
        ld hl,LIVES
        ld a,(hl)
        cp 9
        jr nc,.many
        inc (hl)
.many:  ld b,6
        ld de,TUNSEEN
        call CENTRE
.seen:  ld b,9
        call SHOWSCORE
        ld hl,JSAVED
        call PLAYALL
        ld a,30
        call FREEZE
        ld hl,NIGHT
        inc (hl)
        ld a,(hl)
        cp NIGHTS+1
        jp c,NEWNIGHT
        ld (hl),1
        ld hl,ROUND
        inc (hl)
        call SCREEN
        ld ix,DAWNW
        call WORDS
        ld hl,JDAWN
        call PLAYALL
        ld a,60
        call FREEZE
        jp NEWNIGHT

; ======================================================================
; LE BERGER
; ======================================================================
PLAYER: ld a,(DEMO)
        or a
        jp nz,ROBOT
        ld a,(KEYS)
        ld b,a
        and 60H                 ; tourner, de plus en plus vite
        ld hl,TURN
        jr z,.still
        cp 60H
        jr z,.still
        ld a,(hl)
        add a,5
        cp 37
        jr c,.speed
        ld a,36
.speed: ld (hl),a
        ld e,a
        ld d,0
        ld hl,(HEAD)
        bit 6,b
        jr nz,.clock
        or a
        sbc hl,de
        jr .set
.clock: add hl,de
.set:   ld a,h
        and 3
        ld h,a
        ld (HEAD),hl
        jr .turned
.still: ld (hl),8
.turned: push bc
        call TRIG
        pop bc
        ld hl,OLDK              ; un caillou par appui
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        rra
        push bc
        call c,HURL
        pop bc
        ld a,b                  ; espace et bas : demi-tour
        and 90H
        ld hl,OLDT
        cp (hl)
        ld (hl),a
        jr z,.same
        cp 90H
        jr nz,.same
        ld hl,HEAD+1
        ld a,(hl)
        xor 2
        ld (hl),a
        jp TRIG
.same:
; Le souffle : 0 a 80. A bout de souffle, on marche le temps d'en reprendre.
        ld a,b
        and 18H
        jp z,.rest
        cp 18H
        jr z,.rest
        bit 4,b
        jr nz,.back
        bit 7,b
        jr z,.walk
        ld hl,BREATH
        ld a,(PUFFED)
        or a
        jr nz,.walk
        ld a,(hl)
        or a
        jr nz,.run
        ld a,1
        ld (PUFFED),a
        ld hl,TPUFF
        call SPEAK
        jr .walk
.run:   dec (hl)
        ld a,1
        ld (RUNNING),a
        ld a,8                  ; courir s'entend de loin
        ld (LOUD),a
        ld a,RUNS
        jr .go
.back:  call .air
        ld a,24
        call STRIDE
        ld a,2
        ld (LOUD),a
        ld a,1
        jr .move
.walk:  call .air
        ld a,2
        ld (LOUD),a
        ld a,WALKS
.go:    call STRIDE
        xor a
.move:  ld (REAR),a
        ld a,(STEP)
        ld d,a
        ld a,(COSH)
        ld e,a
        call MULB
        ld a,(COSG)
        ld de,PX
        ld c,0
        call SLIDE
        ld a,(STEP)
        ld d,a
        ld a,(SINH)
        ld e,a
        call MULB
        ld a,(SING)
        ld de,PY
        ld c,1
        jp SLIDE
.rest:  xor a
        ld (STEPS),a
        call .air
.air:   xor a
        ld (RUNNING),a
        ld hl,BREATH
        ld a,(hl)
        cp BREATHS
        jr nc,.full
        ld a,(FRAME)            ; un point toutes les deux images
        rra
        jr c,.full
        inc (hl)
.full:  ld a,(hl)
        cp 25
        ret c
        xor a
        ld (PUFFED),a
        ret

; Pas de A : le bruit des pieds, deux fois par case.
STRIDE: ld (STEP),a
        ld hl,STEPS
        add a,(hl)
        ld (hl),a
        ret p
        and 7FH
        ld (hl),a
        ld hl,XWALK
        ld a,(RUNNING)
        or a
        jr z,.soft
        ld hl,XRUN
.soft:  ld a,1
        jp SAY

; Deplace la coordonnee DE (axe C : 0 en X, 1 en Y) de H, vers le bas si A = 1.
SLIDE:  ld b,a
        push af
        call TOCK
        pop af
        ld a,(REAR)
        xor b
        ld b,a
        ld a,h
        ld l,a
        ld h,0
        push de
        ex de,hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ; HL : ou il est, DE : son pas
        ld a,b
        or a
        jr z,.plus
        or a
        sbc hl,de
        push hl
        ld de,-SKIN
        jr .test
.plus:  add hl,de
        push hl
        ld de,SKIN
.test:  add hl,de               ; H : la case devant
        ld a,c
        or a
        jr nz,.y
        ld b,h
        ld hl,(PY)
        ld de,-60
        add hl,de
        ld a,h
        ld e,b
        push hl
        call CELL
        ld a,(hl)
        pop hl
        or a
        jp m,.wall
        ld de,120
        add hl,de
        ld a,h
        ld e,b
        call CELL
        ld a,(hl)
        jr .last
.y:     ld b,h
        ld hl,(PX)
        ld de,-60
        add hl,de
        ld e,h
        ld a,b
        push hl
        call CELL
        ld a,(hl)
        pop hl
        or a
        jp m,.wall
        ld de,120
        add hl,de
        ld e,h
        ld a,b
        call CELL
        ld a,(hl)
.last:  or a
        jp m,.wall
        pop de
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret
.wall:  pop de
        pop hl
        cp 0C1H                 ; le portail ouvert
        ret nz
        ld a,1
        ld (HOME),a
        ret

; La demonstration : le berger suit le chemin de PATHR, d'un centre de case a
; l'autre, et son regard tourne avec lui.
ROBOT:  ld ix,PATHR
        call FLOODING
        call TRIG
        ld a,(RDIR)
        ld h,a
        ld l,0
        ld de,(HEAD)
        or a
        sbc hl,de
        ld a,h
        and 3
        ld h,a
        or l
        jr z,.ahead
        ld a,h
        cp 2
        jr nc,.left
        or a
        jr nz,.turnr
        ld a,l
        cp 48
        jr c,.done
.turnr: ld hl,48
        jr .turn
.left:  cp 3
        jr nz,.turnl
        ld a,l
        cp 208
        jr nc,.done
.turnl: ld hl,-48
.turn:  add hl,de
        ld a,h
        and 3
        ld h,a
        ld (HEAD),hl
        ret
.done:  ld a,(RDIR)
        ld h,a
        ld l,0
        ld (HEAD),hl
.ahead: ld a,(RGO)
        or a
        jr z,.think
        ld c,WALKS
        ld b,2
        ld a,(WSTATE)
        cp CHASE
        jr nz,.pace
        ld c,RUNS-10
        ld b,8
.pace:  ld a,b
        ld (LOUD),a
        ld a,c
        ld (RSPD),a
        call STRIDE
        ld ix,PX
        call RAIL
        push af
        ld a,(HOPEN)            ; passe le portail
        or a
        jr z,.in
        ld a,(PY+1)
        cp 1
        jr nz,.in
        ld a,(PY)
        cp SKIN+30
        jr nc,.in
        ld a,1
        ld (HOME),a
.in:    pop af
        ret nc
; Au centre d'une case : ou aller ?
.think: xor a
        ld (RGO),a
        ld a,(PATHR+FBUSY)
        ld hl,RWANT
        or (hl)
        jr nz,.wait
        ld a,(PX+1)
        ld e,a
        ld a,(PY+1)
        call CELL
        ld a,(hl)
        rra
        rra
        rra
        and 3
        ld c,a
        ld de,(PATHR+FGOAL)     ; devant le portail, tout droit
        or a
        sbc hl,de
        jr nz,.path
        ld a,(HOPEN)
        or a
        ret z
        ld c,3
.path:  call DODGE
        ld (RDIR),a
        ld a,1
        ld (RGO),a
        ret
.wait:  ld a,(PATHR+FBUSY)
        or a
        ret nz
        ld a,(RWANT)
        or a
        ret z
        xor a
        ld (RWANT),a
        ld a,(HOPEN)            ; prochain but : un agneau, ou le portail
        or a
        jr nz,.gate
        ld hl,LAMBS1
        ld b,LAMBN
.lamb:  ld a,(hl)
        or a
        jr nz,.this
        ld de,5
        add hl,de
        djnz .lamb
        ret
.this:  inc hl
        inc hl
        ld e,(hl)
        inc hl
        inc hl
        ld a,(hl)
        call CELL
        jr .flood
.gate:  ld a,(GATE)
        ld e,a
        ld a,1
        call CELL
.flood: ld ix,PATHR
        jp FLOODON

; ======================================================================
; AGNEAUX ET CAILLOUX
; ======================================================================
; Un agneau ou un caillou : etat, X et Y sur deux octets.
FLOCK:  ld hl,LAMBS1
        ld b,LAMBN
.l:     push hl
        push bc
        ld a,(hl)
        or a
        jr z,.next
        inc hl
        inc hl
        ld a,(PX+1)
        cp (hl)
        jr nz,.next
        inc hl
        inc hl
        ld a,(PY+1)
        cp (hl)
        jr nz,.next
        pop bc
        pop hl
        ld (hl),0
        jr FOUND
.next:  pop bc
        pop hl
        ld de,5
        add hl,de
        call TOCK
        djnz .l
; De temps en temps, un belement.
        ld hl,BLEATT
        dec (hl)
        ret nz
        call RND
        and 63
        add a,70
        ld (hl),a
        ld a,(FOUNDN)           ; ceux qu'on ramene attirent le loup
        or a
        jr z,.far
        call RND
        and 1
        jr z,.far
        ld a,7
        ld (LOUD),a
        ld hl,TBLEAT
        call SPEAK
        ld hl,XBLEAT
        ld a,3
        jp SAY
.far:   ld hl,LAMBS1            ; un agneau a portee de voix ?
        ld b,LAMBN
.f:     push hl
        push bc
        ld a,(hl)
        or a
        jr z,.fnext
        inc hl
        call HEARD
        jr c,.fnext
        pop bc
        pop hl
        ld hl,TBEE
        ld (EARW),hl
        ld hl,XBLEAT
        ld a,3
        jp SAY
.fnext: pop bc
        pop hl
        ld de,5
        add hl,de
        djnz .f
        ret

; Un agneau retrouve : 100 points par nuit.
FOUND:  ld hl,FOUNDN
        inc (hl)
        ld a,(NIGHT)
        ld b,a
.pay:   push bc
        ld bc,100H
        call SCOREUP
        pop bc
        djnz .pay
        ld a,1
        ld (RWANT),a
        ld a,(FOUNDN)
        ld hl,NEEDED
        cp (hl)
        jr nc,.open
        ld hl,TFOUND
        call SPEAK
        ld hl,XFOUND
        ld a,6
        jp SAY
.open:  ld a,(GATE)
        ld e,a
        xor a
        call CELL
        ld (hl),0C1H
        ld a,1
        ld (HOPEN),a
        ld a,12                 ; le portail grince
        ld (LOUD),a
        ld hl,TOPEN
        call SPEAK
        ld hl,XOPEN
        ld a,6
        jp SAY

; Lance un caillou devant soi.
HURL:   ld a,(FLYING)
        or a
        ret nz
        ld hl,PEBBLES
        ld b,STONEN
        ld de,5
.l:     ld a,(hl)
        or a
        jr z,.take
        add hl,de
        djnz .l
        ld hl,TEMPTY
        jp SPEAK
.take:  ld (hl),2
        inc hl
        ld (FLYER),hl
        ex de,hl
        ld hl,PX
        ld bc,4
        ldir
        ld a,12
        ld (FLYING),a
        ld hl,XTHROW
        ld a,2
        jp SAY

; Le caillou en l'air avance de quatre cinquiemes de case par image, puis retombe.
THROWN: ld a,(FLYING)
        or a
        jp z,.lying
        dec a
        ld (FLYING),a
        jr z,.land
        ld a,(FLYING)           ; la direction du lancer
        cp 11
        jr nz,.same
        ld a,(COSH)
        ld (FCOS),a
        ld a,(SINH)
        ld (FSIN),a
        ld a,(COSG)
        ld (FCSG),a
        ld a,(SING)
        ld (FSSG),a
.same:  ld a,(FCOS)
        ld d,170
        ld e,a
        call MULB
        ld c,h
        ld a,(FCSG)
        ld hl,(FLYER)
        call .move
        push hl
        ld a,(FSIN)
        ld d,170
        ld e,a
        call MULB
        ld c,h
        ld hl,(FLYER)
        inc hl
        inc hl
        ld a,(FSSG)
        call .move
        ld d,h
        pop bc                  ; B : colonne, D : rangee
        push hl
        push bc
        ld e,b
        ld a,d
        call CELL
        ld a,(hl)
        or a
        pop bc
        pop de
        jp m,.land
        ld hl,(FLYER)
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret
; HL : la coordonnee pointee, plus ou moins C.
.move:  ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld b,0
        or a
        jr nz,.minus
        add hl,bc
        ret
.minus: or a
        sbc hl,bc
        ret
.land:  xor a
        ld (FLYING),a
        ld hl,(FLYER)
        dec hl
        ld (hl),1
        inc hl
        inc hl
        ld a,(hl)
        ld (NOISEX),a
        inc hl
        inc hl
        ld a,(hl)
        ld (NOISEY),a
        ld a,10
        ld (CLATTER),a
        ld hl,XLAND
        ld a,3
        jp SAY
; Les cailloux au sol se ramassent en passant : lance contre une haie toute
; proche, un caillou fait du bruit et revient aussitot.
.lying: ld hl,PEBBLES
        ld b,STONEN
.p:     push hl
        push bc
        ld a,(hl)
        dec a
        jr nz,.next
        inc hl
        ld de,PX
        call .close
        jr nc,.next
        ld de,PY
        call .close
        jr nc,.next
        pop bc
        pop hl
        ld (hl),0
        ld hl,XPICK
        ld a,2
        jp SAY
.next:  pop bc
        pop hl
        ld de,5
        add hl,de
        call TOCK
        djnz .p
        ret
; Retenue si la coordonnee HL est a moins d'une demi-case de celle en DE.
.close: ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ex de,hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld de,128
        add hl,de
        ld a,h
        pop hl
        cp 1
        ret

; ======================================================================
; LE LOUP
; ======================================================================
WOLF:   call SIGHT
        call EARS
        ld a,(WWANT)            ; un nouveau but, des que l'inondation est libre
        or a
        jr z,.on
        ld a,(PATHW+FBUSY)
        or a
        jr nz,.on
        xor a
        ld (WWANT),a
        ld a,(WTX)
        ld e,a
        ld a,(WTY)
        call CELL
        ld ix,PATHW
        call FLOODON
.on:    ld hl,WREST             ; il flaire
        ld a,(hl)
        or a
        jr z,.go
        dec (hl)
        ret
.go:    ld a,(WGO)
        or a
        jr z,.choose
        ld a,(WSTATE)           ; sa vitesse
        ld hl,WSPEEDS
        call ADDA
        ld a,(hl)
        ld (WSPD),a
        ld hl,WSTEPS
        add a,(hl)
        ld (hl),a
        jp p,.quiet
        and 7FH
        ld (hl),a
        call PAWS
.quiet: ld ix,WX
        call RAIL
        push af
        call BITE
        pop af
        ret nc
; Au centre d'une case.
.choose: xor a
        ld (WGO),a
        ld a,(SEES)
        or a
        jr z,.blind
        ld a,(SDIR)
        cp 4                    ; dans la meme case
        ret z
        jr .take
.blind: ld a,(WX+1)
        ld e,a
        ld a,(WY+1)
        call CELL
        ld de,(PATHW+FGOAL)
        ld c,(hl)
        or a
        sbc hl,de
        jr nz,.path
        ld a,(PATHW+FBUSY)      ; arrive : un autre but, ou il l'attend
        ld hl,WWANT
        or (hl)
        ret nz
        ld a,(WSTATE)
        or a
        jr z,.roam
        ld a,13
        ld (WREST),a
        xor a
        ld (WSTATE),a
.roam:  call NODE               ; au hasard, ou vers une odeur
        call RND
        and 31
        ld hl,NIGHT
        cp (hl)
        jr nc,.far
        ld a,(PX+1)
        ld d,a
        ld a,(PY+1)
        ld e,a
.far:   ld a,d
        ld (WTX),a
        ld a,e
        ld (WTY),a
        ld a,1
        ld (WWANT),a
        ret
.path:  add hl,de               ; le chemin n'est pas encore calcule ici ?
        ld a,c
        and 3
        ld c,a
        call MAZE__offset
        add hl,de
        ld a,(hl)
        or a
        ret m
        ld a,c
.take:  ld (WDIR),a
        ld a,1
        ld (WGO),a
        ret

; Le loup voit-il le berger ? Dans la meme rangee ou colonne, sans haie entre
; eux, a sept cases au plus. S'il rode, il ne voit que devant lui.
SIGHT:  call TOCK
        xor a
        ld (SEES),a
        ld a,(WX+1)
        ld b,a
        ld a,(PX+1)
        sub b
        ld d,a
        ld a,(WY+1)
        ld c,a
        ld a,(PY+1)
        sub c
        ld e,a
        or d
        jr z,.same
        ld a,d
        or a
        jr z,.column
        ld a,e
        or a
        jp nz,.lost
        ld e,0                  ; a l'est
        ld a,d
        ld hl,1
        or a
        jp p,.line
        neg
        ld e,2
        ld hl,-1
        jr .line
.column: ld a,e
        ld e,1                  ; au sud
        ld hl,32
        or a
        jp p,.line
        neg
        ld e,3
        ld hl,-32
.line:  cp 8
        jr nc,.lost
        ld d,a
        ld a,(WSTATE)
        cp CHASE
        jr z,.walls
        ld a,(WDIR)
        cp e
        jr z,.walls
        ld a,d
        cp 2
        jr nc,.lost
.walls: ld a,e
        ld (SDIR),a
        push hl
        push de
        ld e,b
        ld a,c
        call CELL
        pop bc                  ; B : cases a franchir
        pop de
.step:  add hl,de
        ld a,(hl)
        or a
        jp m,.lost
        djnz .step
        jr .seen
.same:  ld a,4
        ld (SDIR),a
.seen:  ld a,1
        ld (SEES),a
        ld (SPOTTED),a
        xor a
        ld (WREST),a
        ld hl,WSTATE
        ld a,(hl)
        ld (hl),CHASE
        cp CHASE
        jr z,.turn
        ld hl,TSEEN
        call SPEAK
        ld hl,XGROWL
        ld a,7
        call SAY
.turn:  ld a,(SDIR)             ; demi-tour sur place
        ld b,a
        ld a,(WDIR)
        xor 2
        cp b
        ret nz
        ld (WDIR),a
        ret
; Perdu de vue : il va ou il l'a vu disparaitre.
.lost:  ld hl,WSTATE
        ld a,(hl)
        cp CHASE
        ret nz
        ld (hl),ALERT
        ld a,(PX+1)
        ld (WTX),a
        ld a,(PY+1)
        ld (WTY),a
        ld a,1
        ld (WWANT),a
        ret

; Le loup entend-il quelque chose ? LOUD : portee du bruit du berger, CLATTER :
; celle d'un caillou qui vient de tomber.
EARS:   ld a,(WSTATE)
        cp CHASE
        ret z
        ld hl,CLATTER
        ld a,(hl)
        or a
        jr z,.steps
        ld (hl),0
        ld b,a
        ld a,(NOISEX)
        ld d,a
        ld a,(NOISEY)
        ld e,a
        jr .near
.steps: ld a,(LOUD)
        or a
        ret z
        ld b,a
        ld a,(PX+1)
        ld d,a
        ld a,(PY+1)
        ld e,a
.near:  call WOLFGAP
        cp b
        ret nc
        ld a,(WTX)              ; il y va deja
        cp d
        jr nz,.new
        ld a,(WTY)
        cp e
        jr nz,.new
        ld a,(WSTATE)
        or a
        ret nz
.new:   ld a,d
        ld (WTX),a
        ld a,e
        ld (WTY),a
        ld a,1
        ld (WWANT),a
        xor a
        ld (WREST),a
        ld hl,WSTATE
        ld a,(hl)
        or a
        ret nz
        ld (hl),ALERT
        ld a,(MSGT)
        or a
        ld hl,THEARS
        call z,SPEAK
        ld hl,XHOWL
        ld a,5
        jp SAY

; Distance A, a vol d'oiseau, du loup a la case D, E : le plus grand ecart plus
; la moitie de l'autre.
WOLFGAP: ld a,(WX+1)
        ld h,a
        ld a,(WY+1)
        ld l,a
; De la case H, L a la case D, E. Change H, L.
GAPS:   ld a,h
        sub d
        jr nc,.x
        neg
.x:     ld h,a
        ld a,l
        sub e
        jr nc,.y
        neg
.y:     cp h
        jr nc,.big
        ld l,a
        ld a,h
        ld h,l
.big:   srl h
        add a,h
        ret

; Le berger entend un bruit en HL (X, Y) s'il est proche : EARN sa force, EARA
; sa direction. Retenue sinon.
HEARD:  ld de,TX
        ld bc,4
        ldir
        ld a,(PX+1)
        ld h,a
        ld a,(PY+1)
        ld l,a
        ld a,(TX+1)
        ld d,a
        ld a,(TY+1)
        ld e,a
        call GAPS
        cp 8
        ccf
        ret c
        ld b,1
        cp 5
        jr nc,.force
        inc b
        cp 3
        jr nc,.force
        inc b
.force: ld a,b
        ld (EARN),a
        call AIM
        ret c
        ld hl,(LAT)
        ld de,(DEP)
        ld b,5EH                ; a droite
        bit 7,h
        jr z,.r
        ld b,5DH                ; a gauche
        call .neg
.r:     ld c,5BH                ; devant
        ex de,hl
        bit 7,h
        jr z,.f
        ld c,5CH                ; derriere
        call .neg
.f:     or a                    ; HL : profondeur, DE : ecart
        sbc hl,de
        ld a,c
        jr nc,.way
        ld a,b
.way:   ld (EARA),a
        ld a,8
        ld (EART),a
        or a
        ret
.neg:   push de
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        pop de
        ret

; Les pas du loup : plus il est pres, plus ils sont longs et graves.
PAWS:   ld hl,WX
        call HEARD
        ret c
        ld hl,TPAWS
        ld (EARW),hl
        ld a,(EARN)
        ld hl,XPAW1
        dec a
        jr z,.say
        ld hl,XPAW2
        dec a
        jr z,.say
        ld hl,XPAW3
.say:   ld a,4
        jp SAY

; Assez pres pour mordre ?
BITE:   ld hl,(WX)
        ld de,(PX)
        call .near
        ret nc
        ld hl,(WY)
        ld de,(PY)
        call .near
        ret nc
        ld a,1
        ld (CAUGHT),a
        ret
.near:  or a
        sbc hl,de
        ld de,140
        add hl,de
        ld a,h
        dec a
        jr z,.edge
        inc a
        jr z,.yes
        or a
        ret
.edge:  ld a,l
        cp 24
        ret
.yes:   scf
        ret

; Avance le marcheur IX (X, Y, direction, pas) sur l'axe des cases. Retenue
; s'il atteint un centre.
RAIL:   ld a,(ix+4)
        rra
        jr c,.y
        ld l,(ix+0)
        ld h,(ix+1)
        jr .got
.y:     ld l,(ix+2)
        ld h,(ix+3)
.got:   ld e,(ix+5)
        ld d,0
        bit 1,(ix+4)
        jr nz,.minus
        ld bc,128
        push hl
        add hl,bc
        ld a,h
        pop hl
        add hl,de
        push hl
        add hl,bc
        cp h
        ld a,h
        pop hl
        jr z,.on
        dec a
        jr .centre
.minus: ld bc,127
        push hl
        add hl,bc
        ld a,h
        pop hl
        or a
        sbc hl,de
        push hl
        add hl,bc
        cp h
        ld a,h
        pop hl
        jr z,.on
.centre: ld h,a
        ld l,80H
        call .put
        scf
        ret
.on:    call .put
        or a
        ret
.put:   bit 0,(ix+4)
        jr nz,.py
        ld (ix+0),l
        ld (ix+1),h
        ret
.py:    ld (ix+2),l
        ld (ix+3),h
        ret

; ======================================================================
; INONDATION
; ======================================================================
; Un chemin IX : occupe, tete et queue de sa file, marque, but, bits a garder,
; page de la file, puis ce qu'on ecrit selon la direction, marque a part.
FBUSY   EQU 0
FHEAD   EQU 1
FTAIL   EQU 2
FMARK   EQU 3
FGOAL   EQU 4
FKEEP   EQU 6
FBIT    EQU 7
FPAGE   EQU 8
FONE    EQU 9               ; poids de la direction

; Inonde depuis la case d'adresse HL.
FLOODON: ld (ix+FGOAL),l
        ld (ix+FGOAL+1),h
        ld a,(ix+FMARK)         ; la marque s'inverse a chaque fois
        xor (ix+FBIT)
        ld (ix+FMARK),a
        ld a,(hl)
        and (ix+FKEEP)
        or (ix+FMARK)
        ld (hl),a
        ex de,hl
        ld h,(ix+FPAGE)
        ld l,0
        ld (hl),e
        inc l
        ld (hl),d
        ld (ix+FHEAD),0
        ld (ix+FTAIL),2
        ld (ix+FBUSY),1
        ret

; Avance de quelques cases.
FLOODING: ld a,(ix+FBUSY)
        or a
        ret z
        ld b,30
.cell:  push bc
        TICK
        ld l,(ix+FHEAD)
        ld a,l
        cp (ix+FTAIL)
        jr z,.dry
        ld h,(ix+FPAGE)
        ld e,(hl)
        inc l
        ld d,(hl)
        inc l
        ld (ix+FHEAD),l
        ex de,hl
        inc hl                  ; a l'est : on en revient par l'ouest
        ld c,2
        call .side
        dec hl
        dec hl
        ld c,0
        call .side
        ld de,33
        add hl,de
        ld c,3
        call .side
        TICK
        ld de,-64
        add hl,de
        ld c,1
        call .side
        pop bc
        djnz .cell
        ret
.dry:   pop bc
        ld (ix+FBUSY),0
        ret
.side:  ld a,(hl)
        or a
        ret m
        xor (ix+FMARK)
        and (ix+FBIT)
        ret z                   ; deja vue
        ld a,(ix+FONE)          ; direction x poids
        dec a
        ld a,c
        jr z,.one
        add a,a
        add a,a
        add a,a
.one:   ld c,a
        ld a,(hl)
        and (ix+FKEEP)
        or (ix+FMARK)
        or c
        ld (hl),a
        ex de,hl
        ld h,(ix+FPAGE)
        ld l,(ix+FTAIL)
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld (ix+FTAIL),l
        ex de,hl
        ret

; ======================================================================
; PREPARER LA NUIT
; ======================================================================
SETUP:  ld a,(NIGHT)
        dec a
        ld hl,SIZES
        call ADDA
        ld a,(hl)
        ld (SIZE),a
        srl a
        ld (HALF),a
        ld a,(NIGHT)
        dec a
        ld hl,HERDS
        call ADDA
        ld a,(hl)
        ld (NEEDED),a
        ld a,(ROUND)            ; un tour de plus, un loup plus vif
        add a,a
        add a,a
        ld b,a
        ld a,(NIGHT)
        dec a
        add a,b
        cp 13
        jr c,.fast
        ld a,12
.fast:  ld b,a
        add a,a
        ld c,a
        add a,18
        ld (WSPEEDS),a          ; en maraude
        ld a,c
        add a,b
        add a,26
        ld (WSPEEDS+1),a        ; vers un bruit
        add a,4
        ld (WSPEEDS+2),a        ; en chasse : les nuits 1 et 2, on le seme en marchant
        call MAZE
        ld a,BREATHS
        ld (BREATH),a
        ld hl,768
        ld (HEAD),hl
        ld a,3
        ld (RDIR),a
        call NODE               ; le berger, au sud
        ld h,d
        ld l,80H
        ld (PX),hl
        ld a,(SIZE)
        sub 2
        ld h,a
        ld (PY),hl
        call NODE               ; le portail, au nord
        ld a,d
        ld (GATE),a
        ld e,a
        xor a
        call CELL
        ld (hl),0C0H
.wolf:  call NODE               ; le loup, loin
        ld a,(HALF)
        cp e
        jr c,.wolf
        ld h,d
        ld l,80H
        ld (WX),hl
        ld h,e
        ld (WY),hl
        ld a,d
        ld (WTX),a
        ld a,e
        ld (WTY),a
        ld a,(NEEDED)
        ld b,a
        ld ix,LAMBS1
.lamb:  push bc
.place: call NODE
        ld a,(PX+1)
        ld h,a
        ld a,(PY+1)
        ld l,a
        call GAPS
        cp 5
        jr c,.place
        ld hl,LAMBS1+2          ; un par case
        ld b,LAMBN
.other: ld a,(hl)
        inc hl
        inc hl
        cp d
        jr nz,.free
        ld a,(hl)
        cp e
        jr z,.place
.free:  inc hl
        inc hl
        inc hl
        djnz .other
        ld (ix+0),1
        ld (ix+1),80H
        ld (ix+2),d
        ld (ix+3),80H
        ld (ix+4),e
        ld de,5
        add ix,de
        pop bc
        djnz .lamb
        ld a,60
        ld (BLEATT),a
        ld a,1
        ld (RWANT),a
        ld hl,PATHS             ; les deux chemins
        ld de,PATHW
        ld bc,20
        ldir
        ld a,(WX+1)             ; le loup part d'un but atteint
        ld e,a
        ld a,(WY+1)
        call CELL
        ld ix,PATHW
        call FLOODON
.flood: call FLOODING
        ld a,(ix+FBUSY)
        or a
        jr nz,.flood
        ld hl,SEED+1            ; memes haies apres un echec, autre ronde
        ld a,(LIVES)
        add a,(hl)
        or 80H
        ld (hl),a
        ret

; Une case de carrefour au hasard : colonne D, rangee E, impaires.
NODE:   call .one
        ld d,a
        call .one
        ld e,a
        ret
.one:   push de
        call RND
        ld e,a
        ld a,(HALF)
        ld d,a
        push bc
        push hl
        call MULB
        ld a,h
        pop hl
        pop bc
        pop de
        add a,a
        inc a
        ret

; Creuse le labyrinthe : un parcours en profondeur, puis la plupart des
; impasses sont ouvertes, pour qu'on puisse semer le loup.
MAZE:   ld hl,MAP-64
        ld de,MAP-63
        ld bc,64+24*32-1        ; la suite sert : voir VLIST
        ld (hl),80H
        ldir
        ld hl,MAP+33            ; C0 : carrefour pas encore creuse
        ld a,(HALF)
        ld c,a
.rows:  ld a,(HALF)
        ld b,a
        push hl
.cols:  ld (hl),0C0H
        inc hl
        inc hl
        djnz .cols
        pop hl
        ld de,64
        add hl,de
        dec c
        jr nz,.rows
        ld (SPS),sp             ; la pile, dans les files, encore libres
        ld sp,QUEUES+200H
        ld hl,0
        push hl                 ; fond de la pile
        ld hl,MAP+33
        ld (hl),0
.dig:   call RND                ; une direction au hasard, puis les suivantes
        and 3
        ld c,a
        ld b,4
.try:   ld a,c
        and 3
        call .offset
        push hl
        add hl,de
        add hl,de
        ld a,(hl)
        cp 0C0H
        jr z,.open
        pop hl
        inc c
        djnz .try
        pop hl                  ; rien a creuser : on revient
        ld a,h
        or l
        jr nz,.dig
        jr .braid
.open:  ld (hl),0
        or a
        sbc hl,de
        ld (hl),0
        add hl,de
        jr .dig                 ; l'ancienne case reste sur la pile
.braid: ld sp,(SPS)
        ld hl,MAP+33
        ld a,(HALF)
        ld c,a
.brow:  ld a,(HALF)
        ld b,a
        push hl
.bcol:  push bc
        call .deadend
        pop bc
        inc hl
        inc hl
        djnz .bcol
        pop hl
        ld de,64
        add hl,de
        dec c
        jr nz,.brow
        ret
; Une impasse a trois haies : en ouvre une, sauf une fois sur quatre.
.deadend: ld b,4
        ld c,0
.count: ld a,b
        dec a
        call .offset
        push hl
        add hl,de
        ld a,(hl)
        pop hl
        rlca
        jr nc,.way
        inc c
.way:   djnz .count
        ld a,c
        cp 3
        ret c
        call RND
        and 3
        ret z
        ld c,a
        ld b,4
.pick:  ld a,c
        and 3
        call .offset
        push hl
        add hl,de
        ld a,(hl)
        or a
        jp p,.nope
        push hl
        add hl,de
        ld a,(hl)               ; de l'autre cote, un carrefour ?
        pop hl
        or a
        jp m,.nope
        ld (hl),0
        pop hl
        ret
.nope:  pop hl
        inc c
        djnz .pick
        ret
; DE : ecart d'adresse vers la direction A.
.offset: push hl
        add a,a
        ld hl,WAYS
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret

; ======================================================================
; DESSIN
; ======================================================================
; Tout ce qui n'est pas haie.
SCENE:  call HEAVEN
        xor a
        ld (VCOUNT),a
        ld hl,VLIST
        ld (VEND),hl
        ld hl,WX
        ld de,TX
        ld bc,4
        ldir
        ld a,(WSTEPS)           ; ses pattes
        rlca
        rlca
        and 1
        call SEEN
        TICK
        ld hl,LAMBS1
        ld b,LAMBN+STONEN
.l:     push bc
        push hl
        ld a,(hl)
        or a
        jr z,.next
        inc hl
        ld de,TX
        ld bc,4
        ldir
        pop hl
        pop bc
        push bc
        push hl
        ld a,b
        cp STONEN+1
        ld a,2
        jr nc,.kind
        inc a
.kind:  call SEEN
.next:  pop hl
        pop bc
        ld de,5
        add hl,de
        TICK
        djnz .l
        jp SPRITES

; Message HL, pour trois secondes, en haut de l'image.
SPEAK:  ld (MSG),hl
        ld a,30
        ld (MSGT),a
        ret
TELL:   ld hl,MSGT
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld de,(MSG)
        ld hl,BUF
        jp CENTREH

; La rangee du bas.
HUD:    ld a,(HUDNEW)
        or a
        jr z,.live
        xor a
        ld (HUDNEW),a
        ld hl,VIDEO+15*64
        ld de,VIDEO+15*64+1
        ld bc,63
        ld (hl),80H
        ldir
        ld ix,PANELW
        call WORDS
        ld hl,VIDEO+15*64+6
        call NIGHTNO
        ld a,(NEEDED)
        add a,'0'
        ld (VIDEO+15*64+20),a
.live:  ld a,(FOUNDN)
        add a,'0'
        ld (VIDEO+15*64+18),a
        TICK
        ld hl,PEBBLES
        ld b,STONEN
        ld c,'0'
        ld de,5
.count: ld a,(hl)
        or a
        jr nz,.gone
        inc c
.gone:  add hl,de
        djnz .count
        ld a,c
        ld (VIDEO+15*64+33),a
        TICK
        ld a,(BREATH)           ; huit cases, deux points de large chacune
        ld hl,VIDEO+15*64+45
        ld b,8
.bar:   ld c,0BFH
        sub 10
        jr nc,.full
        ld c,95H
        add a,5
        jr c,.part
        ld c,80H
.part:  xor a
.full:  ld (hl),c
        inc hl
        djnz .bar
        TICK
        ld hl,EART              ; ce qu'on entend, et d'ou
        ld a,(hl)
        or a
        jr z,.hush
        dec (hl)
        ld de,(EARW)
        ld hl,VIDEO+15*64+55
        call PUTSW
        inc hl
        ld a,(EARA)
        ld (hl),a
        inc hl
        inc hl
        ld a,(EARN)
        ld c,a
        ld b,3
.wave:  ld (hl),')'
        dec c
        jp p,.loud
        ld (hl),80H
.loud:  inc hl
        djnz .wave
        ret
.hush:  ld hl,VIDEO+15*64+55
        ld b,9
.blank: ld (hl),80H
        inc hl
        djnz .blank
        ret

; Numero de la nuit, tours compris.
NIGHTNO: ld a,(ROUND)
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,(NIGHT)
        add a,b
        cp 10
        jp nc,PUT2
        add a,'0'
        ld (hl),a
        ret

BLIT:   ld a,64
BLITS:  ld hl,BUF
        ld de,VIDEO
.row:   push af
        COPY16
        pop af
        dec a
        jp nz,.row
        ret

; La gueule, a pleins ecrans.
GAPE:   ld hl,JAWS
        ld de,BUF
        call UNPACK
        ld hl,BUF
        ld de,VIDEO
        ld c,15
.row:   push de
        ld b,32
.left:  ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .left
        push hl
        ld b,32
.right: dec hl                  ; l'autre moitie, en miroir
        ld a,(hl)
        and 15H
        add a,a
        push af
        ld a,(hl)
        and 2AH
        rrca
        ld (TX),a
        pop af
        push hl
        ld hl,TX
        or (hl)
        pop hl
        or 80H
        ld (de),a
        inc de
        djnz .right
        pop hl
        pop de
        ex de,hl
        push bc
        ld bc,64
        add hl,bc
        pop bc
        ex de,hl
        dec c
        jr nz,.row
        ld hl,VIDEO+15*64
        ld b,64
.last:  ld (hl),80H
        inc hl
        djnz .last
        ret

; Dessin compresse HL, en DE : une case sans son bit 7, ou 40H + n, qui repete
; n fois la precedente. 0FFH finit.
UNPACK: ld a,(hl)
        inc hl
        inc a
        ret z
        dec a
        bit 6,a
        jr nz,.again
        bit 7,a
        jr nz,.again
        or 80H
        ld c,a
        ld (de),a
        inc de
        jr UNPACK
.again: sub 40H
        ld b,a
        ld a,c
.l:     ld (de),a
        inc de
        djnz .l
        TICK
        jr UNPACK

SCREEN: ld hl,VIDEO
CLEAR:  ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),80H
        ldir
        ret

; Avant chaque nuit.
CARD:   call SCREEN
        ld ix,CARDW
        call WORDS
        ld hl,VIDEO+3*64+33
        call NIGHTNO
        ld a,(NEEDED)
        add a,'0'
        ld (VIDEO+6*64+40),a
        ld a,(LIVES)
        add a,'0'
        ld (VIDEO+10*64+37),a
        ld hl,JCARD
        call PLAYALL
        ld a,24
        jp FREEZE

; Le score, au milieu de la rangee B.
SHOWSCORE: ld de,TSCORE2
        call CENTRE
        ld de,-6
        add hl,de
        ld de,SCORE+2
        jp PUT6

DRAWTITLE: call SCREEN
        ld hl,BUF
        call CLEAR
        ld hl,LOGO
        ld de,BUF+64
        call UNPACK
        ld ix,TITLEW
        call WORDS
        ld hl,BUF+8
        ld de,SCORE+2
        call PUT6
        ld hl,BUF+56
        ld de,BEST+2
        call PUT6
        ld hl,COLT+3            ; aucune haie devant le loup
        ld de,4
        ld b,64
.far:   ld (hl),255
        add hl,de
        djnz .far
        call SHOWFIRST
        jr PADS

SHOWFIRST: ld a,(FIRST)
        add a,'0'
        ld (BUF+15*64+56),a
        ld (VIDEO+15*64+56),a
        ret

; Sur la page de titre, le loup marche.
PADS:   ld hl,BUF+5*64+46
        ld c,10
.clear: ld b,17
.row:   ld (hl),80H
        inc hl
        djnz .row
        ld de,47
        add hl,de
        dec c
        jr nz,.clear
        ld hl,FRAME
        inc (hl)
        ld a,(hl)
        and 1
        ld c,a
        ld a,142
        ld (ZOBJ),a
        ld b,96+54
        ld a,c
        call SPRITE
        jp BLIT

; ======================================================================
; TEXTES
; ======================================================================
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
        ld de,TPAUSE
        ld b,7
        call CENTRE
        call RELEASE
.wait:  ld a,(KEYP)
        rra
        jr nc,.wait
        call RELEASE
        jp SYNC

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

; Attend A trentiemes de seconde, et l'onde se tait.
FREEZE: push af
        call QUIET
        ld a,TICKS
        call PAUSEB
        call DEMOKEY
        pop af
        dec a
        jr nz,FREEZE
        ret

; Texte DE, precede de sa colonne, dans la rangee B de l'ecran ou celle en HL.
CENTRE: ld h,0
        ld l,b
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,VIDEO
        add hl,bc
CENTREH: ld a,(de)
        inc de
        call ADDA
        jr PUTSW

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

; Texte DE, fini par 0, en HL. A partir de 80H, un octet en vaut deux.
PUTSW:  ld a,(de)
        inc de
        or a
        ret z
        call .put
        TICK
        jr PUTSW
.put:   or a
        jp p,.plain
        push de
        push hl
        add a,a
        ld hl,PACKED
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ld a,e
        push de
        call .put
        pop de
        ld a,d
        pop de
        jr .put
.plain: ld (hl),a
        inc hl
        ret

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

; HL + A.
ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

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
        ret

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

; Hasard : A, sur 65535 valeurs. Ne change que A.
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
; SON ET TEMPS
; ======================================================================
; Compte les passages ecoules et fait avancer le bruitage. Garde IX et IY.
SYNC:   xor a
        ld (SNDT),a
        exx
        ld a,b
        exx
        ld (BLAST),a
        ret
CHECK:  exx
        ld a,b
        exx
        ld b,a
        ld hl,BLAST
        ld a,(hl)
        ld (hl),b
        sub b
        ld e,a
        ld d,0
        ld hl,(PASSED)
        add hl,de
        ld (PASSED),hl
        ld hl,SNDT
        add a,(hl)
        jr c,.beat
        cp BEAT
        jr c,.keep
.beat:  sub BEAT
        ld (hl),a
        jp SOUND
.keep:  ld (hl),a
        ret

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

; Soixante-dix fois par seconde : duree, pas, bruit ; duree nulle a la fin.
SOUND:  ld a,(PRIO)
        or a
        ret z
        ld hl,SCNT
        ld a,(hl)
        or a
        jr z,.next
        dec (hl)
        ret nz
.next:  ld hl,(SPTR)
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

; Attend A passages.
PAUSEB: exx
        ld b,a
        exx
; Attend la fin de l'image en faisant sonner l'onde.
IDLE:
        TICK
        STIR
        ld b,31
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
; DONNEES
; ======================================================================
WAYS:   DW 1,32,-1,-32          ; est, sud, ouest, nord
; Etat de depart des deux chemins, dans l'ordre de FBUSY a FONE.
PATHS:  DB 0,0,0,0
        DW 0
        DB 38H,04H,QUEUES//256,1
        DB 0,0,0,0
        DW 0
        DB 07H,20H,QUEUES//256+1,8
KINDS:  DW WOLVES0,WOLVES1,LAMBS,STONES
        INCLUDE dessins.asm

TITLEW: DW BUF+2,TSCORE
        DW BUF+49,TBEST
        DW BUF+5*64+1,TT1
        DW BUF+6*64+1,TT2
        DW BUF+7*64+1,TT3
        DW BUF+8*64+1,TT4
        DW BUF+9*64+1,TT5
        DW BUF+11*64+1,TK1
        DW BUF+12*64+1,TK2
        DW BUF+13*64+1,TK3
        DW BUF+15*64+1,TBEGIN
        DW 0
PANELW: DW VIDEO+15*64+1,TNIGHT
        DW VIDEO+15*64+10,THERD
        DW VIDEO+15*64+24,TSTONE
        DW VIDEO+15*64+37,TWIND
        DW 0
CARDW:  DW VIDEO+3*64+28,TNIGHT
        DW VIDEO+6*64+23,TCARD1
        DW VIDEO+8*64+15,TCARD2
        DW VIDEO+10*64+27,TCARD3
        DW 0
DAWNW:  DW VIDEO+5*64+10,TD1
        DW VIDEO+7*64+12,TD2
        DW VIDEO+9*64+11,TD3
        DW 0

TSCORE: TXT "SCORE",0
TBEST:  TXT "RECORD",0
TT1:    TXT "VOS AGNEAUX SONT PERDUS DANS LES HAIES.",0
TT2:    TXT "LE LOUP AUSSI LES CHERCHE. IL VOUS ENTEND :",0
TT3:    TXT "COURIR FAIT DU BRUIT, MARCHER PRESQUE PAS.",0
TT4:    TXT "UN CAILLOU LANCE AU LOIN LE TROMPE. LE",0
TT5:    TXT "PORTAIL EST AU NORD, SOUS LA LUNE.",0
TK1:    TXT "FLECHES : MARCHER, TOURNER.",0
TK2:    TXT "ESPACE + HAUT : COURIR, + BAS : DEMI-TOUR.",0
TK3:    TXT "ENTER : CAILLOU.   P : PAUSE.   BREAK : FIN.",0
TBEGIN: TXT "ESPACE POUR COMMENCER                    DEPART : NUIT 1  <>",0
TNIGHT: TXT "NUIT",0
THERD:  TXT "AGNEAUX  /",0
TSTONE: TXT "CAILLOUX",0
TWIND:  TXT "SOUFFLE",0
TPAWS:  TXT "PAS",0
TBEE:   TXT "BEE",0
TCARD1: TXT "AGNEAUX EGARES :",0
TCARD2: TXT "LE PORTAIL EST AU NORD, SOUS LA LUNE",0
TCARD3: TXT "BERGERS :",0
TPAUSE: DB 26
        TXT "   PAUSE   ",0
TFOUND: DB 25
        TXT " UN AGNEAU ! ",0
TOPEN:  DB 14
        TXT " LE PORTAIL S'OUVRE, SOUS LA LUNE. ",0
TBLEAT: DB 21
        TXT " VOTRE AGNEAU BELE ! ",0
TSEEN:  DB 21
        TXT " LE LOUP VOUS A VU ! ",0
THEARS: DB 22
        TXT " LE LOUP A ENTENDU. ",0
TPUFF:  DB 22
        TXT " A BOUT DE SOUFFLE. ",0
TEMPTY: DB 22
        TXT " PLUS DE CAILLOUX. ",0
TSAVED: DB 12
        TXT "TOUT LE TROUPEAU EST RENTRE. 500 POINTS.",0
TUNSEEN: DB 6
        TXT "LE LOUP NE VOUS A PAS VU : 500 POINTS ET UN BERGER.",0
TSCORE2: DB 26
        TXT "SCORE 000000",0
TOVER1: DB 15
        TXT "LE LOUP N'A LAISSE QUE LE CHAPEAU.",0
TOVER2: DB 25
        TXT "FIN DE PARTIE",0
TD1:    TXT "LE JOUR SE LEVE. LE TROUPEAU EST AU COMPLET.",0
TD2:    TXT "LE LOUP RENTRE CHEZ LUI, A PAS DE LOUP.",0
TD3:    TXT "LES NUITS PROCHAINES, IL COURRA PLUS VITE.",0

; Les paires de caracteres frequentes : voir TXT dans asm80.py, et PUTSW.
PACKED: PAIRS

; Bruitages : duree en 70es de seconde, pas de l'onde, bruit.
XWALK:  DB 1
        DW 95*1024/FS
        DB 0,0
XRUN:   DB 2
        DW 130*1024/FS
        DB 1,0
XPAW1:  DB 1
        DW 70*1024/FS
        DB 0,3
        DW 0
        DB 0,1
        DW 62*1024/FS
        DB 0,0
XPAW2:  DB 2
        DW 62*1024/FS
        DB 0,4
        DW 0
        DB 0,2
        DW 52*1024/FS
        DB 0,0
XPAW3:  DB 4
        DW 52*1024/FS
        DB 0,4
        DW 0
        DB 0,4
        DW 42*1024/FS
        DB 0,0
XHOWL:  DB 5
        DW 300*1024/FS
        DB 0,5
        DW 370*1024/FS
        DB 0,8
        DW 440*1024/FS
        DB 0,22
        DW 470*1024/FS
        DB 0,10
        DW 440*1024/FS
        DB 0,8
        DW 392*1024/FS
        DB 0,8
        DW 330*1024/FS
        DB 0,8
        DW 262*1024/FS
        DB 0,0
XGROWL: DB 6
        DW 70*1024/FS
        DB 1,6
        DW 90*1024/FS
        DB 1,20
        DW 60*1024/FS
        DB 1,0
XROAR:  DB 8
        DW 110*1024/FS
        DB 3,10
        DW 160*1024/FS
        DB 1,22
        DW 90*1024/FS
        DB 3,24
        DW 55*1024/FS
        DB 1,0
XBLEAT: DB 3
        DW 560*1024/FS
        DB 0,2
        DW 500*1024/FS
        DB 0,2
        DW 560*1024/FS
        DB 0,2
        DW 500*1024/FS
        DB 0,2
        DW 560*1024/FS
        DB 0,2
        DW 500*1024/FS
        DB 0,4
        DW 450*1024/FS
        DB 0,0
XFOUND: DB 5
        DW 523*1024/FS
        DB 0,5
        DW 659*1024/FS
        DB 0,10
        DW 784*1024/FS
        DB 0,0
XOPEN:  DB 6
        DW 150*1024/FS
        DB 1,6
        DW 190*1024/FS
        DB 1,6
        DW 170*1024/FS
        DB 1,8
        DW 523*1024/FS
        DB 0,8
        DW 659*1024/FS
        DB 0,18
        DW 1046*1024/FS
        DB 0,0
XTHROW: DB 2
        DW 700*1024/FS
        DB 0,2
        DW 900*1024/FS
        DB 0,0
XLAND:  DB 1
        DW 1400*1024/FS
        DB 0,2
        DW 0
        DB 0,1
        DW 1200*1024/FS
        DB 0,3
        DW 0
        DB 0,1
        DW 1000*1024/FS
        DB 0,0
XPICK:  DB 2
        DW 800*1024/FS
        DB 0,2
        DW 1200*1024/FS
        DB 0,0

; Notes des airs a deux voix.
NF2     EQU 87.31*65536/12672
NG2     EQU 98.00*65536/12672
NA2     EQU 110.00*65536/12672
NC3     EQU 130.81*65536/12672
ND3     EQU 146.83*65536/12672
NE3     EQU 164.81*65536/12672
NF3     EQU 174.61*65536/12672
NG3     EQU 196.00*65536/12672
NGS3    EQU 207.65*65536/12672
NA3     EQU 220.00*65536/12672
NB3     EQU 246.94*65536/12672
NC4     EQU 261.63*65536/12672
ND4     EQU 293.66*65536/12672
NE4     EQU 329.63*65536/12672
NF4     EQU 349.23*65536/12672
NG4     EQU 392.00*65536/12672
NGS4    EQU 415.30*65536/12672
NA4     EQU 440.00*65536/12672
NB4     EQU 493.88*65536/12672
NC5     EQU 523.25*65536/12672
ND5     EQU 587.33*65536/12672
NE5     EQU 659.26*65536/12672
NF5     EQU 698.46*65536/12672
NG5     EQU 783.99*65536/12672
NFS3    EQU 185.00*65536/12672
NFS4    EQU 369.99*65536/12672
NFS5    EQU 739.99*65536/12672
NA5     EQU 880.00*65536/12672
; Une berceuse, en la mineur.
TUNE:
        DB 9
        DW NA4,NA2
        DB 9
        DW NC5,NE3
        DB 9
        DW NE5,NE3
        DB 9
        DW ND5,ND3
        DB 9
        DW 0,NA3
        DB 9
        DW NC5,NA3
        DB 9
        DW NB4,NE3
        DB 9
        DW NC5,NGS3
        DB 9
        DW ND5,NGS3
        DB 9
        DW NE5,NA2
        DB 9
        DW 0,NE3
        DB 9
        DW 0,NE3
        DB 9
        DW NE5,NA2
        DB 9
        DW NF5,NF3
        DB 9
        DW NE5,NF3
        DB 9
        DW ND5,ND3
        DB 9
        DW 0,NA3
        DB 9
        DW NB4,NA3
        DB 9
        DW NC5,NE3
        DB 9
        DW NB4,NE3
        DB 9
        DW NGS4,NE3
        DB 14
        DW NA4,NA2
        DB 14
        DW 0,NE3
        DB 12
        DW 0,0
        DB 9
        DW NE4,NC3
        DB 9
        DW NG4,NG3
        DB 9
        DW NC5,NG3
        DB 9
        DW NB4,NG2
        DB 9
        DW 0,ND3
        DB 9
        DW NG4,ND3
        DB 9
        DW NA4,NA2
        DB 9
        DW NC5,NE3
        DB 9
        DW NA4,NE3
        DB 9
        DW NE4,NE3
        DB 9
        DW 0,NGS3
        DB 9
        DW 0,NB3
        DB 9
        DW NF4,ND3
        DB 9
        DW NA4,NA3
        DB 9
        DW ND5,NA3
        DB 9
        DW NC5,NA2
        DB 9
        DW 0,NE3
        DB 9
        DW NA4,NE3
        DB 9
        DW NB4,NE3
        DB 9
        DW NGS4,NE3
        DB 10
        DW NE4,NE3
        DB 16
        DW NA4,NA2
        DB 16
        DW 0,0
        DB 0

CODEEND:

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
QF:     DS 16                   ; en debut de page : voir VIEW
; Remis a zero a chaque nuit.
ZEROS:
PX:     DS 2                    ; le berger, comme un marcheur de RAIL
PY:     DS 2
RDIR:   DS 1
RSPD:   DS 1
WX:     DS 2                    ; le loup
WY:     DS 2
WDIR:   DS 1
WSPD:   DS 1
HEAD:   DS 2
TURN:   DS 1
STEP:   DS 1
STEPS:  DS 1
REAR:   DS 1
RUNNING: DS 1
BREATH: DS 1
PUFFED: DS 1
RGO:    DS 1
RWANT:  DS 1
HOME:   DS 1
HOPEN:  DS 1
CAUGHT: DS 1
SPOTTED: DS 1                   ; le loup a vu le berger au moins une fois
FOUNDN: DS 1
WSTATE: DS 1
WGO:    DS 1
WREST:  DS 1
WWANT:  DS 1
WTX:    DS 1
WTY:    DS 1
WSTEPS: DS 1
SEES:   DS 1
SDIR:   DS 1
LOUD:   DS 1
CLATTER: DS 1
NOISEX: DS 1
NOISEY: DS 1
BLEATT: DS 1
FLYING: DS 1
FLYER:  DS 2
FCOS:   DS 1
FSIN:   DS 1
FCSG:   DS 1
FSSG:   DS 1
MSG:    DS 2
MSGT:   DS 1
EART:   DS 1
EARN:   DS 1
EARA:   DS 1
EARW:   DS 2
OLDK:   DS 1
OLDT:   DS 1
LAMBS1: DS 5*LAMBN
PEBBLES: DS 5*STONEN
ZEROE:
PATHW:  DS 10                   ; chemins : le loup, puis la demonstration
PATHR:  DS 10
FRAME:  DS 1
HUDNEW: DS 1
SIZE:   DS 1
HALF:   DS 1
NEEDED: DS 1
GATE:   DS 1
WSPEEDS: DS 3
; La vue.
SPS:    DS 2
MPTR:   DS 2
CPTR:   DS 2
QP:     DS 2
QUAD:   DS 1
DXV:    DS 1
DYV:    DS 1
HITP:   DS 2
SPAN:   DS 2                    ; vers le prochain rayon, x 4
PREV:   DS 5                    ; trois rayons : voir KEEP
MID:    DS 5
NEXT:   DS 5
BOTV:   DS 1
COSH:   DS 1
SINH:   DS 1
COSG:   DS 1
SING:   DS 1
TX:     DS 2
TY:     DS 2
ARX:    DS 2
SGX:    DS 1
SGY:    DS 1
RX8:    DS 1
RY8:    DS 1
SCL:    DS 1
DEP:    DS 2
LAT:    DS 2
KIND:   DS 1
ZOBJ:   DS 1
VEND:   DS 2
VCOUNT: DS 1
SDATA:  DS 2
SHIGH:  DS 1
SWIDE:  DS 1
SCOL:   DS 1
STOP:   DS 2
; Le temps, le son, la partie.
PASSED: DS 2                    ; passages de l'image
SPENT:  DS 2                    ; avant l'attente, pour les essais
BLAST:  DS 1
SNDT:   DS 1
FIRST:  DS 1
NIGHT:  DS 1
ROUND:  DS 1
LIVES:  DS 1
NSEED:  DS 2
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3                    ; score du joueur, pendant la demonstration
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2                   ; avant la demonstration, en 1/20 s
LISTEN: DS 1                    ; une touche coupe l'air
SEED:   DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
VAREND:

        END START
