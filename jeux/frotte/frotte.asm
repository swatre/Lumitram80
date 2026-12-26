; QUI S'Y FROTTE - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Un herisson ramasse les graines d'un jardin de haies. Quatre betes le
; chassent, chacune a sa facon. Une chataigne lui herisse les piquants : ce
; sont alors les betes qui fuient, et chaque bete piquee rapporte le double de
; la precedente. Fleches : se diriger. P : pause. M : son de fond. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/frotte/frotte.asm FROTTE
;
; PRINCIPES
; - Le jardin fait 32 cases sur 19 ; un chemin toutes les trois cases. Une case
;   vaut 4 points sur 2, un animal 8 points sur 4, soit deux cases.
; - Un animal va d'une case a la suivante : X, Y, une direction et une avance
;   de 0 a 255. Il ne choisit son chemin qu'en arrivant sur une case.
; - Directions : 0 haut, 1 gauche, 2 bas, 3 droite. L'inverse est d XOR 2.
; - BUF garde le jardin sans les animaux. A chaque image ils y sont dessines,
;   BUF est copie a l'ecran, puis ERASE rend ce qu'ils cachaient.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
KEYM    EQU 3802H           ; rangee de la touche M
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
BUF     EQU 7000H           ; image en preparation, 16 rangees de 64
MAP     EQU 7400H           ; le jardin, 32 cases par rangee
REVT    EQU 7700H           ; octets retournes : les dessins regardent a droite
QUEUE   EQU 7800H           ; file de recherche de la demonstration
SQT     EQU 7900H           ; carres de 0 a 63
UNDO    EQU 7A00H           ; ce que cachent les animaux : adresse, octet
VARS    EQU 7B00H
STACK   EQU 7FF0H

TICKS   EQU 198             ; passages par image, soit 29 images par seconde
FS      EQU 5680            ; passages par seconde, mesure
MROWS   EQU 19
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Une case : les quatre premiers bits sont les sorties.
SEED0   EQU 10H             ; graine
NUT     EQU 20H             ; chataigne
SLOW    EQU 40H             ; trou sous la haie : les betes y peinent
SEEN    EQU 80H             ; marque de la recherche

; Un animal, 16 octets.
AX      EQU 0
AY      EQU 1
ADIR    EQU 2
AFRAC   EQU 3               ; avance vers la case suivante
ASTATE  EQU 4
AFACE   EQU 5               ; 1 : tourne vers la droite
ASX     EQU 6               ; place a l'ecran, en points
ASY     EQU 7
AFEAR   EQU 8               ; 1 : a peur
AHOME   EQU 9               ; colonne dans la taniere
ACX     EQU 10              ; coin prefere
ACY     EQU 11
AIMG    EQU 12              ; ses deux dessins
ASIZE   EQU 16

INDEN   EQU 0               ; etats d'une bete
LEAVING EQU 1
HUNTING EQU 2
STUNG   EQU 3               ; piquee, rentre a la taniere
ENTERING EQU 4
GATEX   EQU 14              ; la case devant la taniere
GATEY   EQU 6
DENY    EQU 9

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
        ld hl,1980
        ld (SEED),hl
        ld a,1
        ld (HUMON),a
        ld hl,DEMO1
        ld (WAITING),hl
        call TABLES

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
        call WALKERS
        pop bc
        call WAITED
        jr .note
.wait:  ld b,40                 ; l'air est fini : les betes marchent
.beat:  push bc
        call WALKERS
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
        ld (LEVEL),a
        ld (BONUSED),a
        ld a,(DEMO)
        ld (LISTEN),a
        ld a,3
        ld (LIVES),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl

NEWGARDEN: ld sp,STACK
        call QUIET
        ld hl,LEVEL
        inc (hl)
        call SETLEVEL
        call PLANT
        call HUD
        xor a
        ld (DIED),a
        call PLACE
        ld a,(LEVEL)
        dec a
        ld hl,JGO
        jr z,.first
        ld hl,JSHORT
.first: call GETREADY
        jr MAIN

NEWLIFE: ld sp,STACK
        call QUIET
        ld a,1
        ld (DIED),a
        call PLACE
        call HUD
        ld hl,JSHORT
        call GETREADY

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
        call HEDGEHOG
        TICK
        call BEASTS
        TICK
        call TOUCH
        call TIMERS
        TICK
        call SHOW
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE

        call DEMOKEY
        ld a,(DOTS)             ; la derniere graine l'emporte sur les betes
        or a
        jp z,CLEARED
        ld a,(CAUGHT)
        or a
        jp nz,DEATH
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)
        rra
        call c,PAUSE
        ld hl,OLDM              ; M : son de fond, une fois par appui
        ld a,(KEYM)
        and 20H
        ld b,(hl)
        ld (hl),a
        cpl
        or b
        cpl
        and 20H                 ; vient d'etre enfoncee
        jp z,MAIN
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


; PRET ! puis l'air HL.
GETREADY: push hl
        ld hl,BUF+10*64+29
        ld de,KEEP
        ld bc,6
        ldir
        ld hl,BUF+10*64+29
        ld de,TREADY
        call PUTSW
        call SHOW
        pop hl
        call PLAYALL
        ld hl,KEEP
        ld de,BUF+10*64+29
        ld bc,6
        ldir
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

; Le herisson est pris : les betes s'en vont, il se roule en boule.
DEATH:  ld a,25
        call FREEZE
        ld a,1
        ld (CAST),a
        ld hl,XDEATH
        ld a,9
        call SAY
        ld b,0
.step:  push bc
        ld a,b
        rrca
        rrca
        and 7
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,IDEATH
        add hl,de
        ld (HIMG),hl
        exx
        ld b,TICKS
        exx
        call SHOW
        call SOUND
        call IDLE
        call DEMOKEY
        pop bc
        inc b
        ld a,b
        cp 32
        jr nz,.step
        ld a,15
        call FREEZE
        ld hl,LIVES
        dec (hl)
        jp nz,NEWLIFE

        call RECORD
        call HUD
        ld hl,BUF+10*64+25
        ld de,TOVER
        call PUTSW
        call BLIT
        ld hl,JOVER
        call PLAYALL
        ld a,45
        call FREEZE
        jp TITLE

; Plus une graine : les haies clignotent, puis le jardin suivant.
CLEARED: ld a,20
        call FREEZE
        ld a,1
        ld (CAST),a
        ld hl,JCLEAR
        call PLAYALL
        ld b,4
.blink: push bc
        ld hl,VIDEO
        ld de,VIDEO+1
        ld bc,1023
        ld (hl),80H
        ldir
        ld a,5
        call FREEZE
        call BLIT
        ld a,5
        call FREEZE
        pop bc
        djnz .blink
        ld a,(LEVEL)
        ld b,a
        cp 2
        jr z,.scene
        cp 5
        jr z,.scene
        and 3
        cp 1
        jr nz,.no
        ld a,b
        cp 9
        jr c,.no
        cp 18
        jr nc,.no
.scene: call INTERLUDE
.no:    jp NEWGARDEN

; ======================================================================
; TOUCHES
; ======================================================================
; WANT : derniere direction demandee. Elle reste valable jusqu'au carrefour.
READKEYS: ld a,(DEMO)
        or a
        ret nz
        ld a,(KEYS)
        and 78H
        ret z
        ld b,a
        ld hl,OLDK              ; une fleche de plus passe avant les autres
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        jr nz,.new
        ld a,b
.new:   ld c,0
        bit 3,a                 ; haut
        jr nz,.set
        inc c
        bit 5,a                 ; gauche
        jr nz,.set
        inc c
        bit 4,a                 ; bas
        jr nz,.set
        inc c
.set:   ld a,c
        ld (WANT),a
        ret

; ======================================================================
; DEPLACEMENTS
; ======================================================================
; B colonne, C rangee -> HL la case.
CELL:   ld a,c
        rrca
        rrca
        rrca
        ld l,a
        and 31
        add a,MAP/256
        ld h,a
        ld a,l
        and 0E0H
        or b
        ld l,a
        ret

; Animal IX -> HL sa case.
HERE:   ld b,(ix+AX)
        ld c,(ix+AY)
        jr CELL

; B, C avance d'une case dans la direction A.
AHEAD:  or a
        jr z,.up
        dec a
        jr z,.left
        dec a
        jr z,.down
        inc b
        jr .wrap
.up:    dec c
        ret
.down:  inc c
        ret
.left:  dec b
.wrap:  ld a,b
        and 31
        ld b,a
        ret

; Animal IX avance de A. Retenue s'il arrive sur une case.
ADVANCE: add a,(ix+AFRAC)
        ld (ix+AFRAC),a
        ret nc
NEXTC:  ld b,(ix+AX)
        ld c,(ix+AY)
        ld a,(ix+ADIR)
        call AHEAD
        ld (ix+AX),b
        ld (ix+AY),c
        scf
        ret

; Demi-tour sur place, meme entre deux cases.
TURN:   ld a,(ix+AFRAC)
        or a                    ; pile sur une case : il en part deja
        jr nz,.back
        inc a
.back:  neg
        ld (ix+AFRAC),a
        call NEXTC
        ld a,(ix+ADIR)
        xor 2
        ld (ix+ADIR),a
        ret

; Sortie dans la direction A depuis la case HL ? NZ si oui.
OPEN:   call BITOF
        and (hl)
        ret

HEDGEHOG: ld ix,ACT0
        TICK
        ld a,(STOPPED)
        or a
        jr nz,.stand
        ld a,(WANT)             ; demi-tour : a tout moment
        xor (ix+ADIR)
        cp 2
        call z,TURN
        ld a,(FRIGHT)
        or a
        ld a,(SPACT)
        jr z,.pace
        ld a,(SPACTF)
.pace:  ld hl,LOSS
        sub (hl)
        ld (hl),0
        call ADVANCE
        ret nc
        call EAT
.stand: ld a,(DEMO)
        or a
        call nz,ROBOT
        call HERE
        ld a,(WANT)
        call OPEN
        jr z,.ahead
        ld a,(WANT)
        cp (ix+ADIR)
        jr z,.go
        ld (ix+ADIR),a
        ld a,(ix+AFRAC)         ; il coupe les coins, pas les betes
        add a,40
        ld (ix+AFRAC),a
.go:    xor a
        ld (STOPPED),a
        ret
.ahead: ld a,(ix+ADIR)
        call OPEN
        jr nz,.go
        xor a
        ld (ix+AFRAC),a
        inc a
        ld (STOPPED),a
        ret

; Ce qu'il y a sur la case du herisson.
EAT:    call HERE
        ld a,(hl)
        bit 5,a
        jr nz,.nut
        bit 4,a
        ret z
        res 4,(hl)
        call WIPE
        ld a,(SPACT)            ; croquer le ralentit un peu
        rra
        and 7FH
        ld (LOSS),a
        ld bc,0010H
        call SCOREUP
        ld hl,CRUNCH
        ld a,(hl)
        xor 1
        ld (hl),a
        ld hl,XCRUNCH1
        jr z,.say
        ld hl,XCRUNCH2
.say:   ld a,1
        call SAY
        jr ONEDOWN
.nut:   res 5,(hl)
        call NUTOFF
        ld bc,0050H
        call SCOREUP
        call ONEDOWN
        xor a
        ld (COMBO),a
        ld a,(FRTIME)
        ld (FRIGHT),a
        ld c,a
        ld iy,ACT1
        ld b,4
.each:  push bc
        ld a,(iy+ASTATE)
        cp STUNG
        jr nc,.skip
        ld a,c
        or a
        jr z,.calm
        ld (iy+AFEAR),1
.calm:  ld a,(iy+ASTATE)
        cp HUNTING
        jr nz,.skip
        push ix
        push iy
        pop ix
        call TURN
        pop ix
.skip:  ld de,ASIZE
        add iy,de
        TICK
        pop bc
        djnz .each
        ret

; Une graine de moins.
ONEDOWN: ld hl,DOTS
        dec (hl)
        ld hl,DENC
        inc (hl)
        ld hl,0
        ld (HUNGRY),hl
        ld hl,EATEN
        inc (hl)
        ld a,(hl)
        cp 70
        jr z,.gift
        cp 170
        ret nz
.gift:  ld hl,270               ; neuf secondes et demie
        ld (GIFTT),hl
        ret

; ======================================================================
; LES QUATRE BETES
; ======================================================================
BEASTS: call RELEASEONE
        TICK
        ld ix,ACT1
        ld b,4
.l:     push bc
        call BEAST
        TICK
        ld de,ASIZE
        add ix,de
        pop bc
        djnz .l
        ret

BEAST:  ld a,(ix+ASTATE)
        or a
        ret z
        call PACE
        call ADVANCE
        ret nc
        ld a,(ix+ASTATE)
        dec a
        jr z,.leave
        dec a
        jp z,CHOOSE
        dec a
        jr z,.stung
        ld a,(ix+AY)            ; rentre : tout droit jusqu'au fond
        cp DENY
        ret nz
        ld (ix+ASTATE),LEAVING
.leave: ld a,(ix+AY)
        cp GATEY
        jr z,.out
        ld a,(ix+AX)
        cp GATEX
        ld a,0
        jr z,.set
        ld a,3
        jr c,.set
        ld a,1
.set:   ld (ix+ADIR),a
        ret
.out:   ld (ix+ASTATE),HUNTING
        ld (ix+ADIR),1
        ret
.stung: ld a,(ix+AX)
        cp GATEX
        jp nz,CHOOSE
        ld a,(ix+AY)
        cp GATEY
        jp nz,CHOOSE
        ld (ix+ASTATE),ENTERING
        ld (ix+ADIR),2
        ret

; A : avance de la bete IX pour cette image.
PACE:   ld a,(ix+ASTATE)
        cp STUNG
        ld a,150
        ret nc
        ld a,(ix+ASTATE)
        dec a
        ld a,34
        ret z
        call HERE
        bit 6,(hl)
        ld a,(SPTUN)
        ret nz
        bit 0,(ix+AFEAR)
        ld a,(SPFEAR)
        ret nz
        ld a,(ix+AIMG)          ; le renard s'enerve quand il reste peu de graines
        cp IFOX&255
        ld a,(SPBEAST)
        ret nz
        ld a,(DOTS)
        ld b,a
        ld a,(ANGRY)
        cp b
        ld a,(SPBEAST)
        ret c
        ld a,(ANGRY)
        srl a
        cp b
        ld a,(SPANGRY)
        ret c
        ld a,(SPANGRY+1)
        ret

; Choisir une sortie : jamais demi-tour, au plus pres du but.
CHOOSE: call HERE
        ld a,(ix+ADIR)
        xor 2
        call BITOF
        cpl
        and (hl)
        and 15
        ld (OPTIONS),a
        ld a,(ix+ASTATE)
        cp STUNG
        jr z,.home
        bit 0,(ix+AFEAR)
        jr nz,RANDOMLY
        call AIM
        jr NEAREST
.home:  ld de,GATEY*256+GATEX

; But : E colonne, D rangee. La premiere direction gagne a egalite.
NEAREST: ld (GOAL),de
        TICK
        ld hl,0FFFFH
        ld (SHORT),hl
        ld c,0
.dir:   ld a,c
        call BITOF
        ld hl,OPTIONS
        and (hl)
        jr z,.next
        push bc
        ld a,c
        ld b,(ix+AX)
        ld c,(ix+AY)
        call AHEAD
        ld a,(GOAL)
        sub b
        call SQUARE
        push hl
        ld a,(GOAL+1)
        sub c
        call SQUARE
        pop de
        add hl,de
        pop bc
        ld de,(SHORT)
        or a
        sbc hl,de
        jr nc,.next
        add hl,de
        ld (SHORT),hl
        ld (ix+ADIR),c
.next:
        TICK
        inc c
        ld a,c
        cp 4
        jr nz,.dir
        ret

; Une bete qui a peur va au hasard.
RANDOMLY: call RND
        and 3
        ld c,a
.try:   ld a,c
        call BITOF
        ld hl,OPTIONS
        and (hl)
        jr nz,.ok
        inc c
        ld a,c
        and 3
        ld c,a
        jr .try
.ok:    ld (ix+ADIR),c
        ret

; Bit de la direction A.
BITOF:  push hl
        ld hl,BITS
        add a,l
        ld l,a
        ld a,(hl)
        pop hl
        ret

; Carre de A, signe -> HL.
SQUARE: or a
        jp p,.pos
        neg
.pos:   cp 64
        jr c,.ok
        ld a,63
.ok:    add a,a
        ld l,a
        ld h,SQT/256
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; Le but de la bete IX -> E colonne, D rangee.
AIM:
        TICK
        ld a,(ix+AIMG)
        ld c,a
        cp IFOX&255
        jr nz,.mode
        ld a,(ANGRY)            ; enerve, le renard ne se repose plus
        ld b,a
        ld a,(DOTS)
        cp b
        jr c,.chase
.mode:  ld a,(MODE)
        rra
        jr c,.chase
.corner: ld e,(ix+ACX)
        ld d,(ix+ACY)
        ret
.chase: ld de,(ACT0)            ; E colonne, D rangee du herisson
        ld a,c
        cp IFOX&255
        ret z
        cp IWEASEL&255
        jr nz,.badger
        ld b,4                  ; la fouine vise quatre cases devant lui
        jr INFRONT
.badger: cp IBADGER&255
        jr nz,.cat
        ld b,2                  ; le blaireau prend a revers : le symetrique du
        call INFRONT            ; renard par rapport a deux cases devant lui
        ld hl,(ACT1)
        ld a,e
        add a,a
        sub l
        ld e,a
        ld a,d
        add a,a
        sub h
        ld d,a
        ret
.cat:   push de                 ; le matou approche, puis se ravise
        ld a,e
        sub (ix+AX)
        call SQUARE
        push hl
        ld a,d
        sub (ix+AY)
        call SQUARE
        pop de
        add hl,de
        ld de,65
        or a
        sbc hl,de
        pop de
        ret nc
        jr .corner

; B cases devant le herisson ; vers le haut, autant vers la gauche.
INFRONT: ld a,(ACT0+ADIR)
        or a
        jr z,.up
        dec a
        jr z,.left
        dec a
        jr z,.down
        ld a,e
        add a,b
        ld e,a
        ret
.up:    ld a,d
        sub b
        ld d,a
.left:  ld a,e
        sub b
        ld e,a
        ret
.down:  ld a,d
        add a,b
        ld d,a
        ret

; Sortie de la taniere : assez de graines croquees, ou trop d'attente.
RELEASEONE: ld iy,ACT2
        ld hl,LIMITS
        ld b,3
.l:     ld a,(iy+ASTATE)
        or a
        jr z,.found
        ld de,ASIZE
        add iy,de
        inc hl
        djnz .l
        ret
.found: ld a,(DENC)
        cp (hl)
        jr nc,.go
        ld hl,(HUNGRY)
        inc hl
        ld (HUNGRY),hl
        ld de,(PATIENCE)
        or a
        sbc hl,de
        ret c
.go:    ld (iy+ASTATE),LEAVING
        ld (iy+ADIR),3
        ld (iy+AFRAC),255       ; il choisira des la prochaine image
        ld a,(iy+AX)
        dec a
        ld (iy+AX),a
        xor a
        ld (DENC),a
        ld hl,0
        ld (HUNGRY),hl
        ret

; ======================================================================
; RENCONTRES ET MINUTERIES
; ======================================================================
TOUCH:  ld iy,ACT1
        ld b,4
.l:     push bc
        ld a,(iy+ASTATE)
        cp HUNTING
        jr nz,.next
        ld a,(iy+ASX)
        ld hl,ACT0+ASX
        sub (hl)
        jr nc,.p1
        neg
.p1:    cp 4                    ; moins d'une case d'ecart
        jr nc,.next
        ld a,(iy+ASY)
        inc hl
        sub (hl)
        jr nc,.p2
        neg
.p2:    cp 2
        jr nc,.next
        bit 0,(iy+AFEAR)
        jr nz,.sting
        ld a,1
        ld (CAUGHT),a
        pop bc
        ret
.sting: call STING
.next:  ld de,ASIZE
        add iy,de
        TICK
        pop bc
        djnz .l
        ld hl,(GIFTT)           ; un cadeau dans l'allee ?
        ld a,h
        or l
        ret z
        ld a,(ACT0+AY)
        cp 15
        ret nz
        ld a,(ACT0+AX)
        cp 14
        ret c
        cp 16
        ret nc
        ld hl,0
        ld (GIFTT),hl
        ld hl,40
        ld (PRIZET),hl
        ld bc,(GIFTV)
        call SCOREUP
        ld hl,XGIFT
        ld a,5
        jp SAY

; La bete IY est piquee : 200, 400, 800, 1600.
STING:  ld (iy+AFEAR),0
        ld (iy+ASTATE),STUNG
        ld hl,COMBO
        ld a,(hl)
        inc (hl)
        and 3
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
        push iy
        push ix
        ld a,2                  ; le jeu s'arrete, le gain s'affiche
        ld (CAST),a
        push iy
        pop hl
        ld a,l
        ld (SKIP),a
        push bc
        call SPRITES
        pop bc
        ld a,(iy+ASY)
        ld l,(iy+ASX)
        call PRICE
        call BLIT
        call UNPRICE
        call ERASE
        ld a,3
        ld (CAST),a
        xor a
        ld (SKIP),a
        ld hl,XSTING
        ld a,8
        call SAY
        ld b,14
.wait:  push bc
        exx
        ld b,TICKS
        exx
        call SOUND
        call IDLE
        pop bc
        djnz .wait
        exx
        ld b,TICKS/2
        exx
        pop ix
        pop iy
        ret

; Le nombre BC, centre sur le point L, A.
PRICE:  inc a
        ld e,a
        ld d,0
        ld h,DIV3/256
        push hl
        ld hl,DIV3
        add hl,de
        ld a,(hl)
        pop hl
        srl a
        srl a                   ; rangee
        ld h,a
        srl l                   ; colonne
        ld a,h
        rrca
        rrca
        ld h,a
        and 0C0H
        or l
        ld l,a
        ld a,h
        and 3FH
        add a,BUF/256
        ld h,a
        ld (PRICEAT),hl
        push hl
        push bc
        ld de,KEEP
        ld bc,4
        ldir
        pop bc
        pop hl
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        jr z,.small
        add a,'0'
        ld (hl),a
        inc hl
.small: ld a,b
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        ld (hl),'0'
        inc hl
        ld (hl),'0'
        ret
UNPRICE: ld hl,KEEP
        ld de,(PRICEAT)
        ld bc,4
        ldir
        ret

TIMERS: ld hl,(GIFTT)
        ld a,h
        or l
        jr z,.prize
        dec hl
        ld (GIFTT),hl
.prize: ld hl,(PRIZET)
        ld a,h
        or l
        jr z,.fear
        dec hl
        ld (PRIZET),hl
.fear:  ld hl,FRIGHT
        ld a,(hl)
        or a
        jr z,.mode
        dec (hl)
        jr nz,.nuts
        ld iy,ACT1
        ld de,ASIZE
        ld b,4
.calm:  ld (iy+AFEAR),0
        add iy,de
        djnz .calm
        jr .nuts
.mode:  ld hl,(MODET)           ; repos, chasse, repos... puis chasse sans fin
        ld a,h
        or l
        jr z,.nuts
        dec hl
        ld (MODET),hl
        ld a,h
        or l
        jr nz,.nuts
        ld hl,MODE
        inc (hl)
        call SETMODE
        ld ix,ACT1
        ld b,4
.turn:  push bc
        ld a,(ix+ASTATE)
        cp HUNTING
        call z,TURN
        ld de,ASIZE
        add ix,de
        TICK
        pop bc
        djnz .turn
.nuts:  ld a,(FRAME)            ; les chataignes clignotent
        and 7
        ret nz
        ld hl,NUTPLACES
        ld a,4
.nut:   push af
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        call CELL
        bit 5,(hl)
        call nz,NUTDRAW
        TICK
        pop hl
        pop af
        dec a
        jr nz,.nut
        ret

; Duree de la phase MODE, selon le jardin.
SETMODE: ld a,(MODE)
        cp 7
        ld hl,0
        jr nc,.set
        ld b,a
        ld a,(LEVEL)
        ld hl,MODES
        cp 2
        jr c,.row
        ld hl,MODES+14
        cp 5
        jr c,.row
        ld hl,MODES+28
.row:   ld e,b
        ld d,0
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
.set:   ld (MODET),hl
        ret

; ======================================================================
; DESSIN
; ======================================================================
SHOW:   ld hl,(PRIZET)
        ld a,h
        or l
        jr z,.go
        ld bc,(GIFTV)
        ld l,59
        ld a,35
        call PRICE
.go:    call SPRITES
        call BLIT
        call ERASE
        ld hl,(PRIZET)
        ld a,h
        or l
        call nz,UNPRICE
        ret

; CAST : 1 le herisson, 2 les betes.
SPRITES:
        TICK
        ld hl,UNDO
        ld (UPTR),hl
        ld hl,(GIFTT)
        ld a,h
        or l
        jr z,.hog
        ld hl,(GIFTI)
        ld bc,59*256+35         ; un point sous la haie
        xor a
        call DRAW
.hog:   ld a,(CAST)
        rra
        jr nc,.beasts
        ld ix,ACT0
        call POSITION
        ld hl,(HIMG)
        ld a,h                  ; dessin impose : il se roule en boule
        or l
        call z,HOGIMAGE
        call PUTBEAST
.beasts: ld a,(CAST)
        and 2
        ret z
        ld ix,ACT1
        ld b,4
.l:     push bc
        push ix
        pop hl
        ld a,(SKIP)
        cp l
        jr z,.next
        call POSITION
        TICK
        call BEASTIMAGE
        call PUTBEAST
.next:  ld de,ASIZE
        add ix,de
        pop bc
        djnz .l
        ret

; Place a l'ecran de l'animal IX, et de quel cote il regarde.
POSITION: ld a,(ix+AFRAC)
        rlca
        rlca
        and 3
        ld b,a                  ; 0 a 3 points sur le cote
        srl a
        ld c,a                  ; 0 ou 1 point en hauteur
        ld a,(ix+AX)
        add a,a
        add a,a
        inc a
        ld h,a
        ld a,(ix+AY)
        add a,a
        add a,4
        ld l,a
        ld a,(ix+ADIR)
        or a
        jr z,.up
        dec a
        jr z,.left
        dec a
        jr z,.down
        ld (ix+AFACE),1
        ld a,h
        add a,b
        jr .x
.left:  ld (ix+AFACE),0
        ld a,h
        sub b
.x:     and 127
        ld h,a
        jr .set
.up:    ld a,l
        sub c
        ld l,a
        jr .set
.down:  ld a,l
        add a,c
        ld l,a
.set:   ld (ix+ASX),h
        ld (ix+ASY),l
        ret

PUTBEAST: ld b,(ix+ASX)
        ld c,(ix+ASY)
        ld a,(ix+AFACE)
        jr DRAW

; Un temps sur deux, le second dessin.
STEPS:  ld a,(FRAME)
        and 4
        ld e,a
        ld d,0
        add hl,de
        ret

HOGIMAGE: ld a,(FRIGHT)
        or a
        jr z,.plain
        cp 57                   ; les piquants vont retomber
        jr nc,.ball
        ld a,(FRAME)
        and 8
        jr nz,.plain
.ball:  ld hl,IBALL
        jr STEPS
.plain: ld hl,IUP
        ld a,(ACT0+ADIR)
        or a
        jr z,.walk
        ld hl,IDOWN
        cp 2
        jr z,.walk
        ld hl,IHOG
.walk:  ld a,(STOPPED)
        or a
        ret nz
        jr STEPS

BEASTIMAGE: ld a,(ix+ASTATE)
        cp STUNG
        ld hl,ISTUNG
        jr nc,STEPS
        bit 0,(ix+AFEAR)
        jr z,.plain
        ld hl,IFEAR
        ld a,(FRIGHT)
        cp 57
        jr nc,STEPS
        ld a,(FRAME)
        and 8
        jr nz,STEPS
.plain: ld l,(ix+AIMG)
        ld h,IMAGES/256
        jr STEPS

; Dessin HL au point B, C ; A : 1 s'il regarde a droite. Ce qu'il cache va
; dans UNDO : cinq caracteres, leur adresse. Les bords gauche et droit de
; l'ecran se touchent.
DRAW:   ld (DFACE),a
        push hl
        ld l,c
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
        ld c,0FCH               ; C : les points a garder, selon la ligne
        ld a,d
        and 3
        jr z,.line
        ld c,0F3H
        dec a
        jr z,.line
        ld c,0CFH
.line:  push hl
        push bc
        TICK
        ld a,b
        cp 60
        ld de,(UPTR)
        jr nc,.round
        call SAVE5
        ld bc,59
        add hl,bc
        call SAVE5
        jr .kept
.round: ld a,l                  ; a cheval sur les deux bords
        and 0C0H
        ld l,a
        call SAVE5
        ld bc,54
        add hl,bc
        call SAVE5
        call SAVE5
        ld bc,54
        add hl,bc
        call SAVE5
.kept:  ld (UPTR),de
        TICK
        pop bc
        pop hl
        ld a,b                  ; A reste dans DWRAP : 1 a cheval
        cp 60
        sbc a,a
        inc a
        ld (DWRAP),a
        pop de
        ld b,4
.row:   ld a,(de)
        inc de
        push de
        ld e,a
        ld a,(DFACE)
        or a
        jr z,.left
        ld d,REVT/256
        ld a,(de)
        ld e,a
.left:  ld d,0
        ld a,(DODD)
        or a
        jr z,.even
        sla e
        rl d
.even:
        TICK
        bit 0,c                 ; amene les points sur la ligne
        jr z,.ready
        rlc e
        rlc e
        rlc d
        rlc d
        bit 2,c
        jr z,.ready
        rlc e
        rlc e
        rlc d
        rlc d
.ready: ld a,(DWRAP)
        or a
        jr nz,.slow
        REPT 4
        ld a,(hl)
        xor e
        and c
        xor e
        ld (hl),a
        inc l
        rrc e
        rrc e
        ENDR
        ld a,(hl)
        xor d
        and c
        xor d
        ld (hl),a
        ld a,l
        sub 4
        ld l,a
.down:
        TICK
        rlc c                   ; ligne suivante
        rlc c
        bit 6,c
        jr nz,.same
        ld c,0FCH
        ld de,64
        add hl,de
.same:  pop de
        dec b
        jp nz,.row
        ret
.slow:  push hl
        push bc
        ld b,5
.s:     ld a,b
        dec a
        jr nz,.s1
        ld e,d
.s1:    ld a,(hl)
        xor e
        and c
        xor e
        ld (hl),a
        rrc e
        rrc e
        inc l
        ld a,l
        and 63
        jr nz,.s2
        ld a,l
        sub 64
        ld l,a
.s2:    djnz .s
        pop bc
        pop hl
        jr .down

; Garde cinq caracteres de HL en DE, puis leur adresse. HL et DE avancent.
SAVE5:  push hl
        REPT 5
        ldi
        ENDR
        ex (sp),hl
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        pop hl
        ret

ERASE:  ld hl,(UPTR)
.l:     ld a,l
        cp UNDO&255
        ret z
        dec hl
        ld d,(hl)
        dec hl
        ld a,(hl)
        add a,4                 ; jamais de retenue : 59 au plus dans la rangee
        ld e,a
        dec hl
        REPT 5
        ldd
        ENDR
        inc hl
        TICK
        jr .l

; Point C (hauteur) et caractere B -> HL dans BUF, A ligne 0 a 2.
CHARAT: ld h,DIV3/256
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
        or b
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        ld a,e
        and 3
        ret

; Case B, C -> caractere B et hauteur C de son milieu.
MIDDLE: ld a,b
        add a,a
        add a,2
        ld b,a
        ld a,c
        add a,a
        add a,6
        ld c,a
        ret

; Efface la graine de la case B, C.
WIPE:   push hl
        call MIDDLE
        call CHARAT
        call PAIR
        cpl
        and (hl)
        ld (hl),a
        pop hl
        ret

; Ligne A -> masque de ses deux points.
PAIR:   ld e,3
.l:     or a
        jr z,.ok
        sla e
        sla e
        dec a
        jr .l
.ok:    ld a,e
        ret

NUTDRAW: ld a,(FRAME)
        and 8
        jr z,NUTOFF
        ld a,255
        jr NUTPUT
NUTOFF: xor a
; Chataigne de la case B, C : allumee ou eteinte selon A.
NUTPUT: ld (NUTM),a
        push hl
        call MIDDLE
        dec c
        call .mid
        inc c
        call .mid
        dec b
        ld d,0AAH               ; point de droite du caractere d'avant
        call .side
        inc b
        inc b
        ld d,55H
        call .side
        dec b
        inc c
        call .mid
        pop hl
        ret
.mid:   ld d,255
.side:
        TICK
        call CHARAT
        call PAIR
        and d
        ld e,a
        cpl
        and (hl)
        ld d,a
        ld a,(NUTM)
        and e
        or d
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

CLEAR:  ld hl,BUF
        ld de,BUF+1
        ld bc,1023
        ld (hl),80H
        ldir
        ret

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


; Texte DE, fini par 0, en HL.
PUTSW:  ld a,(de)
        or a
        ret z
        ld (hl),a
        inc de
        inc hl
        jr PUTSW

; BC en decimal code : ajoute au score. Une vie de plus a 10 000 points.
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
        ld hl,BUF+7
        ld de,SCORE+2
        call PUT6
        ld a,(BONUSED)
        or a
        ret nz
        ld a,(SCORE+2)
        or a
        ret z
        ld a,1
        ld (BONUSED),a
        ld hl,LIVES
        inc (hl)
        ld hl,XLIFE
        ld a,9
        call SAY
        jp HUDLIVES

HUD:    ld ix,PANELS
        call WORDS
        ld hl,BUF+7
        ld de,SCORE+2
        call PUT6
        ld hl,BUF+23
        ld de,BEST+2
        call PUT6
        ld hl,BUF+39
        ld a,(LEVEL)
        call PUT2
; Les vies en reserve : un petit herisson chacune.
HUDLIVES: ld hl,BUF+46
        ld a,(LIVES)
        dec a
        ld c,a
        ld b,4
.l:     push bc
        ld a,c
        or a
        ld de,TNONE
        jr z,.put
        ld de,TLIFE
        dec c
.put:   ld a,c
        ld bc,4
        ex de,hl
        ldir
        ex de,hl
        pop bc
        ld c,a
        djnz .l
        ret

; ======================================================================
; LE JARDIN
; ======================================================================
; Seize octets a repandre par animal : voir PLACES.
PLACE:  ld hl,PLACES
        ld de,ACT0
        ld bc,5*ASIZE
        ldir
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld a,3
        ld (CAST),a
        ld a,1
        ld (WANT),a
        call SETMODE
        ld hl,LIMITD
        ld a,(DIED)
        or a
        jr nz,.set
        ld hl,LIMIT1
        ld a,(LEVEL)
        dec a
        jr z,.set
        ld hl,LIMIT2
        dec a
        jr z,.set
        ld hl,LIMIT3
.set:   ld de,LIMITS
        ld bc,3
        ldir
        ret

; Vitesses et durees du jardin LEVEL.
SETLEVEL: xor a
        ld (EATEN),a
        ld a,(LEVEL)
        ld c,a
        ld hl,SPEED1
        dec a
        jr z,.set
        ld hl,SPEED2
        cp 4
        jr c,.set
        ld hl,SPEED5
        cp 20
        jr c,.set
        ld hl,SPEED21
.set:   ld de,SPACT
        push bc
        ld bc,7
        ldir
        pop bc
        ld hl,115
        ld a,c
        cp 5
        jr c,.wait
        ld hl,86
.wait:  ld (PATIENCE),hl
        ld b,19
        call .index
        ld hl,FRIGHTS
        add hl,de
        ld a,(hl)
        ld (FRTIME),a
        ld hl,ANGERS
        add hl,de
        ld a,(hl)
        ld (ANGRY),a
        ld b,13
        call .index
        ld hl,GIFTS
        add hl,de
        ld a,(hl)
        ld b,a
        add a,a
        add a,a
        add a,IGIFTS&255
        ld l,a
        ld h,IMAGES/256
        ld (GIFTI),hl
        ld a,b
        add a,a
        ld e,a
        ld hl,GIFTP
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (GIFTV),de
        ret
.index: ld a,c                  ; DE = numero du jardin, borne a B, moins un
        cp b
        jr c,.ok
        ld a,b
.ok:    dec a
        ld e,a
        ld d,0
        ret

; Trace les haies et seme les graines.
PLANT:  call CLEAR
        ld hl,MAP
        ld de,MAP+1
        ld bc,767
        ld (hl),0
        ldir
        ld de,NODES
        ld c,0                  ; C rangee de carrefours
.row:   ld b,0                  ; B colonne
.col:   push bc
        push de
        ld a,b
        cp 5
        jr c,.half
        ld a,9
        sub b
.half:  ld l,a
        ld h,0
        add hl,de
        ld a,(hl)
        ld e,a
        ld a,b
        cp 5
        jr c,.exits
        ld a,e                  ; moitie droite : gauche et droite changent
        and 15H
        ld d,a
        bit 1,e
        jr z,.m1
        set 3,d
.m1:    bit 3,e
        jr z,.m2
        set 1,d
.m2:    ld e,d
.exits: call FENCE
        bit 4,e
        call z,PATH
        pop de
        pop bc
        inc b
        ld a,b
        cp 10
        jr nz,.col
        ld hl,5
        add hl,de
        ex de,hl
        inc c
        ld a,c
        cp 7
        jr nz,.row

        ld a,SLOW+2+8           ; le trou, d'un bord a l'autre
        ld (MAP+DENY*32),a
        ld (MAP+DENY*32+29),a
        ld (MAP+DENY*32+30),a
        ld (MAP+DENY*32+31),a
        ld hl,BUF+7*64+28       ; la barriere de la taniere
        ld b,7
.gate:  ld (hl),81H
        inc hl
        djnz .gate
        ld hl,MAP+15*32+14
        res 4,(hl)
        inc hl
        res 4,(hl)
        ld hl,NUTPLACES
        ld a,4
.nut:   push af
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        call CELL
        res 4,(hl)
        set 5,(hl)
        ld a,255
        call NUTPUT
        pop hl
        pop af
        dec a
        jr nz,.nut
        xor a
        ld (DOTS),a
        ld c,0
.y:     ld b,0
.x:     push bc
        call CELL
        ld a,(hl)
        and SEED0+NUT
        jr z,.none
        ld hl,DOTS
        inc (hl)
        and NUT
        jr nz,.none
        call MIDDLE
        call CHARAT
        call PAIR
        and 55H                 ; une graine n'est qu'un point
        or (hl)
        ld (hl),a
.none:  pop bc
        inc b
        ld a,b
        cp 32
        jr nz,.x
        inc c
        ld a,c
        cp MROWS
        jr nz,.y
        ret

; Haies autour du carrefour B, C ; E ses sorties.
FENCE:  push bc
        push de
        ld a,c                  ; HL : coin haut gauche, rangee 1 + 2C
        add a,a
        inc a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,b                  ; colonne 1 + 6B
        add a,a
        ld c,a
        add a,a
        add a,c
        inc a
        ld c,a
        ld b,BUF/256
        add hl,bc
        bit 0,e
        push hl
        call z,.flat
        pop hl
        bit 1,e
        push hl
        call z,.tall
        pop hl
        push hl
        ld bc,128
        add hl,bc
        bit 2,e
        call z,.flat
        pop hl
        ld bc,6
        add hl,bc
        bit 3,e
        call z,.tall
        pop de
        pop bc
        ret
.flat:  ld b,7
.f:     ld a,(hl)
        or 83H
        ld (hl),a
        inc hl
        djnz .f
        ret
.tall:  ld bc,64
        ld (hl),0BFH
        add hl,bc
        ld (hl),0BFH
        add hl,bc
        ld a,(hl)
        or 83H
        ld (hl),a
        ret

; Le carrefour B, C et les chemins vers la droite et le bas.
PATH:   ld a,b
        add a,a
        add a,b
        inc a
        ld b,a
        ld a,c
        add a,a
        add a,c
        ld c,a
        call CELL
        ld a,e
        or SEED0
        ld (hl),a
        push hl
        bit 3,e
        jr z,.down
        inc hl
        ld (hl),SEED0+2+8
        inc hl
        ld (hl),SEED0+2+8
.down:  pop hl
        bit 2,e
        ret z
        ld bc,32
        add hl,bc
        ld (hl),SEED0+1+4
        add hl,bc
        ld (hl),SEED0+1+4
        ret

; Octets retournes, et carres.
TABLES: ld hl,REVT
.byte:  ld a,l
        ld b,8
.bit:   rra
        rl c
        djnz .bit
        ld (hl),c
        inc l
        jr nz,.byte
        ld ix,SQT
        ld hl,0
        ld de,1
        ld b,64
.sq:    ld (ix+0),l
        ld (ix+1),h
        add hl,de
        inc de
        inc de
        inc ix
        inc ix
        djnz .sq
        ret

; ======================================================================
; TITRE ET INTERMEDE
; ======================================================================
DRAWTITLE: call CLEAR
        ld hl,LOGO
        ld de,BUF+64
        ld bc,192
        ldir
        ld ix,TITLEW
        call WORDS
        ld hl,BUF+10
        ld de,SCORE+2
        call PUT6
        ld hl,BUF+57
        ld de,BEST+2
        call PUT6
; Sur la page de titre, les cinq animaux marchent sur place.
WALKERS: ld hl,FRAME
        ld a,(hl)
        add a,4
        ld (hl),a
        ld hl,UNDO
        ld (UPTR),hl
        ld ix,CREW
        ld b,5
.l:     push bc
        ld l,(ix+0)
        ld h,IMAGES/256
        call STEPS
        ld b,(ix+1)
        ld c,(ix+2)
        ld de,3
        add ix,de
        ld a,1
        call DRAW
        pop bc
        djnz .l
        call BLIT
        jp ERASE

; Les betes passent sur la pointe des pieds devant le herisson endormi.
INTERLUDE: call CLEAR
        ld hl,BUF+11*64
        ld b,64
.earth: ld (hl),8FH
        inc hl
        djnz .earth
        ld hl,64-10             ; place de la premiere, 64 a gauche de l'ecran
        ld (WALK),hl
        ld hl,ISLEEP
        ld (HIMG),hl
.creep: ld a,1
        call .frame
        ld hl,WALK
        inc (hl)
        ld a,(FRAME)
        and 7
        ld hl,XTIPTOE
        ld a,1
        call z,SAY
        ld a,(WALK)
        cp 64+50
        jr nz,.creep
        ld b,12
.freeze: push bc
        ld a,1
        call .frame
        pop bc
        djnz .freeze
        ld hl,IBALL
        ld (HIMG),hl
        ld hl,XSTING
        ld a,8
        call SAY
        ld b,8
.jump:  push bc
        ld a,1
        call .frame
        pop bc
        djnz .jump
.flee:  xor a
        call .frame
        ld hl,WALK
        ld a,(hl)
        sub 3
        ld (hl),a
        jr nc,.flee
        ld (hl),0
        ld hl,IHOG
        ld (HIMG),hl
        ld b,20
.smile: push bc
        xor a
        call .frame
        pop bc
        djnz .smile
        ld hl,0
        ld (HIMG),hl
        ret
; Une image : A, le cote ou regardent les betes.
.frame: ld (LOOK),a
        exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        ld hl,UNDO
        ld (UPTR),hl
        ld hl,(HIMG)
        ld bc,62*256+29
        xor a
        call DRAW
        ld ix,CREW+3
        ld a,(WALK)
        ld b,4
.one:   push bc
        push af
        sub 64
        cp 118
        jr nc,.out
        ld b,a
        ld c,29
        ld l,(ix+0)
        ld h,IMAGES/256
        ld a,(LOOK)
        or a
        jr nz,.calm
        ld hl,IFEAR
.calm:  call STEPS
        ld a,(LOOK)
        call DRAW
.out:   ld de,3
        add ix,de
        pop af
        pop bc
        sub 13
        jr nc,.in
        xor a
.in:    djnz .one
        call BLIT
        call ERASE
        call SOUND
        call IDLE
        ld a,(DEMO)
        or a
        call nz,DEMOKEY
        ret

; ======================================================================
; DEMONSTRATION : LA MACHINE JOUE
; ======================================================================
; Explore de proche en proche les cases a huit pas au plus, si le herisson y
; arrive avant les betes. Un premier pas est bon s'il mene a huit pas de la. Il
; prend celui de la graine la plus voisine ou, a defaut, celui qui l'approche
; des autres. Une bete qui a peur et qui est pres devient le but. Dans un
; couloir tranquille, il avance sans chercher.
ROBOT:  ld hl,0
        ld (PREY),hl
        xor a
        ld (FOES),a
        ld (GOOD),a
        ld (QHEAD),a
        ld (QTAIL),a
        ld (GLEN),a
        ld (NEAR),a
        ld ix,ACT1
        ld iy,THREATS
        ld b,4
.look:  push bc
        TICK
        ld a,(ACT0+AX)
        sub (ix+AX)
        jr nc,.x
        neg
.x:     ld b,a
        ld a,(ACT0+AY)
        sub (ix+AY)
        jr nc,.y
        neg
.y:     add a,b                 ; a combien de pas
        ld b,a
        ld a,(ix+ASTATE)
        cp HUNTING
        jr z,.free
        cp LEAVING
        jr nz,.next
.free:  bit 0,(ix+AFEAR)
        jr nz,.prey
        ld a,(ix+AX)
        ld (iy+0),a
        ld a,(ix+AY)
        ld (iy+1),a
        inc iy
        inc iy
        ld hl,FOES
        inc (hl)
        ld a,b
        cp 6
        jr nc,.next
        ld a,1
        ld (NEAR),a
        jr .next
.prey:  ld a,(FRIGHT)
        cp 45
        jr c,.next
        ld a,b
        cp 11
        jr nc,.next
        ld a,(ix+ASTATE)
        cp HUNTING
        jr nz,.next
        call HERE
        ld (PREY),hl
.next:  ld de,ASIZE
        add ix,de
        pop bc
        djnz .look
        ld ix,ACT0
        ld a,(PREY+1)
        ld hl,NEAR
        or (hl)
        jr nz,.think
        call HERE               ; couloir : une seule sortie devant lui ?
        ld a,(ix+ADIR)
        xor 2
        call BITOF
        cpl
        and (hl)
        and 15
        ld b,a
        dec a
        and b
        jr nz,.think
        ld a,b
        ld c,255
.which: inc c
        rra
        jr nc,.which
        ld a,c
        ld (WANT),a
        ret

.think: call HERE
        set 7,(hl)
        ld a,1
        ld (DEPTH),a
        ld c,0
.start: ld a,c
        ld b,c                  ; B : le premier pas
        push hl
        call VISIT
        pop hl
        jr c,.found
        inc c
        ld a,c
        cp 4
        jr nz,.start
.pop:   ld a,(QHEAD)
        ld hl,QTAIL
        cp (hl)
        jr z,.all
        ld l,a
        add a,4
        ld (QHEAD),a
        ld h,QUEUE/256
        ld e,(hl)
        inc l
        ld d,(hl)
        inc l
        ld b,(hl)
        inc l
        ld a,(hl)
        inc a
        ld (DEPTH),a
        ex de,hl
        ld c,0
.dirs:
        TICK
        ld a,c
        push hl
        call VISIT
        pop hl
        jr c,.found
        inc c
        ld a,c
        cp 4
        jr nz,.dirs
        jr .pop
.found: ld a,b
.go:    ld (WANT),a
        jr .clean
; Tout est vu : la premiere graine dont le premier pas est bon.
.all:   ld hl,GLIST
        ld a,(GLEN)
        or a
        jr z,.far
        ld b,a
.pick:  ld c,(hl)
        inc hl
        ld a,c
        call BITOF
        ld de,GOOD
        ex de,hl
        and (hl)
        ex de,hl
        ld a,c
        jr nz,.go
        djnz .pick
; Rien de pres : viser la premiere graine du jardin, comme une bete.
.far:   ld a,(GOOD)
        or a
        jr z,.lost
        ld hl,MAP
.scan:  ld a,(hl)
        and SEED0+NUT
        jr nz,.goal
        inc hl
        ld a,l
        and 15
        jr nz,.scan
        TICK
        jr .scan
.goal:  call WHERE
        ld hl,GOOD
        ld a,(ix+ADIR)
        ld b,a
        xor 2
        call BITOF
        cpl
        and (hl)
        jr nz,.ways
        ld a,(hl)
.ways:  ld (OPTIONS),a
        push bc
        call NEAREST
        pop bc
        ld a,(ix+ADIR)
        ld (WANT),a
        ld (ix+ADIR),b
        jr .clean
; Aucune graine sure : aller le plus loin possible, sinon fuir la bete la plus
; proche.
.lost:  ld a,(QTAIL)
        or a
        push af
        call z,FLEE
        pop af
        jr z,.clean
        dec a
        dec a
        ld l,a
        ld h,QUEUE/256
        ld a,(hl)
        ld (WANT),a
.clean: ld hl,MAP
        ld b,38                 ; 608 cases
.c:
        REPT 15
        res 7,(hl)
        inc l
        ENDR
        res 7,(hl)
        inc hl
        TICK
        djnz .c
        exx                     ; temps depasse : l'image s'allonge un peu
        ld a,b
        cp TICKS+1
        jr c,.ok
        ld b,2
.ok:    exx
        ret

; Case HL -> E colonne, D rangee.
WHERE:  ld a,l
        and 31
        ld e,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h                  ; (MAP + 32 y) x 8 : l'octet fort donne y
        sub 0A0H
        ld d,a
        ret

; Voisine de la case HL dans la direction A ; B premier pas. Retenue si but.
VISIT:  ld e,a
        call BITOF
        and (hl)
        ret z
        ld a,e
        call NEIGHBOUR
        bit 7,(hl)
        ret nz
        set 7,(hl)
        ld a,(FOES)
        or a
        jr z,.safe
        ld a,(DEPTH)
        push hl
        push bc
        inc a
        inc a
        ld (.lim+1),a
        call WHERE
        ld a,(FOES)
        ld b,a
        ld hl,THREATS
.foe:   ld a,(hl)
        inc hl
        sub e
        jr nc,.p1
        neg
.p1:    ld c,a
        ld a,(hl)
        inc hl
        sub d
        jr nc,.p2
        neg
.p2:    add a,c
.lim:   cp 0                    ; une bete y serait avant lui
        jr c,.no
        djnz .foe
        pop bc
        pop hl
.safe:  ld de,(PREY)
        ld a,d
        or e
        jr z,.seed
        ld a,l
        cp e
        jr nz,.push
        ld a,h
        cp d
        jr nz,.push
.goal:  ld a,(NEAR)             ; aucun danger : inutile de chercher plus
        cp 1
        ret c
        ld a,(GLEN)
        cp 8
        jr z,.push
        ld e,a
        inc a
        ld (GLEN),a
        ld d,0
        push hl
        ld hl,GLIST
        add hl,de
        ld (hl),b
        pop hl
        jr .push
.no:    pop bc
        pop hl
        or a
        ret
.seed:  ld a,(hl)
        and SEED0+NUT
        jr nz,.goal
.push:  ld a,(DEPTH)
        cp 8
        jr z,.deep
        ex de,hl
        ld a,(QTAIL)
        ld l,a
        ld h,QUEUE/256
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld (hl),b
        inc l
        add a,4
        ld (QTAIL),a
        ld a,(DEPTH)
        ld (hl),a
        or a
        ret
.deep:  ld a,b
        call BITOF
        ld hl,GOOD
        or (hl)
        ld (hl),a
        ret

; HL : la case d'a cote, direction A.
NEIGHBOUR: or a
        ld de,-32
        jr z,.add
        cp 2
        ld de,32
        jr z,.add
        ld e,1
        jr nc,.side
        ld e,255
.side:  ld a,l
        add a,e
        and 31
        ld e,a
        ld a,l
        and 0E0H
        or e
        ld l,a
        ret
.add:   add hl,de
        or a
        ret

; La sortie qui eloigne le plus de la bete la plus proche.
FLEE:   ld hl,0FFFFH
        ld (SHORT),hl
        ld iy,ACT1
        ld b,4
.near:  push bc
        ld a,(iy+ASTATE)
        cp HUNTING
        jr nz,.no
        bit 0,(iy+AFEAR)
        jr nz,.no
        ld a,(ACT0+AX)
        sub (iy+AX)
        call SQUARE
        push hl
        ld a,(ACT0+AY)
        sub (iy+AY)
        call SQUARE
        pop de
        add hl,de
        ld de,(SHORT)
        or a
        sbc hl,de
        jr nc,.no
        add hl,de
        ld (SHORT),hl
        ld l,(iy+AX)
        ld h,(iy+AY)
        ld (GOAL),hl
.no:    ld de,ASIZE
        add iy,de
        TICK
        pop bc
        djnz .near
        ld hl,0
        ld (SHORT),hl
        ld ix,ACT0
        call HERE
        ld a,(hl)
        ld (OPTIONS),a
        ld c,0
.dir:   ld a,c
        call BITOF
        ld hl,OPTIONS
        and (hl)
        jr z,.next
        push bc
        ld a,c
        ld b,(ix+AX)
        ld c,(ix+AY)
        call AHEAD
        ld a,(GOAL)
        sub b
        call SQUARE
        push hl
        ld a,(GOAL+1)
        sub c
        call SQUARE
        pop de
        add hl,de
        pop bc
        ld de,(SHORT)
        or a
        sbc hl,de
        jr c,.next
        add hl,de
        ld (SHORT),hl
        ld a,c
        ld (WANT),a
.next:
        TICK
        inc c
        ld a,c
        cp 4
        jr nz,.dir
        ret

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

; Le bruit de fond : il monte a mesure que le jardin se vide.
MUSIC:  ld a,(HUMON)
        or a
        jr z,.mute
        ld a,(CAST)             ; seulement quand le jeu bat son plein
        cp 3
        jr nz,.mute
        ld iy,ACT1
        ld de,ASIZE
        ld b,4
.look:  ld a,(iy+ASTATE)
        cp STUNG
        jr z,.back
        add iy,de
        djnz .look
        ld a,(FRIGHT)
        or a
        ld a,(FRAME)
        jr nz,.fear
        and 15                  ; un va-et-vient de seize images
        cp 8
        jr c,.up
        cpl
        and 7
.up:    ld b,a
        ld a,(EATEN)
        rrca
        rrca
        rrca
        and 31
        add a,b
        add a,24
        jr .set
.fear:  and 3
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,34
        jr .set
.back:  ld a,(FRAME)
        and 7
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,140
        sub b
.set:   exx
        ld e,a
        ld d,0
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
; DONNEES
; ======================================================================
; Les carrefours, moitie gauche : 1 haut, 2 gauche, 4 bas, 8 droite, 16 la
; taniere. La moitie droite est son reflet.
NODES:
        DB 12,10,6,12,10
        DB 13,14,11,7,12
        DB 5,13,10,15,11
        DB 15,11,6,5,24
        DB 5,12,15,11,6
        DB 13,15,7,12,11
        DB 9,3,9,11,10
NUTPLACES: DB 1,3,28,3,1,15,28,15

; Le herisson et les betes au depart, 16 octets chacun : case, direction,
; avance, etat, cote, place a l'ecran, peur, taniere, coin, dessin.
PLACES: DB 14,15,1,128,0,0,0,0,0,0,0,0,0,0,0,0
        DB 14,6,1,128,HUNTING,0,0,0,0,14,29,-3,IFOX&255,0,0,0
        DB 14,9,0,0,INDEN,0,0,0,0,14,2,-3,IWEASEL&255,0,0,0
        DB 12,9,3,128,INDEN,1,0,0,0,12,31,21,IBADGER&255,0,0,0
        DB 16,9,3,128,INDEN,0,0,0,0,16,0,21,ICAT&255,0,0,0

; Vitesses par image, en 256es de case : herisson, betes, trou, renard enerve,
; tres enerve, herisson aux piquants dresses, betes qui ont peur.
SPEED1: DB 68,63,34,68,72,76,42
SPEED2: DB 76,72,38,76,80,80,46
SPEED5: DB 84,80,42,84,89,84,51
SPEED21: DB 76,80,42,84,89,76,51
; Peur, en images, par jardin.
FRIGHTS: DB 172,144,115,86,57,144,57,57,29,144,57,29,29,86,29,29,0,29,0
; Graines restantes quand le renard s'enerve ; une seconde fois a la moitie.
ANGERS: DB 20,30,30,40,40,40,50,50,50,60,60,60,80,80,80,100,100,100,120

; Debut de page : ces tables se lisent par leur octet faible.
        DS 255-(($-1)&255)
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16     ; ligne de points : rangee x 4 + reste
        DB 17,18,20,21,22,24,25,26,28,29,30,32,33
        DB 34,36,37,38,40,41,42,44,45,46,48,49,50
        DB 52,53,54,56,57,58,60,61,62,64,65,66,68
BITS:   DB 1,2,4,8
; Dessins de 8 points sur 4, tournes vers la droite.
IMAGES:
IHOG:   GFX .X.X.X..            ; le herisson
        GFX XXXXXXX.
        GFX XXXXX.XX
        GFX .X..X...
        GFX .X.X.X..
        GFX XXXXXXX.
        GFX XXXXX.XX
        GFX ..X..X..
IUP:    GFX ...XX...            ; vu de dos
        GFX .XXXXXX.
        GFX X.XXXX.X
        GFX .XX..XX.
        GFX ...XX...
        GFX X.XXXX.X
        GFX .XXXXXX.
        GFX ..XXXX..
IDOWN:  GFX X.X..X.X            ; de face
        GFX .XXXXXX.
        GFX XX.XX.XX
        GFX ..XXXX..
        GFX X.X..X.X
        GFX XXXXXXXX
        GFX .X.XX.X.
        GFX ..XXXX..
IBALL:  GFX X..XX..X            ; piquants dresses
        GFX .XXXXXX.
        GFX .XXXXXX.
        GFX X..XX..X
        GFX .X.XX.X.
        GFX XXXXXXXX
        GFX XXXXXXXX
        GFX .X.XX.X.
IFOX:   GFX X....X.X            ; renard
        GFX XX..XXXX
        GFX .XXXXX..
        GFX ..X..X..
        GFX X....X.X
        GFX XX..XXXX
        GFX .XXXXX..
        GFX .X....X.
IWEASEL:GFX ......X.            ; fouine
        GFX X....XXX
        GFX .XXXXXX.
        GFX .X.X.X..
        GFX ......X.
        GFX X....XXX
        GFX .XXXXXX.
        GFX ..X.X.X.
IBADGER:GFX .XXXX...            ; blaireau
        GFX XXXXX.X.
        GFX XXXXXX.X
        GFX .XX.XX..
        GFX .XXXX...
        GFX XXXXX.X.
        GFX XXXXXX.X
        GFX XX...XX.
ICAT:   GFX X...X..X            ; matou
        GFX X...XXXX
        GFX .XXXX.X.
        GFX .X.X.X..
        GFX .X..X..X
        GFX X...XXXX
        GFX .XXXX.X.
        GFX X.X...X.
IFEAR:  GFX X.X..X.X            ; bete qui a peur
        GFX .X.XX.X.
        GFX X.X..X.X
        GFX .X.XX.X.
        GFX .X.XX.X.
        GFX X.X..X.X
        GFX .X.XX.X.
        GFX X.X..X.X
ISTUNG: GFX ..X..X..            ; bete piquee : on ne voit que l'etoile
        GFX ...XX...
        GFX ..X..X..
        GFX ........
        GFX ...X....
        GFX ..XXX...
        GFX ...X....
        GFX ........
ISLEEP: GFX ........            ; endormi
        GFX .X.X.X..
        GFX XXXXXXX.
        GFX XXXXXXXX
IDEATH: GFX X.X..X.X            ; il se roule en boule, puis s'efface
        GFX .XXXXXX.
        GFX XX.XX.XX
        GFX ..XXXX..
        GFX ........
        GFX .X.XX.X.
        GFX XXXXXXXX
        GFX .XXXXXX.
        GFX ........
        GFX ..XXXX..
        GFX .XXXXXX.
        GFX ..XXXX..
        GFX ........
        GFX ..XXXX..
        GFX .XXXXXX.
        GFX ..XXXX..
        GFX ........
        GFX ...XX...
        GFX ..XXXX..
        GFX ...XX...
        GFX ........
        GFX ........
        GFX ...XX...
        GFX ........
        GFX .X....X.
        GFX ...XX...
        GFX ...XX...
        GFX .X....X.
        GFX ........
        GFX ........
        GFX ........
        GFX ........
IGIFTS: GFX ..XXXX..            ; champignon
        GFX .XXXXXX.
        GFX ...XX...
        GFX ...XX...
        GFX .....X.X            ; carotte
        GFX ...XXXX.
        GFX .XXXXX..
        GFX XX......
        GFX ....X...            ; poire
        GFX ...XX...
        GFX ..XXXX..
        GFX ..XXXX..
        GFX .X.XX.X.            ; radis
        GFX ..XXXX..
        GFX ..XXXX..
        GFX ...XX...
        GFX ..X..X..            ; navet
        GFX .XXXXXX.
        GFX .X.XX.X.
        GFX ...XX...
        GFX ..X.X.X.            ; epi de ble
        GFX .XXXXXXX
        GFX ..X.X.X.
        GFX .X......
        GFX ...XX...            ; citrouille
        GFX .XXXXXX.
        GFX X.XXXX.X
        GFX .XXXXXX.
        GFX .XXX...X            ; escargot
        GFX X.X.X..X
        GFX X.XX.XX.
        GFX XXXXXXX.

; Repos et chasse, en images. Le huitieme temps, une chasse, n'a pas de fin.
MODES:  DW 201,574,201,574,143,574,143
        DW 201,574,201,574,143,29650,1
        DW 143,574,143,574,143,29760,1
; Graines a croquer avant que sortent la fouine, le blaireau, le matou.
LIMIT1: DB 0,30,60
LIMIT2: DB 0,0,50
LIMIT3: DB 0,0,0
LIMITD: DB 7,10,15
PRICES: DW 0200H,0400H,0800H,1600H
; Le cadeau de chaque jardin, puis les prix.
GIFTS:  DB 0,1,2,2,3,3,4,4,5,5,6,6,7
GIFTP:  DW 0100H,0300H,0500H,0700H,1000H,2000H,3000H,5000H

; Page de titre et intermede : dessin, place en points.
CREW:   DB IHOG&255,2,38
        DB IFOX&255,2,14
        DB IWEASEL&255,2,20
        DB IBADGER&255,2,26
        DB ICAT&255,2,32
LOGO:
        SEMI ".................X.X...X.....X.X.........X.X.X.X...X...X.......X.X.X.X.X.X.X.....X.X...X.X.X.X...X.X.X.X.X.X.X.X................","................XXXXX..XX...XX.XX.......XXXXXX.XX.XX...XX......XXXXXXX.XXXXXX...XXXXX..XXXXXXXX.XXXXXXXX.XXXXXXX................","...............XX...XX.XX...XX.XX......XX......XX.XX...XX......XX......XX...XX.XX...XX....XX.......XX....XX....................."
        SEMI "...............XX...XX.XX...XX.XX......XX......X...XX.XX.......XX......XX...XX.XX...XX....XX.......XX....XX.....................","...............XX...XX.XX...XX.XX.......XXXXX.......XXX........XXXXX...XXXXXX..XX...XX....XX.......XX....XXXXX..................","...............XX...XX.XX...XX.XX...........XX.......X.........XX......XX.XX...XX...XX....XX.......XX....XX....................."
        SEMI "...............XX.X.XX.XX...XX.XX...........XX.......X.........XX......XX..XX..XX...XX....XX.......XX....XX.....................","...............XX..XX..XX...XX.XX...........XX.......X.........XX......XX...XX.XX...XX....XX.......XX....XX.....................","................XXX.XX..XXXXX..XX......XXXXXX........X.........XX......XX...XX..XXXXX.....XX.......XX....XXXXXXX................"
PANELS: DW BUF+1,TSCORE
        DW BUF+16,TBEST
        DW BUF+32,TGARDEN
        DW 0
TITLEW: DW BUF+4,TSCORE
        DW BUF+50,TBEST
        DW BUF+5*64+6,TFOX
        DW BUF+7*64+6,TWEASEL
        DW BUF+9*64+6,TBADGER
        DW BUF+11*64+6,TCAT
        DW BUF+13*64+6,THOG
        DW BUF+5*64+43,TSEED
        DW BUF+7*64+43,TNUT
        DW BUF+9*64+43,TSTUNG
        DW BUF+11*64+43,TLIFE1
        DW BUF+15*64+2,TKEYS
        DW 0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TGARDEN: DB "JARDIN",0
TFOX:   DB "RENARD    FONCE DROIT SUR VOUS",0
TWEASEL: DB "FOUINE    VOUS COUPE LA ROUTE",0
TBADGER: DB "BLAIREAU  VOUS PREND A REVERS",0
TCAT:   DB "MATOU     APPROCHE ET SE RAVISE",0
THOG:   DB "UNE CHATAIGNE, ET VOS PIQUANTS LES FONT FUIR !",0
TSEED:  DB "GRAINE            10",0
TNUT:   DB "CHATAIGNE         50",0
TSTUNG: DB "BETES 200 A     1600",0
TLIFE1: DB "UNE VIE A      10000",0
TKEYS:  DB "ESPACE POUR COMMENCER    P : PAUSE   M : FOND  BREAK : FIN",0
TREADY: DB "PRET !",0
TOVER:  DB "FIN DE PARTIE",0
TPAUSE: DB "   PAUSE   ",0
; Une vie en reserve : quatre caracteres.
TLIFE:  SEMI "X.X.X...","XXXXXXX.","........"
TNONE:  DB 80H,80H,80H,80H

; Bruitages : images, pas de l'onde, bruit. FS et 1024 donnent la hauteur.
XCRUNCH1:DB 1
        DW 210*1024/FS
        DB 0
        DB 1
        DW 330*1024/FS
        DB 0
        DB 0
XCRUNCH2:DB 1
        DW 300*1024/FS
        DB 0
        DB 1
        DW 180*1024/FS
        DB 0
        DB 0
XGIFT:  DB 2
        DW 523*1024/FS
        DB 0
        DB 1
        DW 392*1024/FS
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
XSTING: DB 1
        DW 180*1024/FS
        DB 0
        DB 1
        DW 260*1024/FS
        DB 0
        DB 1
        DW 360*1024/FS
        DB 0
        DB 1
        DW 480*1024/FS
        DB 0
        DB 1
        DW 620*1024/FS
        DB 0
        DB 1
        DW 780*1024/FS
        DB 0
        DB 1
        DW 940*1024/FS
        DB 0
        DB 1
        DW 1100*1024/FS
        DB 0
        DB 1
        DW 1240*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 0
XLIFE:  DB 2
        DW 587*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 2
        DW 587*1024/FS
        DB 0
        DB 2
        DW 740*1024/FS
        DB 0
        DB 2
        DW 880*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 2
        DW 1175*1024/FS
        DB 0
        DB 2
        DW 1175*1024/FS
        DB 0
        DB 0
XDEATH: DB 1
        DW 740*1024/FS
        DB 0
        DB 1
        DW 700*1024/FS
        DB 0
        DB 1
        DW 650*1024/FS
        DB 0
        DB 1
        DW 600*1024/FS
        DB 0
        DB 1
        DW 660*1024/FS
        DB 0
        DB 1
        DW 610*1024/FS
        DB 0
        DB 1
        DW 550*1024/FS
        DB 0
        DB 1
        DW 490*1024/FS
        DB 0
        DB 1
        DW 560*1024/FS
        DB 0
        DB 1
        DW 510*1024/FS
        DB 0
        DB 1
        DW 440*1024/FS
        DB 0
        DB 1
        DW 380*1024/FS
        DB 0
        DB 1
        DW 450*1024/FS
        DB 0
        DB 1
        DW 390*1024/FS
        DB 0
        DB 1
        DW 330*1024/FS
        DB 0
        DB 1
        DW 270*1024/FS
        DB 0
        DB 1
        DW 330*1024/FS
        DB 0
        DB 1
        DW 280*1024/FS
        DB 0
        DB 1
        DW 220*1024/FS
        DB 0
        DB 1
        DW 170*1024/FS
        DB 0
        DB 1
        DW 220*1024/FS
        DB 0
        DB 1
        DW 170*1024/FS
        DB 0
        DB 1
        DW 130*1024/FS
        DB 0
        DB 1
        DW 90*1024/FS
        DB 0
        DB 3
        DW 0
        DB 4
        DB 1
        DW 0
        DB 0
        DB 0
XTIPTOE:DB 1
        DW 240*1024/FS
        DB 0
        DB 1
        DW 0
        DB 0
        DB 0

; Notes a deux voix : pas de l'onde a 12 672 passages par seconde.
NF2     EQU 87.3*65536/12672
NG2     EQU 98.0*65536/12672
NA2     EQU 110.0*65536/12672
NBB2    EQU 116.5*65536/12672
NB2     EQU 123.5*65536/12672
NC3     EQU 130.8*65536/12672
NCS3    EQU 138.6*65536/12672
ND3     EQU 146.8*65536/12672
NE3     EQU 164.8*65536/12672
NF3     EQU 174.6*65536/12672
NFS3    EQU 185.0*65536/12672
NG3     EQU 196.0*65536/12672
NA3     EQU 220.0*65536/12672
NC4     EQU 261.6*65536/12672
NCS4    EQU 277.2*65536/12672
ND4     EQU 293.7*65536/12672
NE4     EQU 329.6*65536/12672
NF4     EQU 349.2*65536/12672
NG4     EQU 392.0*65536/12672
NA4     EQU 440.0*65536/12672
NBB4    EQU 466.2*65536/12672
NC5     EQU 523.3*65536/12672
NCS5    EQU 554.4*65536/12672
ND5     EQU 587.3*65536/12672
NE5     EQU 659.3*65536/12672
NF5     EQU 698.5*65536/12672
NFS5    EQU 740.0*65536/12672
NG5     EQU 784.0*65536/12672
NA5     EQU 880.0*65536/12672
NB5     EQU 987.8*65536/12672
; Depart d'une partie, puis d'un jardin.
JGO:    DB 3
        DW ND5,ND3
        DB 3
        DW NA4,ND3
        DB 3
        DW NF4,NF3
        DB 3
        DW NA4,NF3
        DB 3
        DW NBB4,NG3
        DB 3
        DW NG4,NG3
        DB 3
        DW NE4,NBB2
        DB 3
        DW NG4,NBB2
        DB 3
        DW NA4,NA2
        DB 3
        DW NCS5,NA2
        DB 3
        DW NE5,NCS3
        DB 3
        DW NG5,NCS3
        DB 3
        DW NF5,ND3
        DB 3
        DW NE5,NA2
        DB 8
        DW ND5,ND3
        DB 0
JSHORT: DB 3
        DW ND5,ND3
        DB 3
        DW NA4,NF3
        DB 3
        DW NCS5,NA2
        DB 3
        DW NE5,NA2
        DB 8
        DW ND5,ND3
        DB 0
; Jardin termine.
JCLEAR: DB 2
        DW ND5,ND3
        DB 2
        DW NFS5,ND3
        DB 2
        DW NA5,NFS3
        DB 2
        DW NFS5,NA3
        DB 2
        DW NG5,NG3
        DB 2
        DW NB5,NG3
        DB 2
        DW NA5,NA2
        DB 2
        DW NCS5,NA2
        DB 7
        DW ND5,ND3
        DB 0
; Fin de partie.
JOVER:  DB 4
        DW NF5,ND3
        DB 4
        DW NE5,NCS3
        DB 4
        DW ND5,NB2
        DB 4
        DW NBB4,NBB2
        DB 6
        DW NA4,NA2
        DB 3
        DW NCS5,NA2
        DB 10
        DW ND4,ND3
        DB 0
; Page de titre : une danse a trois temps, en re mineur, qui trottine. Air
; original. Unites de 1/20 de seconde.
TUNE:   DB 5
        DW ND4,ND3
        DB 2
        DW NE4,0
        DB 3
        DW NF4,NA3
        DB 5
        DW NA4,ND3
        DB 2
        DW 0,NA3
        DB 3
        DW NG4,NA3
        DB 5
        DW NF4,NBB2
        DB 2
        DW NG4,0
        DB 3
        DW NA4,NF3
        DB 7
        DW ND4,NBB2
        DB 3
        DW 0,NF3
        DB 5
        DW NG4,NG2
        DB 2
        DW NA4,0
        DB 3
        DW NBB4,ND3
        DB 5
        DW NA4,NG2
        DB 2
        DW NG4,ND3
        DB 3
        DW NE4,ND3
        DB 5
        DW NF4,NA2
        DB 2
        DW NE4,0
        DB 3
        DW ND4,NE3
        DB 7
        DW NE4,NA2
        DB 3
        DW 0,NE3
        DB 5
        DW ND4,ND3
        DB 2
        DW NE4,0
        DB 3
        DW NF4,NA3
        DB 5
        DW NA4,ND3
        DB 2
        DW 0,NA3
        DB 3
        DW ND5,NA3
        DB 5
        DW NC5,NF3
        DB 2
        DW NBB4,0
        DB 3
        DW NA4,NC4
        DB 7
        DW NF4,NF3
        DB 3
        DW 0,NC4
        DB 5
        DW NBB4,NG2
        DB 2
        DW NA4,0
        DB 3
        DW NG4,ND3
        DB 5
        DW NA4,NA2
        DB 2
        DW NF4,0
        DB 3
        DW NE4,NCS3
        DB 5
        DW ND4,ND3
        DB 2
        DW NA3,NA3
        DB 3
        DW NF3,NF3
        DB 7
        DW ND4,ND3
        DB 3
        DW 0,0
        DB 3
        DW NF4,NBB2
        DB 2
        DW NG4,0
        DB 3
        DW NF4,NF3
        DB 2
        DW ND4,NF3
        DB 7
        DW NBB4,NBB2
        DB 3
        DW 0,NF3
        DB 3
        DW NE4,NC3
        DB 2
        DW NF4,0
        DB 3
        DW NE4,NG3
        DB 2
        DW NC4,NG3
        DB 7
        DW NA4,NF2
        DB 3
        DW 0,NC3
        DB 3
        DW ND4,NG2
        DB 2
        DW NE4,0
        DB 3
        DW NF4,ND3
        DB 2
        DW NG4,ND3
        DB 5
        DW NE4,NA2
        DB 2
        DW NCS4,0
        DB 3
        DW NA3,NE3
        DB 5
        DW ND4,ND3
        DB 2
        DW NF4,NA3
        DB 3
        DW NA4,NF3
        DB 10
        DW ND4,ND3
        DB 8
        DW 0,0
        DB 0

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
ACT0:   DS ASIZE                ; le herisson
ACT1:   DS ASIZE                ; renard
ACT2:   DS ASIZE                ; fouine
ACT3:   DS ASIZE                ; blaireau
ACT4:   DS ASIZE                ; matou
; Remis a zero a chaque depart.
ZEROS:
STOPPED: DS 1                   ; le herisson est contre une haie
LOSS:   DS 1                    ; avance perdue a croquer
CAUGHT: DS 1
MODE:   DS 1                    ; pair : repos ; impair : chasse
MODET:  DS 2
FRIGHT: DS 1                    ; images de peur restantes
COMBO:  DS 1                    ; betes piquees de suite
DENC:   DS 1                    ; graines depuis la derniere sortie
HUNGRY: DS 2                    ; images sans rien croquer
GIFTT:  DS 2                    ; cadeau : images restantes
PRIZET: DS 2                    ; son prix affiche
HIMG:   DS 2                    ; dessin impose au herisson
SKIP:   DS 1                    ; bete a ne pas dessiner
OLDK:   DS 1
ZEROE:
KEEP:   DS 6                    ; texte pose sur le jardin
WANT:   DS 1                    ; direction demandee
CAST:   DS 1                    ; 1 herisson, 2 betes
CRUNCH: DS 1
DOTS:   DS 1                    ; graines restantes
EATEN:  DS 1
LEVEL:  DS 1
LIVES:  DS 1
BONUSED: DS 1                   ; la vie des 10 000 points est donnee
DIED:   DS 1
SPACT:  DS 1                    ; vitesses du jardin, dans l'ordre de SPEED1
SPBEAST: DS 1
SPTUN:  DS 1
SPANGRY: DS 2
SPACTF: DS 1
SPFEAR: DS 1
FRTIME: DS 1
ANGRY:  DS 1
PATIENCE: DS 2
LIMITS: DS 3
GIFTI:  DS 2
GIFTV:  DS 2
GOAL:   DS 2                    ; colonne, rangee visees
SHORT:  DS 2
OPTIONS: DS 1
PREY:   DS 2
QHEAD:  DS 1
QTAIL:  DS 1
DEPTH:  DS 1
GOOD:   DS 1                    ; premiers pas sans danger
NEAR:   DS 1                    ; une bete est pres
GLEN:   DS 1
GLIST:  DS 8                    ; premiers pas vers des graines
FOES:   DS 1
THREATS: DS 8                   ; betes a craindre : colonne, rangee
UPTR:   DS 2
DFACE:  DS 1
DODD:   DS 1
DWRAP:  DS 1
NUTM:   DS 1
PRICEAT: DS 2
WALK:   DS 1
LOOK:   DS 1
FRAME:  DS 1
SPARE:  DS 1                    ; passages restants, pour les essais
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3                    ; score du joueur, pendant la demonstration
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2                   ; avant la demonstration, en 1/20 s
LISTEN: DS 1                    ; une touche coupe l'air
HUMON:  DS 1                    ; son de fond
OLDM:   DS 1
SEED:   DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
VAREND:

        END START
