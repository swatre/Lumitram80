; MONTE-EN-L'AIR - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Une pie a vole la brosse d'or d'un ramoneur. Il la poursuit de facade en
; facade : echelles, corniches, fils a linge qui defilent, nacelles. La pie fait
; rouler des pots de fleurs, des chats rodent, des pigeons passent, et les
; cheminees crachent leur suie.
; Fleches : marcher, grimper. Espace : sauter. P : pause. M : musique.
; BREAK : fin. Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/monte/monte.asm MONTE
;
; PRINCIPES
; - Un etage est une ligne de points, de 0 a 47. Les pieds d'un personnage
;   occupent la ligne juste au-dessus. Sa place X va de 0 a 118, en points.
; - FLOORS et LADS disent, pour chaque ligne, ou sont les corniches et les
;   echelles : 8 octets par ligne, un bit par caractere.
; - BUF garde la facade sans les personnages. A chaque image ils y sont
;   dessines, BUF est copie a l'ecran, puis ERASE rend ce qu'ils cachaient.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.
; - Le hasard ne depend que de SEED : en demonstration, il part toujours de la
;   meme valeur, et la partie n'est qu'une suite de touches.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
KEYM    EQU 3802H           ; rangee de la touche M
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4800 a 51FF : la memoire du BASIC, libre une fois le jeu lance.
BUF     EQU 4800H           ; image en preparation, 16 rangees de 64
FLOORS  EQU 4C00H
LADS    EQU 4E00H
UNDO    EQU 5000H           ; ce que cachent les dessins : 15 octets, adresse
REVT    EQU 5100H           ; octets retournes
VARS    EQU 7E00H
STACK   EQU 7FF0H

TICKS   EQU 180             ; passages par image
FS      EQU 5000            ; passages par seconde, mesure
STAGES  EQU 8
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Etats du ramoneur.
WALK    EQU 0
JUMP    EQU 1
CLIMB   EQU 2
FALL    EQU 3
; Ce qui bouge : 8 octets.
OT      EQU 0               ; nature, 0 si la place est libre
OX      EQU 1
OY      EQU 2               ; ligne des pieds
OD      EQU 3               ; 0 vers la gauche, 1 vers la droite
OS      EQU 4               ; 0 roule ou marche, 1 tombe, 2 descend, 3 monte
OC      EQU 5               ; avance, en 64es de point
OJ      EQU 6               ; deja saute
OBJN    EQU 8
OSIZE   EQU 8
POT     EQU 1
CAT     EQU 2
PIGEON  EQU 3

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
        ld hl,1862
        ld (SEED),hl
        ld a,1
        ld (HUMON),a
        ld (FIRST),a
        ld hl,DEMO1
        ld (WAITING),hl
        ld hl,REVT
.byte:  ld a,l
        ld b,8
.bit:   rra
        rl c
        djnz .bit
        ld (hl),c
        inc l
        jr nz,.byte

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
        call PARADE
        pop bc
        call WAITED
        jr .note
.wait:  ld b,40                 ; l'air est fini : un silence
.beat:  push bc
        call PARADE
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

; Une touche ? Espace commence, les fleches changent de facade, une autre remet
; l'attente a zero. Sinon C vingtiemes de seconde ont passe ; au bout du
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
        and 60H
        ret z
        push bc
        ld a,(FIRST)            ; facade 1 ou 5
        xor 4
        ld (FIRST),a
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
        ld (EXTRA),a
        ld a,(DEMO)
        ld (LISTEN),a
        or a
        ld a,(FIRST)
        jr z,.from
        ld hl,WHICH             ; la demonstration alterne ses parties
        ld a,(hl)
        inc a
        cp TAPES
        jr c,.tape
        xor a
.tape:  ld (hl),a
        ld e,a
        ld d,0
        ld hl,TAPETAB
        add hl,de
        add hl,de
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (TAPE),de
.from:  dec a
        ld (STAGE),a
        ld a,3
        ld (LIVES),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl

NEWSTAGE: ld sp,STACK
        call QUIET
        ld hl,STAGE
        inc (hl)
        ld a,(hl)
        cp STAGES+1
        jr c,.ok
        ld (hl),1
        call FINALE
        ld hl,ROUND
        inc (hl)
.ok:    call CARD

NEWLIFE: ld sp,STACK
        call QUIET
        call BUILD
        call SCREEN
        call HUD
        call SHOW
        ld hl,JGO
        call PLAYALL
        xor a
        ld (EDGE),a
        ld a,(KEYS)
        ld (OLDK),a

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call READKEYS
        call LIFTS
        TICK
        call SWEEP
        TICK
        call OBJECTS
        call SOOT
        call MAGPIE
        TICK
        call TOUCH
        call TIMERS
        call SHOW
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE

        call DEMOKEY
        ld a,(DEAD)
        or a
        jp nz,DEATH
        ld a,(WON)
        or a
        jp nz,CLEARED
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
        and 20H                 ; vient d'etre enfoncee si nul
        jp nz,MAIN
        ld hl,HUMON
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

; Attend A images, et l'onde se tait.
FREEZE: push af
        call QUIET
        ld a,TICKS
        call PAUSEB
        call DEMOKEY
        pop af
        dec a
        jr nz,FREEZE
        ret

; Il est pris : il tournoie, puis reste les quatre fers en l'air.
DEATH:  ld a,14
        call FREEZE
        ld hl,XDEATH
        ld a,9
        call SAY
        ld b,48
.spin:  push bc
        ld a,b
        cp 12
        ld hl,IDEAD
        jr c,.set
        and 4
        ld hl,IFRONT
        jr z,.set
        ld hl,IDEAD2
.set:   ld (SIMG),hl
        exx
        ld b,TICKS
        exx
        call SHOW
        call SOUND
        call IDLE
        call DEMOKEY
        pop bc
        djnz .spin
        ld a,(DEMO)
        or a
        jp nz,TITLE
        ld hl,LIVES
        dec (hl)
        jp nz,NEWLIFE
        call RECORD
        call HUD
        ld hl,VIDEO+7*64+24
        ld de,TOVER
        call PUTSW
        ld hl,JOVER
        call PLAYALL
        ld a,45
        call FREEZE
        jp TITLE

; Facade franchie : la pie s'envole, la prime s'ajoute au score.
CLEARED: ld hl,OBJS
        ld b,OBJN*OSIZE
.free:  ld (hl),0
        inc hl
        djnz .free
        ld hl,IFRONT
        ld (SIMG),hl
        call HIDEPIE
        ld hl,JCLEAR
        call PLAYALL
        ld hl,XFLY
        ld a,9
        call SAY
        ld a,(PIEX)
        ld (FLYX),a
        ld a,14
        ld (FLYY),a
.fly:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call SHOW
        call SOUND
        call IDLE
        call DEMOKEY
        ld hl,FLYX
        inc (hl)
        inc (hl)
        ld a,(hl)
        and 7
        jr nz,.level
        ld hl,FLYY
        dec (hl)
        ld a,(hl)
        cp 6
        jr nz,.level
        inc (hl)
.level: ld a,(FLYX)
        cp 118
        jr c,.fly
        xor a
        ld (FLYY),a
.prize: ld hl,PRIZE
        ld a,(hl)
        or a
        jr z,.end
        dec (hl)
        ld bc,100H
        call SCOREUP
        call HUDPRIZE
        exx
        ld de,1300*1024/FS
        ld c,3
        exx
        ld a,TICKS/3
        call PAUSEB
        call QUIET
        ld a,TICKS/4
        call PAUSEB
        call DEMOKEY
        jr .prize
.end:   ld a,14
        call FREEZE
        ld a,(DEMO)
        or a
        jp nz,NEWGAME           ; la demonstration passe a une autre facade
        jp NEWSTAGE

; ======================================================================
; TOUCHES
; ======================================================================
; HELD : ce qui est enfonce. EDGE : images pendant lesquelles un appui sur
; Espace reste valable, pour un saut demande juste avant de toucher le sol.
READKEYS: ld a,(DEMO)
        or a
        jr nz,.tape
        ld a,(KEYS)
.got:   ld b,a
        ld (HELD),a
        ld hl,OLDK
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        ld hl,EDGE
        and 80H
        jr z,.old
        ld (hl),5
.old:   ld a,(hl)
        or a
        ret z
        dec (hl)
        ret
; Partie enregistree : bits 7 a 4 duree moins un, en quatre images ; 3 Espace ;
; 2 a 0 direction.
.tape:  ld hl,TAPEN
        ld a,(hl)
        or a
        jr nz,.same
        ld de,(TAPE)
        ld a,(de)
        ld b,a
        inc de
        ld (TAPE),de
        and 0F0H
        rrca
        rrca
        add a,4
        ld (hl),a
        ld a,b
        and 15
        ld e,a
        ld d,0
        ld hl,KEYBITS
        add hl,de
        ld a,(hl)
        ld (TAPEK),a
        ld hl,TAPEN
.same:  dec (hl)
        ld a,(TAPEK)
        jr .got
KEYBITS: DB 0,8,20H,10H,40H,0,0,0,80H,88H,0A0H,90H,0C0H

; ======================================================================
; LE DECOR SOUS LES PIEDS
; ======================================================================
; Point B, ligne C -> NZ s'il y a une corniche, ou une echelle. Garde BC.
FLOORAT: ld h,FLOORS/256
        jr BITAT
LADAT:  ld h,LADS/256
BITAT:  ld a,c
        add a,a
        add a,a
        add a,a
        ld l,a
        jr nc,.low
        inc h
.low:   ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        or l
        ld l,a
        ld a,b
        rra
        and 7
        add a,BITS%256
        ld e,a
        ld d,BITS/256
        ld a,(de)
        and (hl)
        ret

; Ce qui porte le ramoneur : NZ si une corniche ou une nacelle est sous ses
; pieds. RIDE garde la nacelle.
SUPPORT: ld hl,0
        ld (RIDE),hl
        ld a,(SY)
        inc a
        ld c,a
        ld a,(SX)
        add a,2
        ld b,a
        call FLOORAT
        ret nz
        ld a,b
        add a,3
        ld b,a
        call FLOORAT
        ret nz
        ld hl,LIFTL             ; les nacelles
        ld a,(NLIFT)
        or a
        ret z
        ld b,a
.l:     ld a,(hl)               ; colonne
        inc hl
        ld e,(hl)               ; ligne
        inc hl
        inc hl
        ld d,a
        ld a,c                  ; juste sous lui, ou elle vient de le croiser
        sub e
        cp 2
        jr nc,.no
        ld a,(SX)
        add a,5
        sub d                   ; de 0 a 14 : au moins un pied dessus
        cp 15
        jr nc,.no
        dec hl
        dec hl
        dec hl
        ld (RIDE),hl
        ld a,e
        dec a
        ld (SY),a
        or 1
        ret
.no:    djnz .l
        xor a
        ret

; ======================================================================
; LE RAMONEUR
; ======================================================================
SWEEP:  ld a,(BRUSH)
        or a
        jr z,.go
        ld hl,BRUSHC            ; la brosse s'use une image sur deux
        ld a,(FRAME)
        rra
        jr c,.go
        dec (hl)
        jr nz,.go
        xor a
        ld (BRUSH),a
.go:    ld a,(SSTATE)
        or a
        jr z,WALKING
        dec a
        jp z,JUMPING
        dec a
        jp z,CLIMBING
        jp FALLING

WALKING: call SUPPORT
        jr nz,.on
        ld a,FALL
        ld (SSTATE),a
        ld a,3
        ld (LATE),a
        xor a
        ld (DROP),a
        jp FALLING
.on:    call DRIFT              ; un fil a linge l'emporte
        ld b,0                  ; B : pas voulu
        ld a,(HELD)
        bit 5,a
        jr z,.nl
        dec b
.nl:    bit 6,a
        jr z,.nr
        inc b
.nr:    ld c,a
        ld a,b
        ld (SVX),a
        or a
        jr z,.turned
        rlca                    ; retenue vers la gauche
        ccf
        ld a,0
        adc a,a
        ld (SFACE),a
.turned: ld a,(BRUSH)
        or a
        jr nz,STRIDE            ; ni saut ni echelle avec la brosse
        ld a,(EDGE)
        or a
        jr z,LADDERS
LEAP:   xor a
        ld (EDGE),a
        ld (LATE),a
        ld (SJ),a
        ld a,JUMP
        ld (SSTATE),a
        ld hl,XJUMP
        ld a,3
        call SAY
        jp JUMPING
LADDERS: bit 3,c
        jr nz,GOUP
        bit 4,c
        jr nz,GODOWN
STRIDE: ld a,(SVX)
        or a
        jr z,.still
        call MOVEX
        ld hl,STEPN
        inc (hl)
        ld a,(hl)
        and 7
        ret nz
        ld hl,XSTEP
        ld a,1
        jp SAY
.still: ld (STEPN),a
        ret
GOUP:   ld a,(SY)
        call FINDLAD
        jr z,STRIDE
        jr GRAB
GODOWN: ld a,(SY)
        inc a
        call FINDLAD
        jr z,STRIDE
GRAB:   ld a,CLIMB
        ld (SSTATE),a
        xor a
        ld (SVX),a
        jp CLIMBING

; Une echelle a portee, a la ligne A ? NZ, et il s'y place.
FINDLAD: ld c,a
        ld a,(SX)
        add a,3
        ld b,a
        push bc
        call LADAT
        pop bc
        jr nz,.here
        dec b
        dec b
        call LADAT
        jr nz,.here
        ld a,b
        add a,4
        ld b,a
        call LADAT
        ret z
.here:  ld a,b                  ; caractere du milieu x 2, moins 3
        and 0FEH
        sub 3
        ld (SX),a
        or 1
        ret

; Deplace de A points, sans sortir de la facade.
MOVEX:  ld hl,SX
        add a,(hl)
        cp 119
        ret nc
        ld (hl),a
        ret

; Un point toutes les deux images, dans le sens du fil.
DRIFT:  ld a,(FRAME)
        rra
        ret c
        ld a,(SY)
        inc a
        call WIND
        ret z
        jr MOVEX

; Ligne A : est-ce un fil ? A son sens, 1 ou -1, sinon 0 et Z.
WIND:   ld hl,WIRES
        cp (hl)
        jr z,.yes
        inc hl
        inc hl
        cp (hl)
        jr z,.yes
        inc hl
        inc hl
        cp (hl)
        jr z,.yes
        xor a
        ret
.yes:   inc hl
        ld a,(hl)
        or a
        ret

JUMPING: ld a,(SVX)
        or a
        call nz,MOVEX
        ld hl,SJ
        ld a,(hl)
        inc (hl)
        cp 6
        jr c,.rise
        push af
        call SUPPORT            ; la redescente : quelque chose sous les pieds ?
        pop de
        jr nz,LANDED
        ld a,d
.rise:  ld e,a
        ld d,0
        ld hl,ARC
        add hl,de
        ld a,(hl)
        cp 9
        jr z,.over
        ld hl,SY
        add a,(hl)
        ld (hl),a
        ret
.over:  ld a,FALL
        ld (SSTATE),a
        xor a
        ld (DROP),a
        jr FALLING
; Le saut : quatre lignes de haut, un point de cote par image.
ARC:    DB -1,-1,-1,0,-1,0,0,0,0,0,0,0,0,0,0,1,0,1,1,1,9

FALLING: call SUPPORT
        jr nz,LANDED
        ld hl,LATE              ; juste apres le bord, le saut reste permis
        ld a,(hl)
        or a
        jr z,.down
        dec (hl)
        ld a,(BRUSH)
        or a
        jr nz,.down
        ld a,(EDGE)
        or a
        jp nz,LEAP
.down:
        ld hl,DROP
        inc (hl)
        ld hl,SY
        inc (hl)
        ld a,(hl)
        cp 47
        ret c
        jr KILL
LANDED: xor a
        ld (SSTATE),a
        ld (SVX),a
        ld hl,OBJS+OJ
        ld de,OSIZE
        ld b,OBJN
.l:     ld (hl),a
        add hl,de
        djnz .l
        ld a,(DROP)
        cp 11                   ; plus d'un etage
        ld a,0
        ld (DROP),a
        jr nc,KILL
        ld hl,XLAND
        ld a,2
        jp SAY

KILL:   ld a,1
        ld (DEAD),a
        ret

; Une ligne toutes les deux images.
CLIMBING: ld a,(FRAME)
        rra
        ret c
        ld a,(SX)
        add a,3
        ld b,a
        ld a,(SY)
        ld c,a
        ld a,(HELD)
        bit 3,a
        jr nz,.up
        bit 4,a
        ret z
        inc c
        call LADAT
        jr nz,.move
        call FLOORAT
        ret z                   ; echelle rompue
        jr .off
.up:    dec c
        call LADAT
        jr nz,.move
        inc c
        call FLOORAT            ; le haut de l'echelle
        ret z
        dec c
        ld a,c
        ld (SY),a
.off:   xor a
        ld (SSTATE),a
        ret
.move:  ld a,c
        ld (SY),a
        ld hl,STEPN
        inc (hl)
        ld a,(hl)
        and 3
        ret nz
        ld hl,XRUNG
        ld a,1
        jp SAY

; ======================================================================
; POTS, CHATS, PIGEONS
; ======================================================================
OBJECTS: ld ix,OBJS
        ld b,OBJN
.l:     push bc
        ld a,(ix+OT)
        or a
        jr z,.next
        TICK
        ld a,(ix+OT)
        cp CAT
        push af
        call c,POTS
        pop af
        push af
        call z,CATS
        pop af
        call nz,.bird
.next:  ld de,OSIZE
        add ix,de
        pop bc
        djnz .l
        ret
.bird:  ret c
        jp BIRDS

; Avance de A 64es de point -> A points entiers.
SPEED:  add a,(ix+OC)
        ld b,a
        and 63
        ld (ix+OC),a
        ld a,b
        rlca
        rlca
        and 3
        ret

; Un pas de cote. Retenue s'il sort de la facade.
SIDE:   ld a,(ix+OX)
        bit 0,(ix+OD)
        jr z,.left
        inc a
        cp 119
        ccf
        jr .set
.left:  sub 1
.set:   ret c
        ld (ix+OX),a
        ret

; Milieu de l'objet, ligne sous ses pieds : corniche ? NZ.
UNDER:  ld a,(ix+OX)
        add a,3
        ld b,a
        ld a,(ix+OY)
        inc a
        ld c,a
        jp FLOORAT

POTS:   ld a,(ix+OS)
        or a
        jr z,.roll
        dec a
        jr z,.fall
        inc (ix+OY)             ; le long d'une echelle
        call UNDER
        ret z
        call LADAT
        ret nz
        jr .land
.fall:  call UNDER
        jr nz,.land
        inc (ix+OY)
        ld a,(ix+OY)
        cp 47
        ret c
.gone:  ld (ix+OT),0
        ret
.land:  ld (ix+OS),0            ; il repart dans l'autre sens
        ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        ld hl,XTHUD
        ld a,2
        jp SAY
.roll:  ld a,(PSPEED)
        call SPEED
        or a
        ret z
        ld b,a
        ld a,(FRAME)            ; le fil l'aide ou le freine
        rra
        jr c,.step
        push bc
        ld a,(ix+OY)
        inc a
        call WIND
        pop bc
        jr z,.step
        inc a
        rra                     ; 1 vers la droite, 0 vers la gauche
        and 1
        cp (ix+OD)
        jr z,.more
        djnz .step
        ret
.more:  inc b
.step:  push bc
        call SIDE
        pop bc
        jr c,.gone
        push bc
        call .check
        pop bc
        ret nz
        djnz .step
        ret
; Z s'il continue de rouler.
.check: call UNDER
        jr nz,.floor
        ld (ix+OS),1
        or 1
        ret
.floor: bit 0,(ix+OX)           ; juste au-dessus d'une echelle ?
        jr z,.on
        call LADAT
        ret z
        ld a,(SY)
        cp (ix+OY)
        jr c,.on
        call RND
        and 3
        jr nz,.on
        ld (ix+OS),2
        or 1
        ret
.on:    xor a
        ret

; Un chat longe sa corniche, monte et descend les echelles vers le ramoneur.
CATS:   ld a,(ix+OS)
        or a
        jr z,.walk
        ld a,(CSPEED)
        srl a
        call SPEED
        or a
        ret z
        ld a,(ix+OX)
        add a,3
        ld b,a
        ld c,(ix+OY)
        ld a,(ix+OS)
        cp 2
        jr z,.down
        dec c
        call LADAT
        jr nz,.set
        inc c
        call FLOORAT
        jr z,.back              ; echelle rompue : il redescend
        dec c
        ld (ix+OS),0
.set:   ld (ix+OY),c
        ret
.back:  ld (ix+OS),2
        ret
.down:  inc c
        call LADAT
        jr nz,.set
        call FLOORAT
        jr z,.up
        ld (ix+OS),0
        ret
.up:    ld (ix+OS),3
        ret
.walk:  ld a,(CSPEED)
        call SPEED
        or a
        ret z
        call SIDE
        jr c,.turn
        ld a,(ix+OX)            ; la corniche continue-t-elle ?
        add a,3
        ld b,a
        bit 0,(ix+OD)
        jr z,.ahead
        add a,4
        jr .look
.ahead: sub 3
.look:  ld b,a
        ld a,(ix+OY)
        inc a
        ld c,a
        call FLOORAT
        jr z,.turn
        bit 0,(ix+OX)
        ret z
        ld a,(ix+OX)
        add a,3
        ld b,a
        ld a,(SY)
        cp (ix+OY)
        ret z
        jr c,.climb
        call LADAT              ; le ramoneur est plus bas
        ret z
        ld a,2
        jr .maybe
.climb: dec c
        call LADAT
        ret z
        ld a,3
.maybe: ld c,a
        ld a,(SSTATE)           ; pas pendant que le ramoneur grimpe
        cp CLIMB
        ret z
        call RND
        and 3
        ret nz
        ld (ix+OS),c
        ret
.turn:  ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        ret

; Un pigeon traverse la facade d'un trait.
BIRDS:  ld a,(BSPEED)
        call SPEED
        or a
        ret z
        ld b,a
.l:     push bc
        call SIDE
        pop bc
        jr c,.gone
        djnz .l
        ret
.gone:  ld (ix+OT),0
        ret

; Une place libre -> IX, sinon retenue.
FREE:   ld ix,OBJS
        ld de,OSIZE
        ld b,OBJN
.l:     ld a,(ix+OT)
        or a
        ret z
        add ix,de
        djnz .l
        scf
        ret

; La pie pousse un pot, un pigeon arrive.
MAGPIE: ld hl,THROWT
        ld a,(hl)
        or a
        jr z,.bird
        dec (hl)
        ld a,(hl)
        cp 8
        jr z,.push
        or a
        jr nz,.bird
        ld a,(THROW)
        ld (hl),a
        call SHOWPIE
        ld hl,OBJS              ; combien de pots ?
        ld de,OSIZE
        ld bc,OBJN*256
.count: ld a,(hl)
        cp POT
        jr nz,.nc
        inc c
.nc:    add hl,de
        djnz .count
        ld a,(MAXPOT)
        cp c
        jr z,.bird
        jr c,.bird
        call FREE
        jr c,.bird
        ld (ix+OT),POT
        ld a,(PIEX)
        ld b,a
        ld a,(PIEDIR)
        ld (ix+OD),a
        or a
        ld a,b
        jr z,.pl
        add a,16
.pl:    sub 8
        ld (ix+OX),a
        ld a,(PIEY)
        ld (ix+OY),a
        ld (ix+OS),0
        ld (ix+OC),0
        ld (ix+OJ),0
        jr .bird
.push:  call PUSHPIE
.bird:  ld hl,BIRDT
        ld a,(hl)
        or a
        ret z
        ld a,(FRAME)
        rra
        ret c
        dec (hl)
        ret nz
        inc (hl)                ; il attend que le ramoneur ait les pieds poses
        ld a,(SSTATE)
        or a
        ret nz
        ld a,(BIRDN)
        ld (hl),a
        call FREE
        ret c
        ld (ix+OT),PIGEON
        ld (ix+OC),0
        ld (ix+OJ),0
        ld a,(SY)               ; a la hauteur du ramoneur
        ld (ix+OY),a
        ld a,(SX)
        cp 60
        ld a,0
        jr nc,.from             ; il vient du cote le plus loin
        inc a
.from:  xor 1
        ld (ix+OD),a
        xor 1
        jr z,.zero
        ld a,118
.zero:  ld (ix+OX),a
        ld hl,XCOO
        ld a,2
        jp SAY

; ======================================================================
; NACELLES, FILS, SUIE
; ======================================================================
; Une nacelle, 3 octets : X, ligne, sens (1 descend, -1 monte). Une ligne
; toutes les trois images.
LIFTS:  ld a,(NLIFT)
        or a
        ret z
        ld hl,LIFTC
        dec (hl)
        ret nz
        ld (hl),3
        ld b,a
        ld hl,LIFTL
.l:     push bc
        ld b,(hl)
        push hl
        inc hl
        ld c,(hl)
        inc hl
        ld d,(hl)
        pop hl
        push hl
        push de
        call LIFTOFF            ; efface l'ancienne place
        pop de
        ld a,c
        add a,d
        pop hl
        push hl
        push af
        ld a,(SSTATE)           ; il monte avec elle
        or a
        jr nz,.free
        ld a,(RIDE)
        cp l
        jr nz,.free
        ld a,(RIDE+1)
        cp h
        jr nz,.free
        ld a,(SY)
        add a,d
        ld (SY),a
.free:  pop af
        cp 11
        jr nz,.top
        ld a,46
.top:   cp 47
        jr nz,.set
        ld a,12
.set:   ld c,a
        pop hl
        push hl
        inc hl
        ld (hl),c
        call LIFTON
        TICK
        pop hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz .l
        ret

; La nacelle en B, ligne C : six caracteres.
LIFTON: call LINEAT
        ld d,a
        ld b,6
.l:     ld a,(hl)
        or d
        ld (hl),a
        inc l
        djnz .l
        ret
LIFTOFF: push bc
        call LINEAT
        cpl
        ld d,a
        ld b,6
.l:     ld a,(hl)
        and d
        ld (hl),a
        inc l
        djnz .l
        pop bc
        ret

; Point B, ligne C -> HL dans BUF, A masque des deux points de la ligne.
LINEAT: ld h,DIV3/256
        ld l,c
        ld a,(hl)
        ld e,a
        rrca
        rrca
        and 15
        rrca
        rrca
        ld h,a
        and 0C0H
        ld l,a
        ld a,b
        rra
        and 63
        or l
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        ld a,e
        and 3
        ld a,3
        ret z
        bit 0,e
        ld a,12
        ret nz
        ld a,48
        ret

; Les epingles des fils a linge defilent, une image sur deux : le fil du milieu
; et les deux autres a tour de role, pour partager le travail.
PEGS:   ld hl,WIRES
        ld b,3
.l:     push bc
        ld a,(FRAME)
        add a,b
        rra
        ld a,(hl)
        inc hl
        ld d,(hl)
        inc hl
        jr c,.no
        or a
        push hl
        call nz,.one
        pop hl
.no:
        pop bc
        djnz .l
        ret
.one:   inc a
        ld c,a                  ; juste sous le fil
        ld a,(FRAME)
        rra
        and 3
        bit 7,d
        jr z,.right
        xor 3
.right: ld b,a                  ; phase : une epingle tous les quatre points
        ld a,1
        inc b
.shift: dec b
        jr z,.pat
        rlca
        jr .shift
.pat:   ld d,a                  ; bits 0 et 1 : caractere pair ; 2, 3 : impair
        ld b,0
        push de
        call LINEAT
        ld c,a                  ; C : masque de la ligne
        pop de
        ld a,d
        and 3
        call PAIRS
        ld e,a                  ; E : motif des caracteres pairs
        ld a,d
        rrca
        rrca
        and 3
        call PAIRS
        ld d,a                  ; D : des impairs
        ld b,8
.c:
        REPT 4
        ld a,(hl)
        xor e
        and c
        xor (hl)
        ld (hl),a
        inc l
        ld a,(hl)
        xor d
        and c
        xor (hl)
        ld (hl),a
        inc l
        ENDR
        TICK
        djnz .c
        ret
; Deux points A -> repetes sur les trois lignes.
PAIRS:  push hl
        ld l,a
        add a,a
        add a,a
        or l
        add a,a
        add a,a
        or l
        pop hl
        ret

; Le sens des fils change toutes les neuf secondes.
; Une cheminee, 4 octets : X, ligne des pieds, horloge, 1 si elle est ramonee.
; Horloge : au repos, puis elle toussote, puis crache.
PUFF    EQU 72
BLOW    EQU 92
SOOT:   ld a,(FRAME)
        and 127
        jr nz,.pipes
        ld hl,WINDT
        inc (hl)
        ld a,(hl)
        rra
        jr c,.pipes
        ld hl,WIRES+1
        ld b,3
.flip:  ld a,(hl)
        neg
        ld (hl),a
        inc hl
        inc hl
        djnz .flip
.pipes: ld a,(NPIPE)
        or a
        ret z
        ld b,a
        ld hl,PIPES
.l:     ld d,(hl)               ; X
        inc hl
        ld e,(hl)               ; ligne
        inc hl
        ld a,(hl)
        inc a
        and 127
        ld (hl),a
        ld c,a
        inc hl
        ld a,(hl)
        or a
        jr nz,.next
        ld a,(SY)               ; le ramoneur est-il devant ?
        ld (hl),a
        ld a,e
        sub (hl)
        ld (hl),0
        cp 8
        jr nc,.next
        ld a,(SX)
        sub d
        add a,4
        cp 9
        jr nc,.next
        ld a,c
        cp BLOW
        jr nc,.burn
        ld a,(SSTATE)
        or a
        jr nz,.next
        ld a,(SY)
        cp e
        jr nz,.next
        ld (hl),1
        push hl
        push bc
        ld b,d
        ld c,e
        call CLEARBOX
        ld hl,IPIPE2
        xor a
        call STAMP
        ld bc,200H
        call SCOREUP
        ld hl,XSWEEP
        ld a,7
        call SAY
        ld hl,PIPELEFT
        dec (hl)
        jr nz,.more
        ld a,(GOAL)
        rra
        jr nc,.more
        ld a,1
        ld (WON),a
.more:  pop bc
        pop hl
        jr .next
.burn:  call KILL
.next:  inc hl
        djnz .l
        ret

; ======================================================================
; RENCONTRES
; ======================================================================
TOUCH:  ld ix,OBJS
        ld b,OBJN
.l:     ld a,(ix+OT)
        or a
        jr z,.next
        ld a,(ix+OX)
        ld hl,SX
        sub (hl)
        jr nc,.p
        neg
.p:     ld c,a                  ; C : ecart de cote
        ld a,(SY)
        sub (ix+OY)
        ld d,a                  ; D : positif si l'objet est plus haut
        ld a,(BRUSH)
        or a
        jr z,.hands
        ld a,c
        cp 11
        jr nc,.next
        ld a,d
        add a,3
        cp 8
        jr nc,.next
        ld (ix+OT),0
        push bc
        ld bc,300H
        call SCOREUP
        ld hl,XSMASH
        ld a,6
        call SAY
        pop bc
        jr .next
.hands: ld a,c
        cp 4
        jr nc,.next
        ld a,d                  ; -1 a 3 : ils se touchent
        inc a
        cp 5
        jr c,.hit
        ld a,(SSTATE)           ; il saute par-dessus
        cp JUMP
        jr nz,.next
        ld a,d
        add a,8
        cp 7
        jr nc,.next
        ld a,c
        cp 3
        jr nc,.next
        ld a,(ix+OJ)
        or a
        jr nz,.next
        ld (ix+OJ),1
        push bc
        ld bc,100H
        call SCOREUP
        ld hl,XOVER
        ld a,5
        call SAY
        pop bc
        jr .next
.hit:   call KILL
.next:
        TICK
        ld de,OSIZE
        add ix,de
        dec b
        jp nz,.l

; Les objets poses : X, ligne des pieds, nature (1 brosse, 2 bijou, 0 rien).
        ld hl,GIFTS
        ld b,4
.g:     ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld a,(hl)
        or a
        jr z,.ng
        ld a,(SX)
        sub d
        add a,5
        cp 11
        jr nc,.ng
        ld a,e
        ld c,a
        ld a,(SY)
        sub c
        add a,4
        cp 5
        jr nc,.ng
        ld a,(hl)
        ld (hl),0
        push hl
        push bc
        push af
        ld b,d
        call CLEARBOX
        pop af
        dec a
        jr nz,.jewel
        ld a,1
        ld (BRUSH),a
        ld a,120                ; environ huit secondes
        ld (BRUSHC),a
        ld hl,XBRUSH
        ld a,6
        jr .say
.jewel: ld bc,500H
        call SCOREUP
        ld hl,XJEWEL
        ld a,7
.say:   call SAY
        pop bc
        pop hl
.ng:    inc hl
        djnz .g
        ld a,(GOAL)             ; en haut : la facade est franchie
        rra
        ret c
        ld a,(SY)
        cp 7
        ret nz
        ld a,(SSTATE)
        or a
        ret nz
        inc a
        ld (WON),a
        ret

; La prime baisse de 100 points toutes les 50 images.
TIMERS: ld hl,PRIZEC
        dec (hl)
        ret nz
        ld (hl),50
        ld hl,PRIZE
        ld a,(hl)
        or a
        jp z,KILL
        dec (hl)
        ld a,(hl)
        cp 6
        jr nc,HUDPRIZE
        ld hl,XALARM
        ld a,4
        call SAY
HUDPRIZE: ld a,(PRIZE)
        ld hl,VIDEO+43
        jp PUT2

; ======================================================================
; AFFICHAGE
; ======================================================================
SHOW:   ld hl,UNDO
        ld (UPTR),hl
        call SPRITES
        call BLIT
        call ERASE
        jp PEGS

SPRITES: ld a,(NPIPE)           ; la suie
        or a
        jr z,.things
        ld b,a
        ld hl,PIPES
.pipe:  push bc
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        sub 4
        ld c,a
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        push hl
        bit 0,e
        jr nz,.clean
        cp PUFF
        jr c,.clean
        ld hl,IPUFF
        cp BLOW
        jr c,.puff
        ld hl,ISOOT
        ld a,(FRAME)
        and 4
        jr z,.puff
        ld hl,ISOOT2
.puff:  ld a,(FRAME)
        rra
        rra
        rra
        and 1
        call DRAW
.clean: pop hl
        pop bc
        djnz .pipe
.things: ld ix,OBJS
        ld b,OBJN
.l:     push bc
        ld a,(ix+OT)
        or a
        jr z,.next
        dec a
        ld hl,IPOTS
        jr z,.pot
        dec a
        ld hl,ICATS
        jr z,.cat
        ld hl,IBIRDS
        ld a,(FRAME)
        and 4
        jr .two
.cat:   ld a,(FRAME)
        and 8
        jr .two
.pot:   ld a,(ix+OX)            ; il culbute, selon sa place
        and 4
.two:   jr z,.draw
        ld e,(hl)
        inc e
        ld d,0
        add hl,de
.draw:  ld b,(ix+OX)
        ld c,(ix+OY)
        ld a,(ix+OD)
        call DRAW
.next:  ld de,OSIZE
        add ix,de
        pop bc
        djnz .l
        ld a,(FLYY)             ; la pie s'envole
        or a
        jr z,.sweep
        ld c,a
        ld a,(FLYX)
        ld b,a
        ld a,(FRAME)
        and 4
        ld hl,IFLY
        jr z,.fly
        ld hl,IFLY2
.fly:   ld a,1
        call DRAW
.sweep: ld a,(SX)
        ld b,a
        ld a,(SY)
        ld c,a
        ld hl,(SIMG)
        ld a,h
        or l
        jr nz,.pose
        call POSE
.pose:  ld a,(SFACE)
        call DRAW
        ld a,(BRUSH)
        or a
        ret z
        ld a,(BRUSHC)           ; elle clignote avant de s'user
        cp 24
        jr nc,.show
        and 2
        ret z
.show:  ld a,(SY)
        ld c,a
        ld a,(FRAME)
        and 4
        jr z,.low
        dec c
        dec c
        dec c
.low:   ld a,(SFACE)
        or a
        ld a,(SX)
        jr z,.lside
        add a,7
        cp 119
        ret nc
        jr .put
.lside: sub 7
        ret c
.put:   ld b,a
        ld hl,IBRUSH
        ld a,(SFACE)
        jr DRAW

; Le dessin du ramoneur -> HL. Garde BC.
POSE:   ld a,(SSTATE)
        ld hl,IJUMP
        cp CLIMB
        jr z,.climb
        or a
        ret nz
        ld hl,IFRONT
        ld a,(SVX)
        or a
        ret z
        ld a,(STEPN)
        and 4
        ld hl,IWALK
        ret z
        ld hl,IWALK2
        ret
.climb: ld hl,ICLIMB
        ld a,c
        and 2
        ret z
        ld hl,ICLIMB2
        ret

; Dessin HL (nombre de lignes, puis un octet par ligne, tourne a gauche), X en B, pieds en C ;
; A : 1 s'il regarde a droite. Un lisere noir d'un point le detache du decor.
; Ce qu'il cache va dans UNDO : trois rangees de cinq caracteres, l'adresse.
DRAW:   ld (DFACE),a
        ld a,(hl)
        inc hl
        ld (DROWS),a
        push hl
        neg
        add a,c
        inc a                   ; ligne du haut
        ld l,a
        ld h,DIV3/256
        ld d,(hl)
        ld a,b
        and 1
        ld (DODD),a
        ld a,b
        rra
        and 63
        ld b,a                  ; colonne
        ld a,d
        and 3CH                 ; rangee x 4, soit l'adresse / 16
        rlca
        rlca
        rlca
        rlca
        ld h,a
        and 0C0H
        or b
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        ld c,3                  ; C : les deux points de la ligne
        ld a,d
        and 3
        jr z,.line
        ld c,12
        dec a
        jr z,.line
        ld c,48
.line:  push hl
        push bc
        TICK
        ld de,(UPTR)
        push hl
        ld bc,64
        REPT 5
        ldi
        ENDR
        add hl,bc
        ld c,64
        REPT 5
        ldi
        ENDR
        add hl,bc
        ld c,64
        REPT 5
        ldi
        ENDR
        pop bc
        ex de,hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (UPTR),hl
        TICK
        pop bc
        pop hl
        pop de                  ; DE : les octets du dessin
        ld a,(DROWS)
        ld b,a
.row:   push bc
        ld a,(DFACE)
        or a
        ld a,(de)
        inc de
        push de
        jr nz,.right
        ld e,a
        ld d,REVT/256
        ld a,(de)
.right: ld e,a
        ld a,(DODD)             ; S : les points, 9 bits au plus, dans DE
        or a
        ld d,0
        jr z,.even
        sla e
        rl d
.even:  ld a,e                  ; M : les memes et leurs voisins, dans B
        add a,a
        or e
        ld b,a
        ld a,d
        rra
        ld a,e
        rra
        or b
        ld b,a
        ld a,d                  ; cinquieme caractere
        or a
        ld a,3FH
        jr nz,.hi
        bit 7,e
        ld a,15H
        jr nz,.hi
        xor a
.hi:    ld (DHI),a
        ld a,d
        or a
        jr z,.lo
        ld d,15H
.lo:
        TICK
        bit 0,c                 ; amene les points sur la ligne
        jr nz,.ready
        rlc e
        rlc e
        rlc b
        rlc b
        bit 2,c
        jr nz,.ready
        rlc e
        rlc e
        rlc b
        rlc b
.ready:
        REPT 4
        ld a,b
        and c
        cpl
        and (hl)
        ld (hl),a
        ld a,e
        and c
        or (hl)
        ld (hl),a
        inc l
        rrc e
        rrc e
        rrc b
        rrc b
        ENDR
        ld a,(DHI)
        and c
        cpl
        and (hl)
        ld (hl),a
        ld a,d
        and c
        or (hl)
        ld (hl),a
        ld a,l
        sub 4
        ld l,a
        pop de
        pop bc
        rlc c                   ; ligne suivante
        rlc c
        bit 6,c
        jr z,.same
        ld c,3
        ld a,l
        add a,64
        ld l,a
        jr nc,.same
        inc h
.same:
        TICK
        dec b
        jp nz,.row
        ret

; Un dessin qui reste dans le decor.
STAMP:  push hl
        ld hl,UNDO
        ld (UPTR),hl
        pop hl
        jp DRAW

ERASE:  ld hl,(UPTR)
.l:     ld a,l
        or a
        ret z
        ld bc,-17
        add hl,bc
        push hl
        ld bc,15
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        push hl
        ld b,3
.r:
        REPT 5
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ENDR
        ld a,e
        add a,59
        ld e,a
        jr nc,.nc
        inc d
.nc:    djnz .r
        TICK
        pop hl
        jr .l

; Vide cinq caracteres sur quatre lignes : X en B, pieds en C. Garde BC.
CLEARBOX: push bc
        ld a,4
.l:     push af
        push bc
        call LINEAT
        cpl
        ld d,a
        REPT 5
        ld a,(hl)
        and d
        ld (hl),a
        inc l
        ENDR
        pop bc
        dec c
        pop af
        dec a
        jr nz,.l
        pop bc
        ret

; La pie, dans le decor : au repos, ou poussant un pot.
SHOWPIE: ld hl,IPIE
        jr PIEPUT
PUSHPIE: ld hl,IPIE2
PIEPUT: push hl
        call HIDEPIE
        pop hl
        ld a,(PIEDIR)
        jp STAMP
HIDEPIE: ld a,(PIEX)
        ld b,a
        ld a,(PIEY)
        ld c,a
        jr CLEARBOX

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

SCREEN: ld hl,VIDEO
CLEAR:  ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),80H
        ldir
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

; BC en decimal code : ajoute au score. Une vie de plus tous les 5 000 points.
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
        ld hl,VIDEO+6
        ld de,SCORE+2
        call PUT6
        TICK
        ld a,(SCORE+1)          ; milliers et centaines
        cp 50H
        ccf
        ld a,(SCORE+2)
        adc a,a                 ; un pas tous les 5 000
        ld hl,EXTRA
        cp (hl)
        ret z
        ld (hl),a
        ld hl,LIVES
        ld a,(hl)
        cp 9
        ret nc
        inc (hl)
        ld hl,XLIFE
        ld a,8
        call SAY

HUDLIVES: ld a,(LIVES)
        add a,'0'
        ld (VIDEO+33),a
        ret

HUD:    ld ix,PANELS
        call WORDS
        ld hl,VIDEO+6
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+20
        ld de,BEST+2
        call PUT6
        call HUDLIVES
        ld a,(ROUND)
        add a,a
        ld b,a
        ld a,(STAGE)
        dec a
        ld c,a
        rrca
        rrca
        and 1
        add a,b
        inc a
        add a,'0'
        ld (VIDEO+59),a
        ld a,c
        and 3
        add a,'1'
        ld (VIDEO+61),a
        jp HUDPRIZE

; ======================================================================
; UNE FACADE
; ======================================================================
; En tete : but (1 : ramoner toutes les cheminees), X et ligne de depart, X,
; ligne et sens de la pie, images entre deux pots, delai des pigeons, prime.
; Puis des listes finies par 255 : corniches (ligne, premier et dernier
; caractere), fils (ligne, sens), echelles (caractere, lignes du haut et du
; bas), cheminees (X, ligne, horloge), nacelles (X, ligne, sens), chats (X,
; ligne), objets (X, ligne, nature).
BUILD:  ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld hl,BUF
        call CLEAR
        ld hl,FLOORS
        ld de,FLOORS+1
        ld bc,1023
        ld (hl),0
        ldir
        ld a,(DEMO)             ; la demonstration est toujours la meme
        or a
        ld hl,1862
        jr nz,.seed
        ld a,r
        ld hl,(SEED)
        xor l
        or 1
        ld l,a
.seed:  ld (SEED),hl
        call STAGEAT
        ld bc,200               ; passe le nom et le conseil
        xor a
        cpir
        cpir
        ld de,HEAD
        ld bc,9
        ldir
        push hl
        ld a,(ROUND)            ; quartier
        add a,a
        ld b,a
        ld a,(STAGE)
        dec a
        rrca
        rrca
        and 1
        add a,b
        cp 5
        jr c,.lv
        ld a,4
.lv:    ld b,a
        add a,a
        add a,a
        add a,a                 ; x 8
        ld c,a
        add a,54
        ld (PSPEED),a
        ld a,c
        add a,28
        ld (CSPEED),a
        ld a,c
        add a,72
        ld (BSPEED),a
        ld a,b
        add a,4
        cp 7
        jr c,.mp
        ld a,6
.mp:    ld (MAXPOT),a
        ld a,(THROW)
        or a
        jr z,.nt
        sub c
        ld (THROW),a
        ld a,40
        ld (THROWT),a
.nt:    ld a,(BIRDN)
        ld (BIRDT),a
        ld a,50
        ld (PRIZEC),a
        ld a,1
        ld (SFACE),a
        ld (LIFTC),a
        pop hl

.floor: ld a,(hl)               ; corniches
        inc hl
        cp 255
        jr z,.wires
        ld c,a
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        sub b
        inc a
        call LEDGE
        pop hl
        jr .floor
.wires: ld ix,WIRES
.wire:  ld a,(hl)
        inc hl
        cp 255
        jr z,.lads
        ld (ix+0),a
        ld c,a
        ld a,(hl)
        inc hl
        ld (ix+1),a
        inc ix
        inc ix
        push hl
        push ix
        ld b,0
        ld a,64
        call LEDGE
        pop ix
        pop hl
        jr .wire
.lads:  ld a,(hl)
        inc hl
        cp 255
        jr z,.pipes
        ld b,a
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        call LADDER
        pop hl
        jr .lads
.pipes: ld ix,PIPES
.pipe:  ld a,(hl)
        inc hl
        cp 255
        jr z,.lifts
        ld (ix+0),a
        ld b,a
        ld a,(hl)
        inc hl
        ld (ix+1),a
        ld c,a
        ld a,(hl)
        inc hl
        ld (ix+2),a
        ld (ix+3),0
        ld de,4
        add ix,de
        push hl
        push ix
        ld hl,NPIPE
        inc (hl)
        ld hl,PIPELEFT
        inc (hl)
        ld hl,IPIPE
        xor a
        call STAMP
        pop ix
        pop hl
        jr .pipe
.lifts: ld de,LIFTL
.lift:  ld a,(hl)
        inc hl
        cp 255
        jr z,.cats
        ld (de),a
        inc de
        ldi
        ldi
        ld a,(NLIFT)
        inc a
        ld (NLIFT),a
        jr .lift
.cats:  ld ix,OBJS
.cat:   ld a,(hl)
        inc hl
        cp 255
        jr z,.gifts
        ld (ix+OT),CAT
        ld (ix+OX),a
        ld a,(hl)
        inc hl
        ld (ix+OY),a
        and 1
        ld (ix+OD),a
        ld de,OSIZE
        add ix,de
        jr .cat
.gifts: ld ix,GIFTS
.gift:  ld a,(hl)
        inc hl
        cp 255
        jr z,.pie
        ld (ix+0),a
        ld b,a
        ld a,(hl)
        inc hl
        ld (ix+1),a
        ld c,a
        ld a,(hl)
        inc hl
        ld (ix+2),a
        ld de,3
        add ix,de
        push hl
        push ix
        dec a
        ld hl,IBRUSH
        jr z,.gb
        ld hl,IJEWEL
.gb:    ld a,1
        call STAMP
        pop ix
        pop hl
        jr .gift
.pie:   jp SHOWPIE

; Donnees de la facade STAGE -> HL, sur son nom.
STAGEAT: ld a,(STAGE)
        dec a
        ld e,a
        ld d,0
        ld hl,STAGETAB
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; Corniche : ligne C, premier caractere B, A caracteres.
LEDGE:  ld (COUNT),a
        ld a,b
        add a,a
        ld b,a
        push bc
        call LINEAT
        call .fill              ; la ligne pleine
        pop bc
        push bc
        inc c
        ld a,c
        cp 48
        jr z,.bits
        call LINEAT
        and 55H                 ; dessous, un point sur deux
        call .fill
.bits:  pop bc
        ld a,(COUNT)
.b:     push af
        push bc
        ld h,FLOORS/256
        call SETBIT
        pop bc
        inc b
        inc b
        pop af
        dec a
        jr nz,.b
        ret
.fill:  ld d,a
        ld a,(COUNT)
        ld b,a
.f:     ld a,(hl)
        or d
        ld (hl),a
        inc l
        djnz .f
        ret

SETBIT: call BITAT
        ld a,(de)
        or (hl)
        ld (hl),a
        ret

; Echelle : caractere B, de la ligne C a la ligne A.
LADDER: sub c
        ld (COUNT),a
        ld a,b
        add a,a
        ld b,a
        push bc
        inc b
        inc b
        ld h,LADS/256
        call SETBIT
        pop bc
.l:     ld hl,COUNT
        dec (hl)
        ret z
        inc c
        push bc
        call LINEAT
        ld d,a
        ld a,(COUNT)
        rra
        jr c,.rung
        ld a,d                  ; les montants
        and 15H
        or (hl)
        ld (hl),a
        inc l
        inc l
        ld a,d
        and 2AH
        or (hl)
        ld (hl),a
        jr .bit
.rung:  ld b,3
.r:     ld a,(hl)
        or d
        ld (hl),a
        inc l
        djnz .r
.bit:   pop bc
        push bc
        inc b
        inc b
        ld h,LADS/256
        call SETBIT
        pop bc
        jr .l

; ======================================================================
; PAGES
; ======================================================================
; Avant de grimper : le numero, le nom, un conseil.
CARD:   call SCREEN
        ld hl,VIDEO+4*64+25
        ld de,TQUARTER
        call PUTSW
        inc hl
        ld a,(ROUND)
        add a,a
        ld b,a
        ld a,(STAGE)
        dec a
        rrca
        rrca
        and 1
        add a,b
        inc a
        call PUT2
        ld hl,VIDEO+5*64+25
        ld de,TFACADE
        call PUTSW
        inc hl
        inc hl
        ld a,(STAGE)
        dec a
        and 3
        inc a
        call PUT2
        call STAGEAT
        ex de,hl
        ld b,8
        call CENTRE
        ld b,10
        call CENTRE
        ld hl,JCARD
        call PLAYALL
        ld a,45
.wait:  push af
        ld a,1
        call FREEZE
        ld a,(KEYS)
        and 80H
        pop bc
        ret nz
        ld a,b
        dec a
        jr nz,.wait
        ret

; Texte DE au milieu de la rangee B. DE passe au suivant.
CENTRE: push de
        ld c,64
.len:   ld a,(de)
        inc de
        dec c
        or a
        jr nz,.len
        inc c
        srl c
        ld a,b
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,VIDEO/256
        add hl,bc
        pop de
        jp PUTSW

; La brosse d'or est retrouvee.
FINALE: ld a,(DEMO)
        or a
        ret nz
        call SCREEN
        ld ix,ENDW
        call WORDS
        ld hl,BUF
        call CLEAR
        ld hl,JEND
        call PLAYALL
        ld a,60
        jp FREEZE

DRAWTITLE: call SCREEN
        ld hl,BUF
        call CLEAR
        ld hl,LOGO
        ld de,BUF+64
        ld bc,192
        ldir
        ld ix,TITLEW
        call WORDS
        ld hl,VIDEO+10
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+57
        ld de,BEST+2
        call PUT6
SHOWFIRST: ld hl,BUF+13*64+30
        ld a,(FIRST)
        call PUT2
; Sur la page de titre, les personnages remuent sur place.
PARADE: ld hl,FRAME
        ld a,(hl)
        add a,4
        ld (hl),a
        ld hl,UNDO
        ld (UPTR),hl
        ld ix,CREW
        ld b,4
.l:     push bc
        ld l,(ix+0)
        ld h,(ix+1)
        ld a,(FRAME)
        and 4
        jr z,.one
        ld e,(hl)
        inc e
        ld d,0
        add hl,de
.one:   ld b,(ix+2)
        ld c,(ix+3)
        ld de,4
        add ix,de
        ld a,1
        call DRAW
        pop bc
        djnz .l
        call BLIT
        jp ERASE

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
        inc hl
        ret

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

; Texte DE, fini par 0, en HL.
PUTSW:  ld a,(de)
        inc de
        or a
        ret z
        ld (hl),a
        inc hl
        jr PUTSW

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

; La musique du jeu : une basse qui se promene, une note toutes les six images.
MUSIC:  ld a,(HUMON)
        or a
        ret z
        ld a,(DEAD)
        ld hl,WON
        or (hl)
        jr nz,QUIET
        ld hl,MUSN
        inc (hl)
        ld a,(hl)
        cp 6
        jr c,.hold
        ld (hl),0
        ld hl,MUSI
        ld a,(hl)
        inc a
        and 63
        ld (hl),a
.hold:  ld a,(MUSN)
        cp 4                    ; les notes sont detachees
        jr nc,QUIET
        ld a,(BRUSH)
        or a
        ld de,BRUSHM            ; la brosse a son air a elle
        ld a,(MUSI)
        jr z,.calm
        and 15
        jr .note
.calm:  ld de,SONG
.note:  ld l,a
        ld h,0
        add hl,de
        ld a,(hl)
        or a
        jr z,QUIET
        exx
        ld e,a
        ld d,0
        ld c,3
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
; DONNEES
; ======================================================================
        ORG ($+255)//256*256
; Ligne de points -> rangee x 4, plus la ligne dans la rangee, de 0 a 2.
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16,17,18,20,21,22,24,25,26,28,29,30
        DB 32,33,34,36,37,38,40,41,42,44,45,46,48,49,50,52,53,54,56,57,58,60,61,62
BITS:   DB 1,2,4,8,16,32,64,128          ; dans la meme page que DIV3

; Les dessins : nombre de lignes, puis huit points par ligne. Tous regardent a
; gauche ; DRAW les retourne.
IFRONT: DB 5                        ; le ramoneur, de face
        GFX "..XXXX.."
        GFX ".XXXXXX."
        GFX "..X..X.."
        GFX ".XXXXXX."
        GFX "..X..X.."
IWALK:  DB 5                        ; il marche
        GFX "..XXXX.."
        GFX ".XXXXX.."
        GFX "...XXX.."
        GFX ".XXXXXX."
        GFX ".X...X.."
IWALK2: DB 5
        GFX "..XXXX.."
        GFX ".XXXXX.."
        GFX "...XXX.."
        GFX "..XXXX.."
        GFX "...XX..."
IJUMP:  DB 5                        ; il saute
        GFX "..XXXX.."
        GFX "XXXXXX.X"
        GFX ".X.XXXX."
        GFX "..XXXX.."
        GFX "XX....XX"
ICLIMB: DB 5                        ; il grimpe
        GFX "..XXXX.."
        GFX "X.XXXX.."
        GFX "XXXXXXX."
        GFX "..XXXX.X"
        GFX "..XX...."
ICLIMB2:DB 5
        GFX "..XXXX.."
        GFX "..XXXX.X"
        GFX ".XXXXXXX"
        GFX "X.XXXX.."
        GFX "....XX.."
IDEAD:  DB 3                        ; a terre
        GFX "X.X....."
        GFX "XXXXXX.X"
        GFX "XXXXXXXX"
IDEAD2: DB 5
        GFX "X......X"
        GFX ".XXXXXX."
        GFX "..X..X.."
        GFX ".XXXXXX."
        GFX "..XXXX.."
IPOTS:  DB 3                        ; pot de fleurs, debout puis couche
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX "..XXXX.."
        DB 3
        GFX ".XX....."
        GFX ".XXXXXX."
        GFX ".XX....."
ICATS:  DB 4                        ; chat
        GFX "X.X....X"
        GFX "XXX...X."
        GFX ".XXXXXX."
        GFX ".X.X.X.X"
        DB 4
        GFX "X.X...X."
        GFX "XXX....X"
        GFX ".XXXXXX."
        GFX "..X.X.X."
IBIRDS: DB 3                        ; pigeon
        GFX "....XX.."
        GFX "XXXXXXXX"
        GFX "........"
        DB 3
        GFX "........"
        GFX "XXXXXXXX"
        GFX "...XXX.."
IPIE:   DB 4                        ; la pie, puis elle pousse un pot
        GFX ".XX....."
        GFX "XX.X...."
        GFX ".XXXXX.."
        GFX "..X.XXXX"
IPIE2:  DB 4
        GFX "..XX...."
        GFX "XXX.XX.."
        GFX ".XXXXXXX"
        GFX "..X.X..."
IFLY:   DB 4                        ; elle s'envole
        GFX "....X..."
        GFX "XX..XX.."
        GFX ".XXXXXXX"
        GFX "........"
IFLY2:  DB 4
        GFX "........"
        GFX "XX......"
        GFX ".XXXXXXX"
        GFX "...XX..."
IPIPE:  DB 4                        ; cheminee, puis ramonee
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX "..XXXX.."
        GFX "..XXXX.."
IPIPE2: DB 4
        GFX ".XXXXXX."
        GFX "..X..X.."
        GFX "..X..X.."
        GFX "..X..X.."
IPUFF:  DB 2                        ; elle toussote
        GFX "...X...."
        GFX "..X.X..."
ISOOT:  DB 4                        ; elle crache
        GFX ".XX.XXX."
        GFX "XXXXXX.X"
        GFX ".XXXXXX."
        GFX "...XX..."
ISOOT2: DB 4
        GFX "XXX.XX.."
        GFX "X.XXXXXX"
        GFX ".XXXXXX."
        GFX "..XXX..."
IBRUSH: DB 3                        ; la brosse
        GFX "XX......"
        GFX "XXXXXXX."
        GFX "XX......"
IJEWEL: DB 3                        ; bijou vole
        GFX "..XXXX.."
        GFX ".XX..XX."
        GFX "...XX..."
LOGO:
        SEMI ".........XX.....XX...XXXX...XX....XX.XXXXXXXX.XXXXXXXX.......XXXXXXXX.XX....XX.......XX......XX...XXXX...XXXX.XXXXXX............",".........XXX...XXX..XXXXXX..XXX...XX.XXXXXXXX.XXXXXXXX.......XXXXXXXX.XXX...XX.......XX......XX..XXXXXX..XXXX.XXXXXXX...........",".........XXXX.XXXX.XX....XX.XXXX..XX....XX....XX.............XX.......XXXX..XX.......XX.......X.XX....XX..XX..XX....XX.........."
        SEMI ".........XX.XXX.XX.XX....XX.XX.XX.XX....XX....XX.............XX.......XX.XX.XX.......XX......X..XX....XX..XX..XX....XX..........",".........XX..X..XX.XX....XX.XX..XXXX....XX....XXXXXX...XXXXX.XXXXXX...XX..XXXX.XXXXX.XX.........XXXXXXXX..XX..XXXXXXX...........",".........XX.....XX.XX....XX.XX...XXX....XX....XX.............XX.......XX...XXX.......XX.........XXXXXXXX..XX..XXXXXX............"
        SEMI ".........XX.....XX.XX....XX.XX....XX....XX....XX.............XX.......XX....XX.......XX.........XX....XX..XX..XX..XX............",".........XX.....XX..XXXXXX..XX....XX....XX....XXXXXXXX.......XXXXXXXX.XX....XX.......XXXXXXX....XX....XX.XXXX.XX...XX...........",".........XX.....XX...XXXX...XX....XX....XX....XXXXXXXX.......XXXXXXXX.XX....XX.......XXXXXXX....XX....XX.XXXX.XX....XX.........."
; Page de titre : dessin, place.
CREW:   DW IWALK
        DB 4,20
        DW IPOTS
        DB 4,26
        DW ICATS
        DB 4,33
        DW IBIRDS
        DB 4,40
PANELS: DW VIDEO,TSCORE
        DW VIDEO+13,TBEST
        DW VIDEO+28,TLIVES
        DW VIDEO+37,TPRIZE
        DW VIDEO+45,TZERO
        DW VIDEO+52,TFACADE
        DW VIDEO+60,TDASH
        DW 0
TITLEW: DW VIDEO+4,TSCORE
        DW VIDEO+50,TBEST
        DW BUF+5*64+10,TT1
        DW BUF+6*64+10,TT2
        DW BUF+7*64+10,TT3
        DW BUF+8*64+10,TT4
        DW BUF+9*64+10,TT5
        DW BUF+10*64+10,TT6
        DW BUF+11*64+10,TT7
        DW BUF+12*64+10,TT8
        DW BUF+13*64+14,TSTART
        DW BUF+14*64+10,TMOVES
        DW BUF+15*64+1,TKEYS
        DW 0
ENDW:   DW VIDEO+5*64+20,TEND1
        DW VIDEO+7*64+17,TEND2
        DW VIDEO+9*64+8,TEND3
        DW 0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TLIVES: DB "VIES",0
TPRIZE: DB "PRIME",0
TZERO:  DB "00",0
TFACADE: DB "FACADE",0
TDASH:  DB "-",0
TQUARTER: DB "QUARTIER",0
TT1:    DB "LA PIE A VOLE VOTRE BROSSE D'OR. POURSUIVEZ-LA",0
TT2:    DB "JUSQU'EN HAUT DE CHAQUE FACADE.",0
TT3:    DB "SAUTEZ PAR-DESSUS LES POTS, LES CHATS, LES PIGEONS.",0
TT4:    DB "UN FIL A LINGE VOUS EMPORTE. IL CHANGE DE SENS.",0
TT5:    DB "UNE CHEMINEE TOUSSOTE, PUIS CRACHE SA SUIE.",0
TT6:    DB "UNE BROSSE BALAIE TOUT, HUIT SECONDES,",0
TT7:    DB "MAIS ELLE EMPECHE DE SAUTER ET DE GRIMPER.",0
TT8:    DB "TOMBER DE PLUS D'UN ETAGE EST MORTEL.",0
TSTART: DB "DEPART : FACADE      < >",0
TMOVES: DB "FLECHES : MARCHER, GRIMPER   ESPACE : SAUTER",0
TKEYS:  DB "ESPACE POUR COMMENCER   P : PAUSE   M : MUSIQUE   BREAK : FIN",0
TOVER:  DB " FIN DE PARTIE ",0
TPAUSE: DB "   PAUSE   ",0
TEND1:  DB "LA BROSSE EST RETROUVEE",0
TEND2:  DB "MAIS LA PIE EST DEJA REVENUE.",0
TEND3:  DB "AU QUARTIER SUIVANT, LES POTS ROULENT PLUS VITE.",0

; ======================================================================
; LES FACADES
; ======================================================================
STAGETAB: DW S1,S2,S3,S4,S5,S6,S7,S8
S1:     DB "LA COUR",0
        DB "LES POTS ROULENT, ET PRENNENT PARFOIS LES ECHELLES.",0
        DB 0,8,46,6,16,1,110,0,50
        DB 47,0,63,37,0,57,27,6,63,17,0,57,8,18,40,255  ; corniches
        DB 255  ; fils
        DB 51,37,47,22,37,41,22,43,47,8,27,37,30,27,37,51,17,27  ; echelles
        DB 38,17,21,38,23,27,26,8,17,255
        DB 255  ; cheminees
        DB 255  ; nacelles
        DB 255  ; chats
        DB 84,36,1,114,26,2,66,7,2,255  ; objets
S2:     DB "LE LINGE",0
        DB "LES FILS DEFILENT, PUIS CHANGENT DE SENS.",0
        DB 0,8,46,50,7,1,100,0,50
        DB 47,0,63,27,0,24,27,30,63,8,24,44,255  ; corniches
        DB 37,1,17,255,255  ; fils
        DB 55,37,47,30,37,41,30,43,47,4,27,37,46,27,31,46,33,37  ; echelles
        DB 58,17,27,18,17,21,18,23,27,36,8,17,255
        DB 76,46,0,98,26,64,255  ; cheminees
        DB 255  ; nacelles
        DB 100,46,255  ; chats
        DB 30,36,2,84,36,1,2,16,2,255  ; objets
S3:     DB "L'ECHAFAUDAGE",0
        DB "SAUTEZ DE NACELLE EN NACELLE. GARE AUX PIGEONS.",0
        DB 0,14,39,98,7,0,80,60,50
        DB 40,0,17,30,0,11,34,32,41,21,32,41,37,56,63,27,56,63  ; corniches
        DB 17,56,63,8,44,63,255
        DB 255  ; fils
        DB 2,30,40,58,27,37,60,17,27,57,8,17,255  ; echelles
        DB 255  ; cheminees
        DB 44,40,255,44,23,255,92,14,1,92,31,1,255  ; nacelles
        DB 255  ; chats
        DB 14,29,2,72,33,2,255  ; objets
S4:     DB "LES CHEMINEES",0
        DB "RAMONEZ-LES TOUTES, QUAND ELLES NE FUMENT PAS.",0
        DB 1,8,46,58,7,0,0,0,60
        DB 47,0,63,37,0,27,37,33,63,27,0,63,17,6,57,8,26,36  ; corniches
        DB 255
        DB 255  ; fils
        DB 3,37,47,57,37,47,18,27,37,44,27,37,8,17,27,52,17,27  ; echelles
        DB 255
        DB 56,46,0,18,36,40,74,36,90,60,26,20,32,16,70,86,16,110  ; cheminees
        DB 255
        DB 255  ; nacelles
        DB 100,26,60,16,255  ; chats
        DB 114,36,2,4,26,1,255  ; objets
S5:     DB "LES TOITS",0
        DB "LA CORNICHE EST ROMPUE : PRENEZ DE L'ELAN.",0
        DB 0,110,46,112,16,0,105,0,50
        DB 47,0,63,37,6,63,27,0,26,27,32,57,17,6,63,8,22,44  ; corniches
        DB 255
        DB 255  ; fils
        DB 9,37,47,36,37,41,36,43,47,51,27,37,20,27,31,20,33,37  ; echelles
        DB 9,17,27,40,17,21,40,23,27,38,8,17,255
        DB 255  ; cheminees
        DB 255  ; nacelles
        DB 80,26,255  ; chats
        DB 34,36,1,2,26,2,48,7,2,255  ; objets
S6:     DB "LA GRANDE LESSIVE",0
        DB "TROIS FILS, ET DEUX CHATS QUI ONT LE PIED SUR.",0
        DB 0,110,46,48,7,1,120,0,60
        DB 47,0,63,8,20,44,255  ; corniches
        DB 37,255,27,1,17,255,255  ; fils
        DB 4,37,47,40,37,41,40,43,47,57,27,37,24,27,31,24,33,37  ; echelles
        DB 4,17,27,46,17,21,46,23,27,39,8,17,255
        DB 50,46,0,255  ; cheminees
        DB 255  ; nacelles
        DB 30,36,90,26,255  ; chats
        DB 76,36,1,30,26,2,110,16,2,255  ; objets
S7:     DB "LES NACELLES",0
        DB "TROIS COLONNES, ET LE VIDE EN DESSOUS.",0
        DB 0,4,39,84,7,0,75,75,60
        DB 40,0,9,20,23,28,41,40,48,17,59,63,8,34,63,255  ; corniches
        DB 255  ; fils
        DB 60,8,17,255  ; echelles
        DB 255  ; cheminees
        DB 26,40,255,26,23,255,64,14,1,64,31,1,102,40,255,102,23,255  ; nacelles
        DB 255
        DB 255  ; chats
        DB 48,19,2,82,40,2,255  ; objets
S8:     DB "LA BROSSE D'OR",0
        DB "SEPT CHEMINEES, ET LA BROSSE EST A VOUS.",0
        DB 1,60,46,28,7,1,0,110,60
        DB 47,0,63,37,4,30,37,36,59,27,0,22,27,28,63,17,4,34  ; corniches
        DB 17,40,63,8,10,20,255
        DB 255  ; fils
        DB 6,37,47,56,37,47,18,27,37,38,27,37,12,17,27,54,17,27  ; echelles
        DB 30,17,27,255
        DB 24,46,0,90,46,64,26,36,30,94,36,90,84,26,50,42,16,20  ; cheminees
        DB 116,16,80,255
        DB 255  ; nacelles
        DB 70,26,40,46,255  ; chats
        DB 4,26,2,80,16,1,255  ; objets
; Bruitages : images, pas de l'onde, bruit. FS et 1024 donnent la hauteur.
XSTEP:
        DB 1
        DW 120*1024/FS
        DB 1
        DB 0
XRUNG:
        DB 1
        DW 240*1024/FS
        DB 0
        DB 0
XLAND:
        DB 1
        DW 90*1024/FS
        DB 1
        DB 0
XJUMP:
        DB 1
        DW 300*1024/FS
        DB 0
        DB 1
        DW 380*1024/FS
        DB 0
        DB 1
        DW 470*1024/FS
        DB 0
        DB 2
        DW 590*1024/FS
        DB 0
        DB 0
XTHUD:
        DB 1
        DW 110*1024/FS
        DB 1
        DB 1
        DW 70*1024/FS
        DB 1
        DB 0
XCOO:
        DB 2
        DW 420*1024/FS
        DB 0
        DB 1
        DW 0
        DB 0
        DB 3
        DW 370*1024/FS
        DB 0
        DB 0
XOVER:
        DB 1
        DW 784*1024/FS
        DB 0
        DB 2
        DW 1047*1024/FS
        DB 0
        DB 0
XSMASH:
        DB 1
        DW 700*1024/FS
        DB 7
        DB 2
        DW 200*1024/FS
        DB 7
        DB 2
        DW 120*1024/FS
        DB 3
        DB 0
XSWEEP:
        DB 1
        DW 500*1024/FS
        DB 3
        DB 1
        DW 900*1024/FS
        DB 3
        DB 1
        DW 500*1024/FS
        DB 3
        DB 1
        DW 900*1024/FS
        DB 3
        DB 2
        DW 784*1024/FS
        DB 0
        DB 3
        DW 1175*1024/FS
        DB 0
        DB 0
XBRUSH:
        DB 2
        DW 523*1024/FS
        DB 0
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 3
        DW 1047*1024/FS
        DB 0
        DB 0
XJEWEL:
        DB 1
        DW 1047*1024/FS
        DB 0
        DB 1
        DW 1319*1024/FS
        DB 0
        DB 1
        DW 1568*1024/FS
        DB 0
        DB 3
        DW 2093*1024/FS
        DB 0
        DB 0
XALARM:
        DB 2
        DW 988*1024/FS
        DB 0
        DB 1
        DW 0
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 0
XLIFE:
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 2
        DW 1047*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 4
        DW 1319*1024/FS
        DB 0
        DB 0
XDEATH:
        DB 3
        DW 587*1024/FS
        DB 0
        DB 3
        DW 494*1024/FS
        DB 0
        DB 3
        DW 523*1024/FS
        DB 0
        DB 3
        DW 440*1024/FS
        DB 0
        DB 3
        DW 466*1024/FS
        DB 0
        DB 3
        DW 392*1024/FS
        DB 0
        DB 3
        DW 415*1024/FS
        DB 0
        DB 3
        DW 349*1024/FS
        DB 0
        DB 4
        DW 220*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 6
        DW 110*1024/FS
        DB 0
        DB 0
XFLY:
        DB 1
        DW 900*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1100*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 900*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1200*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1000*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1300*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1100*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 1
        DW 1400*1024/FS
        DB 3
        DB 2
        DW 0
        DB 0
        DB 0
; La musique du jeu : air original, 0 pour un silence.
SONG:   DB 27,34,40,45,54,45,40,34,36,45,54,60,54,45,36,0
        DB 40,51,60,68,60,51,40,36,34,40,54,0,40,0,34,0
        DB 45,54,68,54,45,0,40,45,30,36,45,54,45,36,30,0
        DB 40,0,51,60,72,60,51,40,54,40,34,40,27,0,0,0
; Avec la brosse.
BRUSHM: DB 54,68,80,68,90,80,68,54,60,72,90,72,80,72,60,51

; Airs a deux voix : duree en 1/20 de seconde, pas de chaque voix.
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
; En route.
JGO:
        DB 2
        DW NG4,NC3
        DB 2
        DW NA4,NE3
        DB 2
        DW NB4,NG3
        DB 4
        DW NC5,NC4
        DB 2
        DW 0,0
        DB 0
; Devant la facade.
JCARD:
        DB 4
        DW NC5,NC3
        DB 2
        DW NB4,NG3
        DB 2
        DW NA4,NG3
        DB 4
        DW NG4,NE3
        DB 4
        DW NE4,NC3
        DB 4
        DW NF4,ND3
        DB 2
        DW NA4,NA3
        DB 2
        DW NG4,NA3
        DB 8
        DW NE4,NC3
        DB 0
; En haut.
JCLEAR:
        DB 2
        DW NC4,NC3
        DB 2
        DW NE4,NC3
        DB 2
        DW NG4,NE3
        DB 4
        DW NC5,NG3
        DB 2
        DW NA4,NF3
        DB 4
        DW NC5,NA3
        DB 2
        DW NB4,NG3
        DB 6
        DW ND5,NG3
        DB 8
        DW NC5,NC3
        DB 0
; Fin de partie.
JOVER:
        DB 6
        DW NE4,NA2
        DB 3
        DW ND4,NA2
        DB 3
        DW NC4,NA2
        DB 6
        DW ND4,NF3
        DB 3
        DW NC4,NF3
        DB 3
        DW NB3,NE3
        DB 12
        DW NA3,NA2
        DB 0
; La brosse est retrouvee.
JEND:
        DB 4
        DW NG4,NC3
        DB 4
        DW NC5,NE3
        DB 4
        DW NE5,NG3
        DB 8
        DW ND5,NB3
        DB 4
        DW NC5,NA3
        DB 4
        DW NA4,NF3
        DB 4
        DW NC5,NA3
        DB 4
        DW NF5,NC4
        DB 8
        DW NE5,NG3
        DB 4
        DW ND5,NG3
        DB 4
        DW NC5,NC3
        DB 4
        DW NE5,NG3
        DB 4
        DW NG5,NE3
        DB 12
        DW NC5,NC3
        DB 0
; Page de titre : une valse. Air original.
TUNE:
        DB 7
        DW NE4,NA2
        DB 5
        DW NA4,NE3
        DB 5
        DW NB4,NC4
        DB 7
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW NB4,NC4
        DB 7
        DW NA4,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NE5,NC4
        DB 7
        DW ND5,ND3
        DB 5
        DW 0,NA3
        DB 5
        DW 0,NF3
        DB 7
        DW NF4,ND3
        DB 5
        DW NA4,NA3
        DB 5
        DW ND5,NF3
        DB 7
        DW NC5,ND3
        DB 5
        DW NB4,NA3
        DB 5
        DW NA4,NF3
        DB 7
        DW NB4,NE3
        DB 5
        DW NGS4,NB3
        DB 5
        DW NE4,NGS3
        DB 7
        DW NE4,NE3
        DB 5
        DW 0,NB3
        DB 5
        DW 0,NGS3
        DB 7
        DW NE4,NA2
        DB 5
        DW NA4,NE3
        DB 5
        DW NB4,NC4
        DB 7
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW ND5,NC4
        DB 7
        DW NE5,NF2
        DB 5
        DW ND5,NC3
        DB 5
        DW NC5,NA3
        DB 7
        DW NA4,ND3
        DB 5
        DW 0,NA3
        DB 5
        DW 0,NF3
        DB 7
        DW ND5,ND3
        DB 5
        DW NC5,NA3
        DB 5
        DW NB4,NF3
        DB 7
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW NA4,NC4
        DB 7
        DW NGS4,NE3
        DB 5
        DW NB4,NB3
        DB 5
        DW NE4,NGS3
        DB 7
        DW NA4,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW 0,NC4
        DB 7
        DW NG4,NC3
        DB 5
        DW NC5,NG3
        DB 5
        DW NE5,NE3
        DB 7
        DW NE5,NC3
        DB 5
        DW ND5,NG3
        DB 5
        DW NC5,NE3
        DB 7
        DW ND5,NG2
        DB 5
        DW NB4,NF3
        DB 5
        DW NG4,NB3
        DB 7
        DW NG4,NG2
        DB 5
        DW 0,NF3
        DB 5
        DW 0,NB3
        DB 7
        DW NF4,NF2
        DB 5
        DW NA4,NC3
        DB 5
        DW NC5,NA3
        DB 7
        DW NB4,NG2
        DB 5
        DW NA4,NF3
        DB 5
        DW NG4,NB3
        DB 7
        DW NE4,NC3
        DB 5
        DW NG4,NG3
        DB 5
        DW NC5,NE3
        DB 7
        DW NB4,NE3
        DB 5
        DW NGS4,NB3
        DB 5
        DW NE4,NGS3
        DB 7
        DW NE4,NA2
        DB 5
        DW NA4,NE3
        DB 5
        DW NB4,NC4
        DB 7
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW ND5,NC4
        DB 7
        DW NE5,NF2
        DB 5
        DW ND5,NC3
        DB 5
        DW NC5,NA3
        DB 7
        DW NA4,ND3
        DB 5
        DW 0,NA3
        DB 5
        DW 0,NF3
        DB 7
        DW ND5,ND3
        DB 5
        DW NC5,NA3
        DB 5
        DW NB4,NF3
        DB 7
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW NA4,NC4
        DB 7
        DW NGS4,NE3
        DB 5
        DW NB4,NB3
        DB 5
        DW NE4,NGS3
        DB 7
        DW NA4,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW 0,NC4
        DB 10
        DW 0,0
        DB 0

        INCLUDE demo.asm

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
; Remis a zero a chaque essai.
ZEROS:
FRAME:  DS 1
DEAD:   DS 1
WON:    DS 1
SSTATE: DS 1                    ; le ramoneur : que fait-il ?
SVX:    DS 1                    ; pas de cote : 1, 0 ou -1
SJ:     DS 1                    ; avance du saut
DROP:   DS 1                    ; lignes de chute
LATE:   DS 1                    ; images ou le saut reste permis apres le bord
STEPN:  DS 1
SIMG:   DS 2                    ; dessin impose, sinon 0
RIDE:   DS 2                    ; nacelle qui le porte
BRUSH:  DS 1
BRUSHC: DS 1
FLYX:   DS 1                    ; la pie qui s'envole
FLYY:   DS 1
THROWT: DS 1
WINDT:  DS 1
NPIPE:  DS 1
PIPELEFT: DS 1
NLIFT:  DS 1
TAPEN:  DS 1
MUSN:   DS 1
MUSI:   DS 1
WIRES:  DS 6
PIPES:  DS 32
LIFTL:  DS 18
GIFTS:  DS 12
OBJS:   DS OBJN*OSIZE
ZEROE:
; En tete de la facade, dans l'ordre des donnees.
HEAD:
GOAL:   DS 1
SX:     DS 1
SY:     DS 1
PIEX:   DS 1
PIEY:   DS 1
PIEDIR: DS 1
THROW:  DS 1
BIRDN:  DS 1
PRIZE:  DS 1
PRIZEC: DS 1
BIRDT:  DS 1
LIFTC:  DS 1
SFACE:  DS 1
PSPEED: DS 1
CSPEED: DS 1
BSPEED: DS 1
MAXPOT: DS 1
UPTR:   DS 2
DFACE:  DS 1
DROWS:  DS 1
DODD:   DS 1
DHI:    DS 1
COUNT:  DS 1
HELD:   DS 1
EDGE:   DS 1
OLDK:   DS 1
OLDM:   DS 1
HUMON:  DS 1                    ; musique pendant le jeu
TAPEK:  DS 1
SPARE:  DS 1                    ; passages restants, pour les essais
FIRST:  DS 1                    ; facade de depart
STAGE:  DS 1
ROUND:  DS 1                    ; tours complets
LIVES:  DS 1
EXTRA:  DS 1                    ; vies gagnees au score
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3                    ; score du joueur, pendant la demonstration
DEMO:   DS 1
DEMOT:  DS 2
WHICH:  DS 1                    ; partie de la demonstration
TAPE:   DS 2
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
